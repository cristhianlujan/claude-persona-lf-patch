-- #6045. Procesos y registro de la carpeta del mapa. Solo lectura, sin efectos de negocio.
-- El Train controla la transacción y el asiento de la migración.
DO $registration$
DECLARE tr text;
BEGIN
 PERFORM set_config('lock_timeout','5s',true);
 SELECT e.execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_process_flow_map_inventory_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.manifest->>'head_sha' ~ '^[0-9a-f]{40}$'
 AND e.manifest->>'pr' ~ '^[0-9]+$' AND e.manifest->>'train_run_id' ~ '^[0-9]+$'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 FOR SHARE;
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'MAP_REGISTRATION_TRAIN_REQUIRED'; END IF;
 LOCK TABLE public.lf_activos,public.lf_skill_selector_policy_v1 IN SHARE ROW EXCLUSIVE MODE;

 -- La suscripción común sigue los canales ya decididos para el perfil.
DECLARE
  prof constant text := 'PERFIL-PROCESS-ARCHITECT-LF';
  expected constant text := 'TARGETED_EVIDENCE_ACQUISITION';
  changed int;
  before0 jsonb;
  after0 jsonb;
  held jsonb;
  authority_ok boolean;
  resolver_ok boolean;
  sources_ok boolean;
  problems text[] := ARRAY[]::text[];
BEGIN
  -- No se bloquea el acceso de lectura. Evita mezclar versiones concurrentes.
  LOCK TABLE public.lf_profile_selector_policy_v1, public.lf_skill_selector_policy_v1,
    public.lf_decisiones_gov, public.lf_profile_selection_registry_v1,
    public.lf_skill_catalog_v1, public.lf_skill_selection_registry_v1,
    public.lf_capability_current, public.lf_capability_version_registry
    IN SHARE MODE;
  SELECT count(*)=1 INTO authority_ok FROM public.lf_decisiones_gov d
   WHERE d.id_decision='DEC-LF-CANALES-PROGRAMACION-20261224'
     AND d.estado_normalizado='VIGENTE'
     AND d.raw_payload#>>'{profile_channels,decision}'='APPROVE'
     AND d.raw_payload#>'{profile_channels,profiles}'->prof='["OPERACIONES","PROGRAMACION"]'::jsonb
     AND d.raw_payload#>'{profile_channels,previous}'->prof='["OPERACIONES"]'::jsonb
     AND d.raw_payload->'effect_authority'='false'::jsonb;
  IF NOT authority_ok THEN problems:=array_append(problems,'CHANNEL_AUTHORITY_DRIFT'); END IF;
  IF NOT EXISTS (
    SELECT FROM public.lf_profile_selection_registry_v1 r
    JOIN public.lf_activos a ON a.codigo_activo=r.profile_code
    WHERE r.profile_code=prof AND r.descriptor_status='CURRENT'
      AND r.source_revision='455ac8f6061013155184b1f06b856265632f08b1'
      AND a.tipo_activo='PERFIL' AND a.archived_at IS NULL
      AND a.estado_documental='VIGENTE' AND a.estado_operativo='READ_ONLY'
      AND a.impacto_automatico='BLOQUEADO' AND a.runtime_estado='NO_HABILITADO'
      AND a.ruta_esperada='profiles/process_architect'
      AND a.metadata#>>'{integral_creation,schema_version}'='LF_PROFILE_FORMALIZATION_RECEIPT_V2'
    FOR SHARE OF a
  ) THEN problems:=array_append(problems,'PROFILE_PREIMAGE_DRIFT'); END IF;

  SELECT bool_and((encode(sha256(convert_to(p.prosrc,'UTF8')),'hex')=s.pin) IS TRUE)
    INTO resolver_ok FROM (VALUES
    ('private.skill_resolve_v1(text,text,jsonb)','48c0a68518605403ad3b04b8e6e6cf3ab4e83474c095428fa689a72663375e3a'),
    ('private.lf_skill_subscription_valid_v1(jsonb)','3217d773a6f6aabd7023bc52d8c58d681881df89529e6616a6a4cb39f8d8cfa3'),
    ('private.lf_r06_bound_subscription_v1(text,text,jsonb)','36ae38052b0ae77dfae9fc4603298615fd2b1eef15007f0387af9df330c8e360'),
    ('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)','9229c71523f8ef48d0a12eb1bcc99e3841124fc11f7d16336837051d9872a30d')
  ) s(signature,pin) LEFT JOIN pg_proc p ON p.oid=to_regprocedure(s.signature);
  IF resolver_ok IS NOT TRUE THEN problems:=array_append(problems,'RESOLVER_DRIFT'); END IF;

  SELECT count(*)=1 INTO sources_ok
  FROM public.lf_skill_catalog_v1 c JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
  JOIN public.lf_capability_current v ON v.capability_code=c.skill_code
  JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256)
  WHERE c.skill_code=expected AND c.status='READY' AND c.effect='READ_ONLY'
    AND c.required_operation='EJECUCION_PERFIL_LF'
    AND c.input_required=ARRAY['execution_id','request'] AND c.handler_fn='lf_skill_h_targeted_evidence_reference_v1'
    AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
    AND d.descriptor_status='CURRENT' AND d.source_revision='sha256:'||v.manifest_sha256
    AND d.descriptor->>'capability_manifest_sha256'=v.manifest_sha256
    AND d.descriptor->>'capability_reference'=expected||'@1'
    AND d.descriptor#>'{native_spec_preparation,generic_auto_invoke}'='false'::jsonb
    AND v.version='1.0.0' AND v.manifest_sha256='8e5167977369010e3baa2a7694c9544c2b9dddffd4ed4e88a43b677e1abb525d';
  IF NOT sources_ok THEN problems:=array_append(problems,'CAPABILITY_DRIFT'); END IF;
  IF cardinality(problems)>0 THEN RAISE EXCEPTION 'COVERAGE_REFUSED %',problems; END IF;

  SELECT private.skill_resolve_v1(prof,'PROGRAMACION','{}'::jsonb) INTO before0;
  IF before0#>>'{validation_report,verdict}' IS DISTINCT FROM 'PASS'
     OR before0->'skills' IS DISTINCT FROM '[]'::jsonb THEN RAISE EXCEPTION 'PRIOR_SCOPE_DRIFT'; END IF;
  SELECT jsonb_agg(to_jsonb(s) ORDER BY s.skill_code) INTO held
  FROM public.lf_skill_selector_policy_v1 s WHERE s.profile_code=prof AND s.skill_code<>'*';
