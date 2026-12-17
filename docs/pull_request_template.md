## Qué cambia

<!-- Resumen en 1 a 3 líneas. -->

## Reglas del estándar

<!-- Ver "Antes de construir en el Harness" en CLAUDE.md. Marca lo que aplica. -->
- [ ] El validador evalúa todos los dominios y devuelve todos los FAIL (`transversal_assets/validation_report`).
- [ ] La capa determinista (esquema G05, tipos, hashes, autoridad, transiciones) corre antes que lo cognitivo.
- [ ] Documentación de consumo tipo API actualizada en `docs/harness/consumo/<pieza>.md`.
- [ ] `docs/harness/PLAN_MAESTRO.md` actualizado (fila de la §6 y lo que cambie).
- [ ] No aplica (motivo):

## Pruebas

<!-- Casos positivos y negativos, y el plan PASE local si corresponde. -->

<!-- Si el PR no es del Harness: borra el bloque de abajo y escribe "Fuera del mapa: <motivo>".
     Si es del Harness: completa el bloque. Debe ser lo último del cuerpo.
     primary_block = primer elemento de blocks (A–O); tramo T01–T06; decision integra | absorbe | espera;
     modules = ["D07", ...]; depends_on / absorbed_by = "PR#123"; dec:espera no se publica. -->
<!-- harness-map:start -->
{"schema_version":3,"primary_block":"A","blocks":["A"],"tramo":"T01","decision":"integra","modules":[],"absorbed_by":null,"depends_on":[],"blocked_by":[]}
<!-- harness-map:end -->
