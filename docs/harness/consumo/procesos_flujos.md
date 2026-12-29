# Procesos y flujos · contrato de consumo v1

**Consumidor** · Perfil de procesos del Frente A. **Estado** · Candidato D2 en sombra.
**Alcance** · El perfil conserva la operación, la evidencia autenticada, el reloj, los reintentos, los despachos y el registro de efectos.
El Núcleo aporta selección y cálculo. Esta interfaz interna solo proyecta el paso. No escribe en UPLOAD_BATCH.
[Acuerdo con A](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7859731199) · [Seguimiento](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7859872491) · [API normativa](reglas_como_datos.md).

## 1. Materializar un proceso

1. Buscar el contrato y los nodos vigentes. Para altas de catálogo usar la vía constructiva y Train. Registrar en `plataforma.nucleo_nodos` un `PROCESO.*` AMBITO hijo de GLOBAL y cada `FLUJO.*` MODULO hijo del proceso. Son códigos, se conservan los niveles actuales.
2. En `nucleo_contratos` fijar puerta = código del flujo, versión, función y los JSON de entrada y salida. Declarar origen, inicio, estado, claves normativas, referencia exacta del control externo, evento, plazo, intervalo de consulta y destinos por efecto. Reutilizar el proyector para pasos de validación con esta firma. Una revisión nueva conserva los pines anteriores y requiere probar compatibilidad antes del corte.
3. Reutilizar hechos, familia, vocabulario y errores. La puerta del error identifica al consumidor MODULO.D06. El ámbito de aplicación identifica el proceso. En la ficha, `alcance` y `modo` generan el vínculo `nucleo_aplicaciones(regla,nodo,modo)`. HEREDA alcanza descendientes, FIJA mantiene la clave superior y SOLO_AQUI queda en el nodo. Para una regla TRANSVERSAL usar GLOBAL o AMBITO. Para especializar en MODULO se necesita clase y ámbito admitidos por el catálogo. No cambiar la clase para eludir esa condición.
4. Tras el Train, abrir un Issue por acción con un único JSON y etiqueta `lf-profile-resume-governed`. Usar los cuerpos completos de [corrección](../../../sandbox/lf_contract_gate_test/nucleo_ci/d2_corregir.json) y [espera](../../../sandbox/lf_contract_gate_test/nucleo_ci/d2_esperar.json). Cada uno nace con `op=proponer`, versión esperada 0 y hash nulo. Actions OIDC → Edge → `public.lf_nucleo_rule_governed_v1` con G05. Exigir `CANDIDATA` y recuperar `receipt.version` y `receipt.package_sha256`. Reconciliar Issue, run, intento y recibo antes de reintentar.
5. En otro Issue, conservar schema y regla, sustituir expected_version y expected_hash por ese pin y usar `op=juzgar`. El procedimiento de juicio en el mismo contexto aporta payload según [§2.8](reglas_como_datos.md), con hash_evaluado del paquete, evidencia y rúbrica reales. Exigir JUICIO_REGISTRADO y PASS. DEVOLVER requiere revisión. Para `op=promover` usar el mismo pin y payload vacío. PENDIENTE_DECISION requiere la decisión competente de §2.9. Comprobar la promoción de ambas reglas, aplicación, fechas y plazo de sombra de 14 días. No copiar juicios de pruebas. Deprecar por la misma ruta conservando historia.
6. Leer el contrato, construir el contexto de evento de entrada (sin selector_kind, con operation_code y operation_revision_sha256 admitidos) y componer una sola vez `nucleo_consumo_paquete_v1(flujo, started_at, contexto)`. Exigir COMPOSED. Conservar manifest y digest exactos en `p_intento.package_manifest` y `p_intento.package_digest`, junto a los recibos en el registro del perfil. Reanudar con los mismos pines: el proyector usa `nucleo_consumo_paquete_releer_v1` y `nucleo_evaluacion_historica_v1`, sin volver a resolver CURRENT tras deprecación. Un intento nuevo compone otro paquete; un pin ausente, inválido o discordante no transiciona. Las claves del contrato identifican el subconjunto que se simula en sombra. El perfil mantiene la evaluación completa de las obligaciones exigibles y la autoridad de efecto por el carril normal. La proyección nunca habilita procesamiento, incluso después de los 14 días.

