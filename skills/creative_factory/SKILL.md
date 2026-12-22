---
name: creative-factory
description: Distingue las piezas publicitarias SALY P5 generadas por GPT Native en el mismo chat de los pedidos de pantalla SALY/LF con order_id y renderer gobernado. Usar al generar, regenerar o revisar una pieza o pantalla de la Fábrica Digital.
---

# Fábrica Digital SALY/LF — skill v1.14 (candidato, 17/12/2026)

Esta fuente describe el candidato de integración; no declara vigencia productiva. Las versiones v0.5–v0.17 están en `ARCHIVE.md` y no se aplican a esta propuesta.

## Selección de ruta antes de ejecutar

| Solicitud | Ruta | Entrada | Entrega |
|---|---|---|---|
| Pieza publicitaria SALY P5 | Sección P5 nativa | Objetivo comercial en texto | Imagen en la misma conversación |
| Pedido gráfico de pantalla SALY/LF | Contrato de pantalla V4/V4.3 | order_id y autorización existente | Renderer y registro gobernado existentes |

Para P5, saltar directamente a la sección «Piezas SALY P5 desde un pedido en texto». No exigir order_id ni leer las instrucciones operativas de pantalla como requisitos P5. Las secciones V4, V4.3, Entrada, Pasos, Si algo falla, Prohibido y las reglas de pantalla posteriores a P5 pertenecen exclusivamente a la ruta de pantallas. Mantener esa ruta intacta; no generalizarla a publicidad. La identidad común solo se consume desde las fuentes aprobadas de cada ruta.

## Contrato V4 para pantallas SALY

El alta experimental opera en el issue #4886 mediante `/crear-v4 26-A`, `26-B`, `27-A` o `27-B` (un comando por experimento). Leer la respuesta con los IDs reales, textos y SHA del spec. Ejecutar un pedido completo antes de crear el siguiente.

- **PRODUCTION** usa DETERMINISTIC_RECIPE. Enviar `/generar <order_id>` en una línea.
- **EXPLORE** usa GPT_COMPOSITION. GPT compone en este chat usando el spec devuelto y los patrones como referencia. Enviar en #4886 la primera línea `/generar <order_id>` y debajo el JSON de composición sin cercas Markdown. El JSON contiene `order_id`, `source_spec_sha256` y `nodes`. Cada nodo es una lista [clave literal, x, y, ancho, alto, tamaño de letra, tratamiento]. Coordenadas en puntos sobre 402 × 874, reservando los primeros 52 pt al logo. Tratamientos disponibles: title, card, nav, link, soft y action. Solo CTA lleva action. Incluir todos los literales una vez. La selección funcional la aplica el compositor común. Una composición ausente o vinculada a otro spec bloquea EXPLORE.
- Ambos modos generan pantalla sin marco, 1206 × 2622 px. Verificar logo, CTA y selección en la imagen, OCR por literal sobre el PNG final, SHA de bytes, recibo con motor y versión. Conservar el JSON entregado para auditar su hash. La comparación funcional necesita cuatro pedidos verificados.

## V4.3 — dirección de arte y postproducción (piloto gobernado PRODUCTION)

Alcance: solamente los pedidos experimentales PRODUCTION 28 y 30, uno a la vez. No amplía el catálogo pendiente ni altera EXPLORE ni pedidos históricos. La ruta V4.2 de una sola llamada se conserva para regresión y otros pedidos, pero **no usar /generar para cerrar una prueba V4.3**, pues omite su juez. GPT de la conversación autorizada es quien toma decisiones y quien luego evalúa la imagen como rol separado; no hay proveedor GPT en Actions, ni se afirma independencia entre modelos.

**Creación:** en #4886 enviar `/brief-v43 <order_id>`. El workflow devuelve el brief con objetivo, copy, estado, dispositivo, hash de spec y plan contextual, patrones disponibles, campos numéricos editables y límites técnicos. GPT interpreta el objetivo y la referencia aprobada; compone según la pantalla, no según alturas universales. Mantener identidad, copy, estados, accesibilidad, y QA. Las preferencias estéticas son señales, no gates; no añadir colores para satisfacer una métrica. El director elige variante compatible, ajustes y espacios entre bloques. Entregar en #4886 `/previsualizar-v43 <order_id>` y debajo JSON sin cercas, con campos exactos del contrato `SALY_ART_DIRECTION_V1`: schema, order_id, spec_sha256, baseline_plan_sha256, attempt (1 inicial), intent, variant, styles (slot → campo del brief → {value,reason}), selection (campo SEL-01 → {value,reason}), layout_gaps_px (un número por unión de bloques, en puntos lógicos), previous (null inicial). Los límites del brief son de transporte/renderizado, no un estándar estético. No meter CSS ni textos nuevos. La selección de patrones homologados se mantiene en el renderer canónico.

**Postproducción:** la respuesta `AWAITING_VISUAL_JUDGE` no es una entrega. Leer el job exitoso, recuperar los chunks `ART_PNG_CHUNK offset base64` y `ART_RECEIPT_CHUNK offset base64` en orden sin saltos, validar SHA del manifiesto ART_CANDIDATE, inspeccionar realmente el PNG completo y contrastarlo con las referencias del tipo de pantalla. No usar una puntuación de geometría para sustituir el juicio estético ni dar PASS si no se pudo ver el PNG. El juez recibe copia y emite `SALY_VISUAL_JUDGE_V1`: schema, candidate_sha256, order_id, spec_sha256, attempt, verdict (PASS/REVISE), criteria (hierarchy, composition, density, harmony, reference_fidelity; cada uno con assessment PASS/OBSERVED y observation concreta), summary. No rediseña ni modifica el PNG. El rol director no se autoaprueba durante creación. El juez debe explicitar cuando no hay referencia recuperable; no certificar fidelidad inventada.

- Si PASS, enviar `/juzgar-v43 <order_id>` más JSON {run_id,job_id,verdict:objeto_del_juez}. Se verifica run y job originales, SHA de bytes, recibo, spec vigente y QA técnico; RECORD recibe los mismos bytes, no un nuevo render. Leer registro y recibo en Supabase, comprobar visual_judge_sha256.
- Si REVISE, orquestador devuelve observaciones al director y vuelve a previsualizar con attempt siguiente y previous:{run_id,job_id,verdict:objeto_del_juez_anterior}. Debe cambiar alguna decisión real, no solo el intento. Máximo inicial MAX_ATTEMPTS=3 por cadena; al agotar, enviar el veredicto REVISE por /juzgar-v43 y verificar EXHAUSTED, sin RECORD. No reiniciar cadenas para eludir el límite. Si falta evidencia del modelo o del PNG, no publicar. Ejecutar etapas serialmente, comprobar comentarios y registros antes de cada comando; no duplicar entregas. Mantener el resultado como pendiente si una etapa externa no termina.
- Los candidatos están en logs de Actions, no en Storage de entregas; el PNG final se conserva en la ruta existente de Supabase. No PR por imagen ni ZIP de entrega. El loop es orquestado por GPT en conversación; no prometer ejecución autónoma fuera del chat ni SLA de 2 minutos para varias iteraciones.

## Entrada

Un solo dato: **el número de pedido** (`order_id`). Todo lo demás (textos, colores, logo, tamaño y restricciones) sale del spec sellado en la base. No se agregan textos, montos ni decisiones de diseño fuera del spec.

## Pasos (en orden, sin saltar)

1. **Verificar autorización.** El pedido debe existir en `saly.creative_render_authorizations_v1`. Si no existe, detenerse con `SALY_RENDER_ORDER_NOT_AUTHORIZED`. Los pedidos 12–21 están congelados.
2. **Generar.** Comentar exactamente `/generar <order_id>` en el issue #4886. El workflow `saly-creative-render.yml` hace todo:
   - pide el spec sellado a la Edge `lf-saly-creative-render-gateway-v1` (acción `SPEC`);
   - renderiza el PNG con `scripts/saly_creative_render_v1.py`, según el layout del pedido;
   - envía los **bytes** a la Edge (acción `RECORD`), que calcula SHA-256 y dimensiones, guarda el PNG en Storage y lo registra en `saly.creative_renders_v1`;
   - responde en el issue con el tiempo, el SHA y un enlace firmado.
3. **Esperar el resultado** (normalmente menos de 1 minuto) y leer el comentario del bot en #4886.
4. **QA independiente.** Abrir el enlace firmado y comprobar que:
   - el SHA del archivo descargado coincide con `saly.creative_renders_v1.png_sha256`;
   - las dimensiones son las del contrato;
   - todos los textos del spec están completos y exactos;
   - el recibo trae `design_qa.score` de 5 o más, y la pantalla se ve a la altura de la lámina BUENO del mismo tipo;
   - el logo es el oficial (asset 9) y el CTA usa el color oficial.
5. **Entregar** la imagen al dueño con una línea de contexto.

Un pedido a la vez. Una imagen por pedido. No continuar con otro pedido sin orden del dueño.

## Si algo falla

