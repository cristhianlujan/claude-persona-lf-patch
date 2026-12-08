import unittest
from copy import deepcopy
import runpy
from pathlib import Path
resume_interrupted_batch = runpy.run_path(str(Path(__file__).resolve().parents[3] / "scripts/lf_profile_update_run.py"), run_name="interrupted_batch_test")["resume_interrupted_batch"]

EX = 'EXEC-TEST-ONLY-12345678'
CALLER = {'method':'GITHUB_ACTIONS_OIDC_EXACT_PROFILE_UPDATE_V1'}
IDS = ['deterministic_validation','semantic_judge','regression_after']
STEPS = [{'step_id': s, 'evidence_ref': f'proof:{i}', 'evidence_payload': {'step_result':'STEP_PASS_WITH_EVIDENCE','blocking_codes':[]}} for i,s in enumerate(IDS)]
REQ = {'action':'profile_operation_record_batch_v1','execution_id':EX,'steps':STEPS}
FAIL = {'code':'PROFILE_OPERATION_BATCH_STEP_NOT_CURRENT','execution_id':EX,'caller':CALLER,'blocked_step_id':IDS[0],'recorded_count':0,'requested_count':3}

def snapshot(n=1):
    return {'outcome':'NEXT_STEP_RESOLVED' if n<3 else 'NO_REQUIRED_STEP_REMAINING','caller':CALLER,'result':{'execution_id':EX,'snapshot':{'operation_code':'ACTUALIZACION_PERFIL_LF','execution_status':'IN_PROGRESS' if n<3 else 'COMPLETED','remaining_required_count':3-n,'next_step':{'step_id':IDS[n],'execution_order':90+n*10} if n<3 else None,'verified_clean_step_refs':{s['step_id']:{'evidence_ref':s['evidence_ref'],'execution_order':90+i*10} for i,s in enumerate(STEPS[:n])}}}}

def success(items):
    return {'outcome':'BATCH_RECORDED','execution_id':EX,'caller':CALLER,'requested_count':len(items),'recorded_count':len(items),'blocked_step_id':None,'receipts':[{'step_id':x['step_id'],'outcome':'STEP_RECORDED','operation_code':'ACTUALIZACION_PERFIL_LF'} for x in items]}

class RecoveryTest(unittest.TestCase):
    def invoke(self,n=1,mutate=None,failure=None,suffix_response=None,request=None):
        calls=[]; view=deepcopy(snapshot(n)); fail=deepcopy(FAIL if failure is None else failure)
        if mutate: mutate(view['result']['snapshot'])
        def transport(body):
            calls.append(deepcopy(body))
            if body['action']=='profile_operation_next_step_v1': return 200,view
            return suffix_response if suffix_response is not None else (200,success(body['steps']))
        return resume_interrupted_batch(request or REQ,fail,transport),calls
    def test_resume_100_without_rewriting_90(self):
        out,calls=self.invoke(); self.assertEqual(out['outcome'],'BATCH_RECONCILED');self.assertEqual(out['reconciled_count'],1);self.assertEqual(out['recorded_count'],2);self.assertEqual(calls[1]['steps'],STEPS[1:]);self.assertEqual(len(calls),2)
    def test_resume_110(self):
        out,calls=self.invoke(2); self.assertEqual(out['reconciled_count'],2);self.assertEqual(calls[1]['steps'],STEPS[2:])
    def test_already_complete_no_writes(self):
        out,calls=self.invoke(3);self.assertEqual(out['recorded_count'],0);self.assertEqual(out['reconciled_count'],3);self.assertEqual(len(calls),1)
    def test_other_failure_no_recovery(self):
        out,calls=self.invoke(failure={**FAIL,'code':'JUDGE_REJECTED'});self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(calls,[])
    def test_normal_batch_no_recovery(self):
        out,calls=self.invoke(failure=success(STEPS));self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(calls,[])
    def test_failure_mid_batch_not_replayed(self):
        out,calls=self.invoke(failure={**FAIL,'recorded_count':1});self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(calls,[])
    def test_wrong_execution(self):
        out,calls=self.invoke(failure={**FAIL,'execution_id':'other'});self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(calls,[])
    def test_wrong_operation(self):
        out,calls=self.invoke(mutate=lambda v:v.update(operation_code='CREACION_PERFIL_LF'));self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(len(calls),1)
    def test_wrong_evidence_ref(self):
        out,calls=self.invoke(mutate=lambda v:v['verified_clean_step_refs'][IDS[0]].update(evidence_ref='other'));self.assertEqual(out['code'],'UPDATE_RESUME_PREFIX_NOT_VERIFIED');self.assertEqual(len(calls),1)
    def test_missing_clean_receipt(self):
        out,calls=self.invoke(mutate=lambda v:v['verified_clean_step_refs'].clear());self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(len(calls),1)
    def test_cursor_now_at_first_step_no_replay(self):
        out,calls=self.invoke(0);self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(len(calls),1)
    def test_missing_snapshot_projection(self):
        out,calls=self.invoke(mutate=lambda v:v.pop('verified_clean_step_refs'));self.assertEqual(out['code'],'UPDATE_RESUME_VERIFIED_READBACK_UNAVAILABLE');self.assertEqual(len(calls),1)
    def test_noncontiguous_prefix(self):
        out,calls=self.invoke(mutate=lambda v:v['verified_clean_step_refs'].update({IDS[2]:{'evidence_ref':'proof:2','execution_order':110}}));self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(len(calls),1)
    def test_order_mismatch(self):
        out,calls=self.invoke(2,mutate=lambda v:v['verified_clean_step_refs'][IDS[1]].update(execution_order=80));self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(len(calls),1)
    def test_closed_with_pending_step(self):
        out,calls=self.invoke(mutate=lambda v:v.update(execution_status='COMPLETED'));self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(len(calls),1)
    def test_rejection_in_suffix_not_retried(self):
        out,calls=self.invoke(suffix_response=(409,{'code':'JUDGE_REJECTED'}));self.assertEqual(out['code'],'JUDGE_REJECTED');self.assertEqual(len(calls),2)
    def test_uncertain_suffix_no_retry(self):
        out,calls=self.invoke(suffix_response=(0,{}));self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(len(calls),2)
    def test_wrong_suffix_receipt(self):
        result=success(STEPS[1:]);result['receipts'][0]['step_id']='other';out,calls=self.invoke(suffix_response=(200,result));self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(len(calls),2)
    def test_duplicate_request_rejected(self):
        out,calls=self.invoke(request={**REQ,'steps':[STEPS[0],STEPS[0]]});self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(calls,[])
    def test_wrong_caller(self):
        out,calls=self.invoke(failure={**FAIL,'caller':{'method':'wrong'}});self.assertEqual(out['outcome'],'BLOCKED');self.assertEqual(calls,[])

if __name__=='__main__':unittest.main()
