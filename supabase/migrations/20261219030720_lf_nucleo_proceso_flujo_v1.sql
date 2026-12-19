-- D2: catálogo sin efectos. Las propuestas normativas entran después por Issue/OIDC.
BEGIN;
INSERT INTO plataforma.nucleo_nodos(codigo,padre,nivel,nota) VALUES
 ('PROCESO.B2B_CARGA','GLOBAL','AMBITO','Carga de lotes B2B del perfil de procesos.'),
 ('FLUJO.B2B_CARGA_VALIDACION','PROCESO.B2B_CARGA','MODULO','Validación de un intento de carga.');

INSERT INTO plataforma.nucleo_autoridades(codigo,tipo,descripcion,estado) VALUES
 ('DEC-LF-PROCESOS-D2','DECISION_DUENO','Dirección 2026-12-18 22:07 Lima, #6045. Salida de fallo y espera acotada.','VIGENTE');
INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES
 ('step_pending','boolean','ninguna','Resultado pendiente o productor indisponible para la misma ocurrencia.'),
 ('step_failed','boolean','ninguna','Fallo del paso o resultado sin acreditación del control.'),
 ('step_deadline_reached','boolean','ninguna','Se alcanzó el vencimiento fijo del intento.');
INSERT INTO plataforma.nucleo_familia_vocabulario(familia,hecho,origen) VALUES
 ('TIMEOUT_RETRY','step_failed','CURADO'),
 ('TIMEOUT_RETRY','step_pending','CURADO'),
 ('TIMEOUT_RETRY','step_deadline_reached','CURADO');
INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('TIMEOUT_RETRY_STEP_CORREGIR','MODULO.D06','Fallo, control no acreditado o plazo agotado.',
  'Devolver a corrección con la causa y revalidar desde el inicio en un nuevo intento.'),
 ('TIMEOUT_RETRY_STEP_ESPERAR','MODULO.D06','Resultado pendiente dentro del plazo.',
  'Reconsultar el mismo intento en next_at sin reiniciar el reloj.'),
 ('TIMEOUT_RETRY_STEP_RECUPERAR','MODULO.D06','Selección normativa indeterminada.',
  'Recuperar el contrato y el paquete del intento sin reiniciar el plazo.');

-- Un contrato por flujo y revisión. La referencia externa no es una FK local.
INSERT INTO plataforma.nucleo_contratos(puerta,version,funcion,descripcion,entrada,salida,estado)
VALUES ('FLUJO.B2B_CARGA_VALIDACION',1,'nucleo_flujo_paso_v1',
 'UPLOAD_BATCH · proyección de validación sin autorización de procesamiento.',
 $in$ {
   "entity_type":"UPLOAD_BATCH","state":"B2B_LOAD_VALIDANDO",
   "start":{"transition_code":"TR_LOAD_VALIDATE_START","from":"B2B_LOAD_ARCHIVO_CARGADO"},
   "deadline_seconds":300,"poll_seconds":15,
   "control":{"domain":"lf_ops","node":"BACKEND","rule":"M4C-C03","revision":1,
     "hash":"0bb2c1d0982be1036ceb24537e1bc57ca5b1df525e50107d5a981ff7dfaf2b67"},
   "keys":["prc_validacion_corregir","prc_validacion_esperar"],
   "event":{"selector_kind":"SHARED_EVENT_CONTRACT","lifecycle_stage":"DETERMINISTIC_VALIDATION","event_contract_ref":"LF_PROCESS_STEP_RESULT_V1","event_contract_sha256":"80ea59b04347df2ab0a88692b3e4ff123101d1a023d4bfef4616d6006b26f55d","domain":"plataforma","effect_scope":"PROCESS_STEP"}
 } $in$,
 $out$ {
   "CORREGIR":{"transition_code":"TR_LOAD_VALIDATE_FAIL","to":"B2B_LOAD_DEVUELTO_CORRECCION",
     "retry":["TR_LOAD_REUPLOAD","TR_LOAD_VALIDATE_START"]},
   "ESPERAR":{"to":"B2B_LOAD_VALIDANDO"},
   "SUCCESS":{"transition_code":"TR_LOAD_VALIDATE_OK","to":"B2B_LOAD_VALIDADO"}
 } $out$,'VIGENTE');

