# Contrato principal

## Entrada
`schemas/input.schema.json` define tres piezas: el caso, la decisión y la respuesta de cada paso. El caso trae el pedido literal, un negocio, los negocios habilitados con sus prefijos, la fecha de lectura, las fuentes con su texto y estado, el mapa de dependencias y los resultados de los especialistas.

## Llamadas
| Llamada | Necesita | Cambia el registro |
|---|---|---|
| `PREPARE paso` | Que sea el siguiente paso | No |
| `CHECK paso` | Una respuesta | No |
| `DECIDE paso` | Respuesta sin defectos y decisión `CONTINUE` | Agrega un paso |
| `CLOSE_GROUP grupo` | Pasos del grupo aceptados y decisión `CONTINUE` | Agrega un cierre |
| `REOPEN paso` | Un motivo nuevo | Descarta desde ese paso |
| `RECEIPT` | Los tres grupos cerrados | No |

## Entrada, salida y prueba de cada paso
| Paso | Lee | Entrega | Contrato existente | Se detiene si |
|---|---|---|---|---|
| A1 | Pedido | Objetivo, resultados, alcance y dudas | `analysis_request_context_v1` | Una parte del pedido no se leyó o una pregunta no cambia nada |
| A2 | A1 | Señales, efectos, especialistas y métodos; la skill calcula L1, L2 o L3 | `analysis_change_classification_contract_v1` | Falta un especialista que el efecto exige, o sobra uno |
| A3 | A1, A2, fuentes y mapa | Evidencia citada, vacíos y objetos que se tocan | `analysis_targeted_evidence_contract_v1` | Una cita no existe, una regla venció o una fuente quedó sin revisar |
| A4 | A1 a A3 y especialistas | Impactos con su camino, choques y desconocidos | `shared_change_impact_contract_v1` | Se omite un afectado, un choque o un hallazgo ajeno |
| A5 | A1 a A4 | Decisiones, opciones y recomendación | `analysis_decision_context_adr_contract_v1` | Se elige por el dueño o la recomendada rompe una regla |
| A6 | A1 a A5 | Requisitos, ejemplos, restricciones y lista de código | `analysis_implementability_contract_v1` | Una regla o impacto queda sin requisito, o se dice cómo programarlo |
| A7 | A1 a A6 | Temas cerrados o bloqueados | `analysis_material_front_coverage_contract_v1` | Un tema falta, se repite o esconde un bloqueo |
| A8 | A1 a A7 | Parar, seguir, preguntar o bloquear | `analysis_stop_rule_contract_v1` | La decisión no corresponde a lo que sigue abierto |
| A9 | A1 a A8 | Partes, estado y preguntas al dueño | `analysis_programming_handoff_parity_contract_v1` | Se pierde un requisito o se declara listo algo que no lo está |

## Cierre de grupos
- G1: cada resultado pedido tiene evidencia o un vacío declarado.
- G2: cada resultado llega a un requisito y cada decisión se usa.
- G3: ningún hallazgo, choque, decisión, vacío o requisito falta en el paquete.

## Estado de cada parte
Una parte está `READY` solo si no depende de un tema bloqueado, una decisión abierta o una evidencia pendiente. Una parte independiente puede avanzar aunque otra espere. El Analista no puede subir el estado que resulta de los pasos.

## Salida
`schemas/output.schema.json`. El recibo lista lo que el perfil debe conservar, con identificador `PAN-nn`. Siempre declara `no_write=true` y `runtime_verified=false`.

## Diferencias con lo que hay en `main`
| Hoy | En esta versión |
|---|---|
| Una invocación recorre los 15 pasos | Una llamada por paso; el Analista decide cada avance |
| A2 a A9 sin conectar | Los nueve pasos tienen entrada, salida y prueba |
| A1 solo acepta un negocio | Cualquier negocio del catálogo, sin mezclar fuentes |
| El perfil repite el método | El método de comprobación vive aquí y el criterio, en el perfil |

A10 a A15 siguen siendo controles para calificar la skill; no se ejecutan en cada pedido. El módulo A1 de `main`, los borradores de A2 a A5 del PR 3624 y el ensamblador de A9 del PR 3174 deben compararse con esta versión antes de integrarla, para no dejar dos implementaciones.
