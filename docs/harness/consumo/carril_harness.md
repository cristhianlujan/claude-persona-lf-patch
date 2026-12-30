# Carril del Harness — referencia de consumo API
<!-- indice: {"tarea": "Validar un paso y leer su decisión", "seccion": "192-validar-y-decidir", "envio": "Automático", "piezas": ["live_evidence_valid", "live_step_pin_valid", "live_transition_valid"]} -->

## 0. Encabezado

**Pieza:** D06 / carril del Harness. **Documento:** v0.5 candidato. **Fecha:** 2026-12-17 Lima. **PR:** #6066, sucesor de P3b #6055 y #6058. Antecedente P3 independiente (`draft/lf-d06-p3-package-enforcement`); origen técnico #6026, candidato v0.5.1.

**Consumidores:** propietario del mandato (autoriza alcance); transportista autenticado (reserva y entrega contexto); agente propietario del carril (consume el siguiente contrato); D06 (aplica reglas); D07 (repara según contrato y presupuesto); G05/PASE (validación); registrador canónico (recibo y cursor). No se concede autoridad por el nombre del agente.

**Flujo:** 1. Resolver mandato y reservar una ejecución por su entrada gobernada → 2. Admitir y fijar pines → 3. Declarar propietario/carril una sola vez → 4. Despachar y reclamar → 5. D06 consulta paquete y verifica evidencia → 6. Agente entrega resultado → 7. G05/registrador valida, consume y devuelve cursor → 8. D07 corrige si procede, o repite el ciclo → 9. Readback y retiro/cierre del trabajo.

**Autenticación:** los RPC publicados de ciclo de vida se consumen mediante el Issue de continuación gobernada y OIDC → Edge `lf-profiles-governance-caller-v1`, acción `harness_lifecycle_v1`, con service_role en servidor. El carrier aislado PG17 usa el Issue autenticado existente y su DB desechable, no la base productiva. No se entregan credenciales al agente. Las funciones privadas se invocan solo por su autoridad interna. Los permisos de cada contrato son adicionales.

**Convenciones:** JSON exacto, UTC en timestamps, identidad de ejecución/cursor/fence/HEAD y digests inmutables; errores `code`, `action`, `domain` en el reporte P3, los RPC históricos conservan sus formas. `validation_report` acumula todos los FAIL. No repetir POST o reclamar por segunda vez si existe recibo válido. Un CI en verde no es consumo. Cero API pagada, sin efecto ni publicación por este PR. Las respuestas de fuente indicadas como forma contractual no constituyen ejecuciones nuevas.

## 1. Referencia por función, endpoint o acción

### 1.1 Resolver y reservar: entrada gobernada; admisión canónica

| Campo | Contenido |
|---|---|
| Tipo | Entrada Router o carrier sandbox según mandato; SQL de admisión |
| Firma exacta | `public.lf_execution_admit_v1(p_execution_id text, p_facts jsonb DEFAULT '{}'::jsonb) RETURNS jsonb` |
| Estado | Publicado; carrier de #6026 solo candidato aislado |
| Versión y ciclo | v1; reservar una vez, admitir idempotentemente, no readmitir ejecutado |
| Permisos | RPC de autoridad gobernada; no Supabase RO para escribir |
| Efectos | Fija OPERATION_REVISION, STEP_CONTRACT_SET, EFFECT_SCOPE, RULE_PACKAGE en los pines existentes |

| Parámetro | Tipo | Obligatorio | Descripción | Valores |
|---|---|---|---|---|
| p_execution_id | text | sí | ejecución reservada por la entrada competente | exacta, no histórica |
| p_facts | jsonb | no | hechos del contrato de admisión | objeto |

No insertar directamente un run oficial: el Router/operación competente lo reserva, el carrier sandbox admite el mandato público sin efectos. `ADMITTED` incluye `idempotent`, `execution_id`, `check`, `pins`, y `adopted` cuando aplica. `BLOCKED` incluye `code` y contexto disponible.

| Código | Cuándo | Acción |
|---|---|---|
| EXECUTION_NOT_FOUND | no se reservó la ejecución | recuperar entrada gobernada, no inventar ID |
| HISTORICAL_ADMISSION_EVIDENCE_REQUIRED | trabajo previo sin pin acreditado | recuperar el pin original |
| LIFECYCLE_ADMISSION_BLOCKED | control de admisión falla | corregir todos los controles del check |
| NORMATIVE_PIN_REFERENCE_SNAPSHOT_UNRESOLVED | snapshot no verificable | resolver referencias con Núcleo |

Ejemplo real: #6026, run 49935336538, ejecución `EXEC-NATIVE-49935336538`; admisión del carrier aislado:
```json
{
  "adopted": false,
  "check": {
    "codes": [],
    "continuity": null,
    "decision": "ALLOW_WITH_UNDETERMINED",
    "event": "ADMIT",
    "execution_id": "EXEC-NATIVE-49935336538",
    "facts_sha256": "a681970628b02427caec89d5b35a6eac25f11e251939bb2ac1c14f496fa3359d",
    "normative": {
      "basis": "CURRENT",
      "harness_facts_resolved": 6,
      "nodo": "ETAPA.ADMISION",
      "nodo_declared": true,
      "package_drift": false,
      "package_hash": "fc57125234150db564ea8d9c83a6ea3e1027295ff6650188462c401cf4974a65",
      "satisfied": 0,
      "undetermined": [
        {
          "code": "NUCLEO_EVAL_HECHO_SIN_VALOR",
          "hecho": "atestacion_requerida_disponible",
          "regla": "ZERO_COST_ONLY",
          "version": 3
        }
      ],
      "undetermined_count": 1,
      "violated": []
    },
    "operation_code": "OP_NATIVE_49935336538",
    "receipt_sha256": "d5033d8749d794647f8ee18ce49d7575c3c6723bebab44a94bc1b9f6fd1c0898",
    "schema_version": "LF_EXECUTION_TRANSITION_CHECK_V1",
    "stage": "E1",
    "stage_code": "ADMISSION"
  },
  "execution_id": "EXEC-NATIVE-49935336538",
  "idempotent": false,
  "outcome": "ADMITTED",
  "pins": [
    {
      "kind": "OPERATION_REVISION",
      "sha256": "095ab3291a9beb0777e5f9e6cc19cda576eed970aaef9f16b1c6a9b318c09b51",
      "source": "OPERATION_REVISION_AT_ADMISSION"
    },
    {
      "kind": "STEP_CONTRACT_SET",
      "sha256": "b208795c1258578c612b8284cc80a2c3ac7dccb1da730e5d9c8f63f7fce7caeb"
    },
    {
      "kind": "EFFECT_SCOPE",
      "sha256": "9ccf82141657d1a5aeda54dee59c59526df917606d8ac88e3822fb279fd30079"
    },
    {
      "key": "GLOBAL",
      "kind": "RULE_PACKAGE",
      "sha256": "fc57125234150db564ea8d9c83a6ea3e1027295ff6650188462c401cf4974a65"
    }
  ]
}
```
Ejemplo de error según fuente: `{"outcome":"BLOCKED","code":"EXECUTION_NOT_FOUND"}`. No volver a abrir un histórico.

### 1.2 Declarar propietario y carril

| Campo | Contenido |
|---|---|
| Tipo | RPC SQL / Edge `owner_declare` |
| Firma | `public.lf_execution_owner_declare_v1(p_execution_id text,p_lane text,p_owner text) RETURNS jsonb` |
| Estado | Publicado (migración 20261210120607) |
| Versión y ciclo | v1; primera declaración fija OWNER_LANE, repetición idéntica idempotente, cambio rechazado |
| Permisos | service_role; Edge autenticado; no anon/authenticated directo |
| Efectos | Pin OWNER_LANE y relane de QUEUED; no acredita procedencia del proveedor |

| Parámetro | Tipo | Obligatorio | Descripción | Valores |
|---|---|---|---|---|
| p_execution_id | text | sí | ejecución ya admitida | exacta |
| p_lane | text | sí | modo nativo autorizado | catálogo vigente; API actual admite GPT_NATIVE / CLAUDE_NATIVE |
| p_owner | text | sí | identificador de sesión propietaria | formato permitido por contrato |

Respuesta: `outcome`, `lane`, `idempotent` cuando DECLARED; `code` y carril actual cuando BLOCKED. Ejemplo de llamada derivado de la ejecución real, no reenviar al run cerrado: `{"action":"harness_lifecycle_v1","op":"owner_declare","execution_id":"EXEC-NATIVE-49935336538","lane":"GPT_NATIVE","owner":"native:owner:49935336538"}`. La admisión aislada ya declaró ese carril en manifest (no se ejecutó este RPC adicional); la respuesta real del despacho posterior confirma `lane` en §1.3. Forma de éxito de la función: `{"outcome":"DECLARED","lane":"GPT_NATIVE","idempotent":true}`.

| Código | Cuándo | Acción |
|---|---|---|
| OWNER_LANE_INVALID | carril no admitido | resolver el modo por autoridad existente; no forzar |
| OWNER_INVALID | propietario inválido | recuperar identidad actual |
| EXECUTION_NOT_ADMITTED | falta admisión | volver a §1.1 |
| OWNER_ALREADY_DECLARED | carril diferente | conservar el dueño/pin; sucesión autorizada si procede |
| EXECUTION_NOT_IN_PROGRESS | trabajo cerrado | no reabrir |

Ejemplo de error de fuente: `{"outcome":"BLOCKED","code":"EXECUTION_NOT_IN_PROGRESS"}`.

### 1.3 Recibir siguiente paso: cola, oferta y CLAIM

| Campo | Contenido |
|---|---|
| Tipo | SQL, Edge `dispatch_status` / `dispatch_claim`, Issue sandbox |
| Firmas | `public.lf_harness_dispatch_status_v1() RETURNS jsonb`; `private.lf_harness_dispatch_tick_v1() RETURNS jsonb`; `public.lf_harness_dispatch_claim_v1(p_lane text,p_owner text) RETURNS jsonb` |
| Estado | Publicadas; protocolo Issue sandbox acreditado en v0.4.0 |
| Versión y ciclo | v1; QUEUED → CLAIMED → DONE/SUPERSEDED; lease/fence vigente |
| Permisos | servicio/autoridad interna; tick no se expone como acceso libre |
| Efectos | status solo lectura; claim actualiza el despacho exacto, no concede efecto |

`p_lane` text, carril declarado obligatorio por Edge; `p_owner` text, sesión propietaria obligatoria. Status retorna `schema_version,queue,last_tick,config`. Claim retorna `outcome`, y si CLAIMED `dispatch_id,execution_id,operation_code,cursor_step,lane,continuation,stage_context,recovery_plan,resume`; EMPTY no significa trabajo cerrado. El sandbox usa su offer/claim y pin exactos, no un claim paralelo por el RPC publicado.

| Código | Cuándo | Acción |
|---|---|---|
| DISPATCH_OWNER_INVALID | propietario no válido | recuperar identidad |
| HISTORICAL_ADMISSION_EVIDENCE_REQUIRED | no existe pin de origen | recuperar evidencia; no reclamar histórico |
| NATIVE_HEAD_CHANGED | candidato cambió | reconciliar el head autorizado sin trasladar juicio |
| NATIVE_RESPONSE_AMBIGUOUS | respuesta múltiple | resolver identidad antes de consumir |

Ejemplo de llamada: `{"action":"harness_lifecycle_v1","op":"dispatch_status"}`; el carrier reclama por el mecanismo indicado en su oferta. Ejemplo real de CLAIM PG17 (no equivale a respuesta del RPC publicado):
```json
{
  "claim_ref": "github://cristhianlujan/claude-persona-lf-patch/issues/comments/7789672897",
  "claimed_at": "2026-12-16T23:50:48.488009+00:00",
  "claimed_by": "native:259964988:49935336538",
  "cursor_step": "review_d06_candidate_discovery",
  "dispatch_id": 1,
  "execution_id": "EXEC-NATIVE-49935336538",
  "head_sha": "4cb0dadb50f4febfab3a00f881ab4edfc43afb7c",
  "lease_fence": 1,
  "offer_sha256": "3f4f189e18347f5542e386932cc50ad288bca8c00a10c1da0e0dd023edaa1dba",
  "run_id": "49935336538",
  "status": "CLAIMED"
}
```
Oferta real del segundo paso:
```json
{
  "effect_authority": false,
  "offer": {
    "cursor_step": "review_d06_mode_and_terminal_boundary",
    "dispatch_id": 2,
    "event_sha": "83caa021cbf7c9f1f4d7f3f989082f246062984d",
    "execution_id": "EXEC-NATIVE-49935336538",
    "head_sha": "4cb0dadb50f4febfab3a00f881ab4edfc43afb7c",
    "lane": "GPT_NATIVE",
    "operation_revision_sha256": "095ab3291a9beb0777e5f9e6cc19cda576eed970aaef9f16b1c6a9b318c09b51",
    "run_id": "49935336538",
    "status": "QUEUED"
  },
  "offer_sha256": "594edbb3648c47905385ad4914ca91d6253a6121869f4d052d5fe2d26d8911ab",
  "state": "OPEN"
}
```
Ejemplo de error de fuente: `{"outcome":"BLOCKED","code":"DISPATCH_OWNER_INVALID"}`.

### 1.4 D06 — observación actual y efectos P3

| Campo | Contenido |
|---|---|
| Tipo | Lectura SQL privada y port de polling del candidato |
| Firmas | `plataforma.nucleo_consumo_paquete_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb) RETURNS jsonb`; `private.lf_ci_run_observation_facts_v1(p_observation jsonb,p_expected_subject jsonb) RETURNS jsonb`; candidato `private.lf_d06_package_enforcement_v1(p_contexto jsonb,p_observation jsonb,p_expected_subject jsonb,p_at timestamptz,p_wait_until timestamptz) RETURNS jsonb` |
| Estado | Lector y G05 publicados; consumidor P3 independiente, solo PG17 |
| Ciclo | paquete vigente por ocurrencia; hash en recibo, no reemplaza pines históricos |
| Permisos | privado; ejecución aislada; no grants nuevos |
| Efectos | lectura, devuelve recibo sin autoridad; el port existente lo registra y aplica solo la acción autorizada |

| Parámetro | Tipo | Obligatorio | Descripción | Valores |
|---|---|---|---|---|
| p_contexto | jsonb | sí | contexto gobernado de etapa/evento, no identificador inventado | objeto |
| p_observation | jsonb | no si corrida ausente | evidencia G05 | ci-run-observation/v1 o NULL |
| p_expected_subject | jsonb | sí | sujeto recuperado independientemente de la observación | repositorio, PR, HEAD, run, intento, workflow, check |
| p_at | timestamptz | sí | reloj de la ocurrencia del carrier | actual; futuro solo fixture |
| p_wait_until | timestamptz | sí | límite autorizado preexistente | no sustituye presupuesto de reparación |

`COMPOSED` retorna `manifest,digest,context_authority_verified,effect_authority`; el consumidor retorna `schema_version,node_ref,package_digest,expected_subject,context,observed_at,observation_sha256,observation_projection,selected_rules,shadow,applied,decision,legacy_gate_preserved,terminal_response_allowed,effect_authority,validation_report,wait,receipt_sha256`. Antes de evaluar, el consumidor invoca `private.fn_lf_typed_evidence_payload_valid_v3(p_schema text,p_payload jsonb) RETURNS boolean` con `p_schema='ci-run-observation/v1'` y `p_payload=p_observation`. Ambos parámetros son obligatorios para evidencia presente. La respuesta booleana queda en `observation_projection.g05.verified`; `subject_verified` acredita la correspondencia de los siete campos con el sujeto gobernado. Los dos son booleanos obligatorios cuando existe contexto válido; `schema_version` es el esquema aplicado. Un payload ausente, inválido o ajeno solo permite la proyección conservadora UNDETERMINED, nunca una afirmación no verificada. `fact_authority_verified=false` se conserva: G05 no acredita FACT_PRODUCER, ni concede autoridad de efecto. `validation_report=null` es válido para CI no terminal o éxito; el rechazo PASE requiere el reporte original íntegro. El resultado es determinista, no juicio cognitivo. La vigencia proviene del paquete; NOT_DUE antes de exigibilidad registra sombra. No seleccionar por código de regla. Condiciones y parámetros se evalúan con el Núcleo sobre referencias exactas del paquete. `LEGACY` y `PERMITIR` pasan al gate previo, no autorizan efecto; `ESPERAR` reconsulta el mismo sujeto hasta el límite, sin cerrar; `CORREGIR` devuelve código/acción y reporte completo al recuperador autorizado; `BLOQUEAR` conserva el bloqueo. E5 devuelve espera acotada con todos los FAIL, no PASS.

| Código | Cuándo | Acción |
|---|---|---|
| TIMEOUT_RETRY_CI_PENDING | regla exigible coincide | consultar misma corrida, no cerrar |
| TIMEOUT_RETRY_CI_STALLED | regla exigible detecta atasco | diagnosticar y recuperar por D07 autorizado |
| TESTING_OBLIGATIONS_CI_REJECTED | rechazo exacto PASE | aplicar todas las correcciones del validation_report |
| D06_PACKAGE_UNCLASSIFIED | paquete no verificable | releer paquete y digest |
| D06_RESULT_UNCLASSIFIED | resultado sin clasificación | ESPERAR acotado; recuperar regla/acción y reportar |
| CI_SUBJECT_MISMATCH | observación ajena | recuperar sujeto exacto, no inferir PASS |

Ejemplo ejecutable en la sesión PG17 de P3: `SELECT private.lf_d06_package_enforcement_v1(contexto, observacion, sujeto, transaction_timestamp(), limite);` con los valores del caso de `nucleo_ci/d06_p3_pg17.sql`. El log `D06_P3_CASE` contendrá la respuesta completa y hash. Los ejemplos siguientes son respuestas completas **históricas** del HEAD `7cde8a60d3e85e8a13d32c46d15411f710600bde`, job PASE `154069701134`, corrida `49983417971`; no contienen todavía el nuevo subobjeto G05. No son evidencia del nuevo HEAD ni de activación oficial.

