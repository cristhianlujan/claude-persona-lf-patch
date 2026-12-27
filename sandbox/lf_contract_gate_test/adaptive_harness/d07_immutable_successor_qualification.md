# D07 — candidato aislado de sucesión de evidencia aceptada

Mandato: recuperación transversal en el mismo RUN, sandbox sin efectos, ZERO_COST_ONLY. No se publica ni se reabre ningún RUN operativo. Política activa: POL-LF-HARNESS-MODULAR-CONFIGURATION v1.0, SHA 6f6da482d12f8a4daa9004aa6248fdb7d905b898298852da39d97bdf91d144f0.

## Causa y frontera
El core conserva la inmutabilidad de un paso limpio; su rechazo STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE es intencional. D07 exige fallo durable al cursor, decisión D06 BLOCK/REPAIR, orden exacta, reclamación autenticada y presupuesto existente. Un consumidor posterior puede detectar material que su productor aceptado omitió. El puente nativo semántico que retorna antes de registrar el rechazo no produce una orden D07. El defecto no se resuelve alterando un estado limpio o simulando un juicio.

## Candidato no-efecto
En el fixture A3 de PG17, la función pg_temp.a3_successor_overlay lee las autoridades existentes, vincula en la misma ejecución el paso productor aceptado, su referencia y hash, el recibo D06 y el despacho D07 reclamado para el consumidor. Solo ensaya la adición de campos ausentes; ninguna corrección de campos existentes se autoriza. El candidato lleva su hash y no otorga juicio ni efecto. El mini-juez y el recorder existentes del fixture registran el reintento del consumidor; D07 cierra su despacho. Se comprueba el hash inalterado del productor. No es una función de runtime ni un API. No se escribe ninguna tabla adicional, no se añade workflow ni migración, ni se modifica el Router.

## Integración que falta acreditar
1. Los controles deterministas aplicables al productor deben ejecutarse antes de darle aceptación, usando los requisitos pinneados por el contrato. D06 debe registrar la denegación real y ofrecer D07 en el origen cuando corresponda.
2. Para RUN históricos con un productor ya limpio, la orden autorizada al consumidor no basta para sustituir el hash congelado. La sucesión de material debe preservar el original, derivar las dependencias de los contratos y revalidar el candidato por el mismo esquema G05 y validador del productor; no basta un campo suministrado por el solicitante.
3. El verificador semántico de perfil vigente vincula los pasos 40/50/60, el hash del candidato, el paquete de alcance y la cadena nativa REQUEST/EXECUTOR/JUDGE. Su consumo del candidato sucesor y de sus recibos requiere un contrato explícito de sucesión, no reemplazar SHA en los recibos existentes ni omitir las verificaciones de familia, configuración, identidad o contexto. El juez actual del paso 70 debe ejecutar una nueva evaluación sobre el nuevo paquete en el mismo RUN. El paso 80 debe usar ese resultado exacto. No se afirma esa acreditación por la prueba del fixture.
4. La autorización de publicación es independiente, y está excluida. La calificación del actual candidato no acredita cumplimiento funcional del piloto.

## Falsificadores
Sin orden reclamada, con firma/hash obsoletos, orden ajena o sustitución de campo ya existente: BLOCK. Adición válida: CANDIDATE_ONLY, effect_authority=false y normative_pass=false; tras la evaluación del fixture, el D07 original debe quedar STEP_REVALIDATED y despacho DONE, con historial previo intacto. La campaña mantiene paridad del recorder anterior, presupuesto y expiración. Las pruebas corren con rollback. Variantes entre operaciones se resuelven mediante bindings, contrato y orden existentes; no se incluyen IDs de negocio. No hay persistencia nueva ni evidencia privada. Para integración posterior se exige prueba con otro productor, efecto prohibido, dos dependencias, orden caducada, concurrencia, reintento idempotente, preservación del historial y consumidor semántico real.

## Aceptación honesta
El fixture muestra si el modelo de suplementación funciona con el D07 existente. No califica el paso 70 de un perfil ni la recuperación de ejecución operativa. Ni aprobar el diseño ni pasar PG17 sustituye esa prueba.

## Calificación adicional del consumidor 70 (aislada)
El fixture publicado de dimensiones ejecuta el verificador existente sobre un sucesor en una subtransacción PG17, exclusivamente con revisión sintética de la prueba. Bloquea hash anterior falso, sustitución de campo, y dimensión faltante; la proyección suplementada usa el mismo identificador de la prueba y verifica el nuevo SHA, con rollback y comprobación del productor intacto. El resultado exterior no otorga efecto. Esta prueba califica la frontera del verificador, no acredita por sí misma recepción durable D07 en la ejecución real, revisión humana/semántica del piloto ni paso 80. No hay puente operativo hasta que se acredite la unión de recibos D06/D07, G05 y paquete congelado en una ejecución de perfil.
