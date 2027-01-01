-- Opt-in ONLY in the isolated successor fixture, after the scope variant.
-- No backfill, admission switch or migration. Inject the evidence check before
-- V2 accepts the proposed 70, without trusting a previous 70 or user run list.
DO $candidate$
DECLARE
 fn regprocedure:='public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure;
 before_text text; original_acl aclitem[]; original_pin text;
 anchor constant text:=$old$    semantic_result:=p_evidence_payload->'semantic_judge_result';$old$;
 guard constant text:=$new$
    -- Inline receipts name the exact invocation. A deferred skill can have
    -- retries: one cited, material, validated result discharges that obligation.
    -- An unused sibling must not inherit the citation.
    if exists (
      with obligations as (
        select r->>'skill_code' as skill, r#>>'{result,skill_run_id}' as inline_run,
               r->>'status'='DEFERRED_NATIVE_SPEC_REQUIRED' as deferred
        from jsonb_array_elements(case when jsonb_typeof(input_step.evidence_payload->'skill_execution_receipts')='array'
             then input_step.evidence_payload->'skill_execution_receipts' end) r
        where r->>'status'='DEFERRED_NATIVE_SPEC_REQUIRED' or r#>>'{result,status}'='COMPLETED'
      )
      select from obligations o
      where not exists (
        select from public.lf_skill_invocation_v1 i
        where i.parent_execution_id=p_execution_id and i.skill_code=o.skill and i.status='COMPLETED'
          and (o.deferred or i.skill_run_id=o.inline_run)
          and private.lf_profile_skill_consumption_v1(p_execution_id,i.skill_run_id,p_evidence_payload)
              ->>'status'='PRECHECK_LINKED')
      union all
      select from public.lf_profile_skill_selection_receipt_v1 c
      where c.parent_execution_id=p_execution_id and not exists (
        select from obligations o where o.skill=c.skill_code and (o.deferred or o.inline_run=c.skill_run_id))
    ) then
      hard:=hard||jsonb_build_array('semantic_judge_v2_not_pass');
    end if;$new$;
BEGIN
 SELECT pg_get_functiondef(oid),proacl,encode(sha256(convert_to(prosrc,'UTF8')),'hex')
 INTO STRICT before_text,original_acl,original_pin FROM pg_proc WHERE oid=fn;
 IF original_pin IS DISTINCT FROM 'f8ae83d8a98a9ead855c379e7a5255ffaf6386c9f7793ab63422e8e9b2253b52'
    OR cardinality(string_to_array(before_text,anchor))<>2
    OR to_regprocedure('private.lf_profile_skill_consumption_v1(text,text,jsonb)') IS NULL
 THEN RAISE EXCEPTION 'SKILL_CONSUMPTION_TRUST_PREDECESSOR_DRIFT'; END IF;
 EXECUTE replace(before_text,anchor,anchor||guard);
 IF pg_get_functiondef(fn) IS DISTINCT FROM replace(before_text,anchor,anchor||guard)
    OR (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM original_acl
 THEN RAISE EXCEPTION 'SKILL_CONSUMPTION_TRUST_READBACK_DRIFT'; END IF;
END
$candidate$;
