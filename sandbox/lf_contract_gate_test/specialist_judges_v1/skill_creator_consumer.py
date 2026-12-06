"""Skill Creator adapter to the existing V2.7 engine.
Scope, policy, source bytes and material MUST come from trusted readback.
This candidate does not authenticate them or grant effect authority.
Only native verdicts and reasons enter through the RAW result.
"""
import hashlib,json
from catalogo import catalogo,digest,nonempty
from aplicabilidad import preparar_etapas
from selector_v2 import preparar as seleccionar,require
from proyeccion import indexar
from puerta_v2_6 import preparar,habilitar,registrar
from enforcement import consumir

CODE='JUDGE_CONTRATO_SKILL_LF'
PRE='pre_write_execution_binding_gate'
POST='contract_judge'

def prepare_native(scope,policy,source,material):
    require(isinstance(scope,dict) and set(scope)=={'execution_id','operation_code','step_id','business','candidate','scope_ref','policy_revision','prior_prewrite_receipt'},'SKILL_JUDGE_SCOPE')
    step=scope['step_id'];candidate=scope['candidate']
    require(scope['operation_code']=='CREACION_SKILL_LF' and step in (PRE,POST) and scope['business'] in ('LF','SALY') and all(nonempty(scope[k]) for k in ('execution_id','scope_ref','policy_revision')),'SKILL_JUDGE_SCOPE')
    require(isinstance(candidate,dict) and set(candidate)=={'target_code','write_plan_hash','source_revision'} and all(nonempty(v) for v in candidate.values()),'SKILL_JUDGE_CANDIDATE')
    require(policy['judge_code']==CODE and policy['operation_code']==scope['operation_code'] and policy['engine']=='V2.7','SKILL_JUDGE_POLICY')
    rows=indexar(source,CODE); cs=policy['criteria']; by={x['id']:x for x in cs}
    require(len(by)==len(cs) and set(by)==set(rows) and all(x['dimension']==rows[i]['dimension'] and x['consumer_step'] in (PRE,POST) and x['required_evidence'] and len(set(x['required_evidence']))==len(x['required_evidence']) for i,x in by.items()),'SKILL_JUDGE_RUBRIC_POLICY_DRIFT')
    required={i for i,x in by.items() if x['consumer_step']==step}
    require(bool(required),'SKILL_JUDGE_REQUIRED_EMPTY')
    prior=scope['prior_prewrite_receipt']
    if step==PRE:
        require(prior is None,'SKILL_JUDGE_PREWRITE_PRIOR_INVALID')
    else:
        require(isinstance(prior,dict) and prior.get('receipt_hash')==digest({k:v for k,v in prior.items() if k!='receipt_hash'}) and prior.get('execution_id')==scope['execution_id'] and prior.get('step_id')==PRE and prior.get('candidate_hash')==digest(candidate) and prior.get('policy_hash')==digest(policy) and prior.get('decision')=='SIN_BLOQUEO_EN_PUERTA_CANDIDATA','SKILL_JUDGE_PREWRITE_RECEIPT_REQUIRED')
    stage='CONSTRUCCION' if step==PRE else 'VERIFICACION'
    stages=[{'id':stage,'descripcion':step,'estado':'REQUERIDA','fuente_ref':scope['scope_ref']}]
    if step==PRE:
        stages.append({'id':'VERIFICACION','descripcion':POST,'estado':'POSTERIOR','fuente_ref':scope['scope_ref']})
    ctx={'negocio':scope['business'],'candidato':candidate,'alcance_ref':scope['scope_ref']+'|policy:'+digest(policy),'etapas':stages,'obligaciones':[{'id':i,'descripcion':rows[i]['criterio'],'fuente_ref':scope['scope_ref'],'etapas':[stage],'exigible_ahora':True,'aplicabilidad':'APLICA','motivo':'Obligación del consumidor fijada por política, no por RAW','activador':step,'evidencia_requerida':by[i]['required_evidence']} for i in sorted(required)]}
    stage_raw=json.dumps({'schema_version':'LF_JUDGE_STAGE_RESULT_V2','request_hash':preparar_etapas(ctx)['request_hash'],'etapas':[stage],'motivo':'Etapa fijada por el consumidor de la operación'})
    h=hashlib.sha256(source).hexdigest();ref='rubric:sha256:'+h
    d={'schema_version':'LF_JUDGE_DESCRIPTOR_V1','proposito':'Evaluar calidad material de la construcción de skills','especialidad':'SKILLS','activacion':['Construcción y verificación de skill'],'exclusion':['Promoción o escritura por el juez'],'dimensiones':sorted({r['dimension'] for r in rows.values()}),'evidencia_requerida':['Evidencia material por criterio']}
    cat=catalogo([{'codigo':CODE,'version':1,'tipo':'ESPECIALIZADO','estado':'VIGENTE','descriptor':d,'descriptor_hash':digest(d),'fuente_ref':ref,'fuente_revision':scope['policy_revision'],'fuente_hash':h}],{ref:{'revision':scope['policy_revision'],'hash':h,'vigente':True,'contrato_disponible':True}})
    j=seleccionar(ctx,stage_raw,cat);descriptor=cat['candidatos'][0]
    rawj=json.dumps({'schema_version':'LF_JUDGE_SELECTION_RESULT_V2','request_hash':j['request_hash'],'asignaciones':[{'codigo':CODE,'version':1,'descriptor_hash':descriptor['descriptor_hash'],'cobertura':[{'obligacion_id':i,'dimension':rows[i]['dimension'],'senal':d['activacion'][0],'motivo':'Juez fijado por binding del consumidor'} for i in sorted(required)]}],'sin_cobertura':[]})
    anchors={i:[i] for i in required}
    gate=preparar(ctx,stage_raw,cat,j,rawj,source,anchors)
    decisions=[]
    for i in rows:
        if i in required:
            state,facet_stage,reason,types='APLICA',stage,'Criterio obligatorio actual',by[i]['required_evidence']
        elif step==PRE:
            state,facet_stage,reason,types='DIFERIDA','VERIFICACION','Verificación después de escritura',by[i]['required_evidence']
        else:
            state,facet_stage,reason,types='NO_APLICA',stage,'Evaluado por recibo previo exacto; no se reevalúa ni se convierte en PASS nuevo',[]
        decisions.append({'criterio':i,'facetas':[{'id':'ACTUAL','estado':state,'etapa':facet_stage,'faceta':rows[i]['criterio'],'motivo':reason,'activador':by[i]['consumer_step'],'evidencia_requerida':types}]})
    rawcriteria=json.dumps({'schema_version':'LF_JUDGE_FULL_RUBRIC_RESULT_CANDIDATE_V2_5','request_hash':gate['criterion_request']['request_hash'],'decisiones':decisions})
    ready=habilitar(ctx,stage_raw,cat,j,rawj,source,anchors,gate,rawcriteria); p=ready['package']
    evidence={}; refs=[]
    for m in material:
        require(isinstance(m,dict) and set(m)=={'ref','tipo','source_ref','content','criteria'} and all(nonempty(m[k]) for k in ('ref','tipo','source_ref')) and m['ref'] not in evidence and isinstance(m['criteria'],list) and m['criteria'] and len(set(m['criteria']))==len(m['criteria']) and set(m['criteria'])<=required and m['content'] is not None,'SKILL_JUDGE_MATERIAL_INVALID')
        h=digest({'source_ref':m['source_ref'],'content':m['content']})
        ev={'hash':h,'tipo':m['tipo'],'candidato_hash':p['selection']['candidato_hash'],'negocio':scope['business'],'obligaciones':[i+'::ACTUAL' for i in sorted(m['criteria'])]}
        evidence[m['ref']]=ev;refs.append({'ref':m['ref'],'source_ref':m['source_ref'],**ev})
    request={'schema_version':'LF_SKILL_NATIVE_JUDGE_REQUEST_CANDIDATE_V1','identity':{'execution_id':scope['execution_id'],'operation_code':scope['operation_code'],'step_id':step,'action':'github_write' if step==PRE else 'contract_judge'},'judge':CODE,'version':1,'descriptor_hash':descriptor['descriptor_hash'],'candidate_hash':p['selection']['candidato_hash'],'policy_hash':digest(policy),'policy_revision':scope['policy_revision'],'projection':p['proyeccion'][0],'evidence_snapshot_hash':digest(evidence),'material_refs':sorted(refs,key=lambda x:x['ref']),'prior_prewrite_receipt_hash':prior['receipt_hash'] if prior else None}
    request=dict(request,request_hash=digest(request))
    return {'request':request,'ctx':ctx,'stage_raw':stage_raw,'catalog':cat,'j':j,'rawj':rawj,'anchors':anchors,'gate':gate,'rawcriteria':rawcriteria,'ready':ready,'evidence':evidence,'required':sorted(required)}

