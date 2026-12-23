# Relación con skills y especialistas

El perfil responde por el resultado. La skill es una herramienta y nunca decide.

| Recurso | Cuándo | Qué recibe | Qué devuelve |
|---|---|---|---|
| Skill `PROGRAMMING_ANALYSIS_STEPS` | En cada paso, una llamada a la vez | Caso, registro y respuesta del paso | Hoja, defectos y, al final, el recibo |
| Responsabilidad `DATA_ANALYSIS` | A2 declara datos, métricas o dinero | Pedido y pregunta concreta | Hallazgos con su bloqueo |
| Responsabilidad `SECURITY_ANALYSIS` | A2 declara acceso, datos personales, secretos o entradas públicas | Pedido y pregunta concreta | Hallazgos con su bloqueo |

Mientras un especialista responde, el análisis queda detenido en el mismo paso, con su registro. Un especialista que no respondió se declara como desconocido y bloquea la parte que dependía de él.

## Quién cumple cada responsabilidad
El código del perfil no se escribe en este paquete. Se resuelve al ejecutar con los registros vigentes y se guarda en `resolved_profile`. Cambiar o agregar un especialista no obliga a editar este perfil.

**Pendiente:** el registro que relaciona responsabilidad y perfil lo define la corrección de nombres fijos. Hasta entonces, quien prepara el caso indica el perfil que respondió y su recibo.

En una ejecución real, el recibo de la skill va en `evidence_map` con estado `RECIBO` y esa misma referencia en `skill_runs`. Nunca se inventa un recibo.
