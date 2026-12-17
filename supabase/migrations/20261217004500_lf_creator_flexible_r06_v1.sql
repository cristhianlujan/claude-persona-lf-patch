-- R06: subscriptions are data, not effect grants. Exact rows always win.
BEGIN;
-- Conditional reference: the old FK cannot represent a wildcard.
-- Preserve exact reference existence and reverse RESTRICT; pattern rows never
-- become fictitious skill catalogue entries.
ALTER TABLE public.lf_skill_selector_policy_v1
 DROP CONSTRAINT lf_skill_selector_policy_v1_skill_code_fkey,
 ADD CONSTRAINT lf_skill_selector_policy_v1_code_shape_r06 CHECK
 (skill_code ~ '^[A-Z][A-Z0-9_]{2,63}$' OR skill_code='*' OR skill_code ~ '^[A-Z][A-Z0-9_]{0,62}\*$');

CREATE FUNCTION private.lf_skill_policy_reference_guard_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $fn$
BEGIN
 IF right(NEW.skill_code,1)<>'*' THEN
   PERFORM 1 FROM public.lf_skill_catalog_v1 WHERE skill_code=NEW.skill_code FOR KEY SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='LF_SKILL_POLICY_EXACT_REFERENCE_MISSING'; END IF;
 END IF;
 RETURN NEW;
END $fn$;
CREATE TRIGGER lf_skill_policy_reference_guard_r06 BEFORE INSERT OR UPDATE OF skill_code
 ON public.lf_skill_selector_policy_v1 FOR EACH ROW EXECUTE FUNCTION private.lf_skill_policy_reference_guard_v1();

CREATE FUNCTION private.lf_skill_catalog_reference_guard_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $fn$
BEGIN
 IF TG_OP='TRUNCATE' THEN
   RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='LF_SKILL_CATALOG_TRUNCATE_RESTRICTED';
 END IF;
 IF TG_OP='UPDATE' AND NEW.skill_code=OLD.skill_code THEN RETURN NEW; END IF;
 -- Fail closed under snapshot isolation for destructive key changes: the
 -- reference check must see committed policy inserts, not an old snapshot.
 IF current_setting('transaction_isolation') NOT IN ('read committed','read uncommitted') THEN
   RAISE EXCEPTION USING ERRCODE='40001',MESSAGE='LF_SKILL_CATALOG_REFERENCE_READ_COMMITTED_REQUIRED';
 END IF;
 IF EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 WHERE skill_code=OLD.skill_code) THEN
   RAISE EXCEPTION USING ERRCODE='23503',MESSAGE='LF_SKILL_CATALOG_REFERENCE_RESTRICTED';
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $fn$;
CREATE TRIGGER lf_skill_catalog_reference_guard_r06 AFTER DELETE OR UPDATE OF skill_code
 ON public.lf_skill_catalog_v1 FOR EACH ROW EXECUTE FUNCTION private.lf_skill_catalog_reference_guard_v1();
CREATE TRIGGER lf_skill_catalog_truncate_guard_r06 BEFORE TRUNCATE ON public.lf_skill_catalog_v1
 FOR EACH STATEMENT EXECUTE FUNCTION private.lf_skill_catalog_reference_guard_v1();

-- One-time translation of the exact previous global allowlist into the
-- existing policy data. No new subscription or grant is installed.
UPDATE public.lf_skill_selector_policy_v1 p
 SET applicability_contract=p.applicability_contract||jsonb_build_object('selection_scope',
  CASE WHEN p.skill_code IN ('INPUT_GOVERNANCE_CONTEXT_PACK','PROFILE_UPDATE_APPLY','SCREEN_RULES_SNAPSHOT','SKILL_UPDATE_APPLY','PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE')
    THEN 'GLOBAL' ELSE 'LEGACY_HIDDEN' END)
 WHERE NOT (p.applicability_contract ?| ARRAY['selection_business','selection_businesses','selection_scope']);

