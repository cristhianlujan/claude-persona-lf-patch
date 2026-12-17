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
