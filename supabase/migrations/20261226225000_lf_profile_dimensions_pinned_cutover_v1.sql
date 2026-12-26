-- Reconcile historical source/context pins after the dimensions cutover.
-- No new storage, pin replacement, RAW rewrite, Router change or judge override.
-- Missing/ambiguous timing or pin evidence retains the existing strict check.
BEGIN;
DO $patch$
DECLARE def text; acl aclitem[]; owner_oid oid;
  sig constant regprocedure:='private.lf_profile_dimensions_unanswered_v1(text,jsonb)'::regprocedure;
  old_text constant text:=$old$ WHERE s.execution_id=p_execution_id AND s.step_id='context_admission' AND NOT EXISTS ($old$;
  new_text constant text:=$new$ WHERE s.execution_id=p_execution_id AND s.step_id='context_admission'
 -- A refreshed receipt cannot retroactively alter an already accredited source
 -- and context contract. Only reconcile the proven pre-cutover, no-field case.
 AND NOT EXISTS (
   SELECT FROM public.lf_operation_execution e
   JOIN public.lf_operation_execution_steps pin ON pin.execution_id=e.execution_id
     AND pin.step_id='profile_source_read'
   CROSS JOIN LATERAL (
     SELECT min(c.valid_from) AS enabled_at
     FROM plataforma.config_global c
     WHERE c.scope='NUCLEO' AND c.config_key='ANALYSIS_DIMENSIONS'
       AND c.value_type='JSON' AND c.value_status='REAL' AND c.valid_from<=now()
       AND c.config_value::jsonb->'enabled'='true'::jsonb
   ) cut
   WHERE e.execution_id=s.execution_id AND e.operation_code='EJECUCION_PERFIL_LF'
     AND e.target_type='PERFIL'
     AND jsonb_typeof(p_output)='object' AND NOT (p_output ? 'dimension_answers')
     AND e.created_at<=pin.created_at AND pin.created_at<=s.created_at
     AND pin.created_at<cut.enabled_at AND pin.observed_at<cut.enabled_at
     AND coalesce(pin.updated_at,pin.created_at)<cut.enabled_at
     AND s.created_at<cut.enabled_at AND s.updated_at>=cut.enabled_at
     AND ev.created_at>=cut.enabled_at AND ev.created_at<=s.updated_at
     AND s.status='STEP_PASS_WITH_EVIDENCE' AND pin.status='STEP_PASS_WITH_EVIDENCE'
     AND pin.evidence_payload#>>'{trust_validation,valid}'='true'
     AND pin.evidence_payload->>'source_revision' ~ '^[0-9a-f]{40}$'
     AND position('@'||(pin.evidence_payload->>'source_revision')||'/' in pin.evidence_ref)>0
 )
 AND NOT EXISTS ($new$;
BEGIN
 SELECT pg_get_functiondef(oid),proacl,proowner INTO def,acl,owner_oid FROM pg_proc WHERE oid=sig;
 IF md5(def) IS DISTINCT FROM '020c917753636603adcca31a29f70a62' OR array_length(string_to_array(def,old_text),1)<>2 THEN
  RAISE EXCEPTION 'Reconciliar la función vigente de dimensiones antes de aplicar (%)',md5(def);
 END IF;
 EXECUTE replace(def,old_text,new_text);
 IF EXISTS(SELECT FROM pg_proc WHERE oid=sig AND (proacl IS DISTINCT FROM acl OR proowner IS DISTINCT FROM owner_oid)) THEN
  RAISE EXCEPTION 'No cambiar la autoridad de dimensiones';
 END IF;
END $patch$;
COMMIT;
