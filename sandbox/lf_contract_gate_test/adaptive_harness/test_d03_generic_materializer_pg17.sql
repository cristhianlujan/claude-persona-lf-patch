-- Runs after the existing D03 regression within the same rolled-back PG17 transaction.
-- All identities and provider/orchestrator authority are explicit fixtures.
-- Exact release installed before legacy regression.
DO $generic$
DECLARE e text:='EXEC-GENERIC-'||gen_random_uuid()::text;
 le text:='EXEC-LEDGER-'||gen_random_uuid()::text; orch text:='EXEC-ORCH-'||gen_random_uuid()::text;
 cap text:='FIXTURE_D03_PRODUCER';
 plan text:=private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid()));
 revision text:=substr(private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())),1,40);
 auth jsonb:=jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
 d jsonb; out0 jsonb; prep jsonb; rb jsonb; result0 jsonb; a jsonb; receipt0 jsonb; proof jsonb;
 provider0 record; n int:=0; code0 text:='GENERIC_SOURCE'; fact0 text:='costo_cero_acreditado';
 gate0 text:='PRODUCER_READBACK'; kind0 text:='SOURCE_PRODUCER_READBACK'; subject0 text:='HARNESS_OCCURRENCE';
BEGIN
 INSERT INTO private.lf_evidence_resolver_registry_v1 VALUES
 ('LF_GITHUB_SOURCE_READBACK_V1',true,'TRUSTED_PROVIDER_BOUND','GITHUB','GITHUB_API_READBACK_PLUS_OFFLINE_HASH');
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(e,'OP_GENERICA','PERFIL',e,'fixture','profiles/fixture','IN_PROGRESS',
   jsonb_build_object('executor_mode','GPT_NATIVE','capability_code',cap,'orchestrator_execution_id',orch,'plan_digest',plan)),
 (le,'OP_GENERICA','CAPABILITY',le,'fixture','fixture/ledger','IN_PROGRESS',
   jsonb_build_object('capability_code','EVIDENCE_LEDGER','orchestrator_execution_id',orch,'plan_digest',plan));
 INSERT INTO public.lf_capability_binding
 SELECT le,capability_code,version,manifest_sha256,'BOUND' FROM public.lf_capability_current WHERE capability_code='EVIDENCE_LEDGER';
 INSERT INTO private.lf_orchestrator_dispatch_receipts_v1 VALUES(orch,le,'EVIDENCE_LEDGER',plan);
 INSERT INTO public.lf_operation_execution_steps VALUES(e,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 PERFORM public.lf_execution_admit_v1(e);
 -- A non-PIP producer, already declared and verified by stage context.
 FOR provider0 IN SELECT resolver_id,provider,verification_method FROM private.lf_evidence_resolver_registry_v1
   WHERE resolver_id IN ('LF_GITHUB_SOURCE_READBACK_V1','LF_SUPABASE_READBACK_V1') ORDER BY resolver_id
 LOOP
  out0:=jsonb_build_object('output_code',code0,'resolver_id',provider0.resolver_id,
   'fact_resolver_refs',jsonb_build_object(fact0,'fixture/competent-producer/readback'),
   'material_source',jsonb_build_object('mode','VERIFIED_LEDGER_READBACK','gate_code',gate0,'receipt_kind',kind0,'subject_type',subject0));
  d:=jsonb_build_object('step_id','init_execution','harness_action','ADMIT','event_code','EXECUTION_REGISTERED',
   'event_contract_sha256',(SELECT contract_sha256 FROM private.lf_event_type_contracts_v2 WHERE event_type='EXECUTION_REGISTERED'),
   'step_contract_sha256',(private.lf_execution_pin_current_v1(e,'STEP_CONTRACT_SET')).pin_payload->'steps'->>'init_execution',
   'producer_ref','public.fixture_stage_producer_v1(text)',
   'producer_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.fixture_stage_producer_v1(text)'::regprocedure),'UTF8')),'hex'),
   'normative_outputs',jsonb_build_array(out0));
  UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
  auth:=auth||jsonb_build_object('request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
  prep:=public.lf_execution_transition_decide_v1(e,'init_execution','ADMIT',auth);
  PERFORM pg_temp.ok(prep#>>'{occurrence_binding,phase}'='PREPARED','generic sealed occurrence '||prep::text);
  result0:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0);
  PERFORM pg_temp.ok(result0->>'reason'='FACT_MATERIAL_SOURCE_RECEIPT_NOT_UNIQUE','missing source denies '||result0::text);n:=n+1;
  rb:=jsonb_build_object('schema_version','LF_DECLARED_PRODUCER_READBACK_V1','occurrence',prep->'occurrence',
    'output_code',code0,'producer_revision',prep#>>'{occurrence,operation_revision_sha256}',
    'producer_digest',d->>'producer_definition_sha256','resolver_id',provider0.resolver_id,
    'source_head_sha',revision,'fixture_only',false,'effect_authority',false,
    'facts',jsonb_build_object(fact0,jsonb_build_object('resolver_ref','fixture/competent-producer/readback','value',true)));
  -- Real canonical writer/guard, locally seeded authority. No official receipt.
  a:=public.fn_lf_evidence_ledger_anchor_v1(e,cap,gate0,kind0,subject0,prep#>>'{occurrence,event_id}',
   private.lf_sha256_jsonb_v1(rb),revision,prep#>>'{occurrence,authority_receipt_ref}',provider0.resolver_id,
   provider0.provider,CASE WHEN provider0.provider='GITHUB' THEN 'github://fixture/repo@'||revision||'/source' ELSE 'supabase://fixture/source' END,
   provider0.verification_method,'VERIFIED','{"provider_readback_verified":true,"digest_recomputed":true,"fixture_authority_only":true}',
   jsonb_build_object('producer_readback',rb),le);
  PERFORM pg_temp.ok(a->>'decision'='ANCHORED','fixture source readback anchored');
  result0:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0);
  PERFORM pg_temp.ok(result0->>'state'='MATERIAL_PREPARED'
   AND result0#>'{material,facts,costo_cero_acreditado,value}'='true'::jsonb
   AND result0->>'persisted'='false' AND result0->>'effect_authority'='false'
   AND result0#>>'{material,resolver_id}'=provider0.resolver_id,
   'generic provider material '||result0::text);n:=n+1;
  PERFORM pg_temp.ok(result0=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0),
   'deterministic replay');n:=n+1;
  -- Resolver ambiguity must be refused even for a previously anchored receipt.
  INSERT INTO private.lf_evidence_resolver_registry_v1 VALUES
   ('FIXTURE_DUPLICATE_RESOLVER',true,'TRUSTED_PROVIDER_BOUND',provider0.provider,provider0.verification_method);
  proof:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0);
  PERFORM pg_temp.ok(proof->>'reason'='FACT_MATERIAL_RESOLVER_AMBIGUOUS','ambiguous provider method refused '||proof::text);n:=n+1;
  DELETE FROM private.lf_evidence_resolver_registry_v1 WHERE resolver_id='FIXTURE_DUPLICATE_RESOLVER';
  UPDATE private.lf_evidence_resolver_registry_v1 SET active=false WHERE resolver_id=provider0.resolver_id;
  proof:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0);
  PERFORM pg_temp.ok(proof->>'reason'='FACT_MATERIAL_RESOLVER_UNAVAILABLE','inactive resolver refused');n:=n+1;
  UPDATE private.lf_evidence_resolver_registry_v1 SET active=true WHERE resolver_id=provider0.resolver_id;
  -- The same source cannot be claimed by a different output declaration.
  UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',
    jsonb_build_array(jsonb_set(d,'{normative_outputs,0,material_source,receipt_kind}','"NORMATIVE_FACT_MATERIAL"')))
    WHERE contract_code='CONTRACT-OP';
  proof:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0);
  PERFORM pg_temp.ok(proof->>'reason'='FACT_MATERIAL_OCCURRENCE_DRIFT','changed source declaration refuses old seal');n:=n+1;
  UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
  PERFORM pg_temp.ok(result0=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0),
    'original seal and registry restored');n:=n+1;
  -- A distinct normative receipt uses the existing binder, never the source
  -- receipt itself as the normative output.
  receipt0:=public.fn_lf_evidence_ledger_anchor_v1(e,cap,'ADMIT','NORMATIVE_FACT_MATERIAL',subject0,prep#>>'{occurrence,event_id}',
   result0->>'subject_sha256',revision,prep#>>'{occurrence,authority_receipt_ref}',provider0.resolver_id,
   provider0.provider,CASE WHEN provider0.provider='GITHUB' THEN 'github://fixture/repo@'||revision||'/source' ELSE 'supabase://fixture/source' END,
   provider0.verification_method,'VERIFIED','{"provider_readback_verified":true,"digest_recomputed":true,"fixture_authority_only":true}',
   jsonb_build_object('normative_fact_material',result0->'material'),le);
  proof:=private.lf_harness_fact_receipt_binding_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',
   'supabase://private/lf_evidence_ledger_v1/'||(receipt0->>'receipt_id')||'#'||(receipt0->>'receipt_sha256'));
  PERFORM pg_temp.ok(proof->>'state'='PRODUCER_MATERIAL_BOUND' AND proof->>'effect_authority'='false','existing binder reused '||proof::text);n:=n+1;
  proof:=private.lf_harness_fact_receipt_binding_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',
   'supabase://private/lf_evidence_ledger_v1/'||(a->>'receipt_id')||'#'||(a->>'receipt_sha256'));
  PERFORM pg_temp.ok(proof->>'reason'='FACT_PRODUCER_MATERIAL_MISMATCH','source is not normative receipt');n:=n+1;
  result0:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',repeat('0',64),code0);
  PERFORM pg_temp.ok(result0->>'reason'='FACT_MATERIAL_OCCURRENCE_UNRESOLVED','foreign occurrence');n:=n+1;
 END LOOP;
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role','private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)','EXECUTE'),'ACL unchanged');n:=n+1;
 RAISE NOTICE 'LF_D03_GENERIC_MATERIALIZER_PASS cases=% fixture_only=true effect_authority=false',n;
