# Plan de P5: árbol de frentes

Medido el 21/12/2026 sobre main con el PR 6171 fusionado, más la conexión de P5 a los datos aprobados. Cada hoja tiene 5 controles: E existe, C la cadena P5 lo usa, P tiene prueba automática, R se vio en una corrida real, V lo validó Cristhian o lo respalda una fuente. Avance de hoja = controles en sí / 5; rama = promedio de sus hojas.

**Total: 51% (81 hojas).**

## 1 Entrada y entendimiento del pedido — 15%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 1.1 Pedido como brief (medio, objetivo, mensaje, tono, obligatorios) | 0% | `·····` | pedido = 1 frase; 4 de 10 elementos | definir el brief de P5 y sus campos |
| 1.2 Interpretar el pedido (texto a campos) | 0% | `·····` | order_from_request copia el texto tal cual como objetivo; público fijo | extraer campos del pedido |
| 1.3 Validar el pedido y preguntar lo que falta | 60% | `EC·R·` | solo revisa largo del texto | detener o preguntar si falta medio u objetivo |
| 1.4 Extracción determinista desde fuente oficial | 0% | `·····` | ver inventario_fuentes_v1 | leer de tabla, nada en archivos ni código |

## 2 Identidad de marca — 67%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 2.1 Fuente única en base de datos | 60% | `ECP··` | P5 lee la copia sellada de Supabase (57 aprobados SALY-001, con coral y lima), md5 igual a producción el 21/12; info y borde de Rewards pendientes | aprobar pendientes en Supabase (tu sí); corrida real |
| 2.2 Lectura determinista sin modelo | 100% | `ECPRV` | identity_context lee y sella el archivo de tokens sin modelo | lo mismo desde la base |
| 2.3 Identidad por canal o medio | 0% | `·····` | base: 164 elementos todos GLOBAL; visual.standard_activations 0; brandbook solo app, web, deck, social | reglas de identidad por medio |
| 2.4 Logos y activos | 100% | `ECPRV` | saly.brand_assets 8 logos aprobados; verified_logo_locator | elegir logo según fondo y medio |
| 2.5 Sello y aviso de cambios | 100% | `ECPRV` | P5_IDENTITY_SOURCE_CHANGED | - |
| 2.7 Coral de campaña en la paleta de P5 | 80% | `ECP·V` | coral y lima aprobados en Supabase (PR 6171) y ya en la copia que lee P5 | corrida real |
| 2.6 Extracción determinista desde fuente oficial | 60% | `ECP··` | saly_p5_official_sources_v1 + permiso de lectura (PR 6280) | refresco automático de la copia; ROLE_MAP y estructura aún en código/archivo |
| 2.8 Reglas de uso completas de coral y lima (definición de marca) | 80% | `ECP·V` | reglas en Supabase; viajan a todas las etapas y el juez las recibe; el CTA no ofrece ni acepta coral ni lima | corrida real |
| 2.9 Encargo a GPT: paletas sobre imágenes de ejemplo | 20% | `E····` | encargo listo (6 combinaciones, la 6.ª contraejemplo) | que lo lances en tu ChatGPT y lo revises |

