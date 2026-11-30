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


ICON = {
    "wallet": '<path d="M3 7h15a3 3 0 0 1 3 3v7a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3z"/><path d="M3 7l12-3v3"/><circle cx="16.5" cy="13.5" r="1.3"/>',
    "coins": '<ellipse cx="9" cy="7" rx="5" ry="2.2"/><path d="M4 7v4c0 1.2 2.2 2.2 5 2.2s5-1 5-2.2V7"/><path d="M10 15.5c.8.5 2.2.8 4 .8 2.8 0 5-1 5-2.2V10c0-1.2-2.2-2.2-5-2.2"/>',
    "shield": '<path d="M12 3l8 3.5v5.2c0 4.7-3.3 8.1-8 9.3-4.7-1.2-8-4.6-8-9.3V6.5z"/><path d="M8.5 12l2.4 2.4 4.6-4.8"/>',
    "check": '<path d="M5 12.5l4.2 4.2L19 7"/>',
    "back": '<path d="M15 5l-7 7 7 7"/>',
}


def svg(name: str, color: str, size: int = 22, sw: float = 1.8) -> str:
    return (f'<svg viewBox="0 0 24 24" width="{size}" height="{size}" fill="none" stroke="{color}" '
            f'stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round">{ICON[name]}</svg>')


