-- Disposable PG17 proof for Macrolote 3a: real stage context through the published reader and direct normative
-- consumption at transitions. Fixture = Macrolote 1 proof + 2a facts migration + the stage reader migration, all
-- applied exactly as committed. The Núcleo consumption functions and the direct consumer are stubbed with their
-- published signatures (the consumer is absent first, to prove the fail-closed path).
\i supabase/tests/lf_harness_lifecycle_generic_pg17.sql
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR3-'||left(:'migration_facts_code',14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',:'migration_facts_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_facts_code'||'.sql','IN_PROGRESS',
 jsonb_build_object('producer','lf-migration-merge-train','pr','3','train_run_id','9');
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id LIKE 'EXEC-DB-TRAIN-PR1-%';
\i :migration_facts
DO $r$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='supabase_read_only_user') THEN CREATE ROLE supabase_read_only_user; END IF; END $r$;
CREATE TABLE public.lf_operation_registry(operation_code text PRIMARY KEY, version text);
INSERT INTO public.lf_operation_registry VALUES ('OP_GENERICA','1');
CREATE TABLE public.lf_operation_contracts(contract_code text PRIMARY KEY, operation_code text, status text, contract_sha text, allowed jsonb);
CREATE TABLE private.lf_event_type_contracts_v2(event_type text PRIMARY KEY, active boolean, contract_version integer, contract_sha256 text);
INSERT INTO private.lf_event_type_contracts_v2 VALUES ('STEP_EVIDENCE',true,3,repeat('e',64)),('EXECUTION_REGISTERED',true,2,repeat('a',64));
ALTER TABLE public.lf_operation_step_contracts ADD COLUMN contract_code text, ADD COLUMN execution_order integer;
UPDATE public.lf_operation_step_contracts SET contract_code='STEP-'||step_id, execution_order=step_order;
\i :migration_reader
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR6-'||left(:'migration_normative_code',14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',:'migration_normative_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_normative_code'||'.sql','IN_PROGRESS',
 jsonb_build_object('producer','lf-migration-merge-train','pr','6','train_run_id','9');
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id LIKE 'EXEC-DB-TRAIN-PR3-%';
\i :migration_normative

-- Núcleo published context mapper (copied) and a package stub with one due group.
CREATE FUNCTION plataforma.nucleo_contexto_consumo_v1(p_stage jsonb,p_effect_scope text) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE AS $fn$
DECLARE s jsonb:=p_stage->'stage'; e jsonb:=p_stage->'event';
BEGIN
 IF p_stage->>'state' IS DISTINCT FROM 'PRESENT' OR nullif(btrim(p_stage->>'domain'),'') IS NULL OR e->>'state' IS DISTINCT FROM 'PRESENT'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','STAGE_CONTEXT_UNATTESTED'); END IF;
 RETURN jsonb_build_object('status','CONTEXT_MAPPED','context',jsonb_build_object('operation_code',p_stage->>'operation_code',
  'operation_revision_sha256',p_stage->>'operation_revision_sha256','lifecycle_stage',s->>'lifecycle_stage','event_contract_ref',e->>'contract_ref',
  'effect_scope',p_effect_scope,'event_contract_sha256',e->>'contract_sha256','event_contract_version',e->'contract_version','domain',p_stage->>'domain'));
END $fn$;
CREATE FUNCTION plataforma.nucleo_consumo_paquete_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $fn$
 SELECT jsonb_build_object('status','COMPOSED','digest',repeat('b',64),'manifest',jsonb_build_object('rules',jsonb_build_array(
  jsonb_build_object('rule_code','ZERO_COST_ONLY','revision',1,'digest','d1','applicability','SELECTED',
   'disposition',jsonb_build_object('groups',jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,
    'disposition','APPLICABLE_DUE','required_facts',jsonb_build_array('costo_cero_acreditado')))))))) $fn$;

