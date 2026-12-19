-- A3 new subject: three verified transport and PASE lessons. Data only.
-- Reuse #6108: exact Train authority, public writer and event readback; no DDL.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text;
 records jsonb := $lessons$[
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-NUEVO",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6113",
    "codigo": "HARNESS-NATIVE-ISSUE-RAW-JSON-001",
    "patron": "PROFILE_GOVERNED_ISSUE_BODY_MARKDOWN_FORBIDDEN",
    "titulo": "Enviar el contrato nativo de Issue como JSON puro",
    "descripcion": "La admisión de creación de skill rechazó el cuerpo Markdown de #6113 antes de abrir una ejecución hija.",
    "causa_raiz": "El contrato del carrier gobernado exige un objeto JSON puro en el cuerpo de la Issue; envolverlo en fences Markdown modifica el transporte y el parser rechaza la admisión.",
    "prevencion": "Usar el cuerpo JSON exacto sin fences ni narrativa; verificar el schema_version, conservar el mismo padre y confirmar el readback antes de abrir otro sujeto.",
    "validacion": "R50392135940 rechazó #6113 antes de la admisión; #6114 R50392284356 admitió el nuevo sujeto EXEC-SKILL-9C74393523F60453 con el cuerpo JSON puro, sin crear duplicados.",
    "source_context": "Caso nuevo A3, LF_PROCESS_FLOW_MAP; carrier nativo GitHub Issue OIDC Edge.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50392135940",
    "evidencia": "PROFILE_GOVERNED_ISSUE_BODY_MARKDOWN_FORBIDDEN en la solicitud #6113; ejecución hija no creada. Readback de #6114: EXEC-SKILL-9C74393523F60453 abierta."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-NUEVO",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6119",
    "codigo": "HARNESS-NATIVE-SKILL-BOUNDED-BATCH-001",
    "patron": "SKILL_STEP_BATCH_INVALID",
    "titulo": "Conservar la ejecución y respetar el límite nativo de siete pasos por lote",
    "descripcion": "Un envío de nueve pasos en #6119 quedó rechazado por el parser, sin registrar pasos de la hija.",
    "causa_raiz": "La solicitud LF_PROFILE_NATIVE_SKILL_STEP_BATCH_REQUEST_V1 contenía nueve elementos en steps; el parser de lf_profile_native_resume.py limita el lote a siete.",
    "prevencion": "Preparar hasta siete pasos por lote y usar continuation_batches para los restantes en secuencia canónica. No reabrir la ejecución ni reiniciar presupuesto; confirmar readback de todos los pasos.",
    "validacion": "R50394064791 rechazó #6119 con SKILL_STEP_BATCH_INVALID; #6120 R50394264956 usó steps 7 y continuation_batches 2 para registrar los nueve pasos del mismo EXEC-SKILL-9C74393523F60453 (26/39).",
    "source_context": "Caso nuevo A3; scripts/lf_profile_native_resume.py:518; mismo padre e hija.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50394064791",
    "evidencia": "SKILL_STEP_BATCH_INVALID (#6119) antes de modificar ledger; #6120 registró nueve pasos por la ruta acotada, readback 26/39."
  },
  {
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "lote_origen": "HARNESS-FRENTE-A3-NUEVO",
    "root_cause_family": "R5_EROSION_PROCESO",
    "categoria": "CI",
    "severidad": "Medium",
    "lifecycle_phase": "VALIDATION",
    "detectability": "LOUD_EARLY",
    "pr": "#6123",
    "codigo": "HARNESS-PASE-BASE-MANIFEST-EXACT-HEAD-001",
    "patron": "BLOCK_CI_CHANGESET_MANIFEST_EXACT_HEAD_READ when current main contains a manifest absent from a pinned candidate head",
    "titulo": "Sincronizar main antes de PASE preservando exactamente el write plan",
    "descripcion": "PASE #6123 R50395298352 rechazó la lectura exacta de un manifest SALY publicado después de la base fijada de la skill, aunque el candidato había escrito sus 18 archivos correctos.",
    "causa_raiz": "La base de PASE ya apuntaba a main 28e99136 pero el candidato mantenía la base c30a3945; la comparación refería un manifest de main ausente del HEAD del candidato.",
    "prevencion": "Inspeccionar el diff entre la base fijada y main actual, integrar main por merge sin rebase si no existe solapamiento, conservar los blobs aprobados y verificar el delta exacto antes del nuevo PASE.",
    "validacion": "R50395298352 job155483596275 BLOCK_CI_CHANGESET_MANIFEST_EXACT_HEAD_READ; merge 327c2ef5 preservó 18/18 blobs con diff contra 28e99136; PASE R50395618348 SUCCESS.",
    "source_context": "A3 caso nuevo, #6123; no cambio al write plan congelado ni a SALY.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50395298352/job/155483596275",
    "evidencia": "LF_PLAN_BASE_SHA 28e99136dbfdc906fd6d89cb06013821844ab986; LF_PLAN_HEAD_SHA c09c897c90986180cc5899d44c42c557712479fe; BLOCK_CI_CHANGESET_MANIFEST_EXACT_HEAD_READ:sandbox/lf_contract_gate_test/changesets/saly-p5-recovery-r01-r02.json; PASE de 327c2ef5 SUCCESS."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_harness_a3_native_transport_lessons_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Deterministic preflight before any write: complete packet and unique codes/patterns.
 IF jsonb_array_length(records)<>3 OR
   (SELECT count(DISTINCT r->>'codigo') FROM jsonb_array_elements(records) r)<>3 OR
   (SELECT count(DISTINCT r->>'patron') FROM jsonb_array_elements(records) r)<>3
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_PROOF_REQUIRED' USING HINT='Reconcile the three verified A3 native transport and PASE lessons with the original packet.'; END IF;

 -- Lock in deterministic order and check all duplicate/conflict candidates before recording.
 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   IF EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo<>code0
       AND (k.patron=item->>'patron' OR k.causa_raiz=item->>'causa_raiz'))
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_DUPLICATE:%',code0 USING HINT='Reconcile the existing cause and pattern before retrying.'; END IF;
   IF EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0
     AND (k.patron IS DISTINCT FROM item->>'patron' OR k.causa_raiz IS DISTINCT FROM item->>'causa_raiz'
       OR k.prevencion IS DISTINCT FROM item->>'prevencion' OR k.validacion IS DISTINCT FROM item->>'validacion'
       OR strpos(coalesce(k.evidencia,''),item->>'evidencia')=0))
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT:%',code0 USING HINT='Reconcile the exact recorded occurrence before retrying.'; END IF;
 END LOOP;

 FOR item IN SELECT r FROM jsonb_array_elements(records) r ORDER BY r->>'codigo'
 LOOP
   code0:=item->>'codigo';
   -- Exact replay is not a new occurrence: do not increment frequency.
   IF NOT EXISTS (SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=code0) THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM 'NEW_ERROR'
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED:%',code0 USING HINT='Verify writer receipt and event.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k WHERE k.codigo=code0 AND k.patron=item->>'patron'
       AND k.causa_raiz=item->>'causa_raiz' AND k.prevencion=item->>'prevencion'
       AND k.validacion=item->>'validacion' AND k.root_cause_family=item->>'root_cause_family'
       AND k.source_ref=item->>'source_ref' AND upper(k.estado) IN ('ACTIVO','ACTIVE')
       AND strpos(k.evidencia,item->>'evidencia')>0)<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Compare original evidence, cause and prevention.'; END IF;
   IF (SELECT count(*) FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'classification'='NEW_ERROR'
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref'
       AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_READBACK_FAILED:%',code0 USING HINT='Verify exactly one writer NEW_ERROR event for the observed source.'; END IF;
 END LOOP;
END $learning$;
COMMIT;
