import { prepareComponentQuery, runComponentQuery } from './component_readback_contract.mjs';
import envelope from './component_readback_transport.schema.json' with { type: 'json' };

const fields = Object.keys(envelope.properties);
const executionPattern = new RegExp(envelope.properties.authority_execution_id.pattern);
const encoder = new TextEncoder();
const byteLength = (value) => encoder.encode(JSON.stringify(value)).length;
const blocked = (code, status) => ({
  status, body: { outcome: 'BLOCKED', code, write_executed: false },
});

export function prepareCreatorReadback(readback, executionId, identity) {
  if (!readback || typeof readback !== 'object' || Array.isArray(readback) ||
      Object.keys(readback).some((key) => !fields.includes(key)) ||
      readback.schema_version !== envelope.properties.schema_version.const ||
      typeof readback.authority_execution_id !== 'string' ||
      executionPattern.exec(readback.authority_execution_id)?.[0] !== readback.authority_execution_id ||
      readback.authority_execution_id !== executionId) {
    return { error: blocked('READBACK_ENVELOPE_INVALID', 400) };
  }
  try {
    const input = prepareComponentQuery(readback.query, {
      authorityScope: [executionId, identity.repository, identity.method, identity.workflow_ref],
    });
    if (input.execution_id !== undefined && input.execution_id !== executionId) {
      return { error: blocked('READBACK_SCOPE_REQUIRED', 403) };
    }
    return { input, requestBytes: byteLength(readback), started: performance.now() };
  } catch {
    return { error: blocked('READBACK_QUERY_INVALID', 400) };
  }
}

// Called only by the existing native Creator branch. The Edge continuity
// validator sees the proof produced by the canonical qualification reader
// before any projection is sent to the client.
export async function readProfileComponents(prepared, executionId, identity, rpc, authorize) {
  let rejection;
  try {
    const view = await runComponentQuery(async (query) => {
      const receipt = await rpc('lf_component_readback_v1', {
        p_authority_execution_id: executionId,
        p_caller: identity,
        p_query: query,
      });
      if (receipt?.outcome !== 'COMPONENT_READBACK_READY' && receipt?.outcome !== 'COMPONENT_READBACK_PROOF') {
        if (receipt?.code === 'READBACK_SCOPE_REQUIRED') rejection = blocked(receipt.code, 403);
        if (receipt?.code === 'READBACK_QUERY_INVALID') rejection = blocked(receipt.code, 400);
        throw new Error('READBACK_RPC_REJECTED');
      }
      const failure = authorize(receipt.revision_sha256, receipt.qualification_valid);
      if (failure) {
        rejection = blocked(failure, 403);
        throw new Error(failure);
      }
      if (receipt.outcome !== 'COMPONENT_READBACK_READY' || !receipt.projection) {
        throw new Error('READBACK_PROJECTION_MISSING');
      }
      return receipt.projection;
    }, prepared.input);
    return {
      status: 200,
      body: {
        outcome: 'COMPONENT_READBACK_READY',
        execution_id: executionId,
        component_readback: view,
        transport: {
          database_queries: 3,
          projection_rpcs: 1,
          query_body_bytes: prepared.requestBytes,
          context_bytes: byteLength(view),
          runtime_ms: Math.round((performance.now() - prepared.started) * 100) / 100,
          additional_model_calls: 0,
        },
        write_executed: false,
      },
    };
  } catch {
    return rejection ?? blocked('READBACK_SOURCE_UNAVAILABLE', 502);
  }
}