CREATE FUNCTION private.lf_skill_subscription_valid_v1(p jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog,public AS $fn$
 SELECT coalesce(jsonb_typeof(p)='object' AND p ?& ARRAY['channels','allowed_effects','domains','tags']
   AND (p-ARRAY['channels','allowed_effects','domains','tags'])='{}'::jsonb
   AND NOT EXISTS(SELECT 1 FROM unnest(ARRAY['channels','allowed_effects','domains','tags']) k
     WHERE jsonb_typeof(p->k) IS DISTINCT FROM 'array'
       OR CASE WHEN jsonb_typeof(p->k)='array' THEN jsonb_array_length(p->k)=0 OR EXISTS(
         SELECT 1 FROM jsonb_array_elements(p->k) x
          WHERE jsonb_typeof(x)<>'string' OR nullif(btrim(x#>>'{}'),'') IS NULL)
          ELSE true END)
   AND (p->'channels') <@ coalesce((SELECT jsonb_agg(DISTINCT ch) FROM public.lf_profile_selector_policy_v1 psp CROSS JOIN LATERAL unnest(psp.channels) ch),'[]'::jsonb)
   AND (p->'allowed_effects') <@ '["READ_ONLY","PROPOSE_ONLY","WRITE_GOVERNED"]'::jsonb,false)
$fn$;

-- Internal context-bearing overload verifies the existing parent binding;
-- two-argument discovery never fabricates a business context.
CREATE FUNCTION private.skill_resolve_v1(p_profile_code text,p_channel text,p_ctx jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,public,private AS $fn$
 WITH policy AS MATERIALIZED (
 SELECT p.*,right(p.skill_code,1)='*' AS pattern,
        p.applicability_contract->'subscription' AS criterion
 FROM public.lf_skill_selector_policy_v1 p WHERE p.profile_code=p_profile_code
 ), authority AS (
 SELECT EXISTS(SELECT 1 FROM public.lf_profile_selection_registry_v1 d
 JOIN public.lf_profile_selector_policy_v1 p USING(profile_code)
 WHERE d.profile_code=p_profile_code AND d.descriptor_status='CURRENT' AND p_channel=ANY(p.channels)) ok
 ), parent AS (
 SELECT e.manifest#>>'{router_profile_handoff,business}' AS business
 FROM public.lf_operation_execution e WHERE e.execution_id=p_ctx#>>'{input,execution_id}'
 AND e.operation_code='EJECUCION_PERFIL_LF' AND e.status='IN_PROGRESS' AND e.target_code=p_profile_code
 AND e.manifest#>>'{router_profile_handoff,channel}'=p_channel
 AND e.manifest#>>'{router_profile_handoff,literal_request}'=p_ctx->>'request_text'
 ), exact_rows AS (
 SELECT p.skill_code,p.selection_mode,p.required_operation,p.allowed_effects,p.owner_decision_required,
 p.applicability_contract,p.enabled,'EXPLICIT'::text reason,p.skill_code policy_skill_code,
 c.status catalog_status,c.effect,c.required_operation catalog_operation,c.handler_fn,c.input_required,
 d.descriptor_status,d.descriptor,d.source_revision,d.source_ref
 FROM policy p LEFT JOIN public.lf_skill_catalog_v1 c USING(skill_code)
 LEFT JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
 WHERE NOT p.pattern AND p.enabled AND p_channel=ANY(p.channels)
 AND (
 (coalesce(p.applicability_contract->>'selection_scope','GLOBAL')='GLOBAL'
 AND NOT(p.applicability_contract ?| ARRAY['selection_business','selection_businesses'])
 AND NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 sp WHERE sp.skill_code=p.skill_code
 AND sp.applicability_contract ?| ARRAY['selection_business','selection_businesses']))
 OR EXISTS(SELECT 1 FROM parent b WHERE
 ((p.applicability_contract ? 'selection_business') AND NOT(p.applicability_contract ? 'selection_businesses')
 AND EXISTS(SELECT 1 FROM public.lf_router_business_catalog_v1 bc WHERE bc.status='ENABLED' AND bc.business_code=b.business)
 AND b.business=p.applicability_contract->>'selection_business')
 OR (NOT(p.applicability_contract ? 'selection_business')
 AND jsonb_typeof(p.applicability_contract->'selection_businesses')='array'
 AND (p.applicability_contract->'selection_businesses') ? b.business
 AND (p.applicability_contract->'selection_businesses') <@ coalesce((SELECT jsonb_agg(bc.business_code) FROM public.lf_router_business_catalog_v1 bc WHERE bc.status='ENABLED'),'[]'::jsonb)
 AND EXISTS(SELECT 1 FROM public.lf_router_business_catalog_v1 bc WHERE bc.status='ENABLED' AND bc.business_code=b.business))))
 ), matched AS (
 SELECT c.skill_code,p.selection_mode,p.required_operation,p.allowed_effects,p.owner_decision_required,
 p.applicability_contract,p.enabled,'SUBSCRIPTION'::text reason,p.skill_code policy_skill_code,
 c.status catalog_status,c.effect,c.required_operation catalog_operation,c.handler_fn,c.input_required,
 d.descriptor_status,d.descriptor,d.source_revision,d.source_ref
 FROM policy p JOIN public.lf_skill_catalog_v1 c
 ON starts_with(c.skill_code,left(p.skill_code,length(p.skill_code)-1))
 AND c.required_operation=p.required_operation
 JOIN public.lf_skill_selection_registry_v1 d ON d.skill_code=c.skill_code
 WHERE p.pattern AND private.lf_skill_subscription_valid_v1(p.criterion)
 AND p_channel=ANY(p.channels) AND (p.criterion->'channels') ? p_channel
 AND c.effect=ANY(p.allowed_effects) AND (p.criterion->'allowed_effects') ? c.effect
 AND (p.criterion->'domains') ? (d.descriptor->>'domain')
 AND jsonb_typeof(d.descriptor->'tags')='array'
 AND (d.descriptor->'tags') @> (p.criterion->'tags')
 AND c.status='READY' AND d.descriptor_status='CURRENT'
 AND NOT EXISTS(SELECT 1 FROM policy ex WHERE NOT ex.pattern AND ex.skill_code=c.skill_code)
 -- No wildcard can weaken the existing business-scoped policy boundary.
 AND NOT(p.applicability_contract ?| ARRAY['selection_business','selection_businesses'])
 AND NOT EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 sp WHERE sp.skill_code=c.skill_code
 AND sp.applicability_contract ?| ARRAY['selection_business','selection_businesses'])
 ), chosen AS (
 SELECT DISTINCT ON (m.skill_code) m.* FROM matched m
 WHERE m.enabled AND NOT EXISTS(SELECT 1 FROM matched x WHERE x.skill_code=m.skill_code AND NOT x.enabled)
 ORDER BY m.skill_code,length(m.policy_skill_code) DESC,m.policy_skill_code
 ), candidates AS (
 SELECT * FROM exact_rows UNION ALL SELECT * FROM chosen
 ), failures AS (
 SELECT 'authority'::text domain,'SKILL_PROFILE_AUTHORITY_INVALID'::text code,
 'Resolve a CURRENT profile and authorized channel'::text action,jsonb_build_object('profile_code',p_profile_code,'channel',p_channel) detail
 WHERE NOT (SELECT ok FROM authority)
 UNION ALL SELECT 'criterion','SKILL_SUBSCRIPTION_CRITERION_INVALID','Declare valid channels, allowed_effects, domains and tags without widening authority',
 jsonb_build_object('policy_skill_code',skill_code) FROM policy WHERE pattern AND enabled
 AND (NOT private.lf_skill_subscription_valid_v1(criterion) OR applicability_contract ?| ARRAY['selection_business','selection_businesses'])
 UNION ALL SELECT 'catalog','SKILL_POLICY_CATALOG_SOURCE_INVALID','Recover READY catalogue and CURRENT exact source with compatible operation and effect',
 jsonb_build_object('skill_code',skill_code) FROM candidates WHERE
 (selection_mode IN ('SEMANTIC_OPTIONAL','DETERMINISTIC_REQUIRED') AND catalog_status='READY'
 AND descriptor_status='CURRENT' AND catalog_operation=required_operation AND effect=ANY(allowed_effects)
 AND nullif(source_revision,'') IS NOT NULL AND descriptor->>'schema_version'='LF_SKILL_SELECTION_DESCRIPTOR_V1') IS NOT TRUE
 UNION ALL SELECT 'owner','SKILL_OWNER_AUTHORITY_REQUIRED','Obtain owner authorization through the existing policy route',
 jsonb_build_object('skill_code',skill_code) FROM candidates WHERE owner_decision_required
 ), domains(domain) AS (VALUES('authority'),('criterion'),('catalog'),('owner'))
 SELECT jsonb_build_object('profile_code',p_profile_code,'channel',p_channel,'effect_authority',false,
 'skills',CASE WHEN EXISTS(SELECT 1 FROM failures) THEN '[]'::jsonb ELSE
 coalesce((SELECT jsonb_agg(to_jsonb(c) ORDER BY skill_code) FROM candidates c),'[]'::jsonb) END,
 'validation_report',jsonb_build_object('verdict',CASE WHEN EXISTS(SELECT 1 FROM failures) THEN 'FAIL' ELSE 'PASS' END,
 'domains',(SELECT jsonb_object_agg(d.domain,CASE WHEN EXISTS(SELECT 1 FROM failures f WHERE f.domain=d.domain) THEN 'FAIL' ELSE 'PASS' END) FROM domains d),
 'failures',coalesce((SELECT jsonb_agg(to_jsonb(f) ORDER BY domain,code,detail) FROM failures f),'[]'::jsonb),
 'failure_count',(SELECT count(*) FROM failures),'domains_not_run','[]'::jsonb))
$fn$;
CREATE FUNCTION private.skill_resolve_v1(p_profile_code text,p_channel text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 SELECT private.skill_resolve_v1(p_profile_code,p_channel,'{}'::jsonb)
$fn$;
REVOKE ALL ON FUNCTION private.lf_skill_policy_reference_guard_v1(),private.lf_skill_catalog_reference_guard_v1(),
 private.lf_skill_subscription_valid_v1(jsonb),private.skill_resolve_v1(text,text,jsonb),private.skill_resolve_v1(text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.lf_skill_subscription_valid_v1(jsonb),private.skill_resolve_v1(text,text,jsonb),private.skill_resolve_v1(text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.lf_profile_skill_selection_prepare_context_v1(p_profile_code text, p_channel text, p_decision jsonb, p_ctx jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_required jsonb:='[]'::jsonb;v_candidates jsonb:='[]'::jsonb;
 v_selected jsonb:='[]'::jsonb;v_findings jsonb:='[]'::jsonb;
 v_unavailable jsonb:='[]'::jsonb;v_input jsonb;
 v_item jsonb;v_choices jsonb;v_one jsonb;v_reason text;v_refs jsonb;
 v_ctx jsonb:=coalesce(p_ctx,'{}'::jsonb);
 r record;n integer;k text;v_resolution jsonb;
BEGIN
 IF nullif(btrim(coalesce(p_profile_code,'')),'') IS NULL
 OR NOT EXISTS(SELECT 1 FROM public.lf_profile_selector_policy_v1 p WHERE p_channel=ANY(p.channels))
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PROFILE_CHANNEL_INVALID'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_profile_selection_registry_v1 d
  JOIN public.lf_profile_selector_policy_v1 p USING(profile_code)
  WHERE d.profile_code=p_profile_code AND d.descriptor_status='CURRENT'
    AND p_channel=ANY(p.channels))
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PROFILE_AUTHORITY_INVALID'); END IF;
 IF jsonb_typeof(v_ctx)<>'object' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CONTEXT_TRANSPORT_INVALID'); END IF;
 IF v_ctx<>'{}'::jsonb AND (
     v_ctx->>'profile_code' IS DISTINCT FROM p_profile_code
     OR v_ctx->>'channel' IS DISTINCT FROM p_channel
     OR coalesce(v_ctx->>'step','') !~ '^(30|40|45|47|50|60|70|80)$')
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CONTEXT_BINDING_INVALID'); END IF;
 v_input:=coalesce(v_ctx->'input','{}'::jsonb);
 IF jsonb_typeof(v_input)<>'object' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_INPUT_TRANSPORT_INVALID'); END IF;
 v_resolution:=private.skill_resolve_v1(p_profile_code,p_channel,v_ctx);
 IF v_resolution#>>'{validation_report,verdict}' IS DISTINCT FROM 'PASS' THEN
   RETURN jsonb_build_object('status','BLOCKED',
     'blocking_code',v_resolution#>>'{validation_report,failures,0,code}',
     'skill_code',v_resolution#>>'{validation_report,failures,0,detail,skill_code}',
     'validation_report',v_resolution->'validation_report');
 END IF;
 FOR r IN SELECT * FROM jsonb_to_recordset(v_resolution->'skills') AS x(
   skill_code text,selection_mode text,required_operation text,allowed_effects text[],
   catalog_status text,effect text,catalog_operation text,handler_fn text,input_required text[],
   descriptor_status text,descriptor jsonb,source_revision text,source_ref text)
 ORDER BY skill_code
 LOOP
   IF r.selection_mode NOT IN ('SEMANTIC_OPTIONAL','DETERMINISTIC_REQUIRED')
   OR r.catalog_status IS DISTINCT FROM 'READY'
   OR r.descriptor_status IS DISTINCT FROM 'CURRENT'
   OR r.catalog_operation IS DISTINCT FROM r.required_operation
   OR r.effect IS NULL OR NOT r.effect=ANY(r.allowed_effects)
   OR coalesce(r.source_revision,'')='' OR r.descriptor->>'schema_version'<>'LF_SKILL_SELECTION_DESCRIPTOR_V1'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_POLICY_CATALOG_SOURCE_INVALID',
          'skill_code',r.skill_code); END IF;
   IF EXISTS (SELECT 1 FROM public.lf_skill_selector_policy_v1 p
      WHERE p.profile_code=p_profile_code AND p.skill_code=r.skill_code
        AND p.owner_decision_required)
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_OWNER_AUTHORITY_REQUIRED'); END IF;
   IF r.catalog_operation<>'EJECUCION_PERFIL_LF' OR r.effect<>'READ_ONLY' THEN
      v_unavailable:=v_unavailable||jsonb_build_array(jsonb_build_object(
       'skill_code',r.skill_code,'reason','OTHER_OPERATION_OR_EFFECT_NOT_STEP40'));
      CONTINUE;
   END IF;
   IF EXISTS(SELECT 1 FROM unnest(r.input_required) f
      WHERE NOT (v_input ? f)
      OR v_input->f IN ('null'::jsonb,'""'::jsonb,'"{}"'::jsonb,'{}'::jsonb,'[]'::jsonb)
      OR (jsonb_typeof(v_input->f)='string' AND btrim(v_input->>f)=''))
   THEN v_unavailable:=v_unavailable||jsonb_build_array(jsonb_build_object(
      'skill_code',r.skill_code,'reason','INPUT_REQUIRED_NOT_AVAILABLE',
      'required',to_jsonb(r.input_required),'step',v_ctx->>'step'));
      CONTINUE;
   END IF;
   v_item:=jsonb_build_object('skill_code',r.skill_code,'handler_fn',r.handler_fn,
      'required_operation',r.catalog_operation,'effect',r.effect,
      'input_required',to_jsonb(r.input_required),'source_revision',r.source_revision,
      'source_ref',r.source_ref,'descriptor',r.descriptor,
      'selection_context',jsonb_build_object(
        'request_text',v_ctx->>'request_text','intent',v_ctx->>'intent',
        'profile_code',p_profile_code,'channel',p_channel,
        'step',v_ctx->>'step','input_summary',v_ctx->'input_summary'));
   IF r.selection_mode='DETERMINISTIC_REQUIRED' THEN
      v_required:=v_required||jsonb_build_array(v_item||
      jsonb_build_object('selection_mode','DETERMINISTIC_POLICY',
       'selection_evidence',jsonb_build_object('source_revision',r.source_revision)));
   ELSE v_candidates:=v_candidates||jsonb_build_array(v_item); END IF;
 END LOOP;
 IF p_decision IS NULL THEN
   IF jsonb_array_length(v_candidates)=1 AND v_candidates->0->>'effect'='READ_ONLY' THEN
     v_item:=v_candidates->0;
     v_selected:=jsonb_build_array(v_item||jsonb_build_object(
      'selection_mode','DETERMINISTIC_INPUT_UNIQUE',
      'selection_evidence',jsonb_build_object(
       'reason','ONE_ELIGIBLE_READ_ONLY_SKILL_WITH_VALID_INPUT',
       'source_revision',v_item->>'source_revision',
       'input_required',v_item->'input_required','step',v_ctx->>'step')));
   ELSE
     v_findings:=jsonb_build_array(jsonb_build_object(
       'finding_code','SKILL_SEMANTIC_SELECTION_NOT_SUBMITTED',
       'finding_alias','SKILL_SELECTION_PENDING_FINDING',
       'continuation_allowed',true,'production_authorized',false,
       'candidate_count',jsonb_array_length(v_candidates),
       'remediation_action','SUBMIT_SKILL_SELECTION'));
   END IF;
 ELSE
   IF jsonb_typeof(p_decision)<>'object' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_DECISION_TRANSPORT_INVALID'); END IF;
   IF p_decision ? 'legacy_block_code' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code',p_decision->>'legacy_block_code'); END IF;
   IF p_decision ? 'selected_skill_code' OR
      jsonb_typeof(p_decision->'selected_skill_codes')<>'array' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_LIST_SCHEMA_INVALID'); END IF;
   v_choices:=p_decision->'selected_skill_codes';
   n:=jsonb_array_length(v_choices);
   IF n>2 THEN RETURN jsonb_build_object('status','BLOCKED',
     'blocking_code','SKILL_SELECTION_TICKET_LIMIT_EXCEEDED','maximum',2); END IF;
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_choices) v
     WHERE jsonb_typeof(v)<>'string' OR nullif(btrim(v#>>'{}'),'') IS NULL)
   OR (SELECT count(DISTINCT v#>>'{}') FROM jsonb_array_elements(v_choices) v)<>n
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_LIST_INVALID_OR_DUPLICATE'); END IF;
   v_reason:=nullif(btrim(coalesce(p_decision->>'reason','')),'');
   v_refs:=p_decision->'evidence_refs';
   IF v_reason IS NULL THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_REASON_MISSING'); END IF;
   IF n>0 AND (jsonb_typeof(v_refs)<>'array' OR jsonb_array_length(v_refs)=0
       OR p_decision->>'review_mode'<>'CURRENT_CONTEXT_REVIEW') THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_EVIDENCE_INVALID'); END IF;
   FOR v_one IN SELECT value FROM jsonb_array_elements(v_choices) LOOP
      k:=v_one#>>'{}';
      SELECT x INTO v_item FROM jsonb_array_elements(v_candidates) x WHERE x->>'skill_code'=k;
      IF v_item IS NULL THEN RETURN jsonb_build_object('status','BLOCKED',
        'blocking_code','SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES','skill_code',k); END IF;
      IF (p_decision->'descriptor_revisions'->>k) IS DISTINCT FROM v_item->>'source_revision' THEN
         RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_SOURCE_STALE',
             'skill_code',k); END IF;
      v_selected:=v_selected||jsonb_build_array(v_item||jsonb_build_object(
        'selection_mode','SEMANTIC_DESCRIPTOR',
        'selection_evidence',jsonb_build_object('reason',v_reason,'evidence_refs',v_refs,
           'descriptor_revision',v_item->>'source_revision',
           'review_mode','CURRENT_CONTEXT_REVIEW','source_ref',v_item->>'source_ref')));
   END LOOP;
   IF n=0 THEN v_findings:=jsonb_build_array(jsonb_build_object(
     'finding_code','SKILL_EXPLICIT_NONE','reason',v_reason,
     'continuation_allowed',true,'production_authorized',false)); END IF;
 END IF;
 RETURN jsonb_build_object('status','READY','skills',v_required||v_selected,
  'selection_status',CASE WHEN jsonb_array_length(v_candidates)>1 AND p_decision IS NULL
      THEN 'SKILL_SELECTION_PENDING_FINDING' ELSE 'SKILL_SELECTION_REQUESTED' END,
  'next_action','SUBMIT_SKILL_SELECTION','selected_skill_codes',coalesce(v_choices,'[]'::jsonb),
  'skill_candidates',v_candidates,'unavailable_skills',v_unavailable,
  'content_findings',v_findings,'required_skills',v_required,
  'profile_code',p_profile_code,'channel',p_channel,'continuation_allowed',true,
  'selection_mode','OPTIONAL_FAIL_OPEN','maximum_selected_skills',2);
END $function$;
COMMIT;
