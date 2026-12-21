# Plan maestro del Adaptive Harness LF

**Fuente única de verdad** para continuar la construcción desde cualquier chat (Claude o GPT) sin reinterpretar. Este documento manda sobre conversaciones, handoffs y notas sueltas. Si algo de aquí contradice un chat, gana este documento; si está desactualizado, se corrige en un PR antes de seguir.

- Última actualización: 2026-12-19 09:44 Lima (UTC−5).
- Estado vivo (qué está en curso hoy): Issue **#6045 "Plan maestro Harness"** (fijado).
- Repo: `cristhianlujan/claude-persona-lf-patch`. Supabase: proyecto `mhwmirqcgxxukpctffuv`.
- Anexos en este repo:
  - Diseño de reglas como datos: [arquitectura/reglas_como_datos_v1.md](arquitectura/reglas_como_datos_v1.md)
  - Diseño del Creator flexible: [arquitectura/creator_flexible_v1.md](arquitectura/creator_flexible_v1.md)
  - Plantilla obligatoria de documentación de consumo: [consumo/_plantilla_api_v1.md](consumo/_plantilla_api_v1.md)
  - Cómo poner cualquier trabajo o agente en el carril del Harness: [consumo/carril_harness.md](consumo/carril_harness.md) (llega con P3, P4 y P5)
  - Estándar de construcción: `docs/lf_construction_standard_v1.md` y la sección "Antes de construir en el Harness" de `AGENTS.md`/`CLAUDE.md`.

---

## 0. Estado ejecutivo por objetivo

**Enforcement parcial.** P2c completó la publicación en sombra. Al corte, 4 de 4 reglas CI están publicadas y 0 de 4 son exigibles por fecha. A3 demostró reparación de evidencia en un caso. El cierre operativo de la hija conserva bloqueos normativos en sombra.

Las 12 agrupaciones resumen el mapa A–O de §4 sin sustituir sus bloques, tramos ni el orden de §6. T01 y T02 constan cerrados en el plan. Estos tramos no certifican la ejecución integral de ningún grupo. El porcentaje de un caso solo mide ese caso.

| Grupo ejecutivo | Evidencia al corte | Qué queda para acreditar el cierre |
|---|---|---|
| 01 Gobernanza y Núcleo | Parcial · P1–P2j publicados, 4 reglas CI versionadas | Verificar aplicación de la versión vigente en cada consumidor, incluido Creator (R05). |
| 02 Enforcement | Parcial · P3, P3b, P4 y A1 publicados. D06 en sombra en el caso A3 | Acreditar cobertura de pasos y efectos exigibles con recibos reales, incluida la ruta externa P5. |
| 03 Recuperación | Parcial · A3 reparó y revalidó el paso del recibo 53 | Verificar retorno normativo, agotamiento, plazo y aprendizaje en los carriles aplicables. D07h pendiente. |
| 04 Orquestación | Parcial · un retorno padre-hija cerrado. Dos ejecuciones abiertas con siete pasos | Resolver cada cursor por su propia evidencia y verificar C2a y continuidad externa. |
| 05 Creación de componentes | Parcial · Procesos 38/38 en lectura controlada y actualización 17/17 | Acreditar R05 y R07 con otra creación sin intervención por paso. |
| 06 Composición dinámica | Parcial · R02, R03, R04, R06 y R08 publicados | R09 #6042 en borrador. Verificar selección, omisión y uso por recibos de invocación. |
| 07 Aprendizaje | Parcial · #6135 y #6198 registran casos EKB | Mostrar recuperación y aplicación verificable del aprendizaje en una recurrencia. |
| 08 Evidencia y trazabilidad | Parcial · cadena A3 reconstruida, 38/39 pasos con recibo D06 | Determinar aplicabilidad de init_execution y acreditar identidad y cobertura en cada paso obligatorio. |
| 09 Eficiencia | Sin cierre acreditado · #6172 reutiliza evidencia | Medir por intento tiempos, tokens y operaciones repetidas antes y después (M1/M2). |
| 10 Calidad profesional | Piloto documental de Procesos · 2/2 informes revisados, 7 dimensiones por informe | Ver §7. Falta probar dependencias, diseño completo y desempeño comparado. |
| 11 Escalabilidad y resiliencia | Parcial · A2 publicado, P5b en espera | Demostrar concurrencia, exclusión, saldo compartido y aislamiento sin reclamar trabajo terminal. |
| 12 Consolidación | Pendiente · T06, DOCX, CUT e INV sin cierre acreditado | Verificar consumidores migrados, reversión y retiro de redundancias por alcance. |

### Evidencia de control y límites del cierre

- **Núcleo.** En `plataforma.nucleo_regla_versiones`, ENF_CI_STALLED y REJECTED v1 alcanzan su fecha el 31/12/2026 a las 17:18 y 17:19 Lima. PENDING v2 y UNDETERMINED_EXPIRED v1 el 01/01/2027 a las 13:28 y 13:29 Lima. PENDING v1 descartada. Reconsultar al vencer cada plazo y comprobar el efecto observado.
- **A3.** [Ciclo real](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7860748145) y [cierre de la hija](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7860949541). Recibos 53 → 60 → 61 → 62 → 63 STEP_REVALIDATED, despacho 8899, presupuesto 1/3. 42 recibos D06 en 38/39 pasos. 73 y 74 SHADOW BLOCK por pin y autoridad de ocurrencia ausentes. Sin PASS normativo ni permiso de efecto.
- **Cola.** En `private.lf_harness_dispatch_v1` unido por execution_id a `public.lf_operation_execution`, 5/5 QUEUED pertenecen a ejecuciones terminales (4 COMPLETED, 1 CONTROLLED_READ_ONLY_PASS). Medir de nuevo tras C2a. No inferir que hubo ejecución duplicada.
- **Ejecuciones.** Lectura de `public.lf_operation_execution` y `public.lf_operation_execution_steps`. Los sufijos de Gate 2 se añaden a `EXEC-PROFILE-GATE2-`. Un reporte RETURN_TO_ROUTER acredita la indicación de retorno, no la recepción por el Router.

| Ejecución | Estado observado | Alcance |
|---|---|---|
| 7017AB5FD8F956B2634738A3 | IN_PROGRESS · 7 pasos | Padre original del caso 53. Último paso observado research_baseline_freeze. Sin cierre. |
| EXEC-SKILL-9C74393523F60453 | CONTROLLED_READ_ONLY_PASS · 39/39 | Hija del caso 53. Solo lectura. |
| 0EB827DC444E60904717AC2B | IN_PROGRESS · 7 pasos | Revisar por separado antes de atribuir causa o reanudar. |
| EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-007 | CONTROLLED_READ_ONLY_PASS · 38/38 | Creación de Procesos. |
| 1EAA3F0DBC0BB13999E8DB10 y F79FFA032C404D2616236445 | COMPLETED · 11/11 cada una | Dos report_output de Procesos con PASS_REVIEWED_CURRENT_CONTEXT. |
| 823C0D7FD408B8505EABE2B9 y EXEC-SKILL-3994225C17920EDD | COMPLETED · 11/11 y 17/17 | Reparador y actualización de Procesos. #6192 y #6198. No cierra el padre 7017. |

