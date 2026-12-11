-- Each psql invocation has its own temporary schema; local assertion helper.
CREATE FUNCTION pg_temp.ok(c boolean,m text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF c IS NOT TRUE THEN RAISE EXCEPTION 'ASSERT_FAIL: %',m; END IF; END $$;
-- Isolated PG17 delta on existing lifecycle fixture.
ALTER TABLE public.lf_operation_execution ADD COLUMN lease_fence bigint;
CREATE TABLE public.lf_operation_contracts(operation_code text,contract_code text,contract_sha text,status text,allowed jsonb);
INSERT INTO public.rev VALUES('OP_TYPED',repeat('a',64));
INSERT INTO public.lf_operation_steps VALUES('OP_TYPED',0,'init_execution',true,true,0),('OP_TYPED',1,'design',true,true,1);
INSERT INTO public.lf_operation_step_contracts VALUES('OP_TYPED','init_execution',0,'ACTIVE','{}'),('OP_TYPED','design',1,'ACTIVE','{}');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest,lease_owner,lease_expires_at,lease_fence)
 VALUES('EXEC-TYPED','OP_TYPED','OTHER','A','r','p','IN_PROGRESS','{}','owner',clock_timestamp()+interval '1 hour',1);
SELECT public.lf_execution_admit_v1('EXEC-TYPED');
INSERT INTO public.lf_operation_contracts VALUES('OP_TYPED','TYPED_CONTRACT',repeat('b',64),'ACTIVE',jsonb_build_object('artifact_pins',jsonb_build_array(
 jsonb_build_object('step_id','design','artifact_type','PLAN','schema_ref','fixture:plan','schema_sha256',repeat('c',64)),
 jsonb_build_object('step_id','design','artifact_type','DOCUMENT','schema_ref','fixture:doc','schema_sha256',repeat('d',64)))));
\i :migration_typed
DO $t$
DECLARE m jsonb; p jsonb; h text; r jsonb; m2 jsonb; h2 text; n int:=0; key0 text:='typed:design:plan:1';
BEGIN
 m:=jsonb_build_object('execution_id','EXEC-TYPED','operation_revision_sha256',repeat('a',64),'step_id','design','step_contract_sha256',private.lf_step_contract_set_v1('OP_TYPED')->>'design','contract_code','TYPED_CONTRACT','contract_sha256',repeat('b',64),'artifact_type','PLAN','schema_ref','fixture:plan','schema_sha256',repeat('c',64),'content_utf8','{"x":1}','content_sha256',encode(sha256(convert_to('{"x":1}','UTF8')),'hex'));
 h:=private.lf_sha256_jsonb_v1(m);p:=jsonb_build_object('schema_version','LF_HARNESS_TYPED_ARTIFACT_V1','material',m,'lease_owner','owner','lease_fence',1);
 r:=public.lf_execution_pin_produce_v1('EXEC-TYPED','ARTIFACT',key0,h,'E4',p);PERFORM pg_temp.ok(r->>'outcome'='PINNED' AND r->>'effect_authority'='false','typed write '||r::text);n:=n+1;
 r:=public.lf_execution_pin_produce_v1('EXEC-TYPED','ARTIFACT',key0,h,'E4',p);PERFORM pg_temp.ok(r->>'idempotent'='true','exact replay');n:=n+1;
 r:=private.lf_execution_typed_artifact_readback_v1('EXEC-TYPED',key0,h);PERFORM pg_temp.ok(r->>'state'='PRESENT' AND r->'material'=m,'exact readback');n:=n+1;
 r:=public.lf_execution_pin_produce_v1('EXEC-TYPED','ARTIFACT',key0,h,'E4','{}');PERFORM pg_temp.ok(r->>'code'='TYPED_ARTIFACT_ENVELOPE_INVALID','legacy bypass');n:=n+1;
 r:=public.lf_execution_pin_produce_v1('EXEC-TYPED','ARTIFACT',key0,h,'E4',p||'{"lease_fence":2}');PERFORM pg_temp.ok(r->>'code'='TYPED_ARTIFACT_LEASE_REQUIRED','stale fence');n:=n+1;
 r:=public.lf_execution_pin_produce_v1('EXEC-TYPED','ARTIFACT',key0,repeat('0',64),'E4',p);PERFORM pg_temp.ok(r->>'code'='TYPED_ARTIFACT_ENVELOPE_INVALID','wrong digest');n:=n+1;
 m2:=m||'{"artifact_type":"DOCUMENT","schema_ref":"fixture:doc"}'||jsonb_build_object('schema_sha256',repeat('d',64));h2:=private.lf_sha256_jsonb_v1(m2);
 r:=public.lf_execution_pin_produce_v1('EXEC-TYPED','ARTIFACT',key0,h2,'E4',p||jsonb_build_object('material',m2));PERFORM pg_temp.ok(r->>'code'='TYPED_ARTIFACT_IMMUTABLE_CONFLICT','overwrite');n:=n+1;
 r:=public.lf_execution_pin_produce_v1('EXEC-TYPED','ARTIFACT','typed:design:doc:1',h2,'E4',p||jsonb_build_object('material',m2));PERFORM pg_temp.ok(r->>'outcome'='PINNED','second declared type '||r::text);n:=n+1;
 m2:=m||'{"schema_ref":"fixture:unknown"}';r:=public.lf_execution_pin_produce_v1('EXEC-TYPED','ARTIFACT','typed:design:unknown:1',private.lf_sha256_jsonb_v1(m2),'E4',p||jsonb_build_object('material',m2));PERFORM pg_temp.ok(r->>'code'='TYPED_ARTIFACT_CONTRACT_UNDECLARED','unknown schema');n:=n+1;
 UPDATE public.rev SET sha=repeat('9',64) WHERE op='OP_TYPED';
 r:=private.lf_execution_typed_artifact_readback_v1('EXEC-TYPED',key0,h);PERFORM pg_temp.ok(r->>'state'='PRESENT' AND r->'material'=m,'historical no current substitution');n:=n+1;
 r:=public.lf_execution_pin_produce_v1('EXEC-TYPED','ARTIFACT','typed:design:plan:2',h,'E4',p);PERFORM pg_temp.ok(r->>'code'='TYPED_ARTIFACT_CONTEXT_MISMATCH','drift write');n:=n+1;
 r:=private.lf_execution_typed_artifact_readback_v1('EXEC-TYPED',key0,repeat('0',64));PERFORM pg_temp.ok(r->>'state'='ABSENT','wrong hash');n:=n+1;
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role','private.lf_execution_typed_artifact_readback_v1(text,text,text)','EXECUTE') AND NOT has_function_privilege('anon','private.lf_execution_typed_artifact_readback_v1(text,text,text)','EXECUTE'),'no new grant');n:=n+1;
 RAISE WARNING 'LF_HARNESS_TYPED_ARTIFACT_PIN_PG17_PASS %/13',n;
END $t$;
