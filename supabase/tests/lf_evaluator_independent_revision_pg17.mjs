import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const creator = 'CREACION_PERFIL_LF';
const j18 = 'MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1';
const subject = `${creator}/${j18}`;
const previousSuite = 'fixture-creator-suite';
const evaluatorSuite = 'fixture-evaluator-suite';

// fixturePath identifies a read-only export containing the existing Creator
// pin functions and operation catalogue, plus the schema setup from the
// repository's lf_profile_creator_execution_revision_pin_pg17.sql.
// Neither the Train nor the CI evidence fixture represents a live receipt.
export async function run(pgliteDist, fixturePath) {
  const { PGlite } = await import(pathToFileURL(resolve(pgliteDist, 'index.js')));
  const { pgcrypto } = await import(pathToFileURL(resolve(pgliteDist, 'contrib', 'pgcrypto.js')));
  const fixture = JSON.parse(await readFile(fixturePath, 'utf8'));
  // The Merge Train may retimestamp a migration; resolve each one by name.
  const migrationsDir = new URL('../migrations/', import.meta.url);
  const migrationFile = async (name) => {
    const found = (await readdir(migrationsDir)).filter((f) => /^\d{14}_/.test(f) && f.slice(15) === `${name}.sql`);
    assert.equal(found.length, 1, `exactly one migration named ${name}`);
    return found[0];
  };
  const trainTarget = (await migrationFile('lf_evaluator_independent_revision_v1')).slice(0, -4);
  const trainId = `EXEC-DB-TRAIN-PR1-${trainTarget.slice(0, 14)}-R123`;
  const migration = await readFile(new URL(`${trainTarget}.sql`, migrationsDir), 'utf8');
  // The consumer rewiring ships in its own Train run (one migration per run).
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
      ALTER TABLE public.lf_qualification_receipts
        ADD COLUMN qualification_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
        ADD COLUMN subject_ref text, ADD COLUMN source_execution_id text,
        ADD COLUMN qualification_authority text, ADD COLUMN created_by_execution_id text,
        ADD COLUMN updated_by_execution_id text, ALTER COLUMN lifecycle_state_code SET DEFAULT 'CANDIDATE',
        ADD CONSTRAINT lf_qualification_receipts_subject_type_check CHECK (subject_type IN ('OPERATION','STRATEGY','CONTROL_SYSTEM','PERFIL'));
      ALTER TABLE public.lf_test_suite_runs ALTER COLUMN suite_run_id TYPE uuid USING suite_run_id::uuid,
        ADD COLUMN tests_total integer, ADD COLUMN tests_passed integer, ADD COLUMN tests_failed integer,
        ADD COLUMN tests_blocked integer, ADD COLUMN tests_review_required integer, ADD COLUMN manifest jsonb,
        ADD COLUMN executor_type text, ADD COLUMN commit_sha text;
      ALTER TABLE public.lf_test_suite_cases ADD COLUMN status text, ADD COLUMN metadata jsonb;
      ALTER TABLE public.lf_qualification_receipts ALTER COLUMN suite_run_ids TYPE uuid[] USING suite_run_ids::uuid[];
      CREATE TABLE public.lf_test_runs (suite_run_id uuid, suite_code text, test_code text, status text,
        commit_sha text, actual_output jsonb, evidence_payload jsonb);
      CREATE TABLE public.lf_test_artifacts (suite_run_id uuid,artifact_type text,sha256 text,storage_ref text);
      CREATE TABLE public.lf_operation_effect_guard (execution_id text,effect_scope text,effect_request_sha256 text,state text);
      CREATE FUNCTION public.lf_lifecycle_resolve_transition_v1(text,text,text) RETURNS text LANGUAGE sql AS $$
        SELECT CASE WHEN $2='CANDIDATE' AND $3='START_QUALIFICATION' THEN 'QUALIFYING'
                    WHEN $2='QUALIFYING' AND $3='PASS_QUALIFICATION' THEN 'QUALIFIED' END $$;
      CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb
      LANGUAGE sql STABLE AS $$ SELECT jsonb_build_object('valid', $1 = '${trainId}') $$;
    `);

    for (const [table, rows] of Object.entries(fixture.tables)) {
      assert.match(table, /^lf_[a-z_]+$/);
      await query(`INSERT INTO public.${table} SELECT * FROM jsonb_populate_recordset(NULL::public.${table},$1::jsonb)`, [JSON.stringify(rows)]);
    }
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
    const receipt = async (code, type, target, revision, contract) => {
      const runId = await value(`INSERT INTO public.lf_test_suite_runs (suite_run_id,suite_code,status,metadata,tests_total,
        tests_passed,tests_failed,tests_blocked,tests_review_required)
        VALUES (gen_random_uuid(),$1,'PASSED',jsonb_build_object('subject_type',$2::text,'subject_code',$3::text,
          'revision_sha256',$4::text,'contract_sha256',$5::text,'suite_revision_sha256',lf_test_suite_revision_sha256_v1($1)),2,2,0,0,0)
        RETURNING suite_run_id AS value`, [code, type, target, revision, contract]);
      return value(`INSERT INTO public.lf_qualification_receipts (subject_type,subject_code,revision_sha256,lifecycle_state_code,
        suite_set_fingerprint,suite_run_ids,classification_fingerprint,qualified_at,created_at)
        VALUES ($1,$2,$3,'QUALIFIED',lf_required_test_suite_fingerprint_v1($1,$2),ARRAY[$4::uuid],$5,clock_timestamp(),clock_timestamp())
        RETURNING qualification_id AS value`, [type, target, revision, runId, contract]);
    };
    const insertCreator = (id) => query(`INSERT INTO public.lf_operation_execution (execution_id,operation_code,target_type,target_code,status,manifest)
        VALUES($1,$2,'PERFIL','PERFIL-FIXTURE-LF','IN_PROGRESS','{}')`, [id, creator]);
    const method = (id, code = j18) => value(`SELECT pass_if#>>'{native_evaluation_method,version}' value FROM public.lf_creator_pinned_judges_v1($1)
      WHERE judge_code=$2`, [id, code]);
    const qualifyCount = () => value("select count(*)::int value from public.lf_qualification_receipts where subject_type='OPERATION'");

    await suite(previousSuite, 'OPERATION', creator);
    const originalQualification = await receipt(previousSuite, 'OPERATION', creator, baseline, null);
    const trainPath = `supabase/migrations/${trainTarget}.sql`;
    const head = 'c'.repeat(40);
    const migrationHash = 'd'.repeat(64);
    await query(`INSERT INTO lf_operation_execution (execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
      VALUES ($1,'ACTUALIZACION_DB_LF','MIGRATION',$2,'fixture/lf',$3,'IN_PROGRESS',
          jsonb_build_object('producer','lf-migration-merge-train','pr','1','train_run_id','123','head_sha',$4::text))`,
    [trainId,trainTarget,trainPath,head]);
    await query(`INSERT INTO lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_payload)
      VALUES ($1,5,'preflight','STEP_CLEAN_PASS',jsonb_build_object('exact_target',
        jsonb_build_object('target_path',$2::text,'repository','fixture/lf','head_sha',$3::text,'source_sha256',$4::text)))`,
    [trainId,trainPath,head,migrationHash]);
    await query(`INSERT INTO lf_operation_step_judge_bindings (operation_code,step_order,step_id,judge_code,clean_result_value,status)
      VALUES ('ACTUALIZACION_DB_LF',5,'preflight','FIXTURE_PREFLIGHT','STEP_CLEAN_PASS','ACTIVE_ENFORCEMENT')`);
    await query("INSERT INTO lf_operation_effect_guard VALUES ($1,$2,$3,'RESERVED')", [trainId,`MIGRATION:${trainTarget.slice(0, 14)}`,migrationHash]);
    await insertCreator('legacy');
    // Criterion 1 baseline: the full judge set the Creator serves before the migration.
    const judgeSet = (id) => value(`SELECT jsonb_agg(to_jsonb(j) ORDER BY j.judge_code) value FROM public.lf_creator_pinned_judges_v1($1) j`, [id]);
    const legacyBefore = await judgeSet('legacy');
    const j18Functions = "SELECT coalesce(jsonb_agg(oid::regprocedure::text ORDER BY oid::regprocedure::text),'[]') value FROM pg_proc WHERE proname ILIKE '%j18%'";
    const j18FunctionsBefore = await value(j18Functions);
    assert.ok(legacyBefore.length >= 2);
    await db.exec(migration);
    assert.deepEqual(await judgeSet('legacy'), legacyBefore);
    assert.equal(await method('legacy'), 'J18_CONTEXTUAL_REVIEW_V3');

    const [candidate] = await query("SELECT revision_sha256, contract_sha256, contract, implementation FROM private.lf_component_revisions_v1 WHERE implementation->>'version'='J18_CONTEXTUAL_REVIEW_V3_1'");
    assert.equal(candidate.implementation.version, 'J18_CONTEXTUAL_REVIEW_V3_1');
    assert.deepEqual(candidate.contract, await value("select private.lf_component_contract_v1('EVALUATOR',$1) value", [subject]));
    assert.equal(await value('select lf_operation_revision_sha256_v1($1) value', [creator]), baseline);
    await insertCreator('before-activation');
    assert.equal(await method('before-activation'), 'J18_CONTEXTUAL_REVIEW_V3');

    const activate = (revision, qualification, authority = trainId) => value("SELECT private.lf_component_activate_v1('EVALUATOR',$1,$2,$3,$4) AS value",
      [subject, revision, qualification, authority]);
    await assert.rejects(activate(candidate.revision_sha256, originalQualification, 'legacy'), /LF_COMPONENT_PROMOTION_AUTHORITY_REQUIRED/);
    await assert.rejects(activate(candidate.revision_sha256, originalQualification), /LF_COMPONENT_CONTRACT_OR_QUALIFICATION_INVALID/);

    await suite(evaluatorSuite, 'EVALUATOR', subject);
    await query(`INSERT INTO lf_test_suite_cases VALUES
      ($1,'complete-context',1,'CANDIDATO','{"qualification_role":"POSITIVE"}'),
      ($1,'false-positive',2,'CANDIDATO','{"qualification_role":"NEGATIVE"}')`, [evaluatorSuite]);
    const packageProof = async (revision, contract, skip = []) => {
      const proofHash = 'e'.repeat(64);
      const ref = 'fixture://authorized-ci-run';
      const runId = await value(`INSERT INTO lf_test_suite_runs(suite_run_id,suite_code,status,metadata,manifest,
        executor_type,commit_sha,tests_total,tests_passed,tests_failed,tests_blocked,tests_review_required)
        VALUES (gen_random_uuid(),$1,'PASSED','{"recorder":"lf_record_external_ci_suite_evidence_v1"}',
          jsonb_build_object('exact_case_set',true,'source_ref',$2::text,'external_ci_evidence_sha256',$3::text),
          'GITHUB_ACTIONS_NORMALIZED_CI',$4,$5,$5,0,0,0) RETURNING suite_run_id value`,
        [evaluatorSuite,ref,proofHash,head,await value('SELECT count(*)::int value FROM lf_test_suite_cases WHERE suite_code=$1 AND NOT test_code=ANY($2)', [evaluatorSuite,skip])]);
      await query("INSERT INTO lf_test_artifacts VALUES ($1,'CI_RUN',$2,$3)", [runId,proofHash,ref]);
      await query(`INSERT INTO lf_test_runs SELECT $1::uuid,suite_code,test_code,'PASS',$2,
        jsonb_build_object('subject_code',$3::text,'revision_sha256',$4::text,'contract_sha256',$5::text,
          'suite_revision_sha256',lf_test_suite_revision_sha256_v1(suite_code)),
        jsonb_build_object('external_ci_evidence_sha256',$6::text)
        FROM lf_test_suite_cases WHERE suite_code=$7 AND NOT test_code=ANY($8)`, [runId,head,subject,revision,contract,proofHash,evaluatorSuite,skip]);
      return runId;
    };
    const qualify = (revision, proof, authority = trainId) => value("SELECT private.lf_component_qualify_v1('EVALUATOR',$1,$2,$3,$4) AS value",
      [subject,revision,proof,authority]);
    await assert.rejects(qualify(candidate.revision_sha256, []), /LF_COMPONENT_QUALIFICATION_PROOF_INVALID/);
    await assert.rejects(qualify(candidate.revision_sha256, [], 'legacy'), /LF_COMPONENT_QUALIFICATION_AUTHORITY_REQUIRED/);
    // A run that omits an active case of the suite is not proof, even when it
    // reports every executed test as passed.
    await query(`INSERT INTO lf_test_suite_cases VALUES ($1,'boundary-context',3,'CANDIDATO','{"qualification_role":"NEGATIVE"}')`, [evaluatorSuite]);
    await assert.rejects(qualify(candidate.revision_sha256,
      [await packageProof(candidate.revision_sha256,candidate.contract_sha256,['boundary-context'])]), /LF_COMPONENT_QUALIFICATION_PROOF_INVALID/);
    const candidateProof = await packageProof(candidate.revision_sha256,candidate.contract_sha256);
    const candidateQualification = await qualify(candidate.revision_sha256,[candidateProof]);
    await insertCreator('qualified-only');
    assert.equal(await method('qualified-only'), 'J18_CONTEXTUAL_REVIEW_V3');
    assert.ok(await activate(candidate.revision_sha256, candidateQualification));
    await insertCreator('new');
    assert.equal(await method('new'), 'J18_CONTEXTUAL_REVIEW_V3_1');
    assert.equal(await method('legacy'), 'J18_CONTEXTUAL_REVIEW_V3');
    assert.equal(await method('before-activation'), 'J18_CONTEXTUAL_REVIEW_V3');
    assert.equal(await method('qualified-only'), 'J18_CONTEXTUAL_REVIEW_V3');
    assert.equal(await qualifyCount(), 1);
    assert.equal(await value("select lf_qualification_current_v1('OPERATION',$1,$2) value", [creator, baseline]), true);

    const nextRevision = await value(`INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
      SELECT component_type,component_code,contract,jsonb_set(implementation,'{version}','"J18_FIXTURE_LATER"')
      FROM private.lf_component_revisions_v1 WHERE revision_sha256=$1 RETURNING revision_sha256 value`, [candidate.revision_sha256]);
    await assert.rejects(activate(nextRevision, candidateQualification), /LF_COMPONENT_CONTRACT_OR_QUALIFICATION_INVALID/);
    await assert.rejects(qualify(nextRevision,[candidateProof]), /LF_COMPONENT_QUALIFICATION_PROOF_INVALID/);
    const laterQualification = await qualify(nextRevision,[await packageProof(nextRevision,candidate.contract_sha256)]);
    await activate(nextRevision, laterQualification);
    await insertCreator('later');
    assert.equal(await method('new'), 'J18_CONTEXTUAL_REVIEW_V3_1');
    assert.equal(await method('later'), 'J18_FIXTURE_LATER');

    // A judge-only contract change keeps the pinned execution on its revision.
    // A binding change alters the Creator structure, so the pre-existing
    // structure guard of lf_creator_pinned_context_v1 still cuts it (unchanged).
    for (const [table, delta, restore, pinnedMethod] of [
      ['lf_operation_judges', "pass_if=jsonb_set(pass_if,'{pass_minimum}',(pass_if->'pass_minimum')||'\"pilot_extra\"'::jsonb)", "pass_if=jsonb_set(pass_if,'{pass_minimum}',(pass_if->'pass_minimum')-'pilot_extra')", 'J18_FIXTURE_LATER'],
      ['lf_operation_step_judge_bindings', "required_evidence_keys=required_evidence_keys||'\"pilot_extra\"'::jsonb", "required_evidence_keys=required_evidence_keys-'pilot_extra'", null],
    ]) {
      await query(`UPDATE public.${table} SET ${delta} WHERE operation_code=$1 AND judge_code=$2`, [creator,j18]);
      assert.notDeepEqual(await value("select private.lf_component_contract_v1('EVALUATOR',$1) value", [subject]), candidate.contract);
      assert.deepEqual((await value("select private.lf_component_compatibility_v1('EVALUATOR',$1,$2) value", [subject,nextRevision])).affected_consumers,
        ['evals_depth_validation']);
      await assert.rejects(activate(nextRevision, laterQualification), /LF_COMPONENT_CONTRACT_INCOMPATIBLE/);
      // Continuity: a pinned execution keeps its revision across contract drift,
      // while a new execution would not pin the drifted activation.
      assert.equal(await method('later'), pinnedMethod);
      assert.deepEqual(await value("select private.lf_component_capture_pins_v1('EVALUATOR',$1) value", [creator]), {});
      await query(`UPDATE public.${table} SET ${restore} WHERE operation_code=$1 AND judge_code=$2`, [creator,j18]);
    }

    assert.equal(await method('later'), 'J18_FIXTURE_LATER');
    await query("UPDATE lf_qualification_receipts SET invalidated_at=clock_timestamp() WHERE qualification_id=$1", [laterQualification]);
    // Revocation cuts the pinned execution; new executions fall back to the
    // method of their own operation revision instead of blocking the Creator.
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

    // Criterion 1: V3 expressed as a registry revision, qualified and activated
    // through the same generic path (governed rollback), serves exactly V3.
    const [v3] = await query("SELECT revision_sha256, contract_sha256 FROM private.lf_component_revisions_v1 WHERE implementation->>'version'='J18_CONTEXTUAL_REVIEW_V3'");
    const v3Qualification = await qualify(v3.revision_sha256,[await packageProof(v3.revision_sha256,v3.contract_sha256)]);
    await activate(v3.revision_sha256, v3Qualification);
    await insertCreator('rollback-v3');
    assert.deepEqual(await judgeSet('rollback-v3'), legacyBefore);
    assert.deepEqual(await judgeSet('legacy'), legacyBefore);
    assert.equal(await method('new'), 'J18_CONTEXTUAL_REVIEW_V3_1');

    // Criterion 7: shared mechanisms keep their behaviour.
    assert.equal(await value('select lf_operation_revision_sha256_v1($1) value', [creator]), baseline);
    assert.equal(await value("select lf_qualification_current_v1('OPERATION',$1,$2) value", [creator, baseline]), true);
    assert.equal(await qualifyCount(), 1);
    await assert.rejects(query("INSERT INTO lf_qualification_receipts(subject_type,subject_code,revision_sha256) VALUES ('SKILL','X',$1)", ['f'.repeat(64)]), /subject_type_check/);
    await assert.rejects(query(`INSERT INTO lf_test_requirement_bindings (binding_code,suite_code,status,required,effective_from,subject_type,subject_code,
      activation_condition,currentness_mode,min_pass_rate,false_pass_tolerance,independent_review_required)
      VALUES ('LAX',$1,'ACTIVE',true,clock_timestamp(),'EVALUATOR',$2,'{"type":"ALWAYS"}','EXACT_REVISION',0.9,0,false)`, [evaluatorSuite, subject]), /lf_evaluator_requirement_exact_v1/);
    await suite('fixture-strategy-suite', 'STRATEGY', '*');
    assert.equal(await value("select lf_required_test_suite_fingerprint_v1('OPERATION',$1) value", [creator]),
      await value("select q.suite_set_fingerprint value from lf_qualification_receipts q where qualification_id=$1", [originalQualification]));
    await query("INSERT INTO lf_operation_execution(execution_id,operation_code,target_type,status,manifest) VALUES ('OTHER','OTHER_LF','SKILL','IN_PROGRESS','{}')");
    assert.equal(await value("SELECT count(*)::int value FROM lf_creator_execution_revision_pin_v1 WHERE execution_id='OTHER'"), 0);
    // L3: the Router handoff target is data in the registry. The generic
    // predicate equals the live J18 predicate on every handoff shape, and the
    // skill invoker is rewired without any other change.
    if (consumersMigration) {
    const invokeBefore = await value("SELECT pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure) value");
    const trustBefore = await value("SELECT pg_get_functiondef('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure) value");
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
    assert.ok(handoffs.filter((h) => h?.business === 'LF' && h?.channel === 'PROGRAMACION').length > 0);
    assert.deepEqual(await value("SELECT private.lf_component_handoff_target_v1('{\"business\":\"LF\",\"channel\":\"PROGRAMACION\",\"scope\":{\"target_type\":\"JUDGE\",\"target_hint\":\"juez 18 del profile creator\"}}') value"),
      { component_type: 'EVALUATOR', component_code: subject });
    assert.equal(await value("SELECT has_function_privilege('service_role','public.lf_skill_invoke_v1(text,text,jsonb)','EXECUTE') value"), true);
    }

    assert.equal(await value("SELECT has_function_privilege('service_role','private.lf_component_activate_v1(text,text,text,uuid,text)','EXECUTE') value"), false);
    assert.equal(await value("SELECT has_table_privilege('service_role','private.lf_component_activations_v1','INSERT') value"), false);
    await assert.rejects(query('DELETE FROM private.lf_component_activations_v1'), /LF_COMPONENT_HISTORY_IMMUTABLE/);
    return 'PASS PG17 — candidato, recibo exacto, registro genérico, cobertura de casos, equivalencia V3, sin funciones J18, handoff genérico equivalente, promoción separada, continuidad ante deriva, incompatibilidad, revocación con retorno a base, rollback gobernado, mecanismos compartidos sin regresión y controles de alcance';
  } finally {
    await db.close();
  }
}

if (typeof process !== 'undefined' && process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  console.log(await run(process.argv[2], process.argv[3]));
}
