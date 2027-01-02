# Índice del Harness

[Plan maestro](PLAN_MAESTRO.md) · [Reglas consolidadas](REGLAS_CONSOLIDADAS.md) · [Guías de consumo](consumo/) · [Arquitectura](arquitectura/)

[Consulta de versiones y guías por consumidor](consumo/indice_docx.md#consumidores)

Generado desde L09 y el Núcleo. [Consulta y regeneración](consumo/indice_docx.md). Una activación registrada no acredita vigencia. «Sin vínculo» indica que los datos no declaran una guía.

<!-- tareas:inicio -->
## Qué quieres hacer

Abre solo la sección enlazada. No hace falta leer la guía completa.

| Qué quiero hacer | Guía | Entrada a usar |
|---|---|---|
| Actualizar un perfil existente por Issue | [actualizar_un_perfil.md](consumo/actualizar_un_perfil.md#camino-normal) | Issue con lf-profile-resume-governed (abrir) y lf-profile-update-governed (lotes) |
| Corregir un envío de actualización de perfil | [actualizar_un_perfil.md](consumo/actualizar_un_perfil.md#errores) | Issue con lf-profile-update-governed |
| Pedir la ficha para programar una pantalla | [analista_ficha.md](consumo/analista_ficha.md#llamada) | Desde el perfil Analista |
| Cambiar la base de datos: función, tabla o datos | [cambiar_la_base.md](consumo/cambiar_la_base.md#camino-normal) | PR con migración y ready-to-merge |
| Cargar o cambiar un valor de config_global | [cambiar_la_base.md](consumo/cambiar_la_base.md#ejemplo-cargar-un-valor) | PR con migración y ready-to-merge |
| El Router respondió BLOCK_… a un pedido de cambio | [cambiar_la_base.md](consumo/cambiar_la_base.md#si-el-router-respondió-bloqueado) | La de tu caso: PR con migración o Issue |
| Validar un paso y leer su decisión | [carril_harness.md](consumo/carril_harness.md#192-validar-y-decidir) | Automático |
| Correr un perfil | [correr_un_perfil.md](consumo/correr_un_perfil.md#camino-normal-3-issues-y-3-lecturas) | Router (solo consulta) y luego Issue con lf-profile-resume-governed |
| Resolver un error al correr un perfil | [correr_un_perfil.md](consumo/correr_un_perfil.md#errores-ya-vistos) | Issue sobre la misma ejecución |
| Crear una skill nueva | [crear_o_actualizar_una_skill.md](consumo/crear_o_actualizar_una_skill.md#camino-normal) | Issue con lf-profile-resume-governed |
| Actualizar una skill existente | [crear_o_actualizar_una_skill.md](consumo/crear_o_actualizar_una_skill.md#camino-normal) | Issue con lf-profile-resume-governed |
| Corregir una creación o actualización de skill | [crear_o_actualizar_una_skill.md](consumo/crear_o_actualizar_una_skill.md#errores) | Issue con lf-profile-resume-governed |
| Avanzar una creación de perfil por lotes | [crear_por_lotes.md](consumo/crear_por_lotes.md#camino-normal) | Issue con lf-profile-resume-governed |
| Corregir un lote del Creator | [crear_por_lotes.md](consumo/crear_por_lotes.md#errores) | Issue con lf-profile-resume-governed |
| Retomar un paso frenado | [d07_reparacion.md](consumo/d07_reparacion.md#recuperación) | Issue sobre la misma ejecución, según el freno |
| Comprobar pérdidas de filas, totales duplicados y consumidores afectados | [data_impact_review.md](consumo/data_impact_review.md#revisar-el-impacto) | Perfil de Datos, lectura |
| Corregir una revisión de impacto de datos rechazada | [data_impact_review.md](consumo/data_impact_review.md#corregir-un-rechazo) | Perfil de Datos, lectura |
| Responder las dimensiones que toca a cada perfil | [dimensiones_por_perfil.md](consumo/dimensiones_por_perfil.md#cómo-se-contesta) | En el resultado del perfil |
| Regenerar este índice | [indice_docx.md](consumo/indice_docx.md#regeneración-y-reversión) | PR |
| Saber qué regla falta programar | [lo_programado.md](consumo/lo_programado.md#cómo-se-lee-en-dos-pasos) | Consulta SQL de solo lectura |
| Anotar que una regla ya se programó | [lo_programado.md](consumo/lo_programado.md#implementacion_registrar-issue-lf_nucleo_rule_request_v1) | Issue con lf-profile-resume-governed |
| Proponer un módulo | [modulos_como_datos.md](consumo/modulos_como_datos.md#modulo_proponer-issue-lf_nucleo_rule_request_v1) | Issue con lf-profile-resume-governed |
| Crear un perfil | [motor_de_perfiles.md](consumo/motor_de_perfiles.md#create-definicionjson---out-carpeta) | Programa local y luego PR |
| Revisar qué le falta a un perfil, skill o control nuevo | [motor_de_perfiles.md](consumo/motor_de_perfiles.md#birth---type-perfilskillcapacidadmetodocontrol---rows-filasjson---only-codigo-) | Programa local, solo lectura |
| Reparar o actualizar todos los perfiles | [motor_de_perfiles.md](consumo/motor_de_perfiles.md#2-qué-repara-el-recorrido) | Programa local y luego PR |
| Pedir una skill en una corrida existente | [pedir_una_skill.md](consumo/pedir_una_skill.md#camino-normal) | Issue con lf-profile-resume-governed |
| Corregir una invocación de skill rechazada | [pedir_una_skill.md](consumo/pedir_una_skill.md#errores) | Issue con lf-profile-resume-governed |
| Proponer una regla nueva o un cambio, sin publicarla | [proponer_una_regla.md](consumo/proponer_una_regla.md#camino-normal) | Issue con lf-profile-resume-governed |
| Corregir una propuesta rechazada | [proponer_una_regla.md](consumo/proponer_una_regla.md#errores) | Issue con lf-profile-resume-governed |
| Corregir una candidata devuelta de una regla ya publicada | [proponer_una_regla.md](consumo/proponer_una_regla.md#candidata-devuelta-de-una-regla-ya-publicada) | Issue con lf-profile-resume-governed |
| Revisar reglas de un módulo antes de proponer | [proponer_una_regla.md](consumo/proponer_una_regla.md#revisión-previa-local) | Programa local, sin envío |
| Preparar el siguiente paso de las reglas de un módulo | [proponer_una_regla.md](consumo/proponer_una_regla.md#siguiente-paso-local) | Programa local, sin envío |
| Juzgar una regla candidata | [reglas_como_datos.md](consumo/reglas_como_datos.md#15-acción-juzgar) | Issue con lf-profile-resume-governed |
| Publicar una regla | [reglas_como_datos.md](consumo/reglas_como_datos.md#16-acción-promover) | Issue con lf-profile-resume-governed |
| Deprecar una regla | [reglas_como_datos.md](consumo/reglas_como_datos.md#17-acción-deprecar) | Issue con lf-profile-resume-governed |
| Leer qué reglas rigen en un módulo | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | Consulta SQL de solo lectura |
| Consultar cuánto lleva esperando el CI | [reglas_como_datos.md](consumo/reglas_como_datos.md#activación-y-consulta) | Consulta SQL de solo lectura |
| Verificar qué render respalda las medidas de una pantalla SALY | [saly_creative_factory.md](consumo/saly_creative_factory.md#consulta-del-pedido) | Perfil UI, lectura |
| Comprobar el inventario visual y el estándar activo de SALY | [saly_visual_context_inventory.md](consumo/saly_visual_context_inventory.md#lectura-del-inventario) | Perfil UI, lectura |
| Habilitar un perfil nuevo en el selector | [selector_perfiles.md](consumo/selector_perfiles.md#selector-de-perfiles-cómo-entra-un-perfil-nuevo) | PR con migración y ready-to-merge |

## Qué hacer con un código

| Código | Sección |
|---|---|
| `ACTIVE_STANDARD_NOT_RESOLVED` | [saly_visual_context_inventory.md](consumo/saly_visual_context_inventory.md#lectura-del-inventario) |
| `BASIC_SKILL_OUTPUT_NOT_ACCEPTABLE` | [crear_o_actualizar_una_skill.md](consumo/crear_o_actualizar_una_skill.md#errores) |
| `BLOCKED_PARENT_EXECUTION_REQUIRED` | [actualizar_un_perfil.md](consumo/actualizar_un_perfil.md#errores) |
| `BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED` | [cambiar_la_base.md](consumo/cambiar_la_base.md#si-el-router-respondió-bloqueado) |
| `BLOCK_SCOPE_SEMANTICS_UNATTESTED` | [cambiar_la_base.md](consumo/cambiar_la_base.md#si-el-router-respondió-bloqueado) |
| `BLOCK_UNSTRUCTURED_MUTATION_INTENT_UNATTESTED` | [cambiar_la_base.md](consumo/cambiar_la_base.md#si-el-router-respondió-bloqueado) |
| `CREATOR_CONTINUATION_CHECKPOINT_INVALID` | [crear_por_lotes.md](consumo/crear_por_lotes.md#errores) |
| `CREATOR_NEXT_BATCH_CURSOR_MISMATCH_OR_AUTHORITY_BOUNDARY` | [crear_por_lotes.md](consumo/crear_por_lotes.md#errores) |
| `CREATOR_STEP_BATCH_INVALID` | [crear_por_lotes.md](consumo/crear_por_lotes.md#errores) |
| `CREATOR_STEP_BATCH_ITEM_UNSAFE` | [crear_por_lotes.md](consumo/crear_por_lotes.md#errores) |
| `CREATOR_STEP_BATCH_OUT_OF_ORDER` | [crear_por_lotes.md](consumo/crear_por_lotes.md#errores) |
| `CREATOR_STEP_BATCH_SCHEMA_INVALID` | [crear_por_lotes.md](consumo/crear_por_lotes.md#errores) |
| `EFFECT_NOT_READ_ONLY` | [data_impact_review.md](consumo/data_impact_review.md#corregir-un-rechazo) |
| `NUCLEO_DESCARTE_AUTORIDAD_NO_VIGENTE` | [proponer_una_regla.md](consumo/proponer_una_regla.md#candidata-devuelta-de-una-regla-ya-publicada) |
| `NUCLEO_DESCARTE_SIN_MOTIVO` | [proponer_una_regla.md](consumo/proponer_una_regla.md#candidata-devuelta-de-una-regla-ya-publicada) |
| `NUCLEO_OIDC_OWNER_REQUIRED` | [proponer_una_regla.md](consumo/proponer_una_regla.md#errores) |
| `NUCLEO_REQUEST_PIN_STALE` | [proponer_una_regla.md](consumo/proponer_una_regla.md#errores) |
| `NUCLEO_REQUEST_SCHEMA_INVALID` | [proponer_una_regla.md](consumo/proponer_una_regla.md#errores) |
| `POSITIVE_NEGATIVE_SCOPE_NOT_BOUND` | [cambiar_la_base.md](consumo/cambiar_la_base.md#si-el-router-respondió-bloqueado) |
| `PROFILE_GOVERNED_ISSUE_BODY_JSON_INVALID` | [proponer_una_regla.md](consumo/proponer_una_regla.md#errores) |
| `PROFILE_GOVERNED_ISSUE_BODY_MARKDOWN_FORBIDDEN` | [crear_o_actualizar_una_skill.md](consumo/crear_o_actualizar_una_skill.md#errores) |
| `PROFILE_HANDOFF_REQUIRED` | [actualizar_un_perfil.md](consumo/actualizar_un_perfil.md#errores) |
| `PROFILE_SKILL_INVOKE_REQUEST_INVALID` | [pedir_una_skill.md](consumo/pedir_una_skill.md#errores) |
| `PROFILE_SKILL_INVOKE_SCHEMA_INVALID` | [pedir_una_skill.md](consumo/pedir_una_skill.md#errores) |
| `PROFILE_SKILL_INVOKE_SEMANTIC_INVALID` | [pedir_una_skill.md](consumo/pedir_una_skill.md#errores) |
| `PROFILE_UPDATE_DESCRIPTOR_RESYNC_REQUIRED` | [actualizar_un_perfil.md](consumo/actualizar_un_perfil.md#errores) |
| `REVISION_SOLO_REGLA_CANDIDATA` | [proponer_una_regla.md](consumo/proponer_una_regla.md#candidata-devuelta-de-una-regla-ya-publicada) |
| `REVISION_TIENE_VERSION_PUBLICADA` | [proponer_una_regla.md](consumo/proponer_una_regla.md#candidata-devuelta-de-una-regla-ya-publicada) |
| `ROW_CONTENT_IN_INPUT` | [data_impact_review.md](consumo/data_impact_review.md#corregir-un-rechazo) |
| `RUNTIME_NOT_CURRENT` | [data_impact_review.md](consumo/data_impact_review.md#corregir-un-rechazo) |
| `SALY_CREATIVE_ORDER_ID_MISMATCH_REQUEST` | [saly_creative_factory.md](consumo/saly_creative_factory.md#consulta-del-pedido) |
| `SALY_INVENTORY_CALLER_AUTHORITY_FORBIDDEN` | [saly_visual_context_inventory.md](consumo/saly_visual_context_inventory.md#lectura-del-inventario) |
| `SALY_INVENTORY_OUTPUT_TYPE_INVALID` | [saly_visual_context_inventory.md](consumo/saly_visual_context_inventory.md#lectura-del-inventario) |
| `SALY_RENDER_ORDER_NOT_AUTHORIZED` | [saly_creative_factory.md](consumo/saly_creative_factory.md#consulta-del-pedido) |
| `SKILL_APPLICABILITY_NOT_ATTESTED` | [pedir_una_skill.md](consumo/pedir_una_skill.md#errores) |
| `SKILL_BUSINESS_POLICY_NOT_AUTHORIZED` | [pedir_una_skill.md](consumo/pedir_una_skill.md#errores) |
| `SKILL_CHILD_STEP_NOT_CLEAN` | [crear_por_lotes.md](consumo/crear_por_lotes.md#errores) |
| `SKILL_NATIVE_RESULT_REQUIRED` | [pedir_una_skill.md](consumo/pedir_una_skill.md#errores) |
| `SKILL_NOT_SELECTED_BY_DB_POLICY` | [pedir_una_skill.md](consumo/pedir_una_skill.md#errores) |
| `SKILL_PARENT_RUN_NOT_ACTIVE` | [pedir_una_skill.md](consumo/pedir_una_skill.md#errores) |
| `SKILL_RESULT_NOT_SUPPORTED_BY_SOURCES` | [data_impact_review.md](consumo/data_impact_review.md#corregir-un-rechazo) |
| `SKILL_SEMANTIC_DECISION_PENDING` | [pedir_una_skill.md](consumo/pedir_una_skill.md#errores) |
| `SKILL_STEP_BATCH_INVALID` | [crear_o_actualizar_una_skill.md](consumo/crear_o_actualizar_una_skill.md#errores) |
| `SKILL_STEP_BATCH_OUT_OF_ORDER` | [crear_o_actualizar_una_skill.md](consumo/crear_o_actualizar_una_skill.md#errores) |
| `SKILL_UPDATE_PARENT_TERMINAL_RECEIPT_INVALID` | [crear_o_actualizar_una_skill.md](consumo/crear_o_actualizar_una_skill.md#errores) |
| `UPDATE_ISSUE_PROOF_SAME_COMMIT` | [actualizar_un_perfil.md](consumo/actualizar_un_perfil.md#errores) |
| `UPDATE_ISSUE_SCHEMA_INVALID` | [actualizar_un_perfil.md](consumo/actualizar_un_perfil.md#errores) |
| `UPDATE_ISSUE_STEP_INVALID` | [actualizar_un_perfil.md](consumo/actualizar_un_perfil.md#errores) |
<!-- tareas:fin -->

## Revisiones de componentes (14)

| Pieza | Tipo | Versión | Estado | Guía | Versión de guía |
|---|---|---|---|---|---|
| CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1 | EVALUATOR | J18_CONTEXTUAL_REVIEW_V3 · 5756256f47b8 | Registrada | Sin vínculo | — |
| CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1 | EVALUATOR | J18_CONTEXTUAL_REVIEW_V3_1 · c9bee4a0fecc | Con activación registrada | Sin vínculo | — |
| ci_wait_age_seconds | FACT_PRODUCER | rev · f695016693ff | Con activación registrada | [reglas_como_datos.md](consumo/reglas_como_datos.md#activación-y-consulta) | — |
| public.lf_execution_facts_v1(text,text) | FACT_PRODUCER | rev · 7bf901951bb0 | Con activación registrada | Sin vínculo | — |
| public.lf_execution_facts_v1(text,text) | FACT_PRODUCER | rev · 95dc6bf68841 | Registrada | Sin vínculo | — |
| ACTUALIZACION_PERFIL_LF | OPERATION | rev · 60e7cff7b42c | Registrada | [motor_de_perfiles.md](consumo/motor_de_perfiles.md#2-qué-repara-el-recorrido) | — |
| ACTUALIZACION_PERFIL_LF | OPERATION | rev · 829479a3db76 | Registrada | [motor_de_perfiles.md](consumo/motor_de_perfiles.md#2-qué-repara-el-recorrido) | — |
| ACTUALIZACION_SKILL_LF | OPERATION | rev · 9e21d9015d03 | Registrada | [crear_o_actualizar_una_skill.md](consumo/crear_o_actualizar_una_skill.md#camino-normal) | — |
| CREACION_PERFIL_LF | OPERATION | rev · 1d836d9cf734 | Registrada | [motor_de_perfiles.md](consumo/motor_de_perfiles.md#create-definicionjson---out-carpeta) | — |
| CREACION_PERFIL_LF | OPERATION | rev · 992174964a40 | Registrada | [motor_de_perfiles.md](consumo/motor_de_perfiles.md#create-definicionjson---out-carpeta) | — |
| EJECUCION_PERFIL_LF | OPERATION | rev · 2e23bd33ba04 | Registrada | [correr_un_perfil.md](consumo/correr_un_perfil.md#camino-normal-3-issues-y-3-lecturas) | — |
| live_evidence_valid | VALIDATOR | rev · 16a3d09e8003 | Registrada | [carril_harness.md](consumo/carril_harness.md#192-validar-y-decidir) | — |
| live_step_pin_valid | VALIDATOR | rev · 92e9654b79ce | Registrada | [carril_harness.md](consumo/carril_harness.md#192-validar-y-decidir) | — |
| live_transition_valid | VALIDATOR | rev · 741aa3a5fb90 | Registrada | [carril_harness.md](consumo/carril_harness.md#192-validar-y-decidir) | — |

## Reglas publicadas sin fecha de fin (47)

| Pieza | Tipo | Versión | Estado | Guía | Versión de guía |
|---|---|---|---|---|---|
| ATOMIC_CHANGE_MANIFEST_EQUIVALENCE | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ATOMIC_QUEUE_ADMISSION_FAIRNESS | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ATOMIC_VERSION_LOCK_ORDER | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| AUTHORIZED_RESTRICTION_PROVENANCE | REGLA | 3 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| BOUNDED_TIMEOUT_GUARANTEED_EXIT | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CANONICAL_OPERATION_CLOCK | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CAPABILITY_PREFLIGHT_OBSERVED | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CAUSAL_EXPERIMENT_BEFORE_REPAIR | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CONTENT_FINDING_NONBLOCKING_FLOW | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CONTEXT_BUDGET_JIT | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CONTINUOUS_EXECUTION_ENFORCEMENT | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| DATABASE_ACCESS_ISOLATION | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| DERIVED_RELATION_SINGLE_SOURCE | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| DURABLE_GIT_SUPABASE_PERSISTENCE | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| DURABLE_RECOVERY_SINGLE_WRITER | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| EFFECTIVE_VERDICT_TRANSITIVE_INVALIDATION | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| EKB_PREVENTION_CLOSURE | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ENF_CI_PENDING | REGLA | 3 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ENF_CI_REJECTED | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ENF_CI_STALLED | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ENF_CI_UNDETERMINED_EXPIRED | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| EVIDENCE_ENVELOPE_INTEGRITY | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| FROZEN_OBLIGATION_COVERAGE | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| GOVERNED_ACTIVATION_CUTOVER | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| GOVERNED_SINGLE_WRITE_ROUTE | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| GROUNDED_JUDGMENT_EVIDENCE | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| INCREMENTAL_REUSE_FOCUSED_REPAIR | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| INSTANCE_CONFIG_NO_HARDCODE | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ISOLATED_THREAD_TRANSPORT | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| LEAST_PRIVILEGE_EXECUTION_BOUNDARY | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| LIVE_RULE_REFERENCE_REPLACEMENT | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| LOTIZATION_DURABLE_HANDOFF | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| MIGRATION_REPLAY_SOURCE_PARITY | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| NATIVE_EXECUTOR_PROVENANCE | REGLA | 3 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| NO_ZIP_MIGRATIONS | REGLA | 3 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| OPERATION_TERMINAL_READBACK | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| OPTIMIZATION_GATES_PARITY | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ORDERED_IDEMPOTENT_CALLBACK | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| PARENT_CHILD_RETURN_JOIN | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| SCHEDULED_AUTOMATION_LIVENESS | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| SCHEMA_FIRST_DURABLE_READBACK | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| SOURCE_AUTHORITY_RESOLUTION | REGLA | 3 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| SQL_EFFECT_SINGLE_INVOCATION | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| STAGE_APPROPRIATE_GENERIC_CONTRACT | REGLA | 3 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| UNBIASED_E2E_MUTATION_ORACLE | REGLA | 2 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| VERSIONED_CONTRACT_BOUNDARY | REGLA | 3 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ZERO_COST_ONLY | REGLA | 3 | PUBLICADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |

## Otras versiones de reglas (55)

| Pieza | Tipo | Versión | Estado | Guía | Versión de guía |
|---|---|---|---|---|---|
| ATOMIC_CHANGE_MANIFEST_EQUIVALENCE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ATOMIC_QUEUE_ADMISSION_FAIRNESS | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ATOMIC_VERSION_LOCK_ORDER | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| AUTHORIZED_RESTRICTION_PROVENANCE | REGLA | 2 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| AUTHORIZED_RESTRICTION_PROVENANCE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| BOUNDED_TIMEOUT_GUARANTEED_EXIT | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CANONICAL_OPERATION_CLOCK | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CAPABILITY_PREFLIGHT_OBSERVED | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CAUSAL_EXPERIMENT_BEFORE_REPAIR | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CONTENT_FINDING_NONBLOCKING_FLOW | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CONTEXT_BUDGET_JIT | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| CONTINUOUS_EXECUTION_ENFORCEMENT | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| DATABASE_ACCESS_ISOLATION | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| DERIVED_RELATION_SINGLE_SOURCE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| DURABLE_GIT_SUPABASE_PERSISTENCE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| DURABLE_RECOVERY_SINGLE_WRITER | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| EFFECTIVE_VERDICT_TRANSITIVE_INVALIDATION | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| EKB_PREVENTION_CLOSURE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ENF_CI_PENDING | REGLA | 2 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ENF_CI_PENDING | REGLA | 1 | DESCARTADA | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ENF_CI_REJECTED | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ENF_CI_STALLED | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ENF_CI_UNDETERMINED_EXPIRED | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| EVIDENCE_ENVELOPE_INTEGRITY | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| FROZEN_OBLIGATION_COVERAGE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| GOVERNED_ACTIVATION_CUTOVER | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| GOVERNED_SINGLE_WRITE_ROUTE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| GROUNDED_JUDGMENT_EVIDENCE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| INCREMENTAL_REUSE_FOCUSED_REPAIR | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| INSTANCE_CONFIG_NO_HARDCODE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ISOLATED_THREAD_TRANSPORT | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| LEAST_PRIVILEGE_EXECUTION_BOUNDARY | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| LIVE_RULE_REFERENCE_REPLACEMENT | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| LOTIZATION_DURABLE_HANDOFF | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| MIGRATION_REPLAY_SOURCE_PARITY | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| NATIVE_EXECUTOR_PROVENANCE | REGLA | 2 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| NATIVE_EXECUTOR_PROVENANCE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| NO_ZIP_MIGRATIONS | REGLA | 2 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| NO_ZIP_MIGRATIONS | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| OPERATION_TERMINAL_READBACK | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| OPTIMIZATION_GATES_PARITY | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ORDERED_IDEMPOTENT_CALLBACK | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| PARENT_CHILD_RETURN_JOIN | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| SCHEDULED_AUTOMATION_LIVENESS | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| SCHEMA_FIRST_DURABLE_READBACK | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| SOURCE_AUTHORITY_RESOLUTION | REGLA | 2 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| SOURCE_AUTHORITY_RESOLUTION | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| SQL_EFFECT_SINGLE_INVOCATION | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| STAGE_APPROPRIATE_GENERIC_CONTRACT | REGLA | 2 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| STAGE_APPROPRIATE_GENERIC_CONTRACT | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| UNBIASED_E2E_MUTATION_ORACLE | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| VERSIONED_CONTRACT_BOUNDARY | REGLA | 2 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| VERSIONED_CONTRACT_BOUNDARY | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ZERO_COST_ONLY | REGLA | 2 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
| ZERO_COST_ONLY | REGLA | 1 | PUBLICADA · con fecha de fin | [reglas_como_datos.md](consumo/reglas_como_datos.md#18-plataformanucleo_reglas_efectivas_v1) | — |
