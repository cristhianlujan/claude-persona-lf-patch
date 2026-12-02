"""Biblioteca de patrones de la Fábrica Digital (skill creative_factory).

Tres piezas:
- Tema: colores por rol tomados de los tokens activos del negocio (spec.tokens). Un bloque nunca trae colores propios.
- Bloques: piezas reutilizables (héroe de monto, opciones, resumen, ruta, documento, ...).
- RECIPES: por tipo de pantalla, varias VARIANTES armadas con bloques desde el copy literal.

El renderer genera todas las variantes, mide cada una con design_qa_v1 y elige la mejor.
"""
from __future__ import annotations

import base64
import hashlib
import html
import re
from pathlib import Path
from html.parser import HTMLParser

# ---------------------------------------------------------------- identidad
# Rol de diseño -> token ACTIVO del negocio (spec.tokens, leído de saly.v_identity_current).
# Ningún color se escribe a mano: si falta un token, no se dibuja (RENDER_TOKEN_MISSING).
THEME_ROLES = {
    "SALY": {
        "bg": "semantic.color.surface.subtle", "surface": "semantic.color.surface.card",
        "ink": "semantic.color.text.primary", "muted": "semantic.color.text.secondary",
        "line": "semantic.color.border.subtle", "tint": "semantic.color.module.plus.bg",
        "accent": "semantic.color.module.plus.icon", "band": "semantic.color.module.plus.bg",
        "band_ink": "semantic.color.text.primary",
        "reward_icon": "semantic.color.module.rewards.icon", "reward_bg": "semantic.color.module.rewards.bg",
        "benefits_icon": "semantic.color.module.benefits.icon", "benefits_bg": "semantic.color.module.benefits.bg",
        "nav_inactive": "semantic.color.navigation.inactive",
        "danger": "semantic.color.notification.badge", "warn": "color.accent.reward.gold.700",
        "warn_bg": "semantic.color.module.rewards.bg",
    },
    "LF": {
        "bg": "warm_surface", "surface": "card_surface", "ink": "navy_core", "muted": "slate_text",
        "line": "border_soft", "tint": "green_action_soft_bg", "accent": "color_completed",
        "band": "navy_core", "band_ink": "card_surface",
        "reward_icon": "gold_reward", "reward_bg": "warning_bg",
        "benefits_icon": "purple_accent", "benefits_bg": "success_bg",
        "nav_inactive": "slate_text",
        "danger": "error_text", "warn": "warning_text", "warn_bg": "warning_bg",
    },
}
THEME_SHAPE = {
    "SALY": {"logo_on_band": "light", "radius": 24, "shadow": "0 4px 16px rgba(8,22,49,.10)"},
    "LF": {"logo_on_band": "dark", "radius": 24, "shadow": "0 14px 35px rgba(15,23,42,.10)"},
}


def theme_of(spec: dict) -> dict:
    biz = business_of(spec)
    tokens = spec.get("tokens") or {}
    if not isinstance(tokens, dict):
        raise SystemExit("RENDER_TOKENS_INVALID:" + biz)
    roles = spec.get("theme_roles", THEME_ROLES.get(biz))
    shape = spec.get("theme_shape", THEME_SHAPE.get(biz))
    if not isinstance(roles, dict) or not isinstance(shape, dict):
        raise SystemExit("RENDER_THEME_UNCONFIGURED:" + biz)
    required_roles = set(THEME_ROLES["SALY"])
    required_shape = set(THEME_SHAPE["SALY"])
    if not required_roles <= roles.keys() or not required_shape <= shape.keys():
        raise SystemExit("RENDER_THEME_INCOMPLETE:" + biz)
    if set(roles) != required_roles or set(shape) != required_shape:
        raise SystemExit("RENDER_THEME_UNKNOWN_ROLES:" + biz)
    if (shape["logo_on_band"] not in ("light", "dark") or
            isinstance(shape["radius"], bool) or not isinstance(shape["radius"], (int, float)) or
            not 0 < shape["radius"] < float("inf") or
            not isinstance(shape["shadow"], str) or
            not re.fullmatch(r"(?:none|(?:-?\d+(?:\.\d+)?px|0)(?: (?:-?\d+(?:\.\d+)?px|0)){2,3} (?:#[0-9a-fA-F]{6}|rgba?\([0-9., ]+\)))", shape["shadow"])):
        raise SystemExit("RENDER_THEME_SHAPE_INVALID:" + biz)
    t = dict(shape)
    missing = []
    for role, name in roles.items():
        if not isinstance(name, str) or not name.strip():
            raise SystemExit("RENDER_THEME_ROLE_INVALID:" + role)
        v = tokens.get(name)
        if not v:
            missing.append(name)
        elif not isinstance(v, str) or not re.fullmatch(r"#[0-9a-fA-F]{6}", v):
            raise SystemExit("RENDER_TOKEN_INVALID:" + str(name))
        t[role] = v
    if missing:
        raise SystemExit("RENDER_TOKEN_MISSING:" + ",".join(missing))
    return t


def business_of(spec: dict) -> str:
    if spec.get("business"):
        code = str(spec["business"]).upper()
        # Production project code, verified in saly.proyecto; do not silently
        # map arbitrary new businesses to SALY.
        return "SALY" if code == "SALY-001" else code
    if spec.get("layout") in ("APP_HOME_GENERIC_V1", "APP_COMPOSE_GENERIC_V1"):
        raise SystemExit("RENDER_BUSINESS_REQUIRED")
    return "LF" if str(spec.get("layout", "")).startswith("LF_") else "SALY"


def esc(s: str) -> str:
    return html.escape(s, quote=True)


ICONS = {
    "wallet": '<path d="M3 7h15a3 3 0 0 1 3 3v7a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3z"/><path d="M3 7l12-3v3"/><circle cx="16.5" cy="13.5" r="1.3"/>',
    "coins": '<ellipse cx="9" cy="7" rx="5" ry="2.2"/><path d="M4 7v4c0 1.2 2.2 2.2 5 2.2s5-1 5-2.2V7"/><path d="M10 15.5c.8.5 2.2.8 4 .8 2.8 0 5-1 5-2.2V10c0-1.2-2.2-2.2-5-2.2"/>',
    "shield": '<path d="M12 3l8 3.5v5.2c0 4.7-3.3 8.1-8 9.3-4.7-1.2-8-4.6-8-9.3V6.5z"/><path d="M8.5 12l2.4 2.4 4.6-4.8"/>',
    "check": '<path d="M5 12.5l4.2 4.2L19 7"/>',
    "back": '<path d="M15 5l-7 7 7 7"/>',
    "calendar": '<rect x="4" y="5" width="16" height="15" rx="2.5"/><path d="M4 10h16M9 3v4M15 3v4"/>',
    "chat": '<path d="M5 5h14v10H9l-4 3.5z"/>',
    "clock": '<circle cx="12" cy="12" r="8"/><path d="M12 8v4l3 2"/>',
    "grid": '<rect x="4" y="4" width="7" height="7" rx="2"/><rect x="13" y="4" width="7" height="7" rx="2"/><rect x="4" y="13" width="7" height="7" rx="2"/><rect x="13" y="13" width="7" height="7" rx="2"/>',
    "star": '<path d="M12 3.5l2.6 5.3 5.8.8-4.2 4.1 1 5.8-5.2-2.7-5.2 2.7 1-5.8-4.2-4.1 5.8-.8z"/>',
    "laptop": '<rect x="4" y="5" width="16" height="11" rx="1.5"/><path d="M2 19h20"/><path d="M9 10.5l2 2 4-4"/>',
    "alert": '<circle cx="12" cy="12" r="9"/><path d="M12 7.5v5.5M12 16.5v.01"/>',
    "x": '<path d="M7 7l10 10M17 7L7 17"/>',
    "receipt": '<path d="M6 3h12v18l-3-2-3 2-3-2-3 2z"/><path d="M9 8h6M9 12h6"/>',
    "wifi": '<path d="M3 9a14 14 0 0 1 18 0M6.5 12.5a9 9 0 0 1 11 0M10 16a3.5 3.5 0 0 1 4 0"/><path d="M12 19v.01"/>',
    "mail": '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M3 7l9 6 9-6"/>',
    "card": '<rect x="3" y="6" width="18" height="13" rx="2"/><path d="M3 10h18"/>',
    "home": '<path d="M4 11l8-7 8 7v9H4z"/>',
    "user": '<circle cx="12" cy="8" r="4"/><path d="M4 20c1.5-4 5-5 8-5s6.5 1 8 5"/>',
    "doc": '<path d="M7 3h7l4 4v14H7z"/><path d="M14 3v4h4M10 12h5M10 16h5"/>',
    "arrow": '<path d="M5 12h14M13 6l6 6-6 6"/>',
    "gift": '<rect x="3.5" y="8" width="17" height="4" rx="1"/><path d="M5 12v8h14v-8M12 8v12"/><path d="M12 8c-1.5-3-5-3.5-5-1.2C7 8 9.5 8 12 8zM12 8c1.5-3 5-3.5 5-1.2C17 8 14.5 8 12 8z"/>',
    "arrow_ne": '<path d="M7 17L17 7M9 7h8v8"/>',
    "close": '<path d="M6 6l12 12M18 6L6 18"/>',
    "sparkle": '<path d="M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8z"/><path d="M19 15l.8 2.2L22 18l-2.2.8L19 21l-.8-2.2L16 18l2.2-.8z"/>',
    "coins_stack": '<ellipse cx="12" cy="6.5" rx="6.5" ry="2.6"/><path d="M5.5 6.5v3.2c0 1.4 2.9 2.6 6.5 2.6s6.5-1.2 6.5-2.6V6.5"/><path d="M5.5 9.7v3.4c0 1.4 2.9 2.6 6.5 2.6s6.5-1.2 6.5-2.6V9.7"/><path d="M5.5 13.1v3.4c0 1.4 2.9 2.6 6.5 2.6s6.5-1.2 6.5-2.6v-3.4"/>',
    "bell": '<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20a2 2 0 0 0 4 0"/>',
    "crown": '<path d="M4 8l4 4 4-6 4 6 4-4-1.5 10h-13z"/><path d="M5.5 20h13"/>',
    "clock_fast": '<circle cx="14" cy="12" r="7"/><path d="M14 8.5V12l2.5 1.5"/><path d="M2 9h3.5M1 12h4M2 15h3.5"/>',
    "chevron": '<path d="M9 5l7 7-7 7"/>',
    "calc": '<rect x="5" y="3" width="14" height="18" rx="2.5"/><path d="M8 7h8M8.5 11.5h.01M12 11.5h.01M15.5 11.5h.01M8.5 15h.01M12 15h.01M15.5 15v3"/>',
}


def svg(name: str, color: str, size: int = 22, sw: float = 1.8) -> str:
    return (f'<svg viewBox="0 0 24 24" width="{size}" height="{size}" fill="none" stroke="{color}" '
            f'stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round">{ICONS[name]}</svg>')


def lit(text: str, inner: str | None = None, cls: str = "", tag: str = "div", extra: str = "") -> str:
    """Elemento que declara su texto literal del pedido (lo verifica el renderer)."""
    return f'<{tag} class="{cls}" data-literal="{esc(text)}"{extra}>{inner if inner is not None else esc(text)}</{tag}>'


# ---------------------------------------------------------------- CSS base
def base_css(t: dict, spec: dict, base_w: float, base_h: float, zoom: float) -> str:
    cta, fg = spec["cta_bg"], spec["cta_fg"]
    r = t["radius"]
    return f"""
*{{box-sizing:border-box;margin:0;padding:0}}
html,body{{width:{spec['width']}px;height:{spec['height']}px;overflow:hidden;background:{t['bg']}}}
.z{{zoom:{zoom};width:{base_w}px;height:{base_h}px;position:relative;overflow:hidden;
 font-family:'Inter','DM Sans',sans-serif;color:{t['ink']};-webkit-font-smoothing:antialiased}}
.content{{position:absolute;left:0;right:0;top:0;display:flex;flex-direction:column;gap:var(--gap,14px);
 padding:0 20px}}
.status{{height:44px;display:flex;align-items:center;justify-content:flex-end;gap:6px;margin:0 -12px}}
.status i{{display:inline-block;width:17px;height:11px;border-radius:2px;background:currentColor}}
.status b{{display:inline-block;width:25px;height:12px;border:1.5px solid currentColor;border-radius:3px}}
.hdr{{display:flex;align-items:center;gap:10px;margin-top:-6px}} .hdr img{{height:24px}}
.title{{font-size:26px;font-weight:800;letter-spacing:-.4px}}
.band{{position:absolute;left:0;right:0;top:0;background:{t['band']};color:{t['band_ink']};
 border-radius:0 0 28px 28px}}
.card{{background:{t['surface']};border-radius:{r}px;box-shadow:{t['shadow']};padding:20px 22px;position:relative;
 overflow:hidden}}
.halo:after{{content:'';position:absolute;right:-50px;top:-60px;width:170px;height:170px;border-radius:50%;
 background:radial-gradient(circle,{t['tint']} 0%,rgba(255,255,255,0) 70%)}}
.hero-l{{font-size:14px;font-weight:700;position:relative;z-index:1}}
.hero-a{{font-size:42px;font-weight:800;color:{cta};letter-spacing:-.8px;line-height:1.05;margin-top:4px;
 position:relative;z-index:1}}
.hero-s{{font-size:16px;font-weight:600;margin-top:6px;position:relative;z-index:1}}
.center{{text-align:center}}
.chip{{display:inline-block;margin-top:12px;padding:5px 12px;border-radius:999px;background:{t['bg']};
 font-size:13px;color:{t['muted']};font-weight:500}}
.q{{font-size:17px;font-weight:800;margin-bottom:-2px}}
.opts{{display:flex;gap:10px;margin-top:6px}}
.opt{{flex:1;background:{t['surface']};border:1.5px solid {t['line']};border-radius:16px;height:84px;display:flex;
 flex-direction:column;align-items:center;justify-content:center;position:relative}}
.opt .oa{{font-size:19px;font-weight:800;color:{cta}}} .opt .ol{{font-size:12px;color:{t['muted']};margin-top:2px}}
.opt.sel{{border:2px solid {cta};background:{t['tint']};box-shadow:0 6px 14px rgba(0,0,0,.08)}}
.opt.sel .oa{{font-size:21px;margin-top:6px}}
.badge{{position:absolute;top:-11px;left:50%;transform:translateX(-50%);background:{cta};color:{fg};
 font-size:11px;font-weight:700;padding:3px 10px;border-radius:999px;white-space:nowrap}}
.chk{{position:absolute;bottom:-8px;right:-7px;width:22px;height:22px;border-radius:50%;background:{t['accent']};
 display:flex;align-items:center;justify-content:center;border:2px solid {t['surface']}}}
.flab{{font-size:13px;font-weight:600;color:{t['muted']};margin-bottom:-6px}}
.field{{height:52px;border-radius:14px;background:{t['surface']};border:1.5px solid {t['line']};display:flex;
 align-items:center;padding:0 16px;font-size:18px;font-weight:800}}
.note{{background:{t['tint']};border-radius:14px;padding:12px 14px;display:flex;gap:12px;align-items:center}}
.note .tx{{font-size:12.5px;line-height:1.4}}
.note a{{display:block;color:{cta};font-weight:700;text-decoration:underline;margin-top:2px}}
.sum{{background:{t['surface']};border-radius:16px;padding:6px 12px;box-shadow:{t['shadow']}}}
.row{{display:flex;align-items:center;gap:10px;height:50px;font-size:14px;padding:0 6px}}
.row .k{{flex:1}} .row .v{{font-weight:800;font-size:15px}}
.row+.row{{border-top:1px solid {t['line']}}}
.row.hl{{background:{t['tint']};border-radius:10px;border-top:none;margin-top:4px}} .row.hl .v{{color:{cta}}}
.iconrow{{background:{t['surface']};border-radius:14px;padding:12px 14px;display:flex;align-items:center;gap:12px;
 font-size:13px;font-weight:600;border:1px solid {t['line']}}}
.slot{{display:flex;justify-content:space-between}}
.slot div{{width:74px;height:52px;border-radius:14px;background:{t['tint']};display:flex;align-items:center;
 justify-content:center}}
.route{{background:{t['surface']};border:1px solid {t['line']};border-radius:16px;padding:18px}}
.nodes{{display:flex;align-items:center}}
.node{{display:flex;align-items:center;gap:8px;font-weight:800;font-size:16px}}
.dot{{width:14px;height:14px;border-radius:50%;border:3px solid {t['muted']};background:{t['surface']}}}
.dot.to{{border-color:{t['accent']};background:{t['accent']}}}
.line{{flex:1;height:3px;margin:0 12px;background:linear-gradient(90deg,{t['muted']},{cta})}}
.rt{{margin-top:12px;font-size:14.5px;font-weight:600}}
.docc{{background:{t['tint']};border-radius:16px;padding:22px 20px;display:flex;gap:16px;align-items:center;
 border:1px solid {cta}33}}
.docv{{width:64px;height:80px;border-radius:8px;background:{t['surface']};border:1.5px solid {cta};position:relative;flex:none}}
.docv:before{{content:'';position:absolute;left:10px;right:10px;top:16px;height:3px;border-radius:2px;background:{cta};
 box-shadow:0 10px 0 {cta}66,0 20px 0 {cta}66,0 30px 0 {cta}66}}
.docv:after{{content:'✓';position:absolute;right:-9px;bottom:-9px;width:26px;height:26px;border-radius:50%;
 background:{cta};color:{spec['cta_fg']};font-size:15px;font-weight:800;line-height:26px;text-align:center}}
.docc .lt{{font-size:16.5px;font-weight:700;line-height:1.35}}
.cta{{background:{cta};color:{fg};font-weight:700;display:flex;align-items:center;justify-content:center;
 text-align:center;line-height:1.2;padding:0 18px}}
.cta.anch{{position:absolute;left:20px;right:20px;bottom:30px;min-height:56px;border-radius:16px;font-size:18px;
 box-shadow:0 10px 22px rgba(0,0,0,.14)}}
.cta.inl{{height:46px;border-radius:999px;font-size:15px;margin-top:12px}}
.nav{{position:absolute;left:0;right:0;bottom:0;height:56px;background:{t['surface']};display:flex;
 justify-content:space-around;align-items:center;border-top:1px solid {t['line']}}}
.sub{{font-size:14.5px;color:{t['muted']};line-height:1.4;margin-top:-6px}}
.otp{{display:flex;gap:8px;justify-content:space-between}}
.otp span{{flex:1;height:54px;border-radius:12px;background:{t['surface']};border:1.5px solid {t['line']}}}
.otp.err span{{border:2px solid {t['danger']}}}
.errt{{color:{t['danger']};font-weight:700;font-size:15px;display:flex;gap:8px;align-items:center}}
.errd{{font-size:13.5px;color:{t['muted']};margin-top:-8px}}
.resend{{display:flex;gap:6px;font-size:14px;color:{t['muted']}}} .resend b{{color:{cta};font-weight:700}}
.ring{{width:148px;height:148px;border-radius:50%;display:flex;align-items:center;justify-content:center;margin:0 auto;
 box-shadow:0 0 0 18px {t['surface']},0 0 0 19px {t['line']}}}
.big{{font-size:34px;line-height:1.15;font-weight:800;letter-spacing:-.4px;text-align:center}}
.msg{{font-size:15px;color:{t['muted']};text-align:center;line-height:1.45}}
.link{{text-align:center;color:{cta};font-weight:700;font-size:15px}}
.lrow{{background:{t['surface']};border:1px solid {t['line']};border-radius:14px;padding:14px 16px;display:flex;
 align-items:center;gap:12px;font-weight:700;font-size:15px}} .lrow .k{{flex:1}}
.tl{{background:{t['surface']};border-radius:{r}px;box-shadow:{t['shadow']};padding:18px 18px 6px}}
.st{{display:flex;gap:14px;position:relative;padding-bottom:18px}}
.st:not(:last-child):before{{content:'';position:absolute;left:13px;top:30px;bottom:2px;width:2px;background:{t['line']}}}
.st.done:not(:last-child):before{{background:{cta}}}
.sd{{width:28px;height:28px;border-radius:50%;flex:none;display:flex;align-items:center;justify-content:center;
 border:2px solid {t['line']};background:{t['surface']}}}
.st.done .sd{{background:{cta};border-color:{cta}}} .st.active .sd{{border-color:{cta}}}
.st.active .sd:after{{content:'';width:10px;height:10px;border-radius:50%;background:{cta}}}
.st.error .sd{{background:{t['danger']};border-color:{t['danger']}}} .st.warn .sd{{background:{t['warn_bg']};border-color:{t['warn']}}}
.sx .a{{font-size:15px;font-weight:700}} .sx .b{{font-size:13.5px;color:{t['muted']};margin-top:2px}}
.st.error .sx .a{{color:{t['danger']}}}
.st.pending .sx .a{{color:{t['muted']}}}
.est{{display:flex;gap:6px;font-size:14px;align-items:center;color:{t['muted']}}} .est b{{color:{t['ink']}}}
.dim{{display:none}}
.sheet{{position:absolute;left:0;right:0;bottom:0;background:{t['surface']};border-radius:26px 26px 0 0;
 box-shadow:0 -12px 40px rgba(8,22,49,.22);
 padding:14px 22px 0;display:flex;flex-direction:column;gap:12px}}
.sheet .grab{{width:44px;height:5px;border-radius:3px;background:{t['line']};margin:0 auto 4px}}
.sheet .h{{font-size:21px;font-weight:800}} .sheet .p{{font-size:14px;color:{t['muted']};line-height:1.4}}
.sheet .q{{font-size:15px;font-weight:800;margin-top:2px}}
.li{{display:flex;gap:10px;font-size:14px;line-height:1.4}}
.okn{{background:{t['tint']};border-radius:14px;padding:12px 14px;font-size:13.5px;font-weight:600;display:flex;gap:10px;
 align-items:center;line-height:1.4}}
.cta.sh{{min-height:54px;border-radius:16px;font-size:17px;margin:6px 0 30px}}
.cta.anch.nv{{bottom:72px}}
.homebar{{position:absolute;left:50%;bottom:8px;transform:translateX(-50%);width:134px;height:5px;border-radius:3px;
 background:{t['ink']}}}
"""