- El render falla cerrado (`RENDER_DESIGN_QA_FAILED`, `RENDER_LITERAL_MISSING`, `RENDER_LOGO_SHA_MISMATCH`, `RENDER_CTA_COLOR_MISMATCH`, `RENDER_CTA_PIXEL_MISMATCH`, `RENDER_SIZE_MISMATCH`, `RENDER_LAYOUT_NOT_AVAILABLE`): no se registra nada. Reportar el código literal.
- `RENDER_LAYOUT_NOT_AVAILABLE`: ese tipo de pantalla todavía no tiene plantilla. Agregarla en `scripts/saly_creative_render_v1.py` con **un** PR estructural, que se hace una sola vez por tipo de pantalla.
- Error de la Edge o de la BD (`DB_RPC_FAILED:…`, `OIDC_…`): reportar el código literal y no reintentar con otra ruta.

## Prohibido

- Registrar una imagen con SHA, referencia o QA escritos a mano o en una migración. La única evidencia válida es la que calcula la Edge desde los bytes (`EDGE_COMPUTED_FROM_BYTES`). Ver EKB `SALY-CREATIVE-CLOSURE-WITHOUT-MATERIAL-ARTIFACT-20261130-001`.
- Abrir un PR por cada imagen o por cada paso operativo.
- Usar el generador de imágenes del chat como sustituto del canal para un pedido con `order_id`. La única excepción son las piezas SALY P5 de la sección siguiente.
- Declarar una imagen terminada sin el registro en `saly.creative_renders_v1` y sin el QA del paso 4.

## Piezas SALY P5 desde un pedido en texto (generador nativo del chat)

Mandato del dueño: un pedido, una ejecución en el chat activo. **No usar Issues, el workflow del perfil, Router creativo, CLI local ni PR por pieza.** GitHub se reserva para construir/verificar/publicar el código; Supabase aporta conocimiento y, cuando exista un registro autorizado, trazabilidad. Ninguno intermedia la invocación creativa. No cambiar el canal de las pantallas V4.

### L02.1 — Enlace Copywriter → revisor de lenguaje (candidato)

Resolución por capacidad, 17/12/2026: el registro de selección contiene diez descriptores CURRENT; la búsqueda por nombre/código de activos no archivados y por fuente de perfiles no recuperó un Copywriter publicitario ni un UX Writer de publicidad. Los perfiles UX/Product, CX/Trust y Financial UX de LF tienen propósito y alcance de producto/experiencia, no sustituyen estos contratos SALY. No crear ni afirmar un perfil catalogado inexistente. Usar las especializaciones ya implementadas como **roles nativos internos** de P5, no como perfiles formalmente homologados.

| Etapa | Rol | Fuente | Entrada | Salida |
|---|---|---|---|---|
| COPY | `NATIVE_GPT_COPYWRITER` | `scripts/saly_copywriter_v1.py::copy_packet / accept_copy` | Objetivo literal, público de ficha, ficha de empresa sellada, formato 1080 × 1350 | `SALY_CREATIVE_COPY_RESPONSE_V2`: dos ángulos, elección, promesa, objeciones, textos seleccionados, decisión por rol, fuentes de afirmaciones, pendientes |
| LANGUAGE_REVIEW | `NATIVE_GPT_UX_WRITER` | `scripts/saly_language_review_v1.py::language_review_packet / accept_language_review` | Copy aceptado, promesa, misma ficha y hallazgos mecánicos | `SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V2`: lectura del conjunto en móvil, aporte de cada bloque, condiciones preservadas, hallazgos, veredicto y pendientes |

El orquestador es el GPT de la conversación vigente. Carga el contrato de la etapa y produce su respuesta nativa, no una respuesta de fixture. En cada etapa consume la instrucción y entrada del paquete, entrega la respuesta al control correspondiente y continúa con la siguiente etapa aceptada sin solicitar microaprobaciones. Mantiene una sola solicitud y una sola cadena de contexto. La librería canónica `scripts/saly_p5_chain_v1.py` ofrece `start(text,recovery=True,flexible_copy=True)`, `replay(state)` y `answer(state,response)`; usar sus paquetes, sellos y validadores cuando el host pueda ejecutarlos. El enlace técnico ya existente es COPY → LANGUAGE_REVIEW → STRATEGY. No inventar un hash, un PASS determinista, una evaluación independiente ni un perfil registrado.

- `APPROVED` conserva exactamente el copy; `REVISED` entrega los textos seleccionados corregidos con la explicación de cada cambio. El estratega recibe solamente el brief revisado.
- `RETURN_TO_COPY` devuelve los hallazgos y la respuesta anterior al Copywriter mediante el contrato de corrección ya existente, con el estado candidato V3 de copy flexible. Máximo tres evaluaciones de lenguaje en el candidato. Si se agota, BLOCKED; no reiniciar ni avanzar.
- **Corrección desde el origen:** el catálogo de roles no obliga a ocuparlos todos. El titular, acción y condición material del adelanto siguen siendo obligatorios; categorías, antetítulos, énfasis, apoyos y otros roles se justifican por aporte único. El revisor analiza cada bloque, el conjunto a escala móvil y la conservación de las condiciones. Si detecta redundancia, carga excesiva, duplicado literal o condición omitida, no permite APPROVED/REVISED: devuelve al copywriter. No imponer una cuota de textos. En revisión especializada usar los criterios existentes VIS-D01.03, VIS-D04.02, VIS-D04.03 y VIS-D05.01; no compensar una redundancia detectada por el hecho de que tenga formato secundario.
- Compatibilidad: los contratos V1 de copy y lenguaje y los estados P5 V1/V2 conservan el comportamiento anterior y sus pines; V3 de copy flexible se selecciona explícitamente para sesiones candidatas del chat, no en la ruta de pantalla ni en el checkpoint gobernado.
- Mantener la misma ficha y el objetivo literal. No añadir montos, promesas de aprobación/disponibilidad inmediata, nombres internos ni afirmaciones prohibidas. Copywriter y revisor no deciden composición ni imagen.
- Si no hay ejecución disponible de los validadores, la prueba cognitiva en el chat se reporta como tal, sin atribuirle PASS canónico. Una evaluación por rol del mismo GPT no es independencia entre modelos.

### L02.2–L02.5 — Enlaces del resto de los roles nativos

Mantener una sola identidad, objetivo y copy revisado. Los roles se resuelven por el campo `role` de cada paquete sellado. No crear perfiles nuevos ni afirmar activación de un descriptor oficial que no se ha homologado.

| Etapa | Responsable y contrato existente | Entrada → salida |
|---|---|---|
| STRATEGY | `NATIVE_GPT_CREATIVE_STRATEGIST`, `saly_visual_director_v44.py::strategy_packet / accept_strategy` | Brief revisado + ficha → hipótesis de audiencia, dos enfoques, selección, prioridad de los textos seleccionados, guardrails |
| ART_EXPLORATION_V3 | `NATIVE_GPT_ART_DIRECTOR`, `saly_creative_blueprint_handoff_v1.py::request_art_exploration / accept_art_exploration` | Estrategia + identidad + conocimiento creativo + guías anti-IA y publicidad → dos territorios visuales realmente distintos y fundamento por fuente |
| ART_SELECTION_V3 | Mismo director, `request_art_selection / accept_art_selection` | Dos territorios fijos → comparación de mensaje, audiencia, diferenciación y composición, un ganador, razones y mitigaciones |
| ART_BLUEPRINT | Mismo director, `request_blueprint / accept_blueprint` | Concepto seleccionado + estrategia + identidad + guías → escena, estilo, fondo, tipografía, jerarquía, impacto, capas, textos literales y CTA |
| SPECIALIZED_REVIEW | `NATIVE_GPT_VISUAL_JUDGE`, `review_blueprint_cycle` + adaptador `specialist_judges_v1/visual_communication/adapter.py` | Blueprint exacto y contexto; sin autojustificación del autor → 30 criterios con aplicabilidad, evidencia y correcciones |
| IMAGE_PROMPT | Constructor determinista `saly_p5_chain_v1.py::image_prompt` | Blueprint aprobado y ligado a identidad → prompt sellado, solo los literales aprobados, asset 9, formato y controles |
| IMAGE_GENERATION | GPT Native del mismo chat | Prompt + logo oficial real + hallazgos del intento previo si aplica → PNG original |
| IMAGE_QA | `NATIVE_VISUAL_JUDGE`, `saly_creative_cognition_v44.py::QUESTIONS / validate_visual_findings` y `saly_p5_executor_v1.py::native_image_qa_request / native_image_qa_accept` | PNG final normalizado, referencia de logo, prompt y QA técnico → 12 criterios, transcripción, hallazgos y recibo ligado al hash de imagen |

- El estratega no reescribe el copy ni diseña. El director no cambia mensajes ni identidad; sus tres etapas conservan sus respectivos contratos V3 y la elección aceptada.
- El conocimiento de arte es el snapshot de `creative_knowledge()` y sus guías; la EKB dinámica no está conectada. No afirmar consumo en vivo ni crear otra fuente.
- El juez especializado usa las 30 filas de la rúbrica, sin compensar defectos materiales; `RETURN_TO_ART_DIRECTION` devuelve hallazgos y elementos a conservar al director. Tres evaluaciones como máximo; `BLUEPRINT_REVIEW_EXHAUSTED` bloquea. Solo `BLUEPRINT_REVIEW_PASS` permite construir el prompt.
- Recuperar los bytes del asset 9 de su fuente aprobada y cotejar SHA. La disponibilidad del archivo no acredita por sí sola el attachment recibido por el generador.
- Evaluar la imagen final real, no una imagen previa. Reutilizar `native_image_normalize`: solo ajuste proporcional elegible, originales intactos, hashes fuente/final. El juez inspecciona ambas referencias, texto exacto y 12 criterios; si no puede verificar un criterio, UNVERIFIED. Si existe un defecto, `CORRECT` conserva el plan canónico y, en el candidato V4/V5, entrega al generador un prompt que materializa los hallazgos de render o el nuevo plano cuando corresponde; tres imágenes máximo, no duplicar hashes ni reiniciar.
- El mismo GPT puede desempeñar roles separados, no se presume independencia entre modelos. No inventar resultados de jueces, mediciones, hashes o procedencia.

