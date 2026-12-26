// One decision per authoritative snapshot. The Codex host owns the connectors.
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const lane = 'P5C:CREATOR:READ';
const repo = 'cristhianlujan/claude-persona-lf-patch';
const operation = 'CREACION_PERFIL_LF';
const source = 'operational_source';
const asset = 'creator_asset';
const matrix = 'repo_matrix_read';
const steps = ['init_execution', 'router', source, asset, matrix];
const checks = ['pass_condition_met', 'step_contract_present', 'generic_payload_rejected', 'required_evidence_keys_present'];
const schemas = { [source]: 'LF_P5_CREATOR_SOURCE_V1', [matrix]: 'LF_P5_CREATOR_MATRIX_V1' };
const files = { [asset]: 'skills/profile_creator/SKILL.md', [matrix]: 'gobernanza/repositorios/matriz_repos_lf.yaml' };

function ensure(ok, code) {
  if (!ok) throw new Error(code);
}

function canonical(value) {
  if (Array.isArray(value)) return '[' + value.map(canonical).join(',') + ']';
  if (value && typeof value === 'object') {
    return '{' + Object.keys(value).sort().map(k => JSON.stringify(k) + ':' + canonical(value[k])).join(',') + '}';
  }
  return JSON.stringify(value);
}

export function digest(value) {
  return createHash('sha256').update(canonical(value), 'utf8').digest('hex');
}

function reference(step, file) {
  ensure(file?.path === files[step] && file.repo === repo && /^[a-f0-9]{40}$/.test(file.commit)
    && /^[a-f0-9]{40}$/.test(file.sha), 'GITHUB_SOURCE_MISMATCH');
  return 'github://' + repo + '@' + file.commit + '/' + file.path;
}

function evidence(step, data, file) {
  if (step === source) {
    ensure(data?.operation_code === operation && data.status === 'PRODUCCION_CONTROLADA_READ_ONLY'
      && data.source_repo === repo && Array.isArray(data.source_paths) && data.source_paths.includes(files[matrix]),
      'SOURCE_MISMATCH');
    return { source_read: data };
  }
  const ref = reference(step, file);
  if (step === asset) {
    ensure(data?.codigo_activo === 'ACT-0045' && data.estado_operativo === 'APROBADO'
      && data.runtime_estado === 'APROBADO_PRODUCCION_CONTROLADA_READ_ONLY'
      && data.estado_documental === 'APROBADO' && data.tipo_activo === 'SKILL', 'ASSET_MISMATCH');
    return { act0045_checked: { ...data, github_skill_ref: ref, github_skill_blob_sha: file.sha } };
  }
  ensure(data?.operation_code === operation && data.status === 'ACTIVE' && data.repo === repo
    && data.branch === 'main' && data.base_folder === 'profiles' && data.artifact_type === 'PROFILE_PACK'
    && data.destination_code === 'DEST_CREACION_PERFIL_LF_PROFILE_PACK_DEFAULT'
    && file.content?.split(/\r?\n/).some(line => line.trim() === '- /profiles/'), 'MATRIX_MISMATCH');
  return { matriz_repos_lf_yaml_read: { ...data, github_matrix_ref: ref, github_blob_sha: file.sha } };
}

function verifyReceipt(receipt, queue, execution, step, next) {
  const dispatch = queue.find(d => d.dispatch_id === receipt?.dispatch_id);
  ensure(receipt?.outcome === 'CONSUMED' && receipt.execution_id === execution && receipt.step_id === step
    && receipt.next_cursor === next && receipt.effect_authority === false && dispatch?.status === 'DONE'
    && dispatch.dispatch_id === receipt.dispatch_id && dispatch.cursor_step === step && dispatch.lane === lane
    && [receipt.packet_sha256, receipt.material_sha256, receipt.transition_receipt_sha256, receipt.recorder_row_sha256]
      .every(h => /^[a-f0-9]{64}$/.test(h)), 'RECEIPT_MISMATCH');
}