END $generic$;

-- Source-family pilot: actual pinned repository bytes, explicit disposable authority.
-- Same D03/writer/binder, no new production declarations or permissions.
CREATE TEMP TABLE srcr_source_fixture (e text, le text, prepared jsonb, binding jsonb, source jsonb, result jsonb);
DO $source_prepare$
DECLARE e text:='EXEC-SRCR-SOURCE-'||gen_random_uuid()::text;
 le text:='EXEC-LEDGER-'||gen_random_uuid()::text; orch text:='EXEC-ORCH-'||gen_random_uuid()::text;
 cap text:='FIXTURE_D03_PRODUCER';
 plan text:=private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid()));
 revision text:=substr(private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())),1,40);
 auth jsonb:=jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
 d jsonb; out0 jsonb; prep jsonb; rb jsonb; result0 jsonb; a jsonb; receipt0 jsonb; proof jsonb;
 provider0 record; n int:=0; code0 text:='PROFILE_REPOSITORY_SOURCE'; fact0 text:='source_repository_binding_valid';
 gate0 text:='PRODUCER_READBACK'; kind0 text:='SOURCE_PRODUCER_READBACK'; subject0 text:='HARNESS_OCCURRENCE';
BEGIN
 INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato) VALUES ('source_repository_binding_valid','boolean') ON CONFLICT DO NOTHING;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(e,'OP_GENERICA','PERFIL',e,'cristhianlujan/claude-persona-lf-patch','profiles/systemic_root_cause_repair_lf','IN_PROGRESS',
   jsonb_build_object('executor_mode','GPT_NATIVE','capability_code',cap,'orchestrator_execution_id',orch,'plan_digest',plan)),
 (le,'OP_GENERICA','CAPABILITY',le,'fixture','fixture/ledger','IN_PROGRESS',
   jsonb_build_object('capability_code','EVIDENCE_LEDGER','orchestrator_execution_id',orch,'plan_digest',plan));
 INSERT INTO public.lf_capability_binding
 SELECT le,capability_code,version,manifest_sha256,'BOUND' FROM public.lf_capability_current WHERE capability_code='EVIDENCE_LEDGER';
 INSERT INTO private.lf_orchestrator_dispatch_receipts_v1 VALUES(orch,le,'EVIDENCE_LEDGER',plan);
 INSERT INTO public.lf_operation_execution_steps VALUES(e,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 PERFORM public.lf_execution_admit_v1(e);
 -- A non-PIP producer, already declared and verified by stage context.
 FOR provider0 IN SELECT resolver_id,provider,verification_method FROM private.lf_evidence_resolver_registry_v1
   WHERE resolver_id ='LF_GITHUB_SOURCE_READBACK_V1' ORDER BY resolver_id
 LOOP
  out0:=jsonb_build_object('output_code',code0,'resolver_id',provider0.resolver_id,
   'fact_resolver_refs',jsonb_build_object(fact0,'fixture/competent-producer/profile-repository-readback'),
   'material_source',jsonb_build_object('mode','VERIFIED_LEDGER_READBACK','gate_code',gate0,'receipt_kind',kind0,'subject_type',subject0));
  d:=jsonb_build_object('step_id','init_execution','harness_action','ADMIT','event_code','EXECUTION_REGISTERED',
   'event_contract_sha256',(SELECT contract_sha256 FROM private.lf_event_type_contracts_v2 WHERE event_type='EXECUTION_REGISTERED'),
   'step_contract_sha256',(private.lf_execution_pin_current_v1(e,'STEP_CONTRACT_SET')).pin_payload->'steps'->>'init_execution',
   'producer_ref','public.fixture_stage_producer_v1(text)',
   'producer_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.fixture_stage_producer_v1(text)'::regprocedure),'UTF8')),'hex'),
   'normative_outputs',jsonb_build_array(out0));
  UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
  auth:=auth||jsonb_build_object('request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
  prep:=public.lf_execution_transition_decide_v1(e,'init_execution','ADMIT',auth);
  PERFORM pg_temp.ok(prep#>>'{occurrence_binding,phase}'='PREPARED','generic sealed occurrence '||prep::text);
  result0:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0);
  PERFORM pg_temp.ok(result0->>'reason'='FACT_MATERIAL_SOURCE_RECEIPT_NOT_UNIQUE','missing source denies '||result0::text);n:=n+1;

  INSERT INTO srcr_source_fixture(e,le,prepared,binding,source)
  SELECT e,le,prep,public.lf_execution_stage_context_v1(e,'init_execution','ADMIT')#>'{harness,producer_binding}',
    jsonb_build_object('execution_id',x.execution_id,'target_repo',x.target_repo,'target_path',x.target_path||'/SKILL.md')
  FROM public.lf_operation_execution x WHERE x.execution_id=e;
 END LOOP;
END $source_prepare$;
-- Pin the source in the database carrier before invoking the producer.
\set lf_srcr_source_head `git rev-parse HEAD`
UPDATE srcr_source_fixture SET source=source||jsonb_build_object('source_revision_required',:'lf_srcr_source_head');
SELECT jsonb_build_object('prepared',prepared,'binding',binding,'source',source)::text AS lf_srcr_source_input FROM srcr_source_fixture \gset
\setenv LF_SRCR_SOURCE_INPUT :lf_srcr_source_input
\set lf_srcr_source_result `python3 sandbox/lf_contract_gate_test/profile_execution_runtime/test_declared_profile_source_readback.py --pg17`
UPDATE srcr_source_fixture SET result=:'lf_srcr_source_result'::jsonb;
\setenv LF_SRCR_SOURCE_INPUT
DO $source_consume$
DECLARE f record; rb jsonb; a jsonb; m jsonb; proof jsonb; nr jsonb;
 gate0 text:='PRODUCER_READBACK'; kind0 text:='SOURCE_PRODUCER_READBACK'; subject0 text:='HARNESS_OCCURRENCE';
 cap text:='FIXTURE_D03_PRODUCER'; code0 text:='PROFILE_REPOSITORY_SOURCE';
BEGIN
 SELECT * INTO STRICT f FROM srcr_source_fixture;
 PERFORM pg_temp.ok(f.result#>>'{positive,validation,verdict}'='PASS','producer deterministic report PASS');
 PERFORM pg_temp.ok(jsonb_array_length(f.result->'negatives')=7 AND NOT EXISTS(
   SELECT 1 FROM jsonb_array_elements(f.result->'negatives') AS x(v)
   WHERE v#>>'{validation,verdict}' IS DISTINCT FROM 'FAIL' OR v->'producer_readback' IS DISTINCT FROM 'null'::jsonb),
   'all negative producer cases fail closed');
 rb:=f.result#>'{positive,producer_readback}';
 PERFORM pg_temp.ok(rb->'occurrence'=f.prepared->'occurrence','producer returns exact prepared occurrence');
 a:=public.fn_lf_evidence_ledger_anchor_v1(f.e,cap,gate0,kind0,subject0,rb#>>'{occurrence,event_id}',
   private.lf_sha256_jsonb_v1(rb),rb->>'source_head_sha',rb#>>'{occurrence,authority_receipt_ref}',
   'LF_GITHUB_SOURCE_READBACK_V1','GITHUB',f.result->>'provider_ref',
   'GITHUB_API_READBACK_PLUS_OFFLINE_HASH','VERIFIED',
   '{"provider_readback_verified":true,"digest_recomputed":true,"fixture_authority_only":true}',
   jsonb_build_object('producer_readback',rb),f.le);
 PERFORM pg_temp.ok(a->>'decision'='ANCHORED','actual producer output anchored through fixture Ledger');
 m:=private.lf_harness_prepare_fact_material_candidate_v1(f.e,'init_execution','ADMIT',f.prepared->>'receipt_sha256',code0);
 PERFORM pg_temp.ok(m->>'state'='MATERIAL_PREPARED'
   AND m#>'{material,facts,source_repository_binding_valid,value}'='true'::jsonb
   AND m->>'persisted'='false' AND m->>'effect_authority'='false','D03 consumes genuine source bytes projection '||m::text);
 nr:=public.fn_lf_evidence_ledger_anchor_v1(f.e,cap,'ADMIT','NORMATIVE_FACT_MATERIAL',subject0,rb#>>'{occurrence,event_id}',
   m->>'subject_sha256',rb->>'source_head_sha',rb#>>'{occurrence,authority_receipt_ref}',
   'LF_GITHUB_SOURCE_READBACK_V1','GITHUB',f.result->>'provider_ref',
   'GITHUB_API_READBACK_PLUS_OFFLINE_HASH','VERIFIED',
   '{"provider_readback_verified":true,"digest_recomputed":true,"fixture_authority_only":true}',
   jsonb_build_object('normative_fact_material',m->'material'),f.le);
 proof:=private.lf_harness_fact_receipt_binding_v1(f.e,'init_execution','ADMIT',f.prepared->>'receipt_sha256',
   'supabase://private/lf_evidence_ledger_v1/'||(nr->>'receipt_id')||'#'||(nr->>'receipt_sha256'));
 PERFORM pg_temp.ok(proof->>'state'='PRODUCER_MATERIAL_BOUND' AND proof->>'effect_authority'='false','existing binder consumes normative receipt '||proof::text);
 proof:=private.lf_harness_fact_receipt_binding_v1(f.e,'init_execution','ADMIT',f.prepared->>'receipt_sha256',
   'supabase://private/lf_evidence_ledger_v1/'||(a->>'receipt_id')||'#'||(a->>'receipt_sha256'));
 PERFORM pg_temp.ok(proof->>'reason'='FACT_PRODUCER_MATERIAL_MISMATCH','source cannot substitute normative receipt');
 RAISE NOTICE 'LF_SRCR_PROFILE_SOURCE_PRODUCER_PG17_PASS negatives=7 source_head=% fixture_authority_only=true effect_authority=false',rb->>'source_head_sha';
END $source_consume$;


-- Second source family: current canonical Supabase eligibility result.
-- The exact published function is loaded from its two migrations, not reimplemented.
-- Reduced registry rows and the formalization boundary are explicit fixtures.
CREATE TABLE public.lf_activos(codigo_activo text PRIMARY KEY,tipo_activo text,archived_at timestamptz,
  metadata jsonb,ruta_esperada text,runtime_estado text);
CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text PRIMARY KEY,descriptor_status text);
CREATE FUNCTION private.lf_profile_integral_admission_v1(text) RETURNS boolean LANGUAGE sql STABLE AS
 $$ SELECT $1='FIXTURE-SOURCE-CANONICAL' $$;
\set lf_canonical_definition `python3 sandbox/lf_contract_gate_test/profile_execution_runtime/test_declared_profile_canonical_source.py --definition`
SELECT :'lf_canonical_definition' \gexec
SELECT pg_temp.ok(encode(sha256(convert_to(pg_get_functiondef('public.lf_profile_execution_source_eligibility_v1(text)'::regprocedure),'UTF8')),'hex')
 = 'ce8514790b31484f1a94ef8c30b8f52d5aafee8aab15c7485cdff51c3975172a','exact live source eligibility body');
INSERT INTO public.lf_activos VALUES('FIXTURE-SOURCE-CANONICAL','PERFIL',NULL,
 '{"canonical_profile_key":"fixture_source_canonical","profile_slug":"systemic_root_cause_repair_lf","repo_path":"profiles/systemic_root_cause_repair_lf"}',
 'profiles/systemic_root_cause_repair_lf/SKILL.md','CANDIDATE_READ_ONLY');
INSERT INTO public.lf_profile_selection_registry_v1 VALUES('FIXTURE-SOURCE-CANONICAL','CURRENT');
CREATE TEMP TABLE srcr_canonical_fixture (e text, le text, prepared jsonb, binding jsonb, source jsonb, result jsonb);
DO $canonical_prepare$
DECLARE e text:='EXEC-SRCR-CANONICAL-'||gen_random_uuid()::text;
 le text:='EXEC-LEDGER-'||gen_random_uuid()::text; orch text:='EXEC-ORCH-'||gen_random_uuid()::text;
 cap text:='FIXTURE_D03_PRODUCER';
 plan text:=private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid()));
 revision text:=substr(private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())),1,40);
 auth jsonb:=jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
 d jsonb; out0 jsonb; prep jsonb; rb jsonb; result0 jsonb; a jsonb; receipt0 jsonb; proof jsonb;
 provider0 record; n int:=0; code0 text:='PROFILE_CANONICAL_SOURCE'; fact0 text:='source_canonical_resolution_valid';
 gate0 text:='PRODUCER_READBACK'; kind0 text:='SOURCE_PRODUCER_READBACK'; subject0 text:='HARNESS_OCCURRENCE';