# ------------------------------------------------------------------ bloques
def b_status(color: str) -> str:
    return f'<div class="status" style="color:{color}"><i></i><b></b></div>'


def b_header(logo_b64: str, ink: str, back: bool) -> str:
    return (f'<div class="hdr">{svg("back", ink, 22, 2.2) if back else ""}'
            f'<img id="logo" src="data:image/png;base64,{logo_b64}" alt="logo"></div>')


def b_hero_amount(literal: str, label: str, amount: str, sub: str = "", chip_lit: str = "",
                  align: str = "left", label_lit: bool = False) -> str:
    cls = "card halo" + (" center" if align == "center" else "")
    sub_html = lit(sub, cls="hero-s") if sub else ""
    chip_html = lit(chip_lit, cls="chip", tag="span") if chip_lit else ""
    if literal:
        return (f'<div class="{cls}" data-literal="{esc(literal)}"><div class="hero-l">{esc(label)}</div>'
                f'<div class="hero-a">{esc(amount)}</div>{sub_html}{chip_html}</div>')
    return (f'<div class="{cls}">{lit(label, cls="hero-l") if label_lit else ""}'
            f'{lit(amount, cls="hero-a")}{sub_html}{chip_html}</div>')


def b_options(items, selected: str, check_color: str, check_fg: str, *, columns: int | None = None) -> str:
    """Selection cards. Legacy tuple interface retains the existing HTML."""
    if columns is not None and (type(columns) is not int or not 1 <= columns <= 4 or not isinstance(items, (list, tuple)) or not items):
        raise ValueError("RENDER_SELECTION_INVALID")
    if columns is not None:
        for item in items:
            if isinstance(item, dict):
                if (not isinstance(item.get("key"), str) or not item["key"] or
                        not isinstance(item.get("label"), str) or not item["label"] or
                        any(k in item and not isinstance(item[k], str) for k in ("value", "detail")) or
                        type(item.get("disabled", False)) is not bool):
                    raise ValueError("RENDER_SELECTION_ITEM_INVALID")
                if item.get("disabled", False) and item["key"] == selected:
                    raise ValueError("RENDER_SELECTION_DISABLED_ACTIVE")
    keys = [item["key"] if isinstance(item, dict) else item[0] for item in items]
    if columns is not None and (len(set(keys)) != len(keys) or selected not in keys):
        raise ValueError("RENDER_SELECTION_UNKNOWN")
    out = ""
    for item in items:
        if isinstance(item, dict):
            if columns is None:
                raise ValueError("RENDER_SELECTION_COLUMNS_REQUIRED")
            key, label = item["key"], item["label"]
            value, detail = item.get("value", ""), item.get("detail", "")
            is_selected = key == selected
            disabled = item.get("disabled", False)
            check = f'<span class="chk">{svg("check", check_fg, 12, 3)}</span>' if is_selected else ""
            state = ' aria-disabled="true"' if disabled else ""
            border = ";border-style:dashed" if disabled else ""
            out += (f'<div class="opt{" sel" if is_selected else ""}" role="radio" aria-checked="{str(is_selected).lower()}"{state} '
                    f'style="height:auto;min-height:84px;padding:8px;gap:4px;min-width:0;text-align:center;overflow-wrap:anywhere{border}">'
                    + lit(label, cls="ol") + (lit(value, cls="oa") if value else "")
                    + (lit(detail, tag="small") if detail else "") + check + "</div>")
            continue
        key, literal, (value, label) = item
        if key == selected:
            out += (f'<div class="opt sel" data-literal="{esc(literal)}"><span class="badge">{esc(label)}</span>'
                    f'<span class="chk">{svg("check", check_fg, 12, 3)}</span><div class="oa">{esc(value)}</div></div>')
        else:
            out += (f'<div class="opt" data-literal="{esc(literal)}"><div class="oa">{esc(value)}</div>'
                    f'<div class="ol">{esc(label)}</div></div>')
    if columns is None:
        return f'<div class="opts">{out}</div>'
    return (f'<div class="opts" role="radiogroup" style="display:grid;grid-template-columns:repeat({columns},minmax(0,1fr));'
            f'row-gap:18px;overflow:visible">{out}</div>')


def b_pattern_options(items, selected, recommended, t, pattern):
    """Opt-in JSON-driven selection. Legacy b_options output stays unchanged."""
    v = pattern["visual"]
    a = pattern["applicability"]
    keys = [i["key"] for i in items]
    if (v["layout"] != "horizontal_grid" or v["alignment"] != "center" or v["allow_word_break"]
            or selected not in keys or recommended not in keys or len(set(keys)) != len(keys)
            or not a["min_options"] <= len(keys) <= a["max_options"] or a["columns"] != len(keys)):
        raise ValueError("RENDER_SELECTION_PATTERN_INVALID")

    def number(n, low=0, high=1000):
        if type(n) not in (int, float) or not low <= n <= high:
            raise ValueError("RENDER_SELECTION_PATTERN_NUMBER")
        return str(n)

    def px(n, low=0, high=1000):
        return number(n, low, high) + "px"

    def color(role):
        c = t.get(role)
        if not isinstance(c, str) or not re.fullmatch(r"#[0-9a-fA-F]{6}", c):
            raise ValueError("RENDER_SELECTION_PATTERN_ROLE:" + str(role))
        return c

    def font(cfg):
        return ("font-size:" + px(cfg["font_size_px"], 10, 60) + ";font-weight:"
                + number(cfg["font_weight"], 100, 900) + ";line-height:"
                + number(cfg.get("line_height", 1.3), 1, 2.5))

    def border(cfg):
        return px(cfg["border_px"], 0.5, 5) + " solid " + color(cfg["border_role"])

    shadow = v["card"]["shadow"]
    rgb = ",".join(str(int(color(shadow["color_role"])[i:i+2], 16)) for i in (1, 3, 5))
    shadow_css = " ".join(px(shadow[k], -20, 40) for k in ("x_px", "y_px", "blur_px"))
    shadow_css += " rgba(" + rgb + "," + number(shadow["opacity"], 0, .3) + ")"
    badge = v["recommended"]["badge"]
    indicator = v["selected"]
    if badge["position"] != "floating_top" or indicator["indicator"] != "check":
        raise ValueError("RENDER_SELECTION_PATTERN_TREATMENT")
    out = []
    for item in items:
        key, amount, descriptor, literal = (item[k] for k in ("key","amount","descriptor","literal"))
        if literal != amount + " " + descriptor:
            raise ValueError("RENDER_SELECTION_PATTERN_LITERAL")
        is_rec, is_sel = key == recommended, key == selected
        treatment = v["recommended"] if is_rec else v["card"]
        card_style = ("position:relative;display:flex;align-items:center;justify-content:center;"
                      "box-sizing:border-box;min-width:0;height:auto;overflow:visible;"
                      "min-height:" + px(v["min_height_px"], 48, 250) + ";padding:"
                      + px(v["padding_px"], 0, 32) + ";border-radius:" + px(v["radius_px"], 0, 64)
                      + ";background:" + color(treatment["fill_role"]) + ";border:"
                      + border(indicator if is_sel else treatment) + ";box-shadow:" + shadow_css)
        amount_style = "display:block;white-space:nowrap;" + font(v["amount"]) + ";color:" + color(v["amount"]["color_role"])
        desc_style = "display:block;white-space:nowrap;" + font(v["description"]) + ";color:" + color(v["description"]["color_role"])
        if is_rec:
            desc_style = ("position:absolute;top:" + px(badge["offset_y_px"], -40, 0)
                          + ";left:50%;transform:translateX(-50%);white-space:nowrap;"
                          "z-index:1;background:" + color(badge["background_role"])
                          + ";color:" + color(badge["text_role"]) + ";border-radius:" + px(badge["radius_px"])
                          + ";padding:" + px(badge["padding_y_px"], 0, 16) + " "
                          + px(badge["padding_x_px"], 0, 20) + ";" + font(badge))
        inner = (f'<span class="choice-amount" style="{amount_style}">{esc(amount)}</span> '
                 f'<span class="choice-label" style="{desc_style}">{esc(descriptor)}</span>')
        # The two independent states have independent DOM evidence; the check is never
        # used as a substitute for the recommendation badge.
        check = ""
        if is_sel:
            size = px(indicator["indicator_size_px"], 12, 40)
            check = (f'<span class="chk" style="width:{size};height:{size};background:{color(indicator["indicator_fill_role"])}">'
                     + svg("check", color(indicator["indicator_text_role"]), 12, 3) + '</span>')
        out.append(f'<div class="opt{" sel" if is_sel else ""}" role="radio" aria-checked="{str(is_sel).lower()}" '
                   f'data-recommended="{str(is_rec).lower()}" data-pattern-id="{esc(pattern["pattern_id"])}" style="{card_style}">'
                   + lit(literal, inner=inner, cls="choice-literal", extra=' style="width:100%;text-align:center"') + check + '</div>')
    return (f'<div class="opts" role="radiogroup" style="display:grid;grid-template-columns:repeat({a["columns"]},minmax(0,1fr));'
            f'gap:{px(v["gap_px"],0,32)};overflow:visible">' + "".join(out) + "</div>")


def b_field(literal: str | None, label: str, value: str) -> str:
    if literal is None:
        return lit(label, cls="flab") + lit(value, cls="field")
    return lit(literal, f'{esc(label)}', cls="flab") + f'<div class="field">{esc(value)}</div>'


def b_note(icon_color: str, text_lit: str, link_lit: str = "", icon: str = "shield") -> str:
    link = lit(link_lit, tag="a") if link_lit else ""
    return (f'<div class="note">{svg(icon, icon_color, 26, 1.9)}<div class="tx">'
            f'{lit(text_lit, tag="span")}{link}</div></div>')


def b_summary(rows: list[tuple[str, str, str, str, str, bool]]) -> str:
    out = ""
    for row in rows:
        if isinstance(row, dict):
            icon, color, k, v = row["icon"], row["color"], row["label"], row["value"]
            hl = row.get("highlight", False)
            out += (f'<div class="row{" hl" if hl else ""}">{svg(icon, color, 20)}'
                    f'{lit(k, cls="k", tag="span")}{lit(v, cls="v", tag="span")}</div>')
            continue
        literal, icon, color, k, v, hl = row
        out += (f'<div class="row{" hl" if hl else ""}" data-literal="{esc(literal)}">{svg(icon, color, 20)}'
                f'<span class="k">{esc(k)}</span><span class="v">{esc(v)}</span></div>')
    return f'<div class="sum">{out}</div>'


def b_iconrow(icon: str, color: str, literal: str) -> str:
    return f'<div class="iconrow">{svg(icon, color, 22)}{lit(literal, tag="span")}</div>'


def b_slot(items: list[tuple[str, str, str]], labels: list[str] | None = None) -> str:
    """Accesos del slot variable con el color de módulo de su token. Con `labels` (textos literales del
    pedido, uno por acceso) cada ícono lleva su nombre debajo; regla del dueño 01/12/2026."""
    if labels is None:
        return '<div class="slot">' + "".join(
            f'<div style="background:{bg}">{svg(i, fg)}</div>' for i, fg, bg in items) + "</div>"
    if len(labels) != len(items):
        raise ValueError("RENDER_SLOT_LABELS_COUNT")
    sl = "flex:1;min-width:0;display:flex;flex-direction:column;align-items:center;gap:3px"
    ic = "width:56px;height:36px;border-radius:11px;display:flex;align-items:center;justify-content:center"
    sn = "font-size:12px;line-height:1.15;font-weight:600;text-align:center"
    return '<div class="slot lbl" style="gap:8px">' + "".join(
        f'<span style="{sl}"><span style="{ic};background:{bg}">{svg(i, fg)}</span>'
        f'{lit(lab, tag="span", extra=f' style="{sn}"')}</span>'
        for (i, fg, bg), lab in zip(items, labels)) + "</div>"


