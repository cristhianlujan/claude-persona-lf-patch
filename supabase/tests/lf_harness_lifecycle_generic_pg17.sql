-- Disposable PG17 proof for the generic lifecycle (Macrolote 1). Minimal LF fixture + the Núcleo evaluator functions
-- copied from production; the migration under test is applied exactly as committed (-v migration=<path>).
\set ON_ERROR_STOP 1
SET client_min_messages=warning;
DO $r$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END $r$;
CREATE SCHEMA private; CREATE SCHEMA plataforma;
CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY, operation_code text, target_type text, target_code text,
 target_repo text, target_path text, status text, started_at timestamptz DEFAULT now(), manifest jsonb DEFAULT '{}',
 updated_at timestamptz DEFAULT now(), lease_owner text, lease_expires_at timestamptz);
CREATE TABLE public.lf_operation_execution_steps(execution_id text, step_order int, step_id text, status text, evidence_ref text,
 evidence_payload jsonb, observed_at timestamptz DEFAULT now(), PRIMARY KEY(execution_id,step_order));
CREATE TABLE public.lf_operation_steps(operation_code text, step_order int, step_id text, required boolean, active boolean, execution_order int);
CREATE TABLE public.lf_operation_step_contracts(operation_code text, step_id text, step_order int, status text, pass_condition jsonb);
CREATE TABLE public.lf_operation_step_judge_bindings(operation_code text, step_id text, judge_code text, clean_result_value text, status text);
CREATE TABLE public.rev(op text PRIMARY KEY, sha text);
CREATE FUNCTION public.lf_operation_revision_sha256_v1(p text) RETURNS text LANGUAGE sql STABLE AS $$ SELECT sha FROM public.rev WHERE op=p $$;
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb $$;
-- Núcleo (structure and the three canonical functions, as in production).
CREATE TABLE plataforma.nucleo_nodos(codigo text PRIMARY KEY, padre text, nivel text);
CREATE TABLE plataforma.nucleo_reglas(codigo text PRIMARY KEY, clave text, estado text);
CREATE TABLE plataforma.nucleo_regla_versiones(regla text, version int, condicion jsonb, efecto text, hash text,
 publicada_desde timestamptz, vigente_hasta timestamptz, PRIMARY KEY(regla,version));
CREATE TABLE plataforma.nucleo_regla_pruebas(regla text, version int, n int, casuistica text, entrada jsonb, esperado jsonb);
CREATE TABLE plataforma.nucleo_aplicaciones(regla text, nodo text, modo text);
CREATE TABLE plataforma.nucleo_hechos(codigo text PRIMARY KEY, tabla_ref text, columna_ref text);
CREATE FUNCTION plataforma.nucleo_param_valor_v1(p text) RETURNS text LANGUAGE sql AS $$ SELECT NULL::text $$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_eval_v1(c jsonb, e jsonb) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog', 'plataforma' AS $function$
DECLARE a jsonb; b jsonb; v jsonb;
BEGIN
  IF c IS NULL OR jsonb_typeof(c) <> 'object' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NODO_INVALIDO: %', c; END IF;
  IF c ? 'lit' THEN RETURN c->'lit'; END IF;
  IF c ? 'hecho' THEN v := e->(c->>'hecho'); IF v IS NULL THEN RAISE EXCEPTION 'NUCLEO_EVAL_HECHO_SIN_VALOR: %', c->>'hecho'; END IF; RETURN v; END IF;
  IF c->>'op' = 'no' THEN RETURN to_jsonb(NOT (plataforma.nucleo_eval_v1(c->'izq', e))::text::boolean); END IF;
  a := plataforma.nucleo_eval_v1(c->'izq', e); b := plataforma.nucleo_eval_v1(c->'der', e);
  RETURN to_jsonb(CASE c->>'op' WHEN 'y' THEN a::text::boolean AND b::text::boolean WHEN 'o' THEN a::text::boolean OR b::text::boolean
    WHEN '=' THEN a = b WHEN '!=' THEN a <> b END);
