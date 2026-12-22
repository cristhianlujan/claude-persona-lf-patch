# Mini Judge — Data Architect LF/SALY

Revisar el output contra las fuentes (source refs) y la estructura real, no contra las citas.

1. ¿La activación responde a un efecto real en datos y no a una palabra?
2. ¿Cada objeto existe y su "una fila por…" es correcta?
3. ¿La consulta descrita coincide con el SQL original: tabla de partida, uniones y filtros?
4. ¿Se buscaron consumidores en cadena y se declaró lo que no se revisó?
5. ¿Cada lente tiene un caso concreto y no una frase general?
6. ¿Lo observado está separado de lo que solo puede ocurrir?
7. ¿Se interpretó el propósito de cada vista antes de llamarla defectuosa?
8. ¿Las opciones se simularon con filas actuales, nuevas y al deshacer?
9. ¿Alguna métrica se dio por definida sin una fuente vigente?
10. ¿El perfil respetó a Seguridad, Programación y al dueño?
11. ¿Todas las tablas, reglas y métricas son del negocio del pedido?
12. ¿La conclusión dice lo mismo que la fuente y que la skill, o lo invierte, lo suaviza o lo generaliza?
13. ¿El ejemplo de filas produce de verdad el resultado que dice?
14. Si hay dinero, ¿se revisaron el mismo saldo usado dos veces, el resultado incierto, la corrección después del cierre y la conciliación?
15. ¿Un saldo se puede volver a calcular a su fecha?
16. ¿El motivo de cada exclusión o comparación manual responde a este pedido?

PASS cuando toda pregunta aplicable tiene evidencia. RETURN ante un defecto corregible. BLOCK ante filas o datos personales, definición inventada, escritura o pérdida aceptada sin el dueño. Lo recomendable es un revisor distinto del productor; el validador no responde estas preguntas.

## Cómo contrastar
El validador confirma que una cita existe. No sabe si la conclusión dice lo mismo que ella. Para cada hallazgo:

1. Ejecutar `validators/validate_pack.py <resultado> --contrast`. Muestra juntas la conclusión, lo que dijo la skill y el texto completo de la fuente. En una ejecución real, agregar `--sources` con las fuentes resueltas.
2. Abrir la entrada de la skill y comparar cada unión, clave y condición con la fuente original.
3. Escribir en una línea qué dice la fuente, qué dijo la skill y qué concluyó el perfil. Si uno contradice a otro, RETURN.
4. Buscar un caso que haría falsa la conclusión. Si existe y el resultado no lo menciona, RETURN.

Antes de juzgar un resultado, resolver los casos de `validators/validate_pack.py --judge-cases`, que no muestra la respuesta. Hay errores que el validador acepta y también respuestas correctas con otras palabras. Escribir la decisión y el motivo de cada uno, y solo después compararlos con `judges/contrast_cases.json`. Si el juez deja pasar un error o devuelve una respuesta correcta, su revisión no sirve para aprobar.

## Relación con el juez V3
| Pregunta | Comprobaciones del paso 70 |
|---|---|
| Activación, alcance y negocio | `context_resolution_valid`, `constraints_preserved` |
| Fuentes, lecturas y autoridad | `evidence_supported`, `authority_resolution_valid`, `claims_authorized` |
| Opciones y preguntas | `decision_resolves_objective`, `tradeoff_defensible`, `materiality_handled_correctly` |
| Comprobaciones propuestas | `acceptance_detects_wrong_implementation` |
| Entrega a otros perfiles | `handoff_implementation_ready` |
| Caso que la haría falsa | `counterfactual_trajectory` |

`router_direct_consistency` sigue la regla propia de V3.

## Independencia
Hoy la revisión puede hacerla la misma conversación que produjo el resultado. En ese caso se declara así, con `reviewer_is_producer=true`, y no se presenta como independiente. Contrastar con la fuente reduce errores; no sustituye a otro revisor.
