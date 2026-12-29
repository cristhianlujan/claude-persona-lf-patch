# D07c.3 — recepción de reparación normativa (candidato bloqueado)
<!-- indice: {"tarea": "Retomar un paso frenado", "seccion": "recuperación", "envio": "Issue sobre la misma ejecución, según el freno"} -->

**Versión:** v0.1 candidato · **Fecha:** 2026-12-17 Lima · **Origen:** Issue #6056, base 85cfaed3, #6055 publicado. **Consumidores:** D06 (recibo de transición), D07 (recuperación competente), transportista OIDC/PG17 (solo su propio carril).

## 1. Flujo y frontera de autoridad
1. El consumidor existente `harness_ci_dispatch_ticks(payload, headers, *, ...)` recibe la transición oficial de `harness_lifecycle_v1` por OIDC/Edge.
2. Solo `decision=REPAIR`, `d06_ci.decision=CORREGIR`, `repair.next_action=D07_CORRECT_SAME_CARRIER` activa `project_ci_repair_order(request, transition)`. El paquete, todas las acciones, fuente y recibos se conservan sin seleccionar por código. Un legacy sin reglas no invoca D07.
3. `consume_d06_ci_repair_order(admitted, request, transition, order)` solo puede invocarse desde un runtime que ya tenga un carrier admitido, su receiver SQL, init, consumer y adapter competentes; no es una API pública y no acepta esos objetos del Issue. Relee el recibo íntegro y el hash canónico de la transición y su CI, después invoca `admitted_external_recovery` si el adaptador puede derivar y verificar la evidencia real. El motor existente reserva y cobra el presupuesto acumulado; no hay contador nuevo.
4. Un resultado REVALIDATED exige el pin `native-external-result:*` y su readback, con revalidación terminal PASS y presupuesto existente. Solo entonces el tick reconsulta la transición oficial con la misma identidad y ocurrencia. Un resultado distinto no acredita cierre.

**Bloqueo real de esta revisión:** el único port material `admitted_external_recovery` exige BUILD_CANDIDATE, PG17 aislado, alcance NO_EFFECT y artefacto terminal. El consumidor OIDC productivo no dispone de ese contexto ni de un adaptador CI; el lector de GitHub/broker v2 solo lee. CI_STALLED y WAIT_EXPIRED pueden ser no terminales; no se fabricará un incidente terminal ni se trasladará un lease. P3b fija run_id, run_attempt y plazo, por lo que relanzar o cambiar HEAD necesita una sucesión gobernada con recibo y presupuesto heredado. El presupuesto agotado del motor produce BUDGET_EXHAUSTED, pero el cambio de decisión canónica a BLOCK/BLOQUEAR exige el puente productor/recorder aún no acreditado. Este candidato NO se publica ni afirma el lazo completo.

## 2. Firmas y permisos

| Función | Parámetros | Permisos / estado |
|---|---|---|
| project_ci_repair_order | request y transition (objetos JSON) | determinista, solo proyección; ninguna autoridad |
| consume_d06_ci_repair_order | admitted (runtime), request, transition, order | carrier PG17 ya admitido; no acceso directo a producción; candidato |
| harness_ci_dispatch_ticks | payload, headers, admitted_recovery (solo host), send/refresh/persist | OIDC existente; sin port compatible devuelve bloqueo de transporte no terminal |

El resultado de la proyección es un objeto con schema_version LF_D07_CI_REPAIR_ORDER_V1, execution_id, step_id, event, event_id, transition_receipt_sha256, ci_receipt_sha256, package_digest, run_id, source (kind, server_source, source_state, source_reason, source_verified, g05_verified, expected_subject, source_refs, read_failures), actions, validation_report, deadline y effect_authority=false. Los ejemplos exactos se emiten en `D07_CI_ORDER_PG17_CASE` al ejecutar el PG17; el fixture es rollback-only, no evidencia productiva.

| Código de transporte | Acción |
|---|---|
| API_DATA_CONTRACT_D07_CI_ORDER_INVALID | Recuperar recibo oficial y todos los FAIL de validation_report, sin aplicar reparación. |
| DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE | Acreditar el adaptador competente del mismo carrier y su presupuesto; no crear uno paralelo ni simular autoridad. |
| GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED | Releer el pin/recibo y productor del incidente, sin reiniciar presupuesto. |
| TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED | Consumir disposición gobernada de presupuesto; sin retry ni declaración de cierre. |
| FRESHNESS_INVALIDATION_D07_REPAIR_NOT_REVALIDATED | Recuperar checkpoint del motor existente y su siguiente acción. |
| TIMEOUT_RETRY_D07_CI_REVALIDATION_REPAIR_REQUIRED | Reconciliar el recibo de recuperación y sucesión de run/attempt; no repetir literalmente. |

Forma de respuesta de error (ejemplo contractual, no readback productivo): `{"outcome":"BLOCKED","code":"DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE","action":"Recover the existing admitted D07 carrier and its authoritative budget; do not infer repair from an OIDC transition receipt.","effect_authority":false,"terminal_response_allowed":false,"next_action":"RECOVER_AUTHORIZED_CONTINUATION","repair_order":"<objeto íntegro descrito arriba>","ci_tick_receipts":[],"d07_readbacks":[]}`. La orden no es un recibo D07. Los códigos de la frontera son candidatos de transporte; su homologación en Núcleo y la salida canónica BLOQUEAR quedan pendientes antes de activar. Sin tablas, sin DDL, sin modificación de #6055, sin workflow, sin publicación.