## 3 Enriquecimiento — 70%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 3.1 Perfil de empresa | 80% | `ECPR·` | ficha v3 leída de Supabase (copia sellada, md5 igual); choque de comisión resuelto; 1 pendiente | completar tono; tramos de comisión desde S/ 700 y tope |
| 3.2 Banco de situaciones e insights | 100% | `ECPRV` | 9 situaciones validadas por el dueño; ruta situations=True | insights con estudio por situación en la base |
| 3.3 Principio del producto (billetera de emergencia) | 80% | `EC·RV` | product_principle en el banco; brand_guard con patrones | prueba automática del principio; llevarlo a la ficha |
| 3.4 Objetivo comercial | 20% | `E····` | orden v2 dice 'organizar un gasto cotidiano'; en la ruta P5 el objetivo se reemplaza por el texto del pedido | objetivo por pieza alineado al principio |
| 3.5 Extracción determinista desde fuente oficial | 60% | `ECP··` | ficha y cliente desde Supabase (copia sellada, PR 6280) | refresco automático; brief y objetivo siguen saliendo del texto |
| 3.6 Datos del cliente con convenio (B2B) | 60% | `ECP··` | saly.client_companies: Colegio Alto Huarango simulado, 37 datos (PR 6277); llega a todas las etapas | corrida real; comprobar que se usa (7.7) |
| 3.7 Comisión con IGV desde tabla (columna naranja) | 80% | `ECP·V` | P5 lee saly.commission_tiers y muestra «desde S/ 3.60 incluido IGV» solo con piece_kind de precio o de los más baratos; ningún otro monto pasa | corrida real; la tabla es parcial: faltan los tramos desde S/ 700 |
| 3.8 Momentos de campaña en tabla (dos niveles) | 80% | `ECP·V` | P5 recibe el propósito del momento con moment; los de empresa cliente exigen el cliente | definir formatos, CTA, tono y mensaje por momento; adquisición B2B espera el público empresa (16.3) |

## 4 Conocimiento del oficio publicitario — 50%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 4.1 Proceso de agencia y brief | 0% | `·····` | investigado 21/12, no cargado | llevarlo a la cadena |
| 4.2 Concepto e idea | 80% | `ECPR·` | etapa de idea antes de los textos: de 3 a 5 ideas con recursos creativos distintos y una elegida (scripts/saly_p5_idea_v1.py); los dos territorios la cuentan con dos recursos distintos; extracto de arte en estado CANDIDATO, no normativo | conocimiento de concepto propio de publicidad |
| 4.3 Copy (titular y cuerpo) | 80% | `ECPR·` | regla: titular nace de la situación; se prueban de 5 a 8 titulares por entradas distintas y el copy usa el elegido; revisión de lenguaje; control de cifras y cliente | oficio de titular y cuerpo (4.9) |
| 4.4 Dirección de arte y diagramación | 80% | `ECPR·` | plano con facetas; brandbook §7 fija un solo retrato | jerarquía y diagramación por medio |
| 4.5 Medios y formatos | 20% | `E····` | investigado 21/12: afiche, volante, WhatsApp, post en redes y banner en la app primero; díptico o tríptico, inserto en boleta, roll-up y email después; cada uno con forma propia | conocimiento y diseño propio por formato; formatos en tabla |
| 4.6 CTA | 80% | `ECP·V` | CTA como botón (FILLED, ACCENT_FILLED, OUTLINE); coral y lima bloqueados en el CTA, y con las reglas aprobadas ni el contrato ni la instrucción ofrecen el botón lima | tipos por medio en tabla; probar en corrida |
| 4.7 Legal y claims | 80% | `ECP·V` | legal secundario en código; corto en la pieza y completo en el copy de Instagram o Facebook, dentro en los demás medios; claim de comisión leído de commercial_rules, solo en piezas de precio | sustento de la comparación con la competencia |
| 4.9 Oficio en el copy y la estrategia | 0% | `·····` | las 6 fuentes de oficio solo llegan a las 3 etapas de arte; traza_v2 | dar oficio al copy y a la estrategia |
| 4.10 Comprobar que el oficio se aplicó, no solo que se declaró | 60% | `ECP··` | el juez del plano recibe las fuentes y lo declarado (APLICA/NO APLICA) y devuelve si hay varias NO APLICA genéricas | verlo en una corrida; sin regla dura a propósito |
| 4.8 Extracción determinista desde fuente oficial | 0% | `·····` | ver inventario_fuentes_v1 | leer de tabla, nada en archivos ni código |
| 4.11 WhatsApp de SALY para impresos desde tabla | 60% | `E·P·V` | saly.commercial_rules WHATSAPP_CTA_IMPRESO = 965 647 454, en la copia que lee P5; no se envía a la pieza digital | usarlo en el formato impreso; QR |
| 4.12 Variedad de CTA por formato | 60% | `EC··V` | OUTLINE suma a FILLED y ACCENT_FILLED en la ruta de situaciones | reglas por formato en tabla; prueba |

