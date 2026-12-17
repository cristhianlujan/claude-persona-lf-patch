# Creator flexible — contrato de consumo

Estado: **documentación de consumo candidata**, corte de evidencia 2026-12-16 (Lima). No instala funciones, permisos, reglas ni operaciones. Punto 9 del checklist del dueño: cada siguiente PR de esta familia debe actualizar este documento con interfaces, procedimiento, errores, ciclo de vida, estado de publicación y evidencia del SHA exacto. No aprobar una pieza sin su documentación estructurada. La autoridad operativa sigue siendo la fuente publicada, no este documento.

## 1. Para quién es

- **Profile Creator (otro proyecto):** descubre contratos y dependencias; construye el candidato y solicita la ruta gobernada de materialización, sin asumir que los adaptadores pendientes estén instalados.
- **Perfiles existentes:** conservan su revisión, permisos y ejecuciones en curso; pueden adoptar suscripciones compatibles mediante la revisión gobernada del perfil.
- **Constructor de pasos, skills y habilidades (capabilities):** declara identidad, contrato, interfaz, dependencias, fuentes, pruebas y sucesión; reutiliza L09, catálogos y Núcleo.
- **Jueces:** reciben el plan, los dominios de validación, los pins y la evidencia; juzgan después de los controles deterministas y no otorgan autoridad de efecto.

## 2. Qué resuelve

Separa identidad estable de orden y dependencias, para evolucionar pasos sin reconstruir toda la cadena.
Descubre skills por criterio y habilidades por major, conservando límites de autoridad, versiones y evidencia.
Permite medir visibilidad e invalidación selectiva sin alterar pins históricos ni activar automáticamente cambios.

### Estado comprobado de las piezas

