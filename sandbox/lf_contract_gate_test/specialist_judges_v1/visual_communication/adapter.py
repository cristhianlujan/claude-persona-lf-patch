"""Pure candidate adapter: specialized visual judgment -> existing five review lenses.
No dispatch, authority, counter, persistence or attestation. Only structural validation.
"""
from copy import deepcopy
from hashlib import sha256
import json
from pathlib import Path

RUBRIC_PATH = Path(__file__).with_name("rubric.json")
SCHEMA = "SALY_BLUEPRINT_SPECIALIZED_REVIEW_RESPONSE_V2"
# Current duties of the SALY textual social blueprint, not universal design rules.
CORE = ("VIS-D01.01", "VIS-D01.02", "VIS-D02.01", "VIS-D03.01", "VIS-D03.02",
        "VIS-D04.01", "VIS-D04.02", "VIS-D04.03", "VIS-D05.01", "VIS-D05.02",
        "VIS-D05.03", "VIS-D06.01", "VIS-D08.01", "VIS-D08.02", "VIS-D08.03",
        "VIS-D09.01", "VIS-D09.02", "VIS-D09.03", "VIS-D10.02")
# Current facets must be assessed even when their later rendered measurement is deferred.
DEFERABLE = {"VIS-D03.02", "VIS-D04.01", "VIS-D04.02", "VIS-D04.03", "VIS-D05.03",
             "VIS-D07.02", "VIS-D08.01", "VIS-D09.03"}
FACET_FIELDS = {"id","applicability","phase","reason","trigger","evidence_required",
                "status","layer_ids","source_refs","evidence","action"}
SOURCES = {"brief","identity","direction","concept","exploration","canvas","medium","message_priority","backdrop_role"}
STATUSES = ("PASS","ADJUST","NOT_ASSESSABLE")

def require(ok, code):
    if not ok:
        raise ValueError(code)

def note(x):
    return isinstance(x,str) and bool(x.strip())

def unique_strings(x):
    return isinstance(x,list) and all(note(y) for y in x) and len(set(x))==len(x)

def read_rubric():
    raw=RUBRIC_PATH.read_bytes()
    r=json.loads(raw)
    ids=[x["id"] for x in r["criteria"]]
    require(r["code"]=="JUEZ_COMUNICACION_VISUAL_V1" and r["version"]==1
            and r["status"]=="CANDIDATO" and r["effect_authority"] is False
            and len(ids)==len(set(ids))==30 and set(CORE)<=set(ids),"VISUAL_RUBRIC_INVALID")
    return {"sha256":sha256(raw).hexdigest(),"rubric":r}

ADVERTISING_FACETS = {"VISUAL_INTEGRATION":"VIS-D03.02", "SPATIAL_DEPTH":"VIS-D07.01",
                      "SELECTIVE_FOCUS":"VIS-D05.03", "GRAPHIC_NARRATIVE":"VIS-D06.02",
                      "ADVERTISING_CTA":"VIS-D01.01"}

