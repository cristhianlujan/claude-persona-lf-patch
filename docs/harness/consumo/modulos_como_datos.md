# Módulos como datos · referencia de consumo
<!-- indice: {"tarea": "Proponer un módulo", "seccion": "modulo_proponer-issue-lf_nucleo_rule_request_v1", "envio": "Issue con lf-profile-resume-governed"} -->

- **Pieza:** registro de la arquitectura funcional de módulos en el Núcleo de cada negocio (`saly` y `lf_ops`).
- **Versión del documento:** v1 · 23/12/2026.
- **Para quién es:**
  - Perfiles: leen qué módulos existen, qué hace cada uno, qué recibe y qué entrega. Proponen y aprueban fichas.
  - Programación: construye contra una ficha y unos contratos con versión y huella.
  - Quien dirige un negocio: ve qué módulos están definidos y cuáles faltan.
- **Flujo:** un perfil propone la ficha → `modulo_proponer` la guarda como `CANDIDATA` → otro perfil la aprueba citando versión y huella → `modulo_aprobar` la publica → todos la leen en `nucleo_modulo_mapa_v1`.
- **Autenticación:** la misma puerta de las reglas. Un Issue con etiqueta `lf-profile-resume-governed`, abierto por el dueño del repositorio, viaja por OIDC y Edge hasta `public.lf_nucleo_rule_governed_v1`.
- **Convenciones:** cada rechazo trae `code`, `action` y un `validation_report` con todos los fallos. Un rechazo no guarda nada, tampoco los nodos.

## Qué resuelve

La definición de un módulo vivía en documentos: no se sabía cuál versión regía, qué módulo era dueño de cada dato ni qué faltaba definir. Ahora es dato, con la misma estructura en LF y SALY. Cada negocio tiene su propio contenido; ninguno copia al otro.

| Regla de la estructura | Cómo se cumple |
|---|---|
| Un dato tiene un solo módulo dueño | Se rechaza un `objeto_propio` que ya tiene otro módulo |
| Un contrato se guarda una sola vez | Lo registra quien entrega. Si entrega alguien externo, quien recibe |
| Una versión aprobada no cambia | Un cambio es una versión nueva. La anterior queda guardada |
| Lo pendiente se ve | Un módulo sin ficha aparece como `SIN_FICHA` |
| El estado de una regla no se copia | El mapa lo lee del Núcleo en el momento |
| Agregar un módulo no necesita programación | Los nodos nuevos viajan en la misma solicitud |

## 1. Referencia

### `modulo_proponer` (Issue `LF_NUCLEO_RULE_REQUEST_V1`)

| Campo | Contenido |
|---|---|
| Tipo | Operación de `public.lf_nucleo_rule_governed_v1`; ejecuta `<negocio>.nucleo_modulo_proponer_v1(p_modulo text, p_datos jsonb)` |
| Efectos | Crea una versión `CANDIDATA` con sus contratos, y los nodos que falten |
| Repetición | El mismo Issue devuelve el mismo recibo. Una versión atrasada se rechaza |

**Parámetros**

| Nombre | Obligatorio | Descripción |
|---|---|---|
| `negocio` | Sí | `saly` o `lf_ops` |
| `regla` | Sí | Código del módulo. El campo conserva el nombre de la puerta |
| `expected_version`, `expected_hash` | Sí | Última versión guardada y su huella. `0` y `null` si es nuevo |
| `payload.proponente` | Sí | Perfil que define la ficha |
| `payload.nodos` | No | `codigo`, `padre`, `nivel` (`AMBITO` o `MODULO`) y `nota`. Los que ya existen se ignoran |
| `payload.ficha` | Sí | Ver la sección 2 |
| `payload.contratos` | No | Ver la sección 2 |

**Errores** (`NUCLEO_MODULO_INVALIDO`)

| Código | Cuándo ocurre | Acción |
|---|---|---|
| `MODULO_SIN_NODO` | El módulo no existe | Declararlo en `nodos` |
| `MODULO_CAMPO_VACIO` | Falta una parte de la ficha | Completarla. Lo que no se sabe va en `vacios` o con `situacion: PENDIENTE` |
| `MODULO_OBJETO_CON_OTRO_DUENO` | Otro módulo ya guarda ese dato | Quitarlo de una de las dos fichas |
| `MODULO_REGLA_INEXISTENTE` | Cita una regla que no está en el Núcleo | Corregir la cita |
| `MODULO_FUENTE_INVALIDA` | Una fuente no tiene tipo o referencia | Completar `tipo` y `ref` |
| `MODULO_AGRUPA_INVALIDO` | Agrupa un nodo inexistente o con ficha propia | Corregir la lista |
| `MODULO_CONTRATO_INVALIDO` | Faltan campos o el módulo no es parte | Completar el contrato |
| `MODULO_CONTRAPARTE_INEXISTENTE` | La otra parte no es un nodo ni un externo declarado | Declararla |
| `MODULO_CONTRATO_LO_GUARDA_QUIEN_ENTREGA` | Se registra en la ficha de quien recibe | Moverlo a la ficha de quien entrega |
| `MODULO_CONTRATO_REPETIDO` | El código ya está usado | Usar otro código |
| `NUCLEO_REQUEST_PIN_STALE` | Hay una versión más nueva | Leer el mapa y rehacer la propuesta |

### `modulo_aprobar`

| Campo | Contenido |
|---|---|
| Tipo | Ejecuta `<negocio>.nucleo_modulo_aprobar_v1(p_modulo, p_version, p_perfil, p_ejecucion)` |
| Efectos | Publica esa versión y cierra la vigencia de la anterior |
| `payload` | `perfil` y `ejecucion` |