**BLOQUEAR (fixture PG17):**
```json
{
  "wait": null,
  "shadow": [],
  "applied": [
    {
      "code": "TIMEOUT_RETRY_P3_BLOCK",
      "action": "Resolver la condición de prueba y consultar el gate previo.",
      "digest": "698a4519733e3e8e81e2ed1a04d1c8c7a599c521feeef47b87a5c6b08ee33202",
      "effect": "BLOQUEAR",
      "result": "MATCH",
      "revision": 1,
      "rule_code": "ZZT_P3_BLOCK",
      "applicability": "DUE"
    }
  ],
  "context": {
    "effect_scope": "NO_EFFECT",
    "operation_code": "P3_FIXTURE",
    "lifecycle_stage": "E1",
    "event_contract_ref": "fixture/ci-observation",
    "operation_revision_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  },
  "decision": "BLOQUEAR",
  "node_ref": "MODULO.D06",
  "observed_at": "2026-12-31T05:26:28.892859+00:00",
  "package_digest": "a1add3c8d8f0e9b998a5f77013c921da70fc3aeee05ece4e9f11d906897979a8",
  "receipt_sha256": "d0c8eab1651cec6cd61ca233fdab8bf49d21bb06b4762a97f37937e4f5690e2c",
  "schema_version": "LF_D06_PACKAGE_ENFORCEMENT_CANDIDATE_V1",
  "selected_rules": [
    {
      "code": "TIMEOUT_RETRY_P3_BLOCK",
      "action": "Resolver la condición de prueba y consultar el gate previo.",
      "digest": "698a4519733e3e8e81e2ed1a04d1c8c7a599c521feeef47b87a5c6b08ee33202",
      "effect": "BLOQUEAR",
      "result": "MATCH",
      "revision": 1,
      "rule_code": "ZZT_P3_BLOCK",
      "applicability": "DUE"
    }
  ],
  "effect_authority": false,
  "expected_subject": {
    "pr": 37,
    "run_id": "9001",
    "head_sha": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "check_name": "PASE",
    "repository": "fixture/any-repo",
    "run_attempt": 1,
    "workflow_ref": ".github/workflows/pase.yml"
  },
  "validation_report": {
    "verdict": "PASS",
    "failures": [],
    "failure_count": 0
  },
  "observation_sha256": "f0227b3b67dc366b9e8336427c8af8f1819dc382a7f188d78b884ee47ea6fd40",
  "legacy_gate_preserved": true,
  "observation_projection": {
    "facts": {
      "ci_run_age_seconds": 1799,
      "ci_observation_state": "TERMINAL_PASS"
    },
    "reason": "CI_TERMINAL_SUCCESS",
    "source_kind": "CALLER_EVIDENCE",
    "effect_authority": false,
    "validation_report": null,
    "fact_authority_verified": false
  },
  "terminal_response_allowed": false
}
```

**E5 (fixture PG17, resultado sin clasificación):**
```json
{
  "wait": {
    "until": "2026-12-31T05:27:28.892859+00:00",
    "next_action": "RECONSULT_SAME_SUBJECT",
    "retry_allowed": true
  },
  "shadow": [],
  "applied": [],
  "context": {
    "effect_scope": "NO_EFFECT",
    "operation_code": "P3_FIXTURE",
    "lifecycle_stage": "E1",
    "event_contract_ref": "fixture/unclassified",
    "operation_revision_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  },
  "decision": "ESPERAR",
  "node_ref": "MODULO.D06",
  "observed_at": "2026-12-31T05:26:28.892859+00:00",
  "package_digest": "b7f6bc0a96abc493b3f098acab5b770c86f925e28d4e67e5a3eebb8265fe92e2",
  "receipt_sha256": "cc63c1d81db7cf5b8a12073b65ec8cb119cd75e016dcb44352cd07e75b66659c",
  "schema_version": "LF_D06_PACKAGE_ENFORCEMENT_CANDIDATE_V1",
  "selected_rules": [
    {
      "code": "TIMEOUT_RETRY_CI_PENDING",
      "action": "Consultar la misma corrida exacta o recuperar evidencia vigente; mantener ESPERAR y no cerrar el turno.",
      "digest": "507751f5900c38edc5a6e682d97c0dbbbde15c9f4c22cb173a458fcd6ffbc9bf",
      "effect": "ESPERAR",
      "result": "UNCLASSIFIED",
      "revision": 1,
      "rule_code": "ENF_CI_PENDING",
      "applicability": "UNCLASSIFIED"
    },
    {
      "code": "TESTING_OBLIGATIONS_CI_REJECTED",
      "action": "Aplicar todas las correcciones del validation_report de PASE y volver a empujar, sin repetir el juicio del PR ni cerrar el turno.",
      "digest": "0293d644577a6634122f24b2c8ec8190ff905e517250841c9e125466a6ecedc6",
      "effect": "CORREGIR",
      "result": "UNCLASSIFIED",
      "revision": 1,
      "rule_code": "ENF_CI_REJECTED",
      "applicability": "UNCLASSIFIED"
    },
    {
      "code": "TIMEOUT_RETRY_CI_STALLED",
      "action": "Diagnosticar y recuperar la corrida mediante D07 autorizado; conservar el mismo alcance.",
      "digest": "543e18e5ffbd8053f8c5883e1220b7821760b9721bca7c20c5d4dcca13e2acd7",
      "effect": "CORREGIR",
      "result": "UNCLASSIFIED",
      "revision": 1,
      "rule_code": "ENF_CI_STALLED",
      "applicability": "UNCLASSIFIED"
    }
  ],
  "effect_authority": false,
  "expected_subject": {
    "pr": 37,
    "run_id": "9001",
    "head_sha": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    "check_name": "PASE",
    "repository": "fixture/any-repo",
    "run_attempt": 1,
    "workflow_ref": ".github/workflows/pase.yml"
  },
  "validation_report": {
    "verdict": "FAIL",
    "failures": [
      {
        "code": "TIMEOUT_RETRY_CI_PENDING",
        "action": "Consultar la misma corrida exacta o recuperar evidencia vigente; mantener ESPERAR y no cerrar el turno.",
        "domain": "rule",
        "result": "UNCLASSIFIED",
        "rule_code": "ENF_CI_PENDING"
      },
      {
        "code": "TESTING_OBLIGATIONS_CI_REJECTED",
        "action": "Aplicar todas las correcciones del validation_report de PASE y volver a empujar, sin repetir el juicio del PR ni cerrar el turno.",
        "domain": "rule",
        "result": "UNCLASSIFIED",
        "rule_code": "ENF_CI_REJECTED"
      },
      {
        "code": "TIMEOUT_RETRY_CI_STALLED",
        "action": "Diagnosticar y recuperar la corrida mediante D07 autorizado; conservar el mismo alcance.",
        "domain": "rule",
        "result": "UNCLASSIFIED",
        "rule_code": "ENF_CI_STALLED"
      }
    ],
    "failure_count": 3
  },
  "observation_sha256": "e7eacce3639d7e93f09651fbcfa5bb4df8c75dc213b93ea83674a69a5bb2e5a4",
  "legacy_gate_preserved": true,
  "observation_projection": {
    "facts": {
      "ci_run_age_seconds": 1,
      "ci_observation_state": "NONTERMINAL"
    },
    "reason": "CI_NONTERMINAL",
    "source_kind": "CALLER_EVIDENCE",
    "effect_authority": false,
    "validation_report": null,
    "fact_authority_verified": false
  },
  "terminal_response_allowed": false
}
```
 Los ejemplos reales de continuidad pre-P3 están en §§1.3 y 1.5. P3 usa el port `poll_current(observe,consume,record,expected_subject,legacy,deadline,interval)` con callbacks autorizados; no acepta un transportista que se autoconceda permisos.

### 1.5 Entregar resultado: G05 y recorder canónico

| Campo | Contenido |
|---|---|
| Tipo | Transporte Issue sandbox, registrador; Edge lifecycle en ruta publicada |
| Firmas | sandbox `public.lf_record_native_sandbox_step_v1(text,text,text,jsonb,text)`; publicada `public.lf_execution_transition_decide_v1(p_execution_id text,p_step_id text,p_event text,p_occurrence jsonb,p_facts jsonb,p_evidence_refs jsonb) RETURNS jsonb` |
| Estado | Registrador sandbox probado en #6026; transición publicada; adaptador universal P5 pendiente |
| Ciclo | CLAIM → EVALUATE → CONSUMED; nunca sustituir pin/fence/recibo |
| Permisos | sandbox aislado / Edge OIDC; no escrituras directas a ledger |
| Efectos | persistencia canónica de evaluación, recibo y cursor por su autoridad; no efecto del negocio |

Transición: ejecución y paso exactos (text), evento (text ADMIT/ENTER/PRODUCE/RESUME/RETRY/COMPLETE según contrato), ocurrencia, facts y refs (jsonb objetos). Edge prepara autoridad y request hash; no admitir hecho solo por URI. G05 `private.fn_lf_typed_evidence_payload_valid_v3(p_schema text,p_payload jsonb) RETURNS boolean` valida el esquema registrado antes de lo cognitivo; no concede autenticidad. En la ruta sandbox, la respuesta se publica por el protocolo `LF_NATIVE_DISPATCH_RESPONSE_V1` con binding inalterado, request_comment_id, material JSON y digest; el carrier comprueba identidad y consume. Para cualquier esquema de trabajo se usa el G05 exacto del contrato, no un supuesto esquema universal de P5.

| Código | Cuándo | Acción |
|---|---|---|
| NATIVE_CONTRACT_CLAIM_READBACK_REQUIRED | claim/pin no coincide | releer claim y contrato |
| NORMATIVE_OCCURRENCE_NOT_PREPARED | falta preparación canónica | preparar por la ruta autorizada |
| NORMATIVE_LEDGER_REF_UNRESOLVED | ref no pertenece a ejecución | recuperar recibo del ledger |
| LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED | efecto no autorizado | no escribir; pedir decisión competente si corresponde |

Ejemplo real de binding EVALUATE:
```json
{
  "contract_pin_sha256": "5f1766d4d5104b179c51e9913381ed51ecdddb80a57dbadd3c8b41291a55b614",
  "cursor_step": "review_d06_candidate_discovery",
  "dispatch_claim_sha256": "908f0ede801434c0f3caac7df3039ff85e5e8af03bb15d2c5f84a13f6399d240",
  "dispatch_id": 1,
  "event_sha": "83caa021cbf7c9f1f4d7f3f989082f246062984d",
  "execution_id": "EXEC-NATIVE-49935336538",
  "head_sha": "4cb0dadb50f4febfab3a00f881ab4edfc43afb7c",
  "lease_fence": 1,
  "mandate_sha256": "5a9eb58e2d92682a8a6a880cd0634e4451a12396b3844046e3c29a1bc92c31f5",
  "offer_sha256": "3f4f189e18347f5542e386932cc50ad288bca8c00a10c1da0e0dd023edaa1dba",
  "parent_execution_id": "EXEC-NATIVE-49935336538",
  "phase": "EVALUATE",
  "pr_number": 6026,
  "run_id": "49935336538",
  "tracking_issue": 5687
}
```
Respuesta real completa del primer consumo:
```json
{
  "artifact_sha256": "b18227ba2540f58be9a2d8b09f86c6294b5095e2dbf32e2251f20cfcf38c5003",
  "attempt_id": 1,
  "contract_pin_sha256": "5f1766d4d5104b179c51e9913381ed51ecdddb80a57dbadd3c8b41291a55b614",
  "dispatch_claim_sha256": "908f0ede801434c0f3caac7df3039ff85e5e8af03bb15d2c5f84a13f6399d240",
  "dispatch_id": 1,
  "effect_authority": false,
  "evaluation_sha256": "9b90e2872b877ae70b7a6d6a4ac636e8772ade732336e183d220387c4eb6f5cf",
  "evidence_ref": "github://cristhianlujan/claude-persona-lf-patch/issues/comments/7789706401",
  "execution_id": "EXEC-NATIVE-49935336538",
  "execution_state": {
    "closed_state": "ACTIVE",
    "continuation": {
      "code": "RESUMABLE",
      "decision": "SAME_EXECUTION",
      "execution_id": "EXEC-NATIVE-49935336538",
      "lease_live": false,
      "operation_code": "OP_NATIVE_49935336538",
      "schema_version": "LF_EXECUTION_CONTINUATION_V1",
      "status": "IN_PROGRESS"
    },
    "cursor_step": "review_d06_mode_and_terminal_boundary",
    "effect_authority": false,
    "execution_id": "EXEC-NATIVE-49935336538",
    "lease": {
      "fence": 1,
      "held": false
    },
    "ledger": {
      "attempts": 1,
      "head_sha256": "0ad4784b680e23ae488423e06e63d7fbd774bde05832189a2a0003c1f0d9a9d8",
      "last_attempt_id": 1
    },
    "operation_code": "OP_NATIVE_49935336538",
    "resumable": true,
    "schema_version": "LF_HARNESS_EXECUTION_STATE_V1",
    "state": "READY",
    "state_basis": "CANONICAL_EXECUTION_PINS",
    "status": "IN_PROGRESS",
    "steps_clean": 1,
    "steps_total": 2
  },
  "independence_attested": false,
  "lease_fence": 1,
  "native_judgment_sha256": "3ecf3975d3d5facb8a316d43105248a17a6333fccd326f44d37dac4862b06e04",
  "next_cursor": "review_d06_mode_and_terminal_boundary",
  "next_offer": {
    "effect_authority": false,
    "offer": {
      "cursor_step": "review_d06_mode_and_terminal_boundary",
      "dispatch_id": 2,
      "event_sha": "83caa021cbf7c9f1f4d7f3f989082f246062984d",
      "execution_id": "EXEC-NATIVE-49935336538",
      "head_sha": "4cb0dadb50f4febfab3a00f881ab4edfc43afb7c",
      "lane": "GPT_NATIVE",
      "operation_revision_sha256": "095ab3291a9beb0777e5f9e6cc19cda576eed970aaef9f16b1c6a9b318c09b51",
      "run_id": "49935336538",
      "status": "QUEUED"
    },
    "offer_sha256": "594edbb3648c47905385ad4914ca91d6253a6121869f4d052d5fe2d26d8911ab",
    "state": "OPEN"
  },
  "receipt_sha256": "4c9507ebeaf4fc96b90039293a06244b4d764a02cba2077e563d9881f51fb430",
  "state": "CONSUMED",
  "step_id": "review_d06_candidate_discovery"
}
```
Ejemplo de error según fuente: `NORMATIVE_OCCURRENCE_NOT_PREPARED`; no inventar un recibo o reabrir un contrato.

### 1.6 D07, continuación y cierre/retiro del trabajo

`lf_d07_recorded_step_recovery_v1` admite `SHADOW` con `applied=false` y `ENFORCED` con `applied=true`. En exigible, identidad, operación, evento, paso y decisión deben coincidir con el material sellado. Ante BLOCK o REPAIR del intento fallido vigente, consumir la orden OFFERED con su plazo y acción por el mismo portador. Si falta, cotejar digest, cursor, estado durable y última secuencia de ambos modos. Nunca reiniciar presupuesto ni interpretar la orden como autorización de efecto.

| Campo | Contenido |
|---|---|
| Tipo | RPC de readback/continuación y recorder de la operación |
| Firma | `public.lf_execution_continuation_decide_v1(p_execution_id text) RETURNS jsonb`; `public.lf_execution_stage_context_v1(p_execution_id text,p_step_id text,p_event text) RETURNS jsonb` |
| Estado | Publicados; D07 no se modifica en P3 |
| Ciclo | misma ejecución o sucesor autorizado; conservar historial y presupuesto |
| Permisos | readback gobernado / Edge; cierre por registrador competente |
| Efectos | readback no escribe; D07 aplica únicamente corrección autorizada, revalida y devuelve al cursor |

Parámetros: execution_id y step_id exactos (text), event declarado (text). Continuación devuelve schema_version, execution_id, status, operation_code, lease_live, decision, code y changed_pending_steps cuando aplica. El cierre lo acredita el recorder y no el estado de la cola. No hay retiro universal de agentes instalado: retirar el trabajo significa liberar su lease, cerrar sus despachos y comprobar ejecución terminal; retirar la capacidad/agente exige sucesión gobernada y P5.

| Código | Cuándo | Acción |
|---|---|---|
| RESUMABLE / LEASE_LIVE | pendiente o lease vigente | conservar mismo ID; continuar o esperar |
| OPERATION_REVISION_INCOMPATIBLE | cambia contrato pendiente | sucesor gobernado con evidencia |
| EXECUTION_STATUS_COMPLETED | cierre previo | verificar, no reclamar |
| RECOVER_CANONICAL_PARENT_CONTRACT | cierre local | recuperar padre; no declarar cierre global |

Ejemplo real de continuación/fin:
```json
{
  "code": "EXECUTION_STATUS_COMPLETED",
  "decision": "NOT_CONTINUABLE",
  "execution_id": "EXEC-NATIVE-49935336538",
  "lease_live": false,
  "operation_code": "OP_NATIVE_49935336538",
  "schema_version": "LF_EXECUTION_CONTINUATION_V1",
  "status": "COMPLETED"
}
```
Readback terminal real:
```json
{
  "contracts_consumed": 2,
  "effect_authority": false,
  "execution_id": "EXEC-NATIVE-49935336538",
  "lease_held": false,
  "next_action": "RECOVER_CANONICAL_PARENT_CONTRACT",
  "next_cursor": null,
  "open_dispatches": 0,
  "parent_completion_attested": false,
  "repair_contracts_consumed": 0,
  "scope": "LOCAL_PINNED_OPERATION_ONLY",
  "state": "TERMINAL_READBACK_VERIFIED",
  "terminal_response_allowed": false
}
```
Ejemplo de error/estado de fuente: `{"schema_version":"LF_EXECUTION_CONTINUATION_V1","execution_id":"<id inexistente>","decision":"NOT_FOUND"}`.


### 1.7 Integración candidata en vivo (transportista nativo autorizado)

| Campo | Contenido |
|---|---|
| Tipo | Funciones Python internas del carrier existente; no RPC público ni nuevo workflow |
| Firma exacta | `consume_live_ci(receiver,eid,init,wait_policy) -> dict`; `ActionsObservation.expected() -> dict`; `ActionsObservation.observe(subject) -> dict o None`; `record_pin(receiver,eid,revision,payload) -> dict` |
| Estado | CANDIDATO P3 independiente v0.5.1; no activado en producción |
| Versión y ciclo | v1 candidato; un sujeto por ejecución, descubrimiento mientras no haya corrida, run/intento fijados una vez resueltos; reconsulta acotada |
| Permisos | GET de Actions con el token existente del job nativo (actions:read); escritura solo en PG17 aislado, autoridad ya admitida; sin credenciales nuevas ni grants |
| Efectos | Añade recibo al ledger de pines ARTIFACT de la misma ejecución; el recorder leased conserva sus referencias; no consume contrato ni concede efecto por sí solo |

| Parámetro | Tipo | Obligatorio | Descripción | Valores válidos |
|---|---|---|---|---|
| receiver | objeto | sí | port autenticado actual, incluye repo, PR, HEAD, branch y run | carrier nativo existente |
| eid | text | sí | ID exacto admitido | IN_PROGRESS, mismo run |
| init | dict | sí | snapshot/pines devueltos por admisión | revisión verificada |
| wait_policy | dict | sí | presupuesto del carrier | window, windows, ttl, wait_limit, hard_limit |
| subject | dict | sí | identidad independiente de la observación | repositorio, PR, head, workflow, check, run/intento |
| revision | text | sí | pin OPERATION_REVISION | sha256 |
| payload | dict | sí | recibo y observación originales | ejecución, HEAD, source_refs, source_fault, receipt, effect_authority=false |

**Respuesta:** consume_live_ci retorna receipt (object obligatorio, recibo P3 completo) y records (array obligatorio de referencias verificadas). expected retorna subject (objeto de siete campos §1.4); run_id/run_attempt son null hasta resolver un único run. observe retorna el esquema G05 o null; nunca recibe un PASS declarado por el solicitante. record_pin retorna key (string), sha256 (string), receipt_sha256 (string), package_digest (string), decision (string), effect_authority (boolean false), todos obligatorios. Se verifica con SELECT independiente y después de `lf_harness_record_step_leased_v1` en evidence_payload.d06_ci_receipts.

