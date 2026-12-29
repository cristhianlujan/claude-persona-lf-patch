# Crear por lotes · ficha corta
<!-- indice: {"tarea":"Avanzar una creación de perfil por lotes","seccion":"camino-normal","envio":"Issue con lf-profile-resume-governed","piezas":["CREACION_PERFIL_LF"]} -->
<!-- indice: {"tarea":"Corregir un lote del Creator","seccion":"errores","envio":"Issue con lf-profile-resume-governed","codigos":["CREATOR_STEP_BATCH_SCHEMA_INVALID","CREATOR_STEP_BATCH_INVALID","CREATOR_STEP_BATCH_ITEM_UNSAFE","CREATOR_STEP_BATCH_OUT_OF_ORDER","CREATOR_NEXT_BATCH_CURSOR_MISMATCH_OR_AUTHORITY_BOUNDARY","CREATOR_CONTINUATION_CHECKPOINT_INVALID","SKILL_CHILD_STEP_NOT_CLEAN"]} -->

Versión 1 · 29/12/2026. Continúa `CREACION_PERFIL_LF` ya abierta, sin repetir RUN. Para skills: [guía](crear_o_actualizar_una_skill.md). Manda el contrato vigente.

## Camino normal

| # | Qué haces | Salida correcta |
|---|---|---|
| 1 | Abre por la ruta autorizada del perfil creador; recupera ID de creación, no del padre | ID exacto de Creator registrado, operación y destino vinculados |
| 2 | Lee ledger, contrato y cursor; prepara solo los siguientes pasos elegibles con evidencia de cada uno | Lote en orden, con las referencias del contexto y la revisión fijados |
| 3 | Abre Issue con solo JSON y después etiqueta `lf-profile-resume-governed` | `PROFILE_CREATOR_STEP_BATCH`: HTTP 200, `CREATOR_STEP_BATCH_RECORDED`, `steps_recorded` igual al tamaño |
| 4 | Lee ledger y `profile-native-continuation.json` del mismo RUN | Pasos acreditados y `next_step` exacto; si pide acción nativa, produce esa evidencia |
| 5 | Repite desde el cursor hasta la frontera de autoridad | Pre-write verificado; no avances escritura automáticamente |
| 6 | Sigue por el gate de escritura/publicación autorizado, readback y calificación del candidato | Estado terminal del contrato y evidencia de cierre; formalización/runtime por su ruta separada |

El [programa](motor_de_perfiles.md#lf_profile_create_runpy-worksheet--run-definicionjson---review-rjson---state-dir-carpeta) prepara lotes. Fuentes: [Creator](../../../skills/profile_creator/SKILL.md) y [transportador](../../../scripts/lf_profile_native_resume.py). La continuación directa no concede escritura.

## Ejemplo de entrada

Caso #7368: los primeros siete pasos de una creación de perfil. Plantilla del primer elemento; completa el payload según contrato actual:

```json
{"schema_version":"LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
 "execution_id":"<id de CREACION_PERFIL_LF>",
 "steps":[{"step_id":"router","evidence_ref":"<fuente Router>",
   "evidence_payload":{"router_read":{"<campo del contrato>":"<valor verificado>"},
   "hard_fails_checked":[],"blocking_findings":[],"return_to_worker_reasons":[],
   "blocking_codes":[],"assertions_checked":["<control acreditado>"]}}]}
```

En #7368 el lote real fue `router`, `operational_source`, `creator_asset`, `repo_matrix_read`, `contract_read`, `repo_inventory_full`, `destination_validate`. Lee tu cursor y contratos; esa lista es histórica. No envíes `step_result`, `mini_judge_result`, `server_assertions` ni otros campos reservados a la autoridad.

## Ejemplo de salida

Extracto del recibo #7368 (run 51520215481):

```json
{"phase":"PROFILE_CREATOR_STEP_BATCH","http_status":200,
 "execution_id":"<mismo id>","outcome":"CREATOR_STEP_BATCH_RECORDED",
 "steps_recorded":7,"no_file_write":true}
```

Cursor `intake`; workflow no terminal, pero siete pasos registrados. No los reenvíes porque el run figure rojo. Lee:

```sql
select e.status,s.step_order,s.step_id,s.status as step_status
from public.lf_operation_execution e
join public.lf_operation_execution_steps s using(execution_id)
where e.execution_id='<id de creación>' order by s.step_order;
```

Readback: `CONTROLLED_READ_ONLY_PASS`, 38/38 `STEP_CLEAN_PASS`. #7419 devolvió 409 `SKILL_CHILD_STEP_NOT_CLEAN` a las 12:04:34 UTC del 24/12; el ledger ya registraba `close` limpio a las 12:04:32 UTC. No reenvíes sin leer. Sin comprobar: causa exacta de esa discrepancia de transporte.

## Errores

| Código | Qué haces |
|---|---|
| `CREATOR_STEP_BATCH_SCHEMA_INVALID` | Corrige claves del sobre |
| `CREATOR_STEP_BATCH_INVALID` | Ajusta ID, tamaño y cantidad del lote |
| `CREATOR_STEP_BATCH_ITEM_UNSAFE` | Quita campos reservados, aporta evidencia real de paso |
| `CREATOR_STEP_BATCH_OUT_OF_ORDER` | Elimina duplicados; ordena según cursor y plan vigentes |
| `CREATOR_NEXT_BATCH_CURSOR_MISMATCH_OR_AUTHORITY_BOUNDARY` | Lee el cursor canónico; reconstruye solo el sufijo elegible o usa el gate autorizado |
| `CREATOR_CONTINUATION_CHECKPOINT_INVALID` | Relee ledger y recibo de la misma ejecución; no fabriques cursor |
| `SKILL_CHILD_STEP_NOT_CLEAN` | Lee paso fallido y sus fallos; corrige por la recuperación gobernada del mismo paso, sin saltarlo (#7419) |

Fuentes: transportador, [recuperación del Creator](../../../supabase/functions/run-creacion-perfil-lf/harness_recovery.ts). Para invalidación, pines y recuperación: [Creator flexible §1.3](creator_flexible.md#13-privatecreator_step_invalidated_v1).

## Límites

Hasta 7 pasos por lote; opcionalmente `continuation_batches` (máximo 2 adicionales), todos en orden y sin duplicados, hasta 52 000 caracteres JSON en conjunto y 44 000 por payload. El corredor local usa topes más conservadores ([programa](../../../scripts/lf_profile_create_run.py)). Nunca incluyas `init_execution`, datos privados, credenciales ni evidencia inventada. No cruces `pre_write_execution_binding_gate`/escritura por concatenar lotes: el código detiene la continuación ante la frontera. Un lote no certifica el cierre, la formalización o la habilitación.
