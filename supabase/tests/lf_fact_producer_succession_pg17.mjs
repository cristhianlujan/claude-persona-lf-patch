import assert from 'node:assert/strict';

// Called by the disposable PG17 carrier AFTER installing the candidate
// migration. Qualification and Train authority are explicit carrier fixtures
// produced by the real qualification route, not fabricated by this module.
// db is a dedicated PG17 session; no production connection is permitted.
export async function run(db, fixture) {
  const query = async (sql, params = []) => (await db.query(sql, params)).rows;
  const value = async (sql, params = []) => (await query(sql, params))[0]?.value ?? null;
  assert.match(await value("SELECT current_setting('server_version') value"), /^17\./);
  assert.equal(fixture.fixture_only, true);
  const subject = 'public.lf_execution_facts_v1(text,text)';
  const { knownExecution, unknownExecution, stage, expectedTerminal,
    baseQualification, minorQualification, baseTrain, minorTrain, d03 } = fixture;
  assert.ok([knownExecution, unknownExecution, stage, baseQualification, minorQualification,
    baseTrain, minorTrain, d03?.execution, d03?.step, d03?.event, d03?.preparedSha, d03?.output].every(Boolean));
  assert.notEqual(knownExecution, unknownExecution);
  assert.equal(typeof expectedTerminal, 'boolean');
  const cases = [];
  const passed = name => cases.push(name);
  const binding = digest => ({state:'DECLARATION_VERIFIED',producer_ref:subject,producer_definition_sha256:digest});
  const resolve = (digest, execution) => value(
    "SELECT private.lf_fact_producer_resolve_declared_v1($1::jsonb,$2::jsonb) value",
    [JSON.stringify(binding(digest)),JSON.stringify({execution_id:execution,stage})]);
  const original = execution => value("SELECT public.lf_execution_facts_v1($1,$2) value",[execution,stage]);
  const pins = execution => value("SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.seq),'[]'::jsonb) value FROM private.lf_execution_pins_v1 p WHERE execution_id=$1",[execution]);
  const material = () => value("SELECT private.lf_harness_prepare_fact_material_candidate_v1($1,$2,$3,$4,$5) value",
    [d03.execution,d03.step,d03.event,d03.preparedSha,d03.output]);
  await db.exec('BEGIN');
  try {
    const rows = await query("SELECT revision_sha256,contract,implementation FROM private.lf_component_revisions_v1 WHERE component_type='FACT_PRODUCER' AND component_code=$1",[subject]);
    assert.equal(rows.length,2);
    const base = rows.find(r=>r.implementation.entrypoint===subject);
    const minor = rows.find(r=>r.implementation.entrypoint==='private.lf_execution_facts_minor_v1(text,text)');
    assert.ok(base && minor);
    assert.notEqual(base.revision_sha256,minor.revision_sha256);
    assert.deepEqual(base.contract,minor.contract);
    const digest = base.implementation.definition_sha256;
    const originalDefinition = await value("SELECT pg_get_functiondef(to_regprocedure($1)) value",[subject]);
    const beforePins = await pins(d03.execution);
    assert.ok(beforePins.some(p=>p.pin_kind==='OPERATION_REVISION'));
    assert.ok(beforePins.some(p=>p.pin_kind==='STEP_CONTRACT_SET'));

    // T3-2: exact original material and occurrence history survive registration.
    const signature='private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)';
    const definition=()=>value("SELECT pg_get_functiondef(to_regprocedure($1)) value",[signature]);
    const history=()=>value("SELECT jsonb_build_object('executions',(SELECT jsonb_agg(to_jsonb(e) ORDER BY execution_id) FROM public.lf_operation_execution e WHERE execution_id=$1),'pins',(SELECT jsonb_agg(to_jsonb(p) ORDER BY seq) FROM private.lf_execution_pins_v1 p WHERE execution_id=$1),'receipts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY receipt_sha256) FROM private.lf_execution_transition_receipts_v1 r WHERE execution_id=$1)) value",[d03.execution]);
    assert.equal(await definition(),fixture.d03BeforeDefinition);
    assert.deepEqual(await material(),fixture.d03Before);
    assert.deepEqual(await history(),fixture.d03BeforeHistory);
    passed('registration_without_activation_preserves_d03');
    await db.exec('SAVEPOINT premature_cutover');
    try {
      await assert.rejects(query("SELECT private.lf_fact_producer_cutover_d03_v1(NULL,$1)",[baseTrain]),/FACT_PRODUCER_D03_CUTOVER_AUTHORITY_REQUIRED/);
    } finally {
      await db.exec('ROLLBACK TO SAVEPOINT premature_cutover');
      await db.exec('RELEASE SAVEPOINT premature_cutover');
    }
    assert.equal(await definition(),fixture.d03BeforeDefinition);
    assert.deepEqual(await material(),fixture.d03Before);
    // 1: unactivated producer and wrong digest cannot be executed by the resolver.
    assert.equal(await resolve(digest,knownExecution),null);
    const baseId = await value("SELECT private.lf_fact_producer_activate_v1($1,$2,$3::uuid,$4) value",
      [subject,base.revision_sha256,baseQualification,baseTrain]);
    assert.ok(baseId);
    assert.equal(await resolve('0'.repeat(64),knownExecution),null);
    passed('unqualified_or_wrong_digest_denied');

    // 2: exact qualified base parity, including the existing unknowns.
    const before = await original(knownExecution);
    const beforeUnknown = await original(unknownExecution);
    assert.equal(before.outcome,'RESOLVED');
    assert.equal(beforeUnknown.outcome,'RESOLVED');
    assert.equal(before.continuity_readback.terminal.canonical_terminal_readback,expectedTerminal);
    assert.equal(beforeUnknown.continuity_readback.terminal.canonical_terminal_readback,null);
    assert.deepEqual(await resolve(digest,knownExecution),before);
    assert.deepEqual(await resolve(digest,unknownExecution),beforeUnknown);
    passed('qualified_base_exact_parity');

    // T3-1: activation alone preserves the old route; exact Train authority
    // and a current qualified base are required for the explicit cutover.
    assert.equal(await definition(),fixture.d03BeforeDefinition);
    assert.deepEqual(await material(),fixture.d03Before);
    await db.exec('SAVEPOINT unauthorized_cutover');
    try {
      await assert.rejects(query("SELECT private.lf_fact_producer_cutover_d03_v1($1::bigint,$2)",[baseId,minorTrain]),/FACT_PRODUCER_D03_CUTOVER_AUTHORITY_REQUIRED/);
    } finally {
      await db.exec('ROLLBACK TO SAVEPOINT unauthorized_cutover');
      await db.exec('RELEASE SAVEPOINT unauthorized_cutover');
    }
    await query("SELECT private.lf_fact_producer_cutover_d03_v1($1::bigint,$2)",[baseId,baseTrain]);
    assert.notEqual(await definition(),fixture.d03BeforeDefinition);
    const d03Before = await material();
    assert.deepEqual(d03Before,fixture.d03Before);
    passed('accredited_base_before_governed_d03_cutover');
    assert.equal(d03Before.persisted,false);
    const minorId = await value("SELECT private.lf_fact_producer_activate_successor_v1($1,$2,$3::uuid,$4,$5::bigint) value",
      [subject,minor.revision_sha256,minorQualification,minorTrain,baseId]);
    assert.ok(minorId);
    assert.equal(String(await value("SELECT private.lf_component_successor_activation_v1($1::bigint) value",[baseId])),String(minorId));

    // 3: automatic compatible successor adds a real observed boolean only.
    const upgraded = await resolve(digest,knownExecution);
    assert.equal(upgraded.resolved.canonical_terminal_readback_present,expectedTerminal);
    const {canonical_terminal_readback_present: added, ...oldFacts} = upgraded.resolved;
    assert.deepEqual(oldFacts,before.resolved);
    assert.deepEqual({...upgraded,resolved:oldFacts,resolved_count:before.resolved_count},before);
    assert.equal(Number(upgraded.resolved_count),Number(before.resolved_count)+1);
    passed('compatible_successor_additive_coverage');

    // 4: unknown must remain JSON null and must not increment coverage.
    const unknown = await resolve(digest,unknownExecution);
    assert.ok(Object.hasOwn(unknown.resolved,'canonical_terminal_readback_present'));
    assert.equal(unknown.resolved.canonical_terminal_readback_present,null);
    assert.equal(unknown.resolved_count,beforeUnknown.resolved_count);
    const {canonical_terminal_readback_present: omitted, ...unknownOld} = unknown.resolved;
    assert.deepEqual({...unknown,resolved:unknownOld},beforeUnknown);
    passed('unknown_remains_null');

    // 5: a false major/incompatible disposition on the same contract is
    // rejected by the real L09 trigger, rather than accepted as another line.
    // SAVEPOINT is needed because PostgreSQL aborts the statement transaction.
    await db.exec('SAVEPOINT incompatible_attempt');
    try {
      await assert.rejects(query(
        "INSERT INTO private.lf_component_succession_v1(predecessor_activation_id,successor_activation_id,disposition) VALUES($1::bigint,$2::bigint,'INCOMPATIBLE')",
        [baseId,minorId]),/LF_COMPONENT_SUCCESSION_MAJOR_NOT_PROVEN/);
    } finally {
      await db.exec('ROLLBACK TO SAVEPOINT incompatible_attempt');
      await db.exec('RELEASE SAVEPOINT incompatible_attempt');
    }
    assert.equal(String(await value("SELECT private.lf_component_successor_activation_v1($1::bigint) value",[baseId])),String(minorId));
    passed('incompatible_disposition_rejected');

    // 6: invoke the actual D03 materializer for an existing sealed occurrence.
    // Its declared output and occurrence remain identical; the expanded
    // producer readback may change its separate readback digest.
    const d03After = await material();
    assert.equal(d03After.state,'MATERIAL_PREPARED',JSON.stringify(d03After));
    assert.deepEqual(d03After.material,d03Before.material);
    assert.equal(d03After.subject_sha256,d03Before.subject_sha256);
    assert.equal(d03After.prepared_receipt_sha256,d03Before.prepared_receipt_sha256);
    assert.equal(d03After.effect_authority,false);
    assert.equal(d03After.persisted,false);
    assert.deepEqual(await pins(d03.execution),beforePins);
    assert.equal(await value("SELECT pg_get_functiondef(to_regprocedure($1)) value",[subject]),originalDefinition);
    passed('d03_existing_occurrence_identity_preserved');

    // 7: a separately qualified, incompatible contract on the same component.
    // This major is an isolated fixture, not a production V2 API. Reuse the
    // actual static adapter and existing base implementation as its distinct
    // behavior (no minor-only field). The real registry requires live contract
    // equality at qualification time; change only that fixture projection.
    const contractDef=await value("SELECT pg_get_functiondef('private.lf_fact_producer_contract_v1(text)'::regprocedure) value");
    const oldContract="'interface_major',1";
    assert.equal(contractDef.split(oldContract).length,2);
    await db.exec(contractDef.replace(oldContract, "'interface_major',2"));
    const major=(await query("INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation) VALUES('FACT_PRODUCER',$1,private.lf_fact_producer_contract_v1($1),$2::jsonb) RETURNING revision_sha256,contract_sha256,contract,implementation",[subject,JSON.stringify(base.implementation)]))[0];
    assert.notEqual(major.revision_sha256,base.revision_sha256);
    assert.equal(major.contract.interface_major,2);
    const mq=await fixture.prepareMajor(major,minor.revision_sha256);
    const majorId=await value("SELECT private.lf_fact_producer_activate_v1($1,$2,$3::uuid,$4) value",[subject,major.revision_sha256,mq.qualification,mq.train]);
    await db.exec('SAVEPOINT major_compatible_attempt');
    try {
      await assert.rejects(query("INSERT INTO private.lf_component_succession_v1 VALUES($1::bigint,$2::bigint,'COMPATIBLE')",[minorId,majorId]),/LF_COMPONENT_SUCCESSION_INCOMPATIBLE/);
    } finally {
      await db.exec('ROLLBACK TO SAVEPOINT major_compatible_attempt');
      await db.exec('RELEASE SAVEPOINT major_compatible_attempt');
    }
    await query("INSERT INTO private.lf_component_succession_v1 VALUES($1::bigint,$2::bigint,'INCOMPATIBLE')",[minorId,majorId]);
    const pinned=async id=>value("SELECT private.lf_component_resolve_pins_v1('FACT_PRODUCER',$1::jsonb,jsonb_build_object($2::text,$3::bigint)) value",[JSON.stringify({execution_id:knownExecution,stage}),subject,id]);
    assert.equal(String(await value("SELECT private.lf_component_successor_activation_v1($1::bigint) value",[baseId])),String(minorId));
    assert.equal(String(await value("SELECT private.lf_component_successor_activation_v1($1::bigint) value",[majorId])),String(majorId));
    assert.deepEqual(await pinned(baseId),upgraded);
    assert.deepEqual(await pinned(majorId),before);
    assert.deepEqual(await pins(d03.execution),beforePins);
    passed('major_incompatible_line_coexists');
    // T3-3: restore the exact prior function, not a transaction rollback.
    const registryState=()=>value("SELECT jsonb_build_object('revisions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY revision_sha256) FROM private.lf_component_revisions_v1 r WHERE component_type='FACT_PRODUCER'),'activations',(SELECT jsonb_agg(to_jsonb(a) ORDER BY activation_id) FROM private.lf_component_activations_v1 a WHERE component_type='FACT_PRODUCER'),'succession',(SELECT jsonb_agg(to_jsonb(s) ORDER BY predecessor_activation_id,successor_activation_id) FROM private.lf_component_succession_v1 s),'qualifications',(SELECT jsonb_agg(to_jsonb(q) ORDER BY qualification_id) FROM public.lf_qualification_receipts q WHERE subject_type='FACT_PRODUCER')) value");
    const registered=await registryState();
    const beforeRestore=await history();
    assert.deepEqual(beforeRestore,fixture.d03BeforeHistory);
    await db.exec(fixture.restoreSql);
    assert.equal(await definition(),fixture.d03BeforeDefinition);
    assert.deepEqual(await material(),fixture.d03Before);
    assert.deepEqual(await history(),beforeRestore);
    assert.deepEqual(await registryState(),registered);
    assert.deepEqual(await pins(d03.execution),beforePins);
    assert.equal(await value("SELECT pg_get_functiondef(to_regprocedure($1)) value",[subject]),originalDefinition);
    passed('forward_restoration_preserves_d03_and_registry_history');
    assert.equal(cases.length,10);
    console.log('LF_FACT_PRODUCER_SUCCESSION_PG17_PASS '+JSON.stringify(cases));
    return cases;
  } finally {
    await db.exec('ROLLBACK');
  }
}
