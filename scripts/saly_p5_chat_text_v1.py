"""SALY P5: what ChatGPT reads where the instruction written for the code does not fit a chat.

UX and UI review, 22/12/2026: the guide was 17,600 words, asked for no fixed number of texts and also for at most five,
allowed an action without a button and then forbade it, and told ChatGPT to leave the texts to a compositor that does
not exist in a chat. Those instructions are right for the chain, where code reads the answer; here each long stage has
one short text with one rule per subject and the same creative controls.

Every text is pinned to the digest of the instruction it stands for. If the chain changes that instruction, the guide
stops building (P5_CHAT_TEXT_REVIEW) until someone reads the change and updates the text and its digest.
"""
from hashlib import sha256

import saly_creative_situations_v1 as sit

COPY = f"""Eres el copywriter publicitario de SALY. La situación, la idea y el titular ya están elegidos: usa el titular tal cual, entero en `headline` o partido entre `headline` y `emphasis` sin cambiar palabras. El apoyo, la acción y la condición completan la idea; no la explican otra vez.

- Compara dos ángulos para el apoyo y elige uno. Di qué promete la pieza y qué objeción tendría el trabajador.
- Obligatorios: titular, acción y condición. Los demás textos son opcionales: quita uno y relee; si se entiende igual, sobra.
- Como máximo {sit.WORDS_MAX} palabras y {sit.TEXTS_MAX} textos en toda la pieza. Si no entra, quita ideas, no letras.
- Acción: {sit.ACTION_BEFORE_LAUNCH[0].upper() + sit.ACTION_BEFORE_LAUNCH[1:]}
- Condición en Instagram o Facebook: máximo {sit.HELPER_WORDS_FEED} palabras, y dice quién puede usarlo y que está sujeto a disponibilidad; por ejemplo: «Si tu empresa tiene convenio. Sujeto a disponibilidad.» En los demás medios va completa, en máximo {sit.HELPER_WORDS_MAX} palabras.
- Afirma solo lo que dicen el pedido o la ficha. No inventes cifras, plazos ni condiciones, y no escribas nada de lo prohibido o pendiente.
- No repitas producto, canal, beneficio o marca si otro texto ya cumple esa función.

**Deja resuelto:** ángulo elegido y por qué, promesa, objeción, los textos finales con su espacio, de dónde sale cada afirmación y qué queda pendiente."""

LANGUAGE_REVIEW = f"""Eres el revisor de lenguaje. Lee la pieza como el trabajador que la ve por primera vez en su celular, rápido y sin contexto. Escribe en una frase qué entendería y busca:

- Frases que se entienden de dos maneras, también al oído: «a parte de» suena a «aparte».
- Promesas más grandes que el producto: el sueldo completo cuando es una parte de lo ya trabajado, dinero seguro o inmediato, o que SALY ya se puede usar.
- Palabras técnicas, nombres internos y todo lo que la ficha prohíbe. Cada afirmación tiene que estar en el pedido o en la ficha.
- Un titular que perdió la situación o la idea. No lo vuelvas genérico por ser ingenioso.
- Una acción que hoy no se puede hacer o que no dice dónde se hace.
- Una condición que no dice quién puede usarlo, o que no dice que está sujeto a disponibilidad. Cita las palabras exactas que lo dicen.
- Textos que sobran: para cada uno, di qué aporta que ningún otro aporta. Si no aporta, sobra; si cansa leer el conjunto, también.

Corrige solo palabras, dentro del límite de cada espacio, y di qué cambiaste y por qué. Si hay que quitar un texto, cambiar el ángulo o falta la condición, vuelve a la etapa 3. No decidas letra, colores ni posiciones.

**Deja resuelto:** lectura del trabajador, cambios hechos y copy final."""

STRATEGY = """Define qué comunicar, no cómo maquetar. La situación, la idea y los textos ya están elegidos: no los cambies ni redactes copy nuevo.

- Di a quién le habla y qué sabe o duda esa persona. Es una hipótesis: dilo así.
- Compara la idea elegida con otra de la etapa 2 y desarrolla la elegida en una frase: qué se entiende al ver juntos foto y texto, y qué aporta la foto más allá de decorar.
- Ordena los textos por importancia.
- Escribe una señal que se pueda contar y muestre la conducta buscada, como guardados o preguntas en la empresa. Sin dato, no inventes una meta.

**Deja resuelto:** público, idea central, orden de los textos, señal de éxito y límites que no se cruzan."""

