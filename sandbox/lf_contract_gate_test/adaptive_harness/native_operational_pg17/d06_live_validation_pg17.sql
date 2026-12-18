-- Disposable native PG17 only. No real qualification, Train or activation.
ALTER TABLE private.lf_component_revisions_v1 SET SCHEMA displaced;
CREATE TABLE public.lf_qualification_receipts(qualification_id uuid PRIMARY KEY,subject_type text,subject_code text,
 qualification_authority text,revision_sha256 text,classification_fingerprint text,lifecycle_state_code text,
 invalidated_at timestamptz,qualified_at timestamptz);
ALTER TABLE public.lf_qualification_receipts ADD CONSTRAINT lf_qualification_receipts_subject_type_check CHECK (subject_type <> 'VALIDATOR');
CREATE TABLE public.lf_test_requirement_bindings(subject_type text CONSTRAINT lf_test_requirement_bindings_subject_type_check CHECK (subject_type <> 'VALIDATOR'));
-- COMPONENT SOURCES
ALTER TABLE private.lf_component_types_v1 ADD COLUMN execution_supported boolean;
CREATE TABLE private.lf_component_succession_v1(predecessor_activation_id bigint,successor_activation_id bigint,disposition text);
CREATE FUNCTION public.lf_lifecycle_action_target_state_v1(text,text) RETURNS text LANGUAGE sql AS $$ SELECT 'FIXTURE'::text $$;
-- PIN SOURCES
CREATE FUNCTION private.lf_component_activation_current_v1(bigint) RETURNS boolean LANGUAGE sql AS $$
 SELECT private.lf_component_pin_valid_v1($1)
$$;
CREATE FUNCTION private.lf_component_revision_admit_v1() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NEW; END $$;
CREATE TRIGGER check_revision BEFORE INSERT ON private.lf_component_revisions_v1
 FOR EACH ROW EXECUTE FUNCTION private.lf_component_revision_admit_v1();
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
 '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');
INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,source_paths,applies_to_asset_type,lifecycle_state_code) VALUES ('P4_FIXTURE','v1','ACTIVE','fixture/repo','[]','OTHER','OP_ACTIVE');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest)
 VALUES('ZZT-P4','P4_FIXTURE','CAPABILITY','P4','IN_PROGRESS','{}');
INSERT INTO private.lf_event_type_contracts_v2(event_type,active,contract_version,contract_sha256,allowed_evidence_schemas)
 VALUES('P4_EVENT',true,1,repeat('c',64),ARRAY['LF_NUCLEO_RULE_REQUEST_V1']);
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,
 purpose,blocking_code,mini_judge_code,output_payload)
 SELECT 'P4_FIXTURE',s,n,n,'P4_STEP','PG17','STOP','FIXTURE',
   CASE WHEN s='no_schema' THEN '{"evidence_schema_version":"UNDECLARED"}'
        WHEN s IN ('local','guarded') THEN '{}' ELSE '{"nucleo_nodo":"MODULO.D06"}' END::jsonb
 FROM unnest(ARRAY['stage','local','guarded','pinned','no_schema']) WITH ORDINALITY x(s,n);
