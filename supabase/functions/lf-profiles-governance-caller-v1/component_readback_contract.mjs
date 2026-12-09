import { Buffer } from 'node:buffer';
import { createHash } from 'node:crypto';
import schema from './component_readback_request.schema.json' with { type: 'json' };
const { component, step, relation } = schema.$defs;
const code = new RegExp(component.properties.code.pattern);
const sha = new RegExp(schema.$defs.sha.pattern);
const sourceRevision = new RegExp(schema.$defs.sourceRevision.pattern);
const cursorPattern = new RegExp(schema.$defs.pageCursor.pattern);

const applicability = Object.freeze({
  CONSUMED_BY: ['EVALUATOR', 'OPERATION_STEP'],
  CONTAINS_STEP: ['OPERATION', 'OPERATION_STEP'],
  REQUIRES_OPERATION: ['SKILL', 'OPERATION'],
  USES_CAPABILITY: ['PROFILE', 'CAPABILITY'],
});

const keyId = ({ type, code }) => JSON.stringify([type, code]);
const field = (state, values = {}) => ({ state, ...values });
const unknown = (reason) => field('UNDETERMINED', { reason });
const isObject = (value) => value !== null && typeof value === 'object' && !Array.isArray(value);
const matches = (pattern, value) => typeof value === 'string' && pattern.exec(value)?.[0] === value;

function requireShape(value, allowed, path) {
  if (!isObject(value) || Object.keys(value).some((name) => !allowed.includes(name))) {
    throw new TypeError(`INVALID_REQUEST: ${path}`);
  }
}

function requireKey(value, path, allowStep = false) {
  requireShape(value, ['type', 'code'], path);
  const types = component.properties.type.enum;
  if (![...types, ...(allowStep ? step.properties.type.enum : [])].includes(value.type) ||
      !matches(code, value.code) || !value.code.split('/').every(Boolean) ||
      value.code.split('/').length !== (['EVALUATOR', 'OPERATION_STEP'].includes(value.type) ? 2 : 1)) {
    throw new TypeError(`INVALID_REQUEST: ${path}`);
  }
}

function requireArray(value, max, path) {
  if (!Array.isArray(value) || value.length > max || Array.from(value).includes(undefined)) {
    throw new TypeError(`INVALID_REQUEST: ${path}`);
  }
}

function comparisonId(item) {
  return [keyId(item.component), item.base_revision_sha256 ?? item.base_source_revision,
    item.candidate_revision_sha256 ?? item.candidate_source_revision, 'base_source_revision' in item];
}

function cursorScope(input, section, selector) {
  const scope = section === 'AFFECTED_CONSUMERS'
    ? comparisonId(input.comparisons[selector])
    : selector && keyId(selector);
  return createHash('sha256').update(
    JSON.stringify([input.mode, input.execution_id ?? null, section, scope, input.authorityScope ?? null])
  ).digest('hex');
}

function readCursor(cursor, scope) {
  if (matches(cursorPattern, cursor)) {
    try {
      const encoded = Buffer.from(cursor, 'base64url');
      const data = JSON.parse(encoded.toString('utf8'));
      const [version, context, offset, snapshot] = data;
      if (data.length === 4 && encoded.toString('base64url') === cursor &&
          version === 1 && context === scope &&
          Number.isSafeInteger(offset) && offset > 0 && offset <= 2147483647 && matches(sha, snapshot)) {
        return { offset, snapshot };
      }
    } catch {
      // Malformed cursors are handled the same way as mismatched scopes.
    }
  }
  throw new TypeError('INVALID_REQUEST: page cursor');
}

function normalizePages(request, input) {
  requireShape(request, ['size', 'after'], 'page');
  const { size = 20, after = [] } = request;
  if (!Number.isInteger(size) || size < 1 || size > 20) throw new TypeError('INVALID_REQUEST: page size');
  requireArray(after, schema.properties.page.properties.after.maxItems, 'page.after');
  const targets = new Set();
  const cursors = after.map((entry) => {
    requireShape(entry, ['section', 'component', 'comparison_index', 'cursor'], 'page.after');
    const { section, component, comparison_index, cursor } = entry;
    let selector = null;
    switch (section) {
      case 'DEPENDENCIES':
      case 'CONTRACT_REFERENCES': {
        requireKey(component, 'page.after.component');
        const block = section === 'DEPENDENCIES' ? 'DEPENDENCIES' : 'CONTRACT';
        if ('comparison_index' in entry || !input.include.includes(block) ||
          (section === 'CONTRACT_REFERENCES' && component.type !== 'OPERATION') ||
          !input.components.some((key) => keyId(component) === keyId(key))) {
          throw new TypeError('INVALID_REQUEST: page component scope');
        }
        selector = component;
        break;
      }
      case 'AFFECTED_CONSUMERS':
        if ('component' in entry || !Number.isInteger(comparison_index) ||
          comparison_index < 0 || comparison_index >= input.comparisons.length) {
          throw new TypeError('INVALID_REQUEST: page comparison scope');
        }
        selector = comparison_index;
        break;
      case 'EFFECTS':
        if ('component' in entry || 'comparison_index' in entry || !input.include.includes('CHECKPOINT')) {
          throw new TypeError('INVALID_REQUEST: page effect scope');
        }
        break;
      default:
        throw new TypeError('INVALID_REQUEST: page section');
    }
    const target = JSON.stringify([section, typeof selector === 'object' && selector !== null ? keyId(selector) : selector]);
    if (targets.has(target)) throw new TypeError('INVALID_REQUEST: duplicate page');
    targets.add(target);
    return { section, selector, ...readCursor(cursor, cursorScope(input, section, selector)) };
  });
  return { size, after: cursors };
}