## 5 Transporte y optimización — 53%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 5.1 Cargar solo lo que cada etapa necesita | 0% | `·····` | prototipo en sandbox (218 vs 1.228 caracteres) | aplicar en la cadena |
| 5.2 Salidas compactas | 100% | `ECPRV` | plano y juez compactos en la ruta de situaciones | - |
| 5.3 Reglas revisadas en código | 80% | `ECP·V` | FORBIDDEN, RISKY y contabilidad de oficio en código | pasar más reglas a código |
| 5.4 Medir tiempo y consumo | 80% | `EC·RV` | tiempo por etapa en la corrida; 6 s + 5,2 s/KB | prueba automática del presupuesto de tiempo |
| 5.6 Ficha y cliente una sola vez por paquete | 60% | `ECP··` | lo repetido viaja una vez: 21.866 caracteres menos por etapa en exploración, selección y plano | verlo en una corrida real |
| 5.5 Extracción determinista desde fuente oficial | 0% | `·····` | ver inventario_fuentes_v1 | leer de tabla, nada en archivos ni código |

## 6 Etapas creativas — 64%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 6.1 Orden secuencial | 100% | `ECPRV` | situación, idea y titulares, copy, revisión, estrategia, arte, distribución, plano, juez, prompt | - |
| 6.2 Situación y estrategia | 100% | `ECPRV` | situación elegida del banco; la estrategia no puede cambiarla | decidir objetivo y tipo de CTA aquí (momentos de campaña) |
| 6.3 Copy y revisión de lenguaje | 100% | `ECPRV` | - | - |
| 6.4 Exploración y selección de arte | 80% | `ECPR·` | - | - |
| 6.5 Plano (blueprint) | 80% | `ECPR·` | la pieza del gas del 22/12 fue rechazada por parecer una diapositiva; su plano pasaba y ahora se detiene; cada pieza compone entre 3 y 6 distribuciones propias, el código las mide y el plano sale de la elegida | ejecutar según medio; corrida real en ChatGPT |
| 6.6 Corrección acotada y vuelta al copy | 60% | `ECP··` | juez del plano puede devolver al copy (2 vueltas) en la ruta de situaciones | verlo en una corrida |
| 6.8 Vuelta desde el juez de imagen al copy o la estrategia | 0% | `·····` | el juez de imagen solo vuelve a la exploración de arte; ni main ni PR 6171 vuelven al copy desde la imagen | permitir corregir copy o estrategia |
| 6.9 Al llegar al tope, entregar el mejor intento | 60% | `ECP··` | al agotar las 3 imágenes entrega la de menos fallas, marcada no aprobada; el plano agotado aún no | mejor intento cuando se agota el plano |
| 6.7 Extracción determinista desde fuente oficial | 0% | `·····` | ver inventario_fuentes_v1 | leer de tabla, nada en archivos ni código |

## 7 Juez y controles — 52%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 7.1 Controles deterministas | 100% | `ECPRV` | situación, CTA, legal, sellos; plano tipo diapositiva detenido antes de la imagen; carga de texto, logo y segundo dominante medidos; proporción medida sobre todo el lienzo, márgenes, tamaño en celular y texto que cabe en su caja; distribuciones que se parecen entre sí o a las últimas 5 piezas | medio, objetivo, tamaños por medio |
| 7.2 Juez creativo con modelo | 80% | `ECPR·` | 30 criterios, 50 s de 231 | solo criterios creativos |
| 7.3 Calibración del juez | 60% | `ECP··` | el código rechaza una revisión que cita otra pieza o que no nombra este plano; calibrado con 3 casos | set mayor de piezas buenas y malas; corrida real |
| 7.5 Juez del plano con el oficio usado | 60% | `ECP··` | solo en corridas con fuentes oficiales; antes, una lectura en frío que solo ve la pieza (scripts/saly_p5_cold_read_v1.py) y que el juez no puede contradecir con un PASS | corrida real; que otra conversación haga la lectura |
| 7.6 Revisión de estrategia y concepto | 0% | `·····` | el código exige ideas, titulares y recursos distintos, y que la estrategia no cambie la idea; nadie juzga todavía si la idea es buena; quien elige el territorio ya no recibe las razones del autor | juez o control para la idea |
| 7.7 Comprobar que se usaron los datos del cliente | 60% | `ECP··` | el copy B2B debe nombrar al cliente | uso de más datos del cliente que el nombre |
| 7.8 Comprobar cada dato contra la ficha | 60% | `ECP··` | cifras con fuente empresa deben estar en la ficha o el cliente; lo no numérico lo revisa el modelo | datos no numéricos |
| 7.4 Extracción determinista desde fuente oficial | 0% | `·····` | ver inventario_fuentes_v1 | leer de tabla, nada en archivos ni código |

