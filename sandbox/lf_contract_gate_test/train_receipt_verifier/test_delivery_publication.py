"""Regression of publication requirement consistency, with existing Train fixture."""
import copy
import unittest
from test_verify_train_receipt import completed_fixture
from verify_train_receipt import verify_delivery_publication

class Delivery(unittest.TestCase):
    def setUp(self):
        self.s=completed_fixture()
        self.pr=self.s["github_pull"]
        r=self.s["event"]["payload"]["receipt"]
        self.c={"verified":True,"pin_verified":True,"contract_sha256":"a"*64,
                "execution_id":"fixture:work","publication_requirement":"MIGRATION_APPLY_AND_READBACK",
                "repository":r["repository"],"pr":r["pr"],"head_sha":r["heads"]["final_head"],
                "migration_source_sha256":r["migration"]["source_sha256"],"migration_path":r["migration"]["path"]}
        self.main={"verified":True,"repository":r["repository"],"head_sha":r["heads"]["final_head"],
                   "merge_sha":r["merge"]["merge_sha"],"base_ref":"main","exact_source_verified":True}
    def run_check(self,db=None):
        return verify_delivery_publication(trusted_contract=self.c,github_pull=self.pr,
                                           main_readback=self.main,migration_snapshot=db)
    def test_merge_is_not_apply(self):
        self.assertEqual(self.run_check()["reason"],"DELIVERY_REQUIRED_DB_APPLY_READBACK_MISSING")
    def test_exact_train(self):
        out=self.run_check(self.s)
        self.assertEqual(out["state"],"PUBLICATION_REQUIREMENT_VERIFIED")
        self.assertFalse(out["overall_closed"]);self.assertFalse(out["effect_authority"])
    def test_source_only_when_declared(self):
        self.c["publication_requirement"]="SOURCE_PUBLICATION"
        self.assertEqual(self.run_check()["state"],"PUBLICATION_REQUIREMENT_VERIFIED")
    def test_missing_declaration(self):
        self.c["publication_requirement"]=None
        self.assertEqual(self.run_check()["reason"],"DELIVERY_PUBLICATION_REQUIREMENT_UNRESOLVED")
    def test_no_pin(self):
        self.c["pin_verified"]=False
        self.assertEqual(self.run_check()["reason"],"DELIVERY_PUBLICATION_REQUIREMENT_UNRESOLVED")
    def test_foreign_migration(self):
        self.c["migration_source_sha256"]="0"*64
        self.assertEqual(self.run_check(self.s)["reason"],"DELIVERY_REQUIRED_DB_APPLY_READBACK_MISMATCH")
    def test_wrong_head(self):
        self.c["head_sha"]="0"*40
        self.assertEqual(self.run_check(self.s)["reason"],"DELIVERY_SOURCE_PUBLICATION_IDENTITY_MISMATCH")
    def test_main_not_read(self):
        self.main["exact_source_verified"]=False
        self.assertEqual(self.run_check(self.s)["reason"],"DELIVERY_MAIN_READBACK_REQUIRED")
    def test_failed_db_readback(self):
        self.s["ledger_rows"]=[]
        self.assertEqual(self.run_check(self.s)["reason"],"DELIVERY_REQUIRED_DB_APPLY_READBACK_MISMATCH")
if __name__=="__main__": unittest.main()
