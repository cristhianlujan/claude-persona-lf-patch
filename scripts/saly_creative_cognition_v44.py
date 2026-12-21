"""V4.4 candidate cognitive gate. Shared semantic input contract, no model impersonation.
The authorized chat supplies judgments; this code checks evidence and never promotes EKB.
Not an active issue-command or delivery route until governed activation.
"""
from copy import deepcopy
import hashlib
import io
import re
from saly_creative_contract_v4 import canonical, require, ENGINES


def compile_contract(spec):
    # Preserve the callable surface; load render dependencies only when needed.
    from saly_creative_dispatch_v4 import compile_contract as implementation
    return implementation(spec)

VERSION = "SALY_COGNITIVE_GATE_V1"
QUESTIONS = {
    "PROPORTIONALITY": "¿El peso visual de cada elemento corresponde a su importancia?",
    "HIERARCHY": "¿La atención sigue el orden correcto para el objetivo?",
    "COMPOSITION": "¿Hay saturación, desequilibrio, mala alineación o espacio desaprovechado?",
    "HARMONY": "¿El conjunto pertenece a un sistema visual coherente?",
    "QUALITY": "¿Algún elemento presenta acabado o nitidez inferior a la calidad esperada?",
    "LEGIBILITY": "¿Se comprende todo a escala real del dispositivo?",
    "IDENTITY": "¿Se reconoce y conserva la identidad oficial sin depender del tamaño del logo?",
    "USABILITY": "¿Se comprende y ejecuta el objetivo con esfuerzo mínimo?",
    "REFERENCE_FIDELITY": "¿Qué diferencias materiales existen frente a referencias verificadas?",
    "SELF_CRITIQUE": "¿Qué debilidad justificaría el rechazo de un diseñador experimentado?",
    "DIAGNOSIS": "¿Qué evidencia distingue un defecto de diseño de uno de render o transporte?",
    "OPTIMIZATION": "¿Existe una alternativa superior dentro de las restricciones?",
}
THINKING = {
    "EXPLORATORY": "¿Qué alternativa viable no hemos considerado?",
    "CRITICAL": "¿Qué estamos pasando por alto?",
    "COMPARATIVE": "¿Qué evidencia justifica elegir esta alternativa?",
    "CAUSAL": "¿Qué causa explica la debilidad y qué falta verificar?",
    "COUNTERFACTUAL": "¿Qué cambiaría si modificamos o eliminamos un elemento no obligatorio?",
}
MAX_ATTEMPTS = 3

def digest(value):
    return hashlib.sha256(canonical(value)).hexdigest()

def byte_sha(data):
    require(isinstance(data, bytes) and bool(data), "COGNITION_BYTES_REQUIRED")
    return hashlib.sha256(data).hexdigest()

def exact(x, keys, code):
    require(isinstance(x, dict) and set(x) == set(keys), code)

def note(x):
    return isinstance(x, str) and 8 <= len(x.strip()) <= 2000

def hash_ok(x):
    return isinstance(x, str) and re.fullmatch("[0-9a-f]{64}", x) is not None

def png_dimensions(data):
    from PIL import Image
    with Image.open(io.BytesIO(data)) as im:
        require(im.format == "PNG", "COGNITION_PNG_REQUIRED")
        size = im.size
        im.verify()
        return list(size)