END $function$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_hash_paquete_v1(p_regla text, p_version integer) RETURNS text LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'plataforma' AS $function$
  SELECT encode(sha256(convert_to(v.hash || '|' || COALESCE((SELECT string_agg(t.n || ':' || COALESCE(t.casuistica,'') || ':' || t.entrada::text || ':' || t.esperado::text, '|' ORDER BY t.n)
    FROM nucleo_regla_pruebas t WHERE t.regla = v.regla AND t.version = v.version), ''), 'UTF8')), 'hex')
  FROM nucleo_regla_versiones v WHERE v.regla = p_regla AND v.version = p_version $function$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_reglas_efectivas_v1(p_nodo text, p_fecha timestamp with time zone DEFAULT now())
 RETURNS TABLE(regla text, clave text, version integer, nodo_origen text, modo text, distancia integer, conflicto text) LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog', 'plataforma' AS $function$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM plataforma.nucleo_nodos WHERE codigo = p_nodo) THEN RAISE EXCEPTION 'NUCLEO_NODO_INEXISTENTE: %', p_nodo; END IF;
  RETURN QUERY
  WITH RECURSIVE anc(nodo, d) AS (SELECT p_nodo, 0 UNION ALL SELECT n.padre, anc.d + 1 FROM plataforma.nucleo_nodos n JOIN anc ON n.codigo = anc.nodo WHERE n.padre IS NOT NULL),
  cand AS (SELECT r.codigo AS regla, r.clave, v.version, a.nodo, a.modo, anc.d FROM plataforma.nucleo_aplicaciones a JOIN anc ON anc.nodo = a.nodo
      JOIN plataforma.nucleo_reglas r ON r.codigo = a.regla AND r.estado = 'VIGENTE'
      JOIN plataforma.nucleo_regla_versiones v ON v.regla = r.codigo AND v.publicada_desde <= p_fecha AND (v.vigente_hasta IS NULL OR v.vigente_hasta > p_fecha)
     WHERE a.modo <> 'SOLO_AQUI' OR anc.d = 0),
  fija AS (SELECT c.clave, max(c.d) AS d FROM cand c WHERE c.modo = 'FIJA' GROUP BY c.clave),
  elegido AS (SELECT c.clave, COALESCE(f.d, min(c.d)) AS d FROM cand c LEFT JOIN fija f ON f.clave = c.clave GROUP BY c.clave, f.d)
  SELECT c.regla, c.clave, c.version, c.nodo, c.modo, c.d, NULL::text FROM cand c JOIN elegido e ON e.clave = c.clave AND e.d = c.d
   WHERE NOT EXISTS (SELECT 1 FROM fija f WHERE f.clave = c.clave) OR c.modo = 'FIJA';
END $function$;
INSERT INTO plataforma.nucleo_nodos VALUES ('GLOBAL',NULL,'GLOBAL');
INSERT INTO plataforma.nucleo_hechos(codigo) VALUES ('costo_cero_acreditado'),('later_fact');
INSERT INTO plataforma.nucleo_reglas VALUES ('ZERO_COST_ONLY','ZERO_COST_ONLY','VIGENTE');
INSERT INTO plataforma.nucleo_regla_versiones VALUES ('ZERO_COST_ONLY',1,'{"op":"!=","izq":{"hecho":"costo_cero_acreditado"},"der":{"lit":true}}','BLOQUEAR','h1',now()-interval '1 day',NULL);
INSERT INTO plataforma.nucleo_aplicaciones VALUES ('ZERO_COST_ONLY','GLOBAL','FIJA');
-- Operation fixture: a generic operation with three steps (no pilot, no predecessor, no candidate).
INSERT INTO public.rev VALUES ('OP_GENERICA','a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1'),
 ('ACTUALIZACION_DB_LF','b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2b2');
