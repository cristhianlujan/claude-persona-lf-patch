# SECURITY_ACCESS_REVIEW v0.1

Estado: CANDIDATO / READ_ONLY / NO_HABILITADO; LF y SALY, un negocio por revisión. Consumidor previsto: `PERFIL-SECURITY-ARCHITECT-LF`.

## Purpose
Comparar reglas de seguridad entre sí y con los permisos observados. Encontrar choques por significado, permisos sin respaldo, controles que se repiten y situaciones de abuso sin control.

## Activation
Se usa cuando un perfil ya reunió las reglas vigentes y necesita comprobar un tema de acceso, sesión, segundo factor o permisos de datos. No se usa por una palabra clave ni para un cambio de texto sin efecto en accesos.

## Boundary
Es una herramienta con entrada y salida definidas. No interpreta el pedido, no elige qué regla gana, no crea reglas, no acepta riesgos y no cambia permisos. Esas decisiones son del perfil o del dueño. No recibe secretos ni datos personales, y no ejecuta ataques.

## Reparto del trabajo
| Quien invoca | La skill |
|---|---|
| Lee cada regla y la traduce a una lectura: a quién alcanza, qué exige y en qué condición | Comprueba que la cita esté en el texto de la regla |
| Declara las condiciones posibles y las situaciones de abuso | Recorre todas las combinaciones posibles |
| Lee los permisos efectivos en modo lectura | Los compara con lo que las reglas permiten o prohíben |
| Decide qué significa cada hallazgo | Entrega el hallazgo con sus fuentes |

Una cita correcta no prueba que la lectura sea correcta. El juez debe revisar la traducción.

## Procedure
1. Resolver negocio (LF o SALY), tema, fecha de decisión y fuentes con `adapters/source_resolution.md`. Consultar siempre el nodo del canal y también `BACKEND`.
2. Escribir una lectura por cada exigencia, con cita literal. Si una regla no se compara, indicar el motivo.
3. Declarar cada condición con todos sus valores y con lo que la hace desaparecer (`cleared_by`).
4. Registrar las consecuencias entre condiciones. Ejemplo: 30 días sin uso hace que el dispositivo deje de ser reconocido. Sin ellas aparecen choques que no existen.
5. Incluir las situaciones normal, robada, vencida y revocada cuando el tema sea acceso o sesión. Si hay dinero, incluir envío repetido, aprobación propia, cambio de cuenta destino, persona dada de baja y ajuste sin autorización.
6. Ejecutar `runtime/review.py`. Primero revisa alcance, luego fuentes, luego lecturas. Cada nivel informa todos sus problemas.
7. Entregar el resultado completo al perfil. No quitar hallazgos.

## Resultados
| Estado | Significado |
|---|---|
| `REVIEW_READY` | Se comparó todo lo entregado y no hubo hallazgos |
| `REVIEW_READY_WITH_FINDINGS` | Hay hallazgos que el perfil debe analizar |
| `NEEDS_SOURCE_CONTEXT` | Faltan reglas, fecha o datos de la fuente |
| `RETURN_TO_WORKER` | Una lectura no se sostiene o está incompleta |
| `BLOCKED_SCOPE` | Negocio sin resolver, fuentes de los dos negocios, pedido de escritura, secreto o dato personal |

## Límites conocidos
- `READING_TO_CONFIRM` reconoce palabras, no significado. Una lectura equivocada con palabras correctas pasa sin aviso.
- Solo ve lo que recibe. Un resultado limpio no prueba que estén todas las reglas.
- Compara permisos declarados, no el código ni el sistema en ejecución.
- `NO_RULE_APPLIES` se refiere a las lecturas entregadas, no a todo el núcleo.

## Effect contract
Resultado final previsto: `INFORMATION_ONLY`. No tiene operación de escritura asociada.
