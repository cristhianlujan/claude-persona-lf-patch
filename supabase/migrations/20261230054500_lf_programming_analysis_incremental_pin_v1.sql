-- Actualiza la huella del runtime en el mismo PR. Revertir junto con el código, invirtiendo las huellas.
BEGIN;
DO $fn$
DECLARE f regprocedure:='public.lf_skill_h_programming_analysis_v1(jsonb)'::regprocedure;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'ea6acda8ea328bd7208299411608e423' THEN RAISE EXCEPTION 'SKILL_HANDLER_CHANGED_SINCE_REVIEW'; END IF;
 EXECUTE replace(pg_get_functiondef(f),'845c4633dfc3160552e1d85a2fff36a1685ad28f','5865b244d93c8b10610e9facfef773d0531f8e22');
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM '7d6d05bdd829daae4ba299339f42d390' THEN RAISE EXCEPTION 'SKILL_HANDLER_READBACK_FAILED'; END IF;
END $fn$;
COMMIT;
