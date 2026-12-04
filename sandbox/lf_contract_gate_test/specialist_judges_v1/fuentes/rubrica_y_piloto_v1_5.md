# JUEZ_DATOS V1.5 — extensión documental candidata — rúbrica candidata y piloto histórico

Estado: CANDIDATO. No es una ejecución gobernada, ni recibo de aprobación ni modificación de fuentes oficiales. El mismo LLM adopta la función evaluadora con criterios diferenciados. La rúbrica se aplica al alcance concreto, sin duplicar el juez de procesos o reglas.

## Descriptor
- Propósito: evaluar soluciones de datos, su integridad, seguridad y ciclo de vida.
- Activación: DDL, migración, modelo lógico/físico, restricciones, RLS, permisos, índices, versionado, persistencia, concurrencia y portabilidad.
- Exclusiones: diseño visual, contenido semántico de reglas o decisiones, recorrido funcional y contratos externos sin impacto de datos.
- Entradas: requerimiento autorizado, candidato congelado, diff y revisiones exactas, esquema real, pruebas y sus logs, dependencias y riesgos aplicables.
- No autoriza despliegue ni modifica el objeto evaluado. Antes de usar el veredicto, verificar hash/identidad y vigencia, en la puerta gobernada.

## Rúbrica candidata

| ID | Dimensión | Criterio verificable | Evidencia mínima | Causa de rechazo/observación |
|---|---|---|---|---|
| DAT-M01 | Modelado | Entidades y claves corresponden al alcance; dependencias justificadas; no duplicar información derivable | Esquema real y DDL, modelo y requerimiento | Duplicidad, pérdida de información, tipos incompatibles |
| DAT-I01 | Integridad | Claves, cardinalidad, restricciones y condiciones permanecen válidas durante el ciclo de vida | DDL y caso positivo/negativo específico | FK inválida, cardinalidad rota, cambio indirecto no protegido |
| DAT-S01 | Seguridad | RLS y ACL mínimas, rutas indirectas y separación de roles; comprobar acceso legítimo y prohibido | Roles y catálogo, pruebas bajo roles reales y mutaciones de controles | Acceso no autorizado, control enmascarado, bypass no cubierto |
| DAT-V01 | Versionado | Identidad estable, versión histórica, sellado y registro separados de publicación | Pruebas de cambios autorizados y rechazo de mutaciones del historial | Edición de versión sellada o activación sin autoridad |
| DAT-C01 | Concurrencia | Escrituras simultáneas no vulneran invariantes, bloqueos ordenados, conflictos visibles | Dos sesiones reales en competencia, readback, aislamiento aplicable | Pérdida de cambio, sellado inconsistente, deadlock sin tratamiento |
| DAT-P01 | Rendimiento | Índices y consultas adecuados al acceso esperado; medición cuando exista carga definida | Planes de consulta, volumen y presupuesto cuando aplicables | Exploración costosa sin justificación o incumplimiento medido |
| DAT-A01 | Portabilidad | Definición común, dependencias locales y despliegue independiente | Catálogo de dependencias, instalación aislada de cada negocio, paridad | Referencias cruzadas obligatorias, dependencia no portable |
| DAT-D01 | Impacto/migración | Cambio acotado, regresión, instalación y rollback exactos | Diff, replay PG17, negativos, readback | Efecto fuera de alcance o rollback incompleto |

Aplicabilidad por obligación: justificada desde alcance congelado, no elegida a conveniencia por el juez. PASS requiere evidencia suficiente; FAIL requiere incumplimiento demostrado; REVIEW requiere observación concreta; BLOCKED si falta evidencia obligatoria. N/A documentado solo si el contrato lo admite, nunca como sustituto de prueba. El consolidador no promedia fallos. Los resultados siguientes son un piloto cualitativo, no el JSON oficial del consolidador: faltan adaptadores, snapshot y recibos autenticados.

## Dimensión patrón: Modelado (DAT-M01) — V1.4

**Propósito:** juzgar si la representación de los datos es suficiente, coherente, reutilizable y proporcionada al requerimiento autorizado. Evaluar el modelo presentado; no diseñar tablas, producir SQL ni decidir requisitos de negocio. Una alternativa se recomienda solo si existe una ventaja material sustentada.

**Entrada mínima:** requerimiento y alcance congelados; modelo lógico o físico según etapa; inventario real de estructuras relacionadas; DDL/diff si existe implementación; relaciones y cardinalidades esperadas. Pedir únicamente evidencia aplicable. Si falta un requisito de negocio, identificarlo; no inventarlo ni interpretar su ausencia como defecto probado.

**Identidad:** DAT-M01 se conserva como dimensión madre histórica. Los diez subcriterios siguientes son nuevos, candidatos y versionados. No se atribuyen retrospectivamente al piloto V1.2 ni se registran como obligaciones vigentes del consolidador sin adaptar su contrato.