def specialize(payload, art_response, *, anti_ai=None, advertising=None):
    p=deepcopy(payload)
    p.update(schema="SALY_BLUEPRINT_SPECIALIZED_REVIEW_REQUEST_V2", specialization=read_rubric(),
             required_current_criteria=list(CORE), future_facet_criteria=sorted(DEFERABLE),
             exploration={"territories":[{"name":x["name"],"approach":x["approach"]}
                                         for x in art_response["artistic_vision"]["territories"]],
                          "selected":art_response["artistic_vision"]["selected"]},
             facet_fields=sorted(FACET_FIELDS), source_refs=sorted(SOURCES))
    p.pop("criterion_fields",None)
    # Replace the legacy five-lens output direction, not its useful domain guidance.
    p["instruction"] = p["instruction"].split("Por cada lente, devuelve",1)[0]
    p["instruction"] += """
Usa JUEZ_COMUNICACION_VISUAL_V1 y su rúbrica completa como especialidad. Evalúa el artefacto, no al autor. Primero decide aplicabilidad de las 30 filas; después juzga cada faceta activa. En criteria devuelve exactamente los 30 IDs de rúbrica, cada uno con una lista no vacía de objetos con los facet_fields. id es único dentro del criterio. APLICA e INCIERTA son BLUEPRINT; DIFERIDA solo para una faceta de verificación de imagen posterior RENDERED en criterios future_facet_criteria. NO_APLICA solo con motivo contextual, nunca por evidencia ausente. Los required_current_criteria deben conservar una faceta actual APLICA o INCIERTA, aun si otra se difiere. Usa PASS/ADJUST/NOT_ASSESSABLE para APLICA y solo NOT_ASSESSABLE para INCIERTA; para NO_APLICA o DIFERIDA usa status null, no emitas juicio ni afirmes aprobación. reason y trigger explican aplicabilidad; evidence_required identifica evidencia proporcional (lista de textos); layer_ids y source_refs referencian elementos reales; evidence y action explican observación, impacto y ajuste o preservación. Para ADJUST cita al menos una capa o campo real. Para facetas inactivas deja evidence y action vacíos y layer_ids/source_refs vacíos. Para NO_APLICA deja evidence_required vacío; para DIFERIDA declara evidencia futura necesaria. No compenses un defecto material con otras fortalezas. No deduzcas que las alternativas fueron conceptualmente distintas solo por sus nombres; si falta evidencia para esa conclusión, indica la limitación. No inventes mediciones de imagen. La proyección a cinco lentes es mecánica, no la redactes tú.
"""
    if anti_ai is not None:
        guide = anti_ai["guidance"]
        required = ("VIS-D06.02", "VIS-D10.01", "VIS-D09.01")
        require(guide["schema"] == "LF_VISUAL_ANTI_PATTERN_AI_GUIDANCE_V1" and guide["effect_authority"] is False
                and tuple(guide["mapped_criteria"]) == required, "ANTI_AI_GUIDANCE_INVALID")
        p["anti_pattern_ai"] = deepcopy(anti_ai)
        p["required_current_criteria"] = sorted(set(p["required_current_criteria"]) | set(required))
        p["instruction"] += "\n" + guide["judge_instruction"] + "\nUsa id ANTI_PATTERN_AI exactamente una vez en cada uno de los tres criterios indicados, con aplicabilidad APLICA o INCIERTA y evidencia del plan."
    if advertising is not None:
        guide = advertising["guidance"]
        require(anti_ai is not None and guide["schema"] == "LF_ADVERTISING_ART_DIRECTION_GUIDANCE_V1"
                and guide["effect_authority"] is False and len(guide["facets"]) == len(ADVERTISING_FACETS)
                and {f["id"]:f["criterion"] for f in guide["facets"]} == ADVERTISING_FACETS, "ADVERTISING_GUIDANCE_INVALID")
        p["advertising_direction"] = deepcopy(advertising)
        p["required_current_criteria"] = sorted(set(p["required_current_criteria"]) | set(ADVERTISING_FACETS.values()))
        p["instruction"] += "\n" + guide["judge_instruction"]
    return p

