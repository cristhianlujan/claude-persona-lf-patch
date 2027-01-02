# Revisar el efecto de una consulta o un cambio en los datos
<!-- indice: {"tarea":"Comprobar pérdidas de filas, totales duplicados y consumidores afectados","seccion":"revisar-el-impacto","envio":"Perfil de Datos, lectura","piezas":["DATA_IMPACT_REVIEW"]} -->
<!-- indice: {"tarea":"Corregir una revisión de impacto de datos rechazada","seccion":"corregir-un-rechazo","envio":"Perfil de Datos, lectura","codigos":["EFFECT_NOT_READ_ONLY","ROW_CONTENT_IN_INPUT","RUNTIME_NOT_CURRENT","SKILL_RESULT_NOT_SUPPORTED_BY_SOURCES"]} -->

[Contrato de la skill](../../../skills/data_impact_review/contracts/main_contract.md) · `DATA_IMPACT_REVIEW` · Guía v1 · 02/01/2027.

El perfil `PERFIL-DATA-ARCHITECT-LF` usa esta revisión cuando ya conoce la estructura y necesita comprobar un efecto concreto. Una consulta, una escritura prevista, una métrica o un permiso pueden justificarla. Un cambio de texto sin impacto en datos queda fuera del alcance.

## Revisar el impacto

1. Confirma el negocio del padre activo, LF o SALY, y la selección de la skill en `OPERACIONES`, `PRODUCTO` o `PROGRAMACION`. Sigue la [invocación gobernada del perfil](pedir_una_skill.md#camino-normal). La selección es opcional.
2. Prepara la [entrada](../../../skills/data_impact_review/schemas/input.schema.json) con `business`, `review_id`, `as_of`, `effect=READ_ONLY` y las fuentes de la estructura. Incluye las uniones, claves, consumidores y conteos relevantes. Excluye filas, secretos y datos personales. Una clave parcial o con valores nulos no garantiza una única pareja.
3. Obtén el [resultado](../../../skills/data_impact_review/schemas/output.schema.json) con el [programa de revisión](../../../skills/data_impact_review/runtime/review.py). Conserva la entrada y la salida exactas. Al invocar, usa el identificador del padre en `execution_id`, la entrada en `request`, la salida en `result` y la identidad del programa en `runtime`. El campo `runtime.blob_sha` corresponde al archivo `runtime/review.py`. La revisión del descriptor corresponde a [SKILL.md](../../../skills/data_impact_review/SKILL.md).
4. El manejador `lf_skill_h_data_impact_review_v1` comprueba la identidad, el ámbito y las referencias. Verifica el estado de la invocación y abre su recibo antes de citarlo. El servidor no vuelve a ejecutar el cálculo. El perfil responde por la interpretación y el juez contrasta las fuentes.

| Estado de la revisión | Acción |
|---|---|
| `REVIEW_READY` | Indica qué se verificó y qué quedó fuera de la revisión. |
| `REVIEW_READY_WITH_FINDINGS` | Interpreta cada hallazgo, su gravedad, el responsable y la parte afectada. |
| `NEEDS_SOURCE_CONTEXT` | Recupera la estructura o los conteos que faltan. |
| `RETURN_TO_WORKER` | Corrige la entrada o sus referencias y repite la revisión. |
| `BLOCKED_SCOPE` | Detén la revisión y corrige el alcance. |

## Ejemplo y evidencia

En el [ejemplo ficticio de cargas](../../../skills/data_impact_review/fixtures/reporte_cargas.json), la consulta parte de las cargas y omite errores sin carga asociada. La [salida de ejemplo](../../../skills/data_impact_review/examples/reporte_cargas_output.json) contiene este extracto.

```json
{"id":"DIR-01","kind":"ROWS_OUTSIDE_BASE","observed_affected":325,"observed_total":325}
```

El [ejemplo del perfil](../../../profiles/data_architect_lf/examples/good_output.json) vincula `F1` con `DIR-01`, `DIR-04` y `DIR-05`. Explica que el reporte mostraría cero errores aunque existen 325 y deja bloqueado el total de errores. Esas cifras solo corresponden al ejemplo.

- **Paso 40.** Conserva la identidad de la invocación, la revisión usada y la huella de la salida. El resultado local de ejemplo carece de valor como recibo oficial.
- **Paso 50.** Usa la misma referencia en `skill_runs[].receipt_ref` y `evidence_map[].source_ref` con estado `RECIBO`. Relaciona los identificadores `DIR-nn` mediante `findings[].skill_finding_refs` o justifica cada exclusión. Si declaras una sola revisión, cita el hallazgo como `DIR-02`. Si declaras varias, antepón la posición de cada recibo en `skill_runs`, empezando en uno. Así, `1:DIR-02` y `2:DIR-02` identifican cálculos distintos aunque coincida el código. Deriva `ACCESS_DIFFERS` a Seguridad. Si se hizo una revisión manual, declara sus límites en `manual_review`.
- **Pasos 70 y 80.** Contrasta el recibo con el negocio, la fecha, las fuentes, la afirmación y la decisión del candidato. Conserva la huella de esa misma salida del perfil en el informe final. Una coincidencia de cifras por sí sola deja el uso sin acreditar. Si cambia la consulta, la estructura o la fecha, repite la revisión.

## Corregir un rechazo

| Código | Acción |
|---|---|
| `EFFECT_NOT_READ_ONLY` | Limita la consulta a lectura. Cualquier cambio requiere su propia operación. |
| `ROW_CONTENT_IN_INPUT` | Retira las filas y entrega conteos respaldados por fuentes. |
| `RUNTIME_NOT_CURRENT` | Verifica el archivo ejecutado, su revisión admitida y el modo de ejecución. |
| `SKILL_RESULT_NOT_SUPPORTED_BY_SOURCES` | Revisa los códigos de `faults`, corrige las discrepancias y vuelve a calcular la salida. |

## Historial

| Guía | Fecha | Cambio |
|---|---|---|
| v1 | 02/01/2027 | Revisión de impacto y trazabilidad de hallazgos en el perfil de Datos. |
