# INV · Lectura del sucesor de un paso consumido

`resolve_consumed_successor(receiver, eid, settled, steps)` recibe el puerto del entorno aislado, la ejecución, el recibo de consumo y la secuencia admitida. Devuelve la oferta verificada del siguiente paso o la confirmación terminal local sin despacho. El consumo por sí solo no acredita el cierre del programa.

## Contrato de diagnóstico

Tras autenticar recibo, ejecución y ausencia de autoridad de efecto, se leen cursor y reserva de la misma respuesta. Si ambos son incorrectos, `failures` contiene los dos motivos, en orden. El primer código sigue siendo el mensaje de la excepción.

| Dominio | Código | Acción |
|---|---|---|
| cursor | NATIVE_SUCCESSOR_CANONICAL_CURSOR_MISMATCH | Conciliar el cursor canónico con el paso siguiente del recibo consumido. |
| lease | NATIVE_SUCCESSOR_PREVIOUS_LEASE_HELD | Verificar la liberación de la reserva anterior antes de continuar. |

## Ciclo de vida

Una lectura rechazada no autoriza avanzar. Si el sucesor vigente carece de oferta se conserva el intento de encolado existente y se repite la misma verificación. Se mantienen los bloqueos de la cola y el control de revisión.

El ensayo aislado usa una vista temporal PG17 sobre la muestra de sucesor. Cambia cursor y reserva, comprueba los dos diagnósticos y vuelve al punto de restauración. La oferta y el recibo deben conservarse. Revertir el cambio de código restaurando el lector y su ensayo de la base anterior. No hay datos que migrar.
