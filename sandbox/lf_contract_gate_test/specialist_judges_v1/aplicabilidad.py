"""Plan previo candidato. Contexto y catálogo vienen de adaptadores gobernados.
RAW de selección de etapas es la única entrada semántica de esta fase.
No autentica fuentes, no ejecuta jueces, no autoriza efectos.
"""
import copy, json
from catalogo import digest, nonempty
from selector import require, sin_duplicados, Rechazo, validate_catalog


def lista_ids(v):
    return isinstance(v,list) and all(nonempty(x) for x in v) and len(v)==len(set(v))


def preparar_etapas(ctx):
    require(isinstance(ctx,dict) and set(ctx)=={'negocio','candidato','alcance_ref','etapas','obligaciones'},'ALCANCE_CONTRATO')
    require(nonempty(ctx['negocio']) and nonempty(ctx['alcance_ref']) and isinstance(ctx['candidato'],dict) and bool(ctx['candidato']),'ALCANCE_IDENTIDAD')
    stages={}
    require(isinstance(ctx['etapas'],list) and bool(ctx['etapas']),'ETAPAS_VACIAS')
    for s in ctx['etapas']:
        require(isinstance(s,dict) and set(s)=={'id','descripcion','estado','fuente_ref'} and all(nonempty(v) for v in s.values()),'ETAPA_CONTRATO')
        require(s['id'] not in stages and s['estado'] in ('REQUERIDA','PERMITIDA','POSTERIOR'),'ETAPA_ESTADO')
        stages[s['id']]=s
    ids=set()
    require(isinstance(ctx['obligaciones'],list) and bool(ctx['obligaciones']),'OBLIGACIONES_VACIAS')
    for o in ctx['obligaciones']:
        require(isinstance(o,dict) and set(o)=={'id','descripcion','fuente_ref','etapas','exigible_ahora','aplicabilidad','motivo','activador','evidencia_requerida'},'OBLIGACION_CONTRATO_V2')
        require(all(nonempty(o[k]) for k in ('id','descripcion','fuente_ref','motivo','activador')) and lista_ids(o['etapas']) and bool(o['etapas']) and set(o['etapas'])<=set(stages) and lista_ids(o['evidencia_requerida']) and bool(o['evidencia_requerida']),'OBLIGACION_DATOS_V2')
        require(o['id'] not in ids and type(o['exigible_ahora']) is bool and o['aplicabilidad'] in ('APLICA','NO_APLICA','INCIERTA'),'OBLIGACION_IDENTIDAD_V2');ids.add(o['id'])
        # No contradiction: an indispensable current duty cannot be declared out of scope.
        require(not(o['exigible_ahora'] and o['aplicabilidad']=='NO_APLICA'),'OBLIGACION_EXCLUSION_INCOMPATIBLE')
    req={'schema_version':'LF_JUDGE_STAGE_REQUEST_V2','contexto_hash':digest(ctx),'negocio':ctx['negocio'],'candidato_hash':digest(ctx['candidato']),'candidato':copy.deepcopy(ctx['candidato']),'alcance_ref':ctx['alcance_ref'],'etapas':copy.deepcopy(ctx['etapas']),'obligaciones_actuales':[{'id':o['id'],'etapas':o['etapas'],'descripcion':o['descripcion']} for o in ctx['obligaciones'] if o['exigible_ahora']]}
    req['request_hash']=digest(req);return req


def leer_raw(raw):
    require(isinstance(raw,str),'RAW_INVALIDO')
    try:return json.loads(raw,object_pairs_hook=sin_duplicados,parse_constant=lambda _: (_ for _ in ()).throw(Rechazo('JSON_CONSTANTE_INVALIDA')))
    except json.JSONDecodeError as e:raise Rechazo('JSON_INVALIDO') from e


def planificar(ctx,raw_etapas):
    req=preparar_etapas(ctx);raw=leer_raw(raw_etapas)
    require(isinstance(raw,dict) and set(raw)=={'schema_version','request_hash','etapas','motivo'} and raw['schema_version']=='LF_JUDGE_STAGE_RESULT_V2' and raw['request_hash']==req['request_hash'] and nonempty(raw['motivo']),'ETAPAS_RESULTADO')
    selected=raw['etapas'];require(lista_ids(selected) and bool(selected),'ETAPAS_SELECCION_VACIA_O_DUPLICADA')
    allowed={s['id'] for s in ctx['etapas'] if s['estado']!='POSTERIOR'};required={s['id'] for s in ctx['etapas'] if s['estado']=='REQUERIDA'}
    require(set(selected)<=allowed,'ETAPA_NO_AUTORIZADA');require(required<=set(selected),'ETAPA_REQUERIDA_OMITIDA')
    active=[];deferred=[];excluded=[];unknown=[]
    for o in ctx['obligaciones']:
        current=bool(set(o['etapas'])&set(selected))
        require(not o['exigible_ahora'] or current,'OBLIGACION_ACTUAL_OMITIDA')
        if o['aplicabilidad']=='NO_APLICA':excluded.append(o)
        elif not current:deferred.append(o)
        elif o['aplicabilidad']=='INCIERTA':unknown.append(o)
        else:active.append(o)
    out={'schema_version':'LF_JUDGE_APPLICABILITY_PLAN_V2','contexto_hash':digest(ctx),'stage_request_hash':req['request_hash'],'stage_raw_hash':digest(raw_etapas),'negocio':ctx['negocio'],'candidato_hash':digest(ctx['candidato']),'etapas':sorted(selected),'motivo':raw['motivo'],'activas':sorted(active,key=lambda o:o['id']),'diferidas':sorted(deferred,key=lambda o:o['id']),'excluidas':sorted(excluded,key=lambda o:o['id']),'inciertas':sorted(unknown,key=lambda o:o['id']),'estado':'BLOQUEADO' if unknown or not active else 'LISTO_PARA_SELECCION','autoridad_ejecucion':False}
    out=copy.deepcopy(out);out['plan_hash']=digest(out);return out


def obligaciones_activas(plan):
    return [{k:o[k] for k in ('id','descripcion','fuente_ref')} for o in plan['activas']]