BEGIN
 INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato) VALUES ('source_canonical_resolution_valid','boolean') ON CONFLICT DO NOTHING;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(e,'OP_GENERICA','PERFIL','FIXTURE-SOURCE-CANONICAL','cristhianlujan/claude-persona-lf-patch','profiles/systemic_root_cause_repair_lf','IN_PROGRESS',
   jsonb_build_object('executor_mode','GPT_NATIVE','capability_code',cap,'orchestrator_execution_id',orch,'plan_digest',plan)),
 (le,'OP_GENERICA','CAPABILITY',le,'fixture','fixture/ledger','IN_PROGRESS',
   jsonb_build_object('capability_code','EVIDENCE_LEDGER','orchestrator_execution_id',orch,'plan_digest',plan));
 INSERT INTO public.lf_capability_binding
 SELECT le,capability_code,version,manifest_sha256,'BOUND' FROM public.lf_capability_current WHERE capability_code='EVIDENCE_LEDGER';
 INSERT INTO private.lf_orchestrator_dispatch_receipts_v1 VALUES(orch,le,'EVIDENCE_LEDGER',plan);
 INSERT INTO public.lf_operation_execution_steps VALUES(e,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 PERFORM public.lf_execution_admit_v1(e);
 -- A non-PIP producer, already declared and verified by stage context.
 FOR provider0 IN SELECT resolver_id,provider,verification_method FROM private.lf_evidence_resolver_registry_v1
   WHERE resolver_id ='LF_SUPABASE_READBACK_V1' ORDER BY resolver_id
 LOOP
  out0:=jsonb_build_object('output_code',code0,'resolver_id',provider0.resolver_id,
   'fact_resolver_refs',jsonb_build_object(fact0,'fixture/competent-producer/profile-canonical-readback'),
   'material_source',jsonb_build_object('mode','VERIFIED_LEDGER_READBACK','gate_code',gate0,'receipt_kind',kind0,'subject_type',subject0));
  d:=jsonb_build_object('step_id','init_execution','harness_action','ADMIT','event_code','EXECUTION_REGISTERED',
   'event_contract_sha256',(SELECT contract_sha256 FROM private.lf_event_type_contracts_v2 WHERE event_type='EXECUTION_REGISTERED'),
   'step_contract_sha256',(private.lf_execution_pin_current_v1(e,'STEP_CONTRACT_SET')).pin_payload->'steps'->>'init_execution',
   'producer_ref','public.lf_profile_execution_source_eligibility_v1(text)',
   'producer_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.lf_profile_execution_source_eligibility_v1(text)'::regprocedure),'UTF8')),'hex'),
   'normative_outputs',jsonb_build_array(out0));
  UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
  auth:=auth||jsonb_build_object('request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
  prep:=public.lf_execution_transition_decide_v1(e,'init_execution','ADMIT',auth);
  PERFORM pg_temp.ok(prep#>>'{occurrence_binding,phase}'='PREPARED','generic sealed occurrence '||prep::text);
  result0:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0);
  PERFORM pg_temp.ok(result0->>'reason'='FACT_MATERIAL_SOURCE_RECEIPT_NOT_UNIQUE','missing source denies '||result0::text);n:=n+1;

  INSERT INTO srcr_canonical_fixture(e,le,prepared,binding,source)
  SELECT e,le,prep,public.lf_execution_stage_context_v1(e,'init_execution','ADMIT')#>'{harness,producer_binding}',
    jsonb_build_object('execution_id',x.execution_id,'profile_code',x.target_code,'target_path',x.target_path||'/SKILL.md')
  FROM public.lf_operation_execution x WHERE x.execution_id=e;
 END LOOP;
END $canonical_prepare$;

\set lf_canonical_source_head `git rev-parse HEAD`
UPDATE srcr_canonical_fixture SET source=source||jsonb_build_object('source_revision_required',:'lf_canonical_source_head');
CREATE TEMP TABLE canonical_payload(raw text, digest text, negatives jsonb);
INSERT INTO canonical_payload
 SELECT r::text,'sha256:'||encode(sha256(convert_to(r::text,'UTF8')),'hex'),'[]'::jsonb
 FROM public.lf_profile_execution_source_eligibility_v1('FIXTURE-SOURCE-CANONICAL') r;
UPDATE public.lf_profile_selection_registry_v1 SET descriptor_status='STALE_SOURCE_CHANGED';
UPDATE canonical_payload SET negatives=negatives||jsonb_build_array(public.lf_profile_execution_source_eligibility_v1('FIXTURE-SOURCE-CANONICAL')::text);
UPDATE public.lf_profile_selection_registry_v1 SET descriptor_status='CURRENT';
UPDATE public.lf_activos SET ruta_esperada='profiles/other/SKILL.md';
UPDATE canonical_payload SET negatives=negatives||jsonb_build_array(public.lf_profile_execution_source_eligibility_v1('FIXTURE-SOURCE-CANONICAL')::text);
UPDATE public.lf_activos SET ruta_esperada='profiles/systemic_root_cause_repair_lf/SKILL.md';
UPDATE public.lf_activos SET archived_at=clock_timestamp();
UPDATE canonical_payload SET negatives=negatives||jsonb_build_array(public.lf_profile_execution_source_eligibility_v1('FIXTURE-SOURCE-CANONICAL')::text);
UPDATE public.lf_activos SET archived_at=NULL;
SELECT jsonb_build_object('prepared',prepared,'binding',binding,'source',source,'readback',raw,
 'digest',digest,'negative_readbacks',negatives)::text AS lf_canonical_source_input
 FROM srcr_canonical_fixture CROSS JOIN canonical_payload \gset
\setenv LF_CANONICAL_SOURCE_INPUT :lf_canonical_source_input
\set lf_canonical_source_result `python3 sandbox/lf_contract_gate_test/profile_execution_runtime/test_declared_profile_canonical_source.py`
UPDATE srcr_canonical_fixture SET result=:'lf_canonical_source_result'::jsonb;
\setenv LF_CANONICAL_SOURCE_INPUT
DO $canonical_consume$
DECLARE f record; rb jsonb; a jsonb; m jsonb; proof jsonb; nr jsonb;
 gate0 text:='PRODUCER_READBACK'; kind0 text:='SOURCE_PRODUCER_READBACK'; subject0 text:='HARNESS_OCCURRENCE';
 cap text:='FIXTURE_D03_PRODUCER'; code0 text:='PROFILE_CANONICAL_SOURCE';
BEGIN
 SELECT * INTO STRICT f FROM srcr_canonical_fixture;
 PERFORM pg_temp.ok(f.result#>>'{positive,validation,verdict}'='PASS','producer deterministic report PASS');
 PERFORM pg_temp.ok(jsonb_array_length(f.result->'negatives')=9 AND NOT EXISTS(
   SELECT 1 FROM jsonb_array_elements(f.result->'negatives') AS x(v)
   WHERE v#>>'{validation,verdict}' IS DISTINCT FROM 'FAIL' OR v->'producer_readback' IS DISTINCT FROM 'null'::jsonb),
   'all negative producer cases fail closed');
 rb:=f.result#>'{positive,producer_readback}';
 PERFORM pg_temp.ok(rb->'occurrence'=f.prepared->'occurrence','producer returns exact prepared occurrence');
 a:=public.fn_lf_evidence_ledger_anchor_v1(f.e,cap,gate0,kind0,subject0,rb#>>'{occurrence,event_id}',
   private.lf_sha256_jsonb_v1(rb),rb->>'source_head_sha',rb#>>'{occurrence,authority_receipt_ref}',
   'LF_SUPABASE_READBACK_V1','SUPABASE',f.result->>'provider_ref',
   'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
   '{"provider_readback_verified":true,"digest_recomputed":true,"fixture_authority_only":true}',
   jsonb_build_object('producer_readback',rb),f.le);
 PERFORM pg_temp.ok(a->>'decision'='ANCHORED','actual producer output anchored through fixture Ledger');
 m:=private.lf_harness_prepare_fact_material_candidate_v1(f.e,'init_execution','ADMIT',f.prepared->>'receipt_sha256',code0);
 PERFORM pg_temp.ok(m->>'state'='MATERIAL_PREPARED'
   AND m#>'{material,facts,source_canonical_resolution_valid,value}'='true'::jsonb
   AND m->>'persisted'='false' AND m->>'effect_authority'='false','D03 consumes actual canonical source projection '||m::text);
 nr:=public.fn_lf_evidence_ledger_anchor_v1(f.e,cap,'ADMIT','NORMATIVE_FACT_MATERIAL',subject0,rb#>>'{occurrence,event_id}',
   m->>'subject_sha256',rb->>'source_head_sha',rb#>>'{occurrence,authority_receipt_ref}',
   'LF_SUPABASE_READBACK_V1','SUPABASE',f.result->>'provider_ref',
   'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
   '{"provider_readback_verified":true,"digest_recomputed":true,"fixture_authority_only":true}',
   jsonb_build_object('normative_fact_material',m->'material'),f.le);
 proof:=private.lf_harness_fact_receipt_binding_v1(f.e,'init_execution','ADMIT',f.prepared->>'receipt_sha256',
   'supabase://private/lf_evidence_ledger_v1/'||(nr->>'receipt_id')||'#'||(nr->>'receipt_sha256'));
 PERFORM pg_temp.ok(proof->>'state'='PRODUCER_MATERIAL_BOUND' AND proof->>'effect_authority'='false','existing binder consumes normative receipt '||proof::text);
 proof:=private.lf_harness_fact_receipt_binding_v1(f.e,'init_execution','ADMIT',f.prepared->>'receipt_sha256',
   'supabase://private/lf_evidence_ledger_v1/'||(a->>'receipt_id')||'#'||(a->>'receipt_sha256'));
 PERFORM pg_temp.ok(proof->>'reason'='FACT_PRODUCER_MATERIAL_MISMATCH','source cannot substitute normative receipt');
 RAISE NOTICE 'LF_SRCR_CANONICAL_SOURCE_PG17_PASS negatives=9 source_head=% fixture_authority_only=true effect_authority=false',rb->>'source_head_sha';
END $canonical_consume$;


-- Third/fourth source groups. Exact live view definitions verified by their
-- read-only SHA; reduced catalog and policy rows in the existing rollback.
-- No new runtime function, resolver, registry or operational authority.
ALTER TABLE public.lf_activos
 ADD COLUMN nombre_canonico text, ADD COLUMN subtipo_activo text,
 ADD COLUMN formato_nativo text, ADD COLUMN linea_codigo text,
 ADD COLUMN estado_documental text, ADD COLUMN estado_operativo text,
 ADD COLUMN nivel_control text, ADD COLUMN impacto_automatico text,
 ADD COLUMN version text, ADD COLUMN url text, ADD COLUMN owner_name text,
 ADD COLUMN ultima_revision text, ADD COLUMN source_row_number integer,
 ADD COLUMN migration_batch_id uuid, ADD COLUMN updated_at timestamptz;
CREATE TABLE public.norm_gov_inventario_decisiones(migration_batch_id uuid,id_activo text,
 decision_tipo text,efecto_migracion text);
CREATE VIEW public.v_lf_inventario_activo_limpio AS  SELECT a.codigo_activo,
    a.nombre_canonico,
    a.tipo_activo,
    a.subtipo_activo,
    a.formato_nativo,
    a.linea_codigo,
    a.estado_documental,
    a.estado_operativo,
    a.nivel_control,
    a.runtime_estado,
    a.impacto_automatico,
    a.version AS version_original,
        CASE
            WHEN a.version IS NULL OR btrim(a.version) = ''::text OR a.version = 'Sin versión en nombre'::text THEN 'PENDIENTE_NORMALIZACION'::text
            ELSE a.version
        END AS version_normalizada,
        CASE
            WHEN a.version IS NULL OR btrim(a.version) = ''::text OR a.version = 'Sin versión en nombre'::text THEN true
            ELSE false
        END AS requiere_limpieza_version,
    d.efecto_migracion AS decision_version,
    a.url,
    a.owner_name,
    a.ultima_revision,
    a.source_row_number,
    a.migration_batch_id,
    a.updated_at
   FROM lf_activos a
     LEFT JOIN norm_gov_inventario_decisiones d ON d.migration_batch_id = a.migration_batch_id AND d.id_activo = a.codigo_activo AND d.decision_tipo = 'VERSION_AMBIGUA'::text
  WHERE a.archived_at IS NULL AND (a.estado_operativo <> ALL (ARRAY['ELIMINADO'::text, 'ARCHIVADO'::text, 'BLOQUEADO'::text]));
CREATE VIEW public.v_lf_fuente_operativa AS  SELECT codigo_activo,
    nombre_canonico,
    tipo_activo,
    subtipo_activo,
    formato_nativo,
    linea_codigo,
    estado_documental,
    estado_operativo,
    nivel_control,
    runtime_estado,
    impacto_automatico,
    version_original,
    version_normalizada,
    requiere_limpieza_version,
    decision_version,
    url,
    owner_name,
    ultima_revision,
    source_row_number,
    migration_batch_id,
    updated_at
   FROM v_lf_inventario_activo_limpio;
SELECT pg_temp.ok(encode(sha256(convert_to(pg_get_viewdef('public.v_lf_fuente_operativa'::regclass,true),'UTF8')),'hex')
 = '07116f856dcb7b81ec113259f188fcdea28f279e435f24aa91fc3862478fd920','exact source view');
SELECT pg_temp.ok(encode(sha256(convert_to(pg_get_viewdef('public.v_lf_inventario_activo_limpio'::regclass,true),'UTF8')),'hex')
 = '26f7445fabd99ff2a65305b2530e5a48f1eba1425ce9204ad985dace0f52f1f4','exact underlying inventory view');
UPDATE public.lf_activos SET estado_operativo='READ_ONLY', estado_documental='CANDIDATO',
 migration_batch_id=gen_random_uuid() WHERE codigo_activo='FIXTURE-SOURCE-CANONICAL';
CREATE TABLE public.lf_policy_versions(policy_code text,policy_version text,policy_payload jsonb,
 policy_sha text,status text,superseded_at timestamptz);
\set lf_authority_policy `python3 sandbox/lf_contract_gate_test/profile_execution_runtime/test_declared_profile_authority_source.py --policy`
SELECT :'lf_authority_policy' \gexec
SELECT pg_temp.ok((SELECT policy_sha FROM public.lf_policy_versions WHERE status='ACTIVE')=
 '5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46','exact active source-policy payload');
\set lf_authority_projection `python3 sandbox/lf_contract_gate_test/profile_execution_runtime/test_declared_profile_authority_source.py --projection`
SELECT :'lf_authority_projection' \gexec
CREATE TEMP TABLE srcr_authority_fixture (e text, le text, prepared jsonb, binding jsonb, source jsonb, result jsonb);
DO $authority_prepare$
DECLARE e text:='EXEC-SRCR-AUTHORITY-'||gen_random_uuid()::text;
 le text:='EXEC-LEDGER-'||gen_random_uuid()::text; orch text:='EXEC-ORCH-'||gen_random_uuid()::text;
 cap text:='FIXTURE_D03_PRODUCER';
 plan text:=private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid()));
 revision text:=substr(private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())),1,40);
 auth jsonb:=jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
 d jsonb; out0 jsonb; prep jsonb; rb jsonb; result0 jsonb; a jsonb; receipt0 jsonb; proof jsonb;
 provider0 record; n int:=0; code0 text:='PROFILE_AUTHORITY_SOURCE'; fact0 text:='source_authority_supabase';
 gate0 text:='PRODUCER_READBACK'; kind0 text:='SOURCE_PRODUCER_READBACK'; subject0 text:='HARNESS_OCCURRENCE';
