-- Owner decision 2026-12-21 20:08 Lima. UX replacement, never a cancellation.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL timezone='UTC';
DO $dispose$
DECLARE
 r record;
 activity timestamptz;
 errors text[]:='{}';
 why text;
 cohort_id constant text:='SALY_P5_UX_CONTEXT_20261221_2008';
 png constant text:='c6af42c8ab775c3cda430a99b86f38decbbcc6833765114686d01a1164b512a9';
BEGIN
 LOCK TABLE private.lf_execution_pins_v1, public.lf_operation_execution_steps,
   private.lf_execution_transition_receipts_v1, private.lf_harness_dispatch_v1 IN SHARE MODE NOWAIT;
 FOR r IN SELECT * FROM (VALUES
   ('EXEC-PROFILE-GATE2-95D22441925E58484DA7B13E','EXEC-PROFILE-GATE2-0C03BB3BFC9993A4DD4DCB66',606,23300,
    'ced0d5ccb339de52e3135fa31b7e1b560c04ba905905433d33820f3e779a9904','262f3dfa86906a3db25a749a7028fae4e6ec52a1201fb217a5fed84cb738515b',
    'ce243f45f90b8a8f49ee862c26dd9d43a589368c224ea8c116fa06e62293fe9a','6bd625388fb640057ecca648edc0c39ad027e32a1bbd6150c53234ba9c292f64')
 ) AS z(old_id,new_id,offer,ev,old_hash,step_hash,pin_hash,receipt)
 LOOP
   SELECT greatest(a.updated_at,a.started_at,(SELECT max(observed_at) FROM public.lf_operation_execution_steps WHERE execution_id=r.old_id))
     INTO activity
     FROM public.lf_operation_execution a JOIN public.lf_operation_execution b
       ON b.execution_id=r.new_id AND b.target_code=a.target_code AND b.operation_code=a.operation_code
      AND b.target_repo=a.target_repo AND b.target_path=a.target_path
      AND b.manifest#>>'{router_profile_handoff,literal_request}'=a.manifest#>>'{router_profile_handoff,literal_request}'
    WHERE a.execution_id=r.old_id AND a.status='IN_PROGRESS' AND a.operation_code='EJECUCION_PERFIL_LF'
      AND a.lease_owner IS NULL AND a.lease_expires_at IS NULL
      AND private.lf_sha256_jsonb_v1(to_jsonb(a))=r.old_hash
      AND a.manifest#>>'{router_profile_handoff,business}'='LF'
      AND b.manifest#>>'{router_profile_handoff,business}'='SALY'
      AND b.manifest#>>'{router_profile_handoff,scope,target_type}'='PIEZA_PUBLICITARIA'
      AND b.manifest#>>'{router_profile_handoff,scope,target_hint}'='SALY_P5_publicidad_prueba_01.png, sha256 '||png
      AND b.status='COMPLETED'
      AND b.manifest->>'input_sha256'=a.manifest->>'input_sha256'
      AND b.manifest->>'input_sha256'='sha256:4225b42439d853a84683532d5f87b8b50a058d72d5261c08d5c7132136d29f84'
      AND (SELECT count(DISTINCT step_id) FROM public.lf_operation_execution_steps
           WHERE execution_id=b.execution_id AND status='STEP_PASS_WITH_EVIDENCE')=11
    FOR UPDATE OF a,b NOWAIT;
   IF NOT FOUND OR NOT EXISTS (SELECT FROM private.lf_operation_execution_open_v1 WHERE execution_id=r.old_id)
      OR EXISTS (SELECT FROM private.lf_harness_dispatch_v1 WHERE execution_id=r.old_id AND status IN ('QUEUED','CLAIMED'))
      OR (SELECT private.lf_sha256_jsonb_v1(jsonb_agg(to_jsonb(s) ORDER BY step_order))
          FROM public.lf_operation_execution_steps s WHERE execution_id=r.old_id) IS DISTINCT FROM r.step_hash
      OR (SELECT private.lf_sha256_jsonb_v1(jsonb_agg(to_jsonb(p) ORDER BY seq))
          FROM private.lf_execution_pins_v1 p WHERE execution_id=r.old_id) IS DISTINCT FROM r.pin_hash
      OR NOT EXISTS (SELECT FROM private.lf_execution_transition_receipts_v1 t
          WHERE t.execution_id=r.old_id AND t.seq=r.offer AND t.step_id='context_admission'
            AND t.receipt_sha256=r.receipt AND private.lf_sha256_jsonb_v1(t.decision_material)=r.receipt
            AND t.decision_material#>>'{d07_step_recovery,state}'='OFFERED'
            AND NOT EXISTS (SELECT FROM private.lf_execution_transition_receipts_v1 u WHERE u.execution_id=r.old_id AND u.seq>r.offer))
      OR NOT EXISTS (SELECT FROM public.lf_operation_execution_steps s
          WHERE s.execution_id=r.new_id AND s.step_id='context_admission' AND s.status='STEP_PASS_WITH_EVIDENCE'
            AND s.evidence_payload->>'context_event_id'=r.ev::text
            AND s.evidence_payload#>>'{context_capsule,channel_context,product_context,artifact_sha256}'=png
            AND s.evidence_payload#>>'{context_capsule,channel_context,product_context,status}'='RESOLVED'
            AND s.evidence_payload#>>'{family_reuse_catalog,status}'='SKIPPED') THEN
     errors:=array_append(errors,'RECHECK_SEALS_HISTORY_AND_RECOVERY:'||r.old_id);
     CONTINUE;
   END IF;
   why:='Mismo pedido de publicidad. Sello LF sin huella sustituido por '||r.new_id||
     ' con SALY y SHA-256, evento '||r.ev||'. Conservar D07 '||r.offer||' como historia. Sucesora completada 11/11.';
   INSERT INTO private.lf_harness_execution_deprecation_v1
     (execution_id,cohort,reason_code,reason_text,operation_code,status_at_deprecation,last_activity_at)
   VALUES(r.old_id,cohort_id,'SUPERSEDED_SEALED_SCOPE',why,'EJECUCION_PERFIL_LF','IN_PROGRESS',activity);
   IF EXISTS (SELECT FROM private.lf_operation_execution_open_v1 WHERE execution_id=r.old_id)
      OR NOT EXISTS (SELECT FROM private.lf_harness_execution_deprecation_v1 WHERE execution_id=r.old_id AND reason_text=why) THEN
     errors:=array_append(errors,'RECHECK_DISPOSITION:'||r.old_id);
   END IF;
 END LOOP;
 IF cardinality(errors)>0 OR (SELECT count(*) FROM private.lf_harness_execution_deprecation_v1 WHERE cohort=cohort_id)<>1 THEN
   RAISE EXCEPTION 'SALY_AD_DISPOSITION_ABORT %',errors USING HINT='Reconcile the exact pairs, recovery offers, pins, context receipts and open view before retrying.';
 END IF;
EXCEPTION WHEN lock_not_available THEN
 RAISE EXCEPTION 'SALY_AD_DISPOSITION_BUSY' USING HINT='Wait for concurrent work and recheck the UX pair before retrying Train.';
END $dispose$;
COMMIT;
