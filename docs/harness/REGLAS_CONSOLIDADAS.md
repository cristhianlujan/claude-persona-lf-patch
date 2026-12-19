# Reglas de construcción del Adaptive Harness LF

Corte del 18 de diciembre de 2026, Lima · Frente D1 · Borrador documental

El [Plan maestro](PLAN_MAESTRO.md) (P) rige la continuidad. El [Issue #6045](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045) da el estado vivo. Ante discrepancias, aplicar la última decisión explícita del dueño para el mismo alcance, corregir el plan por PR si quedó atrás y distinguir diseño, publicación y efecto comprobado. Una guía o un ejemplo histórico no habilita una operación. [P §§1–3, 6 y 8 · Dirección D, 18/12 19:55 Lima]

**Cobertura.** Se revisaron las fuentes enlazadas y las cinco guías de consumo localizadas en main. Falta cotejar la carpeta completa del proyecto y `handoff_codex.md`, no localizado en la búsqueda de main ni de Drive. El [registro de Drive del 22/11](https://drive.google.com/open?id=1IyKLkf4WeWBYztPinLAjvNPMr1EPF9E-) (V) es de discusión. Sus propuestas para M1 no autorizan cambios ni se extienden automáticamente a SALY.

Fuentes abreviadas en cada fila

- [A · AGENTS](../../AGENTS.md) y [C · CLAUDE](../../CLAUDE.md). [E · Estándar de construcción](../lf_construction_standard_v1.md).
- [N · Reglas como datos](consumo/reglas_como_datos.md), [G · Creator](consumo/creator_flexible.md), [H · Carril](consumo/carril_harness.md), [D · Reparación](consumo/d07_reparacion.md) y [T · Plantilla API](consumo/_plantilla_api_v1.md).
- [AR · Arquitectura de reglas](arquitectura/reglas_como_datos_v1.md) y [AC · Creator flexible](arquitectura/creator_flexible_v1.md) describen el diseño. «Dirección» identifica el encargo del dueño por Claude del 18/12 a las 19:55 Lima.

## 1. Construcción

| Decisión aplicable | Fuente |
|---|---|
| Priorizar escalabilidad. Mostrar una variante compatible sin tocar consumidores, hipótesis de carga y límites verificables, presupuesto, retención y paso de configuración estática a selección dinámica. Identificar interfaces, extensiones y alcance. Seleccionar por nodo o tipo sin literales de negocio, canal, operación o agente. | E, principio rector · P R-01/02 |
| Separar construcción aislada sin efectos de operación real al entrar por mandato. Usar el contrato y la política modular de la revisión admitida. Para perfil, ACT-0001 con pedido exacto, intake, validación, selección y admisión gobernadas. Gate 2 y traspaso requieren continuar en la misma ejecución. | A, entrada y continuidad · C, Router y configuración |
| Para cada perfil fijar identidad, propósito, especialidad probada, autoridad, fuentes, versiones, entradas, modos, salidas, retornos, recuperación y cierre. Vincular contrato, validador y semántica. Diferenciar instalación de calificación. Aplicar requisitos condicionales según obligación y riesgo. | E, construcción y requisitos |
| Reconstruir por perfil. Inventariar cada regla, caso, contraejemplo, validador y retorno con ID, referencia, revisión, ancla, categoría, calidad, destino, motivo y evidencia. Conservar indeterminados y retiros. Cubrir el inventario permite evaluar al sucesor. Exigir además S26 por dimensión, pruebas nativas independientes, transferencia, regresión, recuperación PINNED y rollback. | E, preservación y sustitución |
| Usar [ValidationReport y run_layers](../../sandbox/lf_contract_gate_test/transversal_assets/validation_report/README.md). Evaluar todos los dominios en una corrida y devolver todos los FAIL con dominio, código y acción. Uno basta para bloquear. Primero G05, tipos, hashes, autoridad y transiciones en código sin tokens mediante el registro tipado v3 y su función de validación. Solo tras PASS interviene el juicio cognitivo sin repetir controles. | A, Antes de construir §§1–2 · E, requisitos · P §8.1–3 |
| Probar casos positivos, negativos, adversariales y de transferencia. Separar estructura, evidencia, juicio y permiso de efecto. Comprobar destino, alcance, rechazo fuera de alcance y resultado leído de vuelta. Paralelizar únicamente con independencia, presupuesto y ausencia de conflictos. | E, requisitos |
| Creator conserva los 40 pasos y la fuerza de sus jueces. Componer OPERATION_STEP por execution_order y from_step con grafo y plan. Resolver skills por criterio y capacidades por code@major con firma compatible, admisión, pin y recibo. PERFIL.* hereda del ámbito. Una selección observada da un recibo y métricas de suscripción, sin acreditar invocación. | P R-12 y §§3,7 R08/R09 · G §§1,3 · AC |
| R07 aprobado como diseño. Un motor y recetas versionadas para PROFILE, SKILL, CAPABILITY, JUDGE, OPERATION_STEP y RULE. Añadir tipos por receta, fijar revisión por creación, validar G05, juez independiente y guía antes de sombra. Crear faltantes como hijos con detección de ciclos y profundidad del Núcleo. READ_ONLY dentro del mandato entra automáticamente. Escritura requiere OK del dueño. Preservar el creador de jueces. | P §§3,7 R07 |

## 2. Reglas del Núcleo

| Decisión aplicable | Fuente |
|---|---|
| Solo plataforma.nucleo_* decide cuándo y con qué efecto. D06, D07, PASE y el helper aplican y dejan recibo. Cambiar la medición implica revisar FACT_PRODUCER o EVALUATOR en el registro de componentes. Cambiar la forma implica G05. Usar parámetros registrados para plazos, límites y presupuestos. | P §§3,6 INV · AR §§1–2 |
| Una restricción por regla. Declarar código sin punto, clave, familia activa, naturaleza, clase, alcance, modo, condición sobre hechos y parámetros del vocabulario, efecto, autoridad, dueño, impacto, origen, aplicabilidad, dependencias sin ciclos y pruebas por casuística. Cumplir min_pruebas, comprobar contradicciones entre claves y registrar acción para cada restricción. | P §§3,7 R05 · N §2.4 · AR §3 |
| Respetar el árbol GLOBAL → AMBITO → MODULO → PANTALLA → COMPONENTE y el nivel de cada padre. TRANSVERSAL solo en GLOBAL o AMBITO. ETAPA.* es AMBITO. Vincular por nucleo_aplicaciones y resolver HEREDA, FIJA o SOLO_AQUI con la función de reglas efectivas por nodo y fecha. Tratar conflictos antes de aplicar. | N §§1.8,3.4 · P §3 |
| Para un nuevo consumidor declarar nodo, evento, ocurrencia, alcance de efecto, productor y unidad de cada hecho, vocabulario, parámetros y esquema. En nucleo_errores usar familia activa o prefijo histórico NUCLEO_ según puerta, significado y acción concreta de al menos diez caracteres. | N §§2.11,3.4 · EKB HARNESS-NUCLEO-ERROR-FAMILY-001 |
| Resolver contexto y paquete CURRENT, fijar manifiesto y digest, verificar observaciones y calcular la decisión. Reanudar con el mismo pin. Conservar sujeto, versión, hash y recibo. Probar herencia, especialización, conflicto, sombra, exigibilidad, ausencia o caducidad de evidencia, carga y reversión. | N §§1.8–1.13,3.4 |
| Para reglas sobre catálogos existentes usar Issue LF_NUCLEO_RULE_REQUEST_V1 con actor autorizado y etiqueta lf-profile-resume-governed → native-profile-resume OIDC → Edge lf-profiles-governance-caller-v1 → public.lf_nucleo_rule_governed_v1. Reconciliar solicitud y run antes de reintentar. Proponer, juzgar, promover o deprecar con recibo G05 y evento auditable. No guardar JWT. | N §§1.1–1.7,3.1–3.3 |
| El juicio exigido corresponde a un juez distinto del proponente y del productor, sobre versión y hash exactos, con rúbrica y evidencia. Respetar evaluación, umbral y decisión competente. Verificar Issue, intento, artefacto, hashes, fechas y evento. Una devolución exige revisión con historial. | N §§2.8–2.9,3.3 · P §7 P2j |
| Distinguir especificación funcional, publicación normativa, implementación y QA. V propone evaluar semántica sin bindings físicos aún inexistentes. Su piloto M1-C03 ilustra por qué acotar el predicado al intento de emisión y probar casos de emisión y de otra actividad. Para exigir en ejecución se necesita productor verificable. | V DEC-NR-001–004, propuesta · E, transición |

## 3. Ciclo de vida y compatibilidad

| Decisión aplicable | Fuente |
|---|---|
| Reglas, recetas, componentes, pasos, skills y capacidades pasan de propuesta a sombra, exigibilidad, deprecación y retiro auditado. En reglas, PUBLICADA registra en sombra hasta publicada_desde + plazo_dias. P2c y R05 usan 14 días. Verificar consumo aparte. Deprecar cierra vigencia y saca de CURRENT conservando historia. El retiro final requiere su ruta habilitada. | P R-03 y §7 · N §3.3 |
| El proponente demuestra compatibilidad antes de admitir diseño y activar. Comparar contratos, campos, significado, autoridad, tiempos, productores, dependencias declaradas y uso observado. Probar al consumidor anterior intacto. L09 resuelve menores compatibles automáticamente. Mayores o compatibilidad incierta requieren coexistencia, transición, reconciliación y rollback antes del corte. | E, compatibilidad · P R-06 |
| Conservar revisiones, recibos y pines previos. No retroaplicar requisitos. Si falta productor detener la activación afectada. Corte crítico solo por decisión competente y con contención. Separar producción, persistencia, validación y acreditación adicional por riesgo. Reutilizar referencias inmutables recuperables y almacenamiento existente. | E, compatibilidad y construcción |
| La revisión v2 de Creator invalida el paso cambiado y sus descendientes. Mantener v1 hasta corte gobernado, sin hashes fijos. Verificar contexto, autoridad y vigencia para reutilizar evidencia. Nunca transferir autorizaciones ni efectos. | G §§1.3–1.5 · P R-12 y §7 R04 |

## 4. D06 y D07

| Decisión aplicable | Fuente |
|---|---|
| Tras P3b, construir bajo enforcement y adjuntar los recibos D06/D07 que acrediten el recorrido. Declarar agente y carril, recuperar o admitir una vez el padre exacto, comprobar digest, contrato, estado y cursor. Usar oferta y CLAIM del mismo carril con lease y fence. Un agente externo entra por contrato y transporte autorizado, entrega G05 y verifica CONSUMED. | P §§6–7 P5 · A, continuidad · H §§1.1–1.6,3 |
| CI juzga el PR. D06 consume la observación autenticada del servidor para el mismo sujeto y aplica el paquete. P4 usa por nodo y paso los mismos validadores que PASE. PERMITIR o LEGACY conserva los controles. BLOQUEAR registra causa y acción. Sombra solo observa. | P R-07 · H §§1.4,1.8–1.9 |
| ESPERAR conserva checkpoint, plazo fijo y reporte. Reconsultar o redespachar automáticamente al mismo sujeto. Ante CI indeterminada o pendiente al umbral, CORREGIR con acción y recibo. Probar éxito, fallo, vencimiento y caída de dependencia. El timeout nativo obliga a reconciliar o reentrar con identidad y presupuesto conservados. | P §8.11 · H §§1.8,3 |
| Solo REPAIR + CORREGIR + D07_CORRECT_SAME_CARRIER proyecta la orden normativa. Conservar todas las acciones, fuente y recibos. Reclamar la orden exacta, respetar lease, idempotencia, rutas, presupuesto, reintentos, profundidad y fecha límite. Reparar únicamente el trabajo afectado. Reingresar con CI sucesora y exigir CI_REVALIDATED y TERMINAL_PASS oficiales. Agotamiento o caída deja causa, acción y recibo. Escalar solo decisiones del dueño. | D §§1–10 y puerto A2 · P §7 P5 |
| Continuar automáticamente mientras haya mandato y paso habilitado. Consultar estado de run y jobs exactos, logs solo al completar. Verificar hijos antes del padre. Cerrar con cursor nulo, cero despachos abiertos, lease liberado, ledger y recibo terminal, COMPLETED y operation_closed donde corresponda. EMPTY, PR abierto o traspaso no acreditan cierre. Medir pasos autónomos sobre el total. | A, continuidad y salida · H §§1.6,3 · P §7 P5 |

## 5. Publicación y documentación

| Decisión aplicable | Fuente |
|---|---|
| Retomar por P §6 y #6045 según dependencias publicadas y mandato vigente. Revisar HEAD, checks y siguiente acción. Actualizar fila y estado en el Issue con cada PR. Implementador entrega un commit por paso. Claude audita técnicamente. El dueño aprueba publicar cambios de comportamiento. Traspasos puramente administrativos siguen R-09. | P §§1–2 R-09/14 · #6045 |
| Clasificar el diff completo contra main antes de cada push. Manifiesto desde el primer commit para rutas sin familia. En conector nativo usar GitHub para lectura exacta, candidato aislado y Actions. Completar [mapa V3](../pull_request_template.md) con bloque principal A–O primero, tramo T01–T06, módulos, dependencias, absorción y bloqueos. Alinear etiquetas blk, t y dec con integra, absorbe o espera. | A §Antes de construir · C, Classify before you push · P §4 |
| Auditar los [11 puntos](PLAN_MAESTRO.md#8-checklist-de-auditoría-11-puntos-se-aplica-a-cada-pr). Informar SHA, PASE, parity, pase-merge-gate y F0, con alcance real. Sincronizar STALE_BASE y repetir comprobaciones al cambiar HEAD. Con espera, quitar bloqueos y pasar a integra antes de publicar. Tras autorización, salir de borrador, ready-to-merge, Train serial y readback de main y del destino aplicable. | P §§3,8,10 · C, Merge Train |
| Para cambios estructurales justificar por qué no basta lo existente. ACT-0001 → ACTUALIZACION_DB_LF → PR → Train. Una migración de nombre clasificado y versión única frente a main, ledger y PR del frente. PG17 fuera de la migración en nucleo_ci/run_pg17.py. Evitar EXECUTE dinámico. Usar paréntesis al combinar extracción JSON con resta, contención o existencia. Preservar ramas G05. | A, migraciones · C, Hard Block · P R-08 y §§7–8 |
| Mantener intactos Router, D06/D07 con corridas y .github/ fuera de calificación CONTROL_SYSTEM. Calificación separada con base main, HEAD exacto y autoridad del dueño. Conservar paridad entre protección de main y Train. | P R-11 y §10 · A, PASE |
| Cada pieza incluye guía en consumo/ en su PR. Encabezado, flujo, permisos, versión, ciclo, firma, parámetros, respuesta campo a campo, efectos, idempotencia, errores y acciones, ejemplos reales completos de éxito y fallo, esquemas, recetas, límites e historial. Para el carril cubrir desde alta hasta retiro sin pasos manuales. | T §§0–5 · P R-13 y §7 DOC |
| DOCX prevé árbol único bajo docs/harness/, ruta y versión en metadata o ficha existente, índice determinista por pieza, tipo, versión, estado y guía. Migrar o marcar históricos los documentos sueltos. El diseño reporta juntos huecos, versiones atrasadas e índice desfasado con acción, primero en sombra y luego por promoción. | P §§7,9 DOCX, diseño |

## 6. EKB

| Decisión aplicable | Fuente |
|---|---|
| Antes de actuar consultar public.lf_error_knowledge por código, patrón y familia causal. Registrar evidencia, aplicabilidad y prevención. Reusar reparación acreditada dentro de su alcance. Consultar esquema, permisos y contrato reales antes de asumir campos o capacidades. | Dirección · D §5 · EKB DB-001 |
| Registrar cada error resuelto y buena práctica vía public.lf_write_pipeline_ekb_v1 con operación, payload y ejecución reales. Deduplicar, documentar causa, acción, prueba, fuente y prevención, comprobar reincidencia y releer el registro. Con acceso RO preparar el aprendizaje para la ruta competente y mantenerlo pendiente hasta readback. | Dirección · D §5 · EKB SALY-F1-EKB-RO-ACL-20261128-001 · [precedente #6045](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7849838197) |

## 7. Alcance y prevención de desvíos

| Decisión aplicable | Fuente |
|---|---|
| Construir solo lo encargado. Conservar cierres y límites entre frentes. Para añadir una guarda, validador, workflow o infraestructura exigir un fallo con evidencia y justificarlo en una línea. Reutilizar controles existentes sin ceremonias manuales, transporte redundante ni verificación cognitiva duplicada. | Dirección · P R-05/15 · E, transición |
| ZERO_COST_ONLY. Sin APIs de pago. Distinguir MEASURED, AGENT_REPORTED y ESTIMATED. Informar en español, fecha y hora Lima al dirigir a GPT, sin interrumpir su respuesta, y resultados en n de m. Autoauditar antes de solicitar una sola auditoría de Claude del frente completo. | P §§1,2 R-10 y 8 · Dirección |

## Discrepancias resueltas en este corte

| Lecturas en conflicto | Decisión y evidencia |
|---|---|
| Órdenes antiguas de 10 puntos frente a 11 | Rige P §8 y Dirección. El punto 11 exige salida automática verificable. |
| Ejemplo ENF.CI_PENDING sobre MODULO.D06 en AR §5 frente al contrato publicado | Usar ENF_CI_PENDING sin punto y TRANSVERSAL en ETAPA.ADMISION con HEREDA. P §3 y N, cierre P2c. |
| Tres recibos previstos en P §7 frente al cierre real | Conservar cuatro reglas publicadas en sombra, PENDING v2 sustituye a la candidata v1 descartada. [Decisión y readback del 18/12](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7849838197). |
| Prefijo universal NUCLEO_ en P §3 frente al catálogo por familias | Aplicar N §3.4 y la familia activa de la puerta, conservando el prefijo histórico cuando corresponda. EKB HARNESS-NUCLEO-ERROR-FAMILY-001. |
| Encabezado de D07c.3 aún bloqueado frente a la publicación registrada | La fila D07c también quedó atrás. [#6058](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6058) se integró el 17/12 y P §6 P4 lo registra como dependencia publicada. Distinguir la publicación del receptor de la prueba operativa de cada reparación. |
| Espera por resultado desconocido de P §7 P3 frente a vencimiento | Aplicar P §8.11 y H §1.8. Al umbral corresponde CORREGIR con recibo y continuación gobernada. |