// Read a consistent view through Supabase RO. Only an enrolled, owner-bound Creator is eligible.
export function snapshotQuery(execution) {
  ensure(/^EXEC-SKILL-[A-F0-9]{16}$/.test(execution), 'EXECUTION_MISMATCH');
  return `SELECT jsonb_build_object(
    'execution',e.execution_id,'operation',e.operation_code,'status',e.status,
    'owner',o.pin_payload->>'owner','lane',o.pin_key,
    'lease',CASE WHEN e.lease_owner IS NOT NULL AND e.lease_expires_at > statement_timestamp() THEN jsonb_build_object(
      'owner',e.lease_owner,'fence',e.lease_fence,'expires_at',e.lease_expires_at) END,
    'ledger',(SELECT jsonb_agg(jsonb_build_object('step_id',s.step_id,'status',s.status)
      ORDER BY coalesce(t.execution_order,s.step_order),s.step_order)
      FROM public.lf_operation_execution_steps s LEFT JOIN public.lf_operation_steps t
        ON t.operation_code=e.operation_code AND t.step_id=s.step_id
      WHERE s.execution_id=e.execution_id),
    'queue',(SELECT coalesce(jsonb_agg(jsonb_build_object('execution_id',d.execution_id,
      'lane',d.lane,'dispatch_id',d.dispatch_id,'status',d.status,'cursor_step',d.cursor_step,
      'claimed_by',d.claimed_by) ORDER BY d.dispatch_id),'[]'::jsonb)
      FROM private.lf_harness_dispatch_v1 d WHERE d.execution_id=e.execution_id),
    'receipts',(SELECT coalesce(jsonb_object_agg(p.pin_payload->>'step_id',p.pin_payload),'{}'::jsonb)
      FROM private.lf_execution_pins_v1 p WHERE p.execution_id=e.execution_id AND p.pin_key LIKE 'p5b:consumed:%'),
    'claim',(SELECT jsonb_build_object('packet',p.pin_payload,'packet_sha256',p.pin_sha256)
      FROM private.lf_execution_pins_v1 p JOIN private.lf_harness_dispatch_v1 d
        ON d.execution_id=p.execution_id AND p.pin_key='p5b:claim:'||d.dispatch_id
      WHERE d.execution_id=e.execution_id AND d.status='CLAIMED')
    ) AS snapshot
    FROM public.lf_operation_execution e JOIN private.lf_execution_pins_v1 o
      ON o.execution_id=e.execution_id AND o.pin_kind='OWNER_LANE'
    WHERE e.execution_id='${execution}' AND e.operation_code='CREACION_PERFIL_LF'
      AND e.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'
      AND e.manifest @> '{"promotion_allowed":false,"runtime_enabled":false,"production_authorized":false,
        "promotion_authorized":false,"github_write_executed":false,"automatic_impact_authorized":false}'::jsonb`;
}

export function decide(snapshot) {
  const { execution, owner, ledger, queue, receipts, claim, data, file, review, lease } = snapshot;
  ensure(/^EXEC-SKILL-[A-F0-9]{16}$/.test(execution) && owner === 'codex:p5c:' + execution
    && snapshot.lane === lane && snapshot.operation === operation && snapshot.status === 'IN_PROGRESS',
    'EXECUTION_MISMATCH');
  ensure(ledger.length >= 2 && ledger.length <= steps.length
    && ledger.every((row, i) => row.step_id === steps[i] && row.status === 'STEP_CLEAN_PASS'), 'CURSOR_MISMATCH');
  const step = steps[ledger.length];
  const active = queue.filter(d => ['QUEUED', 'CLAIMED'].includes(d.status));
  ensure(active.length <= 1 && queue.every(d => d.lane === lane && d.execution_id === execution), 'QUEUE_MISMATCH');
  const dispatch = active[0];
  if (ledger.length >= 3) verifyReceipt(receipts[source], queue, execution, source, asset);
  if (!step) {
    verifyReceipt(receipts[matrix], queue, execution, matrix, 'contract_read');
    ensure(!lease && receipts[matrix].lease_fence > receipts[source].lease_fence, 'LEASE_MISMATCH');
    return { action: 'STOP', cursor: 'contract_read' };
  }
  const request = { schema_version: 'LF_HARNESS_LIFECYCLE_REQUEST_V1', execution_id: execution, lane, owner };
  if (step === asset) {
    ensure(!lease && !dispatch, 'ASSET_BUSY');
    if (!data || !file) return { action: 'READ', step, path: files[step] };
    const payload = { ...evidence(step, data, file), blocking_codes: [], assertions_checked: checks };
    return { action: 'SUBMIT', step, key: execution + ':asset', body: {
      schema_version: 'LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1', execution_id: execution,
      steps: [{ step_id: step, evidence_ref: 'supabase://public/v_lf_fuente_operativa/ACT-0045', evidence_payload: payload }]
    } };
  }
  if (!dispatch) return { action: 'WAIT', step };
  ensure(dispatch.cursor_step === step && Number.isSafeInteger(dispatch.dispatch_id), 'DISPATCH_MISMATCH');
  const key = execution + ':' + dispatch.dispatch_id;
  if (dispatch.status === 'QUEUED') {
    ensure(!lease, 'LEASE_HELD');
    return { action: 'CLAIM', step, key: key + ':claim', body: { ...request, op: 'agent_claim' } };
  }
  const packet = claim?.packet;
  const b = packet?.binding;
  ensure(packet?.schema_version === 'LF_HARNESS_AGENT_PACKET_V1' && packet.effect_authority === false
    && packet.contract?.evidence_schema_version === schemas[step] && packet.component?.component_code === 'LF-P5C-CODEX-CREATOR-READ-V1'
    && packet.component.revision_sha256 === '16e8cdb59ec8f06601ff4c8a4af2023ac6a31c8a5051923f62859553fb9eca5c'
    && packet.component.contract_sha256 === '0c152c828f9348b69454e429a17392adcc18a1770a84864f5ab5fb7ec0600cd5'
    && digest(packet) === claim.packet_sha256, 'PACKET_MISMATCH');
  ensure(b?.execution_id === execution && b.owner === owner && b.lane === lane && b.step_id === step
    && b.dispatch_id === dispatch.dispatch_id && b.event === 'PRODUCE' && dispatch.claimed_by === owner
    && Number.isSafeInteger(b.lease_fence) && b.lease_fence === lease?.fence && b.lease_owner === lease.owner
    && b.lease_expires_at === lease.expires_at && Date.parse(b.lease_expires_at) > Date.now() + 30000,
    'LEASE_MISMATCH');
  if (!data || (step === matrix && !file)) return { action: 'READ', step, path: files[step] };
  const material = { ...evidence(step, data, file), step_result: 'STEP_CLEAN_PASS', blocking_codes: [] };
  if (!review) return { action: 'REVIEW', step, material, checks, packet_sha256: claim.packet_sha256 };
  ensure(review.step_id === step && review.accepted === true && review.packet_sha256 === claim.packet_sha256
    && review.input_sha256 === digest(material) && canonical(review.assertions_checked) === canonical(checks),
    'REVIEW_MISMATCH');
  material.assertions_checked = review.assertions_checked;
  const result = { schema_version: 'LF_HARNESS_AGENT_RESULT_V1', binding: b, packet_sha256: claim.packet_sha256,
    material, material_sha256: digest(material) };
  return { action: 'SUBMIT', step, key: key + ':result', body: { ...request, op: 'agent_result', agent_result: result } };
}

