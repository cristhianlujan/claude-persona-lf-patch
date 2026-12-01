"""Typed SQL compiler. No raw SQL fragments are accepted in the canonical input.
Historical import is a separate adapter, not a source of live authorization.
"""
import copy, json, re
from decimal import Decimal
from saly_ingreso import GateError, require, canonical, digest, is_sha

TABLES = {
 'config_global': ('scope','config_key','config_value','value_type','value_status','description','valid_from'),
 'nucleo_autoridades': ('codigo','tipo','descripcion'),
 'nucleo_hechos': ('codigo','tipo_dato','unidad','descripcion'),
 'nucleo_familia_vocabulario': ('familia','hecho','origen'),
 'nucleo_parametros': ('scope','config_key','hecho','minimo','maximo','dueno'),
}
KEYS = {'config_global':('scope','config_key'),'nucleo_autoridades':('codigo',), 'nucleo_hechos':('codigo',),'nucleo_familia_vocabulario':('familia','hecho'),'nucleo_parametros':('scope','config_key')}
READ_TABLES = {**TABLES,'nucleo_nodos':('codigo','padre','nivel'), 'nucleo_familias':('codigo','estado'), 'nucleo_reglas':('codigo',), 'nucleo_regla_versiones':('regla','version','estado','hash','descripcion')}

def normalize_pack(pack):
    require(isinstance(pack,dict),'SALY_SCHEMA_INVALID','pack not object')
    a=copy.deepcopy(pack)
    if a.get('tipo')=='NUEVA' and 'hash_anterior' in a:
        require(a['hash_anterior'] is None,'SALY_REVISION_METADATA_INVALID','new rule cannot have prior hash')
        del a['hash_anterior']
    if a.get('tipo')=='REVISION':
        require(is_sha(a.get('hash_anterior')),'SALY_REVISION_METADATA_INVALID','revision requires non-null hash')
    return a

def sql_value(v, *, allow_clock=False):
    if v is None:return 'NULL'
    if type(v) is bool:return 'TRUE' if v else 'FALSE'
    if type(v) is int:return str(v)
    if isinstance(v,str):
        require('\x00' not in v,'SALY_SCHEMA_INVALID','NUL in SQL value')
        # Dollar quoting avoids backslash/quote interpretation; tag collision checked.
        tag='salyv_'+digest(v.encode())[:16]
        while f'${tag}$' in v:tag+='x'
        return f'${tag}${v}${tag}$'
    if allow_clock and v=={'clock':'transaction'}:return 'now()'
    raise GateError('SALY_SCHEMA_INVALID','unsupported SQL value')

def check_guard(g):
    require(isinstance(g,dict) and g.get('table') in READ_TABLES and g.get('kind') in ('exists','absent','count','count_distinct'),'SALY_PRECONDITION_INVALID','guard kind/table')
    allowed={'kind','table','where','code'}|({'column','expected'} if g['kind']=='count_distinct' else {'expected'} if g['kind']=='count' else set())
    require(set(g)==allowed and re.fullmatch(r'SALY_[A-Z0-9_]+',g.get('code','')),'SALY_PRECONDITION_INVALID','guard fields')
    require(isinstance(g['where'],list) and g['where'],'SALY_PRECONDITION_INVALID','guard needs scope')
    for w in g['where']:
        require(isinstance(w,dict) and set(w)=={'column','op','value'} and w['column'] in READ_TABLES[g['table']] and w['op'] in ('=','like','ilike'),'SALY_PRECONDITION_INVALID','guard predicate')
        if w['op']!='=':require(isinstance(w['value'],str),'SALY_PRECONDITION_INVALID','pattern must be string')
        sql_value(w['value'])
    if g['kind'] in ('count','count_distinct'):require(type(g['expected']) is int and g['expected']>=0,'SALY_PRECONDITION_INVALID','count')
    if g['kind']=='count_distinct':require(g['column'] in READ_TABLES[g['table']],'SALY_PRECONDITION_INVALID','distinct column')

def guard(kind,table,where,code,expected=None,column=None):
    g={'kind':kind,'table':table,'where':[{'column':k,'op':op,'value':v} for k,op,v in where],'code':code}
    if kind in ('count','count_distinct'):g['expected']=expected
    if kind=='count_distinct':g['column']=column
    check_guard(g);return g

def equal_fields(fields):return [(k,'=',v) for k,v in fields.items()]

def render_guard(g):
    check_guard(g)
    preds=[]
    for w in g['where']:
        op='IS NOT DISTINCT FROM' if w['op']=='=' else w['op'].upper()
        preds.append(f"{w['column']} {op} {sql_value(w['value'])}")
    where=' AND '.join(preds); table='saly.'+g['table']
    if g['kind'] in ('exists','absent'):
        cond=('NOT ' if g['kind']=='exists' else '')+f'EXISTS(SELECT 1 FROM {table} WHERE {where})'
    else:
        agg='*' if g['kind']=='count' else 'DISTINCT '+g['column']
        cond=f"(SELECT count({agg}) FROM {table} WHERE {where}) IS DISTINCT FROM {g['expected']}"
    return f" IF {cond} THEN RAISE EXCEPTION '{g['code']}'; END IF;"