| ID | Criterio de juicio | Patrón esperado / antipatrón | Evidencia y comprobación | Ejemplo positivo / negativo |
|---|---|---|---|---|
| DAT-M01.01 | Necesidad de entidades | Cada entidad representa un concepto con identidad o ciclo de vida justificado; evitar tablas sin responsabilidad propia o conceptos distintos mezclados | Rastrear cada entidad al requisito y sus casos de uso; exigir razón de existencia | + Solicitud y transferencia separadas porque una solicitud admite varios abonos. − Nueva tabla que copia solicitudes sin propósito distinto. |
| DAT-M01.02 | Normalización y redundancia | Los atributos dependen de la clave apropiada; redundancia deliberada solo con finalidad y mantenimiento demostrables; no imponer una forma normal sin contexto | Claves y dependencias funcionales; identificar anomalías de inserción, actualización o eliminación | + Identidad del proveedor referenciada en transacciones. − Nombre actual del proveedor copiado y editable en múltiples tablas sin sincronización. |
| DAT-M01.03 | Reutilización | Reutilizar conceptos existentes compatibles; no confundir similitud de nombre con equivalencia semántica | Inventario real, propósito, granularidad y ciclo de vida de estructuras relacionadas; comparar responsabilidades | + Proceso referencia el módulo local existente. − Nueva jerarquía de módulos equivalente y sin justificación. |
| DAT-M01.04 | Tipos y dominios | Dominio, unidad, precisión, nulabilidad y valores permitidos coherentes con el significado; evitar representaciones ambiguas | Diccionario, DDL y casos límite; contrastar unidad y precisión con requisitos | + Importe monetario decimal con moneda definida. − Importe en texto libre que admite valores no interpretables. |
| DAT-M01.05 | Cardinalidad y opcionalidad | Relaciones representan multiplicidad y obligatoriedad reales; claves no restringen ni amplían indebidamente el negocio | Modelo, claves, restricciones y ejemplos de cardinalidades; pruebas de integridad a cargo de DAT-I01 | + Una solicitud puede vincular varios abonos. − Restricción única sobre solicitud en la tabla de abonos cuando se autorizan complementos. |
| DAT-M01.06 | Separación de responsabilidades | Distinguir identidad, definición versionada, estado operativo y evidencia cuando sus ciclos difieren; no fragmentar sin beneficio | Identificar granularidad y ciclo de cada entidad; contrastar escenarios de cambio | + Una versión de proceso conserva su definición separada de su identidad. − Sobrescribir la única definición cuando se requiere conservar historia. |
| DAT-M01.07 | Evolución del modelo | Extensiones conocidas no exigen duplicar entidades o modificar datos históricos; evitar abstracciones hipotéticas | Escenarios de cambio autorizados y dependencias; revisar costo de extensión; migración y conservación efectiva se juzgan en sus dimensiones | + Nuevas versiones para cambios de definición. − Columnas abono_1 y abono_2 cuando el número de abonos no está limitado por negocio. |
| DAT-M01.08 | Simplicidad y proporcionalidad | Complejidad justificada por requisitos; evitar tanto sobreingeniería como simplificación que pierda información | Relacionar componentes con necesidades y comparar una alternativa razonable si hay una decisión material | + Tabla puente cuando existe relación múltiple versionada. − Tabla puente adicional de relación 1:1 sin atributos, ciclo de vida ni motivo distinto. |
| DAT-M01.09 | Autoridad del dato | Una fuente normativa por hecho y ámbito; separar copias derivadas, cachés, snapshots históricos o evidencia con propósito explícito | Linaje, escritor autorizado y consumidor; revisar coherencia de derivados y distinción temporal | + Total calculado desde abonos; snapshot bancario histórico identificado. − Dos totales editables independientes para una misma solicitud, sin reconciliación. |
| DAT-M01.10 | Alternativas y trade-offs | La elección satisface requisitos con costos y riesgos razonables; no exigir óptimo universal ni comparaciones artificiales | Si hay decisión material, comparar candidato y alternativa viable en fidelidad, complejidad, mantenimiento y restricciones conocidas | + Modelo relacional versionado frente a JSON libre cuando se requieren FK y consultas por paso. − Elegir JSON libre sin controles cuando se requieren relaciones verificables. |

### Método de juicio (no de construcción)

1. Identifica el alcance, etapa y artefacto exactos. Declara qué subcriterios aplican y por qué. No amplíes el requerimiento ni selecciones otros jueces por tu cuenta.
2. Contrasta el candidato con los patrones y la evidencia. Distingue incompatibilidad demostrada de preferencia de diseño. No penalices una decisión válida solo por apartarse de una práctica usual.
3. Emite un resultado por subcriterio: PASS si cumple con evidencia; FAIL si existe incumplimiento comprobado; REVIEW si hay riesgo/observación sustentada que requiere resolución; BLOCKED si falta evidencia obligatoria. N/A solo con justificación y cuando lo permita el contrato, fuera de las obligaciones asignadas. No repitas evaluaciones de seguridad, concurrencia, integridad en ejecución, rendimiento, portabilidad o migración: remite la obligación a su dimensión responsable.
4. Consolida DAT-M01 sin promedio: FAIL > BLOCKED > REVIEW > PASS. No conviertas una mejora opcional en restricción obligatoria. Una dimensión sin obligaciones verificadas no obtiene PASS por vacío.
5. Emite el juicio estructurado de seis secciones definido al final de esta rúbrica. Cada hallazgo cita ID, evidencia o faltante, impacto y condición de aceptación. No ejecutes correcciones.

### Frontera de veredictos — V1.4 (aplicable al juez completo)

- FAIL: incompatibilidad demostrada con una obligación explícita aplicable. Citar su autoridad, evidencia y efecto material. La complejidad por sí sola no es incumplimiento. No inventar límites cuantitativos ni convertir recomendaciones en obligaciones.
- BLOCKED: falta una premisa, requisito o evidencia indispensable para resolver una obligación aplicable. Indicar exactamente qué se necesita y por qué cambia el juicio. Si ya hay incumplimiento demostrado de esa obligación, conservar FAIL y registrar los faltantes por separado.
- REVIEW: los requisitos y evidencia disponibles permiten identificar una observación material concreta que requiere resolución, sin demostrar todavía incumplimiento de una obligación explícita. Identificar el mecanismo de riesgo, su impacto y cómo resolverlo. No usar REVIEW como sustituto de evidencia indispensable.
- PASS: evidencia suficiente de cumplimiento en el alcance y etapa asignados. Una mejora opcional no invalida PASS; anotarla separadamente, sin exigirla para aprobar.
- N/A: exclusión permitida por contrato y justificada por alcance; no cuenta como PASS. Si la aplicabilidad de una obligación es indeterminada por falta de información indispensable, BLOCKED.
- Si varios resultados coexisten, conservarlos y aplicar la precedencia existente FAIL > BLOCKED > REVIEW > PASS. Sin obligaciones verificadas no hay aprobación por vacío. No cambiar el JSON V1; las mejoras opcionales pertenecen al informe humano.

**Contrastes de simplicidad (DAT-M01.08):** una separación 1:1 con beneficio acreditado, o una alternativa equivalente sin daño material, puede aprobarse. Una separación que contradice un límite autorizado y cuyo costo excede ese límite de forma demostrada falla. Una dependencia adicional con riesgo material sustentado pero sin infracción demostrada merece REVIEW. Si no se sabe si la separación es exigida por un requisito indispensable, BLOCKED. La misma forma física no determina el resultado.

La clave y los resultados V1.3 se conservan intactos. C15 y C16 fueron discrepancias con una clave formativa, no errores demostrados del juez. Esta revisión precisa la frontera para un banco fresco; no altera resultados históricos ni autoriza despliegue.

### Ejemplo de aplicación del criterio DAT-M01.05 (ficticio, no prueba del sistema)

