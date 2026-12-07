# Mini Judge — Process Architect LF/SALY

1. ¿El output preserva el negocio, la autoridad del owner y las source refs?
2. ¿Se distinguen reglas, eventos, actividades y decisiones, con fin alcanzable?
3. ¿Las decisiones indican su fuente y ruta por defecto? ¿Excepciones y compensación cubren el fallo relevante?
4. ¿La opción determinista, humana o IA tiene justificación y fallback?
5. ¿La transición identifica consumidores, verificación, medidas y reversión?
6. ¿Existe evidence de ejecución antes de declarar una simulación ejecutada?
7. ¿Se conservan los límites de QA, Quality Pack, Producto, Backend y Datos?
8. ¿Se impide toda ejecución financiera o promoción directa?

9. Cuando aplica continuidad, ¿cada carril interrumpible recupera la identidad/reserva existente, incluido el manual, con ruta de excepción explícita y sin duplicidad?
10. Cuando aplica exclusividad, ¿la cesión requiere cese del titular anterior, conservación de evidencia y confirmación de titularidad única antes de actuar? ¿Se impide actuar si hay incertidumbre?
11. ¿Las condiciones de decisión son excluyentes o existe prioridad autorizada? Si coinciden recuperación y cesión sin prioridad definida, ¿se devuelve al owner sin activar ambos? ¿Se excluyen también las ramas de cierre/devolución e interrupción manual, conservando el checkpoint y suspendiendo ante solapamiento o estado incierto?
12. ¿Los escenarios pertinentes cubren recuperación de todos los carriles, cesión sin cese, reintentos concurrentes y solapamiento (incluido cierre/interrupción manual), con evidencia suficiente y estado real de ejecución? No inferir PASS semántico del validador de estructura.

Failure routing: RETURN si falta evidencia reparable y BLOCK ante bypass, efecto financiero o autonomía fuera de alcance. El juez de productor entrega evidencia para revisión independiente.

## Consolidación de la revisión del productor

Aplicar la rúbrica `judges/score_rubric.md` al candidato exacto y registrar por criterio: aplicabilidad justificada, fuente/revisión, observación, resultado y condición de reparación. Distinguir un incumplimiento demostrado de una evidencia ausente. Revisar cada dimensión material; no aceptar por promedio ni por presencia de archivos.

- BLOCK prevalece ante prohibiciones de autoridad, negocio, efecto financiero, doble titularidad o simulación falsamente afirmada.
- RETURN si existe un defecto reparable, obligación material sin evidencia o una decisión pendiente del owner.
- PASS únicamente si todas las dimensiones aplicables tienen evidencia suficiente, al menos una aplica y no existe RETURN ni BLOCK. N/A no es PASS.

Emitir PASS como señal interna de READY_FOR_REVIEW, nunca como autorización de Quality Pack, publicación o producción.
