"""Shared catalog reader, semantic selector and structured style adapter.

This module is intentionally independent of a screen's copy or hardcoded product
values. A recipe defines slots; the sealed plan carries the selected pattern bytes.
Legacy inventory is not evidence of visual approval.
"""
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import re

from saly_creative_contract_v4 import canonical, require

CATALOG_PATH = Path(__file__).with_name("creative_component_catalog_v1.json")
SELECTION_PATH = Path(__file__).with_name("creative_selection_catalog_v1.json")
ALLOWED_STATUS = {"APPROVED_INITIAL", "IMPLEMENTED_BASELINE", "REFERENCE_BASELINE"}
ALL_STATUS = ALLOWED_STATUS | {"INVENTORIED_PENDING_HOMOLOGATION", "BASELINE_NOT_APPROVED_FOR_REFERENCE"}


def digest(value):
    return hashlib.sha256(canonical(value)).hexdigest()


def validate_entries(entries):
    require(isinstance(entries,list) and bool(entries),"CREATIVE_CATALOG_ENTRIES_INVALID")
    for p in entries:
        require(isinstance(p,dict),"CREATIVE_CATALOG_ENTRY_INVALID")
        require(all(isinstance(p.get(k),str) and p[k].strip() for k in ("pattern_id","family","business","status")),"CREATIVE_CATALOG_ENTRY_FIELDS")
        require(type(p.get("version")) is int and p["version"]>0 and p["status"] in ALL_STATUS,"CREATIVE_CATALOG_VERSION_STATUS")
        require(isinstance(p.get("applicability"),dict),"CREATIVE_CATALOG_APPLICABILITY")
        a=p["applicability"]
        for k in ("slots","required_copy_keys","preferred_when"):
            if k in a:
                require(isinstance(a[k],list) and all(isinstance(x,str) and x for x in a[k]),"CREATIVE_CATALOG_APPLICABILITY:"+k)
        for k in ("min_options","max_options","columns","max_descriptor_chars","max_amount_chars"):
            if k in a:
                require(type(a[k]) is int and a[k]>0,"CREATIVE_CATALOG_APPLICABILITY:"+k)
        for k in ("exclusive","compact","requires_recommended"):
            if k in a:
                require(type(a[k]) is bool,"CREATIVE_CATALOG_APPLICABILITY:"+k)
        if p["status"] in ALLOWED_STATUS:
            require(isinstance(p.get("visual"),dict) and isinstance(p.get("provenance"),dict),"CREATIVE_CATALOG_VISUAL_PROVENANCE")


def load_catalog():
    base=json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    require(base.get("schema_version")=="CREATIVE_COMPONENT_CATALOG_V1","CREATIVE_CATALOG_SCHEMA")
    require(base.get("includes")==[SELECTION_PATH.name],"CREATIVE_CATALOG_INCLUDE")
    included=json.loads(SELECTION_PATH.read_text(encoding="utf-8"))
    require(included.get("schema_version")=="SALY_SELECTION_PATTERN_CATALOG_V1","PRODUCTION_CATALOG_VERSION")
    validate_entries(base["patterns"])
    validate_entries(included["patterns"])
    entries=base["patterns"]+included["patterns"]
    require(len({(p["pattern_id"],p["version"]) for p in entries})==len(entries),"CREATIVE_CATALOG_DUPLICATE")
    require(set(base["policy"]["eligible_statuses"])==ALLOWED_STATUS,"CREATIVE_CATALOG_POLICY")
    validate_guidance(base["design_guidance"],entries)
    return {**base,"patterns":entries,"include_sha256":digest(included)}


GUIDANCE_SAFE_FIELDS={"radius_px","radius_top_px","min_height_px","font_weight"}


