# Calidad profesional · comparación v1

Uso aislado desde la raíz con Python 3. El comparador local conserva los veredictos históricos. La migración candidata aplica a nuevos juicios.

```sh
python3 -I sandbox/lf_contract_gate_test/transversal_assets/reference_quality/compare.py
python3 -I sandbox/lf_contract_gate_test/transversal_assets/reference_quality/test_compare.py
```

## Contrato

`compare(pack, case, record, source: bytes)` recibe datos de confianza versionados en el repositorio. El paquete fija tipo, versión, ruta y SHA-256 de una fuente JSON. Cada caso fija ejecución, entrada literal, citas y destino, campos materiales, expectativas (expresión regular o conjunto exacto de filas) y patrones de error. Usar expresiones revisadas. Los informes conservan el texto JSONB de execute_profile, SHA-256 y alcance de report_output y el resultado y referencia de semantic_judge. Reproducir desde public.lf_operation_execution_steps por execution_id y step_id. Verificar el hash de profile_output::text en UTF-8. La referencia histórica agregada procede del blob 8d9cd35c138e8ed0d67e64f008c6ec8180bf81f8 de main. El pin del perfil identifica el mandato. La referencia posterior sirve para evaluación retrospectiva.

Devuelve score, counts [aciertos,total], findings con dominio, código y corrección y verdict. El paquete por tipo declara mandatory.collections y mandatory.expected para todos sus casos. En process_map son obligatorias las listas no vacías de nodos, transiciones y decisiones y la coincidencia exacta del mapa con las 16 filas de referencia. Cualquier incumplimiento obligatorio produce FAIL y 0/100 sin promediar. blockers enumera las causas y counts conserva el diagnóstico. Solo en ausencia de bloqueos se ponderan los cuatro criterios al 25 %. La presencia de nodos y decisiones no acredita su corrección semántica. Un vínculo inválido anula la nota. G05 primero. Solo con judgment=true y conformidad determinista se consulta el resultado existente para el mismo candidato y alcance. Sin recibo compatible se devuelve fallo. Ninguna llamada externa. La salida de consola es informativa.

## Readback del piloto

| Caso | Citas | Campos | Esperado | Errores descartados | Nota |
|---|---|---|---|---|---|
| 1EAA3F0D | 3/3 | 7/10 | 7/8 | 5/5 | FAIL 0 |
| F79FFA03 | 5/5 | 7/10 | 9/10 | 5/5 | FAIL 0 |

Ambos explican el flujo pero dejan vacíos nodes, decisions y transitions. La completitud mide presencia y la exactitud contrasta las 16 filas [código, origen, destino] de la fuente, todas ausentes. Son criterios del mapa solicitado, sin cambiar el esquema operativo. Mantener el carácter candidato y acreditar el responsable antes de promover. El primer caso debe reconocer que falta pantalla. El segundo distingue 34 reglas vigentes y 9 candidatas, y la obligatoriedad variable por contexto. Cobertura de citas mide enlaces explícitos. Los patrones solo detectan errores enumerados y pueden omitir paráfrasis. El puntaje de casos con distinto alcance no establece un ranking.

## Hallazgo para Frente 07 y semantic_judge

En ambas ejecuciones, output_validate y semantic_judge registraron server_validated en assertions_checked. El resultado del juez conservado en reports.json trae blocking_codes vacío y PASS_REVIEWED_CURRENT_CONTEXT para una devolución RETURN_TO_ORCHESTRATOR. El relato menciona 16 transiciones pero no entrega el mapa. El paso aceptó esa devolución sin exigir la cobertura estructural solicitada. La ponderación inicial del piloto también diluyó el defecto. Para el juez existente, tratar la falta de componentes obligatorios como bloqueo previo al juicio y devolver los campos pendientes al productor. En validate_pack.py la rama distinta de READY_FOR_REVIEW retorna antes de validate_graph. Esto admite una devolución válida sin demostrar que el flujo se entregó.

## Paso 70 · API del juez existente

lf_profile_execution_trust_validation_v2(execution_id, semantic_judge, evidence_payload) consulta el último valor REAL y vigente de plataforma.config_global en NUCLEO con clave DELIVERABLE_REQUIRED:<target_code>. El perfil registrado determina el tipo de salida. El contrato JSON de process_map v2 declara collections con rutas separadas por puntos. La migración proyecta los obligatorios por tipo del caso. El paso 70 verifica campos con contenido, identificadores únicos, inicio y fin, referencias de origen y destino, alcance desde el inicio y camino hasta un final. UNION elimina ciclos repetidos. Cada nodo DECISION requiere un registro, regla, dos destinos distintos como mínimo y salida por defecto existente. Los códigos graph.nodes, graph.transitions, graph.connectivity y graph.decisions identifican el defecto.

