# Motor de perfiles
<!-- indice: {"tarea": "Crear un perfil", "seccion": "create-definicionjson---out-carpeta", "envio": "Programa local y luego PR", "piezas": ["CREACION_PERFIL_LF"]} -->
<!-- indice: {"tarea": "Revisar qué le falta a un perfil, skill o control nuevo", "seccion": "birth---type-perfilskillcapacidadmetodocontrol---rows-filasjson---only-codigo-", "envio": "Programa local, solo lectura"} -->
<!-- indice: {"tarea": "Reparar o actualizar todos los perfiles", "seccion": "2-qué-repara-el-recorrido", "envio": "Programa local y luego PR", "piezas": ["ACTUALIZACION_PERFIL_LF"]} -->

- **Versión:** 4 · 23/12/2026 · Código: `scripts/lf_profile_pack.py`, `scripts/lf_profile_create_run.py` y `skills/profile_creator/kit/`.
- **Para quién es:** el Creador, que necesita un paquete completo desde una definición; y el Actualizador, que necesita llevar una mejora común a todos los perfiles.
- **Flujo:** definición → `create` → creación gobernada. Mejora común → `fleet` → revisión → `fleet --apply` → Actualizador gobernado, un perfil a la vez.
- **Permisos:** `create` y `fleet` solo leen el repositorio y escriben en `--out`. `--apply` usa los permisos de `scripts/lf_profile_update_run.py` y no agrega ninguno.
- **Convenciones:** la respuesta es un JSON en la salida estándar. Código de salida 0 cuando el resultado está completo.

## 1. Referencia

### `create <definicion.json> --out <carpeta>`

| Campo | Contenido |
|---|---|
| Tipo | Comando local |
| Estado | v1 |
| Efectos | Escribe el paquete en `--out`. No registra ni publica el perfil. |

**Definición.** Ejemplo completo y probado: [`definition_example.json`](../../../skills/profile_creator/kit/tests/definition_example.json).

| Campo | Qué lleva |
|---|---|
| `profile_code`, `slug`, `title`, `business` | Identidad y empresas que atiende |
| `purpose`, `activation`, `do_not_activate`, `role` | Para qué existe, cuándo se usa, cuándo no y de qué responde |
| `inputs`, `workflow`, `decision_rules` | Qué recibe, cómo trabaja y cómo decide |
| `failure` | Qué hacer si falta información, si hay que corregir o si se debe bloquear |
| `fields` | Campos propios del resultado, con su esquema |
| `sections` (opcional) | Secciones propias de `SKILL.md`: título y texto |
| `output_rules` (opcional) | Reglas sobre el resultado: `nonempty`, `empty`, `in`, `subset_of`, `disjoint_from`, `unique`. `each` la aplica a cada elemento; `when` acepta una o varias condiciones; `other_when` filtra la lista comparada |
| `operation` | Con qué nace para operar: `channels`, `entry_policy` (`DIRECT` o `DERIVATION_ONLY`), `responsibilities` y `skills` propias |
| `judge_checks`, `research` | Qué revisa la evaluación y qué fuentes sostienen el método. Cada fuente dice `where` (`archivo#texto` donde quedó la regla) y su `exception` |
| `design` | `domain`, `naming_reason`, `profile_reason`, `alternatives` (una sola con `SELECT`) y `adjacent`: por qué este perfil y en qué se distingue de los cercanos |
| `cases` | Casos correctos e incorrectos, con entrada, resultado y comprobación |

Los campos comunes (`status`, `business`, `evidence_map`, `missing_inputs`, `risks`, `handoffs`) y sus reglas salen de `kit/kit.json`. En `handoffs`, `to` nombra una responsabilidad, nunca un código de perfil.

**Respuesta**

| `status` | Significado | Acción |
|---|---|---|
| `PAQUETE_COMPLETO` | 16 de 16 en el estándar del Actualizador, sin faltas de profundidad y con sus casos aprobados | Seguir con `CREACION_PERFIL_LF` usando esa carpeta |
| `FALTAN_DATOS` | `missing` lista todo lo que falta, de una sola vez. No se escribe nada | Completar la definición |
| `PAQUETE_CON_FALLAS` | `failed_dimensions`, `depth` o `local` dicen qué falló | Corregir la definición y repetir |

