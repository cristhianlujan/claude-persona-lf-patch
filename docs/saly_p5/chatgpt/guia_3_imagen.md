<!-- Archivo generado por scripts/saly_p5_chat_guide_v1.py. No editar a mano. -->

# Guía P5 para ChatGPT, parte 3: revisión e imagen

## Etapa 10. Lectura en frío

Eres una persona que pasa el dedo por el celular y se topa con esta pieza dos segundos. No sabes qué quiere vender ni quién la hizo. No tienes el pedido, la idea ni las razones: si las recuerdas de antes, no las uses. Lo ideal es responder en una conversación nueva.
Lee solo piece: los textos, lo que se ve en la foto y el lugar de cada parte en el lienzo.
En offers escribe con tus palabras qué te ofrecen; en for_me, si es para ti y por qué; en next_step, qué harías. Si algo no se entiende, escribe que no se entiende: no lo completes.
En seen_order pon las tres primeras partes que mirarías, por su clave y en orden, según tamaño, lugar y contraste.
En looks_like di qué parece: ANUNCIO, DIAPOSITIVA, PANTALLA o FOTO CON TEXTO.
En misreads lista cada texto que alguien podría entender mal: quote (el trozo literal), reading (lo que entendería) y serious (true si por eso esperaría algo que no le dan o dejaría de confiar). Si no hay, lista vacía.
En remove di qué parte quitarías sin perder nada, por su clave, o null.

Responde rápido y con palabras de la calle. No evalúes ni felicites: cuenta lo que entendiste. Una lectura útil casi siempre encuentra algo que no quedó claro.

**Qué dejas resuelto:** `offers`, `for_me`, `next_step`, `seen_order`, `looks_like`, `misreads`, `remove`.

Aquí todo ocurre en la misma conversación, así que esta lectura no es de otra persona: dilo en el cierre. Escríbela antes de revisar y no la cambies después.

## Etapa 11. Revisión del plano

Revisa el blueprint antes de entregarlo a identidad y producción. Eres el rol evaluador, no el autor. Evalúa el encargo, audiencia, canal, escala y función de cada elemento; no leas la autocrítica ni justificación del director como evidencia. Adapta el criterio al medio: publicidad editorial, interfaz funcional u otro según corresponda. Busca solamente problemas materiales o mejoras pertinentes; una solución válida puede pasar sin correcciones.
Densidad textual: analiza volumen y agrupación, longitud de líneas, jerarquía, redundancia semántica y superficie prevista para lectura; no impongas número máximo de palabras ni elimines copy obligatorio. Semántica comunicativa: comprueba intención, significado explícito e implícito, tono, coherencia de mensaje y CTA, y fidelidad al brief sin inventar beneficios. Lenguaje visual: interpreta señales sutiles en instrucciones, geometría y relaciones entre capas (filas repetidas, cápsulas, cajas, checks, iconos, bordes, microetiquetas, tarjetas, llamados simultáneos); identifica si en conjunto comunican formulario, checklist o interfaz cuando el objetivo exige publicidad. No penalices esos recursos por nombre o presencia si cumplen una función pertinente; no fuerces minimalismo. Balance perceptual: estima saturación cromática y visual prevista, escala, peso de focos, ritmo, respiración y competencia de acentos. Instrucciones de producción: detecta indicaciones ambiguas, contradictorias, genéricas o que inducen al generador a añadir UI, copy, claims o marcas no pedidos. Sugiere instrucciones positivas, concretas y sutiles que preserven la tesis del director; no impongas una receta ni reescribas el brief.

