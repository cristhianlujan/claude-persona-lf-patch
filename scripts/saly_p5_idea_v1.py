"""SALY P5 candidate: the idea comes before the words, and the words before the picture.

One stage between the situation and the copy. The strategist writes three or more ideas, each with
its own creative device, chooses one and tries five or more headlines for it. The copy starts from
the chosen headline, the strategy develops the chosen idea and the two art territories tell it with
two different devices. There is no closed list of devices.

The code checks what can be checked: real alternatives, born from this situation, not the ones of
the latest pieces. Whether an idea is good is judged by the roles, not here.

No model call, no database, no effect authority.
"""
import json
import re

from saly_creative_situations_v1 import _near_same, _note, _require, _stems, _words, accept_headline_from_situation, brand_hits

REQUEST = "SALY_P5_IDEA_REQUEST_V1"
RESPONSE = "SALY_P5_IDEA_RESPONSE_V1"
IDEA_FIELDS = ("name", "human_truth", "one_line", "device")
MIN_IDEAS, MAX_IDEAS = 3, 5
MIN_HEADLINES, MAX_HEADLINES = 5, 8
MIN_PATHS = 4           # different ways in, among the headlines
ONE_LINE_WORDS = 16
HEADLINE_WORDS = 10
RECENT_PIECES = 5
DEVICE = re.compile(r"Recurso: ([^.:;\n]{4,60})\.\s+\S")

IDEA = """La situación ya está elegida (situation). Antes de escribir los textos, encuentra la idea: qué se cuenta de ese momento para que la persona se reconozca, sonría o se detenga. El dato del producto no es una idea.
En ideas escribe de 3 a 5 ideas realmente distintas. Cada una lleva name, human_truth (algo cierto y concreto de esa persona en ese momento, que ella misma diría), one_line (la idea completa en una frase de máximo 16 palabras) y device (el recurso creativo con el que se cuenta).
El recurso lo eliges tú y no hay lista cerrada. Algunos conocidos, solo como orientación: contraste, antes y después, exageración, inversión de lo esperado, personificar un objeto, analogía, humor de situación, demostración, juego de palabras, detalle mínimo, voz de otra persona. Ninguna idea repite el recurso de otra.
Prueba cada idea: si cambias el gas por un taxi y la frase sigue igual, no es una idea de este momento. Si otra billetera podría firmarla sin cambiar nada, busca más.
En chosen pon el nombre de la elegida; en why, qué logra que las otras no; en discarded, por cada descartada, qué le falta.
Después, solo para la idea elegida, escribe en headlines de 5 a 8 titulares de máximo 10 palabras. Cada uno lleva text y path (la entrada que prueba: lo que se ve, lo que alguien dice, una pregunta, una consecuencia, un giro u otra). Usa al menos cuatro entradas distintas. No son variaciones de la misma frase.
En headline pon el titular elegido, copiado tal cual, y en headline_why por qué se entiende y se recuerda mejor que los demás, leído una sola vez en un celular.
recent_ideas trae el titular y el recurso de las últimas piezas: no repitas esos titulares y cambia de recurso si puedes.
Respeta el principio del producto y las afirmaciones prohibidas de la ficha. No escribas todavía el apoyo, la acción ni la condición."""

GUIDANCE = "Busca primero lejos y recorta después: las dos primeras ideas suelen ser las que escribiría cualquiera. No elijas la más explicativa por ser segura; elige la que alguien le contaría a otro. Una idea ingeniosa que no se entiende de una vez tampoco sirve."

NOTES = {
    "COPY": "La idea y el titular ya fueron elegidos (idea). Usa ese titular tal cual: entero en headline, o partido entre headline y emphasis sin cambiar palabras. El apoyo, la acción y la condición completan la idea; no la explican otra vez.",
    "LANGUAGE_REVIEW": "El titular nace de una idea ya elegida (idea). Si confunde o promete de más, devuélvelo o corrígelo; no lo vuelvas una frase genérica solo por ser ingenioso.",
    "STRATEGY": "La idea ya fue elegida (idea). En alternatives compara ideas de las que se escribieron, por su nombre; en selected va la elegida, por su nombre, y central_idea la desarrolla sin cambiarla.",
    "ART_EXPLORATION_V3": """Los dos territorios cuentan la misma idea elegida (idea) con dos recursos creativos distintos. En approach empieza con «Recurso: nombre.» y sigue con cómo se ve ese recurso en la foto. Uno puede usar el recurso de la idea; el otro, no. Dos encuadres del mismo recurso no son dos territorios.
Cambia el recurso, no la idea: los dos conservan su verdad humana y su tono. Si la idea hace sonreír, la foto también; un gesto neutro de alivio la apaga. Si el titular pregunta o deja algo abierto, la foto lo responde de un vistazo y ese objeto o gesto es el foco.
En image_adds nombra lo que se ve, un objeto o un gesto; el código rechaza una posibilidad, una sensación o una consecuencia sin nada que mirar.
La escena enseña también, en segundo plano, que lo que faltaba volvió: con el gas, la hornilla encendida o el balón recién puesto. Sin esa señal, una foto feliz no explica para qué sirve el producto.""",
    "ART_SELECTION_V3": "La idea elegida (idea) manda en la comparación: en message_fit di qué territorio conserva su verdad humana y su tono, y con qué parte de la foto. Si el titular pregunta o deja algo abierto, gana el que lo responde de un vistazo. No elijas una escena correcta que perdió la gracia de la idea."}


