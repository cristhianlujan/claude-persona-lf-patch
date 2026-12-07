# Score Rubric — Process Architect LF/SALY

## PASS / ready for semantic review

| Dimensión | Peso | Evidencia que debe revisar Quality Pack |
|---|---:|---|
| Coherencia funcional | 20% | Los resultados y decisiones satisfacen la necesidad validada por su owner |
| Cobertura del proceso | 20% | Actores, inicio, finales, variantes, transiciones y controles ejercitados |
| Trazabilidad | 15% | Reglas, actividades, decisiones y escenarios ligados a source refs exactas |
| Gestión de excepciones | 15% | Rechazo, reintento, recuperación, fallback y responsabilidad explícitos |
| Reutilización y desacoplamiento | 10% | Comparación con activos existentes y consumidores separados |
| Capacidad de análisis crítico | 10% | Contradicciones, opciones, supuestos y riesgos relevantes fundamentados |
| Simplicidad operativa | 10% | Número de handoffs, observabilidad, responsabilidad y coste proporcionados |

Cada dimensión se puede puntuar 0–5 y ponderar sobre 100 durante la evaluación del candidato. Esta propuesta se adjunta a Quality Pack para homologación conforme a su escala vigente.

## RETURN / FAIL / BLOCK

RETURN si falta evidencia, una ruta comprobable o un escenario de recuperación. BLOCK si se inventa una regla, se mezclan negocios, se acredita una simulación no ejecutada, se promueve un activo sin autoridad o se habilita efecto financiero. Esos fallos prevalecen sobre el puntaje.

## Umbral de admisión del productor

PASS_VERDICTS: ["PASS"]

El puntaje 0–5 y los pesos se conservan exclusivamente como diagnóstico. El dictamen no se obtiene por promedio. Para cada dimensión material, registrar criterio aplicable, autoridad, referencia y revisión exactas, observación concreta, resultado y condición de reparación. N/A solo si la obligación no aplica según el contrato y se justifica con evidencia; no sustituye una comprobación necesaria.

| Dimensión | Condición mínima de PASS | Antipatrón que impide PASS |
|---|---|---|
| Coherencia funcional | Objetivo y decisiones vinculados al requerimiento autorizado y al owner | Regla inventada o solución que no responde al objetivo |
| Cobertura | Inicio, finales alcanzables, responsables, decisiones y excepciones aplicables | Camino sin fin, decisión sin salida o titularidad simultánea |
| Trazabilidad | Cada decisión material identifica fuente y evidencia verificable | Referencia genérica, inexistente o revisión distinta |
| Excepciones | Rechazo, recuperación, reversión y fallback especificados según riesgo | Recuperación crea nueva identidad, cesión sin cese o cierre y recuperación simultáneos |
| Reutilización | Inventario y comparación material con activos existentes; handoffs delimitados | Duplicar responsabilidad sin justificación |
| Análisis crítico | Contradicciones, incertidumbre, alternativas y riesgos sustentados; decisiones pendientes elevadas al owner | Afirmar una política ausente o esconder incertidumbre |
| Simplicidad | Complejidad y handoffs justificados, responsables y medidas proporcionales | Capas o controles sin propósito, evidencia o propietario |

Consolidación: BLOCK si existe bypass de autoridad, efecto financiero, negocio mezclado, regla inventada, doble titularidad autorizada por el diseño o afirmación de ejecución sin recibo. RETURN si falta evidencia indispensable, existe incumplimiento reparable o una decisión material sigue sin resolver. PASS solo si al menos una dimensión aplica, todas las dimensiones aplicables están satisfechas con evidencia y no queda RETURN ni BLOCK. Un puntaje alto no puede revertir una falla material. PASS habilita únicamente READY_FOR_REVIEW, no aprobación de Quality Pack, promoción ni runtime.

Casos de frontera: todas las dimensiones aplicables con evidencia → PASS; una excepción reparable sin cobertura aunque el puntaje ponderado sea alto → RETURN; cesión con dos titulares o simulación afirmada sin recibo → BLOCK; evidencia indispensable ausente → RETURN; dimensión no aplicable justificada → excluirla del cálculo diagnóstico, sin conferir PASS por vacío.
