# Checklist Fase 1 — pre-PR, 01/12/2026 — segunda iteración

Fuente estándar v2 SHA-256: `5e9ae7bebd4bc27960578da03be8ad9f6e6ed71512fbc6999b686f72818804c4`. A = aplica; NA LOCAL = sólo no aplica al ensayo offline, no exención del futuro publicador. LOCAL/ESTÁTICO no equivalen a PASS de CI; PARCIAL/PENDIENTE no se certifican. Responsable: ejecutor Fase 1.

## 53 comprobaciones del anexo B

| # | Requisito literal | Aplica | Estado | Evidencia / brecha |
|---:|---|---|---|---|
| 1 | Contratos versionados de entrada/salida por skill; validar salida anterior, campos obligatorios y códigos estables antes de iniciar; sin estado implícito (A1, B43). | A | PARCIAL | Contrato JSON batch 1.0, 65 tests; cadena/carga nativa pendiente. |
| 2 | Cada escritura compartida usa versión leída o un bloqueo. | A | PARCIAL | flock real 2 procesos y escritura atómica; Git CAS no ejecutado remoto. |
| 3 | Colas con `SKIP LOCKED`, lease, límite de intentos e idempotencia; clave única y reejecución recuperan estado y PR sin duplicarlos (A4, B20). | A | PARCIAL | State/branch/tarea y recuperación; no cola nueva ni prueba Train competidora. |
| 4 | El tamaño de cola, el envejecimiento y los timeouts vienen de configuración. | A | PARCIAL | GitHost exige configuración tiempos/retry; claves efectivas del host no homologadas. |
| 5 | El cierre del padre lo hace el último hijo, con bloqueo. | NA | NA LOCAL | Flujo serial, sin RUN padre/hijos. |
| 6 | Los eventos traen número de secuencia. | A | LOCAL | State.event secuencia persistente; sin RUN remoto. |
| 7 | Los datos entre pasos se pasan por copia profunda. | A | LOCAL | copy.deepcopy en normalización y freeze; test_judge_freeze_deep_copy. |
| 8 | Los bloqueos se toman en orden fijo y los reintentos usan jitter. | A | PARCIAL | Lock local y jitter de push; ensayo de frontera, no remoto. |
| 9 | Todo estado abierto tiene `EXCEPTION`/`finally` que lo cierra. | A | PARCIAL | finally guarda estado; errores exactos; RUN/lease remoto pendiente. |
| 10 | Ninguna función con efectos se usa como filtro en un `WHERE`. | A | ESTÁTICO | SQL generado llama nucleo_regla_proponer_v1 fuera de WHERE; PG17 no ejecutado. |
| 11 | El PR trae la prueba que provoca el problema y muestra la protección. | A | PARCIAL | 65 tests locales + 14 mutaciones; PASE y PG17 no ejecutados. |
| 12 | Se leyó el esquema real antes de consultar o escribir (B1). | A | PARCIAL | Columnas/constraints y funciones consultados en Supabase; readback de 41 candidatas; árbol local pendiente. |
| 13 | La migración va sola, con nombre clasificado y por el Train (B2, B3). | A | PARCIAL | 3 migraciones simuladas, una por lote; entrega final code-only; Train sin ejecutar. |
| 14 | Procedencia y calidad separadas; juicio por procedimiento separado (llamada, contexto, prompt, schema, rúbrica, casos y recibo propios), copia inmutable y hash, sin recibos retroactivos; PR, HEAD, run ID, checks y readback/conteo; no promover SALY hasta juez probado (A2, B6). | A | PARCIAL | judge_handoff.py; sin llamada nativa, recibo ni registro; no promoción; cierre PR pendiente. |
| 15 | Cada control nuevo trae una prueba negativa (B11). | A | LOCAL | 14 negativos específicos + 14/14 mutantes locales por aserción; fronteras nativas no acreditadas. |
| 16 | Se escribe por la puerta única, no directo a la tabla (B12). | A | ESTÁTICO | SQL generado usa puerta existente; ninguna ejecución de escritura. |
| 17 | Ningún umbral queda escrito en el código: se lee de `lf_global_config` (B13). | A | PARCIAL | Catálogo real por naturaleza/familia/forma; 1/2 techos del dueño; config host requerida, no homologada. |
| 18 | No se copia una relación que se puede derivar (B14). | A | ESTÁTICO | Sin tablas ni relaciones persistidas nuevas; verificar esquema final. |
| 19 | Una regla VIGENTE no queda citando una CANDIDATO (B15). | A | LOCAL | No promoción ni regla VIGENTE creada; control de relaciones real no probado. |
| 20 | El criterio nuevo se probó con reglas de pantalla, de backend y transversales (B17). | A | PENDIENTE | Cobertura de 3 lotes históricos; matriz completa pantalla/backend/transversal pendiente. |
| 21 | Toda restricción nueva tiene un origen aprobado (B19). | A | LOCAL | Alcance aprobado 07:58; no restricciones de negocio nuevas; falta revisión final. |
| 22 | El bloque se cierra con su registro en la EKB (B21). | A | PENDIENTE | EKB consultada; registro de hallazgos por ruta gobernada aún no impactado. |
| 23 | Cada prueba negativa verifica el control específico y sobrevive a su mutación (B25). | A | LOCAL | mutation_suite.py 14/14 guardias locales muertas por aserción esperada. |
| 24 | La forma de toda estructura se valida antes que su contenido (B26). | A | LOCAL | test_01_schema y test_ast_string; falta schema versionado integral de skill. |
| 25 | Un solo reloj por operación (B27). | A | PARCIAL | now() para metadata temporal; timeout monotónico; transacción PG17 no ejecutada. |
| 26 | Los mutantes cuentan solo si mueren por la aserción esperada (B28). | A | LOCAL | 14/14 mutantes; sin errores sintácticos aceptados como muerte; no campaña de integración. |
| 27 | Una función con llamadores se cambia con prueba de equivalencia y verificación antes/después (B29). | NA | NA LOCAL | No se sustituye función viva; equivalencia de generador sí se mide en 41 paquetes. |
| 28 | Lo que se registra no entra en efecto sin pasar por la promoción (B30). | A | LOCAL | CANDIDATA solamente; 0 escrituras remotas, no promoción. |
| 29 | Train libre con reserva gobernada; rama integrada sin force-push, recertificación HEAD exacto y espera por PR propio (B3, B31). | A | PARCIAL | GitHost implementa HEAD/Train propio; tests de frontera; falta reserva/competencia/admisión real. |
| 30 | El motor compartido no tiene valores ni datos de una instancia; la paridad está probada (B32). | NA | NA LOCAL | Adaptador específico SALY; no altera motor compartido ni extiende a LF. |
| 31 | Callbacks idempotentes, timeout y cola thread-safe con sentinel cuando existan hilos. (A8/A9) | NA | NA LOCAL | No hay callbacks ni hilos de consumo; dos procesos sólo para prueba de checkpoint. |
| 32 | Una consulta por llamada; ninguna secuencia se usa como prueba de escritura. (B4/B5) | A | LOCAL | Lecturas por conector; no secuencias ni prueba basada en ID consumido. |
| 33 | Concurrencia real con dos invocaciones competidoras y efecto único. (B7) | A | PARCIAL | Dos procesos reales compiten lock local; Train remoto no ensayado. |
| 34 | Clasificaciones/pines legítimos en el mismo PR; no se relajan gates, allowlists ni timeouts. (B8/B9) | A | PARCIAL | Manifests históricos y candidato code-only; no cambio gate ni allowlist; PASE exacto no ejecutado. |
| 35 | RUN y lease vencidos se reconcilian; no quedan estados abiertos sin salida. (B10) | NA | NA LOCAL | No se abre RUN/lease remoto; publicador pendiente. |
| 36 | Reemplazo gobernado sin vacío de regla; defectos de contenido no bloquean indebidamente el flujo. (B16/B18) | A | PARCIAL | 11 hashes anteriores verificados por SELECT real; reemplazo y juicio no ejecutados. |
| 37 | Traspaso 15.9 completo y pruebas E2E sin pistas. (B22/B23) | A | PENDIENTE | Paquete reproducible y estado local; E2E limpio de perfil y traspaso 15.9 real pendientes. |
| 38 | BD solo lectura; todo cambio por PR → Merge Train; no eludir permisos. (B33) | A | LOCAL | Tres SELECT RO; 0 escrituras remotas; no ruta de escritura directa. |
| 39 | Rigor proporcional sin omitir controles vigentes. (B34) | A | LOCAL | Separación pruebas locales/real; no simulación de recibo. |
| 40 | Consultar EKB antes de lote y registrar hallazgos para atención posterior. (B35) | A | PARCIAL | EKB leída antes de lote; registro gobernado pendiente. |
| 41 | SHA-256, longitud, conteos y readback íntegro; no reconstruir salida truncada. (B36) | A | LOCAL | 128 INSERT tipados releídos, 41 paquetes/108 vectores exactos, 9 archivos reproducibles; fuente TES proyección verificada. |
| 42 | Fuente oficial vigente con ID/ruta, versión y hash; invalidar si cambia. (B37) | A | PARCIAL | Fuente D-43 vigente no localizada; HEAD históricos y readback fijados; live source resolver sin conectar. |
| 43 | Replay de predecesoras por nombre lógico sin versión, único y ordenado. (B38) | A | PARCIAL | Resolución por nombre y runner PG17 existente identificados; replay PG17 no ejecutado. |
| 44 | Changeset completo y PASE local antes de primer push; run_pg17.py RUNTIME_TESTING si cambia. (B39) | A | PARCIAL | Changeset code-only propuesto sobre archivos locales; clasificación real y PASE exacto pendientes; no se toca run_pg17.py. |
| 45 | Casuísticas compatibles con naturaleza y catálogo real; pruebas positivas y negativas. (B40) | A | LOCAL | 108/108, catálogo real de 7 filas, forma condicion consultada; replay PG17 pendiente. |
| 46 | Fallo de infraestructura: reconciliar remoto, máximo un reintento y error literal. (B41) | A | PARCIAL | Fronteras de push ambiguo y 2 fallos ensayadas; persistencia 1 reintento; DNS real bloquea. |
| 47 | Skill instalada y cargada, versión/hash y prueba de invocación verificadas. (B42) | A | PENDIENTE | Ingreso skill 404 en main; auditoría #4011 intacta, sin registro; resolver nativo no conectado. |
| 48 | Máximo dos correcciones, contador persistente, parada exacta y sin relajar controles. (B44) | A | PARCIAL | State persiste contadores, techos 1/2; corrección candidata de main, otros fallos bloquean; CI real pendiente. |
| 49 | Juez: siete criterios completos, fuentes vigentes, métricas/umbrales en configuración, casos positivos/negativos y mutaciones específicas; productor sin contexto compartido, mismo LLM permitido si hay llamada separada; ningún resultado promueve automáticamente (A2/B6/B13/B30). | A | PARCIAL | Freeze, rúbrica 7, no resolver conectado; fase 3 no ejecutada. |
| 50 | Cada pieza afectada tiene ficha F01–F10 aplicada, pasos y forma contractual verificados, pruebas positivas, negativas y mutantes con criterio de aceptación medido. | A | PARCIAL | F01/F02 compilador y F03 adaptador, F09 readback real histórico; resto sin integración. |
| 51 | Para juicio de reglas se reutiliza J01; hash de paquete oficial (no hash versión), siete criterios reales, recibo de llamada separada verificable, sin juzgar en contexto productor ni promoción por registro. | A | PARCIAL | Molde #4673, función existente y payload preparado; hash de paquete leído por adaptador aún pendiente; sin juicio real. |
| 52 | Los modos CURRENT_CONTEXT, INDEPENDIENTE, QA determinista y aprobación se distinguen; si no se prueba la llamada real, no se acredita independencia. | A | LOCAL | No se atribuye independencia al dry-run, a QA ni a pruebas unitarias. |
| 53 | Instancias, versiones, nombres, firmas y configuración se leen de fuentes vigentes; adaptaciones a mecanismos existentes se limitan a brecha comprobada. | A | PARCIAL | Schema/funciones/catálogo real y HEAD históricos; fuente D-43, skills y host vigente sin certificar. |

