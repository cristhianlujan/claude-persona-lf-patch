import { createHash } from 'node:crypto';

const digest = (bytes) => createHash('sha256').update(bytes).digest('hex');

export function constructSandboxEvidence(request, { runId, source, implementation, contract }) {
  if (request?.scope !== 'SANDBOX_ONLY' || request?.operation !== 'EVIDENCE_READBACK' ||
      typeof request.expected_source_sha256 !== 'string' || !/^[0-9a-f]{64}$/.test(request.expected_source_sha256)) {
    return { outcome: 'BLOCK', code: 'SANDBOX_REQUEST_INVALID' };
  }
  const verify = (expected) => digest(source.bytes) === expected
    && expected === source.sha256 ? 'PASS' : 'BLOCK';
  if (verify(request.expected_source_sha256) !== 'PASS') {
    return { outcome: 'BLOCK', code: 'SOURCE_REVISION_MISMATCH' };
  }

  const readback = JSON.stringify({
    run_id: runId, source_ref: source.ref,
    source_sha256: source.sha256, scope: request.scope,
  });
  const tests = [
    { id: 'SRC-POS', kind: 'POSITIVE', expected: 'PASS', observed: verify(source.sha256) },
    { id: 'SRC-NEG', kind: 'NEGATIVE', expected: 'BLOCK',
      observed: verify(digest(Buffer.concat([source.bytes, Buffer.from([0])]))) },
  ];
  if (tests.some(({ expected, observed }) => expected !== observed) ||
      JSON.parse(readback).source_sha256 !== source.sha256) {
    return { outcome: 'BLOCK', code: 'SANDBOX_READBACK_NOT_VERIFIED' };
  }

  return {
    outcome: 'SANDBOX_CANDIDATE_READY', scope: request.scope, run_id: runId,
    quality_state: 'QUALITY_PENDING',
    source: { ref: source.ref, sha256: source.sha256 },
    implementation, contract,
    components: [
      { id: 'SOURCE_READ', role: 'SOURCE_READ' },
      { id: 'EXACT_DIGEST', role: 'DETERMINISTIC_VALIDATION' },
      { id: 'READBACK', role: 'EVIDENCE_CLOSURE' },
    ],
    edges: [
      { producer: 'SOURCE_READ', consumer: 'EXACT_DIGEST', transport: 'LOCAL_IMMUTABLE_BYTES',
        enforcement: 'SOURCE_REVISION_MATCH', on_failure: 'BLOCK' },
      { producer: 'EXACT_DIGEST', consumer: 'READBACK', transport: 'LOCAL_JSON_ARTIFACT',
        enforcement: 'DIGEST_READBACK', on_failure: 'BLOCK' },
    ],
    artifact: { path: 'readback.json', sha256: digest(readback), readback },
    tests,
  };
}
