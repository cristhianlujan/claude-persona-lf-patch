"""Canonical input, compiled without reference to historic SQL.
The historical importer and publisher are separate; source currentness must
be established by the native connector/approved resolver, not inferred here.
"""
import copy,json,re
from decimal import Decimal
from pathlib import Path
from saly_ingreso import canonical,digest,manifest,integrity,require,source_gate,ast_shape,generate,is_sha,GateError
from compiler import normalize_pack,validate_metadata,check_guard

# Actual catalog observed 01/12/2026; historical replay uses only these rows.
HISTORICAL_CATALOG=[{'naturaleza':nat,'familia':None,'forma':shape,'codigo':code,'estado':'ACTIVA'} for nat,shape,codes in [('CONDUCTA','CATEGORICA',['SE_CUMPLE','NO_SE_CUMPLE']),('CONDUCTA','UMBRAL',['BAJO_EL_LIMITE','EN_EL_LIMITE','SOBRE_EL_LIMITE']),('DEFINICION','TODAS',['VALOR_TIPICO','VALOR_BORDE'])] for code in codes]

def walk(a):
    yield a
    for k in ('izq','der'):
        if k in a:yield from walk(a[k])

def shape(a):
    ast_shape(a)
    return 'UMBRAL' if any(x.get('op') in ('>','>=','<','<=') and any('param' in y for y in walk(x)) for x in walk(a)) else 'CATEGORICA'

def resolve_cases(a,catalog):
    # Backward compatibility with the old local unit tests, never used for live input.
    if isinstance(catalog,dict):return set(catalog.get(a['naturaleza'],[]))
    require(isinstance(catalog,list),'SALY_CASE_INVALID','catalog unavailable')
    f=shape(a['condicion'])
    codes={x['codigo'] for x in catalog if x['estado']=='ACTIVA' and x['naturaleza']==a['naturaleza'] and x['familia'] in (None,a['familia']) and x['forma'] in ('TODAS',f)}
    require(codes,'SALY_CASE_INVALID','no matching catalog rows');return codes

BASE_FIELDS={'schema_version','producto','modulo','perfil','fuente','decisiones','autoridades','packs','metadata','preconditions','postconditions','parametros_existentes','predecesoras','solution_ref','migration_logical_name','migration_version','historical_only'}