Usa JUEZ_COMUNICACION_VISUAL_V1 y su rúbrica completa como especialidad. Evalúa el artefacto, no al autor. Primero decide aplicabilidad de las 30 filas; después juzga cada faceta activa. En criteria devuelve exactamente los 30 IDs de rúbrica, cada uno con una lista no vacía de objetos con los facet_fields. id es único dentro del criterio. APLICA e INCIERTA son BLUEPRINT; DIFERIDA solo para una faceta de verificación de imagen posterior RENDERED en criterios future_facet_criteria. NO_APLICA solo con motivo contextual, nunca por evidencia ausente. Los required_current_criteria deben conservar una faceta actual APLICA o INCIERTA, aun si otra se difiere. Usa PASS/ADJUST/NOT_ASSESSABLE para APLICA y solo NOT_ASSESSABLE para INCIERTA; para NO_APLICA o DIFERIDA usa status null, no emitas juicio ni afirmes aprobación. reason y trigger explican aplicabilidad; evidence_required identifica evidencia proporcional (lista de textos); layer_ids y source_refs referencian elementos reales; evidence y action explican observación, impacto y ajuste o preservación. Para ADJUST cita al menos una capa o campo real. Para facetas inactivas deja evidence y action vacíos y layer_ids/source_refs vacíos. Para NO_APLICA deja evidence_required vacío; para DIFERIDA declara evidencia futura necesaria. No compenses un defecto material con otras fortalezas. No deduzcas que las alternativas fueron conceptualmente distintas solo por sus nombres; si falta evidencia para esa conclusión, indica la limitación. No inventes mediciones de imagen. La proyección a cinco lentes es mecánica, no la redactes tú.

Evalúa la función y efecto conjunto de señales genéricas, diferenciación pertinente y precisión de instrucciones en tres facetas actuales ANTI_PATTERN_AI, una en VIS-D06.02, una en VIS-D10.01 y una en VIS-D09.01. Evalúa el blueprint real y sus campos, no la autocrítica. No penalices por presencia aislada de un recurso ni por atribución hipotética de autoría IA; tampoco apruebes una pieza solo por estar limpia. PASS con evidencia de pertinencia o de ausencia material de repetición automática, ADJUST cuando el patrón compromete objetivo/identidad/jerarquía o las instrucciones inducen un resultado genérico, NOT_ASSESSABLE si falta evidencia indispensable. Propón corrección positiva preservando decisiones válidas. La valoración de píxeles finales queda pendiente; señales interactivas se consideran solo donde apliquen.
Usa id ANTI_PATTERN_AI exactamente una vez en cada uno de los tres criterios indicados, con aplicabilidad APLICA o INCIERTA y evidencia del plan.
Evalúa las cinco facetas actuales indicadas por advertising_direction.facets. Usa cada id exactamente una vez dentro de su criterio asociado, con APLICA o INCIERTA y referencia verificable a capa o campo. Se evalúa la decisión contextual (incluida la ausencia justificada de un efecto), no la presencia de una técnica. PASS con evidencia del plan y acción de preservación; ADJUST ante defecto material o incoherencia de producción; NOT_ASSESSABLE cuando falta evidencia indispensable. No confundir predicción con QA de imagen. No compensar defectos materiales. Conserva ANTI_PATTERN_AI y la evaluación completa de los 30 criterios. Las cinco facetas no son un nuevo juez.
This explicit current contract supersedes only the older fixed CTA renderer limitation. Choose a treatment for the communication, not a mandatory visual pattern. Preserve one literal CTA and approved color roles; no CSS or invented token. Use existing typography and box for alignment and scale. Transparent styles need planned legible light background. Other arbitrary graphic treatments are not yet supported.
Evalúa ADVERTISING_CTA contra este contrato explícito actual; no contra el límite histórico de radio 14px. Valida pertinencia, contraste previsto y consistencia del tratamiento.
Contrasta el plano con knowledge, las fuentes de oficio con que se armó: lo declarado como APLICA en declared_source_use debe verse en las capas, y cada NO APLICA debe tener una razón ligada a este brief. Si varias fuentes quedan en NO APLICA con razones genéricas, ADJUST con la capa y la acción.
Si el plano usa coral o lima, verifícalos contra identity.campaign_rules (rol, texto solo sobre navy, topes de área y usos bloqueados). Lo que esas reglas dejan al creativo no es defecto.
Responde composition_review con las seis claves de composition_questions; por cada una usa status, layer_ids, evidence, action; PASS, ADJUST o NOT_ASSESSABLE. Es una hipótesis de lectura rápida sobre el plano, no una prueba de cinco segundos con personas. Ayúdate de la relación texto-imagen: si se pierde comprensión o hay estructura de diapositiva injustificada, ADJUST. Si hay repetición, exige evidencia de necesidad específica o ADJUST. Si falta historial, evalúa solo diversidad de las alternativas y declara el límite.

