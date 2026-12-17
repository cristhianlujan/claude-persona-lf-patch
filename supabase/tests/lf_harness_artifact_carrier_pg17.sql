-- Focal PG17 continuation of the real lifecycle, typed pin and recovery migrations.
-- Exact live lease/lane definitions; Router test double only for the authority boundary.
ALTER TABLE public.lf_operation_execution ADD COLUMN updated_by_execution_id text;
CREATE OR REPLACE FUNCTION public.fn_lf_operation_acquire_lease_v1(p_execution_id text, p_lease_owner text, p_ttl_seconds integer, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_now timestamptz := clock_timestamp();
  v_row public.lf_operation_execution%rowtype;
begin
  if btrim(coalesce(p_execution_id,''))='' then raise exception 'INVALID_EXECUTION_ID'; end if;
  if btrim(coalesce(p_lease_owner,''))='' or length(p_lease_owner)>200 then raise exception 'INVALID_LEASE_OWNER'; end if;
  if p_ttl_seconds is null or p_ttl_seconds < 5 or p_ttl_seconds > 3600 then raise exception 'INVALID_LEASE_TTL'; end if;
  if btrim(coalesce(p_actor_execution_id,''))='' then raise exception 'INVALID_ACTOR_EXECUTION_ID'; end if;

  update public.lf_operation_execution
  set lease_fence = case
        when lease_owner=p_lease_owner and lease_expires_at>v_now then lease_fence
        else lease_fence+1
      end,
      lease_owner=p_lease_owner,
      lease_expires_at=v_now+make_interval(secs=>p_ttl_seconds),
      updated_by_execution_id=p_actor_execution_id
  where execution_id=p_execution_id
    and (lease_owner is null or lease_expires_at is null or lease_expires_at<=v_now or lease_owner=p_lease_owner)
  returning * into v_row;

  if v_row.execution_id is not null then
    return jsonb_build_object('result','LEASE_ACQUIRED','execution_id',v_row.execution_id,
      'lease_owner',v_row.lease_owner,'lease_fence',v_row.lease_fence,'lease_expires_at',v_row.lease_expires_at);
  end if;

  select * into v_row from public.lf_operation_execution where execution_id=p_execution_id;
  if v_row.execution_id is null then raise exception 'EXECUTION_NOT_FOUND'; end if;
  return jsonb_build_object('result','BLOCKED','code','LEASE_HELD','execution_id',v_row.execution_id,
    'lease_owner',v_row.lease_owner,'lease_fence',v_row.lease_fence,'lease_expires_at',v_row.lease_expires_at);
end;
$function$;
CREATE OR REPLACE FUNCTION public.fn_lf_operation_release_lease_v1(p_execution_id text, p_lease_owner text, p_lease_fence bigint, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  v_row public.lf_operation_execution%rowtype;
begin
  update public.lf_operation_execution
  set lease_owner=null,lease_expires_at=null,updated_by_execution_id=p_actor_execution_id
  where execution_id=p_execution_id and lease_owner=p_lease_owner and lease_fence=p_lease_fence
  returning * into v_row;
  if v_row.execution_id is null then raise exception 'STALE_OR_MISSING_LEASE_FENCE'; end if;
  return jsonb_build_object('result','LEASE_RELEASED','execution_id',v_row.execution_id,'lease_fence',v_row.lease_fence);
end;
$function$;
CREATE OR REPLACE FUNCTION private.lf_execution_lane_v1(p_execution_id text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT CASE
  WHEN e.manifest->>'executor_mode' IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN e.manifest->>'executor_mode'
  WHEN e.manifest->>'execution_mode' IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN e.manifest->>'execution_mode'
  WHEN (private.lf_execution_pin_current_v1(e.execution_id,'OWNER_LANE')).pin_key IN ('GPT_NATIVE','CLAUDE_NATIVE')
   THEN (private.lf_execution_pin_current_v1(e.execution_id,'OWNER_LANE')).pin_key
  WHEN e.operation_code='ACTUALIZACION_DB_LF' AND e.manifest->>'producer'='lf-migration-merge-train' THEN 'TRAIN'
  ELSE 'NATIVE_OWNER_UNDECLARED' END
 FROM public.lf_operation_execution e WHERE e.execution_id=p_execution_id $function$;
CREATE OR REPLACE FUNCTION public.lf_router_downstream_authority_validate_v1(p text) RETURNS jsonb LANGUAGE sql AS $r$
 SELECT jsonb_build_object('valid',coalesce((SELECT manifest->>'fixture_router_valid'='true' FROM public.lf_operation_execution WHERE execution_id=p),false),'code','ROUTER_DOWNSTREAM_AUTHORITY_VALID')
$r$;
CREATE FUNCTION pg_temp.ok(c boolean,m text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF c IS NOT TRUE THEN RAISE EXCEPTION 'ASSERT_FAIL: %',m; END IF; END $$;
\i :migration_artifact_carrier
INSERT INTO public.rev VALUES('OP_CARRIER',repeat('a',64));
INSERT INTO public.lf_operation_steps VALUES('OP_CARRIER',0,'init_execution',true,true,0),('OP_CARRIER',1,'design',true,true,1);
INSERT INTO public.lf_operation_step_contracts VALUES('OP_CARRIER','init_execution',0,'ACTIVE','{}'),('OP_CARRIER','design',1,'ACTIVE','{}');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,lease_fence)
 VALUES('EXEC-CARRIER','OP_CARRIER','OTHER','A','r','p','IN_PROGRESS','{"executor_mode":"GPT_NATIVE","caller_repository":"o/r","caller_workflow_ref":"o/r/.github/workflows/native.yml@refs/heads/main","governed_caller_method":"fixture","fixture_router_valid":true}',0);
INSERT INTO public.lf_operation_contracts VALUES('OP_CARRIER','TYPED_CONTRACT',repeat('b',64),'ACTIVE',jsonb_build_object('artifact_pins',jsonb_build_array(
 jsonb_build_object('step_id','design','artifact_type','PLAN','schema_ref','fixture:plan','schema_sha256',repeat('c',64)))));
DO $t$
DECLARE c jsonb; m jsonb; p jsonb; r jsonb; h text; n int:=0; rev text; sh text;
BEGIN
 c:=jsonb_build_object('method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','repository','o/r','workflow_ref','o/r/.github/workflows/native.yml@refs/heads/main','run_id','77','workflow_sha',repeat('a',40));
 PERFORM public.lf_execution_admit_v1('EXEC-CARRIER');
 INSERT INTO public.lf_operation_execution_steps VALUES('EXEC-CARRIER',0,'init_execution','STEP_CLEAN_PASS','fixture:init','{}',now());
 rev:=(private.lf_execution_pin_current_v1('EXEC-CARRIER','OPERATION_REVISION')).pin_sha256;
 sh:=private.lf_step_contract_set_v1('OP_CARRIER')->>'design';
 m:=jsonb_build_object('execution_id','EXEC-CARRIER','operation_revision_sha256',rev,'step_id','design','step_contract_sha256',sh,'contract_code','TYPED_CONTRACT','contract_sha256',repeat('b',64),'artifact_type','PLAN','schema_ref','fixture:plan','schema_sha256',repeat('c',64),'content_utf8','{"x":1}','content_sha256',encode(sha256(convert_to('{"x":1}','UTF8')),'hex'));
 p:=jsonb_build_object('op','PIN','key','typed:design:1','material',m);
 r:=public.lf_execution_artifact_carrier_v1('EXEC-CARRIER',c||'{"workflow_ref":"other"}',p);PERFORM pg_temp.ok(r->>'code'='ARTIFACT_CARRIER_SCOPE_UNATTESTED','wrong workflow');n:=n+1;
 r:=public.lf_execution_artifact_carrier_v1('EXEC-CARRIER',c,p||'{"lease_owner":"forged"}');PERFORM pg_temp.ok(r->>'code'='ARTIFACT_CARRIER_REQUEST_INVALID','forged owner');n:=n+1;
 UPDATE public.lf_operation_execution SET lease_owner='other',lease_expires_at=clock_timestamp()+interval '1 hour' WHERE execution_id='EXEC-CARRIER';
 r:=public.lf_execution_artifact_carrier_v1('EXEC-CARRIER',c,p);PERFORM pg_temp.ok(r->>'code'='ARTIFACT_CARRIER_LEASE_HELD','live lease');n:=n+1;
 UPDATE public.lf_operation_execution SET lease_owner=NULL,lease_expires_at=NULL WHERE execution_id='EXEC-CARRIER';
 r:=public.lf_execution_artifact_carrier_v1('EXEC-CARRIER',c,p);PERFORM pg_temp.ok(r->>'outcome'='PINNED' AND r->>'effect_authority'='false' AND r->>'native_provenance_verified'='false' AND r->>'transport_ref'='github-oidc://o/r/actions/runs/77','pin '||r::text);h:=r->>'sha256';n:=n+1;
 PERFORM pg_temp.ok((SELECT lease_owner IS NULL AND lease_fence=1 FROM public.lf_operation_execution WHERE execution_id='EXEC-CARRIER'),'lease released');n:=n+1;
 r:=public.lf_execution_artifact_carrier_v1('EXEC-CARRIER',c||'{"run_id":"78"}',jsonb_build_object('op','READ','key','typed:design:1','sha256',h));PERFORM pg_temp.ok(r->>'state'='PRESENT' AND r->'material'=m AND r->>'effect_authority'='false','read exact');n:=n+1;
 r:=public.lf_execution_artifact_carrier_v1('EXEC-CARRIER',c||'{"run_id":"78"}',p);PERFORM pg_temp.ok(r->>'idempotent'='true','replay different run');n:=n+1;
 UPDATE public.lf_operation_execution SET manifest=manifest||'{"fixture_router_valid":false}' WHERE execution_id='EXEC-CARRIER';
 r:=public.lf_execution_artifact_carrier_v1('EXEC-CARRIER',c,p);PERFORM pg_temp.ok(r->>'code'='ARTIFACT_CARRIER_ROUTER_UNATTESTED','router denial');n:=n+1;
 -- D07: exercise the published function's actual refusal for a fresh execution
 -- with a changed run/workflow identity. Existing same-execution cross-run READ
 -- above is valid; no historical admission may be invented for the fresh ID.
 RAISE NOTICE 'LF_D07_EXISTING_CARRIER_PIN_REFUSAL %',r;
 r:=public.lf_execution_artifact_carrier_v1('EXEC-NATIVE-'||gen_random_uuid()::text,
   c||jsonb_build_object('run_id',((c->>'run_id')::numeric+2)::text,
                        'workflow_sha',substr(encode(sha256(convert_to(gen_random_uuid()::text,'UTF8')),'hex'),1,40)),
   jsonb_build_object('op','READ','key',p->>'key','sha256',h));
 -- The caller contract requires run_id to be a JSON string.
 PERFORM pg_temp.ok(r->>'code'='ARTIFACT_CARRIER_SCOPE_UNATTESTED','fresh execution must not adopt old artifact');
 RAISE NOTICE 'LF_D07_EXISTING_CARRIER_FRESH_EXECUTION_REFUSAL %',r;
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_execution_artifact_carrier_v1(text,jsonb,jsonb)','EXECUTE') AND NOT has_function_privilege('authenticated','public.lf_execution_artifact_carrier_v1(text,jsonb,jsonb)','EXECUTE') AND has_function_privilege('service_role','public.lf_execution_artifact_carrier_v1(text,jsonb,jsonb)','EXECUTE'),'ACL');n:=n+1;
 RAISE WARNING 'LF_HARNESS_ARTIFACT_CARRIER_PG17_PASS %/9',n;
END $t$;
