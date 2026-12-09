-- #5530: reject false CLEAN_PASS at intake/classification using the existing Skill Creator step guard.
-- Forward-only Train cutover, no historical DML, no Router/ACL/trigger topology change.
BEGIN;
DO $repair$
DECLARE source text; patched text; acl aclitem[]; tr text; n int; cutover timestamptz;
 fn constant regprocedure:='public.lf_skill_creation_integral_close_step_guard_v1()'::regprocedure;
BEGIN
 SELECT count(*),min(execution_id),min(created_at) INTO n,tr,cutover FROM public.lf_operation_execution
 WHERE operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status='IN_PROGRESS'
 AND target_repo='cristhianlujan/claude-persona-lf-patch' AND target_code~'^[0-9]{14}_lf_skill_creator_early_terminal_effect_v1$'
 AND target_path='supabase/migrations/'||target_code||'.sql' AND manifest->>'producer'='lf-migration-merge-train'
 AND execution_id=concat('EXEC-DB-TRAIN-PR',manifest->>'pr','-',left(target_code,14),'-R',manifest->>'train_run_id');
 IF n<>1 OR cutover IS NULL OR public.lf_router_downstream_authority_validate_v1(tr)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'EARLY_EFFECT_CONTRACT_TRAIN_REQUIRED'; END IF;
 SELECT pg_get_functiondef(fn),proacl INTO STRICT source,acl FROM pg_proc WHERE oid=fn;
 IF md5(source) IS DISTINCT FROM 'f971dce47692f8b83279cffe8884023c' THEN RAISE EXCEPTION 'EARLY_EFFECT_CONTRACT_PREIMAGE_DRIFT'; END IF;
 patched:=replace(source,$old$DECLARE v jsonb; sc text; code text; bs jsonb; proof jsonb;$old$,$new$DECLARE v jsonb; sc text; code text; bs jsonb; proof jsonb;
 early_e public.lf_operation_execution%ROWTYPE; early_parent public.lf_operation_execution%ROWTYPE;
 early_handoff jsonb; early_contract jsonb; early_effect jsonb; early_outcome text; early_sha text;$new$);
 patched:=replace(patched,$old$BEGIN
 IF NEW.step_id='generic_vs_specific'$old$,replace($new$BEGIN
 -- Forward-only. The existing A08 acceptance remains the final independent control.
 IF NEW.step_id IN ('intake','classification') THEN
  SELECT e.* INTO early_e FROM public.lf_operation_execution e
   JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=e.operation_code
    AND b.step_id=NEW.step_id AND b.step_order=NEW.step_order AND b.status='ACTIVE_ENFORCEMENT'
   WHERE e.execution_id=NEW.execution_id AND e.operation_code='CREACION_SKILL_LF'
     AND e.target_type='SKILL' AND NEW.status=b.clean_result_value;
  IF FOUND THEN
   IF early_e.created_at IS NULL THEN RAISE EXCEPTION 'SKILL_CREATION_EARLY_EFFECT_CREATION_TIME_REQUIRED'; END IF;
   IF early_e.created_at>=__EARLY_EFFECT_CUTOVER__ THEN
    SELECT * INTO early_parent FROM public.lf_operation_execution
     WHERE execution_id=early_e.manifest#>>'{profile_handoff,source_execution_id}'
       AND execution_id=early_e.created_by_execution_id AND operation_code='EJECUCION_PERFIL_LF' AND target_type='PERFIL';
    IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_CREATION_EARLY_EFFECT_PARENT_REQUIRED'; END IF;
    early_handoff:=early_parent.manifest->'router_profile_handoff';
    IF early_e.request_sha256 IS DISTINCT FROM early_parent.request_sha256
     OR early_e.request_sha256 IS DISTINCT FROM early_handoff->>'request_sha256'
     OR coalesce(early_e.request_sha256,'') !~ '^[0-9a-f]{64}$'
     OR encode(extensions.digest(convert_to(coalesce(early_handoff->>'literal_request',''),'UTF8'),'sha256'),'hex') IS DISTINCT FROM early_e.request_sha256
     OR coalesce(early_parent.manifest->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
     OR public.lf_router_profile_execution_handoff_validate_v1(early_handoff,early_handoff->>'literal_request',early_parent.target_code)->'valid' IS DISTINCT FROM 'true'::jsonb
    THEN RAISE EXCEPTION 'SKILL_CREATION_EARLY_EFFECT_REQUEST_BINDING_INVALID'; END IF;
    IF NEW.step_id='intake' THEN
     early_contract:=NEW.evidence_payload->'terminal_effect_contract';
    ELSE
     SELECT s.evidence_payload->'terminal_effect_contract' INTO early_contract
     FROM public.lf_operation_execution_steps s
     JOIN public.lf_operation_step_judge_bindings j ON j.operation_code=early_e.operation_code
       AND j.step_id=s.step_id AND j.step_order=s.step_order AND j.status='ACTIVE_ENFORCEMENT' AND s.status=j.clean_result_value
     WHERE s.execution_id=early_e.execution_id AND s.step_id='intake';
     IF NOT FOUND THEN RAISE EXCEPTION 'SKILL_CREATION_CLASSIFICATION_CLEAN_INTAKE_REQUIRED'; END IF;
    END IF;
    early_outcome:=early_contract->>'intended_outcome';
    early_effect:=early_contract->'expected_effect';
    IF jsonb_typeof(early_contract) IS DISTINCT FROM 'object'
     OR early_contract->>'schema_version' IS DISTINCT FROM 'LF_SKILL_TERMINAL_EFFECT_CONTRACT_V1'
     OR early_contract->>'request_sha256' IS DISTINCT FROM early_e.request_sha256
     OR early_contract->>'target_code' IS DISTINCT FROM early_e.target_code
     OR early_contract->>'target_path' IS DISTINCT FROM early_e.target_path
     OR early_contract->'authorized_scope' IS DISTINCT FROM early_handoff->'scope'
     OR coalesce(early_outcome,'') NOT IN ('INFORMATION_ONLY','CANDIDATE_DELIVERY','GOVERNED_EFFECT_REQUIRED')
     OR length(btrim(coalesce(early_contract->>'rationale','')))<20
    THEN RAISE EXCEPTION 'SKILL_CREATION_INTAKE_TERMINAL_EFFECT_CONTRACT_INVALID'; END IF;
    IF early_outcome='GOVERNED_EFFECT_REQUIRED' THEN
     IF jsonb_typeof(early_effect) IS DISTINCT FROM 'object'
      OR nullif(btrim(coalesce(early_effect->>'operation_code','')),'') IS NULL
      OR nullif(btrim(coalesce(early_effect->>'target_type','')),'') IS NULL
      OR nullif(btrim(coalesce(early_effect->>'target_code','')),'') IS NULL
      OR nullif(btrim(coalesce(early_effect->>'target_path','')),'') IS NULL
     THEN RAISE EXCEPTION 'SKILL_CREATION_INTAKE_EXACT_EFFECT_TARGET_REQUIRED'; END IF;
    ELSIF early_effect IS DISTINCT FROM 'null'::jsonb THEN
     RAISE EXCEPTION 'SKILL_CREATION_INTAKE_EFFECT_MODE_MISMATCH';
    END IF;
    IF NEW.step_id='classification' THEN
     early_sha:=encode(extensions.digest(convert_to(early_contract::text,'UTF8'),'sha256'),'hex');
     IF NEW.evidence_payload->>'terminal_effect_contract_sha256' IS DISTINCT FROM early_sha
     THEN RAISE EXCEPTION 'SKILL_CREATION_CLASSIFICATION_EFFECT_DIGEST_MISMATCH'; END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 IF NEW.step_id='generic_vs_specific'$new$,'__EARLY_EFFECT_CUTOVER__',quote_literal(cutover::text)||'::timestamptz'));
 IF patched=source OR position('SKILL_CREATION_CLASSIFICATION_EFFECT_DIGEST_MISMATCH' in patched)=0
 OR position('__EARLY_EFFECT_CUTOVER__' in patched)>0 THEN RAISE EXCEPTION 'EARLY_EFFECT_CONTRACT_ANCHOR_FAILURE';END IF;
 EXECUTE patched;
 IF pg_get_functiondef(fn) IS DISTINCT FROM patched OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM acl
 THEN RAISE EXCEPTION 'EARLY_EFFECT_CONTRACT_READBACK'; END IF;
 RAISE NOTICE 'EARLY_EFFECT_CONTRACT_PATCHED';
END $repair$;
COMMIT;
