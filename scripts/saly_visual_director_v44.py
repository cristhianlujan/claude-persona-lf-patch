"""Candidate-native GPT role packets. No model/provider substitution or live V4.3 changes.
The packets guide decisions before rendering; they do not award a quality score.
The native chat reads actual source images and returns concrete composition decisions.
"""
from copy import deepcopy
from saly_creative_contract_v4 import require
from saly_creative_cognition_v44 import digest, seal_payload, unseal, byte_sha, png_dimensions
from saly_creative_dispatch_v4 import compile_contract

DIRECTOR="""Primero identifica la decisión que debe tomar el usuario. Organiza los elementos por relación funcional, no por el orden de una lista de componentes. Distingue información de contexto, decisión y acción. Antes de fijar posiciones, plantea dos estructuras realmente distintas: qué elemento cambia de protagonismo, qué grupos se acercan/separan, cómo cambia el recorrido y qué coste tiene cada opción. Elige según el objetivo, no por parecido con una pantalla de referencia. Usa el espacio para expresar relaciones; no para llenar por llenar. No cambies textos, estado, identidad, dispositivo ni restricciones. Una referencia enseña una relación, no autoriza copiar su contenido. PRODUCTION conserva receta, componentes y restricciones solicitadas; EXPLORE compone desde los requisitos, no desde un Home completo. Elabora una decisión concreta que el motor pueda ejecutar y señala la limitación del motor si no permite una alternativa válida."""
JUDGE="""Evalúa la imagen final a escala del dispositivo antes de leer la intención del autor. Identifica la tarea y recorre visualmente la interfaz. Señala solo defectos materiales: qué se observa, dónde, qué efecto tiene y qué evidencia lo demuestra. Distingue un icono mal construido de un icono correcto degradado por rasterización: compara la forma y el asset cuando estén disponibles; no atribuyas causa si solo ves el síntoma. No penalices espacios útiles, elecciones estéticas legítimas ni diferencias permitidas respecto de una referencia. Conserva explícitamente lo que funciona. Un buen diseño puede aprobar; no busques un defecto obligatorio. No uses una caja de evidencia ajena a la observación. Si falta fuente o escala suficiente, abstente de concluir ese criterio. Emite la decisión sin conocer la etiqueta esperada ni el razonamiento del director."""
def director_packet(spec, principle_sources, applicable_guidance):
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
