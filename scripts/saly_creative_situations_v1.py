"""SALY P5 candidate: ideas that start from a validated situation, not from a metaphor.

Opt-in module, not wired into the chain yet. It gives the strategist and the art
director (Fase A) a bank of situations validated by the owner, and checks their
answers with code:

- Strategy must pick one situation of the bank and say the moment, what the person
  does today and what they feel.
- Fase A writes many short titles first, each tied to a situation, and only then
  develops two territories from two different situations (research on LLM idea
  fixation: Deng, Brucks and Toubia; Meincke, Mollick and Terwiesch).
- A territory whose idea is a metaphor, whose focus is a category cliché, or that
  suggests paying debts or planned expenses is rejected.

No model call, no database, no effect authority.
"""
import json
import re
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BANK_PATH = "sandbox_runs/saly_v04_final/saly_p5_situation_bank_v1.json"
LEVELS = {"SITUACION_CONCRETA": 1, "SITUACION_TRANSVERSAL": 2, "METAFORA_OBJETO": 3, "METAFORA_ABSTRACTA": 4}
ALLOWED_IDEA_LEVELS = ("SITUACION_CONCRETA", "SITUACION_TRANSVERSAL")
# Added to the existing territory fields; focal_element, concept and narrative already exist.
SITUATION_TERRITORY_FIELDS = ("from_title", "situation_id", "level", "moment_shown", "person_visible")
MIN_TITLES = 8
MAX_TITLE_WORDS = 10
MIN_TITLE_SITUATIONS = 3

STRATEGY_SITUATION = """Antes de definir qué comunicar, elige UNA situación del banco de situaciones validado (situation_bank). No inventes situaciones fuera del banco.
Devuelve situation_id, moment (qué acaba de pasarle a la persona, en una frase concreta), worker_today (qué hace hoy para resolverlo) y feeling (qué siente en ese momento).
La idea central nace de esa situación: el imprevisto del momento, que pasa de la noche a la mañana, es un monto chico y hay que resolverlo ya.
Respeta el principio del producto: el adelanto es la billetera de emergencia para imprevistos no planificados. Nunca sugieras usarlo para cuotas, deudas, otro préstamo ni gastos planificados."""

EXPLORATION_SITUATION = """Primero escribe title_pool: al menos 8 títulos cortos (máximo 10 palabras), cada uno con el situation_id del banco del que nace. Usa al menos 3 situaciones distintas y haz que los títulos sean realmente distintos entre sí. No desarrolles todavía.
Después desarrolla exactamente dos territorios a partir de dos títulos del pool, de dos situaciones distintas. Cada territorio declara from_title, situation_id, level, moment_shown (qué se ve que acaba de pasar) y person_visible.
La idea es la situación, no una metáfora: level debe ser SITUACION_CONCRETA (situación de tipo MOMENTO) o SITUACION_TRANSVERSAL (situación transversal). Una metáfora solo puede ser un recurso de ejecución dentro de una situación, nunca la idea.
El foco visual no puede ser una imagen obvia de la categoría (category_cliches). Una SITUACION_CONCRETA muestra a la persona en su momento.
Respeta el principio del producto: nunca cuotas, deudas, otro préstamo ni gastos planificados."""


def _norm(text):
    text = unicodedata.normalize("NFKD", str(text).casefold())
    return "".join(c for c in text if not unicodedata.combining(c))


def _words(text):
    return re.findall(r"\w+", _norm(text))


def _near_same(a, b, threshold=0.6):
    aa, bb = set(_words(a)), set(_words(b))
    return bool(aa and bb) and len(aa & bb) / len(aa | bb) >= threshold


def _note(x):
    return isinstance(x, str) and 8 <= len(x.strip()) <= 600


def _require(cond, code):
    if not cond:
        raise ValueError(code)


def load_bank():
    bank = json.loads((ROOT / BANK_PATH).read_text(encoding="utf-8"))
    _require(bank["schema"] == "SALY_P5_SITUATION_BANK_V1" and bank["effect_authority"] is False, "SIT_BANK_SCHEMA")
    ids = [s["id"] for s in bank["situations"]]
    _require(len(ids) == len(set(ids)) and all(s["kind"] in ("MOMENTO", "TRANSVERSAL") for s in bank["situations"]),
             "SIT_BANK_IDS")
    for row in bank["category_cliches"] + bank["brand_guard"]:
        re.compile(row["pattern"])
    return bank


def _by_id(bank):
    return {s["id"]: s for s in bank["situations"]}


def cliche_hits(text, bank):
    t = _norm(text)
    return [c["id"] for c in bank["category_cliches"] if re.search(c["pattern"], t)]