@layout("SOLICITAR_ADELANTO_V1")
def solicitar_adelanto(spec: dict, logo_b64: str):
    """SALY · Solicitar adelanto. Calibrado con la lámina BUENO del dueño
    (SALY_SOLICITAR_ADELANTO_INTELIGENTE_v1.0): héroe del disponible, opciones con
    badge en la recomendada, campo de monto, nota con escudo, resumen con iconos y la
    fila restante resaltada, CTA anclado. Solo textos del pedido.
    """
    c = spec["copy"]
    disp_label, disp_amount = split_sep(c["Disponible"], ": ")
    otro_label, otro_val = split_sep(c["OtroMonto"], " · ")
    com_label, com_val = split_sep(c["Comision"], "  ")
    res_label, res_val = split_sep(c["Restante"], "  ")
    brand, cta_bg, cta_fg = spec["brand"], spec["cta_bg"], spec["cta_fg"]
    # Restricción sellada del pedido: "S/ 299 Recomendado debe quedar seleccionado con check".
    selected = spec.get("selected", "Recomendado")
    if selected not in ("Emergencia", "Recomendado", "Maximo"):
        raise SystemExit(f"RENDER_SELECTED_OPTION_INVALID:{selected!r}")
    navy, slate, line, mint = "#0B1240", "#5A6378", "#E4E8EE", "#EAF7EE"

    opt_html = ""
    for key in ("Emergencia", "Recomendado", "Maximo"):
        amount, label = split_amount(c[key])
        sel = key == selected
        if sel:
            opt_html += (f'<div class="opt sel" data-literal="{esc(c[key])}"><span class="badge">{esc(label)}</span>'
                         f'<span class="chk">{svg("check", "#fff", 12, 3)}</span><div class="oa">{esc(amount)}</div></div>')
        else:
            opt_html += (f'<div class="opt" data-literal="{esc(c[key])}"><div class="oa">{esc(amount)}</div>'
                         f'<div class="ol">{esc(label)}</div></div>')

    css = BASE_CSS % {"w": spec["width"], "h": spec["height"]} + f"""
body{{background:#F4F6F5}}
.head{{display:flex;align-items:center;gap:10px;padding:6px 20px 0;position:relative}}
.head img{{height:24px}}
.t{{margin:16px 20px 0;font-size:26px;font-weight:800;letter-spacing:-.4px;color:{navy}}}
.hero{{margin:16px 20px 0;padding:22px 22px;border-radius:20px;background:#fff;
 box-shadow:0 8px 20px rgba(8,22,49,.07);position:relative;overflow:hidden}}
.hero:after{{content:'';position:absolute;right:-50px;top:-60px;width:170px;height:170px;border-radius:50%;
 background:radial-gradient(circle,{mint} 0%,rgba(234,247,238,0) 70%)}}
.hero .l{{font-size:14px;font-weight:700;color:{navy};position:relative;z-index:1}}
.hero .a{{font-size:40px;font-weight:800;color:{cta_bg};letter-spacing:-.8px;margin-top:2px;position:relative;z-index:1}}
.q{{margin:24px 20px 16px;font-size:17px;font-weight:800;color:{navy}}}
.opts{{display:flex;gap:10px;padding:0 20px}}
.opt{{flex:1;background:#fff;border:1.5px solid {line};border-radius:16px;height:84px;display:flex;
 flex-direction:column;align-items:center;justify-content:center;position:relative}}
.opt .oa{{font-size:19px;font-weight:800;color:{cta_bg}}}
.opt .ol{{font-size:12px;color:{slate};margin-top:2px;font-weight:500}}
.opt.sel{{border:2px solid {cta_bg};background:{mint};box-shadow:0 6px 14px rgba(0,130,0,.14)}}
.opt.sel .oa{{font-size:21px;margin-top:6px}}
.badge{{position:absolute;top:-11px;left:50%;transform:translateX(-50%);background:{cta_bg};color:#fff;
 font-size:11px;font-weight:700;padding:3px 10px;border-radius:999px;white-space:nowrap}}
.chk{{position:absolute;bottom:-8px;right:-7px;width:22px;height:22px;border-radius:50%;background:{brand};
 display:flex;align-items:center;justify-content:center;border:2px solid #fff}}
.lbl{{margin:22px 20px 8px;font-size:13px;font-weight:600;color:{slate}}}
.inp{{margin:0 20px;height:52px;border-radius:14px;background:#fff;border:1.5px solid #CBD2DC;
 display:flex;align-items:center;padding:0 16px;font-size:18px;font-weight:800;color:{navy}}}
.note{{margin:16px 20px 0;background:{mint};border-radius:14px;padding:12px 14px;display:flex;gap:12px;align-items:center}}
.note .tx{{font-size:12.5px;color:#22303F;line-height:1.4}}
.note a{{display:block;color:{cta_bg};font-weight:700;text-decoration:underline;margin-top:2px}}
.sum{{margin:16px 20px 0;background:#fff;border-radius:16px;padding:6px 12px;box-shadow:0 6px 16px rgba(8,22,49,.06)}}
.row{{display:flex;align-items:center;gap:10px;height:50px;font-size:14px;color:#22303F;padding:0 6px}}
.row .k{{flex:1}} .row .v{{font-weight:800;font-size:15px;color:{navy}}}
.row+.row{{border-top:1px solid #EEF1F5}}
.row.rest{{background:{mint};border-radius:10px;border-top:none;margin-top:4px}}
.row.rest .v{{color:{cta_bg}}}
.cta{{position:absolute;left:20px;right:20px;bottom:30px;height:54px;border-radius:16px;background:{cta_bg};
 color:{cta_fg};font-size:18px;font-weight:700;display:flex;align-items:center;justify-content:center;
 box-shadow:0 10px 22px rgba(0,130,0,.22)}}
.home{{position:absolute;left:50%;bottom:8px;transform:translateX(-50%);width:134px;height:5px;border-radius:3px;background:{navy}}}
"""
    body = f"""
<div class="status"><span></span><span class="r"><span class="bar"></span><span class="bat"></span></span></div>
<div class="head">{svg("back", navy, 22, 2.2)}<img id="logo" src="data:image/png;base64,{logo_b64}" alt="Saly"></div>
<div class="t" data-literal="{esc(c['Title'])}">{esc(c['Title'])}</div>
<div class="hero" data-literal="{esc(c['Disponible'])}"><div class="l">{esc(disp_label)}:</div>
 <div class="a">{esc(disp_amount)}</div></div>
<div class="q" data-literal="{esc(c['Pregunta'])}">{esc(c['Pregunta'])}</div>
<div class="opts">{opt_html}</div>
<div class="lbl" data-literal="{esc(c['OtroMonto'])}">{esc(otro_label)}</div>
<div class="inp">{esc(otro_val)}</div>
<div class="note">{svg("shield", brand, 26, 1.9)}<div class="tx"><span data-literal="{esc(c['Tarifa'])}">{esc(c['Tarifa'])}</span>
 <a data-literal="{esc(c['Tarifario'])}">{esc(c['Tarifario'])}</a></div></div>
<div class="sum"><div class="row" data-literal="{esc(c['Comision'])}">{svg("coins", slate, 20)}<span class="k">{esc(com_label)}</span><span class="v">{esc(com_val)}</span></div>
 <div class="row rest" data-literal="{esc(c['Restante'])}">{svg("wallet", cta_bg, 20)}<span class="k">{esc(res_label)}</span><span class="v">{esc(res_val)}</span></div></div>
<div class="cta" id="cta" data-literal="{esc(c['CTA'])}">{esc(c['CTA'])}</div>
<div class="home"></div>
"""
    doc = f"<!DOCTYPE html><html lang='es'><head><meta charset='utf-8'><style>{css}</style></head><body>{body}</body></html>"
    return doc, list(c.values()), None


