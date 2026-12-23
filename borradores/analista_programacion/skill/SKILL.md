# PROGRAMMING_ANALYSIS_STEPS v0.1

Estado: CANDIDATO / READ_ONLY / NO_HABILITADO; un negocio por análisis, resuelto por el catálogo. La usa quien cumple la responsabilidad `PROGRAMMING_ANALYSIS`.

## Purpose
Ordenar y comprobar el análisis previo a programar, de A1 a A9. Prepara la hoja de cada paso, encuentra lo que falta o se contradice y une el paquete final. No interpreta el pedido, no elige y no recomienda.

## Activation
La usa el Analista de Programación cuando ya aceptó un pedido. No se usa para escribir código ni para responder una consulta suelta.

## Boundary
La skill hace lo que, con la misma entrada, siempre da la misma respuesta. Si hace falta criterio, decide el Analista. Si es una decisión del negocio, decide el dueño.

| Grupo | La skill | El Analista |
|---|---|---|
| Entender: A1 a A3 | Separa el pedido en partes, calcula la profundidad, compara citas con su fuente y marca lo que no se leyó | Interpreta el objetivo, fija el alcance y llama a Datos o Seguridad |
| Analizar: A4 a A6 | Sigue dependencias, marca reglas que chocan y exige comparar cada opción con los mismos criterios | Juzga qué impacto importa, compara, recomienda y define requisitos |
| Cerrar: A7 a A9 | Busca temas omitidos, calcula el estado de cada parte y une el paquete | Decide si sigue, vuelve a un paso o consulta al dueño, y responde por la entrega |

## Procedure
Una llamada hace una sola cosa. La skill nunca abre el paso siguiente.

1. `PREPARE A1`: recibir la hoja del paso.
2. Pensar la respuesta fuera de la skill.
3. `CHECK A1`: recibir todos los defectos juntos. Corregir y repetir.
4. `DECIDE A1` con `CONTINUE` y un motivo. Sin esa decisión, el análisis no avanza.
5. Al terminar un grupo, `CLOSE_GROUP`. Sigue cada resultado pedido a través del grupo completo.
6. Al cerrar los tres grupos, `RECEIPT`: entrega el paquete y un recibo con lo que no puede perderse.

Si llega un dato nuevo o hay que corregir, `REOPEN A3` conserva A1 y A2 y descarta desde A3. Repetir el mismo motivo sin una fuente nueva se rechaza.

Cada llamada vuelve a comprobar lo aceptado. Si una respuesta o una fuente cambió, el paso deja de valer y los posteriores no se usan.

## Pausa
El registro viaja con la llamada. El análisis puede detenerse mientras responde un especialista o el dueño, y continuar en el mismo paso. No hace falta mantener nada abierto.

## Camino corto
Con profundidad L1 se omiten A5, A7 y A8 solo si A4 confirma que el efecto es directo y menor, sin dudas, vacíos ni choques. Si A4 encuentra más, el camino vuelve a ser completo.

## Métodos
Los cuatro están disponibles. El Analista elige en A2 y escribe el motivo. `references/metodos.md` dice cuándo aplica cada uno.

## Resultados
| Estado | Significado |
|---|---|
| `STEP_READY` | La hoja está lista o la respuesta no tiene defectos |
| `STEP_ACCEPTED`, `GROUP_CLOSED` | El Analista decidió continuar |
| `STEP_REOPENED` | Se descartó desde ese paso |
| `RETURN_TO_WORKER` | La respuesta tiene defectos; `problems` los lista todos |
| `WAITING` | Falta un paso, un cierre o una decisión |
| `BLOCKED_SCOPE` | Negocio sin resolver, fuentes de otro negocio o sin dueño, secreto, dato personal o caso incompleto |
| `ANALYSIS_READY` | Los tres grupos están cerrados. No significa que Programación pueda empezar: eso lo dice cada parte |

## Nombres que llegan resueltos
La skill no conoce negocios ni perfiles por su nombre.

- `business_scope` trae los negocios habilitados y los prefijos de sus fuentes. Con eso detecta una mezcla.
- Los especialistas se piden por responsabilidad: `DATA_ANALYSIS` o `SECURITY_ANALYSIS`. `resolved_profile` dice quién respondió.
- Si la autoridad es nueva (`NEW`), un requisito sin regla ni decisión estable necesita un bloqueo visible: es una propuesta.

## Límites conocidos
- La mezcla se detecta con los prefijos recibidos. Si falta un negocio en `business_scope`, una fuente suya se rechaza por no tener dueño, salvo código y contexto.
- Comprueba que una cita existe, no que se haya entendido bien. Eso lo revisa el juez.
- Un choque se detecta si el Analista escribió la situación de ambas reglas con las mismas palabras clave.
- El mapa de código sigue importaciones, llamadas a la base de datos y SQL escrito. Declara lo que se arma en tiempo de ejecución.
- La huella de cada paso detecta cambios accidentales. No es una firma ni acredita quién decidió.
- El paquete usa los nombres de los contratos existentes, pero todavía no fue recibido por PG-01.

## Effect contract
`INFORMATION_ONLY`. No tiene operación de escritura.
