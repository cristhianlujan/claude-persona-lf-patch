-- Technical data-only source registration; reuse existing #6969/#6996 binding.
-- Source is prior candidate evidence, not an approved product or screen. No CURRENT promotion.
BEGIN;
DO $register_context_source$
DECLARE
  train text; n integer; manifest_data jsonb; revision text;
  code constant text:='PROFILE_CONTEXT_SOURCE_LF_HOME_DOCUMENT';
  source_ref constant text:='github://cristhianlujan/claude-persona-lf-patch@ad2cef36d4012ebfebf8c9e7b307325428bdd4c9/supabase/migrations/20261222153600_lf_product_document_context_v1.sql';
  signature constant text:='f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940';
  payload constant jsonb:=$payload${"schema_version":"LF_PROFILE_CONTEXT_SOURCE_V1","entries":[{"business":"LF","target_type":"DOCUMENT","target_hint":"LF H-021 REQ_HOME_01 y REQ_HOME_02, documentos candidatos V2 de mayo de 2026","subject_ref":"H-021","scope_mode":"OBJECT","context":{"title":"Home 2 / H-021 Home / Landing","source_status":"CANDIDATO V2 · mayo 2026 · pendiente legal","source_refs":[{"ref":"https://docs.google.com/document/d/1t9fVjNq_856OvE7nFUud_-E5Z-gT9nnBouhTa4RjJyc/edit","title":"REQ_HOME_01_UX_UI_GOLDEN_SCREEN_COMPLETO","text_sha256":"507736ab6b3dee4ee0a9ef6572ca3e33a58fe5ab8ea566d9cec56786d2a00c06"},{"ref":"https://docs.google.com/document/d/1wG_In_jwWIb11wv4-aa1-BxoRXU3SNZuYeM8rpvMqhE/edit","title":"REQ_HOME_02_BLOQUES_UX_UI","text_sha256":"fa373b9b1c597b7c6737152bc665e53fd32ddf4a51e58a6758f7b6cbeb48da33"}],"cta":"Ver si tengo una oferta","destination":"/simulador","boundaries":["Alternativa referencial sin promesas ni presión.","Sin captura sensible en Home. Consentimiento explícito y tratamiento visible en el simulador. Sin PII en analítica."],"authority":"DOCUMENTARY_PROPOSAL_ONLY","effect_authority":false,"request_sha256":"492d5627b76a0662f6785b1f245cc49bdab38cb75482538e72a12217c99c1343","profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531"}}]}$payload$::jsonb;
BEGIN
  SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
    AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
    AND e.target_code ~ '^[0-9]{14}_lf_profile_context_lf_home_document_source_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
  IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_INSTALL_TRAIN_REQUIRED'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(code,0));
  IF EXISTS(SELECT FROM public.lf_capability_registry WHERE capability_code=code)
     OR EXISTS(SELECT FROM public.lf_capability_current WHERE capability_code=code)
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_ALREADY_REGISTERED' USING HINT='Resolve the exact source revision and qualification; do not overwrite it.'; END IF;
  manifest_data:=jsonb_build_object(
    'schema_version','LF_CAPABILITY_MANIFEST_V1','capability_code',code,'version','1.0.0',
    'contract',jsonb_build_object('authority','READ_ONLY_DOCUMENTARY_PROPOSAL_NO_EFFECT','context_material',jsonb_build_object(
      'schema_version','LF_CAPABILITY_INTERFACE_MATERIAL_V1','payload_member','payload',
      'interface_code','LF_PROFILE_CONTEXT_SOURCE_V1','contract_sha256',signature,
      'material_digest_basis','SORTED_COMPACT_UTF8_JSON_V1','material_sha256','eff972d4338788870487bde230a5c3268a6b525fb6ee4979676fb1982130695b',
      'material_jsonb_sha256',private.lf_component_digest_v1(payload),
      'source',jsonb_build_object('ref',source_ref,'git_blob_sha','9d0464b3a2f09ad7d07eaf7393b0ba0b153b7f78',
        'source_sha256','fe2ab440de8aa27ce14af6461cc2166a16757776a6942178d9634c7495c271f8'),'payload',payload)),
    'delivery',jsonb_build_object('mode','IMMUTABLE_DATA_ONLY','source_ref',source_ref,'effect_authority',false),
    'installation',jsonb_build_object('state','INSTALLATION_HOLD','qualification_required',true),
    'dependencies',jsonb_build_object('capabilities','[]'::jsonb,'governance','[]'::jsonb),
    'compatibility',jsonb_build_object('provided_interfaces',jsonb_build_array(jsonb_build_object(
      'interface_code','LF_PROFILE_CONTEXT_SOURCE_V1','contract_sha256',signature,
      'consumer_scopes',jsonb_build_array('OPERATION/EJECUCION_PERFIL_LF'))),
      'interface_discovery',jsonb_build_array(jsonb_build_object('interface_code','LF_PROFILE_CONTEXT_SOURCE_V1',
      'contract_sha256',signature,'material_key','context_material','material_type','CONTEXT_SOURCE',
      'purpose_codes',jsonb_build_array('HYDRATE_PROFILE_CONTEXT'),'compatibility',jsonb_build_object(
        'schema_code','LF_PROFILE_CONTEXT_SOURCE_V1','schema_sha256',signature,'payload_member','payload')))),
    'migration',jsonb_build_object('mode','ADDITIVE_NO_EXISTING_BINDING_CHANGE'),
    'rollback',jsonb_build_object('rule','DO_NOT_ACTIVATE_UNQUALIFIED; RETAIN_IMMUTABLE_REVISION_AND_EXISTING_PINS'),
    'usage',jsonb_build_object('source_ref',source_ref,'consumer','QUALIFIED_CONTEXT_SOURCE_INTERFACE'),
    'currentness',jsonb_build_object('mode','EXACT_MANIFEST_QUALIFICATION_AND_PINNED_READBACK'));
  revision:=private.lf_component_digest_v1(manifest_data);
  INSERT INTO public.lf_capability_registry(capability_code,capability_name,capability_kind,owner_scope,status,description,
    created_by_execution_id,updated_by_execution_id,entry_guard_required)
  VALUES(code,'LF Home documentary proposal context','TRANSVERSAL','LF_GOVERNANCE','ACTIVE',
    'Immutable read-only documentary proposal; not a production screen, rule, or effect authority.',train,train,false);
  INSERT INTO public.lf_capability_version_registry(capability_code,version,version_major,version_minor,version_patch,release_state,
    manifest,manifest_sha256,source_ref,docs_ref,validator_ref,created_by_execution_id)
  VALUES(code,'1.0.0',1,0,0,'RELEASED',manifest_data,revision,source_ref,source_ref,
    'sandbox/lf_contract_gate_test/nucleo_ci/profile_typed_context_pg17.sql',train);
  IF NOT EXISTS(SELECT FROM public.lf_capability_version_registry v
      WHERE v.capability_code=code AND v.version='1.0.0' AND v.manifest_sha256=revision AND v.manifest=manifest_data)
     OR EXISTS(SELECT FROM public.lf_capability_current WHERE capability_code=code)
  THEN RAISE EXCEPTION 'PROFILE_CONTEXT_SOURCE_INSTALL_READBACK_INVALID'; END IF;
  RAISE NOTICE 'PROFILE_CONTEXT_REAL_SOURCE_REGISTERED_HOLD % %',code,revision;
END $register_context_source$;
COMMIT;
