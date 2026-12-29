BEGIN;
DO $patch$
DECLARE
  original text;
  anchor constant text := $old$    IF family->>'status'='SCREEN_NOT_RESOLVED' OR family IS NULL THEN$old$;
BEGIN
  SELECT pg_get_functiondef(oid) INTO original FROM pg_proc
   WHERE oid='public.lf_profile_execution_context_admission_v1(text)'::regprocedure
     AND encode(sha256(convert_to(prosrc,'UTF8')),'hex')='332c3c73865be7af3419ce1e1c7fc4077206a1f95f2da80087e83bb381f92b91';
  IF original IS NULL OR strpos(original,anchor)=0 THEN
    RAISE EXCEPTION 'Rebase step 45 on the current context admission function before retrying';
  END IF;
  EXECUTE replace(original,anchor,$new$    IF family->>'status'='SCREEN_NOT_RESOLVED' AND target_kind IN ('PANTALLA','SCREEN')
       AND prior.status=prior_binding.clean_result_value
       AND prior.evidence_payload @> '{"server_validated":true,"resolved_scope":{"resolution_status":"NO_MATCH","resolution_method":"GOVERNED_SEMANTIC_NO_MATCH_FINDING","resolved_screen_code":null}}'::jsonb
       AND prior.evidence_payload->'screen_selection_findings'=jsonb_build_array(jsonb_build_object(
         'code','SCREEN_SEMANTIC_NO_MATCH','evidence',e.manifest->'screen_selection_result',
         'owner_decision_required',false,'production_authorized',false))
       AND prior.evidence_payload#>'{resolved_scope,screen_selection_findings}'=prior.evidence_payload->'screen_selection_findings'
       AND e.manifest#>>'{screen_selection_result,decision}'='NO_MATCH'
       AND e.manifest#>'{screen_selection_result,selected_screen_code}'='null'::jsonb
       AND e.manifest#>'{screen_selection_result,ambiguous_screen_codes}'='[]'::jsonb
       AND e.manifest#>'{screen_selection_result,material_ambiguities}'='[]'::jsonb
    THEN
      family:=jsonb_build_object('schema_version','LF_FAMILY_SOURCE_CATALOG_REFERENCE_V1',
        'status','SKIPPED','reason','GOVERNED_SCREEN_NO_MATCH','target_type',target_kind,
        'execution_id',p_execution_id,'source_count',0,'sources','[]'::jsonb,'family_closure_verified',false);
    ELSIF family->>'status'='SCREEN_NOT_RESOLVED' OR family IS NULL THEN$new$);
END
$patch$;
COMMIT;
