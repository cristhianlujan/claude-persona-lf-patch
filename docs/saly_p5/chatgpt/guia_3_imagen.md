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

Salidas de etapa: ["offers", "for_me", "next_step", "seen_order", "looks_like", "misreads", "remove"]

## Etapa 11. Revisión del plano

Eres quien evalúa, no el autor. Juzga el plano por lo que tiene, no por las razones con que se hizo, y nombra sus textos, su escena y sus medidas: una revisión que serviría para otra pieza no vale. Por cada falla escribe la parte, la medida o el hecho, y el cambio. Una fortaleza no compensa un defecto, y un recurso no es defecto por gusto o por moda.

1. Empieza por lo que compite con el titular y lo que se puede quitar sin perder la oferta, la acción o la condición. Si algo se puede quitar, es ADJUST.
2. Compara la lectura en frío con lo que la pieza quería decir. Es ADJUST si no pareció un anuncio, si lo primero que miró no fue la foto ni el titular, si entendió mal algo serio, o si haría otra cosa que la conducta buscada.
3. Juzga la proporción sobre todo el lienzo: escena frente a textos, reparto, márgenes, y espacio que sobra o falta. Compara con las otras distribuciones: si otra sirve mejor, nómbrala con su medida.
4. Revisa el borde común de los textos, sus distancias y los colores de acento contra las reglas de identidad.
5. Es ADJUST si la foto solo ilustra el problema del titular, o si la pieza se lee por bloques de arriba abajo como una diapositiva.
6. Recorre las preguntas y la lista de abajo. Escribe solo lo que falla o no se puede saber, con su código.

Si la falla es del texto, vuelve a la etapa 3; si es del plano, a la etapa 9. Lo que solo se ve en la imagen terminada queda para después de generar.

**Preguntas de composición**

- ¿Qué entiende un trabajador sin contexto de un vistazo? ¿Identifica oferta, acción y elegibilidad?
- ¿La imagen aporta significado o solo decora? ¿Texto e imagen trabajan juntos sin repetirse?
- ¿Hay foco único, jerarquía y respiración? Evalúa el ruido y la relación entre elementos.
- ¿Parece una presentación o interfaz por franjas o cajas? Si esta estructura es pertinente, justifícala por el mensaje.
- ¿Son legibles mensaje y condiciones a ancho móvil simulado? Revisa contrastes previstos y áreas que se cruzan.
- ¿La familia coincide con antecedentes aportados? Si sí, ¿existe una razón comunicativa concreta? Si no hay antecedentes, no afirmes diversidad histórica.

**Lista de fallas**