-- El perfil aporta el reloj, el intento persistido y los recibos ya acreditados.
-- Proyección en sombra de las claves del paso, nunca una autorización global.
CREATE FUNCTION plataforma.nucleo_flujo_paso_v1(
 p_flujo text, p_version integer, p_intento jsonb, p_recibo jsonb, p_ahora timestamptz
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER
SET search_path = pg_catalog, plataforma
AS $fn$
DECLARE
 c plataforma.nucleo_contratos%ROWTYPE;
 inicio timestamptz := (p_intento->>'started_at')::timestamptz;
 vence timestamptz;
 contexto jsonb;
 hechos jsonb;
 r record;
 paquete jsonb := p_intento->'package_manifest';
 paquete_digest text := p_intento->>'package_digest';
 evaluacion jsonb;
 refs jsonb := '[]';
 res text;
 efecto text;
 resultado_codigo text;
 accion text;
BEGIN
 SELECT * INTO STRICT c FROM plataforma.nucleo_contratos
 WHERE puerta=p_flujo AND version=p_version AND funcion='nucleo_flujo_paso_v1';
 vence := inicio + make_interval(secs => (c.entrada->>'deadline_seconds')::integer);
 contexto := ((c.entrada->'event') - 'selector_kind') || jsonb_build_object(
   'operation_code',p_intento->>'operation_code',
   'operation_revision_sha256',p_intento->>'operation_revision_sha256');

 -- Solo el resultado de este intento puede alimentar el paso.
 res := CASE
   WHEN p_recibo IS NULL THEN 'PENDING'
   WHEN p_recibo->'attempt' = p_intento AND nullif(btrim(p_recibo->>'receipt_ref'),'') IS NOT NULL
    THEN p_recibo->>'result' END;
 IF res='SUCCESS' AND NOT coalesce(
    p_recibo->'control' = c.entrada->'control'
    AND p_recibo->>'control_result'='COMPLIANT'
    AND nullif(btrim(p_recibo->>'control_receipt_ref'),'') IS NOT NULL,false)
 THEN res:='UNPROVEN'; END IF;
 IF inicio IS NULL OR p_ahora IS NULL OR p_ahora<inicio
    OR nullif(btrim(p_intento->>'subject_ref'),'') IS NULL
    OR nullif(btrim(p_intento->>'attempt_ref'),'') IS NULL
    OR p_intento->>'state' IS DISTINCT FROM c.entrada->>'state'
 THEN res:='INVALID_ATTEMPT'; END IF;
 hechos := jsonb_build_object(
   'step_pending',coalesce(res IN ('PENDING','UNAVAILABLE'),false),
   'step_failed',coalesce(res NOT IN ('SUCCESS','PENDING','UNAVAILABLE'),true),
   'step_deadline_reached',coalesce(p_ahora>=vence,true));

 -- El consumidor fija una sola vez el manifest CURRENT de la admisión. La relectura
 -- histórica verifica digest y versiones sin seleccionar otra vez tras deprecación.
 IF paquete->>'node_ref' IS DISTINCT FROM p_flujo OR
    paquete->>'at_utc' IS DISTINCT FROM to_char(inicio AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') OR
    paquete->'context' IS DISTINCT FROM contexto OR
    plataforma.nucleo_consumo_paquete_releer_v1(paquete,paquete_digest)->>'status'
      IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
 THEN efecto:='UNDETERMINED';
 ELSE
  FOR r IN
   SELECT nr.codigo AS regla,nr.clave,v.version,v.efecto,v.condicion,v.ficha,
          p.item AS pin,p.item->>'digest' AS digest
   FROM jsonb_array_elements(paquete->'rules') p(item)
   JOIN plataforma.nucleo_reglas nr ON nr.codigo=p.item->>'rule_code'
   JOIN plataforma.nucleo_regla_versiones v ON (v.regla,v.version)=(nr.codigo,(p.item->>'revision')::integer)
   WHERE (c.entrada->'keys') ? nr.clave AND v.estado='PUBLICADA'
   ORDER BY nr.clave,nr.codigo
  LOOP
   -- NOT_DUE en el manifest es compatible con proyectar la regla publicada en sombra.
   IF NOT coalesce(r.pin->>'applicability' IN ('SELECTED','NOT_DUE'),false) OR
      (plataforma.nucleo_aplicabilidad_grupos_v1(r.condicion,r.ficha->'aplicabilidad',contexto)
        #>> '{groups,0,disposition}') IS DISTINCT FROM 'APPLICABLE_DUE'
   THEN efecto:='UNDETERMINED'; EXIT; END IF;
   refs:=refs||jsonb_build_array(jsonb_build_object('rule',r.regla,'revision',r.version,
     'digest',r.digest,'node',r.ficha->>'alcance','mode',r.ficha->>'modo'));
   evaluacion:=plataforma.nucleo_evaluacion_historica_v1(r.regla,r.version,r.digest,
     r.pin->'parameter_refs',hechos);
   IF evaluacion->>'status' IS DISTINCT FROM 'HISTORICAL_EVALUATED'
   THEN efecto:='UNDETERMINED'; EXIT; END IF;
   IF evaluacion->'result'='true'::jsonb THEN
     IF efecto IS NOT NULL THEN efecto:='UNDETERMINED'; EXIT; END IF;
     efecto:=r.efecto;
     resultado_codigo:=r.ficha->>'codigo_resultado';
   END IF;
  END LOOP;
 END IF;
 IF jsonb_array_length(refs)<>jsonb_array_length(c.entrada->'keys') THEN
   efecto:='UNDETERMINED';
 ELSIF efecto IS NULL AND res='SUCCESS' AND p_ahora<vence THEN efecto:='SUCCESS';
 END IF;
 IF efecto IS NULL OR NOT (c.salida ? efecto) THEN
   efecto:='UNDETERMINED'; resultado_codigo:='TIMEOUT_RETRY_STEP_RECUPERAR';
 END IF;
 SELECT e.accion INTO accion FROM plataforma.nucleo_errores e WHERE e.codigo=resultado_codigo;
 RETURN jsonb_build_object('mode','SHADOW','effect_authority',false,'flow',p_flujo,
   'version',p_version,'attempt',p_intento,'rules',refs,'facts',hechos,
   'reason',CASE WHEN p_ahora>=vence THEN 'DEADLINE' ELSE coalesce(res,'UNBOUND_RECEIPT') END,
   'receipt_ref',p_recibo->>'receipt_ref','control_receipt_ref',p_recibo->>'control_receipt_ref',
   'deadline',vence,'next_at',CASE WHEN efecto='ESPERAR' THEN
      least(vence,p_ahora+make_interval(secs => (c.entrada->>'poll_seconds')::integer)) END,
   'effect',efecto,'transition',c.salida->efecto,'code',resultado_codigo,'action',accion);
END
$fn$;
REVOKE ALL ON FUNCTION plataforma.nucleo_flujo_paso_v1(text,integer,jsonb,jsonb,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
