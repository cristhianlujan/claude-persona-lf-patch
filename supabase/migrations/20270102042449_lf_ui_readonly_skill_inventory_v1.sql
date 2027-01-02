-- #6045. Dar de alta las dos fichas de UI y alinear la descripción de lectura de Factory.
-- La transacción y el asiento pertenecen al Train. No cambia roles ni autoriza negocio.
DO $registration$
DECLARE
 tr text;
 files_main_sha constant text := 'd3f2097da83cd73f3d8bd3a932deb2ef6c79e8b9';
BEGIN
 PERFORM set_config('lock_timeout','5s',true);
 SELECT e.execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_ui_readonly_skill_inventory_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.manifest->>'head_sha' ~ '^[0-9a-f]{40}$'
 AND e.manifest->>'pr' ~ '^[0-9]+$' AND e.manifest->>'train_run_id' ~ '^[0-9]+$'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 FOR SHARE;
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'UI_REGISTRATION_TRAIN_REQUIRED'; END IF;

 LOCK TABLE public.lf_activos, public.lf_skill_selection_registry_v1 IN SHARE ROW EXCLUSIVE MODE;
 LOCK TABLE public.lf_skill_catalog_v1, public.lf_skill_selector_policy_v1,
            public.lf_operation_step_contracts IN SHARE MODE;

DECLARE
  factory_code constant text := 'SALY_CREATIVE_FACTORY';
  factory_root constant text := 'skills/creative_factory';
  factory_repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  factory_doc constant text := '4d3b837cfd99e70ad969eadebe8cb661907829c6';
  factory_readme constant text := '5d8b8b6a9ceb8cd9748c89f7c2d40b9a6191bebc';
  factory_ref constant text := 'github://'||factory_repo||'/'||factory_root||'/SKILL.md';
  factory_url constant text := 'supabase://public/lf_activos/'||factory_code;
  factory_sha constant text := '3c12eda4e6e750e03292e5c26a381863eff1b95c68256b3dd8139d3b48162828';
  factory_descriptor constant jsonb := $factory_desc${
  "schema_version": "LF_SKILL_SELECTION_DESCRIPTOR_V1",
  "description": "Consulta la autorización de un pedido gráfico de SALY y el último render disponible para el perfil de UI. Solo lectura.",
  "selection_evidence": [
    {
      "kind": "PURPOSE",
      "value": "Identificar el pedido gráfico a partir de la solicitud vinculada al perfil.",
      "source_section": "Entrada"
    },
    {
      "kind": "ACTIVATION",
      "value": "Usar en PRODUCTO con PERFIL-UI-ARCHITECT cuando la revisión requiere comprobar un pedido autorizado de SALY.",
      "source_section": "Pasos (en orden, sin saltar)"
    },
    {
      "kind": "BOUNDARY",
      "value": "La consulta no genera ni publica imágenes. Un render posterior no acredita el consumo de la salida.",
      "source_section": "Prohibido"
    }
  ]
}$factory_desc$::jsonb;
  factory_raw jsonb;
  factory_meta jsonb;
  factory_changed integer;
  factory_id bigint;
  factory_sync timestamptz;