DO $t$
DECLARE r jsonb; c jsonb; n0 bigint;
BEGIN
 -- 1. Without a lifecycle contract: context says so; non-effect transition proceeds structurally, effect fails closed.
 c := public.lf_execution_stage_context_v1('EXEC-NEW','design','PRODUCE');
 PERFORM pg_temp.ok(c->>'schema_version'='LF_OPERATION_STAGE_CONTEXT_V1' AND c->>'domain' IS NULL
  AND c#>>'{harness,lifecycle_contract_state}'='UNDECLARED' AND c#>>'{harness,event_code}'='STEP_EVIDENCE','undeclared '||c::text);
 PERFORM pg_temp.ok(c->'harness'->'codes' ? 'STEP_CONTRACT_DRIFT_FROM_PIN' AND (c#>>'{harness,step_contract_pin_match}')::boolean=false,'pin drift visible');
 r := public.lf_execution_transition_decide_v1('EXEC-NEW','design','PRODUCE');
 PERFORM pg_temp.ok(r#>>'{normative_direct,status}'='NOT_EVALUATED' AND r#>>'{normative_direct,reason}'='NORMATIVE_CONSUMER_UNAVAILABLE'
  AND r->>'decision'<>'BLOCK' AND (r->>'effect_authority')::boolean=false,'no consumer '||r::text);
 PERFORM pg_temp.ok((SELECT count(*) FROM private.lf_execution_transition_receipts_v1 WHERE execution_id='EXEC-NEW' AND receipt_sha256=r->>'receipt_sha256')=1,'receipt');
 BEGIN UPDATE private.lf_execution_transition_receipts_v1 SET decision='ALLOW'; RAISE EXCEPTION 'NO_APPEND_ONLY';
 EXCEPTION WHEN OTHERS THEN PERFORM pg_temp.ok(SQLERRM='LF_EXECUTION_TRANSITION_RECEIPT_APPEND_ONLY','append only '||SQLERRM); END;

 -- 2. Operation contract declares lifecycle: domain and event contract are materialized from Supabase.
 INSERT INTO public.lf_operation_contracts VALUES ('CONTRACT-OP','OP_GENERICA','ACTIVE',repeat('1',64),
  '{"lifecycle":{"domain":"plataforma","events":[{"step_id":"design","event_code":"STEP_EVIDENCE","event_contract_sha256":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"}]}}');
 c := public.lf_execution_stage_context_v1('EXEC-NEW','design','PRODUCE');
 PERFORM pg_temp.ok(c->>'state'='PRESENT' AND c->>'domain'='plataforma' AND c#>>'{event,state}'='PRESENT' AND c#>>'{event,contract_version}'='3'
  AND c#>>'{stage,lifecycle_stage}'='E4' AND c#>>'{harness,lifecycle_contract_code}'='CONTRACT-OP','present '||c::text);
 c := public.lf_execution_stage_context_v1('EXEC-NEW','design','ADMIT');
 PERFORM pg_temp.ok(c#>>'{event,state}'='UNDETERMINED','undeclared event for step');
 r := public.lf_execution_transition_decide_v1('EXEC-NEW','design','PRODUCE');
 PERFORM pg_temp.ok(r#>>'{normative_direct,reason}'='NORMATIVE_CONSUMER_UNAVAILABLE','still no consumer');
END $t$;

-- 3. The direct consumer appears (stub with the published signature): it re-reads the stage and calculates.
CREATE FUNCTION private.lf_normative_consume_current_v1(p_stage_query jsonb,p_occurrence jsonb,p_observations jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE AS $fn$
DECLARE s jsonb; o jsonb;
BEGIN
 IF coalesce(p_occurrence->>'request_sha256','') !~ '^[0-9a-f]{64}$' OR p_occurrence->>'authority_receipt_ref' IS NULL THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_OCCURRENCE_INPUT_INVALID','effect_authority',false); END IF;
 s := private.lf_operation_stage_contract_readback_v1(p_stage_query);
 IF s->>'operation_revision_sha256' IS DISTINCT FROM p_occurrence->>'operation_revision_sha256'
  OR s#>>'{event,contract_ref}' IS DISTINCT FROM p_occurrence->>'event_contract_ref' THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_OCCURRENCE_CONTEXT_MISMATCH','effect_authority',false); END IF;
 SELECT x INTO o FROM jsonb_array_elements(p_observations) x WHERE x->>'rule_code'='ZERO_COST_ONLY' AND x->'occurrence'=p_occurrence;
 RETURN jsonb_build_object('status',CASE WHEN o IS NULL OR NOT (o->'facts' ? 'costo_cero_acreditado') OR o->'evidence_refs'->>'costo_cero_acreditado' IS NULL THEN 'UNDETERMINED'
   WHEN (o->'facts'->>'costo_cero_acreditado')::boolean THEN 'CALCULATED_COMPLIANT' ELSE 'VIOLATION' END,
  'calculation',jsonb_build_object('calculation_digest',repeat('c',64),'package_digest',repeat('b',64)),'effect_authority',false);
END $fn$;

DO $t$
DECLARE r jsonb; occ jsonb := jsonb_build_object('authority_receipt_ref','github-oidc://run/1','request_sha256',repeat('7',64));
BEGIN
 -- Node undeclared: no observations are built; the consumer reports UNDETERMINED, building continues.
 r := public.lf_execution_transition_decide_v1('EXEC-NEW','design','PRODUCE');
 PERFORM pg_temp.ok(r#>>'{normative_direct,reason}'='NORMATIVE_OCCURRENCE_AUTHORITY_MISSING' AND r->>'decision'<>'BLOCK','authority missing '||r::text);
 INSERT INTO plataforma.nucleo_nodos VALUES ('ETAPA.CONSTRUCCION','GLOBAL','ETAPA') ON CONFLICT DO NOTHING;
 -- Caller fact without evidence ref is not an observation.
 r := public.lf_execution_transition_decide_v1('EXEC-NEW','design','PRODUCE',occ,'{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r#>>'{normative_direct,status}'='UNDETERMINED' AND (r#>>'{normative_direct,observations}')::int=1 AND r->>'decision'<>'BLOCK','no evidence ref '||r::text);
 -- Caller fact with evidence ref: compliant -> ALLOW; violation -> BLOCK.
 r := public.lf_execution_transition_decide_v1('EXEC-NEW','design','PRODUCE',occ,'{"costo_cero_acreditado":true}','{"costo_cero_acreditado":"github://run/1/zero-cost"}');
 PERFORM pg_temp.ok(r#>>'{normative_direct,status}'='CALCULATED_COMPLIANT' AND r->>'decision'='ALLOW'
  AND r#>>'{occurrence,operation_revision_sha256}'=repeat('9',64) AND r#>>'{occurrence,effect_scope}'='NO_EFFECT','compliant '||r::text);
 r := public.lf_execution_transition_decide_v1('EXEC-NEW','design','PRODUCE',occ,'{"costo_cero_acreditado":false}','{"costo_cero_acreditado":"github://run/1/zero-cost"}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'LIFECYCLE_NORMATIVE_VIOLATION_DIRECT','violation');
 -- The caller cannot rebind the occurrence to another revision or event contract.
 r := public.lf_execution_transition_decide_v1('EXEC-NEW','design','PRODUCE',occ||'{"operation_revision_sha256":"0000000000000000000000000000000000000000000000000000000000000000"}',
  '{"costo_cero_acreditado":true}','{"costo_cero_acreditado":"github://run/1/zero-cost"}');
 PERFORM pg_temp.ok(r#>>'{normative_direct,status}'='CALCULATED_COMPLIANT','occurrence bound by Harness');

 -- 4. Effect stage: only CALCULATED_COMPLIANT passes.
 INSERT INTO private.lf_operation_step_stages_v1 VALUES ('OP_GENERICA','design','E9');
 r := public.lf_execution_transition_decide_v1('EXEC-NEW','design','ENTER',occ,'{"costo_cero_acreditado":true,"later_fact":true}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND EXISTS(SELECT 1 FROM jsonb_array_elements_text(r->'codes') x WHERE x LIKE 'LIFECYCLE_NORMATIVE_NOT_COMPLIANT_AT_EFFECT:%'),'effect undetermined '||r::text);
 r := public.lf_execution_transition_decide_v1('EXEC-NEW','design','ENTER',occ,'{"costo_cero_acreditado":true,"later_fact":true}','{"costo_cero_acreditado":"github://run/1/zero-cost"}');
 PERFORM pg_temp.ok(r->>'decision'='ALLOW' AND r#>>'{occurrence,effect_scope}'='EFFECT','effect compliant '||r::text);
 DELETE FROM private.lf_operation_step_stages_v1 WHERE operation_code='OP_GENERICA' AND step_id='design';

 -- 5. Claim returns the cursor context and the resume contract (recovery plan absent in this fixture).
 INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
 VALUES ('EXEC-BLK','OP_GENERICA','design','GPT_NATIVE','RESUME_SAME_EXECUTION');
 r := public.lf_harness_dispatch_claim_v1('GPT_NATIVE','gpt:s1');
 PERFORM pg_temp.ok(r->>'outcome'='CLAIMED' AND r#>>'{stage_context,schema_version}'='LF_OPERATION_STAGE_CONTEXT_V1'
  AND r#>>'{resume,event}'='RESUME' AND (r#>>'{resume,approvals_transferred}')::boolean=false AND r->'recovery_plan'='null'::jsonb,'claim '||r::text);

 -- 6. Grants and genericity.
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)','EXECUTE')
  AND has_function_privilege('service_role','public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)','EXECUTE')
  AND has_function_privilege('service_role','public.lf_execution_stage_context_v1(text,text,text)','EXECUTE'),'grants');
 PERFORM pg_temp.ok(NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.proname IN ('lf_execution_stage_context_v1','lf_execution_transition_decide_v1','lf_harness_dispatch_claim_v1')
   AND pg_get_functiondef(p.oid) ~ '(EXEC-[A-Z]|5082|PROCESS-ARCHITECT|PR[0-9]{3,}|EXECUTE format|EXECUTE ''|EXECUTE \$)'),'no literals, no dynamic SQL');
END $t$;
\echo LF_HARNESS_LIFECYCLE_NORMATIVE_CONSUMPTION_PG17_PASS