def native_image_normalize(data, target):
    """Return final PNG bytes and factual source/derivative lineage.

    Only downscale an almost identical aspect ratio (at most one source pixel
    removed in total on either axis). No stretching, padding, enlargement,
    or creative edits. Other sizes remain unchanged for the existing judge.
    """
    import hashlib
    from fractions import Fraction
    source = native_png_dimensions(data)
    require(isinstance(target, list) and len(target) == 2 and
            all(type(n) is int and 0 < n <= 8192 for n in target),
            "COGNITION_NATIVE_TARGET_INVALID")
    w, h = source
    tw, th = target
    crop_x = max(Fraction(0), Fraction(w) - Fraction(h * tw, th))
    crop_y = max(Fraction(0), Fraction(h) - Fraction(w * th, tw))
    final = data
    method = "IDENTITY" if source == target else "NOT_ELIGIBLE"
    version = None
    if source != target and w >= tw and h >= th and crop_x <= 1 and crop_y <= 1:
        try:
            import PIL
            from PIL import Image, ImageOps
        except ImportError as exc:
            raise ValueError("COGNITION_NATIVE_NORMALIZER_UNAVAILABLE") from exc
        require(PIL.__version__ == "12.3.0", "COGNITION_NATIVE_NORMALIZER_VERSION")
        version = PIL.__version__
        with Image.open(io.BytesIO(data)) as im:
            require(im.format == "PNG" and im.mode in ("RGB", "RGBA"),
                    "COGNITION_NATIVE_NORMALIZER_MODE")
            out = ImageOps.fit(im, (tw, th), method=Image.Resampling.LANCZOS, centering=(0.5, 0.5))
            buf = io.BytesIO()
            out.save(buf, format="PNG")
            final = buf.getvalue()
        method = "PROPORTIONAL_LANCZOS_CENTER_CROP"
        require(native_png_dimensions(final) == target, "COGNITION_NATIVE_NORMALIZATION_FAILED")
    result = native_png_dimensions(final)
    return final, {
        "schema": "SALY_P5_NATIVE_IMAGE_NORMALIZATION_V1",
        "method": method, "normalizer_version": version,
        "source_sha256": hashlib.sha256(data).hexdigest(),
        "source_dimensions": source, "source_size_bytes": len(data),
        "final_sha256": hashlib.sha256(final).hexdigest(),
        "final_dimensions": result, "final_size_bytes": len(final),
        "target_dimensions": target,
        "crop_source_px": [str(crop_x), str(crop_y)] if method == "PROPORTIONAL_LANCZOS_CENTER_CROP" else ["0", "0"],
        "dispatch_attested": False, "effect_authority": False,
    }


def native_png_dimensions(data):
    """Dependency-free validation of native 8-bit RGB/RGBA PNGs, not pixel-level QA.

    Strictly check the complete PNG stream, CRCs, decompressed scanline lengths
    and filter values. Unsupported variants fail closed. Legacy renderers keep
    their existing Pillow decoder; no new package or CI workflow is needed.
    """
    import struct
    import zlib
    require(isinstance(data, bytes) and data.startswith(b"\x89PNG\r\n\x1a\n")
            and len(data) <= 25 * 1024 * 1024, "COGNITION_NATIVE_PNG_REQUIRED")
    pos = 8
    dimensions = None
    channels = None
    idat = []
    phase = "HEADER"
    while pos + 12 <= len(data):
        length = struct.unpack_from(">I", data, pos)[0]
        end = pos + 12 + length
        require(end <= len(data), "COGNITION_NATIVE_PNG_TRUNCATED")
        kind = data[pos + 4:pos + 8]
        body = data[pos + 8:end - 4]
        crc = struct.unpack_from(">I", data, end - 4)[0]
        require(zlib.crc32(kind + body) == crc, "COGNITION_NATIVE_PNG_CRC")
        pos = end
        if phase == "HEADER":
            require(kind == b"IHDR" and length == 13, "COGNITION_NATIVE_PNG_HEADER")
            w, h, depth, color, comp, filt, interlace = struct.unpack(">IIBBBBB", body)
            require(0 < w <= 8192 and 0 < h <= 8192 and depth == 8 and color in (2, 6)
                    and (comp, filt, interlace) == (0, 0, 0), "COGNITION_NATIVE_PNG_VARIANT")
            dimensions = [w, h]
            channels = 3 if color == 2 else 4
            require(h * (1 + channels * w) <= 64 * 1024 * 1024, "COGNITION_NATIVE_PNG_LIMIT")
            phase = "BEFORE_IDAT"
        elif kind == b"IDAT":
            require(phase in ("BEFORE_IDAT", "IDAT"), "COGNITION_NATIVE_PNG_IDAT_ORDER")
            idat.append(body)
            phase = "IDAT"
        elif kind == b"IEND":
            require(length == 0 and pos == len(data) and idat, "COGNITION_NATIVE_PNG_END")
            phase = "DONE"
            break
        else:
            require(kind != b"IHDR" and len(kind) == 4 and
                    (kind[0] & 32 or (kind == b"PLTE" and phase == "BEFORE_IDAT")),
                    "COGNITION_NATIVE_PNG_CRITICAL_CHUNK")
            if phase == "IDAT":
                phase = "AFTER_IDAT"
    require(phase == "DONE", "COGNITION_NATIVE_PNG_END")
    stride = 1 + dimensions[0] * channels
    expected = stride * dimensions[1]
    decoder = zlib.decompressobj()
    try:
        scanlines = decoder.decompress(b"".join(idat), expected + 1)
    except zlib.error as exc:
        raise ValueError("COGNITION_NATIVE_PNG_ZLIB") from exc
    require(len(scanlines) == expected and decoder.eof and not decoder.unused_data
            and not decoder.unconsumed_tail, "COGNITION_NATIVE_PNG_SCANLINES")
    require(all(scanlines[i] <= 4 for i in range(0, expected, stride)),
            "COGNITION_NATIVE_PNG_FILTER")
    return dimensions


