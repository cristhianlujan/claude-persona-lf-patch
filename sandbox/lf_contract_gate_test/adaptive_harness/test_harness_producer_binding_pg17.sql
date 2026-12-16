-- Run after the existing lifecycle/receipt-binding proof, in its same PG17 session.
-- The registry/provenance rows below are explicit fixture authority; no live attestation.
BEGIN;
SET LOCAL client_min_messages=notice;
CREATE FUNCTION public.fixture_stage_producer_v1(text) RETURNS text LANGUAGE sql AS $$ SELECT $1 $$;
CREATE FUNCTION private.fixture_stage_recorder_v1(text) RETURNS text LANGUAGE sql AS $$ SELECT $1 $$;
CREATE TABLE public.v_lf_event_contract_provenance_effective_v4(event_type text,contract_version int,contract_sha256 text,provenance_valid boolean);
INSERT INTO public.v_lf_event_contract_provenance_effective_v4
 SELECT event_type,contract_version,contract_sha256,true FROM private.lf_event_type_contracts_v2 WHERE active;
CREATE TEMP TABLE binding_fixture(execution_id text, declaration jsonb);
DO $setup$
DECLARE e text:='EXEC-PRODUCER-'||gen_random_uuid()::text; d jsonb; c jsonb;
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(e,'OP_GENERICA','PERFIL','FIXTURE-PRODUCER','fixture','profiles/fixture','IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}');
 INSERT INTO public.lf_operation_execution_steps VALUES(e,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 PERFORM public.lf_execution_admit_v1(e);
 d:=jsonb_build_object('step_id','design','harness_action','ENTER','event_code','STEP_EVIDENCE',
 'event_contract_sha256',(SELECT contract_sha256 FROM private.lf_event_type_contracts_v2 WHERE event_type='STEP_EVIDENCE'),
 'step_contract_sha256',(private.lf_execution_pin_current_v1(e,'STEP_CONTRACT_SET')).pin_payload->'steps'->>'design',
 'producer_ref','public.fixture_stage_producer_v1(text)',
 'producer_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.fixture_stage_producer_v1(text)'::regprocedure),'UTF8')),'hex'),
 'recorder_core_ref','private.fixture_stage_recorder_v1(text)',
 'recorder_core_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('private.fixture_stage_recorder_v1(text)'::regprocedure),'UTF8')),'hex'));
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
 INSERT INTO binding_fixture VALUES(e,d);
 c:=public.lf_execution_stage_context_v1(e,'design','RETRY');
 PERFORM pg_temp.ok(c#>>'{event,state}'='PRESENT','baseline accepts same generic event with undeclared action');
END $setup$;
\i :producer_binding_candidate
DO $test$
DECLARE e text; d jsonb; r jsonb; n int:=0; prior_revision text;
 prepared jsonb; ref0 text; id0 uuid; material0 jsonb; proof jsonb;
BEGIN
 SELECT execution_id,declaration INTO STRICT e,d FROM binding_fixture;
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,state}'='DECLARATION_VERIFIED'
 AND r#>>'{harness,producer_binding,effect_authority}'='false'
 AND r#>>'{harness,producer_binding,occurrence_authority_verified}'='false','positive exact producer and recorder '||r::text);n:=n+1;
 r:=public.lf_execution_stage_context_v1(e,'design','RETRY');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EXACT_EVENT_ACTION_DECLARATION_NOT_UNIQUE','wrong action denied '||r::text);n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d,d)) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EXACT_EVENT_ACTION_DECLARATION_NOT_UNIQUE','duplicate declaration denied');n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d||jsonb_build_object('step_contract_sha256',repeat('0',64)))) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='PRODUCER_STEP_PIN_MISMATCH','wrong step pin');n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d||jsonb_build_object('producer_definition_sha256',repeat('0',64)))) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EVENT_PRODUCER_DEFINITION_UNVERIFIED','wrong producer hash');n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d||jsonb_build_object('producer_ref','public.nonexistent_fixture(text)'))) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EVENT_PRODUCER_DEFINITION_UNVERIFIED','unresolved producer');n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d||jsonb_build_object('recorder_core_definition_sha256',repeat('0',64)))) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EVENT_RECORDER_DEFINITION_UNVERIFIED','wrong recorder hash');n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
 UPDATE public.v_lf_event_contract_provenance_effective_v4 SET provenance_valid=false WHERE event_type='STEP_EVIDENCE';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EVENT_PROVENANCE_UNVERIFIED','provenance absent');n:=n+1;
 UPDATE public.v_lf_event_contract_provenance_effective_v4 SET provenance_valid=true WHERE event_type='STEP_EVIDENCE';
 SELECT sha INTO prior_revision FROM public.rev WHERE op='OP_GENERICA';
 UPDATE public.rev SET sha=repeat('0',64) WHERE op='OP_GENERICA';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='OPERATION_REVISION_PIN_MISMATCH','revision changed');n:=n+1;
 UPDATE public.rev SET sha=prior_revision WHERE op='OP_GENERICA';
 r:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
 jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',repeat('1',64)));
 PERFORM pg_temp.ok(r#>>'{stage_context,harness,producer_binding,state}'='DECLARATION_VERIFIED'
 AND r->>'effect_authority'='false'
 AND EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 x WHERE x.receipt_sha256=r->>'receipt_sha256'
 AND x.decision_material#>>'{stage_context,harness,producer_binding,state}'='DECLARATION_VERIFIED'),
 'actual transition receipt consumes verified declaration without effect grant '||r::text);n:=n+1;
 PERFORM pg_temp.ok(has_function_privilege('service_role','public.lf_execution_stage_context_v1(text,text,text)','EXECUTE')
 AND NOT has_function_privilege('anon','public.lf_execution_stage_context_v1(text,text,text)','EXECUTE'),'ACL unchanged');n:=n+1;
 RAISE NOTICE 'LF_HARNESS_D03_D04_PRODUCER_BINDING_PG17_PASS cases=% fixture_only=true effect_authority=false',n;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d,d||jsonb_build_object('harness_action','COMPLETE'))) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{event,state}'='PRESENT' AND r#>>'{harness,producer_binding,state}'='DECLARATION_VERIFIED','shared event first action');
 r:=public.lf_execution_stage_context_v1(e,'design','COMPLETE');
 PERFORM pg_temp.ok(r#>>'{event,state}'='PRESENT' AND r#>>'{harness,producer_binding,state}'='DECLARATION_VERIFIED','shared event second action');
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d,d)) WHERE contract_code='CONTRACT-OP';
 r:=public.lf_execution_stage_context_v1(e,'design','ENTER');
 PERFORM pg_temp.ok(r#>>'{harness,producer_binding,reason}'='EXACT_EVENT_ACTION_DECLARATION_NOT_UNIQUE','duplicate action still denied');
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
 RAISE NOTICE 'LF_D03_SHARED_EVENT_ACTION_PASS cases=3 fixture_only=true';
 -- Bind a real prepared transition row to an exact ledger subject in this fixture.
 -- Fixture provider status is not a live actor/semantic authority attestation.


 d:=d||jsonb_build_object('normative_outputs',jsonb_build_array(jsonb_build_object(
   'output_code','FIXTURE_OUTPUT','resolver_id','FIXTURE_RESOLVER',
   'fact_resolver_refs','{"costo_cero_acreditado":"fixture/output"}'::jsonb)));
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d)) WHERE contract_code='CONTRACT-OP';
 prepared:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
   jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',repeat('2',64)));
 PERFORM pg_temp.ok(prepared#>>'{occurrence_binding,phase}'='PREPARED','sealed occurrence');
 ref0:=pg_temp.fixture_receipt(prepared->'occurrence',true);
 id0:=split_part(split_part(ref0,'#',1),'/',5)::uuid;
 SELECT receipt_payload->'normative_fact_material' INTO STRICT material0 FROM private.lf_evidence_ledger_v1 WHERE receipt_id=id0;
 material0:=material0||jsonb_build_object('producer_revision',prepared#>>'{occurrence,operation_revision_sha256}',
   'producer_digest',d->>'producer_definition_sha256');
 UPDATE private.lf_evidence_ledger_v1 SET receipt_payload=jsonb_set(receipt_payload,'{normative_fact_material}',material0),
 subject_sha256=encode(sha256(convert_to(material0::text,'UTF8')),'hex') WHERE receipt_id=id0;
 proof:=private.lf_harness_fact_receipt_binding_v1(e,'design','ENTER',prepared->>'receipt_sha256',ref0);
 PERFORM pg_temp.ok(proof->>'state'='PRODUCER_MATERIAL_BOUND' AND proof->>'effect_authority'='false'
  AND proof->>'fact_authority_verified'='false','exact producer material only '||proof::text);
 r:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
   jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1',
      'request_sha256',repeat('3',64),'event_id',prepared#>>'{occurrence,event_id}'),
   '{}'::jsonb,jsonb_build_object('fact',ref0));
 PERFORM pg_temp.ok(r#>>'{normative_direct,producer_binding_receipts,0,state}'='PRODUCER_MATERIAL_BOUND'
   AND r->>'effect_authority'='false','transition consumes producer proof '||r::text);
 proof:=private.lf_harness_fact_receipt_binding_v1(e,'design','ENTER',repeat('0',64),ref0);
 PERFORM pg_temp.ok(proof->>'reason'='FACT_OCCURRENCE_UNRESOLVED','foreign prepared receipt');
 proof:=private.lf_harness_fact_receipt_binding_v1(e,'design','ENTER',prepared->>'receipt_sha256',left(ref0,length(ref0)-64)||repeat('0',64));
 PERFORM pg_temp.ok(proof->>'reason'='FACT_LEDGER_READBACK_UNVERIFIED','ledger digest drift');
 UPDATE private.lf_evidence_ledger_v1 SET verification_state='ANCHORED' WHERE receipt_id=id0;
 proof:=private.lf_harness_fact_receipt_binding_v1(e,'design','ENTER',prepared->>'receipt_sha256',ref0);
 PERFORM pg_temp.ok(proof->>'reason'='FACT_LEDGER_READBACK_UNVERIFIED','unverified ledger');
 UPDATE private.lf_evidence_ledger_v1 SET verification_state='VERIFIED',
 receipt_payload=jsonb_set(receipt_payload,'{normative_fact_material,producer_digest}',to_jsonb(repeat('0',64))) WHERE receipt_id=id0;
 proof:=private.lf_harness_fact_receipt_binding_v1(e,'design','ENTER',prepared->>'receipt_sha256',ref0);
 PERFORM pg_temp.ok(proof->>'reason'='FACT_PRODUCER_MATERIAL_MISMATCH','wrong producer');
 material0:=jsonb_set(material0,'{facts,costo_cero_acreditado,resolver_ref}','"fixture/foreign"'::jsonb);
 UPDATE private.lf_evidence_ledger_v1 SET receipt_payload=jsonb_set(receipt_payload,'{normative_fact_material}',material0),
 subject_sha256=encode(sha256(convert_to(material0::text,'UTF8')),'hex') WHERE receipt_id=id0;
 proof:=private.lf_harness_fact_receipt_binding_v1(e,'design','ENTER',prepared->>'receipt_sha256',ref0);
 PERFORM pg_temp.ok(proof->>'reason'='FACT_OUTPUT_RESOLVER_MISMATCH','foreign fact resolver');
 r:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
   jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1',
      'request_sha256',repeat('4',64),'event_id',prepared#>>'{occurrence,event_id}'),
   '{}'::jsonb,jsonb_build_object('fact',ref0));
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'FACT_OUTPUT_RESOLVER_MISMATCH'
    AND r->>'effect_authority'='false','transition rejects crossed producer proof '||r::text);
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role','private.lf_harness_fact_receipt_binding_v1(text,text,text,text,text)','EXECUTE'),
 'no new actor grant');
 -- The preceding fixture explicitly maps design to an effect stage. Exercise
 -- missing evidence and absence of the declared producer without weakening the hold.
 PERFORM pg_temp.ok((SELECT effect_stage FROM private.lf_lifecycle_stages_v1
   WHERE stage=private.lf_step_stage_v1('OP_GENERICA','design')),'fixture effect stage');
 r:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
   jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1',
      'request_sha256',repeat('5',64),'event_id',prepared#>>'{occurrence,event_id}'));
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'FACT_OUTPUT_EVIDENCE_MISSING'
    AND r#>>'{normative_direct,status}'='NOT_EVALUATED' AND r->>'effect_authority'='false',
    'declared outputs cannot advance with empty evidence '||r::text);
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d-'normative_outputs')) WHERE contract_code='CONTRACT-OP';
 prepared:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
   jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',repeat('6',64)));
 ref0:=pg_temp.fixture_receipt(prepared->'occurrence',true);
 r:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
   jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1',
      'request_sha256',repeat('7',64),'event_id',prepared#>>'{occurrence,event_id}'),'{}',jsonb_build_object('fact',ref0));
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'FACT_OUTPUT_UNDECLARED'
    AND r#>>'{normative_direct,status}'='NOT_EVALUATED' AND r->'codes' ? 'LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED',
    'undeclared output cannot bypass binding '||r::text);
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array((d-'normative_outputs')||jsonb_build_object('producer_definition_sha256',repeat('0',64)))) WHERE contract_code='CONTRACT-OP';
 prepared:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
   jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',repeat('8',64)));
 r:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
   jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1',
      'request_sha256',repeat('9',64),'event_id',prepared#>>'{occurrence,event_id}'));
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'FACT_PRODUCER_UNDECLARED'
    AND r->'codes' ? 'LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED',
    'unverified producer cannot reach calculator at effect '||r::text);
 RAISE NOTICE 'LF_HARNESS_FACT_RECEIPT_BINDING_CANDIDATE cases=12 fixture_only=true effect_authority=false';
 -- A real context comparison, in the disposable fixture only. Even a bound
 -- authenticated transport may not turn the existing NO_EFFECT rule into permission.
 DECLARE
  caller jsonb; req jsonb; bound jsonb; replay jsonb; wrong jsonb;
 BEGIN
  caller:=jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',
   'repository','fixture/repo','workflow_ref','fixture/repo/.github/workflows/native.yml@refs/heads/main',
   'workflow_sha',left(private.lf_sha256_jsonb_v1(to_jsonb(e)),40),
   'run_id',(extract(epoch from clock_timestamp())*1000000)::bigint::text);
  UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object(
   'governed_caller_method',caller->>'method','caller_repository',caller->>'repository',
   'caller_workflow_ref',caller->>'workflow_ref','caller_workflow_sha',caller->>'workflow_sha')
   WHERE execution_id=e;
  req:=jsonb_build_object('authority_receipt_ref','github-oidc://'||(caller->>'repository')||'/actions/runs/'||(caller->>'run_id'),
   'request_sha256',private.lf_sha256_jsonb_v1(caller),'authenticated_caller',caller);
  bound:=public.lf_execution_transition_decide_v1(e,'design','ENTER',req);
  PERFORM pg_temp.ok(bound#>>'{transport,execution_context_bound}'='true'
   AND bound#>'{transport,authenticated_caller}'=caller
   AND bound->>'effect_authority'='false' AND bound->>'decision'='BLOCK','D04 bound transport is not effect authority');
  replay:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
   req||jsonb_build_object('event_id',bound#>>'{occurrence,event_id}'));
  PERFORM pg_temp.ok(replay#>>'{transport,execution_context_bound}'='true' AND replay->>'effect_authority'='false',
   'D04 sealed matching transport remains blocked');
  wrong:=public.lf_execution_transition_decide_v1(e,'design','ENTER',
   jsonb_set(req,'{authenticated_caller,workflow_sha}',to_jsonb(left(private.lf_sha256_jsonb_v1(to_jsonb(req)),40)))
    ||jsonb_build_object('event_id',bound#>>'{occurrence,event_id}'));
  PERFORM pg_temp.ok(wrong#>>'{transport,execution_context_bound}'='false'
   AND wrong->'codes' ? 'LIFECYCLE_EFFECT_OCCURRENCE_CONTEXT_UNBOUND'
   AND wrong->>'effect_authority'='false','D04 crossed workflow cannot be bound');
  RAISE NOTICE 'LF_D04_AUTHENTICATED_TRANSPORT_CONTEXT_PASS cases=3 fixture_only=true effect_authority=false';
 END;
END $test$;

-- Same disposable transaction and actual operation-contract registry. No
-- authenticated effect is synthesized from a successful policy readback.
DO $sandbox_contract$
DECLARE e text; op text; c text; ch text; ph text; p jsonb; r jsonb; old_allowed jsonb; old_status text;
BEGIN
 SELECT execution_id INTO STRICT e FROM binding_fixture;
 SELECT operation_code INTO STRICT op FROM public.lf_operation_execution WHERE execution_id=e;
 SELECT contract_code,contract_sha,allowed,status INTO STRICT c,ch,old_allowed,old_status
  FROM public.lf_operation_contracts WHERE operation_code=op;
 r:=private.lf_harness_sandbox_contract_binding_v1(e,c,ch,repeat('0',64),'run','register');
 PERFORM pg_temp.ok(r->>'state'='SEED_REQUIRED' AND r->>'code'='CONTRACT_SEED_BEFORE_CONSUMER'
  AND r->>'required_count'='1' AND r->>'actual_count'='0'
  AND r->>'required_action'='ACTUALIZACION_DB_LF'
  AND r->>'verify_readback_before_consumer'='true'
  AND r->>'prevention_rule'='GOVERNED_DB_MATERIALIZATION_REQUIRED'
  AND r->>'migration_required'='true' AND r->>'migration_idempotent_required'='true'
  AND r->>'source_only_sufficient'='false' AND r->>'consumer_allowed'='false'
  AND r->>'effect_authority'='false' AND r->>'production_write_allowed'='false',
  'zero contracts requires governed seed before effect');
 r:=private.lf_harness_sandbox_contract_binding_v1(e,c,'invalid',repeat('0',64),'run','register');
 PERFORM pg_temp.ok(r->>'code'='BLOCKED_SANDBOX_CONTRACT_PIN_INVALID','invalid pin cannot require seed');
 p:=jsonb_build_object('domain_code','fixture','targets',jsonb_build_array(jsonb_build_object(
   'code','run','schema','public','relation','lf_sandbox_runs',
   'invoker_ref','private.lf_sandbox_run_record_v2(text,jsonb,jsonb)',
   'actions',jsonb_build_object('register',jsonb_build_object('effect','MUTATION','mutation_kind','INSERT_NEW',
     'max_rows',1,'invoker_definition_sha256',repeat('a',64),
     'row_constraint',jsonb_build_object('key','run_id','fixed_equals',
        jsonb_build_object('operation_code',op,'execution_mode','DRY_RUN','production_blocked',true)))))));
 ph:=private.lf_sha256_jsonb_v1(p);
 UPDATE public.lf_operation_contracts SET status='ACTIVE_ENFORCEMENT',
  allowed=allowed||jsonb_build_object('sandbox_only',true,'production_allowed',false,
      'runtime_effect_enabled',true,'sandbox_construction',p) WHERE contract_code=c;
 r:=private.lf_harness_sandbox_contract_binding_v1(e,c,ch,ph,'run','register');
 PERFORM pg_temp.ok(r->>'state'='CONTRACT_BOUND' AND r->>'effect_authority'='false','exact policy bound without granting effect');
 -- Duplicate applicable contracts must be refused, never seeded again.
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_sha,status,allowed)
 SELECT operation_code,contract_code||'-duplicate',contract_sha,status,allowed
 FROM public.lf_operation_contracts WHERE operation_code=op AND contract_code=c;
 r:=private.lf_harness_sandbox_contract_binding_v1(e,c,ch,ph,'run','register');
 PERFORM pg_temp.ok(r->>'state'='BLOCKED' AND r->>'code'='BLOCKED_SANDBOX_EFFECT_CONTRACT_NOT_UNIQUE'
  AND r->>'effect_authority'='false','multiple contracts refuse seed');
 DELETE FROM public.lf_operation_contracts WHERE operation_code=op AND contract_code=c||'-duplicate';
 r:=private.lf_harness_sandbox_contract_binding_v1(e,c,repeat('0',64),ph,'run','register');
 PERFORM pg_temp.ok(r->>'code'='BLOCKED_SANDBOX_CONTRACT_PIN_DRIFT','wrong contract digest');
 r:=private.lf_harness_sandbox_contract_binding_v1(e,c,ch,ph,'foreign','register');
 PERFORM pg_temp.ok(r->>'code'='BLOCKED_SANDBOX_TARGET_ACTION_UNBOUND','foreign target');
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{production_allowed}','true') WHERE contract_code=c;
 r:=private.lf_harness_sandbox_contract_binding_v1(e,c,ch,ph,'run','register');
 PERFORM pg_temp.ok(r->>'code'='BLOCKED_SANDBOX_SCOPED_WRITE_NOT_DECLARED','production scope denied');
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role',
  'private.lf_harness_sandbox_contract_binding_v1(text,text,text,text,text,text)','EXECUTE'),'private binding no new grant');
 RAISE NOTICE 'LF_HARNESS_SANDBOX_CONTRACT_BINDING_CANDIDATE_PASS cases=8 effect_authority=false';
END $sandbox_contract$;
\ir test_d03_producer_ledger_pg17.sql
\ir test_d03_generic_materializer_pg17.sql
ROLLBACK;