## 1. Cómo retomar desde un chat nuevo (procedimiento)

1. Lee este documento completo y el Issue "Plan maestro Harness" (estado vivo).
2. Lee `AGENTS.md` §"Antes de construir en el Harness" y `docs/lf_construction_standard_v1.md`.
3. Respeta las pausas explícitas del dueño y distingue piezas publicadas de verificaciones pendientes (§0). Toma la primera fila de la §6 cuyo estado no sea PUBLICADO y cuyas dependencias estén PUBLICADAS. Esa es la siguiente pieza.
4. Si la pieza tiene PR abierto: revisa su HEAD, checks y la acción indicada en la columna "Siguiente acción". Si no tiene PR: usa la orden de la §9.
5. Antes de publicar cualquier cosa que cambie comportamiento, pide el OK del dueño (§2, regla R-09).
6. Al terminar cada paso: actualiza la tabla de la §6 en este documento (en el mismo PR de la pieza) y el comentario de estado del Issue.

Roles:
- **GPT** implementa (commits, PR, CI). En ChatGPT, proyecto "Harness refactorización de arquitectura y reglas": el plan va en el chat "Implementar sucesión menor"; la ejecución, en chats aparte (uno de reglas y uno de Creator). Cuando un chat se llena o responde corto, se abre otro en el mismo proyecto y se le pega primero este documento.
- **Claude** audita y da la aprobación técnica (checklist de la §8). No implementa salvo traspasos sin cambio funcional.
- **Dueño (Cristhian)**: aprueba publicar todo lo que cambia comportamiento.
- **Codex**: no se le envía nada salvo temas puntuales que pida el dueño.

Convenciones de comunicación:
- Español.
- Cada mensaje a GPT empieza con `[AAAA-MM-DD HH:MM Lima]`.
- No escribir mientras GPT responde.
- Pedir a GPT un commit por paso y que responda con SHA, PR y estado de checks.
- Reportar criterios como "n de m", sin porcentajes.

## 2. Principios y reglas del dueño (vinculantes)

| # | Regla |
|---|---|
| R-01 | **Escalabilidad primero.** Toda construcción debe soportar más volumen, nuevas variantes y el paso de estático a dinámico sin rehacer consumidores. Vale por encima de cualquier análisis. |
| R-02 | **Genérico.** Nada atado a una operación, canal o negocio. La selección es por nodo o tipo, nunca por literales. Aplica también al Creator. |
| R-03 | **Ciclo de vida para todo:** propuesto → sombra → exigible → deprecado → retirado, con auditoría. Vale para reglas, componentes, recetas, pasos, skills y capacidades. |
| R-04 | **Toda restricción trae su salida:** un código de error con su acción de corrección. Nunca un bloqueo sin salida. |
| R-05 | **Nada manual ni controles inmanejables.** No se agregan controles que dependan de pasos manuales o frenen la operativa (son muchos PR). |
| R-06 | **Sucesión tipo API:** modificar un componente nunca rompe a sus consumidores. Una versión menor se resuelve sola; una mayor abre línea nueva y coexiste (L09). |
| R-07 | **Una sola fuente de validación:** CI juzga el PR. El Harness consume ese resultado (ENF_CI_REJECTED) y corre en vivo los mismos validadores por paso (P4). |
| R-08 | **Sin tablas nuevas a la ligera.** No se agregan tablas ni columnas sin probar que lo existente no alcanza. Se piensa como arquitectura. |
| R-09 | **Publicación:** lo que cambia comportamiento se publica solo con el OK del dueño. Los traspasos sin cambio funcional (etiquetas, mapa, cierre de PR absorbidos) se publican sin esperarlo. |
| R-10 | **ZERO_COST:** sin APIs de pago. Las métricas son MEASURED (observadas por el Harness), AGENT_REPORTED o ESTIMATED, siempre etiquetadas. |
| R-11 | **No tocar** D06/D07 mientras tengan corridas en curso, ni el Router, ni `.github/` sin calificación CONTROL_SYSTEM. |
| R-12 | **Creator:** no reducir los 40 pasos, no debilitar jueces, no reusar evidencias solo por hash y no transferir autorizaciones ni efectos. |
| R-13 | **Documentación de consumo tipo API** en `docs/harness/consumo/<pieza>.md` para cada pieza. Sin ella, el PR no se aprueba. |
| R-14 | **Plan maestro vivo:** cada PR del Harness actualiza este documento (§6 y lo que cambie). Sin esa actualización, el PR no se aprueba. |
| R-15 | **Ruta autorizada:** lo que se engancha al Harness entra por una ruta autorizada (Train, Issue a OIDC), no por ceremonia de prompt. |

## 3. Arquitectura (resumen; el detalle está en los anexos)

**Quién decide y quién aplica**

| Pieza | Qué hace |
|---|---|
| Núcleo `plataforma.nucleo_*` | El único **PDP**: decide. Toda regla es dato, con versión, condición, efecto, vigencia, hash, nodo y aplicación HEREDA/FIJA/SOLO_AQUI. |
| D06 (enforcement), D07 (recuperación), PASE, helper `validation_report` | Son **PEP**: aplican. Piden el paquete vigente de su nodo, aplican el efecto y dejan un recibo. No contienen reglas literales. |
| `private.lf_component_*` | Registro modular: el código que produce hechos o evalúa (FACT_PRODUCER, EVALUATOR, OPERATION_STEP, SKILL, …), versionado tipo API (L09). |
| G05 `private.lf_typed_evidence_schema_registry_v3` y `fn_lf_typed_evidence_payload_valid_v3` | Define la forma de la evidencia. Corre antes que lo cognitivo. |

Regla práctica para saber qué tocar:
- Si cambia cuándo se bloquea o se espera, es un dato del Núcleo.
- Si cambia cómo se mide, es una revisión de componente.
- Si cambia la forma, es un esquema G05.

**Reglas como datos**
- Efectos: PERMITIR, BLOQUEAR, ESPERAR y CORREGIR.
- Sombra: `nucleo_version_publicar_v1` fija `exigible_desde = now() + plazo_dias`.
- Ruta sin migración: Issue con etiqueta `lf-profile-resume-governed` → job native-profile-resume (OIDC) → Edge `lf-profiles-governance-caller-v1` → `public.lf_nucleo_rule_governed_v1`, con las operaciones proponer, juzgar, promover y deprecar.
- El juez debe ser distinto de `origen.proponente`.
- Datos verificados:
  - La clase TRANSVERSAL solo se admite en el nivel GLOBAL o AMBITO. Los nodos ETAPA.* son AMBITO y los MODULO.* son MODULO.
  - Los códigos de regla no llevan punto.
  - `nucleo_errores` exige el prefijo NUCLEO_.

