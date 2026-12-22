-- El requisito de ELECCIÓN de las dos skills es la ejecución activa. El pedido, el resultado y el
-- programa los prepara el perfil después de elegirlas y los exige el handler al invocarlas.
-- Mismo ajuste que 20261207040500 aplicó a LF_JUDGE_UPDATER.
BEGIN;
DO $fix$
DECLARE n integer;
BEGIN
 UPDATE public.lf_skill_catalog_v1 c SET input_required=ARRAY['execution_id']
 WHERE c.skill_code IN ('SECURITY_ACCESS_REVIEW','DATA_IMPACT_REVIEW') AND c.status='READY' AND c.effect='READ_ONLY'
  AND c.input_required=ARRAY['execution_id','request','result','runtime'];
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>2 THEN RAISE EXCEPTION 'SKILL_SELECTION_BOUNDARY_UNEXPECTED_STATE:%',n; END IF;
 -- Lo que se exige al invocar sigue declarado en la política y comprobado por el handler.
 IF (SELECT count(*) FROM public.lf_skill_selector_policy_v1 p WHERE p.skill_code IN ('SECURITY_ACCESS_REVIEW','DATA_IMPACT_REVIEW')
   AND p.applicability_contract#>'{native_spec_preparation,required_input}'='["execution_id","request","result","runtime"]'::jsonb)<>2
 OR public.lf_skill_h_security_access_review_v1('{"execution_id":"NO-EXISTE"}')->>'status' IS DISTINCT FROM 'BLOCKED'
 OR public.lf_skill_h_data_impact_review_v1('{"execution_id":"NO-EXISTE"}')->>'status' IS DISTINCT FROM 'BLOCKED'
 THEN RAISE EXCEPTION 'SKILL_INVOCATION_CONTRACT_NOT_PRESERVED'; END IF;
END $fix$;
COMMIT;