CREATE OR REPLACE FUNCTION private.lf_step_stage_v1(p_operation_code text,p_step_id text) RETURNS text
LANGUAGE sql STABLE AS $$ SELECT CASE WHEN p_step_id='unmapped' THEN NULL WHEN p_step_id='pinned' THEN 'E4' ELSE 'E1' END $$;
ALTER FUNCTION public.lf_execution_stage_context_v1(text,text,text) RENAME TO p4_original_context;
CREATE FUNCTION public.lf_execution_stage_context_v1(p_execution_id text,p_step_id text,p_event text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT CASE WHEN p_execution_id<>'ZZT-P4' THEN public.p4_original_context(p_execution_id,p_step_id,p_event)
 WHEN p_step_id='missing_context' THEN '{"state":"UNDETERMINED"}'::jsonb
 ELSE jsonb_build_object('state','PRESENT','execution_id',p_execution_id,'operation_code','P4_FIXTURE','domain','PLATAFORMA',
 'operation_revision_sha256',repeat('a',64),
 'stage',jsonb_build_object('contract_sha256',repeat('b',64),'contract_code','P4_STEP',
   'step_id',p_step_id,'lifecycle_stage',private.lf_step_stage_v1('P4_FIXTURE',p_step_id)),
 'event',jsonb_build_object('state','PRESENT','contract_ref','fixture/p4','event_code','P4_EVENT',
    'contract_sha256',repeat('c',64),'contract_version',1),
 'harness',jsonb_build_object('lifecycle_contract_state','DECLARED','step_contract_pin_match',true)) END
$$;
CREATE FUNCTION private.p4_call(step0 text,payload jsonb) RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_execution_transition_decide_v1('ZZT-P4',step0,'ENTER',
 jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',repeat('d',64)),
 jsonb_build_object('evidence_payload',payload,'verdict','PASS','node','GLOBAL'))
$$;
-- Freeze a real empty-context package before the candidate publications.
DO $pin$
DECLARE pkg jsonb; rules0 jsonb; s jsonb;
BEGIN
 pkg:=plataforma.nucleo_consumo_paquete_v1('ETAPA.CONSTRUCCION',now(),'{}');
 SELECT coalesce(jsonb_object_agg(r->>'rule_code',jsonb_build_object('version',r->'revision','hash',r->'digest')),'{}')
 INTO rules0 FROM jsonb_array_elements(pkg#>'{manifest,rules}') r;
 s:=jsonb_build_object('at',now(),'state','CAPTURED_REFERENCES','package_hash',private.lf_sha256_jsonb_v1(rules0),
    'rules',rules0,'operation_revision_sha256',repeat('a',64),'operation_code','P4_FIXTURE','scopes',jsonb_build_object('E4',pkg));
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage) VALUES
 ('ZZT-P4','OPERATION_REVISION','P4_FIXTURE',repeat('a',64),'{}','E1'),
 ('ZZT-P4','RULE_PACKAGE','GLOBAL',private.lf_sha256_jsonb_v1(rules0),
 jsonb_build_object('at',now(),'normative_reference_snapshot',s,'normative_reference_snapshot_sha256',private.lf_sha256_jsonb_v1(s)),'E1');
END $pin$;
CREATE TABLE private.p4_before AS SELECT step,private.p4_call(step,'{}') AS receipt FROM unnest(ARRAY['local','pinned','uncontracted','no_schema']) step;
-- APPLY P4 HERE
SET LOCAL lf.p4_request=:'request';
-- Only isolated qualifications. Exercise the real pin validity check and
-- trigger, including invalidation, with no live suite or activation claims.
INSERT INTO public.lf_qualification_receipts
 SELECT gen_random_uuid(),component_type,component_code,'LF_COMPONENT_QUALIFICATION_V1',revision_sha256,
 contract_sha256,'FIXTURE',NULL,now() FROM private.lf_component_revisions_v1;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
 SELECT 'fixture-'||subject_code,'P4_FIXTURE','CAPABILITY',subject_code,'IN_PROGRESS' FROM public.lf_qualification_receipts;
INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
 SELECT subject_type,subject_code,'MODULO.D06',revision_sha256,qualification_id,'fixture-'||subject_code FROM public.lf_qualification_receipts;

CREATE FUNCTION pg_temp.publish_p4(id0 text,node0 text,fact text,error0 text,days0 int,due boolean) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE req jsonb:=current_setting('lf.p4_request')::jsonb; meta jsonb; r jsonb; ref0 text; pts jsonb;
 moment jsonb:=jsonb_build_object('operation_code','P4_FIXTURE','operation_revision_sha256',repeat('a',64),
  'lifecycle_stage','E1','event_contract_ref','fixture/p4','effect_scope','NO_EFFECT',
  'domain','PLATAFORMA','harness_action','ENTER','event_contract_sha256',repeat('c',64),
  'event_contract_version',1,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
BEGIN
 SELECT 'VALIDATOR/'||fact||'/'||revision_sha256 INTO STRICT ref0 FROM private.lf_component_revisions_v1 WHERE component_code=fact;
 meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',
   jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,'fact_resolver_refs',jsonb_build_object(fact,ref0),
   'moments',jsonb_build_array(jsonb_build_object('context',moment,'disposition',CASE WHEN due THEN 'APPLICABLE_DUE' ELSE 'NOT_DUE' END)))));
 req:=(req->'payload')||jsonb_build_object('codigo',id0,'clave',lower(id0),'alcance',node0,
   'clase','TRANSVERSAL',
   'modo',CASE WHEN id0='P4_LOCAL' THEN 'SOLO_AQUI' ELSE 'HEREDA' END,
   'titulo','Prueba de validación de paso '||id0,'descripcion','Validar el hecho de la transición y corregir el mismo paso. Sólo PG17.',
   'condicion',jsonb_build_object('op','=','izq',jsonb_build_object('hecho',fact),'der',jsonb_build_object('lit',false)),
   'codigo_resultado',error0,'aplicabilidad',meta,'plazo_dias',days0,
   'pruebas',jsonb_build_array(
     jsonb_build_object('casuistica','SE_CUMPLE','entrada',jsonb_build_object(fact,false),'esperado',true),
     jsonb_build_object('casuistica','NO_SE_CUMPLE','entrada',jsonb_build_object(fact,true),'esperado',false)));
 r:=plataforma.nucleo_regla_proponer_v1(req,true);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'P4_PROPOSE % %',id0,r; END IF;
 r:=plataforma.nucleo_regla_evaluar_v1(id0,false);
 SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
 PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla',id0,'hash_evaluado',r->>'hash_paquete',
   'veredicto','PASS','juez','AUTOTEST_P4','modo','CONTEXTO_ACTUAL','revisor_es_productor',false,'llamadas_modelo',0,
   'evidencia_ref','PG17 fixture only, rolled back','puntajes',pts));
 r:=plataforma.nucleo_regla_promover_v1(id0);
 IF r->>'resultado'='PENDIENTE_DECISION' THEN
  r:=plataforma.nucleo_regla_promover_v1(id0,jsonb_build_object('autoridad',req->>'autoridad','decision','APROBAR','motivo','PG17 rolled back fixture only'));
 END IF;
 IF r->>'resultado' NOT IN ('PROMOVIDA_AUTO','PROMOVIDA_MANUAL') THEN RAISE EXCEPTION 'P4_PROMOTE %',r; END IF;
