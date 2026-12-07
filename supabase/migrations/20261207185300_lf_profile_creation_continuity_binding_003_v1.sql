-- #5082: owner-authorized exact successor and existing prewrite continuity grant.
-- Fresh live preflight 47895826192, successful job 146897998441, runtime deploy 47895690565.
-- No old step approval transfers; init RPC only, atomic supersession; no source write.
DO $open$
DECLARE
  op constant text := 'CREACION_PERFIL_LF';
  target constant text := 'PERFIL-PROCESS-ARCHITECT-LF';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  root_path constant text := 'profiles/process_architect';
  eid constant text := 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003';
  idem constant text := 'LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003';
  base_head constant text := '86aec50aff8a12251e3f810a5b8980462d7ccbe8';
  rev constant text := 'a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300';
  fp constant text := 'ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9';
  suite_rev constant text := '6afe78d11d4467917f463076620adf96ebefbb7e9d42ba8953de4203d82881cc';
  request_sha constant text := '4ec344400bbb4b5957f45e74c61222310f2eb76e0c4c51c4ad80c1ca862980b4';
  base_tree constant text := '4dc4f9014895a5a29c61a9d1f44ceb65bc156767';
  candidate_tree constant text := 'cf869d8f86129ae8cbe30d6ca77573e81edc8100';
  workflow_ref constant text := 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main';
  preflight_run_id constant text := '47895826192'; -- real successful run ID
  preflight_workflow_sha constant text := '86aec50aff8a12251e3f810a5b8980462d7ccbe8'; -- observed workflow commit
  preflight_main constant text := '86aec50aff8a12251e3f810a5b8980462d7ccbe8'; -- observed main from success log
  semantic_sha constant text := 'd1f781ad2c94092c1731050d3b803fe80f2a8137eeb0f2adf37be574e2f60a4e'; -- observed semantic_receipt_sha256
  previous_id constant text := 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-002';
  previous_tree constant text := '4c10360078797b9a546b8345ab063d540f6d418a';
  previous_ledger constant text := '59997585b1616d5af843504bdbca4c64ae86e5929f4bb4f9e21a69c7e4314f36';
  historical_id constant text := 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001';
  historical_ledger constant text := 'e3e65ac726547a9b5f4e233204cddbe3ee024438c78d5894492a04b2e92cfe3a';
  prior public.lf_operation_execution%rowtype;
  digest_before text;
  init_digest text;
  grant_payload jsonb;
  event_id bigint;
  n bigint;
  actor_id text;
  parent public.lf_operation_execution%rowtype;
  caller jsonb;
  governed jsonb;
  manifest_in jsonb;
  result jsonb;
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)')))
       IS DISTINCT FROM 'b9da477274b4d9e3062af8cd901686f3'
     OR md5(pg_get_functiondef(to_regprocedure('public.fn_lf_operation_reserve_execution_v1(text,text,text,text,text,text,text,text,text,jsonb)')))
       IS DISTINCT FROM '311a0377c43c0698ec12826c1a7f6a78'
     OR md5(pg_get_functiondef(to_regprocedure('public.lf_router_governed_caller_route_v1(jsonb,text,text)')))
       IS DISTINCT FROM '246aafe20a64befc7d07123725b42e79'
     OR md5(pg_get_functiondef(to_regprocedure('public.lf_router_downstream_authority_validate_v1(text)')))
       IS DISTINCT FROM 'd02468cd79f208ef9de1234cd399befd' THEN
    RAISE EXCEPTION 'LF_5082_OPEN_PREIMAGE_DRIFT';
  END IF;
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
     OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM fp
     OR public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1') IS DISTINCT FROM suite_rev
     OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_5082_OPEN_QUALIFICATION_DRIFT';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.lf_decisiones_gov d
     WHERE d.id_decision='DEC-LF-5082-PROFILE-LIFECYCLE-001'
       AND d.decision_number=139 AND d.estado_normalizado='VIGENTE') THEN
    RAISE EXCEPTION 'LF_5082_OPEN_LIFECYCLE_REQUIRED';
  END IF;
  IF coalesce(preflight_run_id,'') !~ '^[0-9]+$'
     OR preflight_workflow_sha IS DISTINCT FROM base_head
     OR preflight_main IS DISTINCT FROM base_head
     OR coalesce(semantic_sha,'') !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'LF_5082_OPEN_PREFLIGHT_EVIDENCE_REQUIRED';
  END IF;

  SELECT count(*),min(e.execution_id) INTO n,actor_id
  FROM public.lf_operation_execution e
  WHERE e.target_code ~ '^[0-9]{14}_lf_profile_creation_continuity_binding_003_v1$'
    AND e.status='IN_PROGRESS';
  IF n<>1 OR actor_id IS NULL THEN
    RAISE EXCEPTION 'LF_5082_OPEN_TRAIN_RECEIPT_NOT_UNIQUE:%',n;
  END IF;
  SELECT * INTO STRICT parent FROM public.lf_operation_execution e
    WHERE e.execution_id=actor_id FOR SHARE;
  IF current_user IS DISTINCT FROM session_user
     OR current_user IS DISTINCT FROM (SELECT pg_get_userbyid(relowner)
         FROM pg_class WHERE oid='public.lf_qualification_receipts'::regclass)
     OR parent.status IS DISTINCT FROM 'IN_PROGRESS'
     OR parent.operation_code IS DISTINCT FROM 'ACTUALIZACION_DB_LF'
     OR parent.target_type IS DISTINCT FROM 'MIGRATION'
     OR parent.target_repo IS DISTINCT FROM repo
     OR parent.target_path IS DISTINCT FROM 'supabase/migrations/'||parent.target_code||'.sql'
     OR parent.manifest->>'producer' IS DISTINCT FROM 'lf-migration-merge-train'
     OR coalesce(parent.manifest->>'pr','') !~ '^[0-9]+$'
     OR coalesce(parent.manifest->>'train_run_id','') !~ '^[0-9]+$'
     OR actor_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',parent.manifest->>'pr',
          '-',left(parent.target_code,14),'-R',parent.manifest->>'train_run_id')
     OR public.lf_router_downstream_authority_validate_v1(actor_id)->>'code'
          IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'LF_5082_OPEN_TRAIN_AUTHORITY_REQUIRED';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.lf_decisiones_gov
       WHERE decision_number=140 AND id_decision='DEC-LF-5082-CREATOR-OPERABILITY-001' AND estado_normalizado='VIGENTE') THEN
    RAISE EXCEPTION 'LF_5082_SUCCESSOR_GOVERNANCE_DRIFT';
  END IF;
  SELECT * INTO STRICT prior FROM public.lf_operation_execution WHERE execution_id=previous_id FOR UPDATE;
  IF prior.operation_code IS DISTINCT FROM op OR prior.status IS DISTINCT FROM 'IN_PROGRESS'
     OR prior.completed_at IS NOT NULL OR prior.target_type IS DISTINCT FROM 'PERFIL'
     OR prior.target_code IS DISTINCT FROM target OR prior.target_repo IS DISTINCT FROM repo OR prior.target_path IS DISTINCT FROM root_path
     OR prior.manifest#>>'{documentary_preflight,candidate_source_tree_sha}' IS DISTINCT FROM previous_tree
     OR prior.manifest#>>'{creator_continuity_binding,candidate_tree}' IS DISTINCT FROM previous_tree
     OR prior.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
     OR prior.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
     OR prior.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
     OR prior.manifest->'github_write_executed' IS DISTINCT FROM 'false'::jsonb
     OR prior.manifest->'runtime_write_executed' IS DISTINCT FROM 'false'::jsonb
     OR prior.manifest->'automatic_impact_authorized' IS DISTINCT FROM 'false'::jsonb THEN
    RAISE EXCEPTION 'LF_5082_SUCCESSOR_PREDECESSOR_DRIFT';
  END IF;
  SELECT count(*), encode(extensions.digest(convert_to(jsonb_agg(jsonb_build_object(
       'step_id',step_id,'step_order',step_order,'status',status,'evidence_ref',evidence_ref,
       'evidence_payload',evidence_payload,'created_by_execution_id',created_by_execution_id) ORDER BY step_order)::text,'UTF8'),'sha256'),'hex')
    INTO n,digest_before FROM public.lf_operation_execution_steps WHERE execution_id=previous_id;
  IF n<>18 OR digest_before IS DISTINCT FROM previous_ledger
     OR EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=previous_id AND (status<>'STEP_CLEAN_PASS' OR step_id IN ('github_write','github_readback','close','report_output'))) THEN
    RAISE EXCEPTION 'LF_5082_SUCCESSOR_LEDGER_DRIFT';
  END IF;
  -- Only the exact historical 001 may coexist; its receipts must remain immutable.
  IF NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=historical_id
      AND e.operation_code=op AND e.target_code=target AND e.target_type='PERFIL'
      AND e.target_repo=repo AND e.target_path=root_path AND e.status='SUPERSEDED'
      AND e.completed_at IS NOT NULL AND e.idempotency_key IS DISTINCT FROM idem)
     OR prior.manifest->>'supersedes_execution' IS DISTINCT FROM historical_id THEN
    RAISE EXCEPTION 'LF_5082_SUCCESSOR_HISTORICAL_LINEAGE_DRIFT';
  END IF;
  SELECT count(*), encode(extensions.digest(convert_to(jsonb_agg(jsonb_build_object(
       'step_id',step_id,'step_order',step_order,'status',status,'evidence_ref',evidence_ref,
       'evidence_payload',evidence_payload,'created_by_execution_id',created_by_execution_id) ORDER BY step_order)::text,'UTF8'),'sha256'),'hex')
    INTO n,digest_before FROM public.lf_operation_execution_steps WHERE execution_id=historical_id;
  IF n<>18 OR digest_before IS DISTINCT FROM historical_ledger THEN
    RAISE EXCEPTION 'LF_5082_SUCCESSOR_HISTORICAL_LEDGER_DRIFT';
  END IF;
  IF EXISTS (SELECT 1 FROM public.lf_activos a WHERE a.codigo_activo IN (target,'PERFIL-PROCESS-ARCHITECT'))
     OR EXISTS (SELECT 1 FROM public.lf_operation_execution e
       WHERE e.execution_id=eid OR (e.operation_code=op AND e.execution_id<>previous_id AND
         (e.idempotency_key=idem OR (e.target_code=target AND e.execution_id<>historical_id)))) THEN
    RAISE EXCEPTION 'LF_5082_OPEN_TARGET_OR_EXECUTION_EXISTS';
  END IF;
  IF (SELECT count(*) FROM private.lf_event_type_contracts_v2 WHERE event_type='ARTIFACT_RECONCILED'
     AND active AND contract_mode='OPERATIONAL' AND 'operational-event/v2'=ANY(allowed_evidence_schemas))<>1 THEN
    RAISE EXCEPTION 'LF_5082_SUCCESSOR_EVENT_CONTRACT_DRIFT';
  END IF;

  caller:=jsonb_build_object(
    'method','GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1',
    'repository',repo,'workflow_ref',workflow_ref,
    'run_id',preflight_run_id,'workflow_sha',preflight_workflow_sha,
    'profile_source_phase','BASELINE_PREPARATION',
    'profile_source_tree_sha',base_tree,'candidate_source_tree_sha',candidate_tree,
    'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false);
  -- Re-derive from actual OIDC success evidence; this is not OIDC authentication.
  governed:=public.lf_router_governed_caller_route_v1(caller,target,root_path);
  IF governed->>'schema_version' IS DISTINCT FROM 'LF_ROUTER_GOVERNED_CALLER_ROUTE_V1'
     OR governed->>'status' IS DISTINCT FROM 'ROUTER_REDERIVED'
     OR governed->>'router' IS DISTINCT FROM 'ACT-0001'
     OR governed->>'caller_code' IS DISTINCT FROM 'CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1'
     OR governed->>'semantic_receipt_sha256' IS DISTINCT FROM semantic_sha
     OR governed#>>'{semantic_request,request_sha256}' IS DISTINCT FROM request_sha
     OR governed#>'{semantic_request,positive_target_refs}' IS DISTINCT FROM jsonb_build_array(target)
     OR governed#>>'{router_result,status}' IS DISTINCT FROM 'READY_TO_EXECUTE'
     OR governed#>>'{router_result,router}' IS DISTINCT FROM 'ACT-0001'
     OR governed#>>'{router_result,asset_type}' IS DISTINCT FROM 'PERFIL'
     OR governed#>>'{router_result,action_code}' IS DISTINCT FROM 'PROFILE_CREATE'
     OR governed#>>'{router_result,operation_code}' IS DISTINCT FROM op
     OR governed#>>'{router_result,next_step,step_id}' IS DISTINCT FROM 'init_execution'
     OR governed->'downstream_execution_allowed' IS DISTINCT FROM 'false'::jsonb
     OR governed->'semantic_result_route_authority' IS DISTINCT FROM 'false'::jsonb
     OR governed->'semantic_result_effect_authority' IS DISTINCT FROM 'false'::jsonb THEN
    RAISE EXCEPTION 'LF_5082_OPEN_PREFLIGHT_REDERIVATION_FAILED:%',coalesce(governed->>'blocking_code','MISMATCH');
  END IF;

  manifest_in:=jsonb_build_object('schema_version',1,'router','ACT-0001',
    'creator_asset','ACT-0045','execution_mode','GPT_NATIVE',
    'issue_number',5082,'lifecycle_decision_number',139,
    'supersedes_execution',previous_id,'supersedes_candidate_tree',previous_tree,
    'predecessor_ledger_sha256',previous_ledger,'historical_step_approvals_transfer',false,
    'repair_evidence',jsonb_build_object('scope','STEP180_LOCAL_CHECK_PROPERTY_ALIGNMENT_AND_EVIDENCE_SHA_CORRECTION',
      'source_ref','github://cristhianlujan/claude-persona-lf-patch@f1b54ad5a924b4733cabe4982197646c9b2ac262/profiles/process_architect',
      'candidate_branch','lf/candidate/process-architect-cf869d8f8612',
      'candidate_commit','f1b54ad5a924b4733cabe4982197646c9b2ac262',
      'candidate_tree',candidate_tree,
      'correction_ref','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5299#issuecomment-7491915452',
      'repaired_preflight_run_id',preflight_run_id,
      'repaired_preflight_job_id','146897998441',
      'runtime_deploy_run_id','47895690565',
      'historical_pass_transfer',false),
    'documentary_preflight',jsonb_build_object(
      'run_id',preflight_run_id,'run_url','https://github.com/'||repo||'/actions/runs/'||preflight_run_id,
      'main_revision',preflight_main,'workflow_sha',preflight_workflow_sha,
      'semantic_receipt_sha256',semantic_sha,'profile_source_phase','BASELINE_PREPARATION',
      'profile_source_tree_sha',base_tree,'candidate_source_tree_sha',candidate_tree,
      'downstream_execution_allowed',false),
    'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false,
    'github_write_executed',false,'runtime_write_executed',false,'automatic_impact_authorized',false);

  result:=public.lf_profile_creation_begin_v1(
    eid,target,repo,root_path,request_sha,idem,actor_id,manifest_in);
  IF result->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION'
     OR result->>'execution_id' IS DISTINCT FROM eid
     OR result->>'status' IS DISTINCT FROM 'IN_PROGRESS'
     OR result->>'init_step' IS DISTINCT FROM 'RECORDED'
     OR result->>'next_step' IS DISTINCT FROM 'router'
     OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e
       WHERE e.execution_id=eid AND e.status='IN_PROGRESS' AND e.operation_code=op
         AND e.target_type='PERFIL' AND e.target_code=target AND e.target_repo=repo
         AND e.target_path=root_path AND e.request_sha256=request_sha
         AND e.idempotency_key=idem AND e.created_by_execution_id=actor_id
         AND e.manifest->>'parent_execution_id'=actor_id
         AND e.manifest#>>'{documentary_preflight,semantic_receipt_sha256}'=semantic_sha
         AND NOT (e.manifest ? 'router_authority_receipt'))
     OR (SELECT count(*) FROM public.lf_operation_execution_steps s
          WHERE s.execution_id=eid AND s.step_id='init_execution'
            AND s.status='STEP_CLEAN_PASS' AND s.created_by_execution_id=actor_id
            AND s.evidence_payload->>'recorded_by_rpc'='lf_profile_creation_begin_v1')<>1
     OR (public.lf_router_downstream_authority_validate_v1(eid) @>
          '{"applicable":false,"valid":true,"code":"ROUTER_DOWNSTREAM_AUTHORITY_NOT_BOUND"}'::jsonb) IS NOT TRUE
     OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE THEN
    RAISE EXCEPTION 'LF_5082_OPEN_READBACK_FAILED:%',result;
  END IF;
  -- Grant only the already supported prewrite continuation. The actor is a real
  -- Train execution which must complete before the OIDC bridge accepts it.
  SELECT count(*),encode(extensions.digest(convert_to(jsonb_agg(jsonb_build_object(
    'step_id',step_id,'step_order',step_order,'status',status,'evidence_ref',evidence_ref,
    'evidence_payload',evidence_payload,'created_by_execution_id',created_by_execution_id) ORDER BY step_order)::text,'UTF8'),'sha256'),'hex')
    INTO n,init_digest FROM public.lf_operation_execution_steps WHERE execution_id=eid;
  IF n<>1 OR coalesce(init_digest,'') !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'LF_5082_SUCCESSOR_INIT_NOT_EXACT';
  END IF;
  grant_payload:=jsonb_build_object(
    'schema_version','LF_CREATOR_CONTINUITY_BINDING_V1','execution_id',eid,
    'operation_code',op,'target_code',target,'target_path',root_path,'repository',repo,
    'historical_parent_execution_id',actor_id,'historical_ledger_sha256',init_digest,
    'caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',
    'workflow_ref',repo||'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main',
    'scope','PREWRITE_EVIDENCE_ONLY','production_authorized',false,'promotion_authorized',false,'github_write_allowed',false,
    'candidate_tree',candidate_tree,'operation_revision_sha256',rev,'bound_by_execution_id',actor_id,
    'source_decisions',jsonb_build_array(139,140),'qualification_revalidated',true,
    'historical_provenance_preserved',true,'historical_step_approvals_transfer',false,
    'predecessor_execution_id',previous_id,'predecessor_ledger_sha256',previous_ledger);
  UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('creator_continuity_binding',grant_payload),
    updated_by_execution_id=actor_id,updated_at=now() WHERE execution_id=eid AND status='IN_PROGRESS';
  IF NOT FOUND THEN RAISE EXCEPTION 'LF_5082_SUCCESSOR_BIND_FAILED'; END IF;
  -- Preserve every old receipt. Same-transaction supersession only after fresh init.
  INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,origen,created_by_execution_id,payload)
  VALUES('ARTIFACT_RECONCILED','EXECUTION','LF_5082.CANDIDATE_REVISION.'||previous_id,
    'Exact repaired candidate successor; previous receipts retained without acceptance transfer',
    'INFO','DERIVE_FROM_EXECUTION_ID',actor_id,jsonb_build_object(
    'evidence_schema_version','operational-event/v2','execution_id',actor_id,
    'producer','LF_PROFILE_CREATOR_SUCCESSOR_V1','purpose','Preserve exact prior history and link repaired prewrite execution',
    'occurred_at',clock_timestamp(),'acceptance_declared',false,'historical_execution_id',previous_id,
    'successor_execution_id',eid,'previous_tree',previous_tree,'candidate_tree',candidate_tree,
    'historical_ledger_sha256',previous_ledger,'historical_pass_steps',18,
    'disposition','SUPERSEDED','write_observed',false,'cutover_admitted',false))
    RETURNING id INTO event_id;
  UPDATE public.lf_operation_execution SET status='SUPERSEDED',completed_at=clock_timestamp(),updated_by_execution_id=actor_id
    WHERE execution_id=previous_id AND status='IN_PROGRESS';
  IF NOT FOUND THEN RAISE EXCEPTION 'LF_5082_SUCCESSOR_SUPERSESSION_FAILED'; END IF;
  SELECT count(*),encode(extensions.digest(convert_to(jsonb_agg(jsonb_build_object(
    'step_id',step_id,'step_order',step_order,'status',status,'evidence_ref',evidence_ref,
    'evidence_payload',evidence_payload,'created_by_execution_id',created_by_execution_id) ORDER BY step_order)::text,'UTF8'),'sha256'),'hex')
    INTO n,digest_before FROM public.lf_operation_execution_steps WHERE execution_id=previous_id;
  IF n<>18 OR digest_before IS DISTINCT FROM previous_ledger
    OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=previous_id AND status='SUPERSEDED' AND manifest=prior.manifest)
    OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=eid AND status='IN_PROGRESS'
       AND manifest->'creator_continuity_binding'=grant_payload AND manifest->>'supersedes_execution'=previous_id)
    OR (SELECT count(*) FROM public.lf_operation_execution WHERE operation_code=op AND target_code=target AND status='IN_PROGRESS')<>1
    OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id=eid)<>1
    OR NOT EXISTS(SELECT 1 FROM public.lf_eventos WHERE id=event_id AND payload->>'successor_execution_id'=eid)
    OR EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo IN (target,'PERFIL-PROCESS-ARCHITECT')) THEN
    RAISE EXCEPTION 'LF_5082_SUCCESSOR_READBACK_FAILED';
  END IF;
  SELECT count(*),encode(extensions.digest(convert_to(jsonb_agg(jsonb_build_object(
    'step_id',step_id,'step_order',step_order,'status',status,'evidence_ref',evidence_ref,
    'evidence_payload',evidence_payload,'created_by_execution_id',created_by_execution_id) ORDER BY step_order)::text,'UTF8'),'sha256'),'hex')
    INTO n,digest_before FROM public.lf_operation_execution_steps WHERE execution_id=historical_id;
  IF n<>18 OR digest_before IS DISTINCT FROM historical_ledger
    OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution WHERE execution_id=historical_id AND status='SUPERSEDED') THEN
    RAISE EXCEPTION 'LF_5082_SUCCESSOR_HISTORICAL_READBACK_FAILED';
  END IF;
  RAISE NOTICE 'LF_5082_SUCCESSOR_OPEN_BOUND execution=% historical=% next=router previous_pass=18 new_pass=1',eid,previous_id;
END
$open$;
