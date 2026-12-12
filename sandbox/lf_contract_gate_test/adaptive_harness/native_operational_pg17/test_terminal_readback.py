"""Regression of the actual isolated runner exit predicate, not a native attestation."""
import copy
import runpy
import unittest
from pathlib import Path

m=runpy.run_path(str(Path(__file__).with_name("runner.py")))
check=m["terminal_readback"]
checkpoint=m["failure_checkpoint"]

class ExitGate(unittest.TestCase):
    def setUp(self):
        self.eid="test-fresh-execution"
        self.steps=[{"step_id":s} for s in ("first","second")]
        self.offer={"state":"NO_OPEN_DISPATCH","code":"EXECUTION_STATUS_COMPLETED"}
        self.history=[]; ds=[]; attempts=[]
        for i,s in enumerate(self.steps,1):
            step=s["step_id"]
            b={"execution_id":self.eid,"dispatch_id":i,"cursor_step":step,"lease_fence":i,
               "contract_pin_sha256":"a"*64,"dispatch_claim_sha256":"b"*64}
            ref="fixture://response/"+str(i)
            r={**b,"step_id":step,"attempt_id":i,"state":"CONSUMED","evidence_ref":ref,
               "receipt_sha256":"c"*64,"next_cursor":self.steps[i]["step_id"] if i<len(self.steps) else None}
            self.history.append({"binding":b,"receipt":r,"native_response_ref":ref})
            ds.append({"execution_id":self.eid,"dispatch_id":i,"cursor_step":step,"status":"DONE"})
            attempts.append({"step_id":step,"attempt_id":i,"outcome":"CLEAN","identity_verifiable":True})
        self.final={"execution":{"execution_id":self.eid,"status":"COMPLETED","state":"COMPLETED",
          "closed_state":"COMPLETED","resumable":False,"continuation":{"decision":"NOT_CONTINUABLE"},
          "lease":{"held":False},"steps_clean":2,"steps_total":2,"ledger":{"attempts":2}},
          "contracts_issued":2,"contracts_consumed":2,"dispatches":ds,"attempts":attempts}
    def verify(self):
        return check(self.final,self.history,self.steps,self.eid,self.offer)
    def reject(self,code):
        with self.assertRaisesRegex(RuntimeError,code): self.verify()
    def test_clean(self):
        self.assertEqual(self.verify()["state"],"TERMINAL_READBACK_VERIFIED")
    def test_open_offer(self):
        self.offer={"state":"OPEN"}; self.reject("OFFER_NOT_CLOSED")
    def test_unconsumed(self):
        self.final["contracts_consumed"]=1; self.reject("CONTRACTS_PENDING")
    def test_foreign_execution(self):
        self.history[0]["receipt"]["execution_id"]="foreign"; self.reject("READBACK_MISMATCH")
    def test_wrong_fence(self):
        self.history[0]["receipt"]["lease_fence"]=0; self.reject("READBACK_MISMATCH")
    def test_unverified_attempt(self):
        self.final["attempts"][0]["identity_verifiable"]=False; self.reject("READBACK_MISMATCH")
    def test_next_cursor(self):
        self.history[-1]["receipt"]["next_cursor"]="pending"; self.reject("READBACK_MISMATCH")
    def test_live_lease(self):
        self.final["execution"]["lease"]["held"]=True; self.reject("EXECUTION_NOT_CLOSED")
    def test_missing_attempt(self):
        self.final["attempts"].pop(); self.reject("LEDGER_COUNT_MISMATCH")
    def test_wrong_contract(self):
        self.history[0]["receipt"]["contract_pin_sha256"]="d"*64; self.reject("READBACK_MISMATCH")
    def test_unconsumed_history(self):
        self.history[0]["receipt"]["state"]="CLAIMED_NOT_CONSUMED"; self.reject("READBACK_MISMATCH")
    def test_failure_checkpoint(self):
        class Receiver:
            head="candidate"; run="active"
            def sql(self,*args): return {"execution":{"status":"IN_PROGRESS"},"offer":{"state":"OPEN"}}
        c=checkpoint(Receiver(),self.eid,[],{"state":"OPEN"},"transport")
        self.assertEqual(c["exit_gate"]["state"],"NONTERMINAL_OR_UNVERIFIED")
        self.assertFalse(c["exit_gate"]["durable_resume_attested"])
        self.assertEqual(c["exit_gate"]["canonical_readback"]["offer"]["state"],"OPEN")
    def test_readback_unavailable(self):
        class Receiver:
            head="candidate"; run="active"
            def sql(self,*args): raise RuntimeError("unavailable")
        c=checkpoint(Receiver(),self.eid,[],{"state":"OPEN"},"timeout")
        self.assertIsNone(c["exit_gate"]["canonical_readback"])
        self.assertFalse(c["exit_gate"]["durable_resume_attested"])

if __name__=="__main__": unittest.main()
