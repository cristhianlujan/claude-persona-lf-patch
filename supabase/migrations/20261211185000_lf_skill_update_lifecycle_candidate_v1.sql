-- H02: archive the exact CURRENT operation and register its observed lifecycle as a candidate only.
-- The existing parent-based producers are not direct-admission authority. No live contract, pin or gate is changed.
BEGIN;
DO $candidate$
DECLARE
  op constant text:='ACTUALIZACION_SKILL_LF';
  prior_code constant text:='CONTRACT-ACTUALIZACION-SKILL-LF-v0.1';
  candidate_code constant text:='CONTRACT-ACTUALIZACION-SKILL-LF-v0.2';
  baseline constant text:='6ae9455021c8d35351788e0077de5265e9ed343950af14ef3e16a4f6f9676476';
  material constant jsonb:=$material${"version":1,"domain":"plataforma","policy_refs":[{"code":"POL-LF-OPERATION-LIFECYCLE","sha256":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00"},{"code":"POL-LF-POLICY-CONSUMPTION","sha256":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f"}],"events":[{"step_id":"init_execution","step_contract_sha256":"449befe682533f42ec846148558cf8a010f795c74f2cbc1ce5af4a913924854c","event_code":"EXECUTION_REGISTERED","event_contract_sha256":"9b7d7e8799a0975ee90a04ccf0de27da92a12c18de551c71992cd519cdbcb0c9","harness_action":"ADMIT","producer_ref":"lf_skill_o_skill_update_v1(text,jsonb,text,text,text)","producer_definition_sha256":"84911253a1cc44f68b738658e63603455c45cbbd7b132be52675faff935efa6e"},{"step_id":"router","step_contract_sha256":"ea40844d7e8cff83accd5d710c86e5e0934b64c35e5667d7a32a6571d8f7cd79","event_code":"STEP_EVIDENCE","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","harness_action":"PRODUCE","producer_ref":"lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)","producer_definition_sha256":"d5fe5049bb0fb1b93297bffdcf8c9b6bb5256be855d02de7094f3fb6e8082500"},{"step_id":"skill_resolve","step_contract_sha256":"ebe153159891a6831ecc6c310d1a473cd4f0856610442ec50aa28e53c0cc8ea9","event_code":"STEP_EVIDENCE","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","harness_action":"PRODUCE","producer_ref":"lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)","producer_definition_sha256":"d5fe5049bb0fb1b93297bffdcf8c9b6bb5256be855d02de7094f3fb6e8082500"},{"step_id":"baseline_read","step_contract_sha256":"4afbb42f28bc2e34da04c6cfebe3747691e7ad4d6ee25a50b77ac1d1bcd87228","event_code":"STEP_EVIDENCE","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","harness_action":"PRODUCE","producer_ref":"lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)","producer_definition_sha256":"d5fe5049bb0fb1b93297bffdcf8c9b6bb5256be855d02de7094f3fb6e8082500"},{"step_id":"change_scope","step_contract_sha256":"28f5c60f6d071c65fb3561d8f2a68e585e066b9ed9b34c0cb8ae0f3f11cc84fc","event_code":"STEP_EVIDENCE","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","harness_action":"PRODUCE","producer_ref":"lf_skill_update_child_step_v1(text,text,text,text,jsonb,jsonb)","producer_definition_sha256":"d5fe5049bb0fb1b93297bffdcf8c9b6bb5256be855d02de7094f3fb6e8082500"}]}$material$::jsonb;
  train text;
  previous public.lf_operation_contracts%ROWTYPE;
  proposal public.lf_operation_contracts%ROWTYPE;
  row0 jsonb;
  item jsonb;
  producer regprocedure;
  old_steps jsonb;
  excluded constant text[]:=ARRAY['contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id'];