## 3. Aceptación restante
Acreditar el port operativo y autoridad de acciones (incluido relanzamiento, no solo lectura), el linaje del nuevo run/attempt sin reset, el recibo D07 durable y retorno oficial a D06 para las cuatro causas, el bloqueo canónico por presupuesto agotado y no regresión. No promover reglas ni llamar a API pagada. `dec:espera` hasta verificar esos puntos.

## 4. Readback real de la proyección (PG17 aislado)

HEAD `83bd53f799411f075cb94a519d946ee6b9cfb240`, PASE job [154238548098](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50033937697/job/154238548098). 5/5 proyecciones, 17/17 P3b, 5/5 ticks. El siguiente ejemplo es la respuesta completa de `project_ci_repair_order` para el fallo de job, con reglas/receipts de fixture, no un recibo de reparación D07:

```json
{
  "schema_version": "LF_D07_CI_REPAIR_ORDER_V1",
  "execution_id": "ZZT-P3B",
  "step_id": "repair",
  "event": "ENTER",
  "event_id": "lf-harness://transition/38b12302-42d7-446a-81f8-5e4109eed0fb",
  "transition_receipt_sha256": "4b71f9ed8cc0e0b29526beede9e92a184aa7976b46f253ad8f9bd21b4af5c2c3",
  "ci_receipt_sha256": "fb719683624aae5e6238f54c493fb8328d155c81a88745749b6dcd7cc14f80f4",
  "package_digest": "8be2a47faf3ffe6536a96e076d686676d77f64efff45a3434bb64fa53067a52b",
  "run_id": "9001",
  "source": {
    "kind": "CALLER_EVIDENCE",
    "server_source": "SERVER_GITHUB_PUBLIC",
    "source_state": "VERIFIED",
    "source_reason": "CI_PASE_REJECTED",
    "source_verified": true,
    "g05_verified": true,
    "expected_subject": {
      "pr": 37,
      "run_id": "9001",
      "head_sha": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      "check_name": "PASE",
      "repository": "fixture/repo",
      "run_attempt": 1,
      "workflow_ref": ".github/workflows/pase.yml"
    },
    "source_refs": [],
    "read_failures": []
  },
  "actions": [
    {
      "code": "TESTING_OBLIGATIONS_CI_REJECTED",
      "action": "Aplicar todas las correcciones del validation_report de PASE y volver a empujar, sin repetir el juicio del PR ni cerrar el turno.",
      "digest": "24c3953b008cfe7a6649f067a1bff003b31a73595987bdf24aacdd267f3306da",
      "effect": "CORREGIR",
      "result": "MATCH",
      "revision": 1,
      "rule_code": "ENF_CI_REJECTED",
      "applicability": "DUE"
    },
    {
      "code": "SHAPE_FAIL",
      "action": "Correct shape",
      "domain": "G05"
    },
    {
      "code": "TEST_FAIL",
      "action": "Correct test",
      "domain": "PG17"
    },
    {
      "code": "TESTING_OBLIGATIONS_CI_JOB_FAILED",
      "action": "Diagnosticar y corregir el job exacto por D07.",
      "domain": "github_actions",
      "job_id": 42,
      "job_name": "fixture-ci",
      "conclusion": "failure"
    }
  ],
  "validation_report": {
    "verdict": "FAIL",
    "failures": [
      {
        "code": "SHAPE_FAIL",
        "action": "Correct shape",
        "domain": "G05"
      },
      {
        "code": "TEST_FAIL",
        "action": "Correct test",
        "domain": "PG17"
      },
      {
        "code": "TESTING_OBLIGATIONS_CI_JOB_FAILED",
        "action": "Diagnosticar y corregir el job exacto por D07.",
        "domain": "github_actions",
        "job_id": 42,
        "job_name": "fixture-ci",
        "conclusion": "failure"
      }
    ],
    "failure_count": 3
  },
  "deadline": "2026-12-17T10:45:05.600165+00:00",
  "effect_authority": false
}
```

El caso sin regla exigible retorna `null` (no se invoca D07). Se acreditó regresión D07 existente en PG17 con material repair y cadena 1/3 → 2/3, no un actuator productivo. Los primeros intentos de receptor terminaron antes de admisión por `NATIVE_STEP_CONFIG_INVALID` (criterio >100 caracteres); el mandato se ajusta sin modificar alcance ni trasladar juicio/lease/presupuesto.

## 5. Recuperación del carrier y aprendizaje (checkpoint no terminal)

PASE 50047285870 SUCCESS: P3b 17/17, proyección D07 5/5, ticks 5/5, Núcleo 17/17. El receptor 50047285673/job 154284477007 falló nuevamente antes de admisión por NATIVE_SOURCE_WORKTREE_MISMATCH; no se observó CLAIM ni consumo. El clasificador histórico corregido en 1617e079 reconoce exclusivamente la traza exacta de esa guarda antes de admisión. La configuración de evidencia del PR pasa a fijar el parche inmutable del transporte y sus pruebas; el diff exacto del script sigue siendo objeto de revisión. No se altera la guarda ni el workflow. La nueva calificación debe demostrar readback histórico y consumo; no transferir aprobaciones ni reiniciar presupuesto.