La respuesta incluye `birth`: el checklist de nacimiento, con lo que falta fuera del paquete.

### `lf_profile_create_run.py worksheet | run <definicion.json> --review <r.json> --state-dir <carpeta>`

Lleva la creación gobernada de punta a punta. El motor deriva la evidencia de los 38 pasos desde el paquete, Git y la base de datos. El modelo escribe solo lo que exige criterio.

| Orden | Comando | Resultado |
|---|---|---|
| 1 | `worksheet` | Crea el paquete y deja `--review` con los espacios por llenar. Muestra la consulta de lectura para `--facts` |
| 2 | El modelo llena `--review` | Un hallazgo por archivo, la respuesta real de cada caso y si cada comprobación se sostiene |
| 3 | `run --facts <f.json> --dry-run` | Arma y comprueba todos los pedidos sin enviar nada |
| 4 | `run --facts <f.json> --parent-execution EXEC-PROFILE-GATE2-…` | Publica la rama del candidato, abre la creación y registra los pasos |
| 5 | El mismo comando con `--write-pr <n>` | Después de fusionar el PR de esa rama, comprueba lo publicado y cierra |

Si falta algo se detiene con `FALTA`, `what` y `how`. Al repetir el comando sigue donde quedó. `run` rechaza una revisión incompleta, un hallazgo repetido, una comprobación no sostenida y una respuesta que el validador del paquete no acepta. El perfil queda como candidato: no lo registra ni lo habilita.

### `birth [--type perfil|skill|capacidad|metodo|control] [--rows filas.json] [--only CODIGO …]`

Checklist de nacimiento. Sin `--rows` muestra una sola consulta de lectura; con sus filas dice, por cada activo, qué cumple y qué falta. No escribe nada, no bloquea nada y no aprueba nada. Sin `--type` usa la de perfiles.

La lista es un dato: [`kit/birth/perfil.json`](../../../skills/profile_creator/kit/birth/perfil.json). Cada tipo de activo lleva su propia receta en esa carpeta y el motor es el mismo. Los puntos de los perfiles:

| Punto | Qué comprueba | Quién lo resuelve |
|---|---|---|
| Archivos completos | 16 de 16 en el estándar | `create` |
| Registrado con su carpeta | Ficha activa con la ruta de sus archivos | Formalización |
| Visible en el inventario | Aparece en el inventario y en la búsqueda | Formalización |
| Índice vigente | Su descripción está en el índice del Router | Formalización |
| Se encuentra por significado | Dice para qué sirve, cuándo usarlo y cuándo no | Formalización |
| Canal de entrada | Canales y entrada directa o por derivación | Formalización |
| Skills y métodos comunes | Puede elegirlos en todos sus canales | Completar nacimiento |
| Skills propias listas | Las declaradas están asignadas y listas | Completar nacimiento |
| Responsabilidad asignada | Otros perfiles le entregan trabajo sin conocer su nombre | Completar nacimiento |
| Solo lectura salvo decisión | Sin permiso de escritura, o con una decisión registrada | Decisión del dueño |
| Prueba con un caso real | Una ejecución oficial terminada | Correr el perfil |

Lo que no se comprobó cuenta como pendiente. Si el paquete declara un canal, una skill o una responsabilidad que la base no tiene, el punto queda pendiente. Para agregar un punto se edita la receta, no el código. Para agregar un tipo se agrega un archivo a `kit/birth/`.

Los demás tipos:

| Tipo | Qué recorre | Puntos |
|---|---|---|
| `skill` | Registro, catálogo y carpetas de `skills/` | 10: archivos, pruebas, registro, se puede ejecutar, índice, significado, asignada a un perfil, escritura, ficha de consumo y prueba real |
| `capacidad` | Capacidades activas | 5: versión, contrato, guía, validador y entrada |
| `metodo` | Métodos calificados de `METHOD_PACK_REGISTRY` | 6: calificación, activo, código, salida si falla, capacidades y ficha de consumo |
| `control` | Validadores, evaluadores y productores de hechos | 3: contrato, activado y ficha de consumo |

