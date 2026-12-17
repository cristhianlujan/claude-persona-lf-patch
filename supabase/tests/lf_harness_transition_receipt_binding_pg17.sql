-- Executed after the existing Harness normative fixture, in the same disposable PG17 session.
-- Actual #5703 migration and #5695 reader; calculator/package replay and ledger data isolated.
DROP FUNCTION private.lf_normative_consume_current_v1(jsonb,jsonb,jsonb);
ALTER TABLE plataforma.nucleo_hechos ADD COLUMN tipo_dato text DEFAULT 'boolean';
CREATE TABLE private.lf_evidence_resolver_registry_v1(resolver_id text PRIMARY KEY,active boolean,trust_level text,provider text,verification_method text);
CREATE TABLE private.lf_evidence_ledger_v1(receipt_id uuid PRIMARY KEY,execution_id text,subject_sha256 text,receipt_payload jsonb,
 resolver_id text,receipt_sha256 text,verification_state text,verification_payload jsonb,provider text,verification_method text);
INSERT INTO private.lf_evidence_resolver_registry_v1 VALUES('FIXTURE_RESOLVER',true,'TRUSTED_PROVIDER_BOUND','SUPABASE','FIXTURE_READBACK');
CREATE FUNCTION plataforma.nucleo_consumo_decision_calcular_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb,p_ocurrencia jsonb,p_observaciones jsonb)
RETURNS jsonb LANGUAGE sql STABLE AS $fixture$
 SELECT jsonb_build_object('status',CASE WHEN p_observaciones#>'{0,facts,costo_cero_acreditado}'='true'::jsonb THEN 'CALCULATED_COMPLIANT'
   WHEN p_observaciones#>'{0,facts,costo_cero_acreditado}'='false'::jsonb THEN 'VIOLATION' ELSE 'UNDETERMINED' END,
  'manifest',jsonb_build_object('schema_version','NUCLEO_PACKAGE_MANIFEST_V1','domain','plataforma','rules',jsonb_build_array(
    jsonb_build_object('rule_code','ZERO_COST_ONLY','revision',1,'digest',repeat('a',64),'applicability','SELECTED','disposition',
     jsonb_build_object('groups',jsonb_build_array(jsonb_build_object('disposition','APPLICABLE_DUE','condition_path','[]'::jsonb,
      'required_facts','["costo_cero_acreditado"]'::jsonb,'fact_resolver_refs','{"costo_cero_acreditado":"fixture/output"}'::jsonb)))))),
  'package_digest',repeat('b',64),'calculation_digest',repeat('c',64),'effect_authority',false)
$fixture$;
CREATE FUNCTION plataforma.nucleo_consumo_paquete_releer_v1(p_manifest jsonb,p_expected_digest text) RETURNS jsonb LANGUAGE sql STABLE AS $fixture$
 SELECT '{"status":"REPLAYABLE_REFERENCES"}'::jsonb
$fixture$;
\i :migration_consumer
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE operation_code='ACTUALIZACION_DB_LF';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR7-'||left(:'migration_binding_code',14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',:'migration_binding_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_binding_code'||'.sql','IN_PROGRESS',
 jsonb_build_object('producer','lf-migration-merge-train','pr','7','train_run_id','9');
\i :migration_binding

CREATE FUNCTION pg_temp.fixture_receipt(occ jsonb,truth boolean,state0 text DEFAULT 'VERIFIED') RETURNS text LANGUAGE plpgsql AS $fixture$
DECLARE id0 uuid:=gen_random_uuid(); m jsonb; digest0 text:=repeat('f',64);
BEGIN
 m:=jsonb_build_object('occurrence',occ,'resolver_id','FIXTURE_RESOLVER','output_code','FIXTURE_OUTPUT',
 'producer_revision','1','producer_digest',repeat('e',64),'facts',jsonb_build_object('costo_cero_acreditado',
 jsonb_build_object('resolver_ref','fixture/output','value',truth)));
 INSERT INTO private.lf_evidence_ledger_v1 VALUES(id0,occ->>'execution_id',encode(sha256(convert_to(m::text,'UTF8')),'hex'),
 jsonb_build_object('resolver_id','FIXTURE_RESOLVER','normative_fact_material',m),'FIXTURE_RESOLVER',digest0,
 state0,'{"provider_readback_verified":true,"digest_recomputed":true}','SUPABASE','FIXTURE_READBACK');
 RETURN 'supabase://private/lf_evidence_ledger_v1/'||id0::text||'#'||digest0;
END $fixture$;

DO $t$
DECLARE a jsonb; b jsonb; c jsonb; o jsonb; r0 text; r1 text; ref0 text;
 auth0 jsonb:=jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/100','request_sha256',repeat('1',64));
 auth1 jsonb:=jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/101','request_sha256',repeat('2',64));