**Creator flexible**
- Pasos como datos: el tipo OPERATION_STEP, `execution_order` y `from_step`.
- Grafo y plan: `lf_creator_step_graph_v1` y `creator_plan_v1`.
- Revisión por paso v2 (Merkle), que coexiste con la v1.
- Habilidades como `capability_code@major`.
- Skills con enlace tardío: suscripción por criterio (`skill_code='*'`) y `skill_resolve_v1`.
- Nodo `PERFIL.*` en el Núcleo.

**Motor de creación genérico (R07, aprobado por el dueño el 2026-12-17)**
- Hay un solo motor, y cada tipo (PROFILE, SKILL, CAPABILITY, JUDGE, OPERATION_STEP, RULE) tiene su **receta como datos**, versionada y con ciclo de vida.
- Flujo único: proponer → G05 de la receta → juez independiente → sombra → exigible → deprecado → retirado.
- Si falta una pieza, el motor la crea con su receta: sub-creación padre-hijo, profundidad máxima como dato del Núcleo y detección de ciclos.
- Lo que solo lee (READ_ONLY) entra solo. Lo que escribe pide el OK del dueño.
- Todo lo creado nace con su documentación de consumo tipo API.
- El creador de jueces existente pasa a ser una receta, y se agrega la receta CAPABILITY.

**Flujo de publicación de un PR**
1. Sacarlo de borrador.
2. Agregar la etiqueta `ready-to-merge`.
3. El Merge Train hace el merge (uno a la vez).
4. Hacer el readback en Supabase.

Si el PR quedó atrás de main, se usa "Update branch". Un gate en rojo por STALE_BASE no es un defecto: se vuelve a correr al sincronizar o al etiquetar.

## 4. Mapa A–O (bloques) y tramos T01–T06

Cada PR lleva en su cuerpo un bloque `harness-map` V3 y las etiquetas `blk:<X>`, `t:<T0n>` y `dec:<integra|absorbe|espera>`, validadas con `scripts/lf_harness_map_v3.py`. Un PR con `dec:espera` no se publica.

| Bloque | Objetivo |
|---|---|
| A | Evolucionar la composición sin reescribir consumidores compatibles. |
| B | Que todo activo y paso sea descubrible y componible. |
| C | Descubrir y componer proveedores sin cableado manual. |
| D | Continuación automática de obligaciones aplicables, sin intervención humana innecesaria. |
| E | Evidencia autónoma con un solo dueño lógico, sin ejecución ni almacenamiento redundante. |
| F | Gobernar la construcción y la evolución con un solo estándar escalable. |
| G | Leer una vez donde sea válido, compartir contexto con seguridad y mover solo los cambios. |
| H | Reconstruir qué pasó, por qué y con qué datos, sin búsquedas amplias. |
| I | Reanudar solo el trabajo afectado, preservando obligaciones exitosas y la seguridad de los efectos. |
| J | Un solo contrato lógico de consulta, sin accesos repetidos a la fuente física. |
| K | Evitar que fallas locales o la saturación se propaguen a trabajo independiente. |
| L | Estado correcto y presupuesto compartido bajo operación paralela y distribuida. |
| M | Observabilidad accionable sin duplicar evidencia acreditada ni inflar el contexto. |
| N | Proteger identidad, alcance, datos y efectos en la composición dinámica y la caché. |
| O | Evitar que requisitos nuevos vuelvan inoperables operaciones no relacionadas. |

| Tramo | Meta |
|---|---|
| T01 | Inventario de mecanismos existentes por bloque (cerrado). |
| T02 | Contratos comunes y matriz de dueño único por subresponsabilidad (cerrado). |
| T03 | Descubrimiento progresivo, contexto compartido, transporte por referencia e invocación genérica. |
| T04 | Topología dinámica, padre-hijo, secuencial y paralelo, trazabilidad, recuperación parcial y presupuesto D07. |
| T05 | Requisitos de exigibilidad en las rutas de construcción; ciclo de vida de evidencia como primer caso. |
| T06 | Consolidar lo promovido, reconciliar consumidores, despliegue y reversión por alcance, y retirar lo redundante. |

La fuente completa del mapa es `docs/lf_construction_standard_dynamic_composition_candidate_v1.json`, en la rama `draft/lf-evidence-lifecycle-consolidation-v1`.

## 5. Historia ya publicada (contexto, no requiere acción)

- **Capacidades 4 a 7 del Harness:** ejecución durable, recuperación, validación tipada y contexto adaptativo, en #5630 a #5636. Ciclo de vida genérico en #5689, #5690 y #5693. Hechos, despacho y carriles en #5699, #5700 y #5701.
- **L09**, versiones tipo API: #5986.
- **Migración al mapa A–O:** cerrada el 2026-12-16. Productor de hechos en #5988 A, #6006, #6007 y #6003 B; clasificador del mapa en #6004.
- **Reglas transversales en el estándar:** #6008, que exige acumular todos los FAIL y correr G05 antes de lo cognitivo. Helper `validation_report` en #6011. Sección "Antes de construir" y plantilla de PR en #6028.
- **Calificación CONTROL_SYSTEM:** serie #6019, #6027, #6018, #6021, #6022 y #6020.

## 6. Secuencia de construcción (Frente R): estado y siguiente acción

Estados: PUBLICADO · EN TRAIN · APROBADO (falta el Train) · EN REVISIÓN · PENDIENTE.

