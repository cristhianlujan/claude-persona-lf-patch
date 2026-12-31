# Proponer una regla · ficha corta
<!-- indice: {"tarea":"Proponer una regla nueva o un cambio, sin publicarla","seccion":"camino-normal","envio":"Issue con lf-profile-resume-governed"} -->
<!-- indice: {"tarea":"Corregir una propuesta rechazada","seccion":"errores","envio":"Issue con lf-profile-resume-governed","codigos":["NUCLEO_REQUEST_PIN_STALE","NUCLEO_REQUEST_SCHEMA_INVALID","NUCLEO_OIDC_OWNER_REQUIRED","PROFILE_GOVERNED_ISSUE_BODY_JSON_INVALID"]} -->
<!-- indice: {"tarea":"Corregir una candidata devuelta de una regla ya publicada","seccion":"candidata-devuelta-de-una-regla-ya-publicada","envio":"Issue con lf-profile-resume-governed","codigos":["REVISION_SOLO_REGLA_CANDIDATA","REVISION_TIENE_VERSION_PUBLICADA","NUCLEO_DESCARTE_SIN_MOTIVO","NUCLEO_DESCARTE_AUTORIDAD_NO_VIGENTE"]} -->

<!-- indice: {"tarea":"Revisar reglas de un módulo antes de proponer","seccion":"revisión-previa-local","envio":"Programa local, sin envío"} -->
<!-- indice: {"tarea":"Preparar el siguiente paso de las reglas de un módulo","seccion":"siguiente-paso-local","envio":"Programa local, sin envío"} -->

Versión 1 · 29/12/2026 · Para quien propone reglas de `saly`, `lf_ops` o `plataforma` desde un chat. La referencia completa es [Reglas como datos](reglas_como_datos.md); si algo difiere, manda esa.

**No pases por `lf_router_resolve_v1`.** Proponer es un Issue. No publica nada: crea una versión `CANDIDATA`.

## Camino normal

