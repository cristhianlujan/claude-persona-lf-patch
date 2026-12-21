# T06 · Consolidación de las pruebas del registro Creator

## Lote 1 · R02 y R03

Ámbito exclusivo de sandbox/lf_contract_gate_test/nucleo_ci/run_pg17.py. El [inventario](../CONSOLIDACION_INVENTARIO.md) se amplía con una redundancia del ejecutor de pruebas. En la base 3992fdd7 las funciones run_creator_flexible_r02 y run_creator_flexible_r03 instalan la misma versión de PGlite y ejecutan el mismo archivo lf_evaluator_independent_revision_pg17.mjs con el mismo fixture. Al cambiar ambas migraciones se repetía la suite completa. Si solo cambia una, no hay ahorro.

## Contrato Python

`run_creator_registry_checks(changed)` · vigente, lote 1. Recibe una lista de rutas relativas al repositorio del mismo diff base/HEAD. Devuelve None e imprime las evidencias existentes por familia. Sin cambios aplicables no ejecuta Node. Para una o ambas familias comparte el resultado del proceso dentro de una sola llamada. No comparte estado de base entre invocaciones. Cada consumidor verifica su propia fuente y sus cinco casos, sin alterar el orden ni los códigos. No se reutiliza evidencia de otro SHA.

Permisos del runner de PASE, checkout de lectura y directorio temporal. Sin credenciales de producción. Ante SOURCE_NOT_UNIQUE reconciliar las migraciones de la familia. Ante PG17_CARRIER_FAILED corregir el fallo de la suite. Ante CASE_NOT_ATTESTED restaurar el caso faltante y repetir. La falla del primer consumidor conserva la semántica anterior.

## Deprecación y reversión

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
