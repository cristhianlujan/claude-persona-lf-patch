-- Disposable PG17 port only. The existing runner supplies an isolated database.
BEGIN;
SET LOCAL check_function_bodies=off;
DO $guard$
BEGIN
 IF current_setting('server_version_num')::int/10000<>17
    OR current_database()<>'lf_ig_object_binding'
    OR to_regclass('supabase_migrations.schema_migrations') IS NOT NULL
    OR to_regclass('public.lf_operation_execution') IS NOT NULL
 THEN RAISE EXCEPTION 'IG_FIXTURE_REQUIRES_EMPTY_ISOLATED_PG17'; END IF;
END $guard$;
CREATE SCHEMA private;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_registry(operation_code text PRIMARY KEY,operation_family text,version text,lifecycle_state_code text);
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,status text,
 manifest jsonb,checkpoint_payload jsonb,created_by_execution_id text,target_type text,lease_owner text,lease_expires_at timestamptz);
CREATE TABLE public.lf_operation_execution_steps(execution_id text);
CREATE TABLE public.lf_skill_catalog_v1(skill_code text,runtime_slug text,status text,effect text);
CREATE TABLE private.lf_profile_skill_runtime_ticket_v1(ticket_id uuid PRIMARY KEY,skill_code text,runtime_slug text,
 execution_id text,request_body jsonb,consumed_by text,issued_at timestamptz,consumed_at timestamptz,expires_at timestamptz);
-- CASES
CREATE TEMP TABLE observations(scope text PRIMARY KEY, probes jsonb);
DO $case$
DECLARE
 cap constant text:='INPUT_GOVERNANCE';
 op constant text:='EJECUCION_INPUT_GOVERNANCE_LF';
 consumer constant text:='RULE_REVIEW';
 sig constant jsonb:='{"interface_code":"INPUT_GOVERNANCE_OBJECT_V1","contract_sha256":"ab68031db46356dfee1d8ca0edd834b1b60ecfacd27ec3e6da441ba7355bd8b6"}';
 -- Coverage of a synthetic offer. Never represent this as a released IG source.
 offer jsonb:=jsonb_build_object('schema_version','LF_CAPABILITY_MANIFEST_V1','version','0.0.0','capability_code',cap,
   'contract',jsonb_build_object('object_review',sig),'delivery','{}'::jsonb,'installation','{}'::jsonb,
   'dependencies','{}'::jsonb,'migration','{}'::jsonb,'rollback','{}'::jsonb,'usage','{}'::jsonb,
   'currentness','{}'::jsonb,'compatibility',jsonb_build_object('provided_interfaces',
     jsonb_build_array(sig||jsonb_build_object('consumer_scopes',jsonb_build_array('OPERATION/'||op)))));
 revision text;
 kind text;
 child text;
 subject jsonb;
 payload jsonb;
 digest text;
 receipt jsonb;
 replay jsonb;
 binding jsonb;
 req jsonb;
 obs jsonb;
 token uuid;
 output jsonb;
 expired boolean;
