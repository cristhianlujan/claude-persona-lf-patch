"""P5 candidate read-only resolver. Caller supplies an authorized DB-API connection.
No production fallback; no implicit activation; no credential or network setup.
A resolution is not a generation receipt or authorization to render.
"""
import json
import re

def resolve(conn, *, mode, channel, audience, device, target, version_id=None, context_id=None):
    with conn.cursor() as cur:
        if mode in ("PRODUCTION", "ACTIVE"):
            if version_id is not None or context_id is not None:
                raise ValueError("PRODUCTION_EXPLICIT_CANDIDATE_FORBIDDEN")
            cur.execute("""SELECT v.id,v.manifest_json,v.manifest_sha256
                FROM visual.standard_activations a JOIN visual.standard_versions v
                ON v.id=a.standard_version_id AND v.brand_code=a.brand_code AND v.kind=a.kind
                WHERE a.brand_code='SALY' AND a.kind='BRAND' AND v.state='APPROVED'
                AND a.channel_code=%s AND a.audience_code=%s AND a.device_class=%s AND a.output_target=%s
                AND a.valid_from<=now() AND (a.valid_to IS NULL OR a.valid_to>now())
                AND v.manifest_sha256=encode(extensions.digest(v.manifest_json::text,'sha256'),'hex')""",
                (channel,audience,device,target))
        elif mode in ("EXPLORE", "CANDIDATE", "DRAFT"):
            if version_id is None or context_id is None:
                raise ValueError("EXPLICIT_CANDIDATE_AND_CONTEXT_REQUIRED")
            cur.execute("""SELECT v.id,v.manifest_json,v.manifest_sha256
                FROM visual.standard_versions v JOIN saly.creative_context_sets c ON c.id=%s
                JOIN saly.proyecto p ON p.id=c.project_id
                WHERE v.id=%s AND v.brand_code='SALY' AND v.kind='BRAND'
                AND v.state IN ('DRAFT','CANDIDATE') AND c.state='DRAFT' AND c.mode='EXPLORE'
                AND p.codigo='SALY-001'
                AND c.provenance::jsonb->>'standard_version_id'=v.id::text
                AND c.provenance::jsonb->>'manifest_sha256'=v.manifest_sha256
                AND v.manifest_sha256=encode(extensions.digest(v.manifest_json::text,'sha256'),'hex')
                AND (SELECT count(*) FROM saly.creative_context_tokens t WHERE t.context_set_id=c.id)=2
                AND (SELECT count(*) FROM saly.creative_context_tokens t JOIN saly.identity_versions iv ON iv.id=t.identity_version_id JOIN saly.identity_elements e ON e.id=iv.element_id
                    WHERE t.context_set_id=c.id AND t.role='OFFICIAL' AND e.project_id=c.project_id AND iv.approval_status='APPROVED'
                    AND t.value_sha256=encode(extensions.digest(iv.value_json::text,'sha256'),'hex')
                    AND EXISTS (SELECT 1 FROM saly.v_identity_current ec WHERE ec.version_id=iv.id AND ec.project_code='SALY-001' AND ec.channel_code='GLOBAL' AND ec.audience_code='ALL')
                    AND ((e.code='color.brand.primary' AND iv.value_json->>'value'='#00C853') OR (e.code='color.action.primary.bg' AND iv.value_json->>'value'='#008200')))=2""",
                (context_id,version_id))
        else:
            raise ValueError("UNKNOWN_MODE")
        rows=cur.fetchall()
    if len(rows)!=1:
        raise ValueError("MANIFEST_MISSING_OR_AMBIGUOUS")
    vid,manifest,digest=rows[0]
    if isinstance(manifest,str): manifest=json.loads(manifest)
    if manifest["color"]["ecosystem"]["saly_rewards"]["surface"]["$value"]["hex"]!="#FDF6E2":
        raise ValueError("REWARDS_SURFACE_MISMATCH")
    gov=manifest["$extensions"]["saly.governance"]
    if gov["dark_surface_max"]!=0 or gov["composition_target"]!={"light":0.8,"ink":0.15,"focal":0.05,"focal_max":0.1}:
        raise ValueError("P5_GOVERNANCE_MISMATCH")
    if manifest["color"]["core"]["anchor"]["$value"]["hex"]!="#00C853" or manifest["color"]["core"]["cta"]["$value"]["hex"]!="#008200":
        raise ValueError("P5_ANCHOR_MISMATCH")
    selected = composition(manifest)
    operational_ui(manifest)
    advertising = advertising_direction(manifest)
    if advertising is not None and channel != advertising["channel"]:
        raise ValueError("SALY_ADVERTISING_CHANNEL_MISMATCH")
    if selected is not None and mode in ("PRODUCTION", "ACTIVE"):
        raise ValueError("SALY_COMPOSITION_CANDIDATE_ONLY")
    return {"standard_version_id":vid,"manifest_sha256":digest,"manifest":manifest,"mode":"EXPLORE" if mode in ("EXPLORE","CANDIDATE","DRAFT") else "ACTIVE","context_id":context_id,"channel":channel,"effect_authority":False}

