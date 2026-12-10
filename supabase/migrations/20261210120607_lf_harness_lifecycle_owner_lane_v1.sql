-- LF Adaptive Harness, Macrolote 2c: dispatch lane = the execution's native owner, never a transport method.
-- The first sweep queued executions without a declared executor under the name of the GitHub workflow that opened them.
-- Lane resolution is now: manifest executor_mode / execution_mode (GPT_NATIVE | CLAUDE_NATIVE) → an append-only
-- OWNER_LANE pin declared by the owning session → TRAIN for Merge Train executions → NATIVE_OWNER_UNDECLARED.
-- Undeclared items stay visible and unclaimable by a native lane until the owner declares itself once.
-- No execution ids, PR numbers, candidates or Git trees are referenced.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_lifecycle_owner_lane_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_OWNER_LANE_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
BEGIN
 IF to_regprocedure('public.lf_harness_continuity_sweep_v1(integer)') IS NULL OR to_regclass('private.lf_execution_pins_v1') IS NULL
  OR to_regclass('private.lf_harness_dispatch_v1') IS NULL THEN RAISE EXCEPTION 'HARNESS_OWNER_LANE_PREFLIGHT_DEPENDENCY_MISSING'; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid='private.lf_execution_pins_v1'::regclass AND conname='lf_execution_pins_v1_pin_kind_check')
 THEN RAISE EXCEPTION 'HARNESS_OWNER_LANE_PIN_KIND_CHECK_UNEXPECTED'; END IF;
END $preflight$;

ALTER TABLE private.lf_execution_pins_v1 DROP CONSTRAINT lf_execution_pins_v1_pin_kind_check;
ALTER TABLE private.lf_execution_pins_v1 ADD CONSTRAINT lf_execution_pins_v1_pin_kind_check CHECK (pin_kind IN ('OPERATION_REVISION',
 'STEP_CONTRACT_SET','EFFECT_SCOPE','RULE_PACKAGE','CANDIDATE','ARTIFACT','VALIDATION_RECEIPT','EVALUATION_RECEIPT','PUBLICATION',
 'ACTIVATION','RETIREMENT','OWNER_LANE'));

CREATE FUNCTION private.lf_execution_lane_v1(p_execution_id text) RETURNS text
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT CASE
  WHEN e.manifest->>'executor_mode' IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN e.manifest->>'executor_mode'
  WHEN e.manifest->>'execution_mode' IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN e.manifest->>'execution_mode'
  WHEN (private.lf_execution_pin_current_v1(e.execution_id,'OWNER_LANE')).pin_key IN ('GPT_NATIVE','CLAUDE_NATIVE')
   THEN (private.lf_execution_pin_current_v1(e.execution_id,'OWNER_LANE')).pin_key
  WHEN e.operation_code='ACTUALIZACION_DB_LF' AND e.manifest->>'producer'='lf-migration-merge-train' THEN 'TRAIN'
  ELSE 'NATIVE_OWNER_UNDECLARED' END
 FROM public.lf_operation_execution e WHERE e.execution_id=p_execution_id $fn$;

-- The owning native session declares itself once; the same declaration is idempotent, a different one is refused.
CREATE FUNCTION public.lf_execution_owner_declare_v1(p_execution_id text,p_lane text,p_owner text) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; cur text;
BEGIN
 IF p_lane IS NULL OR p_lane NOT IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_LANE_INVALID'); END IF;
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_INVALID'); END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_FOUND'); END IF;
 IF e.status<>'IN_PROGRESS' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS'); END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_ADMITTED'); END IF;
 cur := private.lf_execution_lane_v1(p_execution_id);
 IF cur=p_lane THEN RETURN jsonb_build_object('outcome','DECLARED','lane',cur,'idempotent',true); END IF;
 IF cur IN ('GPT_NATIVE','CLAUDE_NATIVE','TRAIN') THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','OWNER_ALREADY_DECLARED','lane',cur); END IF;
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES (p_execution_id,'OWNER_LANE',p_lane,private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p_lane,'owner',p_owner)),
  jsonb_build_object('owner',p_owner),'E1');
 UPDATE private.lf_harness_dispatch_v1 SET lane=p_lane WHERE execution_id=p_execution_id AND status='QUEUED';
 RETURN jsonb_build_object('outcome','DECLARED','lane',p_lane,'idempotent',false);
