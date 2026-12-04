# Juicio integral candidato — JUEZ_DATOS V1.5 / PR #5064
## 1. Identificación
- Objeto: gobierno de procesos LF/SALY, HEAD `8b0fee9269eb0cf69ed091fbbd468f987e209a70`, PR abierto sin merge.
- Rúbrica local V1.5 SHA-256 `bd64012f8fe63a0cb4a905ae3b83c3e0f0e5679ed77837147a0e15e8818e1a20`.
- Alcance: 52 subcriterios; DDL espejo aditivo y QA. No juzga semántica de procesos ni autoriza despliegue.
- Juicio emitido por el mismo LLM en esta sesión, sin ejecución de una puerta oficial ni recibo autenticado; no se inventa hash de paquete sellado.
- E0: [PR #5064](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5064), HEAD arriba.
- E1: migración `supabase/migrations/20261204160000_lf_gobierno_procesos_espejo_lote1_v1.sql`, blob `e159bbdee96a741218da20324ba39c9a95f5e661`.
- E2: runner `sandbox/lf_contract_gate_test/nucleo_ci/run_pg17.py`, blob `e7bbed32f672b7e825ebf3d3a1f8d95d3a643c11`.
- E3: [PASE 47376990142](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/47376990142), job 145194607297: PG17.12, GOV_PROCESOS_EXACT_ROLLBACK_PASS, RLS_CONFIG/INSTANCIA_PASS en ambos, RLS_CLIENT/MUTATION/ROLLBACK_PASS, NUCLEO_CI_PASS 17/17. Los logs no acreditan otras pruebas.
- E4: lectura anterior de `saly.fn_nucleo_nodos_nivel_v1()` y trigger homólogo: control de nivel padre/hijos, no de procesos; riesgo pendiente de reproducción.
- E5: resguardos LF de construcción, instrucciones IG, EKB SEC-007, RLS-001, LF-AUTOTEST-MASKED-CONTROL-20261120-001, LF-RLS-REGLAS-VERSIONES-DISABLED-20261120-001 y LF-NUCLEO-ENGINE-PRODUCT-CONSTANTS-20261121-001.
- E6: consulta actual a information_schema.tables: 0 de las 12 tablas presentes en Supabase; no desplegado.
## 2. Evaluación por dimensión
| ID | Criterio | Aplicabilidad / resultado | Fundamento | Evidencia | Condición o recomendación |
|---|---|---|---|---|---|
| DAT-M01.01 | Necesidad de entidades | PASS | Las seis entidades separan identidad, versión, paso, versión del paso, pertenencia y arista; finalidad diferenciada en DDL. | E1,E2 | Conservar separación. |
| DAT-M01.02 | Normalización y redundancia | PASS | Claves compuestas y referencias a versiones evitan copiar títulos/descripciones en la composición; no se observa redundancia material en el modelo propuesto. | E1 | Conservar. |
| DAT-M01.03 | Reutilización | REVIEW | Se reutiliza nucleo_nodos y el candidato #4606 citado en DDL; falta inventario exhaustivo de modelos de procesos comparables. | E1 | Contrastar granularidad y ciclo de vida de estructuras existentes antes de consolidar. |
| DAT-M01.04 | Tipos y dominios | PASS | Identidades bigint, versiones y orden enteros positivos, estados acotados, marcas temporales y textos obligatorios; adecuado al alcance estructural. | E1 | Conservar; dominios futuros fuera de alcance. |
| DAT-M01.05 | Cardinalidad y opcionalidad | PASS | Un proceso admite varias versiones y pasos; cada arista referencia pasos de su misma versión; no se impone unicidad de destino. | E1,E3 | Conservar; semántica de ramificación corresponde a juez de procesos. |
| DAT-M01.06 | Separación de responsabilidades | PASS | Identidad, definición, composición y activación se distinguen; no se crea estado operativo en este lote. | E1 | Conservar. |
| DAT-M01.07 | Evolución del modelo | REVIEW | Separar pasos versionados facilita evolución, pero no se demuestra migración de una composición existente hacia un escenario de cambio autorizado. | E1 | Contrastar escenario de evolución sin modificar historia. |
| DAT-M01.08 | Simplicidad y proporcionalidad | PASS | Seis tablas responden a responsabilidades distintas y una plantilla evita mantener dos DDL; no se demuestra complejidad material innecesaria. | E1 | Conservar; no exigir simplificación arbitraria. |
| DAT-M01.09 | Autoridad del dato | PASS | Identidad de módulo referenciada localmente; definición de paso única por clave y versión; composición no duplica texto de paso. | E1 | Conservar. |
| DAT-M01.10 | Alternativas y trade-offs | REVIEW | La alternativa de reutilizar candidato #4606 está documentada en el encabezado; no se acredita comparación completa con modelos existentes. | E1 | Documentar trade-offs de alternativas materiales, no duplicar M01.03. |
| DAT-I01.01 | Identidad y unicidad | BLOCKED | PK y UNIQUE presentes, pero falta prueba específica de duplicado dentro del ámbito para identidades y códigos. | E1,E3 | Probar positivos y duplicados identificando restricción. |
| DAT-I01.02 | Integridad referencial | PASS | FK local y de versión, prueba de arista ajena rechazada por restricción identificada. | E1,E3 | Conservar; cambios indirectos tratados en I01.06. |
| DAT-I01.03 | Dominios y nulabilidad | BLOCKED | DDL contiene NOT NULL, CHECK y estados; solo se demuestra negativo de PUBLICADA, no conjunto de fronteras de dominio aplicables. | E1,E3 | Probar NULL, vacío y versión/orden inválido representativos. |
| DAT-I01.04 | Invariantes entre registros | PASS | Para el invariante estructural probado, el sellado incompleto falla y el completo pasa; no certifica semántica BPMN ni competencia. | E1,E3 | Conservar; ampliar escenarios en I01.06/C01.03. |
| DAT-I01.05 | Atomicidad y consistencia | PASS | Transacción de instalación exacta revierte y fixtures dejan cero filas; alcance limitado a instalación y ensayo, no operaciones futuras. | E1,E3 | Conservar. |
| DAT-I01.06 | Cambios indirectos | REVIEW | Guard MODULO solo en INSERT; FK conserva código, no nivel. Cambio posterior podría invalidar pertenencia; no hay reproducción de la carrera o actualización. | E1,E4 | Reproducir cambio de nivel y probar protección sin afectar jerarquía ajena. |
| DAT-S01.01 | Aislamiento de datos | BLOCKED | Denegación por anon/authenticated verificada; no existe matriz del futuro ejecutor ni prueba de separación entre operadores por negocio. | E1,E2,E3 | Definir roles de acceso antes de abrir puertas; probar límites efectivos. |
| DAT-S01.02 | Privilegios mínimos | PASS | ACL de tablas, secuencias y función de creación verificadas para tres roles; revocaciones explícitas. Alcance: objetos cerrados, no nuevos roles. | E1,E3 | Conservar y repetir readback cuando se instale. |
| DAT-S01.03 | Efectividad de RLS | BLOCKED | RLS 12/12 y lectura negativa comprobada; INSERT negativo solo en procesos_versiones; mutación solo en procesos. Log sobreexpresa cobertura. | E1,E2,E3 | Probar operaciones aplicables por tabla y rol, con mutación específica y reporte exacto. |
| DAT-S01.04 | Rutas indirectas | REVIEW | Funciones nuevas invoker y search_path fijo, revocaciones explícitas; comprobación de privilegios se limita a función de creación y secuencias, no inventario de rutas indirectas existentes. | E1 | Inventariar rutas privilegiadas y permisos efectivos; no asumir exposición. |
| DAT-S01.05 | Separación de autoridad | REVIEW | Comentario TRUNCATE promete protección incluso frente al dueño, que puede deshabilitar triggers; falta identificar separación del ejecutor futuro. | E1,E5 | Acotar afirmación; verificar ownership y capacidad DDL cuando se defina ejecutor. |
| DAT-S01.06 | Protección y exposición | BLOCKED | Campos libres de origen y actor pueden contener datos sensibles; clasificación y reglas de exposición no aportadas. | E1 | Confirmar clasificación y tratamiento de trazas, sin inventar requisitos. |
| DAT-V01.01 | Identidad y numeración | PASS | Identidad estable por PK; creación secuencial 1 y 2 comprobada. | E1,E3 | Conservar; concurrencia en C01.02. |
| DAT-V01.02 | Inmutabilidad histórica | BLOCKED | Triggers protegen identidad, pasos, versiones y composición; prueba directa solo cubre borrar transición sellada. Falta matriz de mutaciones aplicables. | E1,E3 | Probar UPDATE, DELETE, TRUNCATE y cambios de referencias con causas exactas. |
| DAT-V01.03 | Registro frente a vigencia | PASS | BORRADOR y SELLADA; inserción/actualización protegida, PUBLICADA rechazada; no se habilita publicación. | E1,E3 | Conservar distinción. |
| DAT-V01.04 | Vigencia y referencias exactas | PASS | Composición y aristas fijan versión exacta por FK; no consulta implícita a última versión en relaciones históricas. Vigencia temporal no es parte de este lote. | E1 | Conservar. |
| DAT-V01.05 | Linaje y auditoría | BLOCKED | Campos motivo, origen, actor y fecha existen para versión de proceso; no se demuestra identidad autenticada ni registro del sellado/paso según contrato futuro. | E1 | Precisar linaje requerido y probar writer autorizado cuando corresponda. |
| DAT-V01.06 | Corrección, retiro y recuperación | REVIEW | Nueva versión permite corrección sin borrar historia; falta ensayo completo de corrección y retiro. No confundir ausencia de publicación con incumplimiento actual. | E1,E3 | Demostrar nueva versión conservando la anterior; retiro según contrato futuro. |
| DAT-C01.01 | Pérdida de actualización | BLOCKED | FOR UPDATE en composición, pero no hay ensayo de dos editores de borrador ni detección de cambios incompatibles. | E1,E3 | Dos sesiones, readback y conflicto explícito según contrato. |
| DAT-C01.02 | Admisión y unicidad concurrente | BLOCKED | Numeración serializada por fila padre y PK; solo dos altas sucesivas, no concurrentes. | E1,E3 | Dos altas simultáneas con resultado y conteo final. |
| DAT-C01.03 | Invariantes y sellado concurrentes | BLOCKED | Bloqueo de versión y sellado estructural presentes; no se probaron intercalaciones ni snapshot bajo aislamiento soportado. | E1,E3 | Sellado contra edición en ambos órdenes y aislamiento declarado. |
| DAT-C01.04 | Orden de bloqueos | BLOCKED | No se acredita orden global de bloqueos para múltiples filas ni prueba de deadlock. | E1 | Competencia de operaciones relevantes con orden y diagnóstico. |
| DAT-C01.05 | Reintentos e idempotencia | N/A | El lote no expone API de reintentos ni efecto idempotente autorizado; contrato futuro debe evaluar esta propiedad al abrir escritor. | E1 | Reevaluar al incorporar ruta de escritura. |
| DAT-C01.06 | Aislamiento y progreso | BLOCKED | Sin evidencia de aislamiento, timeout efectivo o progreso frente a bloqueo; resguardo 13 aplicable a futura operación y pruebas concurrentes. | E1,E5 | Verificar configuración de espera y recuperación en ensayo concurrente. |
| DAT-P01.01 | Patrones de acceso | REVIEW | Consultas de sellado acotadas por proceso/versión; falta catálogo de accesos futuros, no exigir consultas inexistentes. | E1 | Inventariar accesos estructurales ahora y consumidores al habilitar. |
| DAT-P01.02 | Índices y planes | BLOCKED | PK soporta recorrido hacia delante; no hay EXPLAIN de recorrido inverso ni evidencia de índice apropiado en hacia_paso. | E1 | EXPLAIN con datos representativos y decidir índice según resultado. |
| DAT-P01.03 | Crecimiento y complejidad | BLOCKED | Recursión usa UNION que limita repetición de nodos, pero no se aportan tamaños representativos ni costo medido. | E1 | Ensayar grafos representativos según alcance, sin inventar SLA. |
| DAT-P01.04 | Costo de escritura | BLOCKED | Triggers e índices introducen costo; ninguna medición de escritura ni sellado. | E1,E3 | Medir operaciones estructurales representativas. |
| DAT-P01.05 | Consultas repetidas y transferencia | N/A | No existe servicio consumidor ni transferencia de datos en el alcance; recorrido de sellado evaluado en P01.02/03. | E1 | Reevaluar al integrar consultas de servicio. |
| DAT-P01.06 | Presupuesto y evidencia | N/A | No existe SLA ni volumen productivo aprobado para estas tablas vacías; no se certifica rendimiento productivo. | E1,E6 | Definir presupuesto al habilitar consumidores; no inventar límite. |
| DAT-A01.01 | Dependencias locales | PASS | FK a módulo local y FKs internas; comprobación explícita sin cruces entre schemas, funciones generadas con schema local. | E1,E3 | Conservar. |
| DAT-A01.02 | Paridad de definición | PASS | Plantilla común para DDL, funciones y RLS; paridad de columnas/restricciones verificada en ambos esquemas. | E1,E3 | Conservar; comparar catálogo completo al desplegar. |
| DAT-A01.03 | Configuración y datos de instancia | PASS | Plantilla usa nombre de instancia y no valores funcionales propios de producto; fixtures efímeros. | E1,E3,E5 | Conservar. |
| DAT-A01.04 | Instalación autónoma | BLOCKED | El archivo exacto itera lf_ops y saly y QA requiere ambos. El despliegue conjunto es autorizado, pero no acredita instalación independiente que exige la arquitectura global. | E1 | Probar artefacto instalable con un solo negocio y sus prerrequisitos, sin obligar al otro. |
| DAT-A01.05 | Exportación y restauración | BLOCKED | No hay exportación/restauración con relaciones e historia de una sola instancia; objetivo de portabilidad exige demostrarlo antes de certificar autonomía. | E1,E3 | Exportar fixture aislado y restaurar conservando identidad y referencias. |
| DAT-A01.06 | Evolución independiente | BLOCKED | Plantilla conjunta no prueba evolución aislada; falta contrato o ensayo de actualización de una instancia sin la otra. | E1 | Probar actualización aislada compatible con definiciones espejo. |
| DAT-D01.01 | Alcance y dependencias | PASS | Tres archivos del PR; migración añade objetos propios, runner y manifest. No modifica reglas ni Overall. Alcance limitado al diff revisado y declaración del PR. | E0,E1,E2 | Conservar; readback de dependencias al aplicar. |
| DAT-D01.02 | Compatibilidad y regresión | PASS | Suite núcleo 17/17 antes y después de rollback y negativo detectado en PG17. No demuestra consumidores no cubiertos. | E3 | Conservar evidencia acotada. |
| DAT-D01.03 | Preservación de datos | PASS | DDL aditivo sin transformación de filas previas; fixtures dejan cero registros. No se afirma validación de recuperación productiva. | E1,E3 | Conservar. |
| DAT-D01.04 | Instalación reproducible | PASS | Replay PG17.12 del cambio exacto, con predecesor y prueba de rollback, evidencia ligada al HEAD. | E0,E3 | Conservar. |
| DAT-D01.05 | Reversibilidad y recuperación | PASS | Rollback transaccional exacto sin tablas residuales; alcance es fallo de instalación antes de commit, no restauración post-commit. | E3 | No usar como prueba de restauración; A01.05 cubre transferencia. |
| DAT-D01.06 | Operabilidad del cambio | BLOCKED | No se aportan tiempos de bloqueo ni plan operativo para aplicar FK sobre jerarquía existente; entorno aislado no acredita ventana productiva. | E1,E3 | Verificar impacto de DDL y configuración de espera antes de despliegue. |

**Resumen:** {'PASS': 22, 'REVIEW': 8, 'BLOCKED': 19, 'N/A': 3}. Precedencia FAIL > BLOCKED > REVIEW > PASS. N/A no cuenta como PASS.
## 3. Fortalezas
- Modelo relacional versionado, sin duplicar jerarquía y con referencias locales.
- Plantilla espejo común y RLS/ACL explícitos.
- Rollback exacto y regresión de núcleo verificados.
## 4. Hallazgos
| ID | Criterio principal | Tipo | Impacto | Evidencia |
|---|---|---|---|---|
| H1 | I01.06 | Riesgo | Módulo puede cambiar de nivel tras vinculación; reproducir | E1,E4 |
| H2 | S01.03 | Evidencia insuficiente / reporte sobreexpresado | RLS no certificado en todas las operaciones | E2,E3 |
| H3 | C01.01–06 | Evidencia insuficiente | Sellado, numeración y edición simultánea no certificados | E1,E3 |
| H4 | A01.04–06 | Evidencia insuficiente | Instalador conjunto no demuestra autonomía | E1,E3 |
| H5 | P01.02–04 | Evidencia insuficiente | Costo de recorrido y escritura desconocido | E1,E3 |
| H6 | S01.05 | Riesgo | Dueño puede deshabilitar triggers; comentario excesivo | E1,E5 |
| H7 | D01.06 | Evidencia insuficiente | No se conoce impacto de bloqueo al instalar | E1,E3 |
Además, las filas REVIEW/BLOCKED de la sección 2 conservan los hallazgos complementarios y sus condiciones de aceptación. No son fallos demostrados.
## 5. Subsanación
| Prioridad | Acción | Aceptación |
|---|---|---|
| 1 | Reproducir H1 y proteger si se confirma | Cambio de nivel rechazado por control específico, también con concurrencia |
| 2 | Ampliar H2/H6 | Roles, operaciones y mutaciones aplicables; evidencia exacta sin prometer protección frente al owner |
| 3 | Resolver H3 | Dos sesiones reales; versiones únicas, no sellado inconsistente, conflicto visible y espera acotada |
| 4 | Resolver H4 | Instalación y actualización por instancia con dependencias locales; export/restore fixture |
| 5 | Resolver H5/H7 | Planes representativos, costo y evaluación de bloqueo; sin SLA inventado |
| 6 | Completar restantes BLOCKED/REVIEW | Pruebas y fuentes específicas de la sección 2; documentar aplicabilidad |
Mejoras opcionales: no se exige índice ni rediseño sin evidencia de necesidad. No se exige ampliar el alcance a publicación o runtime.
## 6. Juicio final
**BLOQUEADO.** La base estructural es razonable y debe conservarse. El candidato no tiene evidencia suficiente para aprobar integridad de ciclo de vida, seguridad, concurrencia, rendimiento estructural, autonomía y despliegue. El instalador conjunto se considera válido para el espejo autorizado, no prueba de una distribución independiente. No se emite FAIL por un requisito de empaquetado autónomo cuya exigibilidad en este lote no está fijada; si se exige al mismo archivo, la dependencia explícita de ambos esquemas incumple A01.04. No hay prueba de una fuga RLS ni de una carrera materializada. Corregir o demostrar condiciones de aceptación antes de reevaluar el HEAD exacto. No registrar como veredicto oficial ni usar como permiso de merge.
**Limitación:** revisión semántica manual en este contexto, no ejecución de selector, puerta de juez ni recibo oficial. No se ejecutaron nuevas pruebas PG17. No se modificaron GitHub, Supabase ni EKB. El informe usa el contrato humano; el JSON oficial no se fabrica sin descriptor sellado, candidato y obligaciones asignadas.