def b_route(literal: str, origin: str, dest: str, *, literal_nodes=False) -> str:
    origin_html = lit(origin, tag="span") if literal_nodes else esc(origin)
    dest_html = lit(dest, tag="span") if literal_nodes else esc(dest)
    return (f'<div class="route"><div class="nodes"><div class="node"><span class="dot"></span>{origin_html}</div>'
            f'<div class="line"></div><div class="node"><span class="dot to"></span>{dest_html}</div></div>'
            f'{lit(literal, cls="rt")}</div>')


def b_document(literal: str) -> str:
    return f'<div class="docc"><div class="docv"></div>{lit(literal, cls="lt")}</div>'


def b_cta_anchored(literal: str) -> str:
    return lit(literal, cls="cta anch", extra=' id="cta"')


NAV_STYLES = ("classic", "floating", "compact", "active_pill", "central_action", "minimal")


def b_nav(color_active: str, ink: str, items=None, active=0, *, style=None, theme=None,
          active_fg=None, action_index=None) -> str:
    """Generic navigation; string icon lists retain legacy output."""
    entries = ["home", "clock", "grid", "user"] if items is None else items
    if not isinstance(entries, (list, tuple)) or not entries or not isinstance(active, int) or not 0 <= active < len(entries):
        raise ValueError("RENDER_NAV_INVALID")
    if style is not None and style not in NAV_STYLES:
        raise ValueError("RENDER_NAV_STYLE_UNKNOWN")
    if style not in (None, "classic") and not theme:
        raise ValueError("RENDER_NAV_THEME_MISSING")
    if style == "central_action" and (len(entries) < 3 or len(entries) % 2 == 0 or
                                      action_index != len(entries) // 2 or not active_fg):
        raise ValueError("RENDER_NAV_CENTRAL_ACTION_INVALID")
    parts = []
    for n, item in enumerate(entries):
        if isinstance(item, str) and style is None:
            parts.append(f"<div>{svg(item, color_active if n == active else ink)}</div>")
            continue
        entry = {"icon": item} if isinstance(item, str) else item
        if not isinstance(entry, dict) or entry.get("icon") not in ICONS or (entry.get("label") is not None and not isinstance(entry["label"], str)):
            raise ValueError("RENDER_NAV_ITEM_INVALID")
        color = color_active if n == active else ink
        label = lit(entry["label"], tag="span") if entry.get("label") else ""
        icon = svg(entry["icon"], color, 22)
        treatment = ""
        if style == "active_pill" and n == active:
            treatment = f';background:{theme["tint"]};border-radius:18px;padding:4px 10px'
        if style == "central_action" and n == action_index:
            icon = (f'<span style="background:{color_active};border-radius:50%;width:36px;height:36px;'
                    f'display:grid;place-items:center">{svg(entry["icon"], active_fg, 22)}</span>')
        parts.append(f'<div style="display:flex;flex-direction:column;align-items:center;gap:2px;color:{color};font-size:11px{treatment}"'
                     f'{" aria-current=page" if n == active else ""}>{icon}{label}</div>')
    if style is None:
        return '<div class="nav">' + "".join(parts) + "</div>"
    frame = {"floating": f'left:16px;right:16px;bottom:10px;border:1px solid {theme["line"]};border-radius:24px;box-shadow:{theme["shadow"]}' if theme else "",
             "compact": "height:48px", "central_action": "height:68px",
             "minimal": "background:transparent;border:none"}.get(style, "")
    return f'<div class="nav" data-nav-style="{style}" style="{frame}">' + "".join(parts) + "</div>"


# Six recovered conceptual reference names (Set 02 G-L). They are not
# claims of pixel parity with the original visual search results.
# A-F: owner-approved replacement designs, not recovered original references.
# G-L: retain their historical identifiers and exact rendering.
ACCESS_REPLACEMENT_STYLES = ("icon_grid", "outline_tile", "divided_list", "compact_pill", "lead_tile", "accent_rail")
ACCESS_STYLES = (*ACCESS_REPLACEMENT_STYLES, "pastel", "horizontal", "stacked", "carousel", "informative", "mixed")


def b_access(items, t, columns=4, enriched=False, style=None, *, page_count=None, page_index=0):
    """Independent, literal-preserving access group; legacy default unchanged."""
    if not isinstance(items, (list, tuple)) or not items or not isinstance(columns, int) or not 1 <= columns <= 4:
        raise ValueError("RENDER_ACCESS_INVALID")
    if style is not None and style not in (*ACCESS_STYLES, "multicolor"):
        raise ValueError("RENDER_ACCESS_STYLE_UNKNOWN")
    if style == "carousel" and len(items) > columns:
        raise ValueError("RENDER_ACCESS_CAROUSEL_VISIBLE_ITEMS_INVALID")
    if page_count is not None and (style != "carousel" or not isinstance(page_count, int) or
                                   page_count < 2 or not isinstance(page_index, int) or not 0 <= page_index < page_count):
        raise ValueError("RENDER_ACCESS_PAGE_INVALID")
    parts = []
    for n, item in enumerate(items):
        if not isinstance(item, dict) or item.get("icon") not in ICONS or not isinstance(item.get("label"), str) or not item["label"]:
            raise ValueError("RENDER_ACCESS_ITEM_INVALID")
        if any(k in item and not isinstance(item[k], str) for k in ("detail", "value", "action")):
            raise ValueError("RENDER_ACCESS_ITEM_INVALID")
        tone = (("accent", "tint"), ("reward_icon", "reward_bg"), ("benefits_icon", "benefits_bg"))[n % 3]
        icon = svg(item["icon"], t[tone[0]] if style == "multicolor" else t["accent"])
        label = lit(item["label"], tag="span")
        detail = lit(item["detail"], tag="small") if enriched and item.get("detail") else ""
        value = lit(item["value"], tag="strong") if enriched and item.get("value") else ""
        action = lit(item["action"], tag="span", extra=f' style="color:{t["accent"]};font-size:12px"') if enriched and item.get("action") else ""
        if action and style == "pastel":
            action = f'<div style="display:flex;align-items:center;gap:4px">{action}{svg("arrow", t["accent"], 16)}</div>'
        text = label + value + detail + action
        if style in ACCESS_REPLACEMENT_STYLES:
            # One existing component, six distinct treatments. Content comes only
            # from the sealed item and theme; no extra labels or hidden slides.
            core = f'<div style="display:flex;flex-direction:column;min-width:0;gap:2px">{text}</div>'
            icon_bg = f'<span style="display:grid;place-items:center;flex:none;width:40px;height:40px;border-radius:50%;background:{t["tint"]}">{icon}</span>'
            if style == "icon_grid":
                css = 'display:flex;flex-direction:column;align-items:center;text-align:center;gap:6px;padding:6px 2px;min-width:0'
                body = icon_bg + core
            elif style == "outline_tile":
                css = f'display:flex;flex-direction:column;align-items:center;text-align:center;gap:6px;padding:10px 6px;min-width:0;background:{t["surface"]};border:1px solid {t["line"]};border-radius:12px'
                body = icon + core
            elif style == "divided_list":
                css = f'display:flex;align-items:center;gap:10px;padding:9px 4px;min-width:0;border-bottom:1px solid {t["line"]}'
                body = icon + f'<div style="flex:1;min-width:0">{core}</div>' + svg("arrow", t["muted"], 16)
            elif style == "compact_pill":
                css = f'display:flex;align-items:center;gap:6px;padding:8px;min-width:0;background:{t["tint"]};border-radius:22px'
                body = svg(item["icon"], t["accent"], 18) + core
            elif style == "lead_tile":
                if n == 0:
                    css = f'grid-column:1/-1;display:flex;align-items:center;gap:12px;padding:12px;min-width:0;background:{t["tint"]};border-radius:14px'
                    body = icon_bg + core
                else:
                    css = f'display:flex;flex-direction:column;gap:4px;padding:8px;min-width:0;background:{t["surface"]};border:1px solid {t["line"]};border-radius:12px'
                    body = icon + core
            else:
                css = f'display:flex;align-items:center;gap:8px;padding:10px;min-width:0;background:{t["surface"]};border:1px solid {t["line"]};border-left:3px solid {t["accent"]};border-radius:8px'
                body = icon + core
            parts.append(f'<div style="{css};overflow-wrap:anywhere;font-size:13px;color:{t["ink"]}">{body}</div>')
            continue
        horizontal = style == "horizontal" or (style == "mixed" and n % 2 == 0)
        direction = "row" if horizontal else "column"
        contents = icon + (f'<div style="min-width:0;display:flex;flex-direction:column">{text}</div>' if horizontal else text)
        extra = ""
        if style == "pastel":
            extra = f';background:{t["tint"]};box-shadow:none'
        elif style == "multicolor":
            extra = f';background:{t[tone[1]]};box-shadow:none'
        elif style == "informative":
            extra = f';border:1px solid {t["line"]};box-shadow:none'
        elif style == "carousel":
            extra = ';scroll-snap-align:start;min-width:0'
        if style == "mixed" and "span" in item:
            span = item["span"]
            if not isinstance(span, int) or not 1 <= span <= columns:
                raise ValueError("RENDER_ACCESS_SPAN_INVALID")
            extra += f';grid-column:span {span}'
        parts.append(f'<div class="card" style="padding:10px;display:flex;flex-direction:{direction};gap:6px{extra}">{contents}</div>')
    if style in ("horizontal", "stacked", "informative", "divided_list", "accent_rail"):
        columns = 1
    if style == "compact_pill":
        columns = min(columns, 2)
    if style in ACCESS_REPLACEMENT_STYLES:
        return f'<div data-access-style="{style}" style="display:grid;grid-template-columns:repeat({columns},minmax(0,1fr));gap:8px">' + "".join(parts) + "</div>"
    if style == "carousel":
        # A screenshot shows the current viewport, never hidden slides/copy.
        current = f'<div style="display:grid;grid-template-columns:repeat({len(parts)},minmax(0,1fr));gap:8px">' + "".join(parts) + "</div>"
        return current + (_page_dots(page_count, page_index, t) if page_count is not None else "")
    return f'<div style="display:grid;grid-template-columns:repeat({columns},minmax(0,1fr));gap:8px">' + "".join(parts) + "</div>"


def _page_dots(page_count, page_index, t):
    # Bounded rendering even if a large logical carousel is configured.
    indexes = range(max(0, page_index - 2), min(page_count, page_index + 3))
    dots = ''.join(f'<i style="width:{12 if n == page_index else 5}px;height:5px;border-radius:5px;background:{t["accent"] if n == page_index else t["line"]}"></i>' for n in indexes)
    return f'<div style="display:flex;gap:4px;justify-content:center;margin-top:8px">{dots}</div>'


BANNER_STYLES = ("horizontal", "photo_framed", "compact", "premium", "carousel", "informative", "photo_integrated")


def _banner_photo(photo):
    if not isinstance(photo, dict) or not isinstance(photo.get("data_b64"), str) or not isinstance(photo.get("sha256"), str):
        raise ValueError("RENDER_BANNER_PHOTO_REQUIRED")
    try:
        raw = base64.b64decode(photo["data_b64"], validate=True)
    except (ValueError, TypeError) as exc:
        raise ValueError("RENDER_BANNER_PHOTO_INVALID") from exc
    if hashlib.sha256(raw).hexdigest() != photo["sha256"]:
        raise ValueError("RENDER_BANNER_PHOTO_HASH_MISMATCH")
    if raw.startswith(b"\x89PNG\r\n\x1a\n"):
        mime = "png"
    elif raw.startswith(b"\xff\xd8\xff") and raw.endswith(b"\xff\xd9"):
        mime = "jpeg"
    else:
        raise ValueError("RENDER_BANNER_PHOTO_INVALID")
    return f'data:image/{mime};base64,{photo["data_b64"]}'


def b_banner(title, t, detail="", action="", icon=None, *, style=None, photo=None,
             page_count=None, page_index=0, dismissible=False):
    """Optional independent banner, using resolved identity roles."""
    symbol = svg(icon, t["accent"], 28) if icon else ""
    if style is None and (photo is not None or page_count is not None):
        raise ValueError("RENDER_BANNER_STYLE_REQUIRED")
    if style is None and not dismissible:
        return (f'<div class="note">{symbol}<div class="tx">{lit(title, tag="strong")}'
                + (lit(detail, tag="div") if detail else "")
                + (lit(action, tag="a") if action else "") + "</div></div>")
    style = style or "horizontal"
    if style not in BANNER_STYLES:
        raise ValueError("RENDER_BANNER_STYLE_UNKNOWN")
    photo_style = style in ("photo_framed", "photo_integrated")
    if photo is not None and not photo_style:
        raise ValueError("RENDER_BANNER_PHOTO_STYLE_MISMATCH")
    if style == "carousel" and (not isinstance(page_count, int) or page_count < 2 or
                                not isinstance(page_index, int) or not 0 <= page_index < page_count):
        raise ValueError("RENDER_BANNER_PAGE_INVALID")
    if style != "carousel" and page_count is not None:
        raise ValueError("RENDER_BANNER_PAGE_STYLE_MISMATCH")
    frame = "display:flex;gap:12px;align-items:center"
    tone = t["ink"]
    if style == "premium":
        frame += f';background:{t["band"]};color:{t["band_ink"]};padding:20px'
        tone = t["band_ink"]
        symbol = svg(icon, tone, 24) if icon else ""
    elif style == "compact":
        frame += ';padding:8px 12px'
        symbol = svg(icon, t["accent"], 18) if icon else ""
    elif style == "informative":
        frame += f';background:{t["surface"]};border:1px solid {t["line"]}'
    elif style == "horizontal":
        frame += ';padding:14px'
    elif style == "photo_integrated":
        frame += ';padding:0 0 0 14px;overflow:hidden'
    text = (f'<div class="tx" style="flex:1;min-width:0;color:{tone};padding:4px 0">{lit(title, tag="strong")}'
            + (lit(detail, tag="div") if detail else "")
            + (lit(action, tag="a", extra=f' style="color:{tone}"') if action else "") + '</div>')
    if photo_style:
        src = _banner_photo(photo)
        photo_css = 'width:36%;height:96px;object-fit:cover;flex:none'
        if style == "photo_framed":
            photo_css += f';border:1px solid {t["line"]};border-radius:12px'
        symbol = f'<img src="{src}" alt="" style="{photo_css}">'
        contents = text + symbol
    else:
        contents = symbol + text
    if style == "carousel":
        contents = f'<div style="flex:1"><div style="display:flex;gap:10px;align-items:center">{contents}</div>{_page_dots(page_count, page_index, t)}</div>'
    if dismissible:
        contents += f'<div style="align-self:flex-start;margin:4px 4px 0 0">{svg("x", tone, 16)}</div>'
    return f'<div class="note" data-banner-style="{style}" style="{frame}">{contents}</div>'


def b_code_cells(count: int, error: bool = False) -> str:
    if not isinstance(count, int) or not 1 <= count <= 12:
        raise ValueError("RENDER_CODE_CELLS_INVALID")
    return f'<div class="otp{" err" if error else ""}">' + "<span></span>" * count + "</div>"


def b_status_ring(icon: str, fg: str, bg: str, left: bool = False) -> str:
    return (f'<div class="ring" style="background:{bg};{"margin:0" if left else ""}">'
            f'{svg(icon, fg, 70, 2)}</div>')


def b_text(text, role="title"):
    if role not in ("title", "sub", "q", "big", "msg", "errd"):
        raise ValueError("RENDER_TEXT_ROLE_INVALID")
    return lit(text, cls=role)


def b_error(text, color):
    return f'<div class="errt">{svg("alert", color, 20, 2)}{lit(text, tag="span")}</div>'


def b_action_row(text, icon, color, muted):
    return (f'<div class="lrow">{svg(icon, color, 22)}{lit(text, cls="k", tag="span")}'
            f'{svg("arrow", muted, 20)}</div>')


def b_inline_message(text, icon, color, emphasis=None):
    # Bloques en flex: el texto envuelto queda en su propio rectángulo (sin falsa oclusión al partir líneas).
    dest = lit(emphasis, tag="b", extra=' style="display:block"') if emphasis is not None else ""
    return (f'<div class="sub" style="margin-top:-4px;display:flex;gap:6px;align-items:flex-start">'
            f'<span style="flex:none;margin-top:1px">{svg(icon, color, 18)}</span><span style="display:block">'
            f'{lit(text, tag="span", extra=' style="display:block"')}{dest}</span></div>')


def b_inline_action(text, action=None):
    acc = lit(action, tag="b") if action is not None else ""
    return f'<div class="resend">{lit(text, tag="span")}{acc}</div>'


def b_inline_meta(text, icon, color, emphasis=None):
    v = lit(emphasis, tag="b") if emphasis is not None else ""
    return f'<div class="est">{svg(icon, color, 18)}{lit(text, tag="span")}{v}</div>'


def b_sheet(title, t, cta, text=None, question=None, items=(), notice=None, cta_label=None,
            icon="card", icon_role="danger"):
    rows = "".join(f'<div class="li">{svg("check", cta, 18, 2.4)}{lit(item, tag="span")}</div>' for item in items)
    return ('<div class="dim"></div><div class="sheet"><div class="grab"></div>'
            f'<div style="display:flex;gap:10px;align-items:center">{svg(icon, t[icon_role], 26, 2)}'
            f'{lit(title, cls="h")}</div>'
            + (lit(text, cls="p") if text is not None else "")
            + (lit(question, cls="q") if question is not None else "") + rows
            + (f'<div class="okn">{svg("shield", cta, 22)}{lit(notice, tag="span")}</div>' if notice is not None else "")
            + (lit(cta_label, cls="cta sh", extra=' id="cta"') if cta_label is not None else "") + "</div>")


# ------------------------------------------- tarjetas orientativas e informativas
# Fichas aprobadas por el dueño en el chat "Incrementar patrones visuales" (30/11/2026).
# Medidas ESTIMADAS por GPT a partir de las imágenes aprobadas (no homologadas); alturas automáticas
# para que el contenido nunca se salga. Tallas: PENDIENTE de definición del dueño.
GUIDE_STYLES = ("B", "C", "D", "E")
INFO_STYLES = ("A", "D", "B2", "B3")


def b_guide(title, text, t, *, style="B", icon="calc", action=None):
    """Tarjeta orientativa: lleva a una explicación (p. ej. «¿Cómo se calcula mi disponible?»).
    B ícono lateral sobre fondo suave + divisor + flecha · C editorial con ilustración y botón secundario ·
    D acción circular · E ícono + divisor + enlace textual."""
    if style not in GUIDE_STYLES:
        raise ValueError("RENDER_GUIDE_STYLE_INVALID")
    if style in ("C", "E") and action is None:
        raise ValueError("RENDER_GUIDE_ACTION_REQUIRED")
    r = 14
    card = f"background:{t['surface']};border:1px solid {t['line']};border-radius:{r}px;"
    head = lit(title, cls="gt", extra=f' style="font-size:{17 if style != "B" else 15}px;font-weight:800;color:{t["ink"]}"')
    sub = lit(text, cls="gs", extra=f' style="font-size:{14 if style == "D" else 13}px;color:{t["muted"]};margin-top:3px;line-height:1.35"')
    box = lambda n, i: (f'<div style="flex:none;width:{n}px;height:{n}px;border-radius:{n // 4}px;background:{t["tint"]};'
                        f'display:flex;align-items:center;justify-content:center">{svg(icon, t["accent"], i, 1.9)}</div>')
    div = lambda h: f'<div style="flex:none;width:1px;align-self:stretch;margin:{h}px 0;background:{t["line"]}"></div>'
    if style == "B":
        return (f'<div style="{card}padding:14px 16px;display:flex;align-items:center;gap:12px">{box(48, 30)}{div(4)}'
                f'<div style="flex:1;min-width:0">{head}{sub}</div>{svg("arrow", t["ink"], 18)}</div>')
    if style == "D":
        circ = (f'<div style="flex:none;width:32px;height:32px;border-radius:50%;background:{t["accent"]};display:flex;'
                f'align-items:center;justify-content:center">{svg("arrow", t["surface"], 18, 2.2)}</div>')
        return (f'<div style="{card}padding:18px 20px;display:flex;align-items:center;gap:12px">'
                f'<div style="flex:1;min-width:0">{head}{sub}</div>{circ}</div>')
    if style == "E":
        link = lit(action, tag="span", extra=f' style="color:{t["accent"]};font-weight:700;font-size:14px"')
        return (f'<div style="{card}padding:16px;display:flex;align-items:center;gap:10px">{box(52, 34)}{div(2)}'
                f'<div style="flex:1;min-width:0">{head}{sub}<div style="display:flex;align-items:center;gap:4px;margin-top:8px">'
                f'{link}{svg("arrow", t["accent"], 16)}</div></div></div>')
    # C editorial: fondo suave, ilustración lateral (composición de íconos) y botón secundario
    ill = (f'<div style="flex:none;width:96px;height:96px;border-radius:50%;background:{t["surface"]};display:flex;'
           f'align-items:center;justify-content:center;position:relative">{svg(icon, t["accent"], 46, 1.6)}'
           f'<div style="position:absolute;right:-2px;bottom:6px;width:34px;height:34px;border-radius:50%;'
           f'background:{t["reward_bg"]};display:flex;align-items:center;justify-content:center">'
           f'{svg("coins", t["reward_icon"], 20)}</div></div>')
    btn = lit(action, tag="span", extra=(f' style="display:inline-flex;align-items:center;gap:6px;margin-top:12px;'
                                          f'padding:7px 14px;border-radius:999px;border:1.5px solid {t["accent"]};'
                                          f'color:{t["accent"]};font-weight:700;font-size:14px"'))
    head_c = lit(title, cls="gt", extra=f' style="font-size:20px;font-weight:800;color:{t["ink"]};line-height:1.2"')
    sub_c = lit(text, cls="gs", extra=f' style="font-size:15px;color:{t["muted"]};margin-top:6px;line-height:1.35"')
    return (f'<div style="background:{t["tint"]};border-radius:18px;padding:20px;display:flex;align-items:center;gap:12px">'
            f'<div style="flex:1;min-width:0">{head_c}{sub_c}{btn}</div>{ill}</div>')


def b_info_split(items, t, *, style="A", icon="calendar"):
    """Tarjeta informativa de dos datos (p. ej. disponible y próximo descuento).
    A sin contenedor, dos columnas con divisor · D tarjeta con divisor y caja de ícono ·
    B2 héroe sobre fondo suave con franja inferior (ícono + dato secundario) ·
    B3 dos módulos: principal sobre fondo suave y secundario con borde.
    items = [{"label": literal, "value": literal}, {...}]; el primer valor es el dato principal."""
    if style not in INFO_STYLES:
        raise ValueError("RENDER_INFO_STYLE_INVALID")
    if not isinstance(items, list) or len(items) != 2:
        raise ValueError("RENDER_INFO_ITEMS_INVALID")
    (a, b) = items
    lab = lambda x: lit(x["label"], extra=f' style="font-size:14px;color:{t["muted"]}"')
    v1 = lit(a["value"], extra=(f' style="font-size:{30 if style == "A" else 26}px;font-weight:800;color:{t["accent"]};'
                                  f'letter-spacing:-.5px;margin-top:2px;white-space:nowrap"'))
    v2 = lit(b["value"], extra=f' style="font-size:{19 if style == "A" else 18}px;font-weight:800;color:{t["ink"]};margin-top:4px"')
    div = f'<div style="flex:none;width:1px;align-self:stretch;background:{t["line"]}"></div>'
    if style == "B2":
        top = (f'<div style="background:{t["tint"]};padding:14px 16px">'
               + lit(a["label"], extra=f' style="font-size:14px;font-weight:600;color:{t["ink"]}"')
               + lit(a["value"], extra=(f' style="font-size:36px;font-weight:800;color:{t["accent"]};'
                                        f'letter-spacing:-.6px;margin-top:6px;white-space:nowrap"')) + '</div>')
        bot = (f'<div style="padding:12px 16px;display:flex;align-items:center;gap:8px">{svg(icon, t["accent"], 20)}'
               + lit(b["label"], tag="span", extra=f' style="font-size:13px;color:{t["muted"]}"')
               + lit(b["value"], tag="span", extra=f' style="font-size:14px;font-weight:700;color:{t["ink"]};margin-left:auto"')
               + '</div>')
        return (f'<div style="background:{t["surface"]};border:1px solid {t["line"]};border-radius:16px;overflow:hidden">'
                f'{top}{bot}</div>')
    if style == "B3":
        main = (f'<div style="flex:1.9;min-width:0;background:{t["tint"]};border-radius:12px;padding:12px">'
                + lit(a["label"], extra=f' style="font-size:12px;font-weight:600;color:{t["ink"]}"')
                + lit(a["value"], extra=(f' style="font-size:31px;font-weight:800;color:{t["accent"]};'
                                         f'letter-spacing:-.5px;margin-top:8px;white-space:nowrap"')) + '</div>')
        side = (f'<div style="flex:1;min-width:0;border:1px solid {t["line"]};border-radius:12px;padding:12px">'
                + lab(b) + lit(b["value"], extra=f' style="font-size:16px;font-weight:800;color:{t["ink"]};margin-top:8px"')
                + '</div>')
        return (f'<div style="background:{t["surface"]};border:1px solid {t["line"]};border-radius:16px;padding:8px;'
                f'display:flex;gap:8px;align-items:stretch">{main}{side}</div>')
    if style == "A":
        return (f'<div style="display:flex;align-items:center;gap:20px;padding:4px 0">'
                f'<div style="flex:1">{lab(a)}{v1}</div>{div}<div style="flex:1">{lab(b)}{v2}</div></div>')
    ibox = (f'<div style="flex:none;width:58px;height:58px;border-radius:14px;background:{t["tint"]};display:flex;'
            f'align-items:center;justify-content:center">{svg(icon, t["accent"], 34, 1.8)}</div>')
    return (f'<div style="background:{t["surface"]};border:1px solid {t["line"]};border-radius:15px;padding:15px;'
            f'display:flex;align-items:center;gap:14px"><div style="flex:1.25;min-width:0">{lab(a)}{v1}</div>{div}'
            f'<div style="flex:1;display:flex;align-items:center;gap:12px"><div style="flex:1">{lab(b)}{v2}</div>{ibox}</div></div>')


# ---------------------------------------------------- tarjetas transaccionales
# Fichas aprobadas el 30/11/2026 (decisión delegada por el dueño): A desglose clásico,
# B total protagonista, C descomposición modular, D resumen integrado sin contenedor.
# El renderer no calcula importes: todos los valores son literales del pedido. El total usa ink
# (un importe por descontar no es un estado positivo). El "+" de C solo aparece si sum_symbol=True,
# que el pedido declara cuando la relación aritmética está respaldada por su contrato.
# Ajuste medido sobre la ficha estimada: total 20 px en A/C/D (el título de 26 px sigue siendo el único héroe)
# y 36 px en B (el total es el héroe); módulos de C a 18 px.
TX_STYLES = ("A", "B", "C", "D")


def b_tx_summary(rows, total, t, *, style="A", sum_symbol=False):
    """rows = [{"label", "value"}, ...] conceptos; total = {"label", "value"}."""
    if style not in TX_STYLES:
        raise ValueError("RENDER_TX_STYLE_INVALID")
    if (not isinstance(rows, list) or not rows or not isinstance(total, dict)
            or any(not isinstance(r, dict) or not {"label", "value"} <= set(r) for r in rows + [total])):
        raise ValueError("RENDER_TX_ROWS_INVALID")
    if style == "C" and len(rows) != 2:
        raise ValueError("RENDER_TX_MODULAR_NEEDS_TWO_ROWS")
    if sum_symbol and style != "C":
        raise ValueError("RENDER_TX_SUM_SYMBOL_ONLY_C")
    nw = "white-space:nowrap"
    k = lambda x, fs=14, c="muted", w=400: lit(x["label"], tag="span", extra=f' style="font-size:{fs}px;font-weight:{w};color:{t[c]}"')
    v = lambda x, fs=16, w=700: lit(x["value"], tag="span", extra=f' style="font-size:{fs}px;font-weight:{w};color:{t["ink"]};{nw}"')
    row = lambda r, h: (f'<div style="display:flex;justify-content:space-between;align-items:center;gap:12px;'
                        f'min-height:{h}px">{k(r)}{v(r)}</div>')
    divider = f'<div style="height:1px;background:{t["line"]};margin:4px 0"></div>'
    tot = (f'<div style="display:flex;justify-content:space-between;align-items:center;gap:12px;padding-top:4px">'
           f'{k(total, 15, "ink", 600)}{v(total, 20, 800)}</div>')
    box = f'background:{t["surface"]};border:1px solid {t["line"]}'
    if style == "A":
        return (f'<div style="{box};border-radius:16px;padding:16px;display:flex;flex-direction:column;gap:8px">'
                + "".join(row(r, 32) for r in rows) + divider + tot + '</div>')
    if style == "D":
        return (f'<div style="padding:8px;display:flex;flex-direction:column;gap:6px">'
                + "".join(row(r, 28) for r in rows) + divider + tot + '</div>')
    if style == "B":
        top = (f'<div style="background:{t["tint"]};padding:16px;display:flex;flex-direction:column;gap:6px">'
               + k(total, 14, "ink", 600) + lit(total["value"], extra=(f' style="font-size:36px;font-weight:800;'
                                                                         f'color:{t["ink"]};letter-spacing:-.5px;{nw}"'))
               + '</div>')
        bot = (f'<div style="padding:16px;display:flex;flex-direction:column;gap:12px">'
               + "".join(row(r, 24) for r in rows) + '</div>')
        return f'<div style="{box};border-radius:20px;overflow:hidden">{top}{bot}</div>'
    mod = lambda r: (f'<div style="flex:1;min-width:0;background:{t["bg"]};border-radius:12px;padding:12px;'
                     f'display:flex;flex-direction:column;gap:6px">{k(r, 12)}{v(r, 18, 800)}</div>')
    plus = (f'<div style="flex:none;width:16px;text-align:center;font-size:16px;font-weight:700;color:{t["muted"]}">+</div>'
            if sum_symbol else '<div style="flex:none;width:0"></div>')
    totm = (f'<div style="background:{t["tint"]};border-radius:12px;padding:12px;display:flex;justify-content:space-between;'
            f'align-items:center;gap:12px">{k(total, 14, "ink", 600)}{v(total, 20, 800)}</div>')
    return (f'<div style="{box};border-radius:16px;padding:12px;display:flex;flex-direction:column;gap:12px">'
            f'<div style="display:flex;align-items:center;gap:8px">{mod(rows[0])}{plus}{mod(rows[1])}</div>{totm}</div>')


# ------------------------------------------------------- tarjetas accionables
# Fichas aprobadas el 30/11/2026 (decisión delegada por el dueño): A enlace horizontal compacto,
# B módulo editorial con acción textual, D acceso integrado sin contenedor. C descartada.
# Medidas ESTIMADAS por GPT; alturas automáticas. El par de colores sale de un módulo de THEME_ROLES.
ACTION_STYLES = ("A", "B", "D")
ACTION_MODULES = {"reward": ("reward_icon", "reward_bg"), "benefits": ("benefits_icon", "benefits_bg"),
                  "accent": ("accent", "tint")}


def b_action_card(title, text, t, *, style="A", action=None, icon="gift", module="reward"):
    """Tarjeta accionable: lleva a un módulo (p. ej. Saly Rewards). B exige `action` literal."""
    if style not in ACTION_STYLES:
        raise ValueError("RENDER_ACTION_STYLE_INVALID")
    if module not in ACTION_MODULES:
        raise ValueError("RENDER_ACTION_MODULE_INVALID")
    if style == "B" and action is None:
        raise ValueError("RENDER_ACTION_ACTION_REQUIRED")
    fg, bg = (t[r] for r in ACTION_MODULES[module])
    head = lambda size: lit(title, extra=f' style="font-size:{size}px;font-weight:800;color:{t["ink"]};line-height:1.2"')
    sub = lambda size: lit(text, extra=f' style="font-size:{size}px;color:{t["muted"]};margin-top:4px;line-height:1.35"')
    if style == "A":
        return (f'<div style="background:{t["surface"]};border:1px solid {t["line"]};border-radius:16px;padding:12px;'
                f'display:flex;align-items:center;gap:12px"><div style="flex:none;width:48px;height:48px;border-radius:12px;'
                f'background:{bg};display:flex;align-items:center;justify-content:center">{svg(icon, fg, 24)}</div>'
                f'<div style="flex:1;min-width:0">{head(16)}{sub(13)}</div>{svg("arrow", t["ink"], 20)}</div>')
    if style == "D":
        return (f'<div style="padding:12px 8px;display:flex;align-items:center;gap:12px;border-bottom:1px solid {t["line"]}">'
                f'{svg(icon, fg, 28)}<div style="flex:1;min-width:0">{head(16)}{sub(13)}</div>'
                f'{svg("arrow_ne", fg, 20, 2)}</div>')
    act = lit(action, tag="span", extra=f' style="font-size:14px;font-weight:700;color:{t["ink"]}"')
    ill = (f'<div style="flex:none;width:90px;height:90px;border-radius:50%;background:{t["surface"]};display:flex;'
           f'align-items:center;justify-content:center">{svg(icon, fg, 48, 1.6)}</div>')
    return (f'<div style="background:{bg};border-radius:20px;padding:16px;display:flex;align-items:center;gap:12px">'
            f'<div style="flex:1;min-width:0">{head(20)}{sub(14)}<div style="display:flex;align-items:center;gap:6px;'
            f'min-height:48px">{act}{svg("arrow", t["ink"], 18)}</div></div>{ill}</div>')


# ------------------------------------------------------- tarjetas promocionales
# Aprobadas el 30/11/2026 (decisión delegada por el dueño): A editorial con ilustración, B franja compacta,
# C visual vertical, D integrada con acción independiente. Según GPT ninguna equivale exactamente a los
# 7 estilos de b_banner, así que viven en un componente propio y b_banner queda intacto.
# Campañas temporales: `dismissible` dibuja el ícono de cerrar (sin comportamiento).
PROMO_STYLES = ("A", "B", "C", "D")


def b_promo_card(title, text, action, t, *, style="A", icon="sparkle", module="benefits", dismissible=False):
    if style not in PROMO_STYLES:
        raise ValueError("RENDER_PROMO_STYLE_INVALID")
    if module not in ACTION_MODULES:
        raise ValueError("RENDER_PROMO_MODULE_INVALID")
    fg, bg = (t[r] for r in ACTION_MODULES[module])
    close = (f'<div style="position:absolute;top:12px;right:12px">{svg("close", t["muted"], 16, 2)}</div>'
             if dismissible else "")
    head = lambda size: lit(title, extra=f' style="font-size:{size}px;font-weight:800;color:{t["ink"]};line-height:1.2"')
    sub = lambda size: lit(text, extra=f' style="font-size:{size}px;color:{t["muted"]};margin-top:4px;line-height:1.35"')
    act = lambda color: (f'<div style="display:flex;align-items:center;gap:6px;margin-top:10px">'
                         + lit(action, tag="span", extra=f' style="font-size:14px;font-weight:700;color:{color}"')
                         + svg("arrow", color, 18) + '</div>')
    if style == "A":
        ill = (f'<div style="flex:none;width:100px;height:100px;border-radius:50%;background:{t["surface"]};display:flex;'
               f'align-items:center;justify-content:center">{svg(icon, fg, 52, 1.6)}</div>')
        return (f'<div style="position:relative;background:{bg};border-radius:20px;padding:16px;display:flex;'
                f'align-items:center;gap:12px">{close}<div style="flex:1;min-width:0;padding-right:4px">'
                f'{head(20)}{sub(14)}{act(t["ink"])}</div>{ill}</div>')
    if style == "B":
        box = (f'<div style="flex:none;width:44px;height:44px;border-radius:50%;background:{bg};display:flex;'
               f'align-items:center;justify-content:center">{svg(icon, fg, 24)}</div>')
        return (f'<div style="position:relative;background:{t["surface"]};border:1px solid {t["line"]};border-radius:14px;'
                f'padding:12px;display:flex;align-items:flex-start;gap:12px">{close}{box}'
                f'<div style="flex:1;min-width:0;padding-right:16px">{head(16)}{sub(13)}{act(fg)}</div></div>')
    if style == "C":
        top = (f'<div style="background:{bg};height:112px;display:flex;align-items:center;justify-content:center">'
               f'{svg(icon, fg, 64, 1.5)}</div>')
        return (f'<div style="position:relative;background:{t["surface"]};border:1px solid {t["line"]};border-radius:20px;'
                f'overflow:hidden">{top}{close}<div style="padding:16px">{head(18)}{sub(14)}{act(fg)}</div></div>')
    # D integrada: fondo del módulo y superficie de acción independiente
    bar = (f'<div style="margin-top:10px;background:{t["surface"]};border-radius:8px;min-height:48px;padding:0 14px;'
           f'display:flex;align-items:center;justify-content:space-between">'
           + lit(action, tag="span", extra=f' style="font-size:14px;font-weight:700;color:{t["ink"]}"')
           + svg("arrow", t["ink"], 18) + '</div>')
    return (f'<div style="position:relative;background:{bg};border-radius:16px;padding:12px">{close}'
            f'<div style="padding-right:20px">{head(16)}{sub(14)}</div>{bar}</div>')


# ------------------------------------------------ tarjetas de estado y alertas
# Fichas propuestas por GPT el 01/12/2026 y aprobadas por decisión delegada del dueño: EST-01 estado destacado,
# EST-02 estado compacto, ALT-01 alerta contextual, ALT-02 alerta con resolución. Medidas ESTIMADAS a 390 px.
# Matriz de roles de GPT: éxito/en proceso/reprogramado = accent sobre tint; información = ink sobre tint;
# advertencia = warn sobre warn_bg (ALT-01 usa warn_bg también de fondo); error = danger sobre surface (no existe
# un fondo rojo en THEME_ROLES y no se inventa); premio y beneficio = sus módulos. El estado nunca se comunica
# solo por color: cada estado tiene su ícono y el texto literal lo dice.
STATUS_KINDS = ("EST-01", "EST-02", "ALT-01", "ALT-02")
STATUS_STATES = {
    "success": ("accent", "tint", "check"), "processing": ("accent", "tint", "clock"),
    "rescheduled": ("accent", "tint", "calendar"), "info": ("ink", "tint", "alert"),
    "warning": ("warn", "warn_bg", "alert"), "error": ("danger", "surface", "x"),
    "reward": ("reward_icon", "reward_bg", "gift"), "benefit": ("benefits_icon", "benefits_bg", "star"),
}


def b_status_card(title, text, t, *, kind="EST-02", state="processing", amount=None, action=None,
                  secondary=None, ill_src=None):
    """Tarjeta de estado o alerta. `amount` es {label, value}; textos literales del pedido.
    ALT-02 exige `action` (acción principal); `secondary` es opcional. ALT-01 no admite acciones."""
    if kind not in STATUS_KINDS:
        raise ValueError("RENDER_STATUS_KIND_INVALID")
    if state not in STATUS_STATES:
        raise ValueError("RENDER_STATUS_STATE_INVALID")
    if kind == "ALT-02" and action is None:
        raise ValueError("RENDER_STATUS_ACTION_REQUIRED")
    if kind == "ALT-01" and (action is not None or secondary is not None or amount is not None):
        raise ValueError("RENDER_STATUS_ALERT_NO_ACTIONS")
    if amount is not None and (not isinstance(amount, dict) or not {"label", "value"} <= set(amount)):
        raise ValueError("RENDER_STATUS_AMOUNT_INVALID")
    fg_r, bg_r, icon = STATUS_STATES[state]
    fg, ibg = t[fg_r], t[bg_r]
    ink, muted, line, surf = t["ink"], t["muted"], t["line"], t["surface"]
    nw = "white-space:nowrap"
    head = lambda fs: lit(title, extra=f' style="font-size:{fs}px;font-weight:800;color:{ink};line-height:1.2"')
    sub = lambda fs, c=muted: lit(text, extra=f' style="font-size:{fs}px;color:{c};margin-top:4px;line-height:1.35"')
    ibox = lambda box, ic, r: (f'<div style="flex:none;width:{box}px;height:{box}px;border-radius:{r}px;background:{ibg};'
                               f'{"border:1px solid " + line + ";" if bg_r == "surface" else ""}'
                               f'display:flex;align-items:center;justify-content:center">{svg(icon, fg, ic, 2)}</div>')
    if kind == "EST-02":
        amt = ""
        if amount is not None:
            amt = (f'<div style="display:flex;justify-content:space-between;align-items:center;gap:12px;margin-top:8px">'
                   + lit(amount["label"], tag="span", extra=f' style="font-size:13px;color:{muted}"')
                   + lit(amount["value"], tag="span", extra=f' style="font-size:18px;font-weight:800;color:{t["accent"]};{nw}"')
                   + '</div>')
        return (f'<div style="background:{surf};border:1px solid {line};border-radius:16px;padding:16px;display:flex;'
                f'align-items:flex-start;gap:12px">{ibox(46, 24, 12)}<div style="flex:1;min-width:0">{head(16)}'
                f'{sub(14)}{amt}</div>{svg("arrow", muted, 20) if action is None else ""}</div>')
    if kind == "ALT-01":
        warn = state == "warning"
        cbg = t["warn_bg"] if warn else surf
        return (f'<div style="background:{cbg};border:1px solid {line};border-radius:16px;padding:14px;display:flex;'
                f'align-items:flex-start;gap:12px">{ibox(38, 22, 10) if not warn else '<div style="flex:none;width:38px;'
                f'height:38px;border-radius:10px;background:' + surf + ';display:flex;align-items:center;justify-content:center">'
                + svg(icon, fg, 22, 2) + '</div>'}<div style="flex:1;min-width:0">{head(15)}{sub(14, ink if warn else muted)}'
                f'</div></div>')
    if kind == "ALT-02":
        btn = lit(action, extra=(f' style="height:48px;border-radius:14px;background:{t["accent"]};color:{surf};'
                                 f'font-size:16px;font-weight:800;display:flex;align-items:center;justify-content:center;'
                                 f'margin-top:16px"'))
        sec = (lit(secondary, extra=f' style="font-size:14px;font-weight:700;color:{t["accent"]};text-align:center;'
                                    f'margin-top:12px"') if secondary is not None else "")
        return (f'<div style="background:{surf};border:1px solid {line};border-radius:20px;padding:18px">'
                f'<div style="display:flex;align-items:flex-start;gap:12px">{ibox(52, 28, 14)}<div style="flex:1;min-width:0">'
                f'{head(17)}{sub(14)}</div></div>{btn}{sec}</div>')
    # EST-01: estado destacado
    art = (f'<img src="{ill_src}" alt="" style="width:92px;height:92px;object-fit:contain">' if ill_src
           else f'<div style="width:72px;height:72px;border-radius:50%;background:{ibg};display:flex;align-items:center;'
                f'justify-content:center">{svg(icon, fg, 36, 2)}</div>')
    amt = ""
    if amount is not None:
        amt = (lit(amount["label"], extra=f' style="font-size:13px;color:{muted};margin-top:12px"')
               + lit(amount["value"], extra=(f' style="font-size:30px;font-weight:800;color:{t["accent"]};'
                                             f'letter-spacing:-.4px;{nw}"')))
    act = ""
    if action is not None:
        act = (f'<div style="height:1px;background:{line};margin:16px 0 12px"></div><div style="display:flex;'
               f'align-items:center;justify-content:center;gap:6px;min-height:44px">'
               + lit(action, tag="span", extra=f' style="font-size:15px;font-weight:800;color:{t["accent"]}"')
               + svg("arrow", t["accent"], 18) + '</div>')
    return (f'<div style="position:relative;overflow:hidden;background:{surf};border:1px solid {line};border-radius:24px;'
            f'padding:20px;text-align:center"><div style="position:absolute;top:-40px;right:-40px;width:120px;height:120px;'
            f'border-radius:50%;background:{t["tint"]}"></div><div style="position:relative;display:flex;flex-direction:column;'
            f'align-items:center">{art}<div style="margin-top:12px">{head(21)}</div>{sub(14)}{amt}</div>{act}</div>')