def validate_guidance(policy,entries):
    require(policy["activation"]=="ISOLATED_TEST_ONLY","GUIDANCE_TRANSVERSAL_SCOPE")
    require(set(policy["family_signals"])=={p["family"] for p in entries},"GUIDANCE_FAMILY_COVERAGE")
    for signal in policy["family_signals"].values():
        require(all(isinstance(signal.get(k),str) and signal[k].strip()
                    for k in ("mandatory_semantics","preference","delegated")),"GUIDANCE_EMPTY_SIGNAL")
    active={p["pattern_id"]:p for p in entries if p["status"] in ALLOWED_STATUS and p["family"]!="amount_selection"}
    require(set(policy["active_adapters"])==set(active),"GUIDANCE_ACTIVE_COVERAGE")
    for id,adapter in policy["active_adapters"].items():
        p=active[id]
        require(adapter["version"]==p["version"],"GUIDANCE_ADAPTER_VERSION")
        require(bool(adapter["decision_fields"]),"GUIDANCE_EMPTY_ADAPTER")
        require(len({d["id"] for d in adapter["decision_fields"]})==len(adapter["decision_fields"]),"GUIDANCE_DUPLICATE_FIELD")
        for d in adapter["decision_fields"]:
            rules=[r for r in p["visual"]["styles"] if r["selector"]==d["selector"]]
            require(len(rules)==1 and d["property"] in GUIDANCE_SAFE_FIELDS and
                    rules[0]["properties"].get(d["property"])==d["baseline"],"GUIDANCE_ADAPTER_DRIFT")
            require(d["level"] in ("preference","delegated"),"GUIDANCE_FIELD_LEVEL")
            lo,hi=d["technical_bounds"]
            a,b=d["preferred"]
            require(lo<=a<=b<=hi and lo<=d["pilot_value"]<=hi,"GUIDANCE_FIELD_BOUNDS")


def guidance_inventory(catalog):
    policy=catalog["design_guidance"]
    validate_guidance(policy,catalog["patterns"])
    return [{"pattern_id":p["pattern_id"],"family":p["family"],
             "version":p["version"],"status":p["status"],
             "guidance":deepcopy(policy["family_signals"][p["family"]]),
             "activation":"PILOT_ADAPTER" if p["pattern_id"] in policy["active_adapters"] or p["pattern_id"]=="SEL-01" else "SIGNALS_ONLY_NOT_RENDERABLE"}
            for p in catalog["patterns"]]


def resolve_style_guidance(plan,catalog,context,overrides=None):
    """Resolve only declared compatible style fields. Pending patterns remain blocked.
    Called by isolated pilot; neither catalog nor baseline plan can be mutated.
    """
    policy=catalog["design_guidance"]
    validate_guidance(policy,catalog["patterns"])
    require(plan["component_catalog"]["catalog_sha256"]==digest(catalog),"GUIDANCE_CATALOG_BINDING")
    require(isinstance(context,list) and all(isinstance(x,str) for x in context),"GUIDANCE_CONTEXT_INVALID")
    overrides={} if overrides is None else overrides
    require(isinstance(overrides,dict),"GUIDANCE_OVERRIDE_INVALID")
    slots=plan["component_catalog"]["slots"]
    require(set(overrides)<={s["slot"] for s in slots if s["pattern"]["family"]!="amount_selection"},"GUIDANCE_PROTECTED_SLOT")
    facts=set(context)
    result=deepcopy(plan)
    records=[]
    for s,component in zip(result["component_catalog"]["slots"],result["components"]):
        p=s["pattern"]
        require(digest(p)==s["pattern_sha256"]==component["pattern_sha256"],"GUIDANCE_PATTERN_HASH")
        require(p["status"] in ALLOWED_STATUS,"GUIDANCE_UNHOMOLOGATED_PATTERN")
        original=s["pattern_sha256"]
        if p["family"]=="amount_selection":
            continue
        adapter=policy["active_adapters"][p["pattern_id"]]
        eligible=set(adapter["context_all"])<=facts and not set(adapter["context_none"])&facts
        proposed=overrides.get(s["slot"],{})
        fields={d["id"]:d for d in adapter["decision_fields"]}
        require(isinstance(proposed,dict) and set(proposed)<=set(fields),"GUIDANCE_PROTECTED_FIELD")
        require(eligible or not proposed,"GUIDANCE_CONTEXT_MISMATCH")
        decisions=[]
        for id,d in fields.items():
            if not eligible:
                continue
            change=proposed.get(id,{"value":d["pilot_value"],"reason":""})
            require(isinstance(change,dict) and set(change)=={"value","reason"},"GUIDANCE_OVERRIDE_INVALID")
            value,reason=change["value"],change["reason"]
            lo,hi=d["technical_bounds"]
            require(type(value) in (int,float) and lo<=value<=hi,"GUIDANCE_TECHNICAL_BOUND")
            outside=d["level"]=="preference" and not d["preferred"][0]<=value<=d["preferred"][1]
            require(not outside or isinstance(reason,str) and reason.strip(),"GUIDANCE_DEVIATION_REASON")
            rule=next(r for r in p["visual"]["styles"] if r["selector"]==d["selector"])
            require(rule["properties"][d["property"]]==d["baseline"],"GUIDANCE_ADAPTER_DRIFT")
            rule["properties"][d["property"]]=value
            decisions.append({"field":id,"level":d["level"],"baseline":d["baseline"],"value":value,
                              "deviation":outside,"reason":reason})
        s["pattern_sha256"]=component["pattern_sha256"]=digest(p)
        records.append({"slot":s["slot"],"pattern_id":p["pattern_id"],"baseline_sha256":original,
                        "resolved_sha256":digest(p),"matched_context":eligible,"decisions":decisions,
                        "signals":deepcopy(policy["family_signals"][p["family"]])})
    result["transversal_guidance_evidence"]={"scope":"ISOLATED_TEST_ONLY","policy_sha256":digest(policy),
                                            "context":sorted(facts),"slots":records}
    return result


