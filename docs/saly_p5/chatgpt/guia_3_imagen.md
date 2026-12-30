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

**Salida:** consulta los campos del contrato de esta etapa.

Usa solo pieza_prevista, con textos, cajas visibles, tamaños y escena visible prevista. Ejecuta el contrato de lectura en frío original; foto es la clave del foco del lector. Distingue lectura anticipada de imagen comprobada. No uses decisiones, racionales ni autocrítica como evidencia. Aquí todo ocurre en la misma conversación, así que esta lectura no es de otra persona: dilo en el cierre. Escríbela antes de revisar y no la cambies después.

Contrato de etapa: COLD_READ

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

Contrato de etapa: SPECIALIZED_REVIEW

Evidencia VIS: {"VIS-D03.01":["distribucion/plano","distribucion/render","pieza","pieza:jerarquia"],"VIS-D03.02":["distribucion/plano","distribucion/render","pieza","pieza:agrupacion","pieza:espacio","pieza:analisis_perceptivo"],"VIS-D03.03":["distribucion/plano","distribucion/render","pieza","pieza:jerarquia","pieza:espacio"],"VIS-D08.02":["distribucion/plano","distribucion/render","pieza","pieza:agrupacion","pieza:analisis_perceptivo","pieza:funcion_marca","pieza:asociacion_marca","pieza:orden_atencion","pieza:competencia_visual","pieza:legibilidad_marca","pieza:zonas_seguras"]}

## Puerta antes de generar

Cruza lectura, rúbrica, plano y checklist antes de generar; composition_review contiene veredicto PASS, fallas [], lectura idéntica a etapa 10 y medidas idénticas a prevision.medidas y analisis idéntico a analisis_visible; las comprobaciones que requieren PNG quedan vinculadas al cierre de imagen, no se declaran verificadas antes del render.

Omisión, contradicción o prueba inviable: BLOCK, corrige origen hasta tres veces.

Congela pedido, criterios y plano antes del prompt. Traza cada criterio a generación, montaje o revisión. Conserva versión entre intentos. Ante nuevo pedido archiva y revalida.

**Contraste obligatorio [pieza/juicio;lectura_conjunta,jerarquia]** La lectura conjunta conserva la situación protagonista y los aportes de texto y foto; lo que se mira primero y se recuerda no desplaza el mensaje por un detalle contextual.

**Contraste obligatorio [pieza/juicio;agrupacion,espacio,analisis_perceptivo]** La firma pertenece al recorrido; vacíos útiles, vínculo perceptible obligatorio.

**Contraste obligatorio [pieza/juicio;funcion_marca,asociacion_marca]** Firma cumple objetivo y relación con público; asociación marca-solución perceptible, sin asumir rechazo/recordación medidos.

**Contraste obligatorio [pieza/juicio;orden_atencion,competencia_visual]** Orden observado y peso de marca responden al propósito y recorrido elegido; no compiten injustificadamente.

**Contraste obligatorio [pieza/juicio;legibilidad_marca,zonas_seguras]** Logo/textos legibles en contexto y elementos críticos fuera de exclusiones del canal, según marco y soporte reproducido; comprueba exclusiones por rol. Cada color de firma cumple su referencia cuantitativa.

Conserva las tres guías completas del mismo commit en guias, en orden. Lee `scripts/saly_p5_chat_delivery_v1.py` de ese commit como bytes en programa y `scripts/saly_p5_chat_contract_v1.json` como bytes en capacidades. El segundo archivo transporta contratos y funciones originales de código, no instrucciones creativas nuevas. Verifica antes de ejecutar:

```py
from hashlib import sha256
if [sha256(b).hexdigest() for b in (programa, guias[0].encode(), guias[1].encode(), capacidades)] != ['1267ae48c470d2fa7f08d7bd660dbbdd65e7bd6ca713a5a60c9c3ed044308e0a', '82883c6aee5164c7fc8150305a4efab547717efe375e2620a35bf1a675066331', 'db1479aae973bf3282ce8c3f69263aaa8014235073d1a05f76b08998e0d112de', '2aaff1f0cca1afdcd18c00558cacf9b4e370c417a39b9cf4acc980272d7b9dc7']:
    raise ValueError("Fuentes distintas")
exec(programa)
```

Fuente: `fuentes(guias,pedido,plano)`. Hereda obligatoriedad del pedido, roles adoptados, identidad, campaña y guía/línea. Coteja campaign/situation_id con brief. Criterios exclusivos por fuente logo/contraste/, campaña/ activa y cada `contrastes(...)`: esperado/vista/modo/zonas exactos, sin debilitar.