# ------------------------------------------------ aviso del sistema (system_notice)
# Ficha de GPT (01/12/2026) a pedido del dueño: con un adelanto en proceso, el inicio lo avisa con un MENSAJE del
# sistema y no con una tarjeta de producto. Sin borde, sin sombra, sin flecha, sin ilustración; monto pequeño y
# neutro dentro del texto (nunca en accent). AV-01 franja sobre la tarjeta principal (recomendada por GPT), AV-02
# línea dentro de la tarjeta principal (después del botón), AV-03 barra a todo el ancho bajo el encabezado.
# AV-04 (flotante) quedó fuera: en la prueba tapaba la ayuda. Tonos: normal = accent sobre tint; demora =
# warn sobre warn_bg; error confirmado = danger sobre surface. El tiempo estimado lo da el sistema, no se inventa.
NOTICE_STYLES = ("AV-01", "AV-02", "AV-03")
NOTICE_TONES = {"normal": ("accent", "tint", "clock"), "delay": ("warn", "warn_bg", "clock"),
                "error": ("danger", "surface", "alert")}


def b_system_notice(state, detail, t, *, action=None, style="AV-01", tone="normal"):
    """Aviso del sistema con `state` y `detail` literales (p. ej. monto y tiempo); `action` es un enlace textual."""
    if style not in NOTICE_STYLES:
        raise ValueError("RENDER_NOTICE_STYLE_INVALID")
    if tone not in NOTICE_TONES:
        raise ValueError("RENDER_NOTICE_TONE_INVALID")
    fg_r, bg_r, icon = NOTICE_TONES[tone]
    ink, muted, acc = t["ink"], t["muted"], t["accent"]
    small = style == "AV-02"
    txt = (lit(state, extra=f' style="font-size:{13 if small else 14}px;font-weight:600;color:{ink};line-height:1.25"')
           + lit(detail, extra=f' style="font-size:{12 if small else 13}px;color:{muted};margin-top:2px;line-height:1.3"'))
    link = (lit(action, tag="span", extra=f' style="flex:none;font-size:13px;font-weight:700;color:{acc}"')
            if action is not None else "")
    row = (f'{svg(icon, t[fg_r], 18 if small else 20, 2.2)}<div style="flex:1;min-width:0;text-align:left">{txt}</div>'
           f'{link}')
    if style == "AV-02":
        return (f'<div class="notice" style="border-top:1px solid {t["line"]};margin-top:14px;padding-top:12px;'
                f'display:flex;align-items:center;gap:10px">{row}</div>')
    if style == "AV-03":
        return (f'<div class="notice" style="margin:0 -20px;background:{t[bg_r]};padding:10px 20px;display:flex;'
                f'align-items:center;gap:10px">{row}</div>')
    return (f'<div class="notice" style="background:{t[bg_r]};border-radius:8px;padding:12px;display:flex;'
            f'align-items:center;gap:10px">{row}</div>')