def select_pattern(entries,family,context,allowed_status=ALLOWED_STATUS):
    """Reject incompatible candidates, then rank by declared matching preferences.
    Equal rank is an explicit ambiguity, not list-order preference.
    """
    validate_entries(entries)
    require(isinstance(context,dict) and isinstance(context.get("business"),str),"CREATIVE_CATALOG_CONTEXT")
    facts=set(context.get("facts",[]))
    candidates,eligible=[],[]
    for p in entries:
        if p["family"]!=family:
            continue
        a=p["applicability"]
        reasons=[]
        if p["business"]!=context["business"]:
            reasons.append("FAMILY_OR_IDENTITY_MISMATCH")
        if p["status"] not in allowed_status:
            reasons.append("REFERENCE_NOT_APPROVED")
        if "slots" in a and context.get("slot") not in a["slots"]:
            reasons.append("SLOT_MISMATCH")
        if "device" in a and context.get("device")!=a["device"]:
            reasons.append("DEVICE_MISMATCH")
        if not set(a.get("required_copy_keys",[]))<=set(context.get("copy_keys",[])):
            reasons.append("REQUIRED_COPY_MISSING")
        if "min_options" in a and not a["min_options"]<=context.get("option_count",0)<=a["max_options"]:
            reasons.append("OPTION_COUNT_MISMATCH")
        if "columns" in a and a["columns"]!=context.get("option_count"):
            reasons.append("COLUMN_COUNT_MISMATCH")
        if ("max_descriptor_chars" in a and context.get("descriptor_chars",10**6)>a["max_descriptor_chars"]) or (
                "max_amount_chars" in a and context.get("amount_chars",10**6)>a["max_amount_chars"]):
            reasons.append("TEXT_CAPACITY_MISMATCH")
        if a.get("exclusive") and "exclusive" not in facts or a.get("compact") and "compact" not in facts:
            reasons.append("CONTEXT_MISMATCH")
        if a.get("requires_recommended") and "recommended" not in facts:
            reasons.append("RECOMMENDATION_REQUIRED")
        matched=sorted(set(a.get("preferred_when",[]))&facts)
        candidates.append({"pattern_id":p["pattern_id"],"version":p["version"],"eligible":not reasons,
                           "reasons":reasons or ["COMPATIBLE_ATTRIBUTES","ELIGIBLE_PROVENANCE"],"matched_preferences":matched})
        if not reasons:
            eligible.append((len(matched),p))
    require(bool(eligible),"PRODUCTION_PATTERN_NONE_OR_AMBIGUOUS")
    best=max(score for score,_ in eligible)
    winners=[p for score,p in eligible if score==best]
    require(len(winners)==1,"PRODUCTION_PATTERN_NONE_OR_AMBIGUOUS")
    chosen=deepcopy(winners[0])
    return {"pattern":chosen,"pattern_sha256":digest(chosen),"candidates":candidates}


