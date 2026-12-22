# Plan maestro del Adaptive Harness LF

**Fuente única de verdad** para continuar la construcción desde cualquier chat (Claude o GPT) sin reinterpretar. Este documento manda sobre conversaciones, handoffs y notas sueltas. Si algo de aquí contradice un chat, gana este documento; si está desactualizado, se corrige en un PR antes de seguir.

- Última actualización: 2026-12-21 19:47 Lima (UTC−5).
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

**Exigibilidad por alcance.** Las cuatro reglas CI son exigibles desde el 21/12/2026. D06 es exigible para nuevas ejecuciones GATE2 con OIDC (#6341). D07 atiende rechazos ENFORCED del registrador (#6324 y #6364). Distribución cubre 11/11 perfiles (#6297) y Transporte D quedó calificado (#6313). La cobertura de distribución no certifica el cierre de ejecuciones individuales.

Las 12 agrupaciones resumen el mapa A–O de §4 sin sustituir sus bloques, tramos ni el orden de §6. T01 y T02 constan cerrados en el plan. Estos tramos no certifican la ejecución integral de ningún grupo. El porcentaje de un caso solo mide ese caso.

| Grupo ejecutivo | Evidencia al corte | Qué queda para acreditar el cierre |
|---|---|---|
| 01 Gobernanza y Núcleo | Parcial · P1–P2j publicados, 4 reglas CI versionadas | Verificar aplicación de la versión vigente en cada consumidor, incluido Creator (R05). |
| 02 Enforcement | Parcial · P3, P3b, P4 y A1 publicados. A3 histórico en sombra y GATE2 exigible desde #6341 | Acreditar cobertura de pasos y efectos exigibles con recibos reales, incluida la ruta externa P5. |
| 03 Recuperación | Parcial · A3 revalidó el paso del recibo 53. Producto registró BLOCK 524, orden 525 y DISPATCHED 526 | Verificar retorno normativo, agotamiento, plazo y aprendizaje en los carriles aplicables. D07h pendiente. |
| 04 Orquestación | Parcial · un retorno padre-hija cerrado. Dos ejecuciones abiertas con siete pasos | Resolver cada cursor por su propia evidencia y verificar C2a y continuidad externa. |
| 05 Creación de componentes | Parcial · Procesos 38/38 en lectura controlada y actualización 17/17 | Acreditar R05 y R07 con otra creación sin intervención por paso. |
| 06 Composición dinámica | Parcial · R02, R03, R04, R06 y R08 publicados | R09 #6042 en borrador. Verificar selección, omisión y uso por recibos de invocación. |
| 07 Aprendizaje | Parcial · #6135 y #6198 registran casos EKB | Mostrar recuperación y aplicación verificable del aprendizaje en una recurrencia. |
| 08 Evidencia y trazabilidad | Parcial · cadena A3 reconstruida, 38/39 pasos con recibo D06 | Determinar aplicabilidad de init_execution y acreditar identidad y cobertura en cada paso obligatorio. |
| 09 Eficiencia | Sin cierre acreditado · #6172 reutiliza evidencia | Medir por intento tiempos, tokens y operaciones repetidas antes y después (M1/M2). |
| 10 Calidad profesional | Paso 70 candidato · dos mapas incompletos detectados | Comparar entregables con fuentes, resultados esperados y errores observados. El PASS del flujo por sí solo no mide calidad. |
| 11 Escalabilidad y resiliencia | Parcial · A2 publicado, P5b en revisión | Demostrar concurrencia, exclusión, saldo compartido y aislamiento sin reclamar trabajo terminal. |
| 12 Consolidación | Pendiente · T06, DOCX, CUT e INV sin cierre acreditado | Verificar consumidores migrados, reversión y retiro de redundancias por alcance. |

### Evidencia de control y límites del cierre

- **Núcleo.** `plataforma.nucleo_regla_versiones` registra el 21/12/2026 en Lima ENF_CI_STALLED v2 a las 10:01, ENF_CI_REJECTED v2 a las 10:02, ENF_CI_UNDETERMINED_EXPIRED v2 a las 10:03 y ENF_CI_PENDING v3 a las 10:04. Verificar los efectos con los recibos de cada ejecución.

#### Evidencia histórica anterior al cambio de exigibilidad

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

### SALY · módulos

Lista abierta al 22 de diciembre de 2026. Cada chat actualiza su fila con evidencia del módulo. R2 formaliza las reglas por negocio. El dictamen de un mapa no acredita la publicación de sus reglas.

#### Módulos existentes

| Módulo | Chat | Procesos | Reglas candidatas | Juicio | Publicación de reglas |
|---|---|---|---|---|---|
| Carga masiva | Avance de activación | Mapa de 3 flujos completado (#6518, #6519) | 56 en el mapa, 26 con prefijo CMO en el Núcleo | PASS del mapa. Juicio de reglas CMO pendiente | Pendiente |
| Login B2B | Avance de activación | Propuesta revisada (#6487) | 41 contratos propuestos (#6496) | Quality Pack devolvió la propuesta para corregir (#6497) | Pendiente |
| Tesorería | Principal · seguimiento | Módulo existente, cierre de Procesos por verificar | 95 TES en el Núcleo | 3 reglas con PASS, 92 sin juicio registrado | Pendiente |

#### Módulos que faltaban

| Orden | Módulo | Estado en el Núcleo | Lo que ya existe | Falta | Depende de |
|---|---|---|---|---|---|
| 1 | Alta individual | Nuevo, en EMPRESAS | CMO-026, ONB-013 a 016 y 031, D-23, CONF-02 (L07) | Reglas propias, proceso y pantalla | Carga masiva (mismos campos y CHECKER) |
| 1 | Mantenimiento y reactivación de trabajadores | Nuevo, en EMPRESAS | CMO-004, CONF-02, D-23 (botón que solo activa) | Reglas propias, proceso y pantalla | Alta individual |
| 1 | Baja individual | Nuevo, en EMPRESAS | D-04, D-23, D-36, ONB-017, TES-043/087/088/099, HOME-D07 | Motivos de baja, permiso, abono en estado incierto, pantalla | Tesorería y motor de abonos |
| 2 | Baja masiva | Nuevo, en EMPRESAS | CMO-026; la baja autorizada prevalece sobre una actualización masiva (L07) | Plantilla, motivos por fila, reporte, pantalla | Baja individual y carga masiva |
| 2 | Búsqueda de trabajadores | Nuevo, en EMPRESAS | D-23 | Filtros, datos visibles por permiso, exportación, pantalla | Permisos y empresa activa |
| 2 | Registro de empresas y corporaciones | Nuevo, ADMINISTRACION | HOME-D06, D-08, pantalla candidata Configuración de empresa v0.1, saly.client_companies y company_profiles (ver si sirven) | Reglas de alta, cambios, suspensión y activación; proceso | Producto y parámetros por empresa |
| 2 | Usuarios, roles y permisos | Nuevo, ADMINISTRACION | TES-003/058/068, RGL-013, D-27 | Catálogo de permisos por acción y de roles por portal | Login |
| 3 | Mantenimiento de producto | Nuevo, ADMINISTRACION | DEC-011, DEC-049, RGL-014, commercial_rules, commission_tiers | Alta, versión, vigencia y asignación a empresas; pantalla | Empresas y parámetros |
| 3 | Ofertas | Nuevo | Sin reglas SALY; LF B2B-OFERTA-001 solo referencia | Definición de negocio del dueño | Producto |
| 3 | Mantenimiento de parámetros | Nuevo como módulo; ONB-030 ya gobierna | saly.config_global (81), MAB-009, TES-056/058/074 a 077/096 | Inventario por dueño, quién edita, vigencia, historial; pantalla | Usuarios y permisos |

También para la cola: gestión de adelantos, bandeja de autorizaciones, pagos y conciliación (HOME-D08), reportes (D-03, D-36), notificaciones (D-08).

#### Frentes

| Frente | Chat | Cola |
|---|---|---|
| 1. Carga masiva y Login | Avance de activación | Reconciliar 26 del Núcleo con 56 del L07 y #5000; luego Login (41 contratos) |
| 2. Trabajadores | Análisis de procesos SALY | Alta individual, mantenimiento y reactivación, baja individual, baja masiva, búsqueda |
| 3. Administración | este chat | Empresas y corporaciones, usuarios y permisos, notificaciones |
| 4. Producto y parámetros | Documentar módulos SALY | Inventario y mantenimiento de parámetros, producto, ofertas (cuando el dueño la defina) |
| 5. Reglas devueltas | R2 | 17 devueltas; respaldo de 20 de tesorería; adelantos, pagos y reportes |

Fuente de ambas tablas y de la cola adicional: `formalizacion_reglas/orden_gpt_ruta_por_negocio.md`, facilitada por el dueño el 22 de diciembre de 2026. «Este chat» identifica a Consolidación, ahora frente 3. El orden indica prioridad, no avance. Notificaciones se sigue en la cola adicional.

**Ruta de reglas.** #6588 ya se publicó. R2 puede dar de alta nodos y familias, proponer y juzgar por negocio. La publicación de reglas SALY requiere la decisión del dueño. Registrar por separado el avance de Procesos, las candidatas, el juicio y el recibo de publicación. El estado de los módulos existentes se contrasta con `saly.nucleo_reglas` y `saly.nucleo_juicios`.

#### Seguimiento por frente · 22 de diciembre de 2026

Las dos tablas de la orden se conservan como línea de partida. Este corte distingue el resultado de Procesos del juicio de las reglas. No se acredita publicación de reglas SALY en estos paquetes.

| Frente y módulo | Procesos | Candidatas y fuente | Juicio y siguiente acción |
|---|---|---|---|
| 1 · Carga masiva | Mapa previo #6518 y #6519 | #6617 relaciona 56 códigos con 26 del Núcleo y propone 44 registros | R2 verifica las equivalencias antes de juzgar |
| 1 · Login B2B | 41 contratos | #6617 responde seis observaciones | Falta nuevo dictamen de Quality Pack |
| 2 · Trabajadores | 5/5 con 11/11 | Alta #6603, mantenimiento y reactivación #6605, baja individual #6606, baja masiva #6607 y búsqueda #6609 | Paquetes para R2. El PASS de Procesos no promueve reglas |
| 3 · Empresas y corporaciones | 11/11 · 8D73A0A0 | #6613 y HOME-D06 cotejada con L01 | PASS de Procesos. Falta cotejar Configuración de empresa v0.1 |
| 3 · Usuarios, roles y permisos | 11/11 · 0D02B57F | #6613 · TES-003 y TES-058 | PASS de Procesos. Precisar permisos por acción |
| 3 · Notificaciones por empresa | 11/11 · AB5691F2 | #6613 · D-08 cotejada con adenda v4.2 | PASS de Procesos. Resolver referencia TES-098 |
| 3 · Bandeja de autorizaciones | Recorrido documental #6665 | HOME-D02 opción B y HOME-D06 | Falta precisar la autoridad y el vencimiento de excepciones |
| 4 · Parámetros y producto | Cierre del perfil por acreditar en cada PR | Inventario #6608, mantenimiento de parámetros #6610 y de producto #6611 | R2 contrasta las propuestas con fuentes y vigencias |
| 4 · Ofertas | Propuesta #6645 | Verificar alcance de empresas y trabajadores con el dueño | Sin publicación autorizada |
| 5 · R2 y Tesorería | Ruta de #6588 verificada en #6615 | 17 devoluciones y respaldo de 20 TES en la cola original | Confirmar resolución por regla antes de actualizar los totales |
| 5 · Adelantos, pagos y reportes | Adelantos 11/11 en #6657 | Excepciones y saldo extraordinario documentados | Verificar los recibos de pagos y conciliación y de reportes por separado |

## 1. Cómo retomar desde un chat nuevo (procedimiento)

1. Consulta el [índice de versiones](INDEX.md). Lee este documento completo y el Issue "Plan maestro Harness" (estado vivo).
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
| R-02 | **Principio rector de construcción genérica y reutilización transversal.** Toda capacidad del Harness, incluido el Creator, se diseña desde el inicio para todos los componentes compatibles, actuales y futuros. El piloto valida la capacidad. Su alcance se define por contrato y la selección se hace por nodo o tipo. Las particularidades de cada perfil, skill, operación, canal o negocio se declaran en datos o configuración, sin fijar sus identificadores en el código. |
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
- Flujo único: proponer → G05 de la receta → procedimiento de juicio en el mismo contexto → sombra → exigible → deprecado → retirado.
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

| Frente | Estado | Siguiente acción |
|---|---|---|
| F/T05 · SALY · Administración | Frente 3 · [Empresas y corporaciones](consumo/saly_admin_empresas_corporaciones.md), [usuarios, roles y permisos](consumo/saly_admin_usuarios_roles_permisos.md) y [notificaciones por empresa](consumo/saly_admin_notificaciones_empresa.md). | Procesos 3/3 con 11/11. Cotejar pantalla de configuración. R2 formaliza tras la revisión de fuentes y dependencias. |
| F/T05 · SALY · [Bandeja de autorizaciones](consumo/saly_bandeja_autorizaciones.md) | HOME-D02 opción B y HOME-D06 contrastadas en Drive. | R2 contrasta CMO con #6617. Dueño define la autoridad y caducidad de las excepciones. |
| N/T04 · R2 evento | #6614 · Separar el informe de la auditoría operativa de reglas. | Tras Train, comprobar recibos y versiones antes de continuar con las devueltas. |
| F/T05 · Procesos SALY Trabajadores | EKB candidata de alta y mantenimiento. Tres fichas y una recurrencia del juicio en contexto. | Train y lectura por fuente de cuatro eventos. |
| N/T04 · R2 A | [Reglas por negocio](consumo/reglas_como_datos.md) · #6588 publicado en 0b219724. Train 50987858941 COMPLETED. Propuesta v3 en plataforma y v2 en lf_ops y saly. Readback de las cuatro puertas en 3/3. | Verificar tres fichas EKB y una recurrencia. Frente 5 revisa devueltas y contrasta las fuentes de Tesorería. Sin promoción de SALY. |
| F/T05 · [SALY · módulos](#saly--módulos) | Lista abierta por módulo y chat. | Verificar cada etapa y formalizar las reglas por R2. |
| F/T05 · UI Architect | LF 54B2E3FF y SALY 5E34C91F con 11/11, PASS del paso 70 y recibo READY. Contrato compartido #6448. | Auditar las cuatro fichas EKB y verificar sus eventos tras Train en #6045. |
| F/T05 · [Calidad profesional](consumo/calidad_profesional.md) | Paso 70 candidato con conectividad y cobertura por arista. | Auditar PG17 y tramitar EKB por Train. |
| F/T04 · 07 Aprendizaje D07 | Candidato. Órdenes SQL de CI y paso con receta EKB y delta revalidado. | Verificar PASE y readback posterior al Train con recurrencia real. |
| F/T06 · Consolidación 12 · EKB | Candidato. Cinco fichas y una recurrencia de los lotes de consolidación. | Train y lectura de fichas y eventos por fuente en #6045. |
| F/T04 · Sucesión GATE2 | #6368 publicado. #6369 llegó al contexto y #6370 al modelo. | Mantener pines al continuar. |
| F/T04 · Contexto de módulo SALY | #6376 publicado. Producto 11/11, 524 BLOCK → 526 DISPATCHED → 534 STEP_REVALIDATED, 9065 DONE. | Verificar recibo EKB de la recuperación por Train. |
| F/T04 · Contexto de pieza publicitaria SALY | Candidato. UX y UI se detuvieron en context_admission con BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED (#6427, #6429) porque el lector no reconoce piezas de P5. | Tras Train ejecutar UI con negocio SALY y verificar READY en context_admission. UX requiere además su runtime binding para el paso 50. |
| F/T04 · Autoridad de esquemas S26 | #6382 confirmó 3/15 y autoridad no resuelta. | Tras Train medir el árbol original y exigir vínculo, prueba y confirmación semántica antes del cierre. |
| F/T06 · Consolidación 12 | [Inventario](CONSOLIDACION_INVENTARIO.md) #6373, [lotes 1 y 2](consumo/consolidacion.md) #6399 y #6407 y [lote 3 INV](consumo/consolidacion_inv_programa.md) #6413 publicados. Lote 4 DOCX candidato | [Índice](INDEX.md) generado desde L09 y Núcleo. Verificar reversión y completar vínculos por propietario. |
| F/T06 · Lote 7 INV | [Cierre nativo](consumo/consolidacion_inv_cierre.md) candidato | Contrastar tres fallos independientes y reversión del recibo en PG17. |
| F/T06 · INV sucesor | [Cursor y reserva](consumo/consolidacion_inv_sucesor.md) candidato | Verificar rechazo doble y reversión de la oferta en PG17. |
| F/T04 · S · Selector de skills | #6419 publicado. Recalificación 6/6 con 11 pasos limpios por ejecución. [API e inventario](consumo/selector_skills_s.md). | Proveedor del catálogo por política en revisión. Tras Train verificar la función y los contratos. |
| F/T04 · Fallo de paso D06 y D07 | Candidato. Registro de validaciones y fallos de carga en preparación GATE2. | Tras Train verificar E6FDA4B8 en context_admission, orden, plazo y presupuesto. Despertador separado. |
| F/T06 · INV predecesores | [Unión de etapas](consumo/consolidacion_inv_union.md) candidata | Verificar productor duplicado, cobertura y reversión de la admisión en PG17. |
| F/T04 · D06 GATE2 | Candidato. BEGIN comparte el transporte OIDC y SHA-256 de #6295. | Verificar el Edge publicado y el recibo router en una ejecución nueva. D07 y exigibilidad pendientes. |
| F/T06 · Lote 8 INV | [Admisión de recuperación PASE](consumo/consolidacion_inv_pase.md) candidata | Verificar ruta, alcance y tipo de paso, con la misma reserva tras reversión. |
| F/T06 · INV recuperación | [Presupuesto de intentos](consumo/consolidacion_inv_intentos.md) candidato | Verificar dos diagnósticos en una lectura y reversión a BASE en PG17. |

**Aplicación de R-02 en cada construcción.** Definir la compatibilidad antes del piloto. Una vez validada y aprobada la capacidad, queda disponible para todos los componentes que cumplan el contrato, sin duplicar código, desarrollar una variante ni repetir la aprobación por cada incorporación. Cada ejecución conserva sus permisos, validaciones y evidencias propias. El histórico permanece intacto.

**Decisión A/D de transporte de evidencia (2026-12-20, Lima).** Preferir D para cualquier perfil compatible cuando compartir contenido idéntico dentro del contexto autorizado reduzca el coste total. Conservar un recibo por ejecución y resolver cada referencia contra su contenido íntegro. Validar primero identidad, alcance, permisos actuales, finalidad, revisión y contenido por fuente. Los descriptores y el aprendizaje EKB orientan sin conferir autoridad. Si no hay ahorro o no se reconstruye exactamente, usar A con originales vigentes y autorizados. Si falta autorización o evidencia, detener el consumo y solicitar la fuente válida. Un cambio invalida solo los resultados dependientes y conserva el histórico.

Última prueba simulada de Procesos con seis casos adversos, tres rondas por variante y dos jueces a ciegas. A obtuvo 96,88 y D 98,54 sobre 100, sin errores críticos. D cumple el margen de dos puntos. Un redactor por variante limita la inferencia de superioridad. Se reconstruyeron 3/3 recibos y el contexto de evidencia pasó de 6057 a 3595 tokens o200k_base. El ahorro de 40,65 % corresponde a este paquete con repetición. Casos SHA-256 `fdf0171cb1ef367a5da67874a357cc44f4b2b7d4f959245caae8c1b3b512e893`. El pase documenta la selección. El adaptador común `scripts/lf_profile_evidence_transport.py` prepara D desde recibos ya admitidos mediante `native_context` con contador de tokens, descriptores y aprendizaje vigentes. Sin ahorro total devuelve A. Para el actualizador, ejecutar `python3 scripts/lf_profile_evidence_transport.py plan.json nuevo.json` en espacio privado y entregar el nuevo archivo a `--native-plan`. Se comparan bytes completos, se reconstruye antes de validar y se conservan las obligaciones por caso y revisión. Si el paquete está dañado, regenerar desde los originales autorizados. Para revertir, usar el plan original. La sesión nativa selecciona A/D en `scripts/lf_profile_native_context.py` tras admisión y selección de recibos. El lector ordinario se limita a la ejecución actual. El uso de evidencia anterior requiere resolución autorizada de ambas identidades y permisos vigentes. Ante deriva, `continuity_sql` informa todas las discrepancias para recalificar la fuente afectada sin alterar la historia. Pendiente de calificación productiva.

**Continuidad tras actualizar perfiles.** El cierre conserva la referencia de la prueba y el árbol de la fusión. La sesión propietaria retoma `SOURCE_CLOSED_CONTINUE_RENEWAL` según CLAUDE.md. El alcance parte de la última formalización, incluyendo cambios acumulados. La comparación y la recuperación de recibos son de solo lectura. La renovación efectiva depende de una autoridad capaz de vincular una revisión sucesora y de la comprobación de fuente, selector y ejecutor. La falta de ese emisor deja la renovación pendiente sin repetir el pase.

**21 de diciembre de 2026 · 07:30 Lima · Claude · pendiente de dictamen del procedimiento vigente.** [Retomar Procesos](revision_procesos_20261221.md) desde #6231, sin abrir una actualización ni modificar el histórico. Para todos los perfiles con formalización integral, el actualizador entrega la solicitud reproducible de Train. El emisor privado exige calificación vigente, revisión en el mismo contexto, canario y autorización vinculados a la misma revisión. Solo puede emitir bajo una ejecución de formalización de Train. El dictamen por sí solo no acredita los otros recibos. Ante deriva, recalificar solo las dependencias afectadas. Verificar la admisión tras el cierre antes de la ejecución productiva.

**Preparación de #6231.** [Insumos de calificación, canario y autorización](evidencia/renovacion_procesos_6231.json) vinculados a la revisión de Procesos. Mantener el dictamen pendiente y resolver la emisión de los recibos de sucesión conforme al [relevo](revision_procesos_20261221.md). Reusar los controles locales solo mientras se conserve la identidad de sus entradas.

Renovación de perfiles (A/T01). La sesión nativa reanuda desde el último recibo verificado. Calificación sucesora, canario y autorización se emiten por fases del Train para la misma revisión. Una decisión independiente nunca se sustituye por la autoevaluación del productor. Cierre sujeto a lectura de admisión.

Estados: PUBLICADO · EN TRAIN · APROBADO (falta el Train) · EN REVISIÓN · PENDIENTE.

**Secuencia histórica del dueño (2026-12-16 23:15 Lima):** terminar de publicar lo aprobado (#6041, #6038, #6040, #6043/#6044) → P2c → **P3 → P4 → P5** (enforcement y ejecución de agentes sin "continuar"; ahorra tokens y deja ver si el sistema construye bien) → R09 → R05 → R07. Lo que sigue en la tabla está en ese orden.

**Regla del dueño (2026-12-17 02:17 Lima):** desde que P3b esté publicado, el resto del plan se construye bajo el enforcement. Cada pieza corre como ejecución del Harness: D06 despacha y continúa, y D07 repara. Cada PR trae su verificación de que el enforcement funcionó (recibos de D06 y D07 de esa construcción). D07 avanza de la mano con D06 (fila D07c).

| Orden | Pieza | PR | Estado | Depende de | Siguiente acción |
|---|---|---|---|---|---|
| Perfil | [Procesos y Flujos](consumo/procesos_flujos.md#sesion-nativa-6311) · E/T03 | #6314 · incidente #6311 | CANDIDATO · original 9/11 | RAW en línea y módulo SALY resuelto en lectura | Recalificar y repetir tras Train. Conservar el juicio vigente. |
| P1 | E1 a E3: efectos ESPERAR y CORREGIR, códigos por familia, nodos MODULO.* | #6031 | PUBLICADO | — | — |
| P1b | Acción obligatoria en la propuesta y contradicción entre claves | #6032 | PUBLICADO | P1 | — |
| P2a | E4: ruta gobernada Issue → OIDC → `lf_nucleo_rule_governed_v1` | #6033 | PUBLICADO | P1b | — |
| D2 · Frente D | [Procesos y flujos](consumo/procesos_flujos.md) | #6128 | AUDITORÍA APROBADA CON CONDICIONES | P2a y P2j publicados | Tras el Train, tramitar las dos fichas por Issue/OIDC. Frente A conserva la operación y el temporizador. Proyección en sombra sin permiso de efecto. |
| R02 | Tipos de componente OPERATION_STEP y SKILL | #6034 | PUBLICADO | L09 | — |
| R03 | `lf_creator_step_graph_v1` y `creator_plan_v1` (grafo y plan) | #6035 | PUBLICADO | R02 | — |
| R06 | Suscripción de skills por criterio y `skill_resolve_v1` | #6036 | PUBLICADO | R02 | — |
| P2b | Esquema G05 ci-run-observation/v1, parámetro NUCLEO.CI_STALL_AFTER_SECONDS=1800 y payloads de ENF_CI_PENDING, ENF_CI_STALLED y ENF_CI_REJECTED | #6037 | PUBLICADO (2026-12-16) | P2a | Proponer, juzgar y promover las 3 reglas por Issue (fila P2c) |
| P2j | Operación juzgar, con el juez distinto de `origen.proponente` | #6041 | PUBLICADO (2026-12-16, migración 20261217042000) | P2b | — |
| Distribución P1–P4 | [Cobertura por criterio](consumo/profile_distribution.md), 11 perfiles, R08 @major | #6045 | CANDIDATA, PG17 en PASE | R06, R08 | Train tras auditoría |
| M1–M3 | [Transporte D](consumo/transport_d.md) 1.0.0 en METHOD_PACK_REGISTRY 1.1.0 | #6045 | Propuesto para Train, 11/11 PG17 | #6276, #6278, #6279, #6297 | Verificar recibo y cobertura tras promoción |
| R08 | `capability_resolve_v1`, habilidades @major y plantilla del nodo PERFIL.* | #6038 | PUBLICADO (2026-12-16) | R02 | — |
| R04 | Revisión por paso v2 (Merkle, coexiste con la v1), `creator_step_invalidated_v1` y `lf_creator_pinned_context_v2` | #6040 | PUBLICADO (2026-12-16) | R03 | — |
| DOC | Documentación de consumo: reglas_como_datos y creator_flexible | #6043, #6044 | PUBLICADO (2026-12-16) | — | Completar las respuestas de ejemplo en el PR de cada pieza siguiente |
| PM | Este plan maestro (estado vivo en el Issue #6045) | #6046 | PUBLICADO (2026-12-16) | — | — |
| P2c | Reglas CI por Issue (sombra 14 días) y productor server-side de edad de espera | #6071; #6067–#6078; #6081/#6084/#6085; #6104–#6107 | 4/4 PUBLICADAS EN SOMBRA · productor activo · P2c CERRADO (18/12/2026) | P2b, P2j, P4 publicados | STALLED/REJECTED #6075/#6076 AUTO (23038/23039, +14 días); PENDING v1 DEVOLVER y DESCARTADA. #6085 merge 71de783a, Train R50350924914 COMPLETED, activación 3 MODULO.D06. #6077 v2/#6078 v1 propuestas (23052/23053), juicios CLAUDE INDEPENDIENTE PASS 7/7 #6104/#6105 (23064/23065), #6106/#6107 PROMOVIDA_AUTO (23066/23067; R50360823688/R50360827373), publicación 2026-12-18 18:28:57.620487Z y 18:29:23.525486Z; exigibilidad 2027-01-01 en esas mismas horas, plazo_ok=true, en_sombra=true. Sin modificar STALLED/REJECTED ni declarar consumo efectivo del registrador real D06; Frente A separado. Receptor candidato R50347675790 CONSUMED, no inferir cierre global MA01. [Guía](consumo/reglas_como_datos.md#6-p2c--productor-de-edad-de-espera-ci-activo) |
| P3 | D06 consume paquete MODULO.D06, sombra, efectos, E5, G05 y recibo | #6051 / Issue #6050 | PUBLICADO (candidato aislado; merge 32cac37b) | P2b, P2j publicados | P3b instala transición oficial; P2c para reglas |
| P3b | Transición oficial y recorder; CI leída por servidor y G05, ticks automáticos, salida CORREGIR con plazo | #6055 / Issue #6054 | PUBLICADO (merge 85cfaed3, Train R50026237142; Edge 50026535754) | #6051 publicado | P2c separado |
| D07c | Enlace normativo, investigación y continuidad | #6058 / Issue #6056 | D07c.3 PUBLICADO (merge 20922a86). Cierre integral de D07c.1 y D07c.2 sin acreditar en este corte | P3b | Reconciliar #5955, #5998, #6001, #6002 y #6023 con lo absorbido antes de retomar. Ver [guía](consumo/d07_reparacion.md) y §0. |
| P4 | Validación determinista por nodo y paso en D06 y PASE | #6066 / Issue #6065 | PUBLICADO · Train R50174060858 COMPLETED | P3, P3b y D07c.3 publicados | [Guía §1.9](consumo/carril_harness.md#19-p4--validación-determinista-por-paso-6066-issue-6065) · VALIDATOR registrado. La calificación y activación de revisiones/reglas siguen sus autoridades L09 y Núcleo. |
| C1–C4 | Ocurrencia D06 por RPC del Edge y alcance de A3 | #6045, #6290–#6293 | CANDIDATO en sombra, sin activación | #6033, #6099, #6101, #6130 | 301 BLOCK históricos sin ocurrencia, 245 además sin pin. C2 exige nueva evidencia auténtica y salida D07. C3 espera juicio. C4 documentado en carril_harness §1.12. |
| F/T04 · PROFILE_UPDATE_APPLY | [Destino y adaptadores](consumo/profile_update_apply_root.md) | #6045 | Raíz publicada #6467 · separación candidata | #6480 | Verificar el mantenimiento sin activar el adaptador y conservar el bloqueo en ejecución. |
| F/T04 · ciclo de ejecución de perfiles | Contrato único en allowed.lifecycle | #6045 | PUBLICADO #6335 · 15/15 | #6322 y #6324 | #6336 trajo 6/6 ocurrencias observadas. Falta autoridad normativa. |
| F/T04 · D06 por admisión GATE2/OIDC | Ampliar a toda nueva EJECUCION_PERFIL_LF gobernada | #6045 | CANDIDATO · integra | #6338 y #6324 | PG17 11 casos. Train recalifica 15/15 tras cierre del piloto. Verificar el primer BLOCK real con D07. |
| F/T04 · Ámbito del pedido GATE2 | [BEGIN por pedido](../../ops/runbook-profiles-lf.md#691-preferred-entry-phrase-begin-lf_profile_run_from_phrase_v1-same-controls-no-context-copy) | #6045 | CANDIDATO · integra | Catálogo de negocios y Edge | Verificar el mismo perfil en dos negocios tras despliegue, con recibos separados y 11/11 en ambos. |
| F/T04 · D06 exigible en Procesos | Aplicar BLOCK y REPAIR en el mismo intento | #6045 | PUBLICADO · #6338 | #6335 y D07 | Admisión GATE2/OIDC con OWNER_LANE para todos los perfiles. 811D9BE5 con OWNER_LANE y 6/6 ENFORCED al corte, pendiente de cierre. |
| D07 · modos del registrador | Recuperación de BLOCK durable | #6045 | CANDIDATO · SHADOW y ENFORCED | #6130 | PG17 aislado. Pendientes Train, evidencia normativa GATE2 y activación D06. |
| A1–A3 | D06 en sombra, puerto D07 y ciclo real | #6099, #6101, #6130 | PUBLICADO · merges 6b159b39, 6e6972f3 y 81053354 | P3b, D07c.3, P4 | Migraciones 20261218191814, 20261218194939 y 20261219034500 verificadas. Train A3 R50442362402. Caso 53 revalidado, límites en §0. |
| A2 · Enforcement en vivo | Claim exacto D07 y reentrada D06 | #6101 | PUBLICADO · Train R50375318594 COMPLETED | A1, D07c.3 | No modifica claim general ni P5b. Ver A3 y §0. |
| C2a | Barrido y claim general | #6109 | PUBLICADO | A2 | 8865 y 8999 SUPERSEDED, cero abiertos terminales y 7/7 escaladas resueltas. |
| C2a histórico | Deprecación por decisión del 21/12 15:47 Lima | #6045 | CANDIDATO | #6109 | 10 sin OWNER_LANE (8 con revisión fijada, 2 sin pines). Conservar historial y comprobar exclusión individual de la vista abierta. |
| Juicio de perfiles | Procedimiento en el mismo contexto | [Consumo](consumo/procesos_flujos.md#juicio-de-perfiles) | EN REVISIÓN | #6109 | Renovación, paso 70, reporte 80 y contrato de juicio de reglas. |
| Frente D | [Reglas consolidadas](REGLAS_CONSOLIDADAS.md), procesos en sombra y EKB | #6127, #6128, #6129 | AUDITORÍA APROBADA CON CONDICIONES · 21/12 | D1 → D2 → EKB | Sincronizar con main, verificar el Núcleo y repetir PG17. Dirección publica por el Train en ese orden. |
| Procesos | Formalización, validación, descriptor y aprendizaje | #6172, #6186, #6192, #6198 | PUBLICADO · d20569a2, b23725b2, ff56d6c8, 870b4ce2 | A3 para el caso de mapa | Train #6192 y #6198 COMPLETED. #6198 registra aprendizaje, sin modificar el comportamiento del Reparador. Ver §0. |
| P5 | **Trabajo de agentes externos como ejecución del Harness**: cualquier agente/operación con carril declarado, D06 y D07; sin microcontinuación humana | Diseño #6070 aprobado / Issue #6079 | P5a #6080 PUBLICADO · P5b #6083, revalidación sobre main · última reserva serializada por ejecución y verificada en PG17 · pausa levantada el 21/12, publicación condicionada a Evidence Lineage 11/11; P5c–d pendientes | P3, P3b, D07c.3 y P4 publicados | [Guía §1.10](consumo/carril_harness.md#110-p5--agente-externo-como-componente-p5a-diseño-6070-seguimiento-6079) · registro AGENT y resolución carril/dueño; [PASE R50178374463](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50178374463) en `d28ab0f7`: dos variantes, siete rechazos y descriptor negativo, paridad D07, 23 casos P4. [Receptor R50178374295, CONSUMED 1/1](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6079#issuecomment-7823965477), D06 LEGACY y 0 contratos de reparación D07 en esta corrida. P5a merge 483192f8, Train R50185882778 COMPLETED. P5b SHA 65e28305 (auditoría conjunta 18/12 12:22, 12/12 PG17, 5/5 guardas, receptor CONSUMED); decisión dueño 18/12 12:40: no modificar, sincronizar o publicar #6083 hasta nueva orden. Orden del 21/12 18:31 Lima sustituye la pausa. Sin activación ni piloto P5c acreditado. |
| DOCX | **Documentación centralizada:** un solo árbol `docs/harness/` con `INDEX.md` generado desde el registro de componentes y el Núcleo (nunca a mano); cada componente o regla guarda en sus datos la ruta y la versión de su guía; validador determinista (sombra → exigible) que marca los huecos con su acción; migración de los documentos sueltos de /mnt/project-files al árbol | — | [Generador publicado #6421](consumo/indice_docx.md) · pendientes vínculos y documentación externa | P2a | [Consulta de Creator](consumo/indice_docx.md#consumidores) en revisión. Faltan vínculos por propietario y guías externas de §9.6. |
| R09 | Recibo SUBSCRIPTION_OBSERVED y `lf_skill_subscription_metrics_v1` | #6042 | EN REVISIÓN (después de P5) | R06 | Sincronizar y mostrar R09_BRIDGE_REGRESSION_PASS; luego el OK del dueño |
| R05 | Reglas CREATOR_STEP en MODULO.CREATOR (acíclico, juez obligatorio, retirar solo con sucesor) | ruta de reglas | PENDIENTE | P2j, R03 | Orden §9.2 |
| R07 | Motor de creación genérico con recetas (R07a, R07b, R07c) | — | PENDIENTE | P2j, R06, R08 | Orden §9.3 |
| D07h | Migrar `terminal_readback` de D07 al helper `validation_report` | — | PENDIENTE | D07 sin corridas | Su propio PR |
| CUT | Corte de `lf_operation_revision_sha256` de v1 a v2 | — | PENDIENTE (decide el dueño, por dato) | R04 | [Lote 5 · reversión PG17 de R04](consumo/cut_reversion.md) candidata. Sin corte productivo |
| M1/M2 | Mejora 1 (medición honesta por intento) y mejora 2 (cápsula de políticas desde el manifest) | — | PENDIENTE | — | Ver `estado_del_arte_2026_brechas` |
| INV | Código duro por migrar a reglas: `require(...)` de D06/D07, controles de PASE, admisión directa e integral (absorbe #5935), hashes fijos del Creator, plazos a `nucleo_parametros` | — | PENDIENTE | P3 | [Lote 6 · etapas](consumo/consolidacion_inv_etapas.md) candidato tras #6413. Una familia por PR. |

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

## 8. Checklist de auditoría (11 puntos; se aplica a cada PR)

1. El validador devuelve TODOS los FAIL (`validation_report`) y no se corta en el primero.
2. La capa determinista G05 corre antes de lo cognitivo.
3. Toda restricción devuelve un código con su acción de corrección (`nucleo_errores`).
4. Acredita R-02 con evidencia de que otro componente compatible puede usar la misma capacidad mediante su contrato o configuración, sin modificar el código común. Si el piloto limita la selección, documenta cómo se retira esa limitación al aprobar la capacidad.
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

Consultar §6 antes de reutilizar una orden. §9.1 y §9.4 son antecedentes de piezas publicadas. La decisión vigente de P5b figura en §6.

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

