# INV · Cobertura de aceptación de etapa

## Contrato v1

`verify_program_stage` llama a `acceptance_coverage(stage, config)` para el cierre declarado. Cada texto de `stage.acceptance` debe aparecer literalmente en los criterios de `steps` o `parent_steps`. El resultado es el número de elementos declarados, incluidos los repetidos.

Una declaración ausente o inválida conserva `PROGRAM_STAGE_ACCEPTANCE_UNDECLARED`. Con una lista válida, el antiguo error agregado ocultaba las posiciones omitidas. El consumidor usa ahora [ValidationReport](../../../sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py) solo ante omisiones. Se conserva `RuntimeError` con el primer código `PROGRAM_STAGE_ACCEPTANCE_NOT_COVERED`. Leer `failures` en orden. Cada dominio `acceptance.i` indica la posición desde cero y su acción de corrección. Incluir el criterio en el portador y verificar de nuevo antes de reclamar. La lectura no consume predecesores ni emite mandatos.

## Prueba y reversión

El ensayo del runner en PG17 lee dos criterios cubiertos, retira ambos en una transacción temporal y exige dos acciones. Tras volver al punto de restauración compara la entrada y el recuento. El marcador es `F12_ACCEPTANCE_PG17`. Para volver al diagnóstico anterior revertir este cambio y ejecutar `test_program_continuity.py`. Se conserva el historial y no hay datos persistentes que reconstruir.