- **Una carpeta que la base no conoce también aparece**, con el nombre de la carpeta y todo pendiente. Lo mismo al revés: una skill de la base sin sus archivos.
- **Lo que no aplica no cuenta.** Una skill que solo vive en la base no lleva carpeta, y una que solo escribe dentro de su operación no se elige por el índice. Cada receta lo declara en `applies`.
- **Registro de una skill:** sin ficha en `lf_activos`, `lf_skill_o_skill_update_v1` responde `SKILL_UPDATE_CHILD_ASSET_NOT_CURRENT` y no se puede actualizar por la ruta oficial.
- **Fuera por ahora:** las reglas ya tienen su propia ruta de publicación; tarjetas, adaptadores y estrategias no se crean desde octubre. Si se retoman, entran con otra receta.
- `validator_ref` y `docs_ref` se comprueban contra el repositorio actual, no contra la versión que citan.

### `fleet --out <carpeta> [--registry filas.json] [--patch a.patch …] [--only slug …] [--apply --parent-execution EXEC-PROFILE-GATE2-…]`

| Parámetro | Descripción |
|---|---|
| `--registry` | Filas JSON con `codigo_activo` y `ruta_esperada`. La consulta aparece en `--help`. Obligatorio con `--apply` |
| `--patch` | Cambio transversal en formato `git diff`, escrito contra `main`. Cada perfil recibe solo su parte |
| `--only` | Limita el recorrido |
| `--parent-execution` | Ejecución en curso de un perfil con autoridad para actualizar, hoy el Reparador. Una sola sirve a todo el recorrido. Obligatoria con `--apply` |
| `--apply` | Entrega cada perfil `LISTO` y registrado al Actualizador gobernado. Si uno se detiene, siguen los demás |

**Respuesta:** `summary`, `registered_without_files`, `retired` y una fila por perfil con `before`, `after`, `repaired`, `changed`, `pending` y `state`.

**Perfiles retirados:** los de [`kit/retired_profiles.json`](../../../skills/profile_creator/kit/retired_profiles.json) no se recorren ni con `--only`. Sus archivos e historial se conservan. Para reactivar uno, quitarlo de la lista y, si está en el registro, quitar su `archived_at`.

| `state` | Significado | Acción |
|---|---|---|
| `AL_DIA` | Cumple el estándar | Ninguna |
| `LISTO` | La reparación común lo deja completo y sus propias pruebas siguen pasando | Revisar y usar `--apply` |
| `NECESITA_DECISION` | `pending` dice qué falta | Ver la tabla siguiente |

| `pending` | Acción |
|---|---|
| `NECESITA_DEFINICION` | El perfil no declara qué entrega. Escribir su definición y usar `create` |
| `SIN_CODIGO` | Registrar el perfil o declarar su código |
| `B14/B15` | Agregar a `examples/` una salida correcta completa |
| `B16` | El perfil contesta dimensiones y no declara dónde. `fleet` agrega el espacio común; ver [dimensiones_por_perfil.md](dimensiones_por_perfil.md) |
| `B11: MODEL_CONTEXT_TOO_LARGE` | El perfil carga más texto que el tope común. Pasar detalle de `SKILL.md` a archivos que se lean solo cuando hagan falta |
| `PATCH_NO_APLICA` | Rehacer el cambio contra el `main` actual |
| `REGRESION` | La reparación rompe algo que antes pasaba. No publicar |

**Ejemplo**

```bash
python3 scripts/lf_profile_pack.py fleet --out /tmp/perfiles --registry registro.json
```

```json
{"slug": "quality_pack", "before": "14/16", "after": "16/16", "state": "LISTO", "pending": []}
```

## 2. Qué repara el recorrido

Tamaño, presupuesto, clases de campos, regla de mantenimiento, validador para CI, casos adversos y texto vacío o de relleno. Si el perfil ya tiene un validador, se conserva y el común lo envuelve (`wrapped_validator`). El ejemplo correcto sale de `examples/` o de los casos ya registrados del perfil; nunca se inventa.

### Tamaño

El tope de texto que un perfil carga al modelo es uno solo para todos: `model_context_max_chars` en [`s26_profile_baseline_v1.json`](../../../skills/profile_creator/contracts/s26_profile_baseline_v1.json), hoy 12.000 caracteres. Lo mide el punto B11 del estándar, igual al crear, al actualizar y en `fleet`. Cuenta las secciones declaradas, las condicionales y las demás fuentes obligatorias.