# ---------------------------------------------------- Inicio SALY v2 (referencia del dueño 01/12/2026)
# Imagen de referencia enviada por el dueño: encabezado con logo a la izquierda y campana a la derecha; saludo sin
# palabra verde; aviso de adelanto en proceso como tarjeta crema con ícono ámbar grande, título, detalle y enlace
# verde con flecha; tarjeta blanca del monto alineada a la izquierda con flecha, botón verde y fila de próximo
# descuento DENTRO de la tarjeta; accesos solo con ícono de color y nombre (sin cuadro de fondo); barra inferior
# con nombres y marca del activo. Textos: todos literales del pedido.
def gsvg(name, c1, c2, size, sw, gid):
    """Ícono de línea con degradado vertical entre dos colores de la identidad (claro arriba, oficial abajo)."""
    grad = (f'<defs><linearGradient id="{gid}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{c1}"/>'
            f'<stop offset="1" stop-color="{c2}"/></linearGradient></defs>')
    return svg(name, f"url(#{gid})", size, sw).replace(">", ">" + grad, 1)


# Especificación visual del Home SALY (GPT, 01/12/2026, «Esto uso» del dueño 10:39 Lima). Valores medidos en la
# imagen de referencia y normalizados por GPT; los que no son tokens oficiales quedan aquí como valores del
# componente aprobados por el dueño, PENDIENTES de homologación en la identidad (saly.v_identity_current).
HOME_V2_SPEC = {
    "bg_top": "#FFFFFF", "bg_bottom": "#F5FAFA", "text_secondary": "#475569", "separator": "#E2E8F0",
    "notice_bg": "#FEF7E1", "notice_border": "#F2E6BF", "notice_icon": "#D8A00A",
    "icon_disponible": "#0B99E3", "icon_adelantos": "#008200", "icon_plus": "#D69F0A", "icon_rewards": "#9C23FB",
    "card_shadow": "0 4px 16px rgba(8,22,49,.06)",
}


def b_owner_notice(state, detail, action, t, spec=HOME_V2_SPEC):
    """OperationalStatusBanner: fondo #FEF7E1, borde 1 px #F2E6BF, ícono 32 pt trazo 2 #D8A00A, radio 16, padding 16,
    separación 12, sin degradado ni sombra. Título 16/600, descripción 14/400, acción 14/600."""
    return (f'<div class="notice" style="background:{spec["notice_bg"]};border:1px solid {spec["notice_border"]};'
            f'border-radius:20px;padding:14px 14px;display:flex;align-items:center;gap:12px">'
            f'{svg("clock_fast", spec["notice_icon"], 40, 2.2)}<div style="flex:1;min-width:0">'
            + lit(state, extra=f' style="font-size:18px;font-weight:700;color:{t["ink"]};line-height:23px"')
            + lit(detail, extra=f' style="font-size:12.5px;font-weight:400;color:{t["ink"]};line-height:18px;margin-top:2px;letter-spacing:-.2px;white-space:nowrap"')
            + f'<div style="display:flex;align-items:center;gap:2px;margin-top:6px">'
            + lit(action, tag="span", extra=f' style="font-size:16px;font-weight:700;color:{t["accent"]};line-height:22px"')
            + svg("chevron", t["accent"], 17, 2.4) + '</div></div></div>')


def b_status_ios(ink):
    """Barra de estado con señal, wifi y batería dibujados (marco del teléfono; no son textos del pedido)."""
    sig = ('<svg width="19" height="12" viewBox="0 0 19 12" fill="' + ink + '"><rect x="0" y="8" width="3.2" height="4" rx="1"/>'
           '<rect x="5" y="5.5" width="3.2" height="6.5" rx="1"/><rect x="10" y="3" width="3.2" height="9" rx="1"/>'
           '<rect x="15" y="0" width="3.2" height="12" rx="1"/></svg>')
    wifi = ('<svg width="17" height="12" viewBox="0 0 17 12" fill="none" stroke="' + ink + '" stroke-width="2" '
            'stroke-linecap="round"><path d="M1.5 4.2a10 10 0 0 1 14 0"/><path d="M4.2 7a6 6 0 0 1 8.6 0"/>'
            '<circle cx="8.5" cy="10" r="1.2" fill="' + ink + '" stroke="none"/></svg>')
    bat = ('<svg width="27" height="13" viewBox="0 0 27 13"><rect x=".75" y=".75" width="22.5" height="11.5" rx="3.2" '
           'fill="none" stroke="' + ink + '" stroke-opacity=".45" stroke-width="1.3"/><rect x="2.6" y="2.6" width="17" height="7.8" '
           'rx="1.8" fill="' + ink + '"/><path d="M24.8 4.6v3.8c.9-.3 1.4-1 1.4-1.9s-.5-1.6-1.4-1.9z" fill="' + ink + '" '
           'fill-opacity=".45"/></svg>')
    return f'<div class="status" style="color:{ink};gap:6px">{sig}{wifi}{bat}</div>'


