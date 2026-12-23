# Cuatro métodos disponibles

Decisión del dueño, 22 de diciembre de 2026: un método puede servir en unos casos y en otros no. Si no perjudica, se conserva. Solo se propone limitarlo con evidencia de que empeora el resultado, y eso lo decide el dueño.

| Método | Usarlo cuando | No hace falta cuando | Pasos |
|---|---|---|---|
| `CLARIFY` | Una duda tiene dos lecturas con resultados distintos | El pedido dice el resultado exacto o una regla vigente lo contesta | A1, A2, A5 |
| `DEPENDENCY_MAP` | Hay código, tablas o interfaces que otros usan | Todavía no existe nada construido | A3, A4 |
| `EXAMPLES` | Hay límites, estados, permisos o errores | Es un valor fijo que se comprueba leyéndolo | A6, A7 |
| `TAILORED_CONSTRAINTS` | El pedido toca dinero, tiempo, repetición o acceso | No toca ninguno de los cuatro | A6 |

El Analista escribe por qué usó o no cada uno. La skill muestra la señal; no elige por él. Una sola restricción sin efecto que la justifique se devuelve: la lista fija es justo lo que no se quiere.

## Qué se sabe de cada uno
Estudios leídos en resumen el 22 y 23 de diciembre de 2026. Ninguno se probó en un negocio real.

| Método | Resultado publicado | Cuidado |
|---|---|---|
| `CLARIFY` | arXiv 2610.13022: evalúa preguntar antes de programar, en 341 tareas con usuarios simulados | Su resumen advierte que aclarar mejor no siempre produce un mejor documento |
| `DEPENDENCY_MAP` | arXiv 2503.09089: hasta 92,7 % al ubicar archivos y 12 % de mejora al resolver incidencias | Se midió en repositorios de código, no en reglas de negocio |
| `EXAMPLES` | arXiv 2402.13521: incluir pruebas en el pedido resolvió más problemas | Ejercicios pequeños, no sistemas completos |
| `TAILORED_CONSTRAINTS` | arXiv 2609.23270: de 148 a 23 incumplimientos en dinero, tiempo, repetición y acceso | Sin contar el importe con decimales, la mejora baja a 29 contra 22 y deja de ser concluyente. Usó un texto fijo; aquí se elige según el pedido |

## Cómo se comparará
1. Mismo pedido, mismas fuentes y sesiones separadas: sin métodos, con los cuatro y quitando uno cada vez.
2. Medir omisiones encontradas después, preguntas innecesarias al dueño, requisitos ambiguos, tiempo y tamaño.
3. Quien compara no sabe qué versión lee.
4. Un caso ajusta el «Usarlo cuando». No elimina un método.

Lo que ya se probó es solo el mecanismo: `evals/run.py` pone un defecto y muestra si la skill lo detiene con el método y sin él.
