# INV · Cobertura de predecesores

`program_continuity.verify_predecessors(receiver, spec, stages, identity)` lee los recibos del programa antes de reclamar una etapa. Recibe la declaración, el grafo y la identidad fijados. Devuelve la lista verificada en orden. No escribe admisiones ni concede autoridad.

## Contrato

La autenticación, la pertenencia al programa y la elegibilidad siguen siendo requisitos para usar cada salida. Sobre las salidas verificadas, ValidationReport conserva el primer código y entrega los dos diagnósticos independientes en `failures`.

| Código | Acción |
|---|---|
| PROGRAM_PREDECESSOR_DUPLICATE_PRODUCER | Conservar una salida por etapa productora y PR. |
| PROGRAM_PREDECESSOR_REQUIRED | Aportar salidas verificadas de las dependencias faltantes o una continuación válida de la misma etapa. |

## Ciclo de vida y reversión

PASE reproduce una unión con dos recibos del mismo productor y otra dependencia ausente. El ensayo carga de nuevo el módulo de la base de confianza, repite el rechazo y comprueba que el programa válido conserva admisión y presupuesto en PG17. Para revertir, restaurar el módulo de la revisión anterior y su ensayo. No hay datos persistentes que migrar. Conservar el historial de recibos.