Carga `catalogo_etapas(guias)`. Por actividad registra insumos, salidas, aportes, porque, observado, evidencia [{tipo: entrada/salida/aporte,ruta:[clave,...],valor}] vinculada a entrada y salida, incidencias tipadas (DEFECTO/NO_VERIFICADO con detalle), contraste={estado: VERIFICADO/DEFECTO/NO_VERIFICADO/DIFERIDO, prueba, rival, brecha}. VERIFICADO exige prueba que discrimina el rival; lista vacía no prueba PASS. DIFERIDO exige prueba pendiente y criterio obligatorio con origen exacto (o VIS de cierre); no es PASS de actividad. Justifica condiciones inaplicables con hecho. Conserva alternativas y descartes.

Ejecuta `evaluar_etapa(guias,pedido,recorrido,salida,aporte_plano,filas)` antes de avanzar. Filas por ID, insumos/salidas/aportes son listas de claves aceptadas. BLOCK: conserva intento, corrige origen, invalida sucesores. Recorrido final: once recibos PASS sucesivos; sus aportes reconstruyen el plano. `congelar(guias,pedido,criterios,plano,archivos,recorrido)` antes del prompt; criterios idénticos a etapa 11. Criterio: id, origen (lista), etapa, requisito, aplicabilidad, esperado, tolerancia (null si inaplicable), metodo, evidencia, correccion, vista, modo. Literal = transcripción exacta; juicio = interpretación/medidas justificadas.

Plano: escena_caja [x,y,ancho,alto] de la opción elegida, fondo_escena si es parcial (rol autorizado), logo [x,y,ancho], accion (color), capas por rol con texto, lineas, peso, px, color, caja [x,y,ancho,alto], borde left/right/center, espacio interlineal, tratamiento FILLED/OUTLINE. Archivos vincula peso a TTF oficial por huella. `prevision=prever_distribucion(plano,archivos,familia)`: cajas visibles exactas y esqueleto sin foto; no verifica foto. Sin fuente tipográfica acreditada: BLOCK.

## Prompt de imagen

Solo foto 4:5: escena, gesto, indicio de solución, proporciones, luz, foco, encuadre. Conserva las coordenadas del foco en el lienzo; si escena_caja es parcial, la composición conserva únicamente esa ventana sin reescalar ni desplazar el foco y el resto usa el fondo del plano. Protege cajas con superficie natural lisa; sin texto, logo, botón, gráficos, marcas.

## Generación

La foto generada es un borrador sin logo; compón `pieza.png` y sin ese archivo no hay entrega. Aplica el logo sin preguntar ni esperar a que te lo pidan.

- Mantén los borradores internos. No los adjuntes ni enlaces. Si la interfaz los previsualiza automáticamente, distingue esa vista de la entrega.
- Genera solo la foto. Rechaza letras, botones o marcas incrustadas.
- Ejecuta el bloque de abajo y llama a `montaje = componer(version, intento, foto, ruta, archivos, cerrar)`. Usa rutas distintas para foto y pieza.png. El retorno de cerrar por sí solo nunca autoriza la entrega.
- Ejecuta al obtener foto, reproduce puntos exactos; si contiene logo generado, rechaza, no lo tapes.
- Si no puedes abrir o componer el archivo, bloquea la entrega e indica la causa.
- Revisa `pieza.png` en privado. Tienes hasta 3 imágenes por pieza: si la revisión encuentra un defecto, corrige y genera otra sin pedir permiso. No entregues como lista una imagen con defectos.

