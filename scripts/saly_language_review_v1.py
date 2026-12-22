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
from saly_json_copy_v1 import deepcopy

from saly_creative_contract_v4 import require, canonical
from saly_company_profile_v1 import check_context
from saly_copywriter_v1 import (SLOT_LIMITS, SLOT_ROLES, RISKY, FIGURE, _order, _support, _text,
                                valid_slots, FLEX_COPY_REQUEST, FLEX_REQUIRED_SLOTS,
                                COMMERCIAL_GUIDE, figure_supported)

REVIEW_REQUEST = "SALY_CREATIVE_LANGUAGE_REVIEW_REQUEST_V1"
REVIEW_RESPONSE = "SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V1"
FLEX_REVIEW_REQUEST = "SALY_CREATIVE_LANGUAGE_REVIEW_REQUEST_V2"
FLEX_REVIEW_RESPONSE = "SALY_CREATIVE_LANGUAGE_REVIEW_RESPONSE_V2"
VERDICTS = ("APPROVED", "REVISED", "RETURN_TO_COPY")
KINDS = ("AMBIGUITY", "OVERPROMISE", "PROHIBITED", "INTERNAL_NAME", "CLARITY", "TONE", "CONSISTENCY")
FLEX_KINDS = KINDS + ("REDUNDANCY", "COGNITIVE_LOAD")
TITLE = ("headline", "emphasis")

REVIEWER = """Eres el revisor de lenguaje de SALY, con mirada de UX writer y de experiencia del cliente. Lee cada texto de la pieza como lo leería el trabajador que la ve por primera vez en su celular, rápido y sin contexto. Busca frases que se puedan entender de dos maneras (por ejemplo «a parte de», que al oído suena a «aparte», algo adicional), promesas más grandes que lo que el producto da (el sueldo completo cuando es una parte del sueldo ya trabajado, dinero seguro o inmediato), palabras técnicas o nombres internos, términos que la ficha prohíbe y cualquier choque con lo que la ficha declara o aprueba. En reading escribe en una frase cómo entendería la pieza ese trabajador. Corrige solo lo necesario, respetando la función y el límite de cada espacio, y en issues explica cada cambio: el espacio, el texto original, el problema dicho como lo leería el trabajador, el tipo y el texto corregido. Cada hallazgo de findings es obligatorio y debe quedar corregido. No agregues afirmaciones, cifras, plazos ni condiciones que el pedido o la ficha no sustenten. Si no hay nada que corregir, devuelve APPROVED con el mismo copy y sin issues; si corriges, REVISED; si la pieza no se puede arreglar sin cambiar el ángulo o la promesa, RETURN_TO_COPY con los issues y el copy sin cambios. No decidas tipografía, colores ni posiciones. Devuelve exclusivamente los campos del contrato de respuesta."""
FLEX_REVIEWER = """Evalúa el conjunto como una persona que encuentra el anuncio en un celular sin contexto, no como ocho frases aisladas. Comprueba que conserve la promesa, elegibilidad y disponibilidad, la acción y los demás controles de lenguaje ya exigidos. En reading_assessment resume la primera lectura y el mensaje entendido, clasifica mobile_effort como LOW o HIGH, verifica conditions_preserved (booleano) y conditions_evidence (objeto con eligibility y availability; para cada una cita {slot, quote} literalmente del copy final, o null si no existe), y analiza cada rol incluido: contribution (qué aporta que otro elemento no aporte), decision KEEP, REDUNDANT o EXCESSIVE, reason (evidencia concreta del conjunto). Compara el anuncio con la alternativa de quitar cada apoyo: si un rol no cambia comprensión, decisión o información material, clasifícalo REDUNDANT; si fragmenta o exige esfuerzo de lectura desproporcionado, EXCESSIVE. No cuentes bloques como cuota ni trates una frase más corta como prueba de comprensión. Si cualquiera es redundante/excesivo o mobile_effort HIGH, devuelve RETURN_TO_COPY con issues REDUNDANCY/COGNITIVE_LOAD por los roles afectados y copy sin cambios para que el redactor recomponga el conjunto. No apruebes solo porque hay un único titular o CTA. Si solo corriges lenguaje sin cambiar roles, usa REVISED y evalúa la lectura del copy final corregido; quitar/agregar un rol corresponde al copywriter. Si conditions_preserved es false, devuelve RETURN_TO_COPY con issue CLARITY sobre helper. No elimines condiciones materiales. Ejemplos negativos de evaluación: «Para trabajadores» no acredita convenio ni disponibilidad; «Tu sueldo antes del pago» puede prometer el sueldo íntegro; «Dinero garantizado al instante» introduce promesas no sustentadas; «Desde tu celular» repetido como etiqueta y cuerpo no añade valor. No copies estos ejemplos en la publicidad. La evidencia debe mostrar una condición real, no solo mencionar una palabra; acepta formulaciones equivalentes y no impongas un texto fijo. """
COMPANY_GUIDE = """Usa la ficha de empresa (company) para comparar: lo que la ficha prohíbe no puede quedar en el copy, los nombres internos no van en piezas públicas y, si la pieza nombra una modalidad, usa su nombre comercial tal como lo da la ficha."""
# Official sources only (V5): older pinned runs keep their exact review packet.
CLAIMS_SOURCE_GUIDE = """Cada afirmación de claims con fuente company tiene que estar en la ficha (company.profile) o en los datos del cliente (company.client); si no está, devuélvela al copy con RETURN_TO_COPY."""


