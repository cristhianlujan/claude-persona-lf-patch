# Juez de la skill

Compara la ficha con la regla y el diseño originales, no con el resumen de quien la llenó. Responde las cinco preguntas en el paso 5, cuando los controles automáticos ya pasaron.

1. ¿Es el módulo correcto y no se metió nada de un módulo vecino?
2. ¿Cada campo, botón y mensaje dice lo mismo que su fuente, sin agregar nada? ¿Algún mensaje contradice una regla o revela datos de la cuenta?
3. ¿Hay dos reglas que se contradicen en un mismo caso? Si las hay, ¿está como pendiente?
4. ¿Cada regla marcada como completa cubre todas sus condiciones, límites y errores?
5. ¿Es cierto el motivo de lo que quedó fuera o figura como «sigue igual», y el de cada dimensión que «no aplica»?

## Cómo comprobar cada una
1. Leer `no_hace` y `vecinos` del módulo. Buscar en la ficha algo que haga lo que ahí se niega.
2. Poner cada texto junto a su fuente. Lo que no tiene fuente debe estar en `sin_regla`, `propias` o `sin_definir`. Leer cada mensaje de error junto a las reglas de seguridad: si dos casos deben verse iguales, su mensaje también.
3. Tomar las reglas de dos en dos cuando hablan de la misma situación y preguntar si se pueden cumplir a la vez.
4. Contar las condiciones numeradas, los tramos y los errores de la regla y ubicar cada uno en la ficha. Lo que falte debe estar en `falta`.
5. Leer la regla que quedó fuera y comprobar su motivo. Para «sigue igual», mirar que el registro diga `AL_DIA`. Para una dimensión que «no aplica», buscar en el pedido y en `cambia` algo que cumpla su `aplica_si`.

## Respuesta
Guardar `juez.json` con la `huella` que devolvió `entregar.py`:

```json
{"huella": "…", "respuestas": [{"pregunta": 1, "resultado": "CUMPLE", "evidencia": "Qué se comparó y dónde está"}]}
```

- `CUMPLE`: hay evidencia concreta. Sin evidencia no vale.
- `NO_CUMPLE`: la evidencia dice qué corregir. La ficha se devuelve.

Si la ficha, las trazas o una regla cambian, la huella cambia y se responde otra vez, mirando sobre todo lo que cambió.

Quien responde es el mismo modelo que llenó la ficha. Reduce errores, pero no equivale a una revisión independiente.
