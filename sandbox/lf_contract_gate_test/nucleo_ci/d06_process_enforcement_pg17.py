"""Emit a rollback-only test of the exact D06 decision and D07 postcondition slices."""
from pathlib import Path

base = Path(__file__).resolve().parents[3] / "supabase/migrations"
migration, = base.glob("*_lf_d06_process_enforcement_v1.sql")
sql = migration.read_text()
apply = sql.split("$apply$")[1]
order = sql.split("$order$")[1]
print(r"""
BEGIN;
CREATE SCHEMA private;
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql AS
 $$ SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex') $$;
CREATE FUNCTION private.lf_d07_recorded_step_scope_v1(text) RETURNS jsonb LANGUAGE sql AS
 $$ SELECT '{"owner":"pinned"}'::jsonb $$;
DO $tests$
DECLARE
 v_execution record; v_contract record; v_enforce boolean; v_existing_retryable boolean:=false;
 v_shadow_receipt jsonb; v_block_code text; v_block_details jsonb; v_order jsonb; v_d07_recorded jsonb;
 p_execution_id text:='run'; p_step_id text:='step'; p_evidence_payload jsonb:='{}';
 t record; rejected boolean; failures text[]:='{}';
BEGIN
 SELECT 'org/repo' AS target_repo INTO v_execution;
 SELECT 'fallback' AS blocking_code INTO v_contract;
 FOR t IN SELECT * FROM (VALUES
 ('legacy','BLOCK',false,false),('clean','ALLOW',false,false),
 ('unknown','ALLOW_WITH_UNDETERMINED',false,false),('deny','BLOCK',true,false),
 ('repair','REPAIR',true,false),('tamper','ALLOW',false,true),
 ('missing','BLOCK',true,true),('foreign','REPAIR',true,true),('expired','BLOCK',true,true),
 ('wrong_owner','BLOCK',true,true),('no_action','BLOCK',true,true),('no_budget','BLOCK',true,true),
 ('no_occurrence','ALLOW',false,true),('exhausted','BLOCK',true,false)
 ) cases(label,decision,denied,invalid) LOOP
   v_enforce:=t.label<>'legacy'; v_block_code:=NULL; rejected:=false;
   v_shadow_receipt:='{"execution_id":"run","step_id":"step","event":"ENTER","effect_authority":false,
     "recorder_observation":{"mode":"ENFORCED","applied":true},
     "stage_context":{"harness":{"producer_binding":{"state":"DECLARATION_VERIFIED"},"step_contract_pin_match":true}},
     "occurrence":{"execution_id":"run","step_id":"step","authority_receipt_ref":"github-oidc://org/repo/actions/runs/123456"}}';
   v_shadow_receipt:=jsonb_set(v_shadow_receipt,'{recorder_observation,payload_sha256}',
     to_jsonb(private.lf_sha256_jsonb_v1(p_evidence_payload)));
   v_shadow_receipt:=jsonb_set(v_shadow_receipt,'{occurrence,request_sha256}',to_jsonb(repeat('a',64)))
      ||jsonb_build_object('decision',t.decision);
   IF t.label='no_occurrence' THEN v_shadow_receipt:=v_shadow_receipt-'occurrence'; END IF;
   v_shadow_receipt:=v_shadow_receipt||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(v_shadow_receipt));
   IF t.label='tamper' THEN v_shadow_receipt:=v_shadow_receipt||'{"changed":true}'::jsonb; END IF;
   v_order:=jsonb_build_object('state',case when t.label='exhausted' then 'BLOCKED' else 'OFFERED' end,
      'execution_id','run','step_id',case when t.label='foreign' then 'other' else 'step' end,
      'source_d06_receipt_sha256',v_shadow_receipt->>'receipt_sha256',
      'deadline',clock_timestamp()+case when t.label='expired' then interval '-1 hour' else interval '1 hour' end,
      'action',case when t.label='no_action' then '' else 'Reconcile source' end,
      'carrier',jsonb_build_object('owner',case when t.label='wrong_owner' then 'other' else 'pinned' end),
      'budget','{"attempts_used":1,"max_attempts":3,"remaining":2}'::jsonb);
   IF t.label='no_budget' THEN v_order:=v_order-'budget'; END IF;
   v_d07_recorded:=CASE WHEN t.label='missing' THEN NULL ELSE jsonb_build_object('order',v_order) END;
   BEGIN
""" + apply + """
     IF (v_block_code IS NOT NULL)<>t.denied THEN failures:=array_append(failures,t.label||':decision'); END IF;
""" + order + """
   EXCEPTION WHEN raise_exception THEN
     IF SQLERRM NOT LIKE 'Reconcile D06%' AND SQLERRM NOT LIKE 'Recover the same D07%' THEN RAISE; END IF;
     rejected:=true;
   END;
   IF rejected<>t.invalid THEN failures:=array_append(failures,t.label||':integrity'); END IF;
 END LOOP;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION 'Correct the failed cases: %',failures; END IF;
END $tests$;
ROLLBACK;
""")