def idea_packet(situation, bank_row, company, order, recent, seal):
    return seal({"schema": REQUEST, "role": "NATIVE_GPT_CREATIVE_STRATEGIST", "instruction": IDEA, "order": order, "company": company,
                 "situation": {k: situation[k] for k in ("situation_id", "moment", "worker_today", "feeling")},
                 "brief": {k: v["value"] for k, v in situation["brief"].items()}, "bank_row": bank_row,
                 "recent_ideas": [{k: r[k] for k in ("piece", "headline", "device")} for r in recent if r.get("headline")][-RECENT_PIECES:],
                 "idea_fields": list(IDEA_FIELDS), "headline_fields": ["text", "path"],
                 "response_fields": ["schema", "request_sha256", "ideas", "chosen", "why", "discarded", "headlines", "headline", "headline_why"],
                 "effect_authority": False})


def _device(text):
    return " ".join(_words(text))


def accept_idea(packet, r, situation, bank):
    """The chosen idea and its headline, or the exact reason why there was no real choice."""
    p = packet["payload"]
    _require(isinstance(r, dict) and set(r) == set(p["response_fields"]) and r["schema"] == RESPONSE
             and r["request_sha256"] == packet["sha256"], "IDEA_BINDING")
    ideas = r["ideas"]
    _require(isinstance(ideas, list) and MIN_IDEAS <= len(ideas) <= MAX_IDEAS, "IDEA_COUNT")
    here = _stems(" ".join([*p["situation"].values(), *(v for k, v in p["bank_row"].items() if k in ("name", "moment", "today"))]))
    for i in ideas:
        _require(isinstance(i, dict) and set(i) == set(IDEA_FIELDS) and all(isinstance(i[k], str) for k in IDEA_FIELDS)
                 and all(_note(i[k]) for k in ("human_truth", "one_line")) and i["name"].strip() and 4 <= len(i["device"].strip()) <= 60,
                 "IDEA_FIELDS")
        _require(len(_words(i["one_line"])) <= ONE_LINE_WORDS, "IDEA_NEEDS_A_LONG_EXPLANATION:" + i["name"])
        _require(bool(_stems(i["human_truth"] + " " + i["one_line"]) & here), "IDEA_NOT_FROM_THIS_MOMENT:" + i["name"])
        hits = brand_hits(" ".join(i.values()), bank)
        _require(not hits, "SIT_BRAND_PRINCIPLE:" + ",".join(hits))
    names = {i["name"]: i for i in ideas}
    _require(len(names) == len(ideas), "IDEA_NAMES_REPEATED")
    for n, a in enumerate(ideas):
        for b in ideas[n + 1:]:
            _require(not _near_same(a["device"], b["device"], 0.5), f"IDEA_SAME_DEVICE:{a['name']}:{b['name']}")
            _require(not _near_same(a["one_line"], b["one_line"], 0.5), f"IDEAS_ALIKE:{a['name']}:{b['name']}")
    _require(r["chosen"] in names and _note(r["why"]), "IDEA_CHOICE")
    _require(isinstance(r["discarded"], dict) and set(r["discarded"]) == set(names) - {r["chosen"]}
             and all(_note(v) for v in r["discarded"].values()), "IDEA_DISCARDED_WITHOUT_REASON")
    lines = r["headlines"]
    _require(isinstance(lines, list) and MIN_HEADLINES <= len(lines) <= MAX_HEADLINES and all(
        isinstance(h, dict) and set(h) == {"text", "path"} and all(isinstance(v, str) and v.strip() for v in h.values()) for h in lines), "IDEA_HEADLINES")
    texts = [h["text"] for h in lines]
    for t in texts:
        _require(len(_words(t)) <= HEADLINE_WORDS, "IDEA_HEADLINE_TOO_LONG:" + t)
        hits = brand_hits(t, bank)
        _require(not hits, "SIT_BRAND_PRINCIPLE:" + ",".join(hits))
    for n, a in enumerate(texts):
        for b in texts[n + 1:]:
            _require(not _near_same(a, b), f"IDEA_HEADLINES_ALIKE:{a}:{b}")
    _require(len({_device(h["path"]) for h in lines}) >= MIN_PATHS, "IDEA_HEADLINES_SAME_PATH")
    _require(r["headline"] in texts and _note(r["headline_why"]), "IDEA_HEADLINE_CHOICE")
    accept_headline_from_situation(r["headline"], situation, bank)
    for row in p["recent_ideas"]:
        _require(not _near_same(r["headline"], row["headline"]), "IDEA_REPEATS_A_RECENT_HEADLINE:" + row["piece"])
    return {"idea": dict(names[r["chosen"]]), "names": list(names), "headline": r["headline"]}


def idea_context(picked, stage, seal):
    return seal({"schema": "SALY_P5_IDEA_CONTEXT_V1", "stage": stage, "instruction": NOTES[stage],
                 "idea": json.loads(json.dumps(picked["idea"])), "ideas": list(picked["names"]), "headline": picked["headline"],
                 "effect_authority": False})


def check_copy_uses_headline(copy, picked):
    """First version of the copy only: a reviewer may later ask for other words."""
    _require(_words(copy["headline"] + " " + copy.get("emphasis", "")) == _words(picked["headline"]), "IDEA_HEADLINE_CHANGED")


def check_strategy(response, picked):
    _require(set(response["alternatives"]) <= set(picked["names"]) and response["selected"] == picked["idea"]["name"], "IDEA_STRATEGY_CHANGED")


def check_territories(response):
    """The two scenes tell the idea with two different creative devices."""
    found = [DEVICE.match(t["approach"]) for t in response["territories"]]
    _require(all(found), "IDEA_TERRITORY_WITHOUT_DEVICE")
    _require(not _near_same(found[0][1], found[1][1], 0.5), "IDEA_TERRITORIES_SAME_DEVICE")