BEGIN
  -- El bloque exterior valida el Train de esta migración y toma los bloqueos comunes.
  -- El SHA de archivos debe corresponder a la lectura de main posterior al alta del README.
  IF files_main_sha IS NULL OR files_main_sha !~ '^[0-9a-f]{40}$'
     OR files_main_sha IN ('c731df5abd042892bc1f4ae7ba8307523449c64f',factory_doc,factory_readme,repeat('0',40))
     OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e
       WHERE e.execution_id=tr AND e.operation_code='ACTUALIZACION_DB_LF'
       AND e.target_type='MIGRATION' AND e.target_repo=factory_repo
       AND e.status='IN_PROGRESS' AND e.manifest->>'producer'='lf-migration-merge-train')
  THEN RAISE EXCEPTION 'FACTORY_FILES_OR_TRAIN_REQUIRED'; END IF;

  IF EXISTS (SELECT 1 FROM public.lf_activos a
       WHERE upper(btrim(a.codigo_activo))=factory_code
          OR regexp_replace(lower(btrim(a.nombre_canonico)),'^skill_','') IN
              (lower(factory_code),'creative_factory','creative-factory')
          OR starts_with(lower(rtrim(btrim(a.ruta_esperada),'/'))||'/',factory_root||'/')
          OR lower(rtrim(a.metadata#>>'{governed_skill_owner_v1,root_path}','/'))=factory_root
          OR upper(a.metadata#>>'{governed_skill_owner_v1,asset_code}')=factory_code)
     OR EXISTS (SELECT 1 FROM public.lf_operation_execution e
       WHERE e.operation_code IN ('CREACION_SKILL_LF','ACTUALIZACION_SKILL_LF')
       AND (e.target_code=factory_code OR starts_with(rtrim(e.target_path,'/')||'/',factory_root||'/')))
  THEN RAISE EXCEPTION 'FACTORY_UNREGISTERED_IDENTITY_REQUIRED'; END IF;

  IF (SELECT count(*) FROM public.lf_operation_step_contracts c
       WHERE c.operation_code='ACTUALIZACION_SKILL_LF' AND c.status='ACTIVE_ENFORCEMENT')<>14
     OR EXISTS (SELECT 1 FROM (VALUES
       ('public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text)','afdd23e5a10421c6070c0ae9d3581c1082617666dc7a538a6e2ca3f40ffc56e8'),
       ('public.lf_asset_owner_one_name_insert_v1()','2b978f3f1bf55e6a56cb62af3308a321cfd7e72889806ec29245749236a17a3c'),
       ('public.lf_profile_skill_selection_run_bind_v1(text,jsonb,text)','6e3da3e6c436d5e47713fe588573bb9d4d4534c189c1d0851e2c2bd475e86344'),
       ('public.lf_skill_h_saly_creative_factory_v1(jsonb)','a1a5abe0a26050fce39df4c320f3cf6d26e5195cc21154b9148acfe38a59e987')
     ) AS expected(signature,pin)
     LEFT JOIN pg_catalog.pg_proc p ON p.oid=pg_catalog.to_regprocedure(expected.signature)
     WHERE encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') IS DISTINCT FROM expected.pin)
  THEN RAISE EXCEPTION 'FACTORY_CONSUMER_DRIFT'; END IF;

  IF (SELECT count(*) FROM public.lf_skill_selector_policy_v1 p WHERE p.skill_code=factory_code)<>1
     OR NOT EXISTS (SELECT 1 FROM public.lf_skill_catalog_v1 c
         JOIN public.lf_skill_selector_policy_v1 p USING(skill_code)
       WHERE c.skill_code=factory_code AND c.status='READY' AND c.effect='READ_ONLY'
         AND c.required_operation='EJECUCION_PERFIL_LF' AND c.input_required=ARRAY['execution_id']
         AND c.handler_fn='lf_skill_h_saly_creative_factory_v1'
         AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
         AND p.profile_code='PERFIL-UI-ARCHITECT' AND p.channels=ARRAY['PRODUCTO']
         AND p.enabled AND NOT p.owner_decision_required AND p.selection_mode='SEMANTIC_OPTIONAL'
         AND p.required_operation=c.required_operation AND p.allowed_effects=ARRAY['READ_ONLY']
         AND p.applicability_contract=
           '{"evaluation":"PARENT_RUN_BUSINESS_EXACT","scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false,"only_if_applicable":false,"selection_business":"SALY"}'::jsonb)
     OR encode(sha256(convert_to(factory_descriptor::text,'UTF8')),'hex') IS DISTINCT FROM factory_sha
  THEN RAISE EXCEPTION 'FACTORY_CATALOG_OR_DESCRIPTOR_DRIFT'; END IF;

  -- Una sola revisión admisible. No rehabilita descriptores marcados ni sustituye recibos.
  factory_sync:=clock_timestamp();
  UPDATE public.lf_skill_selection_registry_v1 d
     SET source_revision='gitblob:'||factory_doc, descriptor=factory_descriptor, synced_at=factory_sync
   WHERE d.skill_code=factory_code AND d.source_kind='GITHUB_SKILL' AND d.source_ref=factory_ref
     AND d.descriptor_status='CURRENT' AND d.stale_reason IS NULL
     AND d.source_revision='gitblob:e5fecbc3df0ad27d7afc20787f1f0a9cddbd06a8'
     AND d.synced_at='2026-11-30T01:32:18.668541Z'::timestamptz
     AND encode(sha256(convert_to(d.descriptor::text,'UTF8')),'hex')=
         'af44fb1cb7a4016c717cb94e07da7cee536ade9d27bb2ca1f8e43c1c2b440c2c';
  GET DIAGNOSTICS factory_changed=ROW_COUNT;
  IF factory_changed<>1 THEN RAISE EXCEPTION 'FACTORY_PREIMAGE_DRIFT'; END IF;

  -- G1 comprueba por sí mismo título, ruta, revisión y cierre del creador de la ficha.
  factory_raw:=jsonb_build_object('repository',factory_repo,'source_kind','GITHUB_MAIN',
      'source_main_sha',files_main_sha,'source_blob_sha1',factory_doc,
      'source_readme_blob_sha',factory_readme,'asset_registration_only',true);
  factory_meta:=jsonb_build_object('production_authorized',false,'automatic_promotion',false,
      'source_governance',jsonb_build_object('operational_authority','SUPABASE',
      'operational_source_ref',factory_url));
  INSERT INTO public.lf_activos(codigo_activo,nombre_canonico,tipo_activo,
    estado_documental,estado_operativo,nivel_control,runtime_estado,impacto_automatico,
    accion_migracion,ruta_esperada,url,rol_arquitectura,
    source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,source_row_number,
    migration_batch_id,raw_payload,metadata,created_by_execution_id,updated_by_execution_id)
  VALUES(factory_code,lower(factory_code),'SKILL','CANDIDATO','READ_ONLY','CONTROLADO',
    'CANDIDATE_READ_ONLY','BLOQUEADO','REGISTER_SKILL_CANDIDATE',factory_root||'/SKILL.md',factory_url,
    factory_descriptor->>'description','GITHUB_MAIN_CONTROLLED_ENTRY','LF_OPERATION_CONTROLLED_CANDIDATES',
    'SALY_CREATIVE_FACTORY',1,pg_catalog.gen_random_uuid(),factory_raw,factory_meta,tr,tr)
  RETURNING id INTO factory_id;
  IF (SELECT count(*) FROM public.lf_activos a WHERE a.codigo_activo=factory_code)<>1
     OR NOT EXISTS (SELECT 1 FROM public.lf_activos a
       JOIN public.lf_skill_selection_registry_v1 d ON d.skill_code=a.codigo_activo
       WHERE a.id=factory_id AND a.codigo_activo=factory_code AND a.tipo_activo='SKILL'
         AND a.archived_at IS NULL AND a.nombre_canonico=lower(factory_code)
         AND a.ruta_esperada=factory_root||'/SKILL.md' AND a.url=factory_url
         AND a.rol_arquitectura=factory_descriptor->>'description'
         AND a.estado_documental='CANDIDATO' AND a.estado_operativo='READ_ONLY'
         AND a.runtime_estado='CANDIDATE_READ_ONLY' AND a.impacto_automatico='BLOQUEADO'
         AND a.owner_name='LF_GOVERNANCE' AND a.raw_payload=factory_raw AND a.metadata=factory_meta
         AND a.created_by_execution_id=tr AND a.updated_by_execution_id=tr
         AND d.source_kind='GITHUB_SKILL' AND d.source_ref=factory_ref
         AND d.source_revision='gitblob:'||factory_doc AND d.descriptor=factory_descriptor
         AND d.descriptor_status='CURRENT' AND d.stale_reason IS NULL AND d.synced_at=factory_sync)
  THEN RAISE EXCEPTION 'FACTORY_INSERT_OR_DESCRIPTOR_READBACK_MISMATCH'; END IF;
END;

-- Inventario de la skill de lectura. El bloque exterior valida el Train y fija el commit de archivos.
DECLARE
  inv_code constant text := 'SALY_VISUAL_CONTEXT_INVENTORY';
  inv_root constant text := 'skills/saly_visual_context_inventory';
  inv_repo constant text := 'cristhianlujan/claude-persona-lf-patch';
  inv_doc constant text := '3aa981f4b05c40abafb78917937429c6e5202a53';
  inv_readme constant text := 'c6170667cbf3fa69eb2847984f83addad4f2b41e';
  inv_source constant text := 'EXEC-DB-TRAIN-PR4433-20261120030000-R44697241449';
  inv_ref constant text := 'supabase://public/lf_activos/SALY_VISUAL_CONTEXT_INVENTORY';
  inv_payload jsonb;
  inv_row_id bigint;
BEGIN
  IF nullif(btrim(tr),'') IS NULL OR tr=inv_source
    OR coalesce(files_main_sha,'') !~ '^[0-9a-f]{40}$'
    OR files_main_sha IN ('c731df5abd042892bc1f4ae7ba8307523449c64f',inv_doc,inv_readme,repeat('0',40))
    OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e
       WHERE e.execution_id=tr AND e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
         AND e.status='IN_PROGRESS' AND e.target_repo=inv_repo
         AND e.manifest->>'producer'='lf-migration-merge-train')
  THEN RAISE EXCEPTION 'UI_INVENTORY_SOURCE_BINDING_REQUIRED'; END IF;

  IF EXISTS (SELECT 1 FROM public.lf_activos a
       WHERE upper(btrim(a.codigo_activo))=inv_code
         OR regexp_replace(lower(btrim(a.nombre_canonico)),'^skill_','') IN
             (lower(inv_code),'saly-visual-context-inventory')
         OR starts_with(lower(rtrim(btrim(a.ruta_esperada),'/'))||'/',inv_root||'/')
         OR lower(rtrim(a.metadata#>>'{governed_skill_owner_v1,root_path}','/'))=inv_root
         OR upper(a.metadata#>>'{governed_skill_owner_v1,asset_code}')=inv_code)
    OR EXISTS (SELECT 1 FROM public.lf_operation_execution e
       WHERE e.operation_code IN ('CREACION_SKILL_LF','ACTUALIZACION_SKILL_LF')
         AND (upper(btrim(e.target_code))=inv_code
           OR starts_with(lower(rtrim(btrim(e.target_path),'/'))||'/',inv_root||'/')))
  THEN RAISE EXCEPTION 'UI_INVENTORY_IDENTITY_CONFLICT'; END IF;

  -- #4433 publicó el handler y el catálogo. Su ejecución no acredita esta nueva ficha.
  IF NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e
       WHERE e.execution_id=inv_source AND e.operation_code='ACTUALIZACION_DB_LF'
         AND e.target_type='MIGRATION' AND e.status='COMPLETED'
         AND e.target_repo=inv_repo AND e.manifest->>'producer'='lf-migration-merge-train'
         AND e.target_code='20261120030000_lf_saly_visual_context_inventory_skill_v1'
         AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
         AND e.manifest->>'operation_closed'='true')
  THEN RAISE EXCEPTION 'UI_INVENTORY_ADMISSION_DRIFT'; END IF;
  IF (SELECT count(*) FROM public.lf_skill_selector_policy_v1 WHERE skill_code=inv_code)<>1
    OR NOT EXISTS (SELECT 1 FROM public.lf_skill_catalog_v1 c
       JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
       JOIN public.lf_skill_selector_policy_v1 p USING(skill_code)
       WHERE c.skill_code=inv_code AND c.status='READY' AND c.effect='READ_ONLY'
         AND c.required_operation='EJECUCION_PERFIL_LF' AND c.input_required=ARRAY['execution_id']
         AND c.handler_fn='lf_skill_h_saly_visual_context_inventory_v1'
         AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
         AND d.source_kind='GITHUB_SKILL' AND d.descriptor_status='CURRENT' AND d.stale_reason IS NULL
         AND d.source_ref='github://'||inv_repo||'/'||inv_root||'/SKILL.md'
         AND d.source_revision='gitblob:'||inv_doc
         AND encode(sha256(convert_to(d.descriptor::text,'UTF8')),'hex')='293898781854b221369686f3adc123408a6fc79134a4e4e75fe1e40e61195b24'
         AND p.profile_code='PERFIL-UI-ARCHITECT' AND p.channels=ARRAY['PRODUCTO']
         AND p.enabled AND NOT p.owner_decision_required AND p.selection_mode='SEMANTIC_OPTIONAL'
         AND p.allowed_effects=ARRAY['READ_ONLY'] AND p.required_operation=c.required_operation
         AND p.policy_evidence_ref='owner://saly/2026-11-20/visual-inventory-ui-integration-approved'
         AND p.applicability_contract='{"evaluation":"PARENT_RUN_BUSINESS_EXACT","scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false,"only_if_applicable":false,"selection_business":"SALY"}'::jsonb)
    OR (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
       WHERE oid=to_regprocedure('public.lf_skill_h_saly_visual_context_inventory_v1(jsonb)'))
       IS DISTINCT FROM '40d0efc852fbd435eb780cce8182ff556f6de13cc5573f1098d469c82e7b5d99'
  THEN RAISE EXCEPTION 'UI_INVENTORY_CATALOG_DRIFT'; END IF;

  inv_payload:=jsonb_build_object('repository',inv_repo,'source_kind','GITHUB_MAIN',
    'source_main_sha',files_main_sha,'source_blob_sha1',inv_doc,
    'source_readme_blob_sha',inv_readme,'asset_registration_only',true);
  INSERT INTO public.lf_activos(codigo_activo,nombre_canonico,tipo_activo,
    estado_documental,estado_operativo,nivel_control,runtime_estado,impacto_automatico,
    accion_migracion,version,ruta_esperada,url,rol_arquitectura,
    source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,source_row_number,
    migration_batch_id,raw_payload,metadata,created_by_execution_id,updated_by_execution_id)
  VALUES(inv_code,lower(inv_code),'SKILL','CANDIDATO','READ_ONLY','CONTROLADO','CANDIDATE_READ_ONLY',
    'BLOQUEADO','REGISTER_SKILL_CANDIDATE','v0.1',inv_root||'/SKILL.md',inv_ref,
    'Inventario de fuentes visuales SALY de solo lectura.',
    'GITHUB_MAIN_CONTROLLED_ENTRY','LF_OPERATION_CONTROLLED_CANDIDATES',inv_code,1,
    pg_catalog.gen_random_uuid(),inv_payload,
    jsonb_build_object('production_authorized',false,'automatic_promotion',false,
      'source_governance',jsonb_build_object('operational_authority','SUPABASE','operational_source_ref',inv_ref)),
    tr,tr) RETURNING id INTO inv_row_id;
  IF (SELECT count(*) FROM public.lf_activos a WHERE a.codigo_activo=inv_code)<>1
    OR NOT EXISTS (SELECT 1 FROM public.lf_activos a WHERE a.id=inv_row_id
       AND a.tipo_activo='SKILL' AND a.codigo_activo=inv_code AND a.archived_at IS NULL
       AND a.nombre_canonico=lower(inv_code) AND a.ruta_esperada=inv_root||'/SKILL.md'
       AND a.owner_name='LF_GOVERNANCE' AND a.url=inv_ref AND a.version='v0.1'
       AND a.estado_documental='CANDIDATO' AND a.estado_operativo='READ_ONLY'
       AND a.runtime_estado='CANDIDATE_READ_ONLY' AND a.impacto_automatico='BLOQUEADO'
       AND a.raw_payload=inv_payload AND a.metadata->'production_authorized'='false'::jsonb
       AND a.metadata->'automatic_promotion'='false'::jsonb
       AND NOT (a.metadata ?| ARRAY['governed_skill_owner_v1','governed_migration_execution_id','creation_execution_id'])
       AND a.created_by_execution_id=tr AND a.updated_by_execution_id=tr)
  THEN RAISE EXCEPTION 'UI_INVENTORY_READBACK_MISMATCH'; END IF;
END;

END $registration$;