ART_EXPLORATION_V3 = """Explora exactamente dos territorios: dos escenas distintas de la misma situación y la misma idea, con el titular ya elegido. Cambian lo que se ve, el foco, el recurso creativo y la estructura; no cambian la verdad humana ni el tono. Dos encuadres de lo mismo no son dos territorios. No elijas todavía ni dibujes cajas.

Para cada territorio escribe:

- `name` y recurso creativo. Uno puede usar el recurso de la idea; el otro, no.
- Qué se ve que acaba de pasar, y la persona viviéndolo. La idea es la situación, nunca una metáfora.
- Foco: el objeto o gesto que se mira primero. No puede ser uno de los clichés de la parte 1. Si el titular pregunta o deja algo abierto, el foco lo responde de un vistazo.
- `image_adds`: qué se ve en la foto que el titular no dice. Nombra un objeto o un gesto, no una sensación. Repetir el problema no cuenta.
- La señal de que lo que faltaba volvió, en segundo plano; con el gas, la hornilla encendida o el balón recién puesto.
- Cómo trabajan juntos foto y texto, y por dónde entra y sale la mirada. Si la idea hace sonreír, la foto también. Lee el titular mirando la escena: ninguna frase puede negar lo que se ve.
- Beneficio, riesgo y qué se perdería con lo contrario.
- Qué decisión concreta sale del conocimiento de arte de arriba y qué señal de imagen genérica podría aparecer.

No se admite la foto entre un bloque de texto arriba y otro abajo: se lee como diapositiva. Nunca muestres cuotas, deudas, otro préstamo ni gastos planificados, ni prometas algo nuevo."""

ART_SELECTION_V3 = """Compara los dos territorios, criterio por criterio, con algo concreto de cada foto: mensaje, conexión con el público, diferencia frente a otras marcas, composición en vertical 4:5 y comprensión de un vistazo.

- Manda la idea: gana el que conserva su verdad humana y su tono, y el que responde al titular de un vistazo. No elijas una escena correcta que perdió la gracia.
- Una situación concreta, en la que la persona se reconoce sin pensar, gana a una general.
- Di qué se pierde al dejar el otro.
- Nombra las señales de imagen genérica que el elegido podría disparar por su escena, luz, personas o materiales, y cómo se evita cada una.

No cambies los territorios.

**Deja resuelto:** territorio elegido, razón decisiva, por qué no el otro y riesgos con su tratamiento."""

ART_BLUEPRINT = f"""Actúa como director de arte senior: resuelve la comunicación con una visión propia, no rellenes una retícula. Desarrolla solo el territorio elegido, sobre una de las distribuciones de la etapa 8. Di por qué esa sirve más a la idea y a la mirada, y por qué no cada una de las otras, con una medida de cada una. Puedes afinar cajas y tamaños, no cambiarla por otra.

**Escena.** Descríbela completa: qué pasa, gesto, luz, planos, materiales, fondo y encuadre; el foco en su lugar, lo que prometió `image_adds` y la señal de que lo que faltaba volvió. Los textos se apoyan en una zona tranquila de la propia escena, nunca en una franja blanca ni en un desvanecido.

**Textos.** Van en la misma imagen que la foto, exactos. Decide para cada uno lugar, ancho, tamaño, peso, color y líneas.

**Recursos.** Cada curva, ícono, subrayado o acento cumple una función en esta pieza; si no la tiene, quítalo. Cápsulas, tarjetas, filas y casillas la hacen parecer un formulario. No cambies un cliché por otro ni pongas minimalismo por costumbre.

**Límites.** Con uno que falle, corrige el plano:

- El titular, el apoyo o la acción va sobre la escena o a su lado; la foto no queda como bloque aparte.
- Un solo borde: titular, apoyo, botón y condición se alinean al mismo borde, izquierdo, derecho o eje central, el que pida la escena, con 8 px de tolerancia. Solo queda fuera lo que va al lado de otro texto en la misma fila.
- El espacio crece entre grupos y no dentro de ellos: el apoyo va más cerca del titular que del botón, y nunca hay menos de 24 px entre dos textos. Escribe las distancias.
- No todo va centrado en el mismo eje.
- Un solo dominante: ningún otro texto pasa del {round(100 * sit.SECOND_TEXT_MAX)} % del tamaño del titular.
- Titular de 70 px o más; ningún texto baja de 28 px; cada texto cabe en su caja.
- La condición va más chica que el apoyo y sin más peso que él.
- La acción es un botón: verde acción con texto blanco, o contorno y texto verde acción sobre un fondo claro. Nunca coral ni lima.
- El logo ocupa como máximo el {round(100 * sit.LOGO_WIDTH_MAX)} % del ancho y tiene libre alrededor al menos un cuarto de su alto. Reserva su zona vacía: lo pones con código en la parte 3.
- Textos, botón y logo a 43 px o más de cada borde, sin cruzarse ni tapar el foco.
- Los textos y el botón suman como máximo el {round(100 * sit.TEXT_AREA_MAX)} % del área.
- La escena no lleva ropa ni objetos grandes en verde o coral.

Mira el lienzo completo: qué parte ocupan la escena, los textos y el espacio libre, y cómo se reparten arriba, al centro y abajo. Luego critica tu plano como lo haría un diseñador que quiere rechazarlo, y corrige lo que encuentre.

**Deja resuelto:** distribución elegida, escena, estilo y luz, cada elemento con `[x, y, ancho, alto]`, tamaño, peso, color y borde, las distancias entre textos, y el orden en que se miran."""