INSERT INTO public.lf_operation_steps VALUES ('OP_GENERICA',0,'init_execution',true,true,0),('OP_GENERICA',1,'design',true,true,1),('OP_GENERICA',2,'build',true,true,2);
INSERT INTO public.lf_operation_step_contracts VALUES ('OP_GENERICA','init_execution',0,'ACTIVE','{}'),('OP_GENERICA','design',1,'ACTIVE','{"v":1}'),('OP_GENERICA','build',2,'ACTIVE','{"v":1}');
INSERT INTO public.lf_operation_step_judge_bindings VALUES ('OP_GENERICA','design','J','STEP_CLEAN_PASS','ACTIVE_ENFORCEMENT');
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) VALUES
 ('EXEC-TRAIN','ACTUALIZACION_DB_LF','MIGRATION',:'migration_code','cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_code'||'.sql','IN_PROGRESS',
  jsonb_build_object('producer','lf-migration-merge-train','pr','1','train_run_id','9')),
 ('EXEC-NEW','OP_GENERICA','PERFIL','PERFIL-NUEVO','r','profiles/nuevo','IN_PROGRESS','{"executor_mode":"CLAUDE_NATIVE"}'),
 ('EXEC-BLK','OP_GENERICA','PERFIL','PERFIL-B','r','profiles/b','IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}'),
 ('EXEC-LEASED','OP_GENERICA','PERFIL','PERFIL-L','r','profiles/l','IN_PROGRESS','{}');
UPDATE public.lf_operation_execution SET execution_id='EXEC-DB-TRAIN-PR1-'||left(:'migration_code',14)||'-R9' WHERE execution_id='EXEC-TRAIN';
UPDATE public.lf_operation_execution SET lease_owner='x',lease_expires_at=now()+interval '1 hour' WHERE execution_id='EXEC-LEASED';
INSERT INTO public.lf_operation_execution_steps VALUES ('EXEC-NEW',0,'init_execution','STEP_CLEAN_PASS','r','{}'),
 ('EXEC-BLK',0,'init_execution','STEP_CLEAN_PASS','r','{}'),('EXEC-BLK',1,'design','BLOCKED_STEP_NOT_CLEAN','r','{"blocking_code":"MISSING_SOURCE"}');

\i :migration