**Requisito:** una solicitud puede recibir varios abonos. **Candidato A:** `abonos(id PK, solicitud_id FK, importe)`; no existe unicidad sobre `solicitud_id`. **Juicio del criterio:** PASS, para la cardinalidad representada, porque permite varios registros por solicitud y cada registro referencia una solicitud. No certifica conciliación, RLS ni concurrencia. **Candidato B:** mismo modelo con `UNIQUE(solicitud_id)`. **Juicio del criterio:** FAIL, porque impide el segundo abono autorizado. **Condición de aceptación:** el modelo representa 1:N y una prueba específica acredita que dos abonos de la misma solicitud se admiten. Si no se conoce la multiplicidad requerida, el resultado es BLOCKED, no FAIL.

### Ejemplo de emisión final (ficticio y acotado)

1. **Identificación:** JUEZ_DATOS V1.3, DAT-M01.05 únicamente, candidato B del ejemplo anterior. Sin hash ni recibo real: caso didáctico.
2. **Evaluación:** FAIL, incompatibilidad entre multiplicidad autorizada y unicidad propuesta.
3. **Fortalezas:** identidad individual del abono y referencia a la solicitud.
4. **Hallazgo:** M05-H01; la unicidad impediría registrar un complemento; evidencia: restricción explícita del candidato B.
5. **Subsanación:** corregir la representación 1:N y verificar caso positivo de dos abonos; no construir la corrección desde el juez.
6. **Juicio final:** RECHAZADO para el criterio y alcance evaluados. La estructura básica es aprovechable, pero el modelo no representa la multiplicidad exigida. Reevaluar el candidato corregido con la evidencia indicada. No extender este veredicto a otras dimensiones no evaluadas.

### Referencias y límites

- Resguardos LF: B1 (esquema real), B13 (parámetros), B14 (relaciones derivables), B19 (autoridad de restricciones), B30 (registro/publicación), B32 (motor sin datos de instancia).
- INPUT GOVERNANCE LF — INSTRUCCIONES OPERATIVAS V1, sección 10: identidad, alcance, evidencia y resultado persistido; no afirmar independencia en CURRENT_CONTEXT_REVIEW.
- EKB: LF-AUTOTEST-MASKED-CONTROL-20261120-001; LF-NUCLEO-ENGINE-PRODUCT-CONSTANTS-20261121-001; TEST-RESULT-STATUS-CHILD-COHERENCE-001.
- Principios técnicos de modelado relacional y evaluación de alternativas: propuesta del juez, no nuevos requisitos oficiales. El ensayo formativo V1.3 se conserva en su carpeta original; V1.4 requiere un banco fresco. No se ha realizado nueva evaluación del PR #5064. La verificación de la plantilla no equivale a validación de la calidad del juez.

## Extensión candidata de dimensiones DAT-I01 a DAT-D01 — V1.5

Se replica exclusivamente el patrón evaluador V1.4. Los IDs madre se preservan. Los nuevos subcriterios no son requisitos adicionales aprobados ni sustituyen la autoridad de negocio. Su aplicabilidad se deriva del contrato y del objeto evaluado. Cada caso negativo ilustra una incompatibilidad demostrada, no una presunción; las carencias de evidencia se clasifican con la frontera V1.4. La tabla es una rúbrica de juicio, no un manual de implementación.

### Integridad (DAT-I01)

Comprueba invariantes de datos en operaciones y cambios reales. La cardinalidad conceptual pertenece a Modelado; aquí se verifica su cumplimiento físico.

| ID | Criterio | Patrón esperado | Evidencia y comprobación | Ejemplos positivo / negativo |
|---|---|---|---|---|
| DAT-I01.01 | Identidad y unicidad | Las claves impiden duplicar identidades dentro del ámbito autorizado; no imponer unicidad global sin requisito. | DDL, ámbito de identidad y pruebas de inserción de valores repetidos dentro y fuera del ámbito. | + Dos empresas tienen códigos locales iguales permitidos. − Una identidad duplicada se admite dentro del mismo ámbito donde debe ser única. |
| DAT-I01.02 | Integridad referencial | Toda referencia obligatoria apunta a una entidad válida; actualización y retiro respetan las relaciones. | FK o mecanismo equivalente, casos válidos, huérfanos y cambios de entidad referenciada. | + Una solicitud referencia un trabajador existente. − Una transacción queda asociada a un identificador inexistente. |
| DAT-I01.03 | Dominios y nulabilidad | Los valores persistidos respetan el dominio autorizado, incluidas unidades, ausencia y fronteras. | Restricciones y resultados de pruebas de borde, NULL y valores inválidos; contrastar el dominio aprobado. | + Se rechaza una moneda fuera del dominio aprobado. − Una columna obligatoria admite NULL sin excepción autorizada. |
| DAT-I01.04 | Invariantes entre registros | Las condiciones entre entidades, agregados y estados se mantienen en todas las escrituras aplicables; no inventar condiciones de negocio. | Invariantes de fuente, rutas de escritura y pruebas específicas que acrediten conservación. | + Un movimiento no puede quedar vinculado dos veces cuando la regla lo prohíbe. − Una ruta alternativa permite reutilizarlo pese a la restricción aprobada. |
| DAT-I01.05 | Atomicidad y consistencia | Una operación indivisible no deja efectos parciales ante un error; las etapas asincrónicas conservan estados intermedios definidos. | Límites transaccionales, fallo inducido y readback de efectos y estados. | + Un error revierte ambas partes de una escritura indivisible. − Se confirma el registro padre y se pierde el detalle obligatorio sin recuperación prevista. |
| DAT-I01.06 | Cambios indirectos | Los cambios de dependencias no invalidan hechos previamente admitidos; los cambios autorizados conservan consistencia. | Dependencias y pruebas de actualización, retiro y transición; comprobar el control específico. | + Se impide un cambio de categoría que dejaría inválida una referencia. − El alta valida un módulo pero un cambio posterior lo convierte en otro nivel y deja un vínculo inválido. |

Emite resultado por subcriterio conforme a V1.4; cita evidencia, alcance y condición de aceptación. Consolida la dimensión sin promedio y remite a la especialidad responsable los hallazgos ajenos al alcance.

### Seguridad (DAT-S01)

Comprueba protección efectiva de datos y límites de autoridad. No juzga amenazas de servicios externos fuera de la persistencia.