| Código | Cuándo | Acción |
|---|---|---|
| D06_CI_PAGINATION_INCOMPLETE | listado no completo | recuperar las páginas de la misma consulta |
| D06_CI_WORKFLOW_UNRESOLVED | workflow no coincide | resolver el descriptor con el contrato |
| D06_CI_CONTEXT_UNVERIFIED | pin o contexto ajeno | recuperar admisión y revisión |
| D06_CI_CANONICAL_RECEIPT_MISMATCH | digest no coincide | releer paquete/recibo; no consumir |
| D06_CI_RECEIPT_NOT_RECORDED | recorder no acredita persistencia | recuperar por el mismo ledger |
| D06_CI_LEASED_RECORDER_READBACK_MISMATCH | referencia no persistida en el paso | recuperar recibo exacto; no cerrar |
| D06_CI_CONTINUATION_REQUIRED | ESPERAR/CORREGIR/BLOQUEAR | conservar acción y reporte, no cerrar; D07 según autorización |

**Ejemplo de lectura real histórica:** run PASE 49977632513 de #6026, HEAD ab94af8078c9983c6a40bef2ad42925c795c9d4a, intento 1. La consulta GET `repos/cristhianlujan/claude-persona-lf-patch/actions/runs/49977632513/attempts/1/jobs?per_page=100` devuelve job PASE, run_id 49977632513, head_sha exacto, status completed, conclusion success. Este es un ejemplo de origen, no una observación vigente ni un recibo v0.5.1. El candidato imprime `D06_LIVE_CI_READBACK` con el recibo completo y su pin; el run exacto del nuevo SHA acredita la respuesta efectiva. Error: si el job es de otro SHA, observe retorna null, G05 lo proyecta UNDETERMINED y la regla aplicable devuelve ESPERAR con su acción. No fabricar ejemplo de ejecución oficial.

**Compatibilidad:** con el paquete CI vacío, LEGACY delega al gate y al recorder anteriores sin cambiar el resultado. PERMITIR tampoco omite el gate; BLOQUEAR no lo invoca. Los fixtures BLOQUEAR/PERMITIR se publican solo dentro del ROLLBACK en PG17; control 19 exige TRANSVERSAL en AMBITO/GLOBAL, por lo que se anclan a ETAPA.ADMISION/HEREDA y se verifica su efectividad en MODULO.D06. No se cambia ese control para crear una regla local oficial.

### 1.8 P3b — CI verificada y salida automática (2026-12-17, PR #6055)

| Campo | Contenido |
|---|---|
| Pieza / versión | D06 P3b; documento 0.4; #6055, candidato sin desplegar |
| Consumidores | D06: decisión y relectura; D07: acciones de reparación; bridge nativo: tick y recibo |
| Acción Edge | `harness_lifecycle_v1`, `op=transition_decide` |
| Firma existente | `public.lf_execution_transition_decide_v1(p_execution_id text,p_step_id text,p_event text,p_occurrence jsonb DEFAULT '{}',p_facts jsonb DEFAULT '{}',p_evidence_refs jsonb DEFAULT '{}') RETURNS jsonb` |
| Preflight | `public.lf_d06_ci_context_v1(p_execution_id text,p_step_id text,p_run_id text DEFAULT NULL,p_observation jsonb DEFAULT NULL) RETURNS jsonb` |
| Autenticación | Issue `lf-profile-resume-governed` → OIDC → Edge → service_role. RPC de contexto solo service_role; funciones privadas sin acceso directo de clientes. |
| Efectos | Contexto solo lectura; transición usa el recorder append-only existente; sin autoridad de efecto; legacy BLOCK prevalece. No tablas, columnas ni workflow nuevos. |

**Parámetros** (se conservan los de la transición anterior):

| Nombre | Tipo | Obligatorio | Descripción |
|---|---|---|---|
| execution_id / step_id / event | text | sí | ejecución y paso gobernados; ENTER/RESUME/etc. según contrato |
| ci_run_id | string numérico o entero positivo | cuando se solicita CI por primera vez | Solo identificador de corrida. El servidor recupera repo, PR, HEAD, workflow, evento e intento. |
| event_id | text URI | no | ocurrencia preparada por el recorder; el bridge la conserva en relecturas |
| facts / evidence_refs | JSON objeto | no | contrato existente, sin campos de confianza CI; no se admite ci_run_observation, d06_ci_server, verified, expected_subject ni source_verified declarados |
| p_observation (preflight) | JSON G05 | no; solo Edge service_role | observación recuperada por servidor; null para resolver contexto inicial |

**Flujo:** 1. Recuperar ejecución y sujeto desde `lf_d06_ci_context_v1` (repo, PR y HEAD del carrier, intento anterior del recibo si existe; la solicitud solo nombra la corrida). 2. `verified_ci_run.ts` usa lectura pública servidor con GitHub API (patrón `run-creacion-perfil-lf/index.ts` githubJson y `verified_proof_evidence.ts`), verifica identidad de la corrida, PR actual, workflow, evento, estado, conclusión y todos los jobs del intento con paginación. 3. Ante fallo de lectura, reusar el lector autenticado compartido de broker v2 (`_shared/lf_github_actions_reader.ts`); comprobar pertenencia de la instalación al repo. Las credenciales son solo de servidor (`GITHUB_TOKEN` / `GH_TOKEN`, nombres ya usados por el readback); si no existen o no tienen permiso, registrar el fallo y conservar la salida acotada. No se amplía el endpoint P0 ni se aceptan tokens de caller. 4. Construir `ci-run-observation/v1`; ejecutar G05 real por preflight y confirmar sujeto. 5. Invocar transición oficial con envelope privado del servidor; SQL revalida G05 y el sujeto, calcula P3 desde Núcleo y persiste recibo. 6. `scripts/lf_profile_native_resume.py::harness_ci_dispatch_ticks` consume automáticamente el siguiente tick, renueva OIDC y conserva el run y la ocurrencia. 7. D06 devuelve la decisión o acción D07 dentro del presupuesto autorizado; no crea autoridad de escritura.

**Salida de espera (punto 11):** el recibo fija `deadline`, `wait.next_tick_at`, `wait.until`, `retry_allowed`, `next_action`, `backoff_seconds`, `timeout_code` y `timeout_action`. El siguiente tick vuelve a leer exactamente la misma corrida. El plazo no se extiende; se acota por lease, la ventana de transporte del carrier (150 s, valor de referencia del native_wait_policy existente) y el umbral de antigüedad del Núcleo (no literal de negocio). El bridge no devuelve WAIT como cierre. En vencimiento, se emite CORREGIR con acción y recibo D07, sin autorizar efectos ni relanzar una corrida sin la ruta competente. Un fallo del propio Edge/DB impide acreditar el tick; se devuelve frontera de transporte explícita, nunca un PASS fabricado.

| Escenario | Salida cuando la regla aplica | Acción |
|---|---|---|
| Sin regla exigible / sombra | LEGACY | mismo gate; sombra registra |
| En curso dentro del plazo | ESPERAR | relectura automática de la misma corrida en siguiente tick |
| En curso al alcanzar NUCLEO.CI_STALL_AFTER_SECONDS | CI_STALLED / CORREGIR | D07 diagnosticar y relanzar la corrida por ruta autorizada |
| Fallo terminal | CORREGIR | todos los jobs y pasos fallidos, con IDs y conclusiones |
| Lector caído / rate limit | ESPERAR | respaldo instalación y backoff 5, 10, 20, hasta 30 s, limitado por el plazo |
| Lector o espera vencidos | CORREGIR | D07 recuperar lectura/continuación, con acción exacta, sin otra espera |
| HEAD, PR, intento u otro sujeto ajeno | REJECTED (fuente), CORREGIR si exigible | no usar observación ni conceder efecto; reconciliar identidad |
| Guarda previa bloqueante | BLOQUEAR (legacy) | conservar causa previa, incluso ante PERMITIR |

**Respuesta**: `LF_EXECUTION_TRANSITION_DECISION_V1` conserva los campos anteriores e incluye opcionalmente `d06_ci` (`LF_D06_TRANSITION_CI_V1`). Sus campos: schema_version (string), package_digest (hash o null si no clasificable), source_kind (CALLER_EVIDENCE, clasificación del hecho existente), server_source (SERVER_GITHUB_PUBLIC / SERVER_BROKER_V2_INSTALLATION_READER / null), source_verified (boolean), source_state (VERIFIED/UNAVAILABLE/REJECTED), g05_verified (boolean), requested_run_id (string), expected_subject (JSON o null), deadline (timestamp), failure_streak (integer), source_reason (string), report_source (string o null), source_refs/read_failures (arrays), package_evaluation (recibo P3 completo), decision/transition_decision/legacy_decision (strings), legacy_gate_preserved (true), applied (array), validation_report (objeto con verdict, failures, failure_count), wait/repair (objetos o null), terminal_response_allowed=false, effect_authority=false y receipt_sha256 (hash). El hash externo incorpora el objeto íntegro; mismo recorder `decision_material`. El preflight retorna state READY/NOT_APPLICABLE/REJECTED, subject, deadline, stall_after_seconds, failure_streak, g05_verified y subject_verified cuando aplica. Los hashes se verifican en PG17.

| Código | Cuándo | Acción |
|---|---|---|
| TIMEOUT_RETRY_CI_READER_RETRY | fallo transitorio | releer mismo sujeto en siguiente tick con backoff y respaldo |
| TIMEOUT_RETRY_CI_READER_EXHAUSTED | venció presupuesto del lector | D07 recuperar lectura y revalidar |
| TIMEOUT_RETRY_CI_WAIT_EXPIRED | venció plazo del carrier | D07 recuperar continuación; relanzar por ruta autorizada si corresponde |
| TIMEOUT_RETRY_CI_STALLED | antigüedad exigible alcanzada | D07 diagnosticar atasco y relanzar corrida autorizada |
| TIMEOUT_RETRY_CI_OBSERVATION_INVALID | G05 o sujeto no coincidente | reconciliar identidad, no consumir evidencia ajena |
| TESTING_OBLIGATIONS_CI_JOB_FAILED / TESTING_OBLIGATIONS_CI_STEP_FAILED | fallo observado en Actions | corregir job/paso exacto y revalidar |
| CI_CALLER_OBSERVATION_FORBIDDEN | material declarado por caller | enviar solo ci_run_id |
| D06_P3B_PREDECESSOR_DRIFT / D06_P3B_TRAIN_AUTHORITY_REQUIRED | deriva/ausencia autoridad | reconciliar definición o recuperar ejecución Train autorizada |

**Ejemplo de solicitud** (fixture, no producción): `{"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","op":"transition_decide","execution_id":"ZZT-P3B","step_id":"intake","event":"ENTER","ci_run_id":"9001"}`. El PASE imprime el resultado completo `D06_P3B_CASE` y comprueba el hash del paquete y la fila del recorder. Los tests Deno fijan el proveedor; las pruebas de dispatch ticks ejecutan la reconsulta sin nueva intervención. Respuesta de fallo conserva todos los campos de primer nivel, no se confunde una proyección con el recibo completo.

**Límites:** el reporte FAIL derivado de GitHub Jobs/Steps es fuente servidor y queda marcado `GITHUB_ACTIONS_JOBS_AND_STEPS`; no se presenta como el validation_report original interno de PASE. No se trunca un reporte excesivo para fabricar un PASS: se rechaza con sus referencias y acción D07. La reconsulta conserva run/attempt fijados; un relanzamiento que produzca sucesor se reconcilia mediante la ruta D07 competente. La autorización de relanzar, consumo productivo de las reglas (P2c) y prueba post-Train no se confunden con el candidato. El token de instalación se verifica en el runtime; la prueba simulada no acredita su disponibilidad real. Sin modificación de permisos de workflow.

**Readback tras Train autorizado:** verificar migración `20261217073517`, funciones y ACL, despliegue Edge mediante ruta exacta existente, política CONDITIONAL intacta, lectura de corrida real exacta, G05, ticks automáticos y recibo íntegro, más negativo de HEAD distinto y respaldo real si procede. No ejecutar efectos ni promover reglas sin autorización.

### 1.9 P4 — Validación determinista por paso (#6066, Issue #6065)

**Versión y alcance.** Lote 2 candidato sobre el merge de #6058 (`20922a86`). La migración `20261217213147_lf_d06_live_validation_v1.sql` registra el tipo VALIDATOR y tres revisiones. Calificación, activación por Train, publicación de reglas y readback siguen pendientes de sus autoridades. Las pruebas de esta sección usan PostgreSQL 17 aislado. El registro de una revisión por sí solo no la hace exigible.

#### 1.9.1 Selección interna

`private.lf_d06_validation_plan_v1(p_execution_id text, p_step_id text, p_event text) → jsonb` · Invocación interna de D06, sin permiso RPC directo. Los tres argumentos identifican la ejecución, paso y evento registrados. El contexto de `public.lf_execution_stage_context_v1` y el catálogo `private.lf_lifecycle_stages_v1` determinan etapa y base normativa.

| Campo de respuesta | Interpretación |
|---|---|
| `state`, `basis`, `node`, `at_utc` | PLANNED con CURRENT o PINNED. CURRENT puede usar el módulo hijo directo que declara el contrato en `output_payload.nucleo_nodo`. PINNED conserva el nodo y la fecha del manifiesto de admisión. |
| `package_digest`, `pin_digest`, `context_sha256`, `digest` | Paquete releído, referencia histórica si aplica, contexto y SHA-256 del plan sin `digest`. Se comparan regla, versión, hash y parámetros con el pin antes de evaluar. |
| `DUE`, `SHADOW`, `NOT_APPLICABLE` | Grupos por regla y ruta de condición, con nodo de origen, efecto, código, hecho, referencia y componente resuelto. El Núcleo decide herencia y momento. Un componente nulo se conserva para informar el fallo. |
| `schema`, `registry_sha256` | Esquema permitido por el evento del paso. Con varios esquemas, el paso declara `output_payload.evidence_schema_version`. Con uno solo se usa ese. El llamante no elige el esquema. |

**Sin reglas y plan inválido (R1).** La selección comprueba los hechos de las condiciones publicadas del paquete contra `nucleo_hechos` y el registro VALIDATOR. Si falta el contrato de paso, todavía se consulta la etapa para detectar reglas heredadas. Una etapa sin nodo mapeado no aporta reglas. PINNED conserva la selección de admisión.

| Caso observado en PG17 con `uncontracted` y `ENTER` | Resultado |
|---|---|
| Sin reglas P4 | El plan devuelve `PLANNED`, `reason = NO_VALIDATOR_RULES`, tres listas vacías y digest. El ejecutor devuelve `SKIPPED`, `PRESERVE` y `validation_report = null`. D06 conserva `ALLOW_WITH_UNDETERMINED` y el formato previo del recibo. |
| Solo sombra | El fallo queda en `shadow_report`. Se conserva la decisión anterior. |
| Con G05 exigible y sin contrato activo | El plan devuelve `INVALID`. El reporte devuelve `FAIL` en el dominio `plan` con `TESTING_OBLIGATIONS_LIVE_PLAN` y la acción «Releer el contexto y el paquete exacto del nodo sin sustituir el pin.» D06 devuelve `BLOCK`. |

**Alta de una variante.** Declarar un hecho booleano de `plataforma.nucleo_hechos` y su vocabulario. La ficha de la regla vincula cada hecho controlado en `aplicabilidad.groups[].fact_resolver_refs` a `VALIDATOR/<hecho>/<revision_sha256>`. Recuperar el SHA de `private.lf_component_revisions_v1` para esa clave e interfaz `LF_DETERMINISTIC_VALIDATOR_V1`. Calificar y activar la revisión por L09. Proponer y evaluar la regla con su productor, revisor, código de resultado y acción de `plataforma.nucleo_errores`. Comprobar sombra antes de exigirla. Para retirar, deprecar o suceder por la ruta de la regla y conservar revisiones y recibos históricos. Una revocación invalida el resolutor. El adaptador comprueba tipo, interfaz, activación, firma estática y huella de definición. Las implementaciones nuevas requieren código revisado. Cambiar la aplicabilidad de una implementación existente solo requiere datos gobernados.

#### 1.9.2 Validar y decidir

`public.lf_execution_transition_decide_v1(p_execution_id text, p_step_id text, p_event text, p_occurrence jsonb = '{}', p_facts jsonb = '{}', p_evidence_refs jsonb = '{}') → jsonb`. Usar el transporte autenticado y la preparación/reutilización de §1.8. Enviar la evidencia en `facts.evidence_payload`. El servidor construye la ocurrencia y la observación CI. Se conservan los límites de 4096 bytes de ocurrencia y 16000 por objeto de hechos y referencias. Validar la forma no acredita autoría ni concede efectos.

Ejemplo mínimo de los argumentos del ensayo negativo en la DB desechable, mediante el adaptador de prueba `private.p4_call` que aporta el transporte de prueba.

```sql
SELECT private.p4_call('local','{}'::jsonb);
```

`private.lf_d06_validation_run_v1(p_execution_id text, p_step_id text, p_event text, p_payload jsonb, p_structural jsonb) → jsonb` recibe de D06 el payload y el resultado real de la guarda estructural. PASE invoca esta misma función en PG17. Se ejecutan G05 (`live_evidence_valid`), la guarda de transición (`live_transition_valid`) y la coincidencia del pin (`live_step_pin_valid`) según la ficha. Cada grupo emite su resultado por separado. El plan, los hashes de entrada y guarda, la decisión y ambos reportes quedan en `decision_material.live_validation`. Verificar `private.lf_sha256_jsonb_v1(decision_material) = receipt_sha256` en el recorder existente. Sin grupos ejecutables o en admisiones históricas sin instantánea se mantiene el contrato anterior sin acreditar un PASS de P4.

| Resultado | Acción del consumidor |
|---|---|
| `PRESERVE` | Conservar la decisión existente. Leer `shadow_report` por separado. Un fallo de sombra carece de efecto. |
| `CORREGIR` → `REPAIR` | Aplicar todas las acciones a la misma ocurrencia y revalidar antes de lo cognitivo. Conservar cualquier BLOCK anterior. |
| `BLOQUEAR` → `BLOCK` | Resolver el bloqueo y recuperar el mismo contrato. La falta de validador, una excepción o un plan inválido impiden avanzar. |
| `ESPERAR` de CI → `WAIT` | Solo por P3b con `until`, `next_tick_at` y `RECONSULT_SAME_SUBJECT`. Al vencer, corregir o respetar el BLOCK canónico de D07. P4 no abre otra espera. |

Las acciones están en `failures[].action` y `detail.action`. Para los códigos `TESTING_OBLIGATIONS_LIVE_*`, SHAPE pide corregir el payload, TRANSITION resolver los códigos estructurales, PIN reconciliar la admisión, PLAN releer el paquete exacto, UNAVAILABLE recuperar hecho, esquema, interfaz y revisión y ERROR reparar el dominio. Los dominios incompletos figuran además en `domains_not_run`. Con FAIL exigible se omite el consumo posterior de la ocurrencia reutilizada y el adaptador Python `run_layers` deja el contador cognitivo en cero. Se conserva la orden CI de D07 con su presupuesto. Un fallo de forma por sí solo no emite una orden CI.

#### 1.9.3 Respuestas y recibos observados

Ejecución local PG17.12, `ZZT-P4`, evento `ENTER`. Proyección literal de `live_validation.validation_report` del paso `local` con el payload de [ci_rejected.json](../../../sandbox/lf_contract_gate_test/nucleo_ci/r_p2b/ci_rejected.json) completo, válido para el esquema `LF_NUCLEO_RULE_REQUEST_V1`. Se conservó `ALLOW_WITH_UNDETERMINED`.

```json
{
  "name": "d06-live-due",
  "domains": {
    "P4_LOCAL/[]": "PASS",
    "P4_SHAPE/[]": "PASS"
  },
  "verdict": "PASS",
  "failures": [],
  "failure_count": 0,
  "schema_version": "lf-validation-report/v1",
  "domains_not_run": []
}
```