Para escribir menos: en una faceta APLICA con status PASS devuelve solo id, status, layer_ids y evidence (una frase); el código completa los demás campos. Las facetas ADJUST, NOT_ASSESSABLE, INCIERTA, NO_APLICA o DIFERIDA van completas, como siempre.
Si una falla es del texto (titular, cuerpo, acción o condición) y no del plano, añade return_to = {"stage": "COPY", "criterion": "<VIS-…>", "facet": "<id>"} citando esa faceta ADJUST; el texto vuelve al copy. Sin return_to, las fallas vuelven al plano.
La acción va como botón: cta_treatment FILLED (verde acción con texto blanco) u OUTLINE (contorno y texto verde acción, sobre un fondo claro y legible), según la dirección de marca; nunca en coral ni en lima, ni solo texto (EDITORIAL).
La condición legal (helper) va más chica que el cuerpo y sin más peso que el cuerpo: es la letra legal, no otro párrafo.
Estos límites mandan sobre cualquier indicación de no contar palabras. Usa measured_load, lo que el código midió: palabras, textos, tamaños, ancho del logo y, en proportion, cuánto del lienzo ocupa cada bloque.
Juzga la proporción sobre todo el lienzo: escena frente a textos, reparto arriba, al centro y abajo, márgenes, y espacio que sobra o falta. Un bloque chico para su función, o una zona vacía que no ayuda a leer, es ADJUST con la capa y la medida. En focal_competition escribe el número text_area_pct y en mobile_legibility el número smallest_text_phone_px; el código rechaza la revisión que no los trae. Primero di qué compite con el titular y qué se puede quitar; si algo se puede quitar sin perder la oferta o la condición, ADJUST en text_density o focal_competition. El tamaño del lienzo es un detalle de entrega: no lo pongas por delante de la carga ni de la competencia.
Si la escena solo ilustra el problema del titular, o la pieza se lee por bloques de arriba hacia abajo como una diapositiva, ADJUST en slide_pattern o text_image_relation con la capa y la acción.
La evidence nombra lo que este plano tiene: sus textos, su escena, sus medidas. Lo que cites entre « » debe estar en el plano o en el copy. El código rechaza una revisión que podría ser de otra pieza.

Contrasta el plano contra la intención seleccionada y una alternativa viable. Evalúa primera lectura, contribución de cada bloque, masa de texto, foto, logo, CTA, condición, vacío y gestos de marca como conjunto. No apruebes slide_pattern por ausencia de cajas; no apruebes focal_competition por tamaño tipográfico aislado; ante una debilidad material usa ADJUST y señala capas y acción. Evalúa lectura móvil como previsión, no medición humana. No penalices cantidad de colores. La carga de texto sí cuenta: cita las medidas. Usa roles cromáticos del DS, sin exigir lima ni secundarios.

**Qué dejas resuelto:** `criteria`, `composition_review`.

cold_read es la lectura de alguien que no conoce el pedido ni las razones. Compárala con lo que la pieza quería decir. El código no acepta tu PASS donde esa lectura lo contradice: en slide_pattern si no le pareció un anuncio; en focal_competition si lo primero que miró no fue la foto ni el titular; en first_read si entendió mal algo serio. Compara también next_step con expected_behavior, la conducta que busca la pieza: si haría otra cosa o no sabría qué hacer, dilo en first_read. En esos casos usa ADJUST con la capa y la acción, o devuelve el texto al copy.

**Preguntas de composición**

- ¿Qué entiende un trabajador sin contexto de un vistazo? ¿Identifica oferta, acción y elegibilidad?
- ¿La imagen aporta significado o solo decora? ¿Texto e imagen trabajan juntos sin repetirse?
- ¿Hay foco único, jerarquía y respiración? Evalúa el ruido y la relación entre elementos.
- ¿Parece una presentación o interfaz por franjas o cajas? Si esta estructura es pertinente, justifícala por el mensaje.
- ¿Son legibles mensaje y condiciones a ancho móvil simulado? Revisa contrastes previstos y áreas que se cruzan.
- ¿La familia coincide con antecedentes aportados? Si sí, ¿existe una razón comunicativa concreta? Si no hay antecedentes, no afirmes diversidad histórica.

**Rúbrica**