@layout("HOME_COMPACTO_V1")
def home_compacto(spec: dict, logo_b64: str):
    """SALY · Home compacto (uso habitual). Calibrado con la lámina BUENO del dueño
    (SALY_HOME_IPHONE16PRO_v1.1): saludo, tarjeta del disponible con el monto centrado y
    CTA dentro, fila de próximo descuento con icono, accesos como slot (solo iconos:
    el pedido prohíbe texto adicional), ayuda por chat y barra inferior.
    Restricción sellada: solo verde #008200, navy y blanco. Diseño a 362 px, zoom 3.
    """
    c = spec["copy"]
    cta_label = "Solicitar adelanto"  # literal de la jerarquía sellada: "CTA Solicitar adelanto"
    z = 3
    w, h = spec["width"] / z, spec["height"] / z
    cta_bg, cta_fg = spec["cta_bg"], spec["cta_fg"]
    navy, slate, tint = "#0B1240", "#5A6378", "#EDF6EF"
    ic = lambda path, col=navy, sz=20: (f'<svg viewBox="0 0 24 24" width="{sz}" height="{sz}" fill="none" '
                                         f'stroke="{col}" stroke-width="1.8" stroke-linecap="round" '
                                         f'stroke-linejoin="round">{path}</svg>')
    cal = '<rect x="4" y="5" width="16" height="15" rx="2.5"/><path d="M4 10h16M9 3v4M15 3v4"/>'
    chat = '<path d="M5 5h14v10H9l-4 3.5z"/>'
    acc = ['<path d="M3 7h15a3 3 0 0 1 3 3v7a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3z"/><circle cx="16.5" cy="13.5" r="1.3"/>',
           '<circle cx="12" cy="12" r="8"/><path d="M12 8v4l3 2"/>',
           '<rect x="4" y="4" width="7" height="7" rx="2"/><rect x="13" y="4" width="7" height="7" rx="2"/><rect x="4" y="13" width="7" height="7" rx="2"/><rect x="13" y="13" width="7" height="7" rx="2"/>',
           '<path d="M12 3l8 4v5c0 5-3.5 8-8 9-4.5-1-8-4-8-9V7z"/>']
    nav = ['<path d="M4 11l8-7 8 7v9H4z"/>', '<circle cx="12" cy="12" r="8"/><path d="M12 8v4l3 2"/>',
           acc[2], '<circle cx="12" cy="8" r="4"/><path d="M4 20c1.5-4 5-5 8-5s6.5 1 8 5"/>']
    css = f"""
*{{box-sizing:border-box;margin:0;padding:0}}
html,body{{width:{spec['width']}px;height:{spec['height']}px;overflow:hidden;background:#F6F8F7}}
.z{{zoom:{z};width:{w}px;height:{h}px;position:relative;font-family:'Inter','DM Sans',sans-serif;color:{navy};
 -webkit-font-smoothing:antialiased;overflow:hidden}}
.z:before{{content:'';position:absolute;right:-70px;top:-60px;width:210px;height:210px;border-radius:50%;
 background:radial-gradient(circle,{tint} 0%,rgba(237,246,239,0) 70%)}}
.top{{display:flex;align-items:center;padding:16px 18px 0;position:relative}} .top img{{height:24px}}
.hi{{font-size:20px;font-weight:800;letter-spacing:-.3px;margin:12px 18px 0;position:relative}}
.card{{margin:14px 16px 0;background:#fff;border-radius:20px;padding:16px 16px 16px;text-align:center;
 box-shadow:0 6px 18px rgba(8,22,49,.08);position:relative}}
.lab{{font-size:12.5px;font-weight:700}}
.amt{{font-size:38px;font-weight:800;letter-spacing:-1px;margin:6px 0 12px;color:{navy}}}
.cta{{height:40px;border-radius:999px;background:{cta_bg};color:{cta_fg};font-size:14px;font-weight:700;
 display:flex;align-items:center;justify-content:center}}
.next{{margin:12px 16px 0;background:#fff;border-radius:14px;padding:10px 14px;display:flex;align-items:center;gap:10px;
 font-size:12px;font-weight:600;box-shadow:0 3px 10px rgba(8,22,49,.05)}}
.acc{{display:flex;justify-content:space-between;margin:12px 16px 0}}
.acc div{{width:74px;height:52px;border-radius:14px;background:{tint};display:flex;align-items:center;justify-content:center}}
.help{{margin:12px 16px 0;display:flex;align-items:center;gap:10px;font-size:12px;font-weight:600;color:{navy};background:#fff;border:1px solid #E4E8EE;border-radius:14px;padding:12px 14px}}
.nav{{position:absolute;left:0;right:0;bottom:0;height:46px;background:#fff;display:flex;justify-content:space-around;
 align-items:center;border-top:1px solid #EEF1F5}}
"""
    body = f"""<div class="z">
<div class="top"><img id="logo" src="data:image/png;base64,{logo_b64}" alt="Saly"></div>
<div class="hi" data-literal="{esc(c['Saludo'])}">{esc(c['Saludo'])}</div>
<div class="card"><div class="lab" data-literal="{esc(c['Disponible'])}">{esc(c['Disponible'])}</div>
 <div class="amt" data-literal="{esc(c['Monto'])}">{esc(c['Monto'])}</div>
 <div class="cta" id="cta" data-literal="{esc(cta_label)}">{esc(cta_label)}</div></div>
<div class="next">{ic(cal, cta_bg)}<span data-literal="{esc(c['Descuento'])}">{esc(c['Descuento'])}</span></div>
<div class="acc">{"".join(f"<div>{ic(a, cta_bg)}</div>" for a in acc)}</div>
<div class="help">{ic(chat)}<span data-literal="{esc(c['Ayuda'])}">{esc(c['Ayuda'])}</span></div>
<div class="nav">{"".join(f"<div>{ic(a, cta_bg if i == 0 else navy)}</div>" for i, a in enumerate(nav))}</div>
</div>"""
    doc = f"<!DOCTYPE html><html lang='es'><head><meta charset='utf-8'><style>{css}</style></head><body>{body}</body></html>"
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
 padding:30px 22px 24px;box-shadow:0 14px 35px rgba(15,23,42,.10);text-align:center}}
