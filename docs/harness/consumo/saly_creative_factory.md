# Consultar las medidas de un pedido gráfico SALY
<!-- indice: {"tarea":"Verificar qué render respalda las medidas de una pantalla SALY","seccion":"consulta-del-pedido","envio":"Perfil UI, lectura","piezas":["SALY_CREATIVE_FACTORY"],"codigos":["SALY_CREATIVE_ORDER_ID_MISMATCH_REQUEST","SALY_RENDER_ORDER_NOT_AUTHORIZED"]} -->

[Solicitud y límites de la skill](../../../skills/creative_factory/SKILL.md) · `SALY_CREATIVE_FACTORY` · Guía v1 · 02/01/2027.

El perfil `PERFIL-UI-ARCHITECT` usa una imagen de pantalla ya registrada para justificar dimensiones. El ejemplo de esta guía ejecuta la lectura sobre datos sintéticos. Deja fuera la creación, el registro de imágenes, la publicación y el flujo publicitario P5.

## Consulta del pedido

1. Comprueba que el padre activo de UI corresponde a SALY, canal `PRODUCTO`. El texto literal ligado a `request_sha256` debe identificar el pedido y la selección del padre debe incluir esta skill.
2. El [invocador del perfil](pedir_una_skill.md#camino-normal) entrega la entrada al [manejador de lectura](../../../supabase/migrations/20261201013005_lf_saly_creative_factory_order_from_request_v1.sql). Solo el servicio autorizado ejecuta la función. El consumidor del perfil no necesita credenciales SQL.
3. Conserva la salida de esa invocación. Si falta `last_render`, deja pendientes las medidas. Si existe, comprueba el pedido, la pieza, la fecha, las dimensiones y la huella contra la fila y el recibo de ese render.

| Contrato SQL v1 | Uso |
|---|---|
| `public.lf_skill_h_saly_creative_factory_v1(p_input jsonb) RETURNS jsonb` | Función estable, `READ_ONLY`, ejecución interna por `service_role`. |
| `execution_id` | Texto obligatorio del mismo padre que seleccionó la skill. |
| `order_id` | Opcional, entero positivo de hasta nueve cifras. Debe coincidir con el pedido literal. |
| Salida correcta | `SALY_CREATIVE_FACTORY_SKILL_RESULT_V1`, `status=READY`, `execution_id`, `order_id`, `item_id`, `layout`, `effect`, `evidence_rule`, `last_render` y `next_action`. Esta lectura termina sin ejecutar `next_action`. |
| Fuente | `last_render` puede ser nulo. Si existe incluye `render_id`, `width`, `height`, `created_at` y `png_sha256`. La regla de evidencia es `EDGE_COMPUTED_FROM_BYTES`. |

Para el texto de ensayo «Revisar pedido gráfico 12», el invocador entrega el siguiente objeto. El identificador es sintético.

```json
{"execution_id":"EXEC-PROFILE-GATE2-AAAAAAAAAAAAAAAAAAAAAAAA"}
```

Extracto de la salida de lectura y ejemplo de rechazo al enviar el pedido 13.

```json
{"status":"READY","effect":"READ_ONLY","order_id":12,"item_id":16,"layout":"FLOW_VERIFY_OTP_V1","last_render":{"render_id":7,"width":390,"height":844}}
```

```json
{"status":"BLOCKED","blocking_code":"SALY_CREATIVE_ORDER_ID_MISMATCH_REQUEST"}
```

| Código | Acción |
|---|---|
| `SALY_CREATIVE_ORDER_ID_NOT_IN_REQUEST` o `SALY_CREATIVE_ORDER_ID_MISMATCH_REQUEST` | Revisar el literal y el identificador. No sustituir el pedido. |
| `SALY_RENDER_ORDER_NOT_AUTHORIZED` | Detener la consulta. El manejador exige una autorización ya existente. |
| `SALY_CREATIVE_CALLER_AUTHORITY_FORBIDDEN` | Quitar autoridades y huellas aportadas por el llamador. |
| `SKILL_SELECTION_SOURCE_STALE` | Verificar la revisión del descriptor seleccionado. Si la revisión del registro difiere del archivo, detener la selección hasta que coincidan. |

## Comprobar el consumo

Guarda la salida del paso 40 con el identificador de invocación y la huella del recibo. En el paso 50, identifica el pedido, cita el render devuelto y explica qué medida justifica. En el ejemplo, `size_or_coverage` se sustenta en `390 × 844 px` y `implementation_format` en `FLOW_VERIFY_OTP_V1`. Presenta una única respuesta `VISUAL` con detalle y referencias. Una segunda respuesta contradictoria invalida esa justificación.

En el paso 70, contrasta la referencia `SKILLRUN:<id>:<sha256 de la salida>` y `supabase://saly.creative_renders_v1/7` con el recibo que se usó. Relee ambas referencias al comprobar el informe del paso 80. Si aparece un render 33 después de la consulta, conserva las medidas y la referencia originales. Si la invocación carecía de imagen, deja las medidas pendientes. Una nueva consulta solo acredita su propia respuesta.

## Prueba local

Desde la raíz del repositorio, ejecuta la [prueba del manejador](../../../skills/creative_factory/evals/check_read_only_pg17.py) con Python 3, Node y el directorio local de PGlite 0.3.16.

```sh
python3 -B skills/creative_factory/evals/check_read_only_pg17.py /ruta/node_modules/@electric-sql/pglite/dist
```

La prueba usa datos sintéticos en PostgreSQL 17 y revierte la transacción. Comprueba la lectura del pedido, las entradas rechazadas y los casos con y sin imagen. No abre ejecuciones reales, no evalúa la calidad visual ni genera imágenes.

## Historial

| Guía | Fecha | Cambio |
|---|---|---|
| v1 | 02/01/2027 | Lectura de un pedido existente y prueba del vínculo con las medidas en UI. |
