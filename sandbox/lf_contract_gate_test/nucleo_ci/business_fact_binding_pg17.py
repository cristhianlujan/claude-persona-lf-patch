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
    qualify_d03_business_reader(container, psql, sql_literal, root)

# Isolated successor of the existing D03 receipt reader. Keep its receipt
# authority and all PLATFORM predicates byte-for-byte, adapting only the catalog
# selection and business rule pin checks. Not a deployed function or new ledger.
def d03_business_reader_candidate(source):
    start = source.index("CREATE FUNCTION private.lf_normative_observations_readback_v1(")
    end = source.index("END $obs$;", start) + len("END $obs$;")
    reader = source[start:end]
    def replace_exact(old, new):
        nonlocal reader
        if reader.count(old) != 1:
            raise RuntimeError("D03_SOURCE_PREIMAGE_DRIFT")
        reader = reader.replace(old, new, 1)
    replace_exact("CREATE FUNCTION private.", "CREATE OR REPLACE FUNCTION private.")
    replace_exact("OR p_manifest->>'domain' IS DISTINCT FROM 'plataforma'",
        """OR coalesce(p_manifest->>'domain','') NOT IN ('plataforma','lf_ops','saly')
 OR (p_manifest->>'domain' IN ('lf_ops','saly') AND (
   p_occurrence->>'domain' IS DISTINCT FROM p_manifest->>'domain'
   OR p_occurrence->>'at_utc' IS DISTINCT FROM p_manifest->>'at_utc'
   OR NOT coalesce(pg_input_is_valid(p_manifest->>'at_utc','timestamp with time zone'),false)))""")
    replace_exact("IF item0->>'applicability' IS DISTINCT FROM 'SELECTED' THEN CONTINUE;END IF;",
        """IF item0->>'applicability' IS DISTINCT FROM 'SELECTED' THEN CONTINUE;END IF;
  -- Business package admission remains a separate authority. A supplied
  -- manifest cannot relabel a published rule/version or observation time.
  IF p_manifest->>'domain' IN ('lf_ops','saly') AND NOT EXISTS (
    SELECT 1 FROM (
      SELECT 'lf_ops' AS domain,regla,version,hash,estado,publicada_desde,exigible_desde,vigente_hasta,condicion
        FROM lf_ops.nucleo_regla_versiones
      UNION ALL
      SELECT 'saly',regla,version,hash,estado,publicada_desde,exigible_desde,vigente_hasta,condicion
        FROM saly.nucleo_regla_versiones
    ) v WHERE v.domain=p_manifest->>'domain' AND v.regla=item0->>'rule_code'
      AND to_jsonb(v.version)=item0->'revision' AND v.hash=item0->>'digest'
      AND v.estado='PUBLICADA' AND v.publicada_desde<=(p_manifest->>'at_utc')::timestamptz
      AND v.exigible_desde<=(p_manifest->>'at_utc')::timestamptz
      AND (v.vigente_hasta IS NULL OR v.vigente_hasta>(p_manifest->>'at_utc')::timestamptz)
      AND v.condicion IS NOT NULL
      AND NOT EXISTS (
        SELECT x#>>'{}' FROM jsonb_path_query(v.condicion,'$.**.hecho') x
        EXCEPT
        SELECT x#>>'{}' FROM jsonb_path_query(item0,'$.disposition.groups[*].required_facts[*]') x)
      AND NOT EXISTS (
        SELECT x#>>'{}' FROM jsonb_path_query(item0,'$.disposition.groups[*].required_facts[*]') x
        EXCEPT
        SELECT x#>>'{}' FROM jsonb_path_query(v.condicion,'$.**.hecho') x)
  ) THEN
    missing:=missing||jsonb_build_array(jsonb_build_object('rule_code',item0->>'rule_code',
      'reason','BUSINESS_RULE_PIN_UNRESOLVED'));
    CONTINUE;
  END IF;""")
    replace_exact("SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=fact0",
        """SELECT 1 FROM (
         SELECT 'plataforma' AS domain,codigo,tipo_dato FROM plataforma.nucleo_hechos
         UNION ALL SELECT 'lf_ops',codigo,tipo_dato FROM lf_ops.nucleo_hechos
         UNION ALL SELECT 'saly',codigo,tipo_dato FROM saly.nucleo_hechos
       ) h WHERE h.domain=p_manifest->>'domain' AND h.codigo=fact0""")
    return reader


