import test from 'node:test';
import assert from 'node:assert/strict';
import {buildReuseEvidence, parseClaim, publicReuseView, withTransportTelemetry, VERIFIED_BY_HARNESS} from './harness_reuse.ts';

const claim = {source_attempt_id: 618, build_sha256: 'a'.repeat(64), artifact_sha256: 'b'.repeat(64)};
const artifact = {result_for: 'classification', score: 1.5, rules: ['r1', 'r2']};
const candidate = {status: 'CANDIDATE', judge_required: true, claim, source_execution_id: 'EXEC-P1', evidence_payload: artifact};

test('candidate view never carries the artifact and lists what the harness verified', () => {
  const v = publicReuseView(candidate);
  assert.equal(v.status, 'CANDIDATE');
  assert.equal(v.in_pilot_scope, true);
  assert.equal(v.judge_required, true);
  assert.deepEqual(v.claim, claim);
  assert.deepEqual(v.submit_with, {harness_reuse_claim: claim});
  assert.equal('evidence_payload' in v, false);
  assert.ok(v.artifact_bytes > 0);
  assert.deepEqual(v.verified_by_harness, [...VERIFIED_BY_HARNESS]);
});

test('no candidate, out of scope, malformed or missing lookups', () => {
  assert.deepEqual(publicReuseView({status: 'NO_CANDIDATE', reason: 'NOT_IN_PILOT_SCOPE'}), {status: 'NO_CANDIDATE', reason: 'NOT_IN_PILOT_SCOPE', in_pilot_scope: false});
  assert.equal(publicReuseView({status: 'NO_CANDIDATE', reason: 'BUILD_INPUTS_UNRESOLVED'}).in_pilot_scope, true);
  assert.deepEqual(publicReuseView(null), {status: 'UNAVAILABLE', in_pilot_scope: false});
  assert.equal(publicReuseView({...candidate, judge_required: false}).status, 'UNAVAILABLE');
  assert.equal(publicReuseView({...candidate, claim: {...claim, build_sha256: 'x'}}).status, 'UNAVAILABLE');
});

test('claim parsing is strict', () => {
  assert.deepEqual(parseClaim(claim), claim);
  for (const bad of [null, [], {}, {...claim, source_attempt_id: '618'}, {...claim, source_attempt_id: 0}, {...claim, artifact_sha256: 'B'.repeat(64)}])
    assert.equal(parseClaim(bad), null);
});

test('reuse evidence is exactly the current artifact plus its claim', () => {
  const r = buildReuseEvidence(candidate, claim);
  assert.equal(r.ok, true);
  assert.deepEqual(r.evidence, {...artifact, harness_reuse: claim});
});

test('stale, mismatched or absent candidates are refused before any write', () => {
  assert.equal(buildReuseEvidence(candidate, {...claim, source_attempt_id: 1}).code, 'HARNESS_REUSE_CLAIM_NOT_CURRENT');
  assert.equal(buildReuseEvidence(candidate, {...claim, artifact_sha256: 'c'.repeat(64)}).code, 'HARNESS_REUSE_CLAIM_NOT_CURRENT');
  assert.equal(buildReuseEvidence({status: 'NO_CANDIDATE', reason: 'SOURCE_ARTIFACT_NOT_VERIFIABLE'}, claim).code, 'HARNESS_REUSE_CANDIDATE_NOT_CURRENT');
  assert.equal(buildReuseEvidence({...candidate, evidence_payload: null}, claim).code, 'HARNESS_REUSE_CANDIDATE_NOT_CURRENT');
  assert.equal(buildReuseEvidence(candidate, {x: 1}).code, 'HARNESS_REUSE_CLAIM_INPUT_INVALID');
});

test('telemetry: reused step made no model call; agent figures kept; invalid figures dropped', () => {
  const observed = {request_body_bytes: 210, edge_ms: 35, edge_reads: 8, reused: true};
  const t = withTransportTelemetry({...artifact}, undefined, observed).harness_telemetry;
  assert.deepEqual(t, {model_calls: 0, tokens_out: 0, request_body_bytes: 210, edge_ms: 35, edge_reads: 8, reused: true, telemetry_source: 'EDGE_OBSERVED_ONLY'});
  const f = withTransportTelemetry({...artifact, harness_telemetry: {tokens_in: 900, tokens_out: 1200, model_calls: 1, worker_ms: -5, junk: 'x'}}, undefined,
    {...observed, reused: false}).harness_telemetry;
  assert.deepEqual(f, {tokens_in: 900, tokens_out: 1200, model_calls: 1, request_body_bytes: 210, edge_ms: 35, edge_reads: 8, reused: false, telemetry_source: 'AGENT_REPORTED_AND_EDGE_OBSERVED'});
  const g = withTransportTelemetry({...artifact}, {judge_ms: 4000}, observed).harness_telemetry;
  assert.equal(g.judge_ms, 4000);
  assert.equal(g.telemetry_source, 'AGENT_REPORTED_AND_EDGE_OBSERVED');
});