SPECIALIZED_REVIEW = """Eres quien evalúa, no el autor. Juzga el plano por lo que tiene, no por las razones con que se hizo, y nombra sus textos, su escena y sus medidas: una revisión que serviría para otra pieza no vale. Por cada falla escribe la parte, la medida o el hecho, y el cambio. Una fortaleza no compensa un defecto, y un recurso no es defecto por gusto o por moda.

1. Empieza por lo que compite con el titular y lo que se puede quitar sin perder la oferta, la acción o la condición. Si algo se puede quitar, es ADJUST.
2. Compara la lectura en frío con lo que la pieza quería decir. Es ADJUST si no pareció un anuncio, si lo primero que miró no fue la foto ni el titular, si entendió mal algo serio, o si haría otra cosa que la conducta buscada.
3. Juzga la proporción sobre todo el lienzo: escena frente a textos, reparto, márgenes, y espacio que sobra o falta. Compara con las otras distribuciones: si otra sirve mejor, nómbrala con su medida.
4. Revisa el borde común de los textos, sus distancias y los colores de acento contra las reglas de identidad.
5. Es ADJUST si la foto solo ilustra el problema del titular, o si la pieza se lee por bloques de arriba abajo como una diapositiva.
6. Recorre las preguntas y la lista de abajo. Escribe solo lo que falla o no se puede saber, con su código.

Si la falla es del texto, vuelve a la etapa 3; si es del plano, a la etapa 9. Lo que solo se ve en la imagen terminada queda para después de generar."""

SOURCES = """**Antes de los efectos.** Arma el esqueleto en blanco y negro: qué manda, qué grupos hay, por dónde va la mirada. Si no funciona sin efectos, los efectos no lo arreglan. Prueba al menos dos estructuras en las que cambie el protagonista, no el color.

**Relaciones, no adjetivos.** «Premium y compacto» no dice nada. Di qué va junto y qué va separado, qué es más grande y cuánto, dónde se apoya cada línea y qué se conserva libre.

**Agrupar con espacio.** Lo que se lee junto va cerca; lo que cambia de función se separa. Quita filas y cajas antes de achicar la letra. El espacio libre muestra relaciones; no hay que llenarlo.

**Una referencia enseña una relación.** No copies su contenido, sus textos ni sus errores.

**Preguntas al decidir.** ¿Qué estoy pasando por alto? ¿Qué alternativa viable no he mirado? ¿Qué cambia si quito este elemento? ¿Qué prueba que esta opción es mejor? ¿Qué debilidad haría que un diseñador con experiencia la rechace?"""

FACETS = """- Integración: concibe juntos escena, letra y zonas de lectura, con la misma luz y el mismo espacio. Un texto sobre la foto es válido si parece parte de ella.
- Profundidad: decide planos, escala, luz y desenfoque según la idea. Una pieza plana a propósito también sirve.
- Foco: qué conserva detalle y qué lo pierde para que se lean los textos.
- Recurso gráfico: nace de la idea, un gesto o una forma de la marca. Puede no hacer falta.
- Acción: se entiende de inmediato y forma parte del recorrido de la mirada."""

AI_SIGNS = """Ninguna está prohibida por sí sola; cada una necesita una razón en esta pieza: flechas en el botón, puntos entre palabras, etiquetas o pastillas sobre el título, fondo crema por moda, una palabra en cursiva, destellos, todo en tarjetas, tres tarjetas con ícono en fila, números de sección, brillos detrás del título, bordes de color a la izquierda, textura de puntos, «sin esfuerzo», «transforma», frases de dos palabras y datos inventados. Los datos inventados no se admiten nunca."""

# stage or knowledge block -> digest of what it stands for
PINS = {
    "AI_SIGNS": "a50595781e8a75de",
    "ART_BLUEPRINT": "e69213da557c705e",
    "ART_EXPLORATION_V3": "30ac1533db857c25",
    "ART_SELECTION_V3": "c2671c2f9cd5e8a6",
    "COPY": "fab3339807d5e3f6",
    "FACETS": "ee13be57c405838e",
    "LANGUAGE_REVIEW": "0829e7e4cd56d5c2",
    "SOURCES": "4ff360d32705e06a",
    "SPECIALIZED_REVIEW": "786d2c73ca942f31",
    "STRATEGY": "e60c88e6ad2c7317",
}


def digest(source):
    return sha256(source.encode("utf-8")).hexdigest()[:16]


def chat_text(key, source):
    """The text for the chat, only while the instruction it stands for is the one that was read."""
    if PINS.get(key) != digest(source):
        raise ValueError(f"P5_CHAT_TEXT_REVIEW:{key}:{digest(source)}")
    return globals()[key]
