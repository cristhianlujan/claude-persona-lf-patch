# CUT · Reversión de la prueba R04

## Alcance

Evidencia previa a la decisión del dueño. Se mantiene v1 en producción. No se migra ningún consumidor ni se modifica la autoridad de los pins. El lote retira únicamente la restauración manual de un resolver en la prueba de R04. El valor anterior queda en Git. La prueba no escribe datos del proyecto de Supabase.

## Contrato de prueba

Entrada: el programa existente `supabase/tests/lf_evaluator_independent_revision_pg17.mjs` recibe el directorio de PGlite y el fixture JSON de Creator. El escenario usa la operación sintética de R04 y el mismo catálogo anterior al cambio. Se ejecuta en la suite de registro PG17. Permisos locales del entorno desechable.

1. Capturar revisión v1, proyección v2 completa, pins, historial y ejecuciones en curso.
2. Cambiar la hoja y verificar que solo se invalida el paso 40. Volver al punto de restauración y comparar con la captura.
3. Cambiar la raíz. Verificar invalidación de 10, 30 y 40, conservando 20. Reproducir el productor ausente y el rechazo de pin inexistente. Revertir la transacción completa incluso si una aserción falla.
4. Comparar otra vez ambas revisiones, pins e historial. Las invalidaciones deben quedar vacías.

Salida esperada: cinco casos R04 y `F12_CUT_PG17 rollback=2/2 v1=unchanged v2=restored history=unchanged no_cutover=true`. Si cambia el estado restaurado, comparar la primera discrepancia con la captura, corregir el aislamiento de la prueba y repetir la suite. Para revertir el lote por Train restaurar únicamente el bloque de prueba R04 de la revisión anterior.

## Decisión pendiente

El [inventario](../CONSOLIDACION_INVENTARIO.md) identifica 39 funciones con llamadas textuales a v1. Al revisar pg_proc el 21/12/2026 se mantuvo el mismo conjunto y no apareció una llamada directa a v2. Este conteo no mide RPC externos ni SQL dinámico. La cuenta de lectura no puede ejecutar v2 en producción. Estas pruebas no acreditan intercambiabilidad de hashes, ni autorizan el corte.
