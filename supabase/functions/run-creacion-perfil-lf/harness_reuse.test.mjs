import test from 'node:test';
import assert from 'node:assert/strict';
import {buildReuseEvidence, parseClaim, parseJudgeEvidence, publicReuseView, withTransportTelemetry, VERIFIED_BY_HARNESS, JUDGE_EVIDENCE_KEYS} from './harness_reuse.ts';

const claim = {source_attempt_id: 618, build_sha256: 'a'.repeat(64), artifact_sha256: 'b'.repeat(64)};
const artifact = {perfil_lf_classified: {target_code: 'PERFIL-PROCESS-ARCHITECT-LF', findings: ['process architect scope']}};
const candidate = {status: 'CANDIDATE', judge_required: true, claim, source_execution_id: 'EXEC-P1', evidence_payload: artifact};

test('candidate view shows the artifact to the judge and lists what the harness verified', () => {
  const v = publicReuseView(candidate);
  assert.equal(v.status, 'CANDIDATE');
  assert.equal(v.in_pilot_scope, true);
  assert.equal(v.judge_required, true);
  assert.deepEqual(v.claim, claim);
  assert.deepEqual(v.submit_with.harness_reuse_claim, claim);
  assert.equal(v.judge_evidence_required, true);
  assert.deepEqual(v.judge_evidence_keys, [...JUDGE_EVIDENCE_KEYS]);
  assert.deepEqual(v.artifact, artifact);
  assert.equal('evidence_payload' in v, false);
  assert.deepEqual(Object.keys(v.submit_with.judge_evidence), ['assertions_checked', 'step_result', 'blocking_codes']);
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

const judge = {assertions_checked: ['generic_payload_rejected', 'pass_condition_met', 'required_evidence_keys_present', 'step_contract_present'],
  step_result: 'STEP_CLEAN_PASS', blocking_codes: []};

test('reuse evidence is the current build, its claim and this execution\'s own judge evidence', () => {
  const r = buildReuseEvidence(candidate, claim, judge);
  assert.equal(r.ok, true);
  assert.deepEqual(r.evidence, {...artifact, harness_reuse: claim, ...judge});
  for (const k of ['perfil_lf_classified', 'step_result', 'blocking_codes']) assert.ok(k in r.evidence, k);
});

test('a reuse without fresh judge evidence, or with anything else beside it, is refused', () => {
  const env = {step_result: 'STEP_CLEAN_PASS', blocking_codes: []};
  for (const bad of [undefined, {}, {...env, assertions_checked: []}, {...env, assertions_checked: [1]}, {...env, assertions_checked: ['x'], score: 2},
    {...env, assertions_checked: ['x'], derived_result: 'STEP_CLEAN_PASS'}, {assertions_checked: ['x'], blocking_codes: []}, {assertions_checked: ['x'], step_result: 'STEP_CLEAN_PASS'},
    {...env, assertions_checked: ['x'], step_result: ''}, {...env, assertions_checked: ['x'], blocking_codes: 'none'}])
    assert.equal(buildReuseEvidence(candidate, claim, bad).code, 'HARNESS_REUSE_JUDGE_EVIDENCE_REQUIRED');
  assert.deepEqual(parseJudgeEvidence({...env, assertions_checked: ['a'], hard_fails_checked: []}), {...env, assertions_checked: ['a'], hard_fails_checked: []});
  assert.equal(buildReuseEvidence({...candidate, evidence_payload: {...artifact, assertions_checked: ['old']}}, claim, judge).code, 'HARNESS_REUSE_CANDIDATE_CARRIES_JUDGE_EVIDENCE');
});

test('stale, mismatched or absent candidates are refused before any write', () => {
  assert.equal(buildReuseEvidence(candidate, {...claim, source_attempt_id: 1}, judge).code, 'HARNESS_REUSE_CLAIM_NOT_CURRENT');
  assert.equal(buildReuseEvidence(candidate, {...claim, artifact_sha256: 'c'.repeat(64)}, judge).code, 'HARNESS_REUSE_CLAIM_NOT_CURRENT');
  assert.equal(buildReuseEvidence({status: 'NO_CANDIDATE', reason: 'SOURCE_ARTIFACT_NOT_VERIFIABLE'}, claim, judge).code, 'HARNESS_REUSE_CANDIDATE_NOT_CURRENT');
  assert.equal(buildReuseEvidence({...candidate, evidence_payload: null}, claim, judge).code, 'HARNESS_REUSE_CANDIDATE_NOT_CURRENT');
  assert.equal(buildReuseEvidence(candidate, {x: 1}, judge).code, 'HARNESS_REUSE_CLAIM_INPUT_INVALID');
});

test('telemetry keeps worker and judge apart; a reused build has zero worker calls, the judge is never inferred', () => {
  const observed = {request_body_bytes: 210, edge_ms: 35, edge_reads: 8, reused: true};
  const t = withTransportTelemetry({...artifact}, {judge: {tokens_in: 2500, tokens_out: 280, model_calls: 1, ms: 2400}}, observed).harness_telemetry;
  assert.deepEqual(t, {worker: {model_calls: 0, tokens_out: 0}, judge: {tokens_in: 2500, tokens_out: 280, model_calls: 1, ms: 2400},
    transport: {request_body_bytes: 210, edge_ms: 35, edge_reads: 8}, reused: true, telemetry_source: 'AGENT_REPORTED_AND_EDGE_OBSERVED'});
  const u = withTransportTelemetry({...artifact}, undefined, observed).harness_telemetry;
  assert.deepEqual(u.judge, {});
  assert.equal(u.telemetry_source, 'EDGE_OBSERVED_ONLY');
  const f = withTransportTelemetry({...artifact, harness_telemetry: {worker: {tokens_in: 900, tokens_out: 1200, model_calls: 1, ms: -5, junk: 'x'}}}, undefined,
    {...observed, reused: false}).harness_telemetry;
  assert.deepEqual(f.worker, {tokens_in: 900, tokens_out: 1200, model_calls: 1});
  assert.equal(f.reused, false);
});

import {updateCandidate} from './harness_reuse.ts';
test('updater reads only the current execution and step and requires a new judge', async()=>{
  const read = async(name,args)=>{
    assert.equal(name,'lf_harness_reuse_candidate_v1');
    assert.deepEqual(args,{p_execution_id:'EXEC-U2',p_step_id:'sample'});
    return candidate;
  };
  const match=await updateCandidate('EXEC-U2','sample',read);
  assert.deepEqual(match.view.claim,claim);
  assert.equal(buildReuseEvidence(match.candidate,claim,null).ok,false);
  assert.equal(buildReuseEvidence(match.candidate,claim,judge).ok,true);
  const later=await updateCandidate('EXEC-U2','sample',async()=>({...candidate, claim:{...claim,source_attempt_id:619}}));
  assert.equal(buildReuseEvidence(later.candidate,claim,judge).ok,false);
});
test('no synthetic reuse on lookup failure, same run, missing identity or refused scope',async()=>{
  for(const result of [null,{status:'NO_CANDIDATE',reason:'NOT_IN_PILOT_SCOPE'},
    {...candidate,source_execution_id:'EXEC-U2'}, {...candidate,source_execution_id:null},
    {...candidate,judge_required:false},{...candidate,evidence_payload:null}])
    assert.equal(await updateCandidate('EXEC-U2','sample',async()=>result),null);
  assert.equal(await updateCandidate('EXEC-U2','sample',async()=>{throw Error('offline')}),null);
});

import {updateReusePinned} from './harness_reuse.ts';
test('unversioned past updates do not perform extra reuse reads',()=>{
  const ex={operation_code:'ACTUALIZACION_PERFIL_LF',status:'IN_PROGRESS',
    manifest:{contract_sha:null,router_semantic_receipt_sha256:'a'.repeat(64)}};
  assert.equal(updateReusePinned(ex),false);
  ex.manifest.contract_sha='b'.repeat(64);
  assert.equal(updateReusePinned(ex),true);
  assert.equal(updateReusePinned({...ex,status:'COMPLETED'}),false);
  assert.equal(updateReusePinned({...ex,operation_code:'CREACION_PERFIL_LF'}),false);
  assert.equal(updateReusePinned({...ex,manifest:{contract_sha:ex.manifest.contract_sha}}),false);
});
