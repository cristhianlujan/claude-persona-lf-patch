"""SALY copy step: native GPT writes the piece's texts from the commercial order.

First stage of the objective chain. The order carries only the commercial
objective and the audience (optionally product facts the copy may state).
Native GPT answers; this module validates structure, slot limits and a few
mechanical claim guards. It does not judge semantic truth, render or approve.
"""
import hashlib
import re
from copy import deepcopy

from saly_creative_contract_v4 import require, canonical
from saly_company_profile_v1 import check_context

COPY_REQUEST = "SALY_CREATIVE_COPY_REQUEST_V1"
COPY_RESPONSE = "SALY_CREATIVE_COPY_RESPONSE_V1"

# Same limits the SOCIAL renderer enforces on a brief (renderer.social_brief).
ORDER_LIMITS = {"objective": 180, "audience": 120}
SLOT_LIMITS = {"label": 35, "kicker": 35, "headline": 58, "emphasis": 32,
               "body": 150, "badge": 32, "cta": 24, "helper": 110}
SLOT_ROLES = {
    "label": "Categoría corta del producto o tema.",
    "kicker": "Frase breve que abre la lectura antes del titular.",
    "headline": "Primera parte del titular: la idea central.",
    "emphasis": "Cierre del titular que se destaca en color.",
    "body": "Explicación concreta de qué es y para qué sirve.",
    "badge": "Rasgo distintivo en pocas palabras.",
    "cta": "Acción que se invita a hacer; verbo al inicio.",
    "helper": "Condición o aclaración que la audiencia debe conocer.",
}
CLAIM_SOURCES = ("objective", "audience", "facts")
# With a company profile the writer may also cite it; the profile comes from saly.company_profile_v1.
COMPANY_GUIDE = """Usa la ficha de empresa (company) como el conocimiento de la marca: qué es, a quién se dirige, su propuesta de valor, su posicionamiento y su tono. De la empresa afirma solo lo que la ficha declara y, en claims, cita esas afirmaciones con la fuente company. Respeta las afirmaciones prohibidas. Lo que la ficha deja como pendiente no lo afirmes; si lo necesitas, anótalo en pending."""
# Mechanical guard against promises the order cannot support.
RISKY = (r"garantiz", r"al instante", r"inmediat", r"aprobaci[oó]n autom", r"sin requisitos",
         r"sin evaluaci", r"solo hoy", r"[uú]ltima oportunidad", r"100\s*%", r"cero riesgo")
FIGURE = r"\d[\d.,]*\s*%?|S/\s*\d|%"

COPYWRITER = """Eres el redactor publicitario de SALY. Escribe los textos de una pieza SOCIAL a partir del pedido comercial: objetivo, audiencia y, si vienen, los hechos del producto. Antes de escribir, define el ángulo: plantea dos ángulos de mensaje realmente distintos, elige uno y explica por qué sirve al objetivo y a esta audiencia. Declara la promesa central en una frase y las objeciones que la audiencia podría tener. Luego llena cada espacio de texto respetando su función y su límite de caracteres; el titular se lee como headline seguido de emphasis. Escribe en español claro y cercano, sin tono de cobranza ni de urgencia falsa. Usa solo afirmaciones que el pedido sustente y lista cada una con su fuente. No inventes cifras, tasas, plazos, montos, descuentos, aliados ni condiciones; no prometas aprobación, disponibilidad ni resultados inmediatos. Si el objetivo pide una condición o advertencia, ponla en helper. Si falta información para afirmar algo, no lo afirmes y anótalo en pending. No decidas tipografía, colores, fotografía ni posiciones. Devuelve exclusivamente los campos del contrato de respuesta."""


def _text(value, limit):
    return (isinstance(value, str) and bool(value.strip()) and value == value.strip()
            and len(value) <= limit and re.search(r"[\x00-\x1f\x7f<>]", value) is None)


def _order(order):
    require(isinstance(order, dict) and set(order) in (set(ORDER_LIMITS), set(ORDER_LIMITS) | {"facts"}),
            "COPY_ORDER_FIELDS")
    for key, limit in ORDER_LIMITS.items():
        require(_text(order[key], limit), "COPY_ORDER_TEXT:" + key)
    if "facts" in order:
        facts = order["facts"]
        require(isinstance(facts, list) and 1 <= len(facts) <= 8
                and all(_text(x, 160) for x in facts) and len(set(facts)) == len(facts), "COPY_ORDER_FACTS")
    return deepcopy(order)


