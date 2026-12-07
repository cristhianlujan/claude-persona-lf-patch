"""V2.5: etapa primero; inventario completo de la rúbrica elegible después.
La semántica se emite en RAW nativo; este módulo valida cobertura, no verdad semántica.
JUEZ_DATOS usa el lector exacto V1.5 de proyeccion.py. Sin autoridad oficial.
"""
import copy, hashlib
from catalogo import digest, nonempty
from selector_v2 import require, validate_catalog, preparar as preparar_asignacion, validar as validar_asignacion
from aplicabilidad import planificar, preparar_etapas, leer_raw, lista_ids
from proyeccion import indexar, proyectar
import json


def preparar(ctx_base, raw_etapas, catalogo, codigo, fuente, requisitos):
    # ctx_base contiene obligaciones expresas de alcance, NO un subconjunto de la rúbrica.
    etapa = planificar(ctx_base, raw_etapas)
    require(etapa['estado']=='LISTO_PARA_SELECCION','COMPLETA_ETAPA_PENDIENTE')
    j=validate_catalog(catalogo).get(codigo)
    require(j is not None,'COMPLETA_JUEZ_NO_ELEGIBLE')
    require(isinstance(fuente,bytes) and hashlib.sha256(fuente).hexdigest()==j['fuente_hash'],'COMPLETA_FUENTE_HASH')
    rows=indexar(fuente,codigo)
    require(all(r['dimension'] in j['descriptor']['dimensiones'] for r in rows.values()),'COMPLETA_DIMENSION')
    # Anclas explícitas: criterio -> lista de IDs de obligaciones actuales de fuente.
    # No son filtro de inventario; ninguna obligación de alcance puede quedar sin ancla.
    duties={o['id'] for o in etapa['activas']}
    require(isinstance(requisitos,dict) and set(requisitos)<=set(rows) and all(lista_ids(v) and bool(v) and set(v)<=duties for v in requisitos.values()),'COMPLETA_ANCLAS_INVALIDAS')
    require({x for v in requisitos.values() for x in v}==duties,'COMPLETA_ANCLAS_OMITIDAS')
    out={'schema_version':'LF_JUDGE_FULL_RUBRIC_REQUEST_CANDIDATE_V2_5','etapa_hash':etapa['plan_hash'],'candidato_hash':etapa['candidato_hash'],'negocio':ctx_base['negocio'],'candidato':ctx_base['candidato'],'alcance_ref':ctx_base['alcance_ref'],'etapas':etapa['etapas'],'etapas_disponibles':ctx_base['etapas'],'deberes_expresos':etapa['activas'],'catalogo_hash':catalogo['catalogo_hash'],'juez':j,'rubrica':list(rows.values()),'anclas':requisitos,'autoridad_ejecucion':False}
    out=copy.deepcopy(out);out['request_hash']=digest(out);return out


