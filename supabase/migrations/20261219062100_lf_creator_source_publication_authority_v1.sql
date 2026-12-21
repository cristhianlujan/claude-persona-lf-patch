-- Data-only independent source approval, using the existing Train and execution manifest.
-- Owner authorization: exact source publication per execution, not runtime, business effects or promotion.
-- No new functions, grants, tables, validators or workflows. Existing historical binding remains intact.
DO $binding$
DECLARE e public.lf_operation_execution%ROWTYPE; par public.lf_operation_execution%ROWTYPE;
 b jsonb; d jsonb; w jsonb; c jsonb; src jsonb; pp jsonb; planned jsonb; designed jsonb; rev text;
 p_execution_id constant text:='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-007';
 tr text; subj jsonb; binding jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution a
 WHERE a.operation_code='ACTUALIZACION_DB_LF' AND a.status='IN_PROGRESS' AND a.target_type='MIGRATION'
 AND a.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND a.target_code ~ '^[0-9]{14}_lf_creator_source_publication_authority_v1$'
 AND a.target_path='supabase/migrations/'||a.target_code||'.sql'
 AND a.manifest->>'producer'='lf-migration-merge-train'
 AND a.execution_id=concat('EXEC-DB-TRAIN-PR',a.manifest->>'pr','-',left(a.target_code,14),'-R',a.manifest->>'train_run_id')
 AND public.lf_router_downstream_authority_validate_v1(a.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID';
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF'
 OR e.target_type IS DISTINCT FROM 'PERFIL' THEN RAISE EXCEPTION 'CREATOR_SOURCE_AUTHORITY_SUBJECT_INVALID' USING HINT='Reconcile exact eligible successor and frozen plan.'; END IF;
 b:=e.manifest->'creator_continuity_binding'; rev:=b->>'operation_revision_sha256';
 IF b->>'source_kind' IS DISTINCT FROM 'GOVERNED_SUCCESSOR_SKILL'
 OR public.lf_profile_continuity_qualification_read_v1(p_execution_id,rev) IS NOT TRUE
 OR public.lf_operation_revision_sha256_v1(e.operation_code) IS DISTINCT FROM rev
 OR e.manifest->'production_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'runtime_enabled' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'promotion_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'automatic_impact_authorized' IS DISTINCT FROM 'false'::jsonb
 OR e.manifest->'runtime_write_executed' IS DISTINCT FROM 'false'::jsonb
 OR EXISTS(SELECT 1 FROM public.lf_activos a WHERE upper(a.codigo_activo)=e.target_code
 OR (a.archived_at IS NULL AND lower(rtrim(coalesce(a.ruta_esperada,''),'/'))=e.target_path))
 THEN RAISE EXCEPTION 'CREATOR_SOURCE_AUTHORITY_SUBJECT_INVALID' USING HINT='Reconcile exact eligible successor and frozen plan.'; END IF;
 SELECT * INTO par FROM public.lf_operation_execution WHERE execution_id=e.created_by_execution_id AND status='IN_PROGRESS';
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM public.lf_profile_write_authority_v1 a WHERE a.profile_code=par.target_code
  AND a.operation_code=e.operation_code AND a.status='ACTIVE' AND a.self_update_allowed=false)
 THEN RAISE EXCEPTION 'CREATOR_SOURCE_AUTHORITY_SUBJECT_INVALID' USING HINT='Reconcile exact eligible successor and frozen plan.'; END IF;
 SELECT evidence_payload->'design_complete' INTO d FROM public.lf_operation_execution_steps
 WHERE execution_id=p_execution_id AND step_id='canonical_design' AND status='STEP_CLEAN_PASS';
 SELECT evidence_payload INTO w FROM public.lf_operation_execution_steps
 WHERE execution_id=p_execution_id AND step_id='pre_destination_resolution_gate' AND status='STEP_CLEAN_PASS';
 c:=e.manifest->'successor_candidate'; src:=d->'candidate_source_ref'; pp:=e.manifest->'successor_main_proof';
 IF d IS NULL OR w IS NULL OR c IS NULL OR pp IS NULL
 OR c->>'tree' IS DISTINCT FROM b->>'candidate_tree'
 OR c->>'tree' IS DISTINCT FROM src->>'candidate_tree'
 OR c->>'commit_sha' IS DISTINCT FROM src->>'commit_sha'
 OR c->>'branch' IS DISTINCT FROM src->>'branch'
 OR src->>'repository' IS DISTINCT FROM e.target_repo OR src->>'target_path' IS DISTINCT FROM e.target_path
 OR coalesce(c->>'tree','') !~ '^[0-9a-f]{40}$' OR coalesce(c->>'commit_sha','') !~ '^[0-9a-f]{40}$'
 OR pp->>'target_path' IS DISTINCT FROM e.target_path
 OR pp->'profile_tree_sha' IS DISTINCT FROM e.manifest#>'{documentary_preflight,profile_source_tree_sha}'
 OR w->>'target_path' IS DISTINCT FROM e.target_path OR w->>'repository' IS DISTINCT FROM e.target_repo
 OR w->>'candidate_tree' IS DISTINCT FROM c->>'tree' OR w->>'commit_sha' IS DISTINCT FROM c->>'commit_sha'
 OR jsonb_typeof(w->'write_plan') IS DISTINCT FROM 'array' OR jsonb_typeof(d->'files') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'CREATOR_SOURCE_AUTHORITY_SUBJECT_INVALID' USING HINT='Reconcile exact eligible successor and frozen plan.'; END IF;
 IF jsonb_array_length(w->'write_plan')=0 OR jsonb_array_length(w->'write_plan')>100
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(w->'write_plan') x
   WHERE x->>'repo' IS DISTINCT FROM e.target_repo OR x->>'branch' IS DISTINCT FROM c->>'branch'
   OR left(coalesce(x->>'path',''),length(e.target_path)+1)<>(e.target_path||'/')
   OR strpos(coalesce(x->>'path',''),'..')>0 OR strpos(coalesce(x->>'path',''),'//')>0
   OR coalesce(x->>'blob_sha','') !~ '^[0-9a-f]{40}$')
 OR (SELECT count(DISTINCT x->>'path') FROM jsonb_array_elements(w->'write_plan') x)<>jsonb_array_length(w->'write_plan')
 THEN RAISE EXCEPTION 'CREATOR_SOURCE_AUTHORITY_SUBJECT_INVALID' USING HINT='Reconcile exact eligible successor and frozen plan.'; END IF;
 SELECT jsonb_agg(jsonb_build_object('path',x->>'path','blob_sha',x->>'blob_sha') ORDER BY x->>'path') INTO planned FROM jsonb_array_elements(w->'write_plan') x;
 SELECT jsonb_agg(jsonb_build_object('path',e.target_path||'/'||(x->>'path'),'blob_sha',x->>'blob_sha') ORDER BY x->>'path') INTO designed FROM jsonb_array_elements(d->'files') x;
 IF planned IS DISTINCT FROM designed THEN RAISE EXCEPTION 'CREATOR_SOURCE_AUTHORITY_SUBJECT_INVALID' USING HINT='Reconcile exact eligible successor and frozen plan.'; END IF;

 subj:=jsonb_build_object('execution_id',e.execution_id,'operation_code',e.operation_code,'target_code',e.target_code,
 'target_path',e.target_path,'repository',e.target_repo,'operation_revision_sha256',rev,
 'candidate',c,'baseline_tree',pp->'profile_tree_sha','write_plan_sha256',
 encode(sha256(convert_to((w->'write_plan')::text,'UTF8')),'hex'),'write_plan',planned,
 'scope','EXACT_PROFILE_SOURCE_ONLY','publication_route','LF_MIGRATION_MERGE_TRAIN',
 'runtime_authorized',false,'production_authorized',false,'promotion_authorized',false,'business_effect_authorized',false);
 IF subj#>>'{candidate,tree}' IS DISTINCT FROM 'aaccaf76aa7ec80611011df41c8001f4e69a93fc'
 OR subj#>>'{candidate,commit_sha}' IS DISTINCT FROM '2736834094b09493892e0ad9c9231ce00f895604'
 OR subj->>'write_plan_sha256' IS DISTINCT FROM 'e72698980564ebd3976339a6f414b4e021f3dee3ce0e108e65d2935e2750068a'
 OR (private.lf_execution_cursor_v1(p_execution_id)->>'next_step') IS DISTINCT FROM 'pre_write_execution_binding_gate'
 THEN RAISE EXCEPTION 'CREATOR_SOURCE_AUTHORITY_EXACT_SCOPE_INVALID' USING HINT='Reconcile owner-approved frozen tree, plan and cursor.'; END IF;
 binding:=jsonb_build_object('schema_version','LF_CREATOR_SOURCE_PUBLICATION_AUTHORITY_V1',
 'subject_sha256',private.lf_sha256_jsonb_v1(subj),'bound_by_execution_id',tr,'subject',subj);
 IF e.manifest ? 'creator_source_publication_authority' THEN
   IF e.manifest->'creator_source_publication_authority' IS DISTINCT FROM binding THEN
     RAISE EXCEPTION 'CREATOR_SOURCE_AUTHORITY_ALREADY_BOUND' USING HINT='Do not replace existing exact authority.'; END IF;
 ELSE
   UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('creator_source_publication_authority',binding),
    updated_by_execution_id=tr,updated_at=clock_timestamp() WHERE execution_id=p_execution_id AND status='IN_PROGRESS';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution x WHERE x.execution_id=p_execution_id
 AND x.manifest->'creator_source_publication_authority'=binding
 AND x.manifest->'creator_continuity_binding'=e.manifest->'creator_continuity_binding')
 THEN RAISE EXCEPTION 'CREATOR_SOURCE_AUTHORITY_READBACK_FAILED'; END IF;
 -- The learning and binding commit atomically with the existing Train transaction.
 DECLARE
 item jsonb; receipt jsonb; code0 text; class0 text; freq0 integer;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-PERFIL-PROCESOS",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6156/#6157",
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-CREATOR-SUCCESSOR-LIFECYCLE-PIN-001",
    "patron": "Qualified historical successor enters native Creator recording without the existing generic lifecycle admission and four pins",
    "titulo": "Reutilizar admisión del ciclo de vida en el sucesor histórico",
    "descripcion": "El sucesor de creación de perfil registraba pasos por el carril nativo sin materializar los cuatro pins de D06; el recibo en sombra registraba BLOCK sin aplicar bloqueo.",
    "causa_raiz": "La rama de continuidad GOVERNED_SUCCESSOR_SKILL admitía la evidencia histórica pero omitía la llamada genericCreatorAdmit existente antes del recorder.",
    "prevencion": "Reutilizar la admisión de ciclo de vida existente una vez al ingresar al sucesor y conservar su alcance de evidencia. No añadir validadores globales ni pedir autorización por paso. Resolver excepciones de efectos de forma separada.",
    "validacion": "PR #6156 merge 34a832df; Train R50452929745 SUCCESS y despliegue R50453006177 SUCCESS. #6157 R50453232586 job155675945348 readback de cuatro pins, sin volver a ejecutar los 33 pasos. La respuesta 403 de autoridad de escritura distinta se conservó.",
    "source_context": "A3 perfil de procesos; integración D06 en sombra del sucesor histórico.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50453232586/job/155675945348",
    "evidencia": "Ejecución EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-007: pins 0 → 4, OPERATION_REVISION 0f0261180b84a1e3fcafcdcac7e3f6ed6219cc9480c88a8394299571f4a773f3; STEP_CONTRACT_SET 8555065b20a0f5826f0631f289e5c01746f68ba5e0c11441e20cc30f28566164; EFFECT_SCOPE 533d132b12bba27104e9baaf7736cd5a20f44af146009e493eb0a30533766f72; RULE_PACKAGE 434e5698b74c4b86da15fd3e9a836f4722ea327c1da8dbaba3232204f651401c. #6156 publicado, #6157 preserva 33/38 y devuelve CREATOR_CONTINUITY_WRITE_GATE_SEPARATE_AUTHORITY_REQUIRED sin efectos."
  },
  {
    "classification": "RECURRENCE",
    "codigo": "SOURCE-JS-STRING-REPLACE-DOLLAR-SQL-20261128-001",
    "source_context": "A3 Creator #6158 SQL source construction: use literal replacement/callback; never pass dollar-bearing SQL as replacement string.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50454213815/job/155679029250",
    "lote_origen": "HARNESS-FRENTE-A3-PERFIL-PROCESOS",
    "pr": "#6158",
    "evidencia": "R50454213815 job155679029250: EXACT_APPLY_FALLBACK_FAILED SQLSTATE 42601, line 60 near END. Root cause: JS String.replace replacement string interpreted dollar-single-quote in the EKB Train actor regex final anchor; the closing quote vanished. No migration ledger row, no binding, no EKB event. 45cba7f3 restored the exact literal SQL and PASE 35/35. The next Train reached PL/pgSQL execution of the EKB query (separate alias ambiguity); parse correction observed. Use callback/concatenation and verify source anchors before push."
  },
  {
    "classification": "NEW_ERROR",
    "codigo": "PROFILE-CREATOR-TRAIN-EKB-ACTOR-SHADOW-001",
    "categoria": "CI",
    "titulo": "Reutilizar actor Train al combinar el registro EKB con una migración",
    "descripcion": "La consulta EKB del mismo bloque repetía la lectura del actor Train utilizando alias e, que también era la variable de la ejecución del bloque exterior.",
    "causa_raiz": "Al combinar dos bloques de migración se mantuvo una consulta redundante con alias e que colisionaba con la variable PL/pgSQL e del bloque externo, provocando plpgsql_post_column_ref.",
    "patron": "Nested EKB block repeats a previously verified Train actor query and aliases an outer PL/pgSQL record variable",
    "prevencion": "Reutilizar tr ya autenticado al comienzo de la migración; no repetir el SELECT ni la comprobación de autoridad. En composición de bloques mantener nombres de variables y alias no ambiguos.",
    "validacion": "R50454842919 job155680974036 alcanzó línea 118 de inline_code_block: plpgsql_post_column_ref; se verificó ausencia de versión aplicada y se elimina SELECT actor redundante en el mismo PR. La escritura de esta entrada y su recibo forman parte de la misma transacción corregida; verificar readback.",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "source_context": "A3 #6158 Train exact apply, bloque EKB en la misma transacción.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50454842919/job/155680974036",
    "lote_origen": "HARNESS-FRENTE-A3-PERFIL-PROCESOS",
    "pr": "#6158",
    "evidencia": "R50454842919 job155680974036 EXACT_APPLY_FALLBACK_FAILED con CONTEXT PL/pgSQL inline_code_block line 118 at SQL statement, LOCATION plpgsql_post_column_ref pl_comp.c:1133. Actor externo verificado mediante tr al comienzo; consulta duplicada del bloque EKB eliminada. READBACK previo: versión 20261219062100 ausente, ambas ejecuciones Train BLOCKED."
  }
]$lessons$::jsonb;
BEGIN
 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo' LOOP
  code0:=item->>'codigo'; class0:=item->>'classification';
  PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
  IF EXISTS (SELECT 1 FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0 AND ev.payload->>'source_ref'=item->>'source_ref') THEN
   IF (SELECT count(*) FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0 AND ev.payload->>'source_ref'=item->>'source_ref' AND ev.payload->>'classification'=class0 AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1' AND ev.payload->>'acceptance_declared'='false')<>1
   OR NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND strpos(k.evidencia,item->>'evidencia')>0)
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Reconcile the original occurrence and event before retry.'; END IF;
   CONTINUE;
  END IF;
  SELECT frecuencia INTO freq0 FROM public.lf_error_knowledge WHERE codigo=code0;
  IF (class0='NEW_ERROR' AND (freq0 IS NOT NULL OR EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo<>code0 AND (k.patron=item->>'patron' OR k.causa_raiz=item->>'causa_raiz'))))
   OR (class0='RECURRENCE' AND freq0 IS NULL)
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT:%',code0 USING HINT='Reconcile the existing cause or recurrence before recording.'; END IF;
  receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item-'classification',tr);
  IF receipt->>'classification' IS DISTINCT FROM class0 OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
    OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref' OR receipt->>'event_id' IS NULL
    OR (receipt->>'frequency_after')::integer IS DISTINCT FROM coalesce(freq0,0)+1
    THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0 USING HINT='Verify writer receipt and event.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND k.source_ref=item->>'source_ref' AND upper(k.estado) IN ('ACTIVO','ACTIVE') AND k.frecuencia=coalesce(freq0,0)+1 AND strpos(k.evidencia,item->>'evidencia')>0)
    OR (SELECT count(*) FROM public.lf_eventos ev WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0 AND ev.payload->>'source_ref'=item->>'source_ref' AND ev.payload->>'classification'=class0 AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1' AND ev.payload->>'acceptance_declared'='false')<>1
    THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Compare observed evidence, writer event and frequency.'; END IF;
 END LOOP;
 END;
END $binding$;
