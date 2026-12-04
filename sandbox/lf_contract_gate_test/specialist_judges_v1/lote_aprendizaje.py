"""Local closure package only. No official EKB calls or PR creation.
One batch per frozen list of evaluation records; the records themselves retain all findings.
"""
import json, sqlite3
from catalogo import canon, digest, nonempty
from selector_v2 import require
from persistencia import verificar_record
from aprendizaje import plan_aprendizaje


def manifestar(batch_id, run_ids):
    require(nonempty(batch_id) and isinstance(run_ids,list) and bool(run_ids) and all(nonempty(x) for x in run_ids) and len(set(run_ids))==len(run_ids),'LOTE_MANIFEST_INVALIDO')
    m={'batch_id':batch_id,'run_ids':sorted(run_ids),'schema_version':'LF_JUDGE_LEARNING_BATCH_CANDIDATE_V2_4'}
    return dict(m,manifest_hash=digest(m))


def preparar_lote(manifest, entradas):
    require(manifest==manifestar(manifest['batch_id'],manifest['run_ids']),'LOTE_MANIFEST_HASH')
    require(set(entradas)==set(manifest['run_ids']),'LOTE_RUNS_INCOMPLETOS')
    groups={}; pending=[]; entries=[]
    for run_id in manifest['run_ids']:
        e=entradas[run_id]; r=verificar_record(e['record']);require(r['run_id']==run_id,'LOTE_RUN_IDENTIDAD')
        p=plan_aprendizaje(r,e['clasificaciones'],e['ekb_snapshot'])
        entries.append({'run_id':run_id,'record_hash':r['record_hash'],'plan_hash':p['plan_hash']})
        for h in p['hallazgos']:
            ref={'run_id':run_id,'record_hash':r['record_hash'],'juez':h['juez'],'obligacion_id':h['obligacion_id']}
            if h['decision'] in ('VERIFICAR_HALLAZGO','VERIFICAR_DUPLICIDAD'):
                pending.append(dict(ref,decision=h['decision']))
            if h['decision'] in ('CANDIDATO_NUEVO','CANDIDATO_RECURRENCIA','DUPLICADO_EN_PLAN'):
                fp=h['fingerprint'];g=groups.setdefault(fp,{'fingerprint':fp,'referencias':[],'variantes':[]})
                g['referencias'].append(ref)
                if 'payload' in h:
                    v={'decision':h['decision'],'payload':h['payload']}
                    if v not in g['variantes']:g['variantes'].append(v)
    items=[]; by_scope={}
    for fp,g in sorted(groups.items()):
        g['referencias'].sort(key=canon);g['variantes'].sort(key=canon)
        if len(g['variantes'])!=1:
            pending.append({'fingerprint':fp,'decision':'VERIFICAR_CONFLICTO_PAYLOAD','referencias':g['referencias']});continue
        v=g['variantes'][0]; item={'fingerprint':fp,'referencias':g['referencias'],**v};items.append(item)
        # Different evidence hashes on the same business/candidate/code do not prove distinct occurrences.
        r=entradas[g['referencias'][0]['run_id']]['record']['consolidado']
        key=(r['negocio'],r['candidato_hash'],v['payload']['codigo']);by_scope.setdefault(key,[]).append(fp)
    uncertain={fp for fps in by_scope.values() if len(fps)>1 for fp in fps}
    for x in items:
        if x['fingerprint'] in uncertain:pending.append({'fingerprint':x['fingerprint'],'decision':'VERIFICAR_IDENTIDAD_OCURRENCIA','referencias':x['referencias']})
    items=[x for x in items if x['fingerprint'] not in uncertain]
    body={'manifest':manifest,'entradas':entries,'candidatos':items,'pendientes':sorted(pending,key=canon),'estado':'PENDIENTE_RUTA_GOBERNADA' if items else ('VERIFICACION_PENDIENTE' if pending else 'SIN_CANDIDATOS_EKB'),'autoridad_ejecucion':False,'invocaciones_oficiales':0}
    return dict(body,lote_hash=digest(body))