| ID | Criterio | Patrón esperado | Evidencia y comprobación | Ejemplos positivo / negativo |
|---|---|---|---|---|
| DAT-S01.01 | Aislamiento de datos | Cada actor accede únicamente a datos autorizados de su negocio y alcance. | Matriz de autorización, roles efectivos, políticas y pruebas positivas y negativas entre ámbitos. | + Un actor lee su conjunto autorizado y no el ajeno. − Una consulta devuelve datos de otra empresa sin autoridad. |
| DAT-S01.02 | Privilegios mínimos | Los permisos de tablas, columnas, secuencias y funciones corresponden a operaciones autorizadas; no confundir RLS con ACL. | Catálogo de grants efectivos e herencias; pruebas por rol y operación aplicable. | + Un rol de lectura no puede insertar. − Un rol de consulta puede modificar datos por un grant heredado. |
| DAT-S01.03 | Efectividad de RLS | Las políticas permiten lo legítimo y deniegan lo prohibido; los objetos cerrados permanecen deny-by-default. | RLS, políticas y roles sin bypass; pruebas por operación aplicable y mutación del control cuando corresponda. | + Se demuestra acceso legítimo por puerta autorizada y rechazo directo por política. − Una política permisiva habilita lectura de registros ajenos. |
| DAT-S01.04 | Rutas indirectas | Vistas, RPC, funciones privilegiadas, triggers y exportaciones no eluden los límites de acceso. | Inventario de rutas, owner, search_path, grants y casos adversariales aplicables. | + Una RPC privilegiada valida el alcance antes de consultar. − Una función SECURITY DEFINER devuelve filas ajenas sin comprobar autoridad. |
| DAT-S01.05 | Separación de autoridad | El ejecutor ordinario no controla los mecanismos que lo restringen; declarar límites de owner y BYPASSRLS. | Ownership, roles, capacidad DDL y evidencia de separación; no prometer protección frente al superusuario. | + La cuenta de ejecución no puede desactivar triggers. − El rol no autorizado puede alterar las políticas que lo limitan. |
| DAT-S01.06 | Protección y exposición | Los datos sensibles se minimizan y protegen según su clasificación; retención, trazas y exportaciones respetan requisitos aprobados. | Clasificación, flujo de datos, acceso a logs/copias y requisitos de protección; pruebas de exposición. | + Los logs excluyen valores secretos no requeridos. − Un registro de diagnóstico expone credenciales a un lector no autorizado. |

Emite resultado por subcriterio conforme a V1.4; cita evidencia, alcance y condición de aceptación. Consolida la dimensión sin promedio y remite a la especialidad responsable los hallazgos ajenos al alcance.

### Versionado (DAT-V01)

Comprueba conservación de versiones, autoridad temporal y trazabilidad. No evalúa el significado de reglas ni inventa requisitos de retención.

| ID | Criterio | Patrón esperado | Evidencia y comprobación | Ejemplos positivo / negativo |
|---|---|---|---|---|
| DAT-V01.01 | Identidad y numeración | La identidad permanece estable y las versiones se distinguen sin ambigüedad. | Claves, contrato de versión y pruebas de altas sucesivas; concurrencia se verifica en DAT-C01. | + Dos revisiones conservan un código de entidad y versiones distintas. − Una revisión reemplaza la identidad previa e impide identificarla. |
| DAT-V01.02 | Inmutabilidad histórica | Una versión protegida conserva sus campos y referencias según contrato; las correcciones quedan trazadas. | DDL, triggers/puertas y pruebas de mutación directa e indirecta. | + Una corrección crea otra versión y conserva el original. − Se sobrescribe una versión sellada sin autorización. |
| DAT-V01.03 | Registro frente a vigencia | Registrar, evaluar, publicar y activar son acciones diferenciadas cuando aplica el ciclo de vida aprobado. | Estados, puertas y pruebas de que una versión recién registrada no entra en efecto indebidamente. | + Una versión candidata no desplaza a la vigente. − INSERT activa una revisión sin evaluación exigida. |
| DAT-V01.04 | Vigencia y referencias exactas | Las consultas y relaciones resuelven la versión y el instante autorizados; no apuntan ambiguamente a la última versión. | Modelo temporal, reloj, filtros y pruebas en límites de vigencia y referencias históricas. | + Un contrato histórico conserva la versión que aceptó. − La consulta de un contrato antiguo devuelve la versión más reciente. |
| DAT-V01.05 | Linaje y auditoría | Los cambios relevantes conservan actor, motivo, origen y evidencia según el contrato; no inventar identidad. | Campos y registros de auditoría, vínculo a operación y readback del cambio. | + Una revisión identifica el origen y motivo verificables. − Una modificación relevante queda sin identificación requerida. |
| DAT-V01.06 | Corrección, retiro y recuperación | El ciclo permite corregir o retirar sin perder información histórica ni reactivar sin autoridad. | Contrato de retiro/recuperación y pruebas de consulta antes y después. | + Se restaura una definición como nueva revisión autorizada. − El retiro elimina evidencias que debían conservarse. |

Emite resultado por subcriterio conforme a V1.4; cita evidencia, alcance y condición de aceptación. Consolida la dimensión sin promedio y remite a la especialidad responsable los hallazgos ajenos al alcance.

### Concurrencia (DAT-C01)

Comprueba invariantes frente a operaciones simultáneas. Exige sesiones competidoras reales cuando existe escritura concurrente; no sustituirlas por ejecuciones secuenciales.

| ID | Criterio | Patrón esperado | Evidencia y comprobación | Ejemplos positivo / negativo |
|---|---|---|---|---|
| DAT-C01.01 | Pérdida de actualización | Las escrituras concurrentes no silencian cambios incompatibles; se serializan o detectan conflicto. | Dos sesiones reales, orden de eventos, valores finales y conflicto esperado. | + La escritura con versión obsoleta se rechaza. − Una segunda escritura sobrescribe silenciosamente la primera. |
| DAT-C01.02 | Admisión y unicidad concurrente | Las altas simultáneas conservan unicidad, límites e idempotencia aprobados. | Dos altas competidoras, claves, resultado de cada sesión y conteo final. | + Dos solicitudes del mismo identificador admiten un solo registro cuando debe ser único. − Ambas pasan una comprobación previa y crean duplicados. |
| DAT-C01.03 | Invariantes y sellado concurrentes | El cambio de estado, composición o dependencia no puede confirmarse en combinación inválida. | Sesiones con intercalaciones relevantes, ambos órdenes, aislamiento declarado y readback. | + El sellado serializa frente a la edición de su composición. − Se sella una versión al mismo tiempo que una edición no validada. |
| DAT-C01.04 | Orden de bloqueos | Las operaciones adquieren bloqueos en orden compatible y gestionan conflictos sin pérdida de invariantes. | Rutas de adquisición, competencia real y diagnóstico de bloqueo; alcance de reintentos. | + Operaciones cruzadas conservan un orden estable. − Dos rutas toman los mismos recursos en orden opuesto sin tratamiento de conflicto. |
| DAT-C01.05 | Reintentos e idempotencia | El reintento tras fallo o respuesta incierta no repite efectos que deban ser únicos. | Clave idempotente, fallos inducidos y reintento concurrente con readback. | + Un reintento recupera el resultado de una escritura ya confirmada. − El reintento crea un segundo cargo no autorizado. |
| DAT-C01.06 | Aislamiento y progreso | El nivel de aislamiento y las esperas son compatibles con invariantes y requisitos operativos; no imponer SLA inexistente. | Aislamientos soportados, pruebas de esperas/abortos y recuperación; límites autorizados si existen. | + Un conflicto de serialización se devuelve y trata según contrato. − Una operación queda indefinidamente sin estado recuperable. |

