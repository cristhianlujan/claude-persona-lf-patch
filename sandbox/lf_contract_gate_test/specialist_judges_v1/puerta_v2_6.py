"""Entrada candidata para JUEZ_DATOS. Mismo LLM, dos decisiones RAW separadas.
No se concede autoridad ni se acredita autenticación. Otros jueces aún no tienen lector.
"""
import copy, base64, json
from catalogo import digest
from selector_v2 import require, preparar as preparar_jueces, validar as validar_jueces
from seleccion_completa import preparar as preparar_criterios, preparar_paquete
import persistencia as legacy


def preparar(ctx, etapas, catalogo, req_jueces, raw_jueces, fuente, anclas):
    """La especialidad se deriva del recibo, nunca de una elección del llamador."""
    s=validar_jueces(req_jueces,raw_jueces,ctx,etapas,catalogo)
    require(not s['sin_cobertura'],'PUERTA_COBERTURA_JUECES_PENDIENTE')
    require(len(s['selecciones'])==1 and s['selecciones'][0]['codigo'] in ('JUEZ_DATOS','JUDGE_CONTRATO_SKILL_LF'),'PUERTA_ESPECIALIDAD_NO_IMPLEMENTADA')
    code=s['selecciones'][0]['codigo']
    req=preparar_criterios(ctx,etapas,catalogo,code,fuente,anclas)
    p={'schema_version':'LF_JUDGE_GATE_REQUEST_CANDIDATE_V2_6','selection_receipt':s,'criterion_request':req,'autoridad_ejecucion':False}
    return dict(p,gate_hash=digest(p))


def habilitar(ctx, etapas, catalogo, req_jueces, raw_jueces, fuente, anclas, gate, raw_criterios):
    require(gate==preparar(ctx,etapas,catalogo,req_jueces,raw_jueces,fuente,anclas),'PUERTA_SELECCION_OBSOLETA')
    code=gate['selection_receipt']['selecciones'][0]['codigo']
    # A single specialization is already selected. No second semantic assignment.
    p=preparar_paquete(gate['criterion_request'],raw_criterios,ctx,etapas,catalogo,code,fuente,anclas)
    require(p['plan']['estado']=='LISTO_PARA_SELECCION','PUERTA_APLICABILIDAD_PENDIENTE')
    selected=gate['selection_receipt']['selecciones'][0]
    signals={a['obligacion_id']:a['senal'] for a in selected['cobertura']}
    rows={r['id']:r for r in gate['criterion_request']['rubrica']}
    # Signal here is inherited routing context, not an additional semantic judgment.
    default_signal=sorted(signals.values())[0]
    coverage=[]
    for o in p['selection_request']['obligaciones']:
        criterion=p['bindings'][o['id']]['criterio_id']
        anchored=sorted(anclas.get(criterion,[]))
        signal=signals[anchored[0]] if anchored else default_signal
        coverage.append({'obligacion_id':o['id'],'dimension':rows[criterion]['dimension'],'senal':signal,'motivo':'Asignación derivada de la selección de especialidad y de la faceta aplicable validadas'})
    raw_asignacion=json.dumps({'schema_version':'LF_JUDGE_SELECTION_RESULT_V2','request_hash':p['selection_request']['request_hash'],'asignaciones':[{'codigo':code,'version':selected['version'],'descriptor_hash':selected['descriptor_hash'],'cobertura':coverage}],'sin_cobertura':[]},ensure_ascii=False,sort_keys=True)
    p=preparar_paquete(gate['criterion_request'],raw_criterios,ctx,etapas,catalogo,code,fuente,anclas,raw_asignacion)
    require('selection' in p and not p['selection']['sin_cobertura'],'PUERTA_ASIGNACION_INCOMPLETA')
    require({a['codigo'] for a in p['selection']['selecciones']}=={code},'PUERTA_JUEZ_CAMBIADO')
    receipt={'schema_version':'LF_JUDGE_GATE_RECEIPT_CANDIDATE_V2_6','gate_hash':gate['gate_hash'],'criterion_receipt_hash':p['receipt']['receipt_hash'],'assignment_receipt_hash':p['selection']['receipt_hash'],'projection_hashes':[x['projection_hash'] for x in p['proyeccion']],'autoridad_ejecucion':False}
    return {'receipt':dict(receipt,receipt_hash=digest(receipt)),'package':p,'raw_asignacion_derivada':raw_asignacion}