def seal_payload(x):
    return {"payload": deepcopy(x), "sha256": digest(x)}

def unseal(x):
    exact(x, ("payload", "sha256"), "COGNITION_ENVELOPE")
    require(hash_ok(x["sha256"]) and x["sha256"] == digest(x["payload"]), "COGNITION_ENVELOPE_CHANGED")
    return deepcopy(x["payload"])

def context(spec, references):
    """References must be resolved by the authorized source adapter; do not infer approval here."""
    contract = compile_contract(spec)
    require(isinstance(references, dict), "COGNITION_REFERENCE_SCHEMA")
    require(all(note(k) and isinstance(v, bytes) for k,v in references.items()), "COGNITION_REFERENCE_SCHEMA")
    refs = [{"ref": k, "sha256": byte_sha(v), "dimensions": png_dimensions(v)}
            for k,v in sorted(references.items())]
    return {"schema": VERSION, "order_id": spec["order_id"], "spec_sha256": spec["spec_sha256"],
            "contract_sha256": contract["spec_sha256"], "mode": contract["mode"],
            "engine": contract["engine"], "engine_version": contract["engine_version"],
            "objective": contract["objective"], "device": deepcopy(contract["device"]),
            "copy": deepcopy(spec["copy"]), "state": deepcopy(contract["functional_state"]),
            "restrictions": deepcopy(contract["restrictions"]),
            "references": refs, "questions": deepcopy(QUESTIONS), "thinking": deepcopy(THINKING)}

def material_decision(mode, decision):
    """Exclude rationales/attempt metadata from material design equivalence."""
    require(isinstance(decision,dict), "COGNITION_DECISION_SCHEMA")
    if mode=="PRODUCTION":
        require(all(k in decision for k in ("variant","styles","selection","layout_gaps_px")), "COGNITION_DECISION_SCHEMA")
        require(isinstance(decision["styles"],dict) and isinstance(decision["selection"],dict)
                and all(isinstance(v,dict) for v in decision["styles"].values()),"COGNITION_DECISION_SCHEMA")
        def values(fields):
            require(all(isinstance(v,dict) and "value" in v for v in fields.values()),"COGNITION_DECISION_SCHEMA")
            return {k:v["value"] for k,v in fields.items()}
        return {"variant":decision["variant"],"styles":{k:values(v) for k,v in decision["styles"].items()},
                "selection":values(decision["selection"]),"gaps":decision["layout_gaps_px"]}
    nodes=decision.get("nodes")
    require(isinstance(nodes,list) and all(isinstance(n,list) and len(n)==7 and isinstance(n[0],str) for n in nodes),
            "COGNITION_DECISION_SCHEMA")
    return sorted(nodes,key=lambda n:n[0])