BEGIN
  SELECT e.execution_id INTO STRICT train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
    AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code ~ '^[0-9]{14}_lf_skill_update_lifecycle_candidate_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
    AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID';
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM baseline
    OR EXISTS(SELECT FROM public.lf_operation_contracts c WHERE c.operation_code=op AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') AND c.allowed ? 'lifecycle')
    OR (SELECT count(*) FROM public.lf_operation_contracts c WHERE c.operation_code=op AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO'))<>1
  THEN RAISE EXCEPTION 'SKILL_LIFECYCLE_BASE_DRIFT'; END IF;
  SELECT * INTO STRICT previous FROM public.lf_operation_contracts c
    WHERE c.operation_code=op AND c.contract_code=prior_code AND c.status='ACTIVE_ENFORCEMENT' FOR SHARE;
  old_steps:=private.lf_step_contract_set_v1(op);
  IF jsonb_typeof(old_steps) IS DISTINCT FROM 'object' OR jsonb_typeof(previous.allowed) IS DISTINCT FROM 'object'
    OR previous.allowed->'merge_requires_explicit_user_approval' IS DISTINCT FROM 'true'::jsonb
    OR previous.allowed->'automatic_promotion' IS DISTINCT FROM 'false'::jsonb
    OR previous.allowed->'runtime_enable' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'SKILL_LIFECYCLE_CONSTRAINT_DRIFT'; END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(material->'policy_refs') LOOP
    IF NOT EXISTS(SELECT FROM public.v_lf_operation_policy_snapshot s WHERE s.operation_code=op AND s.required
      AND s.policy_code=item->>'code' AND s.policy_sha=item->>'sha256')
    THEN RAISE EXCEPTION 'SKILL_LIFECYCLE_POLICY_DRIFT'; END IF;
  END LOOP;
  FOR item IN SELECT value FROM jsonb_array_elements(material->'events') LOOP
    producer:=to_regprocedure('public.'||(item->>'producer_ref'));
    IF producer IS NULL OR old_steps->>(item->>'step_id') IS DISTINCT FROM item->>'step_contract_sha256'
      OR encode(extensions.digest(convert_to(pg_get_functiondef(producer),'UTF8'),'sha256'),'hex') IS DISTINCT FROM item->>'producer_definition_sha256'
      OR NOT EXISTS(SELECT FROM private.lf_event_type_contracts_v2 v WHERE v.event_type=item->>'event_code' AND v.active AND v.contract_version=1 AND v.contract_sha256=item->>'event_contract_sha256')
      OR NOT EXISTS(SELECT FROM private.lf_harness_event_map_v1 v WHERE v.harness_event=item->>'harness_action' AND v.event_code=item->>'event_code')
      OR NOT EXISTS(SELECT FROM public.lf_operation_execution_steps s JOIN public.lf_operation_execution e USING(execution_id)
        WHERE e.operation_code=op AND e.target_type='SKILL' AND s.step_id=item->>'step_id'
          AND s.status='STEP_PASS_WITH_EVIDENCE' AND s.evidence_payload->>'recorded_by_rpc'=split_part(item->>'producer_ref','(',1))
    THEN RAISE EXCEPTION 'SKILL_LIFECYCLE_EVENT_EVIDENCE_DRIFT:%',item->>'step_id'; END IF;
  END LOOP;
  PERFORM private.lf_operation_revision_archive_v1(op,baseline,train);
  proposal:=previous;
  proposal.contract_code:=candidate_code;
  proposal.contract_path:='public.lf_operation_contracts/'||op||'/'||candidate_code;
  proposal.status:='CANDIDATO_READ_ONLY';
  proposal.allowed:=previous.allowed||jsonb_build_object('lifecycle',material);
  proposal.created_by_execution_id:=train;
  proposal.updated_by_execution_id:=train;
  proposal.created_at:=clock_timestamp();
  proposal.updated_at:=proposal.created_at;
  proposal.contract_sha:=private.lf_component_digest_v1(to_jsonb(proposal)-excluded);
  INSERT INTO public.lf_operation_contracts SELECT (proposal).*;
  SELECT to_jsonb(c)-excluded INTO STRICT row0 FROM public.lf_operation_contracts c
    WHERE c.operation_code=op AND c.contract_code=candidate_code AND c.status='CANDIDATO_READ_ONLY'
      AND c.contract_sha=proposal.contract_sha AND c.created_by_execution_id=train;
  IF row0 IS DISTINCT FROM (to_jsonb(proposal)-excluded)
    OR private.lf_component_digest_v1(row0) IS DISTINCT FROM proposal.contract_sha
    OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM baseline
    OR private.lf_step_contract_set_v1(op) IS DISTINCT FROM old_steps
    OR EXISTS(SELECT FROM public.lf_operation_contracts c WHERE c.operation_code=op AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') AND c.allowed ? 'lifecycle')
  THEN RAISE EXCEPTION 'SKILL_LIFECYCLE_CANDIDATE_READBACK_FAILED'; END IF;
  RAISE NOTICE 'SKILL_LIFECYCLE_CANDIDATE_REGISTERED_READ_ONLY sha=% baseline=%',proposal.contract_sha,baseline;
END $candidate$;
COMMIT;
