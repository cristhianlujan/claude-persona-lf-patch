"""Targeted preventive tests; local only, native service callbacks are fixtures."""
import copy, unittest, tempfile
from pathlib import Path
from unittest.mock import patch
import saly_ingreso as s, batch_contract as b, publish as p, judge_handoff as j
from test_canonical_publication import fixture

class Prevention(unittest.TestCase):
    def rejects(self,code,fn,*args,**kw):
        with self.assertRaises(s.GateError) as e:fn(*args,**kw)
        self.assertEqual(e.exception.code,code)
    def setUp(self):
        self.a=fixture()['packs'][0]['paquete'];self.rb={'regla':self.a['codigo'],'estado':'CANDIDATA','version':1,'hash_paquete':'a'*64,'hash_version':'b'*64,'conteo_pruebas':len(self.a['pruebas']),'ficha':{k:v for k,v in self.a.items() if k!='pruebas'},'pruebas':copy.deepcopy(self.a['pruebas'])}
        self.context={'source_refs':['fixture-authority'],'scope':self.a['alcance'],'comparison_rules':[],'rubric_ref':'fixture-rubric'}
        self.f=j.freeze(self.a,self.rb,execution_id='run-1',producer_call_ref='producer-1',context=self.context,mode='INDEPENDIENTE')
        self.r={'execution_id':'run-1','producer_call_ref':'producer-1','reviewer_call_ref':'judge-2','transport_sha256':self.f['transport_sha256'],'context_sha256':self.f['body']['context_sha256'],'modo':'INDEPENDIENTE','revisor_es_productor':False,'llamadas_modelo':1,'independence_status':'PROVEN','regla':self.a['codigo'],'version':1,'hash_evaluado':'a'*64,'evaluation_valid':True,'promotion_authorized':False,'puntajes':{k:{'puntaje':1} for k in j.RUBRIC},'juez':'fixture-native','veredicto':'PASS','evidencia_ref':'fixture-receipt'}
    def registration(self):return j.registration_payload(self.f,self.r,lambda _:copy.deepcopy(self.r),lambda *_:copy.deepcopy(self.rb))
    def test_exact_candidate_content(self):
        self.rb['ficha']=copy.deepcopy(self.rb['ficha']);self.rb['ficha']['titulo']='altered'
        self.rejects('SALY_JUDGE_CONTENT_MISMATCH',j.freeze,self.a,self.rb,execution_id='r',producer_call_ref='p',context=self.context)
    def test_run_mismatch(self):self.r['execution_id']='another';self.rejects('SALY_JUDGE_RUN_UNBOUND',self.registration)
    def test_context_mismatch(self):self.r['context_sha256']='d'*64;self.rejects('SALY_JUDGE_RUN_UNBOUND',self.registration)
    def test_source_changed_after_call(self):self.rb['hash_paquete']='c'*64;self.rejects('SALY_HASH_MISMATCH',self.registration)
    def test_material_eval_invalid(self):self.r['evaluation_valid']=False;self.rejects('SALY_JUDGE_EVAL_INVALID',self.registration)
    def test_authority_overreach(self):self.r['promotion_authorized']=True;self.rejects('SALY_JUDGE_AUTHORITY_OVERREACH',self.registration)
    def test_context_not_independent(self):self.r['independence_status']='NOT_PROVEN';self.rejects('SALY_SELF_JUDGE',self.registration)
    def test_positive_registry_shape_only(self):
        r=self.registration();self.assertEqual(r['modo'],'INDEPENDIENTE');self.assertNotIn('promotion_authorized',r);self.assertNotIn('execution_id',r)
    def test_current_context_component(self):
        self.f=j.freeze(self.a,self.rb,execution_id='run-1',producer_call_ref='producer-1',context=self.context)
        self.r.update(modo='CONTEXTO_ACTUAL',revisor_es_productor=True,llamadas_modelo=0,independence_status='NOT_CLAIMED',evaluation_ref='fixture-component-evaluation',transport_sha256=self.f['transport_sha256'])
        self.r.pop('reviewer_call_ref')
        self.assertEqual(self.registration()['modo'],'CONTEXTO_ACTUAL')
        self.r['llamadas_modelo']=1;self.rejects('SALY_SELF_JUDGE',self.registration)
        self.r['llamadas_modelo']=0;self.r['evaluation_ref']='';self.rejects('SALY_SELF_JUDGE',self.registration)
    def test_current_context_gate(self):
        r={'mode':'CONTEXTO_ACTUAL','reviewer_is_producer':True,'call_count':0,'evaluation_ref':'fixture-component','evaluation_valid':True,'package_hash':'a'*64,'phase3_certified':True}
        s.judge_gate(r,'a'*64)
        r['evaluation_valid']=False;self.rejects('SALY_SELF_JUDGE',s.judge_gate,r,'a'*64)
        r['evaluation_valid']=True;r['phase3_certified']=False;self.rejects('SALY_JUDGE_NOT_CERTIFIED',s.judge_gate,r,'a'*64)
    def test_judge_spec_frozen(self):
        self.assertEqual(self.f['body']['judge_spec'],j.JUDGE_SPEC)
        self.assertEqual(set(j.JUDGE_SPEC['criterios']),j.RUBRIC)
    def _failed_score(self):
        return {'puntaje':0.9,'evidencia':'El AST solo contiene el evento de consulta.','argumento':'No representa la condición adicional descrita.','correccion':'Incluir la condición adicional en el AST.'}
    def test_pass_with_partial_score_rejected(self):
        self.r['puntajes']['COH_TEXTO_CONDICION']=self._failed_score()
        self.rejects('SALY_JUDGE_VERDICT_INCONSISTENT',self.registration)
    def test_return_without_failed_criterion_rejected(self):
        self.r['veredicto']='DEVOLVER'
        self.rejects('SALY_JUDGE_VERDICT_INCONSISTENT',self.registration)
    def test_preliminary_pass_rejected(self):
        self.r['veredicto']='PASS_PRELIMINAR'
        self.rejects('SALY_JUDGE_VERDICT_INCONSISTENT',self.registration)
    def test_pass_with_observation_rejected(self):
        self.r['puntajes']['CAL_CLARIDAD']['observacion']='Hay una ambigüedad.'
        self.rejects('SALY_JUDGE_VERDICT_INCONSISTENT',self.registration)
    def test_argumented_return(self):
        self.r['veredicto']='DEVOLVER'
        self.r['puntajes']['COH_TEXTO_CONDICION']=self._failed_score()
        result=self.registration()['puntajes']['COH_TEXTO_CONDICION']
        self.assertIn('Evidencia:',result['observacion'])
        self.assertIn('Argumento:',result['observacion'])
        self.assertIn('Corrección:',result['observacion'])
        self.assertNotIn('observacion',self.r['puntajes']['COH_TEXTO_CONDICION'])
    def test_return_missing_each_reason_part_rejected(self):
        self.r['veredicto']='DEVOLVER'
        for field in ('evidencia','argumento','correccion'):
            with self.subTest(field=field):
                score=self._failed_score()
                score.pop(field)
                self.r['puntajes']['COH_TEXTO_CONDICION']=score
                self.rejects('SALY_JUDGE_REASON_REQUIRED',self.registration)
    def test_return_repeated_reason_rejected(self):
        self.r['veredicto']='DEVOLVER'
        score=self._failed_score()
        score['argumento']=score['evidencia']
        self.r['puntajes']['COH_TEXTO_CONDICION']=score
        self.rejects('SALY_JUDGE_REASON_REQUIRED',self.registration)
    def test_missing_context(self):self.context.pop('comparison_rules');self.rejects('SALY_JUDGE_CONTEXT_INVALID',j.freeze,self.a,self.rb,execution_id='r',producer_call_ref='p',context=self.context)
    def test_eval_relative_shape(self):self.rejects('SALY_EVAL_INPUT_INVALID',s.eval_ast,{'hecho':'h'},{'h':{'param':'X','mas':0,'extra':True}},{'X':1})
    def test_eval_comparison_type(self):self.rejects('SALY_EVAL_INPUT_INVALID',s.eval_ast,{'op':'<','izq':{'lit':1},'der':{'lit':'2'}},{},{})
    def test_malformed_ast_operator(self):self.rejects('SALY_AST_INVALID',s.ast_shape,{'op':[]})
    def test_invalid_numeric_parameter(self):
        a=fixture();a['parametros_existentes']={'X':{'value':'NaN','value_type':'DECIMAL','value_status':'REAL'}};self.rejects('SALY_PARAM_MISSING',b.numeric_params,a)
    def test_predecessor_shape_before_content(self):
        a=fixture();a['predecesoras']=[{}];self.rejects('SALY_REPLAY_MISSING',b.compile_batch,a,b.HISTORICAL_CATALOG)
    def test_invalid_readback_row(self):self.rejects('SALY_EVIDENCE_MISSING',p.verify_readback,[self.a],[None])
    def test_missing_source_before_resolvers(self):self.rejects('SALY_SCHEMA_INVALID',p.live_preflight,{},None,None,None,None,None)
    def test_action_run_binding(self):
        cfg={k:1 for k in ('command_timeout_s','pase_timeout_s','pg17_timeout_s','checks_timeout_s','train_timeout_s','poll_interval_s','retry_backoff_base_s')};cfg.update({'infra_retry_limit':1,'functional_correction_limit':2})
        with tempfile.TemporaryDirectory() as d:
            h=p.GitHost(d,cfg);st=p.State(Path(d)/'state','k','a'*64,cfg)
            row={'status':'completed','conclusion':'success','id':1,'details_url':'https://github.com/example/repo/actions/runs/2/job/1'}
            with patch.object(h,'checks',return_value=({'PASE'},{'PASE':row})),patch.object(h,'api',return_value={'id':2,'head_sha':'b'*40,'status':'completed','conclusion':'success'}):self.rejects('SALY_EVIDENCE_MISSING',h.wait_checks,'a'*40,st)