def project(payload,response):
    criteria=response["criteria"]
    r=payload["specialization"]["rubric"]
    rows={x["id"]:x for x in r["criteria"]}
    require(isinstance(criteria,dict) and set(criteria)==set(rows),"VISUAL_CRITERION_COVERAGE")
    layers={x["id"] for x in payload["layers"]}
    projected={}
    for cid,row in rows.items():
        facets=criteria[cid]
        require(isinstance(facets,list) and bool(facets),"VISUAL_FACETS_REQUIRED:"+cid)
        seen=set();states=[];active=[]
        for f in facets:
            require(isinstance(f,dict) and set(f)==FACET_FIELDS,"VISUAL_FACET_FIELDS:"+cid)
            require(note(f["id"]) and f["id"] not in seen and note(f["reason"])
                    and note(f["trigger"]),"VISUAL_FACET_ID_REASON:"+cid)
            seen.add(f["id"])
            a=f["applicability"];states.append(a)
            require(a in ("APLICA","INCIERTA","NO_APLICA","DIFERIDA"),"VISUAL_APPLICABILITY:"+cid)
            require(f["phase"]==("RENDERED" if a=="DIFERIDA" else "BLUEPRINT")
                    and (a!="DIFERIDA" or cid in DEFERABLE),"VISUAL_PHASE:"+cid)
            for k in ("evidence_required","layer_ids","source_refs"):
                require(unique_strings(f[k]),"VISUAL_REFERENCES:"+cid)
            require(set(f["layer_ids"])<=layers and set(f["source_refs"])<=SOURCES,"VISUAL_SOURCE_REF:"+cid)
            require(bool(f["evidence_required"])==(a!="NO_APLICA"),"VISUAL_EVIDENCE_REQUIRED:"+cid)
            if a in ("APLICA","INCIERTA"):
                require(f["status"] in STATUSES and (a!="INCIERTA" or f["status"]=="NOT_ASSESSABLE")
                        and note(f["evidence"]) and note(f["action"]),"VISUAL_ACTIVE_VERDICT:"+cid)
                require(f["status"]=="NOT_ASSESSABLE" or bool(f["layer_ids"] or f["source_refs"]),
                        "VISUAL_ACTIVE_EVIDENCE_REF:"+cid)
                active.append(f)
            else:
                require(f["status"] is None and f["evidence"]=="" and f["action"]==""
                        and not f["layer_ids"] and not f["source_refs"],"VISUAL_INACTIVE_VERDICT:"+cid)
        anti = payload.get("anti_pattern_ai")
        if anti is not None and cid in anti["guidance"]["mapped_criteria"]:
            selected = [f for f in active if f["id"] == "ANTI_PATTERN_AI"]
            require(len(selected) == 1, "VISUAL_ANTI_AI_FACET_REQUIRED:"+cid)
            require(bool(selected[0]["layer_ids"] or selected[0]["source_refs"]), "VISUAL_ANTI_AI_SOURCE_REQUIRED:"+cid)
        if "advertising_direction" in payload:
            for fid, target in ADVERTISING_FACETS.items():
                if cid == target:
                    selected = [f for f in active if f["id"] == fid]
                    require(len(selected) == 1, "VISUAL_ADVERTISING_FACET_REQUIRED:"+fid)
                    require(bool(selected[0]["layer_ids"] or selected[0]["source_refs"]), "VISUAL_ADVERTISING_SOURCE_REQUIRED:"+fid)
        require("NO_APLICA" not in states or len(states)==1,"VISUAL_EXCLUSION_CONTRADICTORY:"+cid)
        require(cid not in payload["required_current_criteria"] or bool(active),"VISUAL_CURRENT_DUTY_HIDDEN:"+cid)
        projected.setdefault(row["lens"],[]).extend((cid,f) for f in active)
    result={}
    for lens in payload["lenses"]:
        active=projected.get(lens,[])
        require(bool(active),"VISUAL_LENS_WITHOUT_ACTIVE_EVIDENCE:"+lens)
        status="ADJUST" if any(f["status"]=="ADJUST" for _,f in active) else "NOT_ASSESSABLE" if any(f["status"]=="NOT_ASSESSABLE" for _,f in active) else "PASS"
        material=[(cid,f) for cid,f in active if f["status"]!="PASS"] if status!="PASS" else active
        result[lens]={"status":status,"layer_ids":sorted({i for _,f in material for i in f["layer_ids"]}),
                      "evidence":"; ".join(cid+"/"+f["id"]+" ["+",".join(f["source_refs"]+f["layer_ids"])+"]: "+f["evidence"] for cid,f in material),
                      "action":"; ".join(cid+"/"+f["id"]+": "+f["action"] for cid,f in material)}
    return result
