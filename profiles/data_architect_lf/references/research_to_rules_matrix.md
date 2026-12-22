# De la evidencia a las obligaciones

| Fuente | Aprendizaje | Obligación en el perfil |
|---|---|---|
| `v_ejemplo_error_carga`, 22 dic 2026 | Devuelve 0 filas con 325 errores registrados, porque ninguno tiene carga | Preguntar qué filas quedan fuera y si el uso coincide con el propósito |
| `errores_ejemplo.occurred_at` | 71 de 325 errores cambian de día entre UTC y Lima | Fijar la zona horaria antes de agrupar |
| `cargas_ejemplo` y sus tablas hijas | Unir una carga con sus errores repite `total_records` | Escribir qué es una fila antes de sumar |
| `equipos_ejemplo` | El último uso admite vacío y la base de datos no limita el vencimiento | Revisar vacíos y condiciones, no solo nombres de columnas |
| Columnas de `lf_ops` | Ninguna guarda la fecha de cambio de contraseña | Comprobar que el dato de cada opción exista |
| Eventos de Portal de ejemplo | No registran si se pidió código | Decir si el efecto de una decisión se podrá medir |
| `ekb://SQL-006` | Una condición nueva invalidó historial anterior | Contar filas actuales y definir el corte |
| `ekb://ARC-011` | Un consumidor quedó con una versión anterior | Buscar consumidores y su versión |
| `ekb://RLS-001`, `ekb://SQL-004`, `ekb://SQL-015`, `ekb://RTE-005` | El permiso aparente no coincidía con el real | Sumar esquema, permiso, dueño y reglas por fila |
| `ekb://PROGRAMMING-E2E-DUPLICATE-ATTEMPT-CONCURRENCY-001` | Comprobar antes de insertar no evitó duplicados | Exigir una garantía de la base de datos |