-- Única política que se modifica. Se conserva el ámbito específico del mapa.
UPDATE public.lf_skill_selector_policy_v1 AS s
SET channels = p.channels,
    applicability_contract = jsonb_set(s.applicability_contract,
      '{subscription,channels}', to_jsonb(p.channels), false),
    updated_at = clock_timestamp()
FROM public.lf_profile_selector_policy_v1 AS p
WHERE s.profile_code = 'PERFIL-PROCESS-ARCHITECT-LF'
  AND s.skill_code = '*' AND s.enabled AND NOT s.owner_decision_required
  AND s.required_operation = 'EJECUCION_PERFIL_LF'
  AND s.selection_mode = 'SEMANTIC_OPTIONAL'
  AND s.allowed_effects = ARRAY['READ_ONLY']
  AND s.policy_evidence_ref = 'owner://lf/2026-12-21/0951/distribution'
  AND p.profile_code = s.profile_code AND p.entry_policy = 'DIRECT'
  AND p.channels = ARRAY['OPERACIONES','PROGRAMACION']
  AND s.channels = ARRAY['OPERACIONES']
  AND s.applicability_contract#>'{subscription,channels}' = to_jsonb(s.channels)
  AND encode(sha256(convert_to(s.applicability_contract::text,'UTF8')),'hex')
      = '02294e74fc9755579be47f276bff00b8f68c349b2caa58c186eacfc2cc45ece4';
  GET DIAGNOSTICS changed=ROW_COUNT;
  IF changed<>1 THEN RAISE EXCEPTION 'POLICY_PREIMAGE_DRIFT'; END IF;
  SELECT private.skill_resolve_v1(prof,'PROGRAMACION','{}'::jsonb) INTO after0;
  IF (after0#>>'{validation_report,verdict}'='PASS'
    AND after0->'effect_authority'='false'::jsonb
    AND jsonb_array_length(after0->'skills')=1
    AND after0#>>'{skills,0,skill_code}'=expected
    AND after0#>>'{skills,0,reason}'='SUBSCRIPTION'
    AND after0#>>'{skills,0,policy_skill_code}'='*'
    AND after0#>>'{skills,0,selection_mode}'='SEMANTIC_OPTIONAL'
    AND after0#>>'{skills,0,effect}'='READ_ONLY'
    AND after0#>'{skills,0,applicability_contract,subscription,channels}'='["OPERACIONES","PROGRAMACION"]'::jsonb
    AND held=(SELECT jsonb_agg(to_jsonb(s) ORDER BY s.skill_code)
      FROM public.lf_skill_selector_policy_v1 s WHERE s.profile_code=prof AND s.skill_code<>'*')
   ) IS NOT TRUE THEN RAISE EXCEPTION 'PROGRAMACION_UNEXPECTED_RESULT'; END IF;
