import copy,json,tempfile,unittest
from pathlib import Path
import saly_ingreso as s
class Controls(unittest.TestCase):
    def setUp(self):
        self.a={'tipo':'NUEVA','codigo':'SALY-TEST-001','clave':'test','familia':'TEST','naturaleza':'CONDUCTA','clase':'BACKEND','alcance':'TEST','modo':'SOLO_AQUI','dueno':'PRODUCTO','titulo':'Test','descripcion':'Test','efecto':'EXIGIR','autoridad':'D-TEST','impacto':'REVISAR','origen':{'tipo':'TEST','ref':'D-TEST','solicitante':'fixture'},'condicion':{'op':'=','izq':{'hecho':'h'},'der':{'lit':True}},'pruebas':[{'casuistica':'SE_CUMPLE','entrada':{'h':True},'esperado':True},{'casuistica':'NO_SE_CUMPLE','entrada':{'h':False},'esperado':False}]}
    def rejects(self,code,fn,*args,**kwargs):
        with self.assertRaises(s.GateError) as e:fn(*args,**kwargs)
        self.assertEqual(e.exception.code,code)
    def test_01_schema(self):
        a=copy.deepcopy(self.a);a.pop('titulo');self.rejects('SALY_SCHEMA_INVALID',s.validate_pack,a,{},s.CATALOG)
    def test_02_transport(self):
        m=s.manifest(b'abcdef',2);self.rejects('SALY_HASH_MISMATCH',s.integrity,b'abcde',2,m);self.rejects('SALY_HASH_MISMATCH',s.integrity,b'abcdef',1,m)
    def test_03_stale_source(self):
        a={'documento_id':'d','version':'4.2','sha256':'a'*64};b={**a,'version':'4.3'};self.rejects('SALY_SOURCE_STALE',s.source_gate,a,b)
    def test_04_replay(self):
        self.rejects('SALY_REPLAY_MISSING',s.resolve_predecessor,'abc',[]);self.rejects('SALY_REPLAY_MISSING',s.resolve_predecessor,'abc',['20260101000000_abc.sql','20260102000000_abc.sql']);self.assertEqual(s.resolve_predecessor('abc',['20260102000000_abc.sql']),'20260102000000_abc.sql')
    def test_05_changeset(self):
        self.rejects('SALY_CHANGESET_INVALID',s.changeset_gate,['run_pg17.py'],{'run_pg17.py':'OTHER'},True);self.rejects('SALY_PASE_LOCAL_FAILED',s.changeset_gate,['run_pg17.py'],{'run_pg17.py':'RUNTIME_TESTING'},False)
    def test_06_case(self):
        a=copy.deepcopy(self.a);a['pruebas'][0]['casuistica']='VALOR_TIPICO';self.rejects('SALY_CASE_INVALID',s.validate_pack,a,{},s.CATALOG)
    def test_07_head(self):self.rejects('SALY_HEAD_STALE',s.head_gate,'a','b',0,False);self.rejects('SALY_HEAD_STALE',s.head_gate,'a','a',1,False);self.rejects('SALY_HEAD_STALE',s.head_gate,'a','a',0,True)
    def test_08_infra(self):s.retry_gate('infra',0);self.rejects('SALY_PUSH_FAILED',s.retry_gate,'infra',1)
    def test_09_train(self):self.rejects('SALY_TRAIN_BUSY',s.train_gate,[100],[]);self.rejects('SALY_TRAIN_BUSY',s.train_gate,[],[100])
    def test_10_evidence(self):
        e={'pr':1,'head':'a','checks':[{'head':'b','run_id':1,'conclusion':'SUCCESS'}],'merge_sha':'c','readback_verified':True};self.rejects('SALY_EVIDENCE_MISSING',s.evidence_gate,e)
    def test_11_judge(self):
        r={'mode':'INDEPENDIENTE','reviewer_is_producer':True,'call_count':1,'producer_call_ref':'a','reviewer_call_ref':'b','package_hash':'c'*64,'phase3_certified':True};self.rejects('SALY_SELF_JUDGE',s.judge_gate,r,'c'*64)
        r['reviewer_is_producer']=False;r['phase3_certified']=False;self.rejects('SALY_JUDGE_NOT_CERTIFIED',s.judge_gate,r,'c'*64)
        self.rejects('SALY_HASH_MISMATCH',s.judge_gate,r,'d'*64)
    def test_12_skill(self):self.rejects('SALY_SKILL_NOT_LOADED',s.skill_gate,{'path':'x','version':'1','sha256':'a'*64,'loaded':False})
    def test_13_idempotence(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'state.json';a=s.checkpoint(p,'key','a','step',{'pr':12});b=s.checkpoint(p,'key','a','step',{'pr':12});self.assertEqual(a,b);self.rejects('SALY_DUPLICATE_BLOCKED',s.checkpoint,p,'key','b','step',{'pr':12})
    def test_14_corrections(self):
        s.retry_gate('functional',1);self.rejects('SALY_RETRY_EXHAUSTED',s.retry_gate,'functional',2);self.rejects('SALY_GATE_RELAXATION',s.retry_gate,'functional',0,['.github/workflows/pase.yml']);self.rejects('SALY_GATE_RELAXATION',s.retry_gate,'functional',0,[],True)
    def test_positive_rule(self):s.validate_pack(self.a,{},s.CATALOG)
    def test_ast_string(self):
        a=copy.deepcopy(self.a);a['condicion']='{}';self.rejects('SALY_AST_INVALID',s.validate_pack,a,{},s.CATALOG)
    def test_vector_mutation(self):
        a=copy.deepcopy(self.a);a['condicion']['der']['lit']=False;self.rejects('SALY_VECTOR_FAILED',s.validate_pack,a,{},s.CATALOG)
    def test_parameter_missing(self):
        a=copy.deepcopy(self.a);a['condicion']['der']={'param':'x'};self.rejects('SALY_PARAM_MISSING',s.validate_pack,a,{},s.CATALOG)
    def test_concurrency_local(self):
        import multiprocessing
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'state.json'
            processes=[multiprocessing.Process(target=s.checkpoint,args=(p,'k','h','step',{'pr':1})) for _ in range(2)]
            for x in processes:x.start()
            for x in processes:x.join(5);self.assertEqual(x.exitcode,0)
            self.assertEqual(json.loads(p.read_text())['seq'],1)
    def test_manifest_readback(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'a';s.atomic_write(p,b'abc');self.assertEqual(p.read_bytes(),b'abc')
    def test_judge_freeze_deep_copy(self):
        import judge_handoff as j
        b=j.freeze(self.a,{'regla':self.a['codigo'],'estado':'CANDIDATA','version':1,'hash_paquete':'a'*64,'hash_version':'b'*64,'conteo_pruebas':2,'ficha':{k:v for k,v in self.a.items() if k!='pruebas'},'pruebas':self.a['pruebas']},execution_id='fixture-run',producer_call_ref='fixture-producer',context={'source_refs':['fixture'],'scope':self.a['alcance'],'comparison_rules':[],'rubric_ref':'fixture-rubric'})
        self.a['titulo']='changed';self.assertNotEqual(b['body']['paquete']['titulo'],self.a['titulo'])
    def test_judge_native_receipt_unavailable(self):
        import judge_handoff as j
        b=j.freeze(self.a,{'regla':self.a['codigo'],'estado':'CANDIDATA','version':1,'hash_paquete':'a'*64,'hash_version':'b'*64,'conteo_pruebas':2,'ficha':{k:v for k,v in self.a.items() if k!='pruebas'},'pruebas':self.a['pruebas']},execution_id='fixture-run',producer_call_ref='fixture-producer',context={'source_refs':['fixture'],'scope':self.a['alcance'],'comparison_rules':[],'rubric_ref':'fixture-rubric'})
        self.rejects('SALY_JUDGE_RECEIPT_UNVERIFIED',j.registration_payload,b,{},None)
    def test_judge_frozen_mutation(self):
        import judge_handoff as j
        b=j.freeze(self.a,{'regla':self.a['codigo'],'estado':'CANDIDATA','version':1,'hash_paquete':'a'*64,'hash_version':'b'*64,'conteo_pruebas':2,'ficha':{k:v for k,v in self.a.items() if k!='pruebas'},'pruebas':self.a['pruebas']},execution_id='fixture-run',producer_call_ref='fixture-producer',context={'source_refs':['fixture'],'scope':self.a['alcance'],'comparison_rules':[],'rubric_ref':'fixture-rubric'});b['body']['paquete']['titulo']='changed'
        self.rejects('SALY_HASH_MISMATCH',j.registration_payload,b,{},None)
if __name__=='__main__':unittest.main(verbosity=2)