def evaluate_native(scope,policy,source,material,raw):
    a=prepare_native(scope,policy,source,material);r=a['request'];p=a['ready']['package']
    require(isinstance(raw,dict) and set(raw)=={'request_hash','judgment'} and raw['request_hash']==r['request_hash'],'SKILL_JUDGE_NATIVE_REQUEST_MISMATCH')
    j=raw['judgment'];claims={o['id']:[] for o in p['plan']['activas']}
    runs=[{'execution_id':scope['execution_id']+':'+scope['step_id']+':native-judgment','selection_hash':p['selection']['receipt_hash'],'source_hash':a['catalog']['candidatos'][0]['fuente_hash'],'verified':True,'raw':j,'raw_hash':digest(j),'evidence_snapshot_hash':digest(a['evidence']),'claims_snapshot_hash':digest(claims),'projection_hash':p['proyeccion'][0]['projection_hash']}]
    # 'verified' is the candidate adapter precondition, not an authentication or independent LLM claim.
    rec=registrar(scope['execution_id'],a['ctx'],a['stage_raw'],a['catalog'],a['j'],a['rawj'],source,a['anchors'],a['gate'],a['rawcriteria'],a['ready']['receipt'],runs,a['evidence'],claims)
    def binding(s):
        return {'scope_hash':s['scope_hash'],'source_ref':scope['scope_ref'],'source_revision':scope['policy_revision'],'mode':'ACTIVE_ENFORCEMENT','required_criteria':a['required'],'observed_criteria':[],'reason':'Exact candidate consumer policy; not a live authority grant'}
    out=consumir(a['ctx'],a['catalog'],r['identity'],rec,binding)
    receipt={'schema_version':'LF_SKILL_V27_RECEIPT_CANDIDATE_V1','execution_id':scope['execution_id'],'step_id':scope['step_id'],'candidate_hash':r['candidate_hash'],'policy_hash':r['policy_hash'],'request_hash':r['request_hash'],'record_hash':rec['record_hash'],'evidence_snapshot_hash':r['evidence_snapshot_hash'],'raw_hash':digest(j),'decision':out['decision'],'content_state':out['content_state'],'required_results':out['mandatory_results'],'effect_authority':False}
    return {'receipt':dict(receipt,receipt_hash=digest(receipt)),'record':rec,'consumer':out}