CREATE FUNCTION pg_temp.ok(c boolean, m text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF c IS NOT TRUE THEN RAISE EXCEPTION 'ASSERT_FAIL: %', m; END IF; END $$;
DO $t$
DECLARE r jsonb; t0 timestamptz; ms numeric;
BEGIN
 -- 1. Creation from scratch: not pinned yet, admission pins only what exists, then idempotent.
 r := public.lf_execution_continuation_decide_v1('EXEC-NEW'); PERFORM pg_temp.ok(r->>'decision'='ADMIT_REQUIRED','decide before admit');
 r := public.lf_execution_transition_check_v1('EXEC-NEW','E3','ENTER'); PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'LIFECYCLE_PIN_MISSING:OPERATION_REVISION','E3 before admit');
 r := public.lf_execution_admit_v1('EXEC-NEW'); PERFORM pg_temp.ok(r->>'outcome'='ADMITTED' AND jsonb_array_length(r->'pins')=4 AND (r->>'adopted')::boolean=false,'admit '||r::text);
 r := public.lf_execution_admit_v1('EXEC-NEW'); PERFORM pg_temp.ok(r->>'outcome'='ADMITTED' AND (r->>'idempotent')::boolean,'admit idempotent');
 PERFORM pg_temp.ok((SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id='EXEC-NEW')=4,'4 pins only');
 r := public.lf_execution_continuation_decide_v1('EXEC-NEW'); PERFORM pg_temp.ok(r->>'decision'='SAME_EXECUTION' AND r->>'code'='RESUMABLE','same execution');
 -- 2. Stage node not declared by the Núcleo: non-effect stage proceeds and says so; effect stage fails closed.
 r := public.lf_execution_transition_check_v1('EXEC-NEW','E3','PRODUCE'); PERFORM pg_temp.ok(r->>'decision'='ALLOW_NORMATIVE_NODE_UNDECLARED','E3 undeclared '||r::text);
 PERFORM pg_temp.ok(r->>'receipt_sha256' ~ '^[0-9a-f]{64}$','receipt');
 r := public.lf_execution_transition_check_v1('EXEC-NEW','E9','ENTER');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'LIFECYCLE_STAGE_NODE_UNDECLARED' AND r->'codes' ? 'LIFECYCLE_PIN_MISSING:CANDIDATE','E9 closed '||r::text);
 -- 3. Núcleo declares stage nodes: PDP decides; missing fact = UNDETERMINED (allowed while building), violation blocks.
 INSERT INTO plataforma.nucleo_nodos VALUES ('ETAPA.DISENO','GLOBAL','ETAPA'),('ETAPA.FORMALIZACION','GLOBAL','ETAPA');
 r := public.lf_execution_transition_check_v1('EXEC-NEW','E3','PRODUCE'); PERFORM pg_temp.ok(r->>'decision'='ALLOW_WITH_UNDETERMINED' AND r#>>'{normative,undetermined,0,hecho}'='costo_cero_acreditado','E3 undetermined '||r::text);
 r := public.lf_execution_transition_check_v1('EXEC-NEW','E3','PRODUCE','{"costo_cero_acreditado":false}'); PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'LIFECYCLE_NORMATIVE_VIOLATION','E3 violation');
 r := public.lf_execution_transition_check_v1('EXEC-NEW','E3','PRODUCE','{"costo_cero_acreditado":true,"not_registered":1}'); PERFORM pg_temp.ok(r->>'decision'='ALLOW' AND (r#>>'{normative,satisfied}')::int=1,'E3 allow');
 r := public.lf_execution_step_transition_check_v1('EXEC-NEW','design','PRODUCE','{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'stage'='E4' AND r->>'step_id'='design' AND r->>'decision'='ALLOW_NORMATIVE_NODE_UNDECLARED','step default stage '||r::text);
 -- 4. Pin-on-produce: receipts bind to the current candidate; repeat is a no-op; pins are append-only.
 r := public.lf_execution_pin_produce_v1('EXEC-NEW','CANDIDATE','tree',repeat('c',64),'E4'); PERFORM pg_temp.ok(r->>'outcome'='PINNED','candidate');
 r := public.lf_execution_pin_produce_v1('EXEC-NEW','CANDIDATE','tree',repeat('c',64),'E4'); PERFORM pg_temp.ok((r->>'idempotent')::boolean,'candidate idempotent');
 r := public.lf_execution_pin_produce_v1('EXEC-NEW','VALIDATION_RECEIPT','c6',repeat('d',64),'E5',jsonb_build_object('candidate_sha256',repeat('9',64)));
 PERFORM pg_temp.ok(r->>'code'='RECEIPT_CANDIDATE_MISMATCH','receipt mismatch');
 PERFORM public.lf_execution_pin_produce_v1('EXEC-NEW','VALIDATION_RECEIPT','c6',repeat('d',64),'E5',jsonb_build_object('candidate_sha256',repeat('c',64)));
 PERFORM public.lf_execution_pin_produce_v1('EXEC-NEW','EVALUATION_RECEIPT','judge',repeat('e',64),'E6',jsonb_build_object('candidate_sha256',repeat('c',64)));
 r := public.lf_execution_pin_produce_v1('EXEC-NEW','OPERATION_REVISION','x',repeat('f',64),'E4'); PERFORM pg_temp.ok(r->>'code'='PIN_KIND_NOT_PRODUCIBLE','admission pins not producible');
 r := public.lf_execution_pin_produce_v1('EXEC-NEW','RULE_PACKAGE','GLOBAL',repeat('f',64),'E7'); PERFORM pg_temp.ok(r->>'code'='RULE_PACKAGE_REPIN_NOT_CURRENT','repin only to current');
 BEGIN UPDATE private.lf_execution_pins_v1 SET pin_key='z' WHERE execution_id='EXEC-NEW'; RAISE EXCEPTION 'NO_APPEND_ONLY';
 EXCEPTION WHEN OTHERS THEN PERFORM pg_temp.ok(SQLERRM='LF_EXECUTION_PIN_APPEND_ONLY','append only '||SQLERRM); END;
 -- 5. Build with the pinned package, formalize with the current one: a rule published after the pin.
 INSERT INTO plataforma.nucleo_reglas VALUES ('LATER_RULE','LATER_RULE','VIGENTE');
 INSERT INTO plataforma.nucleo_regla_versiones VALUES ('LATER_RULE',1,'{"op":"!=","izq":{"hecho":"later_fact"},"der":{"lit":true}}','BLOQUEAR','h2',clock_timestamp(),NULL);
 INSERT INTO plataforma.nucleo_aplicaciones VALUES ('LATER_RULE','GLOBAL','FIJA');
 r := public.lf_execution_transition_check_v1('EXEC-NEW','E3','PRODUCE','{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'decision'='ALLOW' AND (r#>>'{normative,package_drift}')::boolean,'pinned ignores later rule '||r::text);
 r := public.lf_execution_transition_check_v1('EXEC-NEW','E9','ENTER','{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'LIFECYCLE_NORMATIVE_UNDETERMINED_AT_EFFECT' AND NOT (r->'codes' ? 'LIFECYCLE_PIN_MISSING:CANDIDATE'),'current applies later rule '||r::text);
 r := public.lf_execution_transition_check_v1('EXEC-NEW','E9','ENTER','{"costo_cero_acreditado":true,"later_fact":true}');
 PERFORM pg_temp.ok(r->>'decision'='ALLOW','E9 allow '||r::text);
 -- 6. Same execution vs successor: drift on a done step continues; drift on a pending step or effect scope needs a successor.
 INSERT INTO public.lf_operation_execution_steps VALUES ('EXEC-NEW',1,'design','STEP_CLEAN_PASS','r','{}');
 UPDATE public.rev SET sha=repeat('9',64) WHERE op='OP_GENERICA';
 UPDATE public.lf_operation_step_contracts SET pass_condition='{"v":2}' WHERE step_id='design';
 r := public.lf_execution_continuation_decide_v1('EXEC-NEW'); PERFORM pg_temp.ok(r->>'decision'='SAME_EXECUTION' AND r->>'code'='OPERATION_REVISION_COMPATIBLE_DRIFT','compatible drift '||r::text);
 UPDATE public.lf_operation_step_contracts SET pass_condition='{"v":2}' WHERE step_id='build';
 r := public.lf_execution_continuation_decide_v1('EXEC-NEW'); PERFORM pg_temp.ok(r->>'decision'='SUCCESSOR_REQUIRED' AND r->'changed_pending_steps' ? 'build','incompatible '||r::text);
 r := public.lf_execution_transition_check_v1('EXEC-NEW','E4','PRODUCE'); PERFORM pg_temp.ok(r->'codes' ? 'LIFECYCLE_OPERATION_REVISION_INCOMPATIBLE','check carries successor');
 UPDATE public.lf_operation_step_contracts SET pass_condition='{"v":1}' WHERE step_id='build';
 UPDATE public.lf_operation_execution SET target_path='profiles/otro' WHERE execution_id='EXEC-NEW';
 r := public.lf_execution_continuation_decide_v1('EXEC-NEW'); PERFORM pg_temp.ok(r->>'code'='EFFECT_SCOPE_CHANGED','effect scope');
 UPDATE public.lf_operation_execution SET target_path='profiles/nuevo' WHERE execution_id='EXEC-NEW';
 -- 7. Sweep + dispatcher: classification, no duplicates, claim, cursor move supersedes.
 r := public.lf_harness_continuity_sweep_v1(50);
 PERFORM pg_temp.ok((r#>>'{counts,LEASE_LIVE}')::int=1 AND (r#>>'{counts,BLOCKED_ACCREDITED}')::int=1 AND (r#>>'{counts,RESUME_SAME_EXECUTION}')::int>=1,'sweep '||(r->'counts')::text);
 PERFORM pg_temp.ok(EXISTS(SELECT 1 FROM jsonb_array_elements(r->'items') i WHERE i->>'execution_id'='EXEC-BLK' AND i->>'blocking_code'='MISSING_SOURCE'),'accredited code');
 r := public.lf_harness_dispatch_enqueue_v1(50); PERFORM pg_temp.ok((r->>'enqueued')::int>=1,'enqueue');
 r := public.lf_harness_dispatch_enqueue_v1(50); PERFORM pg_temp.ok((r->>'enqueued')::int=0,'no duplicate');
 r := public.lf_harness_dispatch_claim_v1('CLAUDE_NATIVE','claude:test'); PERFORM pg_temp.ok(r->>'outcome'='CLAIMED' AND r->>'execution_id'='EXEC-NEW' AND r->>'cursor_step'='build','claim '||r::text);
 r := public.lf_harness_dispatch_claim_v1('CLAUDE_NATIVE','claude:test'); PERFORM pg_temp.ok(r->>'outcome'='EMPTY','single claim');
 INSERT INTO public.lf_operation_execution_steps VALUES ('EXEC-NEW',2,'build','STEP_CLEAN_PASS','r','{}');
 r := public.lf_harness_dispatch_enqueue_v1(50);
 PERFORM pg_temp.ok((SELECT status FROM private.lf_harness_dispatch_v1 WHERE execution_id='EXEC-NEW' ORDER BY dispatch_id LIMIT 1)='SUPERSEDED','cursor moved supersedes');
 -- 8. Grants and genericity.
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_execution_admit_v1(text,jsonb)','EXECUTE') AND has_function_privilege('service_role','public.lf_execution_admit_v1(text,jsonb)','EXECUTE'),'grants');
 PERFORM pg_temp.ok(NOT EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE (p.proname LIKE 'lf_execution_%' OR p.proname LIKE 'lf_harness_dispatch%' OR p.proname='lf_harness_continuity_sweep_v1')
   AND pg_get_functiondef(p.oid) ~ '(EXEC-[A-Z]|5082|PROCESS-ARCHITECT|PR[0-9]{3,})'),'no pilot literals');
 -- Cost of one transition check (the mechanism's own overhead).
 t0 := clock_timestamp(); FOR i IN 1..200 LOOP PERFORM public.lf_execution_transition_check_v1('EXEC-NEW','E3','PRODUCE','{"costo_cero_acreditado":true}'); END LOOP;
 ms := round(extract(epoch FROM clock_timestamp()-t0)*1000/200,3);
 RAISE WARNING 'LIFECYCLE_OVERHEAD transition_check_ms_avg=%', ms;
END $t$;
\echo LF_HARNESS_LIFECYCLE_GENERIC_PG17_PASS

-- Optional additive migration proof. No target inventory is necessary to reserve/admit
-- a future asset; only the registered governing operation and execution scope are pinned.
\if :{?admission_delta}
\i :admission_delta
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) VALUES
 ('EXEC-NEW-CAP','OP_GENERICA','CAPABILITY','PROVISIONAL-A',NULL,NULL,'IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}'),
 ('EXEC-NEW-SKILL','OP_GENERICA','SKILL','PROVISIONAL-B',NULL,NULL,'IN_PROGRESS','{"executor_mode":"CLAUDE_NATIVE"}'),
 ('EXEC-OLD-UNPINNED','OP_GENERICA','CAPABILITY','PROVISIONAL-C',NULL,NULL,'IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}'),
 ('EXEC-UNDECLARED-OP','OP_NOT_REGISTERED','OTHER','PROVISIONAL-D',NULL,NULL,'IN_PROGRESS','{"executor_mode":"GPT_NATIVE"}');
INSERT INTO public.lf_operation_execution_steps VALUES
 ('EXEC-OLD-UNPINNED',0,'init_execution','STEP_CLEAN_PASS','fixture:init','{}'),
 ('EXEC-OLD-UNPINNED',1,'design','STEP_CLEAN_PASS','fixture:prior','{}');
DO $progressive$
DECLARE r jsonb; id text; first_pins jsonb;
BEGIN
 FOREACH id IN ARRAY ARRAY['EXEC-NEW-CAP','EXEC-NEW-SKILL'] LOOP
  r:=public.lf_execution_admit_v1(id);
  PERFORM pg_temp.ok(r->>'outcome'='ADMITTED' AND r->'adopted'='false'::jsonb AND jsonb_array_length(r->'pins')=4,'from zero '||id||' '||r::text);
  first_pins:=r->'pins';
  PERFORM pg_temp.ok(NOT EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id=id AND pin_kind IN ('CANDIDATE','ARTIFACT','PUBLICATION','ACTIVATION')),'no invented component identity');
  r:=public.lf_execution_admit_v1(id);
  PERFORM pg_temp.ok(r->'idempotent'='true'::jsonb AND (SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=id)=4,'same execution retry');
  PERFORM pg_temp.ok(public.lf_execution_continuation_decide_v1(id)->>'decision'='SAME_EXECUTION','resume own execution');
 END LOOP;
 -- Incomplete structure is not an authorization to change the reserved target.
 UPDATE public.lf_operation_execution SET target_path='new/path' WHERE execution_id='EXEC-NEW-CAP';
 PERFORM pg_temp.ok(public.lf_execution_continuation_decide_v1('EXEC-NEW-CAP')->>'code'='EFFECT_SCOPE_CHANGED','scope drift stays protected');
 r:=public.lf_execution_admit_v1('EXEC-OLD-UNPINNED');
 PERFORM pg_temp.ok(r->>'code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED' AND NOT EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id='EXEC-OLD-UNPINNED'),'no retrospective attribution '||r::text);
 r:=public.lf_execution_admit_v1('EXEC-UNDECLARED-OP');
 PERFORM pg_temp.ok(r->>'code'='OPERATION_REVISION_UNRESOLVED' AND NOT EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id='EXEC-UNDECLARED-OP'),'unknown governing operation blocked '||r::text);
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_execution_admit_v1(text,jsonb)','EXECUTE') AND has_function_privilege('service_role','public.lf_execution_admit_v1(text,jsonb)','EXECUTE'),'unchanged ACL');
END $progressive$;
\echo LF_HARNESS_PROGRESSIVE_ADMISSION_PG17_PASS
\endif

\if :{?historical_delta}
\i :historical_delta
DO $historical$
DECLARE r jsonb;
BEGIN
 r:=public.lf_execution_continuation_decide_v1('EXEC-OLD-UNPINNED');
 PERFORM pg_temp.ok(r->>'decision'='NOT_CONTINUABLE' AND r->>'code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED','progressed unpinned cannot dispatch');
 r:=public.lf_harness_continuity_sweep_v1(100);
 PERFORM pg_temp.ok(EXISTS(SELECT 1 FROM jsonb_array_elements(r->'items') i WHERE i->>'execution_id'='EXEC-OLD-UNPINNED' AND i->>'classification'='HISTORICAL_EVIDENCE_REQUIRED' AND i->'admitted'='false'::jsonb AND i->>'blocking_code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED'),'sweep reflects evidence ceiling');
 INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
 VALUES ('EXEC-OLD-UNPINNED','OP_GENERICA','build','HISTORICAL_TEST','RESUME_SAME_EXECUTION');
 r:=public.lf_harness_dispatch_claim_v1('HISTORICAL_TEST','fixture:owner');
 PERFORM pg_temp.ok(r->>'outcome'='BLOCKED' AND r->>'code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED','stale queue blocked at claim');
 PERFORM pg_temp.ok(EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id='EXEC-OLD-UNPINNED' AND status='SUPERSEDED'),'stale queue superseded');
 PERFORM public.lf_harness_dispatch_enqueue_v1(100);
 PERFORM pg_temp.ok(NOT EXISTS(SELECT 1 FROM private.lf_harness_dispatch_v1 WHERE execution_id='EXEC-OLD-UNPINNED' AND status IN ('QUEUED','CLAIMED')),'no requeue');
 PERFORM pg_temp.ok(NOT EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 WHERE execution_id='EXEC-OLD-UNPINNED'),'no invented historical pins');
 PERFORM pg_temp.ok(public.lf_execution_continuation_decide_v1('EXEC-NEW-SKILL')->>'decision'='SAME_EXECUTION','existing admitted execution unaffected');
 PERFORM pg_temp.ok(public.lf_execution_continuation_decide_v1('EXEC-UNDECLARED-OP')->>'decision'='ADMIT_REQUIRED','fresh reservation still eligible for admission check');
END $historical$;
-- Test double for the existing earlier-pin reader only; the new guard is not an authority.
CREATE FUNCTION public.lf_creator_pinned_revision_read_v1(p_execution_id text) RETURNS text LANGUAGE sql STABLE AS $$ SELECT CASE WHEN p_execution_id='EXEC-OLD-UNPINNED' THEN repeat('9',64) END $$;
DO $legacy$
BEGIN
 PERFORM pg_temp.ok(public.lf_execution_continuation_decide_v1('EXEC-OLD-UNPINNED')->>'decision'='ADMIT_REQUIRED','qualified earlier-pin adapter still delegates to existing admission');
END $legacy$;
DROP FUNCTION public.lf_creator_pinned_revision_read_v1(text);
\echo LF_HARNESS_HISTORICAL_DISPATCH_PG17_PASS
\endif
