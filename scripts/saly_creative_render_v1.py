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
import html
import json
import re
import sys
from pathlib import Path

LAYOUTS = {}


def layout(name):
    def deco(fn):
        LAYOUTS[name] = fn
        return fn
    return deco


def esc(s: str) -> str:
    return html.escape(s, quote=True)


def split_amount(text: str) -> tuple[str, str]:
    """'S/ 299 Recomendado' -> ('S/ 299', 'Recomendado'); exacto al reunir con un espacio."""
    m = re.fullmatch(r"(S/ [0-9][0-9.,]*) (.+)", text)
    if not m:
        raise SystemExit(f"RENDER_COPY_PATTERN_UNSUPPORTED:{text!r}")
    return m.group(1), m.group(2)


def split_sep(text: str, sep: str) -> tuple[str, str]:
    if text.count(sep) != 1:
        raise SystemExit(f"RENDER_COPY_PATTERN_UNSUPPORTED:{text!r}")
    a, b = text.split(sep)
    return a, b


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


BASE_CSS = """
*{box-sizing:border-box;margin:0;padding:0}
html,body{width:%(w)dpx;height:%(h)dpx;overflow:hidden}
body{font-family:'Inter','DM Sans',sans-serif;background:#F6F8F7;color:#0B1240;
 -webkit-font-smoothing:antialiased;position:relative}
.status{height:47px;display:flex;align-items:center;justify-content:space-between;
 padding:0 28px;font-size:15px;font-weight:600}
.status .r{display:flex;gap:6px;align-items:center}
.bar{display:inline-block;width:17px;height:11px;border-radius:2px;background:#0B1240}
.bat{display:inline-block;width:25px;height:12px;border:1.5px solid #0B1240;border-radius:3px;position:relative}
.bat:after{content:'';position:absolute;left:1.5px;top:1.5px;width:17px;height:6px;background:#0B1240;border-radius:1px}
"""


