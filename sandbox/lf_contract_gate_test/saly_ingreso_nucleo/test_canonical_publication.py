import copy,json,tempfile,unittest,multiprocessing
from pathlib import Path
from unittest.mock import patch
import saly_ingreso as s
import compiler as c
import batch_contract as b
import publish as p
from canonical_regression import run

ROOT=Path(__file__).parent

def fixture(pr=4993):return json.loads((ROOT/'canonical_inputs'/f'pr{pr}.json').read_bytes())
class NewControls(unittest.TestCase):
    def rejects(self,code,fn,*args,**kw):
        with self.assertRaises(s.GateError) as e:fn(*args,**kw)
        self.assertEqual(e.exception.code,code)
    def test_normalize_null_new(self):
        a=fixture()['packs'][0]['paquete'];x=copy.deepcopy(a);x['hash_anterior']=None
        self.assertEqual(c.normalize_pack(x),a);self.assertIn('hash_anterior',x);self.assertNotIn('hash_anterior',c.normalize_pack(x))
    def test_new_nonnull_prior_rejected(self):
        a=fixture()['packs'][0]['paquete'];a['hash_anterior']='a'*64
        self.rejects('SALY_REVISION_METADATA_INVALID',c.normalize_pack,a)
    def test_revision_null_rejected(self):
        a=next(x['paquete'] for x in fixture(4994)['packs'] if x['paquete']['tipo']=='REVISION');a['hash_anterior']=None
        self.rejects('SALY_REVISION_METADATA_INVALID',c.normalize_pack,a)
    def test_metadata_sql_injection_is_data(self):
        v="x'); DROP TABLE saly.nucleo_reglas; --";raw=c.sql_value(v);tag=raw.split('$')[1]
        self.assertEqual(raw.split('$'+tag+'$')[1],v)
    def test_arbitrary_sql_fragment_rejected(self):
        a=fixture();a['metadata'][0]['sql']='UPDATE x';self.rejects('SALY_METADATA_INVALID',b.compile_batch,a,b.HISTORICAL_CATALOG)
    def test_guard_unknown_table(self):
        a=fixture();a['preconditions'][0]['table']='public.secret';self.rejects('SALY_PRECONDITION_INVALID',b.compile_batch,a,b.HISTORICAL_CATALOG)
    def test_duplicate_metadata(self):
        a=fixture();a['metadata'].append(a['metadata'][0]);self.rejects('SALY_METADATA_INVALID',b.compile_batch,a,b.HISTORICAL_CATALOG)
    def test_authority_open(self):
        a=fixture();a['autoridades'][0]['estado']='ABIERTA';self.rejects('SALY_AUTHORITY_INVALID',b.compile_batch,a,b.HISTORICAL_CATALOG)
    def test_missing_official_readback(self):
        a=fixture();a['historical_only']=False;self.rejects('SALY_SOURCE_STALE',b.compile_batch,a,b.HISTORICAL_CATALOG)
    def test_historical_publication_forbidden(self):self.rejects('SALY_HISTORICAL_PUBLICATION_FORBIDDEN',p.execute_batch,fixture(),None,'unused')
    def test_native_resolver_absent(self):
        a=fixture();a['historical_only']=False;self.rejects('SALY_NATIVE_RESOLVER_UNAVAILABLE',p.execute_batch,a,None,'unused')
    def test_batch_dryrun_never_calls_host(self):
        a=fixture();result=p.execute_batch(a,None,'unused',dry_run=True);self.assertEqual(result['remote_writes'],0);self.assertEqual(len(result['files']),3)
    def test_real_shape_catalog(self):
        a=fixture(4994)['packs'][0]['paquete'];a['naturaleza']='CONDUCTA';a['condicion']={'op':'>','izq':{'hecho':'h'},'der':{'param':'A.B'}}
        self.assertEqual(b.resolve_cases(a,b.HISTORICAL_CATALOG),{'BAJO_EL_LIMITE','EN_EL_LIMITE','SOBRE_EL_LIMITE'})
    def test_motor_projection_no_null(self):
        a=fixture(4994);packs=[x['paquete'] for x in a['packs']];v=c.reduced_projection(packs)
        self.assertEqual(len(v),17);self.assertEqual(sum('hash_anterior' in x for x in v),5)
    def test_tes_036_authority(self):
        a=fixture(4995);packs=[x['paquete'] for x in a['packs']];self.assertEqual(next(x for x in packs if x['codigo']=='SALY-TES-036')['autoridad'],'D-42');self.assertEqual(sum(x['autoridad']=='TES-D42-DEFAULT' for x in packs),7)
    def test_readback_exact(self):
        a=fixture()['packs'][0]['paquete'];row={'regla':a['codigo'],'version':1,'estado':'CANDIDATA','hash_version':'a'*64,'hash_paquete':'b'*64,'ficha':{k:v for k,v in a.items() if k!='pruebas'},'pruebas':a['pruebas'],'aplicaciones':[{'nodo':a['alcance'],'modo':a['modo']}]}
        self.assertEqual(p.verify_readback([a],[row])['count'],1);row=copy.deepcopy(row);row['ficha']['titulo']='altered';self.rejects('SALY_HASH_MISMATCH',p.verify_readback,[a],[row])
    def test_retry_persist(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'state.json';a=p.State(path,'k','a'*64);a.consume('functional','first');b=p.State(path,'k','a'*64);b.consume('functional','second');self.rejects('SALY_RETRY_EXHAUSTED',p.State(path,'k','a'*64).consume,'functional','third')
    def test_push_budget_persist(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'state.json';a=p.State(path,'k','a'*64);a.consume('infra','connection reset');self.rejects('SALY_PUSH_FAILED',p.State(path,'k','a'*64).consume,'infra','connection reset again')
    def test_state_conflict(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'state.json';p.State(path,'k','a'*64);self.rejects('SALY_DUPLICATE_BLOCKED',p.State,path,'k','b'*64)
    def test_publication_lock_real_processes(self):
        # Two actual processes contend on the same local lock; this is not a Train test.
        def competitor(path,q):
            try:
                with p.task_lock(path):q.put('ACQUIRED')
            except s.GateError as e:q.put(e.code)
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'task.lock';q=multiprocessing.Queue()
            with p.task_lock(path):
                child=multiprocessing.Process(target=competitor,args=(path,q));child.start();child.join(5);self.assertEqual(child.exitcode,0);self.assertEqual(q.get(timeout=1),'SALY_DUPLICATE_BLOCKED')
            with p.task_lock(path):pass
    def test_exact_plan_no_fake_success(self):
        cfg={k:1 for k in ('command_timeout_s','pase_timeout_s','pg17_timeout_s','checks_timeout_s','train_timeout_s','poll_interval_s','retry_backoff_base_s')};cfg.update({'infra_retry_limit':1,'functional_correction_limit':2})
        with tempfile.TemporaryDirectory() as d:
            self.rejects('SALY_GIT_ROOT_UNAVAILABLE',p.GitHost(d,cfg).preflight)
    def test_unsupported_catalog_case(self):
        a=fixture()['packs'][0]['paquete'];a['pruebas'].append({'casuistica':'INVENTADA','entrada':a['pruebas'][0]['entrada'],'esperado':a['pruebas'][0]['esperado']});self.rejects('SALY_CASE_INVALID',s.validate_pack,a,{},b.HISTORICAL_CATALOG)
    def test_repeat_compiler(self):
        a=fixture(4994);x,_=b.compile_batch(a,b.HISTORICAL_CATALOG);y,_=b.compile_batch(a,b.HISTORICAL_CATALOG);self.assertEqual(x,y)

# These cases deliberately isolate the guard being mutated. A failure on a different
# control is not accepted as a killed mutant.
class MutationTarget(unittest.TestCase):
    def rejects(self,code,fn,*args):
        with self.assertRaises(s.GateError) as e:fn(*args)
        self.assertEqual(e.exception.code,code)
    def test_01(self):
        a=fixture()['packs'][0]['paquete'];a['titulo']='';self.rejects('SALY_SCHEMA_INVALID',s.validate_pack,a,{},s.CATALOG)
    def test_02(self):self.rejects('SALY_HASH_MISMATCH',s.integrity,b'a',1,s.manifest(b'b',1))
    def test_03(self):self.rejects('SALY_SOURCE_STALE',s.source_gate,{'documento_id':'x','version':'1','sha256':'a'*64},{'documento_id':'x','version':'2','sha256':'a'*64})
    def test_04(self):self.rejects('SALY_REPLAY_MISSING',s.resolve_predecessor,'abc',['20260101000000_abc.sql','20260102000000_abc.sql'])
    def test_05(self):self.rejects('SALY_CHANGESET_INVALID',s.changeset_gate,['run_pg17.py'],{'run_pg17.py':'OTHER'},True)
    def test_06(self):
        a=fixture()['packs'][0]['paquete'];a['pruebas'].append({'casuistica':'INVENTADA','entrada':a['pruebas'][0]['entrada'],'esperado':a['pruebas'][0]['esperado']});self.rejects('SALY_CASE_INVALID',s.validate_pack,a,{},s.CATALOG)
    def test_07(self):self.rejects('SALY_HEAD_STALE',s.head_gate,'a','a',1,False)
    def test_08(self):self.rejects('SALY_PUSH_FAILED',s.retry_gate,'infra',1)
    def test_09(self):self.rejects('SALY_TRAIN_BUSY',s.train_gate,[1],[])
    def test_10(self):self.rejects('SALY_EVIDENCE_MISSING',s.evidence_gate,{'pr':1,'head':'a','checks':[{'head':'b','run_id':1,'conclusion':'SUCCESS'}],'merge_sha':'c','readback_verified':True})
    def test_11(self):self.rejects('SALY_SELF_JUDGE',s.judge_gate,{'mode':'INDEPENDIENTE','reviewer_is_producer':True,'call_count':1,'producer_call_ref':'a','reviewer_call_ref':'b','package_hash':'c'*64,'phase3_certified':True},'c'*64)
    def test_12(self):self.rejects('SALY_SKILL_NOT_LOADED',s.skill_gate,{'path':'x','version':'1','sha256':'a'*64,'loaded':False})
    def test_13(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'state.json';s.checkpoint(path,'k','a','step',{'pr':1});self.rejects('SALY_DUPLICATE_BLOCKED',s.checkpoint,path,'k','b','step',{'pr':1})
    def test_14(self):self.rejects('SALY_RETRY_EXHAUSTED',s.retry_gate,'functional',2)

class PublisherBoundaryTests(unittest.TestCase):
    rejects=NewControls.rejects
    # Simulated tool boundaries, never counted as native-service execution.
    def host(self,d):
        cfg={k:1 for k in ('command_timeout_s','pase_timeout_s','pg17_timeout_s','checks_timeout_s','train_timeout_s','poll_interval_s','retry_backoff_base_s')};cfg.update({'infra_retry_limit':1,'functional_correction_limit':2});return p.GitHost(d,cfg)
    def test_push_reconciles_ambiguous_success(self):
        import subprocess
        with tempfile.TemporaryDirectory() as d:
            h=self.host(d);state=p.State(Path(d)/'state.json','k','a'*64,h.config);sha='a'*40
            with patch.object(h,'head',return_value=sha),patch.object(h,'branch',return_value='branch'),patch.object(h,'remote_branch',side_effect=[None,sha]),patch.object(h,'git',return_value=subprocess.CompletedProcess([],1,b'',b'connection reset')) as git:
                h.push('branch',sha,None,state);self.assertEqual(git.call_count,1);self.assertEqual(state.d['attempts']['infra'],0)
    def test_push_stops_after_second_infra_failure(self):
        import subprocess
        with tempfile.TemporaryDirectory() as d:
            h=self.host(d);state=p.State(Path(d)/'state.json','k','a'*64,h.config);sha='a'*40
            with patch.object(h,'head',return_value=sha),patch.object(h,'branch',return_value='branch'),patch.object(h,'remote_branch',return_value=None),patch.object(h,'git',return_value=subprocess.CompletedProcess([],1,b'',b'connection reset')) as git,patch.object(p.time,'sleep'):
                self.rejects('SALY_PUSH_FAILED',h.push,'branch',sha,None,state);self.assertEqual(git.call_count,2);self.assertEqual(state.d['attempts']['infra'],1)
    def test_train_busy_checks_actual_label_path(self):
        with tempfile.TemporaryDirectory() as d:
            h=self.host(d)
            with patch.object(h,'paged',return_value=[[{'number':100,'pull_request':{'url':'test'}}]]):self.rejects('SALY_TRAIN_BUSY',h.train_free,99)
    def test_checks_exact_head_filter(self):
        with tempfile.TemporaryDirectory() as d:
            h=self.host(d);head='a'*40
            with patch.object(h,'required_checks',return_value={'PASE'}),patch.object(h,'paged',side_effect=[[{'check_runs':[{'name':'PASE','head_sha':'b'*40,'id':1,'conclusion':'success'}]}],[]]):
                wanted,actual=h.checks(head);self.assertEqual(wanted,{'PASE'});self.assertEqual(actual,{})
    def test_wait_merge_targets_own_pr(self):
        with tempfile.TemporaryDirectory() as d:
            h=self.host(d);state=p.State(Path(d)/'state.json','k','a'*64,h.config)
            with patch.object(h,'api',return_value={'merged':True,'merge_commit_sha':'b'*40}) as api:
                h.wait_merge(4993,state);api.assert_called_once_with('pulls/4993')