La configuración references se selecciona por el identificador del asunto en el mandato autorizado de input_validate. Para UPLOAD_BATCH, graph.reference_edges compara el multiconjunto de pares [origen, destino] con las 16 aristas del readback. Una arista duplicada no sustituye otra. Los códigos TR_LOAD son de la fuente. El contrato de salida expone from y to. Los demás procesos reciben la comprobación estructural sin exigirles 16 transiciones. Una solicitud que no mencione el identificador configurado queda sin comparación específica. La prueba 15/16 retira TR_LOAD_CANCEL_UPLOADED, conservando conectividad y decisiones. El control positivo 16/16 usa la topología histórica con metadatos sintéticos de prueba. El control usa profile_output persistido en execute_profile, nunca listas aportadas por el revisor. Por cada colección ausente, vacía o con elementos sin objeto útil devuelve DELIVERABLE_REQUIRED:<ruta> en details.hard_fails, valid=false y acción de corrección. El verificador existente bloquea el PASS. Se conservan las demás comprobaciones del paso y el juez del mismo contexto.

**Cuando el perfil declara que no puede entregar.** Las colecciones se exigen a la entrega completa. El dato único `DELIVERABLE_NOT_DUE` (NUCLEO, `{"version", "when": "<jsonpath>"}`) reconoce, en cualquier perfil, las salidas que lo declaran en `status`, `self_verdict` o `pipeline_action`: devuelta al orquestador, bloqueada, falta información o evidencia, no aplica. Esas salidas las valida el esquema del perfil en el paso 60 y la ejecución termina en 11 de 11 con ese resultado. `verdict` no cuenta, porque es el dictamen sobre la entrega de otro. Un perfil nuevo que use esos estados no configura nada.

**Si el paso 70 rechaza.** `BLOCK_PROFILE_NATIVE_SEMANTIC_JUDGE_NOT_PASS` trae `details.hard_fails`, por ejemplo `DELIVERABLE_REQUIRED:deliverable_created.acceptance_criteria`, y el log de la corrida lo imprime. Al cerrar con decisiones pendientes, `unresolved_payload.missing_fields` lleva la lista al orquestador, esté en la raíz, en `deliverable_created` o como `missing_inputs`. Si el perfil no declara un tipo de salida propio, la devolución es `PROFILE_MISSING_INPUT`. Prueba: deliverable_not_due_pg17.sql.

Alta y sucesión mediante nueva versión de configuración con valid_from posterior. Retiro mediante contrato vacío sin type por Train. Sin contrato se conserva el comportamiento anterior. Reversión completa mediante restauración de la definición previa y retiro del dato. Prueba transaccional en profile_judge_pg17.sql con los dos JSONB históricos verificados por hash y examples/good_output.json de Procesos. Se usa el recibo de prueba ya existente con cada hash, sin ejecutar modelos ni reabrir operaciones.

## Revisar la salida de otra ejecución

Calidad revisa con el juez existente del Harness, en el mismo contexto. No se exige un juez independiente. La protección contra evidencia fabricada (GOV-037) se mantiene: el servidor lee la ejecución revisada y no acepta huellas ni veredictos que solo declare el entregable.

| Paso | Qué hacer |
|---|---|
| Pedido | Nombrar en el texto literal o en el alcance el identificador completo de cada ejecución revisada, por ejemplo `EXEC-PROFILE-GATE2-…`. |
| Servidor | `lf_profile_native_bridge_prepare_v1` devuelve `reviewed_execution_evidence` con las huellas y los veredictos de los pasos 50, 60 y 70. Solo incluye ejecuciones de perfil `COMPLETED` y no copia su contenido. |
| Revisión | Citar los pasos como fuente. El validador los resuelve contra lo que leyó el servidor. |

Si la ejecución no aparece, no terminó, no es de un perfil o no fue nombrada. Un entregable sin juez registrado sigue bloqueado. La nota de Calidad no cambia por esta lectura: los demás motivos de devolución se conservan.

## Ciclo y aprendizaje

Proponer datos por tipo, fijar fuente, ejecutar pruebas, revisar y versionar por PR. Conservar históricos y retirar de la selección al sustituir. Reversión por retirada del paquete. Sin espera ni promoción automática. La prueba quote reutiliza el contrato sin cambios de código.

EKB pendiente por ESCRITURA_BASE_CONOCIMIENTO_LF y PRE_EKB_GATE con deduplicación y readback vía Train. Evidencia en reports.json y cases.json de ambas ejecuciones.

