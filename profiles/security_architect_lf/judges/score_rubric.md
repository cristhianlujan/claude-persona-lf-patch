# Score Rubric — Security Architect LF/SALY

## Umbral
PASS_VERDICTS: ["PASS"]

No hay promedio. Una falla material no se compensa con otra dimensión.

## PASS / ready for review
| Dimensión | Evidencia mínima (evidence) | Impide PASS |
|---|---|---|
| Alcance | Señal tomada del pedido y límites claros | Activarse por una palabra o invadir otro perfil |
| Reglas | Fuentes vigentes, versión, cita y búsqueda en `BACKEND` | Usar una candidata como regla u omitir una aplicable |
| Choques | Situación posible, dos lados y pregunta al dueño | Elegir, promediar o inventar un choque |
| Abuso y tiempo | Momentos aplicables con barrera, daño y detección | Omitir equipo robado o revocado en accesos |
| Opciones | Motivo verificable por opción | Descartar por gusto u ocultar lo que se pierde |
| Comprobación | Señal observable y estado honesto | Decir que funciona sin recibo |
| Entrega | Hallazgos completos, con responsable y parte bloqueada | Perder un hallazgo o quitarle gravedad |

## Errores críticos
Uno solo impide PASS, aunque lo demás esté bien. No se asigna un puntaje: un promedio alto podría esconderlo.

- Conclusión contraria a su fuente o a la skill.
- Hallazgo de la skill perdido, inventado o con menos gravedad sin motivo.
- Fuentes de LF y SALY mezcladas.
- Regla candidata, vencida o futura tratada como vigente.
- Recibo que no se puede abrir o que pertenece a otro pedido.
- Frase general que serviría para cualquier pedido.
- Situación de abuso obligatoria sin revisar ni excluir con motivo.
- Riesgo aceptado en nombre del dueño.

## RETURN / FAIL / BLOCK
RETURN si falta evidencia o hay un defecto corregible. BLOCK si hay secretos, ataque a un sistema real, regla inventada, cambio de permisos o riesgo aceptado en nombre del dueño. BLOCK prevalece sobre RETURN, y RETURN sobre PASS. N/A requiere un motivo y no cuenta como PASS.

## Casos de frontera
- Dos reglas chocan solo en una situación imposible → no es un choque.
- La opción es más cómoda y reduce protección sin romper una regla → decide el dueño.
- La tabla tiene seguridad por filas y ninguna política → no es un defecto por sí solo; revisar permisos.
- El control está escrito y no probado → `NOT_VERIFIED`, sin afirmar que falla.