BEGIN
 INSERT INTO public.lf_capability_registry(capability_code,capability_name,owner_scope,description,created_by_execution_id)
 VALUES (cap,cap,'FIXTURE','Isolated held offer','FIX');
 INSERT INTO public.lf_capability_version_registry(capability_code,version,version_major,version_minor,version_patch,
     release_state,manifest,source_ref,docs_ref,validator_ref,created_by_execution_id)
 VALUES (cap,offer->>'version',split_part(offer->>'version','.',1)::int,split_part(offer->>'version','.',2)::int,
     split_part(offer->>'version','.',3)::int,'RELEASED',offer,'fixture','fixture','fixture','FIX')
 RETURNING manifest_sha256 INTO revision;
 IF revision IS DISTINCT FROM private.lf_component_digest_v1(offer) THEN RAISE EXCEPTION 'IG_VERSION_DRIFT'; END IF;
 INSERT INTO public.lf_capability_current(capability_code,version,manifest_sha256,promoted_by_execution_id,promotion_reason)
 VALUES (cap,offer->>'version',revision,'FIX','fixture');
 INSERT INTO public.lf_operation_registry VALUES ('FIX_ORCH','ORCHESTRATION','fixture','OP_OPERATIONAL');
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_type)
 VALUES ('FIX_001','FIX_ORCH','IN_PROGRESS','FIXTURE'),('FIX_PROFILE','EJECUCION_PERFIL_LF','IN_PROGRESS','PERFIL');
 INSERT INTO public.lf_skill_catalog_v1 VALUES ('INPUT_GOVERNANCE_CONTEXT_PACK','input-governance-agent-v1','READY','READ_ONLY');
 FOREACH kind IN ARRAY ARRAY['MODULE','PROCESS','FLOW','API'] LOOP
   child:='child-'||kind;
   subject:=jsonb_build_object('tipo',kind,'instancia','saly','codigo','FIX-'||kind,'execution_id',child,
     'alcance_ref','fixture/'||kind,'sha256',private.lf_component_digest_v1(to_jsonb(kind)));
   payload:=sig||jsonb_build_object('subject',subject,'consumer',consumer,'parent_execution_id','FIX_PROFILE',
      'operation_code',op,'effect_authority',false);
   digest:=private.lf_component_digest_v1(payload);
   INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,created_by_execution_id,manifest)
   VALUES (child,op,'IN_PROGRESS','FIX_PROFILE',jsonb_build_object('orchestrator_execution_id','FIX_001',
     'plan_digest',digest,'capability_code',cap,'ig_subject',subject,'effect_authority',false));
   req:=sig||jsonb_build_object('schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode','PINNED','execution_id',child);
   obs:=jsonb_build_object(
    'direct_denied',public.fn_lf_capability_bind_current_v1(child,cap,revision,child)->>'decision'='BLOCK_ORCHESTRATOR_ENTRY_GUARD_REQUIRED',
    'empty_offer',private.lf_capability_interface_discovery_v1(req)->>'code'='INTERFACE_EVIDENCE_MISSING');
   receipt:=public.fn_lf_orchestrator_dispatch_receipt_v1('FIX_001',child,cap,digest,payload,'FIX_001');
   replay:=public.fn_lf_orchestrator_dispatch_receipt_v1('FIX_001',child,cap,digest,payload,'FIX_001');
   obs:=obs||jsonb_build_object('replay',receipt->>'decision'='DISPATCH_RECEIPT_ISSUED'
     AND replay->>'decision'='DISPATCH_RECEIPT_REPLAY' AND receipt->>'receipt_id'=replay->>'receipt_id'
     AND receipt->>'receipt_sha256'=replay->>'receipt_sha256',
     'wrong_plan',public.fn_lf_capability_bind_from_orchestrator_v1(child,cap,revision,repeat('0',64),
         (receipt->>'receipt_id')::uuid,child)->>'decision'='BLOCK_DISPATCH_RECEIPT_CROSSBIND_MISMATCH',
     'wrong_revision',public.fn_lf_capability_bind_from_orchestrator_v1(child,cap,repeat('1',64),digest,
         (receipt->>'receipt_id')::uuid,child)#>>'{binding,decision}'='BLOCK_CURRENTNESS_MISMATCH');
   binding:=public.fn_lf_capability_bind_from_orchestrator_v1(child,cap,revision,digest,(receipt->>'receipt_id')::uuid,child);
   output:=private.lf_capability_interface_discovery_v1(req);
   obs:=obs||jsonb_build_object('bound',binding#>>'{binding,decision}'='BOUND_CURRENT'
     AND binding#>>'{entry_guard,decision}'='ORCHESTRATOR_ENTRY_ACCEPTED',
     'matched',output->>'code'='DISCOVERY_READBACK_READY' AND output#>'{context,matched_requirement}'=sig
      AND output#>>'{context,execution_id}'=child AND jsonb_array_length(output->'records')=1
      AND output#>>'{records,0,manifest_sha256}'=revision AND output#>>'{records,0,capability_code}'=cap);
   token:=gen_random_uuid();
   INSERT INTO private.lf_profile_skill_runtime_ticket_v1 VALUES (token,'INPUT_GOVERNANCE_CONTEXT_PACK',
     'input-governance-agent-v1','FIX_PROFILE',jsonb_build_object('objeto',subject,'consumer',consumer),
     'LF_PROFILES_GOVERNANCE_CALLER_V1',now()-interval '1 minute',now(),now()+interval '1 minute');
   output:=public.fn_input_governance_validator_commit_v1(subject,consumer,token,'{}');
   obs:=obs||jsonb_build_object('unqualified',
     output @> '{"status":"BLOCKED","continuation_allowed":false,"effect_authority":false}'::jsonb
     AND output->'failures'='["IG_QUALIFICATION_REQUIRED"]'::jsonb);
   UPDATE private.lf_profile_skill_runtime_ticket_v1 SET expires_at=now()-interval '1 second' WHERE ticket_id=token;
   expired:=false;
   BEGIN
     PERFORM public.fn_input_governance_execute(subject,consumer,token);
   EXCEPTION WHEN raise_exception THEN
     IF SQLERRM<>'IG_OBJECT_TICKET_INVALID' THEN RAISE; END IF;
     expired:=true;
   END;
   INSERT INTO observations VALUES(kind,obs||jsonb_build_object('expired',expired));
 END LOOP;
END $case$;
SELECT jsonb_object_agg(scope,probes)||jsonb_build_object(
 'screen_retained',EXISTS(SELECT FROM screen_prior s JOIN pg_proc p USING(oid)
   WHERE s.ddl=pg_get_functiondef(s.oid) AND s.proacl IS NOT DISTINCT FROM p.proacl),
 'binding_count',(SELECT count(*)=4 AND bool_and(rebind_count=0 AND step_count_at_bind=0) FROM public.lf_capability_binding),
 'no_receipts',NOT EXISTS(SELECT FROM public.lf_qualification_receipts)) AS result FROM observations;
ROLLBACK;
