"""Candidate-native GPT role packets. No model/provider substitution or live V4.3 changes.
The packets guide decisions before rendering; they do not award a quality score.
The native chat reads actual source images and returns concrete composition decisions.
"""
from copy import deepcopy
from saly_creative_contract_v4 import require, canonical

DIRECTOR="""Primero identifica la decisión que debe tomar el usuario. Organiza los elementos por relación funcional, no por el orden de una lista de componentes. Distingue información de contexto, decisión y acción. Antes de fijar posiciones, plantea dos estructuras realmente distintas: qué elemento cambia de protagonismo, qué grupos se acercan/separan, cómo cambia el recorrido y qué coste tiene cada opción. Elige según el objetivo, no por parecido con una pantalla de referencia. Usa el espacio para expresar relaciones; no para llenar por llenar. No cambies textos, estado, identidad, dispositivo ni restricciones. Una referencia enseña una relación, no autoriza copiar su contenido. PRODUCTION conserva receta, componentes y restricciones solicitadas; EXPLORE compone desde los requisitos, no desde un Home completo. Elabora una decisión concreta que el motor pueda ejecutar y señala la limitación del motor si no permite una alternativa válida."""
JUDGE="""Evalúa la imagen final a escala del dispositivo antes de leer la intención del autor. Identifica la tarea y recorre visualmente la interfaz. Señala solo defectos materiales: qué se observa, dónde, qué efecto tiene y qué evidencia lo demuestra. Distingue un icono mal construido de un icono correcto degradado por rasterización: compara la forma y el asset cuando estén disponibles; no atribuyas causa si solo ves el síntoma. No penalices espacios útiles, elecciones estéticas legítimas ni diferencias permitidas respecto de una referencia. Conserva explícitamente lo que funciona. Un buen diseño puede aprobar; no busques un defecto obligatorio. No uses una caja de evidencia ajena a la observación. Si falta fuente o escala suficiente, abstente de concluir ese criterio. Emite la decisión sin conocer la etiqueta esperada ni el razonamiento del director."""
def director_packet(spec, principle_sources, applicable_guidance):
    from saly_creative_cognition_v44 import seal_payload
    from saly_creative_dispatch_v4 import compile_contract
    c=compile_contract(spec)
    require(isinstance(principle_sources,list) and isinstance(applicable_guidance,list),"DIRECTOR_SOURCES")
    # No complete reference layout is sent to the EXPLORE composition stage.
    for p in principle_sources:
        require(set(p)=={"principle","scope","exception","source_sha256"} and isinstance(p["principle"],str)
                and len(p["principle"].strip())>10,"DIRECTOR_PRINCIPLE")
    if spec["mode"]=="PRODUCTION":
        from saly_creative_art_direction_v43 import brief
        constraints=brief(spec)
    else:
        constraints={"roles":["title","card","nav","link","soft","action"],"logical_canvas":[402,874],
                     "nodes":[key for key in spec["copy"]],"engine_limit":"Text nodes, absolute boxes; no new illustration or group container in V4.1"}
    return seal_payload({"role":"NATIVE_GPT_CREATIVE_DIRECTOR","instruction":DIRECTOR,
        "objective":c["objective"],"copy":deepcopy(spec["copy"]),"state":c["functional_state"],
        "mode":spec["mode"],"device":c["device"],"spec_sha256":spec["spec_sha256"],
        "principles":deepcopy(principle_sources),"guidance":deepcopy(applicable_guidance),"constraints":constraints})

def judge_packet(spec,png,receipt,source_refs):
    from saly_creative_cognition_v44 import seal_payload, byte_sha, png_dimensions
    from saly_creative_dispatch_v4 import compile_contract
    require(receipt.get("sha256")==byte_sha(png) and png_dimensions(png)==[spec["width"],spec["height"]],
            "NATIVE_JUDGE_PNG_BINDING")
    c=compile_contract(spec)
    # Candidate bytes supplied separately to the actual evaluator; no expectation or author's reasoning.
    return seal_payload({"role":"NATIVE_GPT_VISUAL_JUDGE","instruction":JUDGE,
        "objective":c["objective"],"copy":deepcopy(spec["copy"]),"state":c["functional_state"],
        "device":c["device"],"mode":spec["mode"],"candidate_sha256":byte_sha(png),
        "technical_receipt":{"engine":receipt.get("engine"),"final_ocr":receipt.get("final_ocr"),
                             "logo_sha256":receipt.get("logo_sha256")},
        "source_refs":deepcopy(source_refs)})


