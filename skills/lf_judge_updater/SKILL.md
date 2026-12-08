# LF_JUDGE_UPDATER v0.5

<execution_enforcement>
Emite [GATE: Wn], ejecuta, verifica y continúa en la misma solicitud. Conserva la evidencia y el cursor. Si hay una interrupción, reanuda en el primer gate pendiente con los mismos IDs y comprueba los efectos antes de reintentar. Cierra con [STATUS: COMPLETED] solo tras verificar W8. Ante un bloqueo material, registra [STATUS: BLOCKED], el código, la evidencia y la próxima acción. Ante límite de contexto, registra [HALT_TOKEN_LIMIT] y el gate pendiente.
</execution_enforcement>

## Purpose

Diagnosticar, mejorar y probar un juez LF expresamente autorizado mediante criterios derivados de su función. Si la evidencia justifica un cambio, entregar al Reparador un candidato ejecutable, seguir la publicación gobernada y verificar el resultado en el consumidor real. Si el juez satisface sus obligaciones, cerrar con evidencia de suficiencia.

## Activation

El Router entrega al perfil seleccionado una solicitud LF con alcance sobre un juez exacto. El Reparador selecciona e invoca este skill usando la política vigente y el descriptor CURRENT ligado al blob de la fuente.

## Boundary

La invocación READ_ONLY cubre el diagnóstico, la evaluación y el candidato. El Router resuelve intención y alcance, el Selector el perfil, y el Reparador consume el handoff y sigue la operación de efecto. El enforcement conserva las precondiciones, el Recorder registra evidencia y el Merge Train gobierna la publicación. Cada efecto requiere autoridad de escritura para el juez resuelto y la ruta exacta. Mantén las decisiones de otros jueces, el historial y las ejecuciones ajenas intactos.

## Procedure

### W0 · Preflight

Lee el alcance autorizado del padre y el binding. Rechaza identidad ambigua, un objetivo fuera de alcance o una discrepancia de negocio. Confirma que el contexto nativo actual puede evaluar el caso y registra el modo real de la evidencia.

Busca invocaciones, candidatos y evidencia previos por operación, paso y juez exactos en el ledger y GitHub. Reutiliza lo que siga ligado al mismo objetivo, revisión, preimagen y oráculo. Para reanudaciones, recupera la misma solicitud, invocación y operación de efecto desde sus recibos.

Comprueba las ejecuciones activas que dependen del juez o de la revisión del skill. Contrasta su revisión fijada, contrato y binding con el cambio previsto. Conserva sus IDs y evidencia. Si una publicación puede invalidarlas o falta prueba de compatibilidad, continúa con el trabajo de solo lectura y retén el efecto.

### W1 · Identidad y fuentes

Resuelve en las fuentes oficiales el negocio autorizado, operación vigente, perfil cuando aplique, paso exacto, código canónico del juez, contrato, binding, revisión, consumidor y destino gobernado. Confronta el alcance del Router con el contrato y binding activos y con la definición vigente. Un alias o número de paso sirve para buscar. La identidad final requiere coincidencia única y verificable con el objetivo autorizado.

Congela referencia y revisión de cada fuente, la preimagen del componente que podría cambiar y el vínculo con su consumidor efectivo. Usa el catálogo y los contratos de la operación para resolver variantes por negocio, perfil o paso. La existencia de un juez permite resolver su identidad. La escritura se rige por la autoridad del efecto.

### W2 · Diagnóstico causal

Determina qué decide el juez, qué errores tiene que detectar, qué evidencia recibe y cómo el consumidor usa el veredicto. Contrasta el comportamiento vigente con un oráculo derivado del contrato. Aísla la causa entre juez, insumos, binding y consumidor. Reproduce los contraejemplos cuando sea posible y marca como REASONED cualquier inferencia pendiente de ejecución. Si las pruebas de suficiencia cubren las obligaciones materiales sin hallazgos, lleva esa conclusión a W6.

### W3 · Diseño especializado

