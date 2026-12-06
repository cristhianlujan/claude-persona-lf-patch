-- Issue #5082, step 2: one-shot documentary opening; no profile publication.
-- Main verified: 3fa09b85008e80f5d5581033fe99ed45542fa2f1.
-- Final: successful OIDC preflight run 47640527716 observed and rederived.
DO $open$
DECLARE
  op constant text := 'CREACION_PERFIL_LF';
  target constant text := 'PERFIL-PROCESS-ARCHITECT-LF';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  root_path constant text := 'profiles/process_architect';
  eid constant text := 'EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001';
  idem constant text := 'LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001';
  base_head constant text := '3fa09b85008e80f5d5581033fe99ed45542fa2f1';
  rev constant text := 'a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300';
  fp constant text := 'ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9';
  suite_rev constant text := '6afe78d11d4467917f463076620adf96ebefbb7e9d42ba8953de4203d82881cc';
  request_sha constant text := '4ec344400bbb4b5957f45e74c61222310f2eb76e0c4c51c4ad80c1ca862980b4';
  base_tree constant text := '4dc4f9014895a5a29c61a9d1f44ceb65bc156767';
  candidate_tree constant text := '79982fbf829bd5bb92b08f0fa14cd095369f1eae';
  workflow_ref constant text := 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main';
  preflight_run_id constant text := '47640527716'; -- real successful run ID
  preflight_workflow_sha constant text := '3fa09b85008e80f5d5581033fe99ed45542fa2f1'; -- observed workflow commit
  preflight_main constant text := '3fa09b85008e80f5d5581033fe99ed45542fa2f1'; -- observed main from success log
  semantic_sha constant text := 'e148aada98974b18364348010b0412849ccd1423e5e2b5a31cd2012e9f98ea36'; -- observed semantic_receipt_sha256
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
       IS DISTINCT FROM '7bb0431fa045d82f9afa05622a642012'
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
  WHERE e.target_code ~ '^[0-9]{14}_lf_profile_creation_begin_process_architect_v1$'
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
  IF EXISTS (SELECT 1 FROM public.lf_activos a WHERE a.codigo_activo=target)
     OR EXISTS (SELECT 1 FROM public.lf_operation_execution e
       WHERE e.execution_id=eid OR (e.operation_code=op AND
         (e.idempotency_key=idem OR e.target_code=target))) THEN
    RAISE EXCEPTION 'LF_5082_OPEN_TARGET_OR_EXECUTION_EXISTS';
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
    'creator_asset','ACT-0045','execution_mode','CLAUDE_NATIVE',
    'issue_number',5082,'lifecycle_decision_number',139,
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
  RAISE NOTICE 'LF_5082_OPEN_OK execution=% parent=% result=%',eid,actor_id,result;
END
$open$;
