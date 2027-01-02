-- #6045. Ficha de Datos de solo lectura. La ejecución y la transacción pertenecen al Train.
-- Conserva el catálogo, el descriptor, la creación abandonada y los recibos de invocación.
DO $registration$
DECLARE
 tr text;
 files_main_sha constant text := 'c3d4b62c78f6a5a1384b7530d97c7126eb786314';
 root_url constant text := 'supabase://public/lf_activos/DATA_IMPACT_REVIEW';
 new_id bigint;
BEGIN
 PERFORM set_config('lock_timeout','5s',true);
 SELECT e.execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_data_impact_review_inventory_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.manifest->>'head_sha' ~ '^[0-9a-f]{40}$'
 AND e.manifest->>'pr' ~ '^[0-9]+$' AND e.manifest->>'train_run_id' ~ '^[0-9]+$'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 FOR SHARE;
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'DATA_REGISTRATION_TRAIN_REQUIRED'; END IF;


 IF files_main_sha IS NULL OR files_main_sha !~ '^[0-9a-f]{40}$'
    OR files_main_sha IN ('3bf627a9d4fc76d19d99a8adbc21d1c94c7dc392',repeat('0',40),
      'f15b1a779b17200ef12629021fcdd6d4454b06c4','87b55b7c136e32e50f51564ecde8af7c717a431d',
      '40fb9b76cd6eca1e5712e9d5a15c79e281283086','0c8eb8dccbcbb0312a5bd269f59dc2303747c676')
 THEN RAISE EXCEPTION 'DATA_FILES_COMMIT_REQUIRED'; END IF;
 LOCK TABLE public.lf_activos IN SHARE ROW EXCLUSIVE MODE;
 LOCK TABLE public.lf_skill_catalog_v1, public.lf_skill_selector_policy_v1,
            public.lf_skill_selection_registry_v1, public.lf_operation_step_contracts IN SHARE MODE;
 IF (SELECT count(*) FROM public.lf_activos b
   WHERE upper(btrim(b.codigo_activo))='DATA_IMPACT_REVIEW'
     OR regexp_replace(lower(btrim(b.nombre_canonico)),'^skill_','') IN ('data_impact_review','data-impact-review')
     OR starts_with(lower(rtrim(btrim(b.ruta_esperada),'/'))||'/','skills/data_impact_review/')
     OR lower(rtrim(b.metadata#>>'{governed_skill_owner_v1,root_path}','/'))='skills/data_impact_review'
     OR upper(b.metadata#>>'{governed_skill_owner_v1,asset_code}')='DATA_IMPACT_REVIEW')<>0 THEN RAISE EXCEPTION 'DATA_IDENTITY_CONFLICT'; END IF;
 -- La única creación anterior está abandonada. Nunca se utiliza como autoridad del alta.
 IF NOT (
  NOT EXISTS (SELECT 1 FROM (VALUES
      ('EXEC-DB-TRAIN-PR6866-20261222204928-R51166589570','20261222204928_lf_skill_enable_seguridad_datos_v1','cce6e936b9c1ba535bea391377d44348b62751b3'),
      ('EXEC-DB-TRAIN-PR6873-20261222211432-R51171857899','20261222211432_lf_skill_seguridad_datos_selection_boundary_v1','5cb6c7a75dbdadf8f3c3ddce4a4477e139c1dcf8')
    ) AS t(actor,target,revision)
    WHERE NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e
      WHERE e.execution_id=t.actor AND e.target_code=t.target AND e.target_type='MIGRATION'
        AND e.operation_code='ACTUALIZACION_DB_LF' AND e.target_path='supabase/migrations/'||t.target||'.sql'
        AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.status='COMPLETED'
        AND e.manifest->>'operation_closed'='true' AND e.manifest->>'producer'='lf-migration-merge-train'
        AND e.manifest->>'head_sha'=t.revision))
  AND (SELECT count(*)=1 AND count(*) FILTER (WHERE e.execution_id='EXEC-SKILL-6A282DDB5D153BE6'
     AND e.operation_code='CREACION_SKILL_LF' AND e.target_type='SKILL'
     AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code='DATA_IMPACT_REVIEW'
     AND e.target_path='skills/data_impact_review' AND e.status='ABANDONED'
     AND e.manifest->>'operation_closed' IS NULL)=1
    FROM public.lf_operation_execution e
    WHERE e.operation_code IN ('CREACION_SKILL_LF','ACTUALIZACION_SKILL_LF')
      AND (upper(btrim(e.target_code))='DATA_IMPACT_REVIEW'
        OR starts_with(lower(rtrim(btrim(e.target_path),'/'))||'/','skills/data_impact_review/')))
 ) THEN RAISE EXCEPTION 'DATA_SOURCE_HISTORY_DRIFT'; END IF;
 IF NOT (
  (SELECT count(*) FROM public.lf_skill_selector_policy_v1 WHERE skill_code='DATA_IMPACT_REVIEW')=1
  AND EXISTS (SELECT 1 FROM public.lf_skill_catalog_v1 c
   JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
   JOIN public.lf_skill_selector_policy_v1 p USING(skill_code)
   WHERE c.skill_code='DATA_IMPACT_REVIEW' AND c.status='READY' AND c.effect='READ_ONLY'
     AND c.required_operation='EJECUCION_PERFIL_LF' AND c.input_required=ARRAY['execution_id']
     AND c.handler_fn='lf_skill_h_data_impact_review_v1'
     AND c.opener_fn IS NULL AND c.child_caller IS NULL AND c.runtime_slug IS NULL
     AND d.source_kind='GITHUB_SKILL' AND d.source_ref='github://cristhianlujan/claude-persona-lf-patch/skills/data_impact_review/SKILL.md'
     AND d.source_revision='gitblob:f15b1a779b17200ef12629021fcdd6d4454b06c4'
     AND d.descriptor_status='CURRENT' AND d.stale_reason IS NULL
     AND d.synced_at='2026-12-22T20:51:40.335785+00:00'::timestamptz
     AND encode(sha256(convert_to(d.descriptor::text,'UTF8')),'hex')='c4f7252c92756c955964711f09c2807962ee0081f9a0f7e47dafa3c59f922158'
     AND p.profile_code='PERFIL-DATA-ARCHITECT-LF' AND p.channels=ARRAY['OPERACIONES','PRODUCTO','PROGRAMACION']
     AND p.enabled AND NOT p.owner_decision_required AND p.selection_mode='SEMANTIC_OPTIONAL'
     AND p.allowed_effects=ARRAY['READ_ONLY'] AND p.required_operation=c.required_operation
     AND p.policy_evidence_ref='owner://lf/2026-12-22/1500/seguridad-datos'
     AND p.applicability_contract='{"evaluation":"PARENT_RUN_BUSINESS_EXACT","scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false,"only_if_applicable":false,"selection_businesses":["LF","SALY"],"native_spec_preparation":{"runtime":"skills/data_impact_review/runtime/review.py","next_action":"PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT","request_schema":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1","required_input":["execution_id","request","result","runtime"],"preparation_owner":"SELECTED_NATIVE_PROFILE","generic_auto_invoke":false}}'::jsonb)
  AND (SELECT count(*) FROM public.lf_operation_step_contracts sc
       WHERE sc.operation_code='ACTUALIZACION_SKILL_LF' AND sc.status='ACTIVE_ENFORCEMENT')=14
  AND NOT EXISTS (SELECT 1 FROM (VALUES
     ('public.lf_asset_owner_one_name_insert_v1()','2b978f3f1bf55e6a56cb62af3308a321cfd7e72889806ec29245749236a17a3c'),
     ('public.lf_profile_native_spec_contract_v1(text,text,text)','e656dadb4fc3ebae096d1e3f02c6f17123e82831f218fa76f4f72f8493983a5a'),
     ('public.lf_profile_skill_selection_run_bind_v1(text,jsonb,text)','6e3da3e6c436d5e47713fe588573bb9d4d4534c189c1d0851e2c2bd475e86344'),
     ('public.lf_skill_h_data_impact_review_v1(jsonb)','f1ba0a790b455fe8d6d2657af7a00e5479db1c971cdf6e52ce741a76d1c0bb28'),
     ('public.lf_skill_o_skill_update_v1(text,jsonb,text,text,text)','afdd23e5a10421c6070c0ae9d3581c1082617666dc7a538a6e2ca3f40ffc56e8'),
     ('private.lf_rule_source_read_v1(text,text)','55ca5f21f9d60b253e6b56a50099eed9d043e521c24b2e93dc7262a4143a57a3'),
     ('private.lf_skill_native_review_accept_v1(text,text,jsonb)','9ceac9c3d201270aed7011d3119c61ed6fd0e2d0184fc643da329c302157dfb8'),
     ('private.lf_skill_object_facts_v1(regclass)','76255579072ae32443a2404b367fcee558813c5cf40de47be8b5ff31140cb290')
    ) as t(signature,pin) LEFT JOIN pg_catalog.pg_proc p ON p.oid=pg_catalog.to_regprocedure(t.signature)
    WHERE encode(sha256(convert_to(p.prosrc,'UTF8')),'hex') IS DISTINCT FROM t.pin)
 ) THEN RAISE EXCEPTION 'DATA_CONTRACT_DRIFT'; END IF;
 INSERT INTO public.lf_activos(codigo_activo,nombre_canonico,tipo_activo,
   estado_documental,estado_operativo,nivel_control,runtime_estado,impacto_automatico,
   accion_migracion,version,ruta_esperada,url,rol_arquitectura,
   source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,source_row_number,
   migration_batch_id,raw_payload,metadata,created_by_execution_id,updated_by_execution_id)
 VALUES('DATA_IMPACT_REVIEW','data_impact_review','SKILL','CANDIDATO','READ_ONLY','CONTROLADO',
   'CANDIDATE_READ_ONLY','BLOQUEADO','REGISTER_SKILL_CANDIDATE','v0.1',
   'skills/data_impact_review/SKILL.md',root_url,'Revisión de impacto en datos de solo lectura.',
   'GITHUB_MAIN_CONTROLLED_ENTRY','LF_OPERATION_CONTROLLED_CANDIDATES','DATA_IMPACT_REVIEW',1,
   pg_catalog.gen_random_uuid(),
   jsonb_build_object('repository','cristhianlujan/claude-persona-lf-patch','source_kind','GITHUB_MAIN',
    'source_main_sha',files_main_sha,'source_blob_sha1','f15b1a779b17200ef12629021fcdd6d4454b06c4',
    'source_readme_blob_sha','40fb9b76cd6eca1e5712e9d5a15c79e281283086',
    'source_runtime_blob_sha','0c8eb8dccbcbb0312a5bd269f59dc2303747c676','asset_registration_only',true),
   jsonb_build_object('production_authorized',false,'automatic_promotion',false,
    'source_governance',jsonb_build_object('operational_authority','SUPABASE','operational_source_ref',root_url)),tr,tr)
 RETURNING id INTO new_id;
 IF NOT EXISTS(SELECT 1 FROM public.lf_activos a
 WHERE a.id=new_id AND a.codigo_activo='DATA_IMPACT_REVIEW' AND a.created_by_execution_id=tr
  AND a.raw_payload->>'source_main_sha'=files_main_sha AND
  a.tipo_activo='SKILL' AND a.archived_at IS NULL AND a.nombre_canonico='data_impact_review'
  AND a.ruta_esperada='skills/data_impact_review/SKILL.md' AND a.url='supabase://public/lf_activos/DATA_IMPACT_REVIEW'
  AND a.owner_name='LF_GOVERNANCE' AND a.version='v0.1' AND a.nivel_control='CONTROLADO'
  AND a.estado_documental='CANDIDATO' AND a.estado_operativo='READ_ONLY'
  AND a.runtime_estado='CANDIDATE_READ_ONLY' AND a.impacto_automatico='BLOQUEADO'
  AND a.accion_migracion='REGISTER_SKILL_CANDIDATE'
  AND a.created_by_execution_id=a.updated_by_execution_id
  AND a.raw_payload->>'repository'='cristhianlujan/claude-persona-lf-patch' AND a.raw_payload->>'source_kind'='GITHUB_MAIN'
  AND a.raw_payload->'asset_registration_only'='true'::jsonb
  AND a.raw_payload->>'source_blob_sha1'='f15b1a779b17200ef12629021fcdd6d4454b06c4'
  AND a.raw_payload->>'source_readme_blob_sha'='40fb9b76cd6eca1e5712e9d5a15c79e281283086'
  AND a.raw_payload->>'source_runtime_blob_sha'='0c8eb8dccbcbb0312a5bd269f59dc2303747c676'
  AND a.raw_payload->>'source_main_sha' ~ '^[0-9a-f]{40}$'
  AND a.raw_payload->>'source_main_sha' NOT IN ('3bf627a9d4fc76d19d99a8adbc21d1c94c7dc392',repeat('0',40))
  AND a.metadata=jsonb_build_object('production_authorized',false,'automatic_promotion',false,
   'source_governance',jsonb_build_object('operational_authority','SUPABASE','operational_source_ref',a.url))
 ) THEN RAISE EXCEPTION 'DATA_REGISTRATION_READBACK_MISMATCH'; END IF;
END $registration$;
