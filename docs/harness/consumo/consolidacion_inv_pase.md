# INV · Admisión de recuperación ordinaria de PASE

## open_carrier(receiver, config, consumer)

Estado candidato. Sustituye el corte al primer defecto independiente de la configuración por el informe determinista común. Conserva la comprobación previa del HEAD y la ruta obligatoria de sucesión para programas. No admite nuevos efectos. El selector, el presupuesto, el criterio de reparación y la clasificación permanecen intactos.

**Entrada y salida.** receiver verifica el HEAD. config declara el alcance público de sandbox sin efectos y un paso de construcción de candidato para actualización gobernada de la base. consumer aporta la política existente. La función devuelve el identificador, la admisión y el paso. Sin autorización de escritura externa. La comprobación de política y de apertura sigue después del análisis de configuración.

| Código | Acción |
|---|---|
| PASE_PROGRAM_SUCCESSOR_ADMISSION_ROUTE_REQUIRED | Usar la vía existente para sucesores de programa. |
| NATIVE_OPERATION_CONFIG_INVALID | Corregir alcance, pasos padre o cantidad de pasos según el dominio. |
| NATIVE_CANDIDATE_SCOPE_INVALID | Corregir tipo de paso, operación o ruta de migración indicada. |
| NATIVE_REPAIR_AUTHORITY_UNVERIFIED | Volver a acreditar la política aplicable. |
| NATIVE_OPEN_FAILED | Comprobar la oferta de la misma ejecución. |

El primer código sigue disponible al capturar RuntimeError. Los defectos independientes de configuración se leen en exc.failures con dominio, código y acción. El informe solo persiste si el entorno configura LF_VALIDATION_REPORT_DIR.

**Prueba y reversión.** En test_program_budget_in_external_pase_port un sucesor de programa válido queda excluido de la vía ordinaria. Al modificar también alcance y tipo de paso en una vista temporal PG17 se esperan tres fallos. ROLLBACK TO debe recuperar la declaración inicial y el único rechazo original de ruta. Se releen los tres intentos ya consumidos y se comprueba que no hay otra reserva. La vista se descarta al revertir la transacción. Para deshacer el lote por Train restaurar los bloques modificados de open_carrier y del ensayo. No reabrir la operación ni restaurar intentos.