**Secuencia histórica del dueño (2026-12-16 23:15 Lima):** terminar de publicar lo aprobado (#6041, #6038, #6040, #6043/#6044) → P2c → **P3 → P4 → P5** (enforcement y ejecución de agentes sin "continuar"; ahorra tokens y deja ver si el sistema construye bien) → R09 → R05 → R07. Lo que sigue en la tabla está en ese orden.

**Regla del dueño (2026-12-17 02:17 Lima):** desde que P3b esté publicado, el resto del plan se construye bajo el enforcement. Cada pieza corre como ejecución del Harness: D06 despacha y continúa, y D07 repara. Cada PR trae su verificación de que el enforcement funcionó (recibos de D06 y D07 de esa construcción). D07 avanza de la mano con D06 (fila D07c).

| Orden | Pieza | PR | Estado | Depende de | Siguiente acción |
|---|---|---|---|---|---|
| P1 | E1 a E3: efectos ESPERAR y CORREGIR, códigos por familia, nodos MODULO.* | #6031 | PUBLICADO | — | — |
| P1b | Acción obligatoria en la propuesta y contradicción entre claves | #6032 | PUBLICADO | P1 | — |
| P2a | E4: ruta gobernada Issue → OIDC → `lf_nucleo_rule_governed_v1` | #6033 | PUBLICADO | P1b | — |
| R02 | Tipos de componente OPERATION_STEP y SKILL | #6034 | PUBLICADO | L09 | — |
| R03 | `lf_creator_step_graph_v1` y `creator_plan_v1` (grafo y plan) | #6035 | PUBLICADO | R02 | — |
| R06 | Suscripción de skills por criterio y `skill_resolve_v1` | #6036 | PUBLICADO | R02 | — |
| P2b | Esquema G05 ci-run-observation/v1, parámetro NUCLEO.CI_STALL_AFTER_SECONDS=1800 y payloads de ENF_CI_PENDING, ENF_CI_STALLED y ENF_CI_REJECTED | #6037 | PUBLICADO (2026-12-16) | P2a | Proponer, juzgar y promover las 3 reglas por Issue (fila P2c) |
| P2j | Operación juzgar, con el juez distinto de `origen.proponente` | #6041 | PUBLICADO (2026-12-16, migración 20261217042000) | P2b | — |
| R08 | `capability_resolve_v1`, habilidades @major y plantilla del nodo PERFIL.* | #6038 | PUBLICADO (2026-12-16) | R02 | — |
| R04 | Revisión por paso v2 (Merkle, coexiste con la v1), `creator_step_invalidated_v1` y `lf_creator_pinned_context_v2` | #6040 | PUBLICADO (2026-12-16) | R03 | — |
| DOC | Documentación de consumo: reglas_como_datos y creator_flexible | #6043, #6044 | PUBLICADO (2026-12-16) | — | Completar las respuestas de ejemplo en el PR de cada pieza siguiente |
| PM | Este plan maestro (estado vivo en el Issue #6045) | #6046 | PUBLICADO (2026-12-16) | — | — |
| P2c | Reglas CI por Issue (sombra 14 días) y productor server-side de edad de espera | #6071; #6067–#6078; #6081/#6084/#6085; #6104–#6107 | 4/4 PUBLICADAS EN SOMBRA · productor activo · P2c CERRADO (18/12/2026) | P2b, P2j, P4 publicados | STALLED/REJECTED #6075/#6076 AUTO (23038/23039, +14 días); PENDING v1 DEVOLVER y DESCARTADA. #6085 merge 71de783a, Train R50350924914 COMPLETED, activación 3 MODULO.D06. #6077 v2/#6078 v1 propuestas (23052/23053), juicios CLAUDE INDEPENDIENTE PASS 7/7 #6104/#6105 (23064/23065), #6106/#6107 PROMOVIDA_AUTO (23066/23067; R50360823688/R50360827373), publicación 2026-12-18 18:28:57.620487Z y 18:29:23.525486Z; exigibilidad 2027-01-01 en esas mismas horas, plazo_ok=true, en_sombra=true. Sin modificar STALLED/REJECTED ni declarar consumo efectivo del registrador real D06; Frente A separado. Receptor candidato R50347675790 CONSUMED, no inferir cierre global MA01. [Guía](consumo/reglas_como_datos.md#6-p2c--productor-de-edad-de-espera-ci-activo) |
| P3 | D06 consume paquete MODULO.D06, sombra, efectos, E5, G05 y recibo | #6051 / Issue #6050 | PUBLICADO (candidato aislado; merge 32cac37b) | P2b, P2j publicados | P3b instala transición oficial; P2c para reglas |
| P3b | Transición oficial y recorder; CI leída por servidor y G05, ticks automáticos, salida CORREGIR con plazo | #6055 / Issue #6054 | PUBLICADO (merge 85cfaed3, Train R50026237142; Edge 50026535754) | #6051 publicado | P2c separado |
| D07c | Enlace normativo, investigación y continuidad | #6058 / Issue #6056 | D07c.3 PUBLICADO (merge 20922a86). Cierre integral de D07c.1 y D07c.2 sin acreditar en este corte | P3b | Reconciliar #5955, #5998, #6001, #6002 y #6023 con lo absorbido antes de retomar. Ver [guía](consumo/d07_reparacion.md) y §0. |
| P4 | Validación determinista por nodo y paso en D06 y PASE | #6066 / Issue #6065 | PUBLICADO · Train R50174060858 COMPLETED | P3, P3b y D07c.3 publicados | [Guía §1.9](consumo/carril_harness.md#19-p4--validación-determinista-por-paso-6066-issue-6065) · VALIDATOR registrado. La calificación y activación de revisiones/reglas siguen sus autoridades L09 y Núcleo. |
| A1–A3 | D06 en sombra, puerto D07 y ciclo real | #6099, #6101, #6130 | PUBLICADO · merges 6b159b39, 6e6972f3 y 81053354 | P3b, D07c.3, P4 | Migraciones 20261218191814, 20261218194939 y 20261219034500 verificadas. Train A3 R50442362402. Caso 53 revalidado, límites en §0. |
| A2 · Enforcement en vivo | Claim exacto D07 y reentrada D06 | #6101 | PUBLICADO · Train R50375318594 COMPLETED | A1, D07c.3 | No modifica claim general ni P5b. Ver A3 y §0. |
| C2a | Claim general ante ejecución terminal | #6109 | EN REVISIÓN · borrador | A2 | Verificar por separado exclusión del claim y reconciliación de la cola. |
| Frente D | Reglas documentales, procesos en sombra y EKB | #6127, #6128, #6129 | EN REVISIÓN · 0/3 fusionados | D1 → D2 | Reconciliar §6 al integrar D1. D2 y su EKB siguen abiertos. |
| Procesos | Formalización, validación, descriptor y aprendizaje | #6172, #6186, #6192, #6198 | PUBLICADO · d20569a2, b23725b2, ff56d6c8, 870b4ce2 | A3 para el caso de mapa | Train #6192 y #6198 COMPLETED. #6198 registra aprendizaje, sin modificar el comportamiento del Reparador. Ver §0. |
| Calidad profesional · frente 10 | Piloto de dos devoluciones y [comparador experimental](consumo/calidad_profesional.md) | §7, casos A y B | EN REVISIÓN · sin activación | Fuentes y rúbrica de Procesos | Verificar dependencias y casos reservados antes de atribuir mejora al Creator. |
| P5 | **Trabajo de agentes externos como ejecución del Harness**: cualquier agente/operación con carril declarado, D06 y D07; sin microcontinuación humana | Diseño #6070 aprobado / Issue #6079 | P5a #6080 PUBLICADO · P5b #6083 auditado, BORRADOR EN ESPERA por orden del dueño; P5c–d pendientes | P3, P3b, D07c.3 y P4 publicados | [Guía §1.10](consumo/carril_harness.md#110-p5--agente-externo-como-componente-p5a-diseño-6070-seguimiento-6079) · registro AGENT y resolución carril/dueño; [PASE R50178374463](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50178374463) en `d28ab0f7`: dos variantes, siete rechazos y descriptor negativo, paridad D07, 23 casos P4. [Receptor R50178374295, CONSUMED 1/1](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6079#issuecomment-7823965477), D06 LEGACY y 0 contratos de reparación D07 en esta corrida. P5a merge 483192f8, Train R50185882778 COMPLETED. P5b SHA 65e28305 (auditoría conjunta 18/12 12:22, 12/12 PG17, 5/5 guardas, receptor CONSUMED); decisión dueño 18/12 12:40: no modificar, sincronizar o publicar #6083 hasta nueva orden. No hay activación P5b ni piloto P5c acreditados. |
| DOCX | **Documentación centralizada:** un solo árbol `docs/harness/` con `INDEX.md` generado desde el registro de componentes y el Núcleo (nunca a mano); cada componente o regla guarda en sus datos la ruta y la versión de su guía; validador determinista (sombra → exigible) que marca los huecos con su acción; migración de los documentos sueltos de /mnt/project-files al árbol | — | PENDIENTE (en paralelo, no compite con P3–P5) | P2a | Orden §9.6 |
| R09 | Recibo SUBSCRIPTION_OBSERVED y `lf_skill_subscription_metrics_v1` | #6042 | EN REVISIÓN (después de P5) | R06 | Sincronizar y mostrar R09_BRIDGE_REGRESSION_PASS; luego el OK del dueño |
| R05 | Reglas CREATOR_STEP en MODULO.CREATOR (acíclico, juez obligatorio, retirar solo con sucesor) | ruta de reglas | PENDIENTE | P2j, R03 | Orden §9.2 |
| R07 | Motor de creación genérico con recetas (R07a, R07b, R07c) | — | PENDIENTE | P2j, R06, R08 | Orden §9.3 |
| D07h | Migrar `terminal_readback` de D07 al helper `validation_report` | — | PENDIENTE | D07 sin corridas | Su propio PR |
| CUT | Corte de `lf_operation_revision_sha256` de v1 a v2 | — | PENDIENTE (decide el dueño, por dato) | R04 | Proponer con evidencia |
| M1/M2 | Mejora 1 (medición honesta por intento) y mejora 2 (cápsula de políticas desde el manifest) | — | PENDIENTE | — | Ver `estado_del_arte_2026_brechas` |
| INV | Código duro por migrar a reglas: `require(...)` de D06/D07, controles de PASE, admisión directa e integral (absorbe #5935), hashes fijos del Creator, plazos a `nucleo_parametros` | — | PENDIENTE | P3 | Una familia por PR |

Deudas anotadas:
- Los CHECK con lista literal de `subject_type` (se resuelven en R07).
- Unificar la sucesión de CAPABILITY con L09.
- Una ruta gobernada para retirar reglas.

## 7. Criterios técnicos de aceptación por pieza

Todos aplican además el checklist de la §8.

- **P2c**
  - Hay 3 recibos G05 válidos.
  - El juicio lo registra un juez distinto de GPT.
  - Cada versión publicada tiene `publicada_desde` con fecha y `exigible_desde` igual a la fecha de publicación más 14 días.
  - D06 todavía no las consume, es decir, quedan solo en sombra.
- **P2j**
  - Si el juez es igual al proponente, devuelve NUCLEO_JUICIO_NO_INDEPENDIENTE con su acción.
  - `fn_lf_typed_evidence_payload_valid_v3` de main conserva todas las ramas, incluida ci-run-observation.
  - PG17 pasa.
- **R08**
  - `capability_resolve_v1` devuelve `code@major`.
  - Una menor se resuelve sola y una mayor coexiste.
  - La plantilla PERFIL.* HEREDA de su ámbito.
  - No se crean tablas.
- **R04**
  - `lf_operation_revision_sha256_v1` no cambia.
  - La v2 invalida solo el paso cambiado y sus descendientes.
  - `lf_creator_pinned_context_v2` no tiene hashes fijos.
  - Las 5 de 5 pruebas pasan, sin regresión en R02 ni R03.
- **R09**
  - Hay un recibo por selección observada y la métrica cuenta cuántas skills ve cada perfil y desde cuándo.
  - `lf_profile_native_bridge_prepare_v1` no tiene regresión (R09_BRIDGE_REGRESSION_PASS).
- **R05**
  - Una regla por restricción, cada una con un código y su acción, más pruebas positivas y negativas.
  - Sombra de 14 días.
  - Se aplican sin migración, por la ruta de reglas.
- **R07**
  - El motor no contiene ningún literal de tipo.
  - Agregar un tipo es registrar una receta.
  - Las recetas son componentes versionados que se admiten por la ruta de reglas.
  - Cada creación queda anclada a la revisión de su receta.
  - La profundidad máxima es un dato (NUCLEO.CREACION_PROFUNDIDAD_MAX).
  - Pruebas mínimas, todas en verde:
    1. Una skill que requiere una capacidad inexistente hace que el motor cree la capacidad.
    2. Un ciclo A→B→A falla con su acción.
    3. Un juez igual al proponente falla.
    4. Una receta de escritura queda en owner_decision_required.
  - Lo creado no pasa a sombra sin su documentación de consumo.
  - El creador de jueces existente sigue funcionando (sucesión menor).
- **P3**
  - D06 lee las reglas del paquete y no tiene literales.
  - Ante un resultado no clasificado, ESPERA acotado y deja un reporte.
  - El recibo guarda el hash del paquete consumido.
  - No hay regresión en las corridas nuevas.
- **P4**
  - Los mismos validadores de PASE corren por paso, según el nodo.
  - Ante una falla, devuelven todos los FAIL con su acción.
  - Hay una sola fuente: no se duplica la lógica de CI.
- **P5**
  - Es genérico: ningún literal de agente ni de operación. El agente se declara como dato (carril `lf_execution_owner_declare_v1`, tipo de agente en un registro existente) y la operación es cualquiera con contrato.
  - El agente externo recibe su siguiente paso por una ruta autorizada (Issue a OIDC o Edge) y entrega su resultado con un recibo G05. No hay un prompt manual en el medio.
  - D06 detecta una ejecución sin avance (lease vencido, CI pendiente o resultado no clasificado) y la re-despacha o espera según las reglas del Núcleo, sin cerrar el turno.
  - D07 repara la falla acotada y escala al dueño solo lo que exige su decisión, con código y acción.
  - El presupuesto, los reintentos y la profundidad son datos del Núcleo.
  - Prueba E2E: un frente de construcción real (por ejemplo, la siguiente pieza R) avanza de un paso al siguiente sin que nadie escriba "continuar". Se mide cuántos pasos avanzaron solos sobre el total.
- **P3, P4 y P5: guía de consumo obligatoria en el mismo PR.** Va en [consumo/carril_harness.md](consumo/carril_harness.md) y sigue la plantilla tipo API. Incluye el **procedimiento paso a paso, sin pasos manuales, para poner cualquier trabajo o agente en el carril del Harness**:
  - declarar el agente y su carril;
  - abrir la ejecución;
  - cómo recibe el agente su siguiente paso;
  - cómo entrega su resultado;
  - qué hacen D06 y D07 en cada estado;
  - cómo se retira.

  Cada paso lleva su función o ruta, sus parámetros, su respuesta, sus errores con su acción y un ejemplo real. Sin esta guía, el PR no se aprueba.
- **DOCX**
  - Hay una sola ubicación: todo vive bajo `docs/harness/` (`arquitectura/`, `consumo/`, `PLAN_MAESTRO.md`, `INDEX.md`).
  - La ruta y la versión de la guía se guardan en los campos jsonb que ya existen: el descriptor o metadata de la revisión en `lf_component_*` y la ficha de la versión en el Núcleo. No se agregan columnas.
  - Un generador determinista produce `INDEX.md` desde el registro de componentes y el Núcleo, con estas columnas: pieza, tipo, versión, estado de ciclo de vida, guía y versión de la guía. Correrlo dos veces da el mismo resultado.
  - El validador lista como hueco cada componente o regla activa sin guía, con una guía de versión anterior o con un índice desactualizado. Reporta todos los FAIL juntos y cada uno con su acción ("crear docs/harness/consumo/<pieza>.md con la plantilla", "regenerar el índice con <comando>").
  - El validador nace en sombra (reporta sin bloquear) y pasa a exigible por la ruta de reglas.
  - Los documentos sueltos de /mnt/project-files/adaptive-harness/ se migran al árbol o quedan marcados como históricos.
- **DOC**
  - Sigue la plantilla tipo API: encabezado; por función, firma, estado, parámetros, respuesta, errores con su acción, permisos y ciclo de vida, y ejemplos de OK y de error con la respuesta completa.

### Frente 10 · Calidad profesional del entregable

**Tercer lote · comparación de aceptación, §7 de la [guía](consumo/calidad_profesional.md).** Dos revisiones S26, mismos perfiles. Ambas detectan 107/107 negativos de la batería común y conservan 7/7 controles válidos. La actual detecta además 192/192 casos textuales. En Procesos, ambas admiten las seis contradicciones y dos controles válidos. Acierto 2/8 en cada revisión. Se generaron 16 registros test-evidence/v2 del experimento. Sin comprobación privada G05 ni cálculo vivo del Núcleo. Dictamen limitado a aceptación. La mejora de generación del Creator sigue sin acreditarse.

**Segundo lote de lectura · 19/12/2026.** [Adaptador](consumo/calidad_profesional.md) aplicado a A y B. Tres recibos enlazados a invocaciones por ejecución, productor y revisión. GLOBAL, ETAPA.EVALUACION y MODULO.CREATOR devolvieron 43 códigos vigentes distintos. Sin evidence_schema_version en las tres salidas. Ambos casos UNVERIFIED para el comparador. La evaluación documental permanece histórica. Falta ejecutar G05 sobre evidencia original tipada y evaluar el paquete efectivo. Las seis pruebas de Procesos en lf_test_runs pertenecen a una sola revisión f6fb8c8968a4. Ningún par reservado acreditado. El banco de 27 casos S27 B1 pertenece a BUILD_INTEGRAL_STORY_CREATOR_LF. No atribuir resultados a Profile Creator.

**Primer lote aislado.** Siete pruebas sintéticas de Procesos y Reparación cubren la comparación de hechos escalares y decisiones. Los recibos y el adaptador G05 son simulados. Pendientes la conexión con Núcleo, D04 y G05 reales, la evaluación de razonamiento y la comparación entre versiones.

**Alcance del piloto del 19/12/2026.** Evaluación documental de dos solicitudes de lectura de LF sobre el mismo proceso. La pregunta es si el informe justifica su decisión y qué trabajo puede usarse. Un retorno por falta de autoridad puede ser correcto aunque el diseño todavía no sea admisible. Se preservan los veredictos históricos. Esta evaluación no sustituye la calificación del Creator ni activa un control.

**Evidencia fijada.** Base `9dce774600fbef29810d0550073faf52d233407b`. [Rúbrica](../../profiles/process_architect/judges/score_rubric.md) y [fuentes del lote](../../profiles/process_architect/references/upload_batch_readback.json). En ambos casos el digest de la salida JSONB de la solicitud coincide con el paso 50 en Supabase. Las tres huellas de las salidas de skills coinciden con los recibos versionados. Los dos casos completaron 11/11 pasos. Son dos alcances de un proceso, no dos muestras independientes de mejora.

- **A · Módulo** [solicitud original](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6174) y [entregable](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6194), ejecución `1EAA3F0DBC0BB13999E8DB10`. Se esperaba reconstruir el flujo y revisar obligatoriedad. El mapa identifica 7 pantallas y 16 transiciones candidatas. Faltaba concretar la pantalla. Se devolvió el caso sin inventar reglas.
- **B · Pantalla** [solicitud original](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6175) y [entregable](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6195), ejecución `F79FFA032C404D2616236445`. Se esperaba además distinguir obligatoriedad por contexto. El mapa y la captura de 43 reglas (34 vigentes y 9 candidatas) se complementaron con 73 vínculos de campos. Los 20 obligatorios explícitos, 17 opcionales explícitos y 36 sin anulación local proceden de esos vínculos. El agregado de reglas por sí solo no determina la obligatoriedad.

**Aplicación de la rúbrica.** Cada celda describe la evidencia para un diseño listo para revisión. La última columna indica qué falta para esa finalidad. Los pesos diagnósticos no sustituyen las condiciones materiales.

| Dimensión | A · Módulo | B · Pantalla | Evidencia para resolver la brecha |
|---|---|---|---|
| Coherencia funcional | Identifica el objetivo y la falta de responsable. Queda pendiente la pantalla. | Identifica la pantalla y mantiene pendiente al responsable. | Identificar quién puede validar la reducción de recaptura y confirmar el objetivo. |
| Cobertura | Resume el flujo. El modelo tiene cero nodos, transiciones y decisiones. | Conserva el mismo resumen y los tres conjuntos vacíos. | Contrastar las 16 transiciones con actores, inicios, finales, decisiones y salidas de excepción. Explicar cualquier exclusión. |
| Trazabilidad | Las referencias sustentan el estado actual. La propuesta de recarga carece de vínculo directo en el mapa de evidencia. | Añade campos y recibo de pantalla. Falta enlazar cada decisión material con su regla. | Relacionar propuesta, fuente y revisión. Distinguir estado candidato de regla vigente. |
| Excepciones | Cinco escenarios planificados, incluidos duplicado y espera agotada. | Mismos escenarios. Faltan responsable y criterio de recuperación por excepción. | Verificar rechazo, reintento y recuperación sin duplicar lotes. Mantener aparte pruebas planeadas y ejecutadas. |
| Reutilización | Propone reutilizar TR_LOAD_REUPLOAD y preservar el historial. | Añade agrupación de errores por contexto. | Comparar alternativas, consumidores afectados y coste de cambiar la ruta. |
| Análisis crítico | Distingue permiso de responsabilidad y declara evidencia faltante. | Acierto comprobado. La etiqueta installment_amount es opcional en IMPORT_OFFERS y obligatoria en IMPORT_INSTALLMENTS. | Resolver las reglas base de los 36 vínculos sin anulación y justificar las decisiones pendientes. |
| Simplicidad | Propone consolidar errores y medir recargas por lote y tiempo hasta validación. | Conserva las medidas y evita agrupar por etiqueta sola. | Comparar intervenciones, tiempos y costes con la situación actual antes de afirmar mejora. |

**Dictamen documental.** RETURN en ambos casos para la admisión de un diseño terminado. Es coherente con RETURN_TO_ORCHESTRATOR y la suspensión de entregas. No se identificó causal de BLOCK en las salidas revisadas. La falta de un modelo terminado no es por sí misma un defecto de una devolución. La mejora del Creator al crear expertos sigue sin medir.

**Secuencia propuesta para implementar y verificar el frente 10**

1. **Fijar expectativas antes de ejecutar.** El responsable del proceso determina el objetivo y el resultado esperado por caso, las fuentes permitidas, los errores críticos y cuándo corresponde devolver o bloquear. Mantener la versión de la rúbrica junto a cada caso. Las expectativas reconstruidas en este piloto son retrospectivas.
2. **Vincular las dependencias.** Contrastar con D04, para cada exigencia, qué productor, acción, revisión y recibo la sustentan. Usar la composición del frente 06 para comprobar selección, omisión justificada y consumo efectivo. Probar que un recibo de otra ejecución se rechaza. La integración automática con D04 queda pendiente de prueba.
3. **Comprobar hechos antes de juzgar.** Verificar por G05 la evidencia tipada aplicable y acumular todos los fallos. Contrastar las cifras con las fuentes y separar ausencia de datos de un error de criterio. Si falta una fuente indispensable, devolver indicando qué recuperar.
4. **Evaluar el trabajo por dimensión.** Registrar expectativa, observación, fuente exacta, discrepancia, resultado y condición de corrección. Justificar toda exclusión. Aplicar la prioridad BLOCK, RETURN, PASS de la rúbrica. No admitir un diseño con errores críticos compensados por promedio.
5. **Corregir y repetir.** Vincular cada hallazgo a una corrección o a la decisión funcional pendiente. Repetir los controles afectados, comprobar regresiones y registrar en EKB la causa verificada y su prevención. Comprobar que otro caso recupera el aprendizaje.
6. **Medir al Creator.** Comparar dos versiones de creación en casos reservados con iguales instrucciones, fuentes, modelo y presupuesto. Incluir un diseño realizable con responsable confirmado, una devolución por evidencia insuficiente y un bloqueo por intento de exceder autoridad. Informar por caso y versión los aciertos justificados, errores críticos, omisiones y regresiones. Una mejora exige corregir una brecha reproducible conservando los controles y resultados previamente acreditados. No extrapolar a otras especialidades sin replicar la evaluación.

**Cierre pendiente.** Requiere evidencia de la cadena de dependencias, un diseño completo evaluado, los casos de frontera y el comparativo reproducible. No hay puntaje de mejora del Creator acreditado por este piloto.

## 8. Checklist de auditoría (11 puntos; se aplica a cada PR)

1. El validador devuelve TODOS los FAIL (`validation_report`) y no se corta en el primero.
2. La capa determinista G05 corre antes de lo cognitivo.
3. Toda restricción devuelve un código con su acción de corrección (`nucleo_errores`).
4. Es genérico: no tiene literales de operación, canal ni negocio, y selecciona por nodo o tipo.
5. Tiene ciclo de vida completo y reutiliza el Núcleo y el registro de componentes (L09).
6. Migración y SQL:
   - No agrega tablas ni columnas sin probar que lo existente no alcanza.
   - Tiene una sola migración, con versión ÚNICA verificada contra main y los PR del frente.
   - Las pruebas PG17 están fuera de la migración y enganchadas a `sandbox/lf_contract_gate_test/nucleo_ci/run_pg17.py`.
   - No usa EXECUTE dinámico ni toca `.github/`.
   - Usa paréntesis en toda expresión que combine `->` o `#>` con `-`, `@>`, `?` o `?&`.
7. El bloque harness-map V3 es válido y tiene las etiquetas `blk:`, `t:` y `dec:`. Con `dec:espera` no se publica.
8. No toca D06/D07 en curso ni el Router. Es ZERO_COST. La respuesta trae el SHA y el estado de PASE, parity, pase-merge-gate y F0.
9. Tiene documentación de consumo tipo API actualizada en `docs/harness/consumo/<pieza>.md`.
10. **Actualiza este plan maestro** (fila de la §6 y lo que cambie) y el comentario de estado del Issue "Plan maestro Harness".
11. **Ningún ESPERAR sin salida automática verificable:** reconsulta/despacho del mismo sujeto, plazo fijo, acción y recibo al vencer. Probar salida por éxito, fallo, vencimiento y dependencia caída; ningún timeout se presenta como cierre ni exige un OK humano para continuar dentro del mandato.

Señales de alarma ya vistas:
- La precedencia de operadores en SQL falló 2 veces.
- Hubo versiones de migración repetidas entre PR.
- Varios PR redefinen `fn_lf_typed_evidence_payload_valid_v3`, y el último en entrar debe incluir todas las ramas.
- Un gate en rojo por base vieja se arregla con Update branch; no es un error del PR.
- No hay que revisar los cientos de PR abiertos para verificar la unicidad de versión: basta con main y los PR del frente.

## 9. Órdenes de referencia por pieza

Consultar §6 antes de reutilizar una orden. §9.1 y §9.4 son antecedentes de piezas publicadas. §9.5 conserva la pausa de P5b indicada en §6.

Todas empiezan con `[AAAA-MM-DD HH:MM Lima]` y con: "Lee docs/harness/PLAN_MAESTRO.md, AGENTS.md §'Antes de construir en el Harness' y docs/lf_construction_standard_v1.md."

**9.1 Chat Reglas: P2c, reglas de CI en sombra**
> #6037 y #6041 están publicados. Ejecuta el procedimiento de `sandbox/lf_contract_gate_test/nucleo_ci/r_p2b/`:
> 1. Recupera #6067, #6068 y #6069 y comprueba los recibos G05 de propuesta contra el estado vigente. No repitas las propuestas ni las reetiquetes.
> 2. #6072–#6074 juicios registrados, #6075/#6076 promovidas. Después del ACTIVATE #6085, #6077/#6078 fueron despachadas (23052/23053), juzgadas por CLAUDE INDEPENDIENTE PASS 7/7 (#6104/#6105, 23064/23065) y promovidas AUTO (#6106/#6107, 23066/23067). No repetir juicio ni propuesta.
> 3. Cierre 18/12: readback de las cuatro PUBLICADA, plazo_ok y en_sombra true. Conservar fechas/versiones y pines; comprobar consumo efectivo sin efectos anticipados en el Frente A, no reabrir P2c.
>
> Devuelve el readback de cada paso: recibo G05, publicada_desde y exigible_desde (+14 días). Actualiza docs/harness/consumo/reglas_como_datos.md y la §6 del plan maestro. Responde con los números de Issue y el readback.

**9.2 Chat Reglas: R05**
> Propone por la ruta gobernada, sin migración, las reglas de la familia CREATOR_STEP en MODULO.CREATOR, o en su AMBITO padre si la clase lo exige:
> - (a) El grafo es acíclico y toda entrada tiene un productor activo (usa lf_creator_step_graph_v1).
> - (b) Todo paso cognitivo tiene binding de juez, sin bajar la severidad.
> - (c) Retirar un paso exige un sucesor en lf_component_succession_v1.
>
> Cada regla lleva su código en nucleo_errores, su acción de corrección, pruebas positivas y negativas, y sombra de 14 días. Actualiza la documentación de consumo y el plan maestro. Responde con el SHA, el PR y los checks.

**9.3 Chat Creator: R07, motor de creación genérico**
> PR borrador. La migración debe tener una versión única, verificada contra main y los PR del frente.
>
> Regla: hay un solo motor. Cada tipo de pieza (PROFILE, SKILL, CAPABILITY, JUDGE, OPERATION_STEP y RULE) tiene su RECETA como datos, registrada como componente versionado en lf_component_*. No crees tablas nuevas; si crees que hace falta una, primero demuestra que lo existente no alcanza.
>
> Flujo único para todo tipo: proponer → capa determinista G05 de la receta → juicio con un juez distinto del proponente → sombra → exigible → deprecado → retirado, con auditoría.
>
> 1. creation_recipe_v1: la receta declara pasos, piezas requeridas (por tipo y criterio, no por id), esquema G05 de la salida, jueces y efectos.
> 2. component_propose_v1(tipo, receta, revisión, pruebas), genérico: resuelve las piezas requeridas. Si falta una, abre una sub-creación con la receta de ese tipo (grafo padre-hijo). La profundidad máxima es el dato NUCLEO.CREACION_PROFUNDIDAD_MAX, nunca un literal. Detecta ciclos y devuelve un error con su acción.
> 3. Migra el creador de jueces existente a la receta JUDGE sin romper a sus consumidores (sucesión menor) y crea la receta CAPABILITY. PROFILE y SKILL usan como datos las recetas actuales del Creator y del Skill Creator.
> 4. Una regla del Núcleo decide por efecto: READ_ONLY pasa a sombra y después a exigible sola; con efectos de escritura, queda en owner_decision_required.
> 5. Activación en lf_component_activations_v1 con consumer_scope.
> 6. Resuelve aquí la deuda de los CHECK con lista literal de subject_type: valida contra lf_component_types_v1.
> 7. Las recetas tienen versión y ciclo de vida propios y se admiten por la ruta de reglas del Núcleo. Cada creación queda anclada a la revisión exacta de su receta.
> 8. Todo componente creado nace con su documentación de consumo tipo API (docs/harness/consumo/_plantilla_api_v1.md), generada desde la receta y la salida validada. Sin esa documentación no pasa a sombra.
>
> El código del motor no queda atado a ningún tipo u operación: agregar un tipo es registrar una receta. Usa validation_report con todos los FAIL.
>
> Pruebas: las 4 de la §7 (R07). Documenta en docs/harness/consumo/motor_creacion.md. Si el alcance no entra en un PR, divídelo:
> - R07a: recetas y propose genérico.
> - R07b: sub-creación y ciclos.
> - R07c: migración de jueces y receta de capacidades.
>
> Actualiza el plan maestro. Responde con el SHA, el PR y los checks.

**9.4 Chat Reglas o chat Enforcement: P3 y P4** (prioridad 1 y 2; P3 separado de #6026 por orden del revisor)
> P3: D06 consume el paquete vigente de MODULO.D06 (que hereda de ETAPA.ADMISION) en lugar de literales. Un resultado no clasificado se trata como ESPERAR acotado más un reporte. El recibo guarda el hash del paquete. CI_PENDING pasa a exigible según su fecha.
>
> P4: D06 corre por paso los mismos validadores que PASE, seleccionados por nodo, acumulando todos los FAIL con su acción. No dupliques la lógica de CI: la fuente es una sola.
>
> Cada uno en su PR, con pruebas de no regresión. Actualiza el plan maestro.

**9.5 Chat Reglas: P5, agentes externos como ejecución del Harness** (después de P4)
> Diseña e implementa, en PR separados, la ruta genérica para que el trabajo de cualquier agente externo (GPT, Claude, Codex u otro) sobre cualquier operación corra como ejecución del Harness:
> 1. Inventario de lo que ya existe: carriles (`private.lf_execution_lane_v1`, `lf_execution_owner_declare_v1`), cola de despacho (`lf_harness_dispatch_tick_v1`), claim/lease, continuación nativa y la ruta Issue a OIDC. Reutiliza; no crees tablas sin probar que lo existente no alcanza.
> 2. El contrato del agente externo: cómo recibe el siguiente paso (paquete de contexto acotado) y cómo entrega el resultado (recibo G05), por una ruta autorizada.
> 3. D06 aplica las reglas del Núcleo para continuar, esperar o re-despachar sin cerrar el turno, y D07 repara.
> 4. Prueba E2E con un frente real, sin "continuar" humano.
>
> Cumple los criterios P5 de la §7. Actualiza el plan maestro. Responde con SHA, PR y checks.

**9.6 Chat Reglas o un chat de documentación: DOCX**
> Construye la documentación centralizada según los criterios DOCX de la §7.
>
> Partes:
> 1. Convención de árbol y plantilla, ya presentes en `docs/harness/`.
> 2. Registrar `doc_path` y `doc_version` en los jsonb existentes del registro de componentes y del Núcleo. No agregues columnas. Haz el backfill de lo que ya tiene guía.
> 3. Script generador de `docs/harness/INDEX.md`, determinista.
> 4. Validador en sombra, con todos los FAIL y su acción, conectado a la regla del Núcleo (sombra 14 días). Sin un workflow nuevo: usa el carrier existente.
> 5. Migra al árbol los documentos útiles de la carpeta del proyecto.
>
> Cumple el checklist de 10 puntos. Actualiza el plan maestro. Responde con SHA, PR y checks.

## 10. Datos operativos útiles

- Para publicar un PR por API:
  - `POST pulls/N/ccr/ready_for_review`
  - luego `POST issues/N/labels` con `ready-to-merge`
  - para sincronizar, `PUT pulls/N/update-branch`
- Las calificaciones CONTROL_SYSTEM no pueden entrar por el Train. Requieren base == main y el head exacto; el dueño pega el SQL en el SQL Editor (plantilla en el precedente #6019).
- Las pruebas locales de PostgreSQL usan PG17 o PGlite 0.3.x; el carrier es `nucleo_ci/run_pg17.py`.
- Chats GPT vigentes (pueden cambiar; el Issue de estado tiene los actuales):
  - Reglas: "Auditoría PR OIDC".
  - Creator: "Auditoría R09 flex".
  - Plan: "Implementar sucesión menor".