### L02.5a — Composición publicitaria cognitiva (V4 candidato)

Fuentes metodológicas: Pieters y Wedel (2004), [captura y transferencia de atención](https://doi.org/10.1509/jmkg.68.2.36.27794); Pieters, Wedel y Batra (2010), [complejidad visual](https://doi.org/10.1509/jmkg.74.5.048); Phillips (2000), [anclaje verbal](https://doi.org/10.1080/00913367.2000.10673600); [NN/g, jerarquía](https://www.nngroup.com/articles/visual-hierarchy-ux-definition/); [Meta, piezas fotográficas](https://www.facebook.com/business/ads/photo-ad-format); [Lyssna, exposición breve](https://help.lyssna.com/en/articles/4952945-five-second-test-sections). Son evidencia metodológica, no mediciones de SALY ni nuevas reglas universales.

- El copy flexible conserva mínimo semántico (oferta, acción, condición). El director compara territorios con **familias distintas**: FULL_BLEED, SPLIT, BANDS, TYPE_LED, EDITORIAL; son descriptores observables, no recetas. Cada uno debe explicar relación texto-imagen, primera lectura y foco. La geometría verifica la familia seleccionada; los antecedentes aportados disparan un aviso de repetición, no una prohibición de estilo. No leer un historial inexistente ni confundir diversidad de familias con diversidad total. En la ruta de situaciones BANDS no se admite y el código rechaza, antes de la imagen, un plano que se lea como diapositiva: escena aparte del texto, todo centrado, logo pegado o escena que no muestra lo prometido en `image_adds` (dueño, 22/12/2026). También rechaza una revisión del plano que cite otra pieza o que no nombre este plano. En los paquetes de etapa, `same_as` apunta a un bloque idéntico de la misma solicitud.
- Cada cruce real de escena con texto, acción o logo exige identificación exacta, contraste previsto y zona focal libre. Se permite escena detrás de texto y firma; nunca escena que los oculte ni cajas de texto/acción/logo que colisionen. El prompt V4 elimina la prohibición universal de texto sobre la foto, sin cambiar el histórico.
- El juez existente añade seis verificaciones con evidencias y capas reales: primera lectura, relación texto-imagen, competencia focal, aspecto de diapositiva, legibilidad móvil y repetición. ADJUST o NOT_ASSESSABLE se integran en los lentes actuales y retornan a arte, con presupuesto original, sin sustituir una evaluación negativa por promedios. Se reevalúa la propuesta completa. La lectura simulada por GPT no equivale a eye tracking ni prueba de cinco segundos con usuarios reales.
- El prompt materializa tratamiento aprobado y CTA editorial, sólido, contorno o franja. No prescribe un botón ni una foto si no aportan. El QA de la imagen final vuelve a comprobar estas dimensiones usando los criterios actuales y los bytes reales. Si falta la observación, UNVERIFIED.
- No hay persistencia histórica automática en esta ruta; solo `prior_families` del host, con alcance declarado. Revisiones V1–V3, pantallas y checkpoint gobernado no cambian. Para evaluar una pieza nueva, no reciclar respuestas de una pieza anterior; el fixture solo prueba estructura. No publicar.

#### Homologación P5 con Design System v0.4.9 (V4 candidato, SOCIAL)

Las sesiones nuevas V4 consumen el manifiesto canónico `saly_design_tokens_v049.w3c.json` (registro visual.standard_versions ID 12, CANDIDATE; contexto EXPLORE ID 11 DRAFT, sin activación). Su identidad, dirección de arte, roles cromáticos, fondos y CTA se vinculan por hash desde estrategia hasta prompt; no reconstruir una paleta paralela. Política exacta: 17 colores únicos; fondos base white, tech, brand, plus_bg; lima/navy ACCENT_FILLED además del CTA oficial verde/blanco. Otros tonos son recursos cromáticos y no fondos base aprobados por v0.4.9. Escenas conservan tonos naturales y las curvas orgánicas se adaptan a cada concepto. Texto sobre fotografía es opcional con contraste y copy aprobado. La fuente v0.4.9 preserva las condiciones de acceso, logo, copy flexible y evaluación cognitiva; no cambia pantallas. No se autoriza efecto ni publicación.

La libertad previa de fondos es una decisión histórica de V4 con v0.4.8, no una autorización para alterar v0.4.9; cambiarla requiere sucesión del estándar por ruta gobernada. Se conserva el replay V4 histórico por hash, y V1–V3 siguen en v0.4.8.

#### Aprendizaje transversal de la prueba publicitaria V4 (chat candidato)

Aplicar en el consumidor de cada rol nativo el contexto complementario sellado `SALY_P5_CHAT_COGNITIVE_CONTEXT_V1` que entrega el ejecutor junto a la solicitud canónica. Se vincula al hash del request y, cuando se reabre arte, al recibo QA real anterior. No altera el contrato de respuesta, los pines históricos ni el manifiesto. No acredita consumo del modelo por sí solo.

| Habilidad existente | Criterio de comparación y prueba negativa |
|---|---|
| Copywriter / UX Writer | Evaluar aporte, distribución semántica, redundancia y secuencia por rol. Malo: descartar copy por su total de palabras aun cuando titular, momento, CTA y condición sean necesarios. Distinguir esfuerzo verbal de densidad visual todavía no observable. |
| Estrategia / selección | Comparar qué entiende el público, qué comunica la imagen y qué alternativa supera a otra. Malo: elegir dos variantes nominalmente distintas que mantienen la misma distribución de masa y foco, o afirmar diversidad sin historial. |
| Dirección artística | Contrastar peso relativo de texto, foto, CTA, logo, condición, vacío y gestos de marca. Malo: llenar espacio libre, dar igual protagonismo a todo o imponer una plantilla; no se prohíbe ningún recurso por su nombre. El lima es un acento adicional preferente, no sustituto ni obligación; secundarios según servicio, sin cambiar fondos y tokens vigentes. |
| Juez preventivo | Comparar plano contra intención y alternativa viable. Malo: aprobar apariencia anti-PPT solo porque no se ven cajas; aprobar foco únicamente por escala tipográfica; confundir legibilidad prevista con prueba humana. Si el defecto es material, ADJUST con capas, evidencia y acción; conservar los controles existentes. |
| Juez visual posterior | Mantener criterios y recibo existentes sobre los bytes efectivos; diagnosticar DESIGN frente a RENDER/TRANSPORT y no inventar certeza. No convertir porcentaje de PASS en eficacia comercial. |

En el mismo chat V4, si el QA validado devuelve CORRECT con un DEFECT de causa DESIGN, retomar exploración/selección de arte, blueprint y juez preventivo antes de otra generación. Preservar copy, estrategia, fuentes, sesión, recibo y presupuestos globales (hasta tres imágenes, tres blueprints y 40 respuestas cognitivas); no reiniciar, cambiar CTA por cuota ni reiterar un prompt artístico idéntico. Si solo falla el render, conservar el plan canónico y materializar las observaciones, regiones y acciones correctivas del QA validado en el texto efectivo del siguiente handoff (incluido copy literal o formato si corresponde). Son ajustes de esa pieza, no reglas nuevas de marca ni una ampliación de restricciones; el evaluador recibe el prompt efectivo y la entrega verifica su derivación desde el plan y el recibo previo. Si falta diagnóstico verificable (UNKNOWN, CONTRACT, REFERENCE o UNVERIFIED sin defecto DESIGN), bloquear antes de otro render. Registrar cada plan aceptado y sus hashes en el historial para validar el linaje durante la entrega; no confundir entrega candidata con publicación. Rutas V1–V3 y gobernada no se amplían. Las pruebas de transporte y recuperación usan respuestas e imágenes sintéticas; requieren todavía verificación con consumidores reales.

#### Paleta publicitaria histórica P5 (V4 con v0.4.8; no vigente para sesiones nuevas)

- Identidad: verde marca #00C853, acción #008200 (texto blanco #FFFFFF sobre acción sólida); lima eléctrico #B8F227 como acento preferente general/adelantos; navy #0F1E2E para contraste, confianza y fondos institucionales; blanco y tecnológico #F6F8FA como neutros disponibles.
- Secundarios contextuales (no obligatorios): Plus #00A846 / #E8F8ED; Rewards #F59E0B / #FDF6E2 (borde #F5E4B3); Beneficios #7C3AED / #F5EDFF; Información #0284C7 / #EFF8FF. Usar según mensaje, no asignar colores por cuotas.
- Los fondos pueden usar cualquier rol cromático admitido por la proyección publicitaria: incluido verde, lima, navy y secundarios, siempre sujetos a legibilidad, contraste y protección del logo. No limitar colores naturales fotográficos. Sin cuotas 80/15/5, máximo de dos colores, máximo de acentos o fondo blanco/tech obligatorio. Coral no se selecciona para publicidad general; se conserva en el manifiesto compartido y rutas históricas.
- El texto sobre fotografía es opcional, no un objetivo ni razón para añadir copy. Mantener los literales aprobados, sin forzar una composición.
- Proyección de tokens del manifiesto fijado v0.4.8, solamente para sesiones publicitarias V4; no modifica el manifiesto, pantallas, revisiones V1–V3 ni autoridad de publicación.

#### Ejemplos negativos de copy (pruebas, no textos para publicar)

| Ejemplo malo | Motivo de rechazo |
|---|---|
| «Para trabajadores.» como condición única | No acredita empresa en convenio ni disponibilidad. |
| «Tu sueldo antes del pago» | Puede prometer el sueldo íntegro. |
| «Accede a parte de tu sueldo» | Ambigüedad de lectura de «aparte». |
| «Dinero garantizado al instante» | Garantía/plazo sin sustento. |
| El mismo literal en dos roles | Repetición sin aporte. |
| Afirmar condiciones presentes sin citas exactas del copy | Evidencia no vinculada; no avanzar a estrategia. |

En revisión flexible se vincula cada condición material (elegibilidad y disponibilidad) a rol y fragmento textual real. Se admiten redacciones equivalentes y distintas ubicaciones. Las señales mecánicas no acreditan por sí solas la comprensión semántica ni sustituyen al revisor. Si falta una condición, retornar a copy y conservar el presupuesto. No trasladar los ejemplos negativos a la pieza ni imponer cantidad fija de textos.

#### Inventario de restricciones P5

| Conservadas (duras) | Alcance |
|---|---|
| Logo asset 9 oficial, recuperar bytes y verificar SHA; no recrear ni deformar | Identidad |
| Tokens de marca #00C853, acción #008200 y texto sobre acción sólida #FFFFFF; Inter y pesos admitidos; fondos según manifiesto de identidad: v0.4.9 white/tech/brand/plus_bg; V1–V3 white/tech; V4 v0.4.8 histórico por hash | Identidad, no obliga a pintar franjas |
| Formato SOCIAL 1080 × 1350, cajas dentro de lienzo; caja tipográfica >=24 px; verificar a escala móvil real | Técnico; el piso no garantiza legibilidad |
| Una oferta principal, un CTA explícito, condición de convenio/disponibilidad; los demás roles solo si aportan | Copy de adelanto |
| Límites actuales por rol: categoría 35, antetítulo 35, titular 58, énfasis 32, cuerpo 150, distintivo 32, CTA 24, condición 110 caracteres; pedido 180 y audiencia 120 | Compatibilidad, no cuota obligatoria |
| Literales aprobados exactos, una vez; sin texto, cifras, marcas alternativas, iconos, pantallas o interfaces añadidos; sin garantías, urgencias o claims sin fuente | Contenido |
| Sin acceso garantizado, promesa de sueldo íntegro, datos demo (100%, -48%, S/0), cargos o comisiones no sustentados, STEPS/INSTANT/One-Shot, sin intereses/sin trámites; no publicar 10% B2B; Rewards por conducta, no frecuencia; flujo de caja solo sustentado | Ficha de empresa y controles de lenguaje |
| CTA: un literal de acción, color oficial y contraste; cuatro modos permitidos, geometría y roles correspondientes | Contrato CTA vigente |
| Pintado ordenado, no ocultar texto/CTA/logo ni solapar sus cajas; contraste y zona focal justificados cuando escena cruza esas capas | Integridad visual |
| Tres evaluaciones por retorno de copy, arte e imagen, no reiniciar; hashes y revisión material obligatorios; sin publicación ni efecto | Operación |

**No son reglas P5:** texto prohibido sobre fotografía (retirado en V4), estructura logo-titular-foto-pie obligatoria, ocho bloques de copy, botón sólido por defecto, CTA anclado al pie, máximo cuatro bloques, huecos <=12%, dos colores semánticos/3 acentos. Estas últimas son controles de pantalla; no extrapolarlos a publicidad. No borrar condiciones materiales ni convertir legibilidad en una cuota arbitraria de palabras.

### L02.6 — Orquestación de sesión y entrega

El ejecutor candidato dispone de `scripts/saly_p5_executor_v1.py::run_native_chat_session` (sesión nueva por defecto V4 con copy flexible e historial declarado vacío, sin flags del usuario; aportar `prior_families` de recibos previos realmente disponibles, hasta diez. `flexible_copy=True` sin historial explícito selecciona V3 y `flexible_copy=False` sin historial se reserva a replay/regresión V2; no usar como salida para eludir un rechazo), sin argumento de transporte ni base de datos. Reutiliza `chain.start/replay/answer`, valida el rol esperado, encadena resultados aceptados, conserva trazas y presupuestos y prepara el handoff desde el prompt canónico. El host vincula `consume_stage`, `generate_image` y `judge_image` a consumidores reales del chat; no afirmar que esos callbacks están vinculados solo porque existe la interfaz. `stop_before_image=True` permite verificar toda la cadena hasta el prompt sin generar imágenes. `situations=True` activa la ruta candidata V5 de situaciones (opt-in, solo para prueba): la estrategia elige una situación del banco validado por el dueño (`sandbox_runs/saly_v04_final/saly_p5_situation_bank_v1.json`) y la Fase A escribe primero al menos 8 títulos cortos y luego dos territorios de situaciones distintas; se rechazan la metáfora como idea, los clichés de la categoría y toda mención de cuotas, deudas o gastos planificados. En esa ruta el orden es estrictamente secuencial: SITUATION (elige la situación) → COPY → LANGUAGE_REVIEW → STRATEGY → Fase A → selección → plano → juez → prompt; cada etapa empieza solo tras aceptar la anterior. COPY, LANGUAGE_REVIEW y STRATEGY reciben `situation_context`; en una situación de momento el titular debe nombrar algo de ese momento (`SIT_COPY_HEADLINE_NOT_FROM_SITUATION`) y la estrategia no puede cambiar la situación elegida. Una respuesta rechazada vuelve a la misma etapa con la causa en `previous_rejection`, hasta dos reintentos; después la sesión se bloquea con esa causa. Para bajar el tiempo, en esa ruta el plano puede omitir `artistic_vision.territories` y los `layer_excerpt` idénticos a `source_excerpt`, y el juez puede devolver las facetas PASS en forma compacta (id, status, layer_ids, evidence); el código completa exactamente esos campos antes de los controles de siempre (`output_compaction`). El juez del plano puede devolver una falla de texto al copy con `return_to` citando una faceta ADJUST sobre una capa de texto (`SIT_JUDGE_RETURN_NOT_A_TEXT_LAYER` si no); máximo dos vueltas al copy, y el presupuesto de planos de la sesión sigue siendo tres. En esa ruta la acción va como botón (`FILLED` verde con blanco o `ACCENT_FILLED` lima con navy, según la dirección de marca; `SIT_CTA_MUST_BE_BUTTON` si es solo texto) y la condición legal va más chica que el cuerpo y sin más peso (`SIT_LEGAL_NOT_SECONDARY`); el juez de imagen suma las preguntas `ACTION_VISIBLE` y `LEGAL_SECONDARY`. Las medidas mínima y máxima del legal quedan pendientes del dueño. Sin `situations=True` la ruta V4 no cambia. Una sesión `CHAT-SALY-P5-...` no es un `EXEC-SALY-P5-...` de Supabase.

Fuentes oficiales (V5, por defecto en sesiones nuevas con historial de familias): la ficha de SALY, la identidad aprobada, el logo y, para una pieza B2B, la empresa cliente se leen de `sandbox_runs/saly_v04_final/saly_p5_official_sources_v1.json`, exportado de Supabase en solo lectura por `scripts/saly_p5_official_sources_v1.py export` (fuentes: `saly.company_profile_v1`, `saly.v_identity_current`, `saly.brand_assets`, `saly.client_company_v1`). Cada fuente lleva el digest del texto que devolvió la base y la cadena lo verifica; un archivo editado a mano se rechaza. Para una pieza B2B se pasa `client_code` (por ejemplo `SIM-ALTO-HUARANGO`, cliente simulado de prueba). Los roles cromáticos que aún no están aprobados en la base (lima, coral, info y borde de Rewards) se declaran en `identity.official_sources.pending_roles`; no se presentan como aprobados. `official=False` conserva V4 para replay y regresión. Reglas de campaña: cuando la base tenga coral y lima aprobados con su `usage_rule` (migración `20261221220000`), la exportación los trae, la identidad suma `campaign_rules` y `constraints.cta_blocked_roles`, y el código rechaza un CTA con esos roles (`P5_CTA_BLOCKED_COLOR_ROLE`); mientras la exportación no se rehaga tras aplicar la migración, coral queda fuera y lima pendiente, como antes. La marca fija paleta, rol, contraste y topes; el acento lo decide el creativo y lo justifica. Controles del copy con fuentes oficiales: una cifra atribuida a la empresa debe estar en la ficha o en el cliente (`P5_COMPANY_CLAIM_FIGURE_NOT_IN_SOURCE`) y en una pieza B2B el nombre comercial del cliente debe aparecer en el copy (`P5_CLIENT_NOT_USED_IN_COPY`). El juez del plano recibe las fuentes de oficio y lo que el plano declaró de ellas (APLICA/NO APLICA). Si se agotan las tres imágenes, el bloqueo entrega el mejor intento marcado `NOT_ACCEPTED_BEST_OF_LIMIT`, nunca como aceptado. Para piezas reales se recomienda `situations=True`, que trae la vuelta del juez al copy; en esa ruta el CTA puede ser `FILLED`, `ACCENT_FILLED` u `OUTLINE`.

El adaptador anterior `run_native_chat` con carrier persistente queda separado; no es requisito de una prueba o entrega nativa. El componente RECORD compartido queda como candidato de trazabilidad, no intermediario de la generación. No escribir en producción ni usar Issues como fallback.

**ChatGPT con conexión a GitHub, sin ejecutar la librería:** cuando la persona pide una pieza SALY P5 con una frase, leer en `main` `docs/saly_p5/chatgpt/guia_1_textos.md` y seguirla; ella indica las partes 2 y 3. No pedir archivos adjuntos, comandos ni aprobaciones intermedias. La guía se genera de los contratos de cada etapa con `python3 scripts/saly_p5_chat_guide_v1.py write` y una prueba falla si queda desactualizada. El resultado es una prueba creativa revisada por GPT, sin PASS canónico.

**Consumo operativo en GPT Native:** obtener la solicitud, ficha y fuentes de la ruta P5; ejecutar los roles en el orden de sus contratos; conservar los resultados aceptados y sus hallazgos en la misma sesión. Si el host permite ejecutar la librería, utilizar sus validadores reales. Para generación usar la herramienta de imagen nativa de la conversación con el prompt y referencia recuperados, no una API externa ni una representación ficticia de una llamada. Si la herramienta ya mostró un resultado, inspeccionarlo antes de decidir la corrección. El contrato del host puede no exponer confirmación del prompt exacto, attachment o entrega: declarar solo lo observable. No convertir la falta de persistencia en un impedimento para probar generación y entrega; si no se dispone de los controles canónicos, distinguir la prueba cognitiva de la acreditación contractual.

Secuencia de la sesión: recibir una vez → cargar fuentes → COPY → LANGUAGE_REVIEW → STRATEGY → ART_EXPLORATION_V3 → ART_SELECTION_V3 → ART_BLUEPRINT → SPECIALIZED_REVIEW → IMAGE_PROMPT → IMAGE_GENERATION → normalización/QA → entrega al usuario. Los retornos de corrección no reinician la sesión. El estado `READY_FOR_CHAT_DELIVERY` devuelve los bytes finales y su hash al host, no afirma que el usuario los haya recibido. Verificar entrega real en el mismo chat y distinguir de cierre formal persistido. Si los validadores o consumidores no están disponibles, reportar el alcance de la prueba nativa, sin falso PASS ni cierre gobernado.

### L05 — Entrega y trazabilidad en la misma conversación

Tras QA aceptado, `prepare_chat_delivery` comprueba la continuidad de la sesión, sellos de los intentos, linaje del plano y prompt efectivo derivado del QA, último QA sin defectos, dimensiones y hashes de los bytes original/final. Devuelve `SALY_P5_CHAT_DELIVERY_V1` con vínculo a la solicitud, prompt, QA, traza y normalización. El resultado de sesión proporciona bytes original/final y recibo al host; solo la imagen final aprobada es la pieza a entregar. No se requieren una escritura de Storage, una RPC, un Issue, un PR por pieza ni una nueva ejecución. RECORD permanece como trazabilidad opcional gobernada.

El host muestra la pieza en el mismo chat. Registrar por separado: (a) resultado listo para entrega, (b) imagen efectivamente visible en la conversación cuando se observe, (c) recepción confirmada por el usuario si ocurre. No inventar mensaje/ID, acuse, identidad del proveedor o entrega automática a partir de un hash. El recibo preparado conserva `delivery_attested=false` y `operation_closed=false`: no es un cierre en Supabase. Si el host nativo ya muestra la imagen, no generar otra para obtener un recibo. Ante fallo de QA o bytes alterados, no declarar lista la pieza.

### L06 — Condiciones de cierre y alcance

Para el candidato de código, verificar los contratos, recuperaciones y preparación de entrega en CI. Para acreditar la sesión nativa integral, exigir evidencia de consumo real de los roles, validadores ejecutados, prompt resultante, generación e inspección de la pieza final y entrega observable en el mismo chat. Ninguna prueba con fixtures acredita autoría GPT ni una invocación real. No reabrir construcción por cada anuncio. Si falta una capacidad del host, identificar exactamente cuál; no añadir transportes alternos ni exigir registros externos para la prueba de generación.

Estado: candidato no publicado; CI y acreditación nativa integral se reportan separadamente. No generar nuevas piezas durante la revisión del cableado salvo nueva solicitud del dueño.

## Criterios de diseño (obligatorios solo para pantallas V4/V4.3, no para publicidad P5)

El pedido aporta solo el contenido: textos literales, tipo de pantalla y contexto sellado. El diseño sale de estos criterios, no se dicta pantalla por pantalla.

**Piso común (toda pantalla):**
- Un solo elemento héroe (el dato o estado principal), claramente más grande que el resto.
- Jerarquía en 3 niveles: héroe > títulos de bloque > texto de apoyo.
- Como máximo 4 bloques entre la cabecera y el CTA.
- Al menos 2 colores con significado (acción, éxito, alerta), con un máximo de 3 familias de color.
- CTA único y sólido, con el color oficial del negocio, anclado abajo (zona del pulgar).
- Sin huecos: ningún espacio vacío mayor al 12 % del alto entre la cabecera y el CTA.
- Solo textos del pedido, logo oficial y ninguna leyenda extra.

**Patrón por tipo de pantalla:**

| Tipo | Héroe | Apoyo |
|---|---|---|
| Formulario / selección de monto | monto o campo principal grande | opciones rápidas y 1 nota |
| Verificación (OTP) | casillas del código | a dónde se envió y reenvío |
| Confirmación / solicitud recibida | icono de estado y mensaje | resumen corto |
| Seguimiento en proceso | línea de etapas con la actual resaltada | monto y estado |
| Resultado exitoso | icono de éxito y monto | detalle breve |
| Reprogramado / aún en proceso | estado con fecha o plazo | 1–2 líneas |
| Error / no disponible / no procesada | icono de alerta y causa | una acción posible |
| Tarjeta bloqueada | estado bloqueado | ayuda o contacto |
| Oferta (LF) | cuota | total, traslado, carta |

**Calibración:**
- BUENO: las láminas del dueño (Drive `1qhQwIhuJJ-EvKFRDxEVf-R265_gGh-65`: Home, Solicitar adelanto, OTP, Seguimiento). Tienen héroe, 2 bloques de apoyo, CTA anclado y 2 o más colores con significado.
- MALO: logo + título + botón, mitad vacía, un solo color y sin héroe.

**Control `design_qa_v1` (lo mide el renderer y bloquea).** Seis claves, mínimo 5 de 6:
- `visual_anchor`: el héroe mide al menos 1,6 veces el texto mediano.
- `single_hero`: un solo texto de tamaño héroe.
- `semantic_active_colors_min_2`: 2 o más colores con significado.
- `balanced_space`: ningún hueco mayor al 12 % del alto.
- `cta_anchored_or_not_applicable`: CTA a 60 px o menos del borde inferior.
- `max_3_accents`: 3 familias de color como máximo.

Si no llega a 5, el render falla con `RENDER_DESIGN_QA_FAILED` y no se registra nada. Pasar el control es el mínimo, no la aprobación: el QA visual del paso 4 compara además contra la lámina BUENO del mismo tipo.

## Biblioteca de patrones, variantes y selección

La biblioteca canónica distingue `RECIPES` (pantallas completas) de `COMPONENTS` (bloques independientes). Los bloques no pertenecen a un producto. Las recetas existentes conservan sus contratos; las extensiones son optativas. Para `APP_HOME_GENERIC_V1`, `components.access` admite items con icon/label/detail/value/action, columns, enriched, style y span (solo mixed); `components.banner` admite title/detail/action/icon, style, dismissible, photo y página actual, o null; `components.navigation` admite items (icono o {icon,label}), active, style y action_index cuando corresponde. Los componentes son independientes; la receta histórica HOME_COMPACTO_V1 no consume extensiones nuevas. Los layouts genéricos requieren `business` explícito. Las nuevas identidades deben proporcionar theme_roles y theme_shape completos, además de tokens activos: una identidad desconocida no hereda SALY silenciosamente. No crear bibliotecas paralelas, ni declarar incorporada una referencia visual sin su correspondencia comprobada en código.

En `SALY_RENDER_SPEC_V3`, la receta `APP_HOME_GENERIC_V1` consume `visual.components`, `visual.theme_roles` y `visual.theme_shape` desde el envelope sellado existente. No duplicar estos campos fuera de `visual`; un valor top-level incompatible o no sellado se rechaza. `components.title_key`, `hero.label_key`, `hero.value_key` y `rows[].copy_key` apuntan a claves de `copy`. Los textos de access, banner, navigation y selection deben existir en `copy`. Selection admite `items` con key/label/value/detail/disabled, `selected` y `columns`; el renderer no añade literales al denominador del QA. La receta nueva es opt-in y no requiere cambios en las autorizaciones históricas. `SALY-001` resuelve el mapa SALY existente; otras identidades sin mapa explícito fallan cerrado. La representación estática de una selección no implica interacción real de una aplicación.


- **Biblioteca** (`scripts/creative_patterns_v1.py`): bloques reutilizables (héroe de monto, opciones con badge, campo, nota con icono, resumen con filas, fila con icono, accesos, ruta con nodos, documento, CTA anclado o en tarjeta, barra inferior, banda de cabecera). Cada bloque recibe los roles resueltos del tema; los roles se asignan a tokens activos mediante `THEME_ROLES` o el mapeo gobernado `theme_roles` del spec.
- **Variantes**: las recetas históricas conservan A/B/C. El layout optativo `APP_HOME_GENERIC_V1` incorpora MINIMAL, BENTO, HERO, CAMPAIGN, HABITUAL y MULTICOLOR como direcciones conceptuales. `candidate_variants(spec)` admite CAMPAIGN solo con banner sellado, HABITUAL solo sin banner, y MULTICOLOR solo con accesos y sin estilo explícito incompatible. Se combinan bloques desde copy literal, sin depender de imágenes en runtime.
- **Selección dinámica**: el renderer genera las variantes compatibles con el contrato sellado y descarta las que fallan un control duro (literales, logo, color del CTA, tamaño o contraste de texto menor a 3:1). Del resto elige la de mayor `design_qa` y, a igual puntaje, la de menor hueco. El recibo guarda la variante elegida y el resultado de todas (`candidates`).
- **Ajuste de espacio**: el espacio sobrante se reparte entre bloques (10–40 px) para no dejar huecos.
- Para un tipo de pantalla nuevo: intentar primero APP_COMPOSE_GENERIC_V1 con bloques reutilizables. Solo agregar una receta si la composición no cubre la necesidad; solo crear un bloque nuevo si ninguno sirve.

### Composición transversal opt-in

`APP_COMPOSE_GENERIC_V1` ensambla pantallas desde `visual.composition.blocks`: lista ordenada de objetos `{"component":"text","params":{"text":{"copy_key":"Title"}}}`. Cada componente usa la biblioteca única; no introducir HTML/CSS arbitrario ni recetas nuevas por negocio si basta una composición. Se pueden reutilizar campos, resumen, tarjetas de selección, notas, accesos, banners, navegación, OTP, timeline, acciones, documentos, estados, hoja y CTA. Los bloques fijos son únicos; el CTA corresponde al literal CTA. Se comprueba igualdad de literales renderizados y copy sellado; parámetros o componentes desconocidos fallan cerrado. Las variantes COMPACT y AIRY ajustan espacio sin cambiar copy ni orden de bloques. La identidad exige tokens activos de color y un mapa de roles completo; las identidades no conocidas no heredan colores de SALY.

**Gate de integración:** el CHECK de producción `creative_render_copy_visual_shape_v1` solo admite los campos históricos hasta desplegar la extensión gobernada `*_lf_saly_creative_visual_composition_v2.sql` del PR #4907. La prueba aislada `sandbox/lf_contract_gate_test/creative_visual_shape_v2_candidate.sql` termina con ROLLBACK; `test_creative_visual_shape_v2_pg17.sh` verifica adicionalmente los bytes exactos de la migración, la conservación de filas sintéticas históricas, las negativas de contrato y el readback de los aprendizajes. Una única migración estructural entra por Train; no usar DDL directo ni activar pedidos existentes. Hasta verificar main y ledger, los layouts genéricos siguen disponibles únicamente como candidato.

### Catálogo de referencias (refactorización en curso)

- Set 01: 6/6 direcciones conceptuales recuperadas y codificadas: H01 MINIMAL (minimalista), H02 BENTO (bento compacto), H03 HERO (hero premium), H04 CAMPAIGN (campaña activa), H05 HABITUAL (uso habitual), H06 MULTICOLOR (accesos multicolor). La campaña es un estado temporal; no se añade banner ni copy a un Home habitual.
- Set 02: 12 tratamientos conceptuales en el mismo componente `b_access`. G–L mantienen los identificadores recuperados pastel, horizontal, stacked, carousel, informative y mixed. A–F son **diseños sustitutos autorizados por el dueño** al aprobar la reconstrucción; no son las referencias originales recuperadas ni se afirma equivalencia visual. A = icon_grid (icono circular sin tarjeta); B = outline_tile (tarjeta centrada delineada); C = divided_list (lista con separador y flecha); D = compact_pill (acceso compacto horizontal en cápsula); E = lead_tile (primer acceso destacado a ancho completo y secundarios en cuadrícula); F = accent_rail (fila con acento lateral). Los seis admiten copy simple y enriquecido, tokens de identidad propios, sin scroll ni textos añadidos. G puede mostrar acción con flecha; K admite dato; L admite span explícito. El multicolor de H06 usa roles resueltos de identidad y no sustituye un estilo explícito. El carrusel estático representa solo la página/viewport sellado (items visibles; page_count/page_index opcionales); no ocultar literales ni simular interacción.
- Set 03: 6/6 direcciones conceptuales recuperadas: classic (clásica), floating (flotante), compact (compacta), active_pill (cápsula activa), central_action (acción central destacada), minimal (minimalista sin contenedor). Acción central exige lista impar de al menos tres opciones, action_index central explícito y contraste del CTA; no inventar opciones.
- Set 04: 7/7 direcciones conceptuales recuperadas: horizontal, photo_framed (fotografía enmarcada), compact, premium, carousel, informative, photo_integrated (fotografía recortada integrada sin marco). No hardcodear textos de SALY ni añadir adornos infantiles. Las variantes fotográficas requieren foto de contenido sellada, objeto photo con data_b64 y sha256; el código verifica hash y formato PNG/JPEG y el renderer exige que la imagen cargue. No consultar imágenes de referencia en runtime, ni leer URL/rutas externas de foto. Carrusel representa una página activa con page_count/page_index y textos de esa página, no los textos de slides ocultos. dismissible añade solo indicador visual si está autorizado; no implica comportamiento interactivo.
- Set 05: selección genérica sin desplazamiento, con cuadrícula optativa `columns`; reutiliza `b_options`. `disabled` es booleano opcional; una tarjeta deshabilitada conserva su literal, usa borde discontinuo y no puede ser la selección activa. No usar el estilo de carrusel de accesos para tarjetas seleccionables.
- Set 06: tarjetas orientativas, componente `guide_card` (`b_guide`): llevan a una explicación (p. ej. «¿Cómo se calcula mi disponible?»). Variantes aprobadas por el dueño el 30/11/2026: B (ícono lateral sobre fondo suave, divisor y flecha), C (editorial con ilustración y botón secundario), D (acción circular), E (ícono, divisor y enlace textual). C y E exigen `action` literal. Medidas tomadas de las fichas de GPT, que las estimó desde las imágenes aprobadas y aún no están homologadas; las alturas son automáticas.
- Set 07: tarjetas informativas, componente `info_split` (`b_info_split`): dos datos (`items` = 2 pares label/value; el primer valor es el dato principal). Variantes aprobadas: A (dos columnas con divisor, sin contenedor), D (tarjeta con divisor y caja de ícono), B2 (héroe sobre fondo suave con franja inferior de ícono y dato secundario) y B3 (dos módulos: principal sobre fondo suave y secundario con borde). B1 y B4 quedan descartadas por ser redundantes con B2; decisión delegada por el dueño el 30/11.
- Set 08: tarjetas accionables, componente `action_card` (`b_action_card`): llevan a un módulo (p. ej. Saly Rewards). Variantes aprobadas el 30/11 por decisión delegada del dueño: A (enlace horizontal compacto con caja de ícono y flecha), B (módulo editorial con ilustración y acción textual, sin botón sólido para no competir con el CTA) y D (acceso integrado sin contenedor, con divisor inferior). C quedó descartada. B exige `action` literal; `module` elige el par de colores de THEME_ROLES (`reward`, `benefits` o `accent`). Medidas estimadas por GPT; alturas automáticas.
- Set 09: tarjetas promocionales, componente `promo_card` (`b_promo_card`) con `title`, `text` y `action` literales. Variantes aprobadas el 30/11 por decisión delegada del dueño: A (editorial con ilustración), B (franja compacta con ícono circular), C (visual vertical: zona gráfica arriba y texto abajo) y D (integrada, con superficie de acción independiente). GPT comprobó que ninguna equivale exactamente a los 7 estilos de `b_banner`, por eso viven en un componente propio y `b_banner` no cambia. `dismissible` solo dibuja el ícono de cerrar de las campañas temporales; no agrega comportamiento. `module` elige el par de colores.
- Set 10: tarjetas transaccionales, componente `tx_summary` (`b_tx_summary`) con `rows` (lista de `{label, value}`) y `total` (`{label, value}`), todos literales del pedido. Variantes aprobadas el 30/11 por decisión delegada del dueño: A (desglose clásico), B (total protagonista sobre fondo suave), C (descomposición modular: exactamente dos conceptos y total abajo) y D (resumen integrado sin contenedor). El renderer no calcula ni corrige importes. El total va en color de texto, no en verde. `sum_symbol` dibuja el "+" de C solo cuando el pedido declara que la suma está respaldada por su contrato; en otro estilo se detiene con `RENDER_TX_SUM_SYMBOL_ONLY_C`. Medidas ajustadas tras render: total 20 px en A/C/D y 36 px en B para que haya un solo héroe.
- Set 11: tarjetas de estado y alertas, componente `status_card` (`b_status_card`) con `title` y `text` literales, `kind` y `state`. Variantes aprobadas el 01/12 por decisión delegada del dueño (fichas de GPT): EST-01 (estado destacado: ilustración 3D opcional por concepto vía `ill_src`, monto y acción textual opcionales), EST-02 (estado compacto con cuadro de ícono, monto opcional y flecha), ALT-01 (alerta contextual sin acciones ni monto; se detiene con `RENDER_STATUS_ALERT_NO_ACTIONS`) y ALT-02 (alerta con resolución: `action` obligatoria, `secondary` opcional; sin acción se detiene con `RENDER_STATUS_ACTION_REQUIRED`). `state` sigue la matriz de GPT sobre THEME_ROLES: success, processing y rescheduled usan accent sobre tint; info usa ink sobre tint; warning usa warn sobre warn_bg (ALT-01 en advertencia usa warn_bg también como fondo); error usa danger sobre surface, porque no existe fondo rojo en THEME_ROLES y no se inventa; reward y benefit usan sus módulos. El estado nunca va solo por color: cada estado lleva su ícono y el texto literal lo dice. El texto del botón de ALT-02 usa surface sobre accent (contraste SALY 5.01:1 medido). Medidas estimadas a 390 px.
- Accesos directos con nombre (regla del dueño 01/12/2026: «los íconos tienen que tener el nombrecito, porque no van a saber de qué es»): `b_slot(items, labels)` dibuja cada acceso con su nombre debajo; en el inicio los nombres son textos literales del pedido `Acceso1`..`Acceso4` (todos o ninguno, si falta alguno se detiene con `RENDER_COPY_MISSING`). Sin esas claves el slot queda solo con íconos, como antes. En lienzos grandes (zoom ≥ 2) con accesos con nombre el ajuste puede reducir el contenido hasta 74 % (el texto sigue ≥ 26 px reales); en el resto el piso sigue en 82 %. El control de texto tapado mide ahora 5 puntos por texto (centro, extremos y franjas superior e inferior), así un texto cortado por la barra inferior ya no pasa.
- Set 12: aviso del sistema, componente `system_notice` (`b_system_notice`) con `state` y `detail` literales y `action` opcional (enlace textual). Regla del dueño 01/12/2026: si el cliente tiene un adelanto en proceso, el inicio lo avisa con un MENSAJE del sistema (estado, monto, tiempo estimado y acceso al seguimiento), nunca con una tarjeta de producto; el aviso desaparece cuando el abono se completa y el tiempo estimado lo da el sistema, no se inventa. Ficha de GPT: sin borde, sin sombra, sin flecha ni ilustración; monto pequeño en el texto, nunca en accent. Estilos: AV-01 franja sobre la tarjeta principal (recomendada por GPT), AV-02 línea dentro de la tarjeta principal tras el botón, AV-03 barra a todo el ancho bajo el encabezado. AV-04 (flotante) se descartó: en la prueba tapaba la ayuda. Tonos: normal (accent sobre tint), delay (warn sobre warn_bg) y error (danger sobre surface). Estilo o tono desconocido se detiene con `RENDER_NOTICE_STYLE_INVALID` / `RENDER_NOTICE_TONE_INVALID`. El estilo que use el inicio lo elige el dueño.
- Inicio SALY v2, layout `HOME_SALY_V2` (referencia enviada por el dueño el 01/12/2026, «yo lo veo mejor con este diseño»): logo a la izquierda y campana con punto a la derecha; saludo sin palabra verde; aviso de adelanto en proceso (`b_owner_notice`) como tarjeta crema (warn_bg) con ícono ámbar grande (warn), título, detalle y enlace verde con flecha, solo si el pedido trae `Aviso`, `AvisoDetalle` y `AvisoAccion` (todo o nada); tarjeta blanca del monto alineada a la izquierda con flecha, botón verde y fila de próximo descuento dentro de la tarjeta (`Descuento` y, opcional, `DescuentoFecha` a la derecha); 4 accesos solo con ícono de color y nombre (`Acceso1..4`, obligatorios); barra inferior con nombres (`Nav1..4`, obligatorios) y marca bajo el activo; `Ayuda` opcional. Este aviso REEMPLAZA a los estilos AV-01/02/03 de `system_notice`, que el dueño rechazó. La referencia trae un ícono azul en «Mi disponible»: SALY no tiene azul en su identidad, así que se usa el verde de la marca. Falta de una clave obligatoria: `RENDER_COPY_MISSING`.
- Inicio SALY v2 «vivo» (dueño 01/12/2026: «se ve muy opaco el nuestro»; medido contra su imagen): degradados de la propia identidad, del color vivo al oficial (verde `color.brand.primary` → verde oficial; dorado `color.accent.reward.yellow` → warn) en el botón (el centro y la base quedan en el verde oficial: contraste y control de color del botón intactos), en el ícono del aviso, el calendario y los accesos; tamaños de la referencia en base 390 (logo 38, saludo 30, título del aviso 18, monto 46, botón 48 de alto con texto 19, íconos de acceso 42 con nombre 14.5 en negrita); separación máxima entre bloques 22 px (el sobrante queda abajo, como en la referencia); barra inferior de 84 px con ícono activo relleno, nombres y marca. El marco del iPhone ocupa más del lienzo (92 % del ancho). Alta resolución: un pedido con 1170 × 2532 (tamaño real de iPhone) se dibuja con base 390 y sale nítido.
- Inicio SALY v2, pulido (dueño 01/12/2026 10:13: «terminemos para que la fábrica pueda ya generar bien todas las pantallas»): la tarjeta del monto ya no se estira para llenar la pantalla (`data-nogrow`, el ajuste respeta esa marca); fondo con degradado suave surface → bg; accesos con íconos de 46 px y trazo 2.6 (nuevo ícono `coins_stack` para «Mi disponible») y nombres en dos líneas alineados; logo 44 y campana 32; barra de estado con señal, wifi y batería dibujados (`b_status_ios`; marco del teléfono, no son textos del pedido).
- Ajuste fino tras comparar con la referencia (dueño 01/12/2026 10:34: íconos más gruesos, botón «difuminado», dorado oscuro, saludo muy grueso): íconos de acceso solo de trazo 1.9 sin relleno; botón sin sombra de brillo y con un degradado leve (`color-mix` 30 % del verde vivo arriba, verde oficial desde el 45 %); dorado más claro (amarillo de recompensas mezclado 70/30 con warn); saludo en peso 700. Toda pantalla SALY usa ahora la barra de estado dibujada (`b_status_ios`) y el mismo botón con degradado leve (piel); LF no cambia.
- Especificación visual del Home (dueño 01/12/2026 10:39, «Esto uso»; REEMPLAZA los degradados de las dos reglas anteriores): sin degradados en botones ni íconos; el único degradado es el fondo #FFFFFF → #F5FAFA. Botón sólido verde oficial, 50 de alto, radio 25, texto 19 peso 700, sin sombra; en toda pantalla SALY los botones de la piel son sólidos y sin sombra. Íconos de contorno trazo 2, sin relleno: accesos en #0B99E3 (Mi disponible), #008200 (Mis adelantos), #D69F0A (Saly Plus), #9C23FB (Saly Rewards); calendario verde; por eso HOME_SALY_V2 admite 4 acentos (`max_accents` de la receta, que el control de diseño lee). Aviso: fondo #FEF7E1, borde 1 px #F2E6BF, radio 20, ícono #D8A00A, detalle en una línea. Texto secundario #475569; separador #E2E8F0; sombra de tarjeta 0 4 16 rgba(8,22,49,.06), tarjeta radio 20 sin borde. Barra inferior: 84 de alto, radio 24 arriba, íconos 28 trazo 2, nombres 14, marca 48×4 bajo el activo. Tamaños: los puntos literales de la especificación dibujaban todo más chico que la imagen de referencia (probado: 32 % de pantalla vacía), así que se calibraron contra la imagen en base 390 (logo 44, campana 32, saludo 30/700, monto 46/700, accesos 38 con nombre 15/700, separación máxima 22). Los colores azul y morado no son de la identidad SALY: aprobados por el dueño con «Esto uso», pendientes de homologar en la identidad.
- Lenguaje del Home en todas las pantallas SALY (dueño 01/12/2026 10:55, «conforme»): sin círculos ni ondas decorativas (fondo #FFFFFF → #F5FAFA, único degradado); títulos de un solo color (sin palabra verde); barra inferior de la especificación (`b_nav_spec`: íconos de contorno 28 trazo 2, radio 24 arriba, marca 48 × 4 bajo el activo, 64 de alto) que reemplaza a la clásica; los nombres de la barra salen solo si el pedido trae `Nav1..4` (nunca se inventan). El mensaje con ícono (`b_inline_message`) usa bloques en flex para que el texto partido en dos líneas no se lea como tapado. Control de diseño: la franja de la barra de estado (60 px de diseño) escala con el zoom; antes, en alta resolución, las ondas decorativas tapaban huecos reales y el control los daba por buenos.
- **Piel aprobada SALY (30/11/2026, aprobada por el dueño):** todas las pantallas SALY se dibujan con el patrón de sus pantallas aprobadas del Drive: fondo blanco con mancha menta arriba a la derecha y onda verde abajo, barra de estado de iPhone, logo centrado cuando hay flecha de volver, título con la última palabra en verde, íconos dentro de cuadros menta, tarjetas con borde suave y monto héroe en tarjeta BLANCA (el dueño rechazó el 01/12 el fondo menta en la tarjeta del monto: le quita protagonismo). Se agrega una ilustración 3D aprobada junto al título (Solicitar, Verificar, Seguimiento, Composición) o en lugar del ícono del resultado (éxito y en proceso; los errores conservan su ícono). Las ilustraciones viven en `assets/saly/ill/` con `manifest.json` (SHA-256 verificado al dibujar, `RENDER_SKIN_ILL_SHA_MISMATCH`); reemplazadas el 30/11 por la biblioteca de ilustraciones de GPT (ver abajo). LF no cambia. La piel no agrega textos del pedido.
- **Ilustraciones por concepto (SALY, 30/11/2026):** las ilustraciones 3D son referenciales, no fijas (decisión del dueño). Las genera GPT en el estilo de las pantallas aprobadas, con fondo transparente; los originales están en Drive (`SALY_ILUSTRACIONES_3D_FABRICA`). La biblioteca `assets/saly/ill/manifest.json` (SALY_ILL_LIBRARY_V2) agrupa varias por concepto: `exito`, `en_proceso`, `verificacion`, `adelanto`, `error`, `premios`. Cada pantalla usa el concepto que le corresponde (Solicitar y Composición: adelanto; Verificar: verificacion; Seguimiento: en_proceso; Resultado: según `visual.icon`) y la imagen se elige de forma determinista con el `spec_sha256` del pedido: el mismo pedido siempre da la misma imagen y pedidos distintos varían. Si un concepto no tiene imágenes, la pantalla conserva su ícono. Los errores llevan la ilustración dentro de un círculo cálido. Para sumar ilustraciones: agregar el PNG y su SHA-256 al manifest; no se toca el código.
- **Marco de iPhone (SALY):** después de todos los controles (textos, contraste, CTA, design_qa), la pantalla validada se vuelve a capturar a doble resolución y se coloca dentro de un marco de iPhone con sombra, sobre el fondo del negocio, con el mismo tamaño de archivo pedido. El recibo guarda `frame: IPHONE_V1` y `screen_sha256` (la pantalla sin marco); `sha256` es el de la imagen final. LF no lleva marco.
- **Tallas por componente:** PENDIENTE. El dueño definió que los patrones van por componente y con talla, pero todavía no fijó qué es una talla; no inventarla.

El catálogo objetivo comprende 31 direcciones: 25 recuperadas conceptualmente y 6 reconstruidas por autorización expresa; la cobertura de originales no aumenta con sustitutos. La fidelidad visual respecto de las referencias originales no está demostrada. No confundir casos de Chromium con design_qa_v1 integral o referencias aprobadas. Los nuevos parámetros no sustituyen el sellado del pedido ni autorizan cambios de copy. Nunca activar estos cambios en pedidos previamente sellados sin contrato vigente que los admita.

## Identidad por negocio (no mezclar)

Cada negocio tiene su propia identidad. No mezclar tokens, logos, textos ni reglas de negocio. Los patrones genéricos y componentes visuales sí se reutilizan entre negocios; las recetas históricas con copy específico mantienen su contrato.

**Colores: solo tokens activos.** El spec trae `tokens`: todos los colores ACTIVOS del negocio, leídos de `saly.v_identity_current` con los alias `{..}` resueltos. El renderer asigna cada rol de diseño a un token (`THEME_ROLES` en `scripts/creative_patterns_v1.py`). No se escribe ningún color a mano. Si falta un token, se detiene con `RENDER_TOKEN_MISSING`.

| Rol | SALY (token) | LF (token) |
|---|---|---|
| Fondo | semantic.color.surface.subtle | warm_surface |
| Texto principal | semantic.color.text.primary | navy_core |
| Texto secundario | semantic.color.text.secondary | slate_text |
| Acento / módulo | module.plus / rewards / benefits | color_completed, gold_reward, purple_accent |
| CTA | cta_bg del pedido (= semantic.color.action.primary.bg) | green_action |
| Logo | Saly (saly.brand_assets id 9) | LF una línea; sobre navy, versión oscura (lf_design.brand_assets id 4) |
| Rasgos | tarjetas blancas, halo menta, opciones en fila | cabecera navy con tarjeta superpuesta, ruta con nodos, documento tangible |

## Estructura del pedido (control antes de dibujar)

Un pedido está bien armado cuando todo texto que se va a dibujar está escrito en `scope_json.literal_request`. Un texto compuesto con " · " cuenta parte por parte. El spec lo comprueba (`ORDER_STRUCTURE_V1_ALL_TEXT_LITERAL`) y si falla se detiene con `SALY_RENDER_ORDER_MALFORMED:<componentes>`:

- un monto o un botón que el pedido no trae no se inventa;
- un pedido así se corrige con un pedido nuevo que traiga esos textos, sin tocar el registro original;
- ejemplo: el pedido 22 dibujaba `S/ 575.00`, pero el dueño pidió `S/ [DISPONIBLE]`, y su botón no estaba escrito en el pedido.

Si un pedido requiere un layout no disponible, detenerse con `RENDER_LAYOUT_NOT_AVAILABLE`. Preferir composición genérica con identidad propia cuando el contrato esté habilitado; no reutilizar una receta histórica específica de otro negocio.

## Ejemplos aprobados

Cada ejemplo muestra qué se fija desde el spec y qué decide el layout.

1. **SALY · Solicitar adelanto (pedido 11, 390x844, `SOLICITAR_ADELANTO_V1`).**
   - Del spec: 12 textos exactos, CTA #008200 y logo asset 9.
   - Del layout:
     - el monto disponible va como héroe en una tarjeta blanca;
     - las tres opciones van en fila, con la recomendada seleccionada con borde verde y check (restricción sellada);
     - debajo, la tarifa con enlace secundario y un resumen comisión/restante;
     - el CTA va anclado abajo.
   - Registro: render_id 1, 390x844.
2. **SALY · Home compacto (pedido 22, 1086x1448, `HOME_COMPACTO_V1`).**
   - Del spec: saludo, disponible, monto, próximo descuento y ayuda.
   - Del layout:
     - una tarjeta única con monto, CTA «Solicitar adelanto» (de la jerarquía sellada) y descuento;
     - la fila de accesos y la navegación solo con iconos, porque la restricción prohíbe texto adicional;
     - solo verde #008200, navy y blanco.
   - Diseñado a 362 px con zoom 3. Registro: render_id 2.
3. **LF · Tu oferta (pedido 23, 390x844, `LF_TU_OFERTA_V1`).**
   - Del spec: 7 textos tomados textualmente del literal del pedido (verificados en BD), CTA #109044 y logo LF asset 4.
   - Del layout:
     - cabecera navy con el título;
     - la cuota como elemento dominante en una tarjeta superpuesta;
     - el total con menos peso (chip);
     - el traslado BBVA → Finanty como ruta con nodos;
     - la carta de no adeudo como documento con check antes del botón.

Para un ejemplo nuevo: seleccionar composición genérica o agregar una receta en `scripts/creative_patterns_v1.py` si realmente se necesita, probarlo localmente contra el spec real y compararlo lado a lado con los existentes del mismo negocio y de otro negocio, para comprobar que no se parece al de otro negocio.

## Layouts disponibles

| Layout | Negocio | Pedido | Tamaño |
|---|---|---|---|
| `SOLICITAR_ADELANTO_V1` | SALY | 11 | 390x844 |
| `HOME_COMPACTO_V1` | SALY | 22 | 1086x1448 |
| `LF_TU_OFERTA_V1` | LF | 23 | 390x844 |
| `FLOW_VERIFY_OTP_V1` | SALY / LF | 12 (y 19, estado de error) | 390x844 |
| `FLOW_RESULT_V1` | SALY / LF | 13, 15, 20 | 390x844 |
| `FLOW_TIMELINE_V1` | SALY / LF | 14, 16, 17 (y 21, con hoja) | 390x844 |
| `SOLICITAR_ADELANTO_V1` + `field_error` | SALY | 18 (estado de error de 11) | 390x844 |

### Recetas del flujo (claves de copy)

Cada clave lleva un texto literal del pedido. El dibujo que no es texto va en `visual`.

- **Verificación** (`FLOW_VERIFY_OTP_V1`):
  - claves: `Titulo`, `Subtitulo`, `Fila1..n` («Etiqueta  valor»), `OtpLabel`, `OtpTexto`, `OtpDestino`, `Error`, `ErrorDetalle`, `Reenvio`, `ReenvioAccion`, `CTA`;
  - visual: `otp_error`.
- **Resultado** (`FLOW_RESULT_V1`):
  - claves: `Titulo`, `Mensaje..Mensaje3`, `Fila1..n`, `FilaAccion`, `CTA`, `Enlace`;
  - visual: `icon` = `success` | `processing` | `error` | `field_error`.
- **Seguimiento** (`FLOW_TIMELINE_V1`):
  - claves: `Titulo`, `Subtitulo`, `Fila1..n`, `PasoNT`/`PasoND`, `NotaT`/`NotaV`, `Nota2`, `Hoja*`, `CTA`;
  - visual: `steps` = `done` | `active` | `pending` | `error` | `warn` por paso, `sheet`.
- **Sin botón:** si el pedido no trae `CTA` («Sin boton solido»), la pantalla no lleva botón y el renderer no lo exige.
- **Estados de error** (18, 19, 21): son la pantalla base en otro estado. Se dibujan con los textos de la base más los textos propios del estado. En la base de datos esos pedidos todavía no apuntan a su base (`variant_of_item_id` vacío); hay que corregirlo antes de habilitarlos.