@layout("SOLICITAR_ADELANTO_V1")
def solicitar_adelanto(spec: dict, logo_b64: str):
    c = spec["copy"]
    disp_label, disp_amount = split_sep(c["Disponible"], ": ")
    opts = []
    for key in ("Emergencia", "Recomendado", "Maximo"):
        amount, label = split_amount(c[key])
        opts.append((key, amount, label))
    otro_label, otro_val = split_sep(c["OtroMonto"], " · ")
    com_label, com_val = split_sep(c["Comision"], "  ")
    res_label, res_val = split_sep(c["Restante"], "  ")
    brand, cta_bg, cta_fg = spec["brand"], spec["cta_bg"], spec["cta_fg"]
    # Restricción sellada del pedido: "S/ 299 Recomendado debe quedar seleccionado con check".
    selected = spec.get("selected", "Recomendado")
    if selected not in ("Emergencia", "Recomendado", "Maximo"):
        raise SystemExit(f"RENDER_SELECTED_OPTION_INVALID:{selected!r}")

    opt_html = ""
    for key, amount, label in opts:
        sel = key == selected
        opt_html += (
            f'<div class="opt{" sel" if sel else ""}" data-literal="{esc(amount + " " + label)}">'
            + ('<span class="chk">&#10003;</span>' if sel else "")
            + f'<div class="oa">{esc(amount)}</div><div class="ol">{esc(label)}</div></div>'
        )

    css = BASE_CSS % {"w": spec["width"], "h": spec["height"]} + f"""
.head{{display:flex;align-items:center;justify-content:space-between;padding:14px 20px 0}}
.head img{{height:28px;width:auto}}
.t{{font-size:24px;font-weight:800;letter-spacing:-.4px;margin:22px 20px 0}}
.hero{{margin:16px 20px 0;padding:22px 22px;border-radius:20px;background:#fff;
 box-shadow:0 6px 16px rgba(8,22,49,.08);position:relative;overflow:hidden}}
.hero:before{{content:'';position:absolute;right:-40px;top:-40px;width:140px;height:140px;
 border-radius:50%;background:{brand};opacity:.10}}
.hero .l{{font-size:13px;color:#5A6378;font-weight:500}}
.hero .a{{font-size:38px;font-weight:800;color:{cta_bg};letter-spacing:-.5px;margin-top:2px}}
.q{{margin:28px 20px 12px;font-size:17px;font-weight:700}}
.opts{{display:flex;gap:10px;padding:0 20px}}
.opt{{flex:1;background:#fff;border:1.5px solid #E2E7EE;border-radius:16px;padding:18px 8px;
 text-align:center;position:relative}}
.opt.sel{{border:2px solid {cta_bg};background:#EFFAF2;box-shadow:0 4px 12px rgba(0,130,0,.12)}}
.opt .oa{{font-size:17px;font-weight:800}}
.opt .ol{{font-size:12px;color:#5A6378;margin-top:3px;font-weight:500}}
.opt.sel .ol{{color:{cta_bg};font-weight:700}}
.chk{{position:absolute;top:-9px;right:-7px;width:22px;height:22px;border-radius:50%;
 background:{cta_bg};color:#fff;font-size:13px;font-weight:800;line-height:22px;text-align:center}}
.lbl{{margin:24px 20px 8px;font-size:13px;font-weight:600;color:#5A6378}}
.inp{{margin:0 20px;height:54px;border-radius:14px;background:#fff;border:1.5px solid #E2E7EE;
 display:flex;align-items:center;padding:0 16px;font-size:17px;font-weight:700}}
.fee{{margin:12px 20px 0;font-size:12.5px;color:#5A6378;line-height:1.45}}
.fee a{{color:{cta_bg};font-weight:700;text-decoration:underline}}
.sum{{margin:22px 20px 0;background:#fff;border-radius:16px;padding:4px 16px;
 box-shadow:0 4px 12px rgba(8,22,49,.06)}}
.row{{display:flex;justify-content:space-between;align-items:center;height:52px;font-size:14.5px}}
.row+.row{{border-top:1px solid #EEF1F5}}
.row .v{{font-weight:800;font-size:15px}}
.row.rest .v{{color:{cta_bg}}}
.cta{{position:absolute;left:20px;right:20px;bottom:34px;height:52px;border-radius:14px;
 background:{cta_bg};color:{cta_fg};font-size:17px;font-weight:700;display:flex;
 align-items:center;justify-content:center}}
.home{{position:absolute;left:50%;bottom:8px;transform:translateX(-50%);width:134px;height:5px;
 border-radius:3px;background:#0B1240}}
"""
    body = f"""
<div class="status"><span></span><span class="r"><span class="bar"></span><span class="bat"></span></span></div>
<div class="head"><img id="logo" src="data:image/png;base64,{logo_b64}" alt="Saly"></div>
<div class="t" data-literal="{esc(c['Title'])}">{esc(c['Title'])}</div>
<div class="hero" data-literal="{esc(c['Disponible'])}"><div class="l">{esc(disp_label)}:</div>
 <div class="a">{esc(disp_amount)}</div></div>
<div class="q" data-literal="{esc(c['Pregunta'])}">{esc(c['Pregunta'])}</div>
<div class="opts">{opt_html}</div>
<div class="lbl" data-literal="{esc(c['OtroMonto'])}">{esc(otro_label)}</div>
<div class="inp">{esc(otro_val)}</div>
<div class="fee"><span data-literal="{esc(c['Tarifa'])}">{esc(c['Tarifa'])}</span><br>
 <a data-literal="{esc(c['Tarifario'])}">{esc(c['Tarifario'])}</a></div>
<div class="sum"><div class="row" data-literal="{esc(c['Comision'])}"><span>{esc(com_label)}</span><span class="v">{esc(com_val)}</span></div>
 <div class="row rest" data-literal="{esc(c['Restante'])}"><span>{esc(res_label)}</span><span class="v">{esc(res_val)}</span></div></div>
<div class="cta" id="cta" data-literal="{esc(c['CTA'])}">{esc(c['CTA'])}</div>
<div class="home"></div>
"""
    doc = f"<!DOCTYPE html><html lang='es'><head><meta charset='utf-8'><style>{css}</style></head><body>{body}</body></html>"
    return doc, list(c.values()), (spec["width"] // 2, spec["height"] - 40)


@layout("HOME_COMPACTO_V1")
def home_compacto(spec: dict, logo_b64: str):
    """Home compacto SALY. Diseño en 362 px CSS y zoom 3 -> 1086x1448.

    Jerarquía sellada (RUN 22): logo y saludo; tarjeta única con disponible, CTA
    'Solicitar adelanto' y próximo descuento; fila de accesos (slot variable, solo
    iconos); ayuda por chat; navegación inferior (solo iconos: sin textos adicionales).
    """
    c = spec["copy"]
    cta_label = "Solicitar adelanto"  # literal de la jerarquía sellada: "CTA Solicitar adelanto"
    z = 3
    w, h = spec["width"] / z, spec["height"] / z
    cta_bg, cta_fg, brand = spec["cta_bg"], spec["cta_fg"], spec["brand"]
    ico = lambda path: (f'<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="#0B1240" '
                        f'stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">{path}</svg>')
    icons = [
        '<rect x="3" y="6" width="18" height="12" rx="2"/><path d="M3 10h18"/>',
        '<path d="M4 7h16M4 12h16M4 17h10"/>',
        '<circle cx="12" cy="12" r="8"/><path d="M12 8v4l3 2"/>',
        '<path d="M12 3l8 4v5c0 5-3.5 8-8 9-4.5-1-8-4-8-9V7z"/>',
    ]
    nav = [
        '<path d="M4 11l8-7 8 7v9H4z"/>',
        '<rect x="4" y="4" width="16" height="16" rx="3"/><path d="M8 12h8"/>',
        '<path d="M5 5h14v10H8l-3 3z"/>',
        '<circle cx="12" cy="8" r="4"/><path d="M4 20c1.5-4 5-5 8-5s6.5 1 8 5"/>',
    ]
    css = f"""
*{{box-sizing:border-box;margin:0;padding:0}}
html,body{{width:{spec['width']}px;height:{spec['height']}px;overflow:hidden;background:#F6F8F7}}
.z{{zoom:{z};width:{w}px;height:{h}px;position:relative;font-family:'Inter','DM Sans',sans-serif;
 color:#0B1240;-webkit-font-smoothing:antialiased}}
.top{{display:flex;align-items:center;justify-content:space-between;padding:16px 18px 0}}
.top img{{height:22px}}
.hi{{font-size:20px;font-weight:800;letter-spacing:-.3px;margin:14px 18px 0}}
.card{{margin:12px 18px 0;background:#fff;border-radius:20px;padding:16px 16px 14px;
 box-shadow:0 6px 16px rgba(8,22,49,.08);position:relative;overflow:hidden}}
.card:before{{content:'';position:absolute;right:-36px;top:-36px;width:110px;height:110px;border-radius:50%;
 background:{cta_bg};opacity:.08}}
.lab{{font-size:12px;color:#5A6378;font-weight:500}}
.amt{{font-size:30px;font-weight:800;color:{cta_bg};letter-spacing:-.5px;margin-top:2px}}
.cta{{margin-top:12px;height:42px;border-radius:12px;background:{cta_bg};color:{cta_fg};font-size:14px;
 font-weight:700;display:flex;align-items:center;justify-content:center}}
.next{{margin-top:10px;font-size:11.5px;color:#5A6378;font-weight:500;text-align:center}}
.acc{{display:flex;justify-content:space-between;margin:14px 18px 0}}
.acc div{{width:72px;height:56px;border-radius:14px;background:#fff;display:flex;align-items:center;
 justify-content:center;box-shadow:0 3px 10px rgba(8,22,49,.05)}}
.help{{margin:14px 18px 0;background:#EFFAF2;border-radius:14px;padding:12px 14px;font-size:12.5px;
 font-weight:600;display:flex;align-items:center;gap:10px}}
.nav{{position:absolute;left:0;right:0;bottom:0;height:54px;background:#fff;display:flex;
 justify-content:space-around;align-items:center;border-top:1px solid #EEF1F5}}
.nav div:first-child svg{{stroke:{cta_bg}}}
"""
    acc = "".join(f"<div>{ico(i)}</div>" for i in icons)
    navh = "".join(f"<div>{ico(i)}</div>" for i in nav)
    body = f"""<div class="z">
<div class="top"><img id="logo" src="data:image/png;base64,{logo_b64}" alt="Saly"></div>
<div class="hi" data-literal="{esc(c['Saludo'])}">{esc(c['Saludo'])}</div>
<div class="card"><div class="lab" data-literal="{esc(c['Disponible'])}">{esc(c['Disponible'])}</div>
 <div class="amt" data-literal="{esc(c['Monto'])}">{esc(c['Monto'])}</div>
 <div class="cta" id="cta" data-literal="{esc(cta_label)}">{esc(cta_label)}</div>
 <div class="next" data-literal="{esc(c['Descuento'])}">{esc(c['Descuento'])}</div></div>
<div class="acc">{acc}</div>
<div class="help" data-literal="{esc(c['Ayuda'])}">{ico('<path d="M5 5h14v10H8l-3 3z"/>')}<span>{esc(c['Ayuda'])}</span></div>
<div class="nav">{navh}</div>
</div>"""
    doc = f"<!DOCTYPE html><html lang='es'><head><meta charset='utf-8'><style>{css}</style></head><body>{body}</body></html>"
    # punto de prueba del CTA: centro horizontal del botón dentro de la tarjeta
    return doc, list(c.values()) + [cta_label], None


@layout("LF_TU_OFERTA_V1")
def lf_tu_oferta(spec: dict, logo_b64: str):
    """Libertad Financiera — Tu oferta (390x844). Identidad LF, distinta de SALY:
    cabecera navy_core #0F172A con logo LF para fondo oscuro (asset 4), tarjeta de
    cuota superpuesta (radio 24, sombra 0 14px 35px rgba(15,23,42,.10)), ruta de
    traslado BBVA -> Finanty con nodos, carta de no adeudo como documento tangible,
    superficie cálida #FDFCFA y CTA green_action #109044 a 19px/700.
    """
    c = spec["copy"]
    cta_bg, cta_fg = spec["cta_bg"], spec["cta_fg"]
    navy, slate, border, soft, done = "#0F172A", "#66708F", "#E2E8F0", "#e8f5ee", "#0A6639"
    m = re.fullmatch(r"Tu deuda de (\S+) pasa a (\S+)", c["Traslado"])
    if not m:
        raise SystemExit(f"RENDER_COPY_PATTERN_UNSUPPORTED:{c['Traslado']!r}")
    origen, destino = m.group(1), m.group(2)
    css = BASE_CSS % {"w": spec["width"], "h": spec["height"]} + f"""
body{{background:#FDFCFA;color:{navy}}}
.top{{position:absolute;left:0;right:0;top:0;height:268px;background:{navy};
 border-radius:0 0 28px 28px}}
.top .status .bar{{background:#fff}} .top .status .bat{{border-color:#fff}} .top .status .bat:after{{background:#fff}}
.top .lg{{padding:8px 22px 0}} .top .lg img{{height:22px}}
.top .t{{margin:22px 22px 0;font-size:28px;font-weight:800;color:#fff;letter-spacing:-.5px}}
.hero{{position:absolute;left:20px;right:20px;top:150px;background:#fff;border-radius:24px;
 padding:24px 22px 18px;box-shadow:0 14px 35px rgba(15,23,42,.10);text-align:center}}
.cuota{{font-size:48px;font-weight:800;color:{cta_bg};letter-spacing:-1.2px;line-height:1}}
.plazo{{font-size:17px;font-weight:600;margin-top:8px}}
.total{{margin:16px auto 0;display:inline-block;padding:6px 14px;border-radius:999px;background:#F1F5F9;
 font-size:13.5px;color:{slate};font-weight:500}}
.route{{position:absolute;left:20px;right:20px;top:372px;background:#fff;border:1px solid {border};
 border-radius:16px;padding:16px 18px}}
.nodes{{display:flex;align-items:center}}
.node{{display:flex;align-items:center;gap:8px;font-weight:800;font-size:16px}}
.dot{{width:14px;height:14px;border-radius:50%;border:3px solid {slate};background:#fff}}
.dot.to{{border-color:{done};background:{done}}}
.line{{flex:1;height:3px;margin:0 12px;background:linear-gradient(90deg,{slate},{cta_bg})}}
.rt{{margin-top:12px;font-size:14.5px;font-weight:600;color:#334155}}
.letter{{position:absolute;left:20px;right:20px;top:500px;background:{soft};border-radius:16px;
 padding:18px;display:flex;gap:16px;align-items:center;border:1px solid #99cdb2}}
.doc{{width:58px;height:72px;border-radius:8px;background:#fff;border:1.5px solid {cta_bg};position:relative;
 flex:none;box-shadow:0 6px 14px rgba(15,23,42,.08)}}
.doc:before{{content:'';position:absolute;left:10px;right:10px;top:16px;height:3px;border-radius:2px;
 background:{cta_bg};box-shadow:0 10px 0 #99cdb2,0 20px 0 #99cdb2,0 30px 0 #99cdb2}}
.doc:after{{content:'✓';position:absolute;right:-9px;bottom:-9px;width:26px;height:26px;border-radius:50%;
 background:{cta_bg};color:#fff;font-size:15px;font-weight:800;line-height:26px;text-align:center}}
.letter .lt{{font-size:16px;font-weight:700;color:{navy};line-height:1.35}}
.cta{{position:absolute;left:20px;right:20px;bottom:34px;height:64px;border-radius:16px;background:{cta_bg};
 color:{cta_fg};font-size:19px;font-weight:700;display:flex;align-items:center;justify-content:center;
 text-align:center;padding:0 18px;line-height:1.2;box-shadow:0 10px 24px rgba(16,144,68,.25)}}
.home{{position:absolute;left:50%;bottom:8px;transform:translateX(-50%);width:134px;height:5px;
 border-radius:3px;background:{navy}}}
"""
    body = f"""
<div class="top">
 <div class="status"><span></span><span class="r"><span class="bar"></span><span class="bat"></span></span></div>
 <div class="lg"><img id="logo" src="data:image/png;base64,{logo_b64}" alt="Libertad Financiera"></div>
 <div class="t" data-literal="{esc(c['Titulo'])}">{esc(c['Titulo'])}</div>
</div>
<div class="hero"><div class="cuota" data-literal="{esc(c['Cuota'])}">{esc(c['Cuota'])}</div>
 <div class="plazo" data-literal="{esc(c['Plazo'])}">{esc(c['Plazo'])}</div>
 <div class="total" data-literal="{esc(c['Total'])}">{esc(c['Total'])}</div></div>
<div class="route"><div class="nodes"><div class="node"><span class="dot"></span>{esc(origen)}</div>
 <div class="line"></div><div class="node"><span class="dot to"></span>{esc(destino)}</div></div>
 <div class="rt" data-literal="{esc(c['Traslado'])}">{esc(c['Traslado'])}</div></div>
<div class="letter"><div class="doc"></div><div class="lt" data-literal="{esc(c['Carta'])}">{esc(c['Carta'])}</div></div>
<div class="cta" id="cta" data-literal="{esc(c['CTA'])}">{esc(c['CTA'])}</div>
<div class="home"></div>
"""
    doc = f"<!DOCTYPE html><html lang='es'><head><meta charset='utf-8'><style>{css}</style></head><body>{body}</body></html>"
    return doc, list(c.values()), None

# --- Control de diseño design_qa_v1 (skill creative_factory, criterios obligatorios) ---
DESIGN_PROBE_JS = r"""
() => {
  const vis = e => { const r = e.getBoundingClientRect(); const cs = getComputedStyle(e);
    return r.width > 0 && r.height > 0 && cs.visibility !== 'hidden' && cs.display !== 'none'; };
  const texts = [];
  for (const e of document.querySelectorAll('body *')) {
    if (!vis(e)) continue;
    const own = [...e.childNodes].some(n => n.nodeType === 3 && n.textContent.trim());
    if (!own) continue;
    const r = e.getBoundingClientRect(); const cs = getComputedStyle(e);
    texts.push({fs: parseFloat(cs.fontSize) * (parseFloat(cs.zoom) || 1), top: r.top, bottom: r.bottom,
                color: cs.color, inCta: !!e.closest('#cta')});
  }
  const blocks = [];
  for (const e of document.querySelectorAll('body *')) {
    if (!vis(e)) continue;
    const r = e.getBoundingClientRect();
    if (r.width < 40 || r.height < 12) continue;
    if (e.closest('.status')) continue;
    blocks.push({top: r.top, bottom: r.bottom});
  }
  const colors = new Set();
  for (const e of document.querySelectorAll('body *')) {
    if (!vis(e)) continue;
    const cs = getComputedStyle(e);
    for (const c of [cs.color, cs.backgroundColor, cs.borderTopColor]) colors.add(c);
  }
  const cta = document.querySelector('#cta');
  const zoom = parseFloat(getComputedStyle(document.querySelector('.z') || document.body).zoom) || 1;
  return {texts, blocks, colors: [...colors], cta: cta ? cta.getBoundingClientRect().toJSON() : null,
          h: window.innerHeight, w: window.innerWidth, zoom};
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


def evaluate_design(probe: dict, spec: dict) -> dict:
    """Seis claves de design_qa_v1, medidas sobre la página renderizada. Mínimo 5."""
    H = probe["h"]
    body = [t for t in probe["texts"] if not t["inCta"]]
    sizes = sorted(t["fs"] for t in body)
    median = sizes[len(sizes) // 2] if sizes else 0
    top = sizes[-1] if sizes else 0
    heroes = [t for t in body if t["fs"] >= top * 0.8]
    chroma = {_hue_bucket(c) for c in map(_rgb, probe["colors"]) if c and _is_chromatic(c)}
    semantic = {c for c in map(_rgb, probe["colors"]) if c and _is_chromatic(c)}
    # mayor hueco vertical sin contenido entre la cabecera y el CTA
    cta = probe["cta"]
    limit = cta["top"] if cta else H
    spans = sorted((b["top"], b["bottom"]) for b in probe["blocks"] if b["top"] < limit and b["bottom"] > 60)
    gap, cur = 0.0, 60.0
    for t0, t1 in spans:
        if t0 > cur:
            gap = max(gap, t0 - cur)
        cur = max(cur, t1)
    gap = max(gap, limit - cur)
    keys = {
        "visual_anchor": (top >= 1.6 * median, f"héroe {top:.0f}px vs mediana {median:.0f}px (>=1.6x)"),
        "single_hero": (len(heroes) == 1, f"{len(heroes)} texto(s) >=80% del tamaño héroe"),
        "semantic_active_colors_min_2": (len(semantic) >= 2, f"{len(semantic)} colores cromáticos distintos"),
        "balanced_space": (gap <= 0.12 * H, f"hueco vertical máximo {gap:.0f}px = {gap / H:.0%} del alto (<=12%)"),
        "cta_anchored_or_not_applicable": (cta is None or H - cta["bottom"] <= 60,
                                           "sin CTA" if cta is None else f"CTA a {H - cta['bottom']:.0f}px del borde (<=60)"),
        "max_3_accents": (len(chroma) <= 3, f"{len(chroma)} familias de tono (<=3)"),
    }
    return {
        "schema_version": "DESIGN_QA_V1_MEASURED",
        "score": sum(1 for ok, _ in keys.values() if ok),
        "minimum": 5,
        "keys": {k: {"score": int(ok), "evidence": ev} for k, (ok, ev) in keys.items()},
    }


def render(spec_path: Path, out_png: Path, out_receipt: Path) -> dict:
    spec = json.loads(spec_path.read_text(encoding="utf-8"))
    fn = LAYOUTS.get(spec.get("layout"))
    if fn is None:
        raise SystemExit(f"RENDER_LAYOUT_NOT_AVAILABLE:{spec.get('layout')}")
    if spec.get("logo_path"):
        logo = Path(spec["logo_path"]).read_bytes()
    else:
        logo = next((f.read_bytes() for f in sorted(Path(spec["logo_dir"]).rglob("*.png"))
                     if hashlib.sha256(f.read_bytes()).hexdigest() == spec["logo_sha256"]), b"")
    if hashlib.sha256(logo).hexdigest() != spec["logo_sha256"]:
        raise SystemExit("RENDER_LOGO_SHA_MISMATCH")
    doc, literals, _ = fn(spec, base64.b64encode(crop_alpha(logo)).decode())

    from playwright.sync_api import sync_playwright

    with sync_playwright() as p:
        try:
            browser = p.chromium.launch(channel=spec.get("chromium_channel") or None)
        except Exception:
            browser = p.chromium.launch()  # Chromium propio de Playwright si no hay Chrome del sistema
        page = browser.new_page(viewport={"width": spec["width"], "height": spec["height"]},
                                device_scale_factor=1)
        page.set_content(doc, wait_until="load")
        page.evaluate("document.fonts.ready")
        found = page.eval_on_selector_all("[data-literal]", "els=>els.map(e=>e.dataset.literal)")
        cta_bg = page.eval_on_selector("#cta", "e=>getComputedStyle(e).backgroundColor")
        box = page.locator("#cta").bounding_box()
        design_probe = page.evaluate(DESIGN_PROBE_JS)
        logo_ok = page.eval_on_selector("#logo", "e=>e.complete && e.naturalWidth>0")
        png = page.screenshot(full_page=False, type="png")
        browser.close()

    missing = [t for t in literals if t not in found]
    if missing:
        raise SystemExit(f"RENDER_LITERAL_MISSING:{missing!r}")
    r, g, b = (int(spec["cta_bg"][i:i + 2], 16) for i in (1, 3, 5))
    if cta_bg != f"rgb({r}, {g}, {b})":
        raise SystemExit(f"RENDER_CTA_COLOR_MISMATCH:{cta_bg}")
    if not logo_ok:
        raise SystemExit("RENDER_LOGO_NOT_LOADED")

    from PIL import Image
    import io

    img = Image.open(io.BytesIO(png))
    if img.size != (spec["width"], spec["height"]):
        raise SystemExit(f"RENDER_SIZE_MISMATCH:{img.size}")
    probe = (int(box["x"] + 8), int(box["y"] + box["height"] / 2))
    px = img.convert("RGB").getpixel(probe)
    if px != (r, g, b):
        raise SystemExit(f"RENDER_CTA_PIXEL_MISMATCH:{px}")

    design_qa = evaluate_design(design_probe, spec)
    if design_qa["score"] < 5:
        raise SystemExit("RENDER_DESIGN_QA_FAILED:" + json.dumps(design_qa, ensure_ascii=False))

    out_png.write_bytes(png)
    receipt = {
        "schema_version": "SALY_DETERMINISTIC_RENDER_RECEIPT_V1",
        "layout": spec["layout"],
        "sha256": hashlib.sha256(png).hexdigest(),
        "bytes": len(png),
        "width": img.size[0],
        "height": img.size[1],
        "logo_sha256": spec["logo_sha256"],
        "cta_pixel_rgb": list(px),
        "literals_checked": len(literals),
        "literals_missing": 0,
        "html_sha256": hashlib.sha256(doc.encode()).hexdigest(),
        "design_qa": design_qa,
    }
    out_receipt.write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return receipt


def main(argv=None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("spec")
    ap.add_argument("out_png")
    ap.add_argument("out_receipt")
    a = ap.parse_args(argv)
    print(json.dumps(render(Path(a.spec), Path(a.out_png), Path(a.out_receipt)), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
