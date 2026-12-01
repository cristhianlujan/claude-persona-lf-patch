#!/usr/bin/env python3
"""SALY Phase 1 candidate. Offline package compiler and historical regression.
No network, no DB connection, no publish capability in this candidate.
Historical input is never admission authority for a new PR.
"""
import argparse, copy, hashlib, json, re, sys, os, tempfile
from decimal import Decimal, InvalidOperation
from pathlib import Path
from import_fixture import verify_bundle

class GateError(Exception):
    def __init__(self, code, detail=''):
        self.code=code; self.detail=detail
        super().__init__(f'{code}: {detail}')

def require(ok, code, detail=''):
    if not ok: raise GateError(code,detail)

def canonical(x):
    return json.dumps(x,ensure_ascii=False,sort_keys=True,separators=(',',':'),allow_nan=False).encode('utf-8')

def digest(x): return hashlib.sha256(x).hexdigest()
def is_sha(s): return isinstance(s,str) and bool(re.fullmatch('[0-9a-f]{64}',s))
def manifest(payload,count): return {'sha256':digest(payload),'bytes':len(payload),'count':count}
def integrity(payload,count,m):
    require(manifest(payload,count)==m,'SALY_HASH_MISMATCH','bytes, SHA-256 or count')

def source_gate(source,observed):
    require(all(source.get(k)==observed.get(k) and source.get(k) for k in ('documento_id','version','sha256')) and is_sha(source.get('sha256')),'SALY_SOURCE_STALE','official source identity/version/hash changed')

def resolve_predecessor(logical,paths):
    require(isinstance(logical,str) and re.fullmatch('[a-z0-9_]+',logical),'SALY_REPLAY_MISSING',str(logical))
    matched=[p for p in paths if re.fullmatch(r'\d{14}_'+re.escape(logical)+r'\.sql',Path(p).name)]
    require(len(matched)==1,'SALY_REPLAY_MISSING',f'{logical}: {len(matched)} matches'); return matched[0]

def changeset_gate(changed,classified,pase_ok):
    require(set(changed)==set(classified) and all(classified.values()) and (not any(Path(p).name=='run_pg17.py' and classified[p]!='RUNTIME_TESTING' for p in changed)),'SALY_CHANGESET_INVALID','missing/extra/incorrect classification')
    require(pase_ok is True,'SALY_PASE_LOCAL_FAILED','exact candidate plan absent or failed')

def head_gate(head,certified,behind,dirty):
    require(head==certified and behind==0 and not dirty,'SALY_HEAD_STALE','integrate main, no force push, recertify')

def train_gate(active,labels):
    require(not active and not labels,'SALY_TRAIN_BUSY','active Train or pending ready-to-merge')

def evidence_gate(e):
    require(isinstance(e,dict) and e.get('pr') and e.get('head') and e.get('checks') and all(x.get('head')==e['head'] and x.get('run_id') and x.get('conclusion')=='SUCCESS' for x in e['checks']) and e.get('merge_sha') and e.get('readback_verified') is True,'SALY_EVIDENCE_MISSING','PR/exact-head checks/merge/readback required')

def judge_gate(receipt,package_hash):
    independent=(receipt.get('mode')=='INDEPENDIENTE' and receipt.get('reviewer_is_producer') is False and type(receipt.get('call_count')) is int and receipt['call_count']>0 and receipt.get('producer_call_ref') and receipt.get('reviewer_call_ref') and receipt['producer_call_ref']!=receipt['reviewer_call_ref'])
    component=(receipt.get('mode')=='CONTEXTO_ACTUAL' and receipt.get('reviewer_is_producer') is True and type(receipt.get('call_count')) is int and receipt['call_count']==0 and receipt.get('evaluation_ref') and receipt.get('evaluation_valid') is True)
    require(independent or component,'SALY_SELF_JUDGE','separate native call not evidenced')
    require(receipt.get('package_hash')==package_hash and is_sha(package_hash),'SALY_HASH_MISMATCH','judged package changed')
    require(receipt.get('phase3_certified') is True,'SALY_JUDGE_NOT_CERTIFIED','no promotion before phase 3')

def skill_gate(skill):
    require(all(skill.get(k) for k in ('path','version','sha256','load_evidence')) and is_sha(skill.get('sha256')) and skill.get('loaded') is True,'SALY_SKILL_NOT_LOADED','installation/load not demonstrated')