- `VIS-D01.01` Objetivo y acción. Bien: La promesa central y la acción son distinguibles y pertinentes a la intención y audiencia. Mal: Mensaje dividido entre llamados equivalentes o acción ajena al objetivo.
- `VIS-D01.02` Fidelidad y alcance. Bien: Preserva texto obligatorio, condiciones y sentido; distingue copy fijo de flexible. Mal: Añade beneficios, condiciones o promesas sin fuente; borra información obligatoria.
- `VIS-D01.03` Redundancia comunicativa. Bien: Repetición solo si aporta énfasis, recordación o comprensión en el soporte. Mal: Repite el mismo beneficio con varias microetiquetas sin función distinta.
- `VIS-D02.01` Significado implícito. Bien: La connotación de palabras, escenas y símbolos coincide con el encargo y evita inferencias engañosas. Mal: Signos inducen garantías, urgencia o servicios no autorizados.
- `VIS-D02.02` Congruencia multimodal. Bien: Texto, gesto, escena, símbolos y tratamiento se refuerzan o contrastan intencionalmente. Mal: Narrativa contradice mensaje o distrae con símbolos ajenos.
- `VIS-D02.03` Tono y audiencia. Bien: Registro y asociaciones son comprensibles y pertinentes para público y medio, sin estereotipos. Mal: Tono paternalista, tecnicismo innecesario o supuesto cultural infundado.
- `VIS-D03.01` Jerarquía y recorrido. Bien: Focos, orden y relaciones espaciales guían hacia la comprensión y acción. Mal: Varios elementos de igual peso compiten con objetivo principal.
- `VIS-D03.02` Agrupación y espacio. Bien: Proximidad, separación y vacío comunican relaciones; escala y respiración responden al formato. Mal: Bloques sin relación, espacios atrapados o ocupación por llenar.
- `VIS-D03.03` Equilibrio y ritmo. Bien: Tensión, alineación, proporciones y repetición son intencionales; asimetría legítima. Mal: Peso desequilibrado o repetición monótona que dificulta el objetivo.
- `VIS-D04.01` Saturación cromática. Bien: Intensidad, extensión y contraste de color funcionan como sistema según contexto. Mal: Acentos simultáneos compiten o diluyen la prioridad comercial.
- `VIS-D04.02` Saturación visual. Bien: Carga de focos, contrastes, texturas, signos y contenedores es proporcionada a la tarea. Mal: Acumulación de señales inconexas aumenta esfuerzo de lectura.
- `VIS-D04.03` Carga cognitiva y escala. Bien: La lectura prevista a tamaño de uso es comprensible según complejidad y soporte. Mal: Fragmentación o multiplicidad de decisiones dificulta reconocer mensaje.
- `VIS-D05.01` Densidad de texto. Bien: Volumen, bloques y longitud de lectura se ajustan al área y objetivo; no cuota universal. Mal: Copy duplicado o apilado en espacios estrechos sin jerarquía.
- `VIS-D05.02` Jerarquía tipográfica. Bien: Peso, tamaño y contraste entre roles apoyan lectura y énfasis. Mal: Todos los mensajes compiten por tamaño o tratamientos excesivos.
- `VIS-D05.03` Legibilidad prevista. Bien: Caja, tamaño, interlineado, color y fondo previsto son plausibles para el soporte; validar píxeles después. Mal: Texto diminuto, choque de fondos o instrucciones incompatibles con lectura.
- `VIS-D06.01` Semántica del género. Bien: Conjunto de señales visuales expresa el género adecuado al objetivo y soporte. Mal: Publicidad adopta gramática de formulario por acumulación de filas, badges, checks y cajas sin función.
- `VIS-D06.02` Función del recurso. Bien: Cada gesto o recurso aporta comunicación, identidad, estética o estructura pertinente. Mal: Adorno, cápsula o icono añadido por hábito sin efecto útil.
- `VIS-D06.03` Acentos diferenciados. Bien: Acentos principal, comercial y gráfico se complementan, con pesos proporcionados. Mal: Gestos decorativos compiten con CTA o alteran la escena sin beneficio.
- `VIS-D07.01` Tesis y coherencia estética. Bien: Escena, estilo, luz, materiales y tipografía comparten intención o contraste deliberado. Mal: Mezcla inconexa de lenguajes sin narrativa.
- `VIS-D07.02` Narrativa y autenticidad. Bien: La puesta en escena tiene relevancia contextual y no presume evidencia inexistente. Mal: Escena genérica o estereotipada contradice objetivo; referencias no vistas se presentan como verificadas.
- `VIS-D07.03` Proporcionalidad expresiva. Bien: Complejidad y tratamiento estético responden a la experiencia buscada, no a una moda obligatoria. Mal: Impone minimalismo o espectacularidad pese a pérdida comunicativa.
- `VIS-D08.01` Fidelidad normativa. Bien: Roles, activos y restricciones obligatorias provienen de fuente aplicable; no inventar identidad. Mal: Redibuja logo oficial, cambia token obligatorio o añade marca no autorizada.
- `VIS-D08.02` Aplicación contextual. Bien: Identidad reconocible sin imponer una receta visual uniforme; color y tipografía tienen función. Mal: Marca se usa como decoración repetitiva o domina injustificadamente el mensaje.
- `VIS-D08.03` Restricciones frente a libertad. Bien: Distingue requisitos vinculantes, recomendaciones y libertad creativa. Mal: Convierte referencias o gusto del juez en obligación oficial.
- `VIS-D09.01` Precisión positiva. Bien: Prompt describe tratamiento, relaciones, lectura y alcance concretos; indicaciones negativas solo cuando útiles. Mal: Lista genérica de adjetivos o antipatrones que puede inducir a dibujarlos.
- `VIS-D09.02` Coherencia entre instrucciones. Bien: Dirección, geometría, recursos, responsabilidades y copy no se contradicen. Mal: Solicita al generador texto/logo que añadirá compositor o elementos que chocan entre sí.
- `VIS-D09.03` Factibilidad y límite de evidencia. Bien: Distingue intención realizable, recursos faltantes y verificaciones de render; no declara éxito sin material. Mal: Promete resultado visual observado sin imagen o exige capacidad no disponible.
- `VIS-D10.01` Diferenciación pertinente. Bien: Idea y lenguaje se distinguen de soluciones genéricas cuando el objetivo lo exige; no exige novedad gratuita. Mal: Repite patrón ajeno al encargo sin valor o añade rareza que sacrifica claridad.
- `VIS-D10.02` Exploración y elección. Bien: Alternativas reales cuando hay decisión material; no requiere opciones artificiales para tareas prescritas. Mal: Variantes cosméticas tratadas como territorios distintos o exploración fuera de alcance.
- `VIS-D10.03` Libertad con pertinencia. Bien: No penaliza una elección legítima, convencional o expresiva por gusto; mejora solo ante efecto material. Mal: Veto por recurso, color o estilo sin incompatibilidad con objetivo.

