---
name: creative-factory
description: Genera la imagen (PNG) de un pedido gráfico SALY autorizado, por el canal directo de render, en menos de 2 minutos y sin PR. Usar cuando se pida generar, regenerar o revisar la imagen de un pedido de la Fábrica Digital.
---

# Fábrica Digital SALY — skill v1.0 (30/11/2026)

Esta es la única instrucción vigente. Las versiones v0.5–v0.17 están en `ARCHIVE.md` y no se aplican.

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
   - el logo es el oficial (asset 9) y el CTA usa el color oficial.
5. **Entregar** la imagen al dueño con una línea de contexto.

Un pedido a la vez. Una imagen por pedido. No continuar con otro pedido sin orden del dueño.

## Si algo falla

- El render falla cerrado (`RENDER_LITERAL_MISSING`, `RENDER_LOGO_SHA_MISMATCH`, `RENDER_CTA_COLOR_MISMATCH`, `RENDER_CTA_PIXEL_MISMATCH`, `RENDER_SIZE_MISMATCH`, `RENDER_LAYOUT_NOT_AVAILABLE`): no se registra nada. Reportar el código literal.
- `RENDER_LAYOUT_NOT_AVAILABLE`: ese tipo de pantalla todavía no tiene plantilla. Agregarla en `scripts/saly_creative_render_v1.py` con **un** PR estructural, que se hace una sola vez por tipo de pantalla.
- Error de la Edge o de la BD (`DB_RPC_FAILED:…`, `OIDC_…`): reportar el código literal y no reintentar con otra ruta.

## Prohibido

- Registrar una imagen con SHA, referencia o QA escritos a mano o en una migración. La única evidencia válida es la que calcula la Edge desde los bytes (`EDGE_COMPUTED_FROM_BYTES`). Ver EKB `SALY-CREATIVE-CLOSURE-WITHOUT-MATERIAL-ARTIFACT-20261130-001`.
- Abrir un PR por cada imagen o por cada paso operativo.
- Usar el generador de imágenes del chat como sustituto del canal.
- Declarar una imagen terminada sin el registro en `saly.creative_renders_v1` y sin el QA del paso 4.

## Layouts disponibles

| Layout | Pedido | Tamaño |
|---|---|---|
| `SOLICITAR_ADELANTO_V1` | 11 | 390x844 |
| `HOME_COMPACTO_V1` | 22 | 1086x1448 |