def brand_hits(text, bank):
    t = _norm(text)
    return [g["id"] for g in bank["brand_guard"] if re.search(g["pattern"], t)]


def accept_strategy_situation(response, bank):
    """Check the strategy's chosen situation; return the situation row."""
    for key in ("situation_id", "moment", "worker_today", "feeling"):
        _require(key in response, "SIT_STRATEGY_FIELDS:" + key)
    sit = _by_id(bank).get(response["situation_id"])
    _require(sit is not None, "SIT_STRATEGY_NOT_IN_BANK")
    _require(all(_note(response[k]) for k in ("moment", "worker_today", "feeling")), "SIT_STRATEGY_EMPTY")
    text = " ".join(str(response.get(k, "")) for k in ("central_idea", "audience_hypothesis", "moment", "worker_today"))
    hits = brand_hits(text, bank)
    _require(not hits, "SIT_BRAND_PRINCIPLE:" + ",".join(hits))
    return sit


def accept_exploration_situations(response, bank):
    """Check the title pool and the two territories; return a short receipt."""
    by_id = _by_id(bank)
    pool = response.get("title_pool")
    _require(isinstance(pool, list) and len(pool) >= MIN_TITLES, "SIT_TITLE_POOL_SIZE")
    for row in pool:
        _require(isinstance(row, dict) and set(row) == {"title", "situation_id"}
                 and isinstance(row["title"], str) and 1 <= len(_words(row["title"])) <= MAX_TITLE_WORDS
                 and row["situation_id"] in by_id, "SIT_TITLE_INVALID")
        hits = brand_hits(row["title"], bank)
        _require(not hits, "SIT_BRAND_PRINCIPLE:" + ",".join(hits))
    titles = [r["title"] for r in pool]
    _require(not any(_near_same(a, b) for i, a in enumerate(titles) for b in titles[i + 1:]), "SIT_TITLES_NOT_DISTINCT")
    _require(len({r["situation_id"] for r in pool}) >= MIN_TITLE_SITUATIONS, "SIT_TITLE_POOL_NARROW")
    ts = response.get("territories")
    _require(isinstance(ts, list) and len(ts) == 2, "SIT_TWO_TERRITORIES")
    levels = []
    for t in ts:
        for key in ("from_title", "situation_id", "level", "moment_shown", "person_visible", "focal_element", "concept"):
            _require(key in t, "SIT_TERRITORY_FIELDS:" + key)
        _require(t["from_title"] in titles, "SIT_TERRITORY_NOT_FROM_POOL")
        _require(next(r for r in pool if r["title"] == t["from_title"])["situation_id"] == t["situation_id"],
                 "SIT_TERRITORY_TITLE_SITUATION_DRIFT")
        _require(t["level"] in ALLOWED_IDEA_LEVELS, "SIT_IDEA_IS_METAPHOR")
        kind = by_id[t["situation_id"]]["kind"]
        _require((t["level"] == "SITUACION_CONCRETA") == (kind == "MOMENTO"), "SIT_LEVEL_KIND_MISMATCH")
        _require(_note(t["moment_shown"]), "SIT_MOMENT_EMPTY")
        _require(t["level"] != "SITUACION_CONCRETA" or t["person_visible"] is True, "SIT_CONCRETE_NEEDS_PERSON")
        hits = cliche_hits(t["focal_element"], bank)
        _require(not hits, "SIT_FOCAL_CLICHE:" + ",".join(hits))
        hits = brand_hits(" ".join(str(t.get(k, "")) for k in ("concept", "narrative", "moment_shown", "from_title")), bank)
        _require(not hits, "SIT_BRAND_PRINCIPLE:" + ",".join(hits))
        levels.append(LEVELS[t["level"]])
    _require(ts[0]["situation_id"] != ts[1]["situation_id"], "SIT_TERRITORIES_SAME_SITUATION")
    return {"situations": [t["situation_id"] for t in ts], "levels": levels,
            "pool_situations": sorted({r["situation_id"] for r in pool}), "titles": len(pool)}


def reference_level(concept, bank):
    """Level of an existing concept on the owner's scale, from what the code can check.

    A concept tied to a bank situation takes the level of its kind; otherwise it is a
    metaphor, with an object when its focus is a category cliché and abstract if not.
    """
    sid = concept.get("situation_id")
    if sid in _by_id(bank):
        return 1 if _by_id(bank)[sid]["kind"] == "MOMENTO" else 2
    return 3 if cliche_hits(concept.get("focal_element", ""), bank) else 4


def select_by_scale(territories, bank):
    """Selection tie-break by the owner's scale: the lowest level wins; ties keep order."""
    return min(territories, key=lambda t: reference_level(t, bank))
