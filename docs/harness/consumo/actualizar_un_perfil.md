# Actualizar un perfil · ficha corta
<!-- indice: {"tarea":"Actualizar un perfil existente por Issue","seccion":"camino-normal","envio":"Issue con lf-profile-resume-governed (abrir) y lf-profile-update-governed (lotes)","piezas":["ACTUALIZACION_PERFIL_LF"]} -->
<!-- indice: {"tarea":"Corregir un envío de actualización de perfil","seccion":"errores","envio":"Issue con lf-profile-update-governed","codigos":["UPDATE_ISSUE_SCHEMA_INVALID","UPDATE_ISSUE_STEP_INVALID","UPDATE_ISSUE_PROOF_SAME_COMMIT","BLOCKED_PARENT_EXECUTION_REQUIRED","PROFILE_HANDOFF_REQUIRED","PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED"]} -->

Versión 1 · 29/12/2026. Modifica `profiles/**`, no habilita ni ejecuta. Manda contrato y política PASS fijados en Supabase; [protocolo §15](../../../.claude/operational-execution.md#15-protocolo-de-pase-para-actualización-de-perfiles).

## Camino normal

| # | Qué haces | Salida correcta |
|---|---|---|
| 1 | Consulta EKB, resuelve un perfil exacto por Router y lee contrato y autoridad | `ACTUALIZACION_PERFIL_LF`, código y ruta del perfil |
| 2 | Abre la hija con `PROFILE_UPDATE_APPLY` desde padre autorizado en progreso; [primer ejemplo](#ejemplo-de-entrada) | `SKILL_INVOKED` y `result.child_execution_id` |
| 3 | Lee manifest y política PASS del hijo; prueba `profile_evolution_proof` en modo `measure` | Política Supabase fijada y decisión `UPDATE_REQUIRED` |
| 4 | Registra los pasos exigibles hasta `pre_write_execution_binding_gate` por lote, con evidencia real | Lote confirmado, binding y pre-write PASS antes de editar |
| 5 | Crea rama desde main exacto, modifica solo el paquete autorizado y relee los archivos; registra escritura/readback | Commit candidato y recibos del mismo hijo |
| 6 | Abre PR, mide con `compare` sobre el commit exacto; registra validación, juicio y regresión según el contrato | `technical_validation=PASS`, sin regresión ni fallos exigibles |
| 7 | Con autorización de publicación y checks exact-head SUCCESS, usa Merge Train | PR integrado; readback del paquete en main |
| 8 | Registra reconciliación, cierre e informe; continúa renovación si corresponde | `SOURCE_CLOSED_CONTINUE_RENEWAL` → `VERIFIED`, o cierre canónico según contrato |

[Comando completo](../../../CLAUDE.md#single-command-update-router---profile---updater-native-chat). Con conector nativo no uses Git local por red.

## Ejemplo de entrada

**Abrir la hija (#8290):** abre un Issue con solo este JSON y después añade `lf-profile-resume-governed`.

```json
{"schema_version":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1",
 "execution_id":"<ejecución del perfil autorizado, IN_PROGRESS>",
 "skill_code":"PROFILE_UPDATE_APPLY",
 "input":{"target_code":"PERFIL-<CODIGO>","target_path":"profiles/<slug>/SKILL.md"}}
```

Autoridad: `public.lf_profile_write_authority_v1`. Una madre sirve para varias actualizaciones (`open_child` del [actualizador](../../../scripts/lf_profile_update_run.py)). Lee `result.child_execution_id`.

**Registrar la hija ya abierta:** Issue con solo JSON; después etiqueta `lf-profile-update-governed`. Usa evidencia del paso actual, no un PASS inventado.

```json
{"schema_version":"LF_PROFILE_UPDATE_REQUEST_V1",
 "action":"profile_update_record_batch","execution_id":"<id de la hija>",
 "steps":[{"step_id":"<paso actual>","evidence_ref":"<referencia>",
           "evidence_payload":{"step_result":"<resultado real>","blocking_codes":[]}}]}
```

Medir/comparar: claves `schema_version`, `action: profile_evolution_proof`, `mode: measure|compare`, `profile_slug`, `base_sha` y `candidate_sha`. `measure`: candidato de 40 ceros; `compare`: commits distintos. [Dispatch](../../../scripts/lf_profile_update_issue_dispatch.py).

No uses `profile_update_init`: la base lo rechaza con `PROFILE_HANDOFF_REQUIRED`; abre la hija (paso 2). Issues #7172 y #7173.

## Ejemplo de salida

```json
{"outcome":"BATCH_RECORDED","execution_id":"<id de la hija>",
 "requested_count":8,"recorded_count":8,"blocked_step_id":null,
 "caller":{"method":"GITHUB_ACTIONS_OIDC_EXACT_PROFILE_UPDATE_V1"}}
```

Recibo #8292: 8 de 8. #8299: `BATCH_RECONCILED`, 2 registrados + 1 reconciliado = 3 pedidos. Comprueba el ledger de la hija. Caso modelo `quality_pack` (#8290–#8299): cuatro lotes: router a pre_write; github_write y github_readback; validación, juicio y regresión; reconciliación, cierre e informe. Hija `COMPLETED`, 17/17 limpios. [Caller](../../../.github/workflows/lf-customer-profile-creator-governance-caller.yml).

## Errores

| Código | Qué haces |
|---|---|
| `PROFILE_HANDOFF_REQUIRED` | No uses init directo; abre la hija desde el perfil autorizado (#7172, #7173) |
| `PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED` en close | Perfil en main, ficha de búsqueda desfasada. Publica la ficha por Train con autorización y reenvía el mismo lote (#8297 → #8299); [corrección](motor_de_perfiles.md#paradas-del-actualizador-que-ya-se-vieron) |
| `UPDATE_ISSUE_SCHEMA_INVALID` | Ajusta las claves al sobre de la acción |
| `UPDATE_ISSUE_STEP_INVALID` | Usa IDs de paso únicos, referencia y payload con resultado y bloqueos |
| `UPDATE_ISSUE_PROOF_SAME_COMMIT` | Compara base y candidato distintos |
| `BLOCKED_PARENT_EXECUTION_REQUIRED` | Abre el perfil autorizado por Router y usa su ejecución activa |
| `BLOCK_PROFILE_UPDATE_POLICY_MISSING` / `BLOCK_STALE_PROFILE_UPDATE_POLICY` | Detén; concilia la política vigente antes de recertificar |
| `PROFILE_OPERATION_BATCH_STEP_NOT_CURRENT` | Lee cursor y recibos exactos; el caller reconcilia solo el prefijo acreditado |

Fuentes: dispatch, actualizador, [política](../../../CLAUDE.md#dynamic-pass-policy-snapshot), caller.

## Límites

Issue público: sin datos privados ni huellas reales. Hasta 64 pasos, 64 000 caracteres de cuerpo y 60 000 de entrada serializada (dispatch). No hay publicación ni cambio de runtime implícitos.