def _fold(text):
    return "".join(c for c in unicodedata.normalize("NFD", text.lower())
                   if unicodedata.category(c) != "Mn")


# Evidencia mínima verificable de las condiciones ya exigidas por el contrato
# publicitario de adelantos. Son señales amplias, no una frase obligatoria ni
# una validación semántica completa; el revisor sigue evaluando el significado.
CONDITION_SIGNALS = {
    "eligibility": (r"\b(convenio|acuerdo|alianza)\b", r"\b(afiliad[ao]s?|asociad[ao]s?|adherid[ao]s?)\b",
                    r"\bempresa\b.{0,35}\b(participa|trabaja con|es parte de|cuenta con)\b"),
    "availability": (r"\b(sujet[oa]s? a|segun|depende de|dependiendo de|condicionad[oa] a|limitad[oa] a|hasta|si|cuando|consulta|revisa)\b.{0,55}\b(disponibilidad|disponibles?|saldo|monto|importe|limite|fondos)\b",
                     r"\b(saldo|monto|importe)\s+(?:ya\s+)?disponible\b"),
}
# Detectar contradicciones explícitas, sin confundir "sin prometer" con una
# negación de la condición. La evaluación del significado sigue siendo nativa.
CONDITION_CONTRADICTIONS = {
    "eligibility": r"\b(sin|no necesitas?|no (?:se )?requiere|no hace falta)\b.{0,25}\b(convenio|acuerdo|afiliacion)\b",
    "availability": r"\b(sin importar|independientemente de|sin depender de)\b.{0,30}\b(disponibilidad|saldo)\b",
}


def validate_condition_evidence(assessment, texts):
    evidence = assessment["conditions_evidence"]
    require(isinstance(evidence, dict) and set(evidence) == set(CONDITION_SIGNALS),
            "LANGUAGE_REVIEW_CONDITION_EVIDENCE_FIELDS")
    for condition, item in evidence.items():
        if item is None:
            require(not assessment["conditions_preserved"], "LANGUAGE_REVIEW_CONDITION_MISSING:" + condition)
            continue
        require(isinstance(item, dict) and set(item) == {"slot", "quote"}
                and isinstance(item["slot"], str) and item["slot"] in texts
                and _text(item["quote"], 480) and item["quote"] in texts[item["slot"]],
                "LANGUAGE_REVIEW_CONDITION_EVIDENCE_UNBOUND:" + condition)
        literal = _fold(item["quote"])
        require(not re.search(CONDITION_CONTRADICTIONS[condition], _fold(texts[item["slot"]])),
                "LANGUAGE_REVIEW_CONDITION_EVIDENCE_CONTRADICTION:" + condition)
        require(any(re.search(pattern, literal) for pattern in CONDITION_SIGNALS[condition]),
                "LANGUAGE_REVIEW_CONDITION_EVIDENCE_INSUFFICIENT:" + condition)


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
        if slot not in texts:
            continue
        folded = _fold(texts[slot])
        if re.search(r"(?<![\w])a parte de\b", folded) or re.search(r"\baparte\b", folded):
            found.append({"slot": slot, "code": "AMBIGUOUS_A_PARTE",
                          "reading": "«a parte de» se oye como «aparte»: suena a algo adicional, no a una parte."})
        for kind, term in terms:
            if re.search(r"(?<!\w)" + re.escape(_fold(term)) + r"(?!\w)", folded):
                found.append({"slot": slot, "code": kind + ":" + term,
                              "reading": "La ficha no permite «" + term + "» en piezas públicas."})
    title = _fold(" ".join(texts[k] for k in TITLE if k in texts))
    if (re.search(r"\btu (sueldo|salario|quincena|pago)\b", title)
            and not re.search(r"\b(parte|adelanto|porcion)\b", title)):
        found.append({"slot": "headline", "code": "WHOLE_SALARY_PROMISE",
                      "reading": "El titular habla de tu sueldo entero; el producto da una parte del sueldo ya trabajado."})
    return found