def recommend_slots(spec,contract,selection=None,catalog=None):
    catalog=deepcopy(catalog) if catalog is not None else load_catalog()
    profile=catalog["profiles"].get(spec["layout"])
    require(isinstance(profile,dict),"CREATIVE_CATALOG_PROFILE_UNKNOWN")
    require(isinstance(profile.get("slots"),list) and isinstance(profile.get("variants"),list),"CREATIVE_CATALOG_PROFILE_INVALID")
    resolved=[]
    seen=set()
    for slot,family in profile["slots"]:
        require(slot not in seen,"CREATIVE_CATALOG_DUPLICATE_SLOT")
        seen.add(slot)
        if family=="amount_selection":
            require(isinstance(selection,dict) and selection["pattern"]["family"]==family,"CREATIVE_CATALOG_SELECTION_MISSING")
            result=deepcopy(selection)
        else:
            result=select_pattern(catalog["patterns"],family,{"business":spec["business"],"slot":slot,
                "device":contract["device"]["model"],"copy_keys":list(spec["copy"]),"facts":["compact"]})
        resolved.append({"slot":slot,**result})
    return {"catalog_sha256":digest(catalog),"slots":resolved,"variants":profile["variants"]}


# Allow-listed semantic style properties. No arbitrary CSS, HTML or executable
# values are accepted from catalog entries.
PX={"height":"height","width":"width","min_height":"min-height","min_width":"min-width","max_width":"max-width",
    "radius":"border-radius","padding_x":("padding-left","padding-right"),"padding_y":("padding-top","padding-bottom"),
    "padding_bottom":"padding-bottom","gap":"gap","margin_top":"margin-top","margin_bottom":"margin-bottom",
    "bottom":"bottom","font_size":"font-size","letter_spacing":"letter-spacing","line_height":"line-height",
    "radius_top":("border-top-left-radius","border-top-right-radius"),"border":"border-width"}
ROLE={"background":"background-color","color":"color","border_color":"border-color","stroke":"stroke"}
ENUM={"border_style":("border-style",{"none","solid"}),"border_top_style":("border-top-style",{"none","solid"}),
      "justify_content":("justify-content",{"center","space-between","space-around"})}


def _number(v,lo=-100,hi=1000):
    require(type(v) in (float,int) and lo<=v<=hi,"CREATIVE_CATALOG_STYLE_NUMBER")
    return str(v)


def _hex(v):
    require(isinstance(v,str) and re.fullmatch(r"#[0-9a-fA-F]{6}",v) is not None,"CREATIVE_CATALOG_STYLE_COLOR")
    return v


def translate(properties,theme):
    require(isinstance(properties,dict) and bool(properties),"CREATIVE_CATALOG_STYLE_PROPERTIES")
    css={}
    for key,value in properties.items():
        if key.endswith("_px") and key[:-3] in PX:
            names=PX[key[:-3]]
            for name in names if isinstance(names,tuple) else (names,):
                css[name]=_number(value)+"px"
        elif key.endswith("_role") and key[:-5] in ROLE:
            require(isinstance(value,str) and value in theme,"CREATIVE_CATALOG_STYLE_ROLE")
            css[ROLE[key[:-5]]]=_hex(theme[value])
        elif key.endswith("_hex") and key[:-4] in ROLE:
            css[ROLE[key[:-4]]]=_hex(value)
        elif key in ("font_weight","line_height","stroke_width"):
            css[key.replace("_","-")]=_number(value,0,900)
        elif key in ENUM:
            name,allowed=ENUM[key]
            require(isinstance(value,str) and value in allowed,"CREATIVE_CATALOG_STYLE_ENUM")
            css[name]=value
        elif key=="shadow":
            if value=="none":
                css["box-shadow"]="none"
            else:
                require(isinstance(value,dict),"CREATIVE_CATALOG_STYLE_SHADOW")
                role=value.get("color_role")
                require(isinstance(role,str) and role in theme,"CREATIVE_CATALOG_STYLE_ROLE")
                c=_hex(theme[role])
                rgb=",".join(str(int(c[i:i+2],16)) for i in (1,3,5))
                css["box-shadow"]=" ".join(_number(value[k],-40,60)+"px" for k in ("x_px","y_px","blur_px"))+" rgba("+rgb+","+_number(value["opacity"],0,.3)+")"
        else:
            raise ValueError("CREATIVE_CATALOG_STYLE_UNKNOWN:"+key)
    return css