class LoteLocal:
    """Disposable SQLite fixture; production should reuse governed execution evidence."""
    def __init__(self,path):
        self.db=sqlite3.connect(path,timeout=5,isolation_level=None)
        self.db.execute('PRAGMA foreign_keys=ON')
        self.db.executescript('''CREATE TABLE IF NOT EXISTS fixture_learning_batch(id TEXT PRIMARY KEY, manifest BLOB NOT NULL, sealed BLOB);
        CREATE TABLE IF NOT EXISTS fixture_learning_entry(batch_id TEXT REFERENCES fixture_learning_batch(id), run_id TEXT NOT NULL, body BLOB NOT NULL, PRIMARY KEY(batch_id,run_id));''')
    def close(self):self.db.close()
    def tx(self,fn):
        self.db.execute('BEGIN IMMEDIATE')
        try:
            result=fn();self.db.execute('COMMIT');return result
        except BaseException:self.db.execute('ROLLBACK');raise
    def abrir(self,batch_id,run_ids):
        m=manifestar(batch_id,run_ids);b=canon(m)
        def f():
            old=self.db.execute('SELECT manifest FROM fixture_learning_batch WHERE id=?',(batch_id,)).fetchone()
            if old:require(old[0]==b,'LOTE_IDENTIDAD_CONFLICTO')
            else:self.db.execute('INSERT INTO fixture_learning_batch VALUES (?,?,NULL)',(batch_id,b))
            return m
        return self.tx(f)
    def _read(self,batch_id):
        row=self.db.execute('SELECT manifest,sealed FROM fixture_learning_batch WHERE id=?',(batch_id,)).fetchone();require(row is not None,'LOTE_NO_EXISTE')
        m=json.loads(row[0]);require(m==manifestar(batch_id,m['run_ids']),'LOTE_MANIFEST_HASH')
        entries={k:json.loads(v) for k,v in self.db.execute('SELECT run_id,body FROM fixture_learning_entry WHERE batch_id=?',(batch_id,))}
        require(set(entries)<=set(m['run_ids']),'LOTE_RUN_NO_AUTORIZADO')
        return m,row[1],entries
    def acumular(self,batch_id,record,clasificaciones,ekb_snapshot):
        r=verificar_record(record);p=plan_aprendizaje(r,clasificaciones,ekb_snapshot);key=r['run_id']
        b=canon({'record':r,'clasificaciones':clasificaciones,'ekb_snapshot':ekb_snapshot,'plan_hash':p['plan_hash']})
        def f():
            m,sealed,entries=self._read(batch_id);require(key in m['run_ids'],'LOTE_RUN_NO_AUTORIZADO')
            if key in entries:require(canon(entries[key])==b,'LOTE_ENTRADA_CONFLICTO');return 'IDEMPOTENTE'
            require(sealed is None,'LOTE_SELLADO')
            self.db.execute('INSERT INTO fixture_learning_entry VALUES (?,?,?)',(batch_id,key,b));return 'ACUMULADO_LOCAL'
        return self.tx(f)
    def _build(self,m,entries):
        for e in entries.values():require(plan_aprendizaje(e['record'],e['clasificaciones'],e['ekb_snapshot'])['plan_hash']==e['plan_hash'],'LOTE_PLAN_ALTERADO')
        return preparar_lote(m,entries)
    def sellar(self,batch_id):
        def f():
            m,old,entries=self._read(batch_id);out=self._build(m,entries);b=canon(out)
            if old is not None:require(old==b,'LOTE_READBACK_DIFERENTE')
            else:self.db.execute('UPDATE fixture_learning_batch SET sealed=? WHERE id=?',(b,batch_id))
            return out
        return self.tx(f)
    def recuperar(self,batch_id):
        def f():
            m,b,entries=self._read(batch_id);require(b is not None,'LOTE_NO_SELLADO');out=self._build(m,entries);require(b==canon(out),'LOTE_READBACK_DIFERENTE');return out
        return self.tx(f)
