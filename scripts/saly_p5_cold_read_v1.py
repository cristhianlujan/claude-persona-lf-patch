"""SALY P5 candidate: someone who knows nothing about the piece reads it before it is judged.

The roles that judge know the brief, the idea and the reasons of the author, so they read what the
piece means to say. This reader gets only what a person would see: the texts, the scene and where
each part goes. The judge cannot approve what the reader contradicts, and the reviewers no longer
receive the author's praise of its own work.

The code hides those reasons from the packet. It cannot prove that another conversation answered:
the packet asks for one and the trace says that it is not attested.

No model call, no database, no effect authority.
"""
import json

from saly_creative_situations_v1 import _note, _require

REQUEST = "SALY_P5_COLD_READ_REQUEST_V1"
RESPONSE = "SALY_P5_COLD_READ_RESPONSE_V1"
KINDS = ("ANUNCIO", "DIAPOSITIVA", "PANTALLA", "FOTO CON TEXTO")

READ = """Eres una persona que pasa el dedo por el celular y se topa con esta pieza dos segundos. No sabes qué quiere vender ni quién la hizo. No tienes el pedido, la idea ni las razones: si las recuerdas de antes, no las uses. Lo ideal es responder en una conversación nueva.
Lee solo piece: los textos, lo que se ve en la foto y el lugar de cada parte en el lienzo.
En offers escribe con tus palabras qué te ofrecen; en for_me, si es para ti y por qué; en next_step, qué harías. Si algo no se entiende, escribe que no se entiende: no lo completes.
En seen_order pon las tres primeras partes que mirarías, por su clave y en orden, según tamaño, lugar y contraste.
En looks_like di qué parece: ANUNCIO, DIAPOSITIVA, PANTALLA o FOTO CON TEXTO.
En misreads lista cada texto que alguien podría entender mal: quote (el trozo literal), reading (lo que entendería) y serious (true si por eso esperaría algo que no le dan o dejaría de confiar). Si no hay, lista vacía.
En remove di qué parte quitarías sin perder nada, por su clave, o null."""

GUIDANCE = "Responde rápido y con palabras de la calle. No evalúes ni felicites: cuenta lo que entendiste. Una lectura útil casi siempre encuentra algo que no quedó claro."

REVIEW = """cold_read es la lectura de alguien que no conoce el pedido ni las razones. Compárala con lo que la pieza quería decir. El código no acepta tu PASS donde esa lectura lo contradice: en slide_pattern si no le pareció un anuncio; en focal_competition si lo primero que miró no fue la foto ni el titular; en first_read si entendió mal algo serio. Compara también next_step con expected_behavior, la conducta que busca la pieza: si haría otra cosa o no sabría qué hacer, dilo en first_read. En esos casos usa ADJUST con la capa y la acción, o devuelve el texto al copy."""

# What the author says in favour of its own work, and the reviewer does not need to judge it.
HIDDEN = {
    "LANGUAGE_REVIEW": ("promise",),
    "ART_SELECTION_V3": ("strategy/strategy/rationale", "exploration/payload/response/territories/*/benefit"),
    "SPECIALIZED_REVIEW": ("declared_source_use",)}
MARK = "[Oculto: es la razón del autor. Juzga por lo que ves.]"


def hide_author_reasons(packet):
    """Copy of the packet for a reviewer. The sealed request and its hash stay with the full content."""
    out, hidden = json.loads(json.dumps(packet)), []

    def walk(node, keys, path):
        if keys[0] == "*":
            for i in range(len(node)):
                walk(node[i], keys[1:], path + [str(i)])
        elif keys[0] in node:
            if len(keys) > 1:
                walk(node[keys[0]], keys[1:], path + [keys[0]])
            else:
                node[keys[0]] = MARK
                hidden.append("/".join(path + [keys[0]]))
    for path in HIDDEN.get(packet["stage"], ()):
        walk(out["request"]["payload"], path.split("/"), [])
    if hidden:
        out["hidden_author_reasons"] = hidden
    return out


def cold_read_packet(art_response, copy, focus, seal, canvas=(1080, 1350)):
    layers = art_response["layers"]
    boxes = {k: l["box"] for l in layers for k in (["logo"] if l["kind"] == "logo" else l["copy_keys"])}
    scenes = [l for l in layers if l["kind"] == "generated"]
    piece = {"canvas": list(canvas), "texts": dict(copy), "boxes": boxes,
             "sizes_px": {k: l["text_layout"]["size_px"] for l in layers if l.get("text_layout") for k in l["copy_keys"]}}
    if scenes:
        piece["photo"] = " ".join(l["resource"] for l in scenes)
        piece["boxes"] = dict(boxes, foto=focus or scenes[0]["box"])
    return seal({"schema": REQUEST, "role": "NATIVE_GPT_COLD_READER", "instruction": READ, "piece": piece, "kinds": list(KINDS),
                 "separate_context_requested": True, "separate_context_attested": False,
                 "response_fields": ["schema", "request_sha256", "offers", "for_me", "next_step", "seen_order", "looks_like", "misreads", "remove"],
                 "effect_authority": False})


def accept_cold_read(packet, r):
    p = packet["payload"]
    parts, texts = p["piece"]["boxes"], p["piece"]["texts"]
    _require(isinstance(r, dict) and set(r) == set(p["response_fields"]) and r["schema"] == RESPONSE
             and r["request_sha256"] == packet["sha256"], "COLD_READ_BINDING")
    _require(all(_note(r[k]) for k in ("offers", "for_me", "next_step")), "COLD_READ_EMPTY")
    # A reading that only copies the piece says nothing about how it is understood.
    _require(not any(r["offers"].strip().casefold() == t.strip().casefold() for t in texts.values()), "COLD_READ_COPIES_THE_PIECE")
    order = r["seen_order"]
    _require(isinstance(order, list) and len(order) == 3 and all(isinstance(k, str) and k in parts for k in order) and len(set(order)) == 3,
             "COLD_READ_SEEN_ORDER")
    _require(r["looks_like"] in KINDS, "COLD_READ_LOOKS_LIKE")
    _require(isinstance(r["misreads"], list) and all(
        isinstance(m, dict) and set(m) == {"quote", "reading", "serious"} and type(m["serious"]) is bool and _note(m["reading"])
        and isinstance(m["quote"], str) and m["quote"].strip() and any(m["quote"] in t for t in texts.values()) for m in r["misreads"]),
        "COLD_READ_MISREADS")
    _require(r["remove"] is None or r["remove"] in parts, "COLD_READ_REMOVE")
    return r


def for_judge(response, expected):
    return dict({k: v for k, v in response.items() if k not in ("schema", "request_sha256")}, expected_behavior=expected, instruction=REVIEW)


def contradicted(response):
    """Questions of the plan judge that the cold reading does not let pass."""
    out = {}
    if response["looks_like"] != "ANUNCIO":
        out["slide_pattern"] = response["looks_like"]
    if response["seen_order"][0] not in ("foto", "headline", "emphasis"):
        out["focal_competition"] = response["seen_order"][0]
    if any(m["serious"] for m in response["misreads"]):
        out["first_read"] = next(m["quote"] for m in response["misreads"] if m["serious"])
    return out


def check_review_hears_it(review_response, response):
    for question, why in contradicted(response).items():
        _require(review_response["composition_review"][question]["status"] != "PASS", f"COLD_READ_IGNORED:{question}:{why}")