// An intent survives a process crash. An ambiguous send is reconciled by exact issue body,
// never by creating a second request. The journal is private to the local executor.
export function reserve(decision, folder) {
  if (!decision.key) return decision;
  const path = folder + '/' + decision.key.replaceAll(':', '-') + '.json';
  const intent = JSON.stringify({ key: decision.key, body: decision.body });
  try {
    writeFileSync(path, intent, { flag: 'wx', mode: 0o600, flush: true });
    return decision;
  } catch (error) {
    if (error.code !== 'EEXIST') throw error;
    ensure(readFileSync(path, 'utf8') === intent, 'INTENT_MISMATCH');
    return { action: 'RECONCILE', key: decision.key, body: decision.body };
  }
}

// For a single scheduled host with a read-only filesystem, the governed Issue
// itself is the durable request. Search and read back before applying the label.
export function issueIntent(decision, issues) {
  if (!decision.key) return decision;
  ensure(Array.isArray(issues), 'ISSUE_READ_REQUIRED');
  const title = 'P5c · ' + decision.key;
  const matches = issues.filter(item => item.title === title);
  ensure(matches.length <= 1, 'DUPLICATE_INTENT');
  if (!matches.length) return { ...decision, title, label: 'lf-profile-resume-governed' };
  const item = matches[0];
  ensure(item.author === 'cristhianlujan' && item.state === 'open' && Number.isSafeInteger(item.number)
    && item.body === JSON.stringify(decision.body) && Array.isArray(item.labels), 'INTENT_MISMATCH');
  return {
    action: 'RECONCILE', key: decision.key, number: item.number,
    labeled: item.labels.includes('lf-profile-resume-governed')
  };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (process.argv[2] === '--snapshot') {
    console.log(snapshotQuery(process.argv[3]));
  } else {
    ensure(process.argv[2], 'JOURNAL_REQUIRED');
    const input = JSON.parse(readFileSync(0, 'utf8'));
    const decision = decide(input);
    if (process.argv[2] === '--issue') {
      const output = decision.key && !input.issues
        ? { action: 'LOOKUP', title: 'P5c · ' + decision.key }
        : issueIntent(decision, input.issues);
      console.log(JSON.stringify(output));
    } else {
      console.log(JSON.stringify(reserve(decision, process.argv[2])));
    }
  }
}