## 2. Firma y autoridad

```sql
plataforma.nucleo_flujo_paso_v1(
  p_flujo text, p_version integer, p_intento jsonb,
  p_recibo jsonb, p_ahora timestamptz
) returns jsonb
```

Función STABLE, SECURITY INVOKER, reservada al contexto interno autorizado de BD. Sin RPC pública, concesiones a clientes ni operación nueva. El perfil entrega su contrato al consumidor gobernado. No invocar desde Supabase RO. El registro de la interfaz por sí solo no instala el enlace de ejecución del perfil.

| Entrada | Contrato |
|---|---|
| p_flujo, p_version | Puerta exacta y revisión fijada. Para este caso FLUJO.B2B_CARGA_VALIDACION, 1. |
| p_intento | Identidad inmutable del checkpoint del perfil. subject_ref del lote, attempt_ref único, state de partida, started_at UTC persistido, operation_code y operation_revision_sha256 del contrato admitido, package_manifest NUCLEO_PACKAGE_MANIFEST_V1 y package_digest devueltos por la composición del mismo nodo, contexto y fecha de inicio. |
| p_recibo | SQL NULL mientras no hay respuesta. En otro caso, attempt idéntico al objeto anterior, receipt_ref y result SUCCESS, FAILED, PENDING o UNAVAILABLE. Para éxito, control exacto de entrada, control_result COMPLIANT y control_receipt_ref. |
| p_ahora | Hora UTC de servidor del evento. En reintento conservar started_at. El perfil verifica emisor, ocurrencia, vigencia y evidencia antes de proyectar. |

Contrato de evento compartido, SHA-256 sobre los bytes UTF-8 sin salto final de `LF_PROCESS_STEP_RESULT_V1|subject_ref,attempt_ref,started_at,observed_at,result,receipt_ref,control`. El selector se guarda en entrada.event. Los grupos usan la raíz de cada condición. Los hechos booleanos se derivan para el mismo intento. `step_failed` incluye fallo o evidencia discordante, `step_pending` incluye dependencia caída y `step_deadline_reached` compara el reloj con el vencimiento, incluida la igualdad.

| Salida | Lectura y acción |
|---|---|
| flow, version, attempt | Conservar en el checkpoint. La misma entrada y los mismos pines y reloj reproducen el resultado. |
| mode, effect_authority | SHADOW, false. No ejecutar efectos a partir de esta respuesta. |
| rules, facts | Por regla se devuelven rule, revision, digest del paquete, node y mode. Los hechos alimentan la condición del Núcleo. |
| reason, receipt_ref, control_receipt_ref | Causa y referencias observadas. Guardar también el recibo original. |
| effect, transition | SUCCESS proyecta validado. CORREGIR devuelve el lote a corrección. ESPERAR conserva el estado. transition contiene to, transition_code cuando cambia de estado y retry en corrección. |
| deadline, next_at | Instantes absolutos. En ESPERAR el perfil vuelve a consultar al mismo productor en next_at, aun sin respuesta, y despacha el tick de vencimiento. Para otros efectos next_at es nulo. |
| code, action | Catálogo TIMEOUT_RETRY_STEP_ESPERAR o TIMEOUT_RETRY_STEP_CORREGIR. Éxito devuelve nulos. UNDETERMINED + TIMEOUT_RETRY_STEP_RECUPERAR indica selección incompleta o ambigua, sin transición. Recuperar el paquete y escalar al carril de reparación si ya venció. |

## 3. Primer caso y reproducción en PG17

El contrato de UPLOAD_BATCH conserva TR_LOAD_VALIDATE_START desde B2B_LOAD_ARCHIVO_CARGADO. En B2B_LOAD_VALIDANDO propone 300 segundos por intento y consulta cada 15 segundos, limitada por el vencimiento. Son valores de diseño de la revisión en sombra. El fallo sale de inmediato por TR_LOAD_VALIDATE_FAIL. La corrección reutiliza TR_LOAD_REUPLOAD y TR_LOAD_VALIDATE_START con un intento nuevo. Un éxito tardío no revive el anterior.