def style_operations(slot_plan,copy,theme):
    """Materialize a safe style program from the selected, hash-bound JSON only."""
    ops=[]
    for record in slot_plan["slots"]:
        p=record["pattern"]
        require(digest(p)==record["pattern_sha256"],"CREATIVE_CATALOG_PATTERN_HASH")
        if p["family"]=="amount_selection":
            # Already consumed by canonical b_pattern_options.
            continue
        visual=p["visual"]
        require(visual.get("definition_status")=="STRUCTURED_EFFECTIVE_BASELINE","CREATIVE_CATALOG_VISUAL_NOT_STRUCTURED")
        binds=[]
        for b in visual.get("bindings",[]):
            role=b["role"]
            require(isinstance(role,str) and re.fullmatch(r"[a-z0-9-]+",role),"CREATIVE_CATALOG_BINDING_ROLE")
            if "copy_key" in b:
                require(b["copy_key"] in copy,"CREATIVE_CATALOG_BINDING_COPY")
                binds.append({"role":role,"literal":copy[b["copy_key"]],"ancestor_levels":b.get("ancestor_levels",0)})
            else:
                binds.append({"role":role,"selector":b["selector"],"ancestor_levels":0})
        rules=[]
        for rule in visual["styles"]:
            require(isinstance(rule["selector"],str) and bool(rule["selector"]),"CREATIVE_CATALOG_STYLE_SELECTOR")
            n=rule.get("expected_count",1)
            require(type(n) is int and n>0,"CREATIVE_CATALOG_STYLE_COUNT")
            rules.append({"selector":rule["selector"],"count":n,"css":translate(rule["properties"],theme)})
        ops.append({"slot":record["slot"],"pattern_id":p["pattern_id"],"bindings":binds,"rules":rules})
    return ops


APPLY_STYLES_JS="""ops=>{
  const evidence=[];
  for(const op of ops){
    for(const b of op.bindings){
      const literal=Object.prototype.hasOwnProperty.call(b,'literal');
      const matches=literal?[...document.querySelectorAll('[data-literal]')].filter(e=>e.dataset.literal===b.literal):[...document.querySelectorAll(b.selector)];
      if(matches.length!==1)throw Error('CATALOG_BINDING_CARDINALITY:'+op.slot+':'+b.role+':'+matches.length);
      let e=matches[0];
      for(let i=0;i<b.ancestor_levels;i++)e=e.parentElement;
      if(!e)throw Error('CATALOG_BINDING_ANCESTOR:'+op.slot);
      e.setAttribute(literal&&!b.ancestor_levels?'data-literal-role':'data-pattern-role',b.role);
    }
    let count=0;
    for(const rule of op.rules){
      const els=[...document.querySelectorAll(rule.selector)];
      if(els.length!==rule.count)throw Error('CATALOG_STYLE_CARDINALITY:'+op.slot+':'+rule.selector+':'+els.length);
      for(const e of els){
        for(const [key,value] of Object.entries(rule.css)){
          e.style.setProperty(key,value);
          if(!e.style.getPropertyValue(key))throw Error('CATALOG_STYLE_NOT_APPLIED:'+op.slot+':'+key);
          count++;
        }
      }
    }
    evidence.push({slot:op.slot,pattern_id:op.pattern_id,properties_applied:count});
  }
  return evidence;
}"""
