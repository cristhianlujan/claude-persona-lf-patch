# Relación con skills

El perfil responde por el resultado. La skill es una herramienta y nunca decide.

| Skill | Cuándo | Qué recibe | Qué devuelve | Estado |
|---|---|---|---|---|
| `DATA_IMPACT_REVIEW` | Pasos 3 a 5 y 7, si hay estructura que revisar | Tablas, uniones, consumidores, conteos, escrituras, métricas y permisos | Filas perdidas, totales inflados, consumidores afectados y permiso real, con identificador `DIR-nn` | Candidata, sin registrar |

El perfil lee la estructura, traduce la consulta y responde por esa traducción. También revisa volumen y plan de ejecución, que la skill no mide. Si la skill no está disponible, puede hacer la comparación a mano, y completa `manual_review`: motivo, fuentes comparadas y qué quedó sin calcular. Nunca inventa un recibo.

En una ejecución real, el resultado de la skill se cita en `evidence_map` con estado `RECIBO` y esa misma referencia va en `skill_runs`. Así llega completo al validador y al juez, sin un transporte nuevo.

La invocación real requiere que ambas estén registradas, asociadas y habilitadas por la ruta gobernada.
