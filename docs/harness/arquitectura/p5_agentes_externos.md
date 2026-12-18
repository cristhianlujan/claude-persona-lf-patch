# P5 · Ejecución de trabajo externo en el Harness

Diseño v0.1 · 2026-12-17 Lima · **En espera de P4 publicado y verificado**. Base de lectura `20922a8616bf3168d2a65b27868c31d2ac47f8d7` (#6051, #6055, #6058). Alcance de este PR limitado al diseño. [Plan §§7 y 9.5](../PLAN_MAESTRO.md) · [Estándar](../../lf_construction_standard_v1.md).

## 1. Decisión e inventario

La unidad de continuidad es la ejecución admitida. El siguiente contrato se obtiene del cursor confirmado aunque cambie el proceso que lo atiende. El mandato inicia el ciclo una vez. Cada retorno se verifica antes de habilitar otro paso. El agente se selecciona por capacidad y revisión, la operación por contrato fijado. Ninguna identidad de proveedor, canal o negocio decide la transición.

| Fuente comprobable | Qué se conserva | Diferencia que debe cubrir P5 |
|---|---|---|
| Registro L09, `lf_component_types_v1`, `lf_component_revisions_v1`, activaciones y sucesión | Resolución, calificación, alcance, pin y retiro | Declarar en el contrato del componente tipo de agente, interfaz mayor, formatos, carriles compatibles, receptor y capacidad de reanudación. Resolver una implementación habilitada para ese consumidor. Verificar soporte de ejecución y adaptador de pin antes de activar. |
| [Admisión y carril §§1.1–1.2](../consumo/carril_harness.md), `private.lf_execution_lane_v1(text)`, `public.lf_execution_owner_declare_v1` | La función privada lee modos del manifest antes del pin OWNER_LANE y conserva rutas especiales. Declarar fija el pin y mueve filas QUEUED. | SQL y [Edge](../../../supabase/functions/lf-profiles-governance-caller-v1/harness_lifecycle.ts) restringen hoy los valores. Resolver por registro en ambos extremos. La coincidencia de carril puede devolver idempotencia sin comparar dueño ni crear pin. Exigir readback de dueño, carril, revisión y procedencia autenticada incluso en replay. Reconciliar divergencias antes del despacho. |
| `private.lf_harness_dispatch_tick_v1()`, `public.lf_harness_dispatch_enqueue_v1(p_limit integer)`, `private.lf_harness_dispatch_v1` | Tick habilitado, barrido limitado, juez de plazos, liberación, inserción sin duplicados y poda. [#6058](../../../supabase/migrations/20261217141000_lf_d07_ci_learning_v1.sql) protege reservas y BLOCK. | Aplicar elegibilidad de D06 antes de ofertar y otra vez al reclamar. Respetar esperas y órdenes pendientes incluso con filas antiguas. |
| `public.lf_harness_dispatch_claim_v1(text,text)`, `public.lf_operation_execution` | CLAIMED reserva una fila. Devuelve continuación, contexto, plan y resume. La orden D07 ya discrimina dueño. El lease de ejecución tiene dueño, expiración y fence. | El selector ordinario por carril no acredita al dueño y CLAIM no adquiere por sí solo el lease. Filtrar por vínculo autenticado dentro de la selección bloqueada, antes de devolver datos. Adquirir o verificar lease por la ruta de ejecución competente, con fence monotónico. |
| [Continuación y receptor §§1.3–1.7](../consumo/carril_harness.md), [runner nativo](../../../sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py), [protocolo CLAIM](../../../sandbox/lf_contract_gate_test/transversal_assets/continuity-and-claim.md) | `lf_execution_continuation_decide_v1`, `lf_execution_stage_context_v1`, oferta → CLAIM → EVALUATE → CONSUMED, generador `native_response.py` y readback del padre | El receptor PG17 es aislado. Reusar protocolo y vinculación en adaptadores calificados. Probar entrega real, recuperación tras caída y recorder compatible antes de anunciar autonomía. |
| [Issue y continuación](../../../scripts/lf_profile_native_resume.py) → OIDC → Edge, [P3b §1.8](../consumo/carril_harness.md), [D07c.3 §10](../consumo/d07_reparacion.md) | Transporte autenticado, ticks de CI, lector servidor, recibo de transición y orden por la cola existente | Generalizar el consumo al contrato del paso. Conservar la separación entre prueba aislada, transición normativa y escritura efectiva del paso. |

**Persistencia.** Cero tablas o columnas propuestas. Registro para capacidades, pines para identidad, cola para reserva, ejecución para lease y cursor, recibos para ocurrencia, plazos, gasto y resultado. Derivar el paquete en cada lectura. Adjuntos grandes por referencia inmutable autorizada y digest, con retención de la fuente al menos durante la ventana de recuperación. Aplicar poda vigente a transporte y conservar histórico según el ledger. Si falla la reconstrucción tras reinicio, demostrar con una prueba qué dato, atomicidad o retención falta antes de proponer almacenamiento adicional.

## 2. Contrato de entrega y retorno

1. La entrada gobernada resuelve mandato, padre cuando corresponda, revisión y alcance. Recupera la misma ejecución o reserva y admite una sola vez. Fija pines, verifica declaración y autoriza al receptor según registro. No aceptar identidad, privilegios o hechos de CI autodeclarados.
2. El receptor activo consume la señal de la cola por la continuación nativa. En cada despertar consulta estado y reclama únicamente trabajo elegible. Si cae, el siguiente ciclo del receptor autorizado recupera el checkpoint por la misma ruta. Antes de habilitar una variante, exigir evidencia de que el host puede recibir o consultar ofertas y volver a invocarse sin mensaje humano. Un tick SQL solo prepara trabajo. Si el host se detiene y no existe receptor reanudable autorizado, conservar pendiente con plazo y acción de recuperación. Prohibido simular actividad del chat, cambiar de dueño o contratar otro ejecutor.
3. Entregar una proyección del paso actual tras comprobar lease. Mantener intacto el binding original del transportista. Los límites de bytes, referencias, vigencia y acceso proceden del paquete aplicable. Medir bytes serializados antes del envío, deduplicar por digest y paginar material permitido. Si el mínimo obligatorio excede el tope, devolver diagnóstico y recomponer por referencias sin truncar el contrato.
4. El agente ejecuta solo la obligación recibida y devuelve material según el esquema G05 fijado. El servidor resuelve referencias bajo el mismo alcance, verifica autoría y vigencia, aplica P4 y entrega al registrador competente. Solo su recibo releído acredita consumo. La acción de transición por sí sola no registra el producto de cualquier paso.
5. Serializar aceptación por ejecución y ocurrencia. Bajo bloqueo comprobar cursor, contrato, claim vigente, dueño, fence, expiración y sujeto antes de consumir. Repetición idéntica ya consumida recupera el recibo sin efecto adicional. Mismo binding con digest distinto exige reconciliación. Un intento obsoleto sin recibo se rechaza. Tras perder el acuse, leer ledger y efecto antes de reintentar. Si el efecto externo es incierto, suspender su repetición hasta verificar destino. Recuperar la continuación incluso si se cayó el proceso entre consumo y encolado.

### Campos lógicos de la proyección v1 propuesta

Son fuentes y tipos de la vista del adaptador. Los formatos de transporte y esquemas G05 existentes conservan sus nombres exactos.

| Grupo | Datos obligatorios salvo indicación | Productor y verificación |
|---|---|---|
| Identidad | execution_id, cursor_step, lane, owner, evento e identificador de ocurrencia (texto), dispatch_id y lease_fence (enteros), expiración UTC, digest de CLAIM | Servidor desde ejecución, cola y sesión vinculada. Padre y HEAD obligatorios cuando el contrato los fija. |
| Contrato | Referencias y SHA-256 de revisión, paso, paquete normativo, alcance, componente y esquema de salida, instrucción del paso, próxima acción y límites efectivos | Pines y contexto de etapa. Incluir solo dependencias exigibles, sin secretos, historial completo ni aprobaciones transferidas. |
| Recuperación | Referencias verificables a recibos previos requeridos, saldo y plazo UTC. Si hay reparación, repair_order y repair_order_receipt_sha256 | Recorder y D07. Conservar evento original y sujeto esperado. |
| Respuesta del agente | Binding íntegro, referencia de solicitud, esquema fijado, material JSON o referencia permitida y digest, evidencias exigidas | Generador del carrier. En Issue conservar request_comment_id. La referencia requiere lectura y coincidencia de bytes según canonicalización vigente. |
| Acuse del servidor | Identidad correlacionada, decisión, referencia y hash de recibo si persistió, cursor leído o nulo, acción y plazo si espera, fallos por dominio | Recorder y readback de ejecución. Un fallo de transporte carece de veredicto. |

G05 usa `private.lf_typed_evidence_schema_registry_v3` y `private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)`. Ejecutar `validation_report.run_layers` sobre todos los dominios y devolver todos los FAIL con dominio, código y acción del catálogo. Cualquier fallo impide avanzar. Solo después del éxito determinista procede el juicio semántico exigido por el pin. Reusar el esquema registrado de cada contrato. Si falta productor o validador, diferir activación de esa variante. Ningún recibo concede permisos de efecto.

## 3. D06 y D07 ante falta de avance

D06 consulta `plataforma.nucleo_consumo_paquete_v1` por nodo, tiempo de servidor y contexto. Conservar referencia, hash, versión, aplicabilidad y modo en el recibo. La sombra observa y la ruta vigente mantiene sus controles. Un bloqueo previo prevalece. Verificar primero terminalidad, autoridad y consumo anterior, luego órdenes o esperas activas y finalmente elegibilidad de despacho. Así, perder el lease durante una espera de CI no relanza el trabajo.

| Estado observado | D06 y próxima acción | D07 y límite |
|---|---|---|
| Paso elegible, sin reserva viva | Releer cursor, encolar una vez, entregar al receptor habilitado. EMPTY mantiene consulta en próximo tick permitido. | Si no hay receptor al vencer el plazo de entrega, recuperar binding o disponibilidad dentro del alcance. |
| Lease vivo | El titular continúa. Otros esperan hasta señal de consumo o revisión acotada por expiración y plazo. | Sin reparación concurrente. Al vencer, reconciliar primero recibo y efectos. |
| Lease ausente o vencido con CLAIM | Rechazar el fence vencido. Mientras falte TTL del claim, esperar hasta su límite o la revisión normativa anterior. El tick marca SUPERSEDED solo pasado TTL y sin lease vivo. Si sigue pendiente y autorizado, reencolar mismo cursor con nueva reserva y fence superior al adquirir. | Verificar pérdida del receptor y recuperar checkpoint. Una orden vencida pasa antes por el recorder de plazos. Nunca duplicar reserva ni revivir BLOCK. |
| CI pendiente o lector transitoriamente caído | ESPERAR. P3b relee el mismo sujeto e intento por servidor, usa respaldo autorizado y programa reconsulta con retroceso acotado al plazo original. | Sin segundo despacho del producto. Al agotarse la espera, CORREGIR con código y acción, recuperar lectura o continuación según causa. Ausencia de lectura no demuestra fallo del producto. |
| Resultado no clasificado, evidencia incompleta o sujeto ajeno | Retener cursor, devolver todos los diagnósticos. Si es recuperable, esperar solo hasta la próxima lectura o plazo. Al vencer o si exige corrección inmediata, aplicar regla de corrección o bloqueo. | Recuperar fuentes, clasificar y volver a validar. Si cambia el material, nueva entrega autorizada. Si falta regla aplicable conservar control vigente, registrar brecha y no inferir permiso. |
| CI adversa verificada y reparación habilitada | CORREGIR, transición REPAIR. Recuperar orden sellada del mismo carril mediante dispatch_claim. DEFERRED espera la condición indicada hasta deadline. | Consultar EKB. El dueño corrige solo rutas autorizadas. Reconsultar con mismo event_id y nuevo ci_run_id. Servidor verifica PR, HEAD descendiente, diff, workflow, intento y jobs. Sucesor verde verificado libera orden y habilita reevaluación. Otro fallo acumula gasto. |
| Transporte perdido, presupuesto agotado o decisión reservada | Pérdida de transporte deja checkpoint sin decision y relectura acotada. Ante agotamiento de orden, el recorder oficial persiste BLOCK y BLOQUEAR con paquete, causa y acción. | Detener reintentos bloqueados. Elevar al dueño humano solo la decisión indelegable con evidencia, código, alternativas y acción concreta. Reanudar únicamente por resolución gobernada. |
| Resultado consumido | Releer siguiente cursor y repetir sin prompt. Si es nulo, verificar cierre y obligaciones del padre. | Conservar diagnóstico y aprendizaje verificable por la ruta vigente. No reabrir hijos cerrados. |

**Reloj y presupuesto.** Cada espera debe dejar causa, acción, responsable, próxima consulta y fecha tope UTC recuperables. Próxima consulta = mínimo entre siguiente tick habilitado con retroceso y límite aplicable. Al llegar al límite ejecutar la salida prevista, sin renovar la ventana. Mantener distintos los plazos de transporte, CI y reparación. Los TTL y límites físicos de cola siguen en su configuración vigente.

Para P5, obtener del Núcleo por revisión los topes de tiempo, costo, intentos, profundidad, concurrencia y tamaño, con sus unidades y ámbito. Compatibilizar con ZERO_COST_ONLY y el límite del padre. Reservar saldo bajo exclusión antes de despachar, reconstruir consumos desde órdenes y recibos verificados, contar una vez cada intento material y sumar profundidad al abrir un hijo. Relectura, tick, entrega duplicada y reinicio no reinician ni gastan otro intento de reparación. Si falta un límite exigible, impedir activación de la variante, resolver la política y mantener las revisiones anteriores. No inventar valores en el cliente.

## 4. Entrega incremental después de P4

| PR futuro | Cambio aislado | Evidencia necesaria |
|---|---|---|
| P5a | Declaración por componente y resolución compatible en SQL y Edge. Inventariar productores y consumidores reales, comparar contratos y pines. | Dos variantes por datos con consumidor intacto, carril ajeno y mismo carril con otro dueño rechazados. Readback de P4 publicado. |
| P5b | Receptor, reanudación, lease y proyección. Conectar retorno G05 al registrador competente. | Dos receptores en carrera, digest alterado, fence tardío, caída antes y después del acuse, múltiples FAIL sin juicio cognitivo. |
| P5c | Aplicar tiempos y presupuesto del Núcleo en continuación y recuperación. | Reloj controlado para cada fila de §3, CI pendiente, no clasificado, sucesor válido y ajeno, agotamiento, profundidad y padre. |
| P5d | Piloto en frente real autorizado, medición y retiro por alcance. | Recibos de principio a fin, control sin intervención, comparación con consumidor previo y reversión ensayada. |

Cada PR actualiza la guía compartida y el plan al integrar su parte. Probar primero en aislamiento con PASE y PG17 cuando aplique. Antes del corte, ensayar la carga al límite del lote configurado y por encima con dos consumidores. Medir bytes máximos, latencia por tick, pendientes, duplicados y pérdida tras reinicio. Exigir cero cruces de identidad, cero consumos duplicados y drenaje dentro del plazo fijado para la carga admitida. El exceso conserva turno y límites. Son hipótesis por acreditar. Ante incompatibilidad coexistir por versión, retirar la activación nueva para admisiones futuras y recuperar por pin las ejecuciones abiertas.

### Prueba E2E y métrica

Elegir un frente real con al menos dos obligaciones encadenadas y receptor habilitado. Fijar antes del inicio mandato, alcance, revisión, pasos exigibles, condición terminal y ventana de observación. Tras una sola autorización observar oferta, CLAIM, lease, EVALUATE, recibo G05 consumido, cambio de cursor y segundo CLAIM automático hasta el resultado exigido. Registrar en evidencia por paso ejecución, paso, ocurrencia, origen de invocación, tiempo, dispatch, fence, digest de entrada y recibo, cursor antes/después, intento y cualquier intervención. Correlacionar eventos del receptor y del transporte con el ledger. Sin trazabilidad del disparador, autonomía indeterminada.

- **T** cuenta obligaciones lógicas exigibles de la ventana, incluidas pendientes, bloqueadas y asistidas. Identificar por ejecución, paso y ocurrencia lógica. Añadir ramas activadas por contrato y justificar exclusiones por inaplicabilidad. No contar sondeos, reentregas ni reintentos del mismo paso.
- **A** cuenta las de T con consumo y avance o cierre acreditado, disparadas y completadas sin intervención humana posterior al mandato. Un mensaje de impulso, relanzamiento manual o entrega manual invalida autonomía del paso. Informar decisiones humanas obligatorias por separado sin descontarlas de T.
- Publicar A/T, porcentaje, pendientes, asistidas e indeterminadas, con enlaces a evidencia. T vacío no acredita nada. Para el piloto sin decisión reservada exigir A = T, avance entre pasos y cierre releído. Repetir con caída del receptor y un control asistido que reduzca la razón. Las simulaciones aisladas no sustituyen el frente real.

## 5. Texto candidato para la guía de consumo · P5

### 0. Encabezado

P5 v0.1 · 2026-12-17 · pendiente de integración. El transportista autentica, el agente produce, D06 decide, D07 recupera y el registrador consume. Flujo 1 → 2 → 3 → 4 → 5 → 3 o 6. Issue gobernado con etiqueta `lf-profile-resume-governed` → Actions OIDC → Edge `lf-profiles-governance-caller-v1`, acción `harness_lifecycle_v1` para las operaciones expuestas. El rol de servicio permanece en servidor. JSON, UTC, idempotencia por binding y ocurrencia. Las funciones internas se muestran para identificar la autoridad.

### 1. Referencia v1

Parámetros obligatorios salvo indicación. Los ejemplos son proyecciones de la [traza aislada 49935336538](../consumo/carril_harness.md) y formas contractuales señaladas. Los símbolos entre ángulos se resuelven en el receptor. Nunca reenviar una muestra histórica.

#### 1. Declarar capacidad y resolver carril

Entrada del registro por interfaz, versión mayor, alcance y revisión habilitada. Devuelve componente calificado y carril compatible para la sesión. La declaración de instancia se hace tras admitir. Ejemplo de resolución propuesta `{"lane":"<carril>","owner":"<sesión>"}`. Si falta compatibilidad, recuperar revisión habilitada antes de ofertar. La resolución genérica sigue pendiente.

#### 2. Abrir y vincular

Entrada gobernada → `public.lf_execution_admit_v1(p_execution_id text,p_facts jsonb DEFAULT '{}')` → Edge `owner_declare` → `public.lf_execution_owner_declare_v1(p_execution_id text,p_lane text,p_owner text)`. Devuelven JSONB de admisión y declaración. Ejemplo tras admisión de `EXEC-NATIVE-49935336538`, forma de llamada derivada `{"op":"owner_declare","execution_id":"<id>","lane":"<carril>","owner":"<sesión>"}` → `{"outcome":"DECLARED","lane":"<carril>","idempotent":true}`. Verificar pin. EXECUTION_NOT_ADMITTED exige recuperar admisión. OWNER_ALREADY_DECLARED exige preservar vínculo y reconciliar.

#### 3. Recibir

Edge `{"op":"dispatch_claim","lane":"<carril>","owner":"<sesión>"}` → `public.lf_harness_dispatch_claim_v1(p_lane text,p_owner text)` → JSONB con outcome CLAIMED y contexto de §2, o EMPTY y próxima consulta. La proyección con lease es posterior al RPC. Ejemplo aislado `{"dispatch_id":1,"lease_fence":1,"execution_id":"EXEC-NATIVE-49935336538"}`. DISPATCH_OWNER_INVALID exige recuperar sesión autenticada. Si hay repair_order verificar su recibo antes de actuar.

#### 4. Entregar

Responder a EVALUATE por el generador nativo, conservando solicitud y binding. En aislamiento se usa `LF_NATIVE_DISPATCH_RESPONSE_V1`. Ejemplo parcial real `{"dispatch_id":1,"lease_fence":1,"dispatch_claim_sha256":"908f0ede801434c0f3caac7df3039ff85e5e8af03bb15d2c5f84a13f6399d240"}`. Adjuntar material del esquema fijado y esperar CONSUMED con recibo y cursor. NATIVE_CONTRACT_CLAIM_READBACK_REQUIRED exige releer claim y pin. NORMATIVE_LEDGER_REF_UNRESOLVED exige recuperar la referencia de la misma ejecución. El adaptador general aún no está habilitado.

#### 5. Continuar o reparar

Edge `{"op":"transition_decide","execution_id":"<id>","step_id":"<paso>","event":"RESUME","event_id":"<ocurrencia>","ci_run_id":"<corrida>"}`. Evento según contrato, event_id al reconsultar, ci_run_id para CI. Respuesta de transición con decisión y recibo. Aplicar §3. Ejemplo contractual REPAIR con d07_recovery.state DISPATCHED vuelve a 3. TIMEOUT_RETRY_CI_WAIT_EXPIRED deriva a recuperación D07. [Casos PG17 y retorno](../consumo/d07_reparacion.md).

#### 6. Retirar

Servidor `public.lf_execution_continuation_decide_v1(p_execution_id text)` → JSONB. Ejemplo real `{"status":"COMPLETED","decision":"NOT_CONTINUABLE","lease_live":false}`. Verificar recibo terminal, cursor nulo, cero despachos abiertos y lease liberado. RECOVER_CANONICAL_PARENT_CONTRACT devuelve control al padre. Para retirar capacidad, cesar nuevas asignaciones, drenar o suceder por registro y verificar recuperación histórica.

### 2. Esquemas compartidos

Usar la tabla de campos de §2 del diseño y los bindings de la guía §§1.3 y 1.5. Los errores nuevos devuelven domain, code y action de tipo texto por fallo. Conservar respuestas históricas.

### 3. Procedimiento automático

Ejecutar 1–2 una vez, repetir 3–5 por cursor y terminar con 6. Ante interrupción recuperar primero el recibo y la espera de §3 del diseño.

### 4. Límites y pendientes

La entrega autónoma requiere receptor activo o reanudable, ruta calificada y presupuesto. Antes de publicar la guía incorporar ejemplos completos de éxito y error del piloto por acción, sin exponer credenciales.

### 5. Historial

v0.1 · Diseño previo a P4. No activa rutas ni modifica contratos publicados.
