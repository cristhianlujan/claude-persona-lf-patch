# Relación con skills

El perfil responde por el resultado. La skill es una herramienta y nunca decide.

| Skill | Cuándo | Qué recibe | Qué devuelve | Estado |
|---|---|---|---|---|
| `SECURITY_ACCESS_REVIEW` | Pasos 4 y 5, si hay reglas o permisos que comparar | Lecturas con cita, condiciones, situaciones y permisos efectivos | Choques, vacíos y permisos sin respaldo, con identificador `SAR-nn` | Candidata, sin registrar |

El perfil traduce cada regla a una lectura y responde por esa traducción. También asigna gravedad y explica el efecto. Si la skill no está disponible, puede hacer la comparación a mano, y completa `manual_review`: motivo, fuentes comparadas y qué quedó sin calcular. Nunca inventa un recibo.

En una ejecución real, el resultado de la skill se cita en `evidence_map` con estado `RECIBO` y esa misma referencia va en `skill_runs`. Así llega completo al validador y al juez, sin un transporte nuevo.

La invocación real requiere que ambas estén registradas, asociadas y habilitadas por la ruta gobernada.
