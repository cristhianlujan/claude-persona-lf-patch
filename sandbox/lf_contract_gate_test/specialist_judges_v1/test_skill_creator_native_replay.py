"""Historical native diagnostic and deterministic consumer integration fixtures."""
import copy,json,unittest
from pathlib import Path
from skill_creator_consumer import prepare_native,evaluate_native,PRE,POST,CODE
from catalogo import digest

BASE=Path(__file__).parent
POLICY=json.loads((BASE/'skill_creator_consumer_candidate.json').read_text())
SOURCE=(BASE/'fuentes/rubrica_skill_creator_v1.md').read_bytes()
CASE=json.loads((BASE/'historical_ocr_omission_sc17.json').read_text())

def raw_for(scope,material,results):
    p=prepare_native(scope,POLICY,SOURCE,material)
    r=p['request'];dimensions={x['id']:x['dimension'] for x in POLICY['criteria']}
    refs={e['ref']:e['hash'] for e in r['material_refs']}
    return {'request_hash':r['request_hash'],'judgment':{'schema_version':'LF_SPECIALIST_JUDGMENT_V1','codigo':CODE,'version':r['version'],'descriptor_hash':r['descriptor_hash'],'candidato_hash':r['candidate_hash'],'resultados':[{'obligacion_id':x['criterion_id']+'::ACTUAL','dimension':dimensions[x['criterion_id']],'veredicto':x['verdict'],'motivo':x['motivo'],'evidencias':[{'ref':ref,'hash':refs[ref]} for ref in x['refs']],'claims':[]} for x in results]}}

class NativeConsumer(unittest.TestCase):
    def test_historical_native_judgment(self):
        s=CASE['scope'];m=CASE['material'];raw=raw_for(s,m,CASE['judgment'])
        result=evaluate_native(s,POLICY,SOURCE,m,raw);r=result['receipt']
        self.assertEqual(r['decision'],'BLOQUEO_ACCION');self.assertEqual(r['content_state'],'FAILED')
        fails={x['criterion_id'] for x in r['required_results'] if x['verdict']=='FAIL'}
        self.assertEqual(fails,{'SKL-I01.01','SKL-I01.02','SKL-R01.01','SKL-T01.01'})
        self.assertFalse(r['effect_authority'])
        print('SC17_HISTORICAL_OCR_DIAGNOSTIC',json.dumps({'execution_id':r['execution_id'],'decision':r['decision'],'failed':sorted(fails),'receipt_hash':r['receipt_hash']},sort_keys=True))
    def test_missing_evidence_cannot_become_pass(self):
        j=copy.deepcopy(CASE['judgment']);next(x for x in j if x['criterion_id']=='SKL-R01.01')['verdict']='PASS'
        raw=raw_for(CASE['scope'],CASE['material'],j)
        with self.assertRaisesRegex(ValueError,'^PASS_EVIDENCIA_INCOMPLETA$'):
            evaluate_native(CASE['scope'],POLICY,SOURCE,CASE['material'],raw)
    def test_stale_request(self):
        raw=raw_for(CASE['scope'],CASE['material'],CASE['judgment']);raw['request_hash']='0'*64
        with self.assertRaisesRegex(ValueError,'^SKILL_JUDGE_NATIVE_REQUEST_MISMATCH$'):
            evaluate_native(CASE['scope'],POLICY,SOURCE,CASE['material'],raw)
    def test_omitted_criterion(self):
        raw=raw_for(CASE['scope'],CASE['material'],CASE['judgment'][:-1])
        with self.assertRaisesRegex(ValueError,'^JUICIO_COBERTURA_INCOMPLETA$'):
            evaluate_native(CASE['scope'],POLICY,SOURCE,CASE['material'],raw)
    def synthetic_positive(self,s):
        material=[];results=[]
        for x in POLICY['criteria']:
            if x['consumer_step']!=s['step_id']:continue
            refs=[]
            for t in x['required_evidence']:
                ref=x['id']+':'+t;refs.append(ref);material.append({'ref':ref,'tipo':t,'source_ref':'fixture:'+ref,'content':{'fixture':True},'criteria':[x['id']]})
            results.append({'criterion_id':x['id'],'verdict':'PASS','motivo':'Synthetic transport fixture, no material claim','refs':refs})
        return evaluate_native(s,POLICY,SOURCE,material,raw_for(s,material,results))['receipt']
    def test_positive_and_bound_postwrite(self):
        s=copy.deepcopy(CASE['scope']);pre=self.synthetic_positive(s);self.assertEqual(pre['decision'],'SIN_BLOQUEO_EN_PUERTA_CANDIDATA')
        s.update(step_id=POST,prior_prewrite_receipt=pre)
        post=self.synthetic_positive(s);self.assertEqual(post['decision'],'SIN_BLOQUEO_EN_PUERTA_CANDIDATA')
        self.assertEqual(post['candidate_hash'],pre['candidate_hash']);self.assertEqual(len(post['required_results']),2)
    def test_postwrite_without_prior_or_changed_candidate(self):
        s=copy.deepcopy(CASE['scope']);pre=self.synthetic_positive(s)
        s.update(step_id=POST)
        with self.assertRaisesRegex(ValueError,'^SKILL_JUDGE_PREWRITE_RECEIPT_REQUIRED$'):
            prepare_native(s,POLICY,SOURCE,[])
        s['prior_prewrite_receipt']=pre;s['candidate']['write_plan_hash']='f'*64
        with self.assertRaisesRegex(ValueError,'^SKILL_JUDGE_PREWRITE_RECEIPT_REQUIRED$'):
            prepare_native(s,POLICY,SOURCE,[])
if __name__=='__main__':unittest.main()
