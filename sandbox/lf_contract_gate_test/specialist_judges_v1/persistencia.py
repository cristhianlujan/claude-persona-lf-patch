"""Candidate envelope + disposable SQLite readback harness. No Supabase calls.
Trusted source/currentness/identity adapters are NOT implemented here.
"""
import base64, copy, json, sqlite3
from catalogo import canon,digest,nonempty
from selector_v2 import require, validar
from aplicabilidad import planificar
from proyeccion import proyectar
from consolidacion_v2 import consolidar


def preparar_registro(run_id,ctx,raw_etapas,catalogo,req,raw_selection,fuentes,bindings,ejecuciones,evidencias,claims):
    require(nonempty(run_id),'REGISTRO_IDENTIDAD')
    plan=planificar(ctx,raw_etapas)
    sel=validar(req,raw_selection,ctx,raw_etapas,catalogo)
    proj=proyectar(req,raw_selection,ctx,raw_etapas,catalogo,fuentes,bindings)
    by_j={p['codigo']:p['projection_hash'] for p in proj}
    runs=[]
    require(isinstance(ejecuciones,list),'REGISTRO_EJECUCIONES')
    for r in ejecuciones:
        require(isinstance(r,dict) and isinstance(r.get('raw'),dict) and nonempty(r['raw'].get('codigo')),'REGISTRO_EJECUCION_FORMA')
        code=r['raw']['codigo']
        require(code in by_j and r.get('projection_hash')==by_j[code],'REGISTRO_PROYECCION_NO_VINCULADA')
        runs.append({k:v for k,v in r.items() if k!='projection_hash'})
    result=consolidar(req,raw_selection,ctx,raw_etapas,catalogo,runs,evidencias,claims)
    out={'schema_version':'LF_SPECIALIST_RECORD_CANDIDATE_V2_2','run_id':run_id,'contexto':ctx,'raw_etapas':raw_etapas,'catalogo':catalogo,'request':req,'raw_selection':raw_selection,'fuentes_b64':{k:base64.b64encode(v).decode('ascii') for k,v in fuentes.items()},'bindings':bindings,'ejecuciones':ejecuciones,'evidencias':evidencias,'claims':claims,'plan':plan,'selection':sel,'proyecciones':proj,'consolidado':result,'autoridad_ejecucion':False,'modo':'CANDIDATO_LOCAL_SIN_AUTORIDAD'}
    out=copy.deepcopy(out);out['record_hash']=digest(out);return out


def verificar_record(r):
    require(isinstance(r,dict) and r.get('schema_version')=='LF_SPECIALIST_RECORD_CANDIDATE_V2_2','REGISTRO_CONTRATO')
    require(r.get('record_hash')==digest({k:v for k,v in r.items() if k!='record_hash'}),'REGISTRO_HASH')
    try: fuentes={k:base64.b64decode(v,validate=True) for k,v in r['fuentes_b64'].items()}
    except (KeyError,TypeError,ValueError,AttributeError) as e: raise ValueError('REGISTRO_FUENTES') from e
    fresh=preparar_registro(r['run_id'],r['contexto'],r['raw_etapas'],r['catalogo'],r['request'],r['raw_selection'],fuentes,r['bindings'],r['ejecuciones'],r['evidencias'],r['claims'])
    require(fresh==r,'REGISTRO_REPLAY_DIFERENTE')
    return fresh


def comprobar_actualidad(record,ctx_actual,catalogo_actual):
    # Caller MUST supply independently read trusted snapshots. No authentication claim.
    r=verificar_record(record)
    return {'record_hash':r['record_hash'],'estado':'COINCIDE_CON_SNAPSHOT_SUMINISTRADO' if digest(ctx_actual)==digest(r['contexto']) and digest(catalogo_actual)==digest(r['catalogo']) else 'HISTORICO_DESACTUALIZADO','autoridad_ejecucion':False}


def compatibilidad_writer(record):
    r=verificar_record(record); result=r['consolidado']; reasons=[]
    if result['conteos']['REVIEW'] or result['conflictos']: reasons.append('REVIEW_NO_ADMITIDO_POR_WRITER_V1')
    if result['diferidas'] or result['excluidas']: reasons.append('VEREDICTO_ACOTADO_REQUIERE_FINALIZADOR_COMPATIBLE')
    if result['jueces_pendientes'] or result['sin_cobertura']: reasons.append('COBERTURA_INCOMPLETA')
    # No implicit mapping, no invented RUN or invocation. Existing producer/reviewer checks remain.
    return {'puerta_referencia':'public.lf_record_test_judge_result_v1','estado':'NO_HABILITADO','motivos':reasons+['CONTRATO_OPERACION_REVISORA_Y_FINALIZADOR_NO_VERIFICADOS'],'veredicto_original':result['estado'],'record_hash':r['record_hash'],'invocar':False,'autoridad_ejecucion':False}


class BancoLocal:
    """Disposable harness: transaction + normalized children, not proposed production tables."""
    def __init__(self,path):
        self.db=sqlite3.connect(path,timeout=5,isolation_level=None)
        self.db.execute('PRAGMA foreign_keys=ON')
        self.db.executescript('''CREATE TABLE IF NOT EXISTS fixture_record(run_id TEXT PRIMARY KEY, hash TEXT NOT NULL, body BLOB NOT NULL);
        CREATE TABLE IF NOT EXISTS fixture_child(run_id TEXT REFERENCES fixture_record(run_id), judge TEXT NOT NULL, obligation TEXT NOT NULL, body BLOB NOT NULL, PRIMARY KEY(run_id,judge,obligation));''')
    def close(self): self.db.close()
    def _verificar(self,record): return verificar_record(record)
    def _resultados(self,record): return record['consolidado']['resultados']
    def registrar(self,record):
        r=self._verificar(record); body=canon(r); key=r['run_id']; h=r['record_hash']
        self.db.execute('BEGIN IMMEDIATE')
        try:
            old=self.db.execute('SELECT hash,body FROM fixture_record WHERE run_id=?',(key,)).fetchone()
            if old:
                require(old==(h,body),'REGISTRO_IDENTIDAD_CONFLICTO')
                self.recuperar(key); state='IDEMPOTENTE'
            else:
                self.db.execute('INSERT INTO fixture_record VALUES (?,?,?)',(key,h,body))
                for item in self._resultados(r):
                    self.db.execute('INSERT INTO fixture_child VALUES (?,?,?,?)',(key,item['juez'],item['obligacion_id'],canon(item)))
                self.recuperar(key); state='REGISTRADO_LOCAL'
            self.db.execute('COMMIT');return {'estado':state,'run_id':key,'record_hash':h,'autoridad_ejecucion':False}
        except BaseException:
            self.db.execute('ROLLBACK');raise
    def recuperar(self,key):
        row=self.db.execute('SELECT hash,body FROM fixture_record WHERE run_id=?',(key,)).fetchone()
        require(row is not None,'REGISTRO_NO_ENCONTRADO')
        r=self._verificar(json.loads(row[1]));require(r['record_hash']==row[0] and r['run_id']==key,'REGISTRO_READBACK_IDENTIDAD')
        actual=self.db.execute('SELECT judge,obligation,body FROM fixture_child WHERE run_id=? ORDER BY judge,obligation',(key,)).fetchall()
        expected=sorted((x['juez'],x['obligacion_id'],canon(x)) for x in self._resultados(r))
        require(actual==expected,'REGISTRO_READBACK_HIJOS')
        return r