def copy_packet(order, dimensions, company=None):
    """Request native GPT to write every text slot from the commercial order (and company profile)."""
    order = _order(order)
    require(list(dimensions) == [1080, 1350], "COPY_CHANNEL_DIMENSIONS")
    packet = {"schema": COPY_REQUEST, "role": "NATIVE_GPT_COPYWRITER", "instruction": COPYWRITER,
              "brand": "SALY", "channel": "SOCIAL", "dimensions": list(dimensions),
              "order": order,
              "slots": {k: {"role": SLOT_ROLES[k], "max_chars": SLOT_LIMITS[k]} for k in SLOT_LIMITS},
              "effect_authority": False,
              "response_fields": ["schema", "request_sha256", "angles", "selected", "rationale",
                                  "promise", "objections", "copy", "claims", "pending"]}
    if company is not None:
        packet["instruction"] = COPYWRITER + " " + COMPANY_GUIDE
        packet["company"] = deepcopy(check_context(company))
    return {"payload": packet, "sha256": hashlib.sha256(canonical(packet)).hexdigest()}


def _support(order):
    parts = [order["objective"], order["audience"], *order.get("facts", [])]
    return " ".join(parts).lower()


def accept_copy(packet, response):
    """Accept a native copy response; validate structure and claim guards, not quality."""
    payload = packet["payload"]
    require(packet == copy_packet(payload["order"], payload["dimensions"], payload.get("company")),
            "COPY_PACKET_CHANGED")
    require(isinstance(response, dict) and set(response) == set(payload["response_fields"]),
            "COPY_RESPONSE_FIELDS")
    require(response["schema"] == COPY_RESPONSE and response["request_sha256"] == packet["sha256"],
            "COPY_RESPONSE_BINDING")
    for key in ("rationale", "promise"):
        require(isinstance(response[key], str) and bool(response[key].strip()), "COPY_RESPONSE_TEXT:" + key)
    angles = response["angles"]
    require(isinstance(angles, list) and len(angles) == 2
            and all(isinstance(x, str) and x.strip() for x in angles)
            and len(set(angles)) == 2 and response["selected"] in angles, "COPY_ANGLES")
    for key in ("objections", "pending"):
        require(isinstance(response[key], list)
                and all(isinstance(x, str) and x.strip() for x in response[key]), "COPY_RESPONSE_LIST:" + key)
    require(bool(response["objections"]), "COPY_OBJECTIONS_REQUIRED")
    texts = response["copy"]
    require(isinstance(texts, dict) and set(texts) == set(SLOT_LIMITS), "COPY_SLOTS")
    for key, limit in SLOT_LIMITS.items():
        require(_text(texts[key], limit), "COPY_SLOT_TEXT:" + key)
    order = payload["order"]
    claims = response["claims"]
    require(isinstance(claims, list) and bool(claims)
            and all(isinstance(c, dict) and set(c) == {"claim", "source"}
                    and isinstance(c["claim"], str) and c["claim"].strip()
                    and c["source"] in CLAIM_SOURCES + (("company",) if "company" in payload else ())
                    for c in claims), "COPY_CLAIMS")
    require(all(c["source"] != "facts" for c in claims) or "facts" in order, "COPY_CLAIM_SOURCE_MISSING")
    support = _support(order)
    written = " ".join(texts.values()).lower()
    for pattern in RISKY:
        require(re.search(pattern, written) is None or re.search(pattern, support) is not None,
                "COPY_RISKY_CLAIM:" + pattern)
    for figure in re.findall(FIGURE, written):
        require(figure.strip() in support, "COPY_UNSUPPORTED_FIGURE:" + figure.strip())
    brief = {"objective": order["objective"], "audience": order["audience"], **deepcopy(texts)}
    return {"state": "COPY_RESPONSE_ACCEPTED", "request_sha256": packet["sha256"],
            "brief": brief, "copy_response": deepcopy(response), "next_stage": "STRATEGY",
            "render_executed": False, "effect_authority": False}
