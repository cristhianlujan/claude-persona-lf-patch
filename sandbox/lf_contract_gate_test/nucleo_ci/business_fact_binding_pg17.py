"""Sandbox-only projection contract. No production producer, evaluator or authority.

D03 receipt qualification is replayed independently by the existing runner.
Rows here model independently verified evidence; fixtures never accredit a business.
"""
import copy
import json
import runpy

def qualify(container, psql, sql_literal, root):
    report_class = runpy.run_path(str(root / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"))["ValidationReport"]
    def project(contract, rows):
        report = report_class(("coverage", "identity", "authority", "temporal", "value"), name="business-fact-projection")
        values = {}
        for obligation in contract:
            fact = obligation["fact"]
            matches = [r for r in rows if r.get("fact") == fact]
            report.check("coverage", len(matches) == 1, "FACT_CARDINALITY", {"fact":fact,"action":"Resolve exactly one independently verified observation."})
            for row in matches:
                for field in ("business", "rule", "version", "occurrence", "consumer"):
                    report.check("identity", row.get(field) == obligation[field], "FACT_IDENTITY_"+field.upper(),
                                 {"fact":fact,"action":"Resolve exact business, rule version, occurrence and consumer."})
                for field in ("producer", "revision", "receipt_sha256"):
                    report.check("authority", row.get(field) == obligation[field], "FACT_AUTHORITY_"+field.upper(),
                                 {"fact":fact,"action":"Read the pinned producer/receipt via the existing authority."})
                report.check("authority", row.get("verified") is True, "FACT_NOT_VERIFIED",
                             {"fact":fact,"action":"Obtain independent evidence readback; declaration is insufficient."})
                report.check("temporal", row.get("as_of") == obligation["as_of"], "FACT_STALE",
                             {"fact":fact,"action":"Resolve evidence for the admitted observation time."})
                report.check("value", "value" in row and row["value"] is not None, "FACT_UNKNOWN",
                             {"fact":fact,"action":"Keep absent/null evidence NOT_EVALUABLE."})
                if len(matches) == 1:
                    values[fact] = row.get("value")
        result = report.result()
        return result, values if result["verdict"] == "PASS" else None

    cases = ("true","false","boundary","missing","null","stale","cross_business","wrong_rule","wrong_version",
             "wrong_occurrence","wrong_consumer","wrong_producer","wrong_revision","wrong_receipt","unverified","duplicate","combined","idempotent")
    outer = report_class(tuple(schema+"_"+case for schema in ("lf_ops","saly") for case in cases),name="business-fact-binding-pg17")
    ast = {"op":"y","izq":{"hecho":"fixture_direct"},"der":{"op":">=","izq":{"hecho":"fixture_quantity"},"der":{"lit":10}}}
    for schema in ("lf_ops","saly"):
        # Two test-only obligations, with distinct pins and an exact consumer identity.
        contract = [{"fact":fact,"business":schema,"rule":"FIXTURE_ONLY","version":1,"occurrence":"fixture-occurrence",
                     "consumer":"fixture-consumer","producer":"fixture-producer-"+fact,"revision":"a"*64,
                     "receipt_sha256":pin*64,"as_of":"2026-01-01T00:00:00Z"}
                    for fact,pin in (("fixture_direct","b"),("fixture_quantity","c"))]
        baseline = [dict(obligation,verified=True,value=value) for obligation,value in zip(contract,(True,10))]
        def evaluate(rows):
            result, values = project(contract, rows)
            if values is None:
                return "NOT_EVALUABLE", {f["code"] for f in result["failures"]}
            query = "SELECT "+schema+".nucleo_eval_v1("+sql_literal(json.dumps(ast))+"::jsonb,"+sql_literal(json.dumps(values))+"::jsonb);"
            value = psql(container, query, check=False)
            if value.returncode:
                return "EVALUATOR_ERROR", set()
            return value.stdout.strip(), set()
        def record(case, ok):
            outer.check(schema+"_"+case,ok,"BUSINESS_FACT_CASE_FAILED",{"case":case,"schema":schema,"action":"Restore exact evidence projection and replay the existing Núcleo evaluator."})
            print("BUSINESS_FACT_BINDING_CASE "+schema+" "+case+" "+("PASS" if ok else "FAIL"),flush=True)
        record("true",evaluate(baseline)==("true",set()))
        rows=copy.deepcopy(baseline); rows[0]["value"]=False
        record("false",evaluate(rows)==("false",set()))
        rows=copy.deepcopy(baseline); rows[1]["value"]=9
        record("boundary",evaluate(rows)==("false",set()) and evaluate(baseline)==("true",set()))
        negatives = {
          "null":("value",None,"FACT_UNKNOWN"),"stale":("as_of","2025-01-01T00:00:00Z","FACT_STALE"),
          "cross_business":("business","other","FACT_IDENTITY_BUSINESS"),"wrong_rule":("rule","OTHER","FACT_IDENTITY_RULE"),
          "wrong_version":("version",2,"FACT_IDENTITY_VERSION"),"wrong_occurrence":("occurrence","other","FACT_IDENTITY_OCCURRENCE"),
          "wrong_consumer":("consumer","other","FACT_IDENTITY_CONSUMER"),"wrong_producer":("producer","other","FACT_AUTHORITY_PRODUCER"),
          "wrong_revision":("revision","d"*64,"FACT_AUTHORITY_REVISION"),"wrong_receipt":("receipt_sha256","e"*64,"FACT_AUTHORITY_RECEIPT_SHA256"),
          "unverified":("verified",False,"FACT_NOT_VERIFIED")}
        record("missing",evaluate(baseline[1:])==("NOT_EVALUABLE",{"FACT_CARDINALITY"}))
        record("duplicate",evaluate(baseline+[baseline[0]])==("NOT_EVALUABLE",{"FACT_CARDINALITY"}))
        for case,(field,value,code) in negatives.items():
            rows=copy.deepcopy(baseline); rows[0][field]=value
            record(case,evaluate(rows)==("NOT_EVALUABLE",{code}))
        rows=copy.deepcopy(baseline)
        for field,value,code in negatives.values():
            rows[0][field]=value
        record("combined",evaluate(rows)==("NOT_EVALUABLE",{v[2] for v in negatives.values()}))
        record("idempotent",evaluate(baseline)==evaluate(baseline)==("true",set()))
    outer.raise_if_failed()
    print("BUSINESS_FACT_BINDING_PG17_PASS 36/36 fixture_only=true no_business_accreditation=true",flush=True)