La ejecución del perfil debe estar terminada, ser del mismo negocio y traer en `risks` o `remaining_risks` una línea exacta:
`nucleo://<negocio>/modulo/<MODULO>@<versión>?paquete=<huella>&dictamen=APROBAR`.
`<negocio>` es `saly` o `lf`.

**Errores** (`NUCLEO_MODULO_APROBACION_INVALIDA`): `PERFIL_ES_PROPONENTE`, `PERFIL_NO_AUTORIZADO`, `PERFIL_EJECUCION_INEXISTENTE`, `PERFIL_EJECUCION_AJENA`, `PERFIL_EJECUCION_OTRO_NEGOCIO`, `PERFIL_EJECUCION_INCOMPLETA`, `PERFIL_SIN_DICTAMEN`, `MODULO_YA_PUBLICADO` y `MODULO_OBJETO_CON_OTRO_DUENO`. Cada uno trae su acción.

Los perfiles que aprueban se configuran en `NUCLEO_MODULO.PERFILES_APROBADORES` de cada negocio.

### `<negocio>.nucleo_modulo_mapa_v1`

Vista de solo lectura, una fila por módulo del negocio. Sin acceso para clientes del portal.

| Columna | Significado |
|---|---|
| `modulo`, `ambito`, `nombre` | Identidad |
| `estado` | `PUBLICADA`, `CANDIDATA`, `AGRUPADO` (lo cubre otra ficha) o `SIN_FICHA` (falta definir) |
| `agrupado_en` | Módulo cuya ficha lo cubre |
| `version`, `hash`, `ficha` | La publicada; si no hay, la última candidata |
| `recibe`, `entrega` | Contratos del módulo |
| `fuentes` | Fuentes de la ficha y de sus contratos. En las de tipo `REGLA`, el estado actual |
| `perfil_aprobador`, `perfil_ejecucion`, `publicada_desde` | Quién la aprobó y cuándo |

```sql
SELECT estado, version, hash, ficha->>'proposito' AS proposito, recibe, entrega
FROM saly.nucleo_modulo_mapa_v1 WHERE modulo = 'TESORERIA_COBRANZA';
-- Qué falta definir en LF
SELECT modulo, nombre FROM lf_ops.nucleo_modulo_mapa_v1 WHERE estado = 'SIN_FICHA';
```

## 2. Esquemas

**Ficha**

| Campo | Tipo | Regla |
|---|---|---|
| `nombre`, `proposito` | Texto | Obligatorios |
| `resultado_medible`, `responsable_funcional` | Objeto | Con `situacion`, aunque sea `PENDIENTE` |
| `actores`, `objeto_propio`, `hace`, `no_hace` | Lista | Al menos un elemento |
| `vacios` | Lista | Puede estar vacía. Cada uno: `que`, `quien_decide`, `efecto` |
| `fuentes` | Lista | `{tipo: REGLA, DECISION, ENTREGABLE u OTRA, ref}` |
| `externos` | Objeto | Partes que no son módulos: código y nombre |
| `agrupa` | Lista | Nodos existentes que esta ficha cubre |

**Contrato:** `codigo`, `entrega`, `recibe`, `que`, `si_falla` y `fuentes`. Una lista de fuentes vacía significa que nadie lo ha respaldado todavía.

**Ejemplo**

```json
{"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","negocio":"saly","op":"modulo_proponer",
 "regla":"SALDO_DISPONIBLE","expected_version":0,"expected_hash":null,
 "payload":{"proponente":"PERFIL-PRODUCT-DIRECTOR",
  "nodos":[{"codigo":"SALDO_DISPONIBLE","padre":"ADELANTO","nivel":"MODULO","nota":"Saldo disponible"}],
  "ficha":{"nombre":"Saldo disponible","proposito":"…","objeto_propio":["Cálculo de saldo"]},
  "contratos":[{"codigo":"CT-43","entrega":"SALDO_DISPONIBLE","recibe":"GESTION_ADELANTOS",
   "que":"Máximo retirable, fecha y versión del cálculo","si_falla":"No se acepta la solicitud","fuentes":[]}]}}
```

Varios módulos del mismo negocio van en `reglas`, dentro de 65 536 bytes por solicitud.

## 3. Procedimientos

**Agregar un módulo:** enviar `modulo_proponer` con su nodo en `nodos`. No cambia código ni base.

**Cambiar un módulo publicado:** leer `version` y `hash` del mapa, proponer la ficha completa y aprobar la versión nueva. La publicada sigue rigiendo hasta entonces.

**Mover un dato de un módulo a otro:** proponer y aprobar primero la versión que lo deja. Después, la que lo recibe.

**Agregar un negocio:** crear en su esquema las mismas tablas y funciones, y agregar su rama a la puerta. `public.lf_nucleo_autotest_conjunto_v1()` comprueba que LF y SALY sigan iguales.

**Leer la arquitectura desde un perfil:** ya llega resumida en `business_context.module_map` ([contexto del negocio](contexto_negocio_perfiles.md)). El detalle se lee en la vista.

## 4. Límites

- Publicar una ficha no autoriza a programar el módulo ni publica reglas.
- La puerta comprueba que las reglas citadas existan. Las decisiones y los entregables citados los comprueba el perfil que aprueba.
- No detecta dos nombres distintos para el mismo dato.
- No hay retiro de un módulo. Se resuelve con una versión nueva o agrupándolo.

## 5. Historial

| Versión | Cambio |
|---|---|
| v1 | Primera versión. Diseño dictaminado por el perfil de Datos (`EXEC-PROFILE-GATE2-61626811755120B999E4FD65`, 11/11) |