def prepare(spec, references, decision, assessment, previous=None):
    """Pre-render gate: structured concise judgments, not hidden model reasoning."""
    ctx = context(spec, references)
    exact(assessment, ("schema","context_sha256","decision_sha256","attempt","alternatives","selected",
                       "dimensions","thinking","previous_review_sha256"), "COGNITION_PRE_SCHEMA")
    require(assessment["schema"] == VERSION and assessment["context_sha256"] == digest(ctx)
            and assessment["decision_sha256"] == digest(decision), "COGNITION_PRE_BINDING")
    require(type(assessment["attempt"]) is int and 1 <= assessment["attempt"] <= MAX_ATTEMPTS,
            "COGNITION_ATTEMPT")
    require(isinstance(decision, dict) and decision.get("order_id") == spec["order_id"], "COGNITION_DECISION_ORDER")
    require(decision.get("spec_sha256" if spec["mode"] == "PRODUCTION" else "source_spec_sha256")
            == spec["spec_sha256"], "COGNITION_DECISION_SPEC")
    if spec["mode"] == "PRODUCTION":
        require(decision.get("attempt") == assessment["attempt"], "COGNITION_ATTEMPT")
    for key, expected in (("dimensions",QUESTIONS),("thinking",THINKING)):
        exact(assessment[key], expected, "COGNITION_QUESTION_COVERAGE")
        require(all(note(v) for v in assessment[key].values()), "COGNITION_QUESTION_UNANSWERED")
    alternatives = assessment["alternatives"]
    require(isinstance(alternatives,list) and 2 <= len(alternatives) <= 5, "COGNITION_ALTERNATIVES")
    for a in alternatives:
        exact(a, ("id","approach","benefit","risk","eligible","decision_sha256","decision"), "COGNITION_ALTERNATIVE_SCHEMA")
        require(all(note(a[k]) for k in ("approach","benefit","risk"))
                and isinstance(a["id"],str) and a["id"].strip()
                and type(a["eligible"]) is bool and hash_ok(a["decision_sha256"]), "COGNITION_ALTERNATIVE_INVALID")
        require(isinstance(a["decision"],dict) and digest(a["decision"])==a["decision_sha256"]
                and a["decision"].get("order_id")==spec["order_id"]
                and a["decision"].get("spec_sha256" if spec["mode"]=="PRODUCTION" else "source_spec_sha256")==spec["spec_sha256"],
                "COGNITION_ALTERNATIVE_BINDING")
        if spec["mode"]=="PRODUCTION":
            require(a["decision"].get("attempt")==assessment["attempt"],"COGNITION_ALTERNATIVE_BINDING")
        else:
            require(sorted(n[0] for n in material_decision(spec["mode"],a["decision"]))==sorted(spec["copy"]),
                    "COGNITION_ALTERNATIVE_COPY")
    require(len({digest(material_decision(spec["mode"],a["decision"])) for a in alternatives}) == len(alternatives)
            and len({a["id"] for a in alternatives}) == len(alternatives)
            and len({a["decision_sha256"] for a in alternatives}) == len(alternatives)
            and len({a["approach"].strip().casefold() for a in alternatives}) == len(alternatives),
            "COGNITION_ALTERNATIVE_DUPLICATE")
    choice = [a for a in alternatives if a["id"] == assessment["selected"]]
    require(len(choice)==1 and choice[0]["eligible"] and choice[0]["decision_sha256"] == digest(decision),
            "COGNITION_CHOICE_NOT_BOUND")
    if previous is None:
        require(assessment["attempt"] == 1 and assessment["previous_review_sha256"] is None,
                "COGNITION_PREVIOUS_REQUIRED")
    else:
        prior = unseal(previous)
        require(prior["context_sha256"] == digest(ctx) and prior["attempt"]+1 == assessment["attempt"]
                and prior["state"] == "REVISE" and assessment["previous_review_sha256"] == previous["sha256"]
                and prior["material_decision_sha256"] != digest(material_decision(spec["mode"],decision)), "COGNITION_RETRY_BINDING")
    return seal_payload({"context":ctx,"assessment":assessment,"decision":decision})

