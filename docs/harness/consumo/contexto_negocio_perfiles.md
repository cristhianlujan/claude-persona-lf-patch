# Contexto del negocio para perfiles · referencia de consumo

- **Pieza:** `private.lf_business_discovery_context_v1` dentro de `context_admission` (paso 45 de `EJECUCION_PERFIL_LF`).
- **Versión del documento:** v1.2 · 23/12/2026.
- **Para quién es:**
  - Perfiles: reciben lo que el negocio ya tiene y el estado del objeto pedido.
  - Quien dirige un encargo: sabe qué se admite, qué se propone y qué se detiene.
  - Quien agrega un negocio o una fuente: sabe qué registrar.
- **Flujo:** Router (negocio, tipo y pista) → paso 40 (alcance) → paso 45 (este contexto) → paso 50 (el perfil construye o revisa) → pasos 60 a 80.
- **Autenticación:** la llama la función de contexto del paso 45. Ningún rol externo tiene permiso de ejecución.
- **Convenciones:** los errores llevan `status`, `blocking_code` y `action`. El recibo queda en `public.lf_eventos` con su huella.

## Qué resuelve

Un objeto que todavía no existe es un encargo, no un dato faltante. El paso 45 distingue los dos casos:

| Situación | Resultado | Qué hace el perfil |
|---|---|---|
| Objeto registrado (una coincidencia exacta) | `READY`, `product_context.status=RESOLVED` | Trabaja sobre su identidad y sus reglas |
| Regla, decisión u otro objeto registrado, por código o nombre exacto | `READY`, `RESOLVED`, `resolution_method=EXACT_REGISTERED_OBJECT` | Trabaja sobre el objeto, con su versión y su huella |
| Objeto nuevo o conjunto de objetos (ninguna coincidencia) | `READY`, `product_context.status=NO_EXACT_MATCH` | Propone con el conocimiento del negocio |
| Pantalla de LF que el paso 40 declaró `NO_MATCH` | `READY`, `NO_EXACT_MATCH` | Propone la pantalla |
| Falta el propósito o el tipo del objeto | `BLOCKED` | Completar el pedido en el Router |
| Documento, fuente, pedido o pieza concreta que no se encuentra | `BLOCKED` | Registrar la fuente exacta |
| Dos o más objetos con el mismo nombre | `BLOCKED` | Resolver la identidad |
| Familias de reglas pedidas que no existen | `BLOCKED` | Corregir la lista de familias |
| Negocio sin conocimiento registrado | `BLOCKED` en Producto | Registrar sus fuentes |

Los demás canales (Operaciones, Programación) ya se admitían sin conocimiento del negocio. Ahora lo reciben. Nunca se bloquean por esta pieza: si no se puede agregar, reciben la misma admisión de antes.

## 1. Referencia

### `private.lf_business_discovery_context_v1(p_execution_id text, p_handoff jsonb) RETURNS jsonb`

| Campo | Contenido |
|---|---|
| Tipo | Función SQL de solo lectura (`STABLE`) |
| Ciclo de vida | v1. Un cambio incompatible abre v2 |
| Permisos | Sin acceso para `PUBLIC` |
| Efectos | Ninguno. El recibo lo escribe el paso 45 |

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción |
|---|---|---|---|
| `p_execution_id` | text | Sí | Ejecución en curso. Se excluye de los entregables previos |
| `p_handoff` | jsonb | Sí | Traspaso sellado por el Router: negocio, tipo, pista y pedido literal |

**Respuesta `LF_BUSINESS_DISCOVERY_CONTEXT_V1`** (viaja en `context_capsule.business_context`)

| Campo | Siempre | Significado |
|---|---|---|
| `status` | Sí | `READY` o `NOT_AVAILABLE` |
| `business`, `objective` | Negocio sí, objetivo si existe | Para qué existe el negocio |
| `modules` | Si existen | Módulos registrados por ámbito |
| `inventory` | Si existe | Cantidad por fuente y estado. No trae contenidos |
| `related` | Si hay coincidencia | Hasta ocho nodos que comparten una palabra completa. Son pistas, no identidad |
| `module_map` | Si el negocio tiene módulos | `source`, `defined` (cuántos tienen ficha), `pending` (sin ficha) y `cards`: la del módulo pedido o las dos más cercanas, con versión, huella, propósito, datos propios y con qué módulos intercambia. La ficha completa se lee con `refs.module` |
| `deliverables` | Si existen | Hasta 8 entregables con juicio limpio: el último de cada perfil por tema. Primero los del mismo tipo y los más cercanos al pedido. Cada uno trae ejecución, tipo, tema y huella |
| `deliverables_total` | Si existen | Cuántos hay en total. Si supera los 8, el resto se busca con `refs.more_deliverables` |
| `qualified_sources` | Si existen | Fuentes calificadas del negocio |
| `refs` | Sí | Cómo leer el detalle bajo demanda |
| `contract` | Sí | Reglas de trabajo (ver abajo) |
| `projection` | Solo si se redujo | `REFERENCES_ONLY_BY_BUDGET` |

**Estado del objeto en Producto** (`channel_context.product_context`, tipos distintos de `MODULE`)