Con `{}` en el mismo paso se obtuvo `REPAIR`. En el paso `guarded` con ese payload se conservó `BLOCK` y se obtuvieron ambos fallos en una llamada.

```json
{
  "name": "d06-live-due",
  "domains": {
    "P4_LOCAL/[]": "FAIL",
    "P4_SHAPE/[]": "FAIL"
  },
  "verdict": "FAIL",
  "failures": [
    {
      "code": "TESTING_OBLIGATIONS_LIVE_TRANSITION",
      "action": "Resolver los códigos de la guarda estructural y revalidar el mismo paso.",
      "detail": {
        "action": "Resolver los códigos de la guarda estructural y revalidar el mismo paso."
      },
      "domain": "P4_LOCAL/[]"
    },
    {
      "code": "TESTING_OBLIGATIONS_LIVE_SHAPE",
      "action": "Corregir el payload según el esquema G05 del paso y revalidar.",
      "detail": {
        "action": "Corregir el payload según el esquema G05 del paso y revalidar."
      },
      "domain": "P4_SHAPE/[]"
    }
  ],
  "failure_count": 2,
  "schema_version": "lf-validation-report/v1",
  "domains_not_run": []
}
```

D06 registró los recibos `105ce0c7dad72279cdc73b687fbb14ab5df82052b32580dd2645563eb503668d` y `ead7cbce25fa406f10d1de653028e9ee2468bbfb893320618e21e3f89e7868e3` del paso `local` antes del rollback. El ensayo de retorno D07 del mismo recorrido PG17 produjo el siguiente registro.

```json
{
  "before": "a0969786f6630a0c5c38fbbd9b5d1d9c39fdffd9955acd349e2f8adb3552e907",
  "repair": "pg17://fixture-3b89043c1e5e4bed8238fc76a7fe7c67/receipt/774127394691506ef601a27a047d1986fe616b9c81fa5e6a6b231516e251da96",
  "after": "5489f9133d93c26a4330a9dab1f8161b1d61ad31b98e7a562343badd02875863",
  "event_id": "lf-harness://transition/0b037ab9-80f2-45ba-b15a-12d487086b96",
  "attempts_used": 1
}
```