END;

 -- Registrar la identidad del mapa sin modificar el recibo de creación.
DECLARE
  code constant text := 'LF_PROCESS_FLOW_MAP';
  root constant text := 'skills/lf_process_flow_map';
  repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  creator constant text := 'EXEC-SKILL-9C74393523F60453';
  doc constant text := '5a7dd4d2bd7b3f52c5a36eb82e530d825e9cd740';
  readme constant text := 'a32e36323be96f4e09dc3cf251bf029f3c8e6010';
  operational_ref constant text := 'supabase://public/lf_activos/LF_PROCESS_FLOW_MAP';
  actor constant text:=tr;
  witness jsonb;
  new_id bigint;
  expected_files constant jsonb:=$files${
  "skills/lf_process_flow_map/README.md": "a32e36323be96f4e09dc3cf251bf029f3c8e6010",
  "skills/lf_process_flow_map/SKILL.md": "5a7dd4d2bd7b3f52c5a36eb82e530d825e9cd740",
  "skills/lf_process_flow_map/adapters/governed_source_resolution.md": "ed90b35f69232515b8f0d25624f65728eeff9db5",
  "skills/lf_process_flow_map/checklists/preflight_checklist.md": "8ebd1c0d4a7b626314ca3b5f8ddba2d86d8c3e9c",
  "skills/lf_process_flow_map/contracts/main_contract.md": "998d73223af1222c7642fa1ca04b7ce57890dcc2",
  "skills/lf_process_flow_map/contracts/source_trace.json": "2f1edb64e3f6e5a59b8f8e1561eddbdc23022426",
  "skills/lf_process_flow_map/evals/eval_matrix.json": "1aaddcda7d3b75f2a165e5727c8a09890a326a58",
  "skills/lf_process_flow_map/evals/run.py": "2bdf18fa40355becf8c54e41feb6d2a266a48876",
  "skills/lf_process_flow_map/examples/bad_output.json": "97329ad36e1d1f2f4dbdfebad2cf27a36c488d81",
  "skills/lf_process_flow_map/examples/good_output.json": "35087453d244b9420a1150d4625ac93d69354336",
  "skills/lf_process_flow_map/fixtures/happy_path/input.json": "8ff9a6f23cf8e8e4e28413e68993dc6a4eff1f63",
  "skills/lf_process_flow_map/handoffs/to_control_gap_analysis.md": "c69387b5e90cafd928b5c6ab2400e13e2095f036",
  "skills/lf_process_flow_map/judges/mini_judge.md": "db59c9b3ca60a66f4fe0451bf0999e11439a32ac",
  "skills/lf_process_flow_map/manifest.json": "7ddce3d9ad9a4bc2d5785f601658da25386ca51d",
  "skills/lf_process_flow_map/runtime/map.py": "b68eb7c4b3822609e0dd171d20d64a61c11cc78c",
  "skills/lf_process_flow_map/schemas/input.schema.json": "c3b6cdaa28a1b04039c0bdca3ac731243b73ea35",
  "skills/lf_process_flow_map/schemas/output.schema.json": "9bb1acf5f3d5881764828eebb6830fe03d866c64",
  "skills/lf_process_flow_map/validators/validate_pack.py": "4950fde240d403f56e4090f6a4566063e8f7eb2f"
}$files$::jsonb;
  actual_files jsonb;
