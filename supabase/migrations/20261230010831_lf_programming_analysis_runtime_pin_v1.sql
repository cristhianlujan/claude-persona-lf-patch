-- Pone al día la huella del programa de PROGRAMMING_ANALYSIS_LF.
-- #8184 (28/12/2026) cambió skills/programming_analysis/runtime y no actualizó esta huella: desde entonces la
-- base rechaza con RUNTIME_NOT_CURRENT a todo Analista que use el programa publicado.
-- Mismo mecanismo que 20261224190000. Solo cambia la huella; permisos, dueño y reglas del control se conservan.
-- Vuelta atrás: repetir esta migración con las dos huellas invertidas, junto con el código anterior.
BEGIN;
DO $fn$
DECLARE f regprocedure:='public.lf_skill_h_programming_analysis_v1(jsonb)'::regprocedure;
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'f2e56c93bbb5c21407a97e7f5584606c' THEN RAISE EXCEPTION 'SKILL_HANDLER_CHANGED_SINCE_REVIEW'; END IF;
 EXECUTE replace(pg_get_functiondef(f),'260219a25d7559bcdee48fa17a9c384b180c620c','845c4633dfc3160552e1d85a2fff36a1685ad28f');
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'ea6acda8ea328bd7208299411608e423' THEN RAISE EXCEPTION 'SKILL_HANDLER_READBACK_FAILED'; END IF;
END $fn$;
COMMIT;
