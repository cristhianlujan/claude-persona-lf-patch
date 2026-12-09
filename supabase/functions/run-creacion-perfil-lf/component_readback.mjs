import { prepareComponentQuery, runComponentQuery } from './component_readback_contract.mjs';
import envelope from './component_readback_transport.schema.json' with { type: 'json' };

const fields = Object.keys(envelope.properties);
const executionPattern = new RegExp(envelope.properties.authority_execution_id.pattern);
const encoder = new TextEncoder();
const byteLength = (value) => encoder.encode(JSON.stringify(value)).length;
const blocked = (code) => ({ outcome: 'BLOCKED', code, write_executed: false });
const scopeDenied = Object.freeze(blocked('READBACK_SCOPE_REQUIRED'));

// Only the existing verified next-step branch calls this function. Its caller
// comes from the Edge bridge, never from the client readback payload.
export async function readProfileComponents(readback, executionId, caller, rpc) {
  if (!readback || typeof readback !== 'object' || Array.isArray(readback) ||
      Object.keys(readback).some((key) => !fields.includes(key)) ||
      readback.schema_version !== envelope.properties.schema_version.const ||
      typeof readback.authority_execution_id !== 'string' ||
      executionPattern.exec(readback.authority_execution_id)?.[0] !== readback.authority_execution_id ||
      readback.authority_execution_id !== executionId) {
    return blocked('READBACK_ENVELOPE_INVALID');
  }
  const started = performance.now();
  let input;
  try {
    input = prepareComponentQuery(readback.query, {
      authorityScope: [executionId, caller.repository, caller.method, caller.workflow_ref],
    });
  } catch {
    return blocked('READBACK_QUERY_INVALID');
  }
  if (input.execution_id !== undefined && input.execution_id !== executionId) return scopeDenied;

  let rejection;
  try {
    const view = await runComponentQuery(async (query) => {
      const receipt = await rpc('lf_component_readback_v1', {
        p_authority_execution_id: executionId,
        p_caller: caller,
        p_query: query,
      });
      if (receipt?.outcome !== 'COMPONENT_READBACK_READY' || !receipt?.projection) {
        rejection = ['READBACK_SCOPE_REQUIRED', 'READBACK_QUERY_INVALID'].includes(receipt?.code)
          ? receipt.code : 'READBACK_SOURCE_UNAVAILABLE';
        throw new Error(rejection);
      }
      return receipt.projection;
    }, input);
    return {
      outcome: 'COMPONENT_READBACK_READY',
      component_readback: view,
      transport: {
        database_queries: 1,
        query_body_bytes: byteLength(readback),
        context_bytes: byteLength(view),
        runtime_ms: Math.round((performance.now() - started) * 100) / 100,
        additional_model_calls: 0,
      },
      write_executed: false,
    };
  } catch {
    return blocked(rejection ?? 'READBACK_SOURCE_UNAVAILABLE');
  }
}
