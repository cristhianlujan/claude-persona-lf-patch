# SALY_VISUAL_CONTEXT_INVENTORY

[Esta skill de solo lectura](SKILL.md) permite a `PERFIL-UI-ARCHITECT` comprobar qué insumos visuales están vigentes para `SALY-001` antes de diseñar una pantalla o un mockup. Su selección es opcional y se limita al negocio `SALY` y al canal `PRODUCTO`.

## Cómo se obtiene el inventario

El invocador del perfil usa el `execution_id` de la ejecución padre activa y comprueba que la selección esté registrada. El negocio y el canal se obtienen del contexto validado de esa ejecución. Si se especifica `output_type`, se admite `APP_SCREEN` o `APP_MOCKUP`.

El inventario identifica los tokens efectivos, los activos aprobados y los bloqueos a la fecha de la consulta. Para verificar si la huella de un activo se comprobó de forma independiente, consulta `independent_sha_verified`.

## Cómo interpretar la respuesta

Cuando falta un estándar activo verificado, `SOURCE_INVENTORY_ONLY` e `image_generation_allowed=false` indican que el perfil debe informar el bloqueo. El recibo acredita la consulta. Esta skill no genera imágenes, publica diseños ni modifica las fuentes.

Consulta el [contrato de respuesta](contracts/inventory_response.schema.json), la [consulta de contraste](queries/saly_readiness.sql) y los [casos de aceptación](evals/acceptance_v0_1.md).