def duplicate_findings(texts):
    # Stable under JSON key reordering; this catches literal duplicates, not
    # semantic redundancy (the native UX writer must assess that).
    normalized = {}
    for k in sorted(texts):
        normalized.setdefault(re.sub(r"[^\w]+", " ", _fold(texts[k])).strip(), []).append(k)
    return [{"slot": keys[-1], "code": "DUPLICATE_LITERAL",
             "reading": "El mismo texto aparece en " + ", ".join(keys)}
            for keys in normalized.values() if len(keys) > 1]


def review_packet(order, texts, promise, company=None, *, flexible=False, claims_source_check=False):
    order = _order(order)
    require(valid_slots(texts, flexible=flexible)
            and all(_text(v, SLOT_LIMITS[k]) for k, v in texts.items()), "LANGUAGE_REVIEW_COPY")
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
    if flexible:
        packet["schema"] = FLEX_REVIEW_REQUEST
        packet["instruction"] += " " + FLEX_REVIEWER
        packet["kinds"] = list(FLEX_KINDS)
        packet["response_fields"].append("reading_assessment")
        packet["slots"] = {k: {**packet["slots"][k], "required": k in FLEX_REQUIRED_SLOTS} for k in texts}
        packet["findings"].extend(duplicate_findings(texts))
    if company is not None:
        packet["instruction"] += " " + COMPANY_GUIDE
        packet["company"] = deepcopy(company)
        if claims_source_check:
            packet["instruction"] += " " + CLAIMS_SOURCE_GUIDE
            packet["claims_source_check"] = True
        if "commercial" in company:
            packet["instruction"] += " " + COMMERCIAL_GUIDE
    return {"payload": packet, "sha256": hashlib.sha256(canonical(packet)).hexdigest()}


def language_review_packet(copy_request, written):
    """Request the review of the texts the copy step just accepted, with the same order and profile."""
    require(isinstance(written, dict) and written.get("state") == "COPY_RESPONSE_ACCEPTED"
            and written.get("request_sha256") == copy_request.get("sha256"), "LANGUAGE_REVIEW_INPUT")
    c = copy_request["payload"]
    return review_packet(c["order"], written["copy_response"]["copy"],
                         written["copy_response"]["promise"], c.get("company"), flexible=c["schema"] == FLEX_COPY_REQUEST,
                         claims_source_check=(c.get("company") or {}).get("source") == "SUPABASE_EXPORT_SNAPSHOT")


