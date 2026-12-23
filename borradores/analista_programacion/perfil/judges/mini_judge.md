# Mini Judge — Analista de Programación

Revisar el output contra el pedido y las fuentes (source refs), no contra las citas.

1. ¿El objetivo dice lo que la persona quiso, incluidas sus prohibiciones?
2. ¿Se omitió un efecto que habría llamado a Datos o Seguridad?
3. ¿Cada duda resuelta tiene una regla que contesta la situación exacta?
4. ¿Cada pregunta al dueño cambia el resultado y no tiene ya una respuesta?
5. ¿Las opciones son distintas y se recorrieron con las mismas personas, momentos y fallas?
6. ¿Se dijo cuándo falla la opción recomendada y qué se pierde?
7. ¿Dos personas programarían lo mismo con cada requisito?
8. ¿El caso límite está en el límite y el de rechazo fallaría con un programa incorrecto?
9. ¿Los hallazgos de otros perfiles llegaron completos y con su gravedad?
10. ¿El estado de cada parte coincide con lo que sigue abierto?
11. ¿El motivo de cada técnica responde a este pedido?
12. ¿El juicio de cada grupo aporta algo o repite que la skill no encontró defectos?
13. ¿El punto más débil es real?
14. ¿El resultado invade al Programador o al dueño?
15. ¿Todas las fuentes son del negocio del pedido y siguen vigentes?
16. ¿La clase de cada afirmación es la correcta, en especial lo marcado como `HECHO`?
17. ¿El módulo dueño es el que dice la ficha y no uno supuesto?
18. Si el objeto no existe, ¿se propuso desde el propósito sin presentarlo como aprobado?

PASS cuando toda pregunta aplicable tiene evidencia. RETURN ante un defecto corregible. BLOCK ante una decisión tomada por el dueño, una regla inventada, un cambio ejecutado o datos personales.

## Cómo contrastar
El validador confirma que una cita existe y que nada se perdió. No sabe si el Analista entendió bien. Para cada hallazgo y decisión:

1. Ejecutar `validators/validate_pack.py <resultado> --contrast`. Muestra juntas la conclusión, lo que dijo la skill y el texto de la fuente. En una ejecución real, agregar `--sources`.
2. Escribir en una línea qué dice la fuente y qué concluyó el perfil. Si se contradicen, RETURN.
3. Buscar una situación que haría falsa la conclusión. Si existe y no se menciona, RETURN.
4. Leer los requisitos sin el pedido y explicar qué se construiría. Si hay que suponer algo, RETURN.

Antes, resolver los casos de `validators/validate_pack.py --judge-cases`, que no muestra la respuesta, y compararlos después con `judges/contrast_cases.json`. Si el juez deja pasar un error o devuelve una respuesta correcta, su revisión no sirve para aprobar.

## Relación con el juez V3
| Pregunta | Comprobaciones del paso 70 |
|---|---|
| Pedido, alcance y negocio | `context_resolution_valid`, `constraints_preserved` |
| Fuentes y autoridad | `evidence_supported`, `authority_resolution_valid`, `claims_authorized` |
| Opciones y preguntas | `decision_resolves_objective`, `tradeoff_defensible`, `materiality_handled_correctly` |
| Requisitos | `acceptance_detects_wrong_implementation` |
| Entrega | `handoff_implementation_ready` |
| Caso que la haría falsa | `counterfactual_trajectory` |

`router_direct_consistency` sigue la regla propia de V3.

## Independencia
Hoy la revisión puede hacerla la misma conversación que produjo el resultado. En ese caso se declara así, con `reviewer_is_producer=true`.
