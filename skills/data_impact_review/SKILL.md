# DATA_IMPACT_REVIEW v0.1

Estado: CANDIDATO / READ_ONLY / NO_HABILITADO; LF y SALY, un negocio por revisión. Consumidor previsto: `PERFIL-DATA-ARCHITECT-LF`.

## Purpose
Calcular qué le pasa a los datos con una consulta, un cambio de estructura, una escritura, una métrica o un permiso. Encuentra filas que se pierden, totales inflados, consumidores que se rompen, duplicados posibles y métricas que no se pueden medir.

## Activation
Se usa cuando un perfil ya leyó la estructura de las tablas y necesita comprobar un efecto. No se usa por una palabra clave ni para un cambio de texto sin efecto en datos.

## Boundary
Es una herramienta con entrada y salida definidas. No consulta la base de datos, no lee SQL, no decide quién debe acceder, no define métricas y no escribe migraciones. Recibe estructura y conteos; nunca filas, secretos ni datos personales.

## Reparto del trabajo
| Quien invoca | La skill |
|---|---|
| Lee tablas, claves, uniones y consumidores | Sigue cuántas veces puede repetirse cada fila |
| Traduce la consulta o el cambio a la entrada | Calcula qué filas quedan fuera y qué totales se inflan |
| Cuenta filas afectadas con una consulta de lectura | Une el conteo con el riesgo encontrado |
| Lee permisos, dueño y reglas por fila | Calcula el permiso real de cada rol |
| Decide qué significa cada hallazgo | Entrega el hallazgo con sus fuentes |

Si la traducción de la consulta es incorrecta, el resultado también. El juez debe compararla con el SQL original.

## Procedure
1. Leer la estructura con `adapters/source_resolution.md`. Anotar qué columnas admiten vacíos y qué claves son únicas sin condición.
2. Escribir cada unión con su tabla de partida. Si un filtro posterior exige datos de una unión opcional, declararlo en `required_match`.
3. Listar consumidores directos e indirectos. Marcar en `consumers_checked` solo los lugares que de verdad se revisaron.
4. Contar las filas que ya incumplen una condición nueva. Entregar el conteo, no las filas.
5. Indicar qué debe existir una sola vez y si la escritura puede ejecutarse dos veces.
6. Si la escritura mueve dinero, completar `money` y marcar las columnas de importe. No inventar lo que nadie definió.
7. Ejecutar `runtime/review.py`. Primero revisa alcance, luego estructura, luego referencias. Cada nivel informa todos sus problemas.
8. Entregar el resultado completo al perfil. No quitar hallazgos.

## Resultados
| Estado | Significado |
|---|---|
| `REVIEW_READY` | Se revisó todo lo entregado y no hubo hallazgos |
| `REVIEW_READY_WITH_FINDINGS` | Hay hallazgos que el perfil debe analizar |
| `NEEDS_SOURCE_CONTEXT` | Falta la fecha, la estructura o algo que revisar |
| `RETURN_TO_WORKER` | La entrada nombra algo que no existe o está incompleta |
| `BLOCKED_SCOPE` | Negocio sin resolver, fuentes de los dos negocios, pedido de escritura, filas, secreto o dato personal |

## Límites conocidos
- `DOUBLE_COUNT` indica que puede ocurrir con esa estructura. No prueba que el total actual esté mal.
- Una consulta que agrupa antes de unir debe entregarse como una relación propia, con su clave.
- `BALANCE_RACE` confía en la protección declarada. No comprueba que funcione.
- No mide velocidad. El plan de ejecución y el volumen los revisa el perfil.
- Un consumidor fuera de la base de datos solo aparece si alguien lo entrega.

## Effect contract
Resultado final previsto: `INFORMATION_ONLY`. No tiene operación de escritura asociada.