.cuota{{font-size:56px;font-weight:800;color:{cta_bg};letter-spacing:-1.2px;line-height:1}}
.plazo{{font-size:18px;font-weight:600;margin-top:10px}}
.total{{margin:18px auto 0;display:inline-block;padding:6px 14px;border-radius:999px;background:#F1F5F9;
 font-size:13.5px;color:{slate};font-weight:500}}
.route{{position:absolute;left:20px;right:20px;top:400px;background:#fff;border:1px solid {border};
 border-radius:16px;padding:20px 18px}}
.nodes{{display:flex;align-items:center}}
.node{{display:flex;align-items:center;gap:8px;font-weight:800;font-size:16px}}
.dot{{width:14px;height:14px;border-radius:50%;border:3px solid {slate};background:#fff}}
.dot.to{{border-color:{done};background:{done}}}
.line{{flex:1;height:3px;margin:0 12px;background:linear-gradient(90deg,{slate},{cta_bg})}}
.rt{{margin-top:12px;font-size:14.5px;font-weight:600;color:#334155}}
.letter{{position:absolute;left:20px;right:20px;top:538px;background:{soft};border-radius:16px;
 padding:26px 20px;display:flex;gap:16px;align-items:center;border:1px solid #99cdb2}}
.doc{{width:70px;height:88px;border-radius:8px;background:#fff;border:1.5px solid {cta_bg};position:relative;
 flex:none;box-shadow:0 6px 14px rgba(15,23,42,.08)}}
.doc:before{{content:'';position:absolute;left:10px;right:10px;top:16px;height:3px;border-radius:2px;
 background:{cta_bg};box-shadow:0 10px 0 #99cdb2,0 20px 0 #99cdb2,0 30px 0 #99cdb2}}
.doc:after{{content:'✓';position:absolute;right:-9px;bottom:-9px;width:26px;height:26px;border-radius:50%;
 background:{cta_bg};color:#fff;font-size:15px;font-weight:800;line-height:26px;text-align:center}}
.letter .lt{{font-size:17px;font-weight:700;color:{navy};line-height:1.35}}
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
    if (r.width < 40 || r.height < 12 || r.height > 0.6 * window.innerHeight) continue;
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
  const navEl = document.querySelector('.nav');
  const hasBottomNav = !!navEl && navEl.getBoundingClientRect().bottom >= window.innerHeight - 2;
  const zoom = parseFloat(getComputedStyle(document.querySelector('.z') || document.body).zoom) || 1;
  return {texts, blocks, colors: [...colors], cta: cta ? cta.getBoundingClientRect().toJSON() : null, hasBottomNav,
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
    median = sizes[len(sizes) // 2] if sizes else 0
    top = sizes[-1] if sizes else 0
    heroes = [t for t in body if t["fs"] >= top * 0.8]
    chroma = {_hue_bucket(c) for c in map(_rgb, probe["colors"]) if c and _is_chromatic(c)}
    semantic = {c for c in map(_rgb, probe["colors"]) if c and _is_chromatic(c)}
    # mayor hueco vertical sin contenido entre la cabecera y el CTA
    cta = probe["cta"]
    limit = H - 46 * probe.get("zoom", 1) if probe.get("hasBottomNav") else (cta["top"] if cta else H)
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
        "cta_anchored_or_not_applicable": (cta is None or probe.get("hasBottomNav") or H - cta["bottom"] <= 60,
                                           "sin CTA" if cta is None else ("no aplica: pantalla con barra inferior, CTA en la tarjeta héroe"
                                           if probe.get("hasBottomNav") else f"CTA a {H - cta['bottom']:.0f}px del borde (<=60)")),
        "max_3_accents": (len(chroma) <= 3, f"{len(chroma)} familias de tono (<=3)"),
    }
    return {
        "schema_version": "DESIGN_QA_V1_MEASURED",
        "score": sum(1 for ok, _ in keys.values() if ok),
        "minimum": 5,
        "keys": {k: {"score": int(ok), "evidence": ev} for k, (ok, ev) in keys.items()},
    }


def _candidates(spec: dict, logo_b64: str):
    """Variantes de la biblioteca de patrones; si el layout no tiene receta, el layout fijo."""
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import creative_patterns_v1 as patterns
    if spec["layout"] in patterns.RECIPES:
        for v in patterns.RECIPES[spec["layout"]]["variants"]:
            doc, literals = patterns.build(spec, logo_b64, v)
            yield v, doc, literals, patterns.FIT_JS
    else:
        fn = LAYOUTS.get(spec.get("layout"))
        if fn is None:
            raise SystemExit(f"RENDER_LAYOUT_NOT_AVAILABLE:{spec.get('layout')}")
        doc, literals, _ = fn(spec, logo_b64)
        yield "FIXED", doc, literals, None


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
            cta_css = page.eval_on_selector("#cta", "e=>getComputedStyle(e).backgroundColor")
            box = page.locator("#cta").bounding_box()
            logo_ok = page.eval_on_selector("#logo", "e=>e.complete && e.naturalWidth>0")
            probe = page.evaluate(DESIGN_PROBE_JS)
            png = page.screenshot(full_page=False, type="png")
            img = Image.open(io.BytesIO(png))
            px = img.convert("RGB").getpixel((int(box["x"] + 8), int(box["y"] + box["height"] / 2)))
            errors = []
            missing = [t for t in literals if t not in found]
            if missing:
                errors.append(f"RENDER_LITERAL_MISSING:{missing!r}")
            if cta_css != f"rgb({r}, {g}, {b})":
                errors.append(f"RENDER_CTA_COLOR_MISMATCH:{cta_css}")
            if px != (r, g, b):
                errors.append(f"RENDER_CTA_PIXEL_MISMATCH:{px}")
            if not logo_ok:
                errors.append("RENDER_LOGO_NOT_LOADED")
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
        "cta_pixel_rgb": list(best["px"]),
        "literals_checked": best["literals"],
        "literals_missing": 0,
        "html_sha256": hashlib.sha256(best["doc"].encode()).hexdigest(),
        "design_qa": best["qa"],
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
