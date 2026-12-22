# T06 · Consolidación de las pruebas del registro Creator

## Lote 2 · Incorporación de R04

**Alcance**. El lote 1 (#6399) arrancaba la misma suite de PG17 una vez para R02/R03 y otra para R04 si coincidían. Los tres usan lf_evaluator_independent_revision_pg17.mjs, lf_evaluator_creator_fixture_v1.json y PGlite 0.3.16. Se depreca el segundo arranque en esa combinación. Se conserva la llamada sin argumentos para reproducir R04 en aislamiento. El cambio solo afecta a las pruebas de sandbox, sin corte de la revisión v1 de producción.

**Contrato vigente**. `run_creator_registry_checks(changed)` recibe las rutas relativas al repositorio para un único diff base/HEAD. Devuelve None. Conserva el orden R02 → R03 → R06 → R04. R06 ejecuta su propio programa si corresponde y nunca lee ni sustituye el resultado compartido. R08 queda fuera. La primera familia aplicable entre R02, R03 y R04 ejecuta el programa. Las restantes verifican cada una sus cinco casos sobre la misma salida. Al salir se descarta el resultado. Sin familias aplicables no se inicia la suite.

**Permisos y errores**. Se mantienen los permisos y acciones del lote 1. Ante R04_PG17_CARRIER_FAILED corregir la causa del fallo. Ante R04_CASE_NOT_ATTESTED ejecutar y comprobar el caso exacto. No aceptar una salida parcial como 5/5. La lectura de la revisión, pins históricos y el criterio de no efectuar el corte se comprueban con los casos de R04.

**Reversión**. Restaurar por Train los dos archivos Python a la revisión de #6399 si no hay cambios posteriores. Si los hay, revertir solo el diff del lote 2. La secuencia de referencia para volver al lote 1 es la siguiente.

```python
run_creator_registry_checks(_creator_changed_paths())  # versión del lote 1
run_creator_flexible_r06()
run_creator_flexible_r04()
```

Desde nucleo_ci, ejecutar `python3 -m unittest test_pase_recovery.CreatorRegistryReplay -v`. En la versión del lote 2, la prueba reproduce las rutas reales con una ejecución conjunta, dos al separar R04 y tres al volver a las entradas individuales. Compara los informes de las tres familias en cada modalidad. Un diff vacío debe producir cero ejecuciones. Los números se refieren al programa compartido. No incluyen R06.

## Historial · contrato anterior de #6399

### Lote 1 · R02 y R03

Ámbito exclusivo de sandbox/lf_contract_gate_test/nucleo_ci/run_pg17.py. El [inventario](../CONSOLIDACION_INVENTARIO.md) se amplía con una redundancia del ejecutor de pruebas. En la base 3992fdd7 las funciones run_creator_flexible_r02 y run_creator_flexible_r03 instalan la misma versión de PGlite y ejecutan el mismo archivo lf_evaluator_independent_revision_pg17.mjs con el mismo fixture. Al cambiar ambas migraciones se repetía la suite completa. Si solo cambia una, no hay ahorro.

### Contrato Python

`run_creator_registry_checks(changed)` · lote 1. Recibe una lista de rutas relativas al repositorio del mismo diff base/HEAD. Devuelve None e imprime las evidencias existentes por familia. Sin cambios aplicables no ejecuta Node. Para una o ambas familias comparte el resultado del proceso dentro de una sola llamada. No comparte estado de base entre invocaciones. Cada consumidor verifica su propia fuente y sus cinco casos, sin alterar el orden ni los códigos. No se reutiliza evidencia de otro SHA.

Permisos del runner de PASE, checkout de lectura y directorio temporal. Sin credenciales de producción. Ante SOURCE_NOT_UNIQUE reconciliar las migraciones de la familia. Ante PG17_CARRIER_FAILED corregir el fallo de la suite. Ante CASE_NOT_ATTESTED restaurar el caso faltante y repetir. La falla del primer consumidor conserva la semántica anterior.

### Deprecación y reversión

Se depreca exclusivamente el arranque independiente duplicado en la ruta conjunta. Las entradas sin argumentos siguen disponibles para reproducir cada alcance con --base y --head. Para revertir el lote reemplazar la llamada conjunta al final del script por estas dos llamadas en orden y verificar de nuevo con PASE.

```python
run_creator_flexible_r02()
run_creator_flexible_r03()
```

Prueba desde nucleo_ci con Python, npm y Node disponibles en el entorno de pruebas.

```sh
python3 -m unittest test_pase_recovery.CreatorRegistryReplay -v
```

La prueba usa las rutas de migración reales y el motor PG17 temporal. Compara ambas salidas 5/5, comprueba 0 ejecuciones ajenas, 1 conjunta y 2 independientes. No simula el proceso de base. Una diferencia impide aceptar el lote. No hay cambios a las operaciones, al Router, a activaciones L09 ni a los perfiles. R04, R06 y R08 quedan fuera.
