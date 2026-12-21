# Estándar constructivo LF

Propuesta para el diseño modular y la reconstrucción progresiva de perfiles. Los controles que aplica hoy cada operación provienen de sus contratos y políticas vigentes.

## Principio rector obligatorio: escalabilidad y evolución

Por mandato del dueño, la premisa de toda construcción LF, incluido el propio Harness y cada SET de su evolución, es la escalabilidad. Ninguna construcción puede quedar acoplada de modo que crecer o pasar de un modelo estático a uno dinámico exija rehacer la cadena de consumidores compatibles. Este principio antecede a las decisiones particulares de construcción; no es una dimensión opcional de selección arquitectónica.

Antes de admitir el diseño de cada SET y de cada construcción nueva, la ruta gobernada competente debe exigir evidencia proporcional y verificable de:

- **Variantes:** cómo incorporar una variante compatible mediante extensión, declaración o sustitución de implementación, sin cambiar consumidores ni duplicar el núcleo.
- **Volumen:** qué límites, presupuestos y mecanismos de crecimiento permiten aumentar carga y datos sin reconstruir la cadena; justificar la persistencia durable, reutilizar almacenamiento temporal o derivable cuando corresponda y definir retención.
- **Estático a dinámico:** cómo sustituir configuración o implementación estática por selección dinámica gobernada, preservando interfaces, compatibilidad, identidad, pines y fronteras de autoridad. La selección dinámica no concede permisos ni permite código arbitrario.

El diseño debe identificar las interfaces estables, puntos de extensión, consumidores afectados, límites y evidencia de compatibilidad. No obliga a implementar anticipadamente todas las variantes ni a generalizar permisos. Una prueba proporcional debe demostrar que el consumidor compatible permanece sin cambios ante la variante o sustitución; para volumen, declarar una hipótesis comprobable y acreditar límites con evidencia de carga apropiada. Los supuestos sin evidencia quedan explícitos y no constituyen acreditación.

El criterio se incorpora a la aceptación de cada SET y a la admisión de nuevas construcciones mediante los mecanismos existentes de mandato, Núcleo, transición, recibos y PASE, por la ruta autorizada. En el plan de cimientos v0.3 precede a DF01–DF10. La evidencia insuficiente o una cadena rígida impide acreditar la admisión de diseño bajo este requisito; no se inventa una autoridad, un bypass ni un gate activo por editar este documento. La promoción normativa y el enforcement operativo requieren su homologación, publicación y readback por las autoridades vigentes. Las ejecuciones ya admitidas conservan sus pines y los controles críticos existentes; la deuda histórica no impide cerrar un SET cuya propia cobertura esté acreditada.

## Compatibilidad previa y transición de exigencias

Aplicación conjunta de las reglas existentes `VERSIONED_CONTRACT_BOUNDARY` y `GOVERNED_ACTIVATION_CUTOVER`: la obligación de demostrar compatibilidad recae en quien propone el cambio, antes de su admisión de diseño y antes de activar la revisión, no en cada operación anterior. Se permite registrar una propuesta sin declarar su activación.

- Identificar contrato anterior y sucesor, consumidores y productores afectados por dependencias declaradas y consumo observado; comparar campos, tipos, significado, autoridad y momentos exigibles. Identificar quién produce y persiste cada nuevo dato o evidencia, en su almacenamiento vigente temporal o permanente según retención y riesgo; no agregar un registro ni transporte paralelo.
- Para un cambio compatible, probar la nueva variante y el consumidor anterior sin modificar su contrato. Para uno incompatible o indeterminado, no sustituir la versión vigente: preparar sucesión, coexistencia y transición de consumidores, con pruebas positivas, negativas y rollback antes del corte. No retroaplicar nuevos campos, productores, recibos o acreditaciones a ejecuciones fijadas.
- Separar producción, persistencia, validación de evidencia y acreditación adicional del productor. Esta última solo es exigible por contrato y riesgo justificados (seguridad, auditoría, autoridad de efecto u otra obligación competente). No convertir falta de acreditación adicional en ausencia de dato, ni admitir evidencia falsa, inventar valores o eludir controles de seguridad vigentes. Si no existe productor para un hecho nuevo exigible, detener la activación del cambio hasta preparar la ruta, no paralizar consumidores de la revisión previa.
- Un riesgo crítico que requiera corte inmediato exige decisión competente explícita, impacto y medidas de contención; no es un permiso para continuar un efecto inseguro. El Juez evalúa evidencias de compatibilidad, D06 controla el corte en la ruta vigente y D07 diagnostica y propone o ejecuta la transición autorizada. Registrar aprendizaje verificado mediante EKB existente.

La revisión se acredita por los mecanismos ya establecidos de contrato, calificación, sucesión, activación y readback; este texto no instala una nueva compuerta global ni modifica las normas publicadas o los pines históricos. La promoción y el consumo efectivo requieren acreditación en la ruta competente.

## Fuentes de diseño