## 58 resguardos del anexo A, trazados individualmente

| Código | Resguardo | Ítem | Aplica | Estado | Evidencia / motivo |
|---|---|---:|---|---|---|
| A1 | Contratos | 1 | A | PARCIAL | Contrato JSON batch 1.0, 65 tests; cadena/carga nativa pendiente. |
| A3 | Sincronización y condición de carrera | 2 | A | PARCIAL | flock real 2 procesos y escritura atómica; Git CAS no ejecutado remoto. |
| A4 | Colas | 3 | A | PARCIAL | State/branch/tarea y recuperación; no cola nueva ni prueba Train competidora. |
| A5 | Bounded queues (colas acotadas) | 4 | A | PARCIAL | GitHost exige configuración tiempos/retry; claves efectivas del host no homologadas. |
| A6 | Starvation (inanición) | 4 | A | PARCIAL | GitHost exige configuración tiempos/retry; claves efectivas del host no homologadas. |
| A7 | Join (esperar a todos los hijos) | 5 | NA | NA LOCAL | Flujo serial, sin RUN padre/hijos. |
| A8 | Async y callbacks | 31 | NA | NA LOCAL | No hay callbacks ni hilos de consumo; dos procesos sólo para prueba de checkpoint. |
| A9 | Productor–consumidor: BlockingQueue y thread-safe | 31 | NA | NA LOCAL | No hay callbacks ni hilos de consumo; dos procesos sólo para prueba de checkpoint. |
| A10 | Out-of-order execution (eventos fuera de orden) | 6 | A | LOCAL | State.event secuencia persistente; sin RUN remoto. |
| A11 | Deep copy | 7 | A | LOCAL | copy.deepcopy en normalización y freeze; test_judge_freeze_deep_copy. |
| A12 | Bloqueos: deadlock y bloqueo animado (livelock) | 8 | A | PARCIAL | Lock local y jitter de push; ensayo de frontera, no remoto. |
| A13 | Timeouts | 4 | A | PARCIAL | GitHost exige configuración tiempos/retry; claves efectivas del host no homologadas. |
| A14 | try…finally (cierre garantizado) | 9 | A | PARCIAL | finally guarda estado; errores exactos; RUN/lease remoto pendiente. |
| B7 | Pruebas de concurrencia de mentira | 33 | A | PARCIAL | Dos procesos reales compiten lock local; Train remoto no ensayado. |
| B10 | RUN abiertos para siempre | 35 | NA | NA LOCAL | No se abre RUN/lease remoto; publicador pendiente. |
| B20 | Trabajo duplicado entre agentes o chats | 3 | A | PARCIAL | State/branch/tarea y recuperación; no cola nueva ni prueba Train competidora. |
| B27 | Dos relojes en la misma operación | 25 | A | PARCIAL | now() para metadata temporal; timeout monotónico; transacción PG17 no ejecutada. |
| B36 | Transporte íntegro y readback | 41 | A | LOCAL | 128 INSERT tipados releídos, 41 paquetes/108 vectores exactos, 9 archivos reproducibles; fuente TES proyección verificada. |
| B1 | Suponer el esquema en vez de leerlo | 12 | A | PARCIAL | Columnas/constraints y funciones consultados en Supabase; readback de 41 candidatas; árbol local pendiente. |
| B4 | Varias consultas en una sola llamada esconden resultados | 32 | A | LOCAL | Lecturas por conector; no secuencias ni prueba basada en ID consumido. |
| B5 | Un identificador consumido no prueba que se escribió algo | 32 | A | LOCAL | Lecturas por conector; no secuencias ni prueba basada en ID consumido. |
| B12 | Varias puertas con validaciones distintas | 16 | A | ESTÁTICO | SQL generado usa puerta existente; ninguna ejecución de escritura. |
| B13 | Datos fijos en reglas y en funciones | 17 | A | PARCIAL | Catálogo real por naturaleza/familia/forma; 1/2 techos del dueño; config host requerida, no homologada. |
| B14 | La misma relación guardada dos veces | 18 | A | ESTÁTICO | Sin tablas ni relaciones persistidas nuevas; verificar esquema final. |
| B15 | Una regla vigente que cita una candidata | 19 | A | LOCAL | No promoción ni regla VIGENTE creada; control de relaciones real no probado. |
| B16 | Borrar una regla viva rompe sus relaciones | 36 | A | PARCIAL | 11 hashes anteriores verificados por SELECT real; reemplazo y juicio no ejecutados. |
| B24 | Una función con efectos usada como filtro | 10 | A | ESTÁTICO | SQL generado llama nucleo_regla_proponer_v1 fuera de WHERE; PG17 no ejecutado. |
| B26 | Estructura sin validar antes de inspeccionarla | 24 | A | LOCAL | test_01_schema y test_ast_string; falta schema versionado integral de skill. |
| B32 | Un motor compartido no lleva datos de una instancia | 30 | NA | NA LOCAL | Adaptador específico SALY; no altera motor compartido ni extiende a LF. |
| B37 | Fuente única versionada | 42 | A | PARCIAL | Fuente D-43 vigente no localizada; HEAD históricos y readback fijados; live source resolver sin conectar. |
| B40 | Casuísticas según naturaleza | 45 | A | LOCAL | 108/108, catálogo real de 7 filas, forma condicion consultada; replay PG17 pendiente. |
| B2 | Migraciones aplicadas sin fuente en Git o fuera del Train | 13 | A | PARCIAL | 3 migraciones simuladas, una por lote; entrega final code-only; Train sin ejecutar. |
| B3 | Merge por fuera del Train mientras otro corre | 29 | A | PARCIAL | GitHost implementa HEAD/Train propio; tests de frontera; falta reserva/competencia/admisión real. |
| B8 | Validadores y listas permitidas que no se actualizan junto con el cambio | 34 | A | PARCIAL | Manifests históricos y candidato code-only; no cambio gate ni allowlist; PASE exacto no ejecutado. |
| B9 | Ampliar el timeout como "solución" | 34 | A | PARCIAL | Manifests históricos y candidato code-only; no cambio gate ni allowlist; PASE exacto no ejecutado. |
| B17 | Un criterio pensado para una clase bloquea a otra | 20 | A | PENDIENTE | Cobertura de 3 lotes históricos; matriz completa pantalla/backend/transversal pendiente. |
| B25 | Una prueba negativa que pasa por el control equivocado | 23 | A | LOCAL | mutation_suite.py 14/14 guardias locales muertas por aserción esperada. |
| B28 | Un mutante muerto por error de sintaxis no es evidencia | 26 | A | LOCAL | 14/14 mutantes; sin errores sintácticos aceptados como muerte; no campaña de integración. |
| B29 | Cambiar una función con llamadores sin medir la equivalencia | 27 | NA | NA LOCAL | No se sustituye función viva; equivalencia de generador sí se mide en 41 paquetes. |
| B31 | Esperar el Train por identidad, no por posición | 29 | A | PARCIAL | GitHost implementa HEAD/Train propio; tests de frontera; falta reserva/competencia/admisión real. |
| B33 | Base de datos de solo lectura | 38 | A | LOCAL | Tres SELECT RO; 0 escrituras remotas; no ruta de escritura directa. |
| B38 | Replay de predecesoras por nombre lógico | 43 | A | PARCIAL | Resolución por nombre y runner PG17 existente identificados; replay PG17 no ejecutado. |
| B39 | Changeset completo y plan PASE local | 44 | A | PARCIAL | Changeset code-only propuesto sobre archivos locales; clasificación real y PASE exacto pendientes; no se toca run_pg17.py. |
| B41 | Fallo de infraestructura en publicación | 46 | A | PARCIAL | Fronteras de push ambiguo y 2 fallos ensayadas; persistencia 1 reintento; DNS real bloquea. |
| B44 | Correcciones acotadas y parada exacta | 48 | A | PARCIAL | State persiste contadores, techos 1/2; corrección candidata de main, otros fallos bloquean; CI real pendiente. |
| A2 | Jueces | 14 | A | PARCIAL | judge_handoff.py; sin llamada nativa, recibo ni registro; no promoción; cierre PR pendiente. |
| B6 | Recibo válido no es calidad | 14 | A | PARCIAL | judge_handoff.py; sin llamada nativa, recibo ni registro; no promoción; cierre PR pendiente. |
| B11 | Controles que solo repiten lo que reciben (controles formales) | 15 | A | LOCAL | 14 negativos específicos + 14/14 mutantes locales por aserción; fronteras nativas no acreditadas. |
| B18 | Bloquear el flujo por el contenido | 36 | A | PARCIAL | 11 hashes anteriores verificados por SELECT real; reemplazo y juicio no ejecutados. |
| B19 | Restricciones que nadie aprobó | 21 | A | LOCAL | Alcance aprobado 07:58; no restricciones de negocio nuevas; falta revisión final. |
| B21 | EKB que se lee pero no se escribe | 22 | A | PENDIENTE | EKB consultada; registro de hallazgos por ruta gobernada aún no impactado. |
| B23 | Pruebas de punta a punta contaminadas por el pedido | 37 | A | PENDIENTE | Paquete reproducible y estado local; E2E limpio de perfil y traspaso 15.9 real pendientes. |
| B30 | Registrar no es publicar | 28 | A | LOCAL | CANDIDATA solamente; 0 escrituras remotas, no promoción. |
| B34 | Rigor proporcional | 39 | A | LOCAL | Separación pruebas locales/real; no simulación de recibo. |
| B35 | Foco y hallazgos en la EKB | 40 | A | PARCIAL | EKB leída antes de lote; registro gobernado pendiente. |
| B22 | Chats que llegan a su límite y traspasos incompletos | 37 | A | PENDIENTE | Paquete reproducible y estado local; E2E limpio de perfil y traspaso 15.9 real pendientes. |
| B42 | Instalación y carga verificable de skills | 47 | A | PENDIENTE | Ingreso skill 404 en main; auditoría #4011 intacta, sin registro; resolver nativo no conectado. |
| B43 | Cadena de skills con contratos explícitos | 1 | A | PARCIAL | Contrato JSON batch 1.0, 65 tests; cadena/carga nativa pendiente. |

**Cierre:** no certificado; Git DNS, PASE/PG17, resolvers, EKB y skill pendiente. #4011 intacto.

## Ampliación preventiva v2.1: 23 comprobaciones

Ver matriz ítem por ítem `audit_prevention_readback.md` (PA-F01–F07 y PA-C01–C16). Resultados parciales/locales explícitos, sin acreditación remota.
