# PG08 — consulta nativa de observabilidad (candidato sin efectos)

## Origen y alcance

Reutiliza la decisión de #2531 (`20261013230106_lf_pase_f09_x15_closure_v1.sql`):
`pg_stat_statements` da conteos y tiempos acumulados por consulta, no por paso
ni por ejecución. F09-015 conserva por separado sus recibos de etapas de Train.
No sustituye ningún recibo ni productor. No añade tablas, permisos, extensiones,
controles, workflows, escritor ni configuración. No recomienda optimizar otro
frente PG ni altera Router.

## Uso

Ejecutar el único SELECT de [pg08_query_observability.sql](pg08_query_observability.sql)
en sesión autorizada read-only, sobre PostgreSQL 17 con las vistas existentes
`extensions.pg_stat_statements` y `extensions.pg_stat_statements_info`.
No habilitar la extensión ni elevar permisos si falta. No almacenar la observación
en el repositorio público: el consumo es temporal, por referencia autorizada y
según retención existente; los fixtures y ejemplos son sintéticos.
No emitir texto SQL/roles de consultas observadas.

La respuesta captura el estado acumulado visible y metadatos de reset/evicción,
tracking, tamaño de bloque, cobertura, primeras diez identidades por tres
métricas (tiempo total, llamadas, bloques temporales escritos), y sus tiempos
medios ponderados/ máximos. La identidad es `(queryid,toplevel)` dentro de la
base actual: se agregan roles para evitar duplicar el ranking; no se emiten roles.
El queryid, llamadas, bloques temporales y dealloc son strings decimales para evitar pérdida de precisión al transportar JSON (los cálculos se hacen numéricamente). Las filas sin
identidad se conservan en cobertura pero no en ranking. El ranking omite ceros
para la métrica evaluada; por tanto puede tener menos de diez filas.

La vista completa incluye candidatos de toda la base. El filtro adicional
`lf_name_hint` es indicio **lexical** en el texto normalizado visible, no
clasificación autorizada ni atribución a una ejecución. Una consulta que oculta
llamadas internas o menciona LF incidentalmente puede no clasificarse o hacerlo
falsamente. No excluye nada del ranking global ni muestra el texto.

Es una sola lectura materializada de las entradas nativas; no es un
snapshot MVCC exacto de estadísticas cambiantes. No se infiere p95/p99, duración
de plan, ni costo de I/O si tracking está apagado. El máximo puede tener otro
intervalo de estadísticas que la suma (conservar los tiempos min/max). Deltas
de muestras con reset, evicción, cambio de cobertura/identidad/ventana o
retroceso de contadores no son comparables sin evidencia adicional.
No calcula deltas ni afirma atribución por ejecución. Un ranking de coste
acumulado es un candidato de investigación, no una causa probada.

## Calificación pendiente exact-head

El runner PG17 existente invoca la prueba `pg08_query_observability_pg17.py`
sobre una base desechable con las columnas nativas proyectadas y casos sintéticos.
Ejecuta el SELECT exacto dentro de una transacción de solo lectura. Tres lecturas
separadas de referencia (una por eje) se contrastan con una sola lectura
consolidada; el alcance LF adicional conserva el ranking global. La comparación
mide **3 a 1 llamadas de observación**, no reducción de tiempo productivo.
Casos: agregación entre roles, separación top-level y nested, media ponderada,
empates y límites, ceros, claves nulas, overflow bigint, identificador decimal,
no fuga SQL/roles, metadatos presentes o faltantes, vacío, y read-only.
No se afirma que el fixture proyectado ejecute la extensión nativa real;
la consulta también se comprueba por lectura autorizada en la vista nativa.
Resultado PG17, PASE y juez se registran por sus recibos exact-head, no aquí.

## Recuperación del carrier (sin cambio de alcance)

El job 163095282995 del primer evento de este PR terminó
`NATIVE_STEP_CONFIG_INVALID` en `prepare_steps`, antes de admisión.
La fuente vigente del runner admite hasta cuatro criterios, cada uno de 1 a
100 caracteres. Los cuatro criterios originales se condensan sin eliminar
las obligaciones anteriores, con estas longitudes comprobadas:

- PG17: three baseline ranks match one read; role dedup, nested, weighted mean, ties and bounds. (94)
- PG17: null/zero/overflow, decimal IDs/counters, empty/missing metadata, read-only; hide text/roles. (99)
- Reset/dealloc and LF lexical limits; full ranking, no reset, attribution or percentile claims. (94)
- Exact-head PASE/PG17; draft/no effects, migration, Router, workflow, new control or grants. (91)

La evidencia se sigue evaluando contra los 13 dominios de la prueba, no se
transfiere juicio histórico ni se modifica el receptor.

Primer evento preservado como evidencia histórica, no como pase nuevo:
PASE run 52699527962/job 163095281492 SUCCESS, head
5e623f537e5cbdda86e055a4e911645d826e6da5, PG17.12:
`PG08_QUERY_OBSERVABILITY_PG17_PASS 13/13 baseline_reads=3 candidate_reads=1 role_dedup=true stats_projected=true read_only=true`.
Autopruebas Núcleo 17/17, mutación negativa detectada, 17/17 tras rollback.
El carrier revisado debe repetir PASE en el nuevo SHA y emitir su juicio real.
