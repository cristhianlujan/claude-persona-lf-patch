# Descubrimiento de capacidades por interfaz

Un consumidor pide el identificador estable de la interfaz y la huella SHA-256 del contrato de comunicación que acepta. La interfaz se toma de `manifest.contract.schema_version`; la huella es la del contrato registrado calculada por LF. Cambiar la implementación puede producir un manifiesto nuevo con la misma huella contractual. La selección devuelve la identidad, versión, huella del manifiesto y estado de publicación de la revisión exacta. El contrato idéntico comprueba compatibilidad de comunicación y la admisión conserva sus verificaciones propias.

`CURRENT` usa el puntero vigente, la identidad activa y la revisión publicada. `PINNED` sigue el binding exacto en el ledger de la ejecución y entrega las referencias históricas. Si falta evidencia emite `UNDETERMINED`. La consulta es de una sola llamada y el resultado está acotado. Cuando hay coincidencia vigente, `selector_input` alimenta al `CAPABILITY_SELECTOR` existente con una señal de interfaz y el catálogo derivado del registro. El consumidor aporta la necesidad y su contrato aceptado. La autoridad de admisión sigue en LF. [Selector vigente](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/bf5ded7a/sandbox/lf_contract_gate_test/transversal_assets/capability_selector/README.md)

El helper SQL es privado. La integración del cliente debe usar la autoridad del transporte existente. La autorización `PREWRITE_EVIDENCE_ONLY` de Readback queda circunscrita a su operación. `SANDBOX_CONSTRUCTION` puede anunciar su interfaz por el mismo manifiesto cuando su revisión operativa se publique. La prueba del invocador y los efectos siguen su contrato y proceso gobernado en #5680. [Contrato y transporte de Readback](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5548) · [Motor Sandbox](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5680)

## Campos compartidos de ciclo de vida

La operación, su revisión contractual, la etapa y el evento llevan referencias a sus autoridades actuales. Para admisión inicial se usa la etapa vigente del contrato de paso. El ledger conserva el paso y su checkpoint cuando existen. El evento de transición debe venir de su autoridad. Cada referencia se fija cuando existe evidencia vinculada. Claude conserva la decisión de admisión y transición, el pinning progresivo y la recuperación de la misma ejecución.

El contrato modular puede portar la referencia verificable a un paquete normativo del Núcleo con dominio, identidad, revisión, huella y origen de lectura. Núcleo resuelve los artefactos y las obligaciones vigentes o históricas. Integración usa el evaluador directo. Los campos compartidos se coordinan en el issue de arquitectura. [Coordinación con Núcleo, Integración, Harness y Sandbox](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5663#issuecomment-7573000271)

## Prueba focalizada

`python -B sandbox/lf_contract_gate_test/transversal_assets/capability_selector/test_capability_interface_discovery.py --query` genera una consulta de solo lectura con el cuerpo exacto del helper. Ejecutar en el proyecto existente y verificar la matriz con `--verify <resultado.json>`. El consumidor de prueba usa el selector existente sin nombres de proveedores. Las referencias históricas provienen de una ejecución completada y se contrastan con las huellas registradas.