def _home_v2(spec, t, logo, variant):
    c, cta = spec["copy"], spec["cta_bg"]
    for k in ("Saludo", "Disponible", "Monto", "CTA", "Descuento"):
        if k not in c:
            raise SystemExit(f"RENDER_COPY_MISSING:{k}")
    notice_keys = ("Aviso", "AvisoDetalle", "AvisoAccion")
    has_notice = [k in c for k in notice_keys]
    if any(has_notice) and not all(has_notice):
        raise SystemExit("RENDER_COPY_MISSING:" + ",".join(k for k, h in zip(notice_keys, has_notice) if not h))
    labels = _access_labels(c)
    if labels is None:
        raise SystemExit("RENDER_COPY_MISSING:Acceso1,Acceso2,Acceso3,Acceso4")
    nav_keys = [f"Nav{i}" for i in range(1, 5)]
    if not all(k in c for k in nav_keys):
        raise SystemExit("RENDER_COPY_MISSING:" + ",".join(k for k in nav_keys if k not in c))
    S = HOME_V2_SPEC
    ink, sec, sep = t["ink"], S["text_secondary"], S["separator"]
    head = (f'<div style="display:flex;align-items:center;justify-content:space-between;min-height:44px">'
            f'<img id="logo" src="data:image/png;base64,{logo}" alt="logo" style="height:44px">'
            f'<span style="position:relative;display:inline-flex">{svg("bell", ink, 32, 2)}'
            f'<span style="position:absolute;top:0;right:1px;width:9px;height:9px;border-radius:50%;background:{t["accent"]};'
            f'border:2px solid {t["surface"]}"></span></span></div>')
    hello = lit(c["Saludo"], extra=f' style="font-size:30px;font-weight:700;color:{ink};line-height:36px;letter-spacing:-.4px"')
    date = (lit(c["DescuentoFecha"], tag="span", extra=f' style="font-size:17px;font-weight:700;color:{ink};line-height:22px"')
            if "DescuentoFecha" in c else "")
    disc = lit(c["Descuento"], tag="span", extra=f' style="flex:1;font-size:16px;font-weight:400;color:{ink};line-height:22px"') + date
    # AvailableBalanceCard: blanco, radio 20, padding 16, sin borde, sombra 0 4 16 #081631 6 %, separador 1 px #E2E8F0.
    hero = (f'<div class="card" data-nogrow="1" style="text-align:left;padding:16px;border:none;border-radius:20px;'
            f'box-shadow:{S["card_shadow"]}">'
            f'<div style="display:flex;align-items:center;justify-content:space-between;gap:8px"><div>'
            + lit(c["Disponible"], extra=f' style="font-size:16.5px;font-weight:500;color:{ink};line-height:22px"')
            + f'<div class="hero-a" style="color:{ink};font-size:46px;font-weight:700;line-height:54px;margin-top:4px;'
            f'letter-spacing:-.8px" data-literal="{esc(c["Monto"])}">{esc(c["Monto"])}</div></div>{svg("chevron", ink, 22, 2)}</div>'
            # Button.Primary: sólido #008200, alto 48, radio 24, texto 16/600, sin degradado ni sombra.
            + lit(c["CTA"], cls="cta inl", extra=(' id=cta style="height:50px;border-radius:25px;font-size:19px;font-weight:700;'
                                                  'margin-top:14px;background-image:none;box-shadow:none"'))
            + f'<div style="height:1px;background:{sep};margin:16px 0 12px"></div>'
            f'<div style="display:flex;align-items:center;gap:10px">{svg("calendar", t["accent"], 26, 2)}{disc}</div></div>')
    # Accesos: ícono lineal 28 pt, trazo 2, sin relleno, degradado ni fondo; texto 12/500; separación ícono-texto 6.
    icons = [("coins_stack", S["icon_disponible"]), ("wallet", S["icon_adelantos"]), ("crown", S["icon_plus"]),
             ("star", S["icon_rewards"])]
    acc = ('<div style="display:flex;justify-content:space-between;gap:8px">' + "".join(
        f'<span style="flex:1;min-width:48px;display:flex;flex-direction:column;align-items:center;gap:6px">'
        f'{svg(i, col, 38, 2.1)}' + lit(lab, tag="span", extra=f' style="font-size:15px;font-weight:700;color:{ink};'
                                                         f'text-align:center;line-height:18px;max-width:84px"') + '</span>'
        for (i, col), lab in zip(icons, labels)) + '</div>')
    blocks = [b_status_ios(ink), head, hello]
    if all(has_notice):
        blocks.append(b_owner_notice(c["Aviso"], c["AvisoDetalle"], c["AvisoAccion"], t))
    blocks += [hero, acc]
    if "Ayuda" in c:
        blocks.append(b_iconrow("chat", ink, c["Ayuda"]))
    # BottomNavigation: blanco, radio superior 24, 64 + área segura, íconos 24 trazo 2, activo #008200, inactivo
    # navy, indicador 28 × 3, cuatro columnas iguales; etiquetas 11/500.
    parts = []
    for n, (ic, k) in enumerate(zip(("home", "clock", "grid", "user"), nav_keys)):
        col = t["accent"] if n == 0 else ink
        mark = (f'<span style="position:absolute;bottom:-8px;width:48px;height:4px;border-radius:2px;background:{col}"></span>'
                if n == 0 else "")
        parts.append(f'<div style="position:relative;flex:1;display:flex;flex-direction:column;align-items:center;gap:3px">'
                     f'{svg(ic, col, 28, 2)}' + lit(c[k], tag="span", extra=f' style="font-size:14px;font-weight:{600 if n == 0 else 500};color:{col};'
                                                                         f'line-height:14px"') + mark + '</div>')
    nav = (f'<div class="nav" style="height:84px;padding-bottom:20px;border-top:none;border-radius:24px 24px 0 0;'
           f'box-shadow:0 -4px 16px rgba(8,22,49,.05);background:{t["surface"]}">' + "".join(parts) + '</div>')
    # Único degradado del diseño: fondo vertical #FFFFFF → #F5FAFA; sin ondas decorativas.
    under = f'<div style="position:absolute;inset:0;background:linear-gradient(180deg,{S["bg_top"]} 0%,{S["bg_bottom"]} 100%)"></div>'
    return blocks, [nav], under


COMPONENTS = {
    "access": b_access, "navigation": b_nav, "banner": b_banner,
    "selection": b_options, "hero": b_hero_amount, "field": b_field,
    "note": b_note, "summary": b_summary, "icon_row": b_iconrow,
    "route": b_route, "document": b_document, "cta": b_cta_anchored,
    "status": b_status, "header": b_header, "icon_slot": b_slot,
    "code_cells": b_code_cells, "status_ring": b_status_ring,
    "text": b_text, "error": b_error, "action_row": b_action_row, "inline_message": b_inline_message,
    "inline_action": b_inline_action, "inline_meta": b_inline_meta, "sheet": b_sheet,
    "guide_card": b_guide, "info_split": b_info_split, "action_card": b_action_card,
    "promo_card": b_promo_card, "tx_summary": b_tx_summary, "status_card": b_status_card, "system_notice": b_system_notice,
}


# --------------------------------------------------------- adaptadores de copy
def split_amount(text: str) -> tuple[str, str]:
    m = re.fullmatch(r"(S/ [0-9][0-9.,]*) (.+)", text)
    if not m:
        raise SystemExit(f"RENDER_COPY_PATTERN_UNSUPPORTED:{text!r}")
    return m.group(1), m.group(2)


def split_sep(text: str, sep: str) -> tuple[str, str]:
    if text.count(sep) != 1:
        raise SystemExit(f"RENDER_COPY_PATTERN_UNSUPPORTED:{text!r}")
    a, b = text.split(sep)
    return a, b


# ------------------------------------------------------------------ recetas
def _solicitar(spec, t, logo, variant):
    c, cta = spec["copy"], spec["cta_bg"]
    selected = spec.get("selected", "Recomendado")  # restricción sellada: S/ 299 Recomendado con check
    if selected not in ("Emergencia", "Recomendado", "Maximo"):
        raise SystemExit(f"RENDER_SELECTED_OPTION_INVALID:{selected!r}")
    dl, da = split_sep(c["Disponible"], ": ")
    ol, ov = split_sep(c["OtroMonto"], " · ")
    cl, cv = split_sep(c["Comision"], "  ")
    rl, rv = split_sep(c["Restante"], "  ")
    opts = [(k, c[k], split_amount(c[k])) for k in ("Emergencia", "Recomendado", "Maximo")]
    summary = b_summary([(c["Comision"], "coins", t["muted"], cl, cv, False),
                         (c["Restante"], "wallet", cta, rl, rv, True)])
    hero_center = variant in ("B",)
    blocks = [b_status(t["ink"]), b_header(logo, t["ink"], True), lit(c["Title"], cls="title"),
              b_hero_amount(c["Disponible"], dl + ":", da, align="center" if hero_center else "left"),
              lit(c["Pregunta"], cls="q"), b_options(opts, selected, t["accent"], t["surface"]),
              b_field(c["OtroMonto"], ol, ov)]
    if spec.get("visual", {}).get("field_error"):
        blocks[-1] = blocks[-1].replace('class="field"', f'class="field" style="border:2px solid {t["danger"]}"')
        if "Error" in c:
            blocks.append(b_error(c["Error"], t["danger"]))
        if "ErrorDetalle" in c:
            blocks.append(lit(c["ErrorDetalle"], cls="errd"))
    if variant == "C":  # resumen antes de la nota de tarifa
        blocks += [summary, b_note(t["accent"], c["Tarifa"], c["Tarifario"])]
    else:
        blocks += [b_note(t["accent"], c["Tarifa"], c["Tarifario"]), summary]
    return blocks, [b_cta_anchored(c["CTA"]), '<div class="homebar"></div>'], ""


def _access_labels(c):
    """Nombres de los 4 accesos (Acceso1..Acceso4): todos o ninguno."""
    keys = [f"Acceso{i}" for i in range(1, 5)]
    present = [k in c for k in keys]
    if not any(present):
        return None
    if not all(present):
        raise SystemExit("RENDER_COPY_MISSING:" + ",".join(k for k, p in zip(keys, present) if not p))
    return [c[k] for k in keys]


def _home(spec, t, logo, variant):
    c, cta = spec["copy"], spec["cta_bg"]
    if "CTA" not in c:
        raise SystemExit("RENDER_COPY_MISSING:CTA")
    cta_label = c["CTA"]
    hero = (f'<div class="card halo center">{lit(c["Disponible"], cls="hero-l")}'
            f'<div class="hero-a" style="color:{t["ink"]}" data-literal="{esc(c["Monto"])}">{esc(c["Monto"])}</div>'
            f'{lit(cta_label, cls="cta inl", extra=" id=cta")}</div>')
    if variant == "B":
        hero = hero.replace("card halo center", "card halo")
    blocks = [b_status(t["ink"]), b_header(logo, t["ink"], False), lit(c["Saludo"], cls="title"), hero,
              b_iconrow("calendar", cta, c["Descuento"])]
    slot = b_slot([("wallet", t["accent"], t["tint"]), ("clock", t["accent"], t["tint"]),
                   ("star", t["reward_icon"], t["reward_bg"]), ("grid", t["benefits_icon"], t["benefits_bg"])],
                  _access_labels(c))
    help_row = b_iconrow("chat", t["ink"], c["Ayuda"])
    blocks += ([help_row, slot] if variant == "C" else [slot, help_row])
    return blocks, [b_nav(cta, t["ink"])], ""


# Set 01: recovered conceptual directions; original pixel fidelity not claimed.
# Opt-in layouts preserve the sealed HOME_COMPACTO_V1 recipe.
HOME_STYLES = ("MINIMAL", "BENTO", "HERO", "CAMPAIGN", "HABITUAL", "MULTICOLOR")


def candidate_variants(spec):
    layout = spec["layout"]
    if layout != "APP_HOME_GENERIC_V1":
        return RECIPES[layout]["variants"]
    visual = spec.get("visual") or {}
    if not isinstance(visual, dict):
        raise ValueError("RENDER_VISUAL_CONFIG_INVALID")
    config = visual.get("components", spec.get("components")) or {}
    if not isinstance(config, dict) or any(config.get(k) is not None and not isinstance(config[k], dict) for k in ("hero", "access", "selection", "banner", "navigation")):
        raise ValueError("RENDER_HOME_COMPONENTS_INVALID")
    return [v for v in HOME_STYLES if
            (v != "CAMPAIGN" or config.get("banner")) and
            (v != "HABITUAL" or not config.get("banner")) and
            (v != "MULTICOLOR" or (config.get("access") and config["access"].get("style") in (None, "multicolor")))]


def _home_concept(spec, t, logo, variant):
    """Generic home: composition driven by sealed copy, not product labels."""
    c, cta = spec["copy"], spec["cta_bg"]
    config = spec.get("components") or {}
    hero = config.get("hero") or {}
    label_key, value_key = hero.get("label_key"), hero.get("value_key")
    if not label_key or not value_key or label_key not in c or value_key not in c:
        raise ValueError("RENDER_HOME_HERO_COPY_MISSING")
    title_key = config.get("title_key")
    if title_key is not None and title_key not in c:
        raise ValueError("RENDER_HOME_TITLE_COPY_MISSING")
    blocks = [b_status(t["ink"]), b_header(logo, t["ink"], False)]
    if title_key:
        blocks.append(lit(c[title_key], cls="title"))
    if variant not in candidate_variants(spec):
        raise ValueError("RENDER_HOME_STYLE_INCOMPATIBLE")
    card_class = {"MINIMAL": "card", "BENTO": "card", "HERO": "card halo center",
                  "CAMPAIGN": "card halo", "HABITUAL": "card", "MULTICOLOR": "card"}.get(variant)
    if card_class is None:
        raise ValueError("RENDER_HOME_STYLE_UNKNOWN")
    main_card = (f'<div class="{card_class}">{lit(c[label_key], cls="hero-l")}'
                 f'{lit(c[value_key], cls="hero-a")}'
                 + (lit(c["CTA"], cls="cta inl", extra=' id="cta"') if "CTA" in c else "") + "</div>")
    rows = config.get("rows") or []
    row_blocks = [b_iconrow(row["icon"], t["accent"], c[row["copy_key"]]) for row in rows]
    if variant == "BENTO" and row_blocks:
        blocks.append('<div style="display:grid;grid-template-columns:3fr 2fr;gap:10px;align-items:stretch">' +
                      main_card + row_blocks.pop(0) + '</div>')
    else:
        blocks.append(main_card)
    if variant == "HABITUAL":
        blocks[-1] = blocks[-1].replace('class="card"', 'class="card" style="padding:12px 16px"', 1)
    if variant == "HERO":
        blocks[-1] = blocks[-1].replace('class="card halo center"', 'class="card halo center" style="padding-block:28px"')
    blocks.extend(row_blocks)
    access = config.get("access")
    if access:
        blocks.append(b_access(access["items"], t, access.get("columns", 4),
                               access.get("enriched", False), "multicolor" if variant == "MULTICOLOR" else access.get("style"),
                               page_count=access.get("page_count"), page_index=access.get("page_index", 0)))
    selection = config.get("selection")
    if selection:
        blocks.append(b_options(selection["items"], selection["selected"], t["accent"],
                                t["surface"], columns=selection.get("columns", 2)))
    banner = config.get("banner")
    if banner:
        banner_block = b_banner(banner["title"], t, banner.get("detail", ""), banner.get("action", ""), banner.get("icon"),
                                style=banner.get("style"), photo=banner.get("photo"),
                                page_count=banner.get("page_count"), page_index=banner.get("page_index", 0),
                                dismissible=banner.get("dismissible", False))
        if variant == "CAMPAIGN":
            blocks.insert(3 if title_key else 2, banner_block)
        else:
            blocks.append(banner_block)
    navigation = config.get("navigation")
    fixed = ([b_nav(cta, t["nav_inactive"], navigation["items"], navigation.get("active", 0),
                    style=navigation.get("style"), theme=t, active_fg=spec["cta_fg"], action_index=navigation.get("action_index"))]
             if navigation else ['<div class="homebar"></div>'])
    return blocks, fixed, ""


