# Juez de la skill

Usa el juez existente, en el mismo contexto. Mira el resultado y, si existe, la pantalla dibujada; no las felicitaciones del autor.

1. ¿Las direcciones apuestan por cosas distintas? Prueba: quitar menú, columnas y color. Si lo que queda es igual, son la misma.
2. ¿La elegida es de este producto? Prueba: poner el logo de otra empresa. Si nada chirría, es genérica. Nombrar el elemento que lo impide; sin nombre, no pasa.
3. ¿Hay una idea que el pedido no traía y que ayuda de verdad? Repetir el pedido con otras palabras no cuenta.
4. ¿Cada propuesta que cambia recorrido, reglas, datos o alcance dice quién decide y quedó fuera del diseño?
5. ¿El motivo de la elección nombra también lo que se pierde?
6. ¿La mirada en frío encontró algo flojo de verdad y se corrigió?
7. ¿Los colores y textos salen de la fuente vigente del negocio?
8. ¿Total, comisión y consecuencia se ven antes de confirmar, cuando aplica?
9. ¿El render (si existe) carece de rótulos internos, textos de depuración y acciones duplicadas respecto al encargo?
10. ¿La imagen se lee en el orden de la ruta elegida? Prueba: anotar qué se ve primero, segundo y tercero antes de leer `primero`. Un resaltado con todo lo demás igual no pasa.
11. ¿Se ven las reglas vigentes de ese momento y las respuestas que la persona necesita para decidir? Prueba: listar plazos y consecuencias de la fuente y buscarlos en la pantalla.

PASS_VERDICTS: ["PASS"]

PASS solo si cada pregunta aplicable tiene evidencia. RETURN si falla de la 1 a la 6, o de la 9 a la 11: decir cuál y qué cambiar. BLOCK si falla la 7 o la 8, o si una propuesta se presenta como regla. Que una idea guste lo decide el dueño.
