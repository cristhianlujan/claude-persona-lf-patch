# SALY — Manual operativo de identidad v1

**Dirección:** Confianza inteligente para tu progreso.

**Base aprobada:** v0.4.6 · 14/12/2026.

**Estado:** dirección aprobada por propietario; implementación P4 candidata de sandbox, sin activación productiva.

## 1. Posicionamiento
SALY conecta disponibilidad salarial, claridad y progreso personal. Para trabajadores: autonomía sin fricción; para Finanzas y RR. HH.: visibilidad, integración y trazabilidad. Tono claro, humano, concreto; no prometer beneficios financieros sin sustento contractual y medición.

## 2. Identidad fija
Activo obligatorio `01_SALY_PRINCIPAL_TRANSPARENTE.png`. SHA-256 `5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995`. No redibujar, recolorear, deformar, recortar bytes ni generar el logo con IA. Mantener proporción y zona libre; usar escala CSS proporcional. Sin SVG maestro oficial acreditado; el Arco SALY es un recurso gráfico independiente, no un sustituto del logotipo.

## 3. Arquitectura cromática 80-15-5
| Rol | HEX | Uso |
|---|---|---|
| Lienzo | #FFFFFF | Dominante |
| Superficie técnica | #F6F8FA | Tarjetas |
| Borde | #DCE4E8 | 1 px |
| Tinta | #0F1E2E | Titulares y cifras, nunca fondos |
| Tinta secundaria | #475569 | Texto auxiliar |
| Ancla | #00C853 | Progreso e iconos |
| CTA | #008200 | Botón, texto #FFFFFF |
| Coral humano | #F26B52 | Foco B2C |
| Lima eléctrico | #B8F227 | Foco B2B |

Objetivo compositivo 80% superficies luminosas, 15% tinta, 5% foco; máximo 10% focal como tolerancia de diseño (no suma simultánea de porcentajes máximos). No se declara medición exacta de área. Máximo un acento secundario por campaña; verde core no cuenta como secundario. Cero fondos oscuros (`dark_surface_max=0.0`). Fotografías y logo quedan fuera del análisis de fondos CSS. Coral para texto grande, no texto pequeño sobre blanco; verde ancla/lima no usar para texto pequeño sobre blanco. Contraste de texto normal objetivo 4.5:1 y grande 3:1; no se afirma conformidad WCAG completa. CTA verde oscuro con blanco. Evitar grandes superficies pastel.

## 4. Tipografía y geometría
Inter 400/500/600/700; números tabulares, base 8 px, radios 8/12/14 px y 9999 px solo cápsulas. Los renders aprobados son referencias visuales, no una prueba de fuente Inter instalada ni de conformidad exacta con todos los tokens; validar migración antes de activar. No usar curvas de esquina decorativas fuera del recurso Arco SALY.

## 5. Gramática Arco SALY
Sonrisa abierta hacia arriba: extremos elevados y centro inferior en coordenadas SVG. Ejemplo `M 24 220 C 160 410, 342 440, 500 230`. Prohibido el puente invertido, rotación de 180°, deformación del logo y curvas ornamentales sin función. Trazo grueso de extremos redondeados, detrás del retrato; no tapar rostro ni texto. Social coral; Web lima con verde core; Slide verde core; móvil arco verde al 10% únicamente en saludo. No simular isotipo oficial con este trazo.

## 6. Contrato de canales
### App móvil — 390 × 844, sin fotografías
Orden congelado: logo izquierdo y campana derecha; «Hola, Cristhian» y «Tu control financiero, siempre claro»; arco sutil superior derecho; tarjeta blanca de liquidez con información, `S/ 1,200` y CTA de ancho completo; resumen en tres columnas (28 nov, S/ 350, cómo se calcula); «Descubre más en Saly» con Plus, Rewards y Beneficios; navegación Inicio, Historial, Explorar, Perfil. No alterar estructura por campañas. Plus #E8F8ED/#00A846; Rewards #FDF6E2 (superficie), #F5E4B3 (borde), #F59E0B (icono); Beneficios #F5EDFF/#7C3AED; Info #EFF8FF/#0284C7. Los tintes son exclusivos de microcomponentes de producto. La superficie y el icono Rewards coinciden con la App congelada. El borde tokenizado #F5E4B3 es el objetivo para la implementación; la maqueta congelada conserva el borde común #DCE4E8. No se modifica el PNG aprobado.

### Web B2B — 1440 × 900
Titular de liquidez integrada, «Progreso real» en CTA verde, tres métricas con borde, validación en tres pasos, foto en arco lima/core y CTA demo. Mantener espacio para tarjetas y texto. 100%, -48% y S/0 son datos de demostración hasta sustento comercial.

### Deck ejecutivo — 1600 × 900
Propuesta de liquidez inmediata para el equipo; tarjetas blancas, foco verde y retrato. La afirmación «sin impactar tu flujo de caja» requiere validar el modelo de fondeo y condiciones del cliente antes de publicación.

### Social — 1080 × 1350
Fondo blanco; énfasis «avanzar hoy.» coral, arco coral ascendente, comisión ilustrativa y CTA verde. Mantener texto separado del retrato; contraste del énfasis grande validable por pieza. No usar lima simultáneamente.

## 7. Fotografía y composición
Reutilizar `saly_workforce_daylight.png` (retrato sintético de estilo documental, no testimonio de persona real). Transparencia, luz neutra, anclaje CSS `bottom:0` dentro del contenedor en Web, Slide y Social. No alterar logo ni fotografía en este cierre. Evitar halos visibles, recortes de texto y superposición de tarjetas; confirmar visualmente a resolución nativa. Zero-Leak: el repositorio público admite exclusivamente código y declaraciones. Logo, retrato, PNG, HTML renderizados y recibos locales permanecen fuera del repositorio. El SDK exige rutas locales externas mediante SALY_LOGO_PATH, SALY_PHOTO_PATH, SALY_IDENTITY_LOCK_PATH y SALY_OUTPUT_DIR; el navegador sirve los activos desde memoria local sin acceso externo. Ejecutar renderer.py y luego qa_checks.py con las mismas variables. Chromium local en /usr/bin/chromium (opcional SALY_CHROMIUM_PATH).

## 8. QA, gobernanza y liberación
Reproducir HTML/CSS/SVG con Playwright local, comprobar identidad por SHA-256, resolución, activos, fondos, anclaje, recortes y readback de PNG. No confundir QA local con juicio independiente o autoridad del Harness. Conservar evidencia, hashes y manifiesto. El presupuesto 80-15-5 es una guía compositiva pendiente de medición objetiva, la auditoría actual comprueba un subconjunto DOM. P4 no modifica producción ni main. Acreditar publicación comercial, métricas, tipografía y contraste antes de despliegue. Cambios posteriores a la maqueta congelada requieren aprobación expresa.
