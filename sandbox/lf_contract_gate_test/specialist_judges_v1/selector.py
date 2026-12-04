"""Candidate selection contract, no automatic LLM call, no effect authority.
Trusted inputs only: business, candidate, obligations and catalog from governed sources.
"""
import copy
import json
from catalogo import digest, nonempty, descriptor_valido

class Rechazo(ValueError): pass

def require(cond, code):
    if not cond: raise Rechazo(code)

def validate_catalog(c):
    require(isinstance(c,dict) and c.get('schema_version')=='LF_JUDGE_CATALOG_V1' and c.get('modo')=='DETERMINISTIC_DISCOVERY_ONLY' and c.get('seleccion_semantica_realizada') is False and c.get('autoridad_ejecucion') is False,'CATALOGO_CONTRATO')
    require(c.get('catalogo_hash')==digest({k:v for k,v in c.items() if k!='catalogo_hash'}),'CATALOGO_HASH')
    rows=c.get('candidatos'); require(isinstance(rows,list),'CATALOGO_FILAS')
    codes=set()
    for r in rows:
        require(isinstance(r,dict) and nonempty(r.get('codigo')) and type(r.get('version')) is int and r['version']>0,'CATALOGO_IDENTIDAD')
        require(r['codigo'] not in codes,'CATALOGO_DUPLICADO'); codes.add(r['codigo'])
        require(descriptor_valido(r.get('descriptor')) and r.get('descriptor_hash')==digest(r['descriptor']),'CATALOGO_DESCRIPTOR')
    return {r['codigo']:r for r in rows}

def preparar(negocio, candidato, obligaciones, catalogo):
    require(nonempty(negocio) and isinstance(candidato,dict) and bool(candidato),'CANDIDATO_INVALIDO')
    require(isinstance(obligaciones,list) and bool(obligaciones),'OBLIGACIONES_VACIAS')
    ids=set()
    for o in obligaciones:
        require(isinstance(o,dict) and set(o)=={'id','descripcion','fuente_ref'} and all(nonempty(v) for v in o.values()),'OBLIGACION_INVALIDA')
        require(o['id'] not in ids,'OBLIGACION_DUPLICADA'); ids.add(o['id'])
    validate_catalog(catalogo)
    req=copy.deepcopy({'schema_version':'LF_JUDGE_SELECTION_REQUEST_V1','negocio':negocio,'candidato':candidato,'candidato_hash':digest(candidato),'obligaciones':obligaciones,'catalogo':catalogo})
    req['request_hash']=digest(req)
    return req

def sin_duplicados(pairs):
    out={}
    for k,v in pairs:
        require(k not in out,'JSON_CLAVE_DUPLICADA'); out[k]=v
    return out

def validar(req, raw, actual_negocio, actual_candidato, actual_obligaciones, actual_catalogo):
    # Rebuild from trusted sources, not from model output. Valid only for this snapshot.
    fresh=preparar(actual_negocio,actual_candidato,actual_obligaciones,actual_catalogo)
    require(req==fresh,'CONTEXTO_DESACTUALIZADO')
    require(isinstance(raw,str),'RAW_INVALIDO')
    try:
        d=json.loads(raw,object_pairs_hook=sin_duplicados,parse_constant=lambda _: (_ for _ in ()).throw(Rechazo('JSON_CONSTANTE_INVALIDA')))
    except json.JSONDecodeError as e: raise Rechazo('JSON_INVALIDO') from e
    require(isinstance(d,dict) and set(d)=={'schema_version','request_hash','asignaciones','sin_cobertura'},'RESULTADO_CONTRATO')
    require(d['schema_version']=='LF_JUDGE_SELECTION_RESULT_V1' and d['request_hash']==req['request_hash'],'RESULTADO_IDENTIDAD')
    require(isinstance(d['asignaciones'],list) and isinstance(d['sin_cobertura'],list),'RESULTADO_LISTAS')
    judges=validate_catalog(req['catalogo']); obligations={o['id'] for o in req['obligaciones']}; seen=set(); codes=set()
    for a in d['asignaciones']:
        require(isinstance(a,dict) and set(a)=={'codigo','version','descriptor_hash','cobertura'},'ASIGNACION_CONTRATO')
        require(nonempty(a['codigo']) and a['codigo'] in judges,'JUEZ_NO_ELEGIBLE')
        j=judges[a['codigo']]; require(type(a['version']) is int and a['version']==j['version'] and a['descriptor_hash']==j['descriptor_hash'],'JUEZ_VERSION')
        require(a['codigo'] not in codes,'JUEZ_DUPLICADO'); codes.add(a['codigo'])
        require(isinstance(a['cobertura'],list) and bool(a['cobertura']),'COBERTURA_VACIA')
        for b in a['cobertura']:
            require(isinstance(b,dict) and set(b)=={'obligacion_id','dimension','senal','motivo'} and all(nonempty(v) for v in b.values()),'COBERTURA_CONTRATO')
            i=b['obligacion_id']; require(i in obligations and i not in seen,'OBLIGACION_NO_AUTORIZADA_O_DUPLICADA'); seen.add(i)
            require(b['dimension'] in j['descriptor']['dimensiones'] and b['senal'] in j['descriptor']['activacion'],'SENAL_DIMENSION_NO_DECLARADA')
    for b in d['sin_cobertura']:
        require(isinstance(b,dict) and set(b)=={'obligacion_id','motivo'} and all(nonempty(v) for v in b.values()),'SIN_COBERTURA_CONTRATO')
        i=b['obligacion_id']; require(i in obligations and i not in seen,'OBLIGACION_NO_AUTORIZADA_O_DUPLICADA'); seen.add(i)
    require(seen==obligations,'COBERTURA_OMITIDA')
    result={'schema_version':'LF_JUDGE_SELECTION_RECEIPT_V1','request_hash':req['request_hash'],'raw_hash':digest(raw),'negocio':req['negocio'],'candidato_hash':req['candidato_hash'],'catalogo_hash':req['catalogo']['catalogo_hash'],'estado':'COBERTURA_PENDIENTE' if d['sin_cobertura'] else 'SELECCION_VALIDADA_ESTRUCTURALMENTE','selecciones':copy.deepcopy(d['asignaciones']),'sin_cobertura':copy.deepcopy(d['sin_cobertura']),'juicio_realizado':False,'autoridad_ejecucion':False}
    result['receipt_hash']=digest(result)
    return result
