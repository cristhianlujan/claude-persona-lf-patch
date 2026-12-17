-- Candidate SC-07 + R-02 + R-03; exact current function preimages; Train only.
DO $patch$
DECLARE s text; old text; new text; anchor text; guard text; acl_before jsonb; acl_after jsonb;
BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_skill_business_scope_guard_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,schema_version}'='LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1'
 AND e.manifest#>>'{router_authority_receipt,producer_ref}'='public.lf_router_operation_catalog_match_v1'
 AND e.manifest#>>'{router_authority_receipt,router}'='ACT-0001'
 AND e.manifest#>>'{router_authority_receipt,operation_code}'=e.operation_code
 AND e.manifest#>>'{router_authority_receipt,action_code}'='UPDATE'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_repo}'=e.target_repo
 AND e.manifest#>>'{router_authority_receipt,target_code}'=e.target_code
 AND e.manifest#>>'{router_authority_receipt,target_type}'=e.target_type
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,route_eligibility_only}'='true'
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$')<>1 THEN RAISE EXCEPTION 'SC07_TRAIN_RECEIPT_REQUIRED'; END IF;
 IF md5(pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '451f8e4deebde034a5271184187c37c8'
 OR md5(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '0b6973d8fa94fb0c0d100743058e6be4'
 OR md5(pg_get_functiondef('public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure)) IS DISTINCT FROM '5518b63ac3a1707ffeda5989a9f1d5c4' THEN RAISE EXCEPTION 'SC07_PREIMAGE_DRIFT'; END IF;

 SELECT jsonb_object_agg(p.oid::regprocedure::text,to_jsonb(p.proacl::text)) INTO acl_before FROM pg_proc p WHERE p.oid IN ('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure,'public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure,'public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure);
 SELECT pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure) INTO s;
 old:=$old$     AND (
       NOT (p.applicability_contract ? 'selection_business')
       OR EXISTS (
         SELECT 1
         FROM public.lf_operation_execution parent
         WHERE parent.execution_id=v_ctx#>>'{input,execution_id}'
           AND parent.operation_code='EJECUCION_PERFIL_LF'
           AND parent.status='IN_PROGRESS'
           AND parent.target_code=p_profile_code
           AND parent.manifest#>>'{router_profile_handoff,channel}'=p_channel
           AND parent.manifest#>>'{router_profile_handoff,business}'=
               p.applicability_contract->>'selection_business'
           AND parent.manifest#>>'{router_profile_handoff,literal_request}'=
               v_ctx->>'request_text'
       )
     )$old$;
 new:=$new$     AND (
       (p.skill_code IN ('INPUT_GOVERNANCE_CONTEXT_PACK','PROFILE_UPDATE_APPLY','SCREEN_RULES_SNAPSHOT','SKILL_UPDATE_APPLY','PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE')
        AND NOT (p.applicability_contract ?| ARRAY['selection_business','selection_businesses'])
        AND NOT EXISTS (SELECT 1 FROM public.lf_skill_selector_policy_v1 sp
          WHERE sp.skill_code=p.skill_code AND sp.applicability_contract ?| ARRAY['selection_business','selection_businesses']))
       OR EXISTS (
         SELECT 1
         FROM public.lf_operation_execution parent
         WHERE parent.execution_id=v_ctx#>>'{input,execution_id}'
           AND parent.operation_code='EJECUCION_PERFIL_LF'
           AND parent.status='IN_PROGRESS'
           AND parent.target_code=p_profile_code
           AND parent.manifest#>>'{router_profile_handoff,channel}'=p_channel
           AND parent.manifest#>>'{router_profile_handoff,literal_request}'=v_ctx->>'request_text'
           AND (
             (p.applicability_contract ? 'selection_business'
              AND NOT (p.applicability_contract ? 'selection_businesses')
              AND p.applicability_contract->>'selection_business' IN ('LF','SALY')
              AND parent.manifest#>>'{router_profile_handoff,business}' =
                    p.applicability_contract->>'selection_business')
             OR
             (NOT (p.applicability_contract ? 'selection_business')
              AND p.applicability_contract->'selection_businesses' IN
                    ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)
              AND parent.manifest#>>'{router_profile_handoff,business}' IN ('LF','SALY'))
           )
       )
     )$new$;
 IF (length(s)-length(replace(s,old,'')))/length(old)<>1 THEN RAISE EXCEPTION 'SELECTOR_ANCHOR_DRIFT'; END IF;
 EXECUTE replace(s,old,new);
 SELECT pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure) INTO s;
 anchor:=$anchor$    elsif c.status<>'READY' then v_code:='SKILL_NOT_READY';$anchor$;
 guard:=$guard$    elsif not (
      (p_skill IN ('PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE' )
       and not exists (select 1 from public.lf_skill_selector_policy_v1 p where p.skill_code=p_skill))
      or (
        not (coalesce(p_input,'{}'::jsonb) ? 'execution_id'
             and p_input->>'execution_id' is distinct from p_execution_id)
        and exists (
          select 1 from public.lf_skill_selector_policy_v1 p
          where p.skill_code=p_skill and p.profile_code=v_prof
            and p.required_operation=c.required_operation
            and p.enabled and p.owner_decision_required is false
            and par.manifest#>>'{router_profile_handoff,channel}'=any(p.channels)
            and c.effect=any(p.allowed_effects)
            and (
              (p_skill IN ('INPUT_GOVERNANCE_CONTEXT_PACK','PROFILE_UPDATE_APPLY','SCREEN_RULES_SNAPSHOT','SKILL_UPDATE_APPLY','PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE' )
               and not (p.applicability_contract ?| array['selection_business','selection_businesses'])
               and not exists (select 1 from public.lf_skill_selector_policy_v1 sp where sp.skill_code=p_skill
                   and sp.applicability_contract ?| array['selection_business','selection_businesses']))
              or (
                exists (select 1 from public.lf_skill_selection_registry_v1 d where d.skill_code=p_skill
                  and d.descriptor_status='CURRENT' and nullif(d.source_revision,'') is not null
                  and d.descriptor->>'schema_version'='LF_SKILL_SELECTION_DESCRIPTOR_V1')
                and (
                  (p.applicability_contract ? 'selection_business'
                   and not (p.applicability_contract ? 'selection_businesses')
                   and p.applicability_contract->>'selection_business' in ('LF','SALY')
                   and par.manifest#>>'{router_profile_handoff,business}'=p.applicability_contract->>'selection_business')
                  or (not (p.applicability_contract ? 'selection_business')
                   and p.applicability_contract->'selection_businesses' in ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)
                   and par.manifest#>>'{router_profile_handoff,business}' in ('LF','SALY'))
                )
              )
            )
        )
      )
    ) then v_code:='SKILL_BUSINESS_POLICY_NOT_AUTHORIZED';$guard$;
 IF (length(s)-length(replace(s,anchor,'')))/length(anchor)<>1 THEN RAISE EXCEPTION 'INVOKER_ANCHOR_DRIFT'; END IF;
 EXECUTE replace(s,anchor,anchor||E'\n'||guard);
SELECT jsonb_object_agg(p.oid::regprocedure::text,to_jsonb(p.proacl::text)) INTO acl_after FROM pg_proc p WHERE p.oid IN ('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure,'public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure,'public.lf_profile_skill_invoke_selected_v1(text,text,text,jsonb,jsonb)'::regprocedure);
 IF acl_before IS DISTINCT FROM acl_after THEN RAISE EXCEPTION 'SC07_ACL_DRIFT'; END IF;
END $patch$;
