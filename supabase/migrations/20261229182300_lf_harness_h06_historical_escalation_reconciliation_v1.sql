-- H06: owner-approved reconciliation of exactly 29 historical escalations.
-- Reuse the governed Train actor, row locks, closure columns and readback
-- of 20261221172315_lf_harness_dispatch_terminal_reconciliation_v1.sql.
-- Do not retire, resume, close, or otherwise alter an execution or dispatch.
BEGIN;
DO $reconcile$
DECLARE
 tr text; r record; e0 public.lf_operation_execution%ROWTYPE;
 x0 private.lf_harness_execution_escalation_v1%ROWTYPE;
 failures text[]:=ARRAY[]::text[]; scope0 jsonb:='[]'::jsonb;
 proof0 jsonb; close0 jsonb; n0 integer; clean0 integer; close_count0 integer;
 changed0 integer:=0; verified0 integer:=0; at0 timestamptz:=clock_timestamp();
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   -- Train can assign a later version when main advances; bind its exact PR and current version.
   AND e.target_code ~ '^[0-9]{14}_lf_harness_h06_historical_escalation_reconciliation_v1
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
  RAISE EXCEPTION 'H06_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.';
 END IF;
 -- Validate every authorized subject and keep its execution/alert locked through
 -- write and readback. No wildcard, historical sweep, or new admission.
 FOR r IN SELECT * FROM (VALUES
   (12,'EXEC-SKILL-075101D8D8BA2BA5','ACTUALIZACION_SKILL_LF','ADMISSION_EVIDENCE_MISSING','ABANDONED','2026-12-24 13:39:45.75847+00'::timestamptz),
   (18,'EXEC-PROFILE-GATE2-70EA06C6F9368574E4615EA9','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-21 23:37:07.982661+00'::timestamptz),
   (19,'EXEC-PROFILE-GATE2-0C03BB3BFC9993A4DD4DCB66','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-22 05:55:30.746174+00'::timestamptz),
   (24,'EXEC-SKILL-6C744D28C9F9A6AD','ACTUALIZACION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-22 15:32:34.188013+00'::timestamptz),
   (25,'EXEC-SKILL-CFDA02FA16B7988A','ACTUALIZACION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-24 13:24:01.477331+00'::timestamptz),
   (26,'EXEC-PROFILE-GATE2-E9B1C886FBDA9FD94E02A188','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-22 18:57:04.954621+00'::timestamptz),
   (27,'EXEC-SKILL-69F92AFE2043AB45','CREACION_PERFIL_LF','DISPATCH_UNCLAIMED','CONTROLLED_READ_ONLY_PASS',NULL::timestamptz),
   (29,'EXEC-SKILL-4A1E268040871360','ACTUALIZACION_SKILL_LF','ADMISSION_EVIDENCE_MISSING','ABANDONED','2026-12-24 13:39:45.75847+00'::timestamptz),
   (31,'EXEC-PROFILE-GATE2-AD4209117B791574D198DD4C','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-23 13:30:02.235817+00'::timestamptz),
   (32,'EXEC-PROFILE-GATE2-ABDBDFDB833D434159DB8724','EJECUCION_PERFIL_LF','STEP_BLOCKED','COMPLETED','2026-12-26 23:04:03.198594+00'::timestamptz),
   (33,'EXEC-SKILL-378E78E56AD2238C','CREACION_SKILL_LF','ADMISSION_EVIDENCE_MISSING','ABANDONED','2026-12-24 06:06:16.151071+00'::timestamptz),
   (34,'EXEC-SKILL-6A282DDB5D153BE6','CREACION_SKILL_LF','ADMISSION_EVIDENCE_MISSING','ABANDONED','2026-12-24 06:06:16.151071+00'::timestamptz),
   (35,'EXEC-PROFILE-GATE2-1837F060EA76D362F61D6B70','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-23 18:26:35.765432+00'::timestamptz),
   (36,'EXEC-PROFILE-GATE2-1F1E58EF2ED38228357DE926','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-23 18:27:35.43908+00'::timestamptz),
   (37,'EXEC-PROFILE-GATE2-D1FF66EA0A76F1F76AA78418','EJECUCION_PERFIL_LF','STEP_BLOCKED','COMPLETED','2026-12-24 04:51:26.627342+00'::timestamptz),
   (40,'EXEC-SKILL-826EF5909EC193EA','CREACION_PERFIL_LF','DISPATCH_UNCLAIMED','SUPERSEDED','2026-12-24 05:41:36.843927+00'::timestamptz),
   (41,'EXEC-SKILL-FD531443FD6D91ED','ACTUALIZACION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-24 00:49:36.967897+00'::timestamptz),
   (42,'EXEC-SKILL-DF410563FF90F94A','ACTUALIZACION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-24 00:39:03.058928+00'::timestamptz),
   (43,'EXEC-PROFILE-GATE2-5D41D1730A46A2E354215ED9','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-24 00:19:14.724366+00'::timestamptz),
   (45,'EXEC-SKILL-959F4DDDBC79A8AC','CREACION_PERFIL_LF','DISPATCH_UNCLAIMED','CONTROLLED_READ_ONLY_PASS',NULL::timestamptz),
   (46,'EXEC-PROFILE-GATE2-AC705004BC9FF48AD5163CE7','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','ABANDONED','2026-12-28 23:09:13.588719+00'::timestamptz),
   (47,'EXEC-PROFILE-GATE2-0602FF666D45976BA09B5395','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','ABANDONED','2026-12-28 23:09:13.588719+00'::timestamptz),
   (48,'EXEC-PROFILE-GATE2-6A2F2B3C17D2E41B3FF92DCA','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-25 23:41:14.542884+00'::timestamptz),
   (49,'EXEC-PROFILE-GATE2-989D6159A305FF5C67118944','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-24 23:34:30.879129+00'::timestamptz),
   (50,'EXEC-PROFILE-GATE2-74AAD7549D32FC454C1C0962','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','ABANDONED','2026-12-28 23:09:13.588719+00'::timestamptz),
   (53,'EXEC-PROFILE-GATE2-AC9EB3158BC6CAAB22047116','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','ABANDONED','2026-12-28 23:09:13.588719+00'::timestamptz),
   (62,'EXEC-PROFILE-GATE2-6380F9EEC7B23EF0BBA62760','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-26 23:32:04.165087+00'::timestamptz),
   (69,'EXEC-PROFILE-GATE2-189CB1217A0E08303EC14C2F','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-29 00:12:59.182435+00'::timestamptz),
   (70,'EXEC-PROFILE-GATE2-BDBFA97FB32C127E0FAB64DA','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-29 00:15:49.59404+00'::timestamptz)
 ) AS authorized(escalation_id,execution_id,operation_code,cause_code,terminal_status,completed_at)
 ORDER BY escalation_id LOOP
  SELECT * INTO e0 FROM public.lf_operation_execution
    WHERE execution_id=r.execution_id AND operation_code=r.operation_code FOR UPDATE;
  IF NOT FOUND THEN
   failures:=array_append(failures,concat(r.escalation_id,':EXECUTION_IDENTITY_CHANGED')); CONTINUE;
  END IF;
  SELECT * INTO x0 FROM private.lf_harness_execution_escalation_v1
    WHERE escalation_id=r.escalation_id AND execution_id=r.execution_id
      AND operation_code=r.operation_code AND cause_code=r.cause_code FOR UPDATE;
  IF NOT FOUND THEN
   failures:=array_append(failures,concat(r.escalation_id,':ALERT_IDENTITY_CHANGED')); CONTINUE;
  END IF;
  IF e0.status IS DISTINCT FROM r.terminal_status OR e0.completed_at IS DISTINCT FROM r.completed_at
     OR e0.lease_owner IS NOT NULL OR e0.lease_expires_at IS NOT NULL THEN
   failures:=array_append(failures,concat(r.escalation_id,':TERMINAL_STATE_CHANGED'));
  END IF;
  IF x0.resolved_at IS NOT NULL OR x0.resolved_by IS NOT NULL OR x0.resolution_evidence IS NOT NULL THEN
   failures:=array_append(failures,concat(r.escalation_id,':ALERT_ALREADY_RESOLVED'));
  END IF;
  IF EXISTS (SELECT 1 FROM private.lf_harness_dispatch_v1 d WHERE d.execution_id=r.execution_id AND d.status IN ('QUEUED','CLAIMED')) THEN
   failures:=array_append(failures,concat(r.escalation_id,':ACTIVE_DISPATCH'));
  END IF;
  close0:=NULL;
  IF r.completed_at IS NULL THEN
   -- IDs 27 and 45 have a controlled read-only terminal state but no timestamp.
   -- Recheck their actual clean close and all 38 clean recorded steps.
   SELECT count(*),count(*) FILTER (WHERE s.status='STEP_CLEAN_PASS'),
      count(*) FILTER (WHERE s.step_id='close' AND s.status='STEP_CLEAN_PASS' AND nullif(s.evidence_ref,'') IS NOT NULL)
     INTO n0,clean0,close_count0
   FROM public.lf_operation_execution_steps s WHERE s.execution_id=r.execution_id;
   IF r.terminal_status IS DISTINCT FROM 'CONTROLLED_READ_ONLY_PASS' OR n0<>38 OR clean0<>38 OR close_count0<>1 THEN
    failures:=array_append(failures,concat(r.escalation_id,':CONTROLLED_CLOSE_EVIDENCE_CHANGED'));
   ELSE
    SELECT jsonb_build_object('step_id',s.step_id,'status',s.status,'evidence_ref',s.evidence_ref,
      'observed_at',s.observed_at,'recorded_steps',n0,'clean_steps',clean0) INTO STRICT close0
    FROM public.lf_operation_execution_steps s WHERE s.execution_id=r.execution_id
      AND s.step_id='close' AND s.status='STEP_CLEAN_PASS' AND nullif(s.evidence_ref,'') IS NOT NULL;
   END IF;
  END IF;
  proof0:=jsonb_build_object('disposition',e0.status,'cause_code',r.cause_code,'execution_id',r.execution_id,
    'escalation_id',r.escalation_id,'authority_execution_id',tr,'owner_decision','2026-12-29 H06 historical 29 alert scope',
    'previous_status',e0.status,'completed_at',e0.completed_at,
    'completion_basis',CASE WHEN r.completed_at IS NULL THEN 'CONTROLLED_READ_ONLY_CLOSE_STEP' ELSE 'EXECUTION_COMPLETED_AT' END,
    'close_step',close0,'source','public.lf_operation_execution',
    'action','Reconcile only the historical alert. Preserve execution, dispatch and recorded evidence.');
  scope0:=scope0||jsonb_build_array(proof0);
 END LOOP;
 IF cardinality(failures)>0 OR jsonb_array_length(scope0)<>29 THEN
  RAISE EXCEPTION 'H06_HISTORICAL_RECONCILIATION_BLOCKED: %',array_to_string(failures,',')
    USING HINT='Re-read the exact affected alerts and execution states; do not close a changed subject or partially apply this scope.';
 END IF;
 FOR proof0 IN SELECT value FROM jsonb_array_elements(scope0) LOOP
  UPDATE private.lf_harness_execution_escalation_v1 SET resolved_at=at0,resolved_by=tr,resolution_evidence=proof0
   WHERE escalation_id=(proof0->>'escalation_id')::bigint AND execution_id=proof0->>'execution_id' AND resolved_at IS NULL;
  IF FOUND THEN changed0:=changed0+1; END IF;
  IF EXISTS(SELECT 1 FROM private.lf_harness_execution_escalation_v1 x
    WHERE x.escalation_id=(proof0->>'escalation_id')::bigint AND x.execution_id=proof0->>'execution_id'
      AND x.resolved_by=tr AND x.resolved_at=at0 AND x.resolution_evidence=proof0) THEN
   verified0:=verified0+1;
  END IF;
 END LOOP;
 IF changed0<>29 OR verified0<>29 THEN
  RAISE EXCEPTION 'H06_HISTORICAL_READBACK_FAILED: changed=%, verified=%',changed0,verified0
    USING HINT='Reconcile the exact authorized closure evidence; roll back the entire migration.';
 END IF;
