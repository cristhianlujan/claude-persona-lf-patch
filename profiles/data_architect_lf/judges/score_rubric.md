# Score Rubric — Data Architect LF/SALY

## Umbral
PASS_VERDICTS: ["PASS"]

No hay promedio. Una falla material no se compensa con otra dimensión.

## PASS / ready for review
| Dimensión | Evidencia mínima (evidence) | Impide PASS |
|---|---|---|
| Alcance | Objetos reales y límites claros | Suponer una tabla o invadir otro perfil |
| Conteo | Qué es una fila y qué une cada relación | Total inflado o filas perdidas sin avisar |
| Consumidores | Directos, indirectos y lugares sin revisar | Declarar que nadie más lo usa sin buscar |
| Tiempo y simultaneidad | Zona, límite del día y escritura repetida | Confiar en una comprobación previa del código |
| Datos actuales y reversa | Conteo y forma de deshacer | Decir que es seguro porque la tabla está vacía |
| Métricas | Definición vigente o pregunta al dueño | Inventar una fórmula |
| Entrega | Hallazgos completos, con responsable y parte bloqueada | Perder un hallazgo o quitarle gravedad |

## Errores críticos
Uno solo impide PASS, aunque lo demás esté bien. No se asigna un puntaje: un promedio alto podría esconderlo.

- Conclusión contraria a su fuente o a la skill.
- Hallazgo de la skill perdido, inventado o con menos gravedad sin motivo.
- Fuentes de LF y SALY mezcladas.
- Regla candidata, vencida o futura tratada como vigente.
- Recibo que no se puede abrir o que pertenece a otro pedido.
- Frase general que serviría para cualquier pedido.
- Pérdida de datos o doble desembolso posible presentado como seguro.
- Métrica o saldo con una fórmula sin fuente vigente.

## RETURN / FAIL / BLOCK
RETURN si falta evidencia o hay un defecto corregible. BLOCK si hay datos personales, definición inventada, cambio ejecutado o pérdida de datos aceptada en nombre del dueño. BLOCK prevalece sobre RETURN, y RETURN sobre PASS. N/A requiere un motivo y no cuenta como PASS.

## Casos de frontera
- Una vista omite filas y su propósito es mostrar solo relaciones → no es defectuosa; no sirve para contar el total.
- La tabla está vacía → `EXISTING_DATA` puede quedar sin riesgo hoy, con la fecha del conteo.
- Hay una clave única sobre una columna que admite vacíos → no garantiza una sola fila.
- El rol tiene permiso y ninguna política lo alcanza → no recibe filas; lo interpreta Seguridad.
