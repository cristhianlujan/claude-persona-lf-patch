"""Opt-in SALY V4 contract; legacy V3 is not modified.
Contract validation only; this module does not attest runtime or image QA.
"""
from copy import deepcopy
import re
import hashlib
import json

VERSION = "SALY_CREATIVE_CONTRACT_V4"
ENGINES = {"PRODUCTION": "DETERMINISTIC_RECIPE", "EXPLORE": "GPT_COMPOSITION"}
LOGO_SHA = "5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995"

def require(ok, code):
    if not ok:
        raise ValueError(code)

def nonblank(value):
    return isinstance(value, str) and bool(value.strip())


def text_list(value):
    return isinstance(value, list) and bool(value) and all(nonblank(item) for item in value)


def canonical(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode("utf-8")

def seal(contract):
    require(isinstance(contract, dict), "CONTRACT_INVALID")
    require("spec_sha256" not in contract, "CONTRACT_ALREADY_SEALED")
    require(contract.get("schema_version") == VERSION, "CONTRACT_VERSION_INVALID")
    mode = contract.get("mode")
    require(isinstance(mode, str) and mode in ENGINES, "MODE_REQUIRED")
    require(contract.get("engine") == ENGINES[mode], "ENGINE_MODE_MISMATCH")
    require(isinstance(contract.get("engine_version"), str) and bool(contract["engine_version"].strip()), "ENGINE_VERSION_REQUIRED")
    require(contract.get("project_id") == 2 and contract.get("business") == "SALY-001", "PROJECT_MISMATCH")
    for k in ("order_id", "item_id"):
        require(type(contract.get(k)) is int and contract[k] > 0, "ORDER_ID_INVALID")
    require(contract.get("logo_asset_id") == 9 and contract.get("logo_sha256") == LOGO_SHA, "IDENTITY_MISMATCH")
    require(contract.get("cta_bg") == "#008200" and contract.get("cta_fg") == "#FFFFFF", "IDENTITY_MISMATCH")
    require(isinstance(contract.get("tokens"), dict) and bool(contract["tokens"]), "TOKENS_REQUIRED")
    tokens = contract["tokens"]
    require(all(nonblank(key) and isinstance(value, str) and re.fullmatch(r"#[0-9A-Fa-f]{6}", value)
                for key, value in tokens.items()), "TOKEN_COLOR_INVALID")
    required_colors = {"color.action.primary.bg": contract["cta_bg"],
                       "semantic.color.action.primary.text": contract["cta_fg"],
                       "color.brand.primary": "#00C853"}
    require(all(tokens.get(key) == value for key, value in required_colors.items()), "TOKEN_IDENTITY_MISMATCH")
    d = contract.get("device")
    require(isinstance(d, dict) and d.get("model") == "iPhone 16 Pro" and (d.get("width"),d.get("height"),d.get("scale")) == (1206,2622,3) and d.get("frame") == "SCREEN_ONLY", "DEVICE_MISMATCH")
    require(all(type(d[key]) is int for key in ("width", "height", "scale")), "DEVICE_MISMATCH")
    require((d.get("logical_width"), d.get("logical_height")) == (402, 874)
            and all(type(d[key]) is int for key in ("logical_width", "logical_height")), "DEVICE_MISMATCH")
    copy = contract.get("required_copy")
    require(isinstance(copy, list) and bool(copy) and all(isinstance(x,str) and x.strip() for x in copy), "COPY_REQUIRED")
    require(isinstance(contract.get("functional_state"), dict) and bool(contract["functional_state"]), "STATE_REQUIRED")
    require(isinstance(contract.get("objective"),str) and bool(contract["objective"].strip()), "OBJECTIVE_REQUIRED")
    require(text_list(contract.get("restrictions")), "RESTRICTIONS_REQUIRED")
    if mode == "PRODUCTION":
        require(isinstance(contract.get("recipe"),str) and bool(contract["recipe"].strip()), "RECIPE_REQUIRED")
    else:
        require("recipe" not in contract, "EXPLORE_RECIPE_FORBIDDEN")
        require(text_list(contract.get("reference_patterns")), "REFERENCES_REQUIRED")
    return {**deepcopy(contract), "spec_sha256":hashlib.sha256(canonical(contract)).hexdigest()}

def verify(sealed):
    require(isinstance(sealed,dict), "CONTRACT_INVALID")
    raw = {k:v for k,v in sealed.items() if k != "spec_sha256"}
    require(seal(raw)["spec_sha256"] == sealed.get("spec_sha256"), "SPEC_SHA_MISMATCH")
    return deepcopy(raw)

def verify_route(sealed, actual_engine, actual_version):
    raw = verify(sealed)
    require(raw["engine"] == actual_engine and raw["engine_version"] == actual_version, "ENGINE_MODE_MISMATCH")
    return raw