BEGIN
  IF EXISTS (SELECT 1 FROM public.lf_activos a
       WHERE upper(btrim(a.codigo_activo))=code
          OR regexp_replace(lower(btrim(a.nombre_canonico)),'^skill_','')=lower(code)
          OR starts_with(lower(rtrim(btrim(a.ruta_esperada),'/'))||'/',root||'/')
          OR lower(rtrim(a.metadata#>>'{governed_skill_owner_v1,root_path}','/'))=root
          OR upper(a.metadata#>>'{governed_skill_owner_v1,asset_code}')=code)
     OR EXISTS (SELECT 1 FROM public.lf_operation_execution
       WHERE operation_code='ACTUALIZACION_SKILL_LF' AND target_code=code AND status IN ('IN_PROGRESS','COMPLETED'))
  THEN RAISE EXCEPTION 'MAP_UNREGISTERED_IDENTITY_REQUIRED'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=creator
     AND e.operation_code='CREACION_SKILL_LF' AND e.target_type='SKILL' AND e.target_code=code
     AND e.target_repo=repo AND e.target_path=root AND e.status='CONTROLLED_READ_ONLY_PASS'
     AND e.manifest->>'operation_closed'='true')
     OR (SELECT count(*)=39 AND bool_and(status='STEP_CLEAN_PASS')
         FROM public.lf_operation_execution_steps WHERE execution_id=creator) IS NOT TRUE
     OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=creator
         AND step_id='close' AND evidence_payload->'server_positive_acceptance' @>
         '{"valid":true,"A05":"PASS","A08":"PASS","A10":"PASS","scope":"THREE_POSITIVE_ACCEPTANCE_CRITERIA_ONLY"}'::jsonb
         AND evidence_payload#>>'{server_positive_acceptance,source_revision}'='gitblob:'||doc)
     OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=creator
         AND step_id='report_output' AND evidence_payload#>>'{report_generated,execution_id}'=creator
         AND evidence_payload#>>'{report_generated,skill_code}'=code
         AND evidence_payload#>>'{report_generated,source_revision}'='gitblob:'||doc)
  THEN RAISE EXCEPTION 'MAP_CREATION_PROOF_DRIFT'; END IF;
  SELECT jsonb_object_agg(f->>'path',f->>'file_sha') INTO actual_files
  FROM public.lf_operation_execution_steps s
  CROSS JOIN LATERAL jsonb_array_elements(s.evidence_payload->'readback_files') f
  WHERE s.execution_id=creator AND s.step_id='github_readback' AND s.evidence_payload->>'sha_match_status'='PASS'
  HAVING count(*)=18;
  IF actual_files IS DISTINCT FROM expected_files THEN RAISE EXCEPTION 'MAP_READBACK_DRIFT'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.lf_skill_catalog_v1 c JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
     JOIN public.lf_skill_selector_policy_v1 p USING(skill_code)
     WHERE c.skill_code=code AND c.status='READY' AND c.effect='READ_ONLY'
     AND c.input_required=ARRAY['execution_id'] AND c.handler_fn='lf_skill_h_lf_process_flow_map_v1'
     AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
     AND c.required_operation='EJECUCION_PERFIL_LF' AND d.descriptor_status='CURRENT' AND d.source_kind='GITHUB_SKILL'
     AND d.source_ref='github://'||repo||'/'||root||'/SKILL.md' AND d.source_revision='gitblob:'||doc
     AND p.enabled AND NOT p.owner_decision_required AND p.selection_mode='SEMANTIC_OPTIONAL'
     AND p.profile_code='PERFIL-PROCESS-ARCHITECT-LF' AND p.channels=ARRAY['OPERACIONES']
     AND p.allowed_effects=ARRAY['READ_ONLY'] AND p.required_operation=c.required_operation
     AND p.applicability_contract=$policy${"map_scope":{"entity_type":"UPLOAD_BATCH","module_code":"B2B_CARGAS","maximum_rows_per_source":1000},"evaluation":"PARENT_RUN_BUSINESS_EXACT","effect_authority":false,"only_if_applicable":false,"selection_business":"LF"}$policy$::jsonb)
     OR (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
         WHERE oid=to_regprocedure('public.lf_skill_h_lf_process_flow_map_v1(jsonb)'))
          IS DISTINCT FROM '0a8d420d629c90b360dd68dded0ad9ef4bacaf8d7de02a87eeb37a5bb6be1334'
  THEN RAISE EXCEPTION 'MAP_REGISTERED_SOURCE_DRIFT'; END IF;
  witness:=jsonb_build_object('schema_version','LF_GOVERNED_SKILL_OWNER_V1','asset_code',code,
    'root_path',root,'skill_blob_sha',doc,'readme_blob_sha',readme,
    'source_kind','INTEGRAL_CREATION_READBACK','creation_execution_id',creator,
    'owner_execution_id',creator,'registration_execution_id',actor);
  INSERT INTO public.lf_activos(codigo_activo,nombre_canonico,tipo_activo,
    estado_documental,estado_operativo,nivel_control,runtime_estado,impacto_automatico,
    accion_migracion,version,ruta_esperada,url,rol_arquitectura,
    source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,source_row_number,
    migration_batch_id,raw_payload,metadata,created_by_execution_id,updated_by_execution_id)
  VALUES(code,lower(code),'SKILL','CANDIDATO','READ_ONLY','CONTROLADO','CANDIDATE_READ_ONLY',
    'BLOQUEADO','REGISTER_SKILL_CANDIDATE','v0.1',root||'/SKILL.md',operational_ref,
    'Registro del mapa LF de solo lectura. Sin cambios de disponibilidad ni efectos.',
    'GITHUB_MAIN_CONTROLLED_ENTRY','LF_OPERATION_CONTROLLED_CANDIDATES',
    'LF_PROCESS_FLOW_MAP_INTEGRAL_CREATION',1,pg_catalog.gen_random_uuid(),
    jsonb_build_object('repository',repo,'creation_execution_id',creator,'source_blob_sha1',doc,
      'source_kind','GITHUB_MAIN','asset_registration_only',true,'source_main_sha','96d6174b07929b04fde2c61a6406cf092932d172'),
    jsonb_build_object('governed_skill_owner_v1',witness,'production_authorized',false,
      'automatic_promotion',false,'source_governance',jsonb_build_object(
        'operational_authority','SUPABASE','operational_source_ref',operational_ref)), actor,actor)
    RETURNING id INTO new_id;
  IF (SELECT count(*) FROM public.lf_activos a WHERE a.codigo_activo=code)<>1
     OR NOT EXISTS (SELECT 1 FROM public.lf_activos a WHERE a.id=new_id
       AND a.tipo_activo='SKILL' AND a.codigo_activo=code AND a.archived_at IS NULL
       AND a.ruta_esperada=root||'/SKILL.md' AND a.estado_operativo='READ_ONLY'
       AND a.estado_documental='CANDIDATO' AND a.runtime_estado='CANDIDATE_READ_ONLY'
       AND a.owner_name='LF_GOVERNANCE' AND a.metadata->'governed_skill_owner_v1'=witness
       AND a.metadata->'production_authorized'='false'::jsonb
       AND a.metadata->'automatic_promotion'='false'::jsonb AND a.created_by_execution_id=actor)
  THEN RAISE EXCEPTION 'MAP_INSERT_READBACK_MISMATCH'; END IF;
END;
END $registration$;