El caso de sucesor simula el cambio de HEAD y acredita un intento conservado. Las pruebas se ejecutan desde `nucleo_ci/run_pg17.py` con [el escenario P4](../../../sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/d06_live_validation_pg17.sql). El coste crece con el paquete y los grupos seleccionados. Se ensayaron cuatro reglas añadidas y dos fallos simultáneos. No se acredita capacidad de carga superior. La evidencia se conserva en el recorder y en los logs del ensayo, sin tabla adicional. Consultar el [Issue de esta construcción](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6065) para el despacho autenticado del HEAD y [#6045](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045) para su estado. Los ejemplos de PG17 no prueban una reparación real del PR.

#### 1.9.4 Inventario del lote 1

| Fuente existente | Responsabilidad | Reutilización en P4 |
|---|---|---|
| `.github/workflows/pase.yml:46–215`; `s28_ci_lane_router/emit_ci_execution_plan_v2.py`; `lf_ci_control_impact_registry_v2.json` | Plan y controles CI por paths/material/dependencias; partición de enforcement/observación | No son reglas por nodo. Mantener preflight y juicio de PR; no ejecutar un workflow dentro de SQL. |
| `pase.yml:216–340`; `nucleo_ci/run_pg17.py:2350–2414` | E2E, discovery, legacy guard, PG17, pruebas de transición, retorno y presupuesto D07 | PG17 llama las mismas funciones instalables. Las pruebas/fixtures y git/HEAD siguen en CI; no son validadores de cada payload. |
| `transversal_assets/validation_report/validation_report.py:44–155` (#6011) | `ValidationReport`, `run_layers`, `raise_if_failed`; todos los dominios, primero determinista | Usar en PASE y adaptador Python del carrier; no reescribir el cálculo del veredicto. `detail.action` es hoy el lugar que usa PG17 para la acción; normalizar en la frontera de contrato, no perderla. |
| `private.lf_typed_evidence_schema_registry_v3`; `private.fn_lf_typed_evidence_payload_valid_v3(p_schema text,p_payload jsonb)` | G05 comparte esquema y validador; la forma no acredita autoridad | Invocar la misma función interna mediante consumidor autorizado, sin otra implementación de schemas ni acceso directo del caller. |
| `public.lf_execution_step_transition_check_v1`, `public.lf_execution_stage_context_v1` | Guardas de transición y contexto/pines | Conservar, no reemplazar ni relajar. |
| `plataforma.nucleo_consumo_paquete_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb)`; `nucleo_consumo_paquete_releer_v1`; `nucleo_evaluacion_historica_v1` | Herencia, aplicabilidad, vigencia y reproducibilidad de reglas | Resolver el paquete según nodo del contrato y el pin vigente, no por lista de operaciones. |
| `public.lf_execution_transition_decide_v1` (migración #6055, líneas 328–510); `harness_lifecycle.ts::handleHarnessLifecycle` | Transición oficial, G05 de CI, ocurrencia y recibo de decisión | Entrada de P4 tras recuperar contexto, antes de un despacho/juicio cognitivo. Verificar también el paso de consumo nativo; hook de transición solo no acredita todos los pasos. |
| `runner.py::admitted_external_recovery`; `scripts/lf_profile_native_resume.py::harness_ci_dispatch_ticks`; #6058 | Recuperación acotada, sucesión y retorno | Reutilizar la ruta real y su presupuesto; no falsear un port disponible. La ruta D07c.3 entrega una orden CI, no una orden genérica de validación en vivo ya instalada. |

#### 1.9.5 Hecho calculado por el servidor: skill obligatoria

**Para qué sirve.** Una regla del Núcleo puede decidir en un paso de perfil sin que nadie declare el dato. La migración `lf_d06_required_skill_v1` registra el hecho. Su revisión está calificada (#7123) y activa (#7124). La regla que lo usa es `ENF_PROFILE_REQUIRED_SKILL` v1, publicada y exigible desde el 23/12/2026 09:59 Lima. Una ejecución admitida antes no cambia.

`private.lf_profile_required_skills_completed_v1(p_execution_id text) → boolean` · Uso interno de D06, sin permiso RPC. Lee solo tablas del servidor e ignora el payload del llamante.

| Resultado | Significado |
|---|---|
| `true` | `input_validate` no dejó skills en `DEFERRED_NATIVE_SPEC_REQUIRED`, o cada una tiene una invocación `COMPLETED` con recibo de selección íntegro en la misma ejecución. |
| `false` | Falta al menos una. |
| `null` | No existe la lista de skills de `input_validate`. Se informa `TESTING_OBLIGATIONS_LIVE_UNAVAILABLE`, nunca un PASS. |

**Reglas fijadas en la admisión.** `private.lf_harness_normative_reference_snapshot_v1` fijaba solo las etapas con `normative_outputs`, y EJECUCION_PERFIL_LF no declara ninguna. Ahora fija también las etapas cuyo registrador está en `ENFORCED` y cuyo nodo tiene una regla con un hecho VALIDATOR. Una ejecución admitida antes de publicar la regla conserva su paquete y no cambia.

**Tamaño del paquete.** Cada etapa con una regla exigible suma unos 15 KB al paquete que fija la admisión (`private.lf_execution_pins_v1.pin_payload`). El tope es 262144 bytes desde `lf_execution_pin_payload_limit_v1`; con el anterior, 24000, la segunda etapa impidió iniciar perfiles el 24/12/2026. Antes de publicar una regla en una etapa que aún no tiene ninguna, sumar el tamaño al del último paquete y, tras publicar, comprobar que un perfil nuevo inicia.

**Tamaño del payload.** El registrador ya no omite la validación por superar 16000 bytes. El límite sigue para los demás llamantes de `lf_execution_transition_decide_v1`.

| Código | Acción |
|---|---|
| `TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING` | Invocar en la misma ejecución la skill pendiente, confirmar su recibo `COMPLETED` y reintentar el mismo paso. |
| `STEP50_REPAIR_PREIMAGE_DRIFT`, `STEP50_REPAIR_ANCHOR_DRIFT`, `STEP50_REPAIR_ACL_DRIFT` | Rehacer el cambio sobre el cuerpo o permiso vigente de la función indicada y repetir PG17. |
| `D06_REQUIRED_SKILL_PREDECESSOR_DRIFT` | Rehacer la función indicada sobre su cuerpo vigente y repetir PG17. |
| `D06_REQUIRED_SKILL_READBACK` | Reparar el paquete del nodo indicado antes de fijarlo en la admisión. |

**Procedimiento.** ① Publicar la migración. ② Calificar la revisión `VALIDATOR/required_skills_completed`. ③ Activarla. ④ Proponer, juzgar y promover la regla en `ETAPA.CONSTRUCCION`, efecto `CORREGIR`, con momentos `ENTER` y `RETRY`. ⑤ Comprobar en ejecuciones nuevas un PASS y un ciclo de bloqueo, reparación y continuación. Para retirarla, deprecar la regla: las admisiones siguientes dejan de fijarla.

**Reparar en la misma ejecución.** Desde `lf_profile_step50_repair_same_run_v1`, `lf_profile_native_bridge_record_output_v1` devuelve el rechazo del paso 50 o 60 (`status=BLOCKED`, `blocking_code`, `d07_step_recovery.order`) sin intentar el paso siguiente. Antes seguía al 60, y D07 deshacía la transacción. Pasos: ① leer la orden; ② reclamarla con `op=recorded_step_repair_claim` y `source_receipt_sha256` igual a `order.source_d06_receipt_sha256`, no la huella del recibo que contiene la orden (con esa responde `DEPENDENCIES_D07_DISPATCH_EXACT_READBACK_UNAVAILABLE`); ③ invocar la skill; ④ reenviar `profile_output`. El reintento lee el recibo de la skill y la orden queda en `STEP_REVALIDATED`. Cuenta para el presupuesto de D07. Caso real: `EXEC-PROFILE-GATE2-1837F060EA76D362F61D6B70`, Issues #7156 (freno), #7158 (orden), #7159 (skill), #7160 (reintento) y #7161 (evaluación).

**Prueba.** `nucleo_ci/d06_required_skill_pg17.py`, con once casos en PostgreSQL 17 desechable. El contexto de etapa y los vecinos del puente ajenos a la regla son fixtures; admisión, plan, decisión, registrador, puente, conciliación de la skill y D07 son los reales.

#### 1.9.6 Hecho calculado por el servidor: operación hija abierta

**Para qué sirve.** Un perfil no se cierra mientras una operación que él abrió (crear o actualizar una skill, un perfil o una regla) siga en curso. La migración `lf_d06_child_operations_closed_v1` registra el hecho `child_operations_closed` y la salida en la misma ejecución. La regla `ENF_PROFILE_CHILD_CLOSED` v1 está publicada y vigente desde el 24/12/2026 a las 06:58 Lima (calificada en #7404, activada en #7408, Issues #7409, #7412 y #7413). Una ejecución admitida antes conserva su paquete y no la evalúa.

`private.lf_profile_open_child_operations_v1(p_execution_id text) → jsonb` · Uso interno, sin permiso RPC. Lee solo tablas del servidor.

| Resultado | Significado |
|---|---|
| `[]` | Se puede cerrar: no abrió hijas, terminaron, o cada una fue reemplazada por otra posterior de la misma operación y objetivo que terminó en `COMPLETED` o `CONTROLLED_READ_ONLY_PASS`. |
| Lista con `execution_id`, `operation_code` y `target_code` | Hijas que siguen `IN_PROGRESS`. |
| `null` | La ejecución no existe. Se informa `TESTING_OBLIGATIONS_LIVE_UNAVAILABLE`, nunca un PASS. |

**Dónde decide.** Solo en `report_output` (80). La etapa E6 también contiene `semantic_judge` (70), pero allí la función devuelve `[]`: las hijas que cambian una regla necesitan el paso 70 limpio para terminar.

| Código | Acción |
|---|---|
| `DEPENDENCIES_CHILD_OPERATION_OPEN` | Terminar cada operación de `open_child_operations`, o reemplazarla, y continuar la misma ejecución. |
| `CHILD_OPERATION_PREIMAGE_DRIFT`, `CHILD_OPERATION_ANCHOR_DRIFT`, `CHILD_OPERATION_ACL_DRIFT` | Rehacer el cambio sobre el cuerpo o permiso vigente de la función indicada y repetir PG17. |
| `CHILD_OPERATION_RETIRE_REJECTED` | La hija tuvo avance en las últimas 24 horas: dejar que termine y quitarla de la lista de la migración. |

**Reparar en la misma ejecución.** ① Leer `open_child_operations` en la respuesta o en el registro del trabajo. ② Terminar la hija, o abrir otra del mismo objetivo y terminarla. ③ Enviar un `LF_PROFILE_NATIVE_RESUME_REQUEST_V1` con el mismo `execution_id` y sin resultado ni evaluación: el Edge ve el paso 80 rechazado, responde `REPORT_OUTPUT_REQUIRED` y el ejecutor lo repite. Reclamar la orden D07 es opcional. Vencer su plazo no impide cerrar cuando la hija terminó.

**Hija que ya no hace falta.** Si lleva 24 horas sin avance, el reintento la retira como `ABANDONED` con el motivo `PARENT_CLOSE_RETRIED_WITHOUT_CHILD_PROGRESS:<execution_id>`. El primer intento solo avisa. Una hija con avance reciente nunca se retira.

**Si ningún perfil inicia después de publicar una regla.** La admisión guarda una copia de las reglas de cada etapa que tenga alguna exigible, unos 15 KB por etapa. La primera regla de una etapa nueva agranda esa copia. El 24/12/2026, de 06:58 a 07:05 Lima, superó el tope de 24.000 bytes de `private.lf_execution_pins_v1` y todo inicio falló con `23514`. #7416 subió el tope a 262.144. Después de publicar una regla, iniciar un perfil real enseguida.

**Prueba real.** Sin hija: `EXEC-PROFILE-GATE2-CD0FD4E430A6AB974C847992` (Procesos), 11/11, con la regla evaluada en los pasos 70 y 80. Con hija abierta, el 24/12/2026: `EXEC-PROFILE-GATE2-20334A02710EFF51E1681AFD` (Reparador) abrió `EXEC-SKILL-5878AF512DCD19AF` (actualización de Quality Pack) y pidió el cierre a las 08:55 Lima. El paso 80 quedó rechazado con `DEPENDENCIES_CHILD_OPERATION_OPEN` y la respuesta nombró a la hija en `open_child_operations` (Issue #7444). La hija terminó 17/17 a las 09:05 y el reenvío con solo `execution_id` (Issue #7447) cerró la madre 11/11, sin repetir el resultado ni la evaluación.

**Prueba.** `nucleo_ci/d06_child_operation_pg17.py`, con 16 casos en PostgreSQL 17 desechable. El contexto de etapa, el recibo terminal y el catálogo de familias son fixtures; admisión, plan, decisión, registrador, puente del paso 80, retiro y D07 son los reales. El reintento del Edge está en `profile_continuation_test.ts`.

#### 1.9.7 Al abrir una operación se retiran las anteriores detenidas del mismo objetivo

**Para qué sirve.** Evita que queden abiertos trabajos que ya se rehicieron. Al abrir una creación o actualización de skill o perfil, el servidor retira las anteriores de la misma operación y el mismo objetivo que llevan 24 horas sin avance, y devuelve qué le faltaba a cada una. No agrega validaciones ni pasos: si una no se puede retirar, queda abierta con un aviso y la apertura sigue. Migración `lf_open_retires_idle_same_target_v1`.

**Cómo se consume.** No hay llamada nueva. `retired_on_open` viene en la respuesta de `public.lf_skill_invoke_v1` (también al repetir la misma solicitud) y en la de `public.fn_lf_operation_reserve_execution_v1`. `[]` significa que no se retiró nada.

| Campo de cada elemento | Significado |
|---|---|
| `execution_id`, `operation_code`, `target_code`, `target_path`, `opened_at` | Operación retirada. |
| `purpose` | Para qué se abrió, según su paso `change_scope`. `null` si no llegó a declararlo. |
| `pr_number` | Último PR registrado, si lo hubo. |
| `missing_steps` | Pasos obligatorios sin resultado limpio, en orden. |

**Qué hacer con la lista.** Leer `purpose` y `pr_number`: si ese cambio todavía hace falta, incluirlo en la operación nueva. La retirada queda en `ABANDONED` con `abandoned_reason = REPLACED_ON_OPEN:<execution_id nuevo>`; no se borra nada.

**Qué operaciones.** Es un dato: `plataforma.config_global`, ámbito `NUCLEO`, clave `OPERATION_REPLACES_IDLE_ON_OPEN`. `EJECUCION_PERFIL_LF` no está porque un perfil atiende pedidos distintos a la vez. La ruta `LF_SKILL_OPEN_SUCCESSOR_EXECUTION` queda fuera: cierra a su antecesora como `SUPERSEDED`.

**Límites.** No reconoce un trabajo rehecho con otro nombre u otro objetivo. El objetivo es la skill o el perfil, no el archivo: dos cambios a archivos distintos de una misma skill cuentan como el mismo objetivo si el primero lleva 24 horas detenido.

| Código de la migración | Acción |
|---|---|
| `OPEN_RETIRES_IDLE_PREIMAGE_DRIFT`, `OPEN_RETIRES_IDLE_ANCHOR_DRIFT`, `OPEN_RETIRES_IDLE_ACL_DRIFT` | Rehacer el cambio sobre el cuerpo o permiso vigente de la función indicada y repetir PG17. |
| `IDLE_OPERATION_RETIRE_REJECTED` | La operación tuvo avance en las últimas 24 horas: dejar que termine y quitarla de la lista de la migración. |

**Prueba real.** Primera apertura después de publicarla, el 24/12/2026: `EXEC-SKILL-5878AF512DCD19AF` devolvió `retired_on_open: []` (Issue #7432), porque no había otra operación abierta sobre Quality Pack. Falta ver una apertura real que retire una operación detenida. Un perfil nuevo inició sin problemas ese mismo día (Issue #7430).

**Prueba.** `nucleo_ci/open_retires_idle_pg17.py`, con 12 casos en PostgreSQL 17 desechable sobre los cuerpos publicados de las tres funciones; tablas, skill y abridor son fixtures.

**Quién puede retirar.** `lf_execution_mark_abandoned_v1` solo la ejecutan `postgres` y `service_role`. Hasta el 24/12/2026 también podían `PUBLIC`, `anon` y `authenticated`; `20261224150000_lf_execution_abandon_acl_v1.sql` lo corrigió. Un `42501` al llamarla con otro rol es el resultado esperado.

### 1.10 P5 — Agente externo como componente (P5a; diseño #6070, seguimiento #6079)

**Decisión del dueño · 26/12/2026.** P5c queda congelado por el consumo de tokens y la falta de avance operativo suficiente. Se suspenden las pruebas, reintentos, despachos y solicitudes al modelo del piloto. P5d queda aplazado por dependencia. Retomar cualquiera de los dos requiere una nueva decisión expresa del dueño. Los apartados de P5c conservan evidencia histórica. El hito ⑥ queda fuera del alcance de T04.

**Estado y límite:** candidato sobre P4 publicado (#6066, Train R50174060858 COMPLETED). Una migración `20261217224241_lf_harness_agent_component_v1.sql`, sin tablas nuevas, sin activaciones de producción. P5a no modifica owner/claim, dispatch/tick, lease, receptores ni continuaciones vigentes. La habilitación de nuevos carriles, la entrega del siguiente paso y el recibo G05 de resultado corresponden a P5b–d.

#### 1.10.1 Declarar y calificar

Usar la ruta gobernada de `private.lf_component_*`: proponer revisión AGENT, calificar la interfaz y activar mediante L09. No escribir las tablas directamente. `component_code` es identificador de datos; no se agrega ninguna rama por agente o por operación. La interfaz mayor 1 queda ligada a la huella exacta del contrato y de la revisión. Un cambio de descriptor es una nueva revisión, no una mutación de la activación.

| Dato de `implementation` | Contrato |
|---|---|
| `schema_version` | `LF_HARNESS_AGENT_DESCRIPTOR_V1` |
| `agent_type` | Identificador declarado, token no vacío |
| `interface_major` | 1 (versión de interfaz que acepta el consumidor P5a) |
| `formats.request`, `formats.result` | Listas de identificadores únicos no vacíos |
| `compatible_lanes` | Lista única de carriles declarados por datos |
| `receiver_ref` | Referencia tipada al receptor autorizado, nunca secreto ni URL arbitraria de callback |
| `resume_supported` | Booleano, capacidad declarada de reanudación |

El verificador de descriptor devuelve un `validation_report` con todos los dominios FAIL y acción desde `plataforma.nucleo_errores`. El trigger de revisión rechaza una forma o contrato inválido; L09 verifica calificación, revisión exacta, pin y vigencia. Declarar no autoriza efectos ni un nuevo lease.

#### 1.10.2 Resolver por ejecución, carril y dueño

`public.lf_harness_agent_resolve_v1(p_execution_id text, p_lane text, p_owner text, p_caller jsonb) → jsonb`; RPC **solo** service_role, por Edge autenticado. Ruta Issue → OIDC → `harness_lifecycle_v1`; cuerpo Issue:

```json
{"schema_version":"LF_HARNESS_LIFECYCLE_REQUEST_V1","op":"agent_resolve","execution_id":"<execution_id>","lane":"<lane>","owner":"<owner>"}
```

No enviar `p_caller`, calificación, componente ni autorización. Edge construye la identidad a partir de OIDC (método, repositorio, workflow_ref, SHA, run_id). SQL verifica ejecución activa, pin OPERATION_REVISION y pin OWNER_LANE vigente (hash del par carril/dueño); valida la identidad contra el manifiesto y resuelve exclusivamente una activación vigente calificada compatible. Se exige una sola coincidencia. No retorna material de componente a una solicitud ajena. Respuesta Edge HTTP 200 para RESOLVED; 409 para FAIL de resolución, 400/403 para entrada o ruta inválida. `effect_authority=false` siempre.

| Campo SQL / `result` de Edge | Interpretación |
|---|---|
| `schema_version` | LF_HARNESS_AGENT_RESOLUTION_V1 |
| `outcome`, `execution_id`, `lane` | RESOLVED o FAIL, identidad exacta |
| `component` | Tipo, código, activation_id, revisión, contrato y descriptor si resuelto; null si FAIL |
| `code`, `action`, `validation_report` | FAIL con todos los dominios observados; componente no evaluado si falla la autoridad. PASS y códigos null si resuelto. |
| `effect_authority` | false; no concede autoridad, no escribe recibo, no cambia presupuesto |

| Código de resolución | Acción |
|---|---|
| GOVERNANCE_APPROVAL_AGENT_EXECUTION_UNATTESTED | Recuperar ejecución y pin de admisión exactos. |
| GOVERNANCE_APPROVAL_AGENT_CALLER_MISMATCH | Usar el carrier OIDC del manifiesto. |
| GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH | Recuperar OWNER_LANE vigente y verificar su hash. |
| GOVERNANCE_APPROVAL_AGENT_OWNER_MISMATCH | Recuperar el dueño exacto; no trasladar el claim. |
| DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE | Registrar/calificar compatible por L09 y revalidar el mismo carril. |
| DEPENDENCIES_AGENT_COMPONENT_AMBIGUOUS | Resolver ámbitos y activaciones gobernadas; no elegir arbitrariamente. |

**Readback real de la campaña PG17.** [PASE R50178374463, job 154744470879](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50178374463/job/154744470879), HEAD `d28ab0f7`, terminal SUCCESS. Postgres 17 aislado; calificadores y activaciones de fixture, no producción. El marcador `P5A_PG17_RESPONSES` contiene los JSON completos; resultados:

| Caso | Resultado | Componente/código | FAIL |
|---|---|---|---:|
| `revoked` | FAIL | `DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE` | 1 |
| `ambiguous` | FAIL | `DEPENDENCIES_AGENT_COMPONENT_AMBIGUOUS` | 1 |
| `variant_a` | RESOLVED | fixture-agent-a | 0 |
| `variant_b` | RESOLVED | fixture-agent-b | 0 |
| `unqualified` | FAIL | `DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE` | 1 |
| `foreign_both` | FAIL | `GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH` | 2 |
| `foreign_lane` | FAIL | `GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH` | 1 |
| `foreign_owner` | FAIL | `GOVERNANCE_APPROVAL_AGENT_OWNER_MISMATCH` | 1 |
| `foreign_caller` | FAIL | `GOVERNANCE_APPROVAL_AGENT_CALLER_MISMATCH` | 1 |
| `bad_descriptor` | FAIL | API_DATA_CONTRACT_AGENT_DESCRIPTOR_INVALID | 9 |

Respuestas SQL reales (sin transformar campos dentro de los objetos):

**variant_a**

```json
{"code":null,"lane":"fixture:lane-a","action":null,"outcome":"RESOLVED","component":{"descriptor":{"formats":{"result":["fixture-result-a"],"request":["fixture-request-a"]},"agent_type":"fixture-type-a","receiver_ref":"fixture:receiver-a","schema_version":"LF_HARNESS_AGENT_DESCRIPTOR_V1","interface_major":1,"compatible_lanes":["fixture:lane-a"],"resume_supported":true},"activation_id":4,"component_code":"fixture-agent-a","component_type":"AGENT","contract_sha256":"2877884467077027433ee36d32371842eb5d604e59e6e4b0d6e175186bd703fa","revision_sha256":"a3c044a3f423ae57d0a0cfd153b4d1d365e50969d090d20a0e90d06ca1c1bd3d"},"execution_id":"ZZT-P5-a","schema_version":"LF_HARNESS_AGENT_RESOLUTION_V1","effect_authority":false,"validation_report":{"domains":{"lane":"PASS","owner":"PASS","caller":"PASS","component":"PASS","execution":"PASS"},"verdict":"PASS","failures":[],"failure_count":0,"domains_not_run":[]}}
```

**variant_b**

```json
{"code":null,"lane":"fixture:lane-b","action":null,"outcome":"RESOLVED","component":{"descriptor":{"formats":{"result":["fixture-result-b"],"request":["fixture-request-b"]},"agent_type":"fixture-type-b","receiver_ref":"fixture:receiver-b","schema_version":"LF_HARNESS_AGENT_DESCRIPTOR_V1","interface_major":1,"compatible_lanes":["fixture:lane-b"],"resume_supported":false},"activation_id":5,"component_code":"fixture-agent-b","component_type":"AGENT","contract_sha256":"cd900c164b4dbbf55f433d8263f99218a63803086bfe169503e411bfae986cf9","revision_sha256":"fd647f87eff3f0b1d17c18faec74e645c0cadeded563e1f9929f106bc0300b2d"},"execution_id":"ZZT-P5-b","schema_version":"LF_HARNESS_AGENT_RESOLUTION_V1","effect_authority":false,"validation_report":{"domains":{"lane":"PASS","owner":"PASS","caller":"PASS","component":"PASS","execution":"PASS"},"verdict":"PASS","failures":[],"failure_count":0,"domains_not_run":[]}}
```

**foreign_lane**

```json
{"code":"GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH","lane":"fixture:lane-b","action":"Recuperar el carril OWNER_LANE vigente y verificar su hash.","outcome":"FAIL","component":null,"execution_id":"ZZT-P5-a","schema_version":"LF_HARNESS_AGENT_RESOLUTION_V1","effect_authority":false,"validation_report":{"domains":{"lane":"FAIL","owner":"PASS","caller":"PASS","execution":"PASS"},"verdict":"FAIL","failures":[{"code":"GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH","action":"Recuperar el carril OWNER_LANE vigente y verificar su hash.","detail":{"domain":"lane"},"domain":"lane"}],"failure_count":1,"domains_not_run":["component"]}}
```

**foreign_owner**

```json
{"code":"GOVERNANCE_APPROVAL_AGENT_OWNER_MISMATCH","lane":"fixture:lane-a","action":"Recuperar el dueño exacto; no adquirir otro claim ni transferir autoridad.","outcome":"FAIL","component":null,"execution_id":"ZZT-P5-a","schema_version":"LF_HARNESS_AGENT_RESOLUTION_V1","effect_authority":false,"validation_report":{"domains":{"lane":"PASS","owner":"FAIL","caller":"PASS","execution":"PASS"},"verdict":"FAIL","failures":[{"code":"GOVERNANCE_APPROVAL_AGENT_OWNER_MISMATCH","action":"Recuperar el dueño exacto; no adquirir otro claim ni transferir autoridad.","detail":{"domain":"owner"},"domain":"owner"}],"failure_count":1,"domains_not_run":["component"]}}
```

**foreign_both**

```json
{"code":"GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH","lane":"fixture:lane-b","action":"Recuperar el carril OWNER_LANE vigente y verificar su hash.","outcome":"FAIL","component":null,"execution_id":"ZZT-P5-a","schema_version":"LF_HARNESS_AGENT_RESOLUTION_V1","effect_authority":false,"validation_report":{"domains":{"lane":"FAIL","owner":"FAIL","caller":"PASS","execution":"PASS"},"verdict":"FAIL","failures":[{"code":"GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH","action":"Recuperar el carril OWNER_LANE vigente y verificar su hash.","detail":{"domain":"lane"},"domain":"lane"},{"code":"GOVERNANCE_APPROVAL_AGENT_OWNER_MISMATCH","action":"Recuperar el dueño exacto; no adquirir otro claim ni transferir autoridad.","detail":{"domain":"owner"},"domain":"owner"}],"failure_count":2,"domains_not_run":["component"]}}
```

**Paridad y orden de capas comprobados:** `P5A_PG17_P4_PARITY` devolvió 23 casos P4 y cinco funciones legadas idénticas por SHA; `P5A_AGENT_PG17_PASS` verificó que los dos PASS alcanzaron el callback cognitivo y cada FAIL lo omitió. `P5A_DISPATCH_CLAIM_PARITY`: antes=después de #6058/#6066, REPAIR, DISPATCHED, intento 1/3, claim ajeno EMPTY, claim dueño CLAIMED, retorno ALLOW_WITH_UNDETERMINED / CI_REVALIDATED, BLOCK canónico por presupuesto y por plazo con sus códigos. El test Edge/Issue y su mirror sandbox pasaron. Receptor [R50178374295](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50178374295), [salida #6079](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6079#issuecomment-7823965477): D06 LEGACY, PASE TERMINAL_PASS, paquete `76b43bff8e396e78de60d44651a31a1edcea83d503a9dc6dce19ee5c66279ed3`, recibo `19fef36f8198347c4bbbd3e72efa4498732de8fe11f112686c33d03f27039302`; recorder leído. EVALUATE CONSUMED 1/1, recibo `1aa96bd1e8fef138aa416cb9a514813384e6a209f163eab6b8019866baf74929`, cursor nulo, lease cerrado, reparación D07 consumida 0 (no se emitió orden en esta corrida verde). La primera corrida ab23e11c falló antes del claim por G05 local; se corrigieron dos causas independientes en d28ab0f7, sin atribuirles un recibo D07 que no emitió el receptor. D07 canónico verificado por replay aislado, no como reparación productiva de este PR. No se afirma actividad de agentes en producción.

**Alcance publicado.** P5b usa el mismo OWNER_LANE, recibe y consume el resultado G05 por el registrador competente.


### 1.11 P5b — receptor, reanudación, lease y retorno G05 (candidato, #6082)

**P5c · Evidencia de dos lecturas (candidato).** La declaración del productor y del registrador fija los hashes de cada paso y del evento `STEP_EVIDENCE`. En Creator inscrito en P5, `operational_source` usa `LF_P5_CREATOR_SOURCE_V1` y `repo_matrix_read` usa `LF_P5_CREATOR_MATRIX_V1`. Ambos materiales incluyen las cuatro comprobaciones nativas de `assertions_checked`. La matriz exige `github_blob_sha` y la referencia al commit de la lectura. El evento compartido mantiene su esquema de transporte. El Train añade las dos filas al registro G05 y publica `private.lf_g05_evidence_valid_v4(text,jsonb)` para P5 y D06. Este punto común delega los esquemas anteriores a v3. El receptor exige la revisión activa antes de entregar los dos paquetes. La separación de funciones y la definición de v3 se verifican al publicar. La apertura de Creator selecciona el contrato sucesor v0.3 y conserva el candidato v0.2 y fija su nueva huella en ADMIT. El Train comprueba el cambio de revisión de Creator, exige 13 pruebas aprobadas y conserva los contextos históricos antes de confirmar la transacción. Una declaración ausente o sin pin devuelve `DEPENDENCIES_P5_CONTRACT_UNAVAILABLE`. Un material cruzado devuelve `API_DATA_CONTRACT_P5_G05_INVALID`. Releer el paquete y corregir el material del mismo paso antes de reenviar.

El recibo `CONSUMED` entrega el cursor siguiente. El barrido de la cola crea el despacho elegible con `lf_harness_dispatch_enqueue_v1`. El receptor vuelve a consultar y reclama el nuevo paquete. La prueba aislada usa el adaptador de P5b, los dos esquemas y el barrido real. La calificación, el contexto y los materiales son de prueba. La migración registra una nueva revisión de live_evidence_valid porque la definición G05 cambia. Antes de usarla se requiere calificar y activar el validador, actualizar los vínculos de las reglas que lo consuman y calificar la nueva revisión de Creator. El ensayo solo activa el validador en la copia aislada. La reversión requiere una sucesora del contrato y la restitución de las definiciones previas por Train.

**P5c · Admisión Creator de solo lectura (candidato).** El método del llamador OIDC sigue siendo `GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1`. El método original de la ejecución puede ser `GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1` solo para `CREACION_PERFIL_LF` con `CALLER-GHA-NATIVE-PROFILE-CREATE-V1`, sin autorización de promoción, impacto automático, escritura de runtime ni producción. El servidor verifica el repositorio, workflow, SHA y run, la revisión fijada, la calificación vigente y la decisión `SAME_EXECUTION` mediante `lf_lifecycle_creator_generic_qualified_v1`. Conserva la identidad original y el contrato de transporte.

Para `agent_bind` se requiere una ejecución nueva sin dueño ni reserva, un agente activo compatible y un carril y propietario explícitos. La respuesta esperada es `BOUND` con `effect_authority: false`. Una identidad incompatible devuelve `GOVERNANCE_APPROVAL_P5_RECEIVER_AUTH` en la inscripción o `GOVERNANCE_APPROVAL_AGENT_CALLER_MISMATCH` en la resolución. Recuperar la identidad y la calificación originales antes de reintentar. La ruta de continuación existente conserva sus validaciones. El ensayo PG17 usa decisiones de continuidad y calificación de prueba, sin invocación de modelo, registro productivo ni acreditación del piloto.


**Versión:** `LF_HARNESS_AGENT_PACKET_V1` / `LF_HARNESS_AGENT_RESULT_V1`. Entrada existente Issue `LF_HARNESS_LIFECYCLE_REQUEST_V1` → OIDC → Edge `harness_lifecycle_v1` → RPC service-role. P5a #6080 publicado. Sin tablas nuevas, sin efecto ni activación; P5c conserva la responsabilidad de la política integral de tiempos, presupuesto y profundidad, P5d del piloto A/T.

| Acción (Edge `op`) | Entrada obligatoria (además de schema_version en el Issue) | RPC SQL | Salida de autoridad |
|---|---|---|---|
| `agent_bind` | execution_id, lane, owner | `lf_harness_agent_bind_v1(text,text,text,jsonb)` | BOUND, idempotent; agente compatible y reanudable, pin OWNER_LANE opt-in. |
| `agent_claim` | execution_id, lane, owner | `lf_harness_agent_claim_v1(text,text,text,jsonb)` | CLAIMED, packet, packet_sha256; o WAIT con deadline/acción; o FAIL con código/acción. |
| `agent_result` | execution_id, lane, owner, agent_result | `lf_harness_agent_result_v1(text,text,text,jsonb,jsonb)` | CONSUMED, receipt_sha256, recorder_row_sha256, transition_receipt_sha256, next_cursor; o FAIL/WAIT, nunca PASS por acuse de transporte. |

`p_caller` se deriva exclusivamente del OIDC verificado. El descriptor calificado debe anunciar ambos formatos y reanudación. Solo ejecución admitida sin dueño legado ni claim/lease preexistente. El claim de dos argumentos mantiene su comportamiento para no inscritos y no puede robar el carril inscrito. Claim específico por ejecución, selección de la cola existente, bloqueo de ejecución + fila, lease y pin en una transacción. Repetición por el mismo run recupera el paquete inmutable; otro receptor espera hasta el límite del claim/lease. La expiración solo permite el siguiente claim después del tick publicado (no cambia dueño ni presupuesto).

**Compatibilidad (R2):** el preflight de la migración fija SHA-256 de `prosrc` de cinco predecesores publicados. `P5B_PREDECESSOR_DRIFT` devuelve todos los hashes esperados/observados y acción: reconciliar las definiciones reales y recalificar antes de aplicar; no sobrescribir deriva. La escritura de artefactos `p5b:` queda reservada solo para inscritos bajo el bloqueo de ejecución. Un artefacto legado preexistente con ese prefijo permanece intacto y bloquea la inscripción de esa ejecución; usar un carrier fresco y compatible. La evidencia nueva se registra en los checks del PR #6083.

**Concurrencia de #6083 (21/12).** Para reclamar, enviar el mismo execution_id, carril, propietario y caller inscritos. El selector general excluye inscritos. El externo filtra por ejecución antes de ordenar y bloquea ejecución y despacho con SKIP LOCKED. El general devuelve BLOCKED con FRESHNESS_INVALIDATION_DISPATCH_EXECUTION_NOT_IN_PROGRESS y deja SUPERSEDED si encuentra un terminal. El receptor rechaza el terminal antes del claim. El tick retira su fila. Ante un resultado ajeno, conservar el binding original y reintentar solo dentro de la vigencia del lease. Al expirar lease y TTL, el barrido retira el claim y el ciclo vigente reevalúa la ejecución.

**Reproducción.** En la suite PG17 del Núcleo, seleccionar la migración del receptor. El fixture ejecuta cuatro sesiones superpuestas por escenario, dos carriles compatibles, un terminal y un consumidor general. Luego devuelve un paquete cruzado en paralelo al legítimo y comprueba el avance independiente. El ensayo usa el registrador de prueba y el fragmento de liberación real del tick. No acredita cron ni el adaptador productivo.

**Saldo heredado.** Ejecutar PaseRecovery.test_program_budget_in_external_pase_port en el sandbox PG17. Dos intentos heredados dejan uno disponible. Dos sesiones deben producir un único pin native-external-repair:3 y el intento siguiente debe devolver BUDGET_EXHAUSTED. El ensayo inicial dejó dos pines para el mismo intento. El runner toma FOR UPDATE sobre la fila de la ejecución en una sentencia separada. Bajo READ COMMITTED, la siguiente sentencia relee los pines tras obtener el bloqueo. La transacción libera la fila al confirmar o revertir. Las demás ejecuciones usan sus propias filas. Repetición PG17 con un único recibo y saldo final cero.

**Paquete:** binding incluye execution_id, step_id, lane, owner, dispatch_id, claim_run_id, lease_owner, lease_fence, lease_expires_at, claim_sha256, event=PRODUCE. Incluye componente/revisión, contrato con pin de operación y paso, evento, digest de contexto, paquete de reglas, esquema G05, digest de registro, referencias requeridas, instrucción y criterios. Sin manifest privado, historial íntegro o SQL. Los límites de bytes UTF-8, referencias y lease se leen de `plataforma.config_global` (scope NUCLEO), con valor, vigencia y hash: P5_CONTEXT_MAX_BYTES=16000, P5_RESULT_MAX_BYTES=12000, P5_MAX_REFERENCES=16, P5_LEASE_SECONDS=120 (datos candidatos, no valores del cliente). Si faltan o el material mínimo excede el límite, FAIL con acción; nunca truncar. Las dependencias aún no materializadas por referencia requieren resolución por el carril competente antes del paso. No enviar secretos ni material privado por Issue público.

**Retorno:** agent_result es un objeto con schema_version=LF_HARNESS_AGENT_RESULT_V1, binding íntegro tal como se entregó, packet_sha256, material JSON inscrito en el esquema, material_sha256 (canonicalización JCS vigente). El servidor vuelve a leer pines, cursor, fence y G05; acumula todos los FAIL deterministas y usa P4 antes de la ruta del registrador. El mapeo estático es por firma del productor/registrador comprobada, no por agente u operación. Primera ruta de escritura compatible: adaptador leased existente; productor sin adaptador, etapa con efecto o salida normativa no enlazada se rechaza. No llamar al core con confianza inventada. Una vez registrado, releer fila limpia y recibo de transición, cerrar despacho y liberar lease de forma atómica; tick obtiene siguiente cursor. Una pérdida de acuse se resuelve leyendo el mismo recibo. Material diferente o fence tardío sin recibo: FAIL. Un recibo distinto o perdido no acredita consumo.

**Diagnóstico:** API_DATA_CONTRACT_P5_PACKET_MISMATCH → releer binding; API_DATA_CONTRACT_P5_RESULT_DIGEST → recalcular material exacto; FRESHNESS_INVALIDATION_P5_FENCE_STALE → leer consumo antes de recuperar claim por tick; API_DATA_CONTRACT_P5_G05_INVALID → corregir todos los dominios; DEPENDENCIES_P5_D07_PENDING → usar orden/CI publicados con plazo; AUDIT_P5_READBACK_REQUIRED → reconciliar ledger. Ningún WAIT sin deadline y acción. La ejecución de reparación de CI conserva el carril publicado D07c.3; no se concede permiso al receptor P5b para el producto mientras exista orden/espera.

**Evidencia terminal de calificación aislada del HEAD `c85a436632b241efa136630c7781fc2750c776b2`:** [PASE R50190731568](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50190731568) SUCCESS; 10/10 casos del receptor, replay before=after de dispatch/claim, P4/P5a y D07c.3. Dos receptores: un CLAIMED y un WAIT con acción/plazo. Las siguientes son proyecciones de respuestas efectivamente observadas (JSON; se omiten detalles de plan/paquete no necesarios para el ejemplo):
```json
{"outcome":"CLAIMED","packet_sha256":"f699a4f21c15bfe71009306e24e48c6e6a8425ceda1a5fba9bff239138ba58c7","binding":{"lane":"fixture:p5b","event":"PRODUCE","owner":"fixture:owner","step_id":"agent_step","dispatch_id":2,"lease_fence":1,"lease_owner":"p5b:b4dc4bf9f7345369b38fba696d6d380c9f47c43174c766e5e2536d35d216a4a7","claim_run_id":"9002","claim_sha256":"7e43737a0a7d796e3aa29d9e0d116a6bf2279aaf77e8b42293a7d10e0d4ff1fc","execution_id":"ZZT-P5B-RACE","lease_expires_at":"2026-12-18T00:20:02.629155+00:00"},"effect_authority":false}
{"code":"IDEMPOTENCY_CONCURRENCY_P5_CLAIM_HELD","action":"Reconsult the same dispatch at lease/claim expiry; reconcile receipt before retry.","outcome":"WAIT","deadline":"2026-12-18T02:18:02.627326+00:00","effect_authority":false}
{"outcome":"FAIL","recorder_called":false,"validation_report":{"name":"p5-receiver","domains":{"g05":"FAIL","fence":"PASS","digest":"FAIL","binding":"FAIL","contract":"PASS","P5B_SHAPE/[]":"FAIL"},"verdict":"FAIL","failures":[{"code":"API_DATA_CONTRACT_P5_PACKET_MISMATCH","action":"Read the immutable claim package and return the same binding.","detail":{"domain":"binding"},"domain":"binding"},{"code":"API_DATA_CONTRACT_P5_RESULT_DIGEST","action":"Recompute the canonical digest from the exact material.","detail":{"domain":"digest"},"domain":"digest"},{"code":"API_DATA_CONTRACT_P5_G05_INVALID","action":"Correct all reported material shape failures before returning.","detail":{"domain":"g05"},"domain":"g05"},{"code":"TESTING_OBLIGATIONS_LIVE_SHAPE","action":"Corregir el payload según el esquema G05 del paso y revalidar.","detail":{"action":"Corregir el payload según el esquema G05 del paso y revalidar."},"domain":"P5B_SHAPE/[]"}],"failure_count":4,"schema_version":"lf-validation-report/v1","domains_not_run":["cognitive"]},"effect_authority":false}
{"replay":false,"outcome":"CONSUMED","step_id":"agent_step","dispatch_id":2,"lease_fence":1,"next_cursor":"agent_next","evidence_ref":"github-oidc://fixture/repo/actions/runs/9003#3519d0c48ee68c16a05b9e0a0fba749d93b4cda056f305c0a0bf4a7d3656629c","execution_id":"ZZT-P5B-RACE","packet_sha256":"f699a4f21c15bfe71009306e24e48c6e6a8425ceda1a5fba9bff239138ba58c7","receipt_sha256":"b0c3fb9d924602043907535b1b918ba4786fc76b42bed07a62047fb3922486b8","material_sha256":"3519d0c48ee68c16a05b9e0a0fba749d93b4cda056f305c0a0bf4a7d3656629c","effect_authority":false,"recorder_row_sha256":"e7d74e8b53180f9e89323294a50c6025cd23a27afcad5082020094cb8d69cc4d","transition_receipt_sha256":"4212d931c56ed67d1360dd2d36a0d7273e683627de86240247e17ff5774917c5"}
{"outcome":"FAIL","recorder_called":false,"validation_report":{"name":"p5-receiver","domains":{"g05":"PASS","fence":"FAIL","digest":"PASS","binding":"PASS","contract":"PASS"},"verdict":"FAIL","failures":[{"code":"FRESHNESS_INVALIDATION_P5_FENCE_STALE","action":"Read consumed receipt or recover the next claim through the existing tick.","detail":{"domain":"fence"},"domain":"fence"}],"failure_count":1,"schema_version":"lf-validation-report/v1","domains_not_run":["cognitive"]},"effect_authority":false}
```
La interrupción antes del acuse se prueba con rollback real de claim/retorno; después del acuse, replay idéntico con una sola fila persistida, y replay alterado rechazado. Fence tardío: lease caducado, sin invocar registrador; adquisición del siguiente fence por el host no se acredita en esta prueba. Cuatro FAIL juntos y `domains_not_run=["cognitive"]`. Los valores de paridad incluyen estado de orden DISPATCHED, presupuesto 1/3, CLAIM ajeno EMPTY, CLAIM dueño CLAIMED, sucesor CI_REVALIDATED y BLOCK por agotamiento de presupuesto/plazo.

**Recibos de esta construcción, no simulados como producción:** [receptor nativo R50190731496](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50190731496), solicitud CLAIM 7825574561, respuesta 7825577298; solicitud EVALUATE 7825580056, respuesta 7825588378; [salida 7825589904](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6082#issuecomment-7825589904). D06 leyó el PASE exacto, G05 forma y sujeto PASS, TERMINAL_PASS, decisión LEGACY (paquete sin reglas aplicables), readback `451aae99010d89f3b07be466a8a911f70acd6152344188078cca83e79d2a5e18`, recibo `c414226d69ff2bfae605f0be82053e5488394420cbfe6692617d515e1fd19faa`, paquete `86821a920b8cb42c9898ad652c17591922a1015cd2b37b9bc65246fde0fefe0a`. Native `CONSUMED` recibo `7cb1ec7e00c9af112e2705dae19a6a771717e75ef5f52d7da68b8a56f0600bb8`, cursor null, lease liberado, 0 abiertos, cierre local `3166767fca1ae828012e1cc2615557669790286ee812ee72c37f24aa67b113d1`. No independencia, OIDC productivo ni autoridad de efecto. D07: las dos correcciones materiales de esta construcción (familia de códigos `eebf85f5` y operador JSONB `c85a4366`) se hicieron sobre los PASE terminales fallidos R50189666740/R50190278622. El readback del receptor calificado muestra 0 contratos de reparación consumidos y ledger D07 0 intentos; no inventar recibos D07 de reparación admitida. Presupuesto operativo observado en este turno: 2/3 correcciones materiales; no reiniciar. D07c.3 sí se reejecuta en PG17 como regresión. Esta evidencia pertenece al HEAD citado y no se transfiere a un sucesor.

## 2. Esquemas compartidos

- `ci-run-observation/v1`: G05 publicado #6037. Campos: evidence_schema_version (string), repository (string), pr (integer positivo), head_sha (40 hex), run_id (string numérico), run_attempt (integer), workflow_ref/check_name/status (string), conclusion (null o string terminal), created_at/observed_at (timestamp), validation_report (null o reporte FAIL completo). G05 valida antes de proyectar estado/edad. No es autoridad de hecho. Para observación válida y sujeto exacto, `observation_projection.g05.verified=true` y `subject_verified=true`; una forma válida con sujeto ajeno da `verified=true`, `subject_verified=false`. El rechazo por forma inválida no se transforma en PASS.
- `LF_D06_PACKAGE_ENFORCEMENT_CANDIDATE_V1`: §1.4; hash canónico de la respuesta sin receipt_sha256, binding al sujeto, paquete exacto, efectos aplicados y sombra, autoridad falsa.
- `LF_NATIVE_DISPATCH_RESPONSE_V1`: binding exacto, request_comment_id, material, material_sha256. Ejemplo real §1.5; conservar el esquema tipado específico de cada contrato y las fronteras de autoridad.
- `lf-validation-report/v1`: verdict, domains, failures (domain/code/action o detail), failure_count, domains_not_run; todos los fallos, determinista primero.

## 3. Procedimiento sin microaprobaciones

1. Resolver la entrada competente por mandato exacto y reservar una ejecución; recuperar la misma si existe (§1.1).
2. Admitir y declarar la sesión/carril a través de su ruta autorizada (§1.2); verificar los pines, no pedir nueva aprobación por paso.
3. Consumir oferta y CLAIM de la cola existente (§1.3), sin saltar lease/fence ni copiar IDs de ejemplos.
4. Ejecutar la validación del paso por §1.9 antes de lo cognitivo. Antes de decidir por CI, obtener observación autenticada del mismo sujeto y consumir el paquete (§1.4). Sombra registra. ESPERAR reconsulta automáticamente; E5 conserva reporte y, agotado el límite, P3b devuelve CORREGIR con acción D07 y recibo, sin cierre. CORREGIR devuelve la acción a D07 dentro de alcance y presupuesto. BLOQUEAR conserva causa; PERMITIR/LEGACY no saltan gate.
5. Ejecutar contrato habilitado, entregar el resultado por la ruta de su esquema G05, registrar y verificar CONSUMED (§1.5). Si hay FAIL, D07 recupera únicamente el trabajo afectado y revalida; si procede otro contrato, volver automáticamente a §1.3.
6. Leer estado/cursor y ledger; si cursor nulo, despachos abiertos 0 y lease liberado, verificar cierre local y obligación padre (§1.6). Retirar el trabajo sin borrar histórico ni modificar pines.
7. Si el receptor nativo vence sin respuesta, no inventar CLAIM/EVALUATE ni reabrir un despacho cerrado. El carrier deja `NATIVE_RESPONSE_TIMEOUT_NONTERMINAL`, `terminal_response_allowed=false`, y `next_action=RECONCILE_LIVE_BINDING_OR_REENTER_AUTHORIZED_NATIVE_CARRIER`. La reentrada por la ruta vigente recupera la identidad y el presupuesto; un nuevo run exige nueva admisión y no hereda el juicio. Evidencia histórica: #6026 run 49983417967, solicitud 7796193897 y cuerpo canónico 7796194303, sin respuesta de propietario. El mismo método de espera está en main y v0.4.0; main prueba silencio y deadline. No confundir `LEGACY` con cierre ni el timeout de transporte con una decisión de regla.
8. Para incorporar cualquier agente no soportado por el carril actual, seguir P5: tipo/carril como dato, adaptador autorizado que recibe y entrega el contrato, evidencia G05 y prueba E2E sin "continuar". No sustituir el adaptador faltante por un paso manual ni afirmar que ya existe.

## 4. Límites y pendientes

El carrier real anterior acreditó dos contratos GPT Native con entrega autenticada en Issue y cierre local PG17, no autenticidad de proveedor ni ejecución autónoma de host. Claude Native queda en pausa para la prueba del dueño. P3 v0.5.1 une el transportista nativo existente con GET autenticado de Actions, el lector Núcleo/G05 del PG17 y el recorder de ejecución ya existente. Es candidato aislado, no despliegue de Edge/producción. El receptor aislado P3 no fabrica el informe original. P3b agrega reporte servidor derivado de jobs/pasos y lo identifica como tal; no acredita informe interno de PASE. P2c debe publicar las reglas por su propia ruta y P4/P5 conservan sus alcances. P2c todavía debe publicar por su ruta (fixtures de P3 no son reglas oficiales). P4/P5 implementan validación en vivo y el despacho de cualquier agente/operación, respectivamente. Hoy el carril nativo tiene los modos que admite el contrato publicado, no una API universal de agentes arbitrarios. No agregar grants, tablas ni scheduler en P3. Ningún ejemplo de un run histórico autoriza reejecutarlo.

## 5. Historial

### Candidato de recuperación de preadmisión · #6045

En #8582 una traza de rechazo contenía observaciones de fallos previos. El receptor compara cada par de observación y comprobante con los que acaba de verificar en el mismo recorrido, por igualdad exacta. Solo separa las observaciones coincidentes antes de la traza terminal. Un aviso desconocido, duplicado, alterado o sin comprobante mantiene el bloqueo. La prueba positiva del fallo actual y la revisión de todos los archivos siguen siendo obligatorias.

La revisión de #8589 expone en `task.d06_ci_readback` el resultado G05 de la observación CI, el RUN e intento de PASE y las huellas del recibo y pin D06. El receptor contrasta el sujeto y el pin de la ejecución antes de entregar la referencia. La decisión LEGACY conserva la puerta anterior. El resultado G05 cubre la observación CI y queda separado del juicio cognitivo. El antecedente bloqueado conserva su recibo y el presupuesto original.

El receptor comprueba el ancestro antes de clasificar un antecedente sin ZIP. El candidato reconoce dos fallos terminales anteriores a la admisión. La configuración ausente o ambigua exige el guard exacto de `_run` y la traza del job. La comparación divergente exige además el checkpoint vinculado a repositorio, PR, run y HEAD, el informe de ancestría y la fuente histórica del validador. En ambos casos la presencia de marcadores de admisión o consumo bloquea la excepción. Se conserva el presupuesto acumulado y se rechazan los ancestros incompatibles.

El escritor de recibos utiliza UTF-8 con LF para que la lectura, el digest y la entrega compartan los mismos bytes. La calificación aislada debe cubrir el rechazo de trazas ajenas, el reintento sin doble consumo y la lectura de archivos admitidos. Evidencia de origen en [#8583](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/8583), corridas 52704720074 y 52704882714.

| Versión | PR | Cambio |
|---|---|---|
| 0.1 | #6026 | Referencia candidata del carril y P3; conserva v0.4.0 como evidencia histórica |
| 0.2 | #6026 | P3 v0.5.1, lectura real de CI, registro en carrier existente y casos adicionales |
| 0.3 | #6026 | G05 explícito, binding de sujeto, ejemplos PG17 completos y recuperación de timeout; pendiente readback exacto del recorder |
| 0.4 | #6055 | P3b: lector servidor, respaldo autenticado existente, G05, ticks y salida CORREGIR con plazo |
| 0.5-borrador | Issue #6065 | P4: inventario y diseño, sin cambio operativo |
| 0.5 | #6066 | P4 lote 2, validación por nodo, decisión oficial y PG17 aislado |

### Reconciliación de configuración nativa de cero uso (solo sandbox)

No confundir el rechazo encadenado de lectura (PRE-ADMISIÓN de la corrida sucesora) con el archivo de una corrida ya ADMITIDA. Nunca se omite un archivo admitido. Primero recuperar el bloque original y comprobar su hash. Si no es recuperable, el evento propietario puede declarar `mandate_config_correction` con `source_mandate_sha256`, `target_mandate_sha256`, `source_run_id` (string numérico) y `archive_digest` (SHA-256 del ZIP). Solo evaluación directa, mismo repo/PR/rama/tracking/scope, sin programa ni padre. Se relee el ZIP autenticado mediante la guarda existente con el mandato fuente; el recibo debe acreditar ejecución ACTIVE, oferta QUEUED, fence 0, historia vacía, ningún intento local/heredado, ningún archivo anterior ni autoridad de efecto. El pin existente retiene el archivo original y la corrección (motivo `NATIVE_MANDATE_CONFIG_ZERO_USE_CORRECTION`), y el readback compara el contenido y el presupuesto. No transfiere cursor, lease, juicios ni permisos. Si cualquier condición falta, `ARTIFACT_CARRIER_SCOPE_UNATTESTED`: recuperar el mandato original o solicitar reconciliación gobernada de la cadena; no reintentar con otro alcance ni saltar archivos. El próximo push autorizado reejecuta el receptor; el rechazo pre-admisión verificable de una corrida intermedia no carga un intento. Un archivo con uso, linaje o identidad no verificable exige la ruta de sucesión competente, no esta corrección. Sin publicación ni efectos.

### Fallo del proceso de seguimiento antes de la admisión

`previous_recovery_receipt(receiver, mandate, initial=None, ...)` conserva la cadena de archivos y el presupuesto del mandato. Solo al faltar el ZIP del receptor, después de verificar PR, ascendencia, canal e intento, `verified_native_bootstrap_failure` puede comprobar el fallo del subproceso que lee el Issue. Es una comprobación interna de solo lectura. No ofrece una opción al solicitante para descartar un archivo.

`native_tracking_bootstrap_failure(log, load_source, run, job, pr_number) -> bool` recibe el registro terminal de Actions, el lector de fuentes del HEAD histórico, los metadatos del run y job y el número de PR. Exige el primer intento fallido, el mismo HEAD y PR, ZERO_COST_ONLY, una única traza de from_environment → __init__, y las huellas SHA-256 de workflow, script y parche revisados. Un cambio de fuentes requiere revisar de nuevo las líneas de la traza. La presencia de admisión, CLAIM, consumo o reparación invalida esta prueba.

- `True` registra la observación del fallo previo a la admisión. El control continúa con los demás antecedentes y devuelve el archivo consolidado anterior con los mismos intentos, o None si no existía. No concede efectos, un nuevo presupuesto ni un recibo terminal.
- `False` conserva las comprobaciones existentes. Si ninguna acredita el antecedente, `ARTIFACT_CARRIER_SCOPE_UNATTESTED` detiene la admisión. Recuperar logs y fuentes exactos del intento original. Para un archivo admitido se exige el verificador de archivos existente.
- Ejemplo de #6085, [job 154873036560](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50216390270/job/154873036560). El fallo NATIVE_ISSUE_EVENT_BINDING_INVALID ocurrió antes de arrancar el runner. El rechazo encadenado [154874271430](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50216753662/job/154874271430) se verifica por separado mediante la prueba existente de previous_recovery_receipt. Confirmar ambos antecedentes, el presupuesto heredado y la admisión en el mismo PR tras la publicación autorizada. La evaluación de fuente no equivale al retorno productivo de #6085.

### Lectura de ascendencia antes de admitir el contrato

`read_ancestry(receiver, old)` consulta por GET la comparación entre el SHA histórico y el HEAD del receptor. Comparte con la lectura de comentarios los reintentos ante HTTP 500, 502, 503 y 504. Hace hasta tres lecturas con pausas de uno y dos segundos. La ventana de 30 segundos limita el inicio de reintentos. Cada llamada conserva el timeout del transporte. Antes de repetir verifica el HEAD vigente y conserva repositorio, PR, run y SHA. No reenvía escrituras ni consume intentos de reparación.

El llamador exige estado ahead o identical, cero commits por detrás y el SHA histórico como base común. Ante indisponibilidad persistente conserva el error. Un sucesor en intento 1 debe releer toda la cadena. Para el [fallo de comparación de #6085](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50264333876/job/155030494757), la ausencia del archivo solo se explica con la traza terminal exacta del GET previo a admisión, sin marcas de admisión, despacho o consumo y con líneas verificadas contra el runner histórico. La observación no otorga autoridad ni sustituye el recibo de consumo.

Si se agotan las lecturas o el plazo, el receptor conserva el fallo y emite `LF_NATIVE_PRE_ADMISSION_CHECKPOINT` en el log terminal de Actions. El checkpoint reutiliza `failure_checkpoint` sin ejecución admitida. Incluye el GET previsto, ambos SHA, run, PR, error, número de comparaciones, tiempo transcurrido, plazo monotónico del proceso y acción de reconciliación. No abre un cursor, no publica el ZIP de una admisión, no declara reanudación duradera y deja desconocido el saldo material. El sucesor necesita la prueba histórica independiente. Un checkpoint por sí solo nunca autoriza omitir un archivo.

Cada comparación adicional exige una lectura del PR. El límite de tres comparaciones permite hasta dos comprobaciones de HEAD en el camino de reintento normal. Se descartan resultados recibidos fuera de la ventana, limitada por el plazo del carril menos la reserva de 45 segundos. Ese plazo no interrumpe una llamada ya iniciada. Un timeout de proceso, un cliente ausente, HTTP 401, 403, 404 o 429 detienen la lectura sin otra petición automática. Verificar la dependencia, identidad, permisos o cuota antes de reingresar por el carril autorizado.

#### Procedencia de la traza y atribución de fallos

Para acreditar el HTTP transitorio, el verificador recupera el workflow, el script de transporte y su parche en el mismo HEAD histórico. Reaplica el parche en un directorio temporal, sin ejecutar el script. Comprueba en los dos archivos la función, la sentencia y la línea de cada frame. Si falta una fuente, falla el parche o hay indicios de admisión, se conserva el rechazo. La traza de la guarda de PR se acepta únicamente en la ruta exacta del reintento de ascendencia.

En el checkpoint, `planned_path` identifica la comparación prevista. `failed_operation` distingue comparación, comprobación de HEAD, conciliación de merge, plazo e identidad. `path` identifica la ruta fallida si se conoce. La guarda fallida conserva el GET de PR y el número real de comparaciones cursadas. Un JSON inválido detiene la lectura y deja constancia del tipo de error sin publicar la respuesta. No permite descartar el historial. El siguiente ingreso requiere un sucesor autorizado del mismo mandato y PR en intento 1, con la cadena completa y su presupuesto acumulado.

El lector valida el objeto de comparación dentro del checkpoint y conserva los campos adicionales de GitHub. Exige un estado conocido, `behind_by` entero no negativo (excluye booleanos y decimales) y `merge_base_commit.sha` hexadecimal de 40 caracteres en minúscula. Para avanzar, `ahead` o `identical` requieren cero y la base fijada. Con dos SHA fijos, solo corresponde `identical` cuando coinciden.

En `wait_readback.failure_kind`, `INVALID_RESPONSE` indica JSON inválido, estructura incompleta o datos incoherentes y `DIVERGENT_ANCESTRY` indica una comparación coherente `behind` o `diverged`. El informe `validation_report` detalla las comprobaciones fallidas del objeto decodificado. `TRANSPORT_FAILURE`, `IDENTITY` y `DEADLINE` distinguen fallos de lectura, cambio de vínculo y vencimiento. Ninguno habilita la consulta posterior del artefacto, transfiere autoridad ni repone saldo.

### 1.11 A1: observación del registrador real

- **Entrada:** el registrador común `public.lf_record_operation_step_core_v1` recibe la identidad, el contrato y el payload original de un intento nuevo. Después de identidad, contrato y deduplicación, antes del mini-juez/registro, invoca `public.lf_execution_transition_decide_v1` con el evento `ENTER` (o `RETRY` si ya existe intento reparable) y `{"mode":"SHADOW"}`. No añade una regla ni una tabla.
- **Resolución:** se conserva el selector por nodo, G05 y la validación P4 existentes. Sin autoridad de ocurrencia, la parte normativa no se adjudica; la observación no suministra OIDC, CI ni evidencia del Ledger. Un payload que supera el límite vigente queda explícitamente sin evaluar; no cambia el resultado anterior.
- **Salida:** la tabla append-only `private.lf_execution_transition_receipts_v1` conserva el recibo firmado por digest, el contexto y `recorder_observation` (modo SHADOW, applied=false y hash del payload), incluida la evaluación P4 omitida o realizada. El resultado de la transición no concede autoridad ni se aplica al registro legado. Replays idempotentes no crean un segundo intento. Una dependencia fallida queda diagnosticada, no como PASS; si no puede persistirse un recibo, la advertencia D06_A1_SHADOW_RECEIPT_UNAVAILABLE identifica el intento y la acción de reconciliación.
- **Readback:** correlacionar `execution_id`, `step_id`, evento y hash del payload, comprobar `receipt_sha256 = private.lf_sha256_jsonb_v1(decision_material)` y `effect_authority=false`; un recibo SHADOW con norma no evaluada acredita observación, no aplicación del paquete. Comparar los resultados y filas anteriores y posteriores. No reconstruir pins históricos del Frente 2.
- **Estado:** candidato; no publicación/activación sin decisión del dueño. A2 conecta el puerto operativo; A3 prueba exclusivamente el cierre pendiente con la identidad y presupuesto originales y la ruta autorizada.

### 1.12 Cierre C1–C4 · autoridad del intento en el registrador

GATE2 · BEGIN y continuación usan `withVerifiedRpc`. La llamada de servicio a `lf_profile_execution_begin_from_handoff_v1` lleva `x-lf-oidc-repository`, `x-lf-oidc-run` y `x-lf-rpc-sha256` calculado sobre el cuerpo UTF-8 enviado. Verificar en `decision_material.transport` el run y el digest del paso router. Si faltan, revisar identidad y despliegue del Edge y ejecutar un BEGIN nuevo. No reutilizar otro intento. El transporte no acredita hechos normativos.

**Entrada.** El consumidor mantiene su RPC y su contrato. En handleProfileContinuation la identidad que verificó el Edge de #6033 acompaña únicamente los POST de servicio a su propio PostgREST. El Edge emite x-lf-oidc-repository, x-lf-oidc-run y x-lf-rpc-sha256 (SHA-256 del cuerpo RPC UTF-8 exacto). Si la RPC registra varios pasos, cada observación conserva además su paso, evento, UUID y digest de evidencia. El broker de CI acredita el HEAD, no la identidad del intento. No se lee autoridad del payload, de la apertura ni de un run anterior.

**Resultado.** lf_execution_transition_decide_v1 consume el transporte solo en la observación SHADOW del registrador, con rol de servicio y repositorio de la ejecución IN_PROGRESS. Devuelve occurrence_binding.phase=OBSERVED y mantiene applied=false y effect_authority=false. No genera PREPARED reutilizable ni entra al despacho CI. La falta de transporte conserva NORMATIVE_OCCURRENCE_AUTHORITY_MISSING. Recuperar el portador autenticado original. Ante HARNESS_STEP_PIN_UNAVAILABLE recuperar el pin de la revisión exacta. No cambiar el estado de una ejecución terminal.

**Verificación.** Comprobar en el recibo la ejecución, paso, ENTER/RETRY, referencia de run, digest del cuerpo, digest del payload e integridad de decision_material. PG17 compara el resultado y las filas con A1 para servicio válido, rol incorrecto, repositorio distinto y ausencia de transporte. No asimilar fixture a producción. El Train y otros canales que no pasan por este Edge conservan su comportamiento anterior. Para revertir, retirar la emisión del Edge y restaurar la definición anterior por Train.

**Muestra del 21 de diciembre.** 301 observaciones originales de 60 ejecuciones. PASS 0, CORREGIR 0, BLOCK 301. Ninguna tiene occurrence. En la decisión estructural persistida, 245 BLOCK carecen de pin y 56 son ALLOW_WITH_UNDETERMINED. No se pueden adjudicar retrospectivamente las credenciales del intento. Sin reevaluación auténtica no se activa C2 ni se despachan reparaciones de datos históricos.

**C3.** Propuestas CAMBIO con plazo cero en #6290, #6291, #6292 y #6293. Solo promover con juicio en el mismo contexto y hash vigente. Verificar publicada_desde y exigible_desde tras publicar.

**C4.** EXEC-SKILL-9C74393523F60453, contract_judge. D06 seq 53 → 60 OFFERED → 61 DISPATCHED → 62 reintento → 63 STEP_REVALIDATED. Despacho 8899 DONE, 1/3 consumido. La hija cerró CONTROLLED_READ_ONLY_PASS. Acredita reparación del resultado durable y no un PASS normativo. Evidencia en [#6045](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7860748145).

#### Contrato de EJECUCION_PERFIL_LF · publicado en #6335

El lector cuenta contratos activos con objeto lifecycle y SHA-256 válido. En #6332 hubo cero, con un único contrato activo sin ese objeto y sin hash. LIFECYCLE_CONTRACT_NOT_UNIQUE también cubre cero. Conservar la fila y sus permisos. Si hay más de una, reconciliar la autoridad antes de publicar.

La admisión de init_execution declara ADMIT / EXECUTION_REGISTERED. Los otros diez pasos usan STEP_EVIDENCE. El registrador emite ENTER o RETRY. PRODUCE y COMPLETE describen evidencia y cierre en el mapa, sin certificar que se hayan emitido. La migración cambia la revisión, verifica los pines y exige la recalificación oficial en la misma transacción.

Tras Train, iniciar una ejecución nueva, comparar revisión y paso con el pin, exigir DECLARATION_VERIFIED y verificar transporte, ocurrencia, hash y resultado normativo por paso. Ante BLOCK, comprobar acción D07, plazo, mismo intento y saldo. Detener la activación ante evidencia vacía o bloqueo sin salida. Conservar las ejecuciones previas sin reprocesar.

#### D06 por admisión GATE2/OIDC · candidato tras #6338

Entrada sin cambios. El registrador lee la operación EJECUCION_PERFIL_LF, gate2_auto_materialized booleano verdadero y el método OIDC gobernado del manifiesto persistido. Desde allowed.lifecycle.recorder.from aplica ENFORCED/true a cualquier perfil que cumpla esos criterios. El llamador no elige el modo. Las admisiones anteriores conservan el alcance previo por created_at. Los demás carriles conservan su comportamiento.

Antes del Train terminar las ejecuciones ya exigidas sobre la revisión anterior. Si falta política, restaurar el contrato calificado. Si falla el pin o el portador, recuperar la misma ejecución antes de reintentar. Releer hashes, OWNER_LANE y recibos por paso. Ante el primer BLOCK o REPAIR real, contrastar la orden D07 con el paso, ejecución, hash, acción, plazo y presupuesto originales. Conservar ALLOW_WITH_UNDETERMINED como tal.

#### D06 exigible en Procesos y admisión de perfiles · publicado #6338

Train 50865913050 completó #6335 con 41 vínculos y recalificación 15/15. GATE2 #6336, run 50866271361, recibos 424–429. Seis ocurrencias OBSERVED con pin, declaración y hash verificados. Las seis conservaron ALLOW_WITH_UNDETERMINED y NO_VALIDATOR_RULES. Ninguna acredita autoridad normativa. El manifiesto declara el modo de ejecución, pero falta OWNER_LANE. D07 requiere un portador comprobado para recuperar ese paso.

En toda reserva nueva de EJECUCION_PERFIL_LF por GATE2/OIDC, el servidor comprueba la identidad de la ejecución y lee executor_mode del manifiesto. Tras los cuatro pines estructurales y antes de registrar router, declara OWNER_LANE con el ID de la ejecución como dueño. La ruta compara el hash, el carril y el portador PINNED_OWNER de D07 con el repositorio y workflow originales. Una discrepancia revierte la admisión. La repetición conserva el mismo pin. Las reservas históricas no se rellenan.

Después del Train iniciar una ejecución nueva por el canal gobernado. Comprobar un solo OWNER_LANE, su SHA-256 sobre lane y owner, coincidencia con la ejecución y portador D07. Si ocurre un rechazo real, inspeccionar la orden del mismo paso con acción, plazo y presupuesto originales. Con NO_VALIDATOR_RULES conservar ALLOW_WITH_UNDETERMINED.

El corte afecta a nuevas ejecuciones de Procesos por el método OIDC de continuación. D06 conserva los controles previos ante ALLOW o ALLOW_WITH_UNDETERMINED. BLOCK y REPAIR impiden salida limpia y requieren orden de recuperación del mismo intento. Si falta el recibo íntegro o la orden, se revierte el intento. Recuperar el mismo portador sin renovar el plazo. Tras Train revisar ENFORCED con applied=true, el SHA del núcleo, los 40 vínculos de registro y la recalificación. El corte no otorga autoridad de efecto.

### 1.13 C2a

Candidato #6109. El Train y cada tick habilitado cierran como SUPERSEDED los despachos QUEUED o CLAIMED cuya ejecución ya salió de IN_PROGRESS. El claim general devuelve BLOCKED con código y acción si encuentra uno antes del tick. No concede lease. El claim exacto y la caducidad ordinaria se conservan.

Tras el Train, comprobar closed_at de 8865 y 8999 y ausencia de despachos abiertos de ejecuciones terminales. Solo las escaladas 1–7 se retiran por lf_execution_mark_abandoned_v1 con recibo en resolution_evidence. Si cambia el titular, el progreso o la identidad, revisar el cursor tras el rollback. La escalada 8 queda fuera.

### 1.14 Deprecación histórica del 21/12 a las 15:47 Lima

El Train aplica una sola vez la lista cerrada de diez identificadores. Se conserva el estado histórico IN_PROGRESS. Para obtener pendientes se consulta `private.lf_operation_execution_open_v1`. El histórico queda fuera del barrido y no se reanuda. Los ocho perfiles conservan su revisión exacta y las ejecuciones de Skill y SALY conservan la ausencia de pines.

Readback esperado tras el Train, diez filas con `retirada=true` y la disposición de cada encargo en `reason_text`.

```sql
SELECT d.execution_id, d.reason_text, d.deprecated_at, o.execution_id IS NULL AS retirada
FROM private.lf_harness_execution_deprecation_v1 d
LEFT JOIN private.lf_operation_execution_open_v1 o USING (execution_id)
WHERE d.cohort='OWNERLESS_LEGACY_20261221_1547'
ORDER BY d.execution_id;
```

Ante LEGACY_DEPRECATION_BUSY reintentar por Train cuando termine la escritura concurrente. Ante LEGACY_DEPRECATION_ABORT contrastar los IDs informados con la revisión, actividad, pasos, propietario, lease, despacho y vista. El lote se revierte completo. Si reaparece una necesidad, usar la admisión vigente.

### Fallo de paso antes de la evidencia limpia · candidato F/T04

El registrador común incorpora el rechazo de validación del servidor a la decisión D06 antes de sellarla. Conserva el modo de admisión. Una clave dentro de evidence_payload no decide el veredicto. El contrato de transición acepta recorder_failure solo del núcleo registrador.

En la preparación GATE2 vigente, input_validate y context_admission convierten fallos, excepciones y tiempos agotados de sus cargadores en intentos negativos del mismo paso. La selección semántica pendiente conserva su salida. No se guarda el texto de una excepción. La transacción exige orden D07 vinculada o revierte. Ante STEP_LOADER_TIMEOUT, verificar la dependencia y el plazo original. Ante STEP_LOADER_EXCEPTION, corregir el cargador y recuperar la misma ejecución. Para contexto de Producto no resuelto, validar el alcance canónico antes del reintento. No sustituir la selección del perfil ni asignar una pantalla automáticamente.

Consumo por el transporte OIDC existente. Releer execution_id, step_id, attempt_history, hash de D06, orden D07, acción, deadline y budget. Una orden ofrecida o bloqueada se conserva. Reclamar la orden exacta antes de reintentar. Reingresar al mismo paso con evidencia corregida. El despertar automático es independiente. Una caída fuera de la transacción sin señal del ejecutor requiere reconciliación del transporte. Verificación pendiente por Train en E6FDA4B8.

### Compatibilidad de revisiones en continuaciones GATE2

Inventario de pg_proc del 21/12/2026 antes de migrar. 58 coincidencias en la búsqueda de revisión y pin. 92 funciones distintas al añadir definición y SHA. Seis puntos de continuidad del Harness, incluidos dos consumidores existentes. Otros seis consumidores de perfil comprueban el handoff ya admitido. Una coincidencia textual no implica una comparación.

La decisión de continuidad corresponde a private.lf_recorder_revision_matches_v1. La sucesión inicial se obtiene de los recibos calificados de los Train #6341 y #6366. Las sucesiones posteriores requieren una arista directa COMPATIBLE de L09 con ambos extremos verificados, mismo tipo, código y ámbito. Al corte no hay aristas ni activaciones OPERATION. Registrar y calificar los componentes en L09 antes de depender de otra sucesión. Una revisión incompatible requiere reconciliar el registro, sin alterar pines.

En un perfil de solo lectura ya admitido, el adaptador prueba identidad del manifiesto y del paso router, huella y recibo de autorización originales, alcance, calificación y propietario. Solo considera PROFILE_HANDOFF_OPERATION_REVISION_STALE. El veredicto del Router se conserva. La admisión nueva, las firmas de código, las autorizaciones y los efectos siguen exigiendo identidad exacta. No hay transferencia de permiso. Sin nuevo plazo o presupuesto.

Los consumidores del handoff de lectura son `public.lf_profile_native_bridge_prepare_v1`, `public.lf_profile_execution_channel_context_lf_v1`, `public.lf_profile_execution_channel_context_v1`, `public.lf_profile_execution_input_validate_v1`, `public.lf_profile_execution_canonical_read_judge_v1`, `public.lf_profile_screen_selector_semantic_submit_v1`. Prueba PG17 con los dos cursores y dependencias aisladas. Producto debe llegar a context_admission y Evidence a execute_profile. Esto no acredita una reparación del módulo ni un juicio cognitivo.

```sql
SELECT n.nspname, p.proname, p.prosrc ~* 'lf_operation_revision_sha256_v1|lf_execution_pin_current_v1' AS revision_o_pin
from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname not in ('pg_catalog','information_schema') and p.prokind='f' and p.prosrc ~* 'lf_operation_revision_sha256_v1|lf_execution_pin_current_v1|pg_get_functiondef|recorder_core_definition_sha256|producer_definition_sha256'
ORDER BY 1,2;
```

| Función | Búsqueda | Tratamiento |
|---|---|---|
| `inventory.fn_refresh_catalog_v2` | Definición | Inventario |
| `inventory.fn_refresh_db_details_v2` | Definición | Inventario |
| `inventory.fn_refresh_static_incremental_v1` | Definición | Inventario |
| `private.fn_architecture_object_definition_v3` | Definición | Inventario |
| `private.lf_component_readback_projection_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_creator_step_pins_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_d06_validation_plan_v1` | Revisión o pin | Compatibilidad común |
| `private.lf_d07_ci_owner_order_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_d07_ci_successor_context_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_d07_recorded_step_scope_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_execution_lane_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_fact_producer_implementation_valid_v1` | Definición | Integridad o autoridad exacta |
| `private.lf_fact_producer_resolve_declared_v1` | Definición | Integridad o autoridad exacta |
| `private.lf_harness_build_identity_v1` | Revisión o pin | Compatibilidad común |
| `private.lf_harness_contract_version_transition_v1` | Definición | Integridad o autoridad exacta |
| `private.lf_harness_current_failure_guidance_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_harness_fact_receipt_binding_v1` | Definición | Integridad o autoridad exacta |
| `private.lf_harness_normative_calculate_pinned_v1` | Revisión o pin | Compatibilidad común |
| `private.lf_harness_normative_reference_readback_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_harness_prepare_fact_material_candidate_v1` | Definición | Integridad o autoridad exacta |
| `private.lf_harness_reuse_candidate_core_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_lifecycle_creator_generic_qualified_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_operation_direct_root_admit_v1` | Revisión o pin | Integridad o autoridad exacta |
| `private.lf_operation_revision_archive_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_operation_revision_material_ref_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_operation_stage_contract_readback_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `private.lf_recorder_revision_matches_v1` | Revisión o pin | Decisión común |
| `private.lf_sandbox_effect_identity_v2` | Definición | Integridad o autoridad exacta |
| `private.lf_validator_descriptor_v1` | Definición | Sin cambio de continuidad GATE2 |
| `programacion.fn_engineering_blocker_reconcile_v1` | Definición | Sin cambio de continuidad GATE2 |
| `programacion.fn_engineering_ig_validator_assertion_fail_probe_v1` | Definición | Sin cambio de continuidad GATE2 |
| `programacion.fn_engineering_ig_validator_mismatch_probe_v1` | Definición | Sin cambio de continuidad GATE2 |
| `programacion.fn_engineering_ig_validator_mutation_campaign_v1` | Definición | Sin cambio de continuidad GATE2 |
| `programacion.fn_engineering_ig_validator_mutation_case_v2` | Definición | Sin cambio de continuidad GATE2 |
| `programacion.fn_input_governance_release_bundle_manifest_v1` | Definición | Sin cambio de continuidad GATE2 |
| `programacion.fn_input_validator_compaction_batch_v1` | Definición | Integridad o autoridad exacta |
| `programacion.fn_input_validator_oracle_admission_v1` | Definición | Integridad o autoridad exacta |
| `public.lf_canary_strategy_owner_first_assurance_boundary_v2` | Definición | Sin cambio de continuidad GATE2 |
| `public.lf_card_update_controlled_assurance_begin_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_component_readback_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_creator_pin_after_insert_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_creator_pin_bind_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_enforce_lifecycle_transition_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_eval_strategy_matrix_probe_v1` | Definición | Sin cambio de continuidad GATE2 |
| `public.lf_execution_admit_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_execution_artifact_carrier_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_execution_continuation_decide_v1` | Revisión o pin | Compatibilidad común |
| `public.lf_execution_facts_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_execution_owner_declare_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_execution_pin_produce_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_execution_stage_context_v1` | Revisión o pin | Compatibilidad común |
| `public.lf_execution_step_transition_check_v1` | Revisión o pin | Integridad o autoridad exacta |
| `public.lf_execution_transition_check_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_finalize_qualification_independent_review_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_harness_agent_resolve_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_harness_continuity_sweep_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_harness_dispatch_claim_exact_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_harness_recovery_plan_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_j18_train_effect_capture_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_j18_train_effect_readback_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_operation_execution_qualification_guard_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_operation_requalification_bootstrap_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_profile_execution_begin_from_handoff_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_profile_runtime_refresh_promote_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_promote_operation_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_record_operation_step_core_v1` | Revisión o pin | Compatibilidad común |
| `public.lf_router_action_binding_snapshot_v1` | Definición | Router intacto |
| `public.lf_router_downstream_authority_build_v1` | Revisión o pin | Router intacto |
| `public.lf_router_downstream_authority_validate_v1` | Revisión o pin | Router intacto |
| `public.lf_router_governed_caller_route_v1` | Definición | Router intacto |
| `public.lf_router_intent_handoff_v2` | Definición | Router intacto |
| `public.lf_router_profile_execution_handoff_v1` | Revisión o pin | Router intacto |
| `public.lf_router_profile_execution_handoff_validate_v1` | Revisión o pin | Router intacto |
| `public.lf_router_resolve_core_v1` | Revisión o pin | Router intacto |
| `public.lf_router_scope_bind_v1` | Definición | Router intacto |
| `public.lf_router_scope_policy19_bind_internal_v1` | Definición | Router intacto |
| `public.lf_router_scope_policy19_consume_internal_v1` | Definición | Router intacto |
| `public.lf_router_scope_receipt_consume_v2` | Definición | Router intacto |
| `public.lf_router_semantic_action_binding_validate_v1` | Definición | Router intacto |
| `public.lf_router_semantic_resume_validate_v1` | Definición | Router intacto |
| `public.lf_run_card_update_controlled_assurance_e2e_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_run_operation_qualification_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_skill_creation_integral_acceptance_v1` | Revisión o pin | Integridad o autoridad exacta |
| `public.lf_skill_factory_acceptance_probe_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_skill_h_lf_judge_updater_v1` | Revisión o pin | Integridad o autoridad exacta |
| `public.lf_skill_o_open_successor_v1` | Revisión o pin | Integridad o autoridad exacta |
| `public.lf_skill_o_profile_create_v1` | Definición | Integridad o autoridad exacta |
| `public.lf_skill_o_skill_create_v1` | Definición | Integridad o autoridad exacta |
| `public.lf_strategy_canonical_route_guard_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_strategy_matrix_engine_sha256_v1` | Definición | Sin cambio de continuidad GATE2 |
| `public.lf_strategy_terminal_qualification_guard_v1` | Revisión o pin | Sin cambio de continuidad GATE2 |
| `public.lf_test_suite_revision_sha256_v1` | Definición | Sin cambio de continuidad GATE2 |

### Contexto de módulo SALY en Producto

El lector de canal verifica el handoff persistido de solo lectura. Un alcance MODULE con el formato «módulo, fuentes FAMILIA/FAMILIA» resuelve el inventario de candidatas en saly.nucleo_reglas y saly.nucleo_regla_versiones. Para reproducir cada snapshot_sha256 ordenar por código y aplicar SHA-256 UTF-8 a la matriz jsonb de código, estado, versión y hash. Leer las versiones de esa misma huella antes del juicio. La pertenencia al inventario no acredita conformidad, pertenencia a la muestra ni autoridad de cambio.

Ante versión ausente o duplicada reconciliar el origen. Ante deriva recuperar el alcance original. El límite de contexto sigue vigente. Verificar el recibo en lf_eventos y el retorno D06 en el cursor original, sin renovar orden ni plazo.

### Contexto de pieza publicitaria SALY en Producto

El mismo lector resuelve el alcance `PIEZA_PUBLICITARIA` del negocio SALY, solo lectura. `target_hint` lleva el archivo y su huella: «`<archivo>.png, sha256 <64 hex>`», y opcionalmente «`, momento <CÓDIGO>`» con un código de `saly.campaign_moments`. El recibo entrega la huella de la pieza, el logo vigente y cinco fuentes con conteo y `snapshot_sha256`: ficha de empresa, identidad vigente, momentos, reglas comerciales activas y tramos de comisión.

El servidor no guarda la imagen. `artifact_identity` queda como `DECLARED_IN_SEALED_REQUEST_NOT_SERVER_VERIFIED`: quien ejecuta el perfil debe calcular el SHA-256 del archivo que mira y compararlo antes del juicio. `moment_state` conserva `NOT_DECLARED` o `PENDIENTE` cuando el momento falta o no está definido. Leer las fuentes con los lectores indicados antes del juicio. El contexto no aprueba la pieza ni da autoridad de cambio.

Bloqueos: `BLOCK_SALY_AD_PIECE_SCOPE` (formato, ejecución o permiso de efecto), `BLOCK_SALY_AD_PIECE_MOMENT` (código no registrado) y `BLOCK_SALY_AD_PIECE_SOURCE_SET` (lista todas las fuentes ausentes). El límite de contexto sigue vigente.

### Admisión tipada de contexto de Producto · candidato #6967

> El objeto no registrado y el conjunto de objetos ya no bloquean. Ver [contexto del negocio para perfiles](contexto_negocio_perfiles.md).

**No es una activación.** La lectura de Producto del paso 45 debe decidir por negocio y tipo de objetivo sellados; no por perfil ni por el resultado de una búsqueda de pantallas. Conserva `lf_router_profile_execution_handoff_validate_v1`, lectura existente de ejecución, presupuesto verde/amarillo y recibos de contexto. No cambia el Router ni D06/D07.
- LF/PANTALLA conserva el lector LF. SALY/PEDIDO_GRAFICO y SALY/PIEZA_PUBLICITARIA conservan sus lectores. SALY/MODULE con familias explícitas mantiene el contrato de fuente candidata y sus negativos.
- MODULE LF/SALY admite código/nombre completo único de `nucleo_nodos`, padre y huellas del nodo y de `nucleo_reglas_efectivas_v1`; no se selecciona por aproximación. Cero reglas vigentes no es prueba de ausencia de propuestas o autorización de cambios.
- Un tipo no soportado devuelve el código existente `BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED` con `TYPED_SOURCE_BINDING_REQUIRED` en el resumen: recuperar la fuente exacta en el negocio sellado, jamás resolver por una pantalla de otro negocio.
- La recuperación de DOCUMENT/FUENTE con identificación semántica todavía necesita una vinculación verificable por una autoridad existente. No admitir un resumen aportado por el consumidor como fuente oficial, ni usar #6743 por SHA de petición/perfil como excepción. La existencia física de una tabla no otorga acceso a filas (`fn_lf_d2_binding_readback_v1` conserva su alcance). El catálogo `private.lf_source_documents` no contiene las dos fuentes HOME solicitadas ni metadata de negocio en sus 88 secciones observadas; no se inventa esa vinculación.
- El caso original E6FDA4B8 permanece cerrado; D1FF66EA y 4A89E9F9 mantienen su cursor mientras no haya identidad exacta (21 nodos MODULO SALY observados frente a los 22 mencionados). 95D22441 y 5B41B391 tienen LF sellado en un pedido SALY, por lo que bloquear es obligatorio; no cambiar el sello. ABDBDFDB y E3BEBF09 no se declaran recuperados sin fuentes vinculadas. El resultado de PG17 es aislado, no un recibo original.


### Extensión dinámica de contexto · #6969

El adaptador consulta el descubrimiento existente con necesidad HYDRATE_PROFILE_CONTEXT / CONTEXT_SOURCE y esquema LF_PROFILE_CONTEXT_SOURCE_V1 (SHA256 f47adb96ac46202894c6d522eb4ad9927d4150ad18f9cbf33396bc7c69181940). Prioriza el material PINNED ya calificado; si no existe una coincidencia exacta, consulta CURRENT. El ámbito, negocio, tipo y hint exactos provienen del handoff persistido, no del proveedor ni del nombre del perfil. Verifica todos los materiales ofertados, calificación, huellas y presupuesto antes de vincular.

La primera utilización de material de solo lectura se fija en el cursor pendiente mediante el núcleo canónico de vinculación (único escritor, sobrecarga privada con evidencia exacta), usando la fila de ejecución bloqueada, la misma clave de advisory lock y el registro lf_capability_binding. La firma ordinaria de cuatro argumentos conserva sus nueve decisiones y delega al mismo núcleo sin evidencia de material. Exige ejecución activa, permiso de solo lectura, sin lease activo, registro ACTIVE con entry_guard_required=false, interfaz única de material, vigencia exacta y readback PINNED. No invoca proveedores, no modifica pins previos, no elimina LEGACY_EXECUTION_MIGRATION_GATE para capacidades ordinarias y no concede autoridad de efecto. Si falta una condición, conservar el cursor y recuperar la fuente autorizada. El resultado se transporta por los recibos de contexto y presupuesto existentes. El helper solo tiene un consumidor productivo en este candidato: el paso 45; otra etapa requeriría su productor autorizado y su propia integración de necesidad, no cambiar perfiles ni reglas por caso.

PG17 aislado usa el descubrimiento publicado (md5 ff79c67d1c992d8ac4cd3eb66c2693a9), cursor, regla de limpieza y preimagen del vinculador ordinario reales; handoff, calificación y readback son puertos de prueba. Ensaya declaración posterior al bloqueo, nuevo pin sin sembrarlo, dos perfiles, continuidad al siguiente cursor mediante puerto del registrador, conservación de pasos/pines, concurrencia/reintento en dos sesiones, negativos, ejecución terminal y regresión de todas las decisiones del vinculador ordinario. No equivale a ejecución en producción, calificación real de una fuente ni juicio 70/80. La incorporación de una fuente real sigue requiriendo la ruta de registro y calificación existente. Las ejecuciones históricas terminales no son prerequisito de alta de fuentes.


### #6969 — Contexto por etapa y primer origen documental verificable (candidato)
El RPC de contexto conserva su firma inicial y ofrece una sobrecarga de servicio con etapa explícita; el consumidor común recupera cursor, recibo y presupuesto del mismo RUN. No altera perfiles ni sellos. La fuente real es el documento publicado `docs/harness/consumo/saly_admin_empresas_corporaciones.md`, blob `c7b501a48fce95110d870e6b1ee4b27d15e18a0f`, SHA-256 `dfde869f509e55b74d137aa1a0286e3e516a67ad1d31902aef5e84fed3d4ea7e`. Es propuesta documental, no registro operativo. Se instala RELEASED sin CURRENT; calificación y promoción productivas requieren sus propios Train y readback. PG17 ejercita la ruta canónica de normalización, escritura de calificación y promoción en aislamiento, y consumo por etapas 45,47,50,70. El transporte, el ledger inicial y la proyección de componente siguen siendo puertos de laboratorio; no acreditar invocaciones nativas posteriores ni resolver scopes originales por aproximación. Ningún cambio a perfiles, Router, D06/D07. No publicar sin auditoría.


### Continuación nativa con evidencia privada por referencia (candidato T03/T15.2)

La variante de `LF_PROFILE_NATIVE_RESUME_REQUEST_V1` acepta exclusivamente `schema_version`, `execution_id` y `private_material_ref` (objeto con `repository`, `repository_id`, `commit` de 40 hex, `sha256` de los bytes originales y `kind` igual a `profile_output` o `semantic_judge_review`). Cada material está bajo `native-evidence/<execution_id>/profile-native-output.json` o `profile-semantic-judge.json` según el tipo, en un repositorio privado del mismo dueño al que ya tenga acceso la instalación GitHub del receptor. No se admiten URLs, rutas arbitrarias, tokens, contenido inline ni revisiones móviles. La identidad OIDC del workflow público de main, el manifiesto persistido del mismo RUN y el permiso de solo lectura limitan la recuperación. Se usa la misma instalación y el mismo lector GitHub, sin permisos ni proveedores nuevos.

El runner reutiliza el checkout exacto en un worktree temporal fuera de la raíz de los artefactos públicos; el validador, el juez en contexto y los RPC de registro no cambian. El material vuelve a contrastarse en Edge al registrar. Al transporte público solo sale el estado acotado con la huella y el ID; la salida y el recibo de validación se conservan en los mismos pasos privados de Supabase. No se acredita cierre con el recibo de transporte; leer 50/60/70/80 en el ledger. Ante error de instalación, identidad, digest o contenido, reparar la referencia o recuperar la autoridad existente, sin usar Actions del repositorio privado. La versión anterior de continuación inline permanece intacta. Para revertir, retirar el candidato técnico por el Train; no cambiar los pines ni reabrir ejecuciones.

**Recuperación de autoridad temporal (candidato tras #7888):** el rechazo observado `GITHUB_AUTH_READBACK_401` del receptor no acredita acceso privado. El mismo job público de continuación resuelve la referencia mediante el parser existente y, únicamente para una referencia del mismo dueño, solicita a la GitHub App del Train un token de instalación temporal limitado al repositorio exacto y permiso `contents:read`. No se amplían instalaciones, no se guardan tokens en Supabase ni se aceptan en el Issue. El token viaja exclusivamente por TLS al receptor existente con OIDC verificado del job de main; se rechaza fuera de source-bind/continue privados y se comprueba que la instalación enumerada contenga un único repositorio antes de leer bytes. El token se revoca al finalizar el job. Mantener la lectura de servidor previa para consumidores históricos, sin cambiar el lector CI ni las autoridades del Router. Fallar cerrado si la App no tiene el repositorio instalado: no reintentar con un token más amplio. PG17/PASE del candidato no acreditan por sí solos el acceso privado real.

**Frontera del entorno de emisión:** tras la corrida 52016365724, la App del Train no recibe `appId` en `lf-edge-deploy`. El parser existente, en el job sin credenciales, devuelve únicamente el nombre de repositorio privado validado del mismo dueño. El mismo job de continuación usa `lf-merge-train` exclusivamente para ese caso (no se copian claves ni se cambia el Train). El resto conserva `lf-edge-deploy`. El receptor acepta las claims firmadas de main/Issue/entorno Train con la misma identidad de método del manifiesto, pero un alcance interno más estrecho: source-bind/continue de lectura, manifest de solo lectura, preparación/cierre y referencia privada exacta con token temporal; no BEGIN, invocación de skill, escritura de reparación, Núcleo u otras acciones. El permiso real al repositorio y el PASS de la ejecución se acreditan solo por readback vivo.
