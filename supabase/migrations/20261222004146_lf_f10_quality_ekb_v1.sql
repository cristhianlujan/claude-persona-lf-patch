-- F10 #6374 · PRE_EKB_GATE en el escritor vigente. Sin alterar pasos históricos.
BEGIN;
DO $learning$
DECLARE
 row0 record; n int := 0; evidence text := '';
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "F10-6374",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "PROFILE_DELIVERABLE_CONTRACT",
    "severidad": "High",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "F10 · #6045 · paso 70 · Error de evaluación",
    "pr": "#6374",
    "codigo": "PROFILE-MAP-EMPTY",
    "titulo": "Dos PASS ocultaban mapas sin cobertura de UPLOAD_BATCH",
    "patron": "PROFILE-MAP-EMPTY",
    "descripcion": "Los dos reportes narrativos omitieron las tres colecciones y cubrieron 0/16 aristas estructuradas.",
    "causa_raiz": "El dictamen previo no exigía el grafo antes de ponderar.",
    "prevencion": "Exigir nodos, decisiones, transiciones y cotejar las 16 aristas antes de ponderar. Devolver al paso 50 si falta cobertura.",
    "validacion": "Reevaluar ambos candidatos en semantic_judge y comprobar 15/16, duplicado y 16/16.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/blob/a7a5daab7a1590fe7bc8705304ac47eb0727d72e/docs/harness/consumo/calidad_profesional.md#ciclo-y-aprendizaje",
    "evidencia": "#6374 PG17 13/13 rollback Actions 50932868700 job 157229396430. EXEC-PROFILE-GATE2-1EAA3F0DBC0BB13999E8DB10 y EXEC-PROFILE-GATE2-F79FFA032C404D2616236445."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "F10-6374",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "BUENA_PRACTICA",
    "severidad": "Low",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "source_context": "F10 · #6045 · paso 70 · Buena práctica",
    "pr": "#6374",
    "codigo": "PROFILE-QUALITY-BOUND",
    "titulo": "Fijar entrada, mandato, fuente y candidato antes de medir calidad",
    "patron": "PROFILE-QUALITY-BOUND",
    "descripcion": "La comparación solo es válida para la misma revisión y alcance.",
    "causa_raiz": "Mezclar mandatos o versiones invalida la nota.",
    "prevencion": "Vincular entradas y alcance con SHA-256 de fuente y candidato. Anular la nota ante deriva.",
    "validacion": "Repetir compare.py y test_compare.py con los hashes fijados y deriva de fuente.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/blob/a7a5daab7a1590fe7bc8705304ac47eb0727d72e/docs/harness/consumo/calidad_profesional.md#ciclo-y-aprendizaje",
    "evidencia": "#6374 PG17 13/13 rollback Actions 50932868700 job 157229396430. EXEC-PROFILE-GATE2-1EAA3F0DBC0BB13999E8DB10 y EXEC-PROFILE-GATE2-F79FFA032C404D2616236445."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_f10_quality_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;


 IF NOT EXISTS (SELECT FROM pg_proc WHERE oid='public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure
   AND encode(sha256(convert_to(prosrc,'UTF8')),'hex')='736ac79a698bc466742512e0d292d46efa158c88dbb9e33fc416d9454f03d778')
 OR NOT EXISTS (SELECT FROM public.lf_operation_step_judge_bindings WHERE operation_code='EJECUCION_PERFIL_LF' AND step_order=70 AND step_id='semantic_judge' AND status='ACTIVE_ENFORCEMENT' AND judge_code='JUDGE-EJECUCION-PERFIL-LF-v0.1')
 THEN RAISE EXCEPTION 'F10: revisar vínculo y versión del juez de #6374'; END IF;
 FOR row0 IN
   select j.execution_id,j.step_order,j.status,  encode(sha256(convert_to((e.evidence_payload->'profile_output')::text,'UTF8')),'hex')=r.sha same,r.sha from (values ('EXEC-PROFILE-GATE2-1EAA3F0DBC0BB13999E8DB10','013a6dd38717760c8441ea9f0845cb721e319ca9201b5bb09d1ec308aeef62a8'),('EXEC-PROFILE-GATE2-F79FFA032C404D2616236445','3cb2359f938c0b2f642438a7632cecfcfc348b39a7e1fd69dd0f3c226e351b83')) r(id,sha) join public.lf_operation_execution_steps j on j.execution_id=r.id and j.step_id='semantic_judge' join public.lf_operation_execution_steps e on e.execution_id=j.execution_id and e.step_id='execute_profile' and e.step_order=50
   join public.lf_operation_execution op on op.execution_id=r.id
   and op.operation_code='EJECUCION_PERFIL_LF' and op.target_code='PERFIL-PROCESS-ARCHITECT-LF'
   and op.status='COMPLETED' and op.manifest->>'operation_closed'='true'
   where e.evidence_payload#>'{profile_output,process}' @> '{"nodes":[],"decisions":[],"transitions":[]}'::jsonb
   and e.evidence_payload#>'{profile_output,process,nodes}'='[]'::jsonb
   and e.evidence_payload#>'{profile_output,process,transitions}'='[]'::jsonb
   and e.evidence_payload#>'{profile_output,process,decisions}'='[]'::jsonb
   ORDER BY j.execution_id
 LOOP
   IF row0.same IS NOT TRUE OR row0.step_order IS DISTINCT FROM 70 OR row0.status IS DISTINCT FROM 'STEP_PASS_WITH_EVIDENCE'
   THEN RAISE EXCEPTION 'F10: reconciliar histórico con reports.json %',row0.execution_id; END IF;
   n:=n+1;
   evidence:=evidence||format(' %s sha256=%s',row0.execution_id,row0.sha);
 END LOOP;
 IF n<>2 THEN RAISE EXCEPTION 'F10: recuperar los dos pasos históricos y verificar sus hashes'; END IF;
 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   item:=item||jsonb_build_object('evidencia',(item->>'evidencia')||' PG17 aislado con juez de #6374: 0/2 PASS por colecciones vacías. Producción: 2/2 PASS históricos cerrados, 0/2 reevaluables. V1 exige IN_PROGRESS. Sin nuevo dictamen productivo.'||evidence);
   code0:=item->>'codigo';
   expected:='NEW_ERROR';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   -- El evento de la misma fuente prueba entrega previa, aun si otra
   -- recurrencia actualizó posteriormente source_ref en la ficha.
   IF NOT EXISTS (SELECT 1 FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref') THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM expected
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_WRITER_REJECTED:%',code0
       USING HINT='Reconciliar la ocurrencia con el recibo del escritor antes de reintentar.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k
       JOIN public.lf_eventos ev ON ev.entidad_codigo=k.codigo AND ev.entidad_tipo='LF_PIPELINE_EKB'
       WHERE k.codigo=code0 AND upper(k.estado) IN ('ACTIVO','ACTIVE')
         AND strpos(k.evidencia,item->>'evidencia')>0
         AND ev.payload->>'classification'=expected
         AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
         AND ev.payload->>'source_ref'=item->>'source_ref'
         AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_PROFILE_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