def registrar(run_id, ctx, etapas, catalogo, req_jueces, raw_jueces, fuente, anclas, gate, raw_criterios, recibo, ejecuciones, evidencias, claims):
    """Registro candidato: reconstruye todos los pasos antes de consumir un juicio."""
    ready=habilitar(ctx,etapas,catalogo,req_jueces,raw_jueces,fuente,anclas,gate,raw_criterios)
    require(recibo==ready['receipt'],'PUERTA_RECIBO_OBLIGATORIO')
    raw_asignacion=ready['raw_asignacion_derivada']; p=ready['package']
    code=p['selection']['selecciones'][0]['codigo']
    inner=legacy.preparar_registro(run_id,p['contexto'],p['raw_etapas'],catalogo,p['selection_request'],raw_asignacion,{code:fuente},p['bindings'],ejecuciones,evidencias,claims)
    envelope={'schema_version':'LF_JUDGE_GATED_RECORD_CANDIDATE_V2_6','run_id':run_id,'base':{'contexto':ctx,'raw_etapas':etapas,'catalogo':catalogo,'req_jueces':req_jueces,'raw_jueces':raw_jueces,'anclas':anclas,'gate':gate,'raw_criterios':raw_criterios,'raw_asignacion':raw_asignacion,'recibo':recibo},'registro':inner,'autoridad_ejecucion':False}
    envelope=copy.deepcopy(envelope);return dict(envelope,record_hash=digest(envelope))


def verificar(record):
    require(isinstance(record,dict) and record.get('schema_version')=='LF_JUDGE_GATED_RECORD_CANDIDATE_V2_6','PUERTA_REGISTRO_OBLIGATORIO')
    require(record.get('record_hash')==digest({k:v for k,v in record.items() if k!='record_hash'}),'PUERTA_REGISTRO_HASH')
    b=record['base']; r=record['registro']
    selected=b['gate']['selection_receipt']['selecciones']
    require(len(selected)==1 and selected[0]['codigo'] in ('JUEZ_DATOS','JUDGE_CONTRATO_SKILL_LF'),'PUERTA_ESPECIALIDAD_NO_IMPLEMENTADA')
    code=selected[0]['codigo']
    require(set(r['fuentes_b64'])=={code},'PUERTA_FUENTE_ESPECIALIDAD')
    fuente=base64.b64decode(r['fuentes_b64'][code],validate=True)
    fresh=registrar(record['run_id'],b['contexto'],b['raw_etapas'],b['catalogo'],b['req_jueces'],b['raw_jueces'],fuente,b['anclas'],b['gate'],b['raw_criterios'],b['recibo'],r['ejecuciones'],r['evidencias'],r['claims'])
    require(fresh==record,'PUERTA_REPLAY_DIFERENTE');return fresh


def registro_para_aprendizaje(record):
    """La selección íntegra se exige antes de preparar el lote EKB; el record interior no es un nuevo RUN."""
    return verificar(record)['registro']


class BancoV26(legacy.BancoLocal):
    """Same disposable fixture tables; the full gated envelope survives readback."""
    def _verificar(self,record): return verificar(record)
    def _resultados(self,record): return record['registro']['consolidado']['resultados']


def preparar_lote(manifest, entradas):
    """Reuses V2.4 deduplication and binds its result to the complete gated records."""
    from lote_aprendizaje import preparar_lote as preparar_legado
    require(isinstance(entradas,dict),'PUERTA_LOTE_ENTRADAS')
    verified={k:verificar(v['record']) for k,v in entradas.items()}
    require(all(not r['registro']['consolidado']['jueces_pendientes'] and not r['registro']['consolidado']['sin_cobertura'] for r in verified.values()),'PUERTA_LOTE_JUICIOS_PENDIENTES')
    inner={k:{**v,'record':verified[k]['registro']} for k,v in entradas.items()}
    p=preparar_legado(manifest,inner)
    body={'schema_version':'LF_JUDGE_GATED_LEARNING_BATCH_CANDIDATE_V2_6','registros':{k:v['record_hash'] for k,v in verified.items()},'lote':p,'autoridad_ejecucion':False}
    return dict(body,lote_hash=digest(body))
