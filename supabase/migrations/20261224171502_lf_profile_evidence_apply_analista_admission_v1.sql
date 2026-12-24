-- Formalización del Analista de Programación (lf_profile_evidence_apply_analista_admission_v1). Mismo recorrido que Seguridad y Datos del 22/12/2026.
-- Revisión del mismo contexto, no independiente. Sin tablas ni validadores nuevos.
DO $admission$
DECLARE v_train text; v_creation text; v_code text; v_artifact text; v_item jsonb;
 v_qualification jsonb; v_s jsonb; v_b jsonb; v_spec jsonb; v_head text; v_rev text;
 v_raw jsonb; v_items jsonb:=$canary$[{"creation": "EXEC-SKILL-959F4DDDBC79A8AC", "code": "PERFIL-PROGRAMMING-ANALYSIS-LF", "artifact": "52b193c2bf83e773589a64ee95964d7aaee448404cc84bc8b9cedb8b62bbd1fa", "raw": {"assessment_mode": "CLAUDE_NATIVE_ISOLATED_SEMANTIC_ASSESSMENT", "production_router_invoked": false, "provider_readback_source": "live lf_profile_selection_registry_v1", "candidate_overlay_only": true, "base_catalog_profile_count": 11, "base_catalog_descriptors_sha256": "78fa2083059d803958076b1cf1ac93836bb300c62909d5655c45ac78c7753589", "candidate": {"profile_code": "PERFIL-PROGRAMMING-ANALYSIS-LF", "selection_eligible": true, "descriptor_status": "CURRENT", "entry_policy": "DIRECT", "channels": ["PROGRAMACION"], "descriptor": {"schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "description": "Entender un pedido de cambio, decidir qué debe cumplirse y entregar una ficha que otra persona pueda programar sin adivinar. Conduce los cinco pasos de la ficha y responde por el resultado. El análisis A1 a A9 y el código quedan con quien programa.", "selection_evidence": [{"kind": "PURPOSE", "value": "Entender un pedido de cambio, decidir qué debe cumplirse y entregar una ficha que otra persona pueda programar sin adivinar. Conduce los cinco pasos de la ficha y responde por el resultado. El análisis A1 a A9 y el código quedan con quien programa.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Seleccionar cuando alguien pide programar, cambiar o corregir algo de un negocio habilitado y todavía no existe una ficha vigente. También cuando el Programador devuelve una ficha porque le falta algo.", "source_section": "Activation triggers"}, {"kind": "EXCLUSION", "value": "Piden escribir código, corregir un PR, ejecutar pruebas o publicar: corresponde al Programador, desde PG-01. Piden solo una regla de negocio, un diseño de pantalla o una consulta de datos: derivar a la responsabilidad que corresponda. Responder `NOT_APPLICABLE` con el motivo.", "source_section": "Do not activate when"}]}, "source_ref": "github://cristhianlujan/claude-persona-lf-patch@55f49a44a3c73f8a514ea0a6e277c42dc602d762/profiles/programming_analyst_lf/SKILL.md"}, "descriptor_literal_missing": [], "descriptor_blob_sha": "cba3911ce5ab160c661cf878b69afb5731c89704", "cases": [{"literal_request": "Hay que programar el cambio de los intentos de ingreso. Prepara lo que debe cumplirse para que lo programen.", "channel": "PROGRAMACION", "decision": "SELECTED", "selected_profile_code": "PERFIL-PROGRAMMING-ANALYSIS-LF", "why": "Piden programar un cambio y todavía no hay ficha vigente."}, {"literal_request": "El Programador devolvió la ficha porque no dice qué pasa cuando falla el envío. Complétala.", "channel": "PROGRAMACION", "decision": "SELECTED", "selected_profile_code": "PERFIL-PROGRAMMING-ANALYSIS-LF", "why": "Una ficha devuelta por incompleta vuelve al Analista."}, {"literal_request": "Revisa si la vista de reportes por empresa puede mostrar datos de otra empresa, sin modificar nada.", "channel": "PROGRAMACION", "decision": "SELECTED", "selected_profile_code": "PERFIL-SECURITY-ARCHITECT-LF", "why": "La decisión es quién puede acceder; el Analista solo consultaría ese hallazgo."}, {"literal_request": "Di qué tablas, conteos e historial cambian con un reporte por empresa y día, sin modificar nada.", "channel": "PROGRAMACION", "decision": "SELECTED", "selected_profile_code": "PERFIL-DATA-ARCHITECT-LF", "why": "Es solo una consulta de datos, que el Analista excluye."}, {"literal_request": "El mismo proceso falla cada semana por causas distintas. Encuentra la causa de fondo.", "channel": "PROGRAMACION", "decision": "SELECTED", "selected_profile_code": "PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF", "why": "Es un incidente recurrente, no un cambio por especificar."}], "effect_authority": false}, "offset": 1, "name": "PERFIL_PROGRAMMING_ANALYSIS_LF", "sub": "Programming Analyst LF", "dec": "DEC-LF-20261224-PROGRAMMING-ANALYSIS-FORMALIZE"}]$canary$::jsonb;
 v_owner_ref constant text:='chat://owner/2026-12-24T15:33:05Z';
 v_canary uuid; v_auth uuid; v_num bigint; v_row integer; v_batch uuid;
 v_kind text; v_key text; v_cap text; v_child_cap text; v_child text; v_authority_ref text; v_provider_ref text;
 v_entry jsonb; v_binding jsonb; v_payload jsonb; v_digest text; v_plan text;
 v_orch text; v_prod text; v_led text; v_scope jsonb; v_env jsonb; v_result jsonb; v_dispatch jsonb; v_cap_sha text; v_rid uuid;
 v_entry_sha text;
BEGIN
 SELECT e.execution_id INTO STRICT v_train FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_evidence_apply_analista_admission_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'EVIDENCE');
 FOR v_item IN SELECT value FROM jsonb_array_elements(v_items) LOOP
 v_creation:=v_item->>'creation'; v_code:=v_item->>'code'; v_artifact:=v_item->>'artifact'; v_raw:=v_item->'raw'; v_canary:=NULL; v_auth:=NULL;
 v_qualification:=public.lf_profile_creation_integral_readback_v1(v_creation,v_artifact);
 IF v_qualification->>'status' IS DISTINCT FROM 'QUALIFICATION_CURRENT' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_QUALIFICATION_NOT_CURRENT:%',v_qualification; END IF;
 v_s:=v_qualification->'subject'; v_b:=v_s->'binding'; v_rev:=v_s->>'revision_sha256'; v_head:=v_b->>'commit_sha';
 SELECT f->>'sha256' INTO STRICT v_entry_sha FROM private.lf_evidence_ledger_v1 src, LATERAL jsonb_array_elements(src.receipt_payload->'artifact_digest_input') f
 WHERE src.receipt_id=(v_s->>'source_receipt_id')::uuid AND f->>'path'=(v_b->>'repo_path')||'/SKILL.md' AND f->>'file_sha'=v_b->>'entrypoint_blob_sha';
 v_plan:=encode(extensions.digest(convert_to(jsonb_build_object('revision',v_rev,'qualification',v_qualification->>'qualification_id','canary',v_raw,'owner_ref',v_owner_ref)::text,'UTF8'),'sha256'),'hex');
 v_orch:='EXEC-PROFILE-ADMISSION-ORCH-'||left(v_plan,24);
 v_result:=public.fn_lf_operation_reserve_execution_v1(v_orch,'ORQUESTACION_PIPELINE_LF','PERFIL',v_code,'profile-admission:orch:'||v_plan,v_plan,v_orch,NULL,NULL,
 jsonb_build_object('creation_execution_id',v_creation,'plan_digest',v_plan,'effect_authority',false));
 IF v_result->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_ORCH:%',v_result; END IF;
 FOREACH v_kind IN ARRAY ARRAY['PROFILE_ADMISSION_CANARY','PROFILE_FORMALIZATION_AUTHORIZATION'] LOOP
   IF v_kind='PROFILE_ADMISSION_CANARY' THEN
     v_key:='profile_canary_binding'; v_cap:='CONSUMER_ADMISSION';
     v_binding:=jsonb_build_object('schema_version','LF_PROFILE_ADMISSION_CANARY_V1','profile_code',v_code,'revision_sha256',v_rev,
       'descriptor',v_raw#>'{candidate,descriptor}','channels',v_raw#>'{candidate,channels}','entry_policy',v_raw#>>'{candidate,entry_policy}',
       'environment','SANDBOX_ISOLATED','verdict','PASS','effect_authority',false);
     v_authority_ref:='github://'||(v_b->>'repo')||'@'||v_head||'/'||(v_b->>'repo_path')||'/SKILL.md';
     v_payload:=jsonb_build_object('creation_execution_id',v_creation,v_key,v_binding,'native_isolated_assessment',v_raw,'effect_authority',false);
   ELSE
     v_key:='profile_formalization_binding'; v_cap:='AUTHORITY_READBACK';
     v_spec:=public.lf_lifecycle_transition_spec_v1('PROFILE_LIFECYCLE','PROFILE_CANDIDATE','FORMALIZE_PROFILE');
     LOCK TABLE public.lf_decisiones_gov,public.lf_activos IN SHARE ROW EXCLUSIVE MODE;
     SELECT coalesce(max(d.decision_number),0)+1 INTO v_num FROM public.lf_decisiones_gov d;
     SELECT coalesce(max(a.source_row_number),0)+(v_item->>'offset')::integer INTO v_row FROM public.lf_activos a WHERE a.source_spreadsheet_id='GITHUB_PROFILE_REGISTRY' AND a.source_sheet_name='profiles';
     v_batch:=gen_random_uuid();
     v_binding:=jsonb_build_object('schema_version','LF_PROFILE_FORMALIZATION_BINDING_V1','creation_execution_id',v_creation,'profile_code',v_code,
        'revision_sha256',v_rev,'qualification_id',v_qualification->>'qualification_id','source_binding',v_b,'entrypoint_sha256',v_entry_sha,
        'decision_number',v_num,'state_model_decision_number',v_spec->>'source_decision_number','lifecycle_entity_type','PROFILE_LIFECYCLE',
        'action_code','FORMALIZE_PROFILE','from_state_code','PROFILE_CANDIDATE','to_state_code',v_spec->>'to_state_code','transition_code',v_spec->>'transition_code',
        'permission_code',v_spec->>'required_permission_code','state_projection',v_spec#>'{condition_config,state_projection}',
        'automatic_impact_authorized',false,'remote_runtime_authorized',false,'descriptor',v_raw#>'{candidate,descriptor}',
        'channels',v_raw#>'{candidate,channels}','entry_policy',v_raw#>>'{candidate,entry_policy}','canary_receipt_id',v_canary,
        'registration',jsonb_build_object('nombre_canonico',v_item->>'name','subtipo_activo',v_item->>'sub','version','v0.1',
          'owner_name','LF_GOVERNANCE','source_spreadsheet_id','GITHUB_PROFILE_REGISTRY','source_spreadsheet_title','GitHub profile registry',
          'source_sheet_name','profiles','source_row_number',v_row,'migration_batch_id',v_batch));
     INSERT INTO public.lf_decisiones_gov(id_decision,fecha,decision,contexto,impacto,estado_original,estado_normalizado,documento_relacionado,observaciones,
       source_sheet_name,migration_batch_id,raw_payload,decision_number,created_by_execution_id)
     VALUES(v_item->>'dec',CURRENT_DATE,'Habilitar '||v_code||' en la revision calificada, VIGENTE READ_ONLY.',
       'Pregunta en tarjeta: "¿Publicar y habilitar el Analista con su skill?". El dueño eligió: "Habilitar, también casos reales": "Publico todo y lo usas ya. Sus resultados, con textos de reglas, quedan a la vista en GitHub, como hoy los de Seguridad y Datos."','Registro y seleccion nativa controlada, no autoridad de efectos.',
       'VIGENTE','VIGENTE',v_owner_ref,'Canary de seleccion semantica nativa aislada, no Router productivo. La ejecucion real sigue despues del Train.',
       'CHAT_OWNER_DECISION',v_batch,jsonb_build_object('profile_formalization_binding',v_binding,'owner_ref',v_owner_ref,
        'train_execution_id',v_train,'effect_authority',false),v_num,v_train);
     SELECT d.raw_payload->'profile_formalization_binding' INTO STRICT v_entry FROM public.lf_decisiones_gov d WHERE d.decision_number=v_num AND d.estado_normalizado='VIGENTE';
     IF v_entry IS DISTINCT FROM v_binding THEN RAISE EXCEPTION 'PROFILE_ADMISSION_DECISION_READBACK'; END IF;
     v_authority_ref:='supabase://public/lf_decisiones_gov/'||v_num::text;
     v_payload:=jsonb_build_object('creation_execution_id',v_creation,v_key,v_entry,'owner_ref',v_owner_ref,'effect_authority',false);
   END IF;
   v_prod:='EXEC-PROFILE-ADMISSION-PROD-'||v_cap||'-'||left(v_plan,24);
   v_led:='EXEC-PROFILE-ADMISSION-LEDGER-'||v_cap||'-'||left(v_plan,24);
   v_result:=public.fn_lf_operation_reserve_execution_v1(v_prod,'ORQUESTACION_PIPELINE_LF','PERFIL',v_code,'profile-admission:producer:'||v_cap||':'||v_plan,v_plan,v_orch,NULL,NULL,
     jsonb_build_object('orchestrator_execution_id',v_orch,'plan_digest',v_plan,'capability_code',v_cap,'creation_execution_id',v_creation,'native_material',v_payload,'effect_authority',false));
   IF v_result->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_PRODUCER:%',v_result; END IF;
   SELECT e.manifest->'native_material' INTO STRICT v_entry FROM public.lf_operation_execution e WHERE e.execution_id=v_prod;
   IF v_entry IS DISTINCT FROM v_payload THEN RAISE EXCEPTION 'PROFILE_ADMISSION_MATERIAL_READBACK'; END IF;
   v_digest:=encode(extensions.digest(convert_to((v_entry->v_key)::text,'UTF8'),'sha256'),'hex');
   v_provider_ref:='supabase://public/lf_operation_execution/'||v_prod||'/manifest/native_material';
   v_env:=jsonb_build_object('schema_version','LF_PROFILE_NATIVE_PRODUCER_ENVELOPE_V1','receipt_kind',v_kind,'creation_execution_id',v_creation,
    'subject_ref',v_code,'source_head_sha',v_head,'subject_sha256',v_digest,'authority_ref',v_authority_ref,
    'resolver_id','LF_SUPABASE_READBACK_V1','provider','SUPABASE','provider_ref',v_provider_ref,'verification_method','SUPABASE_SQL_READBACK_PLUS_DB_DIGEST',
    'verification_payload',jsonb_build_object('provider_readback_verified',true,'digest_recomputed',true,'provider_result_sha256',
      encode(extensions.digest(convert_to(v_entry::text,'UTF8'),'sha256'),'hex'),'provider_result_ref',v_provider_ref)
      ||CASE WHEN v_kind='PROFILE_FORMALIZATION_AUTHORIZATION' THEN jsonb_build_object('authorized_permission_code',v_spec->>'required_permission_code','authorized_decision_number',v_num::text) ELSE '{}'::jsonb END,
    'receipt_payload',v_entry);
   UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('profile_evidence',v_env),updated_by_execution_id=v_prod WHERE execution_id=v_prod;
   v_result:=public.fn_lf_operation_reserve_execution_v1(v_led,'ORQUESTACION_PIPELINE_LF','PERFIL',v_code,'profile-admission:ledger:'||v_cap||':'||v_plan,v_plan,v_orch,NULL,NULL,
    jsonb_build_object('orchestrator_execution_id',v_orch,'plan_digest',v_plan,'capability_code','EVIDENCE_LEDGER','creation_execution_id',v_creation,'effect_authority',false));
   IF v_result->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_LEDGER:%',v_result; END IF;
   v_scope:=private.lf_profile_evidence_scope_v1(v_creation,v_prod,v_cap,v_kind,v_code,v_digest,v_head);
   FOREACH v_child IN ARRAY ARRAY[v_prod,v_led] LOOP
     v_child_cap:=CASE WHEN v_child=v_prod THEN v_cap ELSE 'EVIDENCE_LEDGER' END;
     SELECT cc.manifest_sha256 INTO STRICT v_cap_sha FROM public.lf_capability_current cc WHERE cc.capability_code=v_child_cap;
     v_dispatch:=public.fn_lf_orchestrator_dispatch_receipt_v1(v_orch,v_child,v_child_cap,v_plan,v_scope,v_orch);
     IF v_dispatch->>'ready' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_DISPATCH:%',v_dispatch; END IF;
     v_result:=public.fn_lf_capability_bind_from_orchestrator_v1(v_child,v_child_cap,v_cap_sha,v_plan,(v_dispatch->>'receipt_id')::uuid,v_child);
     IF v_result->>'ready' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_BIND:%',v_result; END IF;
   END LOOP;
   v_result:=private.lf_profile_evidence_anchor_native_v1(v_prod,v_led,v_train);
   v_rid:=(v_result->>'receipt_id')::uuid;
   IF v_rid IS NULL OR v_result->>'verification_state' IS DISTINCT FROM 'VERIFIED' THEN RAISE EXCEPTION 'PROFILE_ADMISSION_ANCHOR:%',v_result; END IF;
   UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),checkpoint_payload=jsonb_build_object('receipt_id',v_rid,'effect_authority',false),updated_by_execution_id=execution_id
   WHERE execution_id IN(v_prod,v_led) AND status='IN_PROGRESS';
   IF private.lf_profile_evidence_bound_v1(v_rid,v_creation,v_cap,v_kind,v_code,v_digest,v_head) IS NOT TRUE THEN RAISE EXCEPTION 'PROFILE_ADMISSION_RECEIPT_READBACK:%',v_rid; END IF;
   IF v_kind='PROFILE_ADMISSION_CANARY' THEN v_canary:=v_rid; ELSE v_auth:=v_rid; END IF;
 END LOOP;
 v_result:=private.lf_profile_formalization_plan_v1(v_creation,v_artifact,v_auth);
 IF v_result->>'status' IS DISTINCT FROM 'PLAN_VERIFIED' THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_PLAN_READBACK:%',v_result; END IF;
 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),checkpoint_payload=jsonb_build_object('canary_receipt_id',v_canary,'authority_receipt_id',v_auth,'effect_authority',false),updated_by_execution_id=v_orch WHERE execution_id=v_orch;
 END LOOP;
END $admission$;
