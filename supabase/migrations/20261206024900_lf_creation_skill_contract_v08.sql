-- Candidate v0.8 source/contract registration ONLY. Existing close guards preserved.
-- Enforces new evidence keys via existing bindings; not proof of integral qualification or formalization.
DO $migration$
DECLARE x record; exec_id text; train_id text; parent_run public.lf_operation_execution%ROWTYPE; request_packet jsonb; reserved jsonb; parity jsonb; n integer;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train_id FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_creation_skill_contract_v08$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,schema_version}'='LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1'
 AND e.manifest#>>'{router_authority_receipt,producer_ref}'='public.lf_router_operation_catalog_match_v1'
 AND e.manifest#>>'{router_authority_receipt,router}'='ACT-0001'
 AND e.manifest#>>'{router_authority_receipt,operation_code}'=e.operation_code
 AND e.manifest#>>'{router_authority_receipt,action_code}'='UPDATE'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_repo}'=e.target_repo
 AND e.manifest#>>'{router_authority_receipt,target_code}'=e.target_code
 AND e.manifest#>>'{router_authority_receipt,target_type}'=e.target_type
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,route_eligibility_only}'='true'
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$';
 IF n<>1 THEN RAISE EXCEPTION 'V08_TRAIN_RECEIPT_REQUIRED'; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE operation_code='CREACION_SKILL_LF' AND status='IN_PROGRESS') THEN RAISE EXCEPTION 'V08_ACTIVE_CREATION_RUN'; END IF;
 IF (SELECT count(*) FROM public.lf_operation_registry WHERE operation_code='CREACION_SKILL_LF' AND version='v0.7' AND status='PRODUCCION_CONTROLADA_READ_ONLY' AND lifecycle_state_code='OP_OPERATIONAL')<>1 THEN RAISE EXCEPTION 'V08_REGISTRY_PREIMAGE_DRIFT'; END IF;
 IF (SELECT count(*) FROM public.lf_operation_contracts WHERE operation_code='CREACION_SKILL_LF' AND contract_code='CONTRATO_SKILL_LF' AND contract_sha='22d856068c9a35435c06cb5f6e238790d343462e')<>1 THEN RAISE EXCEPTION 'V08_CONTRACT_PREIMAGE_DRIFT'; END IF;

 -- Technical factory registration only, following PE10 registration via Train.
 -- Never reuse historical executions or create a skill or promotion receipt.
 SELECT * INTO STRICT parent_run FROM public.lf_operation_execution WHERE execution_id=train_id AND operation_code='ACTUALIZACION_DB_LF' AND status='IN_PROGRESS' FOR UPDATE;
 IF md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure))<>'1837873ff152a31db399327dec0f6c11'
 OR md5(pg_get_functiondef('public.fn_lf_operation_reserve_execution_v1(text,text,text,text,text,text,text,text,text,jsonb)'::regprocedure))<>'311a0377c43c0698ec12826c1a7f6a78' THEN RAISE EXCEPTION 'V08_PROVENANCE_PREIMAGE_DRIFT'; END IF;
 exec_id:='EXEC-SKILL-V08-REG-TRAIN-'||(parent_run.manifest->>'train_run_id');
 request_packet:=jsonb_build_object(
   'governance_scope','SKILL_CREATOR_V08_CONTRACT_REGISTRATION',
   'governance_target','CREACION_SKILL_LF',
   'governance_repair_only',true,'no_asset_creation',true,'runtime_enabled',false,'activation_authorized',false,
   'governance_transport_operation','ACTUALIZACION_DB_LF',
   'governance_transport_execution_id',train_id,
   'governance_transport_run_id',parent_run.manifest->>'train_run_id',
   'governance_registration_pr',parent_run.manifest->>'pr',
   'governance_transport_head_sha',parent_run.manifest->>'head_sha',
   'governance_transport_target_path',parent_run.target_path,
   'governance_transport_router_fingerprint',parent_run.manifest#>>'{router_authority_receipt,fingerprint_sha256}',
   'source_contract_sha','82ac476c854cdd9af4de056cac4e751f1b7b0d4a');
 SELECT public.fn_lf_operation_reserve_execution_v1(
   exec_id,'CREACION_SKILL_LF','SKILL','SKILL_CREATOR_V08_CONTRACT_REGISTRATION',
   'SKILL_CREATOR_V08_REGISTRATION_TRAIN_'||(parent_run.manifest->>'train_run_id'),
   encode(extensions.digest(convert_to(request_packet::text,'UTF8'),'sha256'),'hex'),
   exec_id,parent_run.target_repo,'gobernanza/contratos/contrato_skill_lf.yaml',request_packet) INTO reserved;
 IF reserved->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION'
 OR reserved->>'execution_id' IS DISTINCT FROM exec_id
 OR reserved->>'status' IS DISTINCT FROM 'IN_PROGRESS'
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=exec_id AND e.operation_code='CREACION_SKILL_LF' AND e.status='IN_PROGRESS' AND e.manifest->>'governance_transport_execution_id'=train_id AND e.manifest->>'governance_scope'='SKILL_CREATOR_V08_CONTRACT_REGISTRATION')
 THEN RAISE EXCEPTION 'V08_CANONICAL_RESERVATION_FAILED'; END IF;
 FOR x IN SELECT * FROM (VALUES (30,'creator_asset','["act0043_checked", "step_result", "blocking_codes"]'::jsonb,'["identity_source_ref"]'::jsonb),
(100,'classification','["classification_payload", "step_result", "blocking_codes"]'::jsonb,'["business_scope", "authorized_businesses", "scope_authority_ref"]'::jsonb),
(110,'generic_vs_specific','["generic_vs_specific_decided", "step_result", "blocking_codes"]'::jsonb,'["reuse_assessment", "scope_justification"]'::jsonb),
(150,'canonical_design','["canonical_design_done", "step_result", "blocking_codes"]'::jsonb,'["selection_descriptor", "consumer_justifications", "input_output_contract_refs", "execution_binding_plan"]'::jsonb),
(260,'compatibility','["compatibility_verified", "step_result", "blocking_codes"]'::jsonb,'["consumer_authority_readback", "business_channel_effect_compatibility", "policy_plan_validation"]'::jsonb),
(280,'sandbox','["sandbox_run", "step_result", "blocking_codes"]'::jsonb,'["functional_case_receipts", "negative_scope_cases", "exact_candidate_revision"]'::jsonb),
(290,'manifest','["manifest_built", "step_result", "blocking_codes"]'::jsonb,'["association_plan", "catalog_plan", "descriptor_plan", "revision_binding"]'::jsonb),
(360,'contract_judge','["contract_judged", "step_result", "blocking_codes"]'::jsonb,'["integral_design_judgment", "material_evidence_refs"]'::jsonb),
(370,'close','["close_verified", "step_result", "blocking_codes"]'::jsonb,'["documentary_gate_receipt", "integral_delivery_status", "pending_receipts"]'::jsonb)) v(ord,step,old_keys,added) LOOP
   UPDATE public.lf_operation_step_contracts SET required_evidence_keys=required_evidence_keys||x.added,updated_at=now(),updated_by_execution_id=exec_id
   WHERE operation_code='CREACION_SKILL_LF' AND step_id=x.step AND execution_order=x.ord AND required_evidence_keys=x.old_keys;
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'V08_STEP_PREIMAGE_DRIFT %',x.step; END IF;
   UPDATE public.lf_operation_step_judge_bindings SET required_evidence_keys=required_evidence_keys||x.added,updated_at=now(),updated_by_execution_id=exec_id
   WHERE operation_code='CREACION_SKILL_LF' AND step_id=x.step AND required_evidence_keys=x.old_keys;
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'V08_BINDING_PREIMAGE_DRIFT %',x.step; END IF;
 END LOOP;
 UPDATE public.lf_operation_contracts SET contract_sha='82ac476c854cdd9af4de056cac4e751f1b7b0d4a',updated_at=now(),updated_by_execution_id=exec_id WHERE operation_code='CREACION_SKILL_LF' AND contract_code='CONTRATO_SKILL_LF';
 UPDATE public.lf_operation_registry SET version='v0.8',updated_at=now(),updated_by_execution_id=exec_id WHERE operation_code='CREACION_SKILL_LF';

 -- Actual readback, not a fabricated creation receipt. Close technical registration only.
 parity:=public.lf_creation_factory_parity_guard_v1('CREACION_SKILL_LF');
 IF parity->>'verdict' IS DISTINCT FROM 'PASS' OR (parity->>'active_steps')::integer IS DISTINCT FROM 39
 OR (SELECT count(*) FROM public.lf_operation_step_contracts WHERE operation_code='CREACION_SKILL_LF' AND updated_by_execution_id=exec_id)<>9
 OR (SELECT count(*) FROM public.lf_operation_step_judge_bindings WHERE operation_code='CREACION_SKILL_LF' AND updated_by_execution_id=exec_id)<>9
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts WHERE operation_code='CREACION_SKILL_LF' AND contract_code='CONTRATO_SKILL_LF' AND contract_sha='82ac476c854cdd9af4de056cac4e751f1b7b0d4a' AND updated_by_execution_id=exec_id)
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_registry WHERE operation_code='CREACION_SKILL_LF' AND version='v0.8' AND status='PRODUCCION_CONTROLADA_READ_ONLY' AND lifecycle_state_code='OP_OPERATIONAL' AND updated_by_execution_id=exec_id)
 THEN RAISE EXCEPTION 'V08_REGISTRATION_READBACK_FAILED'; END IF;
 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=now(),updated_by_execution_id=exec_id,
   manifest=manifest||jsonb_build_object('registration_result','CONTRACT_METADATA_REGISTERED','factory_parity_result',parity,'contracts_updated',9,'bindings_updated',9,'no_asset_creation',true,'activation_authorized',false)
 WHERE execution_id=exec_id AND operation_code='CREACION_SKILL_LF' AND status='IN_PROGRESS'
   AND manifest->>'governance_transport_execution_id'=train_id AND manifest->>'activation_authorized'='false';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'V08_REGISTRATION_ACTOR_CLOSE_FAILED'; END IF;
 -- No catalog insert, no association enabled, no lifecycle promotion.
END $migration$;
