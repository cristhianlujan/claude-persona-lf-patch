# Actualizar un perfil · ficha corta
<!-- indice: {"tarea":"Actualizar un perfil existente por Issue","seccion":"camino-normal","envio":"Issue con lf-profile-update-governed","piezas":["ACTUALIZACION_PERFIL_LF"]} -->
<!-- indice: {"tarea":"Corregir un envío de actualización de perfil","seccion":"errores","envio":"Issue con lf-profile-update-governed","codigos":["UPDATE_ISSUE_SCHEMA_INVALID","UPDATE_ISSUE_STEP_INVALID","UPDATE_ISSUE_BASELINE_CONTRACT_REQUIRED","UPDATE_ISSUE_PROOF_SAME_COMMIT","BLOCKED_PARENT_EXECUTION_REQUIRED"]} -->

Versión 1 · 29/12/2026. Para modificar un perfil existente bajo `profiles/**`, no para ejecutarlo ni habilitarlo. Manda el contrato y la política PASS fijados en Supabase; [protocolo §15](../../../.claude/operational-execution.md#15-protocolo-de-pase-para-actualización-de-perfiles).

## Camino normal

| # | Qué haces | Salida correcta |
|---|---|---|
| 1 | Consulta EKB, resuelve un perfil exacto por Router y lee contrato y autoridad | `ACTUALIZACION_PERFIL_LF`, código y ruta del perfil |
| 2 | Abre la hija con `PROFILE_UPDATE_APPLY` desde padre autorizado en progreso; [destino exacto](profile_update_apply_root.md#mantenimiento-del-perfil) | `SKILL_INVOKED` y `result.child_execution_id` |
| 3 | Lee manifest y política PASS del hijo; prueba `profile_evolution_proof` en modo `measure` | Política Supabase fijada y decisión `UPDATE_REQUIRED` |
| 4 | Registra los pasos exigibles hasta `pre_write_execution_binding_gate` por lote, con evidencia real | Lote confirmado, binding y pre-write PASS antes de editar |
| 5 | Crea rama desde main exacto, modifica solo el paquete autorizado y relee los archivos; registra escritura/readback | Commit candidato y recibos del mismo hijo |
| 6 | Abre PR, mide con `compare` sobre el commit exacto; registra validación, juicio y regresión según el contrato | `technical_validation=PASS`, sin regresión ni fallos exigibles |
| 7 | Con autorización de publicación y checks exact-head SUCCESS, usa Merge Train | PR integrado; readback del paquete en main |
| 8 | Registra reconciliación, cierre e informe; continúa renovación si corresponde | `SOURCE_CLOSED_CONTINUE_RENEWAL` → `VERIFIED`, o cierre canónico según contrato |

Fuentes: [actualizador](../../../scripts/lf_profile_update_run.py), L267–318, 341–380, 1244–1275, 1301–1316, 1358–1419; [comando completo](../../../CLAUDE.md#single-command-update-router---profile---updater-native-chat). Con conector nativo no uses Git local por red.

## Ejemplo de entrada

Para registrar pasos de la hija **ya abierta**, un Issue abierto cuyo cuerpo contenga solo el JSON; después añade la etiqueta `lf-profile-update-governed`. Sustituye los marcadores y el payload por evidencia del paso actual (no copies un PASS).

```json
{"schema_version":"LF_PROFILE_UPDATE_REQUEST_V1",
 "action":"profile_update_record_batch","execution_id":"<id de la hija>",
 "steps":[{"step_id":"<paso actual>","evidence_ref":"<referencia>",
           "evidence_payload":{"step_result":"<resultado real>","blocking_codes":[]}}]}
```

Para medir/comparar, usa las claves exactas `schema_version`, `action: profile_evolution_proof`, `mode: measure|compare`, `profile_slug`, `base_sha` y `candidate_sha`. En measure el candidato son 40 ceros; en compare son commits distintos. [Dispatch L134–158](../../../scripts/lf_profile_update_issue_dispatch.py#L134-L158).

El transporte también reconoce `profile_update_init` con `target_code`, `target_path`, `research_baseline_mode` y `research_baseline_contract`. En `NOT_REQUIRED` el contrato es null; en `PRE_RESEARCH_ALWAYS` es un objeto válido. **Sin comprobar:** admisión directa en producción (éxito esperado: `INITIALIZED`, `IN_PROGRESS`, cursor `router`); no sustituye a la apertura como hija que usa el actualizador. [Dispatch L113–133](../../../scripts/lf_profile_update_issue_dispatch.py#L113-L133); [caller L301–365](../../../.github/workflows/lf-customer-profile-creator-governance-caller.yml#L301-L365).

## Ejemplo de salida

```json
{"outcome":"BATCH_RECORDED","execution_id":"<id de la hija>",
 "requested_count":1,"recorded_count":1,"blocked_step_id":null,
 "caller":{"method":"GITHUB_ACTIONS_OIDC_EXACT_PROFILE_UPDATE_V1"}}
```

Ejemplo de contrato, no recibo real. También admite `BATCH_RECONCILED` si el prefijo ya verificado más lo registrado suma lo pedido. Comprueba el ledger de la hija; dispatch no es cierre. [Caller L430–443](../../../.github/workflows/lf-customer-profile-creator-governance-caller.yml#L430-L443).

## Errores

| Código | Qué haces |
|---|---|
| `UPDATE_ISSUE_SCHEMA_INVALID` | Ajusta las claves al sobre de la acción |
| `UPDATE_ISSUE_STEP_INVALID` | Usa IDs de paso únicos, referencia y payload con resultado y bloqueos |
| `UPDATE_ISSUE_BASELINE_CONTRACT_REQUIRED` | Aporta el contrato si el modo exige investigación previa |
| `UPDATE_ISSUE_PROOF_SAME_COMMIT` | Compara base y candidato distintos |
| `BLOCKED_PARENT_EXECUTION_REQUIRED` | Abre el perfil autorizado por Router y usa su ejecución activa |
| `BLOCK_PROFILE_UPDATE_POLICY_MISSING` / `BLOCK_STALE_PROFILE_UPDATE_POLICY` | Detén; concilia la política vigente antes de recertificar |
| `PROFILE_OPERATION_BATCH_STEP_NOT_CURRENT` | Lee cursor y recibos exactos; el caller reconcilia solo el prefijo acreditado |

Fuentes: dispatch L77–158, runner L267–275, [política](../../../CLAUDE.md#dynamic-pass-policy-snapshot), caller L399–428. Más casos: [paradas del actualizador](motor_de_perfiles.md#paradas-del-actualizador-que-ya-se-vieron).

## Límites

Issue público: sin datos privados ni huellas reales en ejemplos. Hasta 64 pasos, 64 000 caracteres de cuerpo y 60 000 de entrada serializada (dispatch L32–38, 71–90, 134–144). No hay publicación ni cambio de runtime implícitos. Sin comprobar: un Issue reciente cerrado con el ejemplo exacto de lote; la salida anterior deriva del código.
