# INV · Paginación de evidencia del runner

## recovery_rows(receiver, endpoint, key)

Los lectores de recuperaciones anteriores y de la salida predecesora usaban dos copias del mismo filtro. Ante dos páginas que prometían tres resultados y repetían un identificador, el primer fallo impedía ver el segundo. Se retira la copia de cada consumidor y se conserva la comprobación compartida. Se aplica a workflow_runs, jobs y artifacts.

La entrada es el receptor existente, el endpoint del mismo ámbito y la colección. El receptor usa --paginate y --slurp una vez. Devuelve las filas en orden. El ámbito, las credenciales y los filtros posteriores no cambian. Si no hay páginas se conserva el rechazo inicial. Con páginas estructuralmente válidas, ValidationReport informa a la vez del total incoherente y de identidades duplicadas. Conserva ARTIFACT_CARRIER_SCOPE_UNATTESTED para el consumidor. Releer todas las páginas y resolver la duplicación antes de reutilizar la evidencia.

## Verificación y reversión

El ensayo PG17 usa dos páginas con identificadores 9 y 4, cambia el total a tres y repite el 9. Exige ambos motivos para cada colección y tras ROLLBACK TO comprueba el orden original. La transacción final descarta la vista temporal. Buscar F12_PAGES_PG17 en GitHub.

Para revertir por Train, restituir únicamente las dos lecturas locales y sus cinco llamadas de la revisión previa y retirar el caso asociado. No se altera el historial, el clasificador de fallos ni la autoridad de ejecución.