## 8 Producción de la pieza — 36%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 8.1 Prompt de imagen | 80% | `ECPR·` | ya no pide al generador variar la composición ni agregar curvas fuera del plano; dice qué zonas de la foto deben quedar lisas | - |
| 8.2 Generación de imagen | 40% | `EC···` | nativa en su ChatGPT; corridas con stop_before_image; se lanza con una frase y la guía docs/saly_p5/chatgpt | corrida completa con imagen |
| 8.3 QA de imagen y texto visible | 60% | `ECP··` | preguntas de QA; OCR Tesseract; lugar y tamaño de cada parte contra el plano, contraste medido en los píxeles y primera mirada (scripts/saly_p5_image_check_v1.py); la corrección empieza por lo más grave y compara con el intento anterior | corrida real con imagen |
| 8.4 Render determinista por medio (impreso, QR) | 0% | `·····` | render determinista existe solo para pantallas de app (saly.creative_renders_v1: 7 layouts de app) | render para piezas publicitarias |
| 8.5 Extracción determinista desde fuente oficial | 0% | `·····` | ver inventario_fuentes_v1 | leer de tabla, nada en archivos ni código |

## 9 Evidencia, cierre y aprendizaje — 40%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 9.1 Sellos y repetición | 100% | `ECPRV` | replay revalida todo | - |
| 9.2 Guardado en Supabase | 20% | `E····` | storage_written falso en P5; tablas de la fábrica con 38 renders, último 7/12 | guardar corridas P5 |
| 9.3 Aprendizaje de errores | 40% | `E·P··` | saly.visual_learning_proposals_v44 0 filas; errores_ocurrencias 0 | registrar y aprender de rechazos |
| 9.4 Extracción determinista desde fuente oficial | 0% | `·····` | ver inventario_fuentes_v1 | leer de tabla, nada en archivos ni código |

## 10 Gobierno y entrega — 100%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 10.1 CI y pruebas | 100% | `ECPRV` | main 9f30713; PR 6280 con CI 44/44 | - |
| 10.2 PR y Merge Train | 100% | `ECPRV` | PR 6171 fusionado por el tren el 21/12 (2567809) y migración 20261221233847 aplicada y leída de vuelta | - |
| 10.3 PR 6171 al día con main | 100% | `ECPRV` | PR 6171 fusionado con CI verde | - |

## 11 Variedad y memoria entre piezas — 40%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 11.1 No repetir ideas ya usadas | 80% | `ECPR·` | prior_families en la cadena; titular y recurso creativo de las últimas 5 piezas registradas | historial real de piezas publicadas |
| 11.2 Serie o campaña de varias piezas | 0% | `·····` | P5 hace una pieza por corrida | piezas coherentes entre sí |

## 12 Accesibilidad y legibilidad — 60%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 12.1 Contraste y tamaños mínimos | 60% | `ECP··` | contraste en reglas de CTA (local) y qa_checks del motor | tamaños mínimos por medio |

## 13 Aprobación humana — 10%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 13.1 Decisiones del dueño registradas | 20% | `E····` | saly.creative_owner_decisions_v1 0 filas | registrar tu sí o no por pieza |
| 13.2 Extracción determinista desde fuente oficial | 0% | `·····` | ver inventario_fuentes_v1 | leer de tabla, nada en archivos ni código |

## 14 Seguridad de activos — 80%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 14.1 Logo y fotos fuera del repositorio | 80% | `EC·RV` | Zero-Leak del brandbook; rutas por variables de entorno en el motor | prueba automática en P5 |