def block(label,statements):
    if not statements:return ''
    body='BEGIN\n'+'\n'.join(statements)+'\nEND;'
    tag=label+'_'+digest(body.encode())[:16]
    while f'${tag}$' in body:tag+='x'
    return f'DO ${tag}$\n{body}\n${tag}$;\n'

def validate_metadata(rows):
    require(isinstance(rows,list),'SALY_SCHEMA_INVALID','metadata must be list')
    seen=set()
    for r in rows:
        require(isinstance(r,dict) and set(r)=={'table','values'} and r['table'] in TABLES and isinstance(r['values'],dict),'SALY_METADATA_INVALID','metadata table/shape')
        t,v=r['table'],r['values']; cols=set(TABLES[t]); required=cols-({'valid_from'} if t=='config_global' else set())
        require(required<=set(v)<=cols,'SALY_METADATA_INVALID',f'{t}: column set')
        require(all(isinstance(v[k],str) and v[k] for k in KEYS[t]),'SALY_METADATA_INVALID','key')
        key=(t,tuple(v[k] for k in KEYS[t]));require(key not in seen,'SALY_METADATA_INVALID','duplicate metadata key');seen.add(key)
        for k,x in v.items():sql_value(x,allow_clock=(t=='config_global' and k=='valid_from'))
        if t=='config_global':require(v['value_status']=='REAL','SALY_METADATA_INVALID','non-real param')
    return rows

def compile_prelude(rows,guards,packs):
    validate_metadata(rows)
    pre=list(guards)
    # Candidate revision hash and new code collision before any effect.
    for a in packs:
        if a['tipo']=='REVISION':pre.append(guard('exists','nucleo_regla_versiones',equal_fields({'regla':a['codigo'],'version':a['version_anterior'],'estado':'CANDIDATA','hash':a['hash_anterior']}),'SALY_PRIOR_HASH_MISMATCH'))
        else:pre.append(guard('absent','nucleo_reglas',equal_fields({'codigo':a['codigo']}),'SALY_NEW_CODE_COLLISION'))
    for r in rows:
        t,v=r['table'],r['values'];pre.append(guard('absent',t,equal_fields({k:v[k] for k in KEYS[t]}),'SALY_METADATA_COLLISION'))
    statements=['BEGIN;',block('saly_pre',[render_guard(g) for g in pre])]
    for r in rows:
        t,v=r['table'],r['values'];cols=[k for k in TABLES[t] if k in v]
        statements.append('INSERT INTO saly.'+t+'('+','.join(cols)+') VALUES('+','.join(sql_value(v[k],allow_clock=(t=='config_global' and k=='valid_from')) for k in cols)+');')
    post=[]
    for r in rows:
        t,v=r['table'],r['values']; fields={k:x for k,x in v.items() if k!='valid_from'}
        post.append(render_guard(guard('exists',t,equal_fields(fields),'SALY_METADATA_READBACK_MISMATCH')))
        if t=='config_global':
            param=v['scope']+'.'+v['config_key'];post.append(f" IF saly.nucleo_param_valor_v1({sql_value(param)}) IS DISTINCT FROM {sql_value(v['config_value'])} THEN RAISE EXCEPTION 'SALY_PARAM_READBACK_MISMATCH'; END IF;")
    statements.append(block('saly_metadata',post))
    return '\n'.join(statements)

def render_post(guards):return block('saly_post',[render_guard(g) for g in guards])

def reduced_projection(packs):
    """Legacy compatibility projection generated only from complete canonical packs."""
    return [{k:a[k] for k in ('codigo','tipo','descripcion','hash_anterior','condicion','pruebas') if k in a} for a in packs]

# Historical import only: bounded grammar of the five observed INSERT targets.
TOKEN=re.compile(r"\s*(?:(?P<str>'(?:[^']|'')*')|(?P<null>NULL\b)|(?P<clock>now\(\))|(?P<int>-?\d+)|(?P<punct>[(),]))",re.S|re.I)
def parse_values(raw):
    toks=[];pos=0
    while pos<len(raw):
        if not raw[pos:].strip():break
        m=TOKEN.match(raw,pos);require(m is not None,'SALY_HISTORICAL_IMPORT_INVALID',f'unparsed values at {pos}');pos=m.end();k=m.lastgroup;s=m[k]
        toks.append((k,s[1:-1].replace("''", "'") if k=='str' else None if k=='null' else {'clock':'transaction'} if k=='clock' else int(s) if k=='int' else s))
    rows=[];i=0
    while i<len(toks):
        require(toks[i]==('punct','('),'SALY_HISTORICAL_IMPORT_INVALID','tuple open');i+=1;row=[]
        while True:
            require(i<len(toks) and toks[i][0]!='punct','SALY_HISTORICAL_IMPORT_INVALID','scalar');row.append(toks[i][1]);i+=1
            require(i<len(toks) and toks[i][0]=='punct','SALY_HISTORICAL_IMPORT_INVALID','tuple delimiter');p=toks[i][1];i+=1
            if p==')':break
            require(p==',','SALY_HISTORICAL_IMPORT_INVALID','comma')
        rows.append(row)
        if i<len(toks):require(toks[i]==('punct',','),'SALY_HISTORICAL_IMPORT_INVALID','row delimiter');i+=1
    return rows

