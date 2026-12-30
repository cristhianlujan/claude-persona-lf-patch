-- Actualiza la huella del runtime en el mismo PR. Revertir junto con el código, invirtiendo las huellas.
BEGIN;
DO $fn$
DECLARE f regprocedure:='public.lf_skill_h_programming_analysis_v1(jsonb)'::regprocedure;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'ea6acda8ea328bd7208299411608e423' THEN RAISE EXCEPTION 'SKILL_HANDLER_CHANGED_SINCE_REVIEW'; END IF;
 EXECUTE replace(pg_get_functiondef(f),'845c4633dfc3160552e1d85a2fff36a1685ad28f','d49b1ed38a1581293bc8d3d55871a74e95e4b0ec');
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'c2a3000faa59566d71a5363548a5504b' THEN RAISE EXCEPTION 'SKILL_HANDLER_READBACK_FAILED'; END IF;
END $fn$;
COMMIT;