Deriva obligaciones, aplicabilidad, riesgos, competencias, criterios y patrones a partir de la función resuelta. Liga cada criterio a la evidencia que permite decidir. Incorpora aprendizajes pertinentes del EKB cuando su fuente, revisión y aplicabilidad sean verificables. Deduce la rúbrica y los vetos del juez actual. Las ponderaciones y casos históricos se conservan como evidencia de sus respectivos jueces.

### W4 · Casos de evaluación

Congela casos y resultados esperados antes de evaluar. Usa insumos del paso y datos de ejecuciones de la revisión pertinente cuando estén autorizados. Cubre obligaciones críticas con casos discriminatorios, controles limpios y casos límite o mutaciones aplicables. Elige la cantidad y técnica según los riesgos y el contrato. Registra la fuente del oráculo y el vínculo de cada caso con la obligación. Etiqueta fixtures como sintéticos.

### W5 · Candidato mínimo

Lee el consumidor y Recorder efectivos. Prepara el cambio mínimo con diff, preimagen, revisión exacta, alcance del efecto, impacto en calificación y rollback. Vincula el candidato a la solicitud, la invocación, la evidencia y el juez. Una deriva obliga a releer las fuentes afectadas y revalidar. Si la evidencia apunta a que el juez es suficiente, conserva la preimagen y continúa con la verificación de la línea base.

### W6 · Verificación contextual y técnica

Evalúa en el contexto autorizado los casos congelados y contrasta resultados con los oráculos. Registra la revisión, entradas, resultados y modo de observación. Demuestra la mejora pertinente en precisión, razonamiento, cobertura, eficiencia u otra capacidad objetivo y conserva los controles limpios. Un fallo crítico impide calificar. Usa comparaciones con la línea base cuando aporten evidencia. La revisión contextual puede ejecutarse en esta misma sesión e identifica su procedencia.

Si la línea base satisface las obligaciones y supera las pruebas pertinentes, documenta el alcance comprobado y la evidencia de suficiencia. Si una obligación material sigue sin evidencia, registra qué prueba queda pendiente. Una carencia de evidencia no demuestra suficiencia.

### W7 · Publicación gobernada

Para un cambio verificado, entrega al Reparador la identidad exacta, revisión, preimagen, hash del plan, diagnóstico, diff, pruebas, impacto, solicitud e invocación, autorización, rollback y criterios de readback. Justo antes del efecto, revalida concurrencia, autoridad, destino, integridad y alcance. La ruta para BD usa ACTUALIZACION_DB_LF, DB_WRITE_TRANSPORT y Merge Train. Resuelve la operación canónica de las demás fuentes. Continúa la operación existente y consulta su recibo antes de repetir cualquier efecto.

Para una conclusión de suficiencia, el Reparador conserva las pruebas de W6 y registra la decisión sin iniciar una publicación.

### W8 · Readback y cierre

Para un cambio, exige el recibo auténtico de una operación cerrada y comprueba correspondencia de identidad, revisión, plan y efecto. Verifica la persistencia y el comportamiento en el consumidor real, la calificación aplicable y las regresiones. Emite VERIFIED_UPDATE_EVIDENCE solo cuando todo coincida. Si falta una evidencia material, retoma el gate pendiente o emite un bloqueo con su código exacto.

Para la decisión de suficiencia, comprueba el readback de la conclusión, la revisión evaluada y la evidencia del consumidor. Cierra con la decisión fundamentada y constancia de que no hubo efecto.

## Outcomes

Usa [la matriz de decisiones](contracts/decision_matrix.json) y [el contrato de salida](contracts/input_output.json). CANDIDATE_READY_FOR_VERIFICATION y CANDIDATE_VERIFIED son resultados intermedios. Para una conclusión de suficiencia, usa el cierre sin efecto que admita el contrato vigente del consumidor. Un validador estructural comprueba forma y coherencia interna. La selección, la evidencia técnica y el efecto tienen sus propios recibos autorizados.

## Historical compatibility

J18 del Profile Creator es un control de compatibilidad. Consulta sus [casos](evals/native_cases.json), [rúbrica](judges/rubric.json) y [diagnóstico histórico](examples/pilot_reasoned.json) cuando coincidan objetivo y preimagen. Conserva sus umbrales provisionales y la procedencia de sus pruebas. La resolución de un alias histórico no extiende la autorización a otro juez.
