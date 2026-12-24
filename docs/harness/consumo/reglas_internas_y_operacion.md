# Reglas internas y operación de los negocios

Las 43 reglas FIJA de `plataforma` dicen cómo se construye y se corre el Harness. No limitan lo que un negocio hace con sus usuarios. Decisión del dueño, 23/12/2026.

**Dónde vive cada una.** `plataforma` es el catálogo interno. `saly` y `lf_ops` son los catálogos de cada negocio. Una regla de operación, como un tope de gasto en SMS, se propone en el catálogo del negocio (`negocio` en la solicitud, ver [reglas como datos](reglas_como_datos.md)).

**Costo cero (ZERO_COST_ONLY v4, vigente desde el 23/12/2026).** Alcanza al modelo que ejecuta un perfil y a las piezas del Harness. No alcanza a los servicios que contrata un negocio (SMS, correo, pasarelas, dispersión). Un perfil que analiza o diseña uno de esos servicios no está gastando.

| Código | Acción |
|---|---|
| `RUNTIME_CONFIG_MODEL_COST_NOT_ZERO` | Ejecutar el perfil con el modelo de la conversación nativa autorizada y reintentar el mismo paso. No cambiar a un proveedor de pago. |

El código está en el catálogo para la ficha de la regla. ZERO_COST_ONLY sigue sin hechos conectados, así que ningún paso lo devuelve hoy. El freno vigente es la admisión del ejecutor.

**Grupos.** A, conectar. B, ya cubierta al iniciar un perfil. C, dejar de exigirla en perfiles después de confirmar qué otro control la cubre. D, criterio de revisión.

**Grupo A, comprobado en Supabase el 24/12/2026 (Claude, sin perfil revisor).** Tres de las cuatro ya tienen control. OPERATION_TERMINAL_READBACK: el cierre exige los 11 pasos limpios y un recibo terminal. VERSIONED_CONTRACT_BOUNDARY: 131 de 131 ejecuciones completadas desde el 20/12 tienen contrato y política fijados. SOURCE_AUTHORITY_RESOLUTION: 149 de 149 pasos 30 tienen huella de la fuente del perfil, y 17 de 17 muestreadas coinciden con GitHub. Faltaba PARENT_CHILD_RETURN_JOIN: 2 de 38 perfiles cerraron con una operación hija abierta. El dueño aprobó conectarla el 24/12 (00:25 Lima) y la regla `ENF_PROFILE_CHILD_CLOSED` v1 rige desde las 06:58, ver [guía §1.9.6](carril_harness.md).

**Grupo C, comprobado el mismo día.** Ningún perfil las pide: D06 solo evalúa reglas con un hecho calculado por el servidor. No se deprecan, porque eso las retira también de CI y del Train.

## Nueve que no deben pasar a la operación

| Regla | Para qué se usa | Qué pasaría si se aplicara a SALY | Grupo |
|---|---|---|---|
| ZERO_COST_ONLY | Correr los perfiles sin pagar un modelo por consumo | Frenaría SMS, Brevo, pasarelas y dispersión | B |
| NATIVE_EXECUTOR_PROVENANCE | Que el perfil corra en la conversación de GPT o Claude | Impediría que SALY use una IA por API | B |
| NO_ZIP_MIGRATIONS | Buscar los cambios de base en su fuente y no en un comprimido | Impediría entregar en ZIP una descarga pesada | C |
| GOVERNED_SINGLE_WRITE_ROUTE | Que todo cambio de estructura pase por revisión | Un abono no puede esperar una revisión de código | C |
| SOURCE_AUTHORITY_RESOLUTION | Que un perfil lea la fuente oficial y no una copia | Rechazaría el Excel de una empresa o el archivo de un banco | A |
| DURABLE_GIT_SUPABASE_PERSISTENCE | Guardar código en GitHub y estado en Supabase | Los documentos de usuarios no van a GitHub | D |
| CONTINUOUS_EXECUTION_ENFORCEMENT | Que un perfil no se detenga entre pasos | Saltaría la aprobación de un lote o un abono | D |
| CONTENT_FINDING_NONBLOCKING_FLOW | Seguir el análisis aunque aparezca un defecto | Chocaría con el rechazo de registros en la carga masiva | D |
| SCHEDULED_AUTOMATION_LIVENESS | No apagar una tarea programada por un error pasajero | Un proceso de dinero con fallas puede necesitar una pausa | D |

## Trece prácticas que un negocio también necesita, con reglas propias

