# Contrato principal

## Entrada
`schemas/input.schema.json`. Exige negocio LF o SALY, efecto `READ_ONLY`, fecha de decisión, fuentes con revisión y estado, y lecturas con cita literal.

## Qué obliga
Solo una fuente `VIGENTE` o `PUBLICADA`, con inicio anterior o igual a la fecha y sin vencer. Las demás se informan como `NON_BINDING_SOURCE` y no participan en la comparación.

## Situaciones por tema
| Tema en `signals` | Situaciones obligatorias |
|---|---|
| `AUTHENTICATION`, `SESSION` | `RECOGNIZED`, `STOLEN_OR_COMPROMISED`, `REVOKED`, `RECOVERY` |
| `PERSONAL_DATA` | `DATA_EXIT`, `DIRECT_DATA_ACCESS` |
| `EXTERNAL_PROVIDER` | `DATA_EXIT` |
| `TENANT_ISOLATION` | `CROSS_TENANT` |
| `MONEY_MOVEMENT` | `REPEATED_REQUEST`, `SELF_APPROVAL`, `DESTINATION_CHANGE`, `FORMER_USER`, `UNAUTHORIZED_ADJUSTMENT` |

Cuentan las marcadas con `adverse=true`. Si una no aplica, va en `moments_not_applicable` con motivo. Cuando solo una regla que no obliga trata el caso, el hallazgo la nombra en `non_binding_refs`.

## Negocio y fechas
Cada fuente declara `business`. Una fuente del otro negocio detiene la revisión con `MIXED_BUSINESS`, también si está mal etiquetada y su identificador la delata. Una fecha que no existe en el calendario se rechaza.

## Hallazgos
| Tipo | Cuándo aparece |
|---|---|
| `CONTRADICTION` | Dos reglas que obligan piden lo contrario para el mismo sujeto y la misma situación |
| `REPEATED_DEMAND` | Cumplir el control no cambia la condición que lo exige |
| `ADVERSE_CASE_WITHOUT_CONTROL` | Una situación de abuso en la que ninguna lectura exige el control |
| `ABUSE_CASE_NOT_COVERED` | El tema exige una situación de abuso que nadie entregó ni excluyó con motivo |
| `READING_TO_CONFIRM` | Las palabras de la cita no encajan con la decisión leída. Es un aviso, no una prueba |
| `DEPENDS_ON_NON_BINDING` | Una regla que obliga remite a otra que no obliga |
| `NON_BINDING_SOURCE` | Fuente candidata, vencida o futura |
| `SOURCE_NOT_COMPARED` | Fuente entregada sin lectura ni motivo |
| `FORBIDDEN_GRANT` | Existe un permiso que una regla prohíbe |
| `MISSING_GRANT` | Una regla permite un acceso que no se observa |
| `GRANT_WITHOUT_RULE` | Existe un permiso sin regla entregada que lo respalde |
| `NOT_VERIFIED` | Hay regla, pero no se entregaron los permisos observados |
| `ROW_SECURITY_OFF` | La tabla no tiene seguridad por filas |
| `OWNER_BYPASSES_ROW_SECURITY` | La seguridad por filas no alcanza al propietario de la tabla |

La skill no asigna gravedad. `where_is_exact=false` avisa que la descripción de la situación abarca más casos que los del choque.

## Salida
`schemas/output.schema.json`. `readings` devuelve juntas cada lectura y su cita para que el juez las compare con la regla completa. Siempre declara `no_write=true` y `runtime_verified=false`.

## Fallos
Los problemas se informan con código, lugar y acción. Nunca se repite el valor de un secreto o dato personal.
