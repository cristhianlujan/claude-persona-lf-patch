# SANDBOX_CONSTRUCTION transversal

## Contrato y autoridad

El proyecto Supabase existente conserva el registro de capacidades, sus versiones inmutables y el puntero vigente. La revisión `1.0.0` está calificada para su carrier aislado y conserva su manifiesto. La admisión de efectos en destinos nativos requiere revisar el contrato de la capacidad y emitir una sucesora cuando cambie su alcance. `CAPABILITY_VERSION_COMPATIBILITY` debe identificar el cambio y sus consumidores antes de promoverla. El recibo de `1.0.0` sigue vinculado a esa revisión. [Registro y calificación](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5674#issuecomment-7568759853)

La operación aporta el dominio y una referencia lógica de destino. Su contrato vigente en `lf_operation_contracts` aporta la política de sandbox y el vínculo al destino acreditado. La propuesta añade al JSON `allowed` de cada contrato aplicable un bloque `sandbox_construction` que se fija con el SHA-256 del contrato. Cada entrada identifica el destino, la autoridad del inventario, el invocador nativo autorizado, las acciones y columnas permitidas, el predicado de fila o arrendamiento, el presupuesto y el readback exigido. La lista debe abarcar también efectos indirectos del invocador. El catálogo PostgreSQL confirma existencia y permisos técnicos. El contrato vigente y sus evidencias determinan la autorización.

La resolución genérica parte de la operación y la autoridad ya vinculadas por Router. Busca una sola regla de destino en el contrato, verifica su digest y resuelve la referencia acreditada. El ejecutor recibe la identidad devuelta por el invocador registrado. Las referencias y límites enviados por el consumidor pueden restringir la ejecución dentro de ese permiso. Ambigüedad, dominio cruzado, deriva del contrato, permisos excedidos y ausencia de evidencia impiden invocar. Para Adaptive Harness se conserva `UNDETERMINED` cuando la evidencia falta y la distinción entre inexistente y no aplicable. [Proyección modular](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5642) · [Transporte autorizado](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5548)

## Secuencia de ejecución

1. Router fija la operación, la autoridad de ejecución y el alcance `SANDBOX_ONLY`. `CAPABILITY_SELECTOR` y `CONSUMER_ADMISSION` resuelven y admiten la capacidad con `CURRENTNESS_AUTHORITY`. Cada invocación usa el contrato y el manifiesto exactos.
2. El orquestador emite el recibo canónico. Su alcance liga ejecución, consumidor, plan, SHA-256 del manifiesto, SHA-256 del contrato de operación, destino, límites e identidad nativa. Se conserva el binding de capacidad existente. Un plan distinto exige su propio recibo.
3. Cuando el contrato permita escritura, el arrendamiento y el guard de efectos LF reservan la mutación exacta. La ruta invoca únicamente el escritor acreditado. La identidad del invocador, los predicados, la idempotencia y el límite de filas se validan antes del efecto. El permiso para registrar un run no concede publicar, entregar ni afectar otros recursos.
4. El escritor devuelve el recibo y el readback oficial del recurso. El ledger y los checkpoints conservan alcance, evidencia, versión y huella. Adaptive Harness lee la proyección `CURRENT` o `PINNED` mediante su caller autorizado. La lógica de autorización permanece en LF. [Contrato de ejecución y recibos](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/749c6be8/sandbox/lf_contract_gate_test/capability_execution_contract/README.md)

El destino vive en el esquema de la operación. La gobernanza, versionación, reservas, bindings y evidencia permanecen en las autoridades LF existentes. El ejecutor se selecciona por el contrato acreditado, con una sesión nativa y `ZERO_COST_ONLY`. El transporte de resolución de destinos Git sigue limitado a repositorio y ruta.

## Destinos evaluados

| Caso | Evidencia en el Supabase existente | Decisión de diseño |
| --- | --- | --- |
| Riesgo de contenido LF | `public.lf_sandbox_runs` tiene RLS y 11 runs históricos en modo `DRY_RUN` con `production_blocked=true`. El contrato registrado para la operación acredita un escritor de EKB y su huella figura como `pending-git-pr`. | Reutilizar la tabla para runs LF cuando un contrato exacto acredite el escritor nativo. Exigir `DRY_RUN`, `production_blocked=true` y una identidad de run ligada a la ejecución. |
| Descubrimiento de ventas SALY | `saly.ventas_discovery_runs` conserva identidad y plan de descubrimiento. `SALY_BUSINESS_INGESTION_V1` carece de digest y declara `runtime_effect_enabled=false`. | Usar el destino de descubrimiento únicamente para la operación correspondiente. La admisión queda pendiente de un contrato de ensayo nativo con alcance y efectos acreditados. |
| Diseño creativo SALY | `saly.creative_orders` y `saly.creative_runs` tienen RLS forzada, guardas de ciclo de vida y vínculos de proyecto, orden e ítem. La base contiene órdenes `EXPLORE` y `PRODUCTION`. | Admitir por operación y proyecto acreditados. Una orden y un run son destinos distintos. `EXPLORE` por sí solo carece de evidencia `SANDBOX_ONLY`. |

`anon` y `authenticated` carecen de permisos de escritura directa sobre los cuatro destinos inspeccionados. `service_role` tiene `BYPASSRLS` y permisos de escritura sobre `public.lf_sandbox_runs`. La prueba de aislamiento debe verificar el invocador y el guard de efectos además del catálogo. Una cuenta de servicio con acceso amplio no es evidencia de admisión.

## Pruebas en vivo y salida del piloto

El 9 de diciembre de 2026, hora de Lima, se ejecutó el [preflight reproducible](transversal_readonly_preflight.sql) en el Supabase existente con una consulta nativa de solo lectura. Ambos destinos existen, tienen RLS activa y carecen de permisos de escritura para los clientes públicos. El preflight halló que ninguno tiene el bloque de sandbox con contrato exacto. Para ambos casos, `lf_consumer_admission_evaluate_v1` devolvió `BLOCK / CAPABILITY_CURRENT_UNRESOLVED`. El puntero permaneció vacío y no hubo llamadas a modelos. Estos son ensayos de rechazo. La prueba positiva de escritura y la de aislamiento entre ejecuciones siguen pendientes.

Antes de la promoción, cada dominio necesita una ejecución nativa de ensayo autorizada por su contrato exacto. Debe invocar un único destino con un efecto acotado, releer el recurso y el recibo, y comprobar un intento de cruce de dominio, manipulación de alcance o revisión y repetición del mismo efecto. Registrar el resultado negativo y verificar que los destinos y ámbitos ajenos mantuvieron su estado. El ensayo debe usar el cauce existente de prueba para la revisión exacta con el puntero intacto. El binding operativo actual exige `CURRENT`; si el cauce de prueba no puede consumir una candidata exacta, queda pendiente adaptar el invocador existente para ese ensayo antes de tocar el puntero.

Solo procede la activación cuando ambos ensayos positivos y los rechazos queden acreditados. El readback posterior debe demostrar que un consumidor sin cambios en su revisión descubre la capacidad y que Adaptive Harness lee el binding exacto.

## Implementación candidata de la revisión 2.0.0

El Motor de Reglas obtiene los ámbitos de su configuración y ejecuta las mismas pruebas con datos de instancia. El planificador aplica ese patrón a una sola función SQL. Recibe el ID de ejecución, el recibo canónico y una solicitud limitada a destino lógico, acción, columnas y cantidad. Lee contrato, huella de política y revisión de capacidad desde las autoridades vigentes. El dominio, el esquema, la tabla y el invocador provienen del contrato fijado por el despacho. Un nuevo dominio u operación aporta otro contrato y un invocador acreditado en el transporte existente. [Motor de Reglas, núcleo independiente de la instancia](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/749c6be8/supabase/migrations/20261121012000_lf_nucleo_motor_independiente_instancia_v1.sql#L1-L13)

`READY_FOR_NATIVE_INVOKER` entrega una planificación acotada. Incluye el recibo, el manifiesto, la huella del contrato y la de su política, junto con la fila fijada por el despacho y las restricciones adicionales del contrato. El invocador debe conservar la validación de procedencia nativa, la reserva de efectos y el readback del escritor. La función es privada y queda sin grants a clientes ni al rol de servicio. El manifiesto candidato 2.0.0 cambia el contrato de entrada y salida. La calificación de 1.0.0 pertenece a aquella revisión.

El 9 de diciembre de 2026, hora de Lima, se ejecutó el mismo cuerpo SQL en el Supabase existente. Los datos de autorización de ensayo solo existieron dentro de la consulta. El catálogo, RLS y las filas ancla fueron reales. El modo `live` ejecutó las mismas consultas de autoridad operativa y devolvió `UNDETERMINED` sin un despacho válido. Cero escrituras y cero llamadas a modelos.

| Casos | Resultado |
| --- | --- |
| LF | `public.lf_sandbox_runs`, máximo de una fila, con predicado `DRY_RUN` y `production_blocked=true` fijados en el plan. |
| SALY | `saly.ventas_discovery_runs`, máximo de dos filas, con el predicado `estado=CERRADO` fijado en el plan. |
| Límites | Ocho rechazos esperados, incluidos cruces de dominio, acción e invocador, exceso de filas, columna ajena, predicado sobre columna inexistente, alcance de producción y falta de autoridad. |

`node sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/transversal_engine_probe.mjs` genera la consulta de casos. Agregar el argumento `live` genera la consulta de autoridad sin despacho. Ejecutar ambas con el transporte de solo lectura del proyecto existente. La fecha de la migración candidata puede cambiar en el Train. La escritura positiva por dominio, la adaptación del invocador y la promoción siguen pendientes.

### Admisión de operaciones en sandbox

El planificador admite `OP_CANDIDATE` con estado `SANDBOX_ACTIVE` dentro del alcance `SANDBOX_ONLY`. El contrato fijado determina el tipo de efecto. Una mutación requiere `runtime_effect_enabled=true` en ese contrato. El sandbox operativo de SUNAT ya distingue su estado de catálogo, su contrato activo y su autorización por lease y plan exacto. [Contexto nativo de SUNAT](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/bf5ded7a/supabase/migrations/20261122133400_lf_saly_ventas_sunat_native_install_v1.sql)

El ensayo usa los estados reales de LF y SALY. Conserva los diez casos anteriores y agrega candidato sin sandbox, operación retirada, cruce de SALY hacia LF y escritura deshabilitada por el contrato real de ventas. El candidato SALY resuelve la lectura. `SALY_BUSINESS_INGESTION_V1` conserva `runtime_effect_enabled=false` y `new_writer_allowed=false`. Su preparador nativo abarca cuatro tablas. El contrato de riesgo de contenido LF acredita la escritura de EKB. Para los dos ensayos de escritura quedan pendientes la autorización exacta del efecto, el alcance acreditado del invocador y el recibo operativo.

## Self-describing lifecycle (owner extension, candidate)
The same immutable manifest now declares an operation catalog, stage-specific inputs, semantic hints (non-authoritative), outputs, handler availability and extension rules. Consumers are not restricted by asset type; explicit authenticated operation scopes are configured in the manifest and actual permissions stay in the operation contract. Descriptor readback is tied to the existing binding/dispatch. The isolated run inspection re-reads the canonical effect receipt and row, not a separate state store. BUILD assembles native-supplied artifact bytes under an exact pinned artifact-construction policy; it accepts new contract-defined artifact kinds without core changes, validates paths and SHA256 and returns an unregistered, unpublished candidate. UPDATE, REVERT and CLOSE are declared but not executable until their typed handlers and authority are accredited. No universal sequence, no new registry or orchestration. Current qualification and production activation remain blocked on authenticated carrier, actual contract and normative authority, and a complete new-capability E2E.

## F2 conservative environment rehearsal
Disposable PostgreSQL, no network/host mounts/hosted credentials, fixed typed dataset adapter, observed container settings, bounded input, checkpoints with exact digest, stale/cross-environment/tampered rejection, export and verified release. CI experiment only; no runtime carrier, no arbitrary SQL, no production authorization. Snapshot is an in-memory test artifact; durable recovery across runs remains unimplemented.

F2 recovery extension: pin the observed PostgreSQL image digest; upload bounded checkpoint JSON using the existing CI artifact service and pass its SHA from the producer job output. The downstream job downloads the exact run/attempt artifact, checks source/image/scope/state hashes, provisions a separate container, restores and exports it, and verifies release. This is a cross-job fixture, not an authenticated production successor or durable platform recovery service.
