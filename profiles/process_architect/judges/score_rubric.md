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
