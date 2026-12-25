# VISUAL_DIRECTION: dirección visual con ideas propias · v0.6

Estado: CANDIDATA, SOLO LECTURA, SIN HABILITAR. No escribe en la base, no publica y no cambia reglas.

## Para qué sirve
Diseñar o rediseñar una pantalla de LF o SALY con criterio propio: abrir direcciones realmente distintas, proponer mejoras que nadie pidió, elegir con motivos y corregir lo flojo antes de entregar.

## Cuándo se usa
Cuando el pedido es crear o rediseñar una pantalla, o pide propuestas o alternativas de diseño web o app. No sirve para corregir un defecto puntual, decidir un solo atributo, revisar textos ni hacer una pieza publicitaria.

## Límites
Decide presentación: jerarquía, composición, estados y tono visual. No decide recorrido, alcance, precios, permisos, textos legales ni datos: eso se propone o se devuelve a quien lo define. Una propuesta nunca se presenta como regla ni se cuela en el diseño como si la hubieran pedido.

## Los seis pasos

1. **Investigar antes de dibujar.** Escribir quién usa la pantalla, en qué momento, si la lee una vez o la usa todo el día, qué teme y cuál es la acción crítica. Después, buscar tres cosas en las fuentes vigentes del negocio, no en el pedido:
   - **Reglas de ese momento:** plazos, límites, consecuencias y qué pasa si la persona no hace nada. Una regla vigente cambia qué va primero.
   - **Conversación:** las preguntas de la persona, en el orden en que se las hace hasta la acción crítica. Cada una lleva su respuesta y de dónde sale; sin fuente, es suposición. Si el dato no existe, va a `faltantes` con quién lo define. Un texto que no responde ninguna, sobra.
   - **Marca:** qué manda, qué prohíbe y qué recurso es solo suyo. Decir cómo se notará en tres cosas: cómo habla, qué forma se repite y dónde va su color. Un solo detalle suelto no alcanza.
   Si no se halló nada, decir dónde se buscó. Tomar los colores, el logo y la escala de letra y espacio de la fuente vigente del negocio, nunca de memoria: LF en `lf_design.color_tokens`; SALY con la skill de inventario visual. Un valor candidato se nombra como candidato.
2. **Abrir.** Tres direcciones por pantalla, o las que pida el dueño si son más. Cada una apuesta por algo distinto: `apuesta` (qué pone por delante), `verdad` (algo cierto de esa persona en ese momento), `primero` (la ruta: hasta tres paradas en orden y la acción donde termina), `recurso` (con qué recurso visual lo cuenta), `gana` y `pierde`.
   - Las preguntas son comunes; cada dirección elige con cuál empieza. Su `tension` dice cómo el espacio lleva esa ruta: qué domina, hacia dónde empuja y dónde descansa.
   - Mover el menú, cambiar columnas o variar el color no es otra dirección. Si solo cambia eso, es la misma.
   - Las dos primeras ideas suelen ser las que haría cualquiera. Seguir buscando antes de elegir.
   - Si otra empresa podría firmarla sin cambiar nada, todavía no es de este producto. La `verdad` sale de lo investigado en el paso 1, no de una frase general.
3. **Proponer.** Por pantalla, al menos una idea que el pedido no trae y que ayude a la persona o al negocio. Buscar en este orden: un paso que se pueda quitar, un error que se pueda evitar, una duda que se pueda responder antes, algo que el pedido da por hecho y conviene cuestionar.
   - `alcance: DENTRO`: es presentación, UI ya la aplicó y lo dice.
   - `alcance: REQUIERE_OK`: cambia recorrido, reglas, datos o alcance. No se dibuja como parte de la entrega; dice quién decide.
   - `base: EVIDENCIA` lleva `fuente`. `base: SUPOSICION` lleva `prueba`, la forma más barata de comprobarla.
   - Si de verdad no hay ninguna que valga, escribir `sin_propuesta` con lo que se revisó. No rellenar.
4. **Elegir y combinar.** Una por pantalla, con el motivo y qué le faltó a cada descartada. Sumar lo mejor de las otras si refuerza la misma apuesta; combinar suele rendir más que solo elegir ([medición](https://www.nngroup.com/articles/parallel-and-iterative-design/)).
5. **Construir en cascada.** Seguir `references/evaluar.md`: todo, zonas, grupos, piezas y detalle. Leer `references/oficio.md` y, de `references/superficie.md`, solo web o app. Resolver los seis estados y medir cada contraste.
6. **Mirar en frío y evaluar.** Dejar de lado las razones y mirar como alguien que no conoce el pedido: qué entendió, qué haría y qué lo confundió. Con pantalla dibujada, mirar la imagen (`RENDERIZADA`); sin ella, declararlo (`SOLO_ESPECIFICACION`). Comparar con la entrega anterior del mismo producto y decir qué se repite. Cada hallazgo dice dónde está, qué tan grave es y cuándo se da por resuelto; anotar qué se corrigió.
   - Aplicar las dos pasadas y las cinco pruebas de `references/evaluar.md`.
   - La imagen es una referencia barata para decidir si la idea gusta. Ahí se juzgan la idea, la jerarquía y las acciones; los defectos del trazo no cuentan contra el diseño. La pantalla se construye en Figma o HTML solo cuando el dueño aprueba el rumbo.
   - Si es `RENDERIZADA`, comprobar seis cosas en la imagen antes de aprobar. Si falla una, corregir, dibujar de nuevo y volver a mirar:
     a. cero rótulos internos o nombres de hipótesis en pantalla, como el nombre de la dirección elegida;
     b. cero acciones o botones duplicados respecto al encargo;
     c. lo que se lee primero, segundo y tercero coincide con la ruta, y lo demás pesa menos;
     d. cada pregunta de la conversación se responde sin abrir otra pantalla, o figura en `faltantes`;
     e. al tapar el logo, la voz, la forma y el color siguen diciendo de quién es, y nada contradice la marca;
     f. ningún espacio grande se queda sin información ni función.
   - Lo hallado y los límites se registran siempre. El autor no se aprueba a sí mismo: un `PASS` propio no vale; decide el juez.

## Cuando el dueño corrige
El dueño dice qué necesita el negocio; el diseño lo resuelve quien usa la skill. Traducir su comentario al objetivo que toca y preguntar en qué paso debió verse. La corrección se escribe ahí como pregunta general, nunca como regla de esa pantalla. Vale solo si mejora el primer intento de una pantalla distinta.

## Entregar
Llenar `entrega.json` como `examples/alta_individual.json` y ejecutar:

```
python3 -B runtime/revisar.py entrega.json --ejecutor CLAUDE_NATIVE --salida resultado.json
```

`--ejecutor` es `CLAUDE_NATIVE` o `GPT_NATIVE`. El programa comprueba que haya alternativas, motivos, estados y contrastes. No sabe si una idea es buena: eso lo juzga `judges/mini_judge.md`.

| Respuesta | Qué hacer |
|---|---|
| `REVIEW_READY` | Pasar el juez y enviar `resultado.json` |
| `REVIEW_READY_WITH_FINDINGS` | Igual. Hay propuestas que esperan un OK o datos que faltan |
| `RETURN_TO_WORKER` | Corregir todo lo que lista `problems` y repetir |

## En la salida del perfil
Las direcciones y las propuestas van en `deliverable_created.visual_direction`, que no llega a quien compone la pantalla. Solo la dirección elegida pasa al árbol de componentes. Al dueño se le muestra primero la elegida, después lo que UI propone y qué necesita su decisión.