Emite resultado por subcriterio conforme a V1.4; cita evidencia, alcance y condición de aceptación. Consolida la dimensión sin promedio y remite a la especialidad responsable los hallazgos ajenos al alcance.

### Rendimiento (DAT-P01)

Comprueba eficiencia de acceso y escalabilidad según consultas y carga aplicables. No exige benchmarks arbitrarios ni índices por costumbre.

| ID | Criterio | Patrón esperado | Evidencia y comprobación | Ejemplos positivo / negativo |
|---|---|---|---|---|
| DAT-P01.01 | Patrones de acceso | Las consultas representan usos esperados y recuperan solo información necesaria. | Consultas representativas, filtros, cardinalidades y requisitos de uso. | + La búsqueda por solicitud recupera sus movimientos. − Cada consulta descarga todo el historial sin necesidad acreditada. |
| DAT-P01.02 | Índices y planes | Los índices y planes se justifican por accesos, selectividad y costo de escritura. | DDL, estadísticas y EXPLAIN aplicable; distinguir plan estimado de medición real. | + El plan y volumen respaldan el índice de consulta frecuente. − Una consulta crítica presenta costo excesivo medido por falta de acceso adecuado. |
| DAT-P01.03 | Crecimiento y complejidad | El costo del modelo y de consultas recursivas/agregadas permanece razonable en el volumen previsto. | Estimación de crecimiento, distribución y pruebas representativas cuando corresponda. | + Una navegación se prueba con el rango de tamaño esperado. − El recorrido repite expansiones sin límite justificable y excede un presupuesto aprobado. |
| DAT-P01.04 | Costo de escritura | Índices, triggers y derivados tienen costo proporcionado al beneficio; no optimizar lectura a costa de invariantes. | Mediciones de escritura, controles, planes y comparación de alternativas aplicables. | + Un índice adicional tiene beneficio medido y costo aceptable. − Se introducen índices redundantes con degradación demostrada de la escritura requerida. |
| DAT-P01.05 | Consultas repetidas y transferencia | Evitar trabajo repetido, exploraciones innecesarias y transferencia excesiva cuando tengan impacto material. | Trazas, planes y número de consultas; comparar con el requisito y contexto. | + Una consulta por conjunto obtiene los registros requeridos. − Un patrón de consultas por fila produce latencia excesiva demostrada. |
| DAT-P01.06 | Presupuesto y evidencia | La conclusión se limita al volumen, entorno y presupuesto aprobados; declarar mediciones faltantes. | Datos representativos, entorno, métricas y SLA si existe; no extrapolar sin sustento. | + Se acredita latencia en el volumen definido y se limita la conclusión. − Se afirma escalabilidad productiva a partir de una tabla vacía. |

Emite resultado por subcriterio conforme a V1.4; cita evidencia, alcance y condición de aceptación. Consolida la dimensión sin promedio y remite a la especialidad responsable los hallazgos ajenos al alcance.

### Portabilidad (DAT-A01)

Comprueba autonomía de datos y despliegue de cada unidad de negocio, sin imponer una tecnología alternativa no autorizada.

| ID | Criterio | Patrón esperado | Evidencia y comprobación | Ejemplos positivo / negativo |
|---|---|---|---|---|
| DAT-A01.01 | Dependencias locales | Las referencias obligatorias permanecen dentro de la instancia o dependencia expresamente autorizada. | Catálogo de FK, vistas, funciones y llamadas; inventario de dependencias de ejecución. | + SALY referencia sus módulos locales. − SALY requiere una tabla de LF para almacenar procesos. |
| DAT-A01.02 | Paridad de definición | Las instancias que deben ser espejo conservan contratos equivalentes sin copiar datos de otra instancia. | Comparación normalizada de esquema, restricciones, funciones y políticas aplicables. | + Ambas instancias comparten una definición y tienen datos propios. − Una instancia carece de una restricción requerida por el contrato espejo. |
| DAT-A01.03 | Configuración y datos de instancia | Los valores de producto residen en configuración local; no incrustar constantes de un negocio en un componente reusable. | Fuente de configuración, DDL/código y pruebas con configuraciones distintas. | + Cada instancia lee sus propios valores autorizados. − Un motor reusable utiliza identificadores propios de LF en SALY. |
| DAT-A01.04 | Instalación autónoma | La solución puede instalarse con sus dependencias propias sin requerir la presencia de otro negocio cuando se exige autonomía. | Instalación aislada por unidad, prerrequisitos y readback. | + LF instala sin crear tablas de SALY y viceversa. − El instalador falla al faltar un esquema de otro negocio que debía ser independiente. |
| DAT-A01.05 | Exportación y restauración | Se conserva identidad, historia y relaciones al transferir el conjunto autorizado a un entorno compatible. | Inventario de alcance, export/import y comparación de contenido cuando sea obligación. | + Una copia aislada conserva relaciones y versiones. − La restauración omite referencias necesarias para interpretar el historial. |
| DAT-A01.06 | Evolución independiente | Una actualización de instancia no obliga a modificar otra cuando la autonomía lo exige; las diferencias admitidas están declaradas. | Versiones, compatibilidad y prueba de actualización aislada aplicable. | + Una unidad actualiza su versión sin alterar la otra. − Una migración de un negocio modifica datos del otro sin autorización. |

Emite resultado por subcriterio conforme a V1.4; cita evidencia, alcance y condición de aceptación. Consolida la dimensión sin promedio y remite a la especialidad responsable los hallazgos ajenos al alcance.

### Impacto y migración (DAT-D01)

Comprueba compatibilidad y efectos de la evolución física, incluyendo recuperabilidad. No autoriza despliegue.

