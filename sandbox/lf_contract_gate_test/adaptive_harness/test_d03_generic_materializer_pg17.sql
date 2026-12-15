-- Runs after the existing D03 regression within the same rolled-back PG17 transaction.
-- All identities and provider/orchestrator authority are explicit fixtures.
-- Exact release installed before legacy regression.
\ir d03_ledger_invoker_candidate.sql
DO $generic$
DECLARE e text:='EXEC-GENERIC-'||gen_random_uuid()::text;
 le text:='EXEC-LEDGER-'||gen_random_uuid()::text; orch text:='EXEC-ORCH-'||gen_random_uuid()::text;
 cap text:='FIXTURE_D03_PRODUCER';
 plan text:=private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid()));
 revision text:=substr(private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())),1,40);
 auth jsonb:=jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
 d jsonb; out0 jsonb; prep jsonb; rb jsonb; result0 jsonb; a jsonb; receipt0 jsonb; proof jsonb;
 provider0 record; n int:=0; inv_n int:=0; external_n int:=0; external_inv_n int:=0; inv0 jsonb; replay0 jsonb; code0 text:='GENERIC_SOURCE'; fact0 text:='costo_cero_acreditado';
 gate0 text:='PRODUCER_READBACK'; kind0 text:='SOURCE_PRODUCER_READBACK'; subject0 text:='HARNESS_OCCURRENCE';