END $$;
CREATE TEMP TABLE results(data jsonb);
DO $tests$
DECLARE old0 jsonb; a jsonb; b jsonb; c jsonb; d jsonb; p jsonb; report0 jsonb; actual jsonb; outcome jsonb;
 good jsonb:=current_setting('lf.p4_request')::jsonb;
BEGIN
 SELECT receipt INTO old0 FROM private.p4_before WHERE step='local';
 a:=private.p4_call('local','{}');
 outcome:=jsonb_build_object('legacy',(a-ARRAY['occurrence','receipt_sha256'])=(old0-ARRAY['occurrence','receipt_sha256']));
 -- R1: same uncontracted step and transport, only the rule set changes.
 SELECT receipt INTO STRICT old0 FROM private.p4_before WHERE step='uncontracted';
 b:=private.p4_call('uncontracted','{}');
 p:=private.lf_d06_validation_plan_v1('ZZT-P4','uncontracted','ENTER');
 actual:=private.lf_d06_validation_run_v1('ZZT-P4','uncontracted','ENTER','{}','{}');
 c:=private.p4_call('no_schema','{}');
 outcome:=outcome||jsonb_build_object('without_contract_before',old0->>'decision','without_contract_after',b->>'decision',
   'no_schema',NOT c ? 'live_validation' AND c->>'decision'=(SELECT receipt->>'decision' FROM private.p4_before WHERE step='no_schema'),
   'skipped',actual @> '{"state":"SKIPPED","reason":"NO_VALIDATOR_RULES","decision":"PRESERVE","validation_report":null}',
   'missing_context',private.lf_d06_validation_plan_v1('ZZT-P4','missing_context','ENTER')->>'reason'='NO_VALIDATOR_RULES',
   'no_rules',p @> '{"state":"PLANNED","reason":"NO_VALIDATOR_RULES"}' AND
    p->'DUE'='[]'::jsonb AND p->'SHADOW'='[]'::jsonb AND p->'NOT_APPLICABLE'='[]'::jsonb
    AND p->>'digest'=private.lf_sha256_jsonb_v1(p-'digest') AND NOT b ? 'live_validation'
    AND b->>'decision'='ALLOW_WITH_UNDETERMINED'
    AND (b-ARRAY['occurrence','receipt_sha256'])=(old0-ARRAY['occurrence','receipt_sha256']),
   'unmapped',private.lf_d06_validation_plan_v1('ZZT-P4','unmapped','ENTER')->>'reason'='NO_VALIDATOR_RULES');
 PERFORM pg_temp.publish_p4('P4_SHADOW','ETAPA.ADMISION','live_evidence_valid','TESTING_OBLIGATIONS_LIVE_SHAPE',14,true);
 b:=private.p4_call('stage','{}');
 outcome:=outcome||jsonb_build_object('shadow',b->>'decision'=a->>'decision' AND b#>>'{live_validation,shadow_report,verdict}'='FAIL'
    AND b#>>'{live_validation,validation_report,verdict}'='PASS');
 b:=private.p4_call('uncontracted','{}');
 outcome:=outcome||jsonb_build_object('shadow_without_contract',b->>'decision'=old0->>'decision'
    AND b#>>'{live_validation,shadow_report,verdict}'='FAIL');
 PERFORM pg_temp.publish_p4('P4_SHAPE','GLOBAL','live_evidence_valid','TESTING_OBLIGATIONS_LIVE_SHAPE',0,true);
 b:=private.p4_call('uncontracted','{}');
 report0:=b#>'{live_validation,validation_report}';
 outcome:=outcome||jsonb_build_object('invalid_report',report0,'invalid_decision',b->>'decision',
   'schema_required',private.p4_call('no_schema','{}')#>>'{live_validation,validation_report,failures,0,code}'='TESTING_OBLIGATIONS_LIVE_PLAN',
   'context_required',private.lf_d06_validation_plan_v1('ZZT-P4','missing_context','ENTER')->>'state'='INVALID',
   'invalid_plan',b->>'decision'='BLOCK' AND b#>>'{live_validation,plan,state}'='INVALID'
    AND report0->>'verdict'='FAIL' AND report0->>'failure_count'='1'
    AND report0#>>'{failures,0,domain}'='plan' AND report0#>>'{failures,0,code}'='TESTING_OBLIGATIONS_LIVE_PLAN'
    AND report0#>>'{failures,0,action}'=(SELECT accion FROM plataforma.nucleo_errores
      WHERE codigo='TESTING_OBLIGATIONS_LIVE_PLAN' AND length(accion)>0));
 PERFORM pg_temp.publish_p4('P4_LOCAL','ETAPA.ADMISION','live_transition_valid','TESTING_OBLIGATIONS_LIVE_TRANSITION',0,true);
 PERFORM pg_temp.publish_p4('P4_LATER','ETAPA.ADMISION','live_step_pin_valid','TESTING_OBLIGATIONS_LIVE_PIN',0,false);
 SELECT receipt INTO old0 FROM private.p4_before WHERE step='pinned';
 a:=private.p4_call('pinned','{}');
 p:=private.lf_d06_validation_plan_v1('ZZT-P4','pinned','ENTER');

 outcome:=outcome||jsonb_build_object('pinned',(a-ARRAY['occurrence','receipt_sha256'])=(old0-ARRAY['occurrence','receipt_sha256'])
   AND p->>'basis'='PINNED' AND p->'DUE'='[]'::jsonb AND p->>'pin_digest' ~ '^[0-9a-f]{64}$');
 a:=private.p4_call('stage','{}');
 b:=private.p4_call('local',good);
 c:=private.p4_call('guarded','{}');
 d:=private.p4_call('local','{}');
 p:=c#>'{live_validation,plan}';
 report0:=c#>'{live_validation,validation_report}';
 actual:=private.lf_d06_validation_run_v1('ZZT-P4','guarded','ENTER','{}',
     public.lf_execution_step_transition_check_v1('ZZT-P4','guarded','ENTER','{}'));
 outcome:=outcome||jsonb_build_object(
   'inheritance',a#>>'{live_validation,plan,node}'='MODULO.D06' AND a#>>'{live_validation,plan,DUE,0,node}'='GLOBAL' AND jsonb_array_length(a#>'{live_validation,plan,DUE}')=1,
   'local',p->>'node'='ETAPA.ADMISION' AND jsonb_array_length(p->'DUE')=2 AND d->>'decision'='REPAIR',
   'not_due',jsonb_array_length(p->'NOT_APPLICABLE')=1 AND NOT ((report0->'domains') ? 'P4_LATER/[]'),
   'two_failures',report0->>'failure_count'='2' AND
      (SELECT count(DISTINCT f->>'domain')=2 AND count(DISTINCT e.codigo)=2 FROM jsonb_array_elements(report0->'failures') f
       JOIN plataforma.nucleo_errores e ON e.codigo=f->>'code' AND e.accion=f->>'action'
       WHERE e.codigo IN ('TESTING_OBLIGATIONS_LIVE_TRANSITION','TESTING_OBLIGATIONS_LIVE_SHAPE')),
   'parity',actual=c->'live_validation' AND b->'live_validation'=private.lf_d06_validation_run_v1('ZZT-P4','local','ENTER',good,
     public.lf_execution_step_transition_check_v1('ZZT-P4','local','ENTER','{}')),
   'positive',b#>>'{live_validation,validation_report,verdict}'='PASS' AND b->>'decision'='ALLOW_WITH_UNDETERMINED',
   'block',c->>'decision'='BLOCK' AND (c->'codes') ? 'FIXTURE_LEGACY_GUARD',
   'replay',p->>'digest'=private.lf_sha256_jsonb_v1(p-'digest') AND EXISTS(SELECT FROM private.lf_execution_transition_receipts_v1 x
      WHERE x.receipt_sha256=c->>'receipt_sha256' AND x.receipt_sha256=private.lf_sha256_jsonb_v1(x.decision_material)
      AND x.decision_material=c-'receipt_sha256'),
   'negative_report',d#>'{live_validation,validation_report}','positive_report',b#>'{live_validation,validation_report}',
   'negative_receipt',d->>'receipt_sha256','positive_receipt',b->>'receipt_sha256','two',report0);
 -- A reused occurrence must stop before direct consumption on the same G05 error.
 a:=public.lf_execution_transition_decide_v1('ZZT-P4','local','ENTER',d->'occurrence','{"evidence_payload":{}}');
 outcome:=outcome||jsonb_build_object('reuse',a#>>'{occurrence_binding,phase}'='REUSED'
   AND a#>>'{normative_direct,reason}'='DETERMINISTIC_LAYER_FAILED' AND a->>'decision'='REPAIR'
   AND a#>>'{occurrence_binding,source_receipt_sha256}'=d->>'receipt_sha256');
 UPDATE public.lf_qualification_receipts SET invalidated_at=now() WHERE subject_code='live_evidence_valid';
 a:=private.p4_call('local',good);
 outcome:=outcome||jsonb_build_object('unavailable',a->>'decision'='BLOCK'
    AND a#>>'{live_validation,validation_report,failures,0,code}'='TESTING_OBLIGATIONS_LIVE_UNAVAILABLE'
    AND length(a#>>'{live_validation,validation_report,failures,0,action}')>10);
 INSERT INTO results VALUES(outcome);
END $tests$;
-- An exception in G05 must not hide the independent transition failure.
UPDATE public.lf_qualification_receipts SET invalidated_at=NULL;
ALTER FUNCTION plataforma.nucleo_evaluacion_historica_v1(text,integer,text,jsonb,jsonb) RENAME TO p4_evaluate;
CREATE FUNCTION plataforma.nucleo_evaluacion_historica_v1(text,integer,text,jsonb,jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE AS $$
BEGIN
 IF $1='P4_SHAPE' THEN RAISE EXCEPTION 'fixture fault'; END IF;
 RETURN plataforma.p4_evaluate($1,$2,$3,$4,$5);
END $$;
WITH fault AS MATERIALIZED (SELECT private.p4_call('guarded','{}')#>'{live_validation,validation_report}' AS r)
SELECT data||jsonb_build_object('isolation',r->>'failure_count'='2' AND
 (SELECT count(DISTINCT f->>'code')=2 FROM jsonb_array_elements(r->'failures') f
 WHERE f->>'code' IN ('TESTING_OBLIGATIONS_LIVE_ERROR','TESTING_OBLIGATIONS_LIVE_TRANSITION')))
 FROM results,fault;
