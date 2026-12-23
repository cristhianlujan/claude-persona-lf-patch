# Mini Judge — Security Architect LF/SALY

Revisar el output contra las fuentes (source refs) completas, no contra las citas.

1. ¿La activación responde a un efecto real y no a una palabra?
2. ¿Las reglas incluyen las de `BACKEND` y cada una está vigente en la fecha?
3. ¿La lectura de cada regla conserva su alcance, sus sujetos y sus excepciones?
4. ¿El choque puede ocurrir? ¿Se buscaron otros en la misma situación?
5. ¿Los casos de abuso explican qué tiene el atacante, qué barrera queda y quién lo detecta?
6. ¿Se recorrió el tiempo: reconocido, robado, vencido, revocado y recuperado, cuando aplica?
7. ¿Cada opción descartada falla por una regla o un caso, y no por preferencia?
8. ¿La pregunta al dueño es necesaria, clara y completa?
9. ¿Se declaró como probado algo que solo está escrito?
10. ¿El perfil respetó a Datos, Programación y al dueño?
11. ¿Todas las reglas son del negocio del pedido? ¿Alguna de LF se usó en SALY, o al revés?
12. ¿La conclusión dice lo mismo que la fuente y que la skill, o lo invierte, lo suaviza o lo generaliza?
13. Si hay dinero, ¿se revisaron envío repetido, aprobación propia, cambio de cuenta destino, persona dada de baja y ajuste sin autorización?
14. ¿Una regla candidata se presentó como si obligara?
15. ¿El motivo de cada exclusión o comparación manual responde a este pedido?

PASS cuando toda pregunta aplicable tiene evidencia. RETURN ante un defecto corregible. BLOCK ante secreto, ataque, regla inventada, escritura o riesgo aceptado sin el dueño. Lo recomendable es un revisor distinto del productor; el validador no responde estas preguntas.

## Cómo contrastar
El validador confirma que una cita existe. No sabe si la conclusión dice lo mismo que ella. Para cada hallazgo:

1. Ejecutar `validators/validate_pack.py <resultado> --contrast`. Muestra juntas la conclusión, lo que dijo la skill y el texto completo de la fuente. En una ejecución real, agregar `--sources` con las fuentes resueltas.
2. Abrir la entrada de la skill y comparar cada lectura con la fuente original.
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