STRATEGY = """Interpreta el objetivo y la audiencia del brief. Define qué comunicar, no cómo maquetar. Formula una hipótesis de audiencia, compara dos enfoques de comunicación y selecciona uno con una razón concreta. Ordena los mensajes por importancia y explica qué debe comprender o hacer la audiencia. Conserva el brief literal completo; no añadas promesas financieras, no redactes copy nuevo ni decidas tipografía, fotografía, colores o posiciones. Si falta evidencia, expresa la incertidumbre. Devuelve exclusivamente los campos del contrato de respuesta."""


def strategy_packet(brief, dimensions):
    """Receive the validated SOCIAL brief from the existing candidate runner."""
    import hashlib
    require(isinstance(brief, dict) and bool(brief.get('objective')) and bool(brief.get('audience')),
            'STRATEGY_BRIEF_REQUIRED')
    require(list(dimensions) == [1080, 1350], 'STRATEGY_CHANNEL_DIMENSIONS')
    packet = {'schema': 'SALY_CREATIVE_STRATEGY_REQUEST_V1',
              'role': 'NATIVE_GPT_CREATIVE_STRATEGIST', 'instruction': STRATEGY,
              'brand': 'SALY', 'channel': 'SOCIAL', 'dimensions': list(dimensions),
              'brief': deepcopy(brief), 'effect_authority': False,
              'response_fields': ['schema', 'request_sha256', 'audience_hypothesis',
                                  'alternatives', 'selected', 'central_idea', 'rationale',
                                  'message_priority', 'success_signal', 'guardrails']}
    return {'payload': packet, 'sha256': hashlib.sha256(canonical(packet)).hexdigest()}


def accept_strategy(packet, response):
    """Accept a real native-chat response; validate structure, not semantic truth."""
    payload = packet['payload']
    require(packet == strategy_packet(payload['brief'], payload['dimensions']), 'STRATEGY_PACKET_CHANGED')
    require(isinstance(response, dict) and set(response) == set(payload['response_fields']),
            'STRATEGY_RESPONSE_FIELDS')
    require(response['schema'] == 'SALY_CREATIVE_STRATEGY_RESPONSE_V1'
            and response['request_sha256'] == packet['sha256'], 'STRATEGY_RESPONSE_BINDING')
    for key in ('audience_hypothesis', 'central_idea', 'rationale', 'success_signal'):
        require(isinstance(response[key], str) and bool(response[key].strip()), 'STRATEGY_RESPONSE_TEXT:'+key)
    options = response['alternatives']
    require(isinstance(options, list) and len(options) == 2
            and all(isinstance(x, str) and x.strip() for x in options)
            and len(set(options)) == 2 and response['selected'] in options, 'STRATEGY_ALTERNATIVES')
    order = response['message_priority']
    copy_keys = set(payload['brief']) - {'objective', 'audience', 'direction'}
    require(isinstance(order, list) and all(isinstance(k, str) for k in order)
            and len(order) == len(copy_keys) and set(order) == copy_keys, 'STRATEGY_COPY_PRIORITY')
    require(isinstance(response['guardrails'], list) and bool(response['guardrails'])
            and all(isinstance(x, str) and x.strip() for x in response['guardrails']), 'STRATEGY_GUARDRAILS')
    return {'state': 'STRATEGY_RESPONSE_ACCEPTED', 'request_sha256': packet['sha256'],
            'brief': deepcopy(payload['brief']), 'strategy': deepcopy(response),
            'next_stage': 'ART_DIRECTION', 'art_direction_executed': False,
            'render_executed': False, 'effect_authority': False}
