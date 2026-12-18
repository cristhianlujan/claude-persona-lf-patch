-- Frente A: five verified development learnings, no operation activation.
BEGIN;
DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text;
 records jsonb := $frontajson$[
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "lote_origen": "FRENTE-A2",
    "pr": "#6101",
    "codigo": "HARNESS-D07-REPOSITORY-BINDING-001",
    "patron": "D07 exact claim accepted mismatched p_repository",
    "titulo": "Vinculación de repositorio del claim D07",
    "descripcion": "En PG17 la orden de prueba con repositorio ajeno obtuvo CLAIMED, aunque ejecución, owner, lane y hash sí coincidían.",
    "causa_raiz": "La validación sintáctica de p_repository no se acompañó inicialmente de una comparación material con source.expected_subject.repository y target_repo.",
    "prevencion": "Derivar repositorio de OIDC autenticado y cotejarlo tanto con la orden sellada como con la ejecución; calificar rechazo de otro repositorio sin consumir la fila.",
    "validacion": "R50356089741 job 155345685225: D07_EXACT_CLAIM_PG17 negatives=8, exact=1, unrelated_preserved=1; sucesor verde, presupuesto conservado. Ensayo, no producción.",
    "source_context": "A2 candidato 834c809d, prueba negativa fallida, arreglo 831d670a/32a2bae8.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50354738767/job/155340981113",
    "evidencia": "reject foreign/repo devolvió CLAIMED en R50354738767; R50356089741 PG17 rechaza ocho variantes y mantiene la fila ajena intacta."
  },
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "lote_origen": "FRENTE-A2",
    "pr": "#6101",
    "codigo": "HARNESS-NUCLEO-ERROR-FAMILY-001",
    "patron": "NUCLEO_ERROR_CODIGO_INVALIDO en catálogo de códigos de transporte D07",
    "titulo": "Códigos de restricción fuera de la familia de errores del Núcleo",
    "descripcion": "PG17 rechazó la inscripción de 21 diagnósticos de claim exacto; la guarda de catálogo exige el prefijo de una familia activa.",
    "causa_raiz": "Los códigos de transporte DISPATCH_EXACT_* se enviaron al catálogo normativo sin homologar el prefijo a plataforma.nucleo_familias.",
    "prevencion": "Consultar familias activas y trigger de catálogo antes de definir nuevas restricciones; mapear por semántica y mantener el mismo código en SQL, Edge, runner y pruebas.",
    "validacion": "PG17 R50356089741 pasó instalación de los 21 códigos activos y D07_EXACT_CLAIM_PG17; no se cambiaron familias ni guardias.",
    "source_context": "A2 831d670a, error de trigger en sandbox; arreglo 32a2bae8.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50355415732/job/155343381992",
    "evidencia": "NUCLEO_ERROR_CODIGO_INVALIDO con HINT de familia activa en R50355415732; R50356089741 PG17 exact claim PASS."
  },
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "lote_origen": "FRENTE-A2",
    "pr": "#6101",
    "codigo": "HARNESS-DENO-HISTORICAL-CANDIDATE-001",
    "patron": "Deno lifecycle shared regression executes against inert historical candidate without new operation",
    "titulo": "Separar prueba de puerto desplegable de regresión de candidato histórico",
    "descripcion": "Test nuevo de dispatch_claim_exact pasó contra el Edge real, pero falló 400 != 200 cuando CI sustituyó temporalmente el archivo por el candidato histórico sin esa operación.",
    "causa_raiz": "Se colocó un caso del puerto nuevo en una suite reutilizada para cotejar dos revisiones de interfaz diferentes.",
    "prevencion": "Mantener la regresión compartida histórica intacta; ejecutar la prueba del puerto nuevo en suite del consumidor del Edge real. No cambiar el candidato histórico ni rebajar el oráculo.",
    "validacion": "R50356089573 SALY Creative Order PG17 SUCCESS; conserva la suite compartida y ejecuta el nuevo caso en profile_continuation_test.ts.",
    "source_context": "A2 #6101 831d670a; corrección 32a2bae8; exclusivamente prueba.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50355415889/job/155343390930",
    "evidencia": "Deno real 5/5 PASS, segunda corrida contra harness_lifecycle_candidate.ts 4/5: 400 != 200; R50356089573 terminal SUCCESS."
  },
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "PROCESS_DEPENDENT",
    "lote_origen": "FRENTE-A2",
    "pr": "#6101",
    "codigo": "HARNESS-D07-EXACT-CLAIM-001",
    "patron": "Claim global no garantiza selección de ejecución exacta en reparación del dueño",
    "titulo": "Claim aditivo exacto evita colisiones del carril compartido",
    "descripcion": "Buena práctica demostrada en PG17: una reparación debe reclamar únicamente la fila de su ejecución y su orden, sin reemplazar el claim general ni afectar P5b.",
    "causa_raiz": "El claim general elige el primer item elegible de la cola por lane y owner; esa selección no garantiza que sea la ejecución de la orden que el runner va a revalidar.",
    "prevencion": "Usar contrato aditivo exacto vinculado a ejecución, dispatch, owner, pin, cursor, lease, repositorio y recibo; leer el allowed_paths vigente; reusar la misma fila ante reconsulta y conservar presupuesto.",
    "validacion": "R50356089741 job 155345685225 D07_EXACT_CLAIM_PG17 legacy_unchanged=1 grants=2 negatives=8 exact=1 idempotent=1 unrelated_preserved=1; sucesor verde, BLOCK canónico por agotamiento y plazo.",
    "source_context": "A2 #6101, práctica calificada aislada; no cobertura productiva ni activación.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50356089741/job/155345685225",
    "evidencia": "Marcadores D07_EXACT_CLAIM_PG17, D07_OWNER_SUCCESSOR_PG17, D07_OWNER_BUDGET_PG17, D07_OWNER_DEADLINE_PG17; PASE completo falló posteriormente por pin histórico, no por estos casos."
  },
  {
    "categoria": "GOVERNANCE",
    "severidad": "Medium",
    "lifecycle_phase": "IMPLEMENTATION",
    "consumer_role": [
      "GPT_NATIVE",
      "CLAUDE_NATIVE"
    ],
    "root_cause_family": "R5_EROSION_PROCESO",
    "detectability": "LOUD_EARLY",
    "lote_origen": "FRENTE-A2",
    "pr": "#6101",
    "codigo": "HARNESS-HISTORICAL-SOURCE-PIN-SUCCESSION-001",
    "patron": "test_tracking_subprocess_pre_admission rejects reviewed successor script SHA",
    "titulo": "Sucesión explícita de huella de fuente histórica",
    "descripcion": "PASE rechazó el fixture histórico después de añadir el puerto A2 porque la fuente completa cambió, aunque el receptor y los frames probados eran idénticos.",
    "causa_raiz": "La guarda histórica fija el SHA del script completo; una extensión legítima posterior al receptor modifica esa huella sin modificar los frames históricos.",
    "prevencion": "Conservar la huella histórica y añadir solo la del sucesor revisado, tras aplicar el parche original y comprobar las líneas exactas. Verificar negativa de fuente alterada; no sustituir la huella anterior ni relajar la guarda.",
    "validacion": "git apply --check del parche original PASS; SHA parche 55129fda659b74776b4f612ffa872d1fc6fa35db548aca94186a271d0d26d8a9; frames 2175/2220 exactos; huella de script d906ba36324bac05047d84467e6f5558774732f6e6b0e56b3259b79ef44b64dc; PASE R50356938884 job 155348646379 SUCCESS, LF_TRACKING_BOOTSTRAP_PASS.",
    "source_context": "A2 32a2bae8; corrección bdd96170; compatibilidad ensayada en checkout aislado.",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50356089741/job/155345685225",
    "evidencia": "test_tracking_subprocess_pre_admission falla línea 48; PG17 exact claim ya PASS. git apply --check y cotejo manual de líneas en fuente A2; se agrega solo SHA exacto y se mantiene histórico cedc50b6; PASE R50356938884 terminal SUCCESS."
  }
]$frontajson$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_front_a2_ekb_verified_findings_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_D07_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 -- Deterministic preflight before any write: complete packet and unique codes/patterns.
 IF jsonb_array_length(records)<>5 OR
   (SELECT count(DISTINCT r->>'codigo') FROM jsonb_array_elements(records) r)<>5 OR
   (SELECT count(DISTINCT r->>'patron') FROM jsonb_array_elements(records) r)<>5
 THEN RAISE EXCEPTION 'API_DATA_CONTRACT_D07_EKB_PROOF_REQUIRED' USING HINT='Reconcile the five verified findings with the original packet.'; END IF;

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