def qualify_d03_business_reader(container, psql, sql_literal, root):
    # A separate disposable database prevents the candidate replacing the
    # live reader or even altering the regular PG17 test database.
    from uuid import uuid4
    db = "d03_business_" + uuid4().hex
    psql(container, "CREATE DATABASE " + db + ";")
    def execute(sql):
        return psql(container, sql, database=db).stdout.strip()
    try:
        report_class=runpy.run_path(str(root / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"))["ValidationReport"]
        report=report_class(("plataforma","lf_ops","saly"),name="d03-business-reader")
        n=0
        def record(domain,case,ok):
            nonlocal n
            n+=1
            report.check(domain,ok,"D03_BUSINESS_READER_CASE_FAILED",{"case":case,"action":"Restore the exact scoped reader and revalidate evidence."})
            print("D03_BUSINESS_READER_CASE",domain,case,"PASS" if ok else "FAIL",flush=True)
        setup = """
CREATE SCHEMA private;
CREATE SCHEMA plataforma;
CREATE SCHEMA lf_ops;
CREATE SCHEMA saly;
CREATE TABLE private.lf_evidence_resolver_registry_v1(
 resolver_id text, active boolean, trust_level text, provider text, verification_method text);
CREATE TABLE private.lf_evidence_ledger_v1(
 receipt_id uuid, subject_sha256 text, receipt_payload jsonb, resolver_id text,
 receipt_sha256 text, execution_id text, verification_state text, verification_payload jsonb,
 provider text, verification_method text);
INSERT INTO private.lf_evidence_resolver_registry_v1 VALUES ('fixture',true,'TRUSTED_PROVIDER_BOUND','fixture','fixture');
"""
        for domain in ("plataforma", "lf_ops", "saly"):
            setup += f"CREATE TABLE {domain}.nucleo_hechos(codigo text,tipo_dato text);"
            setup += f"INSERT INTO {domain}.nucleo_hechos VALUES ('fixture_fact','boolean');"
        for domain in ("lf_ops", "saly"):
            setup += f"""CREATE TABLE {domain}.nucleo_regla_versiones(
 regla text,version int,hash text,estado text,publicada_desde timestamptz,
 exigible_desde timestamptz,vigente_hasta timestamptz,condicion jsonb);
 INSERT INTO {domain}.nucleo_regla_versiones VALUES ('FIXTURE',1,repeat('a',64),'PUBLICADA',
 '2026-01-01','2026-01-01',NULL,'{{"hecho":"fixture_fact"}}'::jsonb);"""
        execute(setup)
        path = next((root / "supabase/migrations").glob("*_lf_normative_direct_consumption_v1.sql"))
        source = path.read_text()
        candidate = d03_business_reader_candidate(source)
        original = source[source.index("CREATE FUNCTION private.lf_normative_observations_readback_v1("):
                          source.index("END $obs$;") + len("END $obs$;")]
        # The fixture is explicitly not authenticated by the real authority.
        # The established D03 registry replay independently tests the real
        # producer/writer; this test exercises the exact existing reader.
        def literal(v):
            return sql_literal(json.dumps(v))+"::jsonb"
        def fixture(domain, value, suffix=1, resolver="fixture/ref", verified=True):
            occurrence={"execution_id":"fixture-"+domain,"domain":domain,"at_utc":"2026-02-01T00:00:00Z"}
            material={"occurrence":occurrence,"resolver_id":"fixture","output_code":"FIXTURE",
                      "producer_revision":"fixture","producer_digest":"b"*64,
                      "facts":{"fixture_fact":{"resolver_ref":resolver,"value":value}}}
            receipt=f"00000000-0000-0000-0000-{suffix:012d}"
            payload={"resolver_id":"fixture","normative_fact_material":material}
            execute("INSERT INTO private.lf_evidence_ledger_v1 VALUES ("+
                    sql_literal(receipt)+"::uuid,encode(sha256(convert_to("+literal(material)+"::text,'UTF8')),'hex'),"+
                    literal(payload)+",'fixture',repeat('c',64),"+sql_literal(occurrence["execution_id"])+
                    ","+sql_literal("VERIFIED" if verified else "UNVERIFIED")+
                    ",'{\"provider_readback_verified\":true,\"digest_recomputed\":true}'::jsonb,'fixture','fixture');")
            manifest={"schema_version":"NUCLEO_PACKAGE_MANIFEST_V1","domain":domain,"at_utc":occurrence["at_utc"],
                      "rules":[{"rule_code":"FIXTURE","revision":1,"digest":"a"*64,"applicability":"SELECTED",
                      "disposition":{"groups":[{"disposition":"APPLICABLE_DUE","condition_path":[],
                       "required_facts":["fixture_fact"],"fact_resolver_refs":{"fixture_fact":"fixture/ref"}}]}}]}
            return manifest,occurrence,[receipt]
        def read(m,o,ids):
            return json.loads(execute("SELECT private.lf_normative_observations_readback_v1("+
                               ",".join(map(literal,(m,o,ids)))+");"))
        platform=fixture("plataforma",True,1)
        execute(original)
        before=read(*platform)
        execute(candidate)
        record("plataforma","baseline_equivalence",before["status"]=="OBSERVATIONS_READBACK" and read(*platform)==before)
        for ix,domain in enumerate(("lf_ops","saly"),2):
            m,o,ids=fixture(domain,False,ix)
            result=read(m,o,ids)
            record(domain,"false",result["status"]=="OBSERVATIONS_READBACK" and result["observations"][0]["facts"]["fixture_fact"] is False)
            record(domain,"absent",read(m,o,[])["status"]=="UNDETERMINED")
            record(domain,"cross_receipt",read(m,o,platform[2])["status"]=="UNDETERMINED")
            record(domain,"cross_occurrence",read(m,dict(o,domain="plataforma"),ids)["status"]=="UNDETERMINED")
            drift=copy.deepcopy(m);drift["rules"][0]["digest"]="d"*64
            record(domain,"wrong_digest",read(drift,o,ids)["status"]=="UNDETERMINED")
            miss=copy.deepcopy(m);miss["rules"][0]["revision"]=2
            record(domain,"wrong_version",read(miss,o,ids)["status"]=="UNDETERMINED")
            extra=copy.deepcopy(m);extra["rules"][0]["disposition"]["groups"][0]["required_facts"].append("other_fact")
            record(domain,"extra_fact",read(extra,o,ids)["status"]=="UNDETERMINED")
            execute(f"DELETE FROM {domain}.nucleo_hechos WHERE codigo='fixture_fact';")
            record(domain,"missing_catalog_fact",read(m,o,ids)["status"]=="UNDETERMINED")
            execute(f"INSERT INTO {domain}.nucleo_hechos VALUES ('fixture_fact','boolean');")
            # No type coercion and no missing value interpreted as false.
            null=fixture(domain,None,ix+10)
            record(domain,"null",read(*null)["status"]=="UNDETERMINED")
            wrong=fixture(domain,"false",ix+20)
            record(domain,"wrong_type",read(*wrong)["status"]=="UNDETERMINED")
            unverified=fixture(domain,True,ix+30,verified=False)
            record(domain,"unverified",read(*unverified)["status"]=="UNDETERMINED")
            true=fixture(domain,True,ix+60)
            true_result=read(*true);record(domain,"true",true_result["status"]=="OBSERVATIONS_READBACK" and true_result["observations"][0]["facts"]["fixture_fact"] is True)
            wrong_ref=fixture(domain,True,ix+70,resolver="fixture/other")
            record(domain,"wrong_resolver",read(*wrong_ref)["status"]=="UNDETERMINED")
            execute(f"UPDATE {domain}.nucleo_regla_versiones SET exigible_desde='2026-03-01';")
            record(domain,"not_yet_due",read(m,o,ids)["status"]=="UNDETERMINED")
            execute(f"UPDATE {domain}.nucleo_regla_versiones SET exigible_desde='2026-01-01';")
            duplicate=fixture(domain,False,ix+40)
            record(domain,"duplicate",read(m,o,ids+duplicate[2])["status"]=="UNDETERMINED")
        report.raise_if_failed()
        print(f"D03_BUSINESS_READER_PG17_PASS {n}/{n} exact_reader_successor=true fixture_only=true no_effect=true",flush=True)
    finally:
        psql(container, "DROP DATABASE " + db + " WITH (FORCE);")
