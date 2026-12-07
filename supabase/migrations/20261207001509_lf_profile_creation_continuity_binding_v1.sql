-- #5082: bind only pre-write evidence recording to the existing native continuation.
-- No new execution, table, role, workflow, profile publication or effect authority.
-- Requires common recorder installed, qualified operation, actual transport deploy,
-- and exact Train review. Draft: do not submit independently of #5137/#5138.
DO $binding$
DECLARE
  actor text;
  n integer;
  child public.lf_operation_execution%rowtype;
  rev text;
  ledger text;
  grant_payload jsonb;
  id constant text:='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001';
  parent_id constant text:='EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579';
  repo constant text:='cristhianlujan/claude-persona-lf-patch';
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,actor
    FROM public.lf_operation_execution e
    WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
      AND e.status='IN_PROGRESS' AND e.target_repo=repo
      AND e.target_code ~ '^[0-9]{14}_lf_profile_creation_continuity_binding_v1$'
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
      AND e.manifest->>'producer'='lf-migration-merge-train'
      AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code'
      IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'PROFILE_CONTINUITY_TRAIN_AUTHORITY_REQUIRED';
  END IF;
  IF md5(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure))
       IS DISTINCT FROM '7edb47769907da79a905911f94ff6524'
    OR md5(pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure))
       IS DISTINCT FROM 'fe08a25c8e3c023d7181194d2dfdee0d' THEN
    RAISE EXCEPTION 'PROFILE_CONTINUITY_COMMON_RECORDER_NOT_INSTALLED';
  END IF;
  IF (SELECT count(*) FROM public.lf_decisiones_gov
      WHERE estado_normalizado='VIGENTE' AND ((decision_number=139 AND id_decision='DEC-LF-5082-PROFILE-LIFECYCLE-001')
        OR (decision_number=140 AND id_decision='DEC-LF-5082-CREATOR-OPERABILITY-001')))<>2 THEN
    RAISE EXCEPTION 'PROFILE_CONTINUITY_GOVERNANCE_DRIFT';
  END IF;
  rev:=public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF');
  IF coalesce(rev,'') !~ '^[0-9a-f]{64}$' OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',rev) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'PROFILE_CONTINUITY_QUALIFICATION_STALE';
  END IF;
  SELECT * INTO STRICT child FROM public.lf_operation_execution WHERE execution_id=id FOR UPDATE;
  IF child.status IS DISTINCT FROM 'IN_PROGRESS' OR child.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
    OR child.target_type IS DISTINCT FROM 'PERFIL' OR child.target_code IS DISTINCT FROM 'PERFIL-PROCESS-ARCHITECT-LF'
    OR child.target_repo IS DISTINCT FROM repo OR child.target_path IS DISTINCT FROM 'profiles/process_architect'
    OR child.created_by_execution_id IS DISTINCT FROM parent_id
    OR child.manifest->>'parent_execution_id' IS DISTINCT FROM parent_id
    OR child.manifest->>'creator_asset' IS DISTINCT FROM 'ACT-0045'
    OR child.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
    OR child.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
    OR child.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
    OR child.manifest->'github_write_executed' IS DISTINCT FROM 'false'::jsonb
    OR child.manifest#>>'{documentary_preflight,candidate_source_tree_sha}' IS DISTINCT FROM '79982fbf829bd5bb92b08f0fa14cd095369f1eae'
    OR child.manifest#>'{documentary_preflight,downstream_execution_allowed}' IS DISTINCT FROM 'false'::jsonb
    OR child.manifest ? 'creator_continuity_binding' THEN
    RAISE EXCEPTION 'PROFILE_CONTINUITY_ORIGINAL_EXECUTION_DRIFT';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e
    WHERE e.execution_id=parent_id AND e.status='COMPLETED' AND e.operation_code='ACTUALIZACION_DB_LF'
    AND e.manifest->>'producer'='lf-migration-merge-train') THEN
    RAISE EXCEPTION 'PROFILE_CONTINUITY_HISTORICAL_PARENT_DRIFT';
  END IF;
  SELECT count(*),encode(extensions.digest(convert_to(jsonb_agg(jsonb_build_object('step_id',step_id,'step_order',step_order,'status',status,'evidence_ref',evidence_ref,'evidence_payload',evidence_payload,'created_by_execution_id',created_by_execution_id) order by step_order)::text,'UTF8'),'sha256'),'hex')
    INTO n,ledger FROM public.lf_operation_execution_steps WHERE execution_id=id;
  IF n<>16 OR ledger IS DISTINCT FROM '4ea634735ecf0a09e425112f1fb0e7515142c7688c6121b87776acd55ee39709' THEN
    RAISE EXCEPTION 'PROFILE_CONTINUITY_HISTORICAL_LEDGER_DRIFT';
  END IF;
  IF (SELECT count(*) FROM public.lf_operation_steps s JOIN public.lf_operation_step_judge_bindings b
      ON b.operation_code=s.operation_code AND b.step_id=s.step_id AND b.step_order=s.step_order AND b.status='ACTIVE_ENFORCEMENT'
      JOIN public.lf_operation_execution_steps es ON es.execution_id=id AND es.step_id=s.step_id AND es.step_order=s.step_order AND es.status=b.clean_result_value
      WHERE s.operation_code=child.operation_code AND s.active AND coalesce(s.execution_order,s.step_order)<160)<>16 THEN
    RAISE EXCEPTION 'PROFILE_CONTINUITY_PREFIX_NOT_CLEAN';
  END IF;
  grant_payload:=jsonb_build_object(
    'schema_version','LF_CREATOR_CONTINUITY_BINDING_V1','execution_id',id,
    'operation_code',child.operation_code,'target_code',child.target_code,'target_path',child.target_path,
    'repository',repo,'historical_parent_execution_id',parent_id,'historical_ledger_sha256',ledger,
    'caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',
    'workflow_ref',repo||'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main',
    'scope','PREWRITE_EVIDENCE_ONLY','production_authorized',false,'promotion_authorized',false,'github_write_allowed',false,
    'candidate_tree','79982fbf829bd5bb92b08f0fa14cd095369f1eae','operation_revision_sha256',rev,
    'bound_by_execution_id',actor,'source_decisions',jsonb_build_array(139,140),
    'pack_validator_run_id','47710551725','pack_validator_job_id','146274969229',
    'qualification_revalidated',true,'historical_provenance_preserved',true);
  UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('creator_continuity_binding',grant_payload),
    updated_by_execution_id=actor,updated_at=now()
    WHERE execution_id=id AND status='IN_PROGRESS';
  IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution
      WHERE execution_id=id AND created_by_execution_id=parent_id AND manifest->'creator_continuity_binding'=grant_payload
        AND status='IN_PROGRESS') THEN
    RAISE EXCEPTION 'PROFILE_CONTINUITY_BINDING_READBACK_FAILED';
  END IF;
END
$binding$;
