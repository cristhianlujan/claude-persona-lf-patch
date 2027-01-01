# Orquestación nativa en PG17 · #6045

La prueba abre un padre nuevo y dos operaciones hijas en el mismo contenedor aislado. Se preservan los criterios originales y el carril de evaluación nativo. Los recibos de #8596 son antecedentes verificables de la comparación. No confieren autoridad ni consumen nuevamente las salidas.

| Etapa de referencia | Corrida | Salida | SHA-256 |
|---|---|---|---|
| trace_dispatch | 52759529976 | 8222490323 | d3837ce281e91ecb126592e06cacaa54389419500717f70c1a6e7cf7201d2e8f |
| trace_contracts | 52885998880 | 8241831879 | 3eec34a100eb9fea4a6ccfe2174ffe7348994e7427f8835a1a57cea7b528644e |
| consolidate | 52886606618 | 8241904730 | 48d170b5459c4b54ff2183ffb8a438c027b65b7376a5214e0ee1fca4dd21a4f5 |

La admisión histórica 8241863954 unió dos ejecuciones independientes. El nuevo caso debe verificar el padre común, dos leases activos, rechazo de la unión parcial, replay idempotente de la primera prueba y reanudación del trabajo restante. El receptor debe cerrar tres operaciones, preservar los recibos originales y liberar todos los leases. El presupuesto usa el ledger de las tres operaciones. Un fallo de juicio concurrente requiere una frontera propia de reparación y se detiene sin reiniciar el presupuesto.

La prueba delimita una recuperación parcial dentro del mismo contenedor. La recuperación tras destruir el contenedor y la certificación operacional son obligaciones separadas.

## Recuperación con presupuesto conjunto

El nuevo caso admite ambas hijas con el juez verificado. B exige el recibo terminal de A cuando todavía hay dos claims. El rechazo de B debe conservar el mismo despacho, recuperar la prueba vinculada y registrar un cargo verificable para las tres operaciones. El juez vuelve a evaluar B con la prueba nueva. El padre exige dos recibos distintos. La prevención de evidencia incompleta también cubre el juicio corregido dentro de la respuesta de reparación. El caso de #8615 permanece como antecedente de diagnóstico.

El programa fija una etapa paralela inicial y una sucesora. Solo el padre recibe el vínculo de programa. La admisión comprueba las copias de ejecución y contrato. La salida identifica la etapa una vez verificados ambos recibos. La sucesora debe verificar el archivo original y reservar su consumo por el carril existente.

El plan fija el contrato del sucesor en la etapa inicial. Tras el cierre verificado del padre, el Harness recupera la salida autenticada y admite el siguiente contrato en la misma corrida. La segunda entrega de la misma salida debe recuperar la reserva y la oferta originales. La prueba requiere un despacho y un juicio propio del sucesor. La reserva no concede autoridad de efecto.

En la prueba de continuidad se conserva un solo entorno de PG17 mientras dura el programa. Cada operación consulta su contexto, evalúa G05 y guarda su propio recibo. El entorno se libera al retornar el callback. Se conserva el límite original de transporte.

El caso concurrente exige preparar el paquete D06 una sola vez antes de iniciar los trabajadores. Cada uno debe registrar su recibo propio. La traza de #8633 conserva la colisión de instalación y el rechazo de reentrada sin archivo. La prueba nueva verifica la preparación previa con un plan y un mandato propios.