def retry_gate(kind,count,changed_paths=(),semantic_changed=False):
    require(not semantic_changed and not any(re.search(r'(allowlist|ruleset|route_guard|workflows/|pase|merge_train|migration_source_parity)',p,re.I) for p in changed_paths),'SALY_GATE_RELAXATION','correction changes policy/semantics')
    require(kind in ('infra','functional'),'SALY_SCHEMA_INVALID','retry kind')
    require(count < (1 if kind=='infra' else 2),'SALY_PUSH_FAILED' if kind=='infra' else 'SALY_RETRY_EXHAUSTED','retry budget exhausted')

def atomic_write(path,content):
    path=Path(path);path.parent.mkdir(parents=True,exist_ok=True)
    fd,tmp=tempfile.mkstemp(dir=path.parent,prefix='.tmp-')
    try:
        with os.fdopen(fd,'wb') as f: f.write(content);f.flush();os.fsync(f.fileno())
        os.replace(tmp,path)
    finally:
        if os.path.exists(tmp):os.unlink(tmp)
    integrity(path.read_bytes(),1,manifest(content,1))

def checkpoint(path,key,input_hash,step,evidence):
    """Local CAS under flock; no remote authority inferred from this state."""
    import fcntl
    path=Path(path);path.parent.mkdir(parents=True,exist_ok=True)
    with open(str(path)+'.lock','a') as lock:
        fcntl.flock(lock,fcntl.LOCK_EX)
        if path.exists():
            old=json.loads(path.read_text())
            require(old['key']==key and old['input_sha256']==input_hash,'SALY_DUPLICATE_BLOCKED','same task, different input')
            if old['step']==step:
                require(old['evidence']==evidence,'SALY_HASH_MISMATCH','checkpoint drift')
                return old
            seq=old['seq']+1
        else: seq=1
        obj={'key':key,'input_sha256':input_hash,'step':step,'seq':seq,'evidence':evidence,'remote_write_count':0}
        atomic_write(path,canonical(obj));return obj

REQ=set('tipo codigo clave familia naturaleza clase alcance modo dueno titulo descripcion efecto autoridad impacto origen condicion pruebas'.split())
REV={'version_anterior','hash_anterior','motivo_revision'}
BINARY={'=','!=','y','o','>','>=','<','<=','+','-','*','/','max','min'}

def ast_shape(a):
    require(isinstance(a,dict),'SALY_AST_INVALID','node is not object')
    if len(a)==1 and next(iter(a)) in ('lit','hecho','param'):
        if 'lit' not in a: require(isinstance(next(iter(a.values())),str) and bool(next(iter(a.values()))),'SALY_AST_INVALID','empty reference')
        return
    op=a.get('op')
    if isinstance(op,str) and op in BINARY:
        require(set(a)=={'op','izq','der'},'SALY_AST_INVALID','binary shape');ast_shape(a['izq']);ast_shape(a['der'])
    elif op=='no':
        require(set(a)=={'op','izq'},'SALY_AST_INVALID','unary shape');ast_shape(a['izq'])
    else: raise GateError('SALY_AST_INVALID',f'unsupported operator: {op!r}')

def num(v):
    require(type(v) in (int,float,Decimal),'SALY_AST_INVALID','not numeric');return Decimal(str(v))
def normalize_value(x):return Decimal(str(x)) if type(x) in (int,float,Decimal) else x

def eval_ast(a,e,params):
    if 'lit' in a:return normalize_value(a['lit'])
    if 'param' in a:
        require(a['param'] in params,'SALY_PARAM_MISSING',a['param']);return params[a['param']]
    if 'hecho' in a:
        k=a['hecho'];require(k in e,'SALY_FACT_MISSING',k);v=e[k]
        if isinstance(v,dict) and 'param' in v:
            require(set(v) in ({'param'},{'param','mas'}) and isinstance(v['param'],str) and type(v.get('mas',0)) in (int,float,Decimal),'SALY_EVAL_INPUT_INVALID','relative parameter shape')
            require(v['param'] in params,'SALY_PARAM_MISSING',v['param']);return num(params[v['param']])+num(v.get('mas',0))
        return normalize_value(v)
    x=eval_ast(a['izq'],e,params);op=a['op']
    if op=='no':require(type(x) is bool,'SALY_AST_INVALID','boolean required');return not x
    y=eval_ast(a['der'],e,params)
    if op in ('y','o'):
        require(type(x) is bool and type(y) is bool,'SALY_AST_INVALID','boolean required');return (x and y) if op=='y' else (x or y)
    if op in ('=','!='):
        equal=(type(x)==type(y) and x==y);return equal if op=='=' else not equal
    if op in ('>','>=','<','<='):
        require((type(x)==type(y) and type(x) in (Decimal,str)), 'SALY_EVAL_INPUT_INVALID','incompatible comparison operands')
        return {'>':lambda:x>y,'>=':lambda:x>=y,'<':lambda:x<y,'<=':lambda:x<=y}[op]()
    x,y=num(x),num(y)
    if op=='/':require(y!=0,'SALY_AST_INVALID','division by zero')
    return {'+':lambda:x+y,'-':lambda:x-y,'*':lambda:x*y,'/':lambda:x/y,'max':lambda:max(x,y),'min':lambda:min(x,y)}[op]()