- Error de evaluación propuesto PROFILE-MAP-EMPTY. Inferir cobertura por PASS oculta 0/16 filas al aceptar relato sin contraste estructurado. Comparar filas contra fuente y volver a medir tras corregir.
- Práctica PROFILE-QUALITY-BOUND. Para evitar mezclar mandatos, fijar entrada, alcance, fuente y candidato. Repetir la prueba de integridad y comprobar nota nula ante deriva.

## UI Architect · entrega focalizada

El perfil compartido recibe una tarea de interfaz por negocio. Para una decisión focalizada o una especificación de producción, el paso 50 entrega `deliverable_created.component_tree` y `deliverable_created.states`. Cada fila de estado identifica un componente del árbol mediante `component_id`. El esquema comprueba la forma. En la revisión se contrasta la relación, el texto y las acciones con las fuentes del pedido. Si faltan insumos esenciales, conservar el retorno por insumos y distinguirlo de una especificación.

Tras G05 y el paso 60, aplicar el juicio existente en el mismo contexto con las huellas del candidato y del alcance. Para una entrada exclusiva por Router, registrar `NOT_TESTED`, `not_applicable` y `applicability=ROUTER_ONLY` en los campos correspondientes. Verificar el paso 70 y el recibo terminal. Ante cancelación del transporte, releer el último paso y retomar su contrato con el mismo ID cuando la cola lo permita. No abrir otro BEGIN.

## Gobierno de diseño y reparación · candidato del lote 1

Aplica al diseñar cambios y al revisar una especificación sistémica. Se conservan el contrato V0.6,
los pines anteriores y el juicio del paso 70 en el mismo contexto. Sin promoción ni autoridad de efecto.

1. Reconstruir el primer incumplimiento, la causa y el control que dejó pasar el defecto.
   Consultar EKB por familia, contrato y frontera. En una recurrencia explicar qué dejó sin cubrir
   la reparación anterior. Registrar la evidencia o declarar que falta.
2. En el Reparador usar el catálogo dinámico y la cápsula de SKILL.md. Justificar dimensiones
   descartadas en omission_discovery y contrastar objeciones en challenger_review. Explicar en alternatives la prevención, alcance, costo,
   reutilización, reversibilidad e idempotencia. Descartar alternativas inseguras antes de comparar
   las viables por prevención, crecimiento compatible, riesgo y costo medido. Si una incertidumbre
   puede invertir el resultado, usar NEEDS_MORE_EVIDENCE sin selección definitiva.
3. En SYSTEMIC_REPAIR_SPEC cada alternativa descartada lleva una razón y evidencia. La elegida
   comparte al menos una referencia con el control y una con el cambio. Planificar casos distintos
   de reproducción, transferencia y control negativo con oráculos observables.
4. En el consumidor de construcción, entregar por referencia en trusted_evidence los soportes de
   alternativas, descartes, dimensiones, objeciones, causa, historial, control y cambio. Cada
   REQUIRED_CHANGE comparte evidencia con al menos un elemento de implementation_delta. El emisor competente resuelve las
   referencias en la ejecución y revisión fijadas. Ante REPAIR_EVIDENCE_REQUIRED resolver los
   faltantes del informe y volver a preparar el mismo juicio. Nunca fabricar referencias comunes.
5. G05 comprueba coherencia y referencias. El juez existente contrasta que las opciones sean
   materialmente distintas, que la evidencia discrimine causas y que el control prevenga la
   recurrencia. Exigir en acceptance_criteria responsable, exposición, ventana y lectura posterior.
   El diseño permanece SPECIFIED hasta acreditar el efecto. D07 puede recuperar un paso sin
   demostrar prevención. No inferir causalidad de un hash distinto.

| Caso | Evidencia discriminante | Resultado exigido |
|---|---|---|
| SQL lento | Planes con datos equivalentes, tiempos de cola y ejecución | Preferir la mejora reproducible de menor costo total |
| Contrato incompatible | Productor, consumidor previo y revisión sucesora | Bloquear activación hasta probar compatibilidad o transición |
| Secuencia defectuosa | Hija terminal y recibo de continuidad del padre | Localizar quién debía consumirlo y comprobar reanudación única |
| Incertidumbre | Faltan medidas que podrían invertir la elección | Devolver la evidencia pendiente |
| Alivio temporal | La misma falla reaparece al reintentar | Rechazar la mitigación como cierre causal |
| Recurrencia | Receta anterior y segundo camino de fallo | Probar ambos caminos, variante y control negativo |

Ensayo aislado desde la raíz con el pack, el gate de terminalidad y el consumidor de construcción.
La batería mecánica no sustituye los seis dictámenes de comportamiento.

```sh
D=profiles/systemic_root_cause_repair_lf
python3 "$D/validators/validate_pack.py" "$D"
python3 "$D/evals/v07r1_terminality_gate_cases.py"
python3 sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/test_sandbox_native_judge_consumer_v1.py
```
