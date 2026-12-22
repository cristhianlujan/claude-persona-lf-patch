-- Owner disposition 2026-12-21. Retain steps, pins and both execution records.
BEGIN;
SET LOCAL lock_timeout = '3s';
DO $dispose$
DECLARE
 old_id constant text := 'EXEC-SKILL-8168FF733293B0AF';
 replacement constant text := 'EXEC-SKILL-4D46260ECB4BF2FB';
 parent_id constant text := 'EXEC-PROFILE-GATE2-113D3D7B92B5F68C75449D9F';
 op constant text := 'ACTUALIZACION_PERFIL_LF';
 disposition constant text := 'Sustituida antes de github_write por '||replacement||' (17/17, #6393 y #6401). No relanzar. Despacho 9080 sustituido.';
 activity timestamptz;
BEGIN
 LOCK TABLE private.lf_execution_pins_v1, public.lf_operation_execution_steps,
   private.lf_execution_transition_receipts_v1 IN SHARE MODE NOWAIT;
 LOCK TABLE private.lf_harness_dispatch_v1 IN SHARE ROW EXCLUSIVE MODE NOWAIT;
 SELECT greatest(a.updated_at,a.started_at,(SELECT max(observed_at) FROM public.lf_operation_execution_steps WHERE execution_id=old_id))
 INTO activity FROM public.lf_operation_execution a
 JOIN public.lf_operation_execution b ON b.execution_id=replacement AND b.operation_code=a.operation_code
   AND b.target_code=a.target_code AND b.target_path=a.target_path AND b.target_repo=a.target_repo
   AND b.created_by_execution_id=a.created_by_execution_id
 JOIN public.lf_operation_execution p ON p.execution_id=a.created_by_execution_id
 WHERE a.execution_id=old_id AND a.operation_code=op AND a.target_code='PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF'
   AND a.updated_at='2026-12-21 22:40:48.3576+00' AND a.status='IN_PROGRESS'
   AND a.completed_at IS NULL AND a.lease_owner IS NULL AND a.lease_expires_at IS NULL
   AND p.execution_id=parent_id AND p.status='COMPLETED' AND p.manifest->>'operation_closed'='true'
   AND b.status='COMPLETED' AND b.manifest->>'operation_closed'='true'
 FOR UPDATE OF a,b,p NOWAIT;
 IF NOT FOUND OR NOT EXISTS (SELECT FROM private.lf_operation_execution_open_v1 WHERE execution_id=old_id)
 OR (SELECT count(*)<>4 OR count(*) FILTER(WHERE pin_kind='OPERATION_REVISION'
   AND pin_sha256='86ca0bd780c32c543f0754f080bc631a930dd44696d521683004006769c9524a')<>1
   FROM private.lf_execution_pins_v1 WHERE execution_id=old_id)
 OR EXISTS (SELECT FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=old_id
   AND (decision='BLOCK' OR decision_material ?| ARRAY['d07_recovery','d07_step_recovery']))
 OR EXISTS (SELECT FROM (VALUES
   (old_id,5,'f253fc113cab5741d343a42117f28b76db49ecb2587b941ebfab258bae3c7ead'),
   (replacement,17,'48bd3b6758d1550d657db40f6ed46e4c492ee03d57f69d7ae86b40c681c316b3')
 ) AS x(id,n,h) WHERE (SELECT count(*)<>x.n OR
   encode(sha256(convert_to(string_agg(step_order::text||':'||step_id||':'||status,',' ORDER BY step_order),'UTF8')),'hex') IS DISTINCT FROM x.h
   FROM public.lf_operation_execution_steps WHERE execution_id=x.id)) THEN
   RAISE EXCEPTION 'EVIDENCE_UPDATE_STATE_DRIFT' USING HINT='Recheck parent, target, lease, pins, recovery and both step histories before retrying.';
 END IF;
 UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=clock_timestamp()
 WHERE execution_id=old_id AND dispatch_id=9080 AND operation_code=op AND status='QUEUED'
 AND claimed_by IS NULL AND claimed_at IS NULL AND closed_at IS NULL
 AND cursor_step='evolution_decision' AND lane='NATIVE_OWNER_UNDECLARED';
 IF NOT FOUND OR EXISTS (SELECT FROM private.lf_harness_dispatch_v1 WHERE execution_id=old_id AND status IN ('QUEUED','CLAIMED')) THEN
   RAISE EXCEPTION 'EVIDENCE_DISPATCH_DRIFT' USING HINT='Reconcile dispatch 9080 and confirm no other live dispatch before retrying.';
 END IF;
 INSERT INTO private.lf_harness_execution_deprecation_v1
 (execution_id,cohort,reason_code,reason_text,operation_code,status_at_deprecation,last_activity_at)
 VALUES(old_id,'EVIDENCE_UPDATE_20261221','SUPERSEDED_BEFORE_WRITE',disposition,op,'IN_PROGRESS',activity);
 IF EXISTS (SELECT FROM private.lf_operation_execution_open_v1 WHERE execution_id=old_id)
 OR NOT EXISTS (SELECT FROM private.lf_harness_execution_deprecation_v1 d JOIN private.lf_harness_dispatch_v1 h USING(execution_id)
 WHERE d.execution_id=old_id AND d.reason_text=disposition AND h.dispatch_id=9080 AND h.status='SUPERSEDED' AND h.closed_at IS NOT NULL) THEN
   RAISE EXCEPTION 'EVIDENCE_DISPOSITION_READBACK' USING HINT='Verify disposition, open view and dispatch history before retrying.';
 END IF;
EXCEPTION WHEN lock_not_available THEN
 RAISE EXCEPTION 'EVIDENCE_UPDATE_BUSY' USING HINT='Retry through Train after concurrent work ends.';
END $dispose$;
COMMIT;