| Pieza | Estado GitHub al corte | Fuente exacta |
|---|---|---|
| R02: tipos OPERATION_STEP / SKILL | Publicado (merge) | [#6034, 3a1fcc0e](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6034); [SQL](../../../supabase/migrations/20261217001500_lf_creator_flexible_r02_v1.sql) |
| R03: grafo y plan | Publicado (merge) | [#6035, 9674afcf](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6035); [SQL](../../../supabase/migrations/20261217003000_lf_creator_flexible_r03_v1.sql) |
| R06: suscripción de skills | Candidato, no merge; marcar publicado solo tras Train y readback | [#6036](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6036), [SQL cb2adada](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/cb2adada7cde99dfb495341d9fd6988b0d28a5d7/supabase/migrations/20261217013000_lf_creator_flexible_r06_v1.sql) |
| R08: habilidad @major y nodo | Candidato, no merge | [#6038](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6038), [SQL 45690d85](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/45690d852d5baeba32bd1e2665fc7d2116ec6052/supabase/migrations/20261217010000_lf_creator_flexible_r08_v1.sql) |
| R04: Merkle y pins | Candidato, no merge | [#6040](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6040), [SQL a1ace951](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/a1ace951136cc23b0aa5286ff88cf0b4ea2bb629/supabase/migrations/20261217011500_lf_creator_flexible_r04_v1.sql) |
| R09: recibos y métrica | Candidato, no merge; depende de R06 | [#6042](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6042), [SQL a9f0271f](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/a9f0271fa469fadce4cb647a2b261d64245bfb62/supabase/migrations/20261217020000_lf_creator_flexible_r09_v1.sql); [PASE 5/5, R09_BRIDGE_REGRESSION_PASS](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49960915578/job/153995678020) |

R02/R03 constan además en el catálogo de funciones observado de Supabase; el merge de un candidato no sustituye el readback de su materialización. R09 debe reconciliar su base con main después de R06; el PASS indicado corresponde al SHA fijado, no acredita el siguiente HEAD ni el merge gate. No se anuncian capacidades pendientes como activas.

## 3. Cómo se consume

### Contrato común

Son interfaces de consumo, no necesariamente funciones del esquema public. Todas las nueve son lecturas STABLE y no conceden permiso de ejecución de pasos, modificación ni efecto. Los ejemplos expresan invocaciones SQL tipadas desde el contexto interno autorizado; no son comandos para que el usuario escriba directamente en producción. **No exponer como RPC ni elevar privilegios**. En R03/R04/R08 se revoca EXECUTE a PUBLIC, anon, authenticated y service_role; el consumo queda limitado al propietario/contexto interno autorizado, sin adaptador de acceso externo acreditado. R06/R09 conceden EXECUTE de las lecturas indicadas a service_role, no al cliente. Se requiere además acceso al esquema y a las fuentes bajo las reglas de la ruta correspondiente.

En los resultados JSONB, el esquema descrito abajo corresponde a las claves y tipos de la implementación; no implica que exista un esquema G05 independiente para cada proyección. Estructura común de validation_report: {verdict: PASS|FAIL, domains: objeto de estados por dominio, failures: [{domain, code, action, detail?}], failure_count: entero, domains_not_run: array}. Algunos dominios dependientes pueden quedar NOT_RUN; no interpretar eso como PASS. Evaluar el reporte entero antes de usar resultados. Ante FAIL, no usar arrays vacíos, null, ready=false ni proyecciones parciales como aceptación. No enviar a un juez cognitivo hasta que la capa determinista aplicable esté en PASS. Los ejemplos de identidades son ilustrativos, no registros existentes.

### 3.1 R03 — plan y grafo (publicados)

**private.creator_plan_v1(p_operation_code text) → jsonb.** Entrada: código canónico de operación. Devuelve exactamente el grafo de abajo más schema_version="LF_CREATOR_PLAN_V1", ready:boolean (veredicto PASS), effect_authority:false. No ejecuta, no crea pins, no altera jueces. Permisos: internos restringidos (véase contrato común). Consumir solo con ready=true y reporte PASS.

**private.lf_creator_step_graph_v1(p_operation_code text) → jsonb.** Entrada: mismo código. Salida: {operation_code:text, steps:array, edges:array, validation_report:object}. Cada steps[] contiene step_order:int (identidad estable), step_id:text, execution_order:int (posición), interface_major:int, mini_judge_code:text|null, judges:array de códigos activos, input_required:JSONB original, inputs:array de {key,from_step,major} (los inputs legacy externos pueden tener productor/major null). edges[]: {consumer:int,producer:int,key:text,major:int,mode:"EXPLICIT"|"LEGACY_ALL_PREVIOUS"}. Orden de salida por execution_order; la identidad es operation_code/step_order, no la posición. Fuentes: lf_operation_step_contracts y lf_operation_step_judge_bindings activos. Estados activos del paso: ACTIVE_ENFORCEMENT, ACTIVE, ACTIVO. Permisos internos restringidos. Ejemplo de input explícito: `[{"key":"context","from_step":20,"major":1}]`. El formato anterior de string, array de strings o mapa de objetos conserva dependencias conservadoras con todos los pasos anteriores; el primero recibe entradas externas. R04 propone una nueva implementación equivalente del grafo desde material exacto, no un cambio del contrato de consumo R03.

### 3.2 R04 — revisión, pins e invalidación (candidatos)

**public.lf_operation_revision_sha256_v2(p_operation_code text) → text|null.** Hash hexadecimal de 64 caracteres de las revisiones Merkle de pasos ordenados, o null si la proyección falla. No sustituye el hash v1 de operación completa: el material no-step se guarda como non_step_sha256 en private.lf_operation_revision_projection_v2(text). Consultar el reporte de esa proyección para diagnosticar null. Permisos internos restringidos aunque esté en public.

**private.creator_step_invalidated_v1(p_execution_id text) → jsonb.** Entrada: ID real de ejecución. Salida {execution_id,operation_code,effect_authority:false,pinned_revision_sha256_v2:text|null,current_revision_sha256_v2:text|null,non_step_changed:boolean,invalidated_steps:[{step_order:int,step_id:text,reason:"ADDED"|"REMOVED"|"DIRECT"|"DEPENDENCY"}],validation_report}. DIRECT: cambia componente o conjunto de productores; DEPENDENCY: cambia hash por ancestro. Si falla el pin o la proyección actual no hay lista utilizable. No_step_changed exige revisar v1 por separado; no omitirlo. Permisos internos restringidos. No reejecuta pasos ni modifica cursor.

**public.lf_creator_pinned_context_v2(p_execution_id text) → jsonb.** Entrada: ejecución real; salida {schema_version:"LF_CREATOR_PINNED_CONTEXT_V2",legacy_context:jsonb|null,legacy_context_accepted:boolean,step_pins:object,pinned_revision_sha256_v2:text|null,invalidation:object,validation_report:object,effect_authority:false}. step_pins indexado por step_order; cada valor contiene step_order, step_id, execution_order, component_revision_sha256, revision_sha256 y producer_steps:int[]. Leer también invalidation.validation_report y legacy_context_accepted; un PASS de pins no relaja guardas v1. Fuentes: historial Creator autenticado o pin OPERATION_REVISION_AT_ADMISSION único con material archivado exacto o vivo con hash idéntico. No reconstruir pins con estado actual distinto; no backfill. Permisos internos restringidos. V2 diagnóstico/opt-in hasta corte gobernado.

### 3.3 R06 — resolución de skills (candidato)

**private.skill_resolve_v1(p_profile_code text,p_channel text[,p_ctx jsonb]) → jsonb.** Dos sobrecargas; la de dos argumentos usa {}. Entradas: identidad CURRENT y canal autorizado; contexto opcional con input.execution_id y request_text, cotejados con padre activo y handoff real para descubrir políticas de negocio. No inventar contexto. Salida {profile_code,channel,effect_authority:false,skills:array,validation_report}. Cada elemento incluye skill_code, selection_mode, required_operation, allowed_effects, owner_decision_required, applicability_contract, enabled, reason:"EXPLICIT"|"SUBSCRIPTION", policy_skill_code, catalog_status, effect, catalog_operation, handler_fn, input_required, descriptor_status, descriptor, source_revision y source_ref. READY/CURRENT y fuente de revisión válida son obligatorias; el resultado de resolución no es una selección semántica ni invocación. EXECUTE para service_role; no clientes.

Política declarativa en la fuente existente public.lf_skill_selector_policy_v1: skill_code exacto o prefijo terminal * (incluido *), channels, required_operation, allowed_effects, selection_mode (SEMANTIC_OPTIONAL o DETERMINISTIC_REQUIRED), enabled, applicability_contract, policy_evidence_ref, owner_decision_required. Para suscripción, applicability_contract contiene `{"subscription":{"channels":["<canal autorizado>"],"allowed_effects":["READ_ONLY"],"domains":["<dominio>"],"tags":["<tag>"]}}`. Las cuatro listas son no vacías de strings; channels y effects están limitados al catálogo vigente. El descriptor CURRENT debe tener schema_version LF_SKILL_SELECTION_DESCRIPTOR_V1, domain y tags que incluyan todos los solicitados. La fila exacta prevalece incluso deshabilitada; una coincidencia de patrón deshabilitada veta otras coincidencias; entre habilitadas se elige el prefijo más largo. No se usan patrones para ampliar límites por negocio. Las políticas exactas conservan su contexto de negocio validado. Resolver no habilita WRITE_GOVERNED ni evita autorización del dueño. Usar el selector contextual y binder/bridge ya existentes, no llamar handlers por el nombre devuelto.

### 3.4 R08 — habilidades y herencia (candidatos)

**private.capability_resolve_v1(p_profile_spec jsonb) → jsonb.** Entrada {profile_code:text,capabilities:[text en formato "CODIGO@major"],execution_id?:text}. Major es entero no negativo escrito sin ceros iniciales. Sin ejecución: busca versiones RELEASED de la línea promovida, escoge la mayor versión compatible del major solicitado; no cualquier versión del registro. Con ejecución: exige identidad exacta del perfil y el binding BOUND/PINNED con versión, hash y major exactos; una ejecución no admite dos majors del mismo código. Salida {schema_version:"LF_CAPABILITY_PROFILE_RESOLUTION_V1",profile_code,effect_authority:false,l09_capability_type_registered:boolean,capabilities:[{reference,capability_code,major:int,version,manifest_sha256,resolution:"PROMOTED_VERSION_LINEAGE"|"PINNED_BINDING"}],validation_report}. Permisos internos restringidos. No promueve ni enlaza; CAPABILITY aún no está registrado como tipo de ejecución L09 en este candidato, usa la autoridad nativa de versiones.

**private.lf_creator_profile_node_template_v1(p_profile_code text,p_scope_node text) → jsonb.** Entrada: código de perfil canónico alfanumérico con guion/underscore y padre real de Núcleo (GLOBAL, AMBITO o MODULO). Salida {schema_version:"LF_PROFILE_NODE_TEMPLATE_V1",effect_authority:false,node:{codigo:"PERFIL."+profile_code,padre,nivel,pantalla_id:null,nota}|null,inheritance:"HEREDA",validation_report}. Nivel derivado GLOBAL→AMBITO, AMBITO→MODULO, MODULO→COMPONENTE. Nodo existente con mismo padre/nivel es compatible; conflicto bloquea. No escribe plataforma.nucleo_nodos ni copia reglas. Permisos internos restringidos. El cierre gobernado del Creator debe materializarlo con el escritor vigente de Núcleo; esa integración no la instala R08.

### 3.5 R09 — métrica de suscripción (candidato)

**private.lf_skill_subscription_metrics_v1(p_profile_code text,p_channel text,p_ctx jsonb DEFAULT '{}') → jsonb.** Entradas como R06. Permisos: EXECUTE service_role, no clientes. Salida {profile_code,channel,status:"READY"|"BLOCKED",visible_count:int|null,subscription_count:int|null,skills:[{skill_code,reason,descriptor_revision,first_seen_at:timestamp|null,first_descriptor_revision:text|null}],historical_subscriptions:[{skill_code,first_seen_at:timestamp,descriptor_revision,descriptor_version,currently_subscribed:boolean}],validation_report,effect_authority:false}. Conteos distintos por skill. Sin observación persistida, first_seen_at=null: visibilidad no prueba consumo. El primer registro por perfil/canal/skill se deriva del menor recorded_at observado; no es fecha de alta del catálogo. Retiro conserva histórico, currently_subscribed=false. FAIL de resolución o integridad deja conteos null y listas vacías. No registra observaciones al consultar.

El recibo SUBSCRIPTION_OBSERVED reutiliza public.lf_profile_skill_late_receipt_v1 (PK parent_execution_id,skill_code,receipt_kind), con finding_code SKILL_SUBSCRIPTION_OBSERVED, causa, selection_sha256 y selection_receipt con identidad perfil/canal/skill, reason, criterio/política, revisión y versión descriptor. recorded_at lo fija PostgreSQL; invocación NOT_INVOKED, invocation_result={}. El recorder privado VOLATILE no tiene EXECUTE para service_role: solo lo llaman los escritores autorizados binder y native bridge con plan derivado por servidor. Las lecturas y previews no escriben. Reintento de mismo padre/skill conserva el recibo original; DISPATCH y TERMINAL conservan semántica anterior. No confundir con el recibo de invocación R07.

## 4. Procedimientos paso a paso (automatización gobernada)

Cada flujo es una secuencia para el ejecutor/Creator, no una lista de acciones manuales en consola. Entrada común: mandato autorizado, operación/perfil exacto, revisión de partida, cambio solicitado y pruebas. Salida común: propuesta versionada → validaciones deterministas completas → calificación/juez si aplica → Train autorizado → readback de fuente, revisión, activación y consumidores. Reutilizar el contrato y escritor vigente de cada fuente; nunca insertar/actualizar tablas directamente fuera del Train ni fabricar recibos. Si no hay escritor gobernado o adaptador acreditado, reportar BLOCKED con código real de la capa y acción; **no improvisar un RPC ni completar una transición inexistente**. La autorización de publicación y efectos continúa separada. Las etapas de integración aún no construidas se señalan expresamente.

### 4.1 Agregar un paso y ordenarlo

1. Resolver operación y plan R03, fijar revisión v1 y listado activo.
2. Construir contrato en fuente lf_operation_step_contracts con step_order nuevo e inmutable, step_id único, execution_order inequívoco, input/output, condiciones de paso/fallo/bloqueo, juez/evidencia y transiciones. No reutilizar identidad retirada.
3. Proyectar OPERATION_STEP con identidad operación/step_order, contrato LF_OPERATION_STEP_CONTRACT_V1 y material de implementación exacto (resolver_ref, execution_sql). R02 expone validadores/bindings; no ejecuta ese SQL.
4. Evaluar grafo completo sobre candidato en PG17; validar dependencias, transición, jueces, compatibilidad y pins. Registrar revisión y calificar/activar por L09 y Train, no por el plan. R02 no siembra revisiones ni instala un escritor de pasos de Creator.
5. Readback plan PASS, orden e identidad, revisión activa y pins antiguos intactos. No promover un consumidor selectivo R04 hasta su corte.

### 4.2 Declarar dependencias from_step

1. Recuperar contrato del productor y su major; el consumidor declara en input_required objetos exactos {key:string,from_step:int,major:int positivo}, sin claves extra.
2. Validar existencia, actividad, major, orden productor anterior y ausencia de ciclos con R03. No convertir entradas externas en productores inventados.
3. Probar caso positivo y negativo, y preservar legado; proponer revisión compatible o sucesora según impacto en L09. R04, cuando esté disponible, proyecta invalidación de descendientes y cambios no-step.
4. Publicar por Train y leer grafo/contrato; jamás tomar un grafo FAIL como ejecutable.

### 4.3 Reordenar

1. Resolver grafo y seleccionar nuevo execution_order sin tocar step_order ni step_id.
2. Recalcular orden topológico y conservar dependencias explícitas; legacy depende de todos los anteriores, por lo que moverlo puede cambiar su significado. Verificar también transiciones y juez.
3. Calificar candidato y comparar material v1; con R04 comparar Merkle, invalidated_steps y non_step_changed, sin reescribir pins.
4. Activar revisión por ruta gobernada y comprobar nuevo orden y conservación de ejecuciones admitidas. El R03 actual es lector, no editor ni scheduler.

### 4.4 Retirar un paso con sucesor

1. Inventariar consumidores, dependencias y pins activos; crear sucesor con identidad propia si cambia el paso e interfaz compatible o nueva major según contrato.
2. Calificar sucesor, declarar sucesión en private.lf_component_succession_v1 mediante la ruta L09, reconciliar from_step, transición y juez. Validar plan sin referencias al retirado para nuevas admisiones.
3. Ejecutar transición de activación y retiro por autoridad vigente (RETIRO_ACTIVO_LF cuando aplique al activo; no suponer que soporta OPERATION_STEP sin acreditación). No borrar historial ni sustituir material pinneado.
4. Readback del sucesor, retiro para selección nueva, recuperación histórica y rollback probado. La automatización integral de retiro de un paso y el consumidor selectivo no están acreditados por R02/R03/R04: si falta contrato de escritor, bloquear y derivar a construcción gobernada.

### 4.5 Registrar skill y suscribir perfiles por criterio

1. Usar CREACION_SKILL_LF o ACTUALIZACION_SKILL_LF según identidad existente y fijar contrato/fuente. Materializar catálogo READY, descriptor CURRENT y revisión/hash verificables por ruta gobernada; R02 define LF_SKILL_COMPONENT_CONTRACT_V1 y L09, no reemplaza el ciclo de skill.
2. Construir revisión de política del perfil con patrón y criterio de §3.3, autorizaciones vigentes, operation/effect compatibles y modo definido; usar actualización gobernada del perfil y el escritor de política existente cuando el contrato lo habilite. No crear fila de catálogo ficticia para *.
3. Con R06 publicado, resolver skill_resolve_v1 para canal/contexto auténtico; probar exacto vence a patrón, veto, ámbito de negocio, skill retirada y nueva skill que cumple criterio sin editar cada perfil. Un skill nuevo no requiere agregar código exacto a cada perfil suscrito.
4. Consumir la ruta de selección existente: resolver → preparar selección determinista/semántica según modo → binder/bridge gobernado. No invocar directamente por descubrimiento; R07 pendiente para autoridad exacta de invocación.
5. Con R09 publicado, leer métrica tras observación gobernada, verificar primera fecha, repetición idempotente y retiro de visibilidad con histórico. Si R06/R09 siguen candidatos, realizar solo pruebas aisladas PG17; no emitir recibo productivo.

### 4.6 Alta de habilidad nueva, versión menor y versión mayor

1. Resolver código, manifiesto, interfaz, dependencias y compatibilidad en registro nativo lf_capability_registry, lf_capability_version_registry y lf_capability_current. Nueva habilidad: declarar código y versión inicial, contrato y pruebas de release por ruta de registro/promoción vigente; no registrar CAPABILITY L09 por atajo.
2. Versión menor: conservar major y contrato compatible, vincular supersedes_version a la línea promovida, generar manifiesto/hash y calificación; probar consumidor anterior sin cambios. Versión mayor: declarar nuevo major, justificar incompatibilidad, preservar línea anterior y plan de migración/rollback; no cambiar referencias @major de perfiles existentes automáticamente.
3. Una vez autorizado el release, la ruta vigente consume public.fn_lf_capability_promote_v1(p_capability_code,p_version,p_expected_current_manifest_sha256,p_actor_execution_id,p_reason), con CAS de manifiesto actual y actor gobernado; no llamar como usuario ni asumir que esta función crea el registro inicial.
4. Con R08 publicado, resolver spec para alta/menor/mayor: una menor promovida se descubre dentro del major suscrito; un major distinto requiere adopción explícita. Para ejecución existente recuperar binding exacto, sin volver a resolver por current. La autoridad de binding existente sigue vigente (fn_lf_capability_bind_current_v1 / fn_lf_capability_bind_from_orchestrator_v1); R08 no instala un binder de major histórico ni materializa versiones.
5. Readback release, current, linaje y pins. Si falta la ruta registrada de alta/release o de binding del major requerido, bloquear el consumo, no crear manifiesto, calificación ni binding sintéticos. No se acredita todavía un flujo integral de alta desde Profile Creator.

### 4.7 Crear un perfil que nazca flexible

1. CREACION_PERFIL_LF debe recibir identidad, especialización, contratos, alcance de Núcleo, fuentes, política de skills y referencias de habilidades en spec. Validar con estándar constructivo y S26 vigente.
2. Cuando R08 esté publicado, llamar al template con el padre existente, exigir PASS e inheritance HEREDA; proponer el nodo PERFIL.* a materializar mediante el escritor gobernado de Núcleo en el cierre del Creator, sin copiar reglas ni cambiar padre silenciosamente.
3. Cuando R06 esté publicado, declarar políticas exactas/suscripciones por criterio de §3.3 y resolver contra catálogo real. No elegir una skill fuera de alcance ni aceptar criterio inválido.
4. Cuando R08 esté publicado, declarar capabilities ["CODIGO@1"] y exigir resolución compatible y validación de autoridad de binding. No convertir un plan de descubrimiento en ejecución.
5. Resolver grafo, validar todo el contrato determinista, obtener evaluación independiente donde aplique, calificar y activar mediante ruta vigente. Readback perfil, nodo/herencia, policy, versión de habilidad, pins y pruebas de regresión. Si falta materialización de estas declaraciones en el Creator del otro proyecto, devolver diagnóstico de integración pendiente; la pieza de lectura por sí sola no habilita un perfil flexible completo.

## 5. Errores

Los códigos corresponden a las fuentes indicadas; los sufijos agrupados se enumeran explícitamente. El consumidor conserva domain, code, action y detail del resultado; corrige la fuente causal y vuelve a validar todos los dominios. No convertir hallazgos opcionales en permisos. Errores adicionales del selector/binder/bridge y de L09 se propagan íntegros desde sus contratos vigentes.

| Código | Significado | Acción |
|---|---|---|
| LF_CREATOR_OPERATION_NO_ACTIVE_STEPS | Sin pasos activos | Resolver operación activa |
| LF_CREATOR_STEP_IDENTITY_INVALID | Identidad duplicada/nula | Restaurar step_order único |
| LF_CREATOR_EXECUTION_ORDER_INVALID | Orden ambiguo | Declarar posición inequívoca |
| LF_CREATOR_INPUT_SHAPE_INVALID | Input no válido | Usar forma explícita o legacy admitida |
| LF_CREATOR_PRODUCER_NOT_FOUND | Productor ausente | Referenciar identidad estable real |
| LF_CREATOR_PRODUCER_INACTIVE | Productor retirado/inactivo | Resolver sucesor o activar gobernadamente |
| LF_CREATOR_PRODUCER_ORDER_INVALID | Productor no anterior | Reordenar sin cambiar identidad |
| LF_CREATOR_PRODUCER_MAJOR_INCOMPATIBLE | Major incompatible | Reconciliar contrato y productor |
| LF_CREATOR_GRAPH_CYCLE | Ciclo | Eliminar/redirigir dependencia y revalidar |
| LF_COMPONENT_TYPE_UNKNOWN | Tipo sin registro | Registrar por ruta gobernada |
| LF_COMPONENT_CONTRACT_RESOLVER_UNBOUND / LF_COMPONENT_IMPLEMENTATION_VALIDATOR_UNBOUND / LF_COMPONENT_SCOPE_RESOLVER_UNBOUND / LF_COMPONENT_PIN_ADAPTER_UNBOUND | Binding estático ausente/incorrecto | Restaurar función exacta en L09 |
| LF_COMPONENT_IDENTITY_INVALID / LF_COMPONENT_SOURCE_NOT_FOUND | Identidad/material no resueltos | Recuperar registro canónico único |
| LF_COMPONENT_CONTRACT_SHAPE_INVALID / LF_COMPONENT_CONTRACT_NOT_LIVE / LF_COMPONENT_IMPLEMENTATION_INVALID / LF_COMPONENT_IMPLEMENTATION_SHAPE_INVALID | Contrato/implementación no coinciden | Recuperar material autoritativo |
| LF_MERKLE_MATERIAL_INVALID / LF_MERKLE_STEP_SET_MISMATCH / LF_MERKLE_STEP_SOURCE_MISSING | Material de operación incompleto o distinto | Recuperar preimagen v1 exacta |
| LF_MERKLE_GRAPH_UNRESOLVED / LF_MERKLE_PARENT_UNRESOLVED | Grafo o ancestros no válidos | Resolver grafo y revisiones precedentes |
| LF_MERKLE_EXECUTION_NOT_FOUND | Ejecución inexistente | Recuperar ID real |
| LF_MERKLE_CREATOR_PIN_IDENTITY_INVALID / LF_MERKLE_ADMISSION_PIN_UNATTESTED / LF_MERKLE_HISTORY_UNATTESTED | Pin o histórico no acreditado | Recuperar identidad y material exacto; no fabricar pin |
| LF_SKILL_POLICY_EXACT_REFERENCE_MISSING | Código exacto sin catálogo | Registrar skill por autoridad antes de política |
| LF_SKILL_CATALOG_REFERENCE_RESTRICTED / LF_SKILL_CATALOG_TRUNCATE_RESTRICTED | Referencia vigente o truncado prohibido | Retirar/reconciliar por ciclo gobernado, sin borrado |
| LF_SKILL_CATALOG_REFERENCE_READ_COMMITTED_REQUIRED | Aislamiento no seguro para cambio de clave | Usar transacción gobernada compatible; no eludir trigger |
| SKILL_PROFILE_AUTHORITY_INVALID | Perfil/canal sin autoridad | Recuperar descriptor CURRENT y canal autorizado |
| SKILL_SUBSCRIPTION_CRITERION_INVALID | Criterio incompleto/inválido o ámbito negocio no permitido | Corregir las cuatro listas sin ampliar autoridad |
| SKILL_POLICY_CATALOG_SOURCE_INVALID | Fuente/estado/operación/efecto no compatibles | Recuperar catálogo READY y descriptor CURRENT |
| SKILL_OWNER_AUTHORITY_REQUIRED | Falta decisión del dueño | Obtenerla por ruta de política |
| SKILL_SELECTION_PENDING_FINDING / SKILL_SEMANTIC_SELECTION_NOT_SUBMITTED | Selección semántica pendiente | Consumir shortlist y submit gobernado; no invocar |
| SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES / SKILL_SELECTION_SOURCE_STALE | Selección fuera de candidatos o fuente obsoleta | Resolver de nuevo desde contexto autorizado |
| LF_CAPABILITY_SPEC_INVALID / LF_CAPABILITY_REFERENCE_INVALID / LF_CAPABILITY_REFERENCE_DUPLICATE | Spec/referencias inválidas | Declarar profile_code y referencias únicas CODIGO@major |
| LF_CAPABILITY_BINDING_CONTEXT_INVALID / LF_CAPABILITY_BINDING_MAJOR_AMBIGUOUS | Ejecución ajena o majors incompatibles | Recuperar ejecución exacta y reconciliar suscripción |
| LF_CAPABILITY_CODE_NOT_FOUND / LF_CAPABILITY_INACTIVE | Habilidad inexistente/inactiva | Recuperar catálogo y ciclo de vida |
| LF_CAPABILITY_MAJOR_NOT_FOUND / LF_CAPABILITY_RELEASE_NOT_RESOLVED | Major o release promovido no resuelto | Calificar/promover versión compatible, sin seleccionar borrador |
| LF_CAPABILITY_PIN_NOT_RESOLVED | Binding exacto no resuelto | Recuperar versión/hash/major admitidos |
| LF_PROFILE_NODE_IDENTITY_INVALID / LF_PROFILE_NODE_SCOPE_INVALID | Perfil o padre inválidos | Resolver identidad y padre de Núcleo |
| LF_PROFILE_NODE_PARENT_CONFLICT | Nodo existente en otro ámbito | Sucesión gobernada; no reparentar silenciosamente |
| SKILL_SUBSCRIPTION_PARENT_INVALID / SKILL_SUBSCRIPTION_OBSERVATION_ARRAY_INVALID / SKILL_SUBSCRIPTION_OBSERVATION_IDENTITY_INVALID / SKILL_SUBSCRIPTION_DESCRIPTOR_INVALID / SKILL_SUBSCRIPTION_OBSERVATION_DUPLICATE | Observación no válida | Recuperar padre, plan y descriptor auténticos, eliminar duplicidad causal |
| SKILL_SUBSCRIPTION_RECEIPT_INVALID / SKILL_SUBSCRIPTION_RECEIPT_INTEGRITY_INVALID | Registro o hash no acreditado | Recuperar recibo exacto y validar todos los FAIL; no inferir fecha |
| R09_SOURCE_DRIFT | Definición de escritor cambió antes de migrar | Reconciliar con la fuente exacta y repetir regresión PASE; no forzar migración |

## 6. Ciclo de vida y auditoría

- Propuesta sin autoridad de efecto → resolución de fuente y revisión → validation_report determinista completo → pruebas PG17 y aceptación aplicable → evaluación independiente si se exige → calificación → activación/sucesión autorizada → readback → retiro y recuperación histórica. Registrar identidad, versión, hash, alcance, criterios, evidencia y causalidad por cada transición. No usar SELECT de plan como recibo de ejecución.
- L09 reutiliza private.lf_component_revisions_v1, private.lf_component_succession_v1 y funciones private.lf_component_qualify_v1(type,code,revision,suite_runs uuid[],train) y private.lf_component_activate_v1(type,code,revision,qualification uuid,train), bajo autoridad de Train; no son RPC de usuario. R02 registra tipos y adaptadores estáticos; no auto-califica ni activa una instancia.
- Núcleo conserva herencia HEREDA y reglas originales. El juez recibe evidencia y revisión exactas, no copias de reglas; G05 valida los esquemas tipados aplicables antes del juicio. No crear una segunda fuente de autoridad.
- Historial de operación v1, hashes, evidencias y pins se conservan; R04 deriva Merkle de preimagen autenticada y no persiste pins nuevos. Las ejecuciones abiertas mantienen sus revisiones. Los cambios de otros materiales requieren la comprobación v1, no solo Merkle.
- R06 conserva catálogo/política/fuente y la selección gobernada. R09 observa descubrimiento real en escritores existentes, no acredita invocación; métrica es read-only y conserva primera observación y retiro. Evidencia R09: prueba ejecuta bridge original y candidato hasta shortlist sin suscripciones y compara JSON completo, con prerrequisitos aislados; no es ejecución productiva end-to-end.
- Auditoría de entrega: PR exacto, SHA, mapa A–O, dependencias, PASE y readback Train/Supabase; actualizar tabla y fuentes de §2 en cada PR sucesor. No marcar publicado por una prueba aislada, un PR abierto ni una aprobación técnica. ZERO_COST_ONLY, sin API cognitiva adicional para validaciones deterministas.

Referencias: [estándar constructivo](../../lf_construction_standard_v1.md), [sucesión L09](../../../supabase/migrations/20261215203500_lf_component_revision_succession_v1.sql), [validación común](../../../sandbox/lf_contract_gate_test/transversal_assets/validation_report/README.md), [runbook de perfiles](../../../ops/runbook-profiles-lf.md). Contratos efectivos: SQL versionado en §2, catálogos y operación vigente. No se modifican D06, D07, Router ni la gobernanza de reglas.

## 7. Límites y lo pendiente

| Pendiente | Efecto en consumo |
|---|---|
| R05: evaluación/juzgar | Depende de la operación de juicio gobernada (#6041 y su orden de publicación); no inventar endpoint, firma, resultado ni independencia. |
| R07: autoridad de invocación de skill | Descubrimiento/observación no autorizan ejecutar; falta acreditar la selección exacta contra invocación y recibo. |
| R06 | Pendiente de Train/readback; mientras tanto no usar suscripciones en producción. |
| R08 | Pendiente publicación; template y resolución son lecturas, no alta/binding/materialización; CAPABILITY L09 no acreditado. |
| R04 | Pendiente publicación; v2 es opt-in diagnóstico, no reemplazo de v1. |
| R09 | Pendiente publicación tras R06 y resincronización; métrica/recibo no acreditan invocación ni efectos. |
| Corte v1 → v2 | Acreditar consumidor selectivo, compatibilidad, comparación material no-step, pruebas de rollback y decisión competente. Mantener v1 y pins históricos; drenar o preservar ejecuciones, CLAIM y leases según barrera vigente aplicable. No cambiar rutas de producción hasta calificar y activar el sucesor. |
| Integración Creator | El otro proyecto debe consumir las interfaces por rutas autorizadas, implementar materialización y cierre donde falte; este PR no instala RPC, permisos ni adaptadores. |

Criterio de cierre: interfaces documentadas y trazadas al SHA publicado, procedimiento ejecutable por contrato vigente o explícitamente bloqueado, reportes completos, evidencia terminal y readback. Una carencia de escritor/consumidor no se resuelve con pasos manuales ni con un texto que simule que la integración ya existe.
