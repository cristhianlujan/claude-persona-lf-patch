#!/usr/bin/env python3
"""Render determinista de pantallas SALY a PNG (sin modelo generativo).

Entrada: JSON con layout, copy literal por componente, tokens y logo oficial.
Salida: PNG exacto (width x height) + recibo JSON con hashes y checks.

Garantías que el render verifica por sí mismo (fallan cerrado):
- el logo usado tiene el SHA-256 aprobado y se compone sin redibujar;
- cada texto literal del contrato aparece íntegro en el DOM renderizado;
- el botón principal tiene exactamente el color del token oficial;
- el PNG tiene exactamente las dimensiones del contrato.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import re
import sys
from pathlib import Path







def crop_alpha(png: bytes) -> bytes:
    """Recorta solo el margen transparente del logo oficial; no altera sus píxeles."""
    import io
    from PIL import Image
    im = Image.open(io.BytesIO(png))
    if im.mode != "RGBA":
        return png
    box = im.getchannel("A").getbbox()
    if not box:
        return png
    out = io.BytesIO()
    im.crop(box).save(out, format="PNG")
    return out.getvalue()


DESIGN_PROBE_JS = r"""
() => {
  const vis = e => { const r = e.getBoundingClientRect(); const cs = getComputedStyle(e);
    return r.width > 0 && r.height > 0 && cs.visibility !== 'hidden' && cs.display !== 'none'; };
  const texts = [];
  for (const e of document.querySelectorAll('body *')) {
    if (!vis(e)) continue;
    const own = [...e.childNodes].some(n => n.nodeType === 3 && n.textContent.trim());
    if (!own) continue;
    if (e.classList.contains('sk-g')) continue;  // segunda tinta del mismo título: no es otro texto
    const r = e.getBoundingClientRect(); const cs = getComputedStyle(e);
    texts.push({fs: parseFloat(cs.fontSize) * (parseFloat(cs.zoom) || 1), top: r.top, bottom: r.bottom,
                color: cs.color, inCta: !!e.closest('#cta')});
  }
  const blocks = [];
  for (const e of document.querySelectorAll('body *')) {
    if (!vis(e)) continue;
    const r = e.getBoundingClientRect();
    if (r.width < 40 || r.height < 12 || r.height > 0.6 * window.innerHeight) continue;
    if (e.closest('.status')) continue;
    blocks.push({top: r.top, bottom: r.bottom});
  }
  const colors = new Set();
  for (const e of document.querySelectorAll('body *')) {
    if (!vis(e)) continue;
    const cs = getComputedStyle(e);
    for (const c of [cs.color, cs.backgroundColor, cs.borderTopColor]) colors.add(c);
    // los iconos (svg) también son color visible
    if (e.closest('svg') && cs.stroke && cs.stroke !== 'none') colors.add(cs.stroke);
  }
  const cta = document.querySelector('#cta');
  const navEl = document.querySelector('.nav');
  const zoom = parseFloat(getComputedStyle(document.querySelector('.z') || document.body).zoom) || 1;
  const navRect = navEl ? navEl.getBoundingClientRect() : null;
  const genericNav = !!navEl && !!navEl.dataset.navStyle;
  const hasBottomNav = !!navRect && navRect.bottom >= window.innerHeight - (genericNav ? 12 * zoom : 2);
  return {texts, blocks, colors: [...colors], cta: cta ? cta.getBoundingClientRect().toJSON() : null, hasBottomNav,
          navTop: genericNav && hasBottomNav ? navRect.top : null, h: window.innerHeight, w: window.innerWidth, zoom};
}
"""


def _rgb(c):
    m = re.match(r"rgba?\((\d+), (\d+), (\d+)(?:, ([0-9.]+))?\)", c or "")
    if not m or (m.group(4) is not None and float(m.group(4)) < 0.5):
        return None
    return tuple(int(m.group(i)) for i in (1, 2, 3))


def _is_chromatic(rgb):
    import colorsys
    h, l, s = colorsys.rgb_to_hls(*(v / 255 for v in rgb))
    return s > 0.35 and 0.15 < l < 0.85


def _hue_bucket(rgb):
    import colorsys
    h, _, _ = colorsys.rgb_to_hls(*(v / 255 for v in rgb))
    return int(h * 12) % 12


def _lum(rgb):
    def ch(v):
        v /= 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (ch(x) for x in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast_failures(img, boxes, minimum: float = 3.0):
    """Legibilidad: el texto de cada literal contra el fondo real del píxel bajo su caja."""
    bad = []
    W, H = img.size
    for b in boxes:
        col = _rgb(b["c"])
        if not col or b["w"] <= 0:
            continue
        x0, y0 = max(0, int(b["x"])), max(0, int(b["y"]))
        x1, y1 = min(W, int(b["x"] + b["w"])), min(H, int(b["y"] + b["h"]))
        if x1 - x0 < 2 or y1 - y0 < 2:
            bad.append(b["t"])
            continue
        # fondo real = color más frecuente dentro de la caja del texto
        bg = max(img.crop((x0, y0, x1, y1)).getcolors((x1 - x0) * (y1 - y0)))[1]
        l1, l2 = sorted((_lum(col), _lum(bg)), reverse=True)
        if (l1 + 0.05) / (l2 + 0.05) < minimum:
            bad.append(b["t"])
    return bad


def evaluate_design(probe: dict, spec: dict) -> dict:
    """Seis claves de design_qa_v1, medidas sobre la página renderizada. Mínimo 5."""
    H = probe["h"]
    body = [t for t in probe["texts"] if not t["inCta"]]
    sizes = sorted(t["fs"] for t in body)
    n = len(sizes)
    median = (sizes[n // 2] if n % 2 else (sizes[n // 2 - 1] + sizes[n // 2]) / 2) if sizes else 0
    top = sizes[-1] if sizes else 0
    heroes = [t for t in body if t["fs"] >= top * 0.8]
    chroma = {_hue_bucket(c) for c in map(_rgb, probe["colors"]) if c and _is_chromatic(c)}
    semantic = {c for c in map(_rgb, probe["colors"]) if c and _is_chromatic(c)}
    # mayor hueco vertical sin contenido entre la cabecera y el CTA
    cta = probe["cta"]
    limit = ((probe.get("navTop") if probe.get("navTop") is not None else H - 46 * probe.get("zoom", 1))
             if probe.get("hasBottomNav") else (cta["top"] if cta else H))
    # La franja de la barra de estado (60 px de diseño) escala con el zoom: en 1170 × 2532 son 180 px reales.
    top0 = 60.0 * probe.get("zoom", 1)
    spans = sorted((b["top"], b["bottom"]) for b in probe["blocks"] if b["top"] < limit and b["bottom"] > top0)
    gap, cur = 0.0, top0
    for t0, t1 in spans:
        if t0 > cur:
            gap = max(gap, t0 - cur)
        cur = max(cur, t1)
    gap = max(gap, limit - cur)
    # Límite de familias de tono: 3 por defecto; una receta puede declarar otro por decisión del dueño
    # (HOME_SALY_V2: 4, los cuatro colores de acceso de la especificación aprobada el 01/12/2026).
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import creative_patterns_v1 as _patterns
    max_acc = _patterns.RECIPES.get(spec.get("layout"), {}).get("max_accents", 3)
    keys = {
        "visual_anchor": (top >= 1.6 * median, f"héroe {top:.0f}px vs mediana {median:.0f}px (>=1.6x)"),
        "single_hero": (len(heroes) == 1, f"{len(heroes)} texto(s) >=80% del tamaño héroe"),
        "semantic_active_colors_min_2": (len(semantic) >= 2, f"{len(semantic)} colores cromáticos distintos"),
        "balanced_space": (gap <= 0.12 * H, f"hueco vertical máximo {gap:.0f}px = {gap / H:.0%} del alto (<=12%)"),
        "cta_anchored_or_not_applicable": (cta is None or probe.get("hasBottomNav") or H - cta["bottom"] <= 60,
                                           "sin CTA" if cta is None else ("no aplica: pantalla con barra inferior, CTA en la tarjeta héroe"
                                           if probe.get("hasBottomNav") else f"CTA a {H - cta['bottom']:.0f}px del borde (<=60)")),
        "max_3_accents": (len(chroma) <= max_acc, f"{len(chroma)} familias de tono (<={max_acc})"),
    }
    return {
        "schema_version": "DESIGN_QA_V1_MEASURED",
        "score": sum(1 for ok, _ in keys.values() if ok),
        "minimum": 5,
        "keys": {k: {"score": int(ok), "evidence": ev} for k, (ok, ev) in keys.items()},
    }


def _candidates(spec: dict, logo_b64: str):
    """Variantes de la biblioteca de patrones. Un layout sin receta no se dibuja."""
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import creative_patterns_v1 as patterns
    if spec["layout"] in patterns.RECIPES:
        for v in patterns.candidate_variants(spec):
            doc, literals = patterns.build(spec, logo_b64, v)
            yield v, doc, literals, patterns.FIT_JS
    else:
        raise SystemExit(f"RENDER_LAYOUT_NOT_AVAILABLE:{spec.get('layout')}")


# Marco de iPhone (patrón de las pantallas aprobadas SALY). Se aplica DESPUÉS de todos los controles, sobre la
# pantalla ya validada, y no cambia el tamaño del archivo pedido. Colores: solo tokens del negocio.
FRAME_BUSINESSES = ("SALY",)


def frame_iphone(screen, size, bg_hex, bezel_hex):
    from PIL import Image, ImageDraw, ImageFilter
    W, H = size
    k = 2  # dibujo a doble resolución y reducción final para bordes suaves
    rgb = lambda h: tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))
    canvas = Image.new("RGB", (W * k, H * k), rgb(bg_hex))
    sw, sh = screen.size
    margin_y, bez = 0.022 * H * k, 0.024 * W * k
    scale = min((W * k * 0.92 - 2 * bez) / sw, (H * k - 2 * margin_y - 2 * bez) / sh)
    iw, ih = int(sw * scale), int(sh * scale)
    pw, ph = iw + 2 * int(bez), ih + 2 * int(bez)
    x0, y0 = (W * k - pw) // 2, (H * k - ph) // 2
    rp = int(pw * 0.14)
    shadow = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(shadow).rounded_rectangle((x0 + 10 * k, y0 + 24 * k, x0 + pw - 10 * k, y0 + ph + 8 * k), rp, fill=90)
    shadow = shadow.filter(ImageFilter.GaussianBlur(22 * k))
    canvas.paste(Image.new("RGB", canvas.size, (8, 22, 49)), (0, 0), shadow)
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle((x0, y0, x0 + pw, y0 + ph), rp, fill=rgb(bezel_hex))
    d.rounded_rectangle((x0 + 2 * k, y0 + 2 * k, x0 + pw - 2 * k, y0 + ph - 2 * k), rp - 2 * k,
                        outline=(140, 147, 156), width=max(1, k))
    scr = screen.convert("RGB").resize((iw, ih), Image.LANCZOS)
    mask = Image.new("L", (iw, ih), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, iw, ih), int(rp - bez), fill=255)
    sx, sy = x0 + int(bez), y0 + int(bez)
    canvas.paste(scr, (sx, sy), mask)
    isw, ish = int(iw * 0.30), int(iw * 0.085)
    d.rounded_rectangle((sx + (iw - isw) // 2, sy + int(iw * 0.03), sx + (iw + isw) // 2, sy + int(iw * 0.03) + ish),
                        ish // 2, fill=(0, 0, 0))
    return canvas.resize((W, H), Image.LANCZOS)


def render(spec_path: Path, out_png: Path, out_receipt: Path) -> dict:
    import io
    from PIL import Image
    from playwright.sync_api import sync_playwright

    spec = json.loads(spec_path.read_text(encoding="utf-8"))
    if spec.get("logo_path"):
        logo = Path(spec["logo_path"]).read_bytes()
    else:
        logo = next((f.read_bytes() for f in sorted(Path(spec["logo_dir"]).rglob("*.png"))
                     if hashlib.sha256(f.read_bytes()).hexdigest() == spec["logo_sha256"]), b"")
    if hashlib.sha256(logo).hexdigest() != spec["logo_sha256"]:
        raise SystemExit("RENDER_LOGO_SHA_MISMATCH")
    logo_b64 = base64.b64encode(crop_alpha(logo)).decode()
    r, g, b = (int(spec["cta_bg"][i:i + 2], 16) for i in (1, 3, 5))

    results = []
    with sync_playwright() as p:
        try:
            browser = p.chromium.launch(channel=spec.get("chromium_channel") or None)
        except Exception:
            browser = p.chromium.launch()  # Chromium propio de Playwright si no hay Chrome del sistema
        page = browser.new_page(viewport={"width": spec["width"], "height": spec["height"]},
                                device_scale_factor=1)
        for variant, doc, literals, fit_js in _candidates(spec, logo_b64):
            page.set_content(doc, wait_until="load")
            page.evaluate("document.fonts.ready")
            if fit_js:
                page.evaluate(fit_js)
            found = page.eval_on_selector_all("[data-literal]", "els=>els.map(e=>e.dataset.literal)")
            text_boxes = page.eval_on_selector_all("[data-literal]", """els=>els.map(e=>{
              const r=e.getBoundingClientRect(); return {t:e.dataset.literal,x:r.left,y:r.top,w:r.width,h:r.height,
              c:getComputedStyle(e).color};})""")
            # Cada texto del pedido debe verse completo: dentro de la pantalla y sin otro elemento encima
            # (p. ej. la barra inferior o el botón anclado tapando un bloque).
            hidden = page.eval_on_selector_all("[data-literal]", """els=>els.filter(e=>{
              const r=e.getBoundingClientRect();
              if (r.width<1||r.height<1||r.top<0||r.left<0||r.bottom>innerHeight+0.5||r.right>innerWidth+0.5) return true;
              const pts=[[.5,.5],[.1,.5],[.9,.5],[.5,.15],[.5,.85]].map(([a,b])=>document.elementFromPoint(r.left+r.width*a,r.top+r.height*b));
              return pts.some(h=>!h||!e.contains(h));
            }).map(e=>e.dataset.literal)""")
            # Pantalla sin botón (el pedido no trae "CTA", p. ej. "Sin boton solido"): no hay #cta que medir.
            has_cta = "CTA" in spec["copy"]
            n_cta = page.locator("#cta").count()
            cta_css = page.eval_on_selector("#cta", "e=>getComputedStyle(e).backgroundColor") if n_cta else None
            box = page.locator("#cta").bounding_box() if n_cta else None
            logo_ok = page.eval_on_selector("#logo", "e=>e.complete && e.naturalWidth>0")
            assets_ok = page.eval_on_selector_all("img:not(#logo)", "els=>els.every(e=>e.complete && e.naturalWidth>0)")
            probe = page.evaluate(DESIGN_PROBE_JS)
            png = page.screenshot(full_page=False, type="png")
            img = Image.open(io.BytesIO(png))
            px = img.convert("RGB").getpixel((int(box["x"] + 8), int(box["y"] + box["height"] / 2))) if box else None
            errors = []
            if has_cta != bool(n_cta):
                errors.append(f"RENDER_CTA_PRESENCE_MISMATCH:copy={has_cta},dom={n_cta}")
            if hidden:
                errors.append(f"RENDER_TEXT_OCCLUDED:{hidden!r}")
            missing = [t for t in literals if t not in found]
            if missing:
                errors.append(f"RENDER_LITERAL_MISSING:{missing!r}")
            if n_cta and cta_css != f"rgb({r}, {g}, {b})":
                errors.append(f"RENDER_CTA_COLOR_MISMATCH:{cta_css}")
            if n_cta and px != (r, g, b):
                errors.append(f"RENDER_CTA_PIXEL_MISMATCH:{px}")
            if not logo_ok:
                errors.append("RENDER_LOGO_NOT_LOADED")
            if not assets_ok:
                errors.append("RENDER_ASSET_NOT_LOADED")
            if img.size != (spec["width"], spec["height"]):
                errors.append(f"RENDER_SIZE_MISMATCH:{img.size}")
            low = contrast_failures(img.convert("RGB"), text_boxes)
            if low:
                errors.append(f"RENDER_TEXT_CONTRAST_FAIL:{low!r}")
            qa = evaluate_design(probe, spec)
            gap = float(re.search(r"máximo (\d+)px", qa["keys"]["balanced_space"]["evidence"]).group(1))
            results.append({"variant": variant, "png": png, "doc": doc, "errors": errors, "qa": qa,
                            "gap": gap, "px": px, "literals": len(literals), "size": img.size})
        browser.close()

    valid = [x for x in results if not x["errors"] and x["qa"]["score"] >= 5]
    summary = [{"variant": x["variant"], "design_qa_score": x["qa"]["score"], "max_gap_px": x["gap"],
                "errors": x["errors"]} for x in results]
    if not valid:
        hard = [e for x in results for e in x["errors"]]
        if hard and all(x["errors"] for x in results):
            raise SystemExit(hard[0])
        raise SystemExit("RENDER_DESIGN_QA_FAILED:" + json.dumps(
            {"candidates": summary, "best": max(results, key=lambda x: x["qa"]["score"])["qa"]}, ensure_ascii=False))
    best = max(valid, key=lambda x: (x["qa"]["score"], -x["gap"], -ord(x["variant"][0])))
    screen_sha = hashlib.sha256(best["png"]).hexdigest()
    framed = None
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import creative_patterns_v1 as patterns
    if patterns.business_of(spec) in FRAME_BUSINESSES:
        t = patterns.theme_of(spec)
        with sync_playwright() as p:
            try:
                browser = p.chromium.launch(channel=spec.get("chromium_channel") or None)
            except Exception:
                browser = p.chromium.launch()
            page = browser.new_page(viewport={"width": spec["width"], "height": spec["height"]}, device_scale_factor=2)
            page.set_content(best["doc"], wait_until="load")
            page.evaluate("document.fonts.ready")
            page.evaluate(patterns.FIT_JS)
            hi = Image.open(io.BytesIO(page.screenshot(full_page=False, type="png")))
            browser.close()
        buf = io.BytesIO()
        frame_iphone(hi, (spec["width"], spec["height"]), t["bg"], t["ink"]).save(buf, format="PNG", optimize=True)
        framed = buf.getvalue()
        best = dict(best, png=framed)

    out_png.write_bytes(best["png"])
    receipt = {
        "schema_version": "SALY_DETERMINISTIC_RENDER_RECEIPT_V1",
        "layout": spec["layout"],
        "variant": best["variant"],
        "selection": "MAX_DESIGN_QA_THEN_MIN_GAP",
        "candidates": summary,
        "sha256": hashlib.sha256(best["png"]).hexdigest(),
        "bytes": len(best["png"]),
        "width": best["size"][0],
        "height": best["size"][1],
        "logo_sha256": spec["logo_sha256"],
        "cta_pixel_rgb": list(best["px"]) if best["px"] else None,
        "literals_checked": best["literals"],
        "literals_missing": 0,
        "html_sha256": hashlib.sha256(best["doc"].encode()).hexdigest(),
        "design_qa": best["qa"],
        "frame": "IPHONE_V1" if framed else None,
        "screen_sha256": screen_sha,
    }
    if "--all-variants" in sys.argv:
        for x in results:
            out_png.with_name(f"{out_png.stem}_{x['variant']}.png").write_bytes(x["png"])
    out_receipt.write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return receipt


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("spec")
    ap.add_argument("out_png")
    ap.add_argument("out_receipt")
    ap.add_argument("--all-variants", action="store_true", help="guardar también las variantes no elegidas")
    a = ap.parse_args(argv)
    print(json.dumps(render(Path(a.spec), Path(a.out_png), Path(a.out_receipt)), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