def validate_pack(a,params,catalog):
    require(isinstance(a,dict) and REQ<=set(a) and set(a)<=REQ|REV,'SALY_SCHEMA_INVALID','pack fields')
    require(all(isinstance(a[k],str) and a[k].strip() for k in REQ-{'condicion','pruebas','origen'}),'SALY_SCHEMA_INVALID','required value empty')
    require(a['tipo'] in ('NUEVA','REVISION') and a['codigo'].startswith('SALY-'),'SALY_SCHEMA_INVALID','type/code')
    require(isinstance(a['origen'],dict) and all(isinstance(a['origen'].get(k),str) and a['origen'][k].strip() for k in ('tipo','ref','solicitante')),'SALY_SCHEMA_INVALID','origin')
    if a['tipo']=='REVISION':require(REV<=set(a) and is_sha(a['hash_anterior']) and type(a['version_anterior']) is int and a['version_anterior']>0 and a['motivo_revision'],'SALY_SCHEMA_INVALID','revision')
    else:require(not (REV&set(a)),'SALY_SCHEMA_INVALID','new rule has prior version')
    ast_shape(a['condicion'])
    require(isinstance(a['pruebas'],list) and a['pruebas'],'SALY_SCHEMA_INVALID','vectors')
    from batch_contract import resolve_cases
    allowed=resolve_cases(a,catalog);seen=set()
    for i,t in enumerate(a['pruebas']):
        require(isinstance(t,dict) and set(t)=={'casuistica','entrada','esperado'} and isinstance(t['entrada'],dict),'SALY_SCHEMA_INVALID','vector fields')
        require(t['casuistica'] in allowed,'SALY_CASE_INVALID',a['codigo']+':'+str(t['casuistica']));seen.add(t['casuistica'])
        actual=eval_ast(a['condicion'],t['entrada'],params)
        require(type(actual)==type(normalize_value(t['esperado'])) and actual==normalize_value(t['esperado']),'SALY_VECTOR_FAILED',f"{a['codigo']} vector {i+1} actual={actual} expected={t['esperado']}")
    require(allowed<=seen,'SALY_CASE_INVALID','coverage '+a['codigo'])

CATALOG={'CONDUCTA':['SE_CUMPLE','NO_SE_CUMPLE'],'DEFINICION':['VALOR_TIPICO','VALOR_BORDE']}
# Snapshot only for these historical categorical fixtures; live catalog must be resolved by adapter.

def extract_sql(sql):
    m=re.search(r'\$pack\$(.*?)\$pack\$::jsonb',sql,re.S)
    require(m is not None,'SALY_SCHEMA_INVALID','pack block not found')
    return json.loads(m[1])

def param_snapshot(sql):
    result={}
    # Values are read from actual INSERT statements, never inferred from descriptions.
    for statement in re.finditer(r'INSERT INTO saly\.config_global\([^)]*\) VALUES\s*(.*?);',sql,re.S):
        for m in re.finditer(r"\(\s*'([^']+)'\s*,\s*'([^']+)'\s*,\s*'([^']+)'\s*,\s*'([^']+)'\s*,\s*'([^']+)'",statement[1]):
            scope,key,val,typ,status=m.groups();require(status=='REAL','SALY_PARAM_MISSING',scope+'.'+key)
            result[scope+'.'+key]=Decimal(val) if typ in ('INTEGER','DECIMAL','NUMERIC') else val
    return result

