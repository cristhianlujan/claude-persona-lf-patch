# Crear o actualizar una skill · ficha corta
<!-- indice: {"tarea":"Crear una skill nueva","seccion":"camino-normal","envio":"Issue con lf-profile-resume-governed","piezas":["CREACION_SKILL_LF"]} -->
<!-- indice: {"tarea":"Actualizar una skill existente","seccion":"camino-normal","envio":"Issue con lf-profile-resume-governed","piezas":["ACTUALIZACION_SKILL_LF"]} -->
<!-- indice: {"tarea":"Corregir una creación o actualización de skill","seccion":"errores","envio":"Issue con lf-profile-resume-governed","codigos":["PROFILE_GOVERNED_ISSUE_BODY_MARKDOWN_FORBIDDEN","SKILL_STEP_BATCH_INVALID","SKILL_STEP_BATCH_OUT_OF_ORDER","SKILL_UPDATE_PARENT_TERMINAL_RECEIPT_INVALID","BASIC_SKILL_OUTPUT_NOT_ACCEPTABLE"]} -->

Versión 1 · 29/12/2026. Construye o modifica una skill; no la ejecuta. Manda el contrato fijado.

## Camino normal

| # | Qué haces | Salida correcta |
|---|---|---|
| 1 | Resuelve identidad y perfil autorizado por Router; lee fuente, contrato, EKB | Padre autorizado `IN_PROGRESS`; objetivo nuevo o existente acreditado |
| 2 | Invoca `SKILL_CREATE_APPLY` (nueva) o `SKILL_UPDATE_APPLY` (existente) por Issue | `SKILL_INVOKED`, `result.child_execution_id` de la operación exacta |
| 3 | Lee hijo, cursor, contrato; prepara el siguiente lote | Plan de diseño/actualización, pruebas, compatibilidad y binding exigible antes de escribir |
| 4 | Registra pasos con `LF_PROFILE_NATIVE_SKILL_STEP_BATCH_REQUEST_V1` | HTTP 200, `SKILL_CHILD_STEP_BATCH_RECORDED`, cantidad pedida registrada |
| 5 | Escritura solo por ruta autorizada; califica y verifica readback y registros | Evidencia real y exacta; creación requiere A05/A08/A10, no solo candidato |
| 6 | Completa pasos finales y lee estado del hijo y recibo de retorno | Terminal canónico; en actualización, `child_completed=true`, `RETURN_TO_PARENT_PROFILE` |
| 7 | Reanuda el padre con sus salidas y juicio reales | Padre terminado solo con sus pasos, estado y recibo terminal |

Fuentes: [Skill Creator: aceptación integral](../../../skills/skill_creator/SKILL.md#integral-acceptance--mandatory-positive-outcomes-v08), [transportador](../../../scripts/lf_profile_native_resume.py) y [retorno obligatorio](../../../AGENTS.md). [Catálogo y suscripción §3.5](creator_flexible.md#35-registrar-skill-y-suscribir-perfiles-por-criterio-16-19).

## Ejemplo de entrada

Todos los envíos: Issue con solo JSON y después etiqueta `lf-profile-resume-governed`.

**Crear** (#6114):

```json
{"schema_version":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1",
 "execution_id":"<padre autorizado>",
 "skill_code":"SKILL_CREATE_APPLY",
 "input":{"target_code":"<código nuevo>","target_path":"skills/<slug>"}}
```

**Actualizar** (#5443):

```json
{"schema_version":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1",
 "execution_id":"<padre autorizado>",
 "skill_code":"SKILL_UPDATE_APPLY",
 "input":{"target_code":"<código existente>","target_path":"skills/<slug>/SKILL.md"}}
```

**Lote de la hija** (#5445, primer elemento):

```json
{"schema_version":"LF_PROFILE_NATIVE_SKILL_STEP_BATCH_REQUEST_V1",
 "execution_id":"<padre>","child_execution_id":"<hija>",
 "steps":[{"step_id":"router","evidence_ref":"<referencia verificada>",
           "evidence_payload":{"router_read":"<evidencia Router>",
           "action":"SKILL_UPDATE","blocking_codes":[]}}]}
```

Según contrato. #5445 registró router, skill_resolve, baseline_read, change_scope, regression_plan y pre_write_execution_binding_gate. No cruces pre-write con github_write en el mismo lote de actualización. En creación fija el [contrato terminal](../../../skills/skill_creator/SKILL.md#effect-contract--mandatory-before-design-and-closure).

## Ejemplo de salida

Extracto de #5445 (run 48080981666):

```json
{"phase":"PROFILE_SKILL_CHILD_STEP_BATCH","http_status":200,
 "outcome":"SKILL_CHILD_STEP_BATCH_RECORDED",
 "execution_id":"<padre>","child_execution_id":"<hija>",
 "steps_recorded":6,"no_file_write":true}
```

| Caso real | Evidencia y cierre |
|---|---|
| Crear LF_PROCESS_FLOW_MAP | #6114 abrió hija; #6115 registró 7 pasos; #6122 escritura/readback 2; #6138 close 1, workflow SUCCESS. Ledger: 39/39 `STEP_CLEAN_PASS`, `CONTROLLED_READ_ONLY_PASS`. Padre IN_PROGRESS. |
| Actualizar LF_JUDGE_UPDATER | #5443 abrió hija; #5445 pre-write; #5451 registró 4 pasos finales y emitió `child_completed=true`, `profile_completed=false`, `RESUME_SAME_PARENT_GOVERNED`. Ledger: hija COMPLETED 14/14; padre COMPLETED 11/11 tras #5454 y #5456. |

Lee [invocación](pedir_una_skill.md#ejemplo-de-salida) y [ledger](crear_por_lotes.md#ejemplo-de-salida). Consume `profile-native-continuation.json` si pide RAW o juicio del chat; no abras otra hija. Workflow no terminal ≠ lote no registrado (#5451).

## Errores

| Código | Qué haces |
|---|---|
| `PROFILE_GOVERNED_ISSUE_BODY_MARKDOWN_FORBIDDEN` | Quita fences y texto del cuerpo (#6113 falló; #6114 abrió la hija) |
| `SKILL_STEP_BATCH_INVALID` | Corrige IDs y tamaño, usa padre e hija vinculados |
| `SKILL_STEP_BATCH_OUT_OF_ORDER` | Corrige orden, duplicados o frontera pre-write |
| `SKILL_UPDATE_PARENT_TERMINAL_RECEIPT_INVALID` | Relee terminalidad de hija y retorno exacto; no simules cierre |
| `BASIC_SKILL_OUTPUT_NOT_ACCEPTABLE` | Completa el pack: no basta un prompt o prosa; [criterios](../../../skills/skill_creator/SKILL.md#minimum-deliverable) |
| `RUNTIME_NOT_CURRENT` | La base guarda la huella del programa de la skill. Si un PR cambia `skills/<slug>/runtime`, el mismo PR lleva la migración que actualiza esa huella; si no, la skill queda rechazada en todas las ejecuciones (#8184) |
| `RETURN_TO_WORKER_FOR_SELF_REPAIR` | Lee los hallazgos reales y corrige solo el paso afectado |

No reenvíes lotes registrados ni abras otra hija para evitar bloqueos.

## Límites

Hasta 7 pasos por lote y ≤52 000 caracteres serializados, 44 000 por payload; no inventes PASS ni campos de autoridad. Solo creación admite `continuation_batches` en este carril (hasta 37 adicionales, máximo 38 pasos totales, mismo límite de volumen). Sin habilitación ni permisos implícitos. Repo público: material privado por referencia.
