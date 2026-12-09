-- #5530 owner-authorized exact disposition of three unfinished pre-write reservations.
-- Separate from automatic 24-hour ABANDONED policy: CANCELLED is not delivered or successful.
-- Existing Migration Train and ARTIFACT_RECONCILED contract only; no historical step/invocation changes.
BEGIN;
DO $reconcile$
DECLARE actor text; n int; row_case record; e public.lf_operation_execution%ROWTYPE;
 ledger_hash text; inv_hash text; event_id bigint; event_ref text; ev jsonb; trial boolean;
 old_invocations jsonb; after_invocations jsonb;
BEGIN
 SELECT count(*),min(execution_id) INTO n,actor FROM public.lf_operation_execution
 WHERE operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status='IN_PROGRESS'
 AND target_repo='cristhianlujan/claude-persona-lf-patch'
 AND target_code~'^[0-9]{14}_lf_skill_creation_prewrite_reconciliation_5530_v1$'
 AND target_path='supabase/migrations/'||target_code||'.sql' AND manifest->>'producer'='lf-migration-merge-train'
 AND execution_id=concat('EXEC-DB-TRAIN-PR',manifest->>'pr','-',left(target_code,14),'-R',manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->'valid' IS DISTINCT FROM 'true'::jsonb
 THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_TRAIN_REQUIRED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution
  WHERE execution_id='EXEC-SKILL-F21B07E9A1AD21F9' AND operation_code='ACTUALIZACION_SKILL_LF'
   AND target_code='ACT-0043' AND status='COMPLETED')
 OR (SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-SKILL-F21B07E9A1AD21F9' AND status='STEP_PASS_WITH_EVIDENCE')<>14
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id='EXEC-DB-TRAIN-PR5572-20261209083500-R48264547761' AND status='COMPLETED')
 OR position('SKILL_CREATION_CLASSIFICATION_EFFECT_DIGEST_MISMATCH' IN pg_get_functiondef('public.lf_skill_creation_integral_close_step_guard_v1()'::regprocedure))=0
 THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_REPAIR_NOT_VERIFIED'; END IF;
 IF (SELECT count(*) FROM private.lf_event_type_contracts_v2 WHERE event_type='ARTIFACT_RECONCILED' AND active AND contract_mode='OPERATIONAL' AND 'operational-event/v2'=ANY(allowed_evidence_schemas))<>1
 THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_EVENT_CONTRACT_REQUIRED'; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo IN ('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','PROFILE_CREATE_SUCCESSOR_APPLY','LF_PROFILE_CREATE_SUCCESSOR_APPLY'))
 OR EXISTS(SELECT 1 FROM public.lf_skill_catalog_v1 WHERE skill_code IN ('LF_SKILL_OPEN_SUCCESSOR_EXECUTION','PROFILE_CREATE_SUCCESSOR_APPLY','LF_PROFILE_CREATE_SUCCESSOR_APPLY'))
 THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_ASSET_ALREADY_EXISTS'; END IF;
 SELECT jsonb_agg(to_jsonb(i) ORDER BY i.skill_run_id) INTO old_invocations FROM public.lf_skill_invocation_v1 i
 WHERE i.child_execution_id IN ('EXEC-SKILL-25E9E7F84EB5A1AB','EXEC-SKILL-4CE778C74EF0D61E','EXEC-SKILL-A9294D7B05C8124B');
 IF jsonb_array_length(old_invocations) IS DISTINCT FROM 3 THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_INVOCATION_SET_DRIFT'; END IF;
 -- Serialize each exact case against live worker/recorder activity; hashes freeze all original evidence.
 FOR row_case IN SELECT * FROM (VALUES
  ('EXEC-SKILL-25E9E7F84EB5A1AB','LF_SKILL_OPEN_SUCCESSOR_EXECUTION','skills/lf_skill_open_successor_execution','RUN-25E9E7F84EB5A1ABEED4',15,'aace971ffa6c976a5ecedf6281bc97cc48e3c4b0a6db747a6f96b38aead38746','fb357b9322ff07bf14b39f65366cc1c297967a560fafd1eb4bc53fd6e3ef4ee1','2026-12-09 08:04:29.584835+00'::timestamptz,'FALSE_CLEAN_PASS_TERMINAL_EFFECT_CONTRACT_MISSING'),
  ('EXEC-SKILL-4CE778C74EF0D61E','PROFILE_CREATE_SUCCESSOR_APPLY','skills/profile_create_successor_apply','RUN-4CE778C74EF0D61ED84A',11,'b47374185513db954982c6dd0ad8270b9aa754f0d8b2d52c9fa36797dec54eaf','9e38b6fbfa2cff6a34e0c0005359cac302e9872a4b51baa4efd156e35354cb85','2026-12-09 07:22:41.624347+00'::timestamptz,'SUPERSEDED_OWNER_NAMING_BEFORE_WRITE'),
  ('EXEC-SKILL-A9294D7B05C8124B','LF_PROFILE_CREATE_SUCCESSOR_APPLY','skills/lf_profile_create_successor_apply','RUN-A9294D7B05C8124B32FD',15,'1afb1355a1f96d6a765d88873c52b7d8262fef3ba938f80bcd5ef36bb7637e58','5cea85203cdea51f94ade9be3b246a6063e400818905cf319fa5a2902f5ba915','2026-12-09 07:31:38.323841+00'::timestamptz,'SUPERSEDED_OWNER_NAMING_BEFORE_WRITE')
 ) AS x(id,code,path,run_id,step_count,manifest_hash,ledger_hash,updated_at,reason)
 LOOP
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=row_case.id FOR UPDATE;
  IF NOT FOUND OR e.operation_code IS DISTINCT FROM 'CREACION_SKILL_LF' OR e.target_type IS DISTINCT FROM 'SKILL'
  OR e.target_code IS DISTINCT FROM row_case.code OR e.target_path IS DISTINCT FROM row_case.path
  OR e.target_repo IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch' OR e.status IS DISTINCT FROM 'IN_PROGRESS'
  OR e.created_by_execution_id IS DISTINCT FROM 'EXEC-PROFILE-GATE2-CF8E46B4EB0897AA108AF13E'
  OR e.manifest#>>'{profile_handoff,skill_run_id}' IS DISTINCT FROM row_case.run_id
  OR e.completed_at IS NOT NULL OR e.lease_owner IS NOT NULL OR e.lease_expires_at IS NOT NULL
  OR e.updated_at IS DISTINCT FROM row_case.updated_at
  OR encode(extensions.digest(convert_to(e.manifest::text,'UTF8'),'sha256'),'hex') IS DISTINCT FROM row_case.manifest_hash
  THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_EXECUTION_DRIFT:%',row_case.id; END IF;
  PERFORM 1 FROM public.lf_operation_execution_steps s WHERE s.execution_id=e.execution_id FOR SHARE;
  PERFORM 1 FROM public.lf_skill_invocation_v1 i WHERE i.skill_run_id=row_case.run_id FOR SHARE;
  SELECT count(*),encode(extensions.digest(convert_to(coalesce(jsonb_agg(to_jsonb(s) ORDER BY s.step_order),'[]'::jsonb)::text,'UTF8'),'sha256'),'hex')
   INTO n,ledger_hash FROM public.lf_operation_execution_steps s WHERE s.execution_id=e.execution_id;
  IF n<>row_case.step_count OR ledger_hash IS DISTINCT FROM row_case.ledger_hash
   OR EXISTS(SELECT 1 FROM public.lf_operation_execution_steps s WHERE s.execution_id=e.execution_id
    AND (s.status<>'STEP_CLEAN_PASS' OR s.step_id IN ('github_write','github_readback','close','report_output')))
   OR EXISTS(SELECT 1 FROM public.lf_operation_execution ch WHERE ch.created_by_execution_id=e.execution_id AND ch.execution_id<>e.execution_id)
   OR (SELECT count(*) FROM public.lf_skill_invocation_v1 i WHERE i.skill_run_id=row_case.run_id AND i.child_execution_id=e.execution_id AND i.parent_execution_id=e.created_by_execution_id AND i.skill_code='SKILL_CREATE_APPLY' AND i.status='COMPLETED')<>1
   OR EXISTS(SELECT 1 FROM public.lf_eventos ev WHERE ev.evento_tipo='ARTIFACT_RECONCILED' AND ev.entidad_codigo='SKILL-CREATOR-5530.PREWRITE_CANCELLED.'||e.execution_id)
  THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_LEDGER_OR_EFFECT_DRIFT:%',row_case.id; END IF;
 END LOOP;
 -- Reuse exact pre-write cancellation precedent: dry subtransaction then identical durable replay.
 FOREACH trial IN ARRAY ARRAY[true,false] LOOP
  BEGIN
   FOR row_case IN SELECT * FROM (VALUES
    ('EXEC-SKILL-25E9E7F84EB5A1AB',15,'aace971ffa6c976a5ecedf6281bc97cc48e3c4b0a6db747a6f96b38aead38746','fb357b9322ff07bf14b39f65366cc1c297967a560fafd1eb4bc53fd6e3ef4ee1','FALSE_CLEAN_PASS_TERMINAL_EFFECT_CONTRACT_MISSING'),
    ('EXEC-SKILL-4CE778C74EF0D61E',11,'b47374185513db954982c6dd0ad8270b9aa754f0d8b2d52c9fa36797dec54eaf','9e38b6fbfa2cff6a34e0c0005359cac302e9872a4b51baa4efd156e35354cb85','SUPERSEDED_OWNER_NAMING_BEFORE_WRITE'),
    ('EXEC-SKILL-A9294D7B05C8124B',15,'1afb1355a1f96d6a765d88873c52b7d8262fef3ba938f80bcd5ef36bb7637e58','5cea85203cdea51f94ade9be3b246a6063e400818905cf319fa5a2902f5ba915','SUPERSEDED_OWNER_NAMING_BEFORE_WRITE')
   ) AS x(id,step_count,manifest_hash,ledger_hash,reason)
   LOOP
    SELECT * INTO STRICT e FROM public.lf_operation_execution WHERE execution_id=row_case.id;
    event_ref:='SKILL-CREATOR-5530.PREWRITE_CANCELLED.'||e.execution_id;
    ev:=jsonb_build_object('evidence_schema_version','operational-event/v2','execution_id',actor,
     'producer','SKILL_CREATOR_5530_EXACT_PREWRITE_DISPOSITION_V1',
     'purpose','Reconcile owner-authorized invalid pre-write reservation without claiming completed work',
     'acceptance_declared',false,'occurred_at',clock_timestamp(),'operation_code','CREACION_SKILL_LF',
     'historical_execution_id',e.execution_id,'prior_status','IN_PROGRESS','disposition','CANCELLED',
     'reason',row_case.reason,'historical_passed_steps',row_case.step_count,'historical_nonpass_steps',0,
     'retained_manifest_sha256',row_case.manifest_hash,'retained_ledger_sha256',row_case.ledger_hash,
     'retained_original_scope',e.manifest->'scope','work_delivered',false,'github_write_evidenced',false,
     'unfinished_work_preserved_for_future_triage',true,'approvals_transferred',false,'owner_requirement','cristhianlujan/claude-persona-lf-patch issue 5530',
     'automatic_abandonment_policy_changed',false);
    INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,origen,created_by_execution_id,payload)
     VALUES('ARTIFACT_RECONCILED','EXECUTION',event_ref,'Owner-authorized exact invalid pre-write reservation cancelled; historical evidence retained','INFO','DERIVE_FROM_EXECUTION_ID',actor,ev) RETURNING id INTO event_id;
    UPDATE public.lf_operation_execution SET status='CANCELLED',completed_at=clock_timestamp(),updated_by_execution_id=actor
     WHERE execution_id=e.execution_id AND status='IN_PROGRESS' AND manifest=e.manifest;
    IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution z WHERE z.execution_id=e.execution_id AND z.status='CANCELLED' AND z.completed_at IS NOT NULL AND z.manifest=e.manifest AND z.updated_by_execution_id=actor)
     OR NOT EXISTS(SELECT 1 FROM public.lf_eventos v WHERE v.id=event_id AND v.entidad_codigo=event_ref AND v.payload->>'work_delivered'='false' AND v.payload->>'retained_ledger_sha256'=row_case.ledger_hash)
    THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_READBACK_FAILED:%',e.execution_id;END IF;
    SELECT encode(extensions.digest(convert_to(coalesce(jsonb_agg(to_jsonb(s) ORDER BY s.step_order),'[]'::jsonb)::text,'UTF8'),'sha256'),'hex') INTO ledger_hash FROM public.lf_operation_execution_steps s WHERE s.execution_id=e.execution_id;
    IF ledger_hash IS DISTINCT FROM row_case.ledger_hash THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_HISTORY_CHANGED:%',e.execution_id; END IF;
   END LOOP;
   SELECT jsonb_agg(to_jsonb(i) ORDER BY i.skill_run_id) INTO after_invocations FROM public.lf_skill_invocation_v1 i
    WHERE i.child_execution_id IN ('EXEC-SKILL-25E9E7F84EB5A1AB','EXEC-SKILL-4CE778C74EF0D61E','EXEC-SKILL-A9294D7B05C8124B');
   IF after_invocations IS DISTINCT FROM old_invocations THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_INVOCATION_HISTORY_CHANGED'; END IF;
   IF trial THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_ROLLBACK_SENTINEL'; END IF;
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
   IF NOT trial OR SQLERRM<>'SKILL_PREWRITE_DISPOSITION_ROLLBACK_SENTINEL' THEN RAISE; END IF;
  END;
  IF trial THEN
   IF (SELECT count(*) FROM public.lf_operation_execution WHERE execution_id IN ('EXEC-SKILL-25E9E7F84EB5A1AB','EXEC-SKILL-4CE778C74EF0D61E','EXEC-SKILL-A9294D7B05C8124B') AND status='IN_PROGRESS')<>3
    OR EXISTS(SELECT 1 FROM public.lf_eventos WHERE evento_tipo='ARTIFACT_RECONCILED' AND entidad_codigo LIKE 'SKILL-CREATOR-5530.PREWRITE_CANCELLED.%')
   THEN RAISE EXCEPTION 'SKILL_PREWRITE_DISPOSITION_ROLLBACK_RESIDUE'; END IF;
   RAISE NOTICE 'PASS SKILL_PREWRITE_DISPOSITION_ROLLBACK 3/3';
  END IF;
 END LOOP;
 RAISE NOTICE 'PASS SKILL_PREWRITE_DISPOSITION_RECONCILED 3/3';
END $reconcile$;
COMMIT;