export function prepareComponentQuery(request, { authorityScope } = {}) {
  const fields = schema.properties;
  requireShape(request, Object.keys(fields), 'request');
  const { mode, execution_id, components, include = [], dependency_checks = [], comparisons = [] } = request;
  if (!fields.mode.enum.includes(mode) ||
      ((mode === 'PINNED' || execution_id !== undefined) &&
       !matches(new RegExp(fields.execution_id.pattern), execution_id))) {
    throw new TypeError('INVALID_REQUEST: mode or execution_id');
  }
  requireArray(components, fields.components.maxItems, 'components');
  requireArray(include, fields.include.maxItems, 'include');
  requireArray(dependency_checks, fields.dependency_checks.maxItems, 'dependency_checks');
  requireArray(comparisons, fields.comparisons.maxItems, 'comparisons');
  if (include.some((item) => !fields.include.items.enum.includes(item)) ||
      new Set(include).size !== include.length || (include.includes('CHECKPOINT') && !execution_id) ||
      (include.includes('PINNED_REVISION') && mode !== 'PINNED')) {
    throw new TypeError('INVALID_REQUEST: include');
  }
  components.forEach((key) => requireKey(key, 'components'));
  for (const item of dependency_checks) {
    requireShape(item, ['from', 'relation', 'to'], 'dependency_checks');
    requireKey(item.from, 'dependency_checks.from');
    requireKey(item.to, 'dependency_checks.to', true);
    if (!relation.enum.includes(item.relation)) throw new TypeError('INVALID_REQUEST: dependency_checks.relation');
  }
  for (const item of comparisons) {
    requireShape(item, ['component', 'base_revision_sha256', 'candidate_revision_sha256',
      'base_source_revision', 'candidate_source_revision'], 'comparisons');
    requireKey(item.component, 'comparisons.component');
    const byDigest = matches(sha, item.base_revision_sha256) && matches(sha, item.candidate_revision_sha256) &&
      !('base_source_revision' in item || 'candidate_source_revision' in item);
    const bySource = ['SKILL', 'PROFILE'].includes(item.component.type) &&
      matches(sourceRevision, item.base_source_revision) && matches(sourceRevision, item.candidate_source_revision) &&
      !('base_revision_sha256' in item || 'candidate_revision_sha256' in item);
    if (!byDigest && !bySource) {
      throw new TypeError('INVALID_REQUEST: comparisons revision');
    }
  }
  if (components.length + dependency_checks.length + comparisons.length === 0 &&
      !include.some((block) => block === 'CHECKPOINT' || block === 'PINNED_REVISION')) {
    throw new TypeError('INVALID_REQUEST: empty query');
  }
  const input = { mode, execution_id, components, include, dependency_checks, comparisons, authorityScope };
  return { ...input, page: normalizePages('page' in request ? request.page : {}, input) };
}

// The caller supplies a trusted, read-only LF connection. The query contains
// no caller identity or write authority. The integration must authorize scope
// before passing a request here.
export async function runComponentQuery(readProjection, input) {
  const facts = new Map();
  const add = (key, detail = false) => facts.set(keyId(key), { ...key, detail: detail || !!facts.get(keyId(key))?.detail });
  for (const key of input.components) add(key, true);
  const applicable = ({ from, relation, to }) => {
    const [source, target] = applicability[relation];
    return from.type === source && to.type === target;
  };
  const checks = input.dependency_checks.flatMap((item, index) => {
    if (!applicable(item)) return [];
    add(item.from);
    return [{ ...item, index }];
  });
  const result = await readProjection({
    mode: input.mode,
    execution_id: input.execution_id,
    include: input.include,
    keys: [...facts.values()],
    checks,
    comparisons: input.comparisons,
    page: input.page,
  });
  const presentPage = (item, section, selector) => {
    if (!item?.__page) return item;
    const { __page: page, ...output } = item;
    if (page.next_offset !== undefined) {
      const payload = [1, cursorScope(input, section, selector), page.next_offset, page.snapshot];
      output.next_cursor = Buffer.from(JSON.stringify(payload)).toString('base64url');
    }
    return output;
  };
  const byKey = new Map(result.components.map((component) => {
    if (component.dependencies) component.dependencies = presentPage(component.dependencies, 'DEPENDENCIES', component.key);
    if (component.details?.contract) component.details.contract = presentPage(component.details.contract, 'CONTRACT_REFERENCES', component.key);
    return [keyId(component.key), component];
  }));
  const byCheck = new Map(result.checks.map(({ index, ...outcome }) => [index, outcome]));
  return {
    version: 1,
    mode: input.mode,
    ...(input.execution_id && { execution_id: input.execution_id }),
    components: input.components.map((key) => byKey.get(keyId(key))),
    dependency_checks: input.dependency_checks.map((item, index) => ({
      ...item,
      ...(byCheck.get(index) ?? field('NOT_APPLICABLE', { reason: 'RELATION_NOT_APPLICABLE' })),
    })),
    comparisons: result.comparisons.map((item, index) => presentPage(item, 'AFFECTED_CONSUMERS', index)),
    ...(input.include.includes('CHECKPOINT') && {
      checkpoint: presentPage(result.checkpoint, 'EFFECTS', null) ?? unknown('EXECUTION_NOT_ATTESTED'),
    }),
    ...(input.include.includes('PINNED_REVISION') && { pinned_revision: result.pinned_revision }),
  };
}