El productor autorizado de lf_ops acredita M4C-C03 v1, BACKEND/HEREDA, con el hash de versión de entrada.control. La regla bloquea la conjunción de `m4c_intento_procesar_carga_b2b` y `m4c_validacion_seguridad_carga_incompleta`. Exigir evidencia de la validación satisfactoria del mismo intento además de conformidad del control. La ausencia de intento no acredita seguridad. No duplicar la regla en plataforma. El perfil debe acreditar los bindings reales antes de exigir efectos.

En el clon con ambas propuestas promovidas por la [prueba transaccional](../../../sandbox/lf_contract_gate_test/nucleo_ci/d2_flujo_pg17.sql), ejecutar antes del retiro sintético y del rollback para obtener las respuestas completas, incluidos hashes del clon.

```sql
WITH datos AS (
 SELECT puerta,version,entrada,entrada->'control' AS control,
   jsonb_build_object('subject_ref','lote-1','attempt_ref','intento-1',
     'state','B2B_LOAD_VALIDANDO','started_at',now(),
     'operation_code','PG17','operation_revision_sha256',repeat('a',64)) AS intento
 FROM plataforma.nucleo_contratos
 WHERE puerta='FLUJO.B2B_CARGA_VALIDACION' AND version=1
), paquete AS (
 SELECT datos.*, plataforma.nucleo_consumo_paquete_v1(puerta,(intento->>'started_at')::timestamptz,
   ((entrada->'event')-'selector_kind')||jsonb_build_object('operation_code',intento->>'operation_code',
     'operation_revision_sha256',intento->>'operation_revision_sha256')) AS pin
 FROM datos
), fijado AS (
 SELECT puerta,version,control,intento||jsonb_build_object('package_manifest',pin->'manifest','package_digest',pin->>'digest') AS intento
 FROM paquete WHERE pin->>'status'='COMPOSED'
)
SELECT resultado, plataforma.nucleo_flujo_paso_v1(puerta,version,intento,
  jsonb_build_object('attempt',intento,'receipt_ref','pg17://resultado',
    'result',resultado,'control',control,'control_result','COMPLIANT',
    'control_receipt_ref','pg17://control'),now()+interval '1 second')
FROM fijado CROSS JOIN (VALUES ('SUCCESS'),('FAILED')) t(resultado);
```

SUCCESS → TR_LOAD_VALIDATE_OK → B2B_LOAD_VALIDADO. FAILED → TIMEOUT_RETRY_STEP_CORREGIR → B2B_LOAD_DEVUELTO_CORRECCION.
El ensayo también cubre el umbral, productor caído, control bloqueado o ausente y recibo de otro intento. La prueba de relectura conserva el recibo idéntico tras deprecación gobernada, rechaza CURRENT incompleto y digest alterado. El rollback elimina las promociones y el retiro sintéticos. Para retirar la revisión, detener nuevas admisiones, conservar ejecuciones fijadas y recuperar la revisión previa por la ruta gobernada.

**Historial** · v1, 18/12/2026, Frente D2. Catálogo, reglas propuestas y proyección en sombra para el Frente A.

## Sesion nativa 6311

El RUN es de lectura y no concede autoridad de efecto. El cambio de #6314 se califica tras la integración por Train. Para revertir, restaurar en conjunto el binding, el adaptador y el pack de la revisión anterior.