BEGIN
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',
  (allowed#>'{lifecycle,events}')||jsonb_build_array(jsonb_build_object('step_id','init_execution','event_code','EXECUTION_REGISTERED','event_contract_sha256',repeat('a',64))))
  WHERE contract_code='CONTRACT-OP';
 INSERT INTO plataforma.nucleo_nodos VALUES ('ETAPA.ADMISION','GLOBAL','ETAPA') ON CONFLICT DO NOTHING;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES('EXEC-BIND','OP_GENERICA','PERFIL','PERFIL-BIND','r','profiles/bind','IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}');
 INSERT INTO public.lf_operation_execution_steps VALUES('EXEC-BIND',0,'init_execution','STEP_CLEAN_PASS','r','{}');
 PERFORM public.lf_execution_admit_v1('EXEC-BIND');
 a:=public.lf_execution_transition_decide_v1('EXEC-BIND','init_execution','ADMIT',auth0||'{"effect_scope":"FORGED"}','{"costo_cero_acreditado":true}');
 o:=a->'occurrence';
 PERFORM pg_temp.ok(a#>>'{occurrence_binding,phase}'='PREPARED' AND o->>'effect_scope'='NO_EFFECT'
  AND o->>'harness_action'='ADMIT' AND a#>>'{normative_direct,status}'='NOT_EVALUATED'
  AND a#>>'{normative_direct,caller_facts_used}'='false','prepare no free facts '||a::text);
 r0:=pg_temp.fixture_receipt(o,true);
 b:=public.lf_execution_transition_decide_v1('EXEC-BIND','init_execution','ADMIT',auth1||jsonb_build_object('event_id',o->>'event_id'),
  '{"costo_cero_acreditado":false}',jsonb_build_object('f',r0,'same_receipt',r0));
 PERFORM pg_temp.ok(b#>>'{occurrence_binding,phase}'='REUSED' AND b->'occurrence'=o
  AND b#>>'{transport,request_sha256}'=repeat('2',64) AND b#>>'{occurrence,request_sha256}'=repeat('1',64)
  AND b#>>'{occurrence_binding,source_receipt_sha256}'=a->>'receipt_sha256'
  AND b#>>'{normative_direct,status}'='CALCULATED_COMPLIANT' AND b#>>'{normative_direct,observations}'='1'
  AND jsonb_array_length(b#>'{normative_direct,receipt_ids}')=1 AND b->>'effect_authority'='false'
  AND b#>>'{occurrence_binding,occurrence_authority_verified}'='false','same occurrence different transport '||b::text);
 PERFORM pg_temp.ok((SELECT receipt_sha256=private.lf_sha256_jsonb_v1(decision_material)
  AND decision_material->'normative_evidence_material'=b->'normative_evidence_material'
  FROM private.lf_execution_transition_receipts_v1 WHERE receipt_sha256=b->>'receipt_sha256' LIMIT 1)
  AND b#>>'{normative_direct,evidence_registered}'='false','exact durable calculation material only');
 c:=public.lf_execution_transition_decide_v1('EXEC-BIND','init_execution','ADMIT',auth1,'{}',jsonb_build_object('f',r0));
 PERFORM pg_temp.ok(c->>'decision'='BLOCK' AND c->'codes' ? 'NORMATIVE_OCCURRENCE_PREPARE_REQUIRED','refs cannot precede proposal');
 c:=public.lf_execution_transition_decide_v1('EXEC-BIND','init_execution','ADMIT',auth1||jsonb_build_object('event_id',o->>'event_id'),'{"costo_cero_acreditado":true}','{"f":"github://fixture/unresolved"}');
 PERFORM pg_temp.ok(c->>'decision'='BLOCK' AND c->'codes' ? 'NORMATIVE_LEDGER_REF_INVALID','free URI rejected');
 c:=public.lf_execution_transition_decide_v1('EXEC-BIND','init_execution','ADMIT',auth1||jsonb_build_object('event_id',o->>'event_id'),'{}',jsonb_build_object('f',left(r0,length(r0)-64)||repeat('0',64)));
 PERFORM pg_temp.ok(c->>'decision'='BLOCK' AND c->'codes' ? 'NORMATIVE_LEDGER_REF_UNRESOLVED','wrong digest rejected');
 c:=public.lf_execution_transition_decide_v1('EXEC-BIND','init_execution','ADMIT',auth1||'{"event_id":"lf-harness://transition/nonexistent"}','{}',jsonb_build_object('f',r0));
 PERFORM pg_temp.ok(c->>'decision'='BLOCK' AND c->'codes' ? 'NORMATIVE_OCCURRENCE_NOT_PREPARED','forged occurrence');
 c:=public.lf_execution_transition_decide_v1('EXEC-NEW','init_execution','ADMIT',auth1||jsonb_build_object('event_id',o->>'event_id'),'{}',jsonb_build_object('f',r0));
 PERFORM pg_temp.ok(c->>'decision'='BLOCK' OR c#>>'{normative_direct,status}'<>'CALCULATED_COMPLIANT','wrong execution');
 r1:=pg_temp.fixture_receipt(o||'{"event_id":"wrong"}',true);
 c:=public.lf_execution_transition_decide_v1('EXEC-BIND','init_execution','ADMIT',auth1||jsonb_build_object('event_id',o->>'event_id'),'{}',jsonb_build_object('f',r1));
 PERFORM pg_temp.ok(c#>>'{normative_direct,status}'='UNDETERMINED','wrong ledger occurrence');
 r1:=pg_temp.fixture_receipt(o,true,'ANCHORED');
 c:=public.lf_execution_transition_decide_v1('EXEC-BIND','init_execution','ADMIT',auth1||jsonb_build_object('event_id',o->>'event_id'),'{}',jsonb_build_object('f',r1));
 PERFORM pg_temp.ok(c#>>'{normative_direct,status}'='UNDETERMINED','unverified receipt');
 r1:=pg_temp.fixture_receipt(o,false);
 c:=public.lf_execution_transition_decide_v1('EXEC-BIND','init_execution','ADMIT',auth1||jsonb_build_object('event_id',o->>'event_id'),'{}',jsonb_build_object('f',r1));
 PERFORM pg_temp.ok(c->>'decision'='BLOCK' AND c#>>'{normative_direct,status}'='VIOLATION','receipt violation blocks');
 UPDATE public.rev SET sha=repeat('8',64) WHERE op='OP_GENERICA';
 c:=public.lf_execution_transition_decide_v1('EXEC-BIND','init_execution','ADMIT',auth1||jsonb_build_object('event_id',o->>'event_id'),'{}',jsonb_build_object('f',r0));
 PERFORM pg_temp.ok(c->>'decision'='BLOCK' AND c->'codes' ? 'NORMATIVE_OCCURRENCE_CONTEXT_CHANGED','revision drift');
 UPDATE public.rev SET sha=repeat('9',64) WHERE op='OP_GENERICA';
 a:=public.lf_execution_transition_decide_v1('EXEC-BIND','design','PRODUCE',auth0);
 c:=public.lf_execution_transition_decide_v1('EXEC-BIND','design','PRODUCE',auth1||jsonb_build_object('event_id',a#>>'{occurrence,event_id}'));
 PERFORM pg_temp.ok(c#>>'{normative_direct,reason}'='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE','no CURRENT substitution for PINNED '||c::text);
 INSERT INTO private.lf_operation_step_stages_v1 VALUES('OP_GENERICA','design','E9');
 a:=public.lf_execution_transition_decide_v1('EXEC-BIND','design','ENTER',auth0);
 o:=a->'occurrence'; r0:=pg_temp.fixture_receipt(o,true);
 c:=public.lf_execution_transition_decide_v1('EXEC-BIND','design','ENTER',auth1||jsonb_build_object('event_id',o->>'event_id'),'{}',jsonb_build_object('f',r0));
 PERFORM pg_temp.ok(c#>>'{normative_direct,status}'='CALCULATED_COMPLIANT' AND c->>'decision'='BLOCK'
  AND c->'codes' ? 'LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED' AND c->>'effect_authority'='false','calculation is not permission '||c::text);
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)','EXECUTE')
  AND has_function_privilege('service_role','public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)','EXECUTE'),'ACL unchanged');
END $t$;
\echo LF_HARNESS_TRANSITION_RECEIPT_BINDING_PG17_PASS


\if :{?progressive_authority_proof}
SET client_min_messages=notice;
-- Load exact installed wrapper rather than the historical fixture implementation.
CREATE OR REPLACE FUNCTION public.lf_execution_step_transition_check_v1(p_execution_id text, p_step_id text, p_event text, p_facts jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; st public.lf_operation_steps%ROWTYPE;
 cur jsonb; next0 text; pins jsonb; requested_sha text; next_sha text;
 reason0 text; core jsonb; base0 jsonb; earlier_pending boolean;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN
  core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_CHECK_V1','execution_id',p_execution_id,
   'step_id',p_step_id,'event',p_event,'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false);
  RETURN core||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(core));
 END IF;
 cur:=private.lf_execution_cursor_v1(p_execution_id); next0:=cur->>'next_step';
 pins:=(private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).pin_payload->'steps';
 next_sha:=pins->>next0; requested_sha:=pins->>p_step_id;
 SELECT * INTO st FROM public.lf_operation_steps WHERE operation_code=e.operation_code AND step_id=p_step_id AND active;
 IF NOT FOUND THEN reason0:='HARNESS_STEP_NOT_REGISTERED';
 ELSIF p_event IS NULL OR p_event NOT IN ('ADMIT','ENTER','PRODUCE','RESUME','RETRY','COMPLETE') THEN reason0:='LIFECYCLE_EVENT_INVALID';
 ELSIF p_event='ADMIT' AND p_step_id='init_execution' AND private.lf_step_stage_v1(e.operation_code,p_step_id)='E1' THEN
  -- Preserve the existing initialization admission/receipt replay path only.
  NULL;
 ELSIF p_event='ADMIT' THEN reason0:='HARNESS_ADMISSION_STEP_MISMATCH';
 ELSIF coalesce(requested_sha,'') !~ '^[0-9a-f]{64}$' THEN reason0:='HARNESS_STEP_PIN_UNAVAILABLE';
 ELSIF st.required THEN
  IF next0 IS DISTINCT FROM p_step_id THEN reason0:='HARNESS_REQUIRED_STEP_MISMATCH'; END IF;
 ELSE
  -- Optional work never advances the mandatory cursor. Do not allow optional
  -- work after a still-pending required predecessor (same canonical ordering).
  WITH ordered AS (
   SELECT s.step_id,s.required,row_number() OVER (ORDER BY s.execution_order NULLS LAST,s.step_order) AS pos
   FROM public.lf_operation_steps s WHERE s.operation_code=e.operation_code AND s.active
  )
  SELECT EXISTS(SELECT 1 FROM ordered q,ordered req WHERE req.step_id=p_step_id
    AND q.required AND q.pos<req.pos AND cur->'pending_steps' ? q.step_id) INTO earlier_pending;
  IF earlier_pending THEN reason0:='HARNESS_OPTIONAL_PREDECESSOR_PENDING'; END IF;
 END IF;
 IF reason0 IS NOT NULL THEN
  core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_CHECK_V1','execution_id',p_execution_id,
   'operation_code',e.operation_code,'step_id',p_step_id,'event',p_event,'decision','BLOCK','codes',jsonb_build_array(reason0));
 ELSE
  base0:=public.lf_execution_transition_check_v1(p_execution_id,private.lf_step_stage_v1(e.operation_code,p_step_id),p_event,p_facts);
  core:=(base0-'receipt_sha256')||jsonb_build_object('step_id',p_step_id,'base_receipt_sha256',base0->>'receipt_sha256');
 END IF;
 core:=core||jsonb_build_object('required_next_step',next0,'required_next_step_contract_sha256',next_sha,
  'requested_step_contract_sha256',requested_sha,'effect_authority',false);
 RETURN core||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(core));
END $function$;

DO $source$
BEGIN
 PERFORM pg_temp.ok((SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_execution_step_transition_check_v1(text,text,text,jsonb)'::regprocedure)='f868026e70e1c6d5a91a6ab5ad7b2441','installed D06 preimage');
 PERFORM pg_temp.ok((SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)'::regprocedure)='d6d12d68b134c0451b7bdf20003ba61b','existing receipt decision preimage');
END $source$;

-- The following D04 dependencies are intentionally inactive stubs in this
-- fixture. Their actual discovery/selector behavior is tested independently
-- against the exact installed readback body in lf_capability_interface_need_pg17.mjs.
CREATE FUNCTION private.lf_capability_interface_need_valid_v1(jsonb) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
CREATE FUNCTION private.lf_capability_interface_discovery_v1(jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT '{}'::jsonb $$;
CREATE FUNCTION private.lf_component_readback_projection_v1(jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT '{}'::jsonb $$;
CREATE FUNCTION private.lf_lifecycle_creator_generic_qualified_v1(text,text,jsonb) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
CREATE FUNCTION public.lf_profile_continuity_qualification_read_v1(text,text) RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT false $$;
CREATE FUNCTION private.lf_operation_revision_material_ref_v1(text,text,text,text) RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT NULL::jsonb $$;
CREATE OR REPLACE FUNCTION public.lf_component_readback_v1(p_authority_execution_id text, p_caller jsonb, p_query jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
  WITH valid_input AS MATERIALIZED (
    SELECT CASE WHEN jsonb_typeof(p_query)='object' AND jsonb_typeof(p_caller)='object'
      AND p_query->>'mode' IN ('CURRENT','PINNED')
      AND jsonb_typeof(p_query->'keys')='array'
      AND jsonb_typeof(p_query->'checks')='array'
      AND jsonb_typeof(p_query->'comparisons')='array'
      AND jsonb_typeof(p_query->'include')='array'
      AND jsonb_typeof(p_query#>'{page,after}')='array'
      AND p_query#>>'{page,size}' ~ '^([1-9]|1[0-9]|20)$'
      THEN jsonb_array_length(p_query->'keys')<=48
        AND jsonb_array_length(p_query->'checks')<=32
        AND jsonb_array_length(p_query->'comparisons')<=8
        AND jsonb_array_length(p_query->'include')<=5
        AND jsonb_array_length(p_query#>'{page,after}')<=41
        AND octet_length(p_query::text)<=131072
        AND CASE
          WHEN NOT (p_query ? 'modular_context') THEN true
          WHEN jsonb_typeof(p_query->'modular_context')='object' THEN
            ((p_query->'modular_context') - ARRAY['stage','interface'])='{}'::jsonb
            AND ((p_query->'modular_context') ?| ARRAY['stage','interface'])
            AND CASE
              WHEN NOT (p_query->'modular_context' ? 'stage') THEN true
              WHEN jsonb_typeof(p_query#>'{modular_context,stage}')='object' THEN
                ((p_query#>'{modular_context,stage}') - ARRAY['step_id','operation_contract_code','event_code','include_revision_material','candidate_revision_sha256'])='{}'::jsonb
                AND (NOT ((p_query#>'{modular_context,stage}') ? 'include_revision_material')
                  OR jsonb_typeof(p_query#>'{modular_context,stage,include_revision_material}')='boolean')
                AND (NOT ((p_query#>'{modular_context,stage}') ? 'candidate_revision_sha256')
                  OR (p_query->>'mode'='CURRENT'
                    AND jsonb_typeof(p_query#>'{modular_context,stage,candidate_revision_sha256}')='string'
                    AND p_query#>>'{modular_context,stage,candidate_revision_sha256}' ~ '^[0-9a-f]{64}$') IS TRUE)
                AND jsonb_typeof(p_query#>'{modular_context,stage,step_id}')='string'
                AND p_query#>>'{modular_context,stage,step_id}' ~ '^[a-z][a-z0-9_]{0,95}$'
                AND (
                  NOT ((p_query#>'{modular_context,stage}') ?| ARRAY['operation_contract_code','event_code'])
                  OR (
                    jsonb_typeof(p_query#>'{modular_context,stage,operation_contract_code}')='string'
                    AND length(btrim(p_query#>>'{modular_context,stage,operation_contract_code}')) BETWEEN 1 AND 256
                    AND jsonb_typeof(p_query#>'{modular_context,stage,event_code}')='string'
                    AND length(btrim(p_query#>>'{modular_context,stage,event_code}')) BETWEEN 1 AND 256
                  ) IS TRUE
                )
              ELSE false END
            AND CASE
              WHEN NOT (p_query->'modular_context' ? 'interface') THEN true
              WHEN jsonb_typeof(p_query#>'{modular_context,interface}')='object'
                AND (p_query#>'{modular_context,interface}') ? 'need' THEN
                ((p_query#>'{modular_context,interface}') - 'need')='{}'::jsonb
                AND private.lf_capability_interface_need_valid_v1(p_query#>'{modular_context,interface,need}')
              WHEN jsonb_typeof(p_query#>'{modular_context,interface}')='object' THEN
                ((p_query#>'{modular_context,interface}') - ARRAY['interface_code','contract_sha256'])='{}'::jsonb
                AND jsonb_typeof(p_query#>'{modular_context,interface,interface_code}')='string'
                AND length(p_query#>>'{modular_context,interface,interface_code}') BETWEEN 1 AND 256
                AND p_query#>>'{modular_context,interface,interface_code}'=btrim(p_query#>>'{modular_context,interface,interface_code}')
                AND jsonb_typeof(p_query#>'{modular_context,interface,contract_sha256}')='string'
                AND p_query#>>'{modular_context,interface,contract_sha256}' ~ '^[0-9a-f]{64}$'
              ELSE false END
          ELSE false END
        AND (p_query->>'execution_id' IS NULL OR p_query->>'execution_id'=p_authority_execution_id)
        AND (p_query->>'mode'<>'PINNED' AND NOT (p_query->'include' ? 'CHECKPOINT')
          OR p_query->>'execution_id'=p_authority_execution_id)
      ELSE false END IS TRUE AS valid
  ), creator_keys AS MATERIALIZED (
    SELECT key
    FROM valid_input v
    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN v.valid THEN p_query->'keys' END) AS k(key)
    UNION ALL
    SELECT comparison->'component'
    FROM valid_input v
    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN v.valid THEN p_query->'comparisons' END) AS c(comparison)
  ), scoped AS MATERIALIZED (
    SELECT e.execution_id, e.operation_code, e.target_repo, e.manifest->'creator_continuity_binding' AS binding, e.manifest
    FROM valid_input v
    JOIN public.lf_operation_execution e ON e.execution_id=p_authority_execution_id
    WHERE v.valid
      AND e.target_repo=p_caller->>'repository'
      AND p_caller->>'run_id' ~ '^[1-9][0-9]{4,19}$'
      AND p_caller->>'workflow_sha' ~ '^[0-9a-f]{40}$'
      AND NOT EXISTS (
        SELECT FROM creator_keys k WHERE (
          (k.key->>'type'='OPERATION' AND k.key->>'code'='CREACION_PERFIL_LF')
          OR (k.key->>'type'='EVALUATOR' AND k.key->>'code' ~ '^CREACION_PERFIL_LF/[^/]+$')
        ) IS NOT TRUE
      )
      AND NOT EXISTS (
        SELECT FROM jsonb_array_elements(CASE WHEN v.valid THEN p_query->'checks' END) c WHERE (
          c#>>'{to,type}'='OPERATION_STEP' AND c#>>'{to,code}' ~ '^CREACION_PERFIL_LF/[^/]+$'
        ) IS NOT TRUE
      )
  ), bound AS MATERIALIZED (
    SELECT s.binding->>'operation_revision_sha256' AS revision, false AS generic, s.operation_code
    FROM scoped s
    WHERE s.binding->>'caller_method'=p_caller->>'method'
      AND s.binding->>'workflow_ref'=p_caller->>'workflow_ref'
      AND s.binding->>'scope'='PREWRITE_EVIDENCE_ONLY'
      AND NOT (p_query ? 'modular_context')
    UNION ALL
    SELECT (private.lf_execution_pin_current_v1(s.execution_id,'OPERATION_REVISION')).pin_sha256, true, s.operation_code
    FROM scoped s
    WHERE s.binding IS NULL
      AND s.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1'
      AND s.manifest->>'caller_workflow_ref'=p_caller->>'workflow_ref'
      AND p_caller->>'method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
  ), verified AS MATERIALIZED (
    SELECT revision, operation_code, CASE WHEN generic
      THEN private.lf_lifecycle_creator_generic_qualified_v1(p_authority_execution_id,revision,p_caller)
      ELSE public.lf_profile_continuity_qualification_read_v1(p_authority_execution_id,revision) END IS TRUE AS qualified
    FROM bound WHERE revision IS NOT NULL
  )
  SELECT CASE
    WHEN NOT v.valid THEN jsonb_build_object('outcome','BLOCKED','code','READBACK_QUERY_INVALID')
    WHEN q.revision IS NULL THEN jsonb_build_object('outcome','BLOCKED','code','READBACK_SCOPE_REQUIRED')
    WHEN NOT q.qualified THEN jsonb_build_object('outcome','COMPONENT_READBACK_PROOF',
      'revision_sha256',q.revision,'qualification_valid',false)
    ELSE jsonb_build_object('outcome','COMPONENT_READBACK_READY',
      'revision_sha256',q.revision,'qualification_valid',true,
      'projection',private.lf_component_readback_projection_v1(p_query))
      || CASE WHEN p_query ? 'modular_context' THEN jsonb_build_object(
        'modular_context',jsonb_build_object(
          'stage',CASE WHEN p_query->'modular_context' ? 'stage' THEN
            private.lf_operation_stage_contract_readback_v1(
              (p_query#>'{modular_context,stage}') || jsonb_build_object(
                'schema_version','LF_OPERATION_STAGE_QUERY_V1','mode',p_query->>'mode',
                'execution_id',p_authority_execution_id,'operation_code',q.operation_code))
            || CASE WHEN (p_query#>'{modular_context,stage}') ? 'candidate_revision_sha256' THEN jsonb_build_object(
              'candidate_revision_material',private.lf_operation_revision_material_ref_v1(q.operation_code,
                 p_query#>>'{modular_context,stage,candidate_revision_sha256}','CANDIDATE',NULL)) ELSE '{}'::jsonb END
          END,
          'discovery',CASE WHEN p_query->'modular_context' ? 'interface' THEN
            private.lf_capability_interface_discovery_v1(
              (p_query#>'{modular_context,interface}') || jsonb_build_object(
                'schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode',p_query->>'mode',
                'execution_id',p_authority_execution_id))
          END
        )) ELSE '{}'::jsonb END
  END
  FROM valid_input v LEFT JOIN verified q ON true;
$function$;
REVOKE ALL ON FUNCTION public.lf_component_readback_v1(text,jsonb,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lf_component_readback_v1(text,jsonb,jsonb) TO service_role;
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE operation_code='ACTUALIZACION_DB_LF';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES('EXEC-DB-TRAIN-PR9-'||left(:'guidance_release_code',14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',:'guidance_release_code',
 'cristhianlujan/claude-persona-lf-patch',:'guidance_release','IN_PROGRESS',
 '{"producer":"lf-migration-merge-train","pr":"9","train_run_id":"9"}');
\i :guidance_release
DO $installed$
BEGIN
 PERFORM pg_temp.ok((SELECT position('LF_HARNESS_PROGRESSIVE_AUTHORITY_GUIDANCE_V1' in prosrc)>0 FROM pg_proc
  WHERE oid='public.lf_execution_step_transition_check_v1(text,text,text,jsonb)'::regprocedure)
  AND (SELECT position('authorization_guidance' in prosrc)>0 FROM pg_proc
  WHERE oid='public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)'::regprocedure)
  AND (SELECT position('LF_HARNESS_STAGE_NEED_GUIDANCE_V1' in prosrc)>0 FROM pg_proc
  WHERE oid='public.lf_component_readback_v1(text,jsonb,jsonb)'::regprocedure),
  'exact release installed all three functions');
 RAISE NOTICE 'LF_HARNESS_PROGRESSIVE_GUIDANCE_RELEASE_EXACT_PASS fixture_only=true';
END $installed$;
BEGIN;
SET LOCAL client_min_messages=notice;


-- Exercise route result variants with a local fixture; no real authorization.
CREATE TABLE private.fixture_route_authority(execution_id text PRIMARY KEY,result jsonb);
CREATE OR REPLACE FUNCTION public.lf_router_downstream_authority_validate_v1(p text)
RETURNS jsonb LANGUAGE plpgsql STABLE AS $fixture$
DECLARE v jsonb;
BEGIN
 SELECT result INTO v FROM private.fixture_route_authority WHERE execution_id=p;
 IF NOT FOUND THEN RAISE EXCEPTION 'EARLY_AUTHORITY_LOOKUP'; END IF;
 RETURN v;
END $fixture$;

DO $progressive$
DECLARE r jsonb; id0 text:='EXEC-D03-FRESH'; n int:=0;
 f jsonb:='{"costo_cero_acreditado":true,"later_fact":true}';
 occ jsonb:='{"authority_receipt_ref":"github-oidc://fixture/repo/actions/runs/123","request_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}';
BEGIN
 DELETE FROM private.lf_operation_step_stages_v1 WHERE operation_code='OP_GENERICA' AND step_id IN ('design','build');
 INSERT INTO private.lf_operation_step_stages_v1 VALUES('OP_GENERICA','build','E9');
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(id0,'OP_GENERICA','PERFIL','PERFIL-D03','r','profiles/d03','IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}');
 INSERT INTO public.lf_operation_execution_steps VALUES(id0,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 PERFORM public.lf_execution_admit_v1(id0);
 r:=public.lf_execution_step_transition_check_v1(id0,'design','PRODUCE',f);
 PERFORM pg_temp.ok(r->>'decision'<>'BLOCK' AND r#>>'{authorization_guidance,next_action}'='CONTINUE_WITHOUT_FUTURE_EFFECT_AUTHORIZATION'
  AND r#>>'{authorization_guidance,new_block}'='false','no future authorization demanded '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1(id0,'design','PRODUCE','{"costo_cero_acreditado":false}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r#>>'{authorization_guidance,next_action}'='RESOLVE_CURRENT_TRANSITION_BLOCK'
  AND r#>>'{authorization_guidance,new_block}'='false','existing normative refusal takes precedence '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1(id0,'build','ENTER',f);
 PERFORM pg_temp.ok(r->'codes' ? 'HARNESS_REQUIRED_STEP_MISMATCH' AND r#>>'{authorization_guidance,next_action}'='CONTINUE_OR_CORRECT_REQUIRED_STEP'
  AND r->>'required_next_step'='design','future effect deferred, no route lookup '||r::text);n:=n+1;
 INSERT INTO public.lf_operation_execution_steps VALUES(id0,1,'design','STEP_CLEAN_PASS','fixture://design','{}');
 r:=public.lf_execution_step_transition_check_v1(id0,'build','ENTER',f);
 PERFORM pg_temp.ok(r#>>'{authorization_guidance,next_action}'='COMPLETE_EFFECT_PRECONDITIONS' AND r->>'decision'='BLOCK','missing candidate/receipts before route '||r::text);n:=n+1;
 PERFORM public.lf_execution_pin_produce_v1(id0,'CANDIDATE','tree',repeat('c',64),'E4');
 PERFORM public.lf_execution_pin_produce_v1(id0,'VALIDATION_RECEIPT','validation',repeat('d',64),'E5',jsonb_build_object('candidate_sha256',repeat('c',64)));
 PERFORM public.lf_execution_pin_produce_v1(id0,'EVALUATION_RECEIPT','judgment',repeat('e',64),'E6',jsonb_build_object('candidate_sha256',repeat('c',64)));
 r:=public.lf_execution_step_transition_check_v1(id0,'build','ENTER',f);
 PERFORM pg_temp.ok(r#>>'{authorization_guidance,next_action}'='RESOLVE_EFFECT_EVENT_CONTRACT','absent effect event binding identified '||r::text);n:=n+1;
 UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',
  (allowed#>'{lifecycle,events}')||jsonb_build_array(jsonb_build_object('step_id','build','event_code','STEP_EVIDENCE','event_contract_sha256',repeat('e',64))))
 WHERE contract_code='CONTRACT-OP';
 INSERT INTO private.fixture_route_authority VALUES(id0,'{"applicable":true,"valid":false,"code":"ROUTER_AUTHORITY_RECEIPT_MISSING"}');
 r:=public.lf_execution_step_transition_check_v1(id0,'build','ENTER',f);
 PERFORM pg_temp.ok(r#>>'{authorization_guidance,next_action}'='REQUEST_OR_REVALIDATE_ROUTE_AUTHORITY'
  AND r#>>'{authorization_guidance,route_validation_code}'='ROUTER_AUTHORITY_RECEIPT_MISSING'
  AND r#>>'{authorization_guidance,effect_authority}'='false','route requested only at due stage '||r::text);n:=n+1;
 UPDATE private.fixture_route_authority SET result='{"applicable":true,"valid":true,"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}' WHERE execution_id=id0;
 r:=public.lf_execution_step_transition_check_v1(id0,'build','ENTER',f);
 PERFORM pg_temp.ok(r#>>'{authorization_guidance,next_action}'='RESOLVE_AND_VERIFY_COMPETENT_EFFECT_WRITER'
  AND r#>>'{authorization_guidance,route_valid}'='true' AND r#>>'{authorization_guidance,authority_granted}'='false'
  AND r->>'effect_authority'='false' AND r->>'receipt_sha256'=private.lf_sha256_jsonb_v1(r-'receipt_sha256'),
  'valid route is not effect permission '||r::text);n:=n+1;
 r:=public.lf_execution_transition_decide_v1(id0,'build','ENTER',occ,f);
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED'
  AND r->'authorization_guidance' IS NOT NULL AND r->>'effect_authority'='false'
  AND r->>'receipt_sha256'=private.lf_sha256_jsonb_v1(r-'receipt_sha256')
  AND EXISTS(SELECT 1 FROM private.lf_execution_transition_receipts_v1 x WHERE x.receipt_sha256=r->>'receipt_sha256'
   AND x.decision_material->'authorization_guidance'=r->'authorization_guidance'),
  'durable receipt preserves guidance and authority refusal '||r::text);n:=n+1;
 RAISE NOTICE 'LF_HARNESS_D03_PROGRESSIVE_AUTHORITY_PG17_PASS cases=% fixture_only=true effect_authority=false',n;
END $progressive$;
ROLLBACK;
\endif


\if :{?current_step_authority_proof}
SET client_min_messages=notice;
-- Exact release fixture. Only the columns read by this release are needed;
-- their definitions are verified against the live information_schema.
CREATE TABLE private.lf_harness_shadow_scope_v1(operation_code text PRIMARY KEY,enabled boolean,classification_version integer);
CREATE TABLE private.lf_harness_step_class_v1(operation_code text,classification_version integer,
 classified_for_revision_sha256 text,step_id text,effect_class text,PRIMARY KEY(operation_code,classification_version,step_id));
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE operation_code='ACTUALIZACION_DB_LF';
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES('EXEC-DB-TRAIN-PR10-'||left(:'step_authority_release_code',14)||'-R10','ACTUALIZACION_DB_LF','MIGRATION',:'step_authority_release_code',
 'cristhianlujan/claude-persona-lf-patch',:'step_authority_release','IN_PROGRESS',
 '{"producer":"lf-migration-merge-train","pr":"10","train_run_id":"10"}');
\i :step_authority_release
BEGIN;
SET LOCAL client_min_messages=notice;
DO $current_step$
DECLARE id0 text:='EXEC-D03-CLASSIFICATION'; r jsonb; oldrev text; n int:=0;
 f jsonb:='{"costo_cero_acreditado":true,"later_fact":true}';
BEGIN
 DELETE FROM private.lf_operation_step_stages_v1 WHERE operation_code='OP_GENERICA' AND step_id IN ('design','build');
 INSERT INTO private.lf_operation_step_stages_v1 VALUES('OP_GENERICA','build','E4');
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(id0,'OP_GENERICA','PERFIL','PERFIL-D03-CLASS','r','profiles/d03-class','IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}');
 INSERT INTO public.lf_operation_execution_steps VALUES(id0,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 PERFORM public.lf_execution_admit_v1(id0);
 oldrev:=(private.lf_execution_pin_current_v1(id0,'OPERATION_REVISION')).pin_sha256;
 INSERT INTO private.lf_harness_shadow_scope_v1 VALUES('OP_GENERICA',true,1);
 INSERT INTO private.lf_harness_step_class_v1 VALUES('OP_GENERICA',1,oldrev,'design','COGNITIVE_RESULT'),
 ('OP_GENERICA',1,repeat('0',64),'build','EFFECT');
 r:=public.lf_execution_step_transition_check_v1(id0,'design','PRODUCE',f);
 PERFORM pg_temp.ok(r->>'decision'<>'BLOCK' AND r#>>'{authorization_guidance,next_action}'='CONTINUE_WITHOUT_FUTURE_EFFECT_AUTHORIZATION'
 AND r#>>'{authorization_guidance,step_classification_state}'='CURRENT','current cognitive step '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1(id0,'build','ENTER',f);
 PERFORM pg_temp.ok(r->'codes' ? 'HARNESS_REQUIRED_STEP_MISMATCH' AND r#>>'{authorization_guidance,next_action}'='CONTINUE_OR_CORRECT_REQUIRED_STEP'
 AND r#>>'{authorization_guidance,step_classification_state}' IS NULL,'future step not demanded '||r::text);n:=n+1;
 INSERT INTO public.lf_operation_execution_steps VALUES(id0,1,'design','STEP_CLEAN_PASS','fixture://design','{}');
 r:=public.lf_execution_step_transition_check_v1(id0,'build','ENTER',f);
 PERFORM pg_temp.ok(r->>'decision'<>'BLOCK' AND r#>>'{authorization_guidance,next_action}'='REVALIDATE_CURRENT_STEP_EFFECT_CLASSIFICATION'
 AND r#>>'{authorization_guidance,step_classification_state}'='REVISION_UNATTESTED'
 AND r#>>'{authorization_guidance,step_effect_class}' IS NULL AND r#>>'{authorization_guidance,historical_effect_class}'='EFFECT',
 'historical classification is not current permission '||r::text);n:=n+1;
 UPDATE private.lf_harness_step_class_v1 SET classified_for_revision_sha256=oldrev WHERE step_id='build';
 r:=public.lf_execution_step_transition_check_v1(id0,'build','ENTER',f);
 PERFORM pg_temp.ok(r->>'decision'<>'BLOCK' AND r#>>'{authorization_guidance,next_action}'='RESOLVE_CURRENT_STEP_AUTHORITY_CONTRACT'
 AND r#>>'{authorization_guidance,step_effect_class}'='EFFECT' AND r#>>'{authorization_guidance,current_step_writer_permission_verified}'='false'
 AND r#>>'{authorization_guidance,new_block}'='false','current effect is not skipped by lifecycle E4 '||r::text);n:=n+1;
 UPDATE private.lf_harness_step_class_v1 SET effect_class='AUTHORIZATION' WHERE step_id='build';
 r:=public.lf_execution_step_transition_check_v1(id0,'build','ENTER',f);
 PERFORM pg_temp.ok(r#>>'{authorization_guidance,next_action}'='RESOLVE_CURRENT_STEP_AUTHORITY_CONTRACT'
 AND r#>>'{authorization_guidance,step_effect_class}'='AUTHORIZATION' AND r->>'effect_authority'='false'
 AND r->>'receipt_sha256'=private.lf_sha256_jsonb_v1(r-'receipt_sha256'),'authorization not granted '||r::text);n:=n+1;
 UPDATE private.lf_harness_shadow_scope_v1 SET enabled=false;
 r:=public.lf_execution_step_transition_check_v1(id0,'build','ENTER',f);
 PERFORM pg_temp.ok(r#>>'{authorization_guidance,step_classification_state}'='UNREGISTERED'
 AND r#>>'{authorization_guidance,current_step_writer_permission_verified}'='false'
 AND r->>'effect_authority'='false','disabled scope is not authority '||r::text);n:=n+1;
 RAISE NOTICE 'LF_HARNESS_D03_CURRENT_STEP_AUTHORITY_PG17_PASS cases=% fixture_only=true',n;
END $current_step$;
ROLLBACK;
\endif
