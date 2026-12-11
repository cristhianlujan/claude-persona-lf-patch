# Estándar constructivo LF

Propuesta para el diseño modular y la reconstrucción progresiva de perfiles. Los controles que aplica hoy cada operación provienen de sus contratos y políticas vigentes.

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

## Historial de operaciones

La huella de `lf_operation_revision_sha256_v1` sigue siendo el identificador canónico de la revisión de operación. La preimagen incluye registro, contratos, pasos, jueces y Router con los filtros y orden originales. La revisión conserva esa base de cálculo. La representación de `STEP_CONTRACT_SET` tiene además vínculos de jueces y se verifica con su propio pin.

El candidato utiliza el registro modular privado de revisiones para retener una copia inmutable de la preimagen de operación. La huella canónica coincide con la huella generada de ese material. La fila de archivo carece de capacidad de despacho, calificación o activación. Los escritores de contratos pueden capturar la preimagen vigente por Merge Train mediante un actor de migración validado y la huella esperada antes de modificar las fuentes. Un reintento conserva una sola fila de archivo.

En el readback autorizado existente, solicitar `stage.include_revision_material: true` devuelve una referencia compacta, separada del material completo. `CURRENT` mantiene la resolución vigente. `PINNED` usa el pin exacto de admisión y su base de huella. Puede resolver con archivo exacto o con fuente viva cuya huella coincida. La ausencia de preimagen o de base verificable devuelve `UNDETERMINED`. Un hash distinto requiere evidencia de compatibilidad contractual y del consumidor antes de cualquier transición. Los pines específicos del Creator siguen su autoridad original. El ámbito de este candidato es material de operación. La proyección del paso sigue verificando el pin y el vínculo de juez por su mecanismo vigente.

## Evidencia inicial

Una lectura de Supabase reprodujo las huellas canónicas de `CREACION_PERFIL_LF` (148.579 bytes) y `EJECUCION_PERFIL_LF` (17.441 bytes). El tope del payload de un pin es de 24.000 bytes. En las ejecuciones abiertas observadas, los dos pines genéricos de `EJECUCION_PERFIL_LF` coincidieron con la revisión viva. El pin observado de `CREACION_PERFIL_LF` usa `EXISTING_EXECUTION_REVISION_PIN` y su huella pertenece a la autoridad histórica de esa ejecución.

El perfil Evidence Lineage conserva como evidencia su S26 original, 3/15 y `BLOCKED_AUTHORITY_REQUIRED`. La actualización individual queda suspendida y su aprendizaje se incorpora al diseño del pack sucesor. La estrategia constructiva exige resolver esquema y autoridad de validación al crear una revisión nueva.