1. Antes del paso 50, llamar a `scripts.lf_profile_native_context.from_checkpoint` con el cursor real y la selección admitida. Para MODULE pendiente, la consulta de admisión busca un único nodo del negocio en el Núcleo con el código y el ámbito del encargo. Devuelve `module_resolution`, referencias del módulo y su padre y cantidad efectiva de reglas. Si no es único se conserva el diagnóstico del resolvedor de producto. El alcance congelado permanece intacto.
2. En 50→60, `run_bound_validator` serializa el candidato una vez. El binding `inline_output` transmite por STDIN_JSON el candidato y su manifiesto con ejecución y SHA-256 del archivo. Para citar partes del resultado usar `inline://output#/process/as_is` u otra ruta existente. El dictamen y las propuestas propias no requieren una descarga externa. Una referencia interna no acredita autoridad de negocio ni ejecución de una simulación.
3. Sólo si el perfil cita fuentes en evidence_map, la sesión puede suministrar los lectores autorizados `read_artifact`, `read_step` y `read_blob` en source_readers. Reciben la ejecución y la URI exacta y devuelven bytes ya admitidos o None. Ausencia o alteración conserva EVIDENCE_SOURCE_UNRESOLVED para cada índice. Nunca tomar lectores del Issue. El manifiesto mantiene su límite de 24 000 bytes. En el host OIDC, el ejecutor arma `read_step` con `receipt_reader` solo a partir de los recibos de skills que el puente devolvió para esa misma ejecución (`late_skill_execution_receipts`). El recibo se cita como `supabase://public/lf_skill_invocation_v1/<skill_run_id>` y cada fuente comprobada por la skill con la dirección que figura en `sources`. El Issue y el RAW no aportan contenido. Una regla del núcleo citada como `supabase://saly.nucleo_regla_versiones/CODIGO@VERSION` (o `lf_ops`) la lee el servidor con `lf_profile_rule_sources_read_v1`, en cualquier perfil, con o sin skill y también por el carril privado. Exige la misma ejecución en curso, de solo lectura, y el mismo negocio. Devuelve estado y texto, no decide vigencia. Las demás citas externas siguen sin resolverse.
4. En 70 mantener CURRENT_CONTEXT_REVIEW con reviewer_is_producer=true y model_call_count=0. La revisión vigente admite esa procedencia. Comprobar los 12 puntos y el contrafactual. Registrar 80 únicamente tras dictamen sustentado.

### Evidencia y aprendizajes para EKB

Ejecución EXEC-PROFILE-GATE2-65B90140C481A7B6646432FE. Paso 50 RETURN_TO_ORCHESTRATOR con evidence_map vacío. Paso 60 PASS. El fallo material se manifestó en la revisión de #6311. Pendientes PRE_EKB_GATE, escritura y relectura por lf_write_pipeline_ekb_v1.

- Diferenciar las referencias del dictamen de las que cita el perfil. Vincular el contenido al SHA-256 de archivo 998b8ebe91a4088f0fcdf2667bd3930e9e211ac60668b41f517671d3f61e7c53 en el RUN original. El digest del candidato en el ledger empieza por 93ebaa89. No intercambiar las serializaciones. Probar alteración y evidencia ausente.
- El resolvedor de pantalla no aplica a MODULE. La lectura del Núcleo del negocio resolvió SALY, EMPRESAS y CARGA_MASIVA con dos referencias y cero reglas efectivas. Mantener separadas cobertura propuesta y exigibilidad.

Propuestas para decisión del dueño, sin cambios de negocio. Revisar la autorización vencida, la evidencia exigible para reconciliar, las plantillas dinámicas y la clasificación de colaboradores.

## Juicio de perfiles

Tras G05, el mismo contexto ejecuta el procedimiento V3 sobre los pasos 40, 50 y 60 de la ejecución. Entregar CURRENT_CONTEXT_REVIEW, PASS_REVIEWED_CURRENT_CONTEXT, reviewer_is_producer=true, producer_independence_proven=false y model_call_count=0. El adaptador comprueba los 12 criterios, fuentes, contrafactual y hashes del candidato y alcance. El servidor rechaza procedencia incompatible o evidencia alterada. Reconstruir el recibo desde el mismo RUN si devuelve BLOCKED.

El PASS produce efecto en el paso 70 y se lee en 80 como SAME_CONTEXT_NON_INDEPENDENT. No concede permisos adicionales de escritura ni promoción. El juicio de reglas usa CONTEXTO_ACTUAL, revisor_es_productor=true y llamadas_modelo=0.

En renovación, lf_profile_renewal_check_v1 devuelve review_receipt_id ligado a la revisión y al paso semantic_judge de la actualización. RECOVER_BOUND_SEMANTIC_JUDGE_STEP pide recuperar ese paso. lf_profile_renewal_scope_v1 comprueba la suite y la regresión. Para formalizar se mantienen el canario de revisión y la aprobación del dueño. La columna histórica independent_review_ref se conserva por compatibilidad.