Criterios EKB autorizados (comentario 7804853146): consultar código/patrón/familia causal y registrar resultados y aplicabilidad antes de reparar; preparar y persistir aprendizaje verificado por la ruta competente existente con deduplicación/readback; probar reincidencia. ARTIFACT_CARRIER_SCOPE_UNATTESTED tiene reparación acreditada en #6055; NATIVE_SOURCE_WORKTREE_MISMATCH tiene causa acreditada, reparación pendiente hasta nueva evidencia. La persistencia EKB y el adaptador productivo siguen sin acreditar. No publicar.

### Continuación del mandato nativo
Run 50049439948: cuatro preadmisiones históricas verificadas, admisión y CLAIM emitido, sin respuesta dentro de ventana; archivo de recuperación 17116456524, sin intentos de reparación cargados. Se solicita sucesión exacta del mismo mandato por nuevo HEAD, con lectura del archivo anterior y nuevo CLAIM; no reutilizar oferta vencida. Sin publicación ni cambio de alcance.

Run 50053149716: CLAIM aceptado, EVALUATE emitido y no consumido dentro de ventana. Archivo de recuperación 17117856579 disponible. Se solicita sucesión del mismo mandato con readback del presupuesto acumulado, nuevo CLAIM y EVALUATE, sin reutilizar contratos vencidos ni transferir juicio. No publicar.

## 6. Consulta y recuperación antes de la admisión

El receptor histórico verifica el job terminal, el código de la revisión y la traza antes de llamar a `observe_bootstrap_failure(receiver, run, job, logs)`. El receptor aporta el repositorio y los metadatos autenticados. El argumento `logs` contiene los bytes originales. Un HEAD, run o intento incompatible produce `ARTIFACT_CARRIER_SCOPE_UNATTESTED`. El observador entrega a `receive_external_incident` la referencia del job y el hash del log. Su resultado `NEEDS_MORE_EVIDENCE` no autoriza reserva, reparación ni cierre. La cancelación sin asignación sigue su ruta previa.

Ejemplo real de lectura local del [job 154240505323](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50034505444/job/154240505323) en e13d3153, intento 1. El hash del log `fa130e2ba6f2fc16aaf37e67bf3d14cade802b179089ffb36aa818b08f2af27e` coincide con el del [receptor 154319417250](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50057500851/job/154319417250). D07 devolvió `error_sha256=09207ce25932a3869aba98f01321d1bab9ea9c89d6a825b160f76234a735c5af` y `authority_verified=false`.

Para una orden oficial, el adaptador de confianza debe derivar `observations` con `d06_repair_order`, `head_sha`, `run_id`, `run_attempt`, `job_id`, `conclusion`, `error_code` y `root_cause_family`. El motor comprueba el cursor, sujeto y evidencia antes de reservar. Puede volver a vincular una observación del mismo HEAD solo con admisión y verificación terminal. El receptor de historial por sí solo carece de esas facultades.

### Consulta de conocimiento

`lookup_ci_knowledge(receiver, execution_id, step_id, codes, family)` lee la vista `public.lf_error_knowledge` del receptor SQL aislado. Requiere SELECT y acceso a la función de hash del mismo catálogo. Usa parámetros de psql. Para un intento registrado, la guía oficial sigue disponible por `public.lf_harness_recovery_plan_v1(text)` con service_role. La función privada de guía no está expuesta al cliente.

| Resultado | Tratamiento |
|---|---|
| NO_MATCH | Consulta válida sin filas activas con fuente. |
| MATCHES | Devuelve código, motivo de coincidencia, fuente y hash. Una familia común es insuficiente. Para código o patrón se exige `adapter.evaluate_knowledge(incident, hit)` con booleano `applicable` y texto `reason`. |
| API_DATA_CONTRACT_D07_CI_DIAGNOSTICS_REQUIRED | Falta familia o lista válida de diagnósticos. |
| DEPENDENCIES_D07_EKB_LOOKUP_FAILED | Lectura o estructura inválida. Detener antes de reservar. |
| GOVERNANCE_APPROVAL_D07_EKB_APPLICABILITY_REQUIRED | Falta evaluación del adaptador. No aplicar la solución. |

El campo `ekb` del resultado contiene consulta, hash, hallazgos y vínculo al error y transición. El pin conserva `ekb_sha256` y el consumidor lo vuelve a verificar. Una reconsulta de D06 con identidad de ocurrencia o sujeto distintos devuelve `CI_TICK_SUBJECT_CHANGED`. La sucesión requiere autorización explícita del productor.

### Enforcement

