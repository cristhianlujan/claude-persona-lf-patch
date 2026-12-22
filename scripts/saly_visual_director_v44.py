"""Candidate-native GPT role packets. No model/provider substitution or live V4.3 changes.
The packets guide decisions before rendering; they do not award a quality score.
The native chat reads actual source images and returns concrete composition decisions.
"""
from saly_json_copy_v1 import deepcopy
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
STRATEGY_COMPANY_GUIDE = """Usa la ficha de empresa (company) para entender qué es la marca, a quién se dirige, qué propone y cómo habla. Elige el enfoque dentro de esa propuesta y ese tono; no atribuyas a la empresa nada que la ficha no declare, respeta sus afirmaciones prohibidas y trata lo pendiente como incertidumbre."""


def strategy_packet(brief, dimensions, company=None, art_direction=None, situations=None):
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
    if company is not None:
        # Company profile read from saly.company_profile_v1; without it the packet is unchanged.
        from saly_company_profile_v1 import check_context
        packet['instruction'] = STRATEGY + ' ' + STRATEGY_COMPANY_GUIDE
        packet['company'] = deepcopy(check_context(company))
        if 'client' in packet['company']:
            packet['instruction'] += (' La pieza es B2B para los trabajadores de company.client, la empresa con convenio:'
                                      ' elige el concepto pensando en su personal, sus situaciones y sus canales internos;'
                                      ' SALY es la marca principal y el cliente acompaña.')
        if 'commercial' in packet['company']:
            from saly_copywriter_v1 import COMMERCIAL_GUIDE
            packet['instruction'] += ' ' + COMMERCIAL_GUIDE
    if art_direction is not None:
        require(isinstance(art_direction, dict) and art_direction.get("channel") == "SOCIAL"
                and art_direction.get("scope") == "CANDIDATE_NON_EFFECT"
                and art_direction.get("effect_authority") is False, "STRATEGY_ART_DIRECTION_SCOPE")
        packet["art_direction"] = deepcopy(art_direction)
        packet["instruction"] += " Considera la dirección artística candidata al seleccionar el concepto, conservando libertad de composición."
    if situations is not None:
        # Opt-in candidate: the idea starts from an owner-validated situation.
        from saly_creative_situations_v1 import STRATEGY_SITUATION, load_bank
        require(situations == load_bank(), "STRATEGY_SITUATION_BANK_DRIFT")
        packet["situation_bank"] = deepcopy(situations)
        packet["instruction"] += "\n" + STRATEGY_SITUATION
        packet["response_fields"] = packet["response_fields"] + ["situation_id", "moment", "worker_today", "feeling"]
    return {'payload': packet, 'sha256': hashlib.sha256(canonical(packet)).hexdigest()}


def accept_strategy(packet, response):
    """Accept a real native-chat response; validate structure, not semantic truth."""
    payload = packet['payload']
    require(packet == strategy_packet(payload['brief'], payload['dimensions'], payload.get('company'), payload.get('art_direction'),
                                      payload.get('situation_bank')),
            'STRATEGY_PACKET_CHANGED')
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
    accepted = {'state': 'STRATEGY_RESPONSE_ACCEPTED', 'request_sha256': packet['sha256'],
                'brief': deepcopy(payload['brief']), 'strategy': deepcopy(response),
                'next_stage': 'ART_DIRECTION', 'art_direction_executed': False,
                'render_executed': False, 'effect_authority': False}
    if 'company' in payload:
        accepted['company'] = deepcopy(payload['company'])
    if 'art_direction' in payload:
        accepted['art_direction'] = deepcopy(payload['art_direction'])
    if 'situation_bank' in payload:
        from saly_creative_situations_v1 import accept_strategy_situation
        accept_strategy_situation(response, payload['situation_bank'])
        accepted['situation_bank'] = deepcopy(payload['situation_bank'])
    return accepted