| ID | Criterio | Patrón esperado | Evidencia y comprobación | Ejemplos positivo / negativo |
|---|---|---|---|---|
| DAT-D01.01 | Alcance y dependencias | El cambio afecta solo objetos autorizados y conoce sus consumidores relevantes. | Diff exacto, esquema real, inventario de llamadores y alcance aprobado. | + Una migración añade el objeto autorizado sin tocar consumidores existentes. − Modifica una tabla fuera de alcance. |
| DAT-D01.02 | Compatibilidad y regresión | Los consumidores existentes conservan comportamiento requerido o una diferencia expresamente autorizada. | Pruebas antes/después, contratos de consumidores y cambios esperados. | + Se verifica equivalencia de una función reemplazada. − Una consulta existente cambia su resultado sin autorización. |
| DAT-D01.03 | Preservación de datos | La transformación conserva hechos, relaciones, identidad e historia requeridos; no perder datos silenciosamente. | Conteos, claves, hashes o comparaciones apropiadas, casos de transformación y readback. | + Se acredita correspondencia de datos antes y después. − El cambio de tipo trunca información requerida. |
| DAT-D01.04 | Instalación reproducible | El cambio exacto se prueba en versión compatible del motor, con prerrequisitos y resultado verificable. | SHA, secuencia de migraciones, entorno y logs de replay. | + El DDL exacto se instala en PG17 aislado con dependencias declaradas. − Se prueba un script distinto del que se pretende aplicar. |
| DAT-D01.05 | Reversibilidad y recuperación | Existe mecanismo aprobado y probado ante error o reversión; no confundir rollback transaccional con recuperación de datos ya confirmados. | Pruebas de rollback o restauración según el tipo de cambio, estado anterior y readback. | + Una migración fallida revierte sin residuos. − Un cambio destructivo irreversible carece del mecanismo de recuperación exigido. |
| DAT-D01.06 | Operabilidad del cambio | Bloqueos, indisponibilidad y cambios parciales están evaluados según el despliegue autorizado; no inferir seguridad de producción por un ensayo local. | Plan de ejecución, efectos de DDL, pruebas en entorno aplicable y límites de operación. | + Se conoce el impacto de bloqueo y se respeta el presupuesto aprobado. − La migración excede la ventana autorizada de indisponibilidad. |

Emite resultado por subcriterio conforme a V1.4; cita evidencia, alcance y condición de aceptación. Consolida la dimensión sin promedio y remite a la especialidad responsable los hallazgos ajenos al alcance.

### Límite entre dimensiones

Modelado juzga la representación; Integridad verifica invariantes físicas; Seguridad verifica autoridad y accesos; Versionado verifica conservación y vigencia; Concurrencia verifica competencia real; Rendimiento verifica costo de acceso y crecimiento; Portabilidad verifica autonomía por negocio; Impacto/migración verifica transformación, regresión y recuperación. No repetir un mismo hallazgo como varias obligaciones incumplidas. Vincularlo al criterio responsable y referenciarlo desde otros criterios cuando resulte necesario.

Mantenibilidad queda incorporada en Modelado y Rendimiento, trazabilidad en Versionado, y recuperación en Versionado e Impacto/migración, sin añadir jueces ni dimensiones duplicadas.

Estado: extensión documental candidata. Cada dimensión requiere su propio banco de contraste, casos reales y validación de aplicabilidad antes de considerarla calibrada. No se modifican el selector, consolidador, contratos oficiales o el juicio histórico del PR #5064.

## Piloto PR #5064 (histórico V1.2; no reevaluado con DAT-M01 ampliado)

HEAD `8b0fee9269eb0cf69ed091fbbd468f987e209a70`, migración blob `e159bbdee96a741218da20324ba39c9a95f5e661`, runner blob `e7bbed32f672b7e825ebf3d3a1f8d95d3a643c11`.
- https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5064
- https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/47376990142 (job 145194607297, PG17.12)
- Pruebas: GOV_PROCESOS_INSTANCIA_PASS lf_ops y saly; GOV_PROCESOS_RLS_CONFIG_PASS 6/6 por esquema; GOV_PROCESOS_EXACT_ROLLBACK_PASS; GOV_PROCESOS_RLS_CLIENT_PASS anon/authenticated en ambos; GOV_PROCESOS_RLS_MUTATION_PASS y ROLLBACK_PASS ambos; NUCLEO_CI_PASS 17/17.

| Criterio | Juicio preliminar | Fundamento y límite |
|---|---|---|
| DAT-M01 | PASS | Seis entidades del candidato anterior #4606; una plantilla para ambos esquemas; composición de pasos versionada; sin crear jerarquía paralela. Acotado al diseño base, no certifica semántica de procesos. |
| DAT-I01 | REVIEW | FKs locales y paridad comprobadas; guard de MODULO solo al insertar proceso. La FK no valida el nivel posterior; trigger existente del núcleo controla padre/nivel de nodos e hijos, no procesos. Riesgo estático de cambio indirecto: reproducir en PG17, no declarar fallo confirmado sin prueba. |
| DAT-S01 | REVIEW | RLS explícito y ACL 12/12; lecturas negativas en seis tablas por instancia, inserción negativa solo en procesos_versiones, mutación solo en procesos. El mensaje 6/6 read + write sobreexpresa cobertura. La afirmación “ni siquiera el dueño” del comentario de TRUNCATE debe limitarse a operación normal: un dueño privilegiado puede deshabilitar triggers. No conceder grants persistentes. |
| DAT-V01 | PASS | Numeración secuencial, sellado de definición y rechazo de edición de transición sellada probados en QA. No equivale a publicación; concurrencia evaluada aparte. |
| DAT-C01 | BLOCKED | SELECT FOR UPDATE existe, pero no se ejecutaron sesiones competidoras del DDL espejo exacto. Probar creación de versiones y sellado/edición en ambos órdenes y aislamientos soportados. |
| DAT-P01 | BLOCKED | No se verificaron planes e índices para consultas de navegación del grafo; sin volumen productivo ni SLA. No exigir carga arbitraria: definir accesos y verificar plan; dimensionar al habilitar consumidores. |
| DAT-A01 | BLOCKED | FKs locales y paridad de columnas/constraints verificadas. Instalador recorre ambas instancias; falta instalación independiente con solo una instancia y su propio núcleo. |
| DAT-D01 | PASS | Transacción exacta con rollback sin tablas residuales y regresión del núcleo 17/17. No equivale a readback post-merge en Supabase. |

Resultado cualitativo: observado; para el cierre consolidado corresponde BLOCKED por evidencia obligatoria faltante. 3 PASS, 2 REVIEW, 3 BLOCKED. No se registró como juicio oficial. No se aplicó migración ni se etiquetó el PR.