| Contrato | Decisión D06 | Acción | Resultado | Recibo | Siguiente contrato |
|---|---|---|---|---|---|
| P3b en PG17 desechable | CORREGIR | Proyectar orden | 17/17 transiciones, 5/5 órdenes y 5/5 ticks | transición de prueba f4ded05d768de0e61a7f248c97a99d126712923d096278aa6523982729e95d97, rollback | Verificar recepción con el mismo carrier |
| review_d07c3_order_boundary en a6d70b94 | ADMIT ALLOW_WITH_UNDETERMINED | CLAIM y EVALUATE | 1 consumido, cierre local | [#6056](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6056#issuecomment-7806814986) | RECOVER_CANONICAL_PARENT_CONTRACT |

### Recuperación

| Error | Causa | Consulta EKB | Reparación | Presupuesto usado | Revalidación | Aprendizaje | Retorno a D06 |
|---|---|---|---|---|---|---|---|
| NATIVE_SOURCE_WORKTREE_MISMATCH | Transporte mutado antes de leer bytes | Sin exactos, permisos de worktree no aplican | Fijar parche inmutable y revisar diff | 0 local y 0 heredado en 50057500851 | Cuatro preadmisiones y tres archivos verificados, operación local completada | Semilla de transporte en PG17 | Pendiente de CORREGIR real |
| ARTIFACT_CARRIER_SCOPE_UNATTESTED | Archivo admitido de uso cero con configuración irrecuperable | Sin exactos | Corrección de configuración con archivo y pin | 0 local y 0 heredado en #6055 | 50019234635, eb8fbdcd55dadea1d07d36976e196af0cba42641d7c3ca034caa8ed78dc5adf7 | Semilla histórica en PG17 | Sin transferencia de aceptación |
| FileNotFoundError en 154319413227 | Migración SALY P5 ausente | Fuera de alcance | Ninguna | Sin cargo D07 | Rojo en a6d70b94 | Ninguno | Sin orden aplicable |

La prueba local del escritor `public.lf_write_pipeline_ekb_v1(text,jsonb,text)` usó su fuente SQL en PG17 desechable. Rechazó la operación sin PRE_EKB_GATE. Con contratos de prueba, la consulta por código y fuente evitó repetir la misma entrega de cada semilla y recuperó ambas con frecuencia 1. La promoción requiere el hijo autorizado ACT-0057 y readback oficial. El flujo operativo sigue en CANDIDATE_ONLY. El adaptador CI, el catálogo EKB del carrier y el enlace del recorder al padre siguen pendientes de calificación.

## 7. Calificación con reglas exigibles y escritura EKB

Esta sección actualiza los checkpoints de las secciones anteriores. La ejecución nativa normal con cero reglas seleccionadas devuelve LEGACY. Para comprobar la rama exigible, PASE usa `d07_return_pg17.qualify(container, root, psql)` desde el ensayo P3b. El clon de PG17 se destruye junto con el contenedor. El catálogo de admisión nativa se aísla del catálogo del Núcleo. Se usa la admisión real de la prueba BUILD_CANDIDATE. No se crea un padre para conseguir una decisión.

El helper P3b publica ENF_CI_PENDING, ENF_CI_STALLED y ENF_CI_REJECTED con plazo cero exclusivamente en el clon. En P2c, cada propuesta usa `LF_NUCLEO_RULE_REQUEST_V1`, `op=proponer`, `origen.proponente=GPT`, `ETAPA.ADMISION`, `HEREDA` y `plazo_dias=14`. La ruta Issue/OIDC usa `lf_nucleo_rule_governed_v1`. Solo una publicación autorizada inicia el plazo.

| Contrato | Decisión D06 | Acción | Resultado | Recibo del ensayo PG17 | Siguiente contrato |
|---|---|---|---|---|---|
| ENTER, repair_external | REPAIR, CORREGIR | Entregar el fallo de la declaración SQL a D07 | ENF_CI_REJECTED exigible | 406656f7809d1c34df35d67008f12cbbd7ba83c95cdf10c0aa8cd975ef8d0625 | Revalidar el archivo corregido |
| Ocurrencia 5c300af4-b1ce-4e36-9173-1a9232ac5ba7 | ALLOW_WITH_UNDETERMINED | Reconsulta automática por el mismo tick | REUSED, SAME_EXECUTION, oferta original conservada | d9fd273ee2c7b44b06d95ec4a7bd44390815718ddecef18161a83371f2422e0f | Continúa el cursor admitido |

| Error | Causa | Consulta EKB | Reparación | Presupuesto | Revalidación | Aprendizaje | Retorno a D06 |
|---|---|---|---|---|---|---|---|
| TESTING_OBLIGATIONS_CI_JOB_FAILED | Falta required_component en el archivo de prueba | NO_MATCH por código y familia | SQLAdapter existente escribe el campo y relee el archivo | 1 de 3, luego 2 de 3 en la regresión de no progreso | PASS del gate SQL, pin 2089fdb8840ad01383c1a4f79528d9ad3be6f896089d18908fde294bfe460682 | PROPOSE_GOVERNED_LEARNING | Segunda transición con el mismo event_id |

Los IDs del ejemplo son efímeros. Cada ensayo emite `D07_PG17_RETURN` con los tres recibos. El proveedor CI es una entrada de prueba derivada del gate SQL. Un job de GitHub ya terminado no cambia de conclusión. Este ensayo valida la reconsulta del mismo sujeto y no autoriza sustitución de run o intento.

### Escritura interna

`persistD07Learning(config, fetchFn, resolve)` utiliza el cliente RPC existente del Edge. Solo se invoca desde servidor. El resolvedor del pipeline entrega la identidad de ejecución autorizada, el digest del pin releído, su contenido y la propuesta aprobada. Ni el Issue ni sus hechos pueden aportar estos argumentos. La preparación del Learning Engine no es una aprobación. La operación pública de transición conserva sus permisos. El despliegue y la conexión a un resolvedor operativo de pines quedan fuera de la calificación local.

`writeD07Learning(rpc, {resolve, read})` verifica reparación terminal, cambio de artefacto, registro de consulta EKB y propuesta. Consulta código y patrón, añade el identificador de ocurrencia a la evidencia, usa `public.lf_write_pipeline_ekb_v1(p_operation_code, p_error, p_execution_id)` con ESCRITURA_BASE_CONOCIMIENTO_LF y exige una segunda lectura. Devuelve RECORDED con event_id o ALREADY_RECORDED al releer la misma entrega. Rechaza prueba incompleta, conflicto causal, error de lectura, rechazo del escritor y falta de readback. El dueño de la ejecución debe serializar entregas concurrentes de la misma ocurrencia.

La única migración de semillas valida identidad y autoridad del Train, conserva los patrones originales y normaliza sus códigos con guiones. Toma el bloqueo transaccional del escritor y rechaza conflictos de causa o patrón. El ensayo ejecuta la fuente del escritor, prueba el rechazo sin PRE_EKB_GATE, aplica dos veces la migración y exige dos eventos, frecuencia uno y recuperación por ambos patrones. `D07_EKB_PG17` registra el resultado. El readback de producción sigue pendiente del Train.

## 8. Continuación por dependencia caída y retorno de CI

La reconsulta de una ocurrencia ya registrada conserva el deadline y hace como máximo una recuperación adicional del transporte autenticado, dentro de ese plazo. Si la lectura vuelve a fallar, `HARNESS_CI_RECOVERY_CHECKPOINT` conserva orden, ocurrencia, recibos, readbacks D07 y acción; un timeout inicial sin ocurrencia no se reintenta a ciegas. Tras REVALIDATED, un retorno favorable exige un recibo nuevo, G05 y TERMINAL_PASS del sujeto exacto. El código FRESHNESS_INVALIDATION_D07_CI_RETURN_UNVERIFIED conserva la evidencia y deriva la reconciliación del carrier. El catálogo de códigos se prepara en la misma migración de semillas, no instala reglas ENF_CI_* ni modifica la guardia de fuente.

La prueba de transporte usa el tick existente con dependencia caída y reconsulta en el plazo fijado; no representa activación del port OIDC ni sucesión entre intentos de GitHub. Estos dos puntos y el escritor de aprendizaje conectado al pipeline siguen como fronteras no acreditadas.

## 9. Referencia API: frontera OIDC, ciclo de vida y disposiciones

**Revisión del documento:** v0.2 candidata · 2026-12-17 · PR #6058. D06 produce el recibo, Edge valida la identidad OIDC, el runner propietario consume la orden y D07 conserva su autoridad de admisión. Todas las fechas usan ISO-8601 con offset; los ejemplos PG17 son aislados. No se modifica el recibo SQL ni la guarda de fuente.

| Interfaz | Firma / entrada | Salida / efectos | Permisos y ciclo |
|---|---|---|---|
| Transición | `public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb) RETURNS jsonb`; ejecución, cursor, evento, ocurrencia, hechos, referencias | Recibo D06 con decisión, d06_ci, hash y ocurrencia. Escribe recorder existente; reconsulta misma ocurrencia | service_role mediante OIDC; v1 publicado #6055 |
| Plan existente | `public.lf_harness_recovery_plan_v1(p_execution_id text) RETURNS jsonb` | PLAN/estado, cursor, guía de fallo del intento registrado. Solo lectura; no reserva presupuesto ni concede reparación | service_role; vigente. `failure_guidance.repair_authorized=false` |
| Transporte | `handleHarnessLifecycle(body,rpc,identity,respond,ci?)` | HTTP 200 conserva result íntegro; solo CORREGIR añade recovery_handoff. No envía objetos de runtime ni material crudo | OIDC autenticado; candidato #6058, no nueva acción |
| Consumidor | `harness_ci_dispatch_ticks(payload,headers,*,send,now,sleep,refresh,persist,admitted_recovery)` | Reconsulta exacta; devuelve (HTTP, respuesta); conserva recibos en checkpoint. No escribe decisión normativa | runner propietario; dependencias opcionales inyectadas únicamente por host, no por Issue |
| Recuperación | `consume_d06_ci_repair_order(admitted,request,transition,order)` → `admitted_external_recovery(receiver,eid,init,consumer,incident,adapter,prior_child=None)` | Estado, presupuesto y EKB; REVALIDATED requiere pin, artefacto y revalidación. Reserva/recibo en ledger y pines existentes | Solo BUILD_CANDIDATE admitido PG17/no-effect. No equivale a service_role/OIDC |
| Aprendizaje | `public.lf_write_pipeline_ekb_v1(p_operation_code text,p_error jsonb,p_execution_id text)` | Evento y readback EKB existente, deduplicación por ocurrencia | service_role + ejecución gobernada PRE_EKB_GATE; semillas por Train |

### Respuesta de transporte y parámetros

Entrada existente: `{"action":"harness_lifecycle_v1","op":"transition_decide","execution_id":"EXEC-D07","step_id":"intake","event":"ENTER","ci_run_id":"9001"}`. Los parámetros obligatorios de transición son execution_id/step_id/event; event_id se obtiene del recorder, ci_run_id es identificador opaco; facts y evidence_refs son opcionales y nunca pueden declarar admitted_recovery, recovery_handoff ni observación CI autenticada. Los ejemplos de la §4 y §7 son los recibos reales aislados de la transición y del retorno. `recovery_handoff` es una extensión de transporte, no un recibo ni un esquema G05 nuevo. Su ejemplo completo de campo (fixture Deno):

```json
{"state":"NOT_ADMITTED","code":"DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE","action":"Recover the competent same-carrier port and authoritative accumulated budget; do not transfer admission.","execution_id":"EXEC-D07","step_id":"intake","event_id":"lf-harness://transition/d07","run_id":"9001","transition_receipt_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","ci_receipt_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","deadline":"2026-12-17T18:00:00Z","plan_state":"SAME_CURSOR_READ_ONLY","budget":null,"ekb_state":"CURRENT_STEP_GUIDANCE_ONLY","effect_authority":false}
```

| Campos | Tipo / obligatoriedad | Semántica |
|---|---|---|
| state, code, action | string, obligatorios | NOT_ADMITTED y acción de recuperación de autoridad, nunca PASS |
| execution_id, step_id, event_id, run_id | string, obligatorios | Identidad exacta del recorder; no sustituir el run |
| transition_receipt_sha256, ci_receipt_sha256 | hash hexadecimal, obligatorios | Enlace al result inalterado |
| deadline | timestamp ISO, obligatorio | Plazo fijado por D06, no se extiende |
| plan_state | enum, obligatorio | SAME_CURSOR_READ_ONLY, NOT_ELIGIBLE o UNAVAILABLE |
| budget | null, obligatorio | No acreditado por el plan: no equivale a cero ni presupuesto nuevo |
| ekb_state | enum, obligatorio | CURRENT_STEP_GUIDANCE_ONLY o NOT_ATTESTED; no equivale a consulta del incidente por código/familia |
| effect_authority | false, obligatorio | Ninguna autoridad transferida |

Errores: GOVERNANCE_APPROVAL_D07_ADMITTED_RECOVERY_UNVERIFIED rechaza JSON de admisión o enlace discordante; DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE conserva la orden y exige el port competente; TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED conserva el readback de presupuesto y detiene el intento; CI_TRANSITION_TRANSPORT_UNAVAILABLE conserva recibos y acción. En los bloqueos del runner se declara decision=BLOCK, decision_authority=TRANSPORT_ONLY y canonical_block_attested=false cuando corresponde; no es una transición BLOQUEAR persistida. En LEGACY no se agrega handoff ni consulta de plan.

### Procedimiento y ciclo de vida (punto 5)

1. D06 usa la revisión vigente del Núcleo, G05 antes de evaluar; el paquete vacío conserva LEGACY.
2. Con orden CORREGIR el Edge devuelve el recibo y el estado de admisión verificable; el plan de recuperación existente no reemplaza la reserva del motor. El runner relee el mismo evento una vez al plazo si el port no está admitido; conserva el presupuesto desconocido y bloquea el transporte sin simular cierre canónico.
3. Un port real ya admitido consulta EKB por código/familia, reserva en el ledger y ejecuta bajo sus límites. Revalidación y pin preceden el retorno a D06. Aprendizaje se prepara y el escritor autorizado persiste tras juicio/readback. No se confunde propuesta con aprobación.
4. El candidato permanece `dec:espera` hasta acreditar port productivo compatible y disposición canónica del presupuesto, sucesión run/attempt y conexión del escritor. P2c (sombra 14 días) es independiente; las semillas y activación requieren Train autorizado. Compatibilidad: no se cambia el result de transición ni la ruta legacy; la revisión anterior sigue vigente. Retiro de un candidato no activo consiste en no promocionarlo; sucesión/retirada de una revisión activa requiere el registro de componentes y reconciliación de consumidores L09, que no están acreditados en este PR.

Historial: v0.1 #6058: orden, PG17, semillas y retorno aislados. v0.2 #6058: frontera explícita y reconsulta acotada sin transferencia de autoridad. La falta de un actuator compatible y una disposición normativa BLOQUEAR sigue siendo un bloqueo de implementación, no un readback futuro.

## 10. Orden de corrección al carril dueño (v0.3 candidata)

La escritura de código corresponde al dueño de la ejecución, no a D07. La transición oficial llama al helper privado `lf_d07_ci_owner_order_v1(text,text,jsonb,jsonb,timestamptz)` después de G05 y del gate legacy. Registra `d07_recovery` dentro del material sellado del recibo. Usa el pin OWNER_LANE, cursor, admisión y fila existente de `private.lf_harness_dispatch_v1`; sin autoridad de efecto. El claim existente incluye `repair_order` y `repair_order_receipt_sha256` solo para el dueño exacto. `lf_harness_dispatch_enqueue_v1` no reencola un BLOCK registrado ni duplica una reserva D07. No hay nuevo endpoint, worker ni tabla.

Parámetros: ejecución, paso, ocurrencia original, recibo CI calculado por D06 y tiempo de DB. Salida `LF_D07_OWNER_REPAIR_ORDER_V1`: state (DISPATCHED/DEFERRED/BLOCKED/CI_REVALIDATED), code/action, carrier (ejecución/paso/evento/carril/dueño/pin/dispatch), source (sujeto y fuentes G05), actions (todas), ekb (consulta, digest y referencias), budget (max_attempts, attempts_used, remaining), deadline y transport_deadline, package_digest, effect_authority=false. Los intentos se acumulan en recibos verificados de la misma ejecución, con límite como dato del Núcleo. Una reserva existente no consume otro intento. El plazo de entrega CI no se reescribe; el de reparación se deriva de la política vigente de cola. Agotamiento produce decision=BLOCK y d06_ci.decision=BLOQUEAR con hash del paquete y acción en la transición oficial; el transporte no inventa ese recibo.

Flujo: REPAIR → D07 consulta EKB código/familia → orden persistida/cola existente → claim del dueño → corrección autorizada por el dueño → CI independiente → retorno al recorder. **Pendiente de acreditación en este lote:** sucesión de un nuevo HEAD/run después del push (el pin P3b no se modifica aún), vencimiento autónomo por tick de orden no consumida y escritor de aprendizaje conectado. La revalidación de un mismo sujeto no demuestra sucesión ni reparación material. La salida no concede aprobación, publicación ni efectos. El candidato sigue dec:espera.

### Revalidación del carril dueño (D07c.3 candidato)

La orden sellada se obtiene por `dispatch_claim` del mismo carril y dueño. El dueño corrige y hace push únicamente en `allowed_paths` del contrato activo, luego reconsulta `transition_decide` con el mismo `event_id` y el nuevo `ci_run_id`. El lector existente verifica el nuevo run/PR, la relación `ahead` con el HEAD de la orden, el diff permitido y los jobs; G05 y el recorder verifican el sujeto antes de evaluar el paquete. Una corrida fallida sucesora consume el presupuesto acumulado, no lo reinicia; un verde verificado cierra el despacho. El barrido existente reconsulta órdenes vencidas mediante el recorder y conserva el BLOCK sellado, sin fingir prueba GitHub. La prueba PG17 es aislada; publicación y persistencia real dependen del Train.

El fallback ante un fallo de transporte conserva un checkpoint recuperable sin campo `decision` ni autoridad de bloqueo. Solo `result.decision` del recorder oficial puede declarar `BLOCK`. La regresión PG17 en `20d22906` acreditó orden, sucesor verde, presupuesto y plazo; el caso de pérdida de transporte no inventa un recibo.

### A2 · Puerto nativo exacto (candidato; producción no activada)

- **RPC aditiva:** `public.lf_harness_dispatch_claim_exact_v1(text,bigint,text,text,text,text) → jsonb`: ejecución, dispatch_id, lane, owner, hash de la transición sellada, repositorio verificado por OIDC. Solo service_role; no cambia `lf_harness_dispatch_claim_v1` ni P5b. Reutiliza cola, pin OWNER_LANE, cursor y control de lease. Bloquea lease vigente incluso del mismo dueño, no adquiere lease de escritura para corrección de fuente; cualquier efecto de operación conserva el requisito de lease/fence original.
- **Respuesta:** `LF_D07_EXACT_CLAIM_V1` CLAIMED, exacto dispatch/owner/lane, orden y hash, timestamp persistido, resume con event_id y run anterior. Idempotente en la misma fila; no renueva el deadline ni incrementa presupuesto. BLOCKED con código y acción para cada rechazo; entradas inválidas acumulan todos los dominios.
- **Transporte interno:** `harness_lifecycle_v1/dispatch_claim_exact` solo mediante OIDC verificado. El runner instancia `NativeOwnerRepairPort` localmente y lo pasa como admitted_recovery a los ticks. No acepta puertos serializados ni expone un claim abierto en el parser del Issue.
- **Vuelta a D06:** se entrega `owning_chat_continuation` al carril nativo ya admitido, con la orden, acciones, fuente, EKB, presupuesto, deadline y solicitud LF_HARNESS_LIFECYCLE_REQUEST_V1 del mismo evento. El dueño materializa el cambio real dentro de allowed_paths y reingresa por la etiqueta existente lf-profile-resume-governed con el nuevo ci_run_id opaco. El lector existente compara el nuevo HEAD y sus jobs; G05 precede la evaluación; solo CI_REVALIDATED con nuevo recibo oficial TERMINAL_PASS acredita el retorno. Si no hay material nuevo, no declarar éxito.
- **Vencimiento/caída:** una reconsulta exacta de transporte para busy/lectura incierta dentro del plazo, nunca otro dispatch; checkpoint con la orden y presupuesto. El barrido de deadline existente cierra canónicamente la orden vencida. Lease activo, identidad o alcance divergente no permiten efectos.
- **Pruebas:** PG17 con cola existente, lease vivo, identidad, hash y repositorio divergentes, otra fila no consumida, idempotencia, sucesor verde, agotamiento y vencimiento. Transporte Python/Deno de claim exacto y retorno. P5b y D07c.1/2 quedan fuera; no se requiere su delta sandbox para este puerto. La entrega al dueño no genera código ni prueba por sí sola el efecto material productivo. A3 y el Train autorizado son criterios posteriores.
 
### A3 · Orden por rechazo durable del registrador (candidato)

- El core conserva las ramas del registrador y el recibo original D06 en SOMBRA. Solo un rechazo durable / retorno del juez en el cursor exacto y un D06 BLOCK/REPAIR originan la orden; un BLOCK en sombra sobre paso limpio no la produce.
- `LF_D07_RECORDED_STEP_ORDER_V1`: recibo D06 fuente, hash del intento real, código/acción, carrier, presupuesto acumulado, deadline original del fallo, `effect_authority=false`. La orden se almacena en el material de recibo, sin tocar la decisión normativa original.
- `LF_HARNESS_LIFECYCLE_REQUEST_V1`, `op=recorded_step_repair_claim`, campos `execution_id`, `step_id`, `source_receipt_sha256`. El mismo carrier OIDC autentica repositorio/workflow; la reserva y el claim exacto son atómicos en la cola existente. No se habilita escritura ni se modifica el claim general. Una orden en evidencia tiene `allowed_paths=[]`.
- Excepción histórica autorizada solo de evidencia: relación registrada padre/hijo/skill_run, origen original, sin pin fingido ni autoridad de efecto. Una nueva evaluación D06 puede continuar BLOCK normativo; `STEP_REVALIDATED` refiere exclusivamente al resultado limpio del registrador. Un giro real se acredita después del Train; no se afirma todavía.
- El sweep existente materializa el vencimiento, sin timer nuevo; no renueva plazo/consumo al releer. PG17 verifica el legado y el claim A2 antes/después.

### Grupo 07 · aprendizaje aplicado (candidato)

**API SQL de producción.** Después de G05, `private.lf_d07_ci_owner_order_v1` usa los códigos de las acciones verificadas. `private.lf_d07_recorded_step_append_v1` usa el error registrado del mismo paso. Ambos usan `private.lf_d07_ekb_recipe_v1(códigos JSONB, familia TEXT, SHA de origen TEXT)`. Una única coincidencia activa por código o patrón con fuente, prevención y validación aporta la instrucción. Una familia sola, una ambigüedad o una baja no autorizan seleccionar receta.

La orden conserva `actions` de D06 sin alteración para la comparación exacta del consumidor. Su `action` incorpora la prevención y comprobación del caso. El dueño recibe `ekb.repair` con código, huella de entrada, instrucción, origen y `delta_ref` del cambio solicitado. Al reclamar un paso se consulta otra vez la vigencia. El juicio vigente conserva la decisión y el alcance. La receta no autoriza efectos ni se evalúa como código.

Al revalidar, `d07_recovery.ekb_used` o `d07_step_recovery.ekb_used` conserva la misma referencia y añade `observed_delta_ref` con SHA anterior y posterior del HEAD verificado o de la evidencia registrada. Solo se atribuye cambio cuando difieren. La huella del plan identifica la instrucción, no un commit futuro. El recibo enlaza orden y resultado. Por sí solo no demuestra que el ejecutor siguiera cada instrucción. Los recibos previos siguen inmutables. Se mantienen los plazos, sweep y presupuesto anteriores.

En el runner aislado, `evaluate_knowledge` decide aplicabilidad y `graph.ekb_guidance` informa al planificador. Cuando el plan identifica la entrada, el pin conserva `record.ekb_used` y el lector lo devuelve junto al hash existente. La prueba SQL reproduce #6365 en ambas rutas y relee el recibo sellado de paso. La prueba nativa reproduce #6128 con una declaración local. El cierre productivo requiere un caso nuevo tras Train.

Aprendizajes incluidos en la misma migración con PRE_EKB_GATE y escritor gobernado. Pendientes de Train y readback productivo (#6045, grupo 07)

- Error D07-EKB-PLAN-OMISSION-001. El resultado del juicio quedaba fuera del plan. Transportar la receta y ligar su huella al delta antes de reservar. Validar con el replay de #6128.
- Práctica D07-EKB-RECEIPT-DELTA-001. Separar consulta, selección y aplicación revalidada. Leer código, huella y delta del pin de resultado y contrastarlos con la orden y la revalidación.
- Error FAIL_CHANGESET_FIXED_FAMILY_OVERRIDE en #6375, job 157167384417. Declarar el helper de transversal_assets como TRANSVERSAL_ASSETS, igual que en #6058. Verificar la clasificación antes del push.

## 11. Registro automático de frenos en la EKB (candidato, pendiente de Train)

`private.lf_ekb_register_brake_v1(p_execution_id, p_step_id, p_code)` corre dentro de `lf_d07_recorded_step_append_v1` cuando la orden nace en `OFFERED` o `BLOCKED`. No frena, no autoriza reparaciones y usa el escritor `lf_write_pipeline_ekb_v1`. La respuesta queda en `order.ekb_registration`.

| `status` | Qué pasó | Qué hacer |
|---|---|---|
| `RECURRENCE_COUNTED` | Había una ficha y sumó una repetición | Nada; si trae `next_action`, completar la ficha candidata |
| `CANDIDATE_CREATED` | No había ficha: nace `AUTO-<código>` en `CANDIDATO` | Al reparar, completar causa, prevención y validación, y activarla |
| `ALREADY_COUNTED` | Misma ejecución, paso y código | Nada |
| `CLOSED_ERROR_RECURRED` | Volvió un error `AUTO-` ya cerrado | Revisar la corrección anterior |
| `AMBIGUOUS` | Más de una ficha para el código; no escribe | Dejar una sola vigente |
| `SKIPPED` | El freno no trae un código estable | Nada |
| `FAILED` | Falló la escritura; el freno se guardó igual | Leer `sqlstate` y `message` |

Una candidata no entrega receta: `lf_d07_ekb_recipe_v1` solo usa fichas activas. Límite: una ejecución abandonada sin freno no pasa por aquí.