BEGIN
 INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato) VALUES ('source_authority_supabase','boolean'),('source_family_classified','boolean') ON CONFLICT DO NOTHING;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(e,'OP_GENERICA','PERFIL','FIXTURE-SOURCE-CANONICAL','cristhianlujan/claude-persona-lf-patch','profiles/systemic_root_cause_repair_lf','IN_PROGRESS',
   jsonb_build_object('executor_mode','GPT_NATIVE','capability_code',cap,'orchestrator_execution_id',orch,'plan_digest',plan)),
 (le,'OP_GENERICA','CAPABILITY',le,'fixture','fixture/ledger','IN_PROGRESS',
   jsonb_build_object('capability_code','EVIDENCE_LEDGER','orchestrator_execution_id',orch,'plan_digest',plan));
 INSERT INTO public.lf_capability_binding
 SELECT le,capability_code,version,manifest_sha256,'BOUND' FROM public.lf_capability_current WHERE capability_code='EVIDENCE_LEDGER';
 INSERT INTO private.lf_orchestrator_dispatch_receipts_v1 VALUES(orch,le,'EVIDENCE_LEDGER',plan);
 INSERT INTO public.lf_operation_execution_steps VALUES(e,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 PERFORM public.lf_execution_admit_v1(e);
 -- A non-PIP producer, already declared and verified by stage context.
 FOR provider0 IN SELECT resolver_id,provider,verification_method FROM private.lf_evidence_resolver_registry_v1
   WHERE resolver_id ='LF_SUPABASE_READBACK_V1' ORDER BY resolver_id
 LOOP
  out0:=jsonb_build_object('output_code',code0,'resolver_id',provider0.resolver_id,
   'fact_resolver_refs',jsonb_build_object(fact0,'fixture/competent-producer/profile-authority-readback','source_family_classified','fixture/competent-producer/profile-family-readback'),
   'material_source',jsonb_build_object('mode','VERIFIED_LEDGER_READBACK','gate_code',gate0,'receipt_kind',kind0,'subject_type',subject0));
  d:=jsonb_build_object('step_id','init_execution','harness_action','ADMIT','event_code','EXECUTION_REGISTERED',
   'event_contract_sha256',(SELECT contract_sha256 FROM private.lf_event_type_contracts_v2 WHERE event_type='EXECUTION_REGISTERED'),
   'step_contract_sha256',(private.lf_execution_pin_current_v1(e,'STEP_CONTRACT_SET')).pin_payload->'steps'->>'init_execution',
   'producer_ref','public.fixture_profile_authority_projection_v1(text)',
   'producer_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.fixture_profile_authority_projection_v1(text)'::regprocedure),'UTF8')),'hex'),
   'normative_outputs',jsonb_build_array(out0));
  UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
  auth:=auth||jsonb_build_object('request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
  prep:=public.lf_execution_transition_decide_v1(e,'init_execution','ADMIT',auth);
  PERFORM pg_temp.ok(prep#>>'{occurrence_binding,phase}'='PREPARED','generic sealed occurrence '||prep::text);
  result0:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0);
  PERFORM pg_temp.ok(result0->>'reason'='FACT_MATERIAL_SOURCE_RECEIPT_NOT_UNIQUE','missing source denies '||result0::text);n:=n+1;

  INSERT INTO srcr_authority_fixture(e,le,prepared,binding,source)
  SELECT e,le,prep,public.lf_execution_stage_context_v1(e,'init_execution','ADMIT')#>'{harness,producer_binding}',
    jsonb_build_object('execution_id',x.execution_id,'profile_code',x.target_code,'target_type',x.target_type,'policy_version','v1.4-transversal-supabase-authority-visual-support','policy_sha','5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46')
  FROM public.lf_operation_execution x WHERE x.execution_id=e;
 END LOOP;
END $authority_prepare$;


\set lf_authority_source_head `git rev-parse HEAD`
UPDATE srcr_authority_fixture SET source=source||jsonb_build_object('source_revision_required',:'lf_authority_source_head');
CREATE TEMP TABLE authority_payload(raw text,digest text,negatives jsonb);
INSERT INTO authority_payload
 SELECT r::text,'sha256:'||encode(sha256(convert_to(r::text,'UTF8')),'hex'),'[]'::jsonb
 FROM public.fixture_profile_authority_projection_v1('FIXTURE-SOURCE-CANONICAL') r;
-- Each negative is produced by the same query on an independent fixture mutation.
UPDATE public.lf_activos SET tipo_activo='IMAGE_ASSET' WHERE codigo_activo='FIXTURE-SOURCE-CANONICAL';
UPDATE authority_payload SET negatives=negatives||jsonb_build_array(public.fixture_profile_authority_projection_v1('FIXTURE-SOURCE-CANONICAL')::text);
UPDATE public.lf_activos SET tipo_activo='PERFIL',archived_at=clock_timestamp() WHERE codigo_activo='FIXTURE-SOURCE-CANONICAL';
UPDATE authority_payload SET negatives=negatives||jsonb_build_array(public.fixture_profile_authority_projection_v1('FIXTURE-SOURCE-CANONICAL')::text);
UPDATE public.lf_activos SET archived_at=NULL WHERE codigo_activo='FIXTURE-SOURCE-CANONICAL';
INSERT INTO public.norm_gov_inventario_decisiones SELECT migration_batch_id,codigo_activo,'VERSION_AMBIGUA','FIXTURE'
 FROM public.lf_activos WHERE codigo_activo='FIXTURE-SOURCE-CANONICAL';
INSERT INTO public.norm_gov_inventario_decisiones SELECT * FROM public.norm_gov_inventario_decisiones;
UPDATE authority_payload SET negatives=negatives||jsonb_build_array(public.fixture_profile_authority_projection_v1('FIXTURE-SOURCE-CANONICAL')::text);
DELETE FROM public.norm_gov_inventario_decisiones;
UPDATE public.lf_policy_versions SET status='SUPERSEDED';
UPDATE authority_payload SET negatives=negatives||jsonb_build_array(public.fixture_profile_authority_projection_v1('FIXTURE-SOURCE-CANONICAL')::text);
UPDATE public.lf_policy_versions SET status='ACTIVE';
INSERT INTO public.lf_policy_versions SELECT * FROM public.lf_policy_versions;
UPDATE authority_payload SET negatives=negatives||jsonb_build_array(public.fixture_profile_authority_projection_v1('FIXTURE-SOURCE-CANONICAL')::text);
DELETE FROM public.lf_policy_versions WHERE ctid=(SELECT ctid FROM public.lf_policy_versions LIMIT 1);
UPDATE public.lf_policy_versions SET policy_payload=jsonb_set(policy_payload,'{operational_authority_contract,google_drive,authority}','true'::jsonb);
UPDATE authority_payload SET negatives=negatives||jsonb_build_array(public.fixture_profile_authority_projection_v1('FIXTURE-SOURCE-CANONICAL')::text);
UPDATE public.lf_policy_versions SET policy_sha=encode(sha256(convert_to(policy_payload::text,'UTF8')),'hex');
UPDATE authority_payload SET negatives=negatives||jsonb_build_array(public.fixture_profile_authority_projection_v1('FIXTURE-SOURCE-CANONICAL')::text);
SELECT jsonb_build_object('prepared',prepared,'binding',binding,'source',source,'readback',raw,
 'digest',digest,'negative_readbacks',negatives)::text AS lf_authority_source_input
 FROM srcr_authority_fixture CROSS JOIN authority_payload \gset
\setenv LF_AUTHORITY_SOURCE_INPUT :lf_authority_source_input
\set lf_authority_source_result `python3 sandbox/lf_contract_gate_test/profile_execution_runtime/test_declared_profile_authority_source.py`
UPDATE srcr_authority_fixture SET result=:'lf_authority_source_result'::jsonb;
\setenv LF_AUTHORITY_SOURCE_INPUT
DO $authority_consume$
DECLARE f record; rb jsonb; a jsonb; m jsonb; proof jsonb; nr jsonb;
 gate0 text:='PRODUCER_READBACK'; kind0 text:='SOURCE_PRODUCER_READBACK'; subject0 text:='HARNESS_OCCURRENCE';
 cap text:='FIXTURE_D03_PRODUCER'; code0 text:='PROFILE_AUTHORITY_SOURCE';
BEGIN
 SELECT * INTO STRICT f FROM srcr_authority_fixture;
 PERFORM pg_temp.ok(f.result#>>'{positive,validation,verdict}'='PASS','producer deterministic report PASS');
 PERFORM pg_temp.ok(jsonb_array_length(f.result->'negatives')=14 AND NOT EXISTS(
   SELECT 1 FROM jsonb_array_elements(f.result->'negatives') AS x(v)
   WHERE v#>>'{validation,verdict}' IS DISTINCT FROM 'FAIL' OR v->'producer_readback' IS DISTINCT FROM 'null'::jsonb),
   'all negative producer cases fail closed');
 rb:=f.result#>'{positive,producer_readback}';
 PERFORM pg_temp.ok(rb->'occurrence'=f.prepared->'occurrence','producer returns exact prepared occurrence');
 a:=public.fn_lf_evidence_ledger_anchor_v1(f.e,cap,gate0,kind0,subject0,rb#>>'{occurrence,event_id}',
   private.lf_sha256_jsonb_v1(rb),rb->>'source_head_sha',rb#>>'{occurrence,authority_receipt_ref}',
   'LF_SUPABASE_READBACK_V1','SUPABASE',f.result->>'provider_ref',
   'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
   '{"provider_readback_verified":true,"digest_recomputed":true,"fixture_authority_only":true}',
   jsonb_build_object('producer_readback',rb),f.le);
 PERFORM pg_temp.ok(a->>'decision'='ANCHORED','actual producer output anchored through fixture Ledger');
 m:=private.lf_harness_prepare_fact_material_candidate_v1(f.e,'init_execution','ADMIT',f.prepared->>'receipt_sha256',code0);
 PERFORM pg_temp.ok(m->>'state'='MATERIAL_PREPARED'
   AND m#>'{material,facts,source_authority_supabase,value}'='true'::jsonb
   AND m#>'{material,facts,source_family_classified,value}'='true'::jsonb
   AND m->>'persisted'='false' AND m->>'effect_authority'='false','D03 consumes both exact authority and family facts '||m::text);
 nr:=public.fn_lf_evidence_ledger_anchor_v1(f.e,cap,'ADMIT','NORMATIVE_FACT_MATERIAL',subject0,rb#>>'{occurrence,event_id}',
   m->>'subject_sha256',rb->>'source_head_sha',rb#>>'{occurrence,authority_receipt_ref}',
   'LF_SUPABASE_READBACK_V1','SUPABASE',f.result->>'provider_ref',
   'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
   '{"provider_readback_verified":true,"digest_recomputed":true,"fixture_authority_only":true}',
   jsonb_build_object('normative_fact_material',m->'material'),f.le);
 proof:=private.lf_harness_fact_receipt_binding_v1(f.e,'init_execution','ADMIT',f.prepared->>'receipt_sha256',
   'supabase://private/lf_evidence_ledger_v1/'||(nr->>'receipt_id')||'#'||(nr->>'receipt_sha256'));
 PERFORM pg_temp.ok(proof->>'state'='PRODUCER_MATERIAL_BOUND' AND proof->>'effect_authority'='false','existing binder consumes normative receipt '||proof::text);
 proof:=private.lf_harness_fact_receipt_binding_v1(f.e,'init_execution','ADMIT',f.prepared->>'receipt_sha256',
   'supabase://private/lf_evidence_ledger_v1/'||(a->>'receipt_id')||'#'||(a->>'receipt_sha256'));
 PERFORM pg_temp.ok(proof->>'reason'='FACT_PRODUCER_MATERIAL_MISMATCH','source cannot substitute normative receipt');
 RAISE NOTICE 'LF_SRCR_AUTHORITY_FAMILY_PG17_PASS negatives=14 source_head=% fixture_authority_only=true effect_authority=false',rb->>'source_head_sha';
END $authority_consume$;
