"""SALY language review: native GPT reads the written copy as the worker would, before strategy.

Second stage of the objective chain, between COPY and STRATEGY. The reviewer
(a UX writer role) looks for phrases that can be read two ways, promises larger
than the product, internal names and anything the company profile prohibits,
and returns the corrected copy with the reason for each change, or sends the
piece back to the copy step. Native GPT judges the language; this module only
checks structure, binds the answer to the request and runs a few mechanical
readings that the reviewer must resolve. It does not render or approve the piece.
"""
import hashlib
import re
import unicodedata
from copy import deepcopy

from saly_creative_contract_v4 import require, canonical
from saly_company_profile_v1 import check_context
from saly_copywriter_v1 import (SLOT_LIMITS, SLOT_ROLES, RISKY, FIGURE, _order, _support, _text)

REVIEW_REQUEST = "SALY_CREATIVE_LANGUAGE_REVIEW_REQUEST_V1"
REVIEW_RESPONSE = "SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V1"
VERDICTS = ("APPROVED", "REVISED", "RETURN_TO_COPY")
KINDS = ("AMBIGUITY", "OVERPROMISE", "PROHIBITED", "INTERNAL_NAME", "CLARITY", "TONE", "CONSISTENCY")
TITLE = ("headline", "emphasis")

REVIEWER = """Eres el revisor de lenguaje de SALY, con mirada de UX writer y de experiencia del cliente. Lee cada texto de la pieza como lo leería el trabajador que la ve por primera vez en su celular, rápido y sin contexto. Busca frases que se puedan entender de dos maneras (por ejemplo «a parte de», que al oído suena a «aparte», algo adicional), promesas más grandes que lo que el producto da (el sueldo completo cuando es una parte del sueldo ya trabajado, dinero seguro o inmediato), palabras técnicas o nombres internos, términos que la ficha prohíbe y cualquier choque con lo que la ficha declara o aprueba. En reading escribe en una frase cómo entendería la pieza ese trabajador. Corrige solo lo necesario, respetando la función y el límite de cada espacio, y en issues explica cada cambio: el espacio, el texto original, el problema dicho como lo leería el trabajador, el tipo y el texto corregido. Cada hallazgo de findings es obligatorio y debe quedar corregido. No agregues afirmaciones, cifras, plazos ni condiciones que el pedido o la ficha no sustenten. Si no hay nada que corregir, devuelve APPROVED con el mismo copy y sin issues; si corriges, REVISED; si la pieza no se puede arreglar sin cambiar el ángulo o la promesa, RETURN_TO_COPY con los issues y el copy sin cambios. No decidas tipografía, colores ni posiciones. Devuelve exclusivamente los campos del contrato de respuesta."""
COMPANY_GUIDE = """Usa la ficha de empresa (company) para comparar: lo que la ficha prohíbe no puede quedar en el copy, los nombres internos no van en piezas públicas y, si la pieza nombra una modalidad, usa su nombre comercial tal como lo da la ficha."""


def _fold(text):
    return "".join(c for c in unicodedata.normalize("NFD", text.lower())
                   if unicodedata.category(c) != "Mn")


def prohibited_terms(company):
    """Terms the profile rules out of public pieces: quoted phrases and the internal names it lists."""
    if company is None:
        return []
    rows = [r["statement"] for f in ("AFIRMACIONES_PROHIBIDAS", "PRODUCTO")
            for r in company["profile"]["fields"].get(f, [])]
    terms = []
    for s in company["profile"]["fields"].get("AFIRMACIONES_PROHIBIDAS", []):
        terms += [("PROHIBITED", q.strip()) for q in re.findall(r"«([^»]+)»", s["statement"])]
    for s in rows:
        if "nombres internos" in s.lower():
            terms += [("INTERNAL_NAME", t) for t in
                      re.findall(r"\b(?!SALY\b)[A-Z]{3,}\b|\b[A-Z][a-z]+-[A-Z][a-z]+\b", s)]
    out = []
    for kind, term in terms:
        if (kind, term) not in out:
            out.append((kind, term))
    return out


def findings(texts, terms):
    """Mechanical readings the reviewer must resolve; native GPT judges everything else."""
    found = []
    for slot in SLOT_LIMITS:
        folded = _fold(texts[slot])
        if re.search(r"(?<![\w])a parte de\b", folded) or re.search(r"\baparte\b", folded):
            found.append({"slot": slot, "code": "AMBIGUOUS_A_PARTE",
                          "reading": "«a parte de» se oye como «aparte»: suena a algo adicional, no a una parte."})
        for kind, term in terms:
            if re.search(r"(?<!\w)" + re.escape(_fold(term)) + r"(?!\w)", folded):
                found.append({"slot": slot, "code": kind + ":" + term,
                              "reading": "La ficha no permite «" + term + "» en piezas públicas."})
    title = _fold(" ".join(texts[k] for k in TITLE))
    if (re.search(r"\btu (sueldo|salario|quincena|pago)\b", title)
            and not re.search(r"\b(parte|adelanto|porcion)\b", title)):
        found.append({"slot": "headline", "code": "WHOLE_SALARY_PROMISE",
                      "reading": "El titular habla de tu sueldo entero; el producto da una parte del sueldo ya trabajado."})
    return found


