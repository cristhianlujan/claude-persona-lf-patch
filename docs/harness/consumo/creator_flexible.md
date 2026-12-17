# Creator flexible — Referencia de API

## 0. Encabezado

| Campo | Valor |
|---|---|
| Pieza | Creator flexible R02/R03/R04/R06/R08/R09 |
| Versión del documento | 2.1 (candidata documental) |
| Fecha | 2026-12-16 Lima |
| PR de documentación | [#6044](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6044) |
| PR de origen | #6034, #6035, #6036, #6038, #6040, #6042 (detalle abajo) |

Punto 9 del checklist: cada siguiente PR debe actualizar esta referencia, esquemas, ejemplos ejecutables, permisos, ciclo de vida, evidencia y estado. No se aprueba una pieza sin su referencia estructurada. Este documento no instala permisos, endpoints, esquemas G05, reglas ni operaciones.

### Para quién es y qué hace

- Profile Creator (otro proyecto): resuelve grafo, template, skills y habilidades; propone materialización gobernada.
- Perfiles existentes: resuelven catálogo compatible y pins; conservan revisiones y límites.
- Constructor de pasos/skills/habilidades: declara identidad estable, contrato, dependencias, versiones y prueba de sucesión.
- Jueces: consumen reporte determinista, pins y evidencia exacta; no conceden efecto.

### Flujo de uso de punta a punta

1. Recuperar mandato y contexto exacto por ruta vigente; aplicar estándar constructivo.
2. Consultar grafo §1.2 y plan §1.1; comprobar reporte completo.
3. Resolver skills §1.6; cuando estén publicados R08, template §1.8 y habilidades §1.7.
4. Para ejecución existente, cuando esté publicado R04, comparar hash §1.4, contexto §1.5 e invalidaciones §1.3. Preservar v1.
5. Proponer cambio a la autoridad existente, validar determinísticamente, calificar/juzgar donde aplique y publicar por Train autorizado; ver recetas §3. No existe aún una única API de escritura de Creator para este flujo.
6. Readback de revisión, pins y fuente; cuando esté publicado R09, consultar §1.9 después del binder/bridge gobernado. No tratar observación como invocación.

### Autenticación y permisos

El consumidor SQL interno usa la identidad PostgreSQL autorizada por la ruta existente. Las funciones de R03/R04/R08 revocan EXECUTE a PUBLIC, anon, authenticated, service_role; el propietario/contexto autorizado es el único acceso previsto. R06/R09 conceden EXECUTE al backend service_role, no al cliente; la concesión no reemplaza USAGE del esquema ni permisos de fuentes. OIDC de GitHub autentica la ruta gobernada existente hacia Edge; no concede directamente EXECUTE ni acceso general a postgres. No se ha instalado un endpoint Edge o Issue dedicado para estas nueve lecturas. No crear nuevos grants ni usar credenciales de producción en el chat. Readback pg_proc: R03 propietario postgres ACL {postgres=X/postgres}; R06 ambas sobrecargas {postgres=X/postgres,service_role=X/postgres}; STABLE. El intento desde supabase_read_only_user de ejecutar creator_plan_v1 devolvió SQLSTATE 42501; no se elevó el rol.

### Convenciones y ejemplos

Errores de dominio: code, action, domain y detail cuando exista, dentro de validation_report (§2.1). SQLSTATE 42501 es error de transporte/autorización, no un validation_report. Ante FAIL o NOT_RUN aplicable, corregir y volver a evaluar; no consumir listas vacías como aceptación. Determinismo antes del juicio. Idempotencia de lectura: mismo snapshot, misma proyección; no significa cache ni pin. Escrituras únicamente por ruta gobernada, con identidad/recibo/CAS aplicable. Los ejemplos JSON de §1 conservan **todos los campos de primer nivel** (salvo respuesta escalar). El literal de documentación "..." señala material no reproducido en el log, no un valor del API; puede recortar una lista, objeto o valor no capturado. Se distinguen campos acreditados por aserciones PG17 y estructura/valores derivados de la fuente exacta. Los logs históricos no imprimen los objetos completos: estos ejemplos no son transcripciones literales de PG17. Falta capturar los JSON íntegros en un carrier aislado autorizado; no se inventan timestamps, hashes o dominios desconocidos. Los casos PG17 remiten al test exacto y etapa de fixture de la migración; no usar identidades ficticias de fixture en producción. Los ejemplos pendientes no se afirman como ejecutados en producción. Donde la prueba existente no invoca la función o caso negativo directamente, se marca explícitamente la brecha de acreditación; no fabricar resultados. Los códigos agrupados son códigos individuales, no un código combinado.

### Estado comprobado de las piezas

| Pieza | Estado GitHub al corte | Fuente exacta |
|---|---|---|
| R02: tipos OPERATION_STEP / SKILL | PUBLICADO — merge 58c7db07de8fc6d34bc1ff284612d7c2fa977fbf | [#6034, 3a1fcc0e](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6034); [SQL](../../../supabase/migrations/20261217001500_lf_creator_flexible_r02_v1.sql) |
| R03: grafo y plan | PUBLICADO — merge ad18b264e5c1022a1e8baf6ef5a36d3da82ab809 | [#6035, 9674afcf](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6035); [SQL](../../../supabase/migrations/20261217003000_lf_creator_flexible_r03_v1.sql) |
| R06: suscripción de skills | PUBLICADO — merge e1b08bca12d9507822b60fa380387e4a8100ae7b; firma y ACL verificadas en Supabase | [#6036](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6036), [SQL cb2adada](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/cb2adada7cde99dfb495341d9fd6988b0d28a5d7/supabase/migrations/20261217013000_lf_creator_flexible_r06_v1.sql) |
| R08: habilidad @major y nodo | Candidato, no merge | [#6038](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6038), [SQL 45690d85](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/45690d852d5baeba32bd1e2665fc7d2116ec6052/supabase/migrations/20261217010000_lf_creator_flexible_r08_v1.sql) |
| R04: Merkle y pins | Candidato, no merge | [#6040](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6040), [SQL a1ace951](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/a1ace951136cc23b0aa5286ff88cf0b4ea2bb629/supabase/migrations/20261217011500_lf_creator_flexible_r04_v1.sql) |
| R09: recibos y métrica | Candidato, no merge; R06 publicado y base sincronizada | [#6042](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6042), [SQL a9f0271f](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/a9f0271fa469fadce4cb647a2b261d64245bfb62/supabase/migrations/20261217020000_lf_creator_flexible_r09_v1.sql); [PASE 5/5, R09_BRIDGE_REGRESSION_PASS](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49960915578/job/153995678020) |

R02/R03/R06 constan además en el catálogo de funciones observado de Supabase; el merge de un candidato no sustituye el readback de su materialización. R06 ya está PUBLICADO y las firmas/ACL están verificadas en Supabase. R09 sincronizado con main en 0ffc15c8cb327982bb99a7298ead1e71ea872a8d (0 commits detrás); la evidencia de a9f0271f es histórica. PASE del nuevo HEAD 0ffc15c8: [run 49967401440 / job 154017106021](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49967401440/job/154017106021), conclusión success, R09_BRIDGE_REGRESSION_PASS y R09_CREATOR_FLEXIBLE_PG17_PASS 5/5, NUCLEO_CI_PASS 17/17. Sin publicación. No se anuncian capacidades pendientes como activas.



## 1. Referencia

Las nueve funciones son las interfaces de lectura de la pieza. No se presume que el esquema public implique permiso RPC. Los escritores y acciones de otras piezas se mencionan como dependencias, no como interfaces nuevas ni como rutas de escritura acreditadas por esta referencia.
### 1.1. private.creator_plan_v1

- **Tipo:** función SQL, STABLE, no SECURITY DEFINER.
- **Firma exacta:** `private.creator_plan_v1(p_operation_code text) RETURNS jsonb`
- **Estado:** PUBLICADO [#6035](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6035), merge ad18b264e5c1022a1e8baf6ef5a36d3da82ab809.
- **Versión y ciclo de vida:** v1 vigente como lector interno; sin sucesor/deprecación/retirada registrados.
- **Permisos:** EXECUTE propietario; PUBLIC, anon, authenticated y service_role revocados. Sin RPC ni endpoint OIDC/Edge específico acreditado.
- **Efectos e idempotencia:** solo lectura, sin escrituras; misma entrada y snapshot producen misma proyección; no concede efectos. 

#### Parámetros

| Nombre | Tipo SQL/JSON | Obligatorio | Descripción / valores válidos |
| --- | --- | --- | --- |
| p_operation_code | text | Sí | Código canónico de operación |

#### Respuesta

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| operation_code | text/null | Siempre | Código consultado |
| steps | array de Step (§2.2) | Siempre | Pasos activos por execution_order |
| edges | array de Edge (§2.2) | Siempre | Dependencias explícitas o conservadoras |
| validation_report | objeto | Siempre | Ver §2.1; comprobar todos los dominios |
| schema_version | text | Siempre | LF_CREATOR_PLAN_V1 |
| ready | boolean | Siempre | PASS del grafo |
| effect_authority | boolean | Siempre | false; no habilita efectos |

#### Errores

| Código | Cuándo ocurre | Acción |
| --- | --- | --- |
| LF_CREATOR_OPERATION_NO_ACTIVE_STEPS | No hay pasos activos | Resolver operación activa |
| LF_CREATOR_STEP_IDENTITY_INVALID | step_order nulo o duplicado | Restaurar identidad única |
| LF_CREATOR_EXECUTION_ORDER_INVALID | execution_order nulo o duplicado | Declarar orden inequívoco |
| LF_CREATOR_INPUT_SHAPE_INVALID | Entrada no reconocida | Corregir esquema §2.2 |
| LF_CREATOR_PRODUCER_NOT_FOUND | Productor ausente | Referenciar step_order de la misma operación |
| LF_CREATOR_PRODUCER_INACTIVE | Productor no activo | Resolver sucesor o activación gobernada |
| LF_CREATOR_PRODUCER_ORDER_INVALID | Productor no anterior | Reordenar conservando identidad |
| LF_CREATOR_PRODUCER_MAJOR_INCOMPATIBLE | Major incompatible | Resolver contrato compatible |
| LF_CREATOR_GRAPH_CYCLE | Ciclo | Eliminar o redirigir dependencia y revalidar |

#### Ejemplos
[PASE PG17 R03](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49945496654/job/153944049878) 5/5. Fixture real R03_FIXTURE_A (después de las tres altas y antes del caso mixed); R03_DOES_NOT_EXIST en caso absent. SQL ejecutable en el PG17 del test con rol propietario. No son registros de producción.

**OK — llamada:**
```sql
SELECT private.creator_plan_v1('R03_FIXTURE_A');
```
**Respuesta (estructura de primer nivel completa, con recortes marcados):**
```json
{
  "operation_code": "R03_FIXTURE_A",
  "steps": [
    {
      "step_order": 90,
      "step_id": "start",
      "execution_order": 10,
      "interface_major": 1,
      "mini_judge_code": "J_start",
      "judges": [],
      "input_required": [
        "request"
      ],
      "inputs": [
        {
          "key": "request",
          "from_step": null,
          "major": null
        }
      ]
    },
    {
      "step_order": 10,
      "step_id": "middle",
      "execution_order": 20,
      "interface_major": 1,
      "mini_judge_code": "J_middle",
      "judges": [],
      "input_required": {
        "source": "legacy"
      },
      "inputs": [
        {
          "key": "source",
          "from_step": 90,
          "major": 1
        }
      ]
    },
    {
      "step_order": 30,
      "step_id": "end",
      "execution_order": 30,
      "interface_major": 1,
      "mini_judge_code": "J_end",
      "judges": [
        "BOUND_JUDGE"
      ],
      "input_required": [
        {
          "key": "result",
          "from_step": 90,
          "major": 1
        }
      ],
      "inputs": [
        {
          "key": "result",
          "from_step": 90,
          "major": 1
        }
      ]
    }
  ],
  "edges": [
    {
      "consumer": 10,
      "producer": 90,
      "key": "source",
      "major": 1,
      "mode": "LEGACY_ALL_PREVIOUS"
    },
    {
      "consumer": 30,
      "producer": 90,
      "key": "result",
      "major": 1,
      "mode": "EXPLICIT"
    }
  ],
  "validation_report": {
    "verdict": "PASS",
    "domains": "...",
    "failures": [],
    "failure_count": 0,
    "domains_not_run": []
  },
  "schema_version": "LF_CREATOR_PLAN_V1",
  "ready": true,
  "effect_authority": false
}
```
**Error — llamada:**
```sql
SELECT private.creator_plan_v1('R03_DOES_NOT_EXIST');
```
**Respuesta (estructura de primer nivel completa; no omitir otros FAIL en uso real):**
```json
{
  "operation_code": "R03_DOES_NOT_EXIST",
  "steps": [],
  "edges": [],
  "validation_report": {
    "verdict": "FAIL",
    "domains": {
      "operation": "FAIL",
      "step_identity": "PASS",
      "execution_order": "PASS",
      "input_shape": "PASS",
      "producer": "PASS",
      "producer_order": "PASS",
      "major": "PASS",
      "cycle": "PASS"
    },
    "failures": [
      {
        "domain": "operation",
        "code": "LF_CREATOR_OPERATION_NO_ACTIVE_STEPS",
        "action": "Resolve an operation with active step contracts",
        "detail": {
          "operation_code": "R03_DOES_NOT_EXIST"
        }
      }
    ],
    "failure_count": 1,
    "domains_not_run": []
  },
  "schema_version": "LF_CREATOR_PLAN_V1",
  "ready": false,
  "effect_authority": false
}
```

### 1.2. private.lf_creator_step_graph_v1

- **Tipo:** función SQL, STABLE, no SECURITY DEFINER.
- **Firma exacta:** `private.lf_creator_step_graph_v1(p_operation_code text) RETURNS jsonb`
- **Estado:** PUBLICADO [#6035](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6035), merge ad18b264e5c1022a1e8baf6ef5a36d3da82ab809.
- **Versión y ciclo de vida:** v1 vigente. R04 propone reemplazo de implementación compatible; no sucesión de interfaz.
- **Permisos:** EXECUTE propietario; PUBLIC, anon, authenticated y service_role revocados. Sin RPC ni endpoint OIDC/Edge específico acreditado.
- **Efectos e idempotencia:** solo lectura, sin escrituras; misma entrada y snapshot producen misma proyección; no concede efectos. 

#### Parámetros

| Nombre | Tipo SQL/JSON | Obligatorio | Descripción / valores válidos |
| --- | --- | --- | --- |
| p_operation_code | text | Sí | Código canónico de operación |

#### Respuesta

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| operation_code | text/null | Siempre | Código consultado |
| steps | array de Step (§2.2) | Siempre | Pasos activos por execution_order |
| edges | array de Edge (§2.2) | Siempre | Dependencias explícitas o conservadoras |
| validation_report | objeto | Siempre | Ver §2.1; comprobar todos los dominios |

#### Errores

| Código | Cuándo ocurre | Acción |
| --- | --- | --- |
| LF_CREATOR_OPERATION_NO_ACTIVE_STEPS | No hay pasos activos | Resolver operación activa |
| LF_CREATOR_STEP_IDENTITY_INVALID | step_order nulo o duplicado | Restaurar identidad única |
| LF_CREATOR_EXECUTION_ORDER_INVALID | execution_order nulo o duplicado | Declarar orden inequívoco |
| LF_CREATOR_INPUT_SHAPE_INVALID | Entrada no reconocida | Corregir esquema §2.2 |
| LF_CREATOR_PRODUCER_NOT_FOUND | Productor ausente | Referenciar step_order de la misma operación |
| LF_CREATOR_PRODUCER_INACTIVE | Productor no activo | Resolver sucesor o activación gobernada |
| LF_CREATOR_PRODUCER_ORDER_INVALID | Productor no anterior | Reordenar conservando identidad |
| LF_CREATOR_PRODUCER_MAJOR_INCOMPATIBLE | Major incompatible | Resolver contrato compatible |
| LF_CREATOR_GRAPH_CYCLE | Ciclo | Eliminar o redirigir dependencia y revalidar |

#### Ejemplos
[PASE PG17 R03](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49945496654/job/153944049878) 5/5. Fixture real R03_FIXTURE_A (después de las tres altas y antes del caso mixed); R03_DOES_NOT_EXIST en caso absent. SQL ejecutable en el PG17 del test con rol propietario. No son registros de producción. Los campos de grafo se comprobaron a través de creator_plan_v1, que invoca esta función y conserva su salida; R04 además comparó el grafo directamente antes/después.

**OK — llamada:**
```sql
SELECT private.lf_creator_step_graph_v1('R03_FIXTURE_A');
```
**Respuesta (estructura de primer nivel completa, con recortes marcados):**
```json
{
  "operation_code": "R03_FIXTURE_A",
  "steps": [
    {
      "step_order": 90,
      "step_id": "start",
      "execution_order": 10,
      "interface_major": 1,
      "mini_judge_code": "J_start",
      "judges": [],
      "input_required": [
        "request"
      ],
      "inputs": [
        {
          "key": "request",
          "from_step": null,
          "major": null
        }
      ]
    },
    {
      "step_order": 10,
      "step_id": "middle",
      "execution_order": 20,
      "interface_major": 1,
      "mini_judge_code": "J_middle",
      "judges": [],
      "input_required": {
        "source": "legacy"
      },
      "inputs": [
        {
          "key": "source",
          "from_step": 90,
          "major": 1
        }
      ]
    },
    {
      "step_order": 30,
      "step_id": "end",
      "execution_order": 30,
      "interface_major": 1,
      "mini_judge_code": "J_end",
      "judges": [
        "BOUND_JUDGE"
      ],
      "input_required": [
        {
          "key": "result",
          "from_step": 90,
          "major": 1
        }
      ],
      "inputs": [
        {
          "key": "result",
          "from_step": 90,
          "major": 1
        }
      ]
    }
  ],
  "edges": [
    {
      "consumer": 10,
      "producer": 90,
      "key": "source",
      "major": 1,
      "mode": "LEGACY_ALL_PREVIOUS"
    },
    {
      "consumer": 30,
      "producer": 90,
      "key": "result",
      "major": 1,
      "mode": "EXPLICIT"
    }
  ],
  "validation_report": {
    "verdict": "PASS",
    "domains": "...",
    "failures": [],
    "failure_count": 0,
    "domains_not_run": []
  }
}
```
**Error — llamada:**
```sql
SELECT private.lf_creator_step_graph_v1('R03_DOES_NOT_EXIST');
```
**Respuesta (estructura de primer nivel completa; no omitir otros FAIL en uso real):**
```json
{
  "operation_code": "R03_DOES_NOT_EXIST",
  "steps": [],
  "edges": [],
  "validation_report": {
    "verdict": "FAIL",
    "domains": {
      "operation": "FAIL",
      "step_identity": "PASS",
      "execution_order": "PASS",
      "input_shape": "PASS",
      "producer": "PASS",
      "producer_order": "PASS",
      "major": "PASS",
      "cycle": "PASS"
    },
    "failures": [
      {
        "domain": "operation",
        "code": "LF_CREATOR_OPERATION_NO_ACTIVE_STEPS",
        "action": "Resolve an operation with active step contracts",
        "detail": {
          "operation_code": "R03_DOES_NOT_EXIST"
        }
      }
    ],
    "failure_count": 1,
    "domains_not_run": []
  }
}
```

### 1.3. private.creator_step_invalidated_v1

- **Tipo:** función SQL, STABLE, no SECURITY DEFINER.
- **Firma exacta:** `private.creator_step_invalidated_v1(p_execution_id text) RETURNS jsonb`
- **Estado:** PENDIENTE [#6040](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6040), a1ace951; no merge.
- **Versión y ciclo de vida:** v1 candidata diagnóstica; sin activación/sucesor/retiro; no cambia cursor.
- **Permisos:** EXECUTE propietario; PUBLIC, anon, authenticated y service_role revocados. Sin RPC ni endpoint OIDC/Edge específico acreditado.
- **Efectos e idempotencia:** solo lectura, sin escrituras; misma entrada y snapshot producen misma proyección; no concede efectos. 

#### Parámetros

| Nombre | Tipo SQL/JSON | Obligatorio | Descripción / valores válidos |
| --- | --- | --- | --- |
| p_execution_id | text | Sí | ID exacto de ejecución |

#### Respuesta

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| execution_id | text | Siempre | ID consultado |
| operation_code | text/null | Siempre | Operación del padre |
| pinned_revision_sha256_v2 | text/null | Siempre | Hash histórico |
| current_revision_sha256_v2 | text/null | Siempre | Hash vivo |
| non_step_changed | boolean | Siempre | Diferencia de material ajeno a pasos |
| invalidated_steps | array de InvalidatedStep (§2.3) | Siempre | Vacío en FAIL |
| validation_report | objeto | Siempre | Ver §2.1; comprobar todos los dominios |
| effect_authority | boolean | Siempre | false; no habilita efectos |

#### Errores

| Código | Cuándo ocurre | Acción |
| --- | --- | --- |
| LF_MERKLE_EXECUTION_NOT_FOUND | Ejecución ausente | Recuperar ID real |
| LF_MERKLE_CREATOR_PIN_IDENTITY_INVALID / LF_MERKLE_ADMISSION_PIN_UNATTESTED / LF_MERKLE_HISTORY_UNATTESTED | Pin, identidad o material histórico no acreditado | Recuperar pin autenticado y preimagen exacta; no fabricar |
| LF_MERKLE_MATERIAL_INVALID / LF_MERKLE_STEP_SET_MISMATCH / LF_MERKLE_STEP_SOURCE_MISSING | Preimagen o conjunto de pasos no coincide | Recuperar material exacto v1 |
| LF_MERKLE_GRAPH_UNRESOLVED / LF_MERKLE_PARENT_UNRESOLVED | Grafo o hash de ancestro no resuelto | Validar grafo y revisiones precedentes |
| LF_CREATOR_OPERATION_NO_ACTIVE_STEPS | No hay pasos activos | Resolver operación activa |
| LF_CREATOR_STEP_IDENTITY_INVALID | step_order nulo o duplicado | Restaurar identidad única |
| LF_CREATOR_EXECUTION_ORDER_INVALID | execution_order nulo o duplicado | Declarar orden inequívoco |
| LF_CREATOR_INPUT_SHAPE_INVALID | Entrada no reconocida | Corregir esquema §2.2 |
| LF_CREATOR_PRODUCER_NOT_FOUND | Productor ausente | Referenciar step_order de la misma operación |
| LF_CREATOR_PRODUCER_INACTIVE | Productor no activo | Resolver sucesor o activación gobernada |
| LF_CREATOR_PRODUCER_ORDER_INVALID | Productor no anterior | Reordenar conservando identidad |
| LF_CREATOR_PRODUCER_MAJOR_INCOMPATIBLE | Major incompatible | Resolver contrato compatible |
| LF_CREATOR_GRAPH_CYCLE | Ciclo | Eliminar o redirigir dependencia y revalidar |

#### Ejemplos
[PASE PG17 R04](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49949181225/job/153956444223) 5/5; fixture r04-in-progress tras cambio de hoja y caso no execution. Solo candidato aislado, no disponible en main.

**OK — llamada:**
```sql
SELECT private.creator_step_invalidated_v1('r04-in-progress');
```
**Respuesta (estructura de primer nivel completa, con recortes marcados):**
```json
{
  "execution_id": "r04-in-progress",
  "operation_code": "R04_FIXTURE",
  "effect_authority": false,
  "pinned_revision_sha256_v2": "...",
  "current_revision_sha256_v2": "...",
  "non_step_changed": "...",
  "invalidated_steps": [
    {
      "step_order": 40,
      "step_id": "leaf",
      "reason": "DIRECT"
    }
  ],
  "validation_report": {
    "verdict": "PASS",
    "domains": {
      "pinned": "PASS",
      "current": "PASS"
    },
    "failures": [],
    "failure_count": 0,
    "domains_not_run": []
  }
}
```
**Error — llamada:**
```sql
SELECT private.creator_step_invalidated_v1('R04_NO_EXECUTION');
```
**Respuesta (estructura de primer nivel completa; no omitir otros FAIL en uso real):**
```json
{
  "execution_id": "R04_NO_EXECUTION",
  "operation_code": null,
  "effect_authority": false,
  "pinned_revision_sha256_v2": null,
  "current_revision_sha256_v2": null,
  "non_step_changed": "...",
  "invalidated_steps": [],
  "validation_report": {
    "verdict": "FAIL",
    "domains": "...",
    "failures": [
      {
        "domain": "...",
        "code": "LF_MERKLE_EXECUTION_NOT_FOUND",
        "action": "...",
        "detail": "..."
      },
      "..."
    ],
    "failure_count": "...",
    "domains_not_run": "..."
  }
}
```

### 1.4. public.lf_operation_revision_sha256_v2

- **Tipo:** función SQL, STABLE, no SECURITY DEFINER.
- **Firma exacta:** `public.lf_operation_revision_sha256_v2(p_operation_code text) RETURNS text`
- **Estado:** PENDIENTE [#6040](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6040), a1ace951; no merge.
- **Versión y ciclo de vida:** v2 candidata opt-in; v1 conserva vigencia y preimagen, sin corte autorizado.
- **Permisos:** EXECUTE propietario; PUBLIC, anon, authenticated y service_role revocados. Sin RPC ni endpoint OIDC/Edge específico acreditado.
- **Efectos e idempotencia:** solo lectura, sin escrituras; misma entrada y snapshot producen misma proyección; no concede efectos. 

#### Parámetros

| Nombre | Tipo SQL/JSON | Obligatorio | Descripción / valores válidos |
| --- | --- | --- | --- |
| p_operation_code | text | Sí | Código canónico de operación |

#### Respuesta

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| resultado escalar | text/null | Siempre | Hash Merkle hex SHA256 de pasos ordenados; null ante FAIL |

#### Errores

| Código | Cuándo ocurre | Acción |
| --- | --- | --- |
| LF_MERKLE_MATERIAL_INVALID / LF_MERKLE_STEP_SET_MISMATCH / LF_MERKLE_STEP_SOURCE_MISSING | Preimagen o conjunto de pasos no coincide | Recuperar material exacto v1 |
| LF_MERKLE_GRAPH_UNRESOLVED / LF_MERKLE_PARENT_UNRESOLVED | Grafo o hash de ancestro no resuelto | Validar grafo y revisiones precedentes |
| LF_CREATOR_OPERATION_NO_ACTIVE_STEPS | No hay pasos activos | Resolver operación activa |
| LF_CREATOR_STEP_IDENTITY_INVALID | step_order nulo o duplicado | Restaurar identidad única |
| LF_CREATOR_EXECUTION_ORDER_INVALID | execution_order nulo o duplicado | Declarar orden inequívoco |
| LF_CREATOR_INPUT_SHAPE_INVALID | Entrada no reconocida | Corregir esquema §2.2 |
| LF_CREATOR_PRODUCER_NOT_FOUND | Productor ausente | Referenciar step_order de la misma operación |
| LF_CREATOR_PRODUCER_INACTIVE | Productor no activo | Resolver sucesor o activación gobernada |
| LF_CREATOR_PRODUCER_ORDER_INVALID | Productor no anterior | Reordenar conservando identidad |
| LF_CREATOR_PRODUCER_MAJOR_INCOMPATIBLE | Major incompatible | Resolver contrato compatible |
| LF_CREATOR_GRAPH_CYCLE | Ciclo | Eliminar o redirigir dependencia y revalidar |

#### Ejemplos
[PASE PG17 R04](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49949181225/job/153956444223): el test compara el hash contra revision_sha256_v2 de la proyección; no imprime el hash literal. La respuesta OK se expresa mediante una consulta de comparación reproducible (boolean SQL, no campo del API).

**OK — llamada:**
```sql
SELECT public.lf_operation_revision_sha256_v2('R04_FIXTURE') = (private.lf_operation_revision_projection_v2('R04_FIXTURE')->>'revision_sha256_v2') AS coincide;
```
**Respuesta (estructura de primer nivel completa, con recortes marcados):**
```json
true
```
**Error — llamada:**
```sql
SELECT public.lf_operation_revision_sha256_v2('R03_DOES_NOT_EXIST');
```
**Respuesta (estructura de primer nivel completa; no omitir otros FAIL en uso real):**
```json
null
```

El ejemplo negativo es derivado de la implementación (no aserción directa de esta llamada en PG17); pendiente de prueba directa. No hay objeto de error en el escalar: recuperar todos los códigos de private.lf_operation_revision_projection_v2(text). No sustituye hash v1 de operación completa; non_step_sha256 se controla aparte.

### 1.5. public.lf_creator_pinned_context_v2

- **Tipo:** función SQL, STABLE, no SECURITY DEFINER.
- **Firma exacta:** `public.lf_creator_pinned_context_v2(p_execution_id text) RETURNS jsonb`
- **Estado:** PENDIENTE [#6040](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6040), a1ace951; no merge.
- **Versión y ciclo de vida:** v2 candidata diagnóstica; no reemplaza v1, sin retiro.
- **Permisos:** EXECUTE propietario; PUBLIC, anon, authenticated y service_role revocados. Sin RPC ni endpoint OIDC/Edge específico acreditado.
- **Efectos e idempotencia:** solo lectura, sin escrituras; misma entrada y snapshot producen misma proyección; no concede efectos. 

#### Parámetros

| Nombre | Tipo SQL/JSON | Obligatorio | Descripción / valores válidos |
| --- | --- | --- | --- |
| p_execution_id | text | Sí | ID exacto de ejecución |

#### Respuesta

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| schema_version | text | Siempre | LF_CREATOR_PINNED_CONTEXT_V2 |
| legacy_context | jsonb/null | Siempre | Resultado v1 íntegro |
| legacy_context_accepted | boolean | Siempre | v1 no null |
| step_pins | objeto de StepPin (§2.3) | Siempre | Indexado por step_order |
| pinned_revision_sha256_v2 | text/null | Siempre | Hash histórico |
| invalidation | objeto §1.3 | Siempre | Informe independiente de invalidación |
| validation_report | objeto | Siempre | Ver §2.1; comprobar todos los dominios |
| effect_authority | boolean | Siempre | false; no habilita efectos |

#### Errores

| Código | Cuándo ocurre | Acción |
| --- | --- | --- |
| LF_MERKLE_EXECUTION_NOT_FOUND | Ejecución ausente | Recuperar ID real |
| LF_MERKLE_CREATOR_PIN_IDENTITY_INVALID / LF_MERKLE_ADMISSION_PIN_UNATTESTED / LF_MERKLE_HISTORY_UNATTESTED | Pin, identidad o material histórico no acreditado | Recuperar pin autenticado y preimagen exacta; no fabricar |
| LF_MERKLE_MATERIAL_INVALID / LF_MERKLE_STEP_SET_MISMATCH / LF_MERKLE_STEP_SOURCE_MISSING | Preimagen o conjunto de pasos no coincide | Recuperar material exacto v1 |
| LF_MERKLE_GRAPH_UNRESOLVED / LF_MERKLE_PARENT_UNRESOLVED | Grafo o hash de ancestro no resuelto | Validar grafo y revisiones precedentes |
| LF_CREATOR_OPERATION_NO_ACTIVE_STEPS | No hay pasos activos | Resolver operación activa |
| LF_CREATOR_STEP_IDENTITY_INVALID | step_order nulo o duplicado | Restaurar identidad única |
| LF_CREATOR_EXECUTION_ORDER_INVALID | execution_order nulo o duplicado | Declarar orden inequívoco |
| LF_CREATOR_INPUT_SHAPE_INVALID | Entrada no reconocida | Corregir esquema §2.2 |
| LF_CREATOR_PRODUCER_NOT_FOUND | Productor ausente | Referenciar step_order de la misma operación |
| LF_CREATOR_PRODUCER_INACTIVE | Productor no activo | Resolver sucesor o activación gobernada |
| LF_CREATOR_PRODUCER_ORDER_INVALID | Productor no anterior | Reordenar conservando identidad |
| LF_CREATOR_PRODUCER_MAJOR_INCOMPATIBLE | Major incompatible | Resolver contrato compatible |
| LF_CREATOR_GRAPH_CYCLE | Ciclo | Eliminar o redirigir dependencia y revalidar |

#### Ejemplos
[PASE PG17 R04](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49949181225/job/153956444223): se acreditaron pin, invalidación, preservación v1 y ACL del wrapper. **Ejemplos del wrapper derivados del SQL, no llamada directa acreditada**; pendiente de prueba directa.

**OK — llamada:**
```sql
SELECT public.lf_creator_pinned_context_v2('r04-in-progress');
```
**Respuesta (estructura de primer nivel completa, con recortes marcados):**
```json
{
  "schema_version": "LF_CREATOR_PINNED_CONTEXT_V2",
  "legacy_context": "...",
  "legacy_context_accepted": "...",
  "step_pins": "...",
  "pinned_revision_sha256_v2": "...",
  "invalidation": "...",
  "validation_report": {
    "verdict": "PASS",
    "domains": "...",
    "failures": [],
    "failure_count": 0,
    "domains_not_run": []
  },
  "effect_authority": false
}
```
**Error — llamada:**
```sql
SELECT public.lf_creator_pinned_context_v2('R04_NO_EXECUTION');
```
**Respuesta (estructura de primer nivel completa; no omitir otros FAIL en uso real):**
```json
{
  "schema_version": "LF_CREATOR_PINNED_CONTEXT_V2",
  "legacy_context": "...",
  "legacy_context_accepted": "...",
  "step_pins": {},
  "pinned_revision_sha256_v2": null,
  "invalidation": {
    "execution_id": "R04_NO_EXECUTION",
    "operation_code": null,
    "effect_authority": false,
    "pinned_revision_sha256_v2": null,
    "current_revision_sha256_v2": null,
    "non_step_changed": "...",
    "invalidated_steps": [],
    "validation_report": {
      "verdict": "FAIL",
      "domains": "...",
      "failures": [
        {
          "domain": "...",
          "code": "LF_MERKLE_EXECUTION_NOT_FOUND",
          "action": "...",
          "detail": "..."
        },
        "..."
      ],
      "failure_count": "...",
      "domains_not_run": "..."
    }
  },
  "validation_report": {
    "verdict": "FAIL",
    "domains": "...",
    "failures": [
      {
        "domain": "...",
        "code": "LF_MERKLE_EXECUTION_NOT_FOUND",
        "action": "...",
        "detail": "..."
      },
      "..."
    ],
    "failure_count": "...",
    "domains_not_run": "..."
  },
  "effect_authority": false
}
```

Comprobar además legacy_context_accepted e invalidation.validation_report; no asumir PASS del wrapper como aceptación de v1.

### 1.6. private.skill_resolve_v1

- **Tipo:** función SQL, STABLE, no SECURITY DEFINER.
- **Firma exacta:** `private.skill_resolve_v1(p_profile_code text,p_channel text) RETURNS jsonb` y `private.skill_resolve_v1(p_profile_code text,p_channel text,p_ctx jsonb) RETURNS jsonb`
- **Estado:** PUBLICADO [#6036](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6036), merge e1b08bca12d9507822b60fa380387e4a8100ae7b.
- **Versión y ciclo de vida:** v1 vigente; no sucesor/retiro registrado; R09 añade observación en escritores, no sustituye este lector.
- **Permisos:** EXECUTE postgres y service_role (R06 confirmado por pg_proc; R09 según SQL candidato). PUBLIC, anon, authenticated revocados; no RPC cliente. Rol de servicio solo en backend autorizado; no entregar credencial al agente.
- **Efectos e idempotencia:** solo lectura, sin escrituras; misma entrada y snapshot producen misma proyección; no concede efectos. 

#### Parámetros

| Nombre | Tipo SQL/JSON | Obligatorio | Descripción / valores válidos |
| --- | --- | --- | --- |
| p_profile_code | text | Sí | Perfil CURRENT |
| p_channel | text | Sí | Canal autorizado |
| p_ctx | jsonb | No en sobrecarga de dos args; sí en la de tres | {} o contexto real; input.execution_id y request_text para política de negocio |

#### Respuesta

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| profile_code | text | Siempre | Perfil |
| channel | text | Siempre | Canal |
| skills | array de ResolvedSkill (§2.4) | Siempre | Candidatos; vacío en FAIL |
| validation_report | objeto | Siempre | Ver §2.1; comprobar todos los dominios |
| effect_authority | boolean | Siempre | false; no habilita efectos |

#### Errores

| Código | Cuándo ocurre | Acción |
| --- | --- | --- |
| SKILL_PROFILE_AUTHORITY_INVALID | Perfil no CURRENT o canal no permitido | Recuperar autoridad de perfil/canal |
| SKILL_SUBSCRIPTION_CRITERION_INVALID | Criterio o ámbito de patrón inválido | Corregir cuatro listas y respetar ámbito |
| SKILL_POLICY_CATALOG_SOURCE_INVALID | Catálogo/descriptor/operación/efecto incompatibles | Recuperar READY/CURRENT y revisión exacta |
| SKILL_OWNER_AUTHORITY_REQUIRED | Política requiere dueño | Obtener autorización gobernada |

#### Ejemplos
[PASE PG17 R06](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49964320455/job/154006901932) 5/5, 10 perfiles y 48 contextos. ACT-0051/PRODUCTO es identidad del fixture y también consta en catálogo vivo; R06_MATCH existe **solo en fixture**. OK tras alta de R06_MATCH; error después del caso R06_BAD* y eliminación del descriptor de R06_MATCH. Misma llamada, distintos snapshots.

**OK — llamada:**
```sql
SELECT private.skill_resolve_v1('ACT-0051','PRODUCTO');
```
**Respuesta (estructura de primer nivel completa, con recortes marcados):**
```json
{
  "profile_code": "ACT-0051",
  "channel": "PRODUCTO",
  "effect_authority": false,
  "skills": [
    {
      "skill_code": "R06_MATCH",
      "reason": "SUBSCRIPTION",
      "policy_skill_code": "*",
      "selection_mode": "SEMANTIC_OPTIONAL",
      "required_operation": "EJECUCION_PERFIL_LF",
      "allowed_effects": [
        "READ_ONLY"
      ],
      "owner_decision_required": false,
      "applicability_contract": {
        "subscription": {
          "channels": [
            "PRODUCTO"
          ],
          "allowed_effects": [
            "READ_ONLY"
          ],
          "domains": [
            "R06"
          ],
          "tags": [
            "approved"
          ]
        }
      },
      "enabled": true,
      "catalog_status": "READY",
      "effect": "READ_ONLY",
      "catalog_operation": "EJECUCION_PERFIL_LF",
      "handler_fn": "lf_skill_h_fixture",
      "input_required": [],
      "descriptor_status": "CURRENT",
      "descriptor": {
        "schema_version": "LF_SKILL_SELECTION_DESCRIPTOR_V1",
        "domain": "R06",
        "tags": [
          "approved"
        ],
        "selection_evidence": [
          {
            "kind": "fixture"
          }
        ]
      },
      "source_revision": "rev1",
      "source_ref": "fixture"
    },
    "..."
  ],
  "validation_report": {
    "verdict": "PASS",
    "domains": "...",
    "failures": [],
    "failure_count": 0,
    "domains_not_run": []
  }
}
```
**Error — llamada:**
```sql
SELECT private.skill_resolve_v1('ACT-0051','PRODUCTO');
```
**Respuesta (estructura de primer nivel completa; no omitir otros FAIL en uso real):**
```json
{
  "profile_code": "ACT-0051",
  "channel": "PRODUCTO",
  "effect_authority": false,
  "skills": [],
  "validation_report": {
    "verdict": "FAIL",
    "domains": "...",
    "failures": [
      {
        "domain": "...",
        "code": "SKILL_SUBSCRIPTION_CRITERION_INVALID",
        "action": "...",
        "detail": "..."
      },
      {
        "domain": "...",
        "code": "SKILL_POLICY_CATALOG_SOURCE_INVALID",
        "action": "...",
        "detail": "..."
      },
      "..."
    ],
    "failure_count": "...",
    "domains_not_run": "..."
  }
}
```

El ejemplo OK muestra solo el elemento comprobado; puede haber otras skills. La sobrecarga sin contexto delega con {}; negocio exige handoff real. No es una selección semántica ni invocación.

### 1.7. private.capability_resolve_v1

- **Tipo:** función SQL, STABLE, no SECURITY DEFINER.
- **Firma exacta:** `private.capability_resolve_v1(p_profile_spec jsonb) RETURNS jsonb`
- **Estado:** PENDIENTE [#6038](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6038), 45690d85; no merge.
- **Versión y ciclo de vida:** v1 candidata; no sucesor/retiro. Usa versión nativa, no CAPABILITY L09.
- **Permisos:** EXECUTE propietario; PUBLIC, anon, authenticated y service_role revocados. Sin RPC ni endpoint OIDC/Edge específico acreditado.
- **Efectos e idempotencia:** solo lectura, sin escrituras; misma entrada y snapshot producen misma proyección; no concede efectos. 

#### Parámetros

| Nombre | Tipo SQL/JSON | Obligatorio | Descripción / valores válidos |
| --- | --- | --- | --- |
| p_profile_spec | jsonb | Sí | CapabilitySpec §2.5; profile_code, capabilities, execution_id opcional |

#### Respuesta

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| schema_version | text | Siempre | LF_CAPABILITY_PROFILE_RESOLUTION_V1 |
| profile_code | text/null | Siempre | Perfil solicitado |
| l09_capability_type_registered | boolean | Siempre | Registro de tipo con execution_supported |
| capabilities | array de ResolvedCapability (§2.5) | Siempre | Vacío en FAIL |
| validation_report | objeto | Siempre | Ver §2.1; comprobar todos los dominios |
| effect_authority | boolean | Siempre | false; no habilita efectos |

#### Errores

| Código | Cuándo ocurre | Acción |
| --- | --- | --- |
| LF_CAPABILITY_SPEC_INVALID | Spec incompleto | Declarar profile_code y capabilities |
| LF_CAPABILITY_BINDING_CONTEXT_INVALID | Ejecución no pertenece al perfil | Recuperar ejecución exacta |
| LF_CAPABILITY_REFERENCE_INVALID | Referencia inválida | Usar CODIGO@major |
| LF_CAPABILITY_REFERENCE_DUPLICATE | Referencia repetida | Deduplicar |
| LF_CAPABILITY_BINDING_MAJOR_AMBIGUOUS | Dos majors del mismo código con ejecución | Reconciliar una major por binding |
| LF_CAPABILITY_CODE_NOT_FOUND | Código no existe | Resolver registro |
| LF_CAPABILITY_INACTIVE | Habilidad inactiva | Recuperar ciclo gobernado |
| LF_CAPABILITY_MAJOR_NOT_FOUND | Major no existe | Calificar o suscribir major existente |
| LF_CAPABILITY_RELEASE_NOT_RESOLVED | No hay release en línea promovida | Recuperar release promovido |
| LF_CAPABILITY_PIN_NOT_RESOLVED | Pin exacto no resuelto | Recuperar versión/hash/major/binding |

#### Ejemplos
[PASE PG17 R08](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49946340338/job/153946912200) 5/5; snapshot posterior a promote 1.1.0 y binding EXEC-X pin 1.0.0, candidato aislado.

**OK — llamada:**
```sql
SELECT private.capability_resolve_v1('{"profile_code":"X","capabilities":["R08_CAP@1"]}'::jsonb);
```
**Respuesta (estructura de primer nivel completa, con recortes marcados):**
```json
{
  "schema_version": "LF_CAPABILITY_PROFILE_RESOLUTION_V1",
  "profile_code": "X",
  "effect_authority": false,
  "l09_capability_type_registered": false,
  "capabilities": [
    {
      "reference": "R08_CAP@1",
      "capability_code": "R08_CAP",
      "major": 1,
      "version": "1.1.0",
      "manifest_sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
      "resolution": "PROMOTED_VERSION_LINEAGE"
    }
  ],
  "validation_report": {
    "verdict": "PASS",
    "domains": "...",
    "failures": [],
    "failure_count": 0,
    "domains_not_run": []
  }
}
```
**Error — llamada:**
```sql
SELECT private.capability_resolve_v1('{"profile_code":"X","capabilities":["R08_CAP@2"],"execution_id":"EXEC-X"}'::jsonb);
```
**Respuesta (estructura de primer nivel completa; no omitir otros FAIL en uso real):**
```json
{
  "schema_version": "LF_CAPABILITY_PROFILE_RESOLUTION_V1",
  "profile_code": "X",
  "effect_authority": false,
  "l09_capability_type_registered": false,
  "capabilities": [],
  "validation_report": {
    "verdict": "FAIL",
    "domains": "...",
    "failures": [
      {
        "domain": "...",
        "code": "LF_CAPABILITY_PIN_NOT_RESOLVED",
        "action": "...",
        "detail": "..."
      },
      "..."
    ],
    "failure_count": "...",
    "domains_not_run": "..."
  }
}
```

### 1.8. private.lf_creator_profile_node_template_v1

- **Tipo:** función SQL, STABLE, no SECURITY DEFINER.
- **Firma exacta:** `private.lf_creator_profile_node_template_v1(p_profile_code text,p_scope_node text) RETURNS jsonb`
- **Estado:** PENDIENTE [#6038](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6038), 45690d85; no merge.
- **Versión y ciclo de vida:** v1 candidata; no sucesor/deprecación/retiro. Template, no escritor.
- **Permisos:** EXECUTE propietario; PUBLIC, anon, authenticated y service_role revocados. Sin RPC ni endpoint OIDC/Edge específico acreditado.
- **Efectos e idempotencia:** solo lectura, sin escrituras; misma entrada y snapshot producen misma proyección; no concede efectos. 

#### Parámetros

| Nombre | Tipo SQL/JSON | Obligatorio | Descripción / valores válidos |
| --- | --- | --- | --- |
| p_profile_code | text | Sí | Alfanumérico inicial, resto alfanumérico/guion/underscore |
| p_scope_node | text | Sí | Padre existente GLOBAL, AMBITO, MODULO |

#### Respuesta

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| schema_version | text | Siempre | LF_PROFILE_NODE_TEMPLATE_V1 |
| node | Node (§2.5)/null | Siempre | null si FAIL |
| inheritance | text | Siempre | HEREDA |
| validation_report | objeto | Siempre | Ver §2.1; comprobar todos los dominios |
| effect_authority | boolean | Siempre | false; no habilita efectos |

#### Errores

| Código | Cuándo ocurre | Acción |
| --- | --- | --- |
| LF_PROFILE_NODE_IDENTITY_INVALID | Código no canónico | Corregir identidad |
| LF_PROFILE_NODE_SCOPE_INVALID | Padre ausente o nivel no admitido | Resolver GLOBAL/AMBITO/MODULO |
| LF_PROFILE_NODE_PARENT_CONFLICT | Nodo existente con otro padre/nivel | Reconciliar por sucesión, no reparentar |

#### Ejemplos
[PASE PG17 R08](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49946340338/job/153946912200) 5/5; fixture X y ETAPA.R08, error MISSING; se acredita que template no escribe.

**OK — llamada:**
```sql
SELECT private.lf_creator_profile_node_template_v1('X','ETAPA.R08');
```
**Respuesta (estructura de primer nivel completa, con recortes marcados):**
```json
{
  "schema_version": "LF_PROFILE_NODE_TEMPLATE_V1",
  "effect_authority": false,
  "node": {
    "codigo": "PERFIL.X",
    "padre": "ETAPA.R08",
    "nivel": "MODULO",
    "pantalla_id": null,
    "nota": "Profile scope inheritance; no copied rules"
  },
  "inheritance": "HEREDA",
  "validation_report": {
    "verdict": "PASS",
    "domains": {
      "identity": "PASS",
      "scope": "PASS",
      "existing_node": "PASS"
    },
    "failures": [],
    "failure_count": 0,
    "domains_not_run": []
  }
}
```
**Error — llamada:**
```sql
SELECT private.lf_creator_profile_node_template_v1('X','MISSING');
```
**Respuesta (estructura de primer nivel completa; no omitir otros FAIL en uso real):**
```json
{
  "schema_version": "LF_PROFILE_NODE_TEMPLATE_V1",
  "effect_authority": false,
  "node": null,
  "inheritance": "HEREDA",
  "validation_report": {
    "verdict": "FAIL",
    "domains": {
      "identity": "PASS",
      "scope": "FAIL",
      "existing_node": "..."
    },
    "failures": "...",
    "failure_count": "...",
    "domains_not_run": []
  }
}
```

### 1.9. private.lf_skill_subscription_metrics_v1

- **Tipo:** función SQL, STABLE, no SECURITY DEFINER.
- **Firma exacta:** `private.lf_skill_subscription_metrics_v1(p_profile_code text,p_channel text,p_ctx jsonb DEFAULT '{}'::jsonb) RETURNS jsonb`
- **Estado:** PENDIENTE [#6042](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6042), 0ffc15c8c; no merge. Base main sincronizada.
- **Versión y ciclo de vida:** v1 candidata; R06 requerido; no sucesor/retiro.
- **Permisos:** EXECUTE postgres y service_role (R06 confirmado por pg_proc; R09 según SQL candidato). PUBLIC, anon, authenticated revocados; no RPC cliente. Rol de servicio solo en backend autorizado; no entregar credencial al agente.
- **Efectos e idempotencia:** solo lectura, sin escrituras; misma entrada y snapshot producen misma proyección; no concede efectos. 

#### Parámetros

| Nombre | Tipo SQL/JSON | Obligatorio | Descripción / valores válidos |
| --- | --- | --- | --- |
| p_profile_code | text | Sí | Perfil CURRENT |
| p_channel | text | Sí | Canal autorizado |
| p_ctx | jsonb | No | Default {}; contexto real como §1.6 |

#### Respuesta

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| profile_code | text | Siempre | Perfil |
| channel | text | Siempre | Canal |
| status | text | Siempre | READY/BLOCKED |
| visible_count | integer/null | Siempre | Skills distintas visibles; null en FAIL |
| subscription_count | integer/null | Siempre | Visibles por suscripción; null en FAIL |
| skills | array de MetricSkill (§2.6) | Siempre | Visibles; vacío en FAIL |
| historical_subscriptions | array de HistoricalSubscription (§2.6) | Siempre | Primera observación y visibilidad actual; vacío en FAIL |
| validation_report | objeto | Siempre | Ver §2.1; comprobar todos los dominios |
| effect_authority | boolean | Siempre | false; no habilita efectos |

#### Errores

| Código | Cuándo ocurre | Acción |
| --- | --- | --- |
| SKILL_PROFILE_AUTHORITY_INVALID | Perfil no CURRENT o canal no permitido | Recuperar autoridad de perfil/canal |
| SKILL_SUBSCRIPTION_CRITERION_INVALID | Criterio o ámbito de patrón inválido | Corregir cuatro listas y respetar ámbito |
| SKILL_POLICY_CATALOG_SOURCE_INVALID | Catálogo/descriptor/operación/efecto incompatibles | Recuperar READY/CURRENT y revisión exacta |
| SKILL_OWNER_AUTHORITY_REQUIRED | Política requiere dueño | Obtener autorización gobernada |
| SKILL_SUBSCRIPTION_RECEIPT_INTEGRITY_INVALID | Hash o identidad de observación no coincide | Recuperar recibo exacto; no inferir fecha |

#### Ejemplos
[PASE PG17 R09](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49960915578/job/153995678020) 5/5 y R09_BRIDGE_REGRESSION_PASS. Fixture P_TEST/TEST después de bind; no disponible en producción.

**OK — llamada:**
```sql
SELECT private.lf_skill_subscription_metrics_v1('P_TEST','TEST');
```
**Respuesta (estructura de primer nivel completa, con recortes marcados):**
```json
{
  "profile_code": "P_TEST",
  "channel": "TEST",
  "status": "READY",
  "visible_count": 2,
  "subscription_count": 1,
  "skills": [
    {
      "skill_code": "EXPLICIT_A",
      "reason": "EXPLICIT",
      "descriptor_revision": "rev1",
      "first_seen_at": null,
      "first_descriptor_revision": null
    },
    {
      "skill_code": "MATCH_A",
      "reason": "SUBSCRIPTION",
      "descriptor_revision": "rev1",
      "first_seen_at": "...",
      "first_descriptor_revision": "rev1"
    }
  ],
  "historical_subscriptions": [
    {
      "skill_code": "MATCH_A",
      "first_seen_at": "...",
      "descriptor_revision": "rev1",
      "descriptor_version": "LF_SKILL_SELECTION_DESCRIPTOR_V1",
      "currently_subscribed": true
    }
  ],
  "validation_report": {
    "verdict": "PASS",
    "domains": "...",
    "failures": [],
    "failure_count": 0,
    "domains_not_run": []
  },
  "effect_authority": false
}
```
**Error — llamada:**
```sql
SELECT private.lf_skill_subscription_metrics_v1('R03_DOES_NOT_EXIST','TEST');
```
**Respuesta (estructura de primer nivel completa; no omitir otros FAIL en uso real):**
```json
{
  "profile_code": "R03_DOES_NOT_EXIST",
  "channel": "TEST",
  "status": "BLOCKED",
  "visible_count": null,
  "subscription_count": null,
  "skills": [],
  "historical_subscriptions": [],
  "validation_report": {
    "verdict": "FAIL",
    "domains": "...",
    "failures": [
      {
        "domain": "...",
        "code": "SKILL_PROFILE_AUTHORITY_INVALID",
        "action": "...",
        "detail": "..."
      },
      "..."
    ],
    "failure_count": "...",
    "domains_not_run": "..."
  },
  "effect_authority": false
}
```

Ejemplo negativo derivado del SQL, no aserción directa del lector métrico; pendiente de prueba específica. El test negativo R09 ejercitó recorder, no métrica. first_seen_at es observación, no fecha de alta; null si no se observó.

## 2. Esquemas compartidos

Esquemas JSON de proyección según SQL fuente; no constituyen registros G05 nuevos. Ninguna de las nueve funciones declara un esquema G05 propio en estas migraciones. La evidencia tipada de operaciones/jueces usa su registro vigente, no estas proyecciones como sustituto.

### 2.1 ValidationReport y Failure

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| verdict | text | Sí | PASS/FAIL |
| domains | objeto string→string | Sí | PASS/FAIL/NOT_RUN; leer todos |
| failures | Failure[] | Sí | Todos los hallazgos |
| failure_count | integer | Sí | Cantidad |
| domains_not_run | string[] | Sí | Dependientes no ejecutados |

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| domain | text | Sí | Dominio |
| code | text | Sí | Código causal |
| action | text | Sí | Corrección |
| detail | jsonb | No | Material causal cuando lo incluye la fuente |

Ejemplo completo de reporte de grafo ausente, derivado del SQL R03 y caso PG17 absent: 
```json
{
  "verdict": "FAIL",
  "domains": {
    "operation": "FAIL",
    "step_identity": "PASS",
    "execution_order": "PASS",
    "input_shape": "PASS",
    "producer": "PASS",
    "producer_order": "PASS",
    "major": "PASS",
    "cycle": "PASS"
  },
  "failures": [
    {
      "domain": "operation",
      "code": "LF_CREATOR_OPERATION_NO_ACTIVE_STEPS",
      "action": "Resolve an operation with active step contracts",
      "detail": {
        "operation_code": "R03_DOES_NOT_EXIST"
      }
    }
  ],
  "failure_count": 1,
  "domains_not_run": []
}
```

### 2.2 InputDependency, Step, Edge

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| key | text no vacío | Sí | Nombre del input |
| from_step | integer | Sí | step_order estable del productor |
| major | integer positivo | Sí | Major de interfaz |

Sin claves adicionales. Legacy: string, array de strings o mapa objeto; se deriva dependencia con todos los anteriores; primer paso puede tener entrada externa. Ejemplo fixture: 
```json
{"key":"result","from_step":90,"major":1}
```


| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| step_order | integer | Sí | Identidad estable |
| step_id | text | Sí | ID paso |
| execution_order | integer | Sí | Posición |
| interface_major | integer/null | Sí | Major de componente |
| mini_judge_code | text/null | Sí | Mini juez |
| judges | text[] | Sí | Jueces vinculados activos |
| input_required | jsonb | Sí | Original |
| inputs | array de {key,from_step,major} | Sí | Normalización; from_step/major pueden ser null en legacy externo |

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| consumer | integer | Sí | step_order consumidor |
| producer | integer | Sí | step_order productor |
| key | text | Sí | Input |
| major | integer/null | Sí | Major |
| mode | text | Sí | EXPLICIT/LEGACY_ALL_PREVIOUS |

Ejemplo Edge de fixture R03 (derivado del input explícito): 
```json
{"consumer":30,"producer":90,"key":"result","major":1,"mode":"EXPLICIT"}
```

### 2.3 StepPin, InvalidatedStep, MerkleProjection

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| step_order | integer | Sí | Identidad |
| step_id | text | Sí | Paso |
| execution_order | integer | Sí | Orden |
| component_revision_sha256 | text | Sí | Hash componente |
| revision_sha256 | text | Sí | Hash Merkle |
| producer_steps | integer[] | Sí | Productores |

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| step_order | integer | Sí | Identidad |
| step_id | text | Sí | Paso |
| reason | text | Sí | ADDED/REMOVED/DIRECT/DEPENDENCY |

Ejemplo PG17: 
```json
{"step_order":40,"step_id":"leaf","reason":"DIRECT"}
```


| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| schema_version | text | Sí en proyección completa | LF_OPERATION_MERKLE_V2 |
| operation_code | text | Sí | Operación |
| effect_authority | boolean | Sí | false |
| revision_sha256_v1 | text/null | Sí en proyección completa | Preimagen v1 |
| revision_sha256_v2 | text/null | Sí en proyección completa | Merkle |
| non_step_sha256 | text/null | Sí en proyección completa | Material sin steps |
| step_pins | objeto | Sí | StepPin indexado por step_order |
| validation_report | objeto | Sí | Reporte |
| execution_id | text | Solo proyección histórica | Ejecución |
| source_kind | text | Solo histórico recuperado | CREATOR_HISTORY_EXACT/ARCHIVED_EXACT/LIVE_EXACT |

En fallo temprano de histórico, se devuelve ejecución, operación, effect_authority, step_pins vacío y reporte; no se fabrican hashes. Ejemplo verificable de StepPin sin publicar hash literal: SELECT private.lf_creator_step_pins_v1('r04-in-progress')->'step_pins' en fixture R04; la prueba acreditó igualdad del pin antes/después, no imprimió hashes. No inventar un hash de ejemplo.

### 2.4 SkillSubscription, ResolvedSkill y contexto

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| channels | text[] | Sí | No vacía, catálogo vigente |
| allowed_effects | text[] | Sí | READ_ONLY/PROPOSE_ONLY/WRITE_GOVERNED |
| domains | text[] | Sí | Dominio descriptor |
| tags | text[] | Sí | Todos los tags requeridos |

Ejemplo PG17 R06: 
```json
{"channels":["PRODUCTO"],"allowed_effects":["READ_ONLY"],"domains":["R06"],"tags":["approved"]}
```

Se almacena bajo applicability_contract.subscription. Política exacta prevalece aun deshabilitada; patrón deshabilitado coincidente veta; prefijo habilitado más largo gana. No se amplía autoridad de negocio. Descriptor exige schema_version LF_SKILL_SELECTION_DESCRIPTOR_V1, domain, tags para suscripción, source_revision no vacía; fuente CURRENT.

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| skill_code | text | Sí | Skill resuelta |
| selection_mode | text | Sí | SEMANTIC_OPTIONAL/DETERMINISTIC_REQUIRED |
| required_operation | text | Sí | Operación de política |
| allowed_effects | text[] | Sí | Efectos admitidos |
| owner_decision_required | boolean | Sí | Requiere dueño |
| applicability_contract | jsonb | Sí | Contrato de política |
| enabled | boolean | Sí | Habilitada |
| reason | text | Sí | EXPLICIT/SUBSCRIPTION |
| policy_skill_code | text | Sí | Exacto/patrón |
| catalog_status | text | Sí | READY |
| effect | text | Sí | Efecto catálogo |
| catalog_operation | text | Sí | Operación catálogo |
| handler_fn | text/null | Sí | Handler; no autorización |
| input_required | text[]/null | Sí | Inputs |
| descriptor_status | text | Sí | CURRENT |
| descriptor | jsonb | Sí | Descriptor |
| source_revision | text | Sí | Revisión |
| source_ref | text/null | Sí | Referencia |

Ejemplo de proyección comprobada en R06: 
```json
{"skill_code":"R06_MATCH","reason":"SUBSCRIPTION"}
```

Contexto p_ctx: objeto opcional {}. Para política negocio requiere input.execution_id:text y request_text:text, cotejados contra padre IN_PROGRESS, perfil, canal, literal_request y business de handoff. No es un token ni autoriza fabricación de ejecución. Para selector contextual mayor consultar el contrato vigente; esta resolución no exige los demás campos de ese selector.

### 2.5 CapabilitySpec, ResolvedCapability y Node

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| profile_code | text | Sí | No vacío |
| capabilities | text[] | Sí | CODIGO@major (major entero no negativo) |
| execution_id | text | No | Ejecución auténtica, si se solicita binding |


```json
{"profile_code":"X","capabilities":["R08_CAP@1"]}
```


| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| reference | text | Sí | Referencia solicitada |
| capability_code | text | Sí | Código |
| major | integer | Sí | Major elegido |
| version | text | Sí | Release |
| manifest_sha256 | text | Sí | Hash manifiesto |
| resolution | text | Sí | PROMOTED_VERSION_LINEAGE/PINNED_BINDING |

Ejemplo PG17, proyección: 
```json
{"version":"1.1.0"}
```


| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| codigo | text | Sí | PERFIL.<código> |
| padre | text | Sí | Padre real |
| nivel | text | Sí | AMBITO/MODULO/COMPONENTE según padre |
| pantalla_id | null | Sí | No pantalla |
| nota | text | Sí | Profile scope inheritance; no copied rules |

Ejemplo derivado de template R08 usado por prueba de herencia: 
```json
{"codigo":"PERFIL.X","padre":"ETAPA.R08","nivel":"MODULO","pantalla_id":null,"nota":"Profile scope inheritance; no copied rules"}
```

### 2.6 MetricSkill, HistoricalSubscription y recibo

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| skill_code | text | Sí | Skill |
| reason | text | Sí | EXPLICIT/SUBSCRIPTION |
| descriptor_revision | text | Sí | Revisión visible |
| first_seen_at | timestamp/null | Sí | Primera observación si suscrita |
| first_descriptor_revision | text/null | Sí | Revisión primera observación |

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| skill_code | text | Sí | Skill |
| first_seen_at | timestamp | Sí | Menor recorded_at |
| descriptor_revision | text | Sí | Revisión primera observación |
| descriptor_version | text | Sí | Versión descriptor |
| currently_subscribed | boolean | Sí | Visible por criterio ahora |

Ejemplo PG17 de métrica previa a binder (proyección): 
```json
{"visible_count":2,"skills":[{"skill_code":"MATCH_A","first_seen_at":null}]}
```

El recibo reutiliza public.lf_profile_skill_late_receipt_v1: parent_execution_id:text, skill_code:text, receipt_kind:text (SUBSCRIPTION_OBSERVED), finding_code:text (SKILL_SUBSCRIPTION_OBSERVED), cause:text, selection_sha256:text, selection_receipt:jsonb, invocation_status:text (NOT_INVOKED), invocation_result:jsonb ({}), recorded_at:timestamptz; todos no nulos. PK padre/skill/kind. selection_receipt incluye profile_code, channel, skill_code, reason, policy_skill_code, descriptor_version, descriptor_revision, source_ref (text; necesarios por recorder). El recorder interno valida todos los dominios y usa ON CONFLICT DO NOTHING; no EXECUTE a service_role. El binder y bridge son los escritores existentes; lectura/preview no persiste. Ejemplo de proyección comprobada: 
```json
{"skill_code":"MATCH_A","invocation_status":"NOT_INVOKED","selection_receipt":{"profile_code":"P_TEST","reason":"SUBSCRIPTION","descriptor_revision":"rev1","descriptor_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1"}}
```

DISPATCH y TERMINAL conservan sus constraints. No es recibo de invocación.

## 3. Procedimientos paso a paso (automatización gobernada)

Cada flujo es una secuencia para el ejecutor/Creator, no una lista de acciones manuales en consola. Entrada común: mandato autorizado, operación/perfil exacto, revisión de partida, cambio solicitado y pruebas. Salida común: propuesta versionada → validaciones deterministas completas → calificación/juez si aplica → Train autorizado → readback de fuente, revisión, activación y consumidores. Reutilizar el contrato y escritor vigente de cada fuente; nunca insertar/actualizar tablas directamente fuera del Train ni fabricar recibos. Si no hay escritor gobernado o adaptador acreditado, reportar BLOCKED con código real de la capa y acción; **no improvisar un RPC ni completar una transición inexistente**. La autorización de publicación y efectos continúa separada. Las etapas de integración aún no construidas se señalan expresamente.

### 3.1 Agregar un paso y ordenarlo (§1.1, §1.2)

1. Resolver operación y plan R03, fijar revisión v1 y listado activo.
2. Construir contrato en fuente lf_operation_step_contracts con step_order nuevo e inmutable, step_id único, execution_order inequívoco, input/output, condiciones de paso/fallo/bloqueo, juez/evidencia y transiciones. No reutilizar identidad retirada.
3. Proyectar OPERATION_STEP con identidad operación/step_order, contrato LF_OPERATION_STEP_CONTRACT_V1 y material de implementación exacto (resolver_ref, execution_sql). R02 expone validadores/bindings; no ejecuta ese SQL.
4. Evaluar grafo completo sobre candidato en PG17; validar dependencias, transición, jueces, compatibilidad y pins. Registrar revisión y calificar/activar por L09 y Train, no por el plan. R02 no siembra revisiones ni instala un escritor de pasos de Creator.
5. Readback plan PASS, orden e identidad, revisión activa y pins antiguos intactos. No promover un consumidor selectivo R04 hasta su corte.

### 3.2 Declarar dependencias from_step (§1.2, §1.3)

1. Recuperar contrato del productor y su major; el consumidor declara en input_required objetos exactos {key:string,from_step:int,major:int positivo}, sin claves extra.
2. Validar existencia, actividad, major, orden productor anterior y ausencia de ciclos con R03. No convertir entradas externas en productores inventados.
3. Probar caso positivo y negativo, y preservar legado; proponer revisión compatible o sucesora según impacto en L09. R04, cuando esté disponible, proyecta invalidación de descendientes y cambios no-step.
4. Publicar por Train y leer grafo/contrato; jamás tomar un grafo FAIL como ejecutable.

### 3.3 Reordenar (§1.1–§1.5)

1. Resolver grafo y seleccionar nuevo execution_order sin tocar step_order ni step_id.
2. Recalcular orden topológico y conservar dependencias explícitas; legacy depende de todos los anteriores, por lo que moverlo puede cambiar su significado. Verificar también transiciones y juez.
3. Calificar candidato y comparar material v1; con R04 comparar Merkle, invalidated_steps y non_step_changed, sin reescribir pins.
4. Activar revisión por ruta gobernada y comprobar nuevo orden y conservación de ejecuciones admitidas. El R03 actual es lector, no editor ni scheduler.

### 3.4 Retirar un paso con sucesor (§1.1–§1.5)

1. Inventariar consumidores, dependencias y pins activos; crear sucesor con identidad propia si cambia el paso e interfaz compatible o nueva major según contrato.
2. Calificar sucesor, declarar sucesión en private.lf_component_succession_v1 mediante la ruta L09, reconciliar from_step, transición y juez. Validar plan sin referencias al retirado para nuevas admisiones.
3. Ejecutar transición de activación y retiro por autoridad vigente (RETIRO_ACTIVO_LF cuando aplique al activo; no suponer que soporta OPERATION_STEP sin acreditación). No borrar historial ni sustituir material pinneado.
4. Readback del sucesor, retiro para selección nueva, recuperación histórica y rollback probado. La automatización integral de retiro de un paso y el consumidor selectivo no están acreditados por R02/R03/R04: si falta contrato de escritor, bloquear y derivar a construcción gobernada.

### 3.5 Registrar skill y suscribir perfiles por criterio (§1.6, §1.9)

1. Usar CREACION_SKILL_LF o ACTUALIZACION_SKILL_LF según identidad existente y fijar contrato/fuente. Materializar catálogo READY, descriptor CURRENT y revisión/hash verificables por ruta gobernada; R02 define LF_SKILL_COMPONENT_CONTRACT_V1 y L09, no reemplaza el ciclo de skill.
2. Construir revisión de política del perfil con patrón y criterio de §1.6 / §2.4, autorizaciones vigentes, operation/effect compatibles y modo definido; usar actualización gobernada del perfil y el escritor de política existente cuando el contrato lo habilite. No crear fila de catálogo ficticia para *.
3. Con R06 publicado (vigente), resolver skill_resolve_v1 para canal/contexto auténtico; probar exacto vence a patrón, veto, ámbito de negocio, skill retirada y nueva skill que cumple criterio sin editar cada perfil. Un skill nuevo no requiere agregar código exacto a cada perfil suscrito.
4. Consumir la ruta de selección existente: resolver → preparar selección determinista/semántica según modo → binder/bridge gobernado. No invocar directamente por descubrimiento; R07 pendiente para autoridad exacta de invocación.
5. Con R09 publicado, leer métrica tras observación gobernada, verificar primera fecha, repetición idempotente y retiro de visibilidad con histórico. Mientras R09 siga candidato, probar únicamente en PG17 la observación; no emitir recibo productivo.

### 3.6 Alta de habilidad nueva, versión menor y versión mayor (§1.7)

1. Resolver código, manifiesto, interfaz, dependencias y compatibilidad en registro nativo lf_capability_registry, lf_capability_version_registry y lf_capability_current. Nueva habilidad: declarar código y versión inicial, contrato y pruebas de release por ruta de registro/promoción vigente; no registrar CAPABILITY L09 por atajo.
2. Versión menor: conservar major y contrato compatible, vincular supersedes_version a la línea promovida, generar manifiesto/hash y calificación; probar consumidor anterior sin cambios. Versión mayor: declarar nuevo major, justificar incompatibilidad, preservar línea anterior y plan de migración/rollback; no cambiar referencias @major de perfiles existentes automáticamente.
3. Una vez autorizado el release, la ruta vigente consume public.fn_lf_capability_promote_v1(p_capability_code,p_version,p_expected_current_manifest_sha256,p_actor_execution_id,p_reason), con CAS de manifiesto actual y actor gobernado; no llamar como usuario ni asumir que esta función crea el registro inicial.
4. Con R08 publicado, resolver spec para alta/menor/mayor: una menor promovida se descubre dentro del major suscrito; un major distinto requiere adopción explícita. Para ejecución existente recuperar binding exacto, sin volver a resolver por current. La autoridad de binding existente sigue vigente (fn_lf_capability_bind_current_v1 / fn_lf_capability_bind_from_orchestrator_v1); R08 no instala un binder de major histórico ni materializa versiones.
5. Readback release, current, linaje y pins. Si falta la ruta registrada de alta/release o de binding del major requerido, bloquear el consumo, no crear manifiesto, calificación ni binding sintéticos. No se acredita todavía un flujo integral de alta desde Profile Creator.

### 3.7 Crear un perfil que nazca flexible (§1.1, §1.6–§1.9)

1. CREACION_PERFIL_LF debe recibir identidad, especialización, contratos, alcance de Núcleo, fuentes, política de skills y referencias de habilidades en spec. Validar con estándar constructivo y S26 vigente.
2. Cuando R08 esté publicado, llamar al template con el padre existente, exigir PASS e inheritance HEREDA; proponer el nodo PERFIL.* a materializar mediante el escritor gobernado de Núcleo en el cierre del Creator, sin copiar reglas ni cambiar padre silenciosamente.
3. Con R06 publicado, declarar políticas exactas/suscripciones por criterio de §1.6 / §2.4 y resolver contra catálogo real. No elegir una skill fuera de alcance ni aceptar criterio inválido.
4. Cuando R08 esté publicado, declarar capabilities ["CODIGO@1"] y exigir resolución compatible y validación de autoridad de binding. No convertir un plan de descubrimiento en ejecución.
5. Resolver grafo, validar todo el contrato determinista, obtener evaluación independiente donde aplique, calificar y activar mediante ruta vigente. Readback perfil, nodo/herencia, policy, versión de habilidad, pins y pruebas de regresión. Si falta materialización de estas declaraciones en el Creator del otro proyecto, devolver diagnóstico de integración pendiente; la pieza de lectura por sí sola no habilita un perfil flexible completo.

## 4. Límites y lo pendiente

| Pendiente | Efecto en consumo |
|---|---|
| R05: evaluación/juzgar | Depende de la operación de juicio gobernada (#6041 y su orden de publicación); no inventar endpoint, firma, resultado ni independencia. |
| R07: autoridad de invocación de skill | Descubrimiento/observación no autorizan ejecutar; falta acreditar la selección exacta contra invocación y recibo. |
| R06 | Publicado y firmas/ACL verificadas. Consumo solo por rol/ruta autorizados; no confundir publicación con invocación R07. |
| R08 | Pendiente publicación; template y resolución son lecturas, no alta/binding/materialización; CAPABILITY L09 no acreditado. |
| R04 | Pendiente publicación; v2 es opt-in diagnóstico, no reemplazo de v1. |
| R09 | Pendiente publicación; R06 publicado, base sincronizada y PASE exacto en verde; métrica/recibo no acreditan invocación ni efectos. |
| Corte v1 → v2 | Acreditar consumidor selectivo, compatibilidad, comparación material no-step, pruebas de rollback y decisión competente. Mantener v1 y pins históricos; drenar o preservar ejecuciones, CLAIM y leases según barrera vigente aplicable. No cambiar rutas de producción hasta calificar y activar el sucesor. |
| Integración Creator | El otro proyecto debe consumir las interfaces por rutas autorizadas, implementar materialización y cierre donde falte; este PR no instala RPC, permisos ni adaptadores. |

Criterio de cierre: interfaces documentadas y trazadas al SHA publicado, procedimiento ejecutable por contrato vigente o explícitamente bloqueado, reportes completos, evidencia terminal y readback. Una carencia de escritor/consumidor no se resuelve con pasos manuales ni con un texto que simule que la integración ya existe.


**Brechas de ejemplos:** Los logs existentes contienen marcadores y aserciones, no el JSON completo de las llamadas; los ejemplos estructurales de §1 no son capturas literales. Capturar las respuestas completas desde los mismos fixtures, sin modificar las piezas oficiales ni otorgar acceso productivo; después sustituir los recortes no observados por salidas reales.  R04 hash negativo y wrapper pinned_context OK/error, R09 métrica negativa no están afirmados como ejecutados directamente en PG17; se documenta respuesta derivada y prueba pendiente. R03 y R06 se acreditan por tests existentes y ACL de catálogo; no se ejecutaron llamadas con privilegios elevados en producción. La referencia no queda habilitada para aprobación definitiva si el punto 9 exige esas pruebas directas adicionales. No modificar tests en este PR documental.

## 5. Historial de cambios

| Versión | PR | Cambio |
|---|---|---|
| 1.0 | #6044, 835747bb | Contrato de consumo, siete secciones originales. |
| 2.0 | #6044 | Referencia API 0–5, nueve firmas, ACL, parámetros, campos, errores, ejemplos con evidencia, R06 publicado. |
| 2.1 | #6044 | Todos los campos de primer nivel en ejemplos §1, recortes explícitos; publicación R06 y sincronización R09. Pendiente captura literal PG17. |
