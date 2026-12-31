# Orquestación nativa en PG17 · #6045

La prueba abre un padre nuevo y dos operaciones hijas en el mismo contenedor aislado. Se preservan los criterios originales y el carril de evaluación nativo. Los recibos de #8596 son antecedentes verificables de la comparación. No confieren autoridad ni consumen nuevamente las salidas.

| Etapa de referencia | Corrida | Salida | SHA-256 |
|---|---|---|---|
| trace_dispatch | 52759529976 | 8222490323 | d3837ce281e91ecb126592e06cacaa54389419500717f70c1a6e7cf7201d2e8f |
| trace_contracts | 52885998880 | 8241831879 | 3eec34a100eb9fea4a6ccfe2174ffe7348994e7427f8835a1a57cea7b528644e |
| consolidate | 52886606618 | 8241904730 | 48d170b5459c4b54ff2183ffb8a438c027b65b7376a5214e0ee1fca4dd21a4f5 |

La admisión histórica 8241863954 unió dos ejecuciones independientes. El nuevo caso debe verificar el padre común, dos leases activos, rechazo de la unión parcial, replay idempotente de la primera prueba y reanudación del trabajo restante. El receptor debe cerrar tres operaciones, preservar los recibos originales y liberar todos los leases. El presupuesto usa el ledger de las tres operaciones. Un fallo de juicio concurrente requiere una frontera propia de reparación y se detiene sin reiniciar el presupuesto.

La prueba delimita una recuperación parcial dentro del mismo contenedor. La recuperación tras destruir el contenedor y la certificación operacional son obligaciones separadas.

## Ensayo de fallo y recuperación

En un escenario independiente se exige que la segunda hija demuestre la existencia del recibo terminal de la primera antes de que esta reciba su juicio. La ausencia real debe producir un rechazo registrado. Se conserva el lease de la primera hija durante la prueba. Antes del reinicio se verifica el rechazo y se guarda el checkpoint fuera de PostgreSQL. El ensayo reinicia exclusivamente el contenedor desechable de la corrida y contrasta la identidad de los despachos, las cantidades de recibos, los intentos, los fences y el rechazo. Se continúa la primera hija con su claim existente y se verifica la negativa de cierre del padre. El fallo conserva su carácter no terminal. El intento no autoriza volver a juzgar sin evidencia nueva ni abrir otro despacho.