def import_metadata(prelude):
    # Quoted semicolons are data, not statement terminators.
    pat=re.compile(r"INSERT INTO saly\.(\w+)\(([^)]+)\) VALUES\s*((?:'(?:[^']|'')*'|[^';])*);",re.S|re.I)
    rows=[]; matches=list(pat.finditer(prelude))
    require(len(matches)==len(re.findall(r'\bINSERT INTO\b',prelude,re.I)),'SALY_HISTORICAL_IMPORT_INVALID','unparsed INSERT')
    for m in matches:
        table=m[1];cols=[x.strip() for x in m[2].split(',')]
        require(table in TABLES and len(cols)==len(set(cols)),'SALY_HISTORICAL_IMPORT_INVALID','table/columns')
        for values in parse_values(m[3]):
            require(len(values)==len(cols),'SALY_HISTORICAL_IMPORT_INVALID','column count');rows.append({'table':table,'values':dict(zip(cols,values))})
    return validate_metadata(rows)

def historical_guards(pr,packs):
    g=[]; post=[]
    E=lambda table,fields,code:guard('exists',table,equal_fields(fields),code)
    if pr==4993:
        g=[E('nucleo_nodos',{'codigo':'ONBOARDING','padre':'EMPRESAS','nivel':'MODULO'},'SALY_NODE_MISSING'),E('nucleo_familias',{'codigo':'ONBOARDING'},'SALY_FAMILY_MISSING'),E('nucleo_regla_versiones',{'regla':'SALY-ONB-020','estado':'CANDIDATA','version':2},'SALY_PREDECESSOR_MISSING')]
    elif pr==4994:
        g=[E('nucleo_nodos',{'codigo':'MOTOR_ABONOS','padre':'ADELANTO','nivel':'MODULO'},'SALY_NODE_MISSING'),E('nucleo_familias',{'codigo':'MOTOR_ABONOS','estado':'ACTIVA'},'SALY_FAMILY_MISSING'),guard('count_distinct','nucleo_regla_versiones',[('regla','like','SALY-MAB-%'),('estado','=','CANDIDATA')],'SALY_BASE_COUNT_MISMATCH',37,'regla'),guard('exists','nucleo_regla_versiones',[('regla','=','SALY-TES-071'),('estado','=','CANDIDATA'),('descripcion','ilike','%margen de la cola%')],'SALY_PREDECESSOR_MISSING')]
        post=[guard('count_distinct','nucleo_regla_versiones',[('regla','like','SALY-MAB-%'),('estado','=','CANDIDATA')],'SALY_FINAL_COUNT_MISMATCH',49,'regla')]
    elif pr==4995:
        g=[guard('count','nucleo_reglas',[('codigo','like','SALY-TES-%')],'SALY_BASE_COUNT_MISMATCH',79)]
        post=[guard('count','nucleo_reglas',[('codigo','like','SALY-TES-%')],'SALY_FINAL_COUNT_MISMATCH',95),guard('count','nucleo_regla_versiones',[('regla','like','SALY-TES-%'),('estado','=','CANDIDATA')],'SALY_FINAL_COUNT_MISMATCH',95)]
    else:raise GateError('SALY_HISTORICAL_IMPORT_INVALID','unknown fixture')
    return g,post


def read_generated_metadata(sql):
    """Independent lexical readback of compiler INSERT statements. Does not execute SQL."""
    pattern=re.compile(r'\bINSERT INTO saly\.(\w+)\(([^)]+)\) VALUES\(')
    atom=re.compile(r"\$(?P<tag>salyv_[0-9a-f]{16}x*)\$(?P<value>[\s\S]*?)\$(?P=tag)\$|(?P<null>NULL)|(?P<bool>TRUE|FALSE)|(?P<clock>now\(\))|(?P<num>-?\d+)")
    rows=[]
    for m in pattern.finditer(sql):
        table=m[1];cols=m[2].split(',');pos=m.end();vals=[]
        for index in range(len(cols)):
            z=atom.match(sql,pos);require(z is not None,'SALY_DRYRUN_DIFFERENCE','generated SQL metadata token')
            vals.append(z['value'] if z['tag'] else None if z['null'] else z['bool']=='TRUE' if z['bool'] else {'clock':'transaction'} if z['clock'] else int(z['num']));pos=z.end()
            suffix=',' if index<len(cols)-1 else ');';require(sql.startswith(suffix,pos),'SALY_DRYRUN_DIFFERENCE','generated SQL metadata delimiter');pos+=len(suffix)
        rows.append({'table':table,'values':dict(zip(cols,vals))})
    return validate_metadata(rows)