def generate(packs,metadata,paths,solution,catalog,params,preconditions=(),postconditions=(),vector_format="canonical"):
    from compiler import normalize_pack, compile_prelude, render_post, reduced_projection
    packs=[normalize_pack(a) for a in packs]
    for p in packs:validate_pack(p,params,catalog)
    require(len(packs)==len({a['codigo'] for a in packs}),'SALY_DUPLICATE_BLOCKED','duplicate rule code')
    prelude=compile_prelude(metadata,preconditions,packs)
    payload=canonical([{'codigo':a['codigo'],'paquete':a} for a in packs]).decode()
    tag='saly_ingreso_'+digest(payload.encode())[:12]
    while '$'+tag+'$' in payload:tag+='x'
    # The prelude is generated from typed metadata and guard contracts, not raw SQL.
    sql=prelude.rstrip()+f'''\nDO $saly_generated$
DECLARE packs jsonb := ${tag}${payload}${tag}$::jsonb; p jsonb; a jsonb; ans jsonb; cd text; v integer; n integer:=0; nv integer:=0; t record;
BEGIN
 FOR p IN SELECT value FROM jsonb_array_elements(packs) LOOP
  a:=p->'paquete'; cd:=p->>'codigo'; v:=coalesce((a->>'version_anterior')::int,0)+1;
  IF v>1 AND NOT EXISTS(SELECT 1 FROM saly.nucleo_regla_versiones WHERE regla=cd AND version=v-1 AND estado='CANDIDATA' AND hash=a->>'hash_anterior') THEN RAISE EXCEPTION 'SALY_PRIOR_HASH_MISMATCH %',cd; END IF;
  ans:=saly.nucleo_regla_proponer_v1(a,true);
  IF ans->>'resultado' IS DISTINCT FROM 'CANDIDATA' OR (ans->>'version')::int IS DISTINCT FROM v THEN RAISE EXCEPTION 'SALY_PROPOSE_FAILED % %',cd,ans; END IF;
  IF NOT EXISTS(SELECT 1 FROM saly.nucleo_regla_versiones WHERE regla=cd AND version=v AND estado='CANDIDATA' AND condicion=a->'condicion' AND efecto=a->>'efecto' AND titulo=a->>'titulo' AND descripcion=a->>'descripcion' AND autoridad=a->>'autoridad' AND ficha=a-'pruebas') THEN RAISE EXCEPTION 'SALY_READBACK_MISMATCH %',cd; END IF;
  IF v>1 AND NOT EXISTS(SELECT 1 FROM saly.nucleo_regla_versiones WHERE regla=cd AND version=v-1 AND estado='DESCARTADA' AND hash=a->>'hash_anterior') THEN RAISE EXCEPTION 'SALY_PRIOR_STATE_MISMATCH %',cd; END IF;
  IF NOT EXISTS(SELECT 1 FROM saly.nucleo_aplicaciones WHERE regla=cd AND nodo=a->>'alcance' AND modo=a->>'modo') THEN RAISE EXCEPTION 'SALY_APPLICATION_MISMATCH %',cd; END IF;
  IF (SELECT jsonb_agg(jsonb_build_object('casuistica',casuistica,'entrada',entrada,'esperado',esperado) ORDER BY n) FROM saly.nucleo_regla_pruebas WHERE regla=cd AND version=v) IS DISTINCT FROM a->'pruebas' THEN RAISE EXCEPTION 'SALY_VECTOR_READBACK_MISMATCH %',cd; END IF;
  FOR t IN SELECT entrada,esperado FROM saly.nucleo_regla_pruebas WHERE regla=cd AND version=v LOOP
   IF saly.nucleo_eval_v1(a->'condicion',t.entrada) IS DISTINCT FROM t.esperado THEN RAISE EXCEPTION 'SALY_VECTOR_FAILED %',cd; END IF; nv:=nv+1;
  END LOOP; n:=n+1;
  RAISE NOTICE 'SALY_HASH % %',cd,saly.nucleo_hash_paquete_v1(cd,v);
 END LOOP;
 IF n<>{len(packs)} OR nv<>{sum(len(a['pruebas']) for a in packs)} THEN RAISE EXCEPTION 'SALY_COUNT_MISMATCH'; END IF;
END $saly_generated$;
{render_post(postconditions)}COMMIT;
'''
    vector_path=next(x for x in paths if '/nucleo_ci/' in x); change_path=next(x for x in paths if '/changesets/' in x);sql_path=next(x for x in paths if x.endswith('.sql'))
    return {sql_path:sql.encode(),vector_path:canonical({'packs':[{'codigo':a['codigo'],'paquete':a} for a in packs], 'metadata':metadata, 'preconditions':list(preconditions), 'postconditions':list(postconditions), **({'rules':reduced_projection(packs)} if vector_format=='legacy_motor' else {})}),change_path:canonical({'solution_ref':solution,'paths':{vector_path:'ENGINEERING_CHECKPOINTS',change_path:'CHANGESET_MANIFEST'}})},tag

