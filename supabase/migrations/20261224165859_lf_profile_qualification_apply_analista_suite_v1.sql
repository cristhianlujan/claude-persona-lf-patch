-- Formalización del Analista de Programación (lf_profile_qualification_apply_analista_suite_v1). Mismo recorrido que Seguridad y Datos del 22/12/2026.
-- Revisión del mismo contexto, no independiente. Sin tablas ni validadores nuevos.
DO $suite$
DECLARE tr text; c text; r jsonb;
BEGIN
 SELECT e.execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_analista_suite_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'QUALIFICATION');
 FOREACH c IN ARRAY ARRAY['EXEC-SKILL-959F4DDDBC79A8AC'] LOOP
  r:=private.lf_profile_native_suite_bind_v1(c,139,tr);
  IF r->>'status' IS DISTINCT FROM 'PROFILE_SUITE_BOUND' THEN RAISE EXCEPTION 'PROFILE_SUITE_BIND_READBACK:%',r; END IF;
 END LOOP;
END $suite$;
