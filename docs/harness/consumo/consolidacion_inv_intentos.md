# INV · Lectura del presupuesto de recuperación

`recovery_attempts_readback(receiver, eid, history, prior_child=None, *, details=False)` lee los intentos de la ejecución admitida y, si corresponde, de su hijo. Con SQL devuelve el total local más el heredado o el recibo con `inherited_attempts_used` cuando se solicita detalle. Sin puerto SQL mantiene el recuento sobre el historial local.

## Diagnóstico

La consulta existente entrega en una lectura dos grupos de datos. ValidationReport informa los defectos independientes de ambos grupos y mantiene el primer código como mensaje de la excepción.

| Dominio | Código | Corrección |
|---|---|---|
| local | NATIVE_PROJECTION_PARENT_SCOPE_UNVERIFIED | Conciliar el alcance admitido y los totales de reparaciones y reevaluaciones. |
| prior | ARTIFACT_CARRIER_SCOPE_UNATTESTED | Conciliar la cantidad de predecesores verificados y el recibo heredado. |
| inherited | ARTIFACT_CARRIER_SCOPE_UNATTESTED | Recuperar el conteo original acreditado de cero a tres intentos. |

La lectura del presupuesto heredado depende de verificar el recibo. Ningún diagnóstico reserva intentos, reinicia el presupuesto ni concede autoridad.

## Ciclo de vida

La operación se puede repetir sobre el mismo registro. El ensayo de PASE altera una copia de la lectura PG17 y verifica los dos motivos, luego carga el lector de la base de confianza y compara el recibo íntegro y el total en la misma ejecución. Para revertir el cambio se restaura el lector y su prueba desde la revisión anterior. No hay migración de datos.