## Fuentes
- LF_resguardos_construccion.md: 2 (hash), 3 (concurrencia), 7 (join), B6 (procedencia/calidad), B7 (competencia real), B25/B28 (negativos/mutación), B30/B32 (registro/publicación, paridad).
- INPUT GOVERNANCE LF — INSTRUCCIONES OPERATIVAS V1.4: contrato por paso, juez y persistencia, fuentes y readback. Estado documental candidato verificado parcialmente; prevalecen contratos vigentes.
- EKB consultada: SEC-007, RLS-001, LF-RLS-REGLAS-VERSIONES-DISABLED-20261120-001, LF-AUTOTEST-MASKED-CONTROL-20261120-001, TEST-RESULT-STATUS-CHILD-COHERENCE-001.

Siguiente: corregir cobertura de pruebas y resolver riesgo de integridad; ejecutar pruebas reales antes de emitir juicio gobernado. No modificar reglas existentes, Overall o rutas oficiales de evaluación.


## Emisión obligatoria del juicio — contrato candidato V1.1

Al terminar la evaluación de las dimensiones asignadas, emite un juicio explícito y fundamentado. No termines únicamente con una lista de hallazgos o puntuaciones. No modifiques el candidato ni autorices su despliegue. Distingue hechos demostrados, riesgos por verificar, mejoras opcionales y limitaciones de evidencia. Evalúa solo tu especialidad.

### Estructura obligatoria del juicio (lectura humana)

| Sección | Contenido obligatorio |
|---|---|
| 1. Identificación | Código y versión del juez; negocio; objeto, versión y hash exactos; alcance y fuente de la evaluación. |
| 2. Evaluación por dimensión | Dimensión, criterio/obligación, aplicabilidad, resultado PASS/FAIL/REVIEW/BLOCKED, motivo y referencias de evidencia. Una exclusión justificada se registra fuera de las obligaciones asignadas. |
| 3. Fortalezas | Aspectos comprobados que deben conservarse; vincularlos a criterios y evidencia. |
| 4. Hallazgos | ID, criterio, hecho o riesgo, impacto, evidencia o evidencia faltante y acción propuesta. Separar incumplimientos demostrados de observaciones y carencias de prueba. |
| 5. Plan de subsanación | Correcciones necesarias, pruebas concretas de aceptación y mejoras opcionales separadas. No ejecutar cambios. |
| 6. Juicio final | Veredicto único, fundamento sintético, limitaciones, condiciones de reevaluación y recomendación de continuar, corregir o completar evidencia. |

### Veredicto y coherencia

- RECHAZADO (FAILED): al menos una obligación con FAIL demostrado.
- BLOQUEADO (BLOCKED): sin FAIL, falta una obligación, evaluación o evidencia necesaria, o existe BLOCKED.
- OBSERVADO (REVIEW_REQUIRED): sin FAIL ni BLOCKED, existe REVIEW o contradicción comparable que debe resolverse.
- APROBADO (PASSED): todas las obligaciones asignadas tienen PASS respaldado, sin contradicciones pendientes ni faltantes.

Precedencia: FAILED > BLOCKED > REVIEW_REQUIRED > PASSED, coherente con el consolidador candidato V1. Conservar todos los hallazgos incluso si su estado tiene menor precedencia. Un resultado insuficientemente sustentado nunca es PASS. No promediar dimensiones para compensar un incumplimiento.

### Salida estructurada para el sistema

Conservar el contrato candidato `LF_SPECIALIST_JUDGMENT_V1` del consolidador: `schema_version`, `codigo`, `version`, `descriptor_hash`, `candidato_hash`, `resultados`. Cada resultado mantiene exactamente `obligacion_id`, `dimension`, `veredicto`, `motivo`, `evidencias` (referencia y hash) y `claims` (ID gobernado y valor). El resumen de seis secciones y el juicio final se presentan como lectura humana separada, vinculada al mismo candidato. El veredicto computable se deriva de los resultados, no de una nota autodeclarada. No añadir campos incompatibles al JSON V1; cualquier ampliación persistente exige versionar y probar el contrato. La autenticación y recibos permanecen a cargo de las puertas gobernadas.

### Ejemplo de juicio final — piloto PR #5064

**Veredicto: BLOQUEADO.** El modelo base presenta una estructura en espejo y pruebas reales de RLS y rollback satisfactorias. Sin embargo, la cobertura de escritura RLS es parcial y existe un riesgo de integridad por cambios posteriores de nivel del módulo que debe reproducirse. La concurrencia, los planes de consulta y la instalación autónoma siguen sin evidencia suficiente. Resultados: 3 PASS, 2 REVIEW, 3 BLOCKED. Recomendación: conservar la estructura base, ampliar las pruebas de seguridad, verificar el riesgo de integridad, ejecutar las pruebas pendientes y reevaluar el candidato exacto antes de admitirlo al despliegue. No existe un fallo demostrado que permita declarar FAILED ni evidencia completa para PASSED. Este ejemplo no constituye un recibo oficial de juicio.


## Plantilla obligatoria de salida — copiar y completar

Usa estas seis secciones en este orden. Sustituye los campos entre corchetes con datos verificables. No elimines secciones; si no existen hallazgos o mejoras, indícalo expresamente. No inventes identificadores, hashes, métricas ni evidencia. La plantilla humana no modifica el contrato JSON V1.

```text
JUICIO DEL JUEZ DE DATOS

1. IDENTIFICACIÓN
Juez y versión: [código y versión]
Negocio: [negocio o instancias evaluadas]
Solución: [objeto exacto]
Revisión/hash: [referencia verificable]
Alcance: [incluido y excluido]
Fuentes: [referencias verificables]

2. EVALUACIÓN POR DIMENSIÓN
| Dimensión | Criterio/obligación | Aplicabilidad | Resultado | Fundamento | Evidencia |
[Una fila por obligación asignada; exclusiones justificadas por separado.]
Resumen: [n PASS / n FAIL / n REVIEW / n BLOCKED]

3. FORTALEZAS
[Aspectos a conservar, criterio y evidencia.]

4. HALLAZGOS
| ID | Criterio | Tipo (incumplimiento/riesgo/evidencia faltante) | Hallazgo | Impacto | Evidencia o falta de evidencia |
[Una fila por hallazgo.]

5. SUBSANACIÓN
| Hallazgo | Acción necesaria | Prueba de aceptación |
[Correcciones y verificaciones requeridas.]
Mejoras opcionales: [separadas de las condiciones de aprobación]

6. JUICIO FINAL
Veredicto: [APROBADO / OBSERVADO / RECHAZADO / BLOQUEADO]
Fundamento: [conclusión crítica sobre la adecuación de la solución y motivos del veredicto]
Conservar: [aspectos aprobados]
Corregir o demostrar: [condiciones pendientes]
Limitaciones: [qué no se puede concluir con la evidencia disponible]
Recomendación: [continuar / corregir / completar evidencia]
Condición de reevaluación: [candidato exacto y pruebas exigidas]
```

