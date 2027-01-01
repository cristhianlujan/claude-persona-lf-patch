# Fuente autorizada para el descubrimiento modular

La fuente deriva ofertas del manifiesto vigente o del binding exacto de la ejecución. Usa `compatibility.provided_interfaces` del manifiesto versionado conforme al adaptador de #5688. La identidad y el scope de consumidor provienen de la operación de la ejecución acreditada. La salida incluye el fragmento mínimo del manifiesto y la proyección de identidad, revisión y activación de `LF_COMPONENT_READBACK_V1`. El selector de #5688 conserva el filtrado final y la llamada a `CAPABILITY_SELECTOR`. [Adaptador del selector](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5688)

El resultado PINNED conserva la evidencia de una revisión retirada. Una consulta CURRENT solo ofrece una revisión publicada que es vigente. Una ejecución sin binding verificable queda en `UNDETERMINED`. El alcance `OPERATION/<operation_code>` se deriva de la ejecución. La función privada se integra bajo la autoridad del caller existente. [Acuerdo de interfaces](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5687) · [Transporte vigente](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5548)

La prueba focalizada reutiliza el fixture PG17 de Readback. Verifica oferta de una capacidad nueva sin editar el consumidor, exclusión del scope contrario, contraste de revisión vigente con la política histórica fijada, y permisos del helper. La declaración de interfaz de SANDBOX_CONSTRUCTION se incorporará con su revisión operativa. La integración del cliente conserva sus controles de admisión y el Núcleo mantiene la autoridad sobre sus paquetes normativos.

## Diagnóstico sin oferta compatible

Cuando la operación y su ejecución están acreditadas, la fuente puede devolver
`discovery_context` junto con `INTERFACE_EVIDENCE_MISSING`. La referencia procede
de la coincidencia exacta de `usage.consumer_operation` con el ámbito derivado
por el servidor o, ante una solicitud por firma exacta, de la declaración
conjunta de código de interfaz y ámbito en la misma oferta. Esta última
permite diagnosticar diferencias de huella sin aceptar la firma. La respuesta mantiene `UNDETERMINED`, cero candidatos y ninguna
autoridad de efecto. El consumidor muestra la acción siguiente en
`discovery_guidance` y conserva la identidad solo en el recibo privado.

- En PINNED, comprobar primero el vínculo de esa ejecución. No heredar la versión CURRENT.
- Con referencias, comprobar la oferta publicada, huella y ámbito del consumidor.
- En CURRENT sin referencias, recuperar la fuente de operación. La ausencia de
  referencias no permite concluir que el componente no exista.

Las versiones anteriores del transporte sin diagnóstico conservan su respuesta.
La referencia administrativa no sustituye la comprobación de la regla
CAPABILITY_PREFLIGHT_OBSERVED ni acredita un productor de datos de negocio.
