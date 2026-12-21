"""Candidate SOCIAL CTA geometry; identity tokens stay external."""
MODES = ("FILLED", "STRIP", "OUTLINE", "EDITORIAL")
FIELDS = ("mode", "radius_px", "padding_x_px", "stroke_px")


def require(ok, code):
    if not ok:
        raise ValueError(code)


def accent_allowed(identity):
    """Lime CTA only with the advertising direction, and never once the approved rules block lime there."""
    return (identity.get("art_direction") is not None
            and "lime" not in (identity.get("constraints", {}).get("cta_blocked_roles") or ()))


def contract(*, allow_accent=False):
    result = {
        "schema": "SALY_SOCIAL_CTA_TREATMENT_V1",
        "modes": list(MODES), "fields": list(FIELDS),
        "placement": "cta layer only; other layers retain original fields",
        "identity": {"FILLED": ["cta", "on_cta"], "STRIP": ["cta", "on_cta"],
                     "OUTLINE": ["cta"], "EDITORIAL": ["cta"]},
        "geometry": "Integer nonnegative px; radius <= half smaller box dimension; padding and stroke must leave room for text. STRIP and EDITORIAL radius 0; OUTLINE stroke positive; other modes stroke 0. EDITORIAL padding 0.",
        "instruction": "This explicit current contract supersedes only the older fixed CTA renderer limitation. Choose a treatment for the communication, not a mandatory visual pattern. Preserve one literal CTA and approved color roles; no CSS or invented token. Use existing typography and box for alignment and scale. Transparent styles need planned legible light background. Other arbitrary graphic treatments are not yet supported.",
        "effect_authority": False,
    }
    if allow_accent:
        result["modes"].append("ACCENT_FILLED")
        result["identity"]["ACCENT_FILLED"] = ["lime", "ink"]
        result["instruction"] += " La dirección publicitaria candidata permite ACCENT_FILLED con lima y texto navy."
    return result


def validate(spec, box, typography, roles, *, allow_accent=False):
    require(isinstance(spec, dict) and set(spec) == set(FIELDS), "CTA_TREATMENT_FIELDS")
    mode = spec["mode"]
    require(mode in contract(allow_accent=allow_accent)["modes"], "CTA_TREATMENT_MODE")
    radius, pad, stroke = (spec[k] for k in FIELDS[1:])
    require(all(type(v) is int and v >= 0 for v in (radius, pad, stroke)), "CTA_TREATMENT_GEOMETRY")
    w, h = box[2:]
    require(radius <= min(w, h)//2 and 2*(pad+stroke) < w
            and typography["line_height_px"] + 2*stroke <= h, "CTA_TREATMENT_GEOMETRY")
    require((mode == "OUTLINE" and stroke > 0) or (mode != "OUTLINE" and stroke == 0),
            "CTA_TREATMENT_STROKE")
    require(mode not in ("STRIP", "EDITORIAL") or radius == 0, "CTA_TREATMENT_RADIUS")
    require(mode != "EDITORIAL" or pad == 0, "CTA_TREATMENT_PADDING")
    expected = contract(allow_accent=allow_accent)["identity"][mode]
    require(isinstance(roles, list) and sorted(roles) == sorted(expected), "CTA_TREATMENT_IDENTITY")
    return mode


def rgb(hex_color):
    return "rgb(%d, %d, %d)" % tuple(int(hex_color[i:i+2], 16) for i in (1, 3, 5))


def appearance(spec, box, typography, colors, identity_colors, *, allow_accent=False):
    mode = validate(spec, box, typography, list(colors), allow_accent=allow_accent)
    require(all(identity_colors.get(k) == v for k, v in colors.items()), "CTA_TREATMENT_COLOR_DRIFT")
    require(identity_colors["cta"] == "#008200" and identity_colors["on_cta"] == "#FFFFFF", "CTA_TREATMENT_BRAND")
    accent = mode == "ACCENT_FILLED"
    if accent:
        require(colors == {"lime": "#B8F227", "ink": "#0F1E2E"}, "CTA_TREATMENT_ACCENT_IDENTITY")
    green = colors["lime" if accent else "cta"]
    filled = mode in ("FILLED", "STRIP", "ACCENT_FILLED")
    bg = green if filled else "transparent"
    fg = colors["ink" if accent else "on_cta"] if filled else green
    radius, pad, stroke = (spec[k] for k in FIELDS[1:])
    css = f";background:{bg};border-radius:{radius}px;padding:0 {pad}px;border:{stroke}px solid {green}"
    expected = {"background": rgb(green) if filled else "rgba(0, 0, 0, 0)",
                "color": rgb(fg), "radius": f"{radius}px",
                "padding": f"{pad}px", "stroke": f"{stroke}px",
                "border_color": rgb(green)}
    return css, fg, expected


AUDIT_FIELDS_JS = """cta_style:{background:s.backgroundColor,color:s.color,radius:s.borderTopLeftRadius,
padding:s.paddingLeft,stroke:s.borderTopWidth,border_color:s.borderTopColor},"""
