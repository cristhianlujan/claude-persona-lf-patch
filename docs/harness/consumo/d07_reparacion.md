# D07c.3 — recepción de reparación normativa (candidato bloqueado)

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
| D07_CI_ORDER_INVALID | Recuperar recibo oficial y todos los FAIL de validation_report, sin aplicar reparación. |
| D07_RECOVERY_PORT_UNAVAILABLE | Acreditar el adaptador competente del mismo carrier y su presupuesto; no crear uno paralelo ni simular autoridad. |
| D07_ADMITTED_RECOVERY_UNVERIFIED | Releer el pin/recibo y productor del incidente, sin reiniciar presupuesto. |
| D07_REPAIR_BUDGET_EXHAUSTED | Consumir disposición gobernada de presupuesto; sin retry ni declaración de cierre. |
| D07_REPAIR_NOT_REVALIDATED | Recuperar checkpoint del motor existente y su siguiente acción. |
| D07_CI_REVALIDATION_REPAIR_REQUIRED | Reconciliar el recibo de recuperación y sucesión de run/attempt; no repetir literalmente. |

Forma de respuesta de error (ejemplo contractual, no readback productivo): `{"outcome":"BLOCKED","code":"D07_RECOVERY_PORT_UNAVAILABLE","action":"Recover the existing admitted D07 carrier and its authoritative budget; do not infer repair from an OIDC transition receipt.","effect_authority":false,"terminal_response_allowed":false,"next_action":"RECOVER_AUTHORIZED_CONTINUATION","repair_order":"<objeto íntegro descrito arriba>","ci_tick_receipts":[],"d07_readbacks":[]}`. La orden no es un recibo D07. Los códigos de la frontera son candidatos de transporte; su homologación en Núcleo y la salida canónica BLOQUEAR quedan pendientes antes de activar. Sin tablas, sin DDL, sin modificación de #6055, sin workflow, sin publicación.

## 3. Aceptación restante
Acreditar el port operativo y autoridad de acciones (incluido relanzamiento, no solo lectura), el linaje del nuevo run/attempt sin reset, el recibo D07 durable y retorno oficial a D06 para las cuatro causas, el bloqueo canónico por presupuesto agotado y no regresión. No promover reglas ni llamar a API pagada. `dec:espera` hasta verificar esos puntos.