def review_packet(order, texts, promise, company=None):
    order = _order(order)
    require(isinstance(texts, dict) and set(texts) == set(SLOT_LIMITS)
            and all(_text(texts[k], SLOT_LIMITS[k]) for k in SLOT_LIMITS), "LANGUAGE_REVIEW_COPY")
    require(isinstance(promise, str) and bool(promise.strip()), "LANGUAGE_REVIEW_PROMISE")
    if company is not None:
        check_context(company)
    packet = {"schema": REVIEW_REQUEST, "role": "NATIVE_GPT_UX_WRITER", "instruction": REVIEWER,
              "brand": "SALY", "channel": "SOCIAL", "order": order, "promise": promise,
              "copy": deepcopy(texts),
              "slots": {k: {"role": SLOT_ROLES[k], "max_chars": SLOT_LIMITS[k]} for k in SLOT_LIMITS},
              "findings": findings(texts, prohibited_terms(company)),
              "kinds": list(KINDS), "verdicts": list(VERDICTS), "effect_authority": False,
              "response_fields": ["schema", "request_sha256", "reading", "issues", "verdict",
                                  "copy", "pending"]}
    if company is not None:
        packet["instruction"] = REVIEWER + " " + COMPANY_GUIDE
        packet["company"] = deepcopy(company)
    return {"payload": packet, "sha256": hashlib.sha256(canonical(packet)).hexdigest()}


def language_review_packet(copy_request, written):
    """Request the review of the texts the copy step just accepted, with the same order and profile."""
    require(isinstance(written, dict) and written.get("state") == "COPY_RESPONSE_ACCEPTED"
            and written.get("request_sha256") == copy_request.get("sha256"), "LANGUAGE_REVIEW_INPUT")
    c = copy_request["payload"]
    return review_packet(c["order"], written["copy_response"]["copy"],
                         written["copy_response"]["promise"], c.get("company"))


def accept_language_review(packet, response, *, allow_return=False):
    """Accept a native review; check structure, bindings and mechanical readings, not taste."""
    p = packet["payload"]
    require(packet == review_packet(p["order"], p["copy"], p["promise"], p.get("company")),
            "LANGUAGE_REVIEW_PACKET_CHANGED")
    require(isinstance(response, dict) and set(response) == set(p["response_fields"]),
            "LANGUAGE_REVIEW_RESPONSE_FIELDS")
    require(response["schema"] == REVIEW_RESPONSE and response["request_sha256"] == packet["sha256"],
            "LANGUAGE_REVIEW_RESPONSE_BINDING")
    require(isinstance(response["reading"], str) and bool(response["reading"].strip()), "LANGUAGE_REVIEW_READING")
    require(isinstance(response["pending"], list)
            and all(isinstance(x, str) and x.strip() for x in response["pending"]), "LANGUAGE_REVIEW_PENDING")
    require(response["verdict"] in VERDICTS, "LANGUAGE_REVIEW_VERDICT")
    before, after, issues = p["copy"], response["copy"], response["issues"]
    require(isinstance(after, dict) and set(after) == set(SLOT_LIMITS), "LANGUAGE_REVIEW_SLOTS")
    for key, limit in SLOT_LIMITS.items():
        require(_text(after[key], limit), "LANGUAGE_REVIEW_SLOT_TEXT:" + key)
    require(isinstance(issues, list) and all(
        isinstance(i, dict) and set(i) == {"slot", "original", "problem", "kind", "revised"}
        and i["slot"] in SLOT_LIMITS and i["kind"] in KINDS
        and isinstance(i["problem"], str) and i["problem"].strip()
        and i["original"] == before[i["slot"]] for i in issues), "LANGUAGE_REVIEW_ISSUES")
    changed = {k for k in SLOT_LIMITS if after[k] != before[k]}
    if response["verdict"] == "APPROVED":
        require(not issues and not changed, "LANGUAGE_REVIEW_APPROVED_WITH_CHANGES")
    if response["verdict"] == "RETURN_TO_COPY":
        require(bool(issues) and not changed, "LANGUAGE_REVIEW_RETURN_SHAPE")
    # Every mechanical reading must be answered by an issue on its slot.
    for f in p["findings"]:
        require(any(i["slot"] == f["slot"] for i in issues), "LANGUAGE_REVIEW_FINDING_IGNORED:" + f["code"])
    if response["verdict"] == "RETURN_TO_COPY":
        if not allow_return:
            raise ValueError("LANGUAGE_REVIEW_RETURNED_TO_COPY")
        return {"state": "LANGUAGE_REVIEW_RETURNED_TO_COPY",
                "request_sha256": packet["sha256"], "review_response": deepcopy(response),
                "next_stage": "COPY", "render_executed": False, "effect_authority": False}
    require(response["verdict"] == "REVISED" or not p["findings"], "LANGUAGE_REVIEW_FINDINGS_OPEN")
    # Each change is explained, and each explanation matches the final text.
    require({i["slot"] for i in issues} == changed
            and all(i["revised"] == after[i["slot"]] for i in issues), "LANGUAGE_REVIEW_UNEXPLAINED_CHANGE")
    # The corrected copy clears the mechanical readings and the copy step's claim guards.
    left = findings(after, prohibited_terms(p.get("company")))
    require(not left, "LANGUAGE_REVIEW_FINDING_LEFT:" + (left[0]["code"] if left else ""))
    support, written = _support(p["order"]), " ".join(after.values()).lower()
    for pattern in RISKY:
        require(re.search(pattern, written) is None or re.search(pattern, support) is not None,
                "LANGUAGE_REVIEW_RISKY_CLAIM:" + pattern)
    for figure in re.findall(FIGURE, written):
        require(figure.strip() in support, "LANGUAGE_REVIEW_UNSUPPORTED_FIGURE:" + figure.strip())
    brief = {"objective": p["order"]["objective"], "audience": p["order"]["audience"], **deepcopy(after)}
    return {"state": "LANGUAGE_REVIEW_ACCEPTED", "request_sha256": packet["sha256"],
            "verdict": response["verdict"], "brief": brief, "review_response": deepcopy(response),
            "next_stage": "STRATEGY", "render_executed": False, "effect_authority": False}
