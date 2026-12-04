"""Candidate V1. No writer, promotion or authentication; governed adapters required."""
import copy
import re
from catalogo import digest, nonempty
from selector_v2 import validar, require
from aplicabilidad import planificar, obligaciones_activas


def consolidar(req, raw_selection, ctx, raw_etapas, catalogo,
                ejecuciones, evidencias, claims):
    """All inputs except raw selection are trusted snapshots from governed adapters.
    ejecuciones: verified execution records (not caller/model-supplied attestations).
    evidencias: ref -> {hash, tipo}; claims: obligation -> comparable claim IDs.
    """
    plan=planificar(ctx,raw_etapas)
    negocio=ctx['negocio']; obligaciones=obligaciones_activas(plan)
    required_evidence={o['id']:set(o['evidencia_requerida']) for o in plan['activas']}
    sel = validar(req, raw_selection, ctx, raw_etapas, catalogo)
    require(isinstance(ejecuciones,list) and isinstance(evidencias,dict) and isinstance(claims,dict),'CONSOLIDACION_CONTRATO')
    obs = {o['id'] for o in obligaciones}
    require(set(claims)==obs and all(isinstance(v,list) and all(nonempty(x) for x in v) and len(v)==len(set(v)) for v in claims.values()),'CLAIMS_CONTRATO')
    judges={j['codigo']:j for j in catalogo['candidatos']}
    selected={a['codigo']:a for a in sel['selecciones']}
    seen=set(); runs=set(); results=[]; assertions={}; gaps=[]
    for run in ejecuciones:
        require(isinstance(run,dict) and set(run)=={'execution_id','selection_hash','source_hash','verified','raw','raw_hash','evidence_snapshot_hash','claims_snapshot_hash'},'EJECUCION_CONTRATO')
        require(nonempty(run['execution_id']) and run['execution_id'] not in runs and run['verified'] is True,'EJECUCION_NO_VERIFICADA_O_DUPLICADA')
        runs.add(run['execution_id'])
        require(run['selection_hash']==sel['receipt_hash'] and run['raw_hash']==digest(run['raw']) and run['evidence_snapshot_hash']==digest(evidencias) and run['claims_snapshot_hash']==digest(claims),'EJECUCION_HASH')
        j=run['raw']; require(isinstance(j,dict) and set(j)=={'schema_version','codigo','version','descriptor_hash','candidato_hash','resultados'},'JUICIO_CONTRATO')
        require(j['schema_version']=='LF_SPECIALIST_JUDGMENT_V1' and nonempty(j['codigo']) and j['codigo'] in selected,'JUEZ_NO_SELECCIONADO')
        code=j['codigo']; a=selected[code]; definition=judges[code]
        require(code not in seen,'JUICIO_DUPLICADO'); seen.add(code)
        require(type(j['version']) is int and j['version']==a['version'] and j['descriptor_hash']==a['descriptor_hash'] and j['candidato_hash']==sel['candidato_hash'] and run['source_hash']==definition['fuente_hash'],'JUICIO_IDENTIDAD')
        expected={c['obligacion_id']:c['dimension'] for c in a['cobertura']}; got=set()
        require(isinstance(j['resultados'],list),'JUICIO_RESULTADOS')
        for item in j['resultados']:
            require(isinstance(item,dict) and set(item)=={'obligacion_id','dimension','veredicto','motivo','evidencias','claims'},'VEREDICTO_CONTRATO')
            oid=item['obligacion_id']; require(nonempty(oid) and oid in expected and oid not in got and item['dimension']==expected[oid],'VEREDICTO_COBERTURA'); got.add(oid)
            v=item['veredicto']; require(v in ('PASS','FAIL','REVIEW','BLOCKED') and nonempty(item['motivo']),'VEREDICTO_INVALIDO')
            refs=item['evidencias']; require(isinstance(refs,list),'EVIDENCIA_CONTRATO'); kinds=set(); refs_seen=set()
            for ref in refs:
                require(isinstance(ref,dict) and set(ref)=={'ref','hash'} and nonempty(ref['ref']) and ref['ref'] not in refs_seen,'EVIDENCIA_CONTRATO'); refs_seen.add(ref['ref'])
                ev=evidencias.get(ref['ref']); require(isinstance(ev,dict) and nonempty(ev.get('tipo')) and isinstance(ev.get('hash'),str) and re.fullmatch(r'[0-9a-f]{64}',ev['hash']) and ev['hash']==ref['hash'] and ev.get('candidato_hash')==sel['candidato_hash'] and ev.get('negocio')==negocio and isinstance(ev.get('obligaciones'),list) and oid in ev['obligaciones'],'EVIDENCIA_NO_VERIFICADA'); kinds.add(ev['tipo'])
            require(v not in ('PASS','FAIL') or bool(refs),'VEREDICTO_SIN_EVIDENCIA')
            if v=='PASS': require(required_evidence[oid]<=kinds,'PASS_EVIDENCIA_INCOMPLETA')
            require(isinstance(item['claims'],list),'CLAIM_CONTRATO'); cs=set()
            for claim in item['claims']:
                require(isinstance(claim,dict) and set(claim)=={'id','valor'} and nonempty(claim['id']) and claim['id'] in claims[oid] and claim['id'] not in cs and type(claim['valor']) is bool and bool(refs),'CLAIM_NO_AUTORIZADO'); cs.add(claim['id'])
                assertions.setdefault(claim['id'],[]).append({'juez':code,'obligacion':oid,'valor':claim['valor']})
            if v=='PASS': require(cs==set(claims[oid]),'CLAIM_OMITIDO')
            results.append({'juez':code,'execution_id':run['execution_id'],'raw_hash':run['raw_hash'],**copy.deepcopy(item)})
        require(got==set(expected),'JUICIO_COBERTURA_INCOMPLETA')
    gaps=sorted(set(selected)-seen)
    conflicts=[{'id':k,'afirmaciones':sorted(v,key=lambda x:(x['juez'],x['obligacion']))} for k,v in sorted(assertions.items()) if len({x['valor'] for x in v})>1]
    counts={v:sum(r['veredicto']==v for r in results) for v in ('PASS','FAIL','REVIEW','BLOCKED')}
    # Fail closed; preserve every reason. No score or authorization, no guessing semantic agreement.
    if counts['FAIL']: state='FAILED'
    elif gaps or sel['sin_cobertura'] or counts['BLOCKED']: state='BLOCKED'
    elif conflicts or counts['REVIEW']: state='REVIEW_REQUIRED'
    elif results and counts['PASS']==len(obligaciones): state='PASSED'
    else: state='BLOCKED'
    out={'schema_version':'LF_JUDGE_CONSOLIDATION_V2','selection_hash':sel['receipt_hash'],'plan_hash':plan['plan_hash'],'etapas_evaluadas':plan['etapas'],'diferidas':copy.deepcopy(plan['diferidas']),'excluidas':copy.deepcopy(plan['excluidas']),'alcance_veredicto':'SOLO_ETAPAS_SELECCIONADAS','negocio':negocio,'candidato_hash':sel['candidato_hash'],'evidence_snapshot_hash':digest(evidencias),'claims_snapshot_hash':digest(claims),'estado':state,'conteos':counts,'jueces_pendientes':gaps,'sin_cobertura':copy.deepcopy(sel['sin_cobertura']),'conflictos':conflicts,'resultados':sorted(results,key=lambda x:(x['juez'],x['obligacion_id'])),'autoridad_ejecucion':False}
    out['receipt_hash']=digest(out)
    return out
