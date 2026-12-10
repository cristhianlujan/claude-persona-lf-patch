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