## 15 Resultados después de publicar — 0%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 15.1 Medir qué piezas funcionan | 0% | `·····` | sin datos de desempeño | volver a P5 con lo que funcionó |

## 16 Productos y públicos — 20%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 16.1 Adelanto de sueldo para el trabajador | 80% | `ECPR·` | única oferta y público de P5 (AUDIENCE_FROM_REQUEST fijo) | - |
| 16.2 Rewards, Plus y Financiamiento | 0% | `·····` | no aparecen en P5 | conocimiento y piezas por producto |
| 16.3 Empresa y RR.HH. como público (B2B) | 0% | `·····` | P5 tiene el público fijo en trabajadores | piezas para vender a empresas |
| 16.4 Extracción determinista desde fuente oficial | 0% | `·····` | ver inventario_fuentes_v1 | leer de tabla, nada en archivos ni código |

## 17 Entrega y publicación — 0%

| Hoja | % | Controles | Evidencia | Falta |
|---|---|---|---|---|
| 17.1 Archivo final por medio (tamaño, exportación) | 0% | `·····` | P5 trabaja solo 1080x1350; debe cubrir los 5 formatos decididos | tamaño y exportación por formato |
| 17.2 Publicación y distribución | 0% | `·····` | sin flujo de publicación | cómo sale la pieza al canal |

---

## Plan para cerrar P5 — estructura v1 (21/12/2026)
Su decisión (21/12): primero cerrar P5, después integrar con la fábrica digital. El plan tiene huecos; hay parches, prueba y error e investigación dispersa. P5 necesita conocimiento porque crea sin estructura ni profesionalismo.

## Base investigada (una sola vez)
- Proceso de agencia: 24 etapas en 6 agencias de Londres, resumidas en 7 pasos: tarea, acuerdo de objetivos (brief), ideación, respuesta, validación interna, validación externa, decisión. Turnbull 2015. https://pure.port.ac.uk/ws/files/2010643/TURNBULL_2015_cright_JMC_The_Advertising_Creative_Process.pdf
- Brief creativo: 13 elementos (contexto, público, perfil, insight, objetivo y medida, mensaje único, conducta, tono, obligatorios, entregables y medios, plazo, presupuesto, aprobaciones). https://en.wikipedia.org/wiki/Creative_brief
- Planner: entiende a la persona y la marca para encontrar el insight. APG. https://www.apg.org.uk/single-post/2001/04/02/what-is-account-planning-and-what-do-account-planners-do-exactly
- Departamentos: cuentas, planificación, creativo (redactor + director de arte, la gran idea), producción, medios. https://journalism.university/advertising-and-public-relations/core-departments-advertising-agency-functions/
- Dupla redactor + director de arte desde Bernbach. https://en.wikipedia.org/wiki/William_Bernbach
- Conocimiento por etapas: cargar solo lo que la tarea necesita (progressive disclosure). Anthropic. https://www.anthropic.com/engineering/equipping-agents-for-the-real-world-with-agent-skills

## Primer dato medido
- El pedido de P5 es una frase de 175 caracteres y trae 4 de 10 elementos de un brief: falta medio, objetivo, mensaje único, insight, perfil y tono (diagnostico_brief_v1.py).

## Partes y orden
1. Diagnóstico: cada etapa de P5 frente al rol de agencia que le toca; qué de estos días se queda y qué fue parche.
2. Conocimiento del creativo profesional: qué sabe cada rol (planner, redactor, director de arte, medios, director creativo, legal) y qué etapa de P5 lo usa.
3. Estrategia de cómo entra ese conocimiento con el menor consumo (incluye la medición: el tiempo sigue a lo que escribe el modelo).
4. Fases para cerrar P5, cada una con su criterio de cierre y su prueba.

---

Cómo se mide: `saly_p5/arbol_frentes_v1/arbol_v7.py` en la carpeta del canal, sobre la rama del PR 6171; las hojas 2.1, 2.7, 2.8, 3.7, 3.8, 4.7, 4.11, 10.2 y 10.3 se actualizaron después del merge.
