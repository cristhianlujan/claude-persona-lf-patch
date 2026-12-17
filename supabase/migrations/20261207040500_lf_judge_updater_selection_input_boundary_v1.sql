-- LF_JUDGE_UPDATER: select using the available parent execution id.
-- Native output belongs to invocation, not discovery. Handler contract unchanged.
BEGIN;
DO $guard$
BEGIN
 IF md5(pg_get_functiondef('public.lf_skill_h_lf_judge_updater_v1(jsonb)'::regprocedure)) IS DISTINCT FROM '74b19cb784a98672ccc1b100be202b14'
 OR NOT EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code='LF_JUDGE_UPDATER' AND status='READY' AND effect='READ_ONLY' AND handler_fn='lf_skill_h_lf_judge_updater_v1' AND input_required=ARRAY['execution_id','skill_source_blob','operation_revision','diagnostic','native_output']::text[])
 THEN RAISE EXCEPTION 'J18_SELECTION_PREIMAGE_DRIFT'; END IF;
END $guard$;
UPDATE public.lf_skill_catalog_v1 SET input_required=ARRAY['execution_id']::text[] WHERE skill_code='LF_JUDGE_UPDATER';
DO $postflight$
DECLARE p jsonb; r jsonb;
BEGIN
 p:=public.lf_profile_execution_plan_for_run_v1('EXEC-PROFILE-GATE2-07FFAD080D384B8065B55A21',NULL);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(p->'skill_candidates','[]'::jsonb)) x WHERE x->>'skill_code'='LF_JUDGE_UPDATER' AND x->>'source_revision'='gitblob:b1731f835e32dddfbe5d4481531e42e0127860bc') THEN RAISE EXCEPTION 'J18_NOT_DISCOVERABLE_AFTER_BOUNDARY_FIX'; END IF;
 r:=public.lf_skill_h_lf_judge_updater_v1(jsonb_build_object('execution_id','EXEC-PROFILE-GATE2-07FFAD080D384B8065B55A21'));
 IF r->>'status' IS DISTINCT FROM 'BLOCKED' THEN RAISE EXCEPTION 'J18_MISSING_NATIVE_OUTPUT_ACCEPTED'; END IF;
 IF md5(pg_get_functiondef('public.lf_skill_h_lf_judge_updater_v1(jsonb)'::regprocedure)) IS DISTINCT FROM '74b19cb784a98672ccc1b100be202b14' THEN RAISE EXCEPTION 'J18_HANDLER_CHANGED'; END IF;
END $postflight$;
COMMIT;