def historical(bundle,out):
    files={f['path']:f['content'] for f in bundle['files']};paths=list(files);sql=next(v for k,v in files.items() if k.endswith('.sql'));vectors=json.loads(next(v for k,v in files.items() if '/nucleo_ci/' in k));changes=json.loads(next(v for k,v in files.items() if '/changesets/' in k));baseline=[p['paquete'] for p in extract_sql(sql)];base={p['codigo']:p for p in baseline};source=vectors.get('packs',vectors.get('paquetes',vectors.get('rules')));packs=[];format_diffs=[];missing=[];semantic=[]
    require(len(source)==len(base),'SALY_COUNT_MISMATCH','historical input cardinality')
    for x in source:
        if 'paquete' in x:a=copy.deepcopy(x['paquete'])
        else:
            # The reduced Motor fixture does not contain the full rule contract.
            # Complete it only from the verified SQL snapshot, report all missing fields.
            a=copy.deepcopy(base[x['codigo']]);missing.append({'codigo':x['codigo'],'fields':sorted(set(a)-set(x))})
            for k,val in x.items():
                if k=='hash_anterior' and val is None and k not in a:format_diffs.append({'codigo':x['codigo'],'field':k,'vector':None,'sql':'ABSENT'});continue
                if k not in a or a[k]!=val:semantic.append({'codigo':x['codigo'],'field':k,'vector':val,'sql':a.get(k)})
                a[k]=val
        if a!=base[x['codigo']]:semantic.append({'codigo':x['codigo'],'field':'full_pack'})
        packs.append(a)
    require(not semantic,'SALY_DRYRUN_DIFFERENCE',str(semantic))
    params=param_snapshot(sql)
    # Preserve the full historical prelude, including its explicit preconditions and typed metadata.
    # Generic compiler regeneration of those guards is a separate, not-yet-certified task.
    marker=re.search(r'DO \$\w+\$\s*(?:\n\s*)?DECLARE packs jsonb := \$pack\$',sql,re.S)
    require(marker is not None,'SALY_SCHEMA_INVALID','historical prelude boundary')
    prelude=sql[:marker.start()]
    from compiler import import_metadata,historical_guards,reduced_projection,normalize_pack
    metadata=import_metadata(prelude); guards,post=historical_guards(bundle['pr'],packs)
    outputs,tag=generate(packs,metadata,paths,changes['solution_ref'],CATALOG,params,guards,post,'legacy_motor' if bundle['pr']==4994 else 'canonical')
    generated_sql=next(v for k,v in outputs.items() if k.endswith('.sql')).decode();regenerated=[x['paquete'] for x in json.loads(generated_sql.split('$'+tag+'$')[1])]
    require(regenerated==baseline,'SALY_DRYRUN_DIFFERENCE','generated SQL pack differs')
    regenerated_vectors=json.loads(next(v for k,v in outputs.items() if '/nucleo_ci/' in k));require([x['paquete'] for x in regenerated_vectors['packs']]==baseline,'SALY_DRYRUN_DIFFERENCE','generated vector pack differs')
    if bundle['pr']==4994:require(regenerated_vectors['rules']==[normalize_pack(x) for x in source],'SALY_DRYRUN_DIFFERENCE','generated Motor legacy projection differs')
    require(json.loads(next(v for k,v in outputs.items() if '/changesets/' in k))==changes,'SALY_CHANGESET_INVALID','generated manifest differs')
    files_out=[]
    for path,data in outputs.items():
        dst=out/path;atomic_write(dst,data);files_out.append({'path':path,**manifest(dst.read_bytes(),1)})
    report={'pr':bundle['pr'],'head':bundle['head'],'packages':len(packs),'vectors':sum(len(a['pruebas']) for a in packs),'revisions':sum(a['tipo']=='REVISION' for a in packs),'ast_pass':sum(len(a['pruebas']) for a in packs),'semantic_diffs':semantic,'format_diffs':format_diffs,'fields_recovered_from_sql':missing,'defaults':[a['codigo'] for a in packs if 'DEFAULT' in a['autoridad']],'source_blobs':[{k:f[k] for k in ('path','sha')} for f in bundle['files']],'artifacts':files_out,'remote_writes':0,'historical_only':True,'pase':'NOT_RUN','pg17':'NOT_RUN','prelude':'GENERATED_FROM_TYPED_METADATA_PG17_NOT_RUN','metadata_rows':len(metadata),'preconditions':len(guards),'postconditions':len(post)}
    checkpoint(out/'state.json',f"pr{bundle['pr']}",digest(canonical(bundle)),'LOCAL_DRY_RUN',report)
    return report