```python
import base64, json, zlib
TAMANO = (686, 430)
PARTES_DATA = 'c-n20y>4YU41`}rxM@|0q$p8k3O|M6B1KYdwYz!$e4}GvfsG4$pd<dxaCG0_Uw@1<-r~<!|L3o7KmP8o8K-BPJMaI~>;CtplY^(t84tz+=f!$`^#9j7quXd^*3Fs`X4P!X9@%V1pMuphnx*%>n$6kwZsw;i60CX>GOXuln}fF%y2;(?pR-rAtbSHoNvEkGGk;q7q3rH9nE*DHoNF=yB?~4-BjR0g3)D0Tvt-7YFynp@x1+5MSi8KVxe;8AE1!)-%N8&^)q-{hVbFysXzuQ9+wD<A222NE!!Nnp+V`zvp-PN8(d-bXlG0*83Go>Lk#2`5jbM~EhxHIFk&s$G`!t1lwM2#e<zl>|!z<W~z?akyMksRA`Vs7Y#sz&`c0*1+aQcSl7*~)ub>)in7(_WT%tf{vY}b<_AtOP;$=lRcKK=Q-`XW8|tGVLD1v1Y1+(73n?ZyG&UHieM`*GLp)WvM%GrBig_5HOm)8L;i2^6r{ja+iio-Gd>8#wEz-Dr!Iz;-E0P8-TuwPaO6=@h-VtD(jVv21dj*sf$+=C?&b?;*r~5rc*S(wLHgqtZVSzCnJno?x44%3~l_9PrP`2bHHmrF(JS+K2Wo{dSwIiQxqMHy`}`{;zCs>=BGXjQ7B@uony99qPSYgn+&yK8nh$S{Mx=;5=}dnqeLcyNiMZ@w^AsJC7l(;=v_Tjcen8h`C)KGRNnLbz;2zvZ_Sj!ML3V9r7WgBVKCDe3yCP5+!p9)$=^an-6+ViHEsnDxY7it-72`qVESW-Mv>l4{xGPl#n`zJ6(^37bY_vq22zI*X|P>pK})4VD8Yb7*9rX^7}xa@%s4q4>R`<-T'
PARTES = json.loads(zlib.decompress(base64.b85decode(PARTES_DATA)))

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

1. Extrae sin esperados ni veredicto: texto aislado (transcripción, lectura, aportes); foto (acción dominante, objetos, gestos, emoción, conflicto/desenlace, rival); pieza (atención, competencia, agrupación, firma, asociación, vacíos y seguridad). Soporte: montaje["distribucion"] y montaje["render"] como hechos distribucion/plano y distribucion/render, observado=json.dumps(valor,sort_keys=True,ensure_ascii=False). Foco: comprueba visualmente. Hechos por ID: vista,zona,observado,incidencias,atributos. Atributos por criterio/VIS: valor observado (presencia/ausencia, literal, medida o null), evidencia concreta, limitacion (null o descripción). Incidencias globales solo integridad; cada defecto de criterio en su atributo. No uses veredictos como observación. Guarda `lectura=observar(montaje,hechos)` inmutable. En pieza:analisis_perceptivo, observado=JSON del análisis visto (grupos/vacios/dimensiones), respaldado por render, no copies plan. Describe vínculo real, recorrido, competencia y función de cada vacío; proximidad, contraste o tamaño no prueban integración. Sin sustento: BLOCK. Mismo contexto.
2. Contrasta cada criterio/VIS con esperado congelado, método, tolerancia y referencias de su vista (una para literal). `comparar(..., atributo=ID, hallazgos={id_hecho:{razon,coincide,brecha}})`; la conjunción y atributos determinan veredicto. True exige prueba; False defecto; null evidencia ausente. Revisa alternativas, cuatro dimensiones, protagonista y rival. No edites extracción para aprobar. El juez interpreta; código valida enlaces, estados y literales.
3. Resultados/juicio VIS por ID; `entrega(version,intento,ruta,resultados,montaje,juicio,foto,archivos,cerrar,lectura)` debe dar PASS. Nueva extracción por intento. Excepción: BLOCK. Preguntas previas:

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

Compara foco, logo, textos y botón: [x, y, ancho, alto] real versus plano. Defecto: ausente, desplazado más de 8 % del lado del lienzo o si creció más de 1,6 veces. Descuenta desplazamiento conjunto si conserva orden y márgenes; detecta separación relativa.

Texto sobre fondo real: 4,5 a 1, o 3 a 1 si el texto mide 66 px o más en la pieza. Sin medida: NO VERIFICADO. Firma: render.contraste_logo (núcleo por color, fondo y final); soporte:contraste_logo_<hex> JSON ordenado. Valor inferior o faltante bloquea.

Di qué tres partes se miran primero, en orden, y si coincide con el orden del plano.

Carga y competencia: palabras, bloques, segundo texto/titular, ancho de logo, competencia. PASS requiere prueba. Defecto si se puede quitar sin perder oferta, acción o condición.

Transcribe y compara letra por letra con copy aprobado. Distinto, ausente o extra: defecto. No aceptar; explica corrección de plano o prompt.

Corrige un defecto principal por intento: ausencias, legibilidad, narrativa, tipografía/borde, posición, atención. Si falla narrativa vuelve a 9 y cambia escena. Conserva aciertos y compara intentos.

## Cierre

Solo con `pieza.png` a la vista y PASS de toda obligación congelada. DEFECTO, faltante o NO VERIFICADO obligatorio bloquea. Reevalúa tras corregir; agotados intentos, informa pendientes sin imagen. PASS: adjunta solo PNG revisado. Resume:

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
