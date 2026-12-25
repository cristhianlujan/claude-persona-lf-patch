-- UI Architect no podía elegir VISUAL_DIRECTION: el catálogo pedía request, result y runtime antes de elegirla,
-- y esos datos solo existen después de usarla. Queda execution_id, como SECURITY_ACCESS_REVIEW y DATA_IMPACT_REVIEW.
-- Lo que la entrega debe traer sigue en native_spec_preparation.required_input y lo comprueba el manejador.
-- También apunta la ficha de búsqueda a la versión v0.2 de SKILL.md (PR 7664). Sus textos no cambiaron.
-- Vuelta atrás: ARRAY['execution_id','request','result','runtime'] y gitblob:a8ad9e725f577ddaaa3b8252a8e44e44e9d1d03d.
BEGIN;
DO $fix$
DECLARE n integer;
BEGIN
  UPDATE public.lf_skill_catalog_v1 SET input_required=ARRAY['execution_id']
   WHERE skill_code='VISUAL_DIRECTION' AND input_required=ARRAY['execution_id','request','result','runtime'];
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'VISUAL_DIRECTION_INPUT_PRESTATE_DRIFT:%', n; END IF;
  UPDATE public.lf_skill_selection_registry_v1 SET source_revision='gitblob:92e91ee28c0474111db91ab48de295453ad59a42'
   WHERE skill_code='VISUAL_DIRECTION' AND source_revision='gitblob:a8ad9e725f577ddaaa3b8252a8e44e44e9d1d03d';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'VISUAL_DIRECTION_REVISION_PRESTATE_DRIFT:%', n; END IF;
  IF (SELECT applicability_contract#>'{native_spec_preparation,required_input}' FROM public.lf_skill_selector_policy_v1
       WHERE profile_code='PERFIL-UI-ARCHITECT' AND skill_code='VISUAL_DIRECTION' AND enabled)
     IS DISTINCT FROM '["execution_id","request","result","runtime"]'::jsonb
  THEN RAISE EXCEPTION 'VISUAL_DIRECTION_INPUT_READBACK_FAILED'; END IF;
END
$fix$;
COMMIT;