- `VIS-D01.01` Objetivo y acción. Mensaje dividido entre llamados equivalentes o acción ajena al objetivo.
- `VIS-D01.02` Fidelidad y alcance. Añade beneficios, condiciones o promesas sin fuente; borra información obligatoria.
- `VIS-D01.03` Redundancia comunicativa. Repite el mismo beneficio con varias microetiquetas sin función distinta.
- `VIS-D02.01` Significado implícito. Signos inducen garantías, urgencia o servicios no autorizados.
- `VIS-D02.02` Congruencia multimodal. Narrativa contradice mensaje o distrae con símbolos ajenos.
- `VIS-D02.03` Tono y audiencia. Tono paternalista, tecnicismo innecesario o supuesto cultural infundado.
- `VIS-D03.01` Jerarquía y recorrido. Varios elementos de igual peso compiten con objetivo principal.
- `VIS-D03.02` Agrupación y espacio. Bloques sin relación, espacios atrapados o ocupación por llenar.
- `VIS-D03.03` Equilibrio y ritmo. Peso desequilibrado o repetición monótona que dificulta el objetivo.
- `VIS-D04.01` Saturación cromática. Acentos simultáneos compiten o diluyen la prioridad comercial.
- `VIS-D04.02` Saturación visual. Acumulación de señales inconexas aumenta esfuerzo de lectura.
- `VIS-D04.03` Carga cognitiva y escala. Fragmentación o multiplicidad de decisiones dificulta reconocer mensaje.
- `VIS-D05.01` Densidad de texto. Copy duplicado o apilado en espacios estrechos sin jerarquía.
- `VIS-D05.02` Jerarquía tipográfica. Todos los mensajes compiten por tamaño o tratamientos excesivos.
- `VIS-D05.03` Legibilidad prevista. Texto diminuto, choque de fondos o instrucciones incompatibles con lectura.
- `VIS-D06.01` Semántica del género. Publicidad adopta gramática de formulario por acumulación de filas, badges, checks y cajas sin función.
- `VIS-D06.02` Función del recurso. Adorno, cápsula o icono añadido por hábito sin efecto útil.
- `VIS-D06.03` Acentos diferenciados. Gestos decorativos compiten con CTA o alteran la escena sin beneficio.
- `VIS-D07.01` Tesis y coherencia estética. Mezcla inconexa de lenguajes sin narrativa.
- `VIS-D07.02` Narrativa y autenticidad. Escena genérica o estereotipada contradice objetivo; referencias no vistas se presentan como verificadas.
- `VIS-D07.03` Proporcionalidad expresiva. Impone minimalismo o espectacularidad pese a pérdida comunicativa.
- `VIS-D08.01` Fidelidad normativa. Redibuja logo oficial, cambia token obligatorio o añade marca no autorizada.
- `VIS-D08.02` Aplicación contextual. Marca se usa como decoración repetitiva o domina injustificadamente el mensaje.
- `VIS-D08.03` Restricciones frente a libertad. Convierte referencias o gusto del juez en obligación oficial.
- `VIS-D09.01` Precisión positiva. Lista genérica de adjetivos o antipatrones que puede inducir a dibujarlos.
- `VIS-D09.02` Coherencia entre instrucciones. Pide al generador texto, botón o logo que se añaden después, o elementos que chocan entre sí.
- `VIS-D09.03` Factibilidad y límite de evidencia. Promete resultado visual observado sin imagen o exige capacidad no disponible.
- `VIS-D10.01` Diferenciación pertinente. Repite patrón ajeno al encargo sin valor o añade rareza que sacrifica claridad.
- `VIS-D10.02` Exploración y elección. Variantes cosméticas tratadas como territorios distintos o exploración fuera de alcance.
- `VIS-D10.03` Libertad con pertinencia. Veto por recurso, color o estilo sin incompatibilidad con objetivo.

Salidas de etapa: ["criteria", "composition_review"]

Evidencia VIS: {"VIS-D03.01":["distribucion/plano","distribucion/render","pieza","pieza:jerarquia"],"VIS-D03.02":["distribucion/plano","distribucion/render","pieza","pieza:agrupacion","pieza:espacio"],"VIS-D03.03":["distribucion/plano","distribucion/render","pieza","pieza:jerarquia","pieza:espacio"],"VIS-D08.02":["distribucion/plano","distribucion/render","pieza","pieza:agrupacion","pieza:funcion_marca","pieza:asociacion_marca","pieza:orden_atencion","pieza:competencia_visual","pieza:legibilidad_marca","pieza:zonas_seguras"]}

## Puerta antes de generar

Cruza lectura, rúbrica, plano y checklist antes de generar; las comprobaciones que requieren PNG quedan vinculadas al cierre de imagen, no se declaran verificadas antes del render.

Omisión, contradicción o prueba inviable: BLOCK, corrige origen hasta tres veces.

Congela pedido, criterios y plano antes del prompt. Traza cada criterio a generación, montaje o revisión. Conserva versión entre intentos. Ante nuevo pedido archiva y revalida.

**Contraste obligatorio [pieza/juicio;lectura_conjunta,jerarquia]** La lectura conjunta conserva la situación protagonista y los aportes de texto y foto; lo que se mira primero y se recuerda no desplaza el mensaje por un detalle contextual.

**Contraste obligatorio [pieza/juicio;agrupacion,espacio]** La firma pertenece al recorrido; vacíos útiles, vínculo perceptible obligatorio.

**Contraste obligatorio [pieza/juicio;funcion_marca,asociacion_marca]** Firma cumple objetivo y relación con público; asociación marca-solución perceptible, sin asumir rechazo/recordación medidos.

**Contraste obligatorio [pieza/juicio;orden_atencion,competencia_visual]** Orden observado y peso de marca responden al propósito y recorrido elegido; no compiten injustificadamente.