def historical_compact(raw,out):
    # Connector computed independently from complete pinned SQL and vector blobs.
    require(digest(raw)=='4f0495cd6e0770a10cc5d9b0f40bdcb96d0e22eb86379ae6b60abda16cff5da6','SALY_HASH_MISMATCH','TES canonical export transport')
    b=json.loads(raw);packs=b['packs'];paths=[f['path'] for f in b['files']]
    require(b['pr']==4995 and len(packs)==b['baseline_count'] and digest(canonical(packs))==b['baseline_sha']=='591c9fb30c87b8543473188d2cf1d20e8696499aed736fcb4c84de8bf7c09118','SALY_DRYRUN_DIFFERENCE','TES pinned independent SQL/vector baseline')
    from compiler import import_metadata,historical_guards
    metadata=import_metadata(b['prelude']);guards,post=historical_guards(4995,packs)
    outputs,tag=generate(packs,metadata,paths,b['changeset']['solution_ref'],CATALOG,param_snapshot(b['prelude']),guards,post)
    sql=next(v for k,v in outputs.items() if k.endswith('.sql')).decode()
    regenerated=[x['paquete'] for x in json.loads(sql.split('$'+tag+'$')[1])]
    vv=json.loads(next(v for k,v in outputs.items() if '/nucleo_ci/' in k))
    require(digest(canonical(regenerated))==digest(canonical([x['paquete'] for x in vv['packs']]))==b['baseline_sha'],'SALY_DRYRUN_DIFFERENCE','TES generated package hash')
    require(json.loads(next(v for k,v in outputs.items() if '/changesets/' in k))==b['changeset'],'SALY_CHANGESET_INVALID','TES manifest')
    artifacts=[]
    for path,data in outputs.items():
        dst=out/path;atomic_write(dst,data);artifacts.append({'path':path,**manifest(dst.read_bytes(),1)})
    report={'pr':4995,'head':b['head'],'packages':len(packs),'vectors':sum(len(a['pruebas']) for a in packs),'revisions':sum(a['tipo']=='REVISION' for a in packs),'ast_pass':sum(len(a['pruebas']) for a in packs),'semantic_diffs':[],'format_diffs':[],'fields_recovered_from_sql':[],'defaults':[a['codigo'] for a in packs if 'DEFAULT' in a['autoridad']],'source_blobs':b['files'],'artifacts':artifacts,'remote_writes':0,'historical_only':True,'pase':'NOT_RUN','pg17':'NOT_RUN','prelude':'GENERATED_FROM_TYPED_METADATA_PG17_NOT_RUN','metadata_rows':len(metadata),'preconditions':len(guards),'postconditions':len(post),'source_mode':'CONNECTOR_VERIFIED_CANONICAL_PROJECTION_NOT_FULL_LOCAL_RAW_BLOBS','baseline_sha256':b['baseline_sha']}
    checkpoint(out/'state.json','pr4995',digest(raw),'LOCAL_DRY_RUN',report)
    return report

def main():
    ap=argparse.ArgumentParser();ap.add_argument('command',choices=['ingresar','publicar','verificar']);ap.add_argument('--dry-run',action='store_true');ap.add_argument('--historical',type=Path,nargs='+');ap.add_argument('--out',type=Path,default=Path('out'));args=ap.parse_args()
    try:
        require(args.command=='ingresar' and args.dry_run and args.historical,'SALY_PUBLISH_ADAPTER_UNAVAILABLE','only offline historical dry-run implemented; no remote mutation')
        reports=[]
        for f in args.historical:
            raw=f.read_bytes()
            if "baseline_sha" in json.loads(raw): reports.append(historical_compact(raw,args.out/"pr4995"))
            else:
                bundle=verify_bundle(raw);reports.append(historical(bundle,args.out/f"pr{bundle['pr']}"))
        print(json.dumps({'reports':reports,'totals':{k:sum(x[k] for x in reports) for k in ('packages','vectors','revisions','ast_pass','remote_writes')},'status':'LOCAL_HISTORICAL_PARTIAL_CERTIFICATION'},ensure_ascii=False,indent=2))
    except (GateError,ValueError,KeyError) as e:
        print(json.dumps({'status':'BLOCKED','error':str(e)},ensure_ascii=False),file=sys.stderr);return 2
    return 0
if __name__=='__main__':sys.exit(main())
