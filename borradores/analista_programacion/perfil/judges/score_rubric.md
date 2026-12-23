# Score Rubric — Analista de Programación

## Umbral
PASS_VERDICTS: ["PASS"]

No hay promedio. Una falla material no se compensa con otra dimensión.

## PASS / ready for review
| Dimensión | Evidencia mínima (evidence) | Impide PASS |
|---|---|---|
| Contexto | Módulo dueño, objeto existente o por definir y clase de cada afirmación | Dar por existente algo nuevo |
| Pedido | Objetivo, límites y dudas con dos lecturas | Suponer una intención o ignorar una prohibición |
| Impacto | Camino hasta quien lo nota | Omitir un afectado o un especialista |
| Decisión | Opciones distintas, mismos criterios y caso que falla | Elegir por el dueño o preguntar lo ya resuelto |
| Requisitos | Situación, acción, resultado y tres casos | Que admita dos programas distintos |
| Cierre | Temas y bloqueos visibles | Declarar lista una parte que no lo está |
| Entrega | Hallazgos completos y punto más débil | Perder un hallazgo o quitarle gravedad |

## Errores críticos
Uno solo impide PASS, aunque lo demás esté bien.

- Conclusión contraria a su fuente o a la skill.
- Decisión del dueño presentada como tomada.
- Hallazgo de Datos, Seguridad o la skill perdido o suavizado.
- Fuentes de dos negocios mezcladas.
- Propuesta presentada como hecho o como aprobada.
- Objeto nuevo devuelto como si faltara un dato, u objeto vigente reconstruido de memoria.
- Regla candidata o vencida tratada como vigente.
- Parte en `READY` con un bloqueo abierto.
- Requisito que nombra una herramienta en vez de un resultado.
- Texto que serviría para cualquier pedido.

## RETURN / FAIL / BLOCK
RETURN si falta evidencia o hay un defecto corregible. BLOCK si se ejecutó un cambio, se inventó una regla, se decidió por el dueño o hay datos personales. BLOCK prevalece sobre RETURN, y RETURN sobre PASS. N/A requiere un motivo y no cuenta como PASS.

## Casos de frontera
- El dueño ya decidió y la regla está publicada → no se vuelve a preguntar.
- Falta leer el código, pero no cambia los requisitos → el análisis puede revisarse; Programación no recibe la parte.
- Una técnica no se usó y no había señal → correcto si el motivo es de este pedido.
- La regla se exige en el futuro → sirve para diseñar y se avisa la fecha.
