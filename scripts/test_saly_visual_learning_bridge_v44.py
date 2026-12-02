"""Cross-language transport: actual Python extractor -> exact SQL RPC, isolated PG17.
Synthetic source facts; not visual quality or production evidence.
"""
import os
from copy import deepcopy
import psycopg
from psycopg.types.json import Jsonb
from saly_creative_contract_v4 import canonical
from saly_creative_cognition_v44 import digest, QUESTIONS, seal_payload
from saly_creative_learning_v44 import evidence_pack, analysis_context, admit_semantic_analysis

def txt(x): return canonical(x).decode("utf-8")

def run():
    assert os.environ.get("PGHOST")=="127.0.0.1"
    assert os.environ.get("PGDATABASE")=="visual_evidence_ci"
    with psycopg.connect() as conn:
        with conn.cursor() as cur:
            cur.execute("select current_database(),current_setting('server_version_num')::int/10000")
            assert cur.fetchone()==("visual_evidence_ci",17)
            def rpc(name,arg):
                assert name in {"lf_saly_visual_candidate_record_v1","lf_saly_visual_review_record_v1","lf_saly_visual_learning_proposals_record_v1"}
                cur.execute("select public."+name+"(%s)",(Jsonb(arg),))
                return cur.fetchone()[0]
            order,item=90001,91001
            sha="a"*64; pngsha="c"*64
            ctx={"schema":"SALY_COGNITIVE_GATE_V1","order_id":order,"spec_sha256":sha,"mode":"PRODUCTION",
                 "engine":"DETERMINISTIC_RECIPE","engine_version":"4.2","device":{"width":1206,"height":2622}}
            prepared={"context":ctx,"assessment":{"attempt":1,"previous_review_sha256":None}}
            receipt={"sha256":pngsha,"mode":"PRODUCTION","engine":"DETERMINISTIC_RECIPE","engine_version":"4.2",
                     "final_ocr":"PASS","literals_missing":0,"design_qa":{"score":4}}
            candidate={"prepared_sha256":digest(prepared),"context_sha256":digest(ctx),
                       "receipt_sha256":digest(receipt),"candidate_sha256":pngsha,"attempt":1}
            cur.execute("insert into storage.objects values(%s,%s,%s)",("saly-creative-renders","v44-candidates/order-90001/"+pngsha+".png",Jsonb({"size":80,"mimetype":"image/png"})))
            req={"order_id":order,"attempt":1,"workflow_run_id":"70001","prepared_text":txt(prepared),
                 "candidate_text":txt(candidate),"context_text":txt(ctx),"receipt_text":txt(receipt),"png_bytes":80}
            assert rpc("lf_saly_visual_candidate_record_v1",req)["state"]=="RECORDED_CANDIDATE"
            criteria={d:{"status":"DEFECT","observation":"Fixture con acentos: región "+d} for d in QUESTIONS}
            review={"schema":"SALY_COGNITIVE_GATE_V1","order_id":order,"spec_sha256":sha,"attempt":1,
                    "mode":"PRODUCTION","candidate_sha256":pngsha,"receipt_sha256":digest(receipt),
                    "context_sha256":digest(ctx),"state":"REVISE","technical_qa":receipt["design_qa"],
                    "technical_block":True,"review":{"candidate_envelope_sha256":digest(candidate),"criteria":criteria,"comparison":None}}
            reqr={"order_id":order,"attempt":1,"workflow_run_id":"70002","review_text":txt(review)}
            assert rpc("lf_saly_visual_review_record_v1",reqr)["review_sha256"]==digest(review)
            cur.execute("insert into saly.creative_owner_decisions_v1 values(%s,%s,%s,now())",(item,"REVISE","Fixture: evaluación, no aprobación"))
            cur.execute("insert into saly.creative_runs values(%s,%s,%s,%s,%s,%s,now())",(70001,order,item,1,"FAILED","SYNTHETIC_ERROR"))
            cur.execute("select public.lf_saly_visual_learning_sources_v1(%s)",(order,))
            src=cur.fetchone()[0]
            pack=evidence_pack(order,item,src["reviews"],src["render_rows"],src["owner_rows"],src["run_rows"])
            assert len(pack["payload"]["events"])==15
            assert pack==evidence_pack(order,item,src["reviews"]*2,src["render_rows"],src["owner_rows"]*2,src["run_rows"]*2)
            c=analysis_context(pack,[])
            events=pack["payload"]["events"]
            chosen=next(e for e in events if e["kind"]=="JUDGE_OBSERVATION")
            answer={"schema":"VISUAL_LEARNING_ANALYSIS_V1","context_sha256":c["sha256"],"findings":[{
                "dimension":chosen["payload"]["dimension"],"scope":"TRANSVERSAL","phase":"QA","kind":"ERROR_PREVENTION",
                "evidence_ids":[chosen["event_id"]],"observation":"Synthetic observation of a specific criterion",
                "root_cause":"Hypothesis, not a confirmed causal mechanism","certainty":"HYPOTHESIS",
                "principle":"Test evidence integrity and retain uncertainty","validation_plan":"Run an original negative and a separate holdout",
                "duplicate_keys":[]}],"unclassified_events":[{"event_id":e["event_id"],"reason":"Synthetic fixture residual"} for e in events if e!=chosen]}
            proposal=admit_semantic_analysis(c,answer)
            request={"order_id":order,"workflow_run_id":"70003","source_text":txt(src),"evidence_pack_text":txt(pack["payload"]),
                     "analysis_context_text":txt(c["payload"]),"proposal_text":txt(proposal["payload"])}
            out=rpc("lf_saly_visual_learning_proposals_record_v1",request)
            assert out["state"]=="PENDING_GOVERNED_HOMOLOGATION" and out["candidate_count"]==1 and out["proposal_sha256"]==proposal["sha256"]
            assert rpc("lf_saly_visual_learning_proposals_record_v1",request)["state"]=="IDEMPOTENT"
            cur.execute("select count(*) from saly.creative_renders_v1")
            assert cur.fetchone()[0]==0
        conn.rollback()
    print("VISUAL_LEARNING_PYTHON_TO_EXACT_SQL_BRIDGE_PASS_15_EVENTS_1_CANDIDATE_ROLLBACK")
if __name__=="__main__": run()