BEGIN
 INSERT INTO private.lf_evidence_resolver_registry_v1 VALUES
 ('LF_GITHUB_SOURCE_READBACK_V1',true,'TRUSTED_PROVIDER_BOUND','GITHUB','GITHUB_API_READBACK_PLUS_OFFLINE_HASH'),
 ('LF_GOVERNED_EXTERNAL_DRIVE_READBACK_CANDIDATE_V1',true,'TRUSTED_PROVIDER_BOUND','GOVERNED_EXTERNAL','GOOGLE_DRIVE_API_READBACK_PLUS_OFFLINE_HASH');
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
   WHERE resolver_id IN ('LF_GITHUB_SOURCE_READBACK_V1','LF_SUPABASE_READBACK_V1','LF_GOVERNED_EXTERNAL_DRIVE_READBACK_CANDIDATE_V1')
   ORDER BY (provider='GOVERNED_EXTERNAL'),resolver_id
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
  inv0:=private.lf_harness_anchor_declared_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0,auth->>'authority_receipt_ref');
  PERFORM pg_temp.ok(inv0->>'reason'='FACT_MATERIAL_SOURCE_RECEIPT_NOT_UNIQUE','invoker missing source refused');inv_n:=inv_n+1;
  rb:=jsonb_build_object('schema_version','LF_DECLARED_PRODUCER_READBACK_V1','occurrence',prep->'occurrence',
    'output_code',code0,'producer_revision',prep#>>'{occurrence,operation_revision_sha256}',
    'producer_digest',d->>'producer_definition_sha256','resolver_id',provider0.resolver_id,
    'source_head_sha',revision,'fixture_only',false,'effect_authority',false,
    'facts',jsonb_build_object(fact0,jsonb_build_object('resolver_ref','fixture/competent-producer/readback','value',true)));
  -- Real canonical writer/guard, locally seeded authority. No official receipt.
  a:=public.fn_lf_evidence_ledger_anchor_v1(e,cap,gate0,kind0,subject0,prep#>>'{occurrence,event_id}',
   private.lf_sha256_jsonb_v1(rb),revision,prep#>>'{occurrence,authority_receipt_ref}',provider0.resolver_id,
   provider0.provider,CASE WHEN provider0.provider='GITHUB' THEN 'github://fixture/repo@'||revision||'/source' WHEN provider0.provider='GOVERNED_EXTERNAL' THEN 'drive://files/fixture-file/revisions/fixture-revision' ELSE 'supabase://fixture/source' END,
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
  -- Exercise the actual internal invoker, not a hand-built normative anchor.
  inv0:=private.lf_harness_anchor_declared_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0,'github-oidc://fixture/repo/actions/runs/2');
  PERFORM pg_temp.ok(inv0->>'reason'='MATERIAL_OCCURRENCE_AUTHORITY_MISMATCH','foreign authority refused');inv_n:=inv_n+1;
  inv0:=private.lf_harness_anchor_declared_material_candidate_v1(e,'init_execution','ADMIT',repeat('0',64),code0,auth->>'authority_receipt_ref');
  PERFORM pg_temp.ok(inv0->>'reason'='MATERIAL_OCCURRENCE_NOT_UNIQUE','foreign seal refused');inv_n:=inv_n+1;
  DELETE FROM private.lf_orchestrator_dispatch_receipts_v1 WHERE consumer_execution_id=le;
  inv0:=private.lf_harness_anchor_declared_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0,auth->>'authority_receipt_ref');
  PERFORM pg_temp.ok(inv0->>'reason'='MATERIAL_LEDGER_DISPATCH_NOT_UNIQUE','missing dispatch refused');inv_n:=inv_n+1;
  INSERT INTO private.lf_orchestrator_dispatch_receipts_v1 VALUES(orch,le,'EVIDENCE_LEDGER',plan);
  inv0:=private.lf_harness_anchor_declared_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0,auth->>'authority_receipt_ref');
  PERFORM pg_temp.ok(inv0->>'state'='PRODUCER_MATERIAL_BOUND' AND inv0#>>'{anchor,decision}'='ANCHORED'
    AND inv0->'effect_authority'='false'::jsonb
    AND inv0->>'source_ledger_ref'='supabase://private/lf_evidence_ledger_v1/'||(a->>'receipt_id')||'#'||(a->>'receipt_sha256'),
    'canonical anchor and binder reached by invoker '||inv0::text);inv_n:=inv_n+1;
  receipt0:=inv0->'anchor';
  replay0:=private.lf_harness_anchor_declared_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',code0,auth->>'authority_receipt_ref');
  PERFORM pg_temp.ok(replay0#>>'{anchor,decision}'='IDEMPOTENT_REPLAY' AND replay0->>'ledger_ref'=inv0->>'ledger_ref','exact replay');inv_n:=inv_n+1;
  proof:=private.lf_harness_fact_receipt_binding_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',inv0->>'ledger_ref');
  PERFORM pg_temp.ok(proof->>'state'='PRODUCER_MATERIAL_BOUND' AND proof->>'effect_authority'='false','existing binder reused '||proof::text);n:=n+1;
  proof:=private.lf_harness_fact_receipt_binding_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',
   'supabase://private/lf_evidence_ledger_v1/'||(a->>'receipt_id')||'#'||(a->>'receipt_sha256'));
  PERFORM pg_temp.ok(proof->>'reason'='FACT_PRODUCER_MATERIAL_MISMATCH','source is not normative receipt');n:=n+1;
  result0:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',repeat('0',64),code0);
  PERFORM pg_temp.ok(result0->>'reason'='FACT_MATERIAL_OCCURRENCE_UNRESOLVED','foreign occurrence');n:=n+1;
  IF provider0.provider='GOVERNED_EXTERNAL' THEN
   external_n:=n-20; external_inv_n:=inv_n-12;
   PERFORM pg_temp.ok(external_n=10 AND external_inv_n=6,'external provider fixture coverage');
   n:=n-external_n; inv_n:=inv_n-external_inv_n;
  END IF;
 END LOOP;
 RAISE NOTICE 'LF_D03_GOVERNED_EXTERNAL_LEDGER_FIXTURE_PASS material_cases=% invoker_cases=% fixture_only=true effect_authority=false',external_n,external_inv_n;
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role','private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)','EXECUTE'),'ACL unchanged');n:=n+1;
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role','private.lf_harness_anchor_declared_material_candidate_v1(text,text,text,text,text,text)','EXECUTE'),'invoker private ACL');inv_n:=inv_n+1;
 PERFORM pg_temp.ok(inv_n=13,'complete invoker qualification');
 RAISE NOTICE 'LF_D03_LEDGER_INVOKER_CANDIDATE_PASS cases=% fixture_only=true effect_authority=false',inv_n;
 RAISE NOTICE 'LF_D03_GENERIC_MATERIALIZER_PASS cases=% fixture_only=true effect_authority=false',n;
END $generic$;