# Receipt construction is declarative; an authorized writer must persist it after actual generation.
def receipt_binding(resolution):
    return {"brand_code":"SALY","mode":"EXPLORE" if resolution["mode"]=="EXPLORE" else "OFFICIAL",
            "version_refs":[{"standard_version_id":resolution["standard_version_id"],"manifest_sha256":resolution["manifest_sha256"],"context_id":resolution["context_id"]}],
            "state":"CANDIDATE","qa_status":"NOT_RUN"}

def palette(resolution, *, advertising=False):
    import re
    paths={"white":"core.canvas","tech":"core.surface","line":"core.border","ink":"core.ink","secondary":"core.secondary","brand":"core.anchor","cta":"core.cta","coral":"campaign.coral_humano","lime":"campaign.lima_electrico","rewards_bg":"ecosystem.saly_rewards.surface","rewards_fg":"ecosystem.saly_rewards.icon","benefits_bg":"ecosystem.beneficios.surface","benefits_fg":"ecosystem.beneficios.icon","plus_bg":"ecosystem.saly_plus.surface","plus_fg":"ecosystem.saly_plus.icon"}
    if advertising:
        direction = advertising_direction(resolution["manifest"])
        if direction is None:
            raise ValueError("SALY_ADVERTISING_DIRECTION_REQUIRED")
        paths = direction["palette_roles"]
    result={}
    for key,path in paths.items():
        node=resolution["manifest"]["color"]
        for part in path.split("."):
            node=node[part]
        v=node["$value"]
        if node["$type"]!="color" or v["colorSpace"]!="srgb" or not re.fullmatch(r"#[0-9A-Fa-f]{6}",v["hex"]):
            raise ValueError("P5_INVALID_COLOR:"+path)
        if v.get("alpha",1)!=1 or len(v["components"])!=3 or any(abs(float(x)-int(v["hex"][i:i+2],16)/255)>0.000001 for x,i in zip(v["components"],(1,3,5))):
            raise ValueError("P5_INVALID_COMPONENTS:"+path)
        result[key]=v["hex"].upper()
    return result

def render_binding(resolution):
    return {k:resolution[k] for k in ("standard_version_id","manifest_sha256","context_id","mode","channel")}


# A composition extension is candidate-only and consumed by the existing resolver.
def composition(manifest):
    extensions = manifest["$extensions"]
    if "saly.composition" not in extensions:
        return None
    value = extensions["saly.composition"]
    expected = {"MOBILE": ("FROZEN_BASELINE", "FROZEN_MOBILE_GREETING_ONLY", [390,844]),
                "WEB_B2B": ("02_bento", "NO_LARGE_ARC", [1440,900]),
                "SLIDE": ("03_lineal", "NO_LARGE_ARC", [1600,900]),
                "SOCIAL": ("01_editorial", "NO_LARGE_ARC", [1080,1350])}
    if not isinstance(value,dict) or set(value) != {"schema","version","parent","scope","effect_authority","recipes"} or value["schema"] != "saly.channel_composition.v1" or value["version"] != "0.4.7" or value["parent"] != "0.4.6" or value["scope"] != "CANDIDATE_NON_EFFECT" or value["effect_authority"] is not False:
        raise ValueError("SALY_COMPOSITION_SCOPE_INVALID")
    if value["recipes"] != {k:{"variant":v[0],"arc_policy":v[1],"dimensions":v[2]} for k,v in expected.items()}:
        raise ValueError("SALY_COMPOSITION_RECIPE_INVALID")
    return value


