# INV · PASE · Origen y delta de recuperación

## MigrationAdapter.apply(inc, plan, reservation)

Se conserva la firma, la reserva y el directorio temporal del ensayo. Se retira la evaluación en cortocircuito de las dos comprobaciones previas a la copia. Una fuente modificada y una referencia incorrecta producían únicamente NATIVE_SOURCE_WORKTREE_MISMATCH sin distinguir las causas.

El adaptador recibe un candidato preparado y el plan con delta_ref y changed_paths. Al usar ValidationReport, la excepción conserva el código original y expone los dominios source y delta. Para source volver a leer la revisión exacta. Para delta recalcular la referencia del mismo candidato. Con uno o ambos fallos no se crea la copia. En éxito la copia temporal conserva el contenido candidato y se devuelve el recibo con production_write en falso. El original no cambia.

## Reversión

La prueba PG17 alterna la fuente y el delta de una muestra y comprueba ambos fallos juntos y por separado. ROLLBACK TO recupera el registro original. Se comprueba que solo con el registro restaurado se crea la copia. La transacción y el directorio temporal se descartan. Para revertir el código restaurar por Train solo el bloque previo a la copia y retirar su caso de ensayo. El lector de compatibilidad y el clasificador se mantienen.
