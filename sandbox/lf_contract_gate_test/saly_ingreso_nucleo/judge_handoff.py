"""Fase 1: preparar evidencia, sin invocar LLM ni escribir/promover. Los callbacks
nativos siguen pendientes. El contrato local no sustituye el JSON de #4673."""
from saly_ingreso import canonical, digest, require, is_sha
import copy
RUBRIC={'CAL_ACCIONABLE','CAL_ALCANCE','CAL_CLARIDAD','COH_EFECTO','COH_TEXTO_CONDICION','SEM_NO_CONTRADICE','SEM_NO_DUPLICA'}

def nonempty(x):return isinstance(x,str) and bool(x.strip())

def validate_readback(package,readback):
    require(isinstance(package,dict) and isinstance(readback,dict),'SALY_JUDGE_SOURCE_INVALID','package/readback shape')
    require(readback.get('regla')==package.get('codigo') and readback.get('estado')=='CANDIDATA' and type(readback.get('version')) is int and readback['version']==package.get('version_anterior',0)+1,'SALY_JUDGE_SOURCE_INVALID','candidate readback identity')
    require(is_sha(readback.get('hash_paquete')) and is_sha(readback.get('hash_version')) and readback.get('conteo_pruebas')==len(package.get('pruebas',[])),'SALY_JUDGE_SOURCE_INVALID','official package hash/version/count')
    require(readback.get('ficha')=={k:v for k,v in package.items() if k!='pruebas'} and readback.get('pruebas')==package.get('pruebas'),'SALY_JUDGE_CONTENT_MISMATCH','candidate ficha/vector content differs from official readback')

def freeze(package,readback,*,execution_id,producer_call_ref,context,mode='CONTEXTO_ACTUAL'):
    """Readback actual del resolvedor autorizado; context contiene fuentes y comparación
    congeladas, no razonamiento productor ni veredicto sugerido. Sin invocación real."""
    validate_readback(package,readback)
    require(nonempty(execution_id) and nonempty(producer_call_ref),'SALY_JUDGE_RUN_UNBOUND','execution and producer call required')
    require(isinstance(context,dict) and set(context)=={'source_refs','scope','comparison_rules','rubric_ref'} and isinstance(context['source_refs'],list) and bool(context['source_refs']) and all(nonempty(x) for x in context['source_refs']) and nonempty(context['scope']) and context['scope']==package['alcance'] and isinstance(context['comparison_rules'],list) and nonempty(context['rubric_ref']),'SALY_JUDGE_CONTEXT_INVALID','source/scope/comparison/rubric context required')
    require(mode in ('CONTEXTO_ACTUAL','INDEPENDIENTE'),'SALY_JUDGE_SOURCE_INVALID','judge mode')
    body={'schema_version':'1.1','execution_id':execution_id,'producer_call_ref':producer_call_ref,'regla':readback['regla'],'version':readback['version'],'hash_paquete':readback['hash_paquete'],'hash_version':readback['hash_version'],'conteo_pruebas':readback['conteo_pruebas'],'paquete':copy.deepcopy(package),'context':copy.deepcopy(context),'context_sha256':digest(canonical(context)),'rubrica_codigos':sorted(RUBRIC),'modo':mode}
    return {'body':body,'transport_sha256':digest(canonical(body)),'status':'WAITING_NATIVE_JUDGE'}

def registration_payload(frozen,receipt,resolve_trusted_receipt,resolve_current_candidate=None):
    """Devuelve sólo JSON p del registro existente. No es autorización de promoción."""
    require(isinstance(frozen,dict) and isinstance(frozen.get('body'),dict) and frozen.get('status')=='WAITING_NATIVE_JUDGE','SALY_JUDGE_SOURCE_INVALID','frozen envelope')
    b=frozen['body'];require(digest(canonical(b))==frozen.get('transport_sha256'),'SALY_HASH_MISMATCH','frozen transport changed')
    require(callable(resolve_trusted_receipt) and callable(resolve_current_candidate),'SALY_JUDGE_RECEIPT_UNVERIFIED','native receipt/current candidate resolver not connected')
    require(isinstance(receipt,dict) and nonempty(receipt.get('evidencia_ref')) and resolve_trusted_receipt(receipt['evidencia_ref'])==receipt,'SALY_JUDGE_RECEIPT_UNVERIFIED','native receipt not independently resolved')
    require(receipt.get('execution_id')==b['execution_id'] and receipt.get('producer_call_ref')==b['producer_call_ref'] and receipt.get('transport_sha256')==frozen['transport_sha256'] and receipt.get('context_sha256')==b['context_sha256'],'SALY_JUDGE_RUN_UNBOUND','receipt execution/producer/context drift')
    require(receipt.get('modo')==b['modo'],'SALY_SELF_JUDGE','receipt mode differs from frozen mode')
    if b['modo']=='INDEPENDIENTE':
        require(receipt.get('revisor_es_productor') is False and type(receipt.get('llamadas_modelo')) is int and receipt['llamadas_modelo']==1 and nonempty(receipt.get('reviewer_call_ref')) and receipt['producer_call_ref']!=receipt['reviewer_call_ref'] and receipt.get('independence_status')=='PROVEN','SALY_SELF_JUDGE','native separate call missing')
    else:
        require(receipt.get('revisor_es_productor') is True and type(receipt.get('llamadas_modelo')) is int and receipt['llamadas_modelo']==0 and receipt.get('independence_status')=='NOT_CLAIMED' and nonempty(receipt.get('evaluation_ref')),'SALY_SELF_JUDGE','current-context component provenance invalid')
    require(receipt.get('regla')==b['regla'] and receipt.get('version')==b['version'] and receipt.get('hash_evaluado')==b['hash_paquete'],'SALY_HASH_MISMATCH','receipt candidate drift')
    current=resolve_current_candidate(b['regla'],b['version']);validate_readback(b['paquete'],current)
    require(current['hash_paquete']==b['hash_paquete'] and current['hash_version']==b['hash_version'],'SALY_HASH_MISMATCH','official candidate changed after judge')
    require(receipt.get('evaluation_valid') is True,'SALY_JUDGE_EVAL_INVALID','material evaluation failure cannot be normalized to pass')
    require(receipt.get('promotion_authorized') is False,'SALY_JUDGE_AUTHORITY_OVERREACH','Fase 1/3 certification does not grant promotion')
    scores=receipt.get('puntajes');require(isinstance(scores,dict) and set(scores)==RUBRIC,'SALY_JUDGE_RUBRIC_INVALID','seven codes required')
    for score in scores.values():
        require(isinstance(score,dict) and type(score.get('puntaje')) in (float,int) and 0<=score['puntaje']<=1 and (score['puntaje']==1 or isinstance(score.get('observacion'),str) and len(score['observacion'])>=10),'SALY_JUDGE_RUBRIC_INVALID','score or observation')
    require(receipt.get('veredicto') in ('PASS','DEVOLVER') and nonempty(receipt.get('juez')),'SALY_JUDGE_RUBRIC_INVALID','verdict/identity')
    return {k:copy.deepcopy(receipt[k]) for k in ('regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref')}