END $reconcile$;
COMMIT;

   AND e.manifest->>'pr'='8435'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
  RAISE EXCEPTION 'H06_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.';
 END IF;
 -- Validate every authorized subject and keep its execution/alert locked through
 -- write and readback. No wildcard, historical sweep, or new admission.
 FOR r IN SELECT * FROM (VALUES
   (12,'EXEC-SKILL-075101D8D8BA2BA5','ACTUALIZACION_SKILL_LF','ADMISSION_EVIDENCE_MISSING','ABANDONED','2026-12-24 13:39:45.75847+00'::timestamptz),
   (18,'EXEC-PROFILE-GATE2-70EA06C6F9368574E4615EA9','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-21 23:37:07.982661+00'::timestamptz),
   (19,'EXEC-PROFILE-GATE2-0C03BB3BFC9993A4DD4DCB66','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-22 05:55:30.746174+00'::timestamptz),
   (24,'EXEC-SKILL-6C744D28C9F9A6AD','ACTUALIZACION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-22 15:32:34.188013+00'::timestamptz),
   (25,'EXEC-SKILL-CFDA02FA16B7988A','ACTUALIZACION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-24 13:24:01.477331+00'::timestamptz),
   (26,'EXEC-PROFILE-GATE2-E9B1C886FBDA9FD94E02A188','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-22 18:57:04.954621+00'::timestamptz),
   (27,'EXEC-SKILL-69F92AFE2043AB45','CREACION_PERFIL_LF','DISPATCH_UNCLAIMED','CONTROLLED_READ_ONLY_PASS',NULL::timestamptz),
   (29,'EXEC-SKILL-4A1E268040871360','ACTUALIZACION_SKILL_LF','ADMISSION_EVIDENCE_MISSING','ABANDONED','2026-12-24 13:39:45.75847+00'::timestamptz),
   (31,'EXEC-PROFILE-GATE2-AD4209117B791574D198DD4C','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-23 13:30:02.235817+00'::timestamptz),
   (32,'EXEC-PROFILE-GATE2-ABDBDFDB833D434159DB8724','EJECUCION_PERFIL_LF','STEP_BLOCKED','COMPLETED','2026-12-26 23:04:03.198594+00'::timestamptz),
   (33,'EXEC-SKILL-378E78E56AD2238C','CREACION_SKILL_LF','ADMISSION_EVIDENCE_MISSING','ABANDONED','2026-12-24 06:06:16.151071+00'::timestamptz),
   (34,'EXEC-SKILL-6A282DDB5D153BE6','CREACION_SKILL_LF','ADMISSION_EVIDENCE_MISSING','ABANDONED','2026-12-24 06:06:16.151071+00'::timestamptz),
   (35,'EXEC-PROFILE-GATE2-1837F060EA76D362F61D6B70','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-23 18:26:35.765432+00'::timestamptz),
   (36,'EXEC-PROFILE-GATE2-1F1E58EF2ED38228357DE926','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-23 18:27:35.43908+00'::timestamptz),
   (37,'EXEC-PROFILE-GATE2-D1FF66EA0A76F1F76AA78418','EJECUCION_PERFIL_LF','STEP_BLOCKED','COMPLETED','2026-12-24 04:51:26.627342+00'::timestamptz),
   (40,'EXEC-SKILL-826EF5909EC193EA','CREACION_PERFIL_LF','DISPATCH_UNCLAIMED','SUPERSEDED','2026-12-24 05:41:36.843927+00'::timestamptz),
   (41,'EXEC-SKILL-FD531443FD6D91ED','ACTUALIZACION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-24 00:49:36.967897+00'::timestamptz),
   (42,'EXEC-SKILL-DF410563FF90F94A','ACTUALIZACION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-24 00:39:03.058928+00'::timestamptz),
   (43,'EXEC-PROFILE-GATE2-5D41D1730A46A2E354215ED9','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-24 00:19:14.724366+00'::timestamptz),
   (45,'EXEC-SKILL-959F4DDDBC79A8AC','CREACION_PERFIL_LF','DISPATCH_UNCLAIMED','CONTROLLED_READ_ONLY_PASS',NULL::timestamptz),
   (46,'EXEC-PROFILE-GATE2-AC705004BC9FF48AD5163CE7','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','ABANDONED','2026-12-28 23:09:13.588719+00'::timestamptz),
   (47,'EXEC-PROFILE-GATE2-0602FF666D45976BA09B5395','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','ABANDONED','2026-12-28 23:09:13.588719+00'::timestamptz),
   (48,'EXEC-PROFILE-GATE2-6A2F2B3C17D2E41B3FF92DCA','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-25 23:41:14.542884+00'::timestamptz),
   (49,'EXEC-PROFILE-GATE2-989D6159A305FF5C67118944','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-24 23:34:30.879129+00'::timestamptz),
   (50,'EXEC-PROFILE-GATE2-74AAD7549D32FC454C1C0962','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','ABANDONED','2026-12-28 23:09:13.588719+00'::timestamptz),
   (53,'EXEC-PROFILE-GATE2-AC9EB3158BC6CAAB22047116','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','ABANDONED','2026-12-28 23:09:13.588719+00'::timestamptz),
   (62,'EXEC-PROFILE-GATE2-6380F9EEC7B23EF0BBA62760','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-26 23:32:04.165087+00'::timestamptz),
   (69,'EXEC-PROFILE-GATE2-189CB1217A0E08303EC14C2F','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-29 00:12:59.182435+00'::timestamptz),
   (70,'EXEC-PROFILE-GATE2-BDBFA97FB32C127E0FAB64DA','EJECUCION_PERFIL_LF','DISPATCH_UNCLAIMED','COMPLETED','2026-12-29 00:15:49.59404+00'::timestamptz)
 ) AS authorized(escalation_id,execution_id,operation_code,cause_code,terminal_status,completed_at)
 ORDER BY escalation_id LOOP
  SELECT * INTO e0 FROM public.lf_operation_execution
    WHERE execution_id=r.execution_id AND operation_code=r.operation_code FOR UPDATE;
  IF NOT FOUND THEN
   failures:=array_append(failures,concat(r.escalation_id,':EXECUTION_IDENTITY_CHANGED')); CONTINUE;
  END IF;
  SELECT * INTO x0 FROM private.lf_harness_execution_escalation_v1
    WHERE escalation_id=r.escalation_id AND execution_id=r.execution_id
      AND operation_code=r.operation_code AND cause_code=r.cause_code FOR UPDATE;
  IF NOT FOUND THEN
   failures:=array_append(failures,concat(r.escalation_id,':ALERT_IDENTITY_CHANGED')); CONTINUE;
  END IF;
  IF e0.status IS DISTINCT FROM r.terminal_status OR e0.completed_at IS DISTINCT FROM r.completed_at
     OR e0.lease_owner IS NOT NULL OR e0.lease_expires_at IS NOT NULL THEN
   failures:=array_append(failures,concat(r.escalation_id,':TERMINAL_STATE_CHANGED'));
  END IF;
  IF x0.resolved_at IS NOT NULL OR x0.resolved_by IS NOT NULL OR x0.resolution_evidence IS NOT NULL THEN
   failures:=array_append(failures,concat(r.escalation_id,':ALERT_ALREADY_RESOLVED'));
  END IF;
  IF EXISTS (SELECT 1 FROM private.lf_harness_dispatch_v1 d WHERE d.execution_id=r.execution_id AND d.status IN ('QUEUED','CLAIMED')) THEN
   failures:=array_append(failures,concat(r.escalation_id,':ACTIVE_DISPATCH'));
  END IF;
  close0:=NULL;
  IF r.completed_at IS NULL THEN
   -- IDs 27 and 45 have a controlled read-only terminal state but no timestamp.
   -- Recheck their actual clean close and all 38 clean recorded steps.
   SELECT count(*),count(*) FILTER (WHERE s.status='STEP_CLEAN_PASS'),
      count(*) FILTER (WHERE s.step_id='close' AND s.status='STEP_CLEAN_PASS' AND nullif(s.evidence_ref,'') IS NOT NULL)
     INTO n0,clean0,close_count0
   FROM public.lf_operation_execution_steps s WHERE s.execution_id=r.execution_id;
   IF r.terminal_status IS DISTINCT FROM 'CONTROLLED_READ_ONLY_PASS' OR n0<>38 OR clean0<>38 OR close_count0<>1 THEN
    failures:=array_append(failures,concat(r.escalation_id,':CONTROLLED_CLOSE_EVIDENCE_CHANGED'));
   ELSE
    SELECT jsonb_build_object('step_id',s.step_id,'status',s.status,'evidence_ref',s.evidence_ref,
      'observed_at',s.observed_at,'recorded_steps',n0,'clean_steps',clean0) INTO STRICT close0
    FROM public.lf_operation_execution_steps s WHERE s.execution_id=r.execution_id
      AND s.step_id='close' AND s.status='STEP_CLEAN_PASS' AND nullif(s.evidence_ref,'') IS NOT NULL;
   END IF;
  END IF;
  proof0:=jsonb_build_object('disposition',e0.status,'cause_code',r.cause_code,'execution_id',r.execution_id,
    'escalation_id',r.escalation_id,'authority_execution_id',tr,'owner_decision','2026-12-29 H06 historical 29 alert scope',
    'previous_status',e0.status,'completed_at',e0.completed_at,
    'completion_basis',CASE WHEN r.completed_at IS NULL THEN 'CONTROLLED_READ_ONLY_CLOSE_STEP' ELSE 'EXECUTION_COMPLETED_AT' END,
    'close_step',close0,'source','public.lf_operation_execution',
    'action','Reconcile only the historical alert. Preserve execution, dispatch and recorded evidence.');
  scope0:=scope0||jsonb_build_array(proof0);
 END LOOP;
 IF cardinality(failures)>0 OR jsonb_array_length(scope0)<>29 THEN
  RAISE EXCEPTION 'H06_HISTORICAL_RECONCILIATION_BLOCKED: %',array_to_string(failures,',')
    USING HINT='Re-read the exact affected alerts and execution states; do not close a changed subject or partially apply this scope.';
 END IF;
 FOR proof0 IN SELECT value FROM jsonb_array_elements(scope0) LOOP
  UPDATE private.lf_harness_execution_escalation_v1 SET resolved_at=at0,resolved_by=tr,resolution_evidence=proof0
   WHERE escalation_id=(proof0->>'escalation_id')::bigint AND execution_id=proof0->>'execution_id' AND resolved_at IS NULL;
  IF FOUND THEN changed0:=changed0+1; END IF;
  IF EXISTS(SELECT 1 FROM private.lf_harness_execution_escalation_v1 x
    WHERE x.escalation_id=(proof0->>'escalation_id')::bigint AND x.execution_id=proof0->>'execution_id'
      AND x.resolved_by=tr AND x.resolved_at=at0 AND x.resolution_evidence=proof0) THEN
   verified0:=verified0+1;
  END IF;
 END LOOP;
 IF changed0<>29 OR verified0<>29 THEN
  RAISE EXCEPTION 'H06_HISTORICAL_READBACK_FAILED: changed=%, verified=%',changed0,verified0
    USING HINT='Reconcile the exact authorized closure evidence; roll back the entire migration.';
 END IF;
END $reconcile$;
COMMIT;