def accept_language_review(packet, response, *, allow_return=False):
    """Accept a native review; check structure, bindings and mechanical readings, not taste."""
    p = packet["payload"]
    flexible = p["schema"] == FLEX_REVIEW_REQUEST
    require(packet == review_packet(p["order"], p["copy"], p["promise"], p.get("company"), flexible=flexible,
                                   claims_source_check=p.get("claims_source_check", False)),
            "LANGUAGE_REVIEW_PACKET_CHANGED")
    require(isinstance(response, dict) and set(response) == set(p["response_fields"]),
            "LANGUAGE_REVIEW_RESPONSE_FIELDS")
    require(response["schema"] == (FLEX_REVIEW_RESPONSE if flexible else REVIEW_RESPONSE) and response["request_sha256"] == packet["sha256"],
            "LANGUAGE_REVIEW_RESPONSE_BINDING")
    require(isinstance(response["reading"], str) and bool(response["reading"].strip()), "LANGUAGE_REVIEW_READING")
    require(isinstance(response["pending"], list)
            and all(isinstance(x, str) and x.strip() for x in response["pending"]), "LANGUAGE_REVIEW_PENDING")
    require(response["verdict"] in VERDICTS, "LANGUAGE_REVIEW_VERDICT")
    before, after, issues = p["copy"], response["copy"], response["issues"]
    require(valid_slots(after, flexible=flexible) and set(after) == set(before), "LANGUAGE_REVIEW_SLOTS")
    for key, value in after.items():
        require(_text(value, SLOT_LIMITS[key]), "LANGUAGE_REVIEW_SLOT_TEXT:" + key)
    require(isinstance(issues, list) and all(
        isinstance(i, dict) and set(i) == {"slot", "original", "problem", "kind", "revised"}
        and i["slot"] in before and i["kind"] in (FLEX_KINDS if flexible else KINDS)
        and isinstance(i["problem"], str) and i["problem"].strip()
        and i["original"] == before[i["slot"]] for i in issues), "LANGUAGE_REVIEW_ISSUES")
    changed = {k for k in before if after[k] != before[k]}
    if flexible:
        assessment = response["reading_assessment"]
        require(isinstance(assessment, dict) and set(assessment) == {"first_read", "key_message", "mobile_effort", "slots", "conditions_preserved", "conditions_evidence"}
                and _text(assessment["first_read"], 480) and _text(assessment["key_message"], 480)
                and assessment["mobile_effort"] in ("LOW", "HIGH")
                and type(assessment["conditions_preserved"]) is bool
                and isinstance(assessment["slots"], dict) and set(assessment["slots"]) == set(before),
                "LANGUAGE_REVIEW_READING_ASSESSMENT")
        require(all(isinstance(v, dict) and set(v) == {"contribution", "decision", "reason"}
                    and v["decision"] in ("KEEP", "REDUNDANT", "EXCESSIVE")
                    and _text(v["contribution"], 480) and _text(v["reason"], 480)
                    for v in assessment["slots"].values()), "LANGUAGE_REVIEW_READING_SLOTS")
        validate_condition_evidence(assessment, after)
        flagged = {k for k, v in assessment["slots"].items() if v["decision"] != "KEEP"}
        cognitive_issues = {i["slot"] for i in issues if i["kind"] in ("REDUNDANCY", "COGNITIVE_LOAD")}
        if not assessment["conditions_preserved"]:
            require(response["verdict"] == "RETURN_TO_COPY" and any(i["slot"] == "helper" and i["kind"] == "CLARITY" for i in issues),
                    "LANGUAGE_REVIEW_CONDITIONS_RETURN_REQUIRED")
        if flagged or cognitive_issues or assessment["mobile_effort"] == "HIGH" or any(f["code"] == "DUPLICATE_LITERAL" for f in p["findings"]):
            require(response["verdict"] == "RETURN_TO_COPY" and flagged <= cognitive_issues
                    and bool(cognitive_issues), "LANGUAGE_REVIEW_COGNITIVE_RETURN_REQUIRED")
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
    if flexible:
        left.extend(duplicate_findings(after))
    require(not left, "LANGUAGE_REVIEW_FINDING_LEFT:" + (left[0]["code"] if left else ""))
    support, written = _support(p["order"]), " ".join(after.values()).lower()
    for pattern in RISKY:
        require(re.search(pattern, written) is None or re.search(pattern, support) is not None,
                "LANGUAGE_REVIEW_RISKY_CLAIM:" + pattern)
    for figure in re.findall(FIGURE, written):
        require(figure_supported(figure, support, p.get("company")), "LANGUAGE_REVIEW_UNSUPPORTED_FIGURE:" + figure.strip())
    brief = {"objective": p["order"]["objective"], "audience": p["order"]["audience"], **deepcopy(after)}
    return {"state": "LANGUAGE_REVIEW_ACCEPTED", "request_sha256": packet["sha256"],
            "verdict": response["verdict"], "brief": brief, "review_response": deepcopy(response),
            "next_stage": "STRATEGY", "render_executed": False, "effect_authority": False}
