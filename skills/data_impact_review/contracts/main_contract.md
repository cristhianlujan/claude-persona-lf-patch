# Contrato principal

## Entrada
`schemas/input.schema.json`. Exige negocio LF o SALY, efecto `READ_ONLY`, fecha de la lectura y estructura con su fuente. Además necesita al menos una consulta, un cambio, una escritura, una métrica o un acceso.

`unique_keys` contiene solo claves únicas sin condición. Una clave parcial, o con columnas que admiten vacíos, no garantiza una sola fila.

## Hallazgos
| Tipo | Cuándo aparece |
|---|---|
| `ROWS_LOST` | Una unión descarta filas que no tienen pareja |
| `ROWS_OUTSIDE_BASE` | Hay filas que nunca aparecen porque la consulta parte de otra tabla |
| `DOUBLE_COUNT` | Una suma, conteo o promedio puede tomar la misma fila varias veces |
| `COUNTS_EMPTY_ROWS` | Un conteo da 1 cuando la unión opcional no encontró nada |
| `TIME_BOUNDARY` | El corte por día o mes usa una zona horaria distinta de la requerida |
| `CONSUMER_AFFECTED` | Un objeto usa lo que cambia, de forma directa o en cadena |
| `CONSUMERS_NOT_VERIFIED` | Falta revisar consumidores en código, reportes, analytics o base de datos |
| `EXISTING_ROWS_FAIL` | Filas actuales incumplen la condición nueva |
| `EXISTING_ROWS_NOT_VERIFIED` | Nadie contó esas filas |
| `WRITER_MUST_COMPLY` | Una escritura actual puede ser rechazada por la condición nueva |
| `NO_REVERSAL` | El cambio puede perder datos y no dice cómo recuperarlos |
| `DUPLICATES_POSSIBLE` | Una escritura repetida puede crear dos filas y ninguna clave lo impide |
| `JOIN_DIFFERS_FROM_KEY` | La unión usa columnas distintas de las de la relación declarada |
| `BALANCE_RACE` | Dos ejecuciones simultáneas pueden usar el mismo saldo |
| `UNCERTAIN_OUTCOME` | Sale dinero y nadie definió qué hacer sin respuesta |
| `NO_COMPENSATION` | Sale dinero y nadie definió cómo corregirlo |
| `NOT_RECONCILED` | Sale dinero y no hay fuente externa con la que cuadrarlo |
| `INEXACT_AMOUNT` | Un importe se guarda en un tipo que redondea |
| `METRIC_WITHOUT_DEFINITION` | La métrica no tiene una definición que obligue en esa fecha |
| `METRIC_NOT_MEASURABLE` | El evento no registra el dato que la métrica necesita |
| `EVENT_NOT_CURRENT` | El evento no está vigente ni publicado |
| `ACCESS_DIFFERS` | El permiso real no coincide con el esperado. Responsable: Seguridad |

La skill no asigna gravedad. Un conteo ausente llega como `null` y nunca como cero.

## Negocio y fechas
Cada relación, definición y evento declara `business`. Una fuente del otro negocio detiene la revisión con `MIXED_BUSINESS`, también si está mal etiquetada y su identificador la delata. Una fecha que no existe en el calendario se rechaza.

## Permiso real
`DENIED`: no puede leer la tabla. `NO_ROWS`: puede consultarla y no recibe filas. `SOME_ROWS`: recibe las que permite la regla. `ALL_ROWS`: recibe todas. Combina esquema, permiso, dueño, excepción a las reglas por fila y políticas.

## Salida
`schemas/output.schema.json`. Siempre declara `no_write=true` y `runtime_verified=false`.

## Fallos
Los problemas se informan con código, lugar y acción. Nunca se repite el valor de un secreto o dato personal.