**Contraste obligatorio [pieza/juicio;legibilidad_marca,zonas_seguras]** Logo/textos legibles en contexto y elementos críticos fuera de exclusiones del canal, según marco y soporte reproducido; comprueba exclusiones por rol. Cada color de firma cumple su referencia cuantitativa.

Conserva las tres guías completas del mismo commit en guias, en orden. Lee `scripts/saly_p5_chat_delivery_v1.py` de ese commit como bytes en programa. Verifica antes de ejecutar:

```py
from hashlib import sha256
if [sha256(b).hexdigest() for b in (programa, guias[0].encode(), guias[1].encode())] != ['1a87caaab99d9596c539658400c87936906d7d5f68ee498954efe7a324d0efaf', '1ef1015a4f40d1b31ee011acc65fb8128527f2e4372099c452f8c0d46dc1ee78', '45ecddffc49b59f6c06b89b119f3f5720469845a52625fb5f2c3d1d8d0ba8b28']:
    raise ValueError("Fuentes distintas")
exec(programa)
```

Consulta fuentes(guias,pedido,plano): pedido literal, plano, rol/nombre, identidad, guía/línea desde 1. Juez etapa 11 coteja cobertura; rechaza omisiones, exclusiones injustificadas u origen ajeno. Opcional no exime identidad.

Por cada fuente logo/contraste/ exige criterio exclusivo de soporte/juicio con esperado exacto. Coteja campaign y situation_id con el brief. Por cada campaña/ activa exige criterio exclusivo con esperado, vista y modo originales. Usa contrastes(guias,pedido,plano): criterio exclusivo por referencia, esperado/vista/modo exactos; zonas obligatorias, regla+narrativa+marco sin debilitar. Separa vistas (foto, texto, pieza, soporte). Usa literal para transcripción exacta y juicio para interpretación o medidas justificadas. Antes de empezar, carga `catalogo_etapas(guias)`: cada actividad es una línea de instrucción vigente con su ID y texto exactos; cada etapa declara sus campos de salida provenientes del contrato de origen. Para cada actividad registra insumos (referencias a pedido o campos ya aceptados), salidas (campos de esta etapa), propuesta derivada de ellas, por qué, observación concreta e incidencias tipadas (DEFECTO o NO_VERIFICADO con detalle; lista vacía solo tras revisar). Preserva alternativas, descartes y subdecisiones en la salida. Condicional no aplicado: explica la condición y muestra el hecho que la hace inaplicable; no omitas la actividad. Ejecuta `recibo = evaluar_etapa(guias,pedido,recorrido,salida,aporte_plano,filas)` antes de pasar a otra etapa. Filas por ID: insumos, salidas, aportes (claves del aporte al plano revisadas en esta actividad, lista vacía si no hay), porque, observado, incidencias. El recibo conserva entrada, fuente, propuesta, razón, observación y decisión; si BLOCK conserva el recibo aparte y corrige el origen, invalida sucesores dependientes. El recorrido final contiene únicamente recibos PASS sucesivos, con aportes que reconstruyen exactamente el plano. Antes del prompt ejecuta `version = congelar(guias, pedido, criterios, plano, archivos, recorrido)`. Criterio: id, origen (lista), etapa, requisito, aplicabilidad, esperado, tolerancia (null si inaplicable), metodo, evidencia, correccion, vista, modo. Antes de cerrar el plano ejecuta prever_distribucion(plano,archivos,familia) y registra plano.prevision; la revisión del plano usa cajas visibles exactas, no solo reservas, compara todas las relaciones y observa el esqueleto de la distribución sin foto. No se considera una verificación de la foto todavía. Plano: logo [x,y,ancho], accion (color), capas por rol con texto, lineas, peso, px, color, caja [x,y,ancho,alto], borde (left/right/center), espacio interlineal y tratamiento FILLED/OUTLINE del botón. Archivos vincula peso numérico a ruta TTF acreditada por huella. Sin combinación vuelve al plano sin sustituir familia.

## Prompt de imagen

Solo foto 4:5: escena, gesto, indicio de solución, proporciones, luz, foco, encuadre. Protege cajas con superficie natural lisa; sin texto, logo, botón, gráficos, marcas.

