# Proponer una regla · ficha corta
<!-- indice: {"tarea":"Proponer una regla nueva o un cambio, sin publicarla","seccion":"camino-normal","envio":"Issue con lf-profile-resume-governed"} -->
<!-- indice: {"tarea":"Corregir una propuesta rechazada","seccion":"errores","envio":"Issue con lf-profile-resume-governed","codigos":["NUCLEO_REQUEST_PIN_STALE","NUCLEO_REQUEST_SCHEMA_INVALID","NUCLEO_OIDC_OWNER_REQUIRED","PROFILE_GOVERNED_ISSUE_BODY_JSON_INVALID"]} -->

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
| 6 | [Juzgar](reglas_como_datos.md#15-acción-juzgar) y, con el OK del dueño, [promover](reglas_como_datos.md#16-acción-promover) | `PUBLICADA` |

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
| Ya se publicó alguna versión | `CAMBIO` | Los de la última versión |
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

## Errores

La respuesta trae una fila por regla. `RECHAZADA` incluye **todos** los controles que fallaron: corrígelos juntos y envía un Issue nuevo.

| Código o control | Qué haces |
|---|---|
| `NUCLEO_REQUEST_PIN_STALE` | La versión o la huella del paquete no coinciden. Repite la consulta de huellas |
| `NUCLEO_REQUEST_SCHEMA_INVALID` | Falta o sobra un campo del sobre. Compara con el ejemplo |
| `PROFILE_GOVERNED_ISSUE_BODY_JSON_INVALID` | Quita el Markdown y el texto alrededor del JSON |
| `NUCLEO_OIDC_OWNER_REQUIRED` | El Issue debe abrirlo la cuenta del dueño |
| Control 0 «Regla a cambiar» | Ya hay una candidata abierta, o el tipo no corresponde |
| Control 4 «Datos dentro del vocabulario» | Usa un hecho de la familia o dalo de alta en `catalogo` |
| Control 5 «Sin datos fijos» | Cambia el número por `{"param":"SCOPE.CLAVE"}` |
| Control 6 «Parámetros existen» | [Carga el valor](cambiar_la_base.md#ejemplo-cargar-un-valor) y vuelve a proponer |
| Control 10 «SIN_CAMBIOS» | La propuesta es igual a la vigente |
| `BLOCK_SCOPE_SEMANTICS_UNATTESTED` | Entraste por el Router. [Qué hacer](cambiar_la_base.md#si-el-router-respondió-bloqueado) |
| HTTP 502 | Comprueba si la versión se creó antes de reenviar |

## Límites

El repositorio y sus Issues son públicos. Publicar exige el OK del dueño.
