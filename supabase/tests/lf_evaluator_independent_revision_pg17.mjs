import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const creator = 'CREACION_PERFIL_LF';
const j18 = 'MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1';
const subject = `${creator}/${j18}`;
const previousSuite = 'fixture-creator-suite';
const evaluatorSuite = 'fixture-evaluator-suite';
const repo = 'cristhianlujan/claude-persona-lf-patch';

// fixturePath identifies a read-only export containing the existing Creator
// pin functions and operation catalogue, the schema setup from the
// repository's lf_profile_creator_execution_revision_pin_pg17.sql, the live
// qualification receipt table with its three live triggers and lifecycle
// catalogue, and the 13 live Creator suite cases with their live probe.
// Train executions and CI evidence rows built here are fixtures: they are not
// live receipts. The Router authority check is the only stubbed function.
export async function run(pgliteDist, fixturePath) {
  const { PGlite } = await import(pathToFileURL(resolve(pgliteDist, 'index.js')));
  const { pgcrypto } = await import(pathToFileURL(resolve(pgliteDist, 'contrib', 'pgcrypto.js')));
  const fixture = JSON.parse(await readFile(fixturePath, 'utf8'));
  // The Merge Train may retimestamp a migration; resolve it by name.
  const migrationsDir = new URL('../migrations/', import.meta.url);
  const found = (await readdir(migrationsDir)).filter((f) => /^\d{14}_lf_evaluator_independent_revision_v1\.sql$/.test(f));
  assert.equal(found.length, 1, 'exactly one lf_evaluator_independent_revision_v1 migration');
  const migration = await readFile(new URL(found[0], migrationsDir), 'utf8');
  // The handoff consumer rewiring ships in its own Train run (one migration per run).
  const consumersFile = (await readdir(migrationsDir)).find((f) => /^\d{14}_lf_component_handoff_consumers_v1\.sql$/.test(f));
  const consumersMigration = consumersFile ? await readFile(new URL(consumersFile, migrationsDir), 'utf8') : null;
  const db = new PGlite({ extensions: { pgcrypto } });
  const query = (sql, values = []) => db.query(sql, values).then(({ rows }) => rows);
  const value = async (sql, values = []) => (await query(sql, values))[0]?.value ?? null;
  try {
    assert.match(await value("select current_setting('server_version') as value"), /^17\./);
    await db.exec(fixture.setup);
    await db.exec(`
      CREATE SCHEMA private;
      ALTER TABLE public.lf_operation_judges ADD PRIMARY KEY (operation_code,judge_code);
      ALTER TABLE public.lf_test_requirement_bindings
        ADD COLUMN rollback_required boolean DEFAULT false,
        ADD CONSTRAINT lf_test_requirement_bindings_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','PERFIL'));
      ALTER TABLE public.lf_test_suite_runs ALTER COLUMN suite_run_id TYPE uuid USING suite_run_id::uuid,
        ADD COLUMN tests_total integer, ADD COLUMN tests_passed integer, ADD COLUMN tests_failed integer,
        ADD COLUMN tests_blocked integer, ADD COLUMN tests_review_required integer, ADD COLUMN manifest jsonb,
        ADD COLUMN executor_type text, ADD COLUMN commit_sha text;
      ALTER TABLE public.lf_test_suite_cases ADD COLUMN status text, ADD COLUMN metadata jsonb;
      ALTER TABLE public.lf_operation_contracts ALTER COLUMN contract_path DROP NOT NULL;
      CREATE TABLE public.lf_test_runs (suite_run_id uuid, suite_code text, test_code text, status text,
        commit_sha text, actual_output jsonb, evidence_payload jsonb);
      CREATE TABLE public.lf_test_artifacts (suite_run_id uuid,artifact_type text,sha256 text,storage_ref text);
      CREATE TABLE public.lf_operation_effect_guard (execution_id text,effect_scope text,effect_request_sha256 text,state text);
      -- Stub: the live Router revalidation needs the full Router catalogue. A
      -- fixture Train carries an explicit valid/invalid receipt marker instead.
      CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql STABLE AS $$
        SELECT CASE WHEN EXISTS (SELECT 1 FROM public.lf_operation_execution WHERE execution_id=$1 AND manifest->>'router_receipt_fixture'='valid')
          THEN '{"valid":true,"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb
          ELSE '{"valid":false,"code":"ROUTER_AUTHORITY_RECEIPT_MISSING"}'::jsonb END $$;
    `);
    await db.exec(fixture.lifecycle);
    for (const [signature, md5] of Object.entries(fixture.live_md5)) {
      assert.equal(await value('SELECT md5(pg_get_functiondef(to_regprocedure($1))) value', [signature]), md5, `live text of ${signature}`);
    }

    for (const [table, rows] of Object.entries(fixture.tables)) {
      assert.match(table, /^lf_[a-z_]+$/);
      await query(`INSERT INTO public.${table} SELECT * FROM jsonb_populate_recordset(NULL::public.${table},$1::jsonb)`, [JSON.stringify(rows)]);
    }
    const cases = fixture.creator_cases;
    await query(`INSERT INTO public.lf_operation_contracts (operation_code,contract_code,status,allowed,updated_at)
      SELECT operation_code,contract_code,status,allowed,updated_at FROM jsonb_to_recordset($1::jsonb)
        AS c(operation_code text,contract_code text,status text,allowed jsonb,updated_at timestamptz)`, [JSON.stringify(cases.contracts)]);
    await query(`INSERT INTO public.lf_router_action_registry (operation_code,action_code,asset_type,status)
      SELECT operation_code,action_code,asset_type,status FROM jsonb_to_recordset($1::jsonb)
        AS r(operation_code text,action_code text,asset_type text,status text)`, [JSON.stringify(cases.router)]);
    await db.exec(fixture.defs.join('\n'));
    await db.exec('COMMIT');
    if (fixture.reference) {
      const expectedRows = new Map(fixture.reference.rows.map(({ src, k, checksum }) => [`${src}/${k}`, checksum]));
      const actualRows = new Map((await query(fixture.reference.sql)).map(({ src, k, checksum }) => [`${src}/${k}`, checksum]));
      const mismatches = [...new Set([...expectedRows.keys(), ...actualRows.keys()])]
        .filter((key) => expectedRows.get(key) !== actualRows.get(key));
      assert.deepEqual(mismatches, [], 'fixture rows must reproduce the live operation preimage');
    }
    // The deployed database and the local engine can order text differently.
    // The canonical rows are checked above. The operation revision must be
    // unchanged across the migration on this engine.
    const baseline = await value('select lf_operation_revision_sha256_v1($1) value', [creator]);
    assert.match(baseline, /^[a-f0-9]{64}$/);

    const suite = async (code, type, target) => {
      await query('INSERT INTO public.lf_test_suites VALUES ($1)', [code]);
      await query(`INSERT INTO public.lf_test_requirement_bindings (binding_code,suite_code,status,required,
        effective_from,subject_type,subject_code,activation_condition,currentness_mode,min_pass_rate,false_pass_tolerance,independent_review_required)
        VALUES($1,$1,'ACTIVE',true,clock_timestamp(),$2,$3,'{"type":"ALWAYS"}','EXACT_REVISION',1,0,false)`, [code, type, target]);
    };
    // Operation receipts go through the real lifecycle triggers.
    const transition = (id, action) => query(`UPDATE public.lf_qualification_receipts SET lifecycle_state_code=
      lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',lifecycle_state_code,$2),
      qualified_at=CASE WHEN $2='PASS_QUALIFICATION' THEN clock_timestamp() END WHERE qualification_id=$1`, [id, action]);
    const receipt = async (code, type, target, revision, contract) => {
      const runId = await value(`INSERT INTO public.lf_test_suite_runs (suite_run_id,suite_code,status,metadata,tests_total,
        tests_passed,tests_failed,tests_blocked,tests_review_required)
        VALUES (gen_random_uuid(),$1,'PASSED',jsonb_build_object('subject_type',$2::text,'subject_code',$3::text,
          'revision_sha256',$4::text,'contract_sha256',$5::text,'suite_revision_sha256',lf_test_suite_revision_sha256_v1($1)),2,2,0,0,0)
        RETURNING suite_run_id AS value`, [code, type, target, revision, contract]);
      const id = await value(`INSERT INTO public.lf_qualification_receipts (subject_type,subject_code,revision_sha256,
        suite_set_fingerprint,suite_run_ids,classification_fingerprint)
        VALUES ($1,$2,$3,lf_required_test_suite_fingerprint_v1($1,$2),ARRAY[$4::uuid],$5)
        RETURNING qualification_id AS value`, [type, target, revision, runId, contract]);
      assert.equal(await value('SELECT lifecycle_state_code value FROM lf_qualification_receipts WHERE qualification_id=$1', [id]), 'QUAL_UNQUALIFIED');
      await assert.rejects(transition(id, 'PASS_QUALIFICATION'), /LF_LIFECYCLE_ACTION_TRANSITION_NOT_UNIQUE/);
      await transition(id, 'START_QUALIFICATION');
      await transition(id, 'PASS_QUALIFICATION');
      return id;
    };
    const insertCreator = (id) => query(`INSERT INTO public.lf_operation_execution (execution_id,operation_code,target_type,target_code,status,manifest)
        VALUES($1,$2,'PERFIL','PERFIL-FIXTURE-LF','IN_PROGRESS','{}')`, [id, creator]);
    const method = (id, code = j18) => value(`SELECT pass_if#>>'{native_evaluation_method,version}' value FROM public.lf_creator_pinned_judges_v1($1)
      WHERE judge_code=$2`, [id, code]);
    const qualifyCount = () => value("select count(*)::int value from public.lf_qualification_receipts where subject_type='OPERATION'");

    await suite(previousSuite, 'OPERATION', creator);
    const originalQualification = await receipt(previousSuite, 'OPERATION', creator, baseline, null);
    // Real initial-state trigger: a receipt cannot be born qualified.
    await assert.rejects(query(`INSERT INTO public.lf_qualification_receipts (subject_type,subject_code,revision_sha256,lifecycle_state_code,suite_set_fingerprint)
      VALUES ('OPERATION',$1,$2,'QUAL_QUALIFIED','x')`, [creator, baseline]), /LF_LIFECYCLE_INSERT_MUST_START_INITIAL/);

    // Merge Train fixtures. A Train authorizes one action on one exact
    // revision through its classified migration name.
    const head = 'c'.repeat(40);
    await query(`INSERT INTO lf_operation_step_judge_bindings (operation_code,step_order,step_id,judge_code,clean_result_value,status)
      VALUES ('ACTUALIZACION_DB_LF',5,'preflight','FIXTURE_PREFLIGHT','STEP_CLEAN_PASS','ACTIVE_ENFORCEMENT')`);
    let trainSeq = 0;
    const train = async (action, revision, { router = 'valid', repository = repo, type = 'evaluator', targetVersion = null } = {}) => {
      trainSeq += 1;
      const version = targetVersion ?? `2026120900${String(trainSeq).padStart(4, '0')}`;
      const target = `${version}_lf_component_${action.toLowerCase()}_${type}_${revision}`;
      const path = `supabase/migrations/${target}.sql`;
      const id = `EXEC-DB-TRAIN-PR${7000 + trainSeq}-${version}-R${9000 + trainSeq}`;
      const source = String(trainSeq % 10).repeat(64);
      await query(`INSERT INTO lf_operation_execution (execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
        VALUES ($1,'ACTUALIZACION_DB_LF','MIGRATION',$2,$3,$4,'IN_PROGRESS',jsonb_build_object('producer','lf-migration-merge-train',
          'pr',$5::text,'train_run_id',$6::text,'head_sha',$7::text,'router_receipt_fixture',$8::text))`,
      [id, target, repository, path, String(7000 + trainSeq), String(9000 + trainSeq), head, router]);
      await query(`INSERT INTO lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
        VALUES ($1,5,'preflight','STEP_CLEAN_PASS',jsonb_build_object('exact_target',
          jsonb_build_object('target_path',$2::text,'repository',$3::text,'head_sha',$4::text,'source_sha256',$5::text)))`,
      [id, path, repository, head, source]);
      await query("INSERT INTO lf_operation_effect_guard VALUES ($1,$2,$3,'RESERVED')", [id, `MIGRATION:${version}`, source]);
      return id;
    };

    // Functional baseline: the 13 live Creator suite cases through the live probe.
    const probeAll = async () => {
      const out = {};
      for (const c of cases.cases) {
        out[c.test_code] = await value(`SELECT lf_eval_strategy_matrix_probe_v1($1::jsonb,'OPERATION',$2,lf_operation_revision_sha256_v1($2))->'passed' value`,
          [JSON.stringify(c.input_payload), creator]);
      }
      return out;
    };
    const judgesTable = "SELECT jsonb_agg(to_jsonb(j) ORDER BY operation_code, judge_code) value FROM public.lf_operation_judges j";
    const probesBefore = await probeAll();
    const judgesBefore = await value(judgesTable);

    await insertCreator('legacy');
    // Criterion 1 baseline: the full judge set the Creator serves before the migration.
    const judgeSet = (id) => value(`SELECT jsonb_agg(to_jsonb(j) ORDER BY j.judge_code) value FROM public.lf_creator_pinned_judges_v1($1) j`, [id]);
    const legacyBefore = await judgeSet('legacy');
    const j18Functions = "SELECT coalesce(jsonb_agg(oid::regprocedure::text ORDER BY oid::regprocedure::text),'[]') value FROM pg_proc WHERE proname ILIKE '%j18%'";
    const j18FunctionsBefore = await value(j18Functions);
    const invokeBefore = await value("SELECT pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure) value");
    const trustBefore = await value("SELECT pg_get_functiondef('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure) value");
    assert.ok(legacyBefore.length >= 2);
    await db.exec(migration);
    assert.deepEqual(await judgeSet('legacy'), legacyBefore);
    assert.equal(await method('legacy'), 'J18_CONTEXTUAL_REVIEW_V3');
    const probesAfterMigration = await probeAll();

    const [candidate] = await query("SELECT revision_sha256, contract_sha256, contract, implementation FROM private.lf_component_revisions_v1 WHERE implementation->>'version'='J18_CONTEXTUAL_REVIEW_V3_1'");
    const [v3] = await query("SELECT revision_sha256, contract_sha256 FROM private.lf_component_revisions_v1 WHERE implementation->>'version'='J18_CONTEXTUAL_REVIEW_V3'");
    assert.equal(candidate.implementation.version, 'J18_CONTEXTUAL_REVIEW_V3_1');
    assert.deepEqual(candidate.contract, await value("select private.lf_component_contract_v1('EVALUATOR',$1) value", [subject]));
    assert.equal(await value('select lf_operation_revision_sha256_v1($1) value', [creator]), baseline);
    await insertCreator('before-activation');
    assert.equal(await method('before-activation'), 'J18_CONTEXTUAL_REVIEW_V3');

    const activate = (revision, qualification, authority) => value("SELECT private.lf_component_activate_v1('EVALUATOR',$1,$2,$3,$4) AS value",
      [subject, revision, qualification, authority]);
    const qualify = (revision, proof, authority) => value("SELECT private.lf_component_qualify_v1('EVALUATOR',$1,$2,$3,$4) AS value",
      [subject, revision, proof, authority]);
    const revoke = (revision, qualification, authority) => value("SELECT private.lf_component_revoke_v1('EVALUATOR',$1,$2,$3,$4) AS value",
      [subject, revision, qualification, authority]);

    // Criterion 2 (authority): each Train authorizes one action on one exact revision.
    const activateCandidate = await train('ACTIVATE', candidate.revision_sha256);
    await assert.rejects(activate(candidate.revision_sha256, originalQualification, 'legacy'), /LF_COMPONENT_PROMOTION_AUTHORITY_REQUIRED/);
    await assert.rejects(activate(candidate.revision_sha256, originalQualification, await train('ACTIVATE', v3.revision_sha256)), /LF_COMPONENT_PROMOTION_AUTHORITY_REQUIRED/);
    await assert.rejects(activate(candidate.revision_sha256, originalQualification, await train('QUALIFY', candidate.revision_sha256)), /LF_COMPONENT_PROMOTION_AUTHORITY_REQUIRED/);
    await assert.rejects(activate(candidate.revision_sha256, originalQualification, activateCandidate), /LF_COMPONENT_CONTRACT_OR_QUALIFICATION_INVALID/);

    await suite(evaluatorSuite, 'EVALUATOR', subject);
    await query(`INSERT INTO lf_test_suite_cases VALUES
      ($1,'complete-context',1,'CANDIDATO','{"qualification_role":"POSITIVE"}'),
      ($1,'false-positive',2,'CANDIDATO','{"qualification_role":"NEGATIVE"}')`, [evaluatorSuite]);
    const packageProof = async (revision, contract, skip = [], predecessor = null, proofSuite = evaluatorSuite, proofSubject = subject) => {
      const proofHash = 'e'.repeat(64);
      const ref = 'fixture://authorized-ci-run';
      const runId = await value(`INSERT INTO lf_test_suite_runs(suite_run_id,suite_code,status,metadata,manifest,
        executor_type,commit_sha,tests_total,tests_passed,tests_failed,tests_blocked,tests_review_required)
        VALUES (gen_random_uuid(),$1,'PASSED','{"recorder":"lf_record_external_ci_suite_evidence_v1"}',
          jsonb_build_object('exact_case_set',true,'source_ref',$2::text,'external_ci_evidence_sha256',$3::text),
          'GITHUB_ACTIONS_NORMALIZED_CI',$4,$5,$5,0,0,0) RETURNING suite_run_id value`,
        [proofSuite,ref,proofHash,head,await value('SELECT count(*)::int value FROM lf_test_suite_cases WHERE suite_code=$1 AND NOT test_code=ANY($2)', [proofSuite,skip])]);
      await query("INSERT INTO lf_test_artifacts VALUES ($1,'CI_RUN',$2,$3)", [runId,proofHash,ref]);
      await query(`INSERT INTO lf_test_runs SELECT $1::uuid,suite_code,test_code,'PASS',$2,
        jsonb_build_object('subject_code',$3::text,'revision_sha256',$4::text,'contract_sha256',$5::text,
          'suite_revision_sha256',lf_test_suite_revision_sha256_v1(suite_code),
          'predecessor_revision_sha256',$9::text,'compatibility',CASE WHEN $9::text IS NOT NULL THEN 'COMPATIBLE' END),
        jsonb_build_object('external_ci_evidence_sha256',$6::text)
        FROM lf_test_suite_cases WHERE suite_code=$7 AND NOT test_code=ANY($8)`, [runId,head,proofSubject,revision,contract,proofHash,proofSuite,skip,predecessor]);
      return runId;
    };
    const qualifyCandidate = await train('QUALIFY', candidate.revision_sha256);
    await assert.rejects(qualify(candidate.revision_sha256, [], qualifyCandidate), /LF_COMPONENT_QUALIFICATION_PROOF_INVALID/);
    await assert.rejects(qualify(candidate.revision_sha256, [], 'legacy'), /LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED/);
    await assert.rejects(qualify(candidate.revision_sha256, [], activateCandidate), /LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED/);
    await assert.rejects(qualify(candidate.revision_sha256, [], await train('QUALIFY', v3.revision_sha256)), /LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED/);
    await assert.rejects(qualify(candidate.revision_sha256, [], await train('QUALIFY', candidate.revision_sha256, { router: 'invalid' })), /LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED/);
    await assert.rejects(qualify(candidate.revision_sha256, [], await train('QUALIFY', candidate.revision_sha256, { repository: 'other/repo' })), /LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED/);
    await assert.rejects(qualify(candidate.revision_sha256, [], await train('QUALIFY', candidate.revision_sha256, { type: 'skill' })), /LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED/);
    // A run that omits an active case of the suite is not proof, even when it
    // reports every executed test as passed.
    await query(`INSERT INTO lf_test_suite_cases VALUES ($1,'boundary-context',3,'CANDIDATO','{"qualification_role":"NEGATIVE"}')`, [evaluatorSuite]);
    await assert.rejects(qualify(candidate.revision_sha256,
      [await packageProof(candidate.revision_sha256,candidate.contract_sha256,['boundary-context'])], qualifyCandidate), /LF_COMPONENT_QUALIFICATION_PROOF_INVALID/);
    const candidateProof = await packageProof(candidate.revision_sha256,candidate.contract_sha256);
    const candidateQualification = await qualify(candidate.revision_sha256,[candidateProof], qualifyCandidate);
    assert.equal(await value('SELECT lifecycle_state_code value FROM lf_qualification_receipts WHERE qualification_id=$1', [candidateQualification]), 'QUAL_QUALIFIED');
    // Single use, and no write to a component receipt outside the functions.
    await assert.rejects(qualify(candidate.revision_sha256,[candidateProof], qualifyCandidate), /LF_COMPONENT_QUALIFICATION_STAGE_INVALID/);
    await assert.rejects(query(`INSERT INTO lf_qualification_receipts (subject_type,subject_code,revision_sha256,classification_fingerprint,suite_set_fingerprint,
      suite_run_ids,qualification_authority) VALUES ('EVALUATOR',$1,$2,$3,'x',ARRAY[$4::uuid],'LF_COMPONENT_QUALIFICATION_V1')`,
    [subject, candidate.revision_sha256, candidate.contract_sha256, candidateProof]), /LF_COMPONENT_QUALIFICATION_STAGE_INVALID/);
    await assert.rejects(query("UPDATE lf_qualification_receipts SET subject_ref='x' WHERE qualification_id=$1", [candidateQualification]), /LF_COMPONENT_QUALIFICATION_IMMUTABLE_BINDING/);
    await assert.rejects(query("UPDATE lf_qualification_receipts SET invalidated_at=clock_timestamp(),updated_by_execution_id='legacy' WHERE qualification_id=$1", [candidateQualification]), /LF_COMPONENT_REVOCATION_AUTHORITY_REQUIRED/);
    await assert.rejects(query("UPDATE lf_qualification_receipts SET lifecycle_state_code='QUAL_STALE' WHERE qualification_id=$1", [candidateQualification]), /LF_COMPONENT_QUALIFICATION_TRANSITION_UNAUTHORIZED/);
    await assert.rejects(query('DELETE FROM lf_qualification_receipts WHERE qualification_id=$1', [candidateQualification]), /LF_COMPONENT_QUALIFICATION_DELETE_FORBIDDEN/);
    await insertCreator('qualified-only');
    assert.equal(await method('qualified-only'), 'J18_CONTEXTUAL_REVIEW_V3');
    await assert.rejects(query(`INSERT INTO private.lf_component_activations_v1 (component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
      VALUES ('EVALUATOR',$1,$2,$3,$4,'legacy')`, [subject, creator, candidate.revision_sha256, candidateQualification]), /LF_COMPONENT_PROMOTION_AUTHORITY_REQUIRED/);
    assert.ok(await activate(candidate.revision_sha256, candidateQualification, activateCandidate));
    await assert.rejects(activate(candidate.revision_sha256, candidateQualification, activateCandidate), /lf_component_activations_v1_promotion_execution_id_key/);
    await insertCreator('new');
    assert.equal(await method('new'), 'J18_CONTEXTUAL_REVIEW_V3_1');
    assert.equal(await method('legacy'), 'J18_CONTEXTUAL_REVIEW_V3');
    assert.equal(await method('before-activation'), 'J18_CONTEXTUAL_REVIEW_V3');
    assert.equal(await method('qualified-only'), 'J18_CONTEXTUAL_REVIEW_V3');
    assert.equal(await qualifyCount(), 1);
    assert.equal(await value("select lf_qualification_current_v1('OPERATION',$1,$2) value", [creator, baseline]), true);
    const probesAfterActivation = await probeAll();
    assert.deepEqual(probesAfterActivation, probesBefore);
    const servedVersion = await method('new');
    const unchangedOperation = await value('SELECT lf_operation_revision_sha256_v1($1) value', [creator]);
    assert.equal(unchangedOperation, baseline);

    // Export observed qualification cases from the actual engine. The real
    // receipt is produced by the governed Train from the exact CI job.
    await query('BEGIN');
    let incompatible;
    try {
      await query(`UPDATE public.lf_operation_step_judge_bindings
        SET required_evidence_keys=required_evidence_keys||'"fixture_qualification_probe"'::jsonb
        WHERE operation_code=$1 AND judge_code=$2 AND step_id='evals_depth_validation'`, [creator,j18]);
      incompatible = await value("SELECT private.lf_component_compatibility_v1('EVALUATOR',$1,$2) value",
        [subject,candidate.revision_sha256]);
      assert.equal(incompatible.compatible, false);
      assert.deepEqual(incompatible.affected_consumers, ['evals_depth_validation']);
    } finally {
      await query('ROLLBACK');
    }
    const componentEvidence = {
      schema_version: 'LF_COMPONENT_QUALIFICATION_CASES_V1',
      subject_code: subject,
      revision_sha256: candidate.revision_sha256,
      contract_sha256: candidate.contract_sha256,
      server_version: await value("SELECT current_setting('server_version') value"),
      cases: [
        { test_code: 'LF-EVALUATOR-CONTRACT-COMPATIBLE', status: 'PASS',
          observed: { served_version: servedVersion, operation_revision_unchanged: unchangedOperation === baseline,
            creator_receipts: await qualifyCount(), same_contract: candidate.contract_sha256 === v3.contract_sha256,
            unchanged_creator_probes: Object.keys(probesAfterActivation).length } },
        { test_code: 'LF-EVALUATOR-CONTRACT-INCOMPATIBLE', status: 'PASS',
          observed: { compatible: incompatible.compatible, affected_consumers: incompatible.affected_consumers } },
      ],
    };

    const nextRevision = await value(`INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
      SELECT component_type,component_code,contract,jsonb_set(implementation,'{version}','"J18_FIXTURE_LATER"')
      FROM private.lf_component_revisions_v1 WHERE revision_sha256=$1 RETURNING revision_sha256 value`, [candidate.revision_sha256]);
    const activateNext = await train('ACTIVATE', nextRevision);
    await assert.rejects(activate(nextRevision, candidateQualification, activateNext), /LF_COMPONENT_CONTRACT_OR_QUALIFICATION_INVALID/);
    const qualifyNext = await train('QUALIFY', nextRevision);
    await assert.rejects(qualify(nextRevision,[candidateProof], qualifyNext), /LF_COMPONENT_QUALIFICATION_PROOF_INVALID/);
    const laterQualification = await qualify(nextRevision,[await packageProof(nextRevision,candidate.contract_sha256)], qualifyNext);
    await activate(nextRevision, laterQualification, activateNext);
    await insertCreator('later');
    assert.equal(await method('new'), 'J18_CONTEXTUAL_REVIEW_V3_1');
    assert.equal(await method('later'), 'J18_FIXTURE_LATER');

    // A judge-only contract change keeps the pinned execution on its revision.
    // A binding change alters the Creator structure, so the pre-existing
    // structure guard of lf_creator_pinned_context_v1 still cuts it (unchanged).
    const reactivateNext = await train('ACTIVATE', nextRevision);
    for (const [table, delta, restore, pinnedMethod] of [
      ['lf_operation_judges', "pass_if=jsonb_set(pass_if,'{pass_minimum}',(pass_if->'pass_minimum')||'\"pilot_extra\"'::jsonb)", "pass_if=jsonb_set(pass_if,'{pass_minimum}',(pass_if->'pass_minimum')-'pilot_extra')", 'J18_FIXTURE_LATER'],
      ['lf_operation_step_judge_bindings', "required_evidence_keys=required_evidence_keys||'\"pilot_extra\"'::jsonb", "required_evidence_keys=required_evidence_keys-'pilot_extra'", null],
    ]) {
      await query(`UPDATE public.${table} SET ${delta} WHERE operation_code=$1 AND judge_code=$2`, [creator,j18]);
      assert.notDeepEqual(await value("select private.lf_component_contract_v1('EVALUATOR',$1) value", [subject]), candidate.contract);
      assert.deepEqual((await value("select private.lf_component_compatibility_v1('EVALUATOR',$1,$2) value", [subject,nextRevision])).affected_consumers,
        ['evals_depth_validation']);
      await assert.rejects(activate(nextRevision, laterQualification, reactivateNext), /LF_COMPONENT_CONTRACT_INCOMPATIBLE/);
      // Continuity: a pinned execution keeps its revision across contract drift,
      // while a new execution would not pin the drifted activation.
      assert.equal(await method('later'), pinnedMethod);
      assert.deepEqual(await value("select private.lf_component_capture_pins_v1('EVALUATOR',$1,(public.lf_creator_current_revision_material_v1()->'revision_payload'->'judges')) value", [creator]), {});
      await query(`UPDATE public.${table} SET ${restore} WHERE operation_code=$1 AND judge_code=$2`, [creator,j18]);
    }
    assert.equal(await method('later'), 'J18_FIXTURE_LATER');

    // Revocation: governed, exact and irreversible. It cuts pinned executions;
    // new executions use the method of their own qualified operation revision.
    await assert.rejects(revoke(nextRevision, laterQualification, 'legacy'), /LF_COMPONENT_REVOCATION_AUTHORITY_REQUIRED/);
    await assert.rejects(revoke(nextRevision, laterQualification, await train('REVOKE', candidate.revision_sha256)), /LF_COMPONENT_REVOCATION_AUTHORITY_REQUIRED/);
    const revokeNext = await train('REVOKE', nextRevision);
    await assert.rejects(revoke(nextRevision, candidateQualification, revokeNext), /LF_COMPONENT_REVOCATION_TARGET_INVALID/);
    await revoke(nextRevision, laterQualification, revokeNext);
    assert.equal(await value('SELECT lifecycle_state_code value FROM lf_qualification_receipts WHERE qualification_id=$1', [laterQualification]), 'QUAL_STALE');
    await assert.rejects(query("UPDATE lf_qualification_receipts SET invalidated_at=NULL WHERE qualification_id=$1", [laterQualification]), /LF_COMPONENT_REVOCATION_IRREVERSIBLE/);
    assert.deepEqual(await value("select private.lf_component_capture_pins_v1('EVALUATOR',$1,(public.lf_creator_current_revision_material_v1()->'revision_payload'->'judges')) value", [creator]), {});
    await insertCreator('revoked');
    assert.equal(await method('revoked'), 'J18_CONTEXTUAL_REVIEW_V3');
    assert.equal(await method('later'), null);
    assert.equal(await method('new'), 'J18_CONTEXTUAL_REVIEW_V3_1');
    assert.equal(await method('legacy'), 'J18_CONTEXTUAL_REVIEW_V3');

    const siblingDiff = await value(`SELECT count(*)::int value FROM (
      (SELECT to_jsonb(j) FROM public.lf_creator_pinned_judges_v1('legacy') j WHERE judge_code<>$1)
      EXCEPT (SELECT to_jsonb(j) FROM public.lf_creator_pinned_judges_v1('new') j WHERE judge_code<>$1)
    ) d`, [j18]);
    assert.equal(siblingDiff, 0);

    // Generic registry admission: implementation validated by the type, contract
    // frozen against the live component, unknown types refused.
    await assert.rejects(query(`INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
      SELECT component_type,component_code,contract,'{"version":"X"}' FROM private.lf_component_revisions_v1 WHERE revision_sha256=$1`, [candidate.revision_sha256]), /LF_COMPONENT_IMPLEMENTATION_INVALID/);
    await assert.rejects(query(`INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
      SELECT component_type,component_code,contract||'{"extra":1}',implementation FROM private.lf_component_revisions_v1 WHERE revision_sha256=$1`, [candidate.revision_sha256]), /LF_COMPONENT_CONTRACT_NOT_LIVE/);
    await assert.rejects(query(`INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
      VALUES ('SKILL','X','{}','{}')`), /LF_COMPONENT_TYPE_UNKNOWN/);
    // Static dispatch: a registered type not compiled into the dispatchers fails closed.
    await db.exec('BEGIN');
    await query(`INSERT INTO private.lf_component_types_v1 SELECT 'X_UNBOUND', qualification_subject_type, contract_resolver,
      implementation_validator, consumer_scope_resolver, pin_adapter FROM private.lf_component_types_v1 WHERE component_type='EVALUATOR'`);
    await assert.rejects(query("SELECT private.lf_component_contract_v1('X_UNBOUND','X') value"), /LF_COMPONENT_DISPATCH_UNBOUND/);
    await db.exec('ROLLBACK');
    assert.equal(await value("SELECT count(*)::int value FROM private.lf_component_types_v1"), 1);
    // Criterion 8: no J18-specific function is added by the pilot.
    assert.deepEqual(await value(j18Functions), j18FunctionsBefore);

    // Criterion 1: V3 as a registry revision, qualified and activated under its
    // own Train authority (governed rollback), serves exactly the V3 set.
    const v3Qualification = await qualify(v3.revision_sha256,[await packageProof(v3.revision_sha256,v3.contract_sha256)], await train('QUALIFY', v3.revision_sha256));
    await activate(v3.revision_sha256, v3Qualification, await train('ACTIVATE', v3.revision_sha256));
    await insertCreator('rollback-v3');
    assert.deepEqual(await judgeSet('rollback-v3'), legacyBefore);
    assert.deepEqual(await judgeSet('legacy'), legacyBefore);
    assert.equal(await method('new'), 'J18_CONTEXTUAL_REVIEW_V3_1');
    assert.equal(await method('revoked'), 'J18_CONTEXTUAL_REVIEW_V3');
    const probesAfterReturn = await probeAll();

    // Criterion 5 (functional): the 13 live Creator suite cases give the same
    // result before the migration, after it, with V3_1 active and after the
    // governed return to V3. The deterministic recorder reads lf_operation_judges,
    // which the registry never changes.
    assert.deepEqual(probesAfterMigration, probesBefore);
    assert.deepEqual(probesAfterActivation, probesBefore);
    assert.deepEqual(probesAfterReturn, probesBefore);
    assert.deepEqual(await value(judgesTable), judgesBefore);
    const reproduced = Object.keys(probesBefore).filter((k) => probesBefore[k] === cases.live_results[k]);
    for (const k of ['P01', 'P02', 'P03', 'P04', 'P05', 'P11', 'P12', 'P13']) assert.ok(reproduced.includes(k), `live result of ${k}`);

    // Criterion 7: shared mechanisms keep their behaviour.
    assert.equal(await value('select lf_operation_revision_sha256_v1($1) value', [creator]), baseline);
    assert.equal(await value("select lf_qualification_current_v1('OPERATION',$1,$2) value", [creator, baseline]), true);
    assert.equal(await qualifyCount(), 1);
    await assert.rejects(query("INSERT INTO lf_qualification_receipts(subject_type,subject_code,revision_sha256,suite_set_fingerprint) VALUES ('SKILL','X',$1,'x')", ['f'.repeat(64)]), /subject_type_check/);
    await assert.rejects(query(`INSERT INTO lf_test_requirement_bindings (binding_code,suite_code,status,required,effective_from,subject_type,subject_code,
      activation_condition,currentness_mode,min_pass_rate,false_pass_tolerance,independent_review_required)
      VALUES ('LAX',$1,'ACTIVE',true,clock_timestamp(),'EVALUATOR',$2,'{"type":"ALWAYS"}','EXACT_REVISION',0.9,0,false)`, [evaluatorSuite, subject]), /lf_evaluator_requirement_exact_v1/);
    await suite('fixture-strategy-suite', 'STRATEGY', '*');
    assert.equal(await value("select lf_required_test_suite_fingerprint_v1('OPERATION',$1) value", [creator]),
      await value("select q.suite_set_fingerprint value from lf_qualification_receipts q where qualification_id=$1", [originalQualification]));
    await query("INSERT INTO lf_operation_execution(execution_id,operation_code,target_type,status,manifest) VALUES ('OTHER','OTHER_LF','SKILL','IN_PROGRESS','{}')");
    assert.equal(await value("SELECT count(*)::int value FROM lf_creator_execution_revision_pin_v1 WHERE execution_id='OTHER'"), 0);

    // L3 (separate Train run): the Router handoff target is data in the
    // registry. The skill invoker changes only at its anchors and its decision
    // equals the live J18 predicate on every handoff shape. The trust validator
    // is not touched.
    if (consumersMigration) {
    await db.exec(consumersMigration);
    const invokeAfter = await value("SELECT pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure) value");
    assert.equal(invokeAfter, invokeBefore.replaceAll('public.lf_j18_scope_requested_v1(', 'private.lf_component_handoff_requested_v1('));
    assert.ok(!invokeAfter.includes('lf_j18_'));
    assert.equal(await value("SELECT pg_get_functiondef('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure) value"), trustBefore);
    const handoffs = [];
    for (const business of ['LF', 'SALY', null]) for (const channel of ['PROGRAMACION', 'OPERACION']) {
      for (const [type, hint] of [
        ['COMPONENTE', j18], ['COMPONENTE', ` ${j18}`], ['COMPONENTE', j18.toLowerCase()], ['COMPONENTE', 'MINI_JUDGE_CREACION_PERFIL_INIT_EXECUTION'],
        ['JUDGE', 'juez 18 del profile creator'], ['JUDGE', '  Juez   18 del Profile Creator  '], ['JUDGE', 'JUEZ NÚMERO 18 DEL PROFILE CREATOR DE LF'],
        ['JUDGE', 'juez 17 del profile creator'], ['JUDGE', j18], ['SKILL', 'juez 18 del profile creator'], [null, null],
      ]) handoffs.push({ business, channel, scope: { target_type: type, target_hint: hint } });
    }
    handoffs.push(null, {}, { business: 'LF', channel: 'PROGRAMACION' });
    const mismatches = [];
    for (const h of handoffs) {
      const [row] = await query('SELECT public.lf_j18_scope_requested_v1($1::jsonb) legacy, private.lf_component_handoff_requested_v1($1::jsonb) generic', [JSON.stringify(h)]);
      if (row.legacy !== row.generic) mismatches.push(h);
    }
    assert.deepEqual(mismatches, []);
    assert.equal(await value("SELECT has_function_privilege('service_role','public.lf_skill_invoke_v1(text,text,jsonb)','EXECUTE') value"), true);
    } else {
      assert.equal(await value("SELECT pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure) value"), invokeBefore);
      assert.equal(await value("SELECT pg_get_functiondef('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure) value"), trustBefore);
    }

    // The return path never selects an expressly revoked revision, even when it
    // is the Creator's own base (V3): new executions fail closed, executions
    // that serve that base are cut, and only an authorized activation of a
    // revision that is not revoked reopens the component.
    assert.equal(await value("select private.lf_component_revision_revoked_v1('EVALUATOR',$1,$2) value", [subject, nextRevision]), true);
    assert.equal(await value("select private.lf_component_revision_revoked_v1('EVALUATOR',$1,$2) value", [subject, v3.revision_sha256]), false);
    await revoke(v3.revision_sha256, v3Qualification, await train('REVOKE', v3.revision_sha256));
    assert.equal(await value("select private.lf_component_revision_revoked_v1('EVALUATOR',$1,$2) value", [subject, v3.revision_sha256]), true);
    await assert.rejects(insertCreator('after-base-revoked'), /LF_COMPONENT_BASE_REVISION_REVOKED/);
    assert.equal(await value("SELECT count(*)::int value FROM lf_operation_execution WHERE execution_id='after-base-revoked'"), 0);
    for (const id of ['rollback-v3', 'revoked', 'legacy', 'before-activation', 'qualified-only']) assert.equal(await method(id), null, id);
    assert.equal(await method('new'), 'J18_CONTEXTUAL_REVIEW_V3_1');
    // Requalifying the revoked base without activating it keeps new executions
    // blocked; only a governed activation of that requalification reopens it.
    const v3Requalification = await qualify(v3.revision_sha256,[await packageProof(v3.revision_sha256,v3.contract_sha256)], await train('QUALIFY', v3.revision_sha256));
    assert.equal(await value("select private.lf_component_revision_revoked_v1('EVALUATOR',$1,$2) value", [subject, v3.revision_sha256]), true);
    await assert.rejects(insertCreator('after-requalify'), /LF_COMPONENT_BASE_REVISION_REVOKED/);
    assert.equal(await value("SELECT count(*)::int value FROM lf_operation_execution WHERE execution_id='after-requalify'"), 0);
    for (const id of ['rollback-v3', 'revoked', 'legacy', 'before-activation', 'qualified-only']) assert.equal(await method(id), null, id);
    await assert.rejects(activate(v3.revision_sha256, v3Qualification, await train('ACTIVATE', v3.revision_sha256)), /LF_COMPONENT/);
    await activate(v3.revision_sha256, v3Requalification, await train('ACTIVATE', v3.revision_sha256));
    assert.equal(await value("select private.lf_component_revision_revoked_v1('EVALUATOR',$1,$2) value", [subject, v3.revision_sha256]), false);
    await insertCreator('after-requalify');
    assert.equal(await method('after-requalify'), 'J18_CONTEXTUAL_REVIEW_V3');
    // Reopening with V3_1 (not revoked) also works through a governed activation.
    await activate(candidate.revision_sha256, candidateQualification, await train('ACTIVATE', candidate.revision_sha256));
    await insertCreator('after-base-revoked');
    assert.equal(await method('after-base-revoked'), 'J18_CONTEXTUAL_REVIEW_V3_1');

    assert.equal(await value("SELECT has_function_privilege('service_role','private.lf_component_activate_v1(text,text,text,uuid,text)','EXECUTE') value"), false);
    assert.equal(await value("SELECT has_function_privilege('service_role','private.lf_component_revoke_v1(text,text,text,uuid,text)','EXECUTE') value"), false);
    assert.equal(await value("SELECT has_table_privilege('service_role','private.lf_component_activations_v1','INSERT') value"), false);
    await assert.rejects(query('DELETE FROM private.lf_component_activations_v1'), /LF_COMPONENT_HISTORY_IMMUTABLE/);
    // L09 uses the same isolated carrier, real registry triggers and qualification path.
    const evolutionFiles=(await readdir(migrationsDir)).filter(f=>/^\d{14}_lf_component_revision_succession_v1\.sql$/.test(f));
    if (evolutionFiles.length) {
      assert.equal(evolutionFiles.length,1);
      const originalRevisions=await value("SELECT jsonb_agg(to_jsonb(r) ORDER BY revision_sha256) value FROM private.lf_component_revisions_v1 r");
      await db.exec(await readFile(new URL(evolutionFiles[0],migrationsDir),'utf8'));
      assert.deepEqual(await value("SELECT jsonb_agg(to_jsonb(r) ORDER BY revision_sha256) value FROM private.lf_component_revisions_v1 r"),originalRevisions);
      const a1=await value("SELECT max(activation_id) value FROM private.lf_component_activations_v1 WHERE revision_sha256=$1",[candidate.revision_sha256]);
      const payload=await value("SELECT public.lf_creator_current_revision_material_v1()->'revision_payload'->'judges' value");
      const originalPayload=JSON.stringify(payload);
      const originalMinimum=payload.find(j=>j.judge_code===j18).pass_if.pass_minimum;
      assert.ok(Array.isArray(originalMinimum));
      assert.ok(!originalMinimum.includes('l09_major_fixture'));
      const resolveMethod=async (id,basePayload=payload)=> {
        const resolved=await value("SELECT private.lf_component_resolve_pins_v1('EVALUATOR',$1::jsonb,jsonb_build_object($2::text,$3::bigint)) value",[JSON.stringify(basePayload),subject,id]);
        return resolved?.find(j=>j.judge_code===j18)?.pass_if?.native_evaluation_method?.version ?? null;
      };
      const makeRevision=async(version)=>value(`INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
        VALUES('EVALUATOR',$1,private.lf_component_contract_v1('EVALUATOR',$1),jsonb_set($2::jsonb,'{version}',to_jsonb($3::text)))
        RETURNING revision_sha256 value`,[subject,JSON.stringify(candidate.implementation),version]);
      const publish=async (revision,predecessor=null)=>{
        const contract=await value("SELECT contract_sha256 value FROM private.lf_component_revisions_v1 WHERE revision_sha256=$1",[revision]);
        const qualification=await qualify(revision,[await packageProof(revision,contract,[],predecessor)],await train('QUALIFY',revision));
        const activation=await activate(revision,qualification,await train('ACTIVATE',revision));
        return {activation,qualification};
      };
      const link=(a,b,d)=>query("INSERT INTO private.lf_component_succession_v1 VALUES($1,$2,$3)",[a,b,d]);
      const minor=await makeRevision('L09_FIXTURE_V1_1');
      const a11=await publish(minor,candidate.revision_sha256);
      assert.equal(await resolveMethod(a1),'J18_CONTEXTUAL_REVIEW_V3_1');
      await link(a1,a11.activation,'COMPATIBLE');
      assert.equal(await resolveMethod(a1),'L09_FIXTURE_V1_1');
      const minor2=await makeRevision('L09_FIXTURE_V1_2');
      const a12=await publish(minor2,minor);
      await link(a11.activation,a12.activation,'COMPATIBLE');
      assert.equal(await resolveMethod(a1),'L09_FIXTURE_V1_2');
      const unknown=await makeRevision('L09_FIXTURE_UNKNOWN');
      const au=await publish(unknown);
      await assert.rejects(link(a12.activation,au.activation,'COMPATIBLE'),/LF_COMPONENT_SUCCESSION_UNDETERMINED/);
      assert.equal(await resolveMethod(a1),'L09_FIXTURE_V1_2');
      await query("UPDATE public.lf_operation_judges SET pass_if=jsonb_set(pass_if,'{pass_minimum}',(pass_if->'pass_minimum')||'\"l09_major_fixture\"'::jsonb) WHERE operation_code=$1 AND judge_code=$2",[creator,j18]);
      const major=await makeRevision('L09_FIXTURE_V2');
      const a2=await publish(major,minor2);
      await assert.rejects(link(a12.activation,a2.activation,'COMPATIBLE'),/LF_COMPONENT_SUCCESSION_INCOMPATIBLE/);
      await link(a12.activation,a2.activation,'INCOMPATIBLE');
      assert.equal(await resolveMethod(a1),'L09_FIXTURE_V1_2');
      const majorPayload=await value("SELECT public.lf_creator_current_revision_material_v1()->'revision_payload'->'judges' value");
      assert.ok(majorPayload.find(j=>j.judge_code===j18).pass_if.pass_minimum.includes('l09_major_fixture'));
      assert.equal(await resolveMethod(a2.activation,majorPayload),'L09_FIXTURE_V2');
      // A newly required criterion must never leak into an old pinned consumer.
      const retained=await value("SELECT private.lf_component_resolve_pins_v1('EVALUATOR',$1::jsonb,jsonb_build_object($2::text,$3::bigint)) value",
        [originalPayload,subject,a1]);
      assert.deepEqual(retained.find(j=>j.judge_code===j18).pass_if.pass_minimum,originalMinimum);
      assert.ok(!retained.find(j=>j.judge_code===j18).pass_if.pass_minimum.includes('l09_major_fixture'));
      assert.equal(JSON.stringify(payload),originalPayload);
      await assert.rejects(query("DELETE FROM private.lf_component_succession_v1"),/LF_COMPONENT_HISTORY_IMMUTABLE/);
      assert.equal(await value("SELECT has_table_privilege('service_role','private.lf_component_succession_v1','INSERT') value"),false);
      await revoke(minor2,a12.qualification,await train('REVOKE',minor2));
      assert.equal(await resolveMethod(a1),'L09_FIXTURE_V1_1');
      console.log('LF_COMPONENT_SUCCESSION_PG17_PASS minor_chain major_coexistence undetermined incompatible immutable revoked_fallback fixture_only=true');
    }
    // L08.2 uses this same isolated registry and qualification carrier.
    const factFiles=(await readdir(migrationsDir)).filter(f=>/^\d{14}_lf_component_fact_producer_base_v1\.sql$/.test(f));
    if (factFiles.length) {
      assert.equal(factFiles.length,1);
      const source=async suffix=>{
        const found=(await readdir(migrationsDir)).filter(f=>f.endsWith(suffix));
        assert.equal(found.length,1,suffix);
        return readFile(new URL(found[0],migrationsDir),'utf8');
      };
      await db.exec(await readFile(new URL('./fixtures/lf_fact_producer_registry_pg17.sql',import.meta.url),'utf8'));
      // Registry DDL evolves through the canonical migration, not a copied table.
      // The original registry and handoff are already installed by this carrier.
      const archive=await source('_lf_operation_revision_material_v1.sql');
      const ddlStart='ALTER TABLE private.lf_component_types_v1';
      const ddlEnd='CREATE OR REPLACE FUNCTION private.lf_component_type_bound_v1(';
      assert.equal(archive.split(ddlStart).length,2);
      assert.equal(archive.split(ddlEnd).length,2);
      await db.exec(archive.slice(archive.indexOf(ddlStart),archive.indexOf(ddlEnd)));
      assert.equal(await value("SELECT execution_supported value FROM private.lf_component_types_v1 WHERE component_type='EVALUATOR'"),true);
      assert.equal(await value("SELECT execution_supported value FROM private.lf_component_types_v1 WHERE component_type='OPERATION'"),false);
      const producer=await source('_lf_harness_continuity_producer_readback_v1.sql');
      const start='CREATE OR REPLACE FUNCTION public.lf_execution_facts_v1(';
      assert.equal(producer.split(start).length,2);
      const body=producer.slice(producer.indexOf(start));
      const end='END $fn$;';
      assert.equal(body.split(end).length,2);
      await db.exec(body.slice(0,body.indexOf(end)+end.length));
      const d03=await source('_lf_harness_d03_generic_materializer_v1.sql');
      const parts=d03.split('$d03_definition$');
      assert.equal(parts.length,3);
      // Execute exact published D03 definition; Train preflight is not replayed
      // in the component fixture. Its real migration is covered separately.
      await db.exec(parts[1].trim());
      await db.exec('REVOKE ALL ON FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role');
      await db.exec(await readFile(new URL('./fixtures/lf_fact_producer_d03_occurrence_pg17.sql',import.meta.url),'utf8'));
      const d03Input={execution:'fact-fixture-unknown',step:'init_execution',event:'ADMIT',preparedSha:await value("SELECT receipt_sha256 value FROM private.lf_execution_transition_receipts_v1 WHERE execution_id='fact-fixture-unknown'"),output:'HARNESS_FACTS'};
      const d03Signature='private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)';
      const d03BeforeDefinition=await value("SELECT pg_get_functiondef(to_regprocedure($1)) value",[d03Signature]);
      const d03Before=await value("SELECT private.lf_harness_prepare_fact_material_candidate_v1($1,$2,$3,$4,$5) value",[d03Input.execution,d03Input.step,d03Input.event,d03Input.preparedSha,d03Input.output]);
      assert.equal(d03Before.state,'MATERIAL_PREPARED',JSON.stringify(d03Before));
      const d03BeforeHistory=await value("SELECT jsonb_build_object('executions',(SELECT jsonb_agg(to_jsonb(e) ORDER BY execution_id) FROM public.lf_operation_execution e WHERE execution_id=$1),'pins',(SELECT jsonb_agg(to_jsonb(p) ORDER BY seq) FROM private.lf_execution_pins_v1 p WHERE execution_id=$1),'receipts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY receipt_sha256) FROM private.lf_execution_transition_receipts_v1 r WHERE execution_id=$1)) value",[d03Input.execution]);
      await db.exec(await readFile(new URL(factFiles[0],migrationsDir),'utf8'));
      assert.equal(await value("SELECT count(*)::int value FROM private.lf_component_activations_v1 WHERE component_type='FACT_PRODUCER'"),0);
      assert.equal(await value("SELECT pg_get_functiondef(to_regprocedure($1)) value",[d03Signature]),d03BeforeDefinition);
      assert.deepEqual(await value("SELECT private.lf_harness_prepare_fact_material_candidate_v1($1,$2,$3,$4,$5) value",[d03Input.execution,d03Input.step,d03Input.event,d03Input.preparedSha,d03Input.output]),d03Before);
      assert.deepEqual(await value("SELECT jsonb_build_object('executions',(SELECT jsonb_agg(to_jsonb(e) ORDER BY execution_id) FROM public.lf_operation_execution e WHERE execution_id=$1),'pins',(SELECT jsonb_agg(to_jsonb(p) ORDER BY seq) FROM private.lf_execution_pins_v1 p WHERE execution_id=$1),'receipts',(SELECT jsonb_agg(to_jsonb(r) ORDER BY receipt_sha256) FROM private.lf_execution_transition_receipts_v1 r WHERE execution_id=$1)) value",[d03Input.execution]),d03BeforeHistory);
      const factSubject='public.lf_execution_facts_v1(text,text)';
      const factSuite='fixture-fact-producer-suite';
      await suite(factSuite,'FACT_PRODUCER',factSubject);
      await query("INSERT INTO lf_test_suite_cases VALUES ($1,'positive',1,'CANDIDATO','{\"qualification_role\":\"POSITIVE\"}'),($1,'negative',2,'CANDIDATO','{\"qualification_role\":\"NEGATIVE\"}')",[factSuite]);
      const revisions=await query("SELECT revision_sha256,contract_sha256,implementation FROM private.lf_component_revisions_v1 WHERE component_type='FACT_PRODUCER' AND component_code=$1",[factSubject]);
      const base=revisions.find(r=>r.implementation.entrypoint===factSubject);
      const minor=revisions.find(r=>r.implementation.entrypoint==='private.lf_execution_facts_minor_v1(text,text)');
      assert.ok(base && minor);
      const prepare=async (r,prev=null)=>{
        const proof=await packageProof(r.revision_sha256,r.contract_sha256,[],prev,factSuite,factSubject);
        const authority=await train('QUALIFY',r.revision_sha256,{type:'fact_producer'});
        const qualification=await value("SELECT private.lf_component_qualify_v1('FACT_PRODUCER',$1,$2,ARRAY[$3::uuid],$4) value",[factSubject,r.revision_sha256,proof,authority]);
        return {qualification,train:await train('ACTIVATE',r.revision_sha256,{type:'fact_producer'})};
      };
      const b=await prepare(base), m=await prepare(minor,base.revision_sha256);
      const {run:runFacts}=await import('./lf_fact_producer_succession_pg17.mjs');
      const cutoverSql=await source('_lf_component_fact_producer_d03_consume_v1.sql');
      const restoreSql=await readFile(new URL('./fixtures/lf_fact_producer_d03_rollback_pg17.sql',import.meta.url),'utf8');
      const results=await runFacts(db,{fixture_only:true,knownExecution:'fact-fixture-known',unknownExecution:'fact-fixture-unknown',stage:'E1',expectedTerminal:true,baseQualification:b.qualification,minorQualification:m.qualification,baseTrain:b.train,minorTrain:m.train,prepareMajor:prepare,d03:d03Input,d03Before,d03BeforeDefinition,d03BeforeHistory,cutoverSql,restoreSql});
      assert.equal(results.length,10);
      // Exact published base identity, from the production registry readback.
      // Never promote the fixture qualification ID or its synthetic Train.
      assert.equal(base.revision_sha256,'7bf901951bb0e7dd05a4012d8c20bc344587ad746168673ea9c0a13f53b304eb');
      assert.equal(base.contract_sha256,'1af5357de81db764570f7eb9df39133c5cf1fc42f848266efccb2bfa52ad59f4');
      assert.equal(base.implementation.definition_sha256,'84bb02cb2ece8da259bd7018474b74010bde1006b3b42e24c11dd2bf7503d52b');
      const baseCases=['registration_without_activation_preserves_d03','unqualified_or_wrong_digest_denied','qualified_base_exact_parity'];
      assert.ok(baseCases.every(code=>results.includes(code)));
      console.log('LF_FACT_PRODUCER_BASE_QUALIFICATION_CASES_V1='+JSON.stringify({
        schema_version:'LF_FACT_PRODUCER_BASE_QUALIFICATION_CASES_V1',
        subject_type:'FACT_PRODUCER',subject_code:factSubject,
        revision_sha256:base.revision_sha256,contract_sha256:base.contract_sha256,
        definition_sha256:base.implementation.definition_sha256,
        server_version:await value("SELECT current_setting('server_version') value"),
        cases:baseCases.map(test_code=>({test_code,status:'PASS',observed:{asserted_case:test_code}}))
      }));
    }

    // R02: same isolated PG17 carrier, real registry/qualification/L09 triggers.
    // Source rows and Train receipts below are disposable fixtures, not accreditation.
    const r02Files=(await readdir(migrationsDir)).filter(f=>/^\d{14}_lf_creator_flexible_r02_v1\.sql$/.test(f));
    if (r02Files.length) {
      assert.equal(r02Files.length,1);
      const inventory=()=>value("SELECT jsonb_build_object('types',(SELECT jsonb_agg(to_jsonb(t) ORDER BY component_type) FROM private.lf_component_types_v1 t),'revisions',(SELECT jsonb_agg(to_jsonb(r) ORDER BY component_type,component_code,revision_sha256) FROM private.lf_component_revisions_v1 r),'activations',(SELECT jsonb_agg(to_jsonb(a) ORDER BY activation_id) FROM private.lf_component_activations_v1 a)) value");
      const before=await inventory();
      const stepCode='R02_FIXTURE_OPERATION/30',skillCode='R02_FIXTURE_SKILL';
      await db.exec(`
        CREATE TABLE public.lf_skill_catalog_v1(skill_code text PRIMARY KEY,required_operation text,effect text,input_required text[],child_caller jsonb,handler_fn text,opener_fn text,runtime_slug text);
        CREATE TABLE public.lf_skill_selection_registry_v1(skill_code text PRIMARY KEY,descriptor jsonb,source_kind text,descriptor_status text,source_ref text,source_revision text);
        INSERT INTO public.lf_skill_catalog_v1 VALUES ('R02_FIXTURE_SKILL','R02_FIXTURE_OPERATION','READ_ONLY',ARRAY['input'],NULL,'fixture_handler',NULL,NULL);
        INSERT INTO public.lf_skill_selection_registry_v1 VALUES ('R02_FIXTURE_SKILL','{"description":"fixture","selection_evidence":[]}'::jsonb,'GITHUB_SKILL','CURRENT','fixture://skill','gitblob:0000000000000000000000000000000000000000');
        INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,input_required,resolver_ref,output_payload,pass_condition,block_condition,status)
        VALUES('R02_FIXTURE_OPERATION','stable_step',30,10,'R02_FIXTURE_CONTRACT','fixture','[]','R02_FIXTURE_RESOLVER_A','[]','{}','{}','ACTIVE_ENFORCEMENT');
      `);
      await db.exec(await readFile(new URL(r02Files[0],migrationsDir),'utf8'));
      const after=await inventory();
      assert.deepEqual(after.types.filter(t=>!['OPERATION_STEP','SKILL'].includes(t.component_type)),before.types);
      assert.deepEqual(after.revisions,before.revisions);
      assert.deepEqual(after.activations,before.activations);
      assert.equal(after.types.length,before.types.length+2);
      console.log('R02_PG17_PASS registration_no_activation');
      const material=(type,code)=>value("SELECT private.lf_creator_component_source_v1($1,$2) value",[type,code]);
      const binding=(type)=>value("SELECT private.lf_creator_component_binding_report_v1($1) value",[type]);
      const report=(type,code,contract,implementation)=>value("SELECT private.lf_creator_component_validation_report_v1($1,$2,$3::jsonb,$4::jsonb) value",[type,code,JSON.stringify(contract),JSON.stringify(implementation)]);
      const step=await material('OPERATION_STEP',stepCode),skill=await material('SKILL',skillCode);
      assert.equal(step.contract.step_order,30);
      assert.equal(step.contract.operation_code,'R02_FIXTURE_OPERATION');
      assert.equal(skill.contract.effect,'READ_ONLY');
      for(const [type,code,m] of [['OPERATION_STEP',stepCode,step],['SKILL',skillCode,skill]]){
        assert.equal((await binding(type)).verdict,'PASS');
        assert.equal((await report(type,code,m.contract,m.implementation)).verdict,'PASS');
        assert.deepEqual(await value("SELECT private.lf_component_contract_v1($1,$2) value",[type,code]),m.contract);
      }
      console.log('R02_PG17_PASS static_resolvers');
      assert.equal(await value("SELECT private.lf_component_type_bound_v1('R02_UNKNOWN') value"),null);
      await assert.rejects(query("INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation) VALUES('R02_UNKNOWN','R02_FIXTURE','{}','{}')"),/LF_COMPONENT_TYPE_UNKNOWN/);
      const failures=await report('OPERATION_STEP','R02_MISSING',[],[]);
      assert.equal(failures.verdict,'FAIL');
      assert.ok(failures.failure_count>=5);
      assert.ok(failures.failures.every(f=>f.code&&f.action));
      console.log('R02_PG17_PASS unknown_type_and_all_failures');
      await db.exec('BEGIN; DROP FUNCTION private.lf_skill_component_scope_v1(text); DROP FUNCTION private.lf_skill_component_apply_v1(jsonb,text,jsonb);');
      try {
        const missing=await binding('SKILL');
        assert.equal(missing.verdict,'FAIL');
        assert.deepEqual(missing.failures.map(f=>f.code).sort(),['LF_COMPONENT_PIN_ADAPTER_UNBOUND','LF_COMPONENT_SCOPE_RESOLVER_UNBOUND']);
        await assert.rejects(value("SELECT private.lf_component_type_bound_v1('SKILL') value"),/LF_CREATOR_COMPONENT_BINDING_INVALID/);
      } finally { await db.exec('ROLLBACK;'); }
      assert.equal((await binding('SKILL')).verdict,'PASS');
      console.log('R02_PG17_PASS missing_resolvers_fail_closed');
      const stepSuite='fixture-r02-operation-step';
      await suite(stepSuite,'OPERATION_STEP',stepCode);
      await query("INSERT INTO lf_test_suite_cases VALUES ($1,'positive',1,'CANDIDATO','{\"qualification_role\":\"POSITIVE\"}'),($1,'negative',2,'CANDIDATO','{\"qualification_role\":\"NEGATIVE\"}')",[stepSuite]);
      const propose=async(type,code)=>{
        const m=await material(type,code);
        return (await query("INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation) VALUES($1,$2,$3::jsonb,$4::jsonb) RETURNING revision_sha256,contract_sha256",[type,code,JSON.stringify(m.contract),JSON.stringify(m.implementation)]))[0];
      };
      const publish=async(rev,prev=null)=>{
        const proof=await packageProof(rev.revision_sha256,rev.contract_sha256,[],prev,stepSuite,stepCode);
        const qual=await value("SELECT private.lf_component_qualify_v1('OPERATION_STEP',$1,$2,ARRAY[$3::uuid],$4) value",[stepCode,rev.revision_sha256,proof,await train('QUALIFY',rev.revision_sha256,{type:'operation_step'})]);
        return value("SELECT private.lf_component_activate_v1('OPERATION_STEP',$1,$2,$3,$4) value",[stepCode,rev.revision_sha256,qual,await train('ACTIVATE',rev.revision_sha256,{type:'operation_step'})]);
      };
      const resolveStep=(id)=>value("SELECT private.lf_component_resolve_pins_v1('OPERATION_STEP','{}'::jsonb,jsonb_build_object($1::text,$2::bigint)) value",[stepCode,id]);
      const a=await propose('OPERATION_STEP',stepCode),old=await publish(a);
      await propose('SKILL',skillCode); // proposed only; no skill activation
      assert.equal((await resolveStep(old)).component_material.OPERATION_STEP[stepCode].resolver_ref,'R02_FIXTURE_RESOLVER_A');
      await query("UPDATE public.lf_operation_step_contracts SET execution_order=90,resolver_ref='R02_FIXTURE_RESOLVER_B' WHERE operation_code=$1 AND step_order=30",['R02_FIXTURE_OPERATION']);
      const b=await propose('OPERATION_STEP',stepCode);
      assert.equal(a.contract_sha256,b.contract_sha256);
      assert.notEqual(a.revision_sha256,b.revision_sha256);
      const bad=await publish(b);
      await assert.rejects(query("INSERT INTO private.lf_component_succession_v1 VALUES($1,$2,'COMPATIBLE')",[old,bad]),/LF_COMPONENT_SUCCESSION_UNDETERMINED/);
      assert.equal((await resolveStep(old)).component_material.OPERATION_STEP[stepCode].resolver_ref,'R02_FIXTURE_RESOLVER_A');
      const good=await publish(b,a.revision_sha256);
      await query("INSERT INTO private.lf_component_succession_v1 VALUES($1,$2,'COMPATIBLE')",[old,good]);
      assert.equal(await value("SELECT private.lf_component_successor_activation_v1($1) value",[old]),good);
      assert.equal((await resolveStep(old)).component_material.OPERATION_STEP[stepCode].resolver_ref,'R02_FIXTURE_RESOLVER_B');
      assert.equal(await value("SELECT count(*)::int value FROM private.lf_component_activations_v1 WHERE component_type='SKILL'"),0);
      console.log('R02_PG17_PASS l09_operation_step_successor');
    }

    // R03: real read-only graph on the R02 catalogue resolver; no source updates in migration.
    const r03Files=(await readdir(migrationsDir)).filter(f=>/^\d{14}_lf_creator_flexible_r03_v1\.sql$/.test(f));
    if (r03Files.length) {
      assert.equal(r03Files.length,1);
      const sourceRows=()=>value("SELECT jsonb_agg(to_jsonb(s) ORDER BY operation_code,step_id) value FROM public.lf_operation_step_contracts s");
      const original=await sourceRows();
      await db.exec(await readFile(new URL(r03Files[0],migrationsDir),'utf8'));
      assert.deepEqual(await sourceRows(),original);
      assert.equal(await value("SELECT has_function_privilege('service_role','private.creator_plan_v1(text)','EXECUTE') value"),false);
      const plan=(op)=>value("SELECT private.creator_plan_v1($1) value",[op]);
      const add=(op,id,stable,order,inputs,status='ACTIVE_ENFORCEMENT')=>query(
        "INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,input_required,output_payload,resolver_ref,mini_judge_code,next_if_pass,status) VALUES($1,$2,$3,$4,'R03_FIXTURE','fixture',$5::jsonb,'[]','fixture_resolver',$6,'UNCHANGED',$7)",
        [op,id,stable,order,JSON.stringify(inputs),'J_'+id,status]);
      const op='R03_FIXTURE_A',other='R03_FIXTURE_B';
      await add(op,'start',90,10,['request']);
      await add(op,'middle',10,20,{source:'legacy'});
      await add(op,'end',30,30,[{key:'result',from_step:90,major:1}]);
      await add(other,'unrelated',700,10,[]);
      await query("INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,step_order,judge_code,status) VALUES($1,'end',30,'BOUND_JUDGE','ACTIVE_ENFORCEMENT')",[op]);
      const beforePlan=await sourceRows(),p=await plan(op);
      assert.equal(p.ready,true,JSON.stringify(p));
      assert.equal(p.effect_authority,false);
      assert.deepEqual(p.steps.map(s=>s.step_order),[90,10,30]);
      assert.deepEqual(p.edges.map(e=>[e.producer,e.consumer,e.mode]),[[90,10,'LEGACY_ALL_PREVIOUS'],[90,30,'EXPLICIT']]);
      assert.deepEqual(p.steps[0].inputs,[{key:'request',from_step:null,major:null}]);
      assert.deepEqual(p.steps[1].inputs,[{key:'source',from_step:90,major:1}]);
      assert.deepEqual(p.steps[2].judges,['BOUND_JUDGE']);
      assert.equal(p.steps[2].mini_judge_code,'J_end');
      assert.deepEqual(await sourceRows(),beforePlan);
      assert.equal((await plan(other)).steps.length,1);
      console.log('R03_PG17_PASS legacy_explicit_order_and_judges');
      // Mixed explicit and legacy entries remain conservative for legacy only.
      await add(op,'mixed',40,40,['generic',{key:'precise',from_step:10,major:1}]);
      const mixed=await plan(op);
      assert.equal(mixed.ready,true);
      assert.equal(mixed.edges.filter(e=>e.consumer===40).length,4);
      console.log('R03_PG17_PASS mixed_legacy_and_explicit');
      await add(op,'inactive',50,50,[],'CANDIDATO');
      await add(op,'bad',60,60,[{key:'missing',from_step:700,major:1},{key:'inactive',from_step:50,major:1},{key:'major',from_step:90,major:2},{key:'invalid',from_step:90}]);
      await query("UPDATE public.lf_operation_step_contracts SET input_required=$1::jsonb WHERE operation_code=$2 AND step_id='start'",
        [JSON.stringify([{key:'cycle',from_step:30,major:1}]),op]);
      const bad=await plan(op),codes=new Set(bad.validation_report.failures.map(f=>f.code));
      assert.equal(bad.ready,false);
      for(const code of ['LF_CREATOR_PRODUCER_NOT_FOUND','LF_CREATOR_PRODUCER_INACTIVE','LF_CREATOR_PRODUCER_MAJOR_INCOMPATIBLE','LF_CREATOR_INPUT_SHAPE_INVALID','LF_CREATOR_PRODUCER_ORDER_INVALID','LF_CREATOR_GRAPH_CYCLE']) assert.ok(codes.has(code),code);
      assert.ok(bad.validation_report.failures.every(f=>f.action&&f.domain&&f.detail));
      assert.equal(bad.validation_report.domains_not_run.length,0);
      assert.equal(bad.validation_report.failures.filter(f=>f.code==='LF_CREATOR_GRAPH_CYCLE').length,2);
      assert.ok(!bad.steps.some(s=>s.step_order===50));
      console.log('R03_PG17_PASS all_failures_cycle_inactive_missing_major_order');
      const absent=await plan('R03_DOES_NOT_EXIST');
      assert.equal(absent.ready,false);
      assert.equal(absent.validation_report.failures[0].code,'LF_CREATOR_OPERATION_NO_ACTIVE_STEPS');
      await add(other,'duplicate_order',800,10,[]);
      assert.equal((await plan(other)).validation_report.domains.execution_order,'FAIL');
      console.log('R03_PG17_PASS absent_and_ambiguous_order');
      // A larger chain: no arbitrary maximum step count; bounded distinct reachability.
      const large='R03_FIXTURE_SCALE';
      await query("INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,input_required,status) SELECT $1,'step_'||i,i,i,CASE WHEN i=1 THEN '[]'::jsonb ELSE jsonb_build_array(jsonb_build_object('key','x','from_step',i-1,'major',1)) END,'ACTIVE_ENFORCEMENT' FROM generate_series(1,120) i",[large]);
      const scale=await plan(large);
      assert.equal(scale.ready,true,JSON.stringify(scale.validation_report));
      assert.equal(scale.steps.length,120);
      assert.equal(scale.edges.length,119);
      console.log('R03_PG17_PASS scale_120_steps');
    }

    // R04: canonical V1 stays unchanged; the opt-in V2 projection reads exact
    // history and the same R03 graph, without writing any execution or pin.
    const r04Files=(await readdir(migrationsDir)).filter(f=>/^\d{14}_lf_creator_flexible_r04_v1\.sql$/.test(f));
    if(r04Files.length){
      assert.equal(r04Files.length,1);
      // Exact material reader from the published archive source (the older
      // carrier fixture already has a byte-equivalent legacy V1 digest).
      if(!await value("SELECT to_regprocedure('private.lf_operation_revision_material_v1(text)') IS NOT NULL value")){
        const paths=(await readdir(migrationsDir)).filter(f=>f.endsWith('_lf_operation_revision_material_v1.sql'));
        assert.equal(paths.length,1);
        const archive=await readFile(new URL(paths[0],migrationsDir),'utf8');
        const start=archive.indexOf('CREATE FUNCTION private.lf_operation_revision_material_v1('),end=archive.indexOf('CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(',start);
        assert.ok(start>=0&&end>start);await db.exec(archive.slice(start,end));
      }
      const op='R04_FIXTURE',id='r04-in-progress';
      await query("INSERT INTO public.lf_operation_registry SELECT (jsonb_populate_record(NULL::public.lf_operation_registry,to_jsonb(r)||jsonb_build_object('operation_code',$1::text))).* FROM public.lf_operation_registry r WHERE operation_code=$2",[op,creator]);
      const add=async(step,order,inputs)=>query("INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,input_required,resolver_ref,status) VALUES($1,$2,$3,$3,$4::jsonb,$5,'ACTIVE_ENFORCEMENT')",[op,step,order,JSON.stringify(inputs),'resolver_'+step]);
      await add('root',10,[]);await add('independent',20,[]);await add('middle',30,[{key:'root_result',from_step:10,major:1}]);await add('leaf',40,[{key:'middle_result',from_step:30,major:1}]);
      const oldMaterial=await value("SELECT private.lf_operation_revision_material_v1($1) value",[op]);
      const hashV1=()=>value("SELECT public.lf_operation_revision_sha256_v1($1) value",[op]);
      const oldHash=await hashV1();
      assert.equal(await value("SELECT private.lf_component_digest_v1($1::jsonb) value",[JSON.stringify(oldMaterial)]),oldHash);
      await query("INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation) VALUES('OPERATION',$1,$2::jsonb,'{\"schema_version\":\"LF_OPERATION_REVISION_MATERIAL_V1\"}')",[op,JSON.stringify(oldMaterial)]);
      await query("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type,target_code,manifest) VALUES($1,$2,'IN_PROGRESS','PERFIL','R04_TEST','{}')",[id,op]);
      await query("INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,seq) VALUES($1,'OPERATION_REVISION',$2,$3,'{\"source\":\"OPERATION_REVISION_AT_ADMISSION\"}',1)",[id,op,oldHash]);
      const graphBefore=await value("SELECT private.lf_creator_step_graph_v1($1) value",[op]);
      const liveComponent=await value("SELECT private.lf_operation_step_material_v1($1) value",[op+'/10']);
      const defBefore=await value("SELECT jsonb_build_object('hash',pg_get_functiondef('public.lf_operation_revision_sha256_v1(text)'::regprocedure),'context',pg_get_functiondef('public.lf_creator_pinned_context_v1(text)'::regprocedure)) value");
      const snapshot=()=>value("SELECT jsonb_build_object('executions',(SELECT jsonb_agg(to_jsonb(e) ORDER BY execution_id) FROM public.lf_operation_execution e WHERE status='IN_PROGRESS'),'creator_pins',(SELECT jsonb_agg(to_jsonb(k) ORDER BY execution_id) FROM public.lf_creator_execution_revision_pin_v1 k),'history',(SELECT jsonb_agg(to_jsonb(h) ORDER BY revision_sha256) FROM public.lf_creator_revision_history_v1 h),'pins',(SELECT jsonb_agg(to_jsonb(p) ORDER BY execution_id,seq) FROM private.lf_execution_pins_v1 p)) value");
      const existing=await snapshot(),legacyCtx=await value("SELECT public.lf_creator_pinned_context_v1('legacy') value");
      await db.exec(await readFile(new URL(r04Files[0],migrationsDir),'utf8'));
      assert.deepEqual(await snapshot(),existing);
      assert.deepEqual(await value("SELECT public.lf_creator_pinned_context_v1('legacy') value"),legacyCtx);
      assert.deepEqual(await value("SELECT jsonb_build_object('hash',pg_get_functiondef('public.lf_operation_revision_sha256_v1(text)'::regprocedure),'context',pg_get_functiondef('public.lf_creator_pinned_context_v1(text)'::regprocedure)) value"),defBefore);
      assert.equal(await hashV1(),oldHash);
      assert.deepEqual(await value("SELECT private.lf_creator_step_graph_v1($1) value",[op]),graphBefore);
      assert.deepEqual(await value("SELECT private.lf_operation_step_material_v1($1) value",[op+'/10']),liveComponent);
      console.log('R04_PG17_PASS v1_and_in_progress_unchanged');
      const read=()=>value("SELECT private.creator_step_invalidated_v1($1) value",[id]);
      const pin=()=>value("SELECT private.lf_creator_step_pins_v1($1) value",[id]);
      const current=()=>value("SELECT private.lf_operation_revision_projection_v2($1) value",[op]);
      const before=await pin(),orig=await current();
      assert.equal(before.validation_report.verdict,'PASS',JSON.stringify(before));
      assert.equal(before.source_kind,'ARCHIVED_EXACT');
      assert.equal(before.revision_sha256_v1,oldHash);
      assert.equal(before.revision_sha256_v2,orig.revision_sha256_v2);
      assert.equal(await value("SELECT public.lf_operation_revision_sha256_v2($1) value",[op]),orig.revision_sha256_v2);
      assert.deepEqual((await read()).invalidated_steps,[]);
      const leaf=()=>query("UPDATE public.lf_operation_step_contracts SET resolver_ref='changed_leaf' WHERE operation_code=$1 AND step_order=40",[op]);
      // Exercise reversal against the actual initial state, without guessing the old resolver.
      const restored = async () => {
        assert.equal(await hashV1(),oldHash);
        assert.deepEqual(await current(),orig);
        assert.deepEqual(await pin(),before);
        assert.deepEqual(await snapshot(),existing);
        assert.deepEqual((await read()).invalidated_steps,[]);
      };
      await db.exec('BEGIN; SAVEPOINT before_leaf;');
      try {
        await leaf();
        const leafDiff=await read();
        assert.equal(leafDiff.validation_report.verdict,'PASS',JSON.stringify(leafDiff));
        assert.deepEqual(leafDiff.invalidated_steps,[{step_order:40,step_id:'leaf',reason:'DIRECT'}]);
        assert.notEqual((await current()).revision_sha256_v2,orig.revision_sha256_v2);
        assert.deepEqual(await pin(),before);
        console.log('R04_PG17_PASS leaf_only');
        await db.exec('ROLLBACK TO before_leaf;');
        await restored();
        await query("UPDATE public.lf_operation_step_contracts SET resolver_ref='changed_root' WHERE operation_code=$1 AND step_order=10",[op]);
        assert.deepEqual((await read()).invalidated_steps,[{step_order:10,step_id:'root',reason:'DIRECT'},{step_order:30,step_id:'middle',reason:'DEPENDENCY'},{step_order:40,step_id:'leaf',reason:'DEPENDENCY'}]);
        assert.equal((await current()).step_pins['20'].revision_sha256,orig.step_pins['20'].revision_sha256);
        console.log('R04_PG17_PASS root_descendants_only');
        assert.deepEqual(await pin(),before);
        assert.notEqual(await hashV1(),oldHash);
        assert.deepEqual(await snapshot(),existing);
        console.log('R04_PG17_PASS historical_revision_stable');
        const unpinned=await value("SELECT private.creator_step_invalidated_v1('R04_NO_EXECUTION') value");
        assert.equal(unpinned.validation_report.verdict,'FAIL');
        assert.deepEqual(unpinned.invalidated_steps,[]);
        await query("UPDATE public.lf_operation_step_contracts SET input_required='[{\"key\":\"missing\",\"from_step\":999,\"major\":1}]' WHERE operation_code=$1 AND step_order=40",[op]);
        const bad=await read();assert.equal(bad.validation_report.verdict,'FAIL');
        assert.deepEqual(bad.invalidated_steps,[]);
        assert.ok(bad.validation_report.failures.some(f=>f.code==='LF_CREATOR_PRODUCER_NOT_FOUND'));
        assert.ok(bad.validation_report.failures.every(f=>f.action));
        assert.equal(await value("SELECT has_function_privilege('service_role','public.lf_creator_pinned_context_v2(text)','EXECUTE') value"),false);
        console.log('R04_PG17_PASS no_fabricated_pin_fail_closed');
      } finally {
        await db.exec('ROLLBACK;');
      }
      await restored();
      console.log('F12_CUT_PG17 rollback=2/2 v1=unchanged v2=restored history=unchanged no_cutover=true');
    }
    const {runWaitAgeQualification}=await import("./lf_ci_wait_age_qualification_pg17.mjs");
    await runWaitAgeQualification({db,query,value,train,migrationsDir});
    // The component carrier must fail if the nested activation replay was skipped.
    assert.equal(await value(`SELECT count(*)::int value
      FROM private.lf_component_activations_v1 a
      JOIN public.lf_operation_execution e ON e.execution_id=a.promotion_execution_id
      WHERE a.component_type='FACT_PRODUCER' AND a.component_code='ci_wait_age_seconds'
        AND a.consumer_scope='MODULO.D06' AND private.lf_component_activation_current_v1(a.activation_id)
        AND e.manifest#>>'{lf_component_activation_readback_v1,activation_id}'=a.activation_id::text`),1);
    const {runRequiredSkillQualification}=await import("./lf_required_skill_qualification_pg17.mjs");
    // Includes the P5c agent and evidence publication checks.
    await runRequiredSkillQualification({db,query,value,train,migrationsDir});
    console.log("LF_COMPONENT_QUALIFICATION_CASES_V1=" + JSON.stringify(componentEvidence));
    return `PASS PG17 — autoridad exacta por acción y revisión, triggers reales de recibos y ciclo de vida, revocación gobernada con retorno a la revisión calificada del Creator salvo que esté revocada, rollback gobernado a V3, equivalencia V3 estructural y funcional (13 casos vivos idénticos; ${reproduced.length}/13 reproducen el resultado vivo con el fixture), registro genérico con despacho estático, cobertura de casos, sin funciones J18, consumidores intactos (handoff en PR2), continuidad ante deriva, incompatibilidad, mecanismos compartidos sin regresión y controles de alcance`;
  } finally {
    await db.close();
  }
}

if (typeof process !== 'undefined' && process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  console.log(await run(process.argv[2], process.argv[3]));
}