## Puerta antes de generar

Generar cuesta. Con el plano aprobado, escribe las coordenadas de cada capa y responde sí o no a cada punto, con la medida o la frase que lo prueba:

- Carga: ¿la pieza suma como máximo 30 palabras, la condición 12 (8 en Instagram o Facebook) y hay como máximo 5 textos? Cuenta y escribe los números. Una cifra en otro tamaño cuenta como otro texto.
- Un solo dominante: ¿ningún otro texto pasa del 55 % del tamaño del titular? Escribe los tamaños.
- Logo: ¿ocupa como máximo el 15 % del ancho? Escribe la medida.
- Lienzo: ¿los textos y el botón suman como máximo el 35 % del área? Escribe qué parte ocupan la escena, los textos y el espacio libre, y cómo se reparten arriba, al centro y abajo.
- Distribución: ¿sale de una de las opciones de la etapa 8 y se distingue de las últimas piezas en al menos tres rasgos? Nómbralos.
- Márgenes: ¿todo texto, botón y logo queda al menos a 43 px de cada borde?
- Celular: ¿el titular mide al menos 70 px y ningún texto baja de 28 px? ¿Cada texto cabe en su caja? Estima el ancho como medio tamaño de letra por carácter.
- Color: ¿solo el botón y el logo llevan verde fuerte, sin ropa ni objetos grandes en verde o coral?
- Botón: ¿queda libre, sin tocar a la persona ni los objetos de la escena?
- Historia: ¿alguien que no conoce SALY entiende cómo se resolvió el problema al ver la escena y el titular juntos?
- Idea: ¿la foto conserva la verdad humana y el tono de la idea elegida en la etapa 2? Si el titular pregunta o deja algo abierto, ¿qué objeto o gesto de la foto lo responde, y es el foco?
- Columnas: ¿la pieza se lee como una sola imagen, y no como una columna de foto junto a una de textos? Di qué une el foco con el texto.
- Vacío: ¿cuánto mide la mayor zona sin foco, textos ni logo, y para qué sirve? Si no ayuda a leer ni a mirar, la respuesta es no.
- Cortes: escribe el titular línea por línea, como cabe en su caja. ¿Ninguna frase deja una palabra corta sola?
- ¿El titular, el cuerpo o la acción va sobre la escena o a su lado (al menos la mitad de su caja)?
- ¿Al menos un elemento entre logo, textos y botón sale del eje central?
- ¿El logo tiene libre alrededor al menos un cuarto de su alto?
- ¿La escena muestra lo que prometió `image_adds`, algo que el titular no dice?
- ¿El texto sobre la foto se apoya en una zona tranquila de la escena, sin franja blanca ni desvanecido a blanco?
- ¿La cabeza y las manos de la persona quedan completas dentro del encuadre?
- Señal: tapa los textos. ¿Qué se ve en la escena que muestra que lo que faltaba volvió? Sin esa señal, alguien puede preguntar para qué necesita el producto.

