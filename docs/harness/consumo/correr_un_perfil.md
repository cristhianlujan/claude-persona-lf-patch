# Correr un perfil · ficha corta
<!-- indice: {"tarea": "Correr un perfil", "seccion": "camino-normal-3-issues-y-3-lecturas", "envio": "Router (solo consulta) y luego Issue con lf-profile-resume-governed", "piezas": ["EJECUCION_PERFIL_LF"]} -->
<!-- indice: {"tarea": "Resolver un error al correr un perfil", "seccion": "errores-ya-vistos", "envio": "Issue sobre la misma ejecución"} -->

Versión 1.1 · 27/12/2026 · Para quien ejecuta un perfil de LF o SALY desde un chat nativo (GPT o Claude). Reúne el camino normal en una página. No cambia reglas, permisos ni pasos: si algo difiere, manda la guía enlazada.

**Lee solo esto, el `SKILL.md` del perfil y las fuentes del pedido.** Abre una guía de la [tabla final](#guía-de-cada-pieza) cuando el paso la necesite.

## Antes de empezar

1. Usa un hilo corto, dedicado a esta corrida o a pocas del mismo tema. Cada llamada al modelo vuelve a leer todo el historial del hilo.
2. Termina la corrida de una vez. Si se corta más de una hora, retómala en un hilo nuevo con el mismo `execution_id`. No abras otra ejecución.
3. Agrupa las consultas en una sola llamada y pide solo los campos que vas a usar. Reutiliza los pines y recibos exactos; no repitas controles acreditados sin delta, fallo o regresión exigida.

## Camino normal: 3 Issues y 3 lecturas

| # | Qué haces | Pasos que avanza |
|---|---|---|
| 1 | Eliges el perfil con las dos consultas de solo lectura del [runbook §6.9.1](../../../ops/runbook-profiles-lf.md#691-preferred-entry-phrase-begin-lf_profile_run_from_phrase_v1-same-controls-no-context-copy) | Ninguno todavía |
| 2 | Issue de inicio | 0 a 47 |
| 3 | [Lectura](#lectura-del-estado) y fuentes del pedido, en una sola llamada | |
| 4 | Produces el resultado, lo compruebas en local si aplica y envías el Issue de resultado | 50 y 60 |
| 5 | [Lectura](#lectura-del-estado): tomas las dos huellas y el evento | |
| 6 | Issue de evaluación, con las 12 comprobaciones | 70 y 80 |
| 7 | [Lectura](#lectura-del-estado): `COMPLETED` y 11 pasos limpios. Certifica con el [runbook §7.1](../../../ops/runbook-profiles-lf.md#71-canonical-certification--profile-semantic-judge-70-and-report-80), que exige además el recibo terminal `READY` | |

Si el punto de control pide una skill u otra entrada en `required_input`, resuélvela antes de seguir.

## Los tres envíos

El cuerpo del Issue es un solo objeto JSON, sin bloque de código ni texto alrededor. La etiqueta es `lf-profile-resume-governed`.

**Inicio.** `executor_mode` es `CLAUDE_NATIVE` o `GPT_NATIVE`. La forma de los otros campos está en el runbook §6.9.1. Ejemplo real: [Issue #7102](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/7102).

```json
{"schema_version":"LF_PROFILE_RUN_FROM_PHRASE_V1","request_text":"<pedido literal>","stage1_decision":{},"profile_semantic_decision":{},"executor_mode":"CLAUDE_NATIVE"}
```

**Resultado.** `profile_output` sigue el esquema del perfil, en `profiles/<perfil>/schemas/`. Ejemplo real: [Issue #7104](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/7104).

```json
{"schema_version":"LF_PROFILE_NATIVE_RESUME_REQUEST_V1","execution_id":"<id>","profile_output":{}}
```

**Evaluación.** Ejemplo real y completo: [Issue #7105](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/7105).

```json
{"schema_version":"LF_PROFILE_NATIVE_RESUME_REQUEST_V1","execution_id":"<id>","semantic_judge_review":{
 "review_mode":"CURRENT_CONTEXT_REVIEW","verdict":"PASS_REVIEWED_CURRENT_CONTEXT",
 "producer_independence_proven":false,"reviewer_is_producer":true,"model_call_count":0,
 "candidate_sha256":"<lectura>","scope_packet_sha256":"<lectura>",
 "source_refs":[],"resolved_context_refs":[],"unsupported_claims":[],"blocking_codes":[],
 "router_direct_consistency":"NOT_TESTED",
 "counterfactual_result":{"status":"PASS","counterfactuals":[{"deviation":"","verdict":"FAIL_EVIDENCE","reason":""}]},
 "decision_checks":{}}}
```

- El veredicto y cada razón salen de revisar esta corrida. No copies los del ejemplo.
- `resolved_context_refs` lleva `supabase://public.lf_profile_execution_input_validate_v1/<id>` y `supabase://public.lf_eventos/<context_event_id>#context_receipt`. `source_refs` lleva esas dos, las fuentes usadas y `supabase://public.lf_operation_execution_steps/<id>#50` y `#60`.
- Cada comprobación de `decision_checks` tiene `result`, `reason` y `source_refs`. Son 12: `context_resolution_valid`, `evidence_supported`, `decision_resolves_objective`, `authority_resolution_valid`, `constraints_preserved`, `claims_authorized`, `materiality_handled_correctly`, `tradeoff_defensible`, `acceptance_detects_wrong_implementation`, `handoff_implementation_ready`, `counterfactual_trajectory` y `router_direct_consistency`.
- Si solo hubo ejecución por Router, `router_direct_consistency` lleva `"result":"not_applicable"` y `"applicability":"ROUTER_ONLY"`.

**Enviar y esperar.** Agentes nativos: usa el conector GitHub autenticado, no esta CLI. Vincula el Issue al `run_id` exacto de inicio; consulta estado, no logs en curso.

```sh
R=repos/cristhianlujan/claude-persona-lf-patch; T="<título único>"
jq -n --arg t "$T" --rawfile b envio.json '{title:$t,body:$b,labels:["lf-profile-resume-governed"]}' | gh api $R/issues --input - --jq .number
for i in $(seq 20); do sleep 8
  S=$(gh api "$R/actions/runs?event=issues&per_page=20" | jq -r --arg t "$T" '[.workflow_runs[]|select(.display_title==$t and (.path|endswith("/lf-edge-deploy-credential-readback.yml")))]|if length==0 then "sin corrida" else map(.status)|unique|join(",") end')
  [ "$S" = completed ] && break; done; echo "$S"
```

Un trabajo de Actions en rojo tras el inicio o el resultado es normal: queda un paso por hacer. Decide con la lectura, no con el color. Abre el registro de Actions solo si la lectura no avanzó.

## Lectura del estado

Una sola consulta sirve para las tres lecturas. Agrega `context_capsule` del paso 45 solo en la primera.

```sql
select e.status,
  count(*) filter (where s.status='STEP_PASS_WITH_EVIDENCE') pasos_limpios, max(s.step_order) ultimo_paso,
  max(s.evidence_payload->>'raw_output_sha256') filter (where s.step_id='execute_profile') candidate_sha256,
  replace(max(s.evidence_payload->>'scope_authority_packet_sha256') filter (where s.step_id='input_validate'),'sha256:','') scope_packet_sha256,
  max(s.evidence_payload->>'context_event_id') filter (where s.step_id='context_admission') context_event_id
from public.lf_operation_execution e join public.lf_operation_execution_steps s using (execution_id)
where e.execution_id='<id>' group by e.status;
```

Obtén el `execution_id` por el `run_id` OIDC verificado del Issue de inicio, no por texto ni fecha (pedidos iguales pueden ser corridas distintas):

```sql
select execution_id, status, created_at,
  manifest#>>'{router_profile_handoff,profile_code}' as profile_code,
  manifest#>>'{router_profile_handoff,literal_request}' = '<pedido literal>' as request_matches
from public.lf_operation_execution
where operation_code='EJECUCION_PERFIL_LF'
  and manifest->>'caller_repository'='cristhianlujan/claude-persona-lf-patch'
  and manifest->>'profile_native_workflow_run_id'='<run_id exacto de inicio>';
```

Exige una sola fila, perfil seleccionado y `request_matches=true`. Si no hay fila, verifica ese workflow y recupera según §6.9.2; si hay discrepancia o ambigüedad, reconcilia antes de avanzar. No abras otro BEGIN; continúa el mismo ID.

## Errores ya vistos

| Qué pasó | Qué hacer |
|---|---|
| Se calculó la huella del resultado en local y no coincidió con la registrada | Usa siempre `candidate_sha256` de la lectura |
| `EVIDENCE_SOURCE_UNRESOLVED:N` en cualquier perfil | La cita N de `evidence_map` no se pudo leer. Que la dirección exista no basta. Una regla del núcleo se cita igual en todos los perfiles, `supabase://saly.nucleo_regla_versiones/CODIGO@VERSION` (o `lf_ops`), sin `#sha256` ni `/VERSION`, y el servidor la lee. Lo que dice el propio resultado se cita como `inline://output#/process/impact/N`. Corrige la cita y reenvía en la misma ejecución |
| El validador local dio ese error y la cita está bien | En local no hay lector del servidor. Pasa el sobre `{"candidate":…,"evidence_manifest":{"resolved_source_refs":{},"raw_output_sha256":"<huella local>"}}` y trata como pendientes solo las citas de reglas. `resolved_source_refs` es un objeto con `content` y `sha256` de cada fuente. No lo llenes con tus propias referencias: daría un PASS falso |
| Se buscaron ejemplos en Issues antiguos, uno por uno | Usa los tres Issues enlazados arriba |
| Con varios Issues a la vez, uno en espera quedó cancelado sin aviso | Usa [runbook §6.9.2](../../../ops/runbook-profiles-lf.md#692-pedidos-en-espera-cancelados-y-su-recuperación): verifica el Issue y recupera el mismo si fue cancelado sin ejecución ni recibo. |
| El paso 50 se bloqueó con `TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING` | Falta una skill obligatoria. Repara en la misma ejecución con la [guía §1.9.5](carril_harness.md): reclamar la orden, correr la skill y reenviar el resultado |
| El paso 80 se bloqueó con `DEPENDENCIES_CHILD_OPERATION_OPEN` | El perfil abrió una operación que sigue en curso. Termínala o reemplázala y continúa la misma ejecución con la [guía §1.9.6](carril_harness.md) |
| `42501` al llamar la admisión desde la conexión de lectura | Es lo esperado. Usa el Issue de inicio |

## Guía de cada pieza

| Pieza | Guía | Cuándo abrirla |
|---|---|---|
| Inicio y elección del perfil | [Runbook §6.9.1](../../../ops/runbook-profiles-lf.md#691-preferred-entry-phrase-begin-lf_profile_run_from_phrase_v1-same-controls-no-context-copy) | Siempre, solo esa sección |
| Perfil elegido | `profiles/<perfil>/SKILL.md` y su esquema | Siempre |
| Orden de los 11 pasos | [Runbook §6.10](../../../ops/runbook-profiles-lf.md#610-immediate-native-profile-execution-loop--no-stage-by-stage-user-confirmation) | Si la corrida se detuvo |
| Contexto del negocio, paso 45 | [Contexto para perfiles](contexto_negocio_perfiles.md) | Si el paso 45 bloquea o el objeto aún no existe |
| Fichas de módulo | [Módulos como datos](modulos_como_datos.md) | Si el pedido trata de un módulo |
| Skills del perfil | [Selector de skills](selector_skills_s.md) | Si `required_input` pide una skill |
| Resultados de skills como evidencia | [Transporte D](transport_d.md) | Si hubo skills ejecutadas |
| Evaluación, paso 70 | [Paso 70](calidad_profesional.md#paso-70--api-del-juez-existente) y [acreditación](../../profile-execution/ACREDITACION_JUEZ_V3_SUPABASE_RUTA_GOBERNADA_20261101.md) | Si el paso 70 bloquea |
| Reparación | [D07](d07_reparacion.md) | Si un paso devuelve una orden de reparación |
| Reglas del negocio | [Reglas como datos](reglas_como_datos.md) | Solo para proponer o cambiar una regla. Para citarla, consulta su fila |

Para construir o cambiar el Harness, la entrada es el [Plan maestro](../PLAN_MAESTRO.md), no esta ficha.

## Origen y límites

Los errores y ejemplos salen de `EXEC-PROFILE-GATE2-AD4209117B791574D198DD4C`, que terminó 11 de 11. Esa corrida usó 15 llamadas al modelo y procesó 4,67 millones de tokens, de los que unos 56 mil eran nuevos. Readback 27/12/2026 (desde 24/12 UTC): 140 ejecuciones y 140 claves únicas repositorio/workflow; 51 ejecuciones en 22 grupos de texto repetido. Sin tokens ni lecturas de contexto reportados en telemetría: el ahorro todavía no está medido.