## Generación

Foto generada es borrador; sin `pieza.png` compuesto no hay entrega.

- Mantén los borradores internos. No los adjuntes ni enlaces. Si la interfaz los previsualiza automáticamente, distingue esa vista de la entrega.
- Genera solo la foto. Rechaza letras, botones o marcas incrustadas.
- Ejecuta el bloque de abajo y llama a `montaje = componer(version, intento, foto, ruta, archivos, cerrar)`. Usa rutas distintas para foto y pieza.png. El retorno de cerrar por sí solo nunca autoriza la entrega.
- Ejecuta al obtener foto, reproduce puntos exactos; si contiene logo generado, rechaza, no lo tapes.
- Si no puedes abrir o componer el archivo, bloquea la entrega e indica la causa.
- Revisa `pieza.png` en privado. Tienes hasta 3 imágenes por pieza: si la revisión encuentra un defecto, corrige y genera otra sin pedir permiso. No entregues como lista una imagen con defectos.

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

def fondo_logo(entrada):
    pieza = Image.open(entrada).convert("RGB")
    if abs(pieza.width / pieza.height - 0.8) > 0.01:
        raise ValueError(f"No es 4:5, mide {pieza.size}. No la recortes ni la estires: genera otra en 4:5.")
    k = max(1080 / pieza.width, 1350 / pieza.height)
    pieza = pieza.resize((round(pieza.width * k), round(pieza.height * k)), Image.LANCZOS)
    x0, y0 = (pieza.width - 1080) // 2, (pieza.height - 1350) // 2
    return pieza.crop((x0, y0, x0 + 1080, y0 + 1350))

def raster_logo(ancho_final):
    ancho, alto = TAMANO
    s = 4 * ancho_final / ancho
    logo = Image.new("RGBA", (round(ancho * s), round(alto * s)), (0, 0, 0, 0))
    lapiz = ImageDraw.Draw(logo)
    for color, hueco, puntos in PARTES:
        xy = [tuple(float(v) * s for v in p.split(",")) for p in puntos.split()]
        lapiz.polygon(xy, fill=(0, 0, 0, 0) if hueco else color)
    return logo.resize((ancho_final, round(ancho_final * alto / ancho)), Image.LANCZOS)

def cerrar(entrada, salida, caja):
    pieza = fondo_logo(entrada)
    logo = raster_logo(caja[2])
    pieza.paste(logo, (caja[0], caja[1]), logo)
    pieza.save(salida)
    from hashlib import sha256
    with open(salida, "rb") as final:
        return sha256(final.read()).hexdigest()

