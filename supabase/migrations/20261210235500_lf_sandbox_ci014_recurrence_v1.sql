-- Recurrence of an existing EKB entry; no new knowledge identity or runtime change.
BEGIN;
DO $ekb$
DECLARE
 marker constant text := '[RECURRENCIA_SANDBOX_PR5736_20261210]';
 evidence_delta constant text := '[RECURRENCIA_SANDBOX_PR5736_20261210] PASE 48659314469 job 149555626642 FAIL_CHANGESET_MULTIPLE_SOLUTIONS on c97560a2ff7c964adf77eca562685b03f7a404d1 after #5734 advanced main from 25ebc89c to 2fd7dd72. Reconciled exact owned blobs without force-push in a2528c7f4bbddb8c747db068403310dfdf8ccb7a; comparison contained only three owned paths, PASE 48659588375 SUCCESS. After the separately approved generic-consumer delta and current-base refresh, final head 611138f21456b37f1dfd9daf497f2af19ca2aa3d: PASE 48675018685 SUCCESS, focal job 149610654783 10/10 PASS, Train 48675177699 SUCCESS, merge 97616a0798236194df7b717e22c3d9ce269a0715. Reuse CI-014 prevention: exact main before admission, compare authorized paths, preserve concurrent changes, reconcile without force-push, validate exact head. No new rule or runtime activation. Source https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5736#issuecomment-7602167134';
BEGIN
 IF (SELECT count(*) FROM public.lf_error_knowledge WHERE codigo='CI-014' AND frecuencia=7 AND updated_at='2026-10-01 02:38:03.448041+00'::timestamptz AND estado='activo' AND strpos(coalesce(evidencia,''),marker)=0)<>1 THEN
  RAISE EXCEPTION 'LF_SANDBOX_CI014_PREIMAGE_MISMATCH';
 END IF;
 UPDATE public.lf_error_knowledge
 SET evidencia=concat_ws(E'\n',evidencia,evidence_delta),
     frecuencia=frecuencia+1,
     ultima_vez=greatest(ultima_vez,'2026-12-10T22:09:44Z'::timestamptz),
     updated_at=clock_timestamp()
 WHERE codigo='CI-014' AND frecuencia=7 AND updated_at='2026-10-01 02:38:03.448041+00'::timestamptz AND estado='activo' AND strpos(coalesce(evidencia,''),marker)=0;
 IF NOT FOUND OR (SELECT count(*) FROM public.lf_error_knowledge WHERE codigo='CI-014' AND frecuencia=8 AND estado='activo' AND strpos(coalesce(evidencia,''),marker)>0)<>1 THEN
   RAISE EXCEPTION 'LF_SANDBOX_CI014_READBACK_MISMATCH';
 END IF;
END $ekb$;
COMMIT;