- Si el texto cabe en el tope y el perfil declaró otro límite, `fleet` ajusta el límite (`B11_TAMANO`).
- Si no cabe, el perfil queda en `NECESITA_DECISION`. No se recorta contenido solo.

La evidencia que el servidor reúne al ejecutar no es tamaño del perfil: crece con el caso y no tiene este tope. El pedido completo en un Issue llega a 65.536 caracteres, el máximo de GitHub; citar solo el fragmento que sustenta cada punto.

## 3. Recetas

**Crear un perfil:** escribir la definición, ejecutar `create`, corregir lo que informe y entregar la carpeta a `CREACION_PERFIL_LF`.

**Llevar una mejora a todos:** si es parte del paquete común, cambiar `kit/`; si toca archivos propios, preparar un `--patch`. Ejecutar `fleet`, revisar los `LISTO`, y con el OK del dueño abrir una ejecución del Reparador y ejecutar `--apply` con ella. Repetir el mismo comando con el mismo `--out` retoma lo pendiente.

## 4. Límites

- El motor no decide el contenido profesional: eso llega en la definición.
- La creación oficial conserva sus pasos gobernados y la formalización en base de datos. Unirlos a este motor es R07 del [plan](../PLAN_MAESTRO.md).
- El Actualizador publica un perfil solo si la medición muestra un hueco. Un `--patch` sobre un perfil que ya está al día queda preparado, pero el Actualizador no lo acepta sin ese motivo.
- Los perfiles con creación integral necesitan renovar su formalización después de actualizarse. Desde la fusión hasta el último paso quedan **sin poder ejecutarse** (`PROFILE_INTEGRAL_FORMALIZATION_NOT_CURRENT`), unos 20 minutos si todo va seguido.
  1. Antes de actualizar: que nadie los tenga en uso y que el dueño haya aprobado renovarlos.
  2. Cerrar la actualización. Si cambió `SKILL.md`, publicar primero su ficha de búsqueda.
  3. Cuatro migraciones por el Merge Train, en orden: decisión del dueño, calificación, evidencia y formalización. Las tres últimas las genera `scripts/lf_profile_renewal.py`; la de evidencia incluye la suite adversarial sobre la versión fusionada.
  4. Terminar solo cuando `lf_profile_execution_source_eligibility_v1` responda `PROFILE_EXECUTION_SOURCE_READY`. Ejemplo: Datos, #7240, #7241, #7242 y #7247.
- El recorrido se ejecuta cuando se pide; no hay una tarea programada.

### Paradas del Actualizador que ya se vieron

`fleet --apply` muestra `DETENIDO` en estos casos. El archivo de estado guarda lo hecho: se corrige y se repite con el mismo `--out`.

| Parada | Qué pasó | Qué hacer |
|---|---|---|
| `PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED` en `close` | Cambió `SKILL.md` y la ficha de búsqueda apunta a la versión anterior. El perfil ya está en `main` | Generar la ficha con `gen_selector_descriptor_resync.py`, publicarla por el Merge Train y repetir `lf_profile_update_run.py` con el mismo `--state` |
| `BLOCKED` antes de abrir nada, con `missing` | El perfil tiene casos en `operational_cases/` y falta la corrida de la versión vigente (`BASE`) o de la preparada (`CANDIDATE`) | Correr cada caso, publicar las corridas en un PR aparte, atadas a la huella que indica `bind_to`, y repetir. Ejemplo: #7549 |
| `migration-source-parity` en rojo con `docker: Error response from daemon` | El control no pudo descargar su imagen de PostgreSQL. No evaluó la migración | Repetir ese trabajo en Actions. No cambiar la migración |

## 5. Historial

| Versión | Cambio |
|---|---|
| 1 | Primera versión: `create` y `fleet` |
| 2 | `birth` y `operation`: checklist de nacimiento. `sections`, reglas por elemento (`each`, `when` múltiple, `disjoint_from`, `other_when`) y evidencia con negocio, estado y cita |
| 4 | `birth --type`: recetas de skill, capacidad, método y control |
| 5 | Paradas conocidas del Actualizador |