def bind_render(prepared, png, receipt):
    """Bind actual bytes and actual route to the previously selected decision."""
    p = unseal(prepared); ctx = p["context"]
    sha = byte_sha(png)
    require(png_dimensions(png) == [ctx["device"]["width"],ctx["device"]["height"]], "COGNITION_DEVICE")
    require(receipt.get("sha256") == sha and receipt.get("mode") == ctx["mode"]
            and receipt.get("engine") == ctx["engine"] and receipt.get("engine_version") == ctx["engine_version"],
            "COGNITION_RENDER_ROUTE_OR_BYTES")
    require(receipt.get("final_ocr") == "PASS" and receipt.get("literals_missing") == 0
            and type(receipt.get("design_qa",{}).get("score")) is int
            and 0 <= receipt["design_qa"]["score"] <= 6, "COGNITION_TECHNICAL_QA")
    if ctx["mode"] == "PRODUCTION":
        actual = receipt.get("art_direction",{})
        require(isinstance(actual,dict) and digest({k:v for k,v in actual.items() if k!="changes"})
                == digest(p["decision"]), "COGNITION_ACTUAL_DECISION")
    else:
        require(receipt.get("contract_sha256") == ctx["contract_sha256"]
                and receipt.get("composition_sha256") == digest(p["decision"]), "COGNITION_ACTUAL_DECISION")
    return seal_payload({"prepared_sha256":prepared["sha256"],"context_sha256":digest(ctx),
            "candidate_sha256":sha,"receipt_sha256":digest(receipt),"attempt":p["assessment"]["attempt"]})

def render_candidate(spec, references, prepared, out_png, out_receipt, previous_review=None, legacy_previous=None):
    """Opt-in adapter using canonical engines; no delivery side effect."""
    from pathlib import Path
    import json
    from saly_creative_art_direction_v43 import make_candidate
    from saly_creative_dispatch_v4 import run
    p = unseal(prepared)
    require(prepare(spec,references,p["decision"],p["assessment"],previous_review) == prepared,
            "COGNITION_PRE_RENDER_RECHECK")
    if spec["mode"] == "PRODUCTION":
        make_candidate(spec,p["decision"],out_png,out_receipt,legacy_previous)
    else:
        run(spec,out_png,out_receipt,p["decision"])
    png = Path(out_png).read_bytes()
    receipt = json.loads(Path(out_receipt).read_text())
    return bind_render(prepared,png,receipt)

def validate_visual_findings(criteria, candidate_sha256, receipt_sha256, references, questions=None):
    """Shared visual finding validator; no inference or publication authority."""
    exact(criteria, QUESTIONS if questions is None else questions, "COGNITION_REVIEW_COVERAGE")
    defects = []
    for dimension, finding in criteria.items():
        exact(finding, ("status","observation","region","cause","confidence","correction","evidence_refs"),
              "COGNITION_FINDING_SCHEMA")
        require(finding["status"] in ("PASS","DEFECT","UNVERIFIED") and note(finding["observation"])
                and note(finding["region"]) and isinstance(finding["evidence_refs"],list)
                and all(hash_ok(x) for x in finding["evidence_refs"])
                and len(set(finding["evidence_refs"]))==len(finding["evidence_refs"])
                and candidate_sha256 in finding["evidence_refs"]
                and set(finding["evidence_refs"]) <= {candidate_sha256,receipt_sha256,*[r["sha256"] for r in references]},
                "COGNITION_FINDING_EVIDENCE")
        if finding["status"] != "PASS":
            require(finding["cause"] in ("DESIGN","RENDER","TRANSPORT","REFERENCE","CONTRACT","UNKNOWN")
                    and finding["confidence"] in ("HYPOTHESIS","CONFIRMED","UNKNOWN")
                    and note(finding["correction"]), "COGNITION_DIAGNOSIS_REQUIRED")
            require(finding["cause"] != "UNKNOWN" or finding["confidence"] != "CONFIRMED",
                    "COGNITION_FALSE_CAUSAL_CERTAINTY")
            defects.append(dimension)
        else:
            require(finding["cause"] is None and finding["confidence"] is None and finding["correction"] is None,
                    "COGNITION_PASS_HAS_DEFECT")
    ref = criteria["REFERENCE_FIDELITY"]
    if ref["status"]=="PASS":
        require(any(r["sha256"] in ref["evidence_refs"] and r["sha256"]!=candidate_sha256 for r in references),
                "COGNITION_REFERENCE_UNVERIFIED")
    return defects


