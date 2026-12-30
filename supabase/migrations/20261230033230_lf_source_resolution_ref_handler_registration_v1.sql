-- SOURCE_RESOLUTION_REF 0.3.0; creation EXEC-SKILL-47E64405BE83E30F. Registration only, selector disabled.
-- Owner mandate 2026-12-29 20:19 Lima; pack supplement 20:41. No usage, grants, producer changes or activation.
BEGIN;
-- Candidate source only; installed by PG17 in savepoint. No grants or runtime activation.
CREATE FUNCTION public.lf_skill_h_source_resolution_ref_v1(p_input jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO pg_catalog,public,extensions,saly AS $f$
DECLARE p text; source_binding jsonb; x jsonb; b jsonb; e public.lf_operation_execution%ROWTYPE; business text; rows jsonb; ids jsonb; scope jsonb; denied text;
BEGIN
 x:=p_input->'request';
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_input->>'execution_id' AND status='IN_PROGRESS';
 IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','IDENTITY_CONTEXT_OR_PIN_MISMATCH'); END IF;
 business:=CASE WHEN e.operation_code='EJECUCION_PERFIL_LF' THEN e.manifest#>>'{router_profile_handoff,business}' ELSE e.manifest->>'business' END;
 b:=e.manifest->'source_resolution_context';
 SELECT cur.manifest_sha256,r.manifest->'source_contracts'->business INTO p,source_binding FROM public.lf_capability_current cur
 JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256)
 JOIN public.lf_skill_selection_registry_v1 d ON d.skill_code=cur.capability_code
 JOIN public.lf_capability_current src ON src.capability_code=r.manifest->'source_contracts'->business->'source_policy'->>'capability_code'
 JOIN public.lf_capability_version_registry sr ON sr.capability_code=src.capability_code AND sr.version=src.version AND sr.manifest_sha256=src.manifest_sha256
 WHERE src.version=r.manifest->'source_contracts'->business->'source_policy'->>'version' AND src.manifest_sha256=r.manifest->'source_contracts'->business->'source_policy'->>'manifest_sha256'
 AND sr.manifest->'contract'->>'policy_sha256'=r.manifest->'source_contracts'->business->'source_policy'->>'policy_sha256'
 AND cur.capability_code='SOURCE_RESOLUTION_REF' AND d.descriptor_status='CURRENT' AND d.descriptor->>'capability_manifest_sha256'=cur.manifest_sha256;
 IF p IS NULL OR source_binding IS NULL OR jsonb_typeof(b) IS DISTINCT FROM 'object' OR x IS NULL OR x IS DISTINCT FROM b->'request' OR b->'source_contract' IS DISTINCT FROM source_binding
 OR x->>'source_ref' IS DISTINCT FROM source_binding->>'source_ref' OR x->>'business' IS DISTINCT FROM business OR x->>'business' IS DISTINCT FROM source_binding->>'business'
 OR x->>'project' IS DISTINCT FROM source_binding->>'project' OR x->>'operation_code' IS DISTINCT FROM e.operation_code OR x->>'target' IS DISTINCT FROM e.target_code THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','IDENTITY_CONTEXT_OR_PIN_MISMATCH'); END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(r)||jsonb_build_object('version_number',iv.version_number,'metadata',jsonb_strip_nulls(jsonb_build_object('applies_to',iv.metadata->'applies_to','applies_to_proposed',iv.metadata->'applies_to_proposed','effective_use_state',iv.metadata->'effective_use_state','retired_from_selection',iv.metadata->'retired_from_selection','replaced_by_code',iv.metadata->'replaced_by_code','usage_rule',iv.metadata->'usage_rule','token_role',iv.metadata->'token_role','kind',iv.metadata->'kind','alias_target_code',iv.metadata->'alias_target_code','duplicate_of_code',iv.metadata->'duplicate_of_code'))) ORDER BY r.element_code),'[]'::jsonb),
        coalesce(jsonb_agg(r.version_id ORDER BY r.element_code),'[]'::jsonb)
 INTO rows,ids FROM saly.resolve_identity(x->>'project',x->>'channel',x->>'audience',(x->>'as_of')::timestamptz) r
 JOIN saly.identity_versions iv ON iv.id=r.version_id;
 IF ids IS DISTINCT FROM b->'version_ids' THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','IDENTITY_VERSION_SET_DRIFT'); END IF;
 IF business='LF' THEN
  -- LF has no medium-use classification authority; expose only read evidence.
  SELECT jsonb_build_object('selected_count',0,'omitted_count',jsonb_array_length(rows),'omitted',coalesce(jsonb_agg(jsonb_build_object('element_code',r->>'element_code','reason','SIN_CLASIFICAR')),'[]'::jsonb)) INTO scope FROM jsonb_array_elements(rows) r;
 ELSE
 BEGIN
  scope:=saly.creative_item_context_medium_v3((b->>'item_id')::bigint,x->>'medium');
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'SALY_MEDIUM_UNKNOWN' THEN RAISE; END IF;
  denied:=SQLERRM;
 END;
 END IF;
 -- Completion is a read receipt, not permission to produce.
 RETURN jsonb_build_object('status','COMPLETED','resolved',rows,'medium_selection',scope,
   'medium_error',denied,'manifest_sha256',p,'source_contract',source_binding,'effect_authority',false,'generation_authorized',false);