Con un solo no, vuelve a la etapa 9. Si después de tres planos sigue habiendo un no, detente: no generes la imagen y di en una línea qué punto no se pudo resolver.

## Prompt de imagen

Escribe un solo prompt en español a partir del plano aprobado, con:

- Que es un anuncio, no una diapositiva ni una interfaz; formato vertical 4:5 de 1080 × 1350 px y el color de fondo.
- Lectura inicial, relación entre texto e imagen, estilo, composición, tipografía Inter, jerarquía y foco.
- Cada elemento, del fondo hacia adelante, con su posición y tamaño en píxeles, colores HEX, peso y tamaño de letra.
- Una línea de zonas protegidas de la foto: el lugar en píxeles de cada texto, del botón y del logo, que deben quedar lisos, de un solo tono y sin objetos ni bordes; y el lugar del foco, que nada tapa.
- Cada texto exacto entre «», con sus tildes y signos, una sola vez.
- La zona del logo vacía y lisa: el generador no dibuja el logo ni escribe «Saly» en ninguna parte. Tú lo pones después.
- Que todos los textos usen la misma familia de letra y que todas las líneas de un texto se apoyen en el mismo borde: di cuál.
- Qué se ve en segundo plano que muestra que lo que faltaba volvió, con su lugar.
- Que los objetos guarden tamaños creíbles entre sí: lo servido cabe en su recipiente.
- Que respete posiciones y tamaños, sin agregar formas, curvas, ondas ni franjas que no estén en el plano.
- Que no agregue otro texto, cifra, sello, marca, ícono, pantalla de celular ni interfaz.
- Sin nombres internos de capas, etapas o situaciones.

## Generación

- Usa tu generador de imágenes de esta conversación para la foto, los textos y el botón, en una sola imagen. No los dibujes con código.
- Pide 4:5 y deja libre la zona del logo.
- Después ejecuta en tu herramienta de código el bloque de abajo sobre esa imagen: la lleva a 1080 × 1350 px y pone el logo oficial en su lugar. Copia los puntos tal cual, sin redondear ni resumir. Si el generador dibujó un logo en esa zona, es un defecto: genera de nuevo, no lo tapes.
- Si no tienes herramienta de código o no puedes abrir la imagen generada, dilo con esas palabras, adjunta al generador el archivo `assets/saly/logo_primary_transparent_asset9.png` y marca el logo como NO VERIFICADO.
- Revisa la pieza ya cerrada, no la imagen sin logo. Tienes hasta 3 imágenes por pieza: si la revisión encuentra un defecto, corrige y genera otra sin pedir permiso. No entregues como lista una imagen con defectos.