def assess(prepared, candidate, png, receipt, review, previous=None):
    """Semantic observations from the authorized judge; deterministic validation only."""
    p = unseal(prepared); c = unseal(candidate); ctx = p["context"]
    require(bind_render(prepared,png,receipt)==candidate, "COGNITION_CANDIDATE_CHANGED")
    exact(review, ("schema","candidate_sha256","candidate_envelope_sha256","criteria","comparison"),
          "COGNITION_REVIEW_SCHEMA")
    require(review["schema"]==VERSION and review["candidate_sha256"]==c["candidate_sha256"]
            and review["candidate_envelope_sha256"]==candidate["sha256"], "COGNITION_REVIEW_BINDING")
    defects = validate_visual_findings(review["criteria"], c["candidate_sha256"], c["receipt_sha256"], ctx["references"])
    if previous is None:
        require(c["attempt"]==1 and review["comparison"] is None,"COGNITION_COMPARISON_REQUIRED")
    else:
        prior=unseal(previous); cmp=review["comparison"]
        exact(cmp,("previous_review_sha256","previous_candidate_sha256","results"),"COGNITION_COMPARISON_SCHEMA")
        require(previous["sha256"]==p["assessment"]["previous_review_sha256"]==cmp["previous_review_sha256"]
                and prior["candidate_sha256"]==cmp["previous_candidate_sha256"]!=c["candidate_sha256"]
                and prior["context_sha256"]==c["context_sha256"] and prior["attempt"]+1==c["attempt"],
                "COGNITION_COMPARISON_BINDING")
        exact(cmp["results"],QUESTIONS,"COGNITION_COMPARISON_COVERAGE")
        for k,v in cmp["results"].items():
            exact(v,("change","observation"),"COGNITION_COMPARISON_FINDING")
            require(v["change"] in ("IMPROVED","UNCHANGED","REGRESSED","UNVERIFIED") and note(v["observation"]),
                    "COGNITION_COMPARISON_INVALID")
            before=prior["review"]["criteria"][k]["status"]; after=review["criteria"][k]["status"]
            if (before!="PASS" and after=="PASS" and v["change"]!="IMPROVED"
                    or before=="PASS" and after!="PASS" or v["change"] in ("REGRESSED","UNVERIFIED")):
                defects.append(k)
    # Geometry QA below minimum is material evidence for diagnosis, not a reason
    # to hide the candidate. It remains a hard publication barrier.
    technical_block = receipt["design_qa"]["score"] < 5
    state = ("EXHAUSTED" if c["attempt"]==MAX_ATTEMPTS else "REVISE") if defects or technical_block else "REVIEW_ACCEPTED_CANDIDATE"
    return seal_payload({"schema":VERSION,"context_sha256":c["context_sha256"],"candidate_sha256":c["candidate_sha256"],
            "receipt_sha256":c["receipt_sha256"],"decision_sha256":digest(p["decision"]),
            "material_decision_sha256":digest(material_decision(ctx["mode"],p["decision"])),"attempt":c["attempt"],
            "state":state,"unresolved_dimensions":sorted(set(defects)),"technical_qa":deepcopy(receipt["design_qa"]),
            "technical_block":technical_block,"review":review,
            "order_id":ctx["order_id"],"spec_sha256":ctx["spec_sha256"],"mode":ctx["mode"]})

def extract(review_envelope):
    """Deterministic extraction of facts/claims, not semantic inference or promotion."""
    r = unseal(review_envelope)
    return [{"event_id":digest([review_envelope["sha256"],d]),"review_sha256":review_envelope["sha256"],
             "order_id":r["order_id"],"spec_sha256":r["spec_sha256"],"candidate_sha256":r["candidate_sha256"],
             "receipt_sha256":r["receipt_sha256"],"attempt":r["attempt"],"mode":r["mode"],
             "dimension":d,"finding":deepcopy(r["review"]["criteria"][d]),
             "comparison":None if r["review"]["comparison"] is None else deepcopy(r["review"]["comparison"]["results"][d]),
             "state":"CANDIDATE_ANALYSIS_REQUIRED"} for d in QUESTIONS]