END $fn$;

-- Sweep: lane from the resolver (body otherwise unchanged).
CREATE OR REPLACE FUNCTION public.lf_harness_continuity_sweep_v1(p_limit integer DEFAULT 500) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e record; cur jsonb; dec jsonb; blk_step text; blk_code text; cls text; items jsonb := '[]'::jsonb; counts jsonb := '{}'::jsonb;
BEGIN
 FOR e IN SELECT * FROM public.lf_operation_execution WHERE status='IN_PROGRESS' ORDER BY started_at LIMIT greatest(1,least(coalesce(p_limit,500),2000)) LOOP
  IF e.lease_owner IS NOT NULL AND e.lease_expires_at>clock_timestamp() THEN cls:='LEASE_LIVE'; cur:=NULL; dec:=NULL; blk_code:=NULL;
  ELSE
   cur := private.lf_execution_cursor_v1(e.execution_id);
   dec := public.lf_execution_continuation_decide_v1(e.execution_id);
   blk_step := NULL; blk_code := NULL;
   SELECT x.step_id,coalesce(x.evidence_payload->>'blocking_code',x.evidence_payload->>'code',x.status) INTO blk_step,blk_code
   FROM public.lf_operation_execution_steps x WHERE x.execution_id=e.execution_id
    AND (x.status ~ '^(BLOCKED|RETURN_TO_)' ) AND x.step_id=(cur->>'next_step') LIMIT 1;
   cls := CASE WHEN (cur->>'required')::int=0 THEN 'NO_STEP_CONTRACT'
    WHEN (cur->>'pending')::int=0 THEN 'CLOSE_PENDING'
    WHEN blk_step IS NOT NULL THEN 'BLOCKED_ACCREDITED'
    WHEN dec->>'decision'='SUCCESSOR_REQUIRED' THEN 'SUCCESSOR_REQUIRED'
    ELSE 'RESUME_SAME_EXECUTION' END;
  END IF;
  counts := counts||jsonb_build_object(cls,coalesce((counts->>cls)::int,0)+1);
  items := items||jsonb_build_object('execution_id',e.execution_id,'operation_code',e.operation_code,'classification',cls,
   'next_step',cur->>'next_step','pending',(cur->>'pending')::int,'admitted',CASE WHEN dec IS NOT NULL THEN dec->>'decision'<>'ADMIT_REQUIRED' END,
   'continuity',dec->>'code','blocking_code',CASE WHEN cls='BLOCKED_ACCREDITED' THEN blk_code END,
   'lane',private.lf_execution_lane_v1(e.execution_id),
   'idle_hours',round(extract(epoch FROM clock_timestamp()-greatest(e.updated_at,e.started_at))/3600.0,1));
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTINUITY_SWEEP_V1','at',clock_timestamp(),'counts',counts,'items',items);
END $fn$;

-- Re-lane queued items with the resolver (Harness table only).
UPDATE private.lf_harness_dispatch_v1 d SET lane=private.lf_execution_lane_v1(d.execution_id)
WHERE d.status='QUEUED' AND d.lane IS DISTINCT FROM private.lf_execution_lane_v1(d.execution_id);

REVOKE ALL ON FUNCTION private.lf_execution_lane_v1(text) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.lf_execution_owner_declare_v1(text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_execution_owner_declare_v1(text,text,text) TO service_role;
REVOKE ALL ON FUNCTION public.lf_harness_continuity_sweep_v1(integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_harness_continuity_sweep_v1(integer) TO service_role;
COMMIT;
