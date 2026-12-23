# Juez de la skill

Revisa el resultado contra la estructura y el SQL originales, no contra el resumen de quien invocó.

1. ¿Las uniones, su tipo y su orden coinciden con la consulta original?
2. ¿Los filtros que vuelven obligatoria una unión opcional están en `required_match`?
3. ¿Las claves únicas son reales y sin condición?
4. ¿Los conteos provienen de una consulta de esa fecha?
5. ¿`consumers_checked` nombra solo lugares revisados?
6. ¿Lo que debe existir una sola vez sale de una regla y no de una suposición?
7. ¿Los permisos incluyen esquema, dueño y políticas aplicables a ese rol y acción?
8. ¿Todas las tablas, eventos y definiciones son del negocio del pedido?
9. ¿Las columnas de cada unión coinciden en origen y destino con la consulta?
10. ¿La definición citada dice lo que mide la métrica?
11. ¿`money` recoge lo definido, sin suponer una protección?

Reconstruir una fila de ejemplo con el SQL original y comprobar que el hallazgo se cumple.

PASS_VERDICTS: ["PASS"]

PASS solo si todas las preguntas aplicables tienen evidencia. RETURN si la traducción debe corregirse. BLOCK si hay filas, un secreto, una definición inventada o un pedido de escritura.