| Campo | Cuándo | Significado |
|---|---|---|
| `object` | `RESOLVED` | Tipo, código, nombre, estado, fuente y, si la fuente los tiene, versión y huella |
| `searched_sources` | `NO_EXACT_MATCH` | Dónde se buscó. Vacío: ese tipo todavía no tiene registro en el negocio, así que "sin coincidencia" no prueba que no exista |
| `registered_mentions` | `NO_EXACT_MATCH`, si el pedido nombra códigos registrados | Hasta 8, con `registered_mentions_total`. Son pistas, no identidad |

**Contrato de trabajo**

| Intención | Qué exige | Si el objeto no existe |
|---|---|---|
| Construir | Propósito y negocio | Se propone |
| Revisar, modificar o validar | El objeto o entregable vigente | Se pide, no se reconstruye |
| Integrar | Identidad y versión de cada parte | Se integra lo que hay y se declara la diferencia |

Cada afirmación del entregable se clasifica como `HECHO`, `PROPUESTA`, `HIPOTESIS` o `DECISION_PENDIENTE`. El perfil se detiene solo si falta un dato que cambia el significado del negocio, el dinero, la elegibilidad o los permisos.

**Errores**

| Código | Cuándo ocurre | Acción |
|---|---|---|
| `BLOCK_SALY_MODULE_SCOPE` | Módulo de SALY sin pista, con nombre repetido o con ejecución no sellada | Completar el pedido o resolver la identidad |
| `BLOCK_SALY_MODULE_SOURCE_SET` | Familias pedidas incompletas | Corregir las familias |
| `BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED` | Instancia o fuente concreta ausente, tipo vacío o negocio sin registro | Registrar la fuente exacta o corregir el pedido |
| `BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED` | El contexto no cabe ni reducido a referencias | Reducir el contexto base |

**Ejemplo** (pedido `EXEC-PROFILE-GATE2-4A89E9F97FDB5506D726A40B`, abreviado)

```json
{"channel_context":{"product_context":{"status":"NO_EXACT_MATCH","target_type":"MODULE",
  "target_hint":"definición funcional genérica de los módulos SALY","effect_authority":false}},
 "business_context":{"schema_version":"LF_BUSINESS_DISCOVERY_CONTEXT_V1","business":"SALY",
  "modules":{"TESORERIA":["TESORERIA_COBRANZA","TESORERIA_SALDOS"]},
  "inventory":{"saly.decisiones":{"VALIDADO":46,"PROPUESTA":8}},
  "deliverables":[{"profile":"PERFIL-PROCESS-ARCHITECT-LF","execution_id":"EXEC-PROFILE-GATE2-8A2CF0ECA14D0199E30C5DE5"}]}}
```

## 2. Vistas de fuentes

| Vista | Contenido |
|---|---|
| `private.lf_business_nodes_v1` | Nodos del Núcleo por negocio: código, padre, nivel y nombre |
| `private.lf_business_module_map_v1` | Arquitectura de módulos por negocio, desde [módulos como datos](modulos_como_datos.md) |
| `private.lf_business_objects_v1` | Objetos con código propio por negocio: reglas, decisiones y pantallas. La consulta `private.lf_business_object_lookup_v1` |
| `private.lf_business_inventory_v1` | Estado de cada registro por negocio y fuente |

## 3. Procedimientos

**Agregar una fuente o un negocio**

1. Registrar el negocio en `public.lf_router_business_catalog_v1`.
2. Agregar una rama a las vistas en una migración.
3. Agregar su caso en `sandbox/lf_contract_gate_test/nucleo_ci/profile_business_context_pg17.sql`.

Para que un tipo de objeto se reconozca como existente (por ejemplo, procesos o pantallas de SALY), agregar su rama en `private.lf_business_objects_v1`.

No cambian los perfiles, los canales ni el Router.

**Agregar una fuente durante la ejecución:** usar la extensión progresiva de [carril_harness.md](carril_harness.md#extensión-dinámica-de-contexto--6969). La fuente se fija en la misma ejecución y conserva los pasos anteriores.

**Reanudar una ejecución bloqueada por objeto ausente:** repetir la continuación de la misma ejecución. El paso 45 se evalúa otra vez y los recibos de bloqueo anteriores se conservan.

## 4. Límites

- Admitir un objeto nuevo no autoriza a registrarlo, escribirlo ni publicarlo.
- Que exista contexto no prueba que la propuesta sea buena. Eso lo decide el juicio del paso 70.
- El contexto entrega cantidades y referencias. El perfil lee el detalle que necesite.
- La coincidencia por palabra no reconoce sinónimos ni plurales.
- Procesos, flujos y pantallas de SALY no tienen registro: se admiten con `searched_sources` vacío.
- Operaciones y Programación reciben el contexto, pero no el estado del objeto.
- Una lectura de pantalla existente de LF no recibe este contexto, porque ya usa casi todo su presupuesto.

## 5. Historial

| Versión | Cambio |
|---|---|
| v1 | Primera versión. Corrige el bloqueo de Producto en objetos no registrados y entrega conocimiento del negocio a todos los canales |
| v1.1 | Agrega `module_map`: cada perfil recibe la ficha del módulo que le toca y qué módulos faltan definir |
| v1.2 | Busca el objeto en los registros del negocio antes de tratarlo como nuevo. Un nombre repetido se detiene y lista los candidatos |