def _lf_oferta(spec, t, logo, variant):
    """A: banda navy + cuota centrada en tarjeta superpuesta. B: la cuota vive dentro de la banda navy
    (cifra grande sobre oscuro) y debajo van ruta y carta. C: banda + cuota alineada a la izquierda con
    la ruta y la carta en una sola tarjeta. Logo LF para fondo oscuro."""
    c, cta = spec["copy"], spec["cta_bg"]
    m = re.fullmatch(r"Tu deuda de (\S+) pasa a (\S+)", c["Traslado"])
    if not m:
        raise SystemExit(f"RENDER_COPY_PATTERN_UNSUPPORTED:{c['Traslado']!r}")
    head = [b_status(t["band_ink"]), b_header(logo, t["band_ink"], False),
            lit(c["Titulo"], cls="title", extra=f' style="color:{t["band_ink"]}"')]
    route, doc = b_route(c["Traslado"], m.group(1), m.group(2)), b_document(c["Carta"])
    if variant == "B":
        hero = (f'<div class="hero-card" style="color:{t["band_ink"]};padding:4px 0 18px">'
                f'{lit(c["Cuota"], cls="hero-a", extra=" style=font-size:56px")}'
                f'{lit(c["Plazo"], cls="hero-s", extra=f" style=color:{t['band_ink']}")}'
                f'{lit(c["Total"], cls="chip", tag="span", extra=f" style=background:rgba(255,255,255,.12);color:{t['line']}")}</div>')
        return head + [hero, route, doc], [b_cta_anchored(c["CTA"]), '<div class="homebar"></div>'], \
            '<div class="band" style="height:320px"></div>'
    hero = b_hero_amount("", "", c["Cuota"], sub=c["Plazo"], chip_lit=c["Total"],
                         align="center" if variant == "A" else "left")
    if variant == "C":
        combo = (f'<div class="route">{route[len("<div class=\"route\">"):-6]}'
                 f'<div style="height:14px"></div>{doc}</div>')
        return head + [hero, combo], [b_cta_anchored(c["CTA"]), '<div class="homebar"></div>'], \
            '<div class="band" style="height:250px"></div>'
    return head + [hero, route, doc], [b_cta_anchored(c["CTA"]), '<div class="homebar"></div>'], \
        '<div class="band" style="height:250px"></div>'


# ------------------------------------------------------- recetas del flujo de adelanto
def _pair(text: str) -> tuple[str, str]:
    """'Etiqueta  valor' (doble espacio), 'Etiqueta: valor' o 'Etiqueta S/ n'."""
    for sep in ("  ", ": "):
        if sep in text:
            a, b = text.split(sep, 1)
            return a + (":" if sep == ": " else ""), b
    m = re.fullmatch(r"(.+?) (S/ [0-9][0-9.,]*)", text)
    if m:
        return m.group(1), m.group(2)
    raise SystemExit(f"RENDER_COPY_PATTERN_UNSUPPORTED:{text!r}")


def _rows(c: dict, t: dict, cta: str, hl_first: bool) -> str:
    keys = sorted((k for k in c if re.fullmatch(r"Fila\d+", k)), key=lambda k: int(k[4:]))
    if not keys:
        return ""
    icons = ["wallet", "coins", "calendar", "doc"]
    rows = []
    for n, k in enumerate(keys):
        a, b = _pair(c[k])
        rows.append((c[k], icons[n % len(icons)], cta if (hl_first and n == 0) else t["muted"], a, b,
                     hl_first and n == 0))
    return b_summary(rows)


def _head(c, t, logo):
    out = [b_status(t["ink"]), b_header(logo, t["ink"], True)]
    return out


def _fixed(c, t, cta, nav=True):
    out = []
    if "CTA" in c:
        out.append(lit(c["CTA"], cls="cta anch" + (" nv" if nav else ""), extra=' id="cta"'))
    if nav:
        out.append(b_nav(cta, t["nav_inactive"]))
    else:
        out.append('<div class="homebar"></div>')
    return out


def _otp(spec, t, logo, variant):
    """Verificación con código: A resumen y luego código; B código primero; C resumen compacto al final."""
    c, cta, vis = spec["copy"], spec["cta_bg"], spec.get("visual", {})
    blocks = _head(c, t, logo)
    if "Titulo" in c:
        blocks.append(lit(c["Titulo"], cls="title"))
    if "Subtitulo" in c:
        blocks.append(lit(c["Subtitulo"], cls="sub"))
    summary = _rows(c, t, cta, True)
    otp = []
    if "OtpLabel" in c:
        otp.append(lit(c["OtpLabel"], cls="q"))
    if "OtpTexto" in c:
        otp.append(b_inline_message(c["OtpTexto"], "mail", t["muted"], c.get("OtpDestino")))
    err = bool(vis.get("otp_error"))
    otp.append(b_code_cells(6, err))
    if "Error" in c:
        otp.append(b_error(c["Error"], t["danger"]))
    if "ErrorDetalle" in c:
        otp.append(lit(c["ErrorDetalle"], cls="errd"))
    if "Reenvio" in c:
        otp.append(b_inline_action(c["Reenvio"], c.get("ReenvioAccion")))
    otp_card = '<div class="card" style="display:flex;flex-direction:column;gap:14px">' + "".join(otp) + "</div>"
    if variant == "B":
        blocks += [otp_card] + ([summary] if summary else [])
    elif variant == "C":
        blocks += ([summary] if summary else []) + otp
    else:
        blocks += ([summary] if summary else []) + [otp_card]
    return blocks, _fixed(c, t, cta), ""


_RESULT_ICON = {"success": ("check", "accent", "tint"), "processing": ("laptop", "accent", "tint"),
                "error": ("wifi", "danger", "warn_bg"), "field_error": ("alert", "danger", "warn_bg")}


def _result(spec, t, logo, variant):
    """Resultado de un paso: A icono centrado y texto centrado; B icono dentro de una tarjeta con el texto;
    C icono y texto a la izquierda."""
    c, cta, vis = spec["copy"], spec["cta_bg"], spec.get("visual", {})
    kind = vis.get("icon", "success")
    if kind not in _RESULT_ICON:
        raise SystemExit(f"RENDER_VISUAL_UNSUPPORTED:{kind}")
    ic, fg, bg = _RESULT_ICON[kind]
    left = variant == "C"
    ring = b_status_ring(ic, t[fg], t[bg], left)
    al = ' style="text-align:left"' if left else ""
    texts = []
    if "Titulo" in c:
        texts.append(lit(c["Titulo"], cls="big", extra=al))
    for k in ("Mensaje", "Mensaje2", "Mensaje3"):
        if k in c:
            texts.append(lit(c[k], cls="msg", extra=al))
    blocks = _head(c, t, logo)
    if kind == "field_error":
        texts.insert(0, f'<div class="field" style="border:2px solid {t["danger"]}"></div>')
    if variant == "B":
        blocks.append('<div class="card" style="display:flex;flex-direction:column;gap:12px;align-items:center">'
                      + ring + "".join(texts) + "</div>")
    else:
        blocks += [ring] + texts
    summary = _rows(c, t, cta, True)
    if summary:
        blocks.append(summary)
    if "FilaAccion" in c:
        blocks.append(b_action_row(c["FilaAccion"], "receipt", cta, t["muted"]))
    fixed = _fixed(c, t, cta)
    if "Enlace" in c:
        fixed.insert(1, lit(c["Enlace"], cls="link", extra=' style="position:absolute;left:0;right:0;bottom:138px"'))
        fixed[0] = fixed[0].replace('class="cta anch nv"', 'class="cta anch nv" style="bottom:170px"')
    return blocks, fixed, ""


_STEP_ICON = {"done": ("check", "surface"), "error": ("x", "surface"), "warn": ("clock", "warn"),
              "active": (None, None), "pending": (None, None)}


def b_timeline(items, t) -> str:
    """Generic status/title/optional detail tuples, independent of copy keys."""
    steps = ""
    for stt, title, detail in items:
        if stt not in _STEP_ICON:
            raise SystemExit(f"RENDER_VISUAL_UNSUPPORTED:{stt}")
        ic, col = _STEP_ICON[stt]
        inner = svg(ic, t[col], 15, 3) if ic else ""
        d = lit(detail, cls="b") if detail is not None else ""
        steps += (f'<div class="st {stt}"><div class="sd">{inner}</div><div class="sx">'
                  f'{lit(title, cls="a")}{d}</div></div>')
    return f'<div class="tl">{steps}</div>'


COMPONENTS["timeline"] = b_timeline


def _timeline(spec, t, logo, variant):
    """Seguimiento: A resumen arriba y línea de tiempo; B línea de tiempo primero; C monto como héroe.
    visual.steps da el estado de cada paso (done/active/pending/error/warn); visual.sheet abre una hoja."""
    c, cta, vis = spec["copy"], spec["cta_bg"], spec.get("visual", {})
    states = vis.get("steps", [])
    n_steps = len([k for k in c if re.fullmatch(r"Paso\d+T", k)])
    if len(states) != n_steps:
        raise SystemExit("RENDER_VISUAL_STEPS_MISMATCH")
    tl = b_timeline([(stt, c[f"Paso{i}T"], c.get(f"Paso{i}D")) for i, stt in enumerate(states, 1)], t)
    blocks = _head(c, t, logo)
    if "Titulo" in c:
        blocks.append(lit(c["Titulo"], cls="title"))
    if "Subtitulo" in c:
        blocks.append(lit(c["Subtitulo"], cls="sub"))
    summary = _rows(c, t, cta, True)
    est = ""
    if "NotaT" in c:
        est = b_inline_meta(c["NotaT"], "clock", t["muted"], c.get("NotaV"))
    elif "Nota" in c:
        est = b_inline_meta(c["Nota"], "clock", t["muted"])
    if variant == "B":
        blocks += [tl] + ([summary] if summary else []) + ([est] if est else [])
    elif variant == "C":  # tiempo estimado dentro de la tarjeta de la línea de tiempo
        tl_c = tl[:-6] + (f'<div style="border-top:1px solid {t["line"]};padding:12px 0 12px">{est}</div>' if est else "") + "</div>"
        blocks += ([summary] if summary else []) + [tl_c]
    else:
        blocks += ([summary] if summary else []) + [tl] + ([est] if est else [])
    if "Nota2" in c:
        blocks.append(lit(c["Nota2"], cls="sub", extra=' style="margin-top:0"'))
    fixed = _fixed(c, t, cta) if not vis.get("sheet") else [b_nav(cta, t["nav_inactive"])]
    if vis.get("sheet"):
        items = [c[k] for k in sorted((k for k in c if re.fullmatch(r"Hoja\d+", k)), key=lambda k: int(k[4:]))]
        fixed = [b_sheet(c["HojaTitulo"], t, cta, c.get("HojaTexto"), c.get("HojaPregunta"),
                         items, c.get("HojaAviso"), c.get("CTA"))]
    return blocks, fixed, ""


def _compose(spec, t, logo, variant):
    """Opt-in screen assembly from a sealed list of reusable components."""
    config = spec.get("composition")
    if not isinstance(config, dict) or set(config) - {"blocks", "back"}:
        raise ValueError("RENDER_COMPOSITION_INVALID")
    entries = config.get("blocks")
    if not isinstance(entries, list) or not entries or not isinstance(config.get("back", False), bool):
        raise ValueError("RENDER_COMPOSITION_INVALID")
    copy = spec["copy"]
    cta, fg = spec["cta_bg"], spec["cta_fg"]
    if any(not isinstance(v, str) for v in copy.values()):
        raise ValueError("RENDER_COMPOSITION_COPY_INVALID")
    def resolve(value):
        if isinstance(value, dict):
            if "copy_key" in value:
                key = value["copy_key"]
                if set(value) != {"copy_key"} or not isinstance(key, str) or key not in copy:
                    raise ValueError("RENDER_COMPOSITION_COPY_UNKNOWN")
                return copy[key]
            return {k: resolve(v) for k, v in value.items()}
        if isinstance(value, list):
            return [resolve(v) for v in value]
        return value
    def color(role):
        if role not in THEME_ROLES["SALY"]:
            raise ValueError("RENDER_COMPOSITION_ROLE_UNKNOWN")
        return t[role]
    # Explicit adapters accept semantic parameters only, never HTML/CSS.
    renderers = {
        "text": lambda text, role="title": b_text(text, role),
        "hero": lambda label, value, sub="", chip="", align="left": b_hero_amount("", label, value, sub, chip, align, True),
        "access": lambda items, **kw: b_access(items, t, **kw),
        "banner": lambda title, **kw: b_banner(title, t, **kw),
        "selection": lambda items, selected, columns=2: b_options(items, selected, t["accent"], t["surface"], columns=columns),
        "field": lambda label, value: b_field(None, label, value),
        "summary": lambda rows: b_summary([dict(row, color=color(row.get("role", "accent"))) for row in rows]),
        "note": lambda text, link="", icon="shield", role="accent": b_note(color(role), text, link, icon),
        "icon_row": lambda icon, text, role="accent": b_iconrow(icon, color(role), text),
        "route": lambda text, origin, dest: b_route(text, origin, dest, literal_nodes=True),
        "document": lambda text: b_document(text),
        "code_cells": lambda count, error=False: b_code_cells(count, error),
        "status_ring": lambda icon, role="accent", background_role="tint", left=False: b_status_ring(icon, color(role), color(background_role), left),
        "timeline": lambda items: b_timeline(items, t),
        "error": lambda text: b_error(text, t["danger"]),
        "action_row": lambda text, icon, role="accent": b_action_row(text, icon, color(role), t["muted"]),
        "inline_message": lambda text, icon, emphasis=None: b_inline_message(text, icon, t["muted"], emphasis),
        "inline_action": lambda text, action=None: b_inline_action(text, action),
        "inline_meta": lambda text, icon, emphasis=None: b_inline_meta(text, icon, t["muted"], emphasis),
        "icon_slot": lambda items: b_slot([(i["icon"], color(i["role"]), color(i["background_role"])) for i in items]),
        "navigation": lambda items, **kw: b_nav(cta, t["nav_inactive"], items, theme=t, active_fg=fg, **kw),
        "cta": lambda text: b_cta_anchored(text),
        "sheet": lambda title, **kw: b_sheet(title, t, cta, **kw),
        "guide_card": lambda title, text, **kw: b_guide(title, text, t, **kw),
        "info_split": lambda items, **kw: b_info_split(items, t, **kw),
        "action_card": lambda title, text, **kw: b_action_card(title, text, t, **kw),
        "promo_card": lambda title, text, action, **kw: b_promo_card(title, text, action, t, **kw),
        "tx_summary": lambda rows, total, **kw: b_tx_summary(rows, total, t, **kw),
    }
    blocks = [b_status(t["ink"]), b_header(logo, t["ink"], config.get("back", False))]
    fixed = []
    fixed_names = []
    for entry in entries:
        if not isinstance(entry, dict) or set(entry) != {"component", "params"} or not isinstance(entry["params"], dict):
            raise ValueError("RENDER_COMPOSITION_BLOCK_INVALID")
        name = entry["component"]
        if not isinstance(name, str) or name not in renderers:
            raise ValueError("RENDER_COMPOSITION_COMPONENT_UNKNOWN")
        params = resolve(entry["params"])
        if name == "cta" and params.get("text") != copy.get("CTA"):
            raise ValueError("RENDER_COMPOSITION_CTA_UNSEALED")
        if name == "sheet" and params.get("cta_label") != copy.get("CTA"):
            raise ValueError("RENDER_COMPOSITION_CTA_UNSEALED")
        try:
            output = renderers[name](**params)
        except (TypeError, KeyError) as exc:
            raise ValueError("RENDER_COMPOSITION_PARAMS_INVALID:" + name) from exc
        if name in ("navigation", "cta", "sheet"):
            if name in fixed_names or (fixed_names and (name == "sheet" or "sheet" in fixed_names)):
                raise ValueError("RENDER_COMPOSITION_FIXED_CONFLICT")
            fixed_names.append(name)
            fixed.append(output)
        else:
            blocks.append(output)
    if "CTA" in copy and not any(name in fixed_names for name in ("cta", "sheet")):
        raise ValueError("RENDER_COMPOSITION_CTA_MISSING")
    if "navigation" in fixed_names and "cta" in fixed_names:
        fixed = [part.replace('class="cta anch"', 'class="cta anch" style="bottom:96px"') for part in fixed]
    if not fixed:
        fixed = ['<div class="homebar"></div>']
    class LiteralParser(HTMLParser):
        def __init__(self):
            super().__init__()
            self.values = set()
        def handle_starttag(self, tag, attrs):
            for key, value in attrs:
                if key == "data-literal":
                    self.values.add(value)
    parser = LiteralParser()
    parser.feed("".join(blocks + fixed))
    if parser.values != set(copy.values()):
        raise ValueError("RENDER_COMPOSITION_COPY_MISMATCH")
    return blocks, fixed, ""



# ------------------------------------------------------------ piel aprobada (SALY)
# Patrón visual sacado de las pantallas aprobadas por el dueño (Drive, 30/11/2026): fondo blanco con mancha
# menta arriba a la derecha y onda verde abajo, logo centrado, barra de estado de iPhone, títulos con la última
# palabra en verde, íconos dentro de cuadros menta, tarjetas con borde suave e ilustraciones 3D aprobadas.
# Solo usa colores de THEME_ROLES. No agrega texto del pedido; "9:41" es parte del marco del teléfono.
SKIN_BUSINESSES = ("SALY",)
SKIN_ILL_DIR = Path(__file__).resolve().parent.parent / "assets" / "saly" / "ill"
SKIN_ILL_BY_LAYOUT = {"SOLICITAR_ADELANTO_V1": "adelanto", "FLOW_VERIFY_OTP_V1": "verificacion",
                      "FLOW_TIMELINE_V1": "en_proceso", "APP_COMPOSE_GENERIC_V1": "adelanto"}