| Regla | Para qué se usa | Ejemplo en SALY | Grupo |
|---|---|---|---|
| ORDERED_IDEMPOTENT_CALLBACK | Procesar una sola vez un aviso repetido | El banco confirma dos veces el mismo abono | C |
| SQL_EFFECT_SINGLE_INVOCATION | Que una función con efecto corra una vez | Registrar un abono una sola vez | C |
| VERSIONED_CONTRACT_BOUNDARY | Revisar campos y tipos antes de cualquier efecto | Rechazar una solicitud sin cuenta | A |
| ATOMIC_QUEUE_ADMISSION_FAIRNESS | Repartir trabajos sin duplicar ni saturar | Procesar una carga por sublotes | C |
| ATOMIC_VERSION_LOCK_ORDER | Evitar que dos cambios se pisen | Dos personas atienden la misma solicitud | C |
| DURABLE_RECOVERY_SINGLE_WRITER | Retomar una tarea caída sin repetir su efecto | Reanudar un abono de resultado incierto | D |
| BOUNDED_TIMEOUT_GUARANTEED_EXIT | Que nada espere para siempre | El banco no responde | D |
| CANONICAL_OPERATION_CLOCK | Usar la misma hora en toda la operación | Vencimiento de un código o de un corte | C |
| DATABASE_ACCESS_ISOLATION | Que cada quien vea solo lo suyo | Una empresa no ve empleados de otra | C |
| LEAST_PRIVILEGE_EXECUTION_BOUNDARY | Dar solo el permiso necesario y cuidar claves | La clave de Brevo no se muestra | D |
| DERIVED_RELATION_SINGLE_SOURCE | Calcular en vez de copiar a mano | El saldo sale de sus movimientos | C |
| INSTANCE_CONFIG_NO_HARDCODE | No escribir límites dentro del código | Tope de adelanto por empresa | C |
| ISOLATED_THREAD_TRANSPORT | Que dos procesos no alteren el mismo dato | Dos sublotes en paralelo | C |

## Veintiuna solo internas

| Regla | Para qué se usa | Grupo |
|---|---|---|
| OPERATION_TERMINAL_READBACK | No dar por cerrada una corrida sin leer su resultado | A |
| PARENT_CHILD_RETURN_JOIN | Que una skill devuelva su resultado al perfil que la llamó | A |
| SCHEMA_FIRST_DURABLE_READBACK | Mirar la tabla real antes de escribir en ella | C |
| ATOMIC_CHANGE_MANIFEST_EQUIVALENCE | Cambiar juntos el código, sus huellas y sus pruebas | C |
| MIGRATION_REPLAY_SOURCE_PARITY | Probar un cambio de base y su recuperación | C |
| UNBIASED_E2E_MUTATION_ORACLE | Que una prueba detecte fallas de verdad | C |
| LIVE_RULE_REFERENCE_REPLACEMENT | Cambiar una regla sin dejar un hueco | C |
| OPTIMIZATION_GATES_PARITY | Acelerar sin quitar revisiones | C |
| GOVERNED_ACTIVATION_CUTOVER | Distinguir publicar de activar | C |
| STAGE_APPROPRIATE_GENERIC_CONTRACT | Pedir cada evidencia en su momento | D |
| CAPABILITY_PREFLIGHT_OBSERVED | Probar el acceso antes de empezar | D |
| EVIDENCE_ENVELOPE_INTEGRITY | Que un recibo no se pueda alterar | D |
| CONTEXT_BUDGET_JIT | Leer solo lo necesario | D |
| LOTIZATION_DURABLE_HANDOFF | Dividir y traspasar trabajos largos | D |
| INCREMENTAL_REUSE_FOCUSED_REPAIR | Reparar solo lo afectado | D |
| EKB_PREVENTION_CLOSURE | Consultar y registrar errores conocidos | D |
| EFFECTIVE_VERDICT_TRANSITIVE_INVALIDATION | No usar un visto bueno vencido | D |
| AUTHORIZED_RESTRICTION_PROVENANCE | Que nadie invente restricciones | D |
| CAUSAL_EXPERIMENT_BEFORE_REPAIR | Comprobar la causa antes de cambiar algo | D |
| FROZEN_OBLIGATION_COVERAGE | Definir qué se revisa antes de ver resultados | D |
| GROUNDED_JUDGMENT_EVIDENCE | Que el revisor muestre en qué se basa | D |

La clasificación es de Claude, por el texto completo de cada regla. Ningún perfil la revisó. Falta cotejar las trece con el catálogo de SALY.