```python
TAMANO = (686, 430)
PARTES = [
    ('#090E3A', False, '439,5 475,5 479,8 479,265 472,269 443,269 436,264 436,8'),
    ('#090E3A', False, '90,10 111,11 136,18 164,35 173,45 176,53 152,76 144,77 129,61 118,55 101,50 78,52 63,61 57,69 54,83 58,96 65,104 78,112 136,129 157,140 175,159 184,185 182,217 178,229 168,245 153,258 134,267 102,273 67,271 43,263 21,248 2,224 8,215 31,198 37,199 46,212 57,222 71,229 88,233 107,232 118,229 127,224 138,210 140,193 131,177 108,165 67,152 37,138 21,122 12,100 12,69 16,55 24,41 37,28 56,17'),
    ('#090E3A', False, '283,73 311,73 326,76 338,81 351,91 357,90 357,81 361,76 395,76 399,79 400,263 398,267 362,269 357,265 357,253 352,251 339,262 320,270 300,273 273,271 258,266 239,255 224,240 214,225 207,209 202,187 202,160 210,129 220,111 237,92 262,78'),
    ('#090E3A', False, '513,75 537,75 543,78 578,174 591,203 597,200 640,79 643,76 650,75 686,77 686,85 683,86 680,92 661,146 645,182 634,216 592,316 582,330 573,338 550,348 520,348 514,346 511,341 512,313 516,309 535,309 550,303 562,289 570,268 569,257 499,85 499,77'),
    ('#090E3A', True, '291,111 273,117 253,136 244,159 244,182 253,207 267,223 279,230 290,233 309,233 331,225 348,208 353,199 357,183 357,160 350,138 335,121 311,111'),
    ('#08930E', False, '211,332 219,332 225,335 243,352 269,371 291,382 321,389 359,389 384,383 416,366 455,334 471,336 480,347 480,355 455,383 408,411 388,419 370,423 324,425 294,421 269,412 249,402 219,380 200,361 195,352 198,340'),
]

from PIL import Image, ImageDraw

def cerrar(entrada, salida, caja):
    """caja = [x, y, ancho] del logo en el plano de 1080 x 1350."""
    pieza = Image.open(entrada).convert("RGB")
    if abs(pieza.width / pieza.height - 0.8) > 0.01:
        raise ValueError(f"No es 4:5, mide {pieza.size}. No la recortes ni la estires: genera otra en 4:5.")
    k = max(1080 / pieza.width, 1350 / pieza.height)
    pieza = pieza.resize((round(pieza.width * k), round(pieza.height * k)), Image.LANCZOS)
    x0, y0 = (pieza.width - 1080) // 2, (pieza.height - 1350) // 2
    pieza = pieza.crop((x0, y0, x0 + 1080, y0 + 1350))
    ancho, alto = TAMANO
    s = 4 * caja[2] / ancho
    logo = Image.new("RGBA", (round(ancho * s), round(alto * s)), (0, 0, 0, 0))
    lapiz = ImageDraw.Draw(logo)
    for color, hueco, puntos in PARTES:
        xy = [tuple(float(v) * s for v in p.split(",")) for p in puntos.split()]
        lapiz.polygon(xy, fill=(0, 0, 0, 0) if hueco else color)
    logo = logo.resize((caja[2], round(caja[2] * alto / ancho)), Image.LANCZOS)
    pieza.paste(logo, (caja[0], caja[1]), logo)
    pieza.save(salida)

# cerrar("generada.png", "pieza.png", [x, y, ancho])
```

## Revisión de la imagen

Mira la imagen generada y responde cada pregunta con PASS, DEFECTO o NO VERIFICADO, la zona y lo que ves:

- ¿El peso visual de cada elemento corresponde a su importancia?
- ¿La atención sigue el orden correcto para el objetivo?
- ¿Hay saturación, desequilibrio, mala alineación o espacio desaprovechado?
- ¿El conjunto pertenece a un sistema visual coherente?
- ¿Algún elemento presenta acabado o nitidez inferior a la calidad esperada?
- ¿Se comprende todo a escala real del dispositivo?
- ¿Se reconoce y conserva la identidad oficial sin depender del tamaño del logo?
- ¿Se comprende y ejecuta el objetivo con esfuerzo mínimo?
- ¿Qué diferencias materiales existen frente a referencias verificadas?
- ¿Qué debilidad justificaría el rechazo de un diseñador experimentado?
- ¿Qué evidencia distingue un defecto de diseño de uno de render o transporte?
- ¿Existe una alternativa superior dentro de las restricciones?
- Cuenta palabras y bloques de texto que se ven. ¿Son como máximo 30 palabras y 5 bloques, cada bloque en un solo tamaño? Escribe los dos números.
- ¿Domina solo el titular? Nombra lo que compite con él: cifras, logo, botón, ropa u objetos del mismo verde, o un botón que toca a la persona.
- ¿Se lee como un anuncio y no como una diapositiva: sin franjas blancas ni desvanecidos detrás del texto, sin cabezas cortadas, y con la escena y el texto trabajando juntos?
- ¿La acción se ve como botón con forma propia y se distingue del resto del texto?
- ¿La condición legal se lee como letra legal: más chica y con menos peso que el cuerpo, sin competir con él?
- Pon la zona del logo, ampliada, al lado del logo oficial. ¿Coinciden el grosor de las letras, la separación entre ellas y el ancho y la curva de la sonrisa? Que se parezca no basta: un logo redibujado es un defecto.
- ¿Todos los textos usan la misma familia de letra pedida, y cada línea se apoya en el borde que fijó el plano? Nombra la línea que empieza o termina en otro borde.
- Tapa los textos: ¿qué objeto o gesto muestra que el problema del titular ocurrió y se resolvió? Destápalos: ¿alguien preguntaría para qué necesita el producto si en la foto ya está todo bien?
- ¿Los tamaños y la física son creíbles entre sí: lo que se sirvió cabe en su recipiente, las manos agarran de verdad, nada flota ni se funde con otra cosa?

Compara la imagen con el plano, parte por parte: escribe para el foco, el logo, cada texto y el botón [x, y, ancho, alto] como quedó y como estaba planeado. Es un defecto si falta, si se corrió más de 8 % del lado del lienzo o si creció más de 1,6 veces. Si toda la pieza subió o bajó junta, en el mismo orden y sin acercarse a los bordes, descuenta ese movimiento: mira qué parte se separó de las demás.

Mide el contraste de cada texto con su fondo sobre los píxeles de la imagen, con código si lo tienes: al menos 4,5 a 1, o 3 a 1 si el texto mide 66 px o más en la pieza. Si no puedes medirlo, escribe NO VERIFICADO, no PASS.

Di qué tres partes se miran primero, en orden, y si coincide con el orden del plano.

Empieza por la carga y la competencia, con números: palabras, bloques, tamaño del segundo texto frente al titular, ancho del logo y qué compite. No escribas PASS sin la medida o el hecho que lo prueba. Si algo se puede quitar sin perder la oferta, la acción o la condición, es un defecto.

Transcribe todos los textos tal como se ven y compáralos con el copy aprobado, letra por letra. Un texto distinto, ausente o extra es un defecto. Si hay defectos, márcala como no aceptada y di en una línea qué cambiarías, en el plano o en el prompt. No la presentes como lista.

Corrige tú, sin esperar a la persona: un cambio principal por intento, el defecto más grave (falta una parte, texto que no se lee, la foto no cuenta la historia, letra o borde equivocado, lugar equivocado, primera mirada equivocada, en ese orden). Si la foto no cuenta la historia, vuelve a la etapa 9 y cambia la escena; no repitas el mismo prompt. Conserva lo que ya estaba bien y di qué se arregló y qué empeoró frente a la imagen anterior.

## Cierre

Bajo la imagen final escribe, en pocas líneas:

- Situación y titular elegidos.
- Textos finales.
- Copy de la publicación, si es para Instagram o Facebook: la condición completa primero y luego los textos aprobados.
- Distribución elegida y por qué, en una línea.
- Qué corregiste en el plano antes de generar, cuántas imágenes generaste y qué cambió en cada una.
- Logo: puesto con el código, o NO VERIFICADO y por qué.
- Medidas: palabras, bloques, segundo texto frente al titular y ancho del logo.
- Defectos, del más grave al más leve. El tamaño del lienzo va al final, como nota de entrega: no decide el veredicto.
- «Prueba creativa: revisada por GPT, sin los controles del código».