SKIN_ILL_BY_RESULT = {"success": "exito", "processing": "en_proceso", "error": "error", "field_error": "error"}


def skin_ill_manifest() -> dict:
    import json as _json
    return _json.loads((SKIN_ILL_DIR / "manifest.json").read_text(encoding="utf-8"))


def skin_ill(concept: str, seed: str = "") -> str | None:
    """Ilustración referencial del concepto. Hay varias por concepto (libertad creativa, aprobada por el dueño);
    se elige una de forma determinista con la semilla del pedido: el mismo pedido siempre da la misma imagen.
    Devuelve None si el concepto todavía no tiene ilustraciones (la pantalla conserva su ícono)."""
    items = skin_ill_manifest()["concepts"].get(concept) or []
    if not items:
        return None
    item = items[int(hashlib.sha256(f"{concept}|{seed}".encode()).hexdigest(), 16) % len(items)]
    data = (SKIN_ILL_DIR / item["file"]).read_bytes()
    if hashlib.sha256(data).hexdigest() != item["sha256"]:
        raise ValueError("RENDER_SKIN_ILL_SHA_MISMATCH:" + item["file"])
    return "data:image/png;base64," + base64.b64encode(data).decode()


def skin_css(t: dict, cta: str, bright: str | None = None) -> str:
    bright = bright or cta
    return f"""
html,body{{background:{t['surface']}}}
.skin .z{{background:{t['surface']}}}
.sk-blob{{position:absolute;z-index:0;top:40px;right:-120px;width:340px;height:320px;border-radius:50%;
 background:radial-gradient(circle at 42% 45%,{t['tint']} 0,{t['tint']} 38%,rgba(255,255,255,0) 70%)}}
.sk-wave{{position:absolute;z-index:0;bottom:-70px;left:-80px;width:560px;height:150px;border-radius:50%;
 background:linear-gradient(90deg,{t['accent']}55 0,{t['tint']} 45%,rgba(255,255,255,0) 80%);transform:rotate(-6deg)}}
.skin .content{{z-index:1}} .skin .cta,.skin .nav,.skin .link,.skin .homebar,.skin .sheet{{z-index:2}}
.skin .status{{justify-content:flex-end;margin:0 -6px;font-weight:700;font-size:15px}}
.skin .status:before{{content:'9:41';margin-right:auto}}
.skin .hdr{{position:relative;justify-content:center;min-height:36px;margin-top:-2px}}
.skin .hdr:not(:has(svg)){{justify-content:flex-start}}
.skin .hdr svg{{position:absolute;left:0}} .skin .hdr img{{height:30px}}
.skin .title{{font-size:30px;line-height:1.08;letter-spacing:-.7px}}
.skin .title .sk-g{{color:inherit}}
.sk-top{{display:flex;align-items:center;gap:8px}} .sk-top .sk-tx{{flex:1;min-width:0;display:flex;flex-direction:column;
 gap:12px}} .sk-top img{{width:118px;flex:none}}
.sk-ill{{display:flex;justify-content:center}} .sk-ill img{{width:170px}}
.sk-ill.err{{width:190px;height:190px;margin:0 auto;border-radius:50%;background:{t['warn_bg']};border:2px solid {t['warn']};align-items:center}}
.sk-ill.err img{{width:150px}}
.skin .card,.skin .sum,.skin .tl,.skin .route{{border:1px solid {t['line']};box-shadow:0 8px 22px rgba(8,22,49,.06)}}
.skin .card.halo{{background:{t['surface']}}} .skin .card.halo:after{{display:none}}
.skin .row{{height:54px}}
.skin .row>svg,.skin .iconrow>svg,.skin .lrow>svg:first-child,.skin .note>svg{{box-sizing:content-box;padding:8px;
 background:{t['tint']};border-radius:11px;flex:none}}
.skin .note{{background:{t['surface']};border:1px solid {t['line']}}}
.skin .row.hl>svg{{background:{t['surface']}}}
.skin .cta.anch{{box-shadow:none}}
.skin .cta{{font-weight:600}}
.skin .opt{{box-shadow:0 4px 12px rgba(8,22,49,.05)}}
"""


SKIN_JS = """
() => {
  if (!document.body.classList.contains('skin')) return;
  document.querySelectorAll('.title').forEach(el => {
    if (el.children.length) return;
    const txt = el.textContent; const i = txt.trimEnd().lastIndexOf(' ');
    if (i < 1) return;
    el.textContent = txt.slice(0, i + 1);
    const g = document.createElement('span'); g.className = 'sk-g'; g.textContent = txt.slice(i + 1);
    el.appendChild(g);
  });
}
"""


def b_nav_spec(t, ink, labels=None, active=None):
    """Barra inferior de la especificación del Home (dueño 01/12/2026, «Esto uso»): íconos de contorno 28 trazo 2,
    radio 24 arriba, marca 48 × 4 bajo el activo. Nombres solo si el pedido los trae (Nav1..4, literales)."""
    parts = []
    for n, ic in enumerate(("home", "clock", "grid", "user")):
        col = t["accent"] if n == active else ink
        mark = (f'<span style="position:absolute;bottom:-8px;width:48px;height:4px;border-radius:2px;background:{col}"></span>'
                if n == active else "")
        lab = (lit(labels[n], tag="span", extra=f' style="font-size:14px;font-weight:{600 if n == active else 500};color:{col};line-height:14px"')
               if labels else "")
        parts.append(f'<div style="position:relative;flex:1;display:flex;flex-direction:column;align-items:center;gap:3px"'
                     f'{" aria-current=page" if n == active else ""}>{svg(ic, col, 28, 2)}{lab}{mark}</div>')
    h = 84 if labels else 64
    return (f'<div class="nav" style="height:{h}px;padding-bottom:20px;border-top:none;border-radius:24px 24px 0 0;'
            f'box-shadow:0 -4px 16px rgba(8,22,49,.05);background:{t["surface"]}">' + "".join(parts) + '</div>')


SPEC_BG = '<div style="position:absolute;inset:0;background:linear-gradient(180deg,#FFFFFF 0%,#F5FAFA 100%)"></div>'


def apply_skin_fixed(spec: dict, t: dict, fixed: list[str]) -> list[str]:
    """Reemplaza la barra inferior clásica de 4 íconos por la de la especificación del Home."""
    copy = spec.get("copy") or {}
    labels = [copy[k] for k in ("Nav1", "Nav2", "Nav3", "Nav4")] if all(k in copy for k in ("Nav1", "Nav2", "Nav3", "Nav4")) else None
    out = []
    for b in fixed:
        m = re.fullmatch(r'<div class="nav">((?:<div><svg.*?</svg></div>){4})</div>', b, flags=re.S)
        if m:
            icons = re.findall(r'<div><svg.*?</svg></div>', m.group(1), flags=re.S)
            act = next((n for n, ic in enumerate(icons) if t["accent"].lower() in ic.lower()), None)
            b = b_nav_spec(t, t["ink"], labels, act)
        out.append(b)
    return out


def apply_skin(layout: str, spec: dict, blocks: list[str]) -> tuple[list[str], str]:
    """Devuelve los bloques con la ilustración del concepto y el fondo de la especificación (sin ondas)."""
    blocks = list(blocks)
    seed = str(spec.get("spec_sha256") or spec.get("order_id") or "")
    if layout == "FLOW_RESULT_V1":
        src = skin_ill(SKIN_ILL_BY_RESULT.get((spec.get("visual") or {}).get("icon", "success"), ""), seed)
        if src:
            kind = (spec.get("visual") or {}).get("icon", "success")
            cls = "sk-ill err" if "error" in kind else "sk-ill"
            ill = f'<div class="{cls}"><img src="{src}" alt=""></div>'
            blocks = [re.sub(r'<div class="ring"[^>]*><svg.*?</svg></div>', lambda _m: ill, b, count=1, flags=re.S)
                      for b in blocks]
    elif layout in SKIN_ILL_BY_LAYOUT:
        src = skin_ill(SKIN_ILL_BY_LAYOUT[layout], seed)
        for i, b in enumerate(blocks if src else []):
            if 'class="title"' in b and b.startswith("<div"):
                end = i + 1
                if end < len(blocks) and 'class="sub"' in blocks[end]:
                    end += 1
                group = "".join(blocks[i:end])
                blocks[i:end] = [f'<div class="sk-top"><div class="sk-tx">{group}</div><img src="{src}" alt=""></div>']
                break
    # Barra de estado con señal, wifi y batería dibujados (inicio v2, dueño 01/12/2026), en todas las pantallas SALY.
    blocks = [re.sub(r'<div class="status" style="color:([^"]+)"><i></i><b></b></div>',
                     lambda m: b_status_ios(m.group(1)), b) for b in blocks]
    if layout == "HOME_SALY_V2":  # el inicio dibuja su propio fondo
        return blocks, ""
    # Especificación del Home (01/12/2026): sin círculos ni ondas decorativas; único degradado, el fondo.
    return blocks, SPEC_BG


RECIPES = {
    "APP_COMPOSE_GENERIC_V1": {"fn": _compose, "variants": ["COMPACT", "AIRY"], "type": "Composición genérica sellada"},
    "APP_HOME_GENERIC_V1": {"fn": _home_concept, "variants": list(HOME_STYLES),
                             "type": "Home conceptual genérico (opt-in)"},
    "SOLICITAR_ADELANTO_V1": {"fn": _solicitar, "variants": ["A", "B", "C"],
                              "type": "Formulario / selección de monto"},
    "HOME_COMPACTO_V1": {"fn": _home, "variants": ["A", "B", "C"], "type": "Home (uso habitual)"},
    "HOME_SALY_V2": {"fn": _home_v2, "variants": ["A"], "type": "Home SALY v2 (referencia del dueño, aviso opcional)",
                     "max_gap": 22, "max_accents": 4},
    "LF_TU_OFERTA_V1": {"fn": _lf_oferta, "variants": ["A", "B", "C"], "type": "Oferta (LF)"},
    "FLOW_VERIFY_OTP_V1": {"fn": _otp, "variants": ["A", "B", "C"],
                           "type": "Verificación con código (confirmación, código incorrecto)"},
    "FLOW_RESULT_V1": {"fn": _result, "variants": ["A", "B", "C"], "max_gap": 96,
                       "type": "Resultado (recibida, éxito, error, monto no disponible)"},
    "FLOW_TIMELINE_V1": {"fn": _timeline, "variants": ["A", "B", "C"],
                         "type": "Seguimiento (en proceso, reprogramado, aún en proceso, tarjeta bloqueada)"},
}

FIT_JS = """
() => {
  (SKIN_FN)();
  // Reparte el espacio sobrante para que no queden huecos: primero entre bloques (10-34 px),
  // y lo que sobre se suma al relleno del bloque héroe.
  const content = document.querySelector('.content');
  const z = document.querySelector('.z');
  const zr = parseFloat(getComputedStyle(z).zoom) || 1;
  const stop = document.querySelector('.cta.anch') || document.querySelector('.nav');
  const limit = (stop ? stop.getBoundingClientRect().top / zr : z.clientHeight) - 24;
  const kids = [...content.children];
  const top = kids[0].getBoundingClientRect().top / zr;
  const sum = kids.reduce((a, k) => a + k.getBoundingClientRect().height / zr, 0);
  const n = Math.max(1, kids.length - 1);
  const maxGap = parseFloat(content.dataset.maxgap || '40');
  let gap = Math.min(maxGap, Math.max(10, (limit - top - sum) / n));
  content.style.setProperty('--gap', gap + 'px');
  let used = content.getBoundingClientRect().bottom / zr;
  let left = limit - used;
  // Si aun con huecos mínimos no entra (pantallas bajas, p. ej. 1086x1448), se reduce el contenido
  // de forma proporcional (hasta 82%) para que nada quede tapado por el botón o la barra inferior.
  if (left < 0) {
    // Accesos con nombre en lienzos grandes (zoom >= 2): el piso baja a 0.74; el texto sigue >= 26 px reales.
    const floor = (zr >= 2 && content.querySelector('.slot.lbl')) ? 0.74 : 0.82;
    const k = Math.max(floor, (limit - top) / (used - top));
    content.style.zoom = k;
    used = top + (used - top) * k;
    left = limit - (content.getBoundingClientRect().bottom / zr);
  }
  // Los pasos de una línea de tiempo absorben el sobrante (pantallas sin botón).
  const grow = [...content.querySelectorAll('.st')];
  if (grow.length && left > 8) {
    const add = Math.min(56, left / grow.length);
    grow.forEach(g => g.style.paddingBottom = (parseFloat(getComputedStyle(g).paddingBottom) + add) + 'px');
    return {gap, left};
  }
  const hero = content.querySelector('.hero-card') || content.querySelector('.card');
  if (hero && left > 8 && !hero.dataset.nogrow) {
    const cs = getComputedStyle(hero);
    const add = Math.min(left, 36) / 2;
    hero.style.paddingTop = (parseFloat(cs.paddingTop) + add) + 'px';
    hero.style.paddingBottom = (parseFloat(cs.paddingBottom) + add) + 'px';
  }
  // Una banda que contiene al héroe crece hasta cubrirlo.
  const band = document.querySelector('.band');
  const inBand = content.querySelector('.hero-card');
  if (band && inBand) band.style.height = (inBand.getBoundingClientRect().bottom / zr + 26) + 'px';
  return {gap, left};
}
"""


FIT_JS = FIT_JS.replace("SKIN_FN", SKIN_JS.strip())


def build(spec: dict, logo_b64: str, variant: str) -> tuple[str, list[str]]:
    # The live V3 contract seals the visual envelope and copy independently.
    # Keep legacy recipes unchanged; generic composition is explicitly opt-in.
    layout = spec["layout"]
    if layout in ("APP_HOME_GENERIC_V1", "APP_COMPOSE_GENERIC_V1"):
        spec = dict(spec)
        visual = spec.get("visual") or {}
        if not isinstance(visual, dict):
            raise ValueError("RENDER_VISUAL_CONFIG_INVALID")
        for key in ("components", "composition", "theme_roles", "theme_shape"):
            if key in visual:
                if key in spec and spec[key] != visual[key]:
                    raise ValueError("RENDER_VISUAL_CONFIG_CONFLICT:" + key)
                spec[key] = visual[key]
            elif spec.get("schema_version") == "SALY_RENDER_SPEC_V3" and key in spec:
                raise ValueError("RENDER_VISUAL_CONFIG_UNSEALED:" + key)
    r = RECIPES[layout]
    theme_spec = spec if layout in ("APP_HOME_GENERIC_V1", "APP_COMPOSE_GENERIC_V1") else {k: v for k, v in spec.items() if k not in ("theme_roles", "theme_shape")}
    t = theme_of(theme_spec)
    base_w = 390 if spec["width"] <= 430 else spec["width"] / 3
    zoom = spec["width"] / base_w
    base_h = spec["height"] / zoom
    blocks, fixed, under = r["fn"](spec, t, logo_b64, variant)
    css = base_css(t, spec, base_w, base_h, zoom)
    skinned = business_of(spec) in SKIN_BUSINESSES
    if skinned:
        blocks, deco = apply_skin(layout, spec, blocks)
        under = deco + under
        if layout != "HOME_SALY_V2":
            fixed = apply_skin_fixed(spec, t, fixed)
        css += skin_css(t, spec["cta_bg"], (spec.get("tokens") or {}).get("color.brand.primary"))
    mg = (24 if variant == "COMPACT" else 72) if layout == "APP_COMPOSE_GENERIC_V1" else r.get("max_gap", 40)
    body = (f'<div class="z">{under}<div class="content" data-maxgap="{mg}">{"".join(blocks)}</div>'
            f'{"".join(fixed)}</div>')
    doc = f"<!DOCTYPE html><html lang='es'><head><meta charset='utf-8'><style>{css}</style></head><body{' class="skin"' if skinned else ''}>{body}</body></html>"
    literals = list(spec["copy"].values())
    components = spec.get("components") or {} if layout == "APP_HOME_GENERIC_V1" else {}
    component_literals = []
    ac = components.get("access") or {}
    for item in ac.get("items", []):
        component_literals.append(item["label"])
        if ac.get("enriched"):
            component_literals.extend(item[k] for k in ("detail", "value", "action") if item.get(k))
    selection = components.get("selection") or {}
    for item in selection.get("items", []):
        if isinstance(item, dict):
            component_literals.extend(item[k] for k in ("label", "value", "detail") if item.get(k))
        else:
            component_literals.append(item[1])
    for item in (components.get("navigation") or {}).get("items") or []:
        if isinstance(item, dict) and item.get("label"):
            component_literals.append(item["label"])
    banner = components.get("banner") or {}
    component_literals.extend(banner[k] for k in ("title", "detail", "action") if banner.get(k))
    if any(value not in literals for value in component_literals):
        raise ValueError("RENDER_COMPONENT_COPY_UNSEALED")
    return doc, literals
