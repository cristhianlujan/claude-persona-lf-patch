# Diagnóstico de descubrimiento

En la lectura modular de una interfaz, consultar `interface_selection.discovery_guidance` en el recibo privado. Si el estado es `UNDETERMINED`, conservar el bloqueo de la unidad dependiente.

| Acción indicada | Lectura siguiente |
|---|---|
| `VERIFY_EXECUTION_BINDING` | Verificar la revisión fijada en la misma ejecución. No sustituir PINNED por CURRENT. |
| `VERIFY_OPERATION_SOURCE` | Recuperar el manifiesto vigente y el ámbito de la operación. |
| `VERIFY_DECLARED_INTERFACE_AND_SCOPE` | Contrastar la firma, su huella y los ámbitos publicados. Una referencia administrativa no acredita consumo. |

Las respuestas anteriores sin diagnóstico conservan su significado. [Contrato del selector](../../../sandbox/lf_contract_gate_test/transversal_assets/capability_selector/CAPABILITY_INTERFACE_SOURCE.md).