def operational_ui(manifest):
    """Validate candidate-only successor, keeping legacy recipes byte-identical."""
    value = manifest["$extensions"].get("saly.operational_ui")
    if value is None:
        return None
    if composition(manifest) is None:
        raise ValueError("SALY_UI_PARENT_REQUIRED")
    expected = {"schema":"saly.operational_ui.v1", "version":"0.4.8", "parent":"0.4.7",
                "scope":"CANDIDATE_NON_EFFECT", "effect_authority":False,
                "responsive_channels":["MOBILE","WEB_B2B"], "fixed_artboards":["SLIDE","SOCIAL"],
                "min_width_css_px":320,"font_weight_max":700,"card_radius_px":14,
                "focus_ring_px":3,"min_target_px":44,"navigation":"LOCAL_DEMO_ONLY"}
    if not isinstance(value,dict) or value != expected or value.get("effect_authority") is not False:
        raise ValueError("SALY_UI_CONTRACT_INVALID")
    if sorted(x["$value"] for x in manifest["font"]["weight"].values()) != [400,500,600,700] or manifest["radius"]["14"]["$value"] != {"value":14,"unit":"px"}:
        raise ValueError("SALY_UI_TOKEN_DRIFT")
    return value


def advertising_direction(manifest):
    """Read the opt-in advertising candidate, preserving the existing UI identity."""
    value = manifest["$extensions"].get("saly.advertising")
    if value is None:
        return None
    if operational_ui(manifest) is None:
        raise ValueError("SALY_ADVERTISING_PARENT_REQUIRED")
    expected_fields = {"schema", "version", "parent", "scope", "effect_authority",
                       "channel", "direction", "palette_roles", "backdrop_roles", "cta_accent_roles"}
    if (not isinstance(value, dict) or set(value) != expected_fields
            or value["schema"] != "saly.advertising_direction.v1"
            or not isinstance(value["version"], str) or not isinstance(value["parent"], str)
            or not re.fullmatch(r"[0-9]{1,6}[.][0-9]{1,6}[.][0-9]{1,6}", value["version"])
            or not re.fullmatch(r"[0-9]{1,6}[.][0-9]{1,6}[.][0-9]{1,6}", value["parent"])
            or tuple(map(int, value["version"].split("."))) <= tuple(map(int, value["parent"].split(".")))
            or value["scope"] != "CANDIDATE_NON_EFFECT" or value["effect_authority"] is not False
            or value["channel"] != "SOCIAL"):
        raise ValueError("SALY_ADVERTISING_SCOPE_INVALID")
    direction = value["direction"]
    if (not isinstance(direction, dict) or set(direction) !=
            {"code", "version", "state", "composition", "photography", "color", "cta", "freedom"}
            or not isinstance(direction["code"], str) or not direction["code"].strip()
            or type(direction["version"]) is not int or direction["version"] < 1
            or direction["state"] != "CANDIDATE"
            or any(not isinstance(direction[k], str) or not direction[k].strip()
                   for k in ("composition", "photography", "color", "cta", "freedom"))):
        raise ValueError("SALY_ADVERTISING_DIRECTION_INVALID")
    expected = {"white":"core.canvas","tech":"core.surface","line":"core.border","ink":"core.ink","secondary":"core.secondary","brand":"core.anchor","cta":"core.cta","on_cta":"core.on_cta","lime":"campaign.lima_electrico","rewards_bg":"ecosystem.saly_rewards.surface","rewards_fg":"ecosystem.saly_rewards.icon","rewards_border":"ecosystem.saly_rewards.border","benefits_bg":"ecosystem.beneficios.surface","benefits_fg":"ecosystem.beneficios.icon","plus_bg":"ecosystem.saly_plus.surface","plus_fg":"ecosystem.saly_plus.icon","info_bg":"ecosystem.info.surface","info_fg":"ecosystem.info.icon"}
    if value["palette_roles"] != expected or value["cta_accent_roles"] != ["lime", "ink"]:
        raise ValueError("SALY_ADVERTISING_PALETTE_ROLES")
    if (not isinstance(value["backdrop_roles"], list) or not value["backdrop_roles"]
            or not set(value["backdrop_roles"]) <= set(expected)
            or len(set(value["backdrop_roles"])) != len(value["backdrop_roles"])):
        raise ValueError("SALY_ADVERTISING_BACKDROP_ROLES")
    return value