| # | Qué haces | Salida correcta |
|---|---|---|
| 1 | Si la condición usa un parámetro nuevo, lo [cargas primero](cambiar_la_base.md#ejemplo-cargar-un-valor) | El valor se lee en la base |
| 2 | Lees la versión vigente y sus huellas (abajo) | Versión, huella de versión y huella de paquete |
| 3 | Abres un Issue cuyo cuerpo es solo el JSON y le pones la etiqueta `lf-profile-resume-governed` | Un run del workflow |
| 4 | Lees la versión en `<negocio>.nucleo_regla_versiones` | `estado = CANDIDATA` |
| 5 | El perfil de su familia la revisa: [Correr un perfil](correr_un_perfil.md) | 11 de 11 pasos |
| 6 | [Juzgar](reglas_como_datos.md#15-acción-juzgar). En `saly`, un `PASS` lleva [la aprobación del perfil](#juzgar-en-saly) | `JUICIO_REGISTRADO`, sin `aviso` |
| 7 | Con el OK del dueño, [promover](reglas_como_datos.md#16-acción-promover) | `PUBLICADA` |

El título del Issue es libre y puede decir «sin publicar».

## Las dos huellas

`expected_hash` es la huella del **paquete** (la versión con sus pruebas). `payload.hash_anterior` es la de la **versión**. Esta consulta de solo lectura da las dos; cambia el negocio y la regla:

```sql
SELECT v.version, v.estado, v.hash AS hash_anterior,
       encode(sha256(convert_to(v.hash || '|' || coalesce((
         SELECT string_agg(t.n || ':' || coalesce(t.casuistica,'') || ':' || t.entrada::text || ':' || t.esperado::text, '|' ORDER BY t.n)
         FROM saly.nucleo_regla_pruebas t WHERE t.regla = v.regla AND t.version = v.version), ''), 'UTF8')), 'hex') AS expected_hash,
       v.ficha
FROM saly.nucleo_regla_versiones v WHERE v.regla = '<código>' ORDER BY v.version DESC LIMIT 1;
```

## Qué tipo es

| Situación | `tipo` | `expected_version` y `expected_hash` |
|---|---|---|
| No existe | `NUEVA` | `0` y `null` |
| Ya se publicó alguna versión | `CAMBIO` | Los de la última versión, aunque esté descartada |
| Ya se publicó y hay una candidata devuelta | `descartar` y `CAMBIO` | [Los dos en un Issue](#candidata-devuelta-de-una-regla-ya-publicada) |
| Solo existe como candidata | `REVISION` | Los de la última versión. Exige `origen.proponente` real |

## Ejemplo

```json
{"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","negocio":"saly","reglas":[{
  "op":"proponer","regla":"<código>","expected_version":2,"expected_hash":"<huella del paquete>",
  "payload":{
    "tipo":"CAMBIO","codigo":"<código>","version_anterior":2,"hash_anterior":"<huella de la versión>",
    "motivo_revision":"<qué decisión se aplica y qué se conserva>",
    "titulo":"<título>","descripcion":"<texto completo>",
    "clave":"<vigente>","familia":"<vigente>","naturaleza":"<vigente>","alcance":"<vigente>",
    "clase":"<vigente>","modo":"<vigente>","dueno":"<vigente>","efecto":"<vigente>",
    "autoridad":"<vigente>","impacto":"REVISAR",
    "origen":{"tipo":"CHAT","ref":"<decisión y fecha>","proponente":"GPT","solicitante":"Dueño"},
    "condicion":{"op":"=","izq":{"hecho":"<hecho>"},"der":{"lit":true}},
    "pruebas":[{"casuistica":"SE_CUMPLE","entrada":{"<hecho>":true},"esperado":true},
               {"casuistica":"NO_SE_CUMPLE","entrada":{"<hecho>":false},"esperado":false}]}}]}
```

- Los valores vigentes salen de la columna `ficha` de la consulta anterior.
- En un `CAMBIO` no cambian `clave`, `familia`, `naturaleza` ni `alcance`. Si deben cambiar, es otra regla.
- Un hecho o una autoridad que no existe se da de alta en `catalogo`, junto a `payload`: [campos](reglas_como_datos.md#cómo-agregar-un-módulo).
- Varias reglas del mismo negocio van en la misma lista. Máximo 60 000 caracteres por Issue.

## Juzgar en SALY

Un `PASS` sin perfil se guarda, pero la regla no se puede publicar. Agrega al payload del juicio la ejecución del paso 5:

```json
"aprobacion_perfil": {"perfil": "PERFIL-…", "ejecucion": "EXEC-…"}
```

Si falta, la respuesta trae `result.aviso` con la familia y los perfiles que pueden aprobarla. Corre el perfil y vuelve a juzgar la misma versión. Lo que debe traer esa ejecución está en [§2.8](reglas_como_datos.md#28-juicio-en-el-mismo-contexto-payload-extensión-g05-pendiente-6041).

## Reglas visuales de SALY

| Dato | Valor |
|---|---|
| `familia` | `DESIGN_SYSTEM`, una sola para todas las pantallas. La primera regla la da de alta en `catalogo` con `tipo` `VISUAL` y `dominio` `CALIDAD` |
| `naturaleza` | `CONDUCTA` |
| Vale para todo el portal | `alcance` `EMPRESAS` y `clase` `TRANSVERSAL` |
| Propia de una pantalla | `alcance` del módulo, por ejemplo `LOGIN_B2B`, y `clase` `PANTALLA` |
| Quién la revisa y la aprueba | `PERFIL-UI-ARCHITECT` revisa y `PERFIL-QUALITY-PACK` aprueba |

Los colores, letras y medidas aprobados están en `saly.v_identity_current`. No los copies a `config_global`.

### Si la regla depende de una medida o un color

La condición no cita la identidad ni lleva el número. Usa un hecho `boolean` que dice si la pantalla incumple el valor aprobado. Quien evalúa la pantalla lee el valor vigente, compara y entrega el hecho. Es la forma de las reglas publicadas de esta familia en `lf_ops`.

Ejemplo, zona táctil mínima. En `catalogo`:

```json
"hechos":[{"codigo":"zona_tactil_bajo_minimo","tipo_dato":"boolean","unidad":"ninguna",
  "descripcion":"Algún control mide menos que candidate.saly_ds_v1.accessibility.touch_target_min_px, vigente en saly.v_identity_current"}],
"vocabulario":[{"familia":"DESIGN_SYSTEM","hecho":"zona_tactil_bajo_minimo","origen":"CURADO"}]
```

En `payload`:

```json
"condicion":{"op":"=","izq":{"hecho":"zona_tactil_bajo_minimo"},"der":{"lit":true}},
"pruebas":[{"casuistica":"SE_CUMPLE","entrada":{"zona_tactil_bajo_minimo":true},"esperado":true},
           {"casuistica":"NO_SE_CUMPLE","entrada":{"zona_tactil_bajo_minimo":false},"esperado":false}]
```

- La descripción de la regla nombra el código del elemento, no el número ni la versión. Si el valor cambia, la regla sigue sirviendo.
- La evidencia de cada evaluación anota `element_code`, `version_id`, el valor aprobado y el valor medido.
- Las pruebas de la regla comprueban la condición. La medición se comprueba al evaluar la pantalla.
- `param` queda para los valores que viven en `config_global`, como un tiempo o un máximo de intentos.

### Si el valor todavía no está en la identidad

Entra por [PR con una migración](cambiar_la_base.md#camino-normal), con el OK del dueño para cada valor. Antes busca si ya existe uno aprobado que sirva.

| Caso | Qué lleva la migración |
|---|---|
| Valor nuevo | Una fila `ACTIVE` en `saly.identity_elements` y su versión `APPROVED` en `saly.identity_versions`, con `valid_from` y la decisión del dueño en `approval_reference` |
| Cambia uno vigente | Cierra la versión anterior con `valid_to` y agrega la siguiente desde ese momento. La base rechaza dos aprobadas a la vez. Afecta a todas las pantallas que lo usan |

Ejemplo publicado: `supabase/migrations/20261124173258_lf_saly_activate_three_accent_colors_v1.sql`. Si el dueño aún no decide, la versión entra como `CANDIDATE` y ninguna regla la usa.

## Candidata devuelta de una regla ya publicada

El juicio salió `DEVOLVER` y la regla ya tiene una versión publicada. `REVISION` no aplica y `CAMBIO` se rechaza mientras la candidata siga abierta. Envía las dos filas en un solo Issue, en este orden:

```json
{"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","negocio":"saly","reglas":[
  {"op":"descartar","regla":"<código>","expected_version":5,"expected_hash":"<huella del paquete de la 5>",
   "payload":{"autoridad":"<la de la candidata>","motivo":"Devuelta por el juicio <número>"}},
  {"op":"proponer","regla":"<código>","expected_version":5,"expected_hash":"<la misma huella>",
   "payload":{"tipo":"CAMBIO","codigo":"<código>","…":"la ficha corregida completa, como en el ejemplo"}}]}
```

- La consulta de [las dos huellas](#las-dos-huellas) devuelve la candidata abierta: es la última versión.
- La candidata pasa a `DESCARTADA`. Su texto, sus pruebas y su juicio quedan como historial, y la versión publicada sigue vigente. El motivo queda en la auditoría.
- Descartar no se deshace. Si la segunda fila sale `RECHAZADA`, la primera ya quedó hecha: corrige y envía solo `proponer`, con los mismos `expected_version` y `expected_hash`.
- No repitas en `catalogo` los hechos que ya diste de alta con la candidata devuelta.
- **Si la regla nunca se publicó, usa `REVISION`.** Descartar su única candidata retira la regla y su código no se vuelve a usar.

## Errores

La respuesta trae una fila por regla. `RECHAZADA` incluye **todos** los controles que fallaron: corrígelos juntos y envía un Issue nuevo.

| Código o control | Qué haces |
|---|---|
| `NUCLEO_REQUEST_PIN_STALE` | La versión o la huella del paquete no coinciden. Repite la consulta de huellas |
| `NUCLEO_REQUEST_SCHEMA_INVALID` | Falta o sobra un campo del sobre. Compara con el ejemplo |
| `PROFILE_GOVERNED_ISSUE_BODY_JSON_INVALID` | Quita el Markdown y el texto alrededor del JSON |
| `NUCLEO_OIDC_OWNER_REQUIRED` | El Issue debe abrirlo la cuenta del dueño |
| Control 0 «Regla a cambiar» | Si ya hay una candidata abierta, [descártala en el mismo Issue](#candidata-devuelta-de-una-regla-ya-publicada). Si no, el tipo no corresponde |
| `REVISION_SOLO_REGLA_CANDIDATA`, `REVISION_TIENE_VERSION_PUBLICADA` | La regla ya se publicó: [descarta y propón un `CAMBIO`](#candidata-devuelta-de-una-regla-ya-publicada) |
| `NUCLEO_DESCARTE_SIN_MOTIVO`, `NUCLEO_DESCARTE_AUTORIDAD_NO_VIGENTE` | Motivo de al menos 10 caracteres y una autoridad vigente del negocio |
| Control 4 «Datos dentro del vocabulario» | Usa un hecho de la familia o dalo de alta en `catalogo` |
| Control 5 «Sin datos fijos» | Cambia el número por `{"param":"SCOPE.CLAVE"}` |
| Control 5 «Sin datos fijos» con un color o una medida | [Usa un hecho que compara contra la identidad](#si-la-regla-depende-de-una-medida-o-un-color) |
| Control 6 «Parámetros existen» | [Carga el valor](cambiar_la_base.md#ejemplo-cargar-un-valor) y vuelve a proponer |
| Control 10 «SIN_CAMBIOS» | La propuesta es igual a la vigente |
| `BLOCK_SCOPE_SEMANTICS_UNATTESTED` | Entraste por el Router. [Qué hacer](cambiar_la_base.md#si-el-router-respondió-bloqueado) |
| `PERFIL_APROBACION_FALTANTE` en `result.aviso` | El `PASS` quedó guardado sin perfil: [agrega la aprobación](#juzgar-en-saly) y vuelve a juzgar |
| HTTP 502 | Comprueba si la versión se creó antes de reenviar |

## Límites

El repositorio y sus Issues son públicos. Publicar exige el OK del dueño.


## Revisión previa local

`python3 scripts/lf_revision_previa_reglas.py entrada.json`. Entrada: `negocio` (saly/lf_ops), `reglas` con `regla`, `ficha_propuesta` (descripcion, condicion y puntos enumerados), `texto_publicado` (un punto por línea; vacío solo si nueva), `pruebas` y `cobertura` (punto, hecho, cita_literal). Un reemplazo explícito de texto publicado declara también punto_publicado y motivo_cambio. Una prueba propia puede declarar su hecho objetivo en `hecho` y debe incluirlo en entrada; si no lo declara, se busca aislamiento o contraste. La herramienta no juzga semánticamente esa decisión. Devuelve LISTA/CORREGIR, todos los hallazgos y SHA-256 de la entrada por regla. No sustituye los controles de Núcleo ni el juez.
El servidor verifica además las casuísticas requeridas por familia, naturaleza y forma; para UMBRAL incluye las que indique el catálogo activo.


**Candidato de revisión integral (opt-in, no acreditado en runtime).** Para evaluar la preparación de un módulo, el mismo comando admite un bloque local `revision_integral`. No se envía a la API R2, no cambia la nota de la regla ni su aprobación. Sin ese bloque, la salida anterior permanece idéntica: `LISTA` por regla nunca significa aptitud del módulo. Se obtiene el inventario del mapa modular, las reglas efectivas, las decisiones y contratos de la fuente vigente; no se inventan obligaciones.

- `contexto_ref` e `inventario_ref`: referencias del contexto y del inventario fijado.
- `obligaciones`: filas con `id`, `fuente_ref`, `fundamento_ref`, `responsable`, `when_due_semantic` y `disposition` (`APPLICABLE_DUE` / `NOT_DUE`, reutilizando la distinción de aplicabilidad existente de Núcleo). No es un catálogo adicional ni deriva automáticamente la disposición. Una obligación `NOT_DUE` requiere respaldo de la disposición, no una prueba de efectos antes de tiempo.
- Para cada obligación exigible: `regla` y `punto` ya revisados; `casos_requeridos` con `id`, `origen_ref` y `evidencia_requerida` (`PLAN` / `EJECUTADA`). Derivar el conjunto de casos por contrato y riesgo, incluyendo situaciones normales, límites y contraejemplos cuando proceda, sin imponer un número fijo; una lista vacía requiere `fundamento_sin_casos_ref`.
- `evidencias`: una referencia por caso exigido, con `caso`, `ref`, `estado` (`PLAN` / `EJECUTADA`), `entrada`, `esperado` y, solo si se ha ejecutado, `observado`. Un plan de diseño no exige productor de runtime ni se convierte en ejecución. Una declaración de ejecución requiere readback por la autoridad competente; este comando no resuelve referencias.

El resultado adicional recoge todos los hallazgos y la huella del material local. `CORREGIR` devuelve el faltante o divergencia y su acción. `REVISION_SEMANTICA_PENDIENTE` significa solo que el material declarado no tiene esos faltantes deterministas: no se acredita que el inventario sea exhaustivo, ni que sus decisiones, casos y resultados tengan procedencia auténtica, ni que no haya contradicciones implícitas. Estas se resuelven mediante los perfiles competentes y el juez del paso 70 después de G05, con verificación de fuentes y recibos; no hay un juez alternativo. La salida no autoriza programación ni promoción y no se consume por `lf_reglas_siguiente_paso.py` como gate. No copiar datos privados a Issues.

## Siguiente paso local

`python3 scripts/lf_reglas_siguiente_paso.py --consulta saly MODULO` devuelve la consulta SQL de solo lectura. Ejecutarla por el conector, guardar el JSON resultante y correr `python3 scripts/lf_reglas_siguiente_paso.py estado.json`. Para una corrección adjuntar propuesta, revision_previa LISTA, y si corresponde motivo_descarte; para juzgar, juicio_payload del juez existente. No se envía nada. No copiar fichas privadas a Issues públicos. Promover exige autorización explícita, incluso cuando el JSON esté preparado.

### Aseguramiento transversal aislado

El [adaptador de entrada](../../../sandbox/lf_contract_gate_test/adaptive_harness/entrada_integral_reglas.py) consume las lecturas del transporte de la operación. Es candidato de diagnóstico sin permisos de publicación. La CLI de revisión previa mantiene el formato anterior. No obtiene credenciales ni emite recibos.

1. Fijar la identidad admitida con `execution_id`, `instancia`, `tipo`, `codigo`, `alcance_ref` y `sha256`. La fuente competente vuelve a resolver estos campos mediante `leer_objeto`. Para SCREEN de LF verificar además pantalla, run y vigencia con la función canónica. MODULE, PROCESS, FLOW y API requieren objeto autorizado propio. No convertir una mención, una ruta sin operación o una pantalla cercana en coincidencia. Si no hay fuente admitida, bloquear. No se amplía la política productiva de pantallas.
2. Recuperar con `leer_dependencias` los contratos vigentes por propietario y las relaciones declaradas, con ejecución, alcance y referencia. La colección vacía solo corresponde a una lectura completa. El selector existente consume la firma y el readback PINNED. El verificador inyectado coteja admisión, inventario, autoridades y productor. No recibir esos métodos desde un JSON.
3. El Harness puede distribuir lecturas independientes tras fijar las dependencias. `leer_resultados` entrega el mismo execution_id, entrada_sha256 calculado con huella sobre la salida de entrada y motores (familias, grafo, contratos y metadatos). Conservar cada fuente, incluso sin candidatos. Los pines usan negocio, regla, version, hash y fuente_ref. Para MODULE incluir anterior.versiones y actual.vigentes con negocio y modulo. El mismo incremental registra cambios de familia, relaciones, procedencia, fuentes, nodo y modo. La ausencia de historial comparable exige revisión. No genera fichas.
4. La consolidación secuencial conserva la multiplicidad y deja la aplicabilidad pendiente. La intersección comprende todos los motores entregados. Las diferencias son dirigidas. El límite de lote regula la lectura, la memoria final depende de los hallazgos únicos. Proporcionar referencia solo para una comparación con un conjunto completo e independiente del mismo alcance. Medidas ausentes permanecen nulas.
5. Activar la revisión adicional con revision_integral.transversal. Declarar familias por instancia, código, fuente y estado, obligaciones por identidad y autoridad, dimensiones con fundamento y obligaciones, hechos y parámetros vinculados. EN_FORMACION conserva identidad. Un caso necesita acción, estado inicial, hechos, transición y efecto observable. Distinguir NORMAL, CONTRARIO, LIMITE, CONCURRENCIA y EXCEPCION según las obligaciones. Ver el [ejemplo sintético](../../../scripts/test_lf_revision_transversal.py).
6. Para EJECUTADA, el transporte verifica el payload tipado y la ocurrencia con G05. Ante fallos reparar todos los dominios y conservar las obligaciones diferidas. Para contrastar inferencias, `validar_etapa` debe confirmar el recibo de la proyección exacta. Solo entonces run_layers permite consumir la lectura semántica de la misma ejecución y conjunto. Reconciliar los nuevos hallazgos antes del juicio del paso 70. Ni el resultado del adaptador ni las pruebas sintéticas acreditan ese juicio.

[Pruebas de compatibilidad del adaptador](../../../sandbox/lf_contract_gate_test/adaptive_harness/test_entrada_integral_pipeline.py) y [pruebas de consolidación](../../../skills/programming_analysis/evals/test_descubrimiento.py). Las fuentes sintéticas no registran nuevas autoridades. Para retirar el candidato descartar este delta, sin alterar versiones ni recibos de origen.
