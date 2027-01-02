# Comprobar si hay fuentes visuales vigentes para SALY
<!-- indice: {"tarea":"Comprobar el inventario visual y el estándar activo de SALY","seccion":"lectura-del-inventario","envio":"Perfil UI, lectura","piezas":["SALY_VISUAL_CONTEXT_INVENTORY"],"codigos":["SALY_INVENTORY_OUTPUT_TYPE_INVALID","SALY_INVENTORY_CALLER_AUTHORITY_FORBIDDEN","ACTIVE_STANDARD_NOT_RESOLVED"]} -->

[Contrato de la skill](../../../skills/saly_visual_context_inventory/SKILL.md) · `SALY_VISUAL_CONTEXT_INVENTORY` · Guía v1 · 02/01/2027.

`PERFIL-UI-ARCHITECT` consulta los tokens vigentes y los activos aprobados para SALY. Si falta el estándar, UI devuelve esa limitación al orquestador. El inventario carece de autoridad para crear una imagen, cambiar tokens o aprobar activos.

## Lectura del inventario

1. Confirma la selección en el padre activo de UI para SALY y el canal `PRODUCTO`. El [invocador del perfil](pedir_una_skill.md#camino-normal) comprueba el canal y la revisión del descriptor.
2. El servicio resuelve el proyecto `SALY-001` y la fecha de lectura desde el contexto admitido. El [manejador](../../../supabase/migrations/20261120030000_lf_saly_visual_context_inventory_skill_v1.sql) consulta la identidad efectiva y los activos aprobados. Conserva el recibo y la referencia de la invocación.
3. Lee `blocking_codes` y `image_generation_allowed` antes de proponer una decisión. Al repetir la misma invocación, comprueba que conserva el identificador y la salida originales.

| Contrato SQL v0.1 | Uso |
|---|---|
| `public.lf_skill_h_saly_visual_context_inventory_v1(p_input jsonb) RETURNS jsonb` | Manejador estable de lectura. Solo el servicio autorizado con `service_role` ejecuta la función. El perfil usa el invocador existente. |
| `execution_id` | Texto obligatorio del padre que seleccionó la skill. |
| `output_type` | Opcional, `APP_SCREEN` o `APP_MOCKUP`. Si se omite, el recibo indica `BOTH_READ_ONLY`. |
| `SALY_VISUAL_CONTEXT_INVENTORY_V0_1` | Devuelve `status`, negocio, proyecto y fecha `as_of`, los conteos y las listas `effective_tokens` y `approved_assets`, la disponibilidad del catálogo, la versión activa, los bloqueos, las banderas de autoridad y `transport_receipt`. |
| Identidad | Cada token lleva código, versión, valor, canal, audiencia y vigencia. Cada activo identifica su proveedor, archivo, aprobación y huella registrada. Verifica `independent_sha_verified` por separado. |

Entrada del invocador para el caso sintético y extracto de respuesta del manejador.

```json
{"execution_id":"EXEC-PROFILE-GATE2-AAAAAAAAAAAAAAAAAAAAAAAA"}
```

```json
{"status":"SOURCE_INVENTORY_ONLY","project_code":"SALY-001","effective_token_count":1,"approved_asset_count":1,"active_standard_version_id":null,"blocking_codes":["STANDARD_CATALOG_NOT_IMPLEMENTED","ACTIVE_STANDARD_NOT_RESOLVED","APP_SCREEN_AND_MOCKUP_SOURCES_NOT_VERIFIED"],"image_generation_allowed":false,"write_performed":false}
```

Enviar `output_type=OTHER` produce este bloqueo.

```json
{"status":"BLOCKED","blocking_code":"SALY_INVENTORY_OUTPUT_TYPE_INVALID"}
```

| Código | Acción |
|---|---|
| `SALY_INVENTORY_OUTPUT_TYPE_INVALID` | Corregir el tipo solicitado o dejarlo sin especificar. |
| `SALY_INVENTORY_CALLER_AUTHORITY_FORBIDDEN` | Retirar `business_code`, `project_code` o `source_override` de la entrada. |
| `SALY_INVENTORY_PROJECT_SOURCE_INVALID` | Detener la lectura y verificar la fuente oficial de proyecto. |
| `ACTIVE_STANDARD_NOT_RESOLVED` | Conservar el inventario y comunicar la falta de estándar. La lectura puede finalizar correctamente con esta limitación. |

## Comprobar el consumo

En el paso 40 conserva el identificador y la huella de la salida de la invocación. En el paso 50 explica qué dato utilizaste. En el ejemplo, `candidate_review.source_inventory_status` recoge `SOURCE_INVENTORY_ONLY`. El perfil informa `NEEDS_INPUT`, `blocked=true`, `safe_assumptions_available=false` y `RETURN_TO_ORCHESTRATOR`, y cita el recibo de la consulta. Indica qué estándar falta y qué autorización queda pendiente.

En el paso 70 comprueba que la evidencia remite a la misma invocación y al dato que determinó la decisión. En el informe del paso 80 vuelve a contrastar las referencias y la huella del candidato. Si falta la cita, la coincidencia de estado por sí sola deja el uso sin acreditar.

Consulta los [casos de aceptación](../../../skills/saly_visual_context_inventory/evals/acceptance_v0_1.md) y el [contrato de respuesta](../../../skills/saly_visual_context_inventory/contracts/inventory_response.schema.json) para contrastar la salida.

## Historial

| Guía | Fecha | Cambio |
|---|---|---|
| v1 | 02/01/2027 | Inventario de lectura y atribución de la decisión de detenerse por falta de estándar. |