- [S26](../skills/profile_creator/contracts/s26_profile_baseline_v1.json) mide la estructura del perfil. Sus 15 dimensiones cubren identidad y gobernanza, binding, esquema y validador, utilidad semántica, transportes, límites y pruebas. La calificación estructural se conserva como evidencia separada de la utilidad en casos reales, la validación semántica y la activación.
- [Reparador v0.6 congelado](https://github.com/cristhianlujan/claude-persona-lf-patch/tree/903486b946d6709f29ea92c9c7828c394a47ecc4/profiles/systemic_root_cause_repair_lf) aporta ejemplos de contrato explícito, separación de síntoma y causa, verificación de autoridad y evidencia fijada a fuente. Su condición es referencia de diseño, sin promover esa revisión ni hacer universal su contrato funcional.
- [Descubrimiento modular](../sandbox/lf_contract_gate_test/transversal_assets/capability_selector/INTERFACE_DISCOVERY.md) resuelve por interfaz y compatibilidad. Las autoridades de contrato, calificación, alcance y consumo mantienen sus fuentes vigentes.

## Construcción y reconstrucción

1. Fijar la identidad del perfil y los límites autorizados. Inventariar conocimiento especializado por referencia a su revisión de origen. Incluir reglas de dominio, casos, contraejemplos, validadores y semántica de retornos que cuenten con evidencia. Registrar los materiales indeterminados como tales.
2. Declarar entrada, salida, modos, rutas de retorno y validador nativo en el contrato y binding del nuevo pack. El contrato del dominio define el significado del resultado. El validador estructural comprueba la forma y el contrato semántico comprueba el significado con las autoridades aplicables.
3. Consumir capacidades por interfaz y huella admitida. Registrar dependencias declaradas y consumo observado como evidencias distintas. Usar referencias verificables a las normas de Núcleo.
4. Fijar a la ejecución el contrato y la revisión efectiva, junto con sus dependencias exigidas. Mantener referencias exactas en los pines existentes. Registrar material voluminoso en una fuente inmutable y recuperarlo por referencia cuando corresponda.
5. Probar S26 y los casos que acreditan preservación del conocimiento en el nuevo candidato. Comparar resultados y restricciones con sus fuentes. Verificar compatibilidad en consumidores reales cuando haya cambios contractuales. Usar los controles de calificación, activación gobernada y readback vigentes.
6. Reconstruir progresivamente por perfil. La sucesión conserva revisiones, recibos y pines históricos. Una equivalencia documentada respalda la transición de nuevos consumidores dentro de su alcance acreditado.


## Requisitos universales y condicionales

El juez es el procedimiento existente en el mismo contexto. Ejecutar G05 antes del juicio, conservar evidencia y hash de la revisión y respetar la autorización para cada efecto. Nunca proponer juez independiente ni otra llamada al modelo.

El constructor acredita para todo perfil identidad, propósito, límites de autoridad,
especialización sustentada, contrato de salida y verificación aplicable. Fija las
fuentes y revisiones efectivas. Explicita cómo cerrar, recuperar o devolver control.
La evidencia debe permitir distinguir una capacidad instalada de una capacidad
calificada en su contexto de uso. Los requisitos condicionales se activan por
obligaciones, riesgos y responsabilidades acreditadas.

| Condición | Controles aplicables | Fuente de autoridad |
|---|---|---|
| Produce resultados nativos | Esquema y validador vinculados a la revisión. Casos positivos, negativos, adversariales y de transferencia. El validador evalúa todos los dominios declarados del recibo en una sola corrida y devuelve el conjunto completo de fallos, cada uno con su dominio y código; no se detiene en el primero. El veredicto sigue siendo bloqueante (fail-closed) si existe al menos un fallo. Consumo GPT Native o Claude Native según el alcance habilitado. | Contrato del perfil y operación nativa |
| Consume capacidades o skills | Descubrimiento por necesidad y firma compatible. Admisión, pin, recibo exacto y relación con el consumidor. Si abre una operación hija, verificar su resultado y cierre antes de cerrar el padre. | Registro modular, catálogo de skills y ledger |
| Usa reglas o requisitos normativos | Consumir el paquete aplicable por referencia verificable. Resolver incertidumbre en el ámbito de Núcleo. | Núcleo y contrato de operación |
| Decide, modifica estado o produce efectos | Autoridad de efecto separada del juicio. Verificar alcance, destino, restricciones, resultado y readback. Probar rechazo de una actuación fuera de alcance. | Router, contrato de operación y Motor Sandbox |
| Evalúa o repara | Criterios derivados de la obligación y del riesgo. Separar validez estructural, evidencia y juicio. La capa determinista (esquema, tipos, hashes, autoridad y transiciones) se ejecuta primero, en código y sin tokens, contra el registro de evidencia tipada vigente (`private.lf_typed_evidence_schema_registry_v3`); los evaluadores cognitivos solo se invocan si esa capa pasa y no repiten sus comprobaciones. Vincular el resultado a transición, corrección y reevaluación, bloqueo, recuperación de evidencia o cierre. | Juez adaptativo y Adaptive Harness |
| Hay dependencias o ramas concurrentes | Paralelizar cuando se acrediten independencia, presupuesto y ausencia de conflicto. Resolver transiciones y retomar desde checkpoints con el mismo pin. | Adaptive Harness y contratos de operación |
| Sustituye un perfil | Acreditar y habilitar al sucesor, reconciliar consumidores, retirar el anterior de la selección y conservar el histórico. Probar recuperación PINNED y rollback. | ASSET_RETIREMENT_GOVERNANCE y RETIRO_ACTIVO_LF |

S26 conserva sus resultados por dimensión y sus límites de medición. La competencia
se acredita con resultados nativos y evidencia verificable válida para la revisión,
el perfil y los casos exactos. Los checks del método del Reparador v0.7R1 aportan
un precedente de terminalidad basada en frentes materiales y controles aplicables.
El contrato público del pack v0.6 y el alcance de sus pruebas conservan su identidad.
[Método v0.7R1](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/1889) ·
[Regresión exacta de terminalidad](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/1865).

## Evidencia de preservación en una reconstrucción

Para el inventario del perfil origen, cada elemento identificado debe vincular
`source_ref`, revisión exacta, ancla dentro de la fuente, categoría, estado de calidad,
destino, justificación y evidencia verificable. El destino describe perfil, skill,
capacidad, Núcleo, Sandbox, juez, EKB, retiro justificado o resolución pendiente.
El inventario reserva el identificador del elemento incluso si su disposición es
retiro o resolución pendiente.

La cobertura se mide como elementos con destino justificado sobre el total de
elementos identificados. Acreditar el 100 % permite evaluar un sucesor, siempre
que las referencias de preservación exigidas estén verificadas y las brechas
materiales resueltas. Comparar resultados equivalentes sobre casos preservados
y casos separados de la construcción. La pertenencia de un elemento al pack
anterior acredita su procedencia. Su calidad y alcance requieren evidencia propia.

## Autoridad y versiones del estándar

Los requisitos generales se proponen a Núcleo por su ruta gobernada. La arquitectura
modular gobierna los contratos de componentes. Adaptive Harness gobierna la ejecución
contextual y sus transiciones. Los perfiles conservan su responsabilidad de dominio.
La versión del estándar aplicable se registra por referencia y huella antes de
construir. Para sustituir al Creator, preservar la revisión de referencia como
autoridad de ejecución hasta contar con una calificación del sucesor por el procedimiento vigente
y la transición gobernada. Una prueba del candidato conserva el estado de candidato.

## Historial de operaciones

La huella de `lf_operation_revision_sha256_v1` sigue siendo el identificador canónico de la revisión de operación. La preimagen incluye registro, contratos, pasos, jueces y Router con los filtros y orden originales. La revisión conserva esa base de cálculo. La representación de `STEP_CONTRACT_SET` tiene además vínculos de jueces y se verifica con su propio pin.

El candidato utiliza el registro modular privado de revisiones para retener una copia inmutable de la preimagen de operación. La huella canónica coincide con la huella generada de ese material. La fila de archivo carece de capacidad de despacho, calificación o activación. Los escritores de contratos pueden capturar la preimagen vigente por Merge Train mediante un actor de migración validado y la huella esperada antes de modificar las fuentes. Un reintento conserva una sola fila de archivo.

En el readback autorizado existente, solicitar `stage.include_revision_material: true` devuelve una referencia compacta, separada del material completo. `CURRENT` mantiene la resolución vigente. `PINNED` usa el pin exacto de admisión y su base de huella. Puede resolver con archivo exacto o con fuente viva cuya huella coincida. La ausencia de preimagen o de base verificable devuelve `UNDETERMINED`. Un hash distinto requiere evidencia de compatibilidad contractual y del consumidor antes de cualquier transición. Los pines específicos del Creator siguen su autoridad original. El ámbito de este candidato es material de operación. La proyección del paso sigue verificando el pin y el vínculo de juez por su mecanismo vigente.

## Evidencia inicial

Una lectura de Supabase reprodujo las huellas canónicas de `CREACION_PERFIL_LF` (148.579 bytes) y `EJECUCION_PERFIL_LF` (17.441 bytes). El tope del payload de un pin es de 24.000 bytes. En las ejecuciones abiertas observadas, los dos pines genéricos de `EJECUCION_PERFIL_LF` coincidieron con la revisión viva. El pin observado de `CREACION_PERFIL_LF` usa `EXISTING_EXECUTION_REVISION_PIN` y su huella pertenece a la autoridad histórica de esa ejecución.

El perfil Evidence Lineage conserva como evidencia su S26 original, 3/15 y `BLOCKED_AUTHORITY_REQUIRED`. La actualización individual queda suspendida y su aprendizaje se incorpora al diseño del pack sucesor. La estrategia constructiva exige resolver esquema y autoridad de validación al crear una revisión nueva.
