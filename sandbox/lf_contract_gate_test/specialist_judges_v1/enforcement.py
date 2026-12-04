"""Consumer-side binding projection; local candidate, not an authority provider.
Reuse the V2.6 gate and readback. A trusted adapter must resolve the live
operation/step binding and the current candidate/catalog before consumption.
No caller/model-supplied 'active' flag is proof of authority.
"""
from catalogo import digest, nonempty
from selector_v2 import require
from puerta_v2_6 import verificar
import copy

MODES={'ACTIVE_ENFORCEMENT','OBSERVE_ONLY','NOT_APPLICABLE'}


def preparar_consumo(ctx, catalogo, identity):
    """Identity is from the consuming operation, not the judge's RAW."""
    require(isinstance(identity,dict) and set(identity)=={'execution_id','operation_code','step_id','action'} and all(nonempty(v) for v in identity.values()),'CONSUMIDOR_IDENTIDAD')
    p={'schema_version':'LF_JUDGE_CONSUMER_SCOPE_CANDIDATE_V2_7','identity':identity,'negocio':ctx['negocio'],'candidate_hash':digest(ctx['candidato']),'context_hash':digest(ctx),'catalog_hash':digest(catalogo)}
    p=copy.deepcopy(p); return dict(p,scope_hash=digest(p))


def validar_binding(scope,binding):
    # This shape is a candidate projection of a resolved operation/step policy,
    # NOT the native schema of lf_operation_step_judge_bindings.
    require(isinstance(binding,dict) and set(binding)=={'scope_hash','source_ref','source_revision','mode','required_criteria','observed_criteria','reason'} and all(nonempty(binding[k]) for k in ('scope_hash','source_ref','source_revision','reason')),'ENF_BINDING_CONTRATO')
    require(binding['scope_hash']==scope['scope_hash'],'ENF_BINDING_SCOPE')
    require(binding['mode'] in MODES,'ENF_BINDING_MODO')
    required=binding['required_criteria']; observed=binding['observed_criteria']
    require(all(isinstance(v,list) and all(nonempty(x) for x in v) and len(v)==len(set(v)) for v in (required,observed)),'ENF_BINDING_CRITERIOS')
    require(not (set(required)&set(observed)),'ENF_BINDING_PARTICION')
    require(bool(required) if binding['mode']=='ACTIVE_ENFORCEMENT' else not required,'ENF_BINDING_OBLIGATORIEDAD')
    require(not observed if binding['mode']=='NOT_APPLICABLE' else True,'ENF_BINDING_NA_CONTRADICCION')
    return binding


def consumir(ctx,catalogo,identity,record,resolver_binding):
    """Evaluate gate for one consuming action. Always preserve content verdict.

    resolver_binding(scope) must be an authenticated live resolver when deployed.
    Here it is a supplied test dependency, with no official effect authority.
    Missing policy does not turn into an advisory or an automatic PASS.
    """
    scope=preparar_consumo(ctx,catalogo,identity)
    # resolve from consumer, NOT from RAW/record, and never store caller authority
    binding=resolver_binding(copy.deepcopy(scope));mode='SIN_BINDING' if binding is None else validar_binding(scope,binding)['mode']
    base={'schema_version':'LF_JUDGE_CONSUMER_RESULT_CANDIDATE_V2_7','scope':scope,'binding':copy.deepcopy(binding),'mode':mode,'record_hash':None,'content_state':'NOT_EVALUATED','structural_state':'NOT_EVALUATED','mandatory_results':[],'observed_results':[],'unbound_results':[],'pending':[],'diagnostic_allowed':True,'effect_authority':False}
    def finish(state,*reasons):
        body={**base,'decision':state,'reasons':list(reasons)};return dict(body,result_hash=digest(body))
    if record is None:
        if mode=='NOT_APPLICABLE':return finish('PUERTA_NO_APLICABLE','EXCLUSION_POR_BINDING_EXPLICITO')
        if mode=='SIN_BINDING':return finish('SIN_AUTORIDAD_VERIFICADA','BINDING_ACTUAL_AUSENTE')
        return finish('PENDIENTE_EVALUACION','RECIBO_OBLIGATORIO_PARA_EVALUAR')
    r=verificar(record)
    require(r['run_id']==identity['execution_id'],'ENF_RUN_IDENTIDAD')
    require(r['base']['contexto']==ctx and r['base']['catalogo']==catalogo,'ENF_CANDIDATO_O_CATALOGO_OBSOLETO')
    inner=r['registro'];cons=inner['consolidado'];base.update(record_hash=r['record_hash'],content_state=cons['estado'],structural_state='VALIDATED_LOCAL')
    active={o['id'] for o in inner['plan']['activas']}; results={x['obligacion_id']:x for x in cons['resultados']}
    base['pending']=sorted(active-set(results));
    # The complete criterion inventory is in the sealed request, not in the model's selected subset.
    universe={x['id'] for x in r['base']['gate']['criterion_request']['rubrica']}
    mapping=inner['bindings'];required=set(binding['required_criteria']) if binding else set();observed=set(binding['observed_criteria']) if binding else set()
    require((required|observed)<=universe,'ENF_CRITERIO_FUERA_RUBRICA')
    active_criteria={mapping[o]['criterio_id'] for o in active}
    # Missing/hidden required current criterion cannot be silently declared N/A or deferred.
    absent=sorted(required-active_criteria)
    for oid in sorted(active):
        row={'obligation_id':oid,'criterion_id':mapping[oid]['criterio_id'],'verdict':results.get(oid,{}).get('veredicto','PENDING')}
        base['mandatory_results' if row['criterion_id'] in required else ('observed_results' if row['criterion_id'] in observed else 'unbound_results')].append(row)
    if mode=='SIN_BINDING':return finish('SIN_AUTORIDAD_VERIFICADA','BINDING_ACTUAL_AUSENTE')
    if mode=='NOT_APPLICABLE':return finish('PUERTA_NO_APLICABLE','EXCLUSION_POR_BINDING_EXPLICITO')
    if absent:return finish('SELECCION_INCOMPATIBLE','CRITERIO_REQUERIDO_NO_ACTIVO:'+','.join(absent))
    if active_criteria-(required|observed):return finish('SIN_AUTORIDAD_VERIFICADA','BINDING_COBERTURA_INCOMPLETA')
    if base['pending'] or cons['jueces_pendientes'] or cons['sin_cobertura']:
        return finish('PENDIENTE_EVALUACION','JUICIO_INCOMPLETO')
    if mode=='OBSERVE_ONLY':return finish('SOLO_OBSERVACION','VEREDICTO_CONSERVADO_SIN_ENFORCEMENT')
    if cons['conflictos']:return finish('BLOQUEO_ACCION','CLAIMS_EN_CONFLICTO')
    blocking=[x['obligation_id']+':'+x['verdict'] for x in base['mandatory_results'] if x['verdict']!='PASS']
    if blocking:return finish('BLOQUEO_ACCION',*blocking)
    return finish('SIN_BLOQUEO_EN_PUERTA_CANDIDATA','OBLIGACIONES_VINCULADAS_SATISFECHAS')


def consumir_readback(banco,ctx,catalogo,identity,resolver_binding):
    """Use V2.6 normalized children readback, no new store. No effect executed."""
    return consumir(ctx,catalogo,identity,banco.recuperar(identity['execution_id']),resolver_binding)