ART_SOCIAL = """Recibe la estrategia ya aceptada, sin reescribirla. Define dos conceptos visuales realmente distintos para comunicarla: jerarquía, recorrido, intención fotográfica y composición. Elige uno y justifica su adecuación al objetivo. Propón decisiones ejecutables dentro de las capacidades del motor, conservando todo el brief. No confundas intención fotográfica con una imagen disponible: declara explícitamente las limitaciones y los recursos que necesitarías. No generes imágenes, no apliques tokens ni declares calidad visual verificada. Devuelve solo los campos solicitados."""


def social_art_packet(strategy, dimensions, capabilities):
    import hashlib
    require(isinstance(strategy, dict) and strategy.get('state') == 'STRATEGY_RESPONSE_ACCEPTED', 'ART_STRATEGY_REQUIRED')
    brief = strategy['brief']
    require('direction' not in brief, 'ART_PREDETERMINED_DIRECTION')
    prior = strategy_packet(brief, dimensions, strategy.get('company'), strategy.get('art_direction'), strategy.get('situation_bank'))
    require(accept_strategy(prior, strategy['strategy']) == strategy, 'ART_STRATEGY_CHANGED')
    payload = {'schema': 'SALY_SOCIAL_ART_REQUEST_V1', 'role': 'NATIVE_GPT_CREATIVE_DIRECTOR',
               'instruction': ART_SOCIAL, 'strategy': deepcopy(strategy), 'channel': 'SOCIAL',
               'dimensions': list(dimensions), 'capabilities': deepcopy(capabilities),
               'response_fields': ['schema', 'request_sha256', 'alternatives', 'selected', 'rationale', 'limitations'],
               'effect_authority': False}
    return {'payload': payload, 'sha256': hashlib.sha256(canonical(payload)).hexdigest()}


def accept_social_art(packet, response, dimensions, capabilities, validate_direction):
    payload = packet['payload']
    require(packet == social_art_packet(payload['strategy'], dimensions, capabilities), 'ART_PACKET_CHANGED')
    require(isinstance(response, dict) and set(response) == set(payload['response_fields']), 'ART_RESPONSE_FIELDS')
    require(response['schema'] == 'SALY_SOCIAL_ART_RESPONSE_V1' and response['request_sha256'] == packet['sha256'], 'ART_RESPONSE_BINDING')
    options = response['alternatives']
    require(isinstance(options, list) and len(options) == 2, 'ART_ALTERNATIVES')
    for option in options:
        require(isinstance(option, dict) and set(option) == {'id', 'concept', 'hierarchy', 'image_intent', 'direction'}, 'ART_OPTION_FIELDS')
        for key in ('id', 'concept', 'hierarchy', 'image_intent'):
            require(isinstance(option[key], str) and bool(option[key].strip()), 'ART_OPTION_TEXT:'+key)
        validate_direction(option['direction'])
    require(options[0]['id'] != options[1]['id'] and options[0]['direction']['layout'] != options[1]['direction']['layout'], 'ART_OPTIONS_NOT_DISTINCT')
    require(response['selected'] in [o['id'] for o in options], 'ART_SELECTION')
    require(isinstance(response['rationale'], str) and bool(response['rationale'].strip()), 'ART_RATIONALE')
    require(isinstance(response['limitations'], list) and bool(response['limitations']) and all(isinstance(x, str) and x.strip() for x in response['limitations']), 'ART_LIMITATIONS')
    selected = next(o for o in options if o['id'] == response['selected'])
    return {'state': 'ART_DIRECTION_RESPONSE_ACCEPTED', 'request_sha256': packet['sha256'],
            'strategy': deepcopy(payload['strategy']), 'art_direction': deepcopy(response),
            'candidate_brief': {**deepcopy(payload['strategy']['brief']), 'direction': deepcopy(selected['direction'])},
            'next_stage': 'DESIGN_SYSTEM', 'design_system_executed': False, 'render_executed': False, 'effect_authority': False}