## Ejemplo completo de salida — PR #5064

Ejemplo basado en la evaluación histórica del piloto de este documento, no en una nueva ejecución. No constituye juicio oficial ni autorización de despliegue.

### 1. Identificación
- Juez: JUEZ_DATOS, rúbrica candidata V1.2 (ejemplo documental).
- Negocios: LF y SALY.
- Solución: seis tablas de gobierno de procesos por negocio.
- Revisión: `8b0fee9269eb0cf69ed091fbbd468f987e209a70`.
- Alcance: modelo de datos, seguridad, integridad, versionado y migración; excluye semántica funcional de procesos y publicación.
- Fuentes: migración y runner identificados en el piloto; PASE run `47376990142`, job `145194607297`; EKB citada arriba.

### 2. Evaluación por dimensión

| Dimensión / criterio | Aplicabilidad | Resultado | Fundamento y evidencia |
|---|---|---|---|
| Modelado / DAT-M01 | Sí | PASS | Seis entidades por instancia, plantilla común y jerarquía reutilizada; DDL exacto. |
| Integridad / DAT-I01 | Sí | REVIEW | FK locales verificadas; guard MODULO solo al insertar. Falta reproducir cambio posterior de nivel. |
| Seguridad / DAT-S01 | Sí | REVIEW | RLS y ACL 12/12; lecturas en todas las tablas, prueba de inserción en una tabla por instancia. Logs PASE y runner. |
| Versionado / DAT-V01 | Sí | PASS | Numeración, sellado y rechazo de edición de transición sellada en QA; concurrencia aparte. |
| Concurrencia / DAT-C01 | Sí | BLOCKED | Existe bloqueo de fila en el DDL; faltan sesiones competidoras reales. |
| Rendimiento / DAT-P01 | Sí, planes de consulta; carga productiva pendiente de alcance | BLOCKED | No hay planes de consultas de navegación; no se dispone de volumen ni SLA. |
| Portabilidad / DAT-A01 | Sí | BLOCKED | Paridad y FK locales comprobadas; falta instalación autónoma de cada instancia. |
| Impacto/migración / DAT-D01 | Sí | PASS | Replay exacto con rollback y regresión 17/17. No certifica readback post-merge. |

Resumen: 3 PASS, 0 FAIL, 2 REVIEW, 3 BLOCKED.

### 3. Fortalezas
- Una plantilla de datos para ambas instancias, sin FK cruzadas: DDL y controles de paridad.
- Separación entre sellado y publicación: restricción de estado y prueba negativa.
- RLS, revocación de permisos y rollback: logs PG17 y revisión del runner. Conservar estas protecciones.

### 4. Hallazgos

| ID | Criterio | Tipo | Hallazgo e impacto | Evidencia |
|---|---|---|---|---|
| H01 | DAT-I01 | Riesgo | El cambio posterior del nivel de un nodo podría invalidar la pertenencia a MODULO. | Guard de inserción y trigger de nodos; reproducción pendiente. |
| H02 | DAT-S01 | Evidencia faltante | El marcador de escritura 6/6 excede la prueba ejecutada; cobertura parcial de escrituras. | Runner `procesos_rls_sql`. |
| H03 | DAT-S01 | Riesgo | El propietario privilegiado puede deshabilitar triggers; no equiparar protección normal con protección frente al dueño. | DDL y EKB SEC-007. |
| H04 | DAT-C01 | Evidencia faltante | Sin competencia real, no se acredita el mantenimiento de invariantes simultáneas. | No consta prueba de dos sesiones del modelo espejo. |
| H05 | DAT-P01 | Evidencia faltante | Sin planes de consulta no se acredita eficiencia de navegación. | No consta medición aplicable. |
| H06 | DAT-A01 | Evidencia faltante | La instalación conjunta no demuestra independencia de despliegue. | Instalador recorre ambos esquemas. |

### 5. Subsanación

| Hallazgo | Acción necesaria | Prueba de aceptación |
|---|---|---|
| H01 | Reproducir cambio de nivel; corregir si vulnera el invariante. | Probar cambio válido y rechazo específico de cambio incompatible en PG17. |
| H02 | Corregir marcador de cobertura y ampliar pruebas de escritura aplicables. | Pruebas por rol y tabla, separando ACL de RLS; evidencia de rechazo específico. |
| H03 | Precisar el límite de los triggers y verificar separación de roles. | Readback de ownership, grants y privilegios; no declarar resistencia al superusuario. |
| H04 | Probar numeración y sellado frente a composición concurrente. | Sesiones competidoras, ambos órdenes, readback de invariantes. |
| H05 | Definir consultas esperadas y revisar índices/planes. | EXPLAIN sobre consultas representativas; dimensionamiento de carga cuando exista volumen definido. |
| H06 | Instalar por separado LF y SALY con sus dependencias locales. | Replay y pruebas equivalentes en instancias independientes. |

Mejoras opcionales: ninguna identificada fuera de estas verificaciones en el alcance actual.

### 6. Juicio final

**Veredicto: BLOQUEADO.**

**Fundamento:** el modelo de datos es adecuado como base estructural y debe conservarse; el replay y los controles de acceso probados respaldan esa conclusión parcial. No existe evidencia suficiente para concluir que la solución conserva su integridad durante cambios de jerarquía y operaciones concurrentes ni para acreditar instalación autónoma y planes de consulta adecuados. No se ha demostrado una vulneración que justifique RECHAZADO.

**Conservar:** las seis entidades versionadas, el patrón espejo, las FK locales, la separación sellado/publicación y las protecciones RLS/ACL.

**Corregir o demostrar:** H01–H06 conforme a sus pruebas de aceptación. No tratar un riesgo no reproducido como defecto confirmado.

**Limitaciones:** evaluación histórica en chat, sin recibo oficial; no certifica producción, semántica de procesos, ni pruebas que no se ejecutaron.

**Recomendación:** completar evidencia y corregir observaciones antes de admitir el despliegue.

**Condición de reevaluación:** repetir la rúbrica sobre el HEAD exacto corregido, con evidencia verificable de las obligaciones pendientes y regresión sin fallos. El juicio no sustituye la autorización de despliegue.