END $f$;
REVOKE ALL ON FUNCTION public.lf_skill_h_source_resolution_ref_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;

DO $registration$
DECLARE
 v_manifest constant jsonb := '{"schema_version":"LF_CAPABILITY_MANIFEST_V1","capability_code":"SOURCE_RESOLUTION_REF","version":"0.3.0","contract":{"authority":"READ_ONLY","input_required":["execution_id","request"],"output":"COMPLETED read or BLOCKED exact binding/pin or version drift","effect_authority":false,"generation_authorized":false},"delivery":{"mode":"SUPABASE_NATIVE_READ_ONLY_HANDLER","function":"public.lf_skill_h_source_resolution_ref_v1"},"installation":{"required":true,"reinstall_required":false,"package_update_mode":"GOVERNED_MIGRATION"},"dependencies":{"SOURCE_RESOLUTION_POLICY":{"version":"1.4.0","manifest_sha256":"499cb12d3380bd7428efc18503179feaca4cd0a7d4da793757aa6e52eaa92566"}},"compatibility":{"source_authority_preserved":true,"domain_agnostic":false,"production_activation":false,"selector_enabled":false},"migration":{"mode":"GOVERNED_REGISTRATION_DISABLED","creation_execution_id":"EXEC-SKILL-47E64405BE83E30F"},"rollback":{"supported":true,"rule":"Governed compensating migration; disable selector and preserve historical versions and receipts before retiring new registration."},"usage":{"docs":"docs/harness/consumo/source_resolution_ref.md","entrypoint":"Existing R06/R09 only when authorized; not connected or enabled"},"currentness":{"dependency_binding":"EXACT_VERSION_AND_MANIFEST_SHA256","entry_guard_required":true},"source_contracts":{"SALY":{"source_ref":"supabase://saly.resolve_identity","business":"SALY","project":"SALY-001","provider":"saly.resolve_identity","source_policy":{"capability_code":"SOURCE_RESOLUTION_POLICY","version":"1.4.0","manifest_sha256":"499cb12d3380bd7428efc18503179feaca4cd0a7d4da793757aa6e52eaa92566","policy_sha256":"5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46","authority":"SUPABASE_POLICY_AUTHORITY"}},"LF":{"source_ref":"supabase://saly.resolve_identity","business":"LF","project":"LF","provider":"saly.resolve_identity","source_policy":{"capability_code":"SOURCE_RESOLUTION_POLICY","version":"1.4.0","manifest_sha256":"499cb12d3380bd7428efc18503179feaca4cd0a7d4da793757aa6e52eaa92566","policy_sha256":"5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46","authority":"SUPABASE_POLICY_AUTHORITY"}}},"consumer_operations":["EJECUCION_P5_SALY","EJECUCION_PERFIL_LF"]}'::jsonb;
 v_pin text := encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex');
 v_desc jsonb := '{"schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","domain":"CAPABILITY","tags":["UNIVERSAL"],"description":"Resolve declared official source at bound context before consumption; no use or generation authority","selection_evidence":[{"kind":"PURPOSE","value":"Resolve declared official source at bound context before consumption","source_section":"contract"},{"kind":"ACTIVATION","value":"Select for admitted read-only source contracts with exact execution, source and context binding","source_section":"contract"},{"kind":"BOUNDARY","value":"Reject undeclared sources, foreign business and version drift; no acquisition, approval or generation authority","source_section":"contract"}],"capability_reference":"SOURCE_RESOLUTION_REF@0","native_spec_preparation":{"next_action":"PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT","request_schema":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1","required_input":["execution_id","request"],"preparation_owner":"SELECTED_NATIVE_PROFILE","generic_auto_invoke":false}}'::jsonb || jsonb_build_object('capability_manifest_sha256',v_pin);
 v_execution constant text := 'EXEC-SKILL-47E64405BE83E30F';
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.lf_capability_current c JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256) WHERE c.capability_code='SOURCE_RESOLUTION_POLICY' AND c.version='1.4.0' AND c.manifest_sha256='499cb12d3380bd7428efc18503179feaca4cd0a7d4da793757aa6e52eaa92566' AND r.manifest#>>'{contract,policy_sha256}'='5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46' AND r.manifest#>>'{contract,authority}'='SUPABASE_POLICY_AUTHORITY') THEN RAISE EXCEPTION 'SOURCE_RESOLUTION_POLICY_PIN_DRIFT'; END IF;
 INSERT INTO public.lf_capability_registry(capability_code,capability_name,capability_kind,owner_scope,status,description,created_by_execution_id) VALUES('SOURCE_RESOLUTION_REF','Source Resolution Ref','TRANSVERSAL','SUPER_ADMIN','ACTIVE','Exact context-bound official source reference; read only',v_execution);
 INSERT INTO public.lf_capability_version_registry(capability_code,version,version_major,version_minor,version_patch,release_state,manifest,manifest_sha256,source_ref,docs_ref,validator_ref,created_by_execution_id) VALUES('SOURCE_RESOLUTION_REF','0.3.0',0,3,0,'RELEASED',v_manifest,v_pin,'supabase://public/lf_skill_h_source_resolution_ref_v1','github://cristhianlujan/claude-persona-lf-patch/skills/source_resolution_ref/SKILL.md','github://cristhianlujan/claude-persona-lf-patch/skills/source_resolution_ref/tests/lf_scope.mjs',v_execution);
 INSERT INTO public.lf_capability_current(capability_code,version,manifest_sha256,promoted_by_execution_id,promotion_reason) VALUES('SOURCE_RESOLUTION_REF','0.3.0',v_pin,v_execution,'Owner-authorized registration only; selector disabled');
 INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status) VALUES('SOURCE_RESOLUTION_REF',v_desc->>'description','EJECUCION_PERFIL_LF','lf_skill_h_source_resolution_ref_v1','READ_ONLY',ARRAY['execution_id','request'],'READY');
 INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status) VALUES('SOURCE_RESOLUTION_REF',v_desc,'CAPABILITY_REFERENCE','supabase://public/lf_skill_h_source_resolution_ref_v1','sha256:'||v_pin,'CURRENT');
 INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required) VALUES('PERFIL-UI-ARCHITECT','SOURCE_RESOLUTION_REF',ARRAY['PRODUCTO'],'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',false,'{"evaluation":"PARENT_RUN_BUSINESS_EXACT","scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false,"selection_businesses":["LF","SALY"],"only_if_applicable":false}'::jsonb,'supabase://public/lf_operation_execution/EXEC-SKILL-47E64405BE83E30F',true);
 INSERT INTO public.lf_activos(codigo_activo,nombre_canonico,tipo_activo,estado_documental,estado_operativo,nivel_control,runtime_estado,impacto_automatico,accion_migracion,version,ruta_esperada,url,rol_arquitectura,source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,source_row_number,migration_batch_id,raw_payload,metadata,created_by_execution_id) VALUES('SOURCE_RESOLUTION_REF','source_resolution_ref','SKILL','CANDIDATO','READ_ONLY','CONTROLADO','CANDIDATE_READ_ONLY','BLOQUEADO','REGISTER_SKILL_CANDIDATE','0.3.0','skills/source_resolution_ref/SKILL.md','supabase://public/lf_activos/SOURCE_RESOLUTION_REF','Official reference resolution only; no activation','GITHUB_MAIN_CONTROLLED_ENTRY','LF_OPERATION_CONTROLLED_CANDIDATES','SOURCE_RESOLUTION_REF_CREATION',1,pg_catalog.gen_random_uuid(),jsonb_build_object('repository','cristhianlujan/claude-persona-lf-patch','creation_execution_id',v_execution,'asset_registration_only',true),jsonb_build_object('manifest_sha256',v_pin,'creation_execution_id',v_execution,'production_authorized',false,'automatic_promotion',false,'selector_enabled',false,'source_governance',jsonb_build_object('operational_authority','SUPABASE','operational_source_ref','supabase://public/lf_activos/SOURCE_RESOLUTION_REF')),v_execution);
END $registration$;
COMMIT;