def validar(req, raw, ctx_base, raw_etapas, catalogo, codigo, fuente, requisitos):
    require(req==preparar(ctx_base,raw_etapas,catalogo,codigo,fuente,requisitos),'COMPLETA_CONTEXTO_OBSOLETO')
    d=leer_raw(raw)
    require(isinstance(d,dict) and set(d)=={'schema_version','request_hash','decisiones'} and d['schema_version']=='LF_JUDGE_FULL_RUBRIC_RESULT_CANDIDATE_V2_5' and d['request_hash']==req['request_hash'],'COMPLETA_RESULTADO')
    require(isinstance(d['decisiones'],list),'COMPLETA_LISTA')
    rows={r['id']:r for r in req['rubrica']}; seen=set(); obs=[]; bindings={}
    active=set(req['etapas']); future={s['id'] for s in req['etapas_disponibles'] if s['estado']=='POSTERIOR'}; stages={s['id'] for s in req['etapas_disponibles']}
    for r in d['decisiones']:
        require(isinstance(r,dict) and set(r)=={'criterio','facetas'} and nonempty(r['criterio']),'COMPLETA_FILA')
        i=r['criterio']; require(i in rows and i not in seen,'COMPLETA_CRITERIO_INVALIDO_O_DUPLICADO');seen.add(i)
        fs=r['facetas']; require(isinstance(fs,list) and bool(fs),'COMPLETA_FACETAS_VACIAS'); states=[]; ids=set(); descr=set()
        for f in fs:
            require(isinstance(f,dict) and set(f)=={'id','estado','etapa','faceta','motivo','activador','evidencia_requerida'} and all(nonempty(f[k]) for k in ('id','estado','etapa','faceta','motivo','activador')) and lista_ids(f['evidencia_requerida']),'COMPLETA_FACETA')
            require(f['id'].isalnum() and f['id'] not in ids and f['faceta'].strip() not in descr,'COMPLETA_FACETA_DUPLICADA');ids.add(f['id']);descr.add(f['faceta'].strip())
            state=f['estado'];states.append(state);stage=f['etapa'];require(state in ('APLICA','NO_APLICA','DIFERIDA','INCIERTA') and stage in stages,'COMPLETA_ESTADO')
            if state=='DIFERIDA': require(stage in future,'COMPLETA_DIFERIMIENTO_INVALIDO')
            else: require(stage in active,'COMPLETA_ETAPA_INVALIDA')
            require(bool(f['evidencia_requerida']) if state in ('APLICA','INCIERTA','DIFERIDA') else not f['evidencia_requerida'],'COMPLETA_EVIDENCIA')
            oid=i+'::'+f['id']; ref=req['juez']['fuente_ref']+'#'+i
            o={'id':oid,'descripcion':f['faceta'],'fuente_ref':ref,'etapas':[stage],'exigible_ahora':state in ('APLICA','INCIERTA'),'aplicabilidad':'APLICA' if state=='DIFERIDA' else state,'motivo':f['motivo'],'activador':f['activador'],'evidencia_requerida':f['evidencia_requerida'] or ['JUSTIFICACION_NO_APLICA']}
            obs.append(o)
            if state=='APLICA': bindings[oid]={'juez':codigo,'criterio_id':i,'faceta':f['faceta'],'fuente_ref':ref}
        require('NO_APLICA' not in states or len(states)==1,'COMPLETA_EXCLUSION_CONTRADICTORIA')
        if i in requisitos: require('APLICA' in states or 'INCIERTA' in states,'COMPLETA_DEBER_ACTUAL_OCULTO')
    require(seen==set(rows),'COMPLETA_CRITERIO_OMITIDO')
    receipt={'schema_version':'LF_JUDGE_FULL_RUBRIC_RECEIPT_CANDIDATE_V2_5','request_hash':req['request_hash'],'raw_hash':digest(raw),'decisiones':sorted(d['decisiones'],key=lambda x:x['criterio']),'criterios_totales':len(rows),'facetas_totales':len(obs),'autoridad_ejecucion':False}
    receipt['receipt_hash']=digest(receipt)
    ctx=copy.deepcopy(ctx_base);ctx['obligaciones']=sorted(obs,key=lambda o:o['id']);ctx['alcance_ref']+='|seleccion_completa:'+receipt['receipt_hash']
    stage_req=preparar_etapas(ctx);stage_raw=json.dumps({'schema_version':'LF_JUDGE_STAGE_RESULT_V2','request_hash':stage_req['request_hash'],'etapas':req['etapas'],'motivo':etapa_motivo(ctx_base,raw_etapas)},ensure_ascii=False)
    plan=planificar(ctx,stage_raw)
    return {'receipt':receipt,'contexto':ctx,'raw_etapas':stage_raw,'plan':plan,'bindings':bindings}


def etapa_motivo(ctx,raw): return planificar(ctx,raw)['motivo']


def preparar_paquete(req,raw,ctx_base,raw_etapas,catalogo,codigo,fuente,requisitos,raw_asignacion=None):
    """Ruta de invocación: siempre reconstruye la cobertura total y la vincula al plan V2.
    Sin cobertura o incertidumbre, conserva diagnóstico; no convierte un parcial en PASS.
    La asignación V2 sigue siendo semántica, nunca generada por esta función.
    """
    out=validar(req,raw,ctx_base,raw_etapas,catalogo,codigo,fuente,requisitos)
    if out['plan']['estado']!='LISTO_PARA_SELECCION': return out
    a=preparar_asignacion(out['contexto'],out['raw_etapas'],catalogo);out['selection_request']=a
    if raw_asignacion is not None:
        s=validar_asignacion(a,raw_asignacion,out['contexto'],out['raw_etapas'],catalogo)
        out['selection']=s;out['proyeccion']=proyectar(a,raw_asignacion,out['contexto'],out['raw_etapas'],catalogo,{codigo:fuente},out['bindings'])
    return out