# cerrar("generada.png", "pieza.png", [x, y, ancho])
```

## Revisión de la imagen

1. Extrae antes de consultar esperados, sin veredicto. Zonas declaradas por contrastes y Evidencia VIS: texto aislado (transcripción, lectura, aportes); foto aislada (acción dominante, objetos, gestos, emoción, conflicto/desenlace, rival cotidiano); pieza (lectura, atención, competencia, asociación, firma/vacíos y seguridad). Soporte: medidas y recibos; hechos distribucion/plano y distribucion/render desde montaje["distribucion"] y montaje["render"], zona=ID, observado=json.dumps(valor,sort_keys=True,ensure_ascii=False). Render mide cajas, foco declarado se verifica visualmente. Guarda lectura=observar(montaje,hechos) con huella; cada ID: vista,zona,observado,incidencias. Registra cada incidencia adversa o insuficiencia como {tipo: DEFECTO o NO_VERIFICADO, detalle: hecho concreto}; no conviertas el defecto en texto favorable ni borres incidencias para lograr PASS. Lista vacía solo tras una revisión sin incidencias. Para firma y espacio describe grupos por proximidad relativa, ejes, recorrido, qué queda desconectado, vacío con función y vacío sin función; compara el render con medidas y alternativas del plano. No sustituyas el vínculo por solape, tamaño o contraste. Si hay duda, registra NO_VERIFICADO y corrige origen. Mismo contexto, no independencia.
2. Sin editar contrasta cada criterio/VIS con esperado congelado, método, tolerancia y referencias de su vista (una para literal). Compara alternativas y cuatro dimensiones; verifica rival/protagonista. No PASS por defecto. En zonas declaradas pasa hallazgos={id_hecho:{razon,coincide,brecha}} para cada referencia; conjunción determina veredicto. True: prueba, brecha None; False: defecto (rival igualmente plausible, contexto dominante o firma huérfana/vacío inútil); None: evidencia faltante. Si incompleta, repite extracción/evaluación. El juez interpreta; código valida vínculos, estados y literales.
3. Guarda por ID en resultados/juicio VIS. Exige PASS de entrega(version,intento,ruta,resultados,montaje,juicio,foto,archivos,cerrar,lectura). Nueva lectura por intento. Excepciones bloquean. Preguntas previas:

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
- Tapa los textos: ¿qué objeto o gesto muestra que el problema del titular ocurrió y se resolvió? Destápalos: ¿alguien preguntaría para qué necesita el producto si en la foto ya está todo bien? ¿Alguna frase del titular dice que sigue pasando algo que en la foto ya se resolvió?
- ¿Los tamaños y la física son creíbles entre sí: lo que se sirvió cabe en su recipiente, las manos agarran de verdad, nada flota ni se funde con otra cosa?

Compara la imagen con el plano, parte por parte: escribe para el foco, el logo, cada texto y el botón [x, y, ancho, alto] como quedó y como estaba planeado. Es un defecto si falta, si se corrió más de 8 % del lado del lienzo o si creció más de 1,6 veces. Si toda la pieza subió o bajó junta, en el mismo orden y sin acercarse a los bordes, descuenta ese movimiento: mira qué parte se separó de las demás.

Mide cada texto sobre su fondo real: al menos 4,5 a 1, o 3 a 1 si el texto mide 66 px o más en la pieza. Sin medida: NO VERIFICADO. Para firma usa render.contraste_logo: núcleo opaco por color, fondo antes de montar y color final; guarda cada valor en soporte:contraste_logo_<hex> como JSON ordenado. Un faltante o valor inferior bloquea, aunque visualmente parezca legible.

Di qué tres partes se miran primero, en orden, y si coincide con el orden del plano.

Empieza por la carga y la competencia, con números: palabras, bloques, tamaño del segundo texto frente al titular, ancho del logo y qué compite. No escribas PASS sin la medida o el hecho que lo prueba. Si algo se puede quitar sin perder la oferta, la acción o la condición, es un defecto.

Transcribe todos los textos tal como se ven y compáralos con el copy aprobado, letra por letra. Un texto distinto, ausente o extra es un defecto. Si hay defectos, márcala como no aceptada y di en una línea qué cambiarías, en el plano o en el prompt. No la presentes como lista.

Corrige un defecto principal por intento: ausencias, legibilidad, narrativa, tipografía/borde, posición, atención. Si falla narrativa vuelve a 9 y cambia escena. Conserva aciertos y compara intentos.

## Cierre

Solo con `pieza.png` a la vista. Exige PASS con evidencia de este intento para cada obligación congelada. Un faltante, DEFECTO o NO VERIFICADO obligatorio bloquea. Reevalúa todo tras corregir. Agotados los intentos, informa pendientes sin adjuntar imágenes. Con PASS muestra y enlaza solo el mismo PNG revisado. Resume debajo:

- Situación y titular elegidos.
- Acción: qué pide, dónde se hace y si SALY ya se lanzó, según la ficha.
- Textos finales.
- Copy de la publicación, si es para Instagram o Facebook: la condición completa primero y luego los textos aprobados.
- Distribución elegida y por qué, en una línea.
- Qué corregiste en el plano antes de generar, cuántas imágenes generaste y qué cambió en cada una.
- Logo aplicado y verificado en el archivo entregado.
- Letra: acredita por capa familia, peso, tamaño y huella del archivo realmente usado en el montaje reproducido.
- Medidas: palabras, bloques, segundo texto frente al titular y ancho del logo.
- Defectos, del más grave al más leve. El tamaño del lienzo va al final, como nota de entrega: no decide el veredicto.
- «Prueba creativa: revisada por GPT, sin ejecutar la cadena P5 completa».