def verify_input(b,observed_source=None,source_bytes=None):
    require(isinstance(b,dict) and set(b)==BASE_FIELDS and b['schema_version']=='1.0' and b['producto']=='SALY','SALY_SCHEMA_INVALID','batch fields/version')
    require(isinstance(b['modulo'],str) and re.fullmatch(r'[A-Z][A-Z0-9_]+',b['modulo']) and b['perfil'] in ('PRODUCTO','UI'),'SALY_SCHEMA_INVALID','module/profile')
    require(type(b['historical_only']) is bool,'SALY_SCHEMA_INVALID','historical flag')
    src=b['fuente'];require(isinstance(src,dict) and set(src)=={'documento_id','version','sha256'} and all(isinstance(src[k],str) and src[k] for k in src) and is_sha(src['sha256']),'SALY_SOURCE_STALE','missing source identity')
    if not b['historical_only']:
        require(isinstance(observed_source,dict) and isinstance(source_bytes,bytes),'SALY_SOURCE_STALE','independent source readback unavailable')
        source_gate(src,observed_source);require(digest(source_bytes)==src['sha256'],'SALY_SOURCE_STALE','source bytes mismatch')
    require(isinstance(b['decisiones'],list) and b['decisiones'] and all(isinstance(x,str) and re.fullmatch(r'D-\d+',x) for x in b['decisiones']),'SALY_SCHEMA_INVALID','decisions')
    require(len(set(b['decisiones']))==len(b['decisiones']),'SALY_SCHEMA_INVALID','duplicate decisions')
    require(isinstance(b['autoridades'],list) and b['autoridades'],'SALY_SCHEMA_INVALID','authorities')
    auth={}
    for x in b['autoridades']:
        require(isinstance(x,dict) and set(x)=={'codigo','tipo','estado','decisiones'} and x['tipo'] in ('DECISION_DUENO','ANALISIS') and isinstance(x['decisiones'],list) and x['decisiones'] and all(isinstance(d,str) for d in x['decisiones']) and set(x['decisiones'])<=set(b['decisiones']) and isinstance(x['codigo'],str) and x['codigo'] not in auth,'SALY_AUTHORITY_INVALID','authority identity')
        require((x['tipo']=='DECISION_DUENO' and x['estado']=='CERRADA') or (x['tipo']=='ANALISIS' and x['estado']=='SIN_PROBAR'),'SALY_AUTHORITY_INVALID','open/unproven authority state')
        auth[x['codigo']]=x
    require(isinstance(b['packs'],list) and b['packs'],'SALY_SCHEMA_INVALID','empty pack')
    packs=[]
    for item in b['packs']:
        require(isinstance(item,dict) and set(item)=={'codigo','paquete'} and isinstance(item['paquete'],dict),'SALY_SCHEMA_INVALID','pack envelope')
        a=normalize_pack(item['paquete']);require(item['codigo']==a.get('codigo') and a.get('autoridad') in auth,'SALY_AUTHORITY_INVALID','code or authority not in source')
        # Existing historical technical defaults are not represented as owner decisions.
        packs.append(a)
    validate_metadata(b['metadata'])
    for r in b['metadata']:
        if r['table']=='nucleo_autoridades':require(r['values']['codigo'] in auth and auth[r['values']['codigo']]['tipo']==r['values']['tipo'],'SALY_AUTHORITY_INVALID','metadata authority inconsistent')
    for k in ('preconditions','postconditions'):
        require(isinstance(b[k],list),'SALY_SCHEMA_INVALID','guard list');[check_guard(g) for g in b[k]]
    require(isinstance(b['predecesoras'],list) and all(isinstance(x,str) and re.fullmatch(r'[a-z0-9_]+',x) for x in b['predecesoras']) and len(set(b['predecesoras']))==len(b['predecesoras']),'SALY_REPLAY_MISSING','logical predecessor list')
    require(isinstance(b['parametros_existentes'],dict),'SALY_SCHEMA_INVALID','parameter snapshot')
    require(isinstance(b['solution_ref'],str) and re.fullmatch(r'saly-[a-z0-9-]+',b['solution_ref']) and isinstance(b['migration_logical_name'],str) and re.fullmatch(r'lf_saly_nucleo_[a-z0-9_]+',b['migration_logical_name']) and isinstance(b['migration_version'],str) and re.fullmatch(r'\d{14}',b['migration_version']),'SALY_SCHEMA_INVALID','artifact names')
    return packs

def numeric_params(b):
    params={}
    def add(k,v):
        require(isinstance(v,dict) and set(v)=={'value','value_type','value_status'} and v['value_status']=='REAL','SALY_PARAM_MISSING',k)
        require(k not in params,'SALY_PARAM_MISSING','duplicate '+k)
        try:
            val=Decimal(str(v['value'])) if v['value_type'] in ('INTEGER','DECIMAL','NUMERIC') else v['value']
        except (ValueError,TypeError,ArithmeticError) as exc:
            raise GateError('SALY_PARAM_MISSING',k+': invalid numeric value') from exc
        require(not isinstance(val,Decimal) or (val.is_finite() and (v['value_type']!='INTEGER' or val==val.to_integral_value())),'SALY_PARAM_MISSING',k+': non-finite/non-integer')
        params[k]=val
    for k,v in b['parametros_existentes'].items():add(k,v)
    for row in b['metadata']:
        if row['table']=='config_global':
            v=row['values'];add(v['scope']+'.'+v['config_key'],{'value':v['config_value'],'value_type':v['value_type'],'value_status':v['value_status']})
    return params

def compile_batch(b,catalog,observed_source=None,source_bytes=None):
    packs=verify_input(b,observed_source,source_bytes)
    logical=b['migration_logical_name']; solution=b['solution_ref']; stem=logical.removeprefix('lf_')
    paths=[f"supabase/migrations/{b['migration_version']}_{logical}.sql",f"sandbox/lf_contract_gate_test/nucleo_ci/{stem.removesuffix('_v1')}_vectores_v1.json",f"sandbox/lf_contract_gate_test/changesets/{solution}.json"]
    outputs,tag=generate(packs,b['metadata'],paths,solution,catalog,numeric_params(b),b['preconditions'],b['postconditions'],'legacy_motor' if b['modulo']=='MOTOR_ABONOS' and b['historical_only'] else 'canonical')
    return outputs,tag
