-- Vincula las seis pruebas de la rúbrica vigente a los dos perfiles con fuente verificada.
-- Reutiliza la vinculación de 20261219071300. Sin validador nuevo ni efecto.
DO $suite$
DECLARE tr text; c text; r jsonb;
BEGIN
 SELECT e.execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_seguridad_datos_suite_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'QUALIFICATION');
 FOREACH c IN ARRAY ARRAY['EXEC-SKILL-5653EAE877B6097D','EXEC-SKILL-69F92AFE2043AB45'] LOOP
  r:=private.lf_profile_native_suite_bind_v1(c,139,tr);
  IF r->>'status' IS DISTINCT FROM 'PROFILE_SUITE_BOUND' THEN RAISE EXCEPTION 'PROFILE_SUITE_BIND_READBACK:%',r; END IF;
 END LOOP;
END $suite$;
