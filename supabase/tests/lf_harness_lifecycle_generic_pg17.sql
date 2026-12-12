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

\if :{?native_admission_delta}
-- The production wrapper is reproduced byte-for-byte; the existing generic
-- admission and pins are real. Stub only earlier Router/reserve and router-step writer.
CREATE FUNCTION public.lf_router_profile_execution_handoff_validate_v1(p_handoff jsonb,p_literal_request text,p_profile_code text) RETURNS jsonb LANGUAGE sql AS $$ SELECT jsonb_build_object('valid',true,'governed_repair_write_allowed',coalesce((p_handoff->>'fixture_repair')::boolean,false),'promotion_allowed',false) $$;
CREATE FUNCTION public.lf_profile_execution_executor_admission_v1(text,text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"admitted":true}'::jsonb $$;
CREATE FUNCTION public.lf_profile_execution_begin_v1(p_execution_id text,p_idempotency_key text,p_request_sha256 text,p_actor_execution_id text,p_profile_code text,p_target_repo text,p_target_path text,p_manifest jsonb) RETURNS jsonb LANGUAGE plpgsql AS $stub$
BEGIN
 IF EXISTS(SELECT FROM public.lf_operation_execution WHERE execution_id=p_execution_id) THEN RETURN jsonb_build_object('result','REPLAY_EXISTING_EXECUTION','execution_id',p_execution_id,'init_materialized',true); END IF;
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) VALUES(p_execution_id,'OP_GENERICA','PERFIL',p_profile_code,p_target_repo,p_target_path,'IN_PROGRESS',p_manifest);
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload) VALUES(p_execution_id,0,'init_execution','STEP_CLEAN_PASS','supabase://public/lf_operation_execution/'||p_execution_id,'{"recorded_by_rpc":"lf_profile_execution_begin_v1","execution_id_created":true}');
 RETURN jsonb_build_object('result','RESERVED_NEW_EXECUTION','execution_id',p_execution_id,'init_materialized',true);
END $stub$;
CREATE FUNCTION public.lf_record_profile_execution_step_v1(p_execution_id text,p_step_id text,p_ref text,p_payload jsonb,p_actor text) RETURNS jsonb LANGUAGE plpgsql AS $stub$
BEGIN
 IF p_payload->>'governed_repair_write'='false' AND (SELECT manifest->>'profile_native_execution_identity' FROM public.lf_operation_execution WHERE execution_id=p_execution_id)='GITHUB_OIDC_RUN_ID_V1'
  AND (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL THEN RAISE EXCEPTION 'FIXTURE_ROUTER_BEFORE_PIN'; END IF;
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload) VALUES(p_execution_id,1,p_step_id,'STEP_CLEAN_PASS',p_ref,p_payload);
 RETURN '{"status":"STEP_CLEAN_PASS"}'::jsonb;
END $stub$;
CREATE OR REPLACE FUNCTION public.lf_profile_execution_begin_from_handoff_v1(p_handoff jsonb, p_executor_mode text, p_execution_id text, p_idempotency_key text, p_actor_execution_id text, p_target_repo text, p_target_path text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_valid jsonb;
  v_admission jsonb;
  v_begin jsonb;
  v_step jsonb;
  v_profile text:=p_handoff->>'profile_code';
  v_literal text:=p_handoff->>'literal_request';
  v_mode text:=upper(nullif(btrim(coalesce(p_executor_mode,'')),'')); 
  v_provider text;
  v_existing text;
  v_repair_write boolean:=false;
  v_prev jsonb;
  v_src text:=nullif(p_handoff#>>'{scope,source_execution_id}','');
BEGIN
  v_valid:=public.lf_router_profile_execution_handoff_validate_v1(
    p_handoff,v_literal,v_profile
  );

  IF coalesce((v_valid->>'valid')::boolean,false) IS NOT TRUE THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_EXECUTION_HANDOFF_INVALID',
      'handoff_validation',v_valid
    );
  END IF;

  v_admission:=public.lf_profile_execution_executor_admission_v1(
    v_profile,v_mode
  );

  IF coalesce((v_admission->>'admitted')::boolean,false) IS NOT TRUE THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_EXECUTOR_NOT_ADMITTED',
      'executor_admission',v_admission
    );
  END IF;

  v_repair_write:=coalesce(
    (v_valid->>'governed_repair_write_allowed')::boolean,
    false
  );

  v_provider:=case v_mode
    when 'GPT_NATIVE' then 'OPENAI_CHATGPT_NATIVE'
    when 'CLAUDE_NATIVE' then 'ANTHROPIC_CLAUDE_NATIVE'
    else null
  end;

  IF v_src IS NOT NULL THEN SELECT jsonb_build_array(jsonb_build_object('execution_id',v_src,'output_ref',s.evidence_ref,'deliverable_sha256',s.evidence_payload->>'raw_output_sha256','summary',left(coalesce(s.evidence_payload#>>'{profile_output,summary}',s.evidence_payload->>'step_result',''),500))) INTO v_prev FROM public.lf_operation_execution_steps s WHERE s.execution_id=v_src AND s.step_id='execute_profile' AND s.status='STEP_PASS_WITH_EVIDENCE' AND s.evidence_ref IS NOT NULL ORDER BY s.observed_at DESC LIMIT 1; IF v_prev IS NULL THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_PREVIOUS_OUTPUTS_MISSING','source_execution_id',v_src); END IF; END IF; v_begin:=public.lf_profile_execution_begin_v1(
    p_execution_id,
    p_idempotency_key,
    p_handoff->>'request_sha256',
    p_actor_execution_id,
    v_profile,
    p_target_repo,
    p_target_path,
    coalesce(p_manifest,'{}'::jsonb)
      ||jsonb_build_object(
        'executor_mode',v_mode,
        'executor_provider',v_provider,
        'router_profile_handoff',p_handoff,
        'router_authority_receipt',
          p_handoff->'router_authorization_receipt',
        'repair_execution_authority',
          p_handoff->'repair_execution_authority',
        'input_sha256','sha256:'||(p_handoff->>'request_sha256'),
        'read_only',not v_repair_write,
        'no_write',not v_repair_write,
        'governed_repair_write',v_repair_write,
        'readback_required',v_repair_write,
        'rollback_required',v_repair_write,
        'previous_outputs',coalesce(v_prev,'[]'::jsonb),'no_promotion',false,
        'promotion_allowed',coalesce((v_valid->>'promotion_allowed')::boolean,false),
        'automatic_impact',false
      )
  );

  SELECT status INTO v_existing
  FROM public.lf_operation_execution_steps
  WHERE execution_id=p_execution_id
    AND step_id='router';

  IF v_existing IS NULL THEN
    v_step:=public.lf_record_profile_execution_step_v1(
      p_execution_id,
      'router',
      'router-authorization://'
        ||(p_handoff#>>'{router_authorization_receipt,fingerprint_sha256}'),
      jsonb_build_object(
        'router_read','AUTHORIZED_HANDOFF_RECEIPT_VALIDATED',
        'action','PROFILE_EXECUTION',
        'router_authorization_receipt',
          p_handoff->'router_authorization_receipt',
        'repair_execution_authority',
          p_handoff->'repair_execution_authority',
        'governed_repair_write',v_repair_write,
        'semantic_request',p_handoff->'semantic_request',
        'semantic_result',p_handoff->'semantic_result',
        'handoff_fingerprint_sha256',
          p_handoff->>'fingerprint_sha256',
        'channel',p_handoff->>'channel',
        'business',p_handoff->>'business',
        'reentered_router',false
      ),
      p_actor_execution_id
    );
  ELSE
    v_step:=jsonb_build_object(
      'outcome','STEP_ALREADY_PRESENT',
      'status',v_existing
    );
  END IF;

  RETURN v_begin||jsonb_build_object(
    'status','READY',
    'router_handoff_validated',true,
    'router_authorization_carried_forward',true,
    'governed_repair_write',v_repair_write,
    'promotion_allowed',coalesce((v_valid->>'promotion_allowed')::boolean,false),
    'repair_execution_authority',
      p_handoff->'repair_execution_authority',
    'router_step',v_step,
    'next_step','profile_resolve',
    'reentered_router',false
  );
END
$function$;

REVOKE ALL ON FUNCTION public.lf_profile_execution_begin_from_handoff_v1(jsonb,text,text,text,text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_execution_begin_from_handoff_v1(jsonb,text,text,text,text,text,text,jsonb) TO service_role;
\i :native_admission_delta
\if :{?native_init_ref_delta}
-- Reproduce the real mismatch before the fix: the init fixture must model the
-- actual producer reference, independently of the consumer predicate.
DO $producer$
DECLARE f regprocedure:='public.lf_profile_execution_begin_v1(text,text,text,text,text,text,text,jsonb)'::regprocedure; b text;
BEGIN
 b:=pg_get_functiondef(f);
 IF position('supabase://public/lf_operation_execution/' IN b)=0 THEN RAISE EXCEPTION 'FIXTURE_PRODUCER_PREIMAGE_DRIFT'; END IF;
 EXECUTE replace(b,'supabase://public/lf_operation_execution/','supabase://public.lf_operation_execution/');
END $producer$;
DO $repro$
DECLARE h jsonb; caller jsonb; digest text; id text; key text;
BEGIN
 h:=jsonb_build_object('profile_code','FIXTURE-GPT_NATIVE','literal_request','fixture','request_sha256',repeat('a',64),'router_authorization_receipt',jsonb_build_object('fingerprint_sha256',repeat('f',64)));
 caller:=jsonb_build_object('profile_native_execution_identity','GITHUB_OIDC_RUN_ID_V1','profile_native_workflow_run_id','10001','caller_run_id','10001','governed_caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','caller_repository','fixture/repo','caller_workflow_ref','fixture/repo/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main','caller_workflow_sha',repeat('b',40));
 digest:=encode(sha256(convert_to('["LF_PROFILE_NATIVE_WORKFLOW_RUN_ID_V1","fixture/repo","10001","FIXTURE-GPT_NATIVE","'||repeat('a',64)||'"]','UTF8')),'hex');
 id:='EXEC-PROFILE-GATE2-'||upper(left(digest,24));key:='router-profile-gate2-run-v1:'||digest;
 BEGIN
  PERFORM public.lf_profile_execution_begin_from_handoff_v1(h,'GPT_NATIVE',id,key,id,'fixture/repo','profiles/fixture',caller);
  RAISE EXCEPTION 'EXPECTED_REJECTION';
 EXCEPTION WHEN OTHERS THEN PERFORM pg_temp.ok(SQLERRM='NATIVE_FRESH_ADMISSION_IDENTITY_UNATTESTED','reproduce canonical producer mismatch '||SQLERRM); END;
 PERFORM pg_temp.ok(NOT EXISTS(SELECT FROM public.lf_operation_execution WHERE execution_id=id),'rollback mismatch');
END $repro$;
\i :native_init_ref_delta
\echo LF_HARNESS_NATIVE_INIT_REFERENCE_REPRODUCED_AND_FIXED
\endif
DO $native$
DECLARE mode text; n int:=0; run text; h jsonb; caller jsonb; digest text; id text; key text; r jsonb; repo text:='fixture/repo'; profile text; req text:=repeat('a',64);
BEGIN
 FOREACH mode IN ARRAY ARRAY['GPT_NATIVE','CLAUDE_NATIVE'] LOOP
  n:=n+1; run:=(10000+n)::text; profile:='FIXTURE-'||mode;
  h:=jsonb_build_object('profile_code',profile,'literal_request','fixture','request_sha256',req,'router_authorization_receipt',jsonb_build_object('fingerprint_sha256',repeat('f',64)));
  caller:=jsonb_build_object('profile_native_execution_identity','GITHUB_OIDC_RUN_ID_V1','profile_native_workflow_run_id',run,'caller_run_id',run,
   'governed_caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1','caller_repository',repo,
   'caller_workflow_ref',repo||'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main','caller_workflow_sha',repeat('b',40));
  digest:=encode(sha256(convert_to('["LF_PROFILE_NATIVE_WORKFLOW_RUN_ID_V1","'||repo||'","'||run||'","'||profile||'","'||req||'"]','UTF8')),'hex');
  id:='EXEC-PROFILE-GATE2-'||upper(left(digest,24));key:='router-profile-gate2-run-v1:'||digest;
  r:=public.lf_profile_execution_begin_from_handoff_v1(h,mode,id,key,id,repo,'profiles/fixture',caller);
  PERFORM pg_temp.ok(r#>>'{harness_structural_admission,status}'='PINNED' AND r#>'{harness_structural_admission,effect_authority}'='false'::jsonb AND r#>'{harness_structural_admission,normative_authority_verified}'='false'::jsonb,'fresh native pin before router');
  PERFORM pg_temp.ok((SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=id)=4,'four exact pins');
  r:=public.lf_profile_execution_begin_from_handoff_v1(h,mode,id,key,id,repo,'profiles/fixture',caller);
  PERFORM pg_temp.ok(r->>'result'='REPLAY_EXISTING_EXECUTION' AND (SELECT count(*) FROM private.lf_execution_pins_v1 WHERE execution_id=id)=4,'replay does not repin');
 END LOOP;
 BEGIN
  PERFORM public.lf_profile_execution_begin_from_handoff_v1(h,'GPT_NATIVE','FORGED','wrong','FORGED',repo,'profiles/fixture',caller);
  RAISE EXCEPTION 'EXPECTED_REJECTION';
 EXCEPTION WHEN OTHERS THEN PERFORM pg_temp.ok(SQLERRM='NATIVE_FRESH_ADMISSION_RUN_BINDING_INVALID','reject forged run binding: '||SQLERRM); END;
 PERFORM pg_temp.ok(NOT EXISTS(SELECT FROM public.lf_operation_execution WHERE execution_id='FORGED'),'rollback forged reservation');
 r:=public.lf_profile_execution_begin_from_handoff_v1(h,'GPT_NATIVE','LEGACY-FIXTURE','legacy','LEGACY-FIXTURE',repo,'profiles/fixture','{}');
 PERFORM pg_temp.ok(r->>'status'='READY' AND NOT EXISTS(SELECT FROM private.lf_execution_pins_v1 WHERE execution_id='LEGACY-FIXTURE'),'legacy path unchanged');
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_profile_execution_begin_from_handoff_v1(jsonb,text,text,text,text,text,text,jsonb)','EXECUTE'),'ACL unchanged');
END $native$;
\echo LF_HARNESS_NATIVE_FRESH_ADMISSION_PG17_PASS
\endif


\if :{?cursor_reproduction}
-- D06/D08: negative qualification of the exact deployed step/structural
-- check and cursor, using isolated operation/rule data. Do not imply an
-- end-to-end effect bypass: the downstream recorder may reject the step.
BEGIN;
SET LOCAL client_min_messages=notice;
CREATE OR REPLACE FUNCTION public.lf_execution_facts_v1(p_execution_id text,p_stage text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE AS $fixture$ SELECT '{"resolved":{},"fixture_only":true}'::jsonb $fixture$;
CREATE OR REPLACE FUNCTION private.lf_step_stage_v1(p_operation_code text, p_step_id text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT s.stage FROM private.lf_operation_step_stages_v1 s WHERE s.operation_code=p_operation_code AND s.step_id=p_step_id),
  CASE WHEN p_step_id='init_execution' THEN 'E1' ELSE 'E4' END) $function$;

CREATE OR REPLACE FUNCTION private.lf_execution_cursor_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 WITH e AS (SELECT * FROM public.lf_operation_execution WHERE execution_id=p_execution_id),
 req AS (SELECT s.step_id,s.step_order,s.execution_order FROM public.lf_operation_steps s,e
   WHERE s.operation_code=e.operation_code AND s.active AND s.required),
 pend AS (SELECT r.* FROM req r,e WHERE NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps x
   WHERE x.execution_id=e.execution_id AND x.step_id=r.step_id AND private.lf_step_is_clean_v1(e.operation_code,x.step_id,x.status)))
 SELECT jsonb_build_object('required',(SELECT count(*) FROM req),'pending',(SELECT count(*) FROM pend),
  'next_step',(SELECT p.step_id FROM pend p ORDER BY p.execution_order,p.step_order LIMIT 1),
  'pending_steps',(SELECT coalesce(jsonb_agg(p.step_id ORDER BY p.execution_order,p.step_order),'[]'::jsonb) FROM pend p)) $function$;

CREATE OR REPLACE FUNCTION public.lf_execution_transition_check_v1(p_execution_id text, p_stage text, p_event text, p_facts jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE; codes jsonb := '[]'::jsonb;
 k text; cont jsonb; pkg private.lf_execution_pins_v1; at timestamptz; facts jsonb; node_declared boolean; r record;
 cond jsonb; res jsonb; satisfied int := 0; violated jsonb := '[]'::jsonb; undet jsonb := '[]'::jsonb; err text;
 cur_pkg jsonb; normative jsonb; decision text; core jsonb; resolved jsonb;
BEGIN
 IF p_event IS NULL OR p_event NOT IN ('ADMIT','ENTER','PRODUCE','RESUME','RETRY','COMPLETE') THEN
  RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_CHECK_V1','decision','BLOCK','codes',jsonb_build_array('LIFECYCLE_EVENT_INVALID')); END IF;
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=p_stage;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_CHECK_V1','decision','BLOCK','codes',jsonb_build_array('LIFECYCLE_STAGE_INVALID')); END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_CHECK_V1','decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND')); END IF;
 IF p_facts IS NULL OR jsonb_typeof(p_facts)<>'object' OR octet_length(p_facts::text)>16000 THEN codes:=codes||'"LIFECYCLE_FACTS_INVALID"'; END IF;
 IF NOT (e.status=ANY(st.allowed_status)) THEN codes:=codes||to_jsonb('LIFECYCLE_STATUS_NOT_ALLOWED:'||e.status); END IF;
 -- Structural: E1 admits (pins are produced by the admission itself); other stages need their pins.
 IF p_stage<>'E1' THEN
  FOREACH k IN ARRAY st.required_pins LOOP
   IF (private.lf_execution_pin_current_v1(p_execution_id,k)).seq IS NULL THEN codes:=codes||to_jsonb('LIFECYCLE_PIN_MISSING:'||k); END IF;
  END LOOP;
  cont := public.lf_execution_continuation_decide_v1(p_execution_id);
  IF cont->>'decision' IN ('SUCCESSOR_REQUIRED','NOT_CONTINUABLE') THEN codes:=codes||to_jsonb('LIFECYCLE_'||(cont->>'code')); END IF;
 ELSIF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NOT NULL AND p_event='ADMIT' THEN
  cont := jsonb_build_object('decision','ALREADY_ADMITTED');
 END IF;
 -- Normative: build with the pinned package, publish/activate/retire with the current one.
 pkg := private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL');
 at := CASE WHEN st.normative_basis='PINNED' AND pkg.seq IS NOT NULL THEN (pkg.pin_payload->>'at')::timestamptz ELSE clock_timestamp() END;
 cur_pkg := private.lf_rule_package_v1(clock_timestamp());
 node_declared := EXISTS (SELECT 1 FROM plataforma.nucleo_nodos WHERE codigo=st.nucleo_nodo);
 -- Harness-owned facts are resolved from its own data and cannot be supplied by the caller; caller facts are
 -- restricted to the registered vocabulary. Unresolved Harness facts stay absent (UNDETERMINED).
 resolved := public.lf_execution_facts_v1(p_execution_id,p_stage);
 facts := (coalesce(CASE WHEN jsonb_typeof(p_facts)='object' THEN p_facts END,'{}'::jsonb)
  - ARRAY(SELECT jsonb_object_keys(coalesce(CASE WHEN jsonb_typeof(p_facts)='object' THEN p_facts END,'{}'::jsonb))
          EXCEPT SELECT codigo FROM plataforma.nucleo_hechos)
  - ARRAY(SELECT jsonb_object_keys(resolved->'resolved')))
  || jsonb_strip_nulls(resolved->'resolved');
 IF node_declared THEN
  FOR r IN SELECT x.regla,max(x.version) version FROM plataforma.nucleo_reglas_efectivas_v1(st.nucleo_nodo,at) x GROUP BY x.regla ORDER BY x.regla LOOP
   SELECT v.condicion INTO cond FROM plataforma.nucleo_regla_versiones v WHERE v.regla=r.regla AND v.version=r.version AND v.efecto='BLOQUEAR';
   CONTINUE WHEN cond IS NULL;
   BEGIN
    res := plataforma.nucleo_eval_v1(cond,facts);
    IF res='true'::jsonb THEN violated:=violated||jsonb_build_object('regla',r.regla,'version',r.version);
    ELSE satisfied:=satisfied+1; END IF;
   EXCEPTION WHEN OTHERS THEN
    err := split_part(SQLERRM,':',1);
    undet := undet||jsonb_build_object('regla',r.regla,'version',r.version,'code',err,
      'hecho',CASE WHEN err='NUCLEO_EVAL_HECHO_SIN_VALOR' THEN btrim(split_part(SQLERRM,':',2)) END);
   END;
  END LOOP;
 END IF;
 normative := jsonb_build_object('nodo',st.nucleo_nodo,'nodo_declared',node_declared,'basis',st.normative_basis,
  'package_hash',CASE WHEN st.normative_basis='PINNED' AND pkg.seq IS NOT NULL THEN pkg.pin_sha256 ELSE cur_pkg->>'hash' END,
  'package_drift',pkg.seq IS NOT NULL AND pkg.pin_sha256<>(cur_pkg->>'hash'),
  'satisfied',satisfied,'violated',violated,'undetermined',(SELECT coalesce(jsonb_agg(u),'[]'::jsonb) FROM (SELECT u FROM jsonb_array_elements(undet) u LIMIT 50) q),
  'undetermined_count',jsonb_array_length(undet),
  'harness_facts_resolved',(SELECT count(*) FROM jsonb_each(resolved->'resolved') x WHERE x.value<>'null'::jsonb));
 IF jsonb_array_length(violated)>0 THEN codes:=codes||'"LIFECYCLE_NORMATIVE_VIOLATION"'; END IF;
 IF st.effect_stage AND NOT node_declared THEN codes:=codes||'"LIFECYCLE_STAGE_NODE_UNDECLARED"'; END IF;
 IF st.effect_stage AND jsonb_array_length(undet)>0 THEN codes:=codes||'"LIFECYCLE_NORMATIVE_UNDETERMINED_AT_EFFECT"'; END IF;
 decision := CASE WHEN jsonb_array_length(codes)>0 THEN 'BLOCK'
  WHEN NOT node_declared THEN 'ALLOW_NORMATIVE_NODE_UNDECLARED'
  WHEN jsonb_array_length(undet)>0 THEN 'ALLOW_WITH_UNDETERMINED' ELSE 'ALLOW' END;
 core := jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_CHECK_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'stage',p_stage,'stage_code',st.code,'event',p_event,'decision',decision,'codes',codes,
  'continuity',cont,'normative',normative,'facts_sha256',private.lf_sha256_jsonb_v1(facts));
 RETURN core||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(core));
END $function$;

CREATE OR REPLACE FUNCTION public.lf_execution_step_transition_check_v1(p_execution_id text, p_step_id text, p_event text, p_facts jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT public.lf_execution_transition_check_v1(p_execution_id,private.lf_step_stage_v1(e.operation_code,p_step_id),p_event,p_facts)
  ||jsonb_build_object('step_id',p_step_id)
 FROM public.lf_operation_execution e WHERE e.execution_id=p_execution_id $function$;

DO $cursor_repro$
DECLARE r jsonb; next0 text; rev0 text; actual text; count0 bigint; t0 timestamptz:=clock_timestamp();
BEGIN
 IF current_database()<>'lf_harness_lifecycle_sandbox' THEN RAISE EXCEPTION 'UNSAFE_CURSOR_FIXTURE'; END IF;
 PERFORM pg_temp.ok((SELECT md5(prosrc) FROM pg_proc WHERE proname='lf_step_stage_v1')='410aee72194b84b3497a1118d0856884','exact live preimage lf_step_stage_v1');
 PERFORM pg_temp.ok((SELECT md5(prosrc) FROM pg_proc WHERE proname='lf_execution_cursor_v1')='345f56bbc4f766756975e93bea00925d','exact live preimage lf_execution_cursor_v1');
 PERFORM pg_temp.ok((SELECT md5(prosrc) FROM pg_proc WHERE proname='lf_execution_transition_check_v1')='2934baa11490b8cfff853899a2397da2','exact live preimage lf_execution_transition_check_v1');
 PERFORM pg_temp.ok((SELECT md5(prosrc) FROM pg_proc WHERE proname='lf_execution_step_transition_check_v1')='f97e747a1b7d4ed3aeb5240310e7fcf5','exact live preimage lf_execution_step_transition_check_v1');
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES('EXEC-CURSOR-FRESH','OP_GENERICA','OTHER','CURSOR-FIXTURE','r','cursor','IN_PROGRESS','{}');
 INSERT INTO public.lf_operation_execution_steps VALUES('EXEC-CURSOR-FRESH',0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 r:=public.lf_execution_admit_v1('EXEC-CURSOR-FRESH');
 PERFORM pg_temp.ok(r->>'outcome'='ADMITTED' AND r->>'adopted'='false','fresh real admission '||r::text);
 next0:=private.lf_execution_cursor_v1('EXEC-CURSOR-FRESH')->>'next_step';
 PERFORM pg_temp.ok(next0='design','mandatory first cursor');
 SELECT count(*) INTO count0 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-CURSOR-FRESH';
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','design','PRODUCE','{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'decision' IN ('ALLOW','ALLOW_NORMATIVE_NODE_UNDECLARED','ALLOW_WITH_UNDETERMINED'),'valid cursor '||r::text);
 RAISE NOTICE 'D06_BASELINE_CURSOR %',jsonb_build_object('requested','design','expected',next0,'decision',r->>'decision','receipt',r->>'receipt_sha256','fixture_only',true);
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','build','PRODUCE','{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'decision' IN ('ALLOW','ALLOW_NORMATIVE_NODE_UNDECLARED','ALLOW_WITH_UNDETERMINED'),'reproduce stage-only future step approval '||r::text);
 RAISE NOTICE 'D06_BASELINE_FUTURE_STEP %',jsonb_build_object('requested','build','expected',next0,'decision',r->>'decision','receipt',r->>'receipt_sha256','fixture_only',true);
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','unregistered-step','PRODUCE','{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'decision' IN ('ALLOW','ALLOW_NORMATIVE_NODE_UNDECLARED','ALLOW_WITH_UNDETERMINED'),'reproduce unknown step default stage approval '||r::text);
 RAISE NOTICE 'D06_BASELINE_UNKNOWN_STEP %',jsonb_build_object('requested','unregistered-step','expected',next0,'decision',r->>'decision','receipt',r->>'receipt_sha256','fixture_only',true);
 PERFORM pg_temp.ok((SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-CURSOR-FRESH')=count0 AND private.lf_execution_cursor_v1('EXEC-CURSOR-FRESH')->>'next_step'=next0,'read-only check does not record progress');
 RAISE NOTICE 'LF_HARNESS_D06_CURSOR_NEGATIVE_BASELINE_PG17_PASS cases=3 elapsed_ms=% fixture_only=true',round(extract(epoch FROM clock_timestamp()-t0)*1000,3);
END $cursor_repro$;

-- The baseline is preserved in a disposable database; apply the exact
-- release migration, not a separate candidate function body.
COMMIT;
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES('EXEC-DB-TRAIN-PR8-20261212044400-R9','ACTUALIZACION_DB_LF','MIGRATION','20261212044400_lf_harness_step_cursor_enforcement_v1',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261212044400_lf_harness_step_cursor_enforcement_v1.sql','IN_PROGRESS',
 '{"producer":"lf-migration-merge-train","pr":"8","train_run_id":"9"}');
\i supabase/migrations/20261212044400_lf_harness_step_cursor_enforcement_v1.sql
BEGIN;
SET LOCAL client_min_messages=notice;
DO $installed$
BEGIN
 PERFORM pg_temp.ok((SELECT prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') AND prosecdef FROM pg_proc
 WHERE oid='public.lf_execution_step_transition_check_v1(text,text,text,jsonb)'::regprocedure),'exact release migration installed');
 RAISE NOTICE 'LF_HARNESS_CURSOR_RELEASE_MIGRATION_EXACT_PASS fixture_authority=true live_writes=0';
END $installed$;
DO $cursor_fix$
DECLARE r jsonb; next0 text; hash0 text; n int:=0; count0 bigint; t0 timestamptz:=clock_timestamp();
BEGIN
 next0:=private.lf_execution_cursor_v1('EXEC-CURSOR-FRESH')->>'next_step';
 hash0:=(private.lf_execution_pin_current_v1('EXEC-CURSOR-FRESH','STEP_CONTRACT_SET')).pin_payload->'steps'->>next0;
 SELECT count(*) INTO count0 FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-CURSOR-FRESH';
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','build','PRODUCE','{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'HARNESS_REQUIRED_STEP_MISMATCH' AND r->>'required_next_step'='design' AND r->>'required_next_step_contract_sha256'=hash0 AND r->>'effect_authority'='false','future rejected '||r::text);n:=n+1;
 RAISE NOTICE 'D06_FIXED_FUTURE_STEP %',r;
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','unregistered-step','PRODUCE','{}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'HARNESS_STEP_NOT_REGISTERED' AND r->>'required_next_step'='design','unknown rejected '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','design','PRODUCE','{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'decision' IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED') AND r->>'required_next_step'='design' AND r->>'receipt_sha256'=private.lf_sha256_jsonb_v1(r-'receipt_sha256') AND r->>'effect_authority'='false','correct cursor '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','init_execution','ADMIT','{}');
 PERFORM pg_temp.ok(r->>'decision' IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED') AND r->>'effect_authority'='false','existing init admission preserved '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','design','ADMIT','{}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'HARNESS_ADMISSION_STEP_MISMATCH','no admission alias '||r::text);n:=n+1;
 PERFORM pg_temp.ok((SELECT count(*) FROM public.lf_operation_execution_steps WHERE execution_id='EXEC-CURSOR-FRESH')=count0 AND private.lf_execution_cursor_v1('EXEC-CURSOR-FRESH')->>'next_step'='design','refusals cannot advance');n:=n+1;
 -- A fresh local clean ledger row simulates the recorder; the check does not write it.
 INSERT INTO public.lf_operation_execution_steps VALUES('EXEC-CURSOR-FRESH',1,'design','STEP_CLEAN_PASS','fixture://new-judge','{}');
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','design','PRODUCE','{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->>'required_next_step'='build' AND r->'codes' ? 'HARNESS_REQUIRED_STEP_MISMATCH','previous step cannot advance twice '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','build','PRODUCE','{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'decision' IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED') AND r->>'required_next_step'='build' AND r->>'requested_step_contract_sha256'=r->>'required_next_step_contract_sha256','next clean cursor '||r::text);n:=n+1;
 RAISE NOTICE 'D06_FIXED_NEXT_STEP %',r;
 r:=public.lf_execution_step_transition_check_v1('EXEC-CURSOR-FRESH','build','INVALID','{}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'LIFECYCLE_EVENT_INVALID','unknown event '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1('MISSING-CURSOR-FIXTURE','build','PRODUCE','{}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'EXECUTION_NOT_FOUND','missing run');n:=n+1;
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','EXECUTE') AND has_function_privilege('service_role','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','EXECUTE'),'existing ACL');n:=n+1;
 RAISE NOTICE 'LF_HARNESS_D06_CURSOR_CANDIDATE_PG17_PASS cases=% elapsed_ms=% fixture_only=true',n,round(extract(epoch FROM clock_timestamp()-t0)*1000,3);
END $cursor_fix$;

-- D08: the optional step is declared by the operation, not by a worker.
-- Both the fixed global rule and the contextual rule use the existing
-- versioned Nucleo evaluator; no duplicate policy or authority.
DO $adaptive_optional$
DECLARE r jsonb; n int:=0; id text:='EXEC-ADAPTIVE-OPTIONAL'; op text:='OP_ADAPTIVE_FIXTURE'; t0 timestamptz:=clock_timestamp();
BEGIN
 INSERT INTO public.rev VALUES(op,repeat('e',64));
 INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,required,active,execution_order)
 VALUES(op,0,'init_execution',true,true,0),(op,1,'design',true,true,10),
 (op,2,'optional_review',false,true,20),(op,3,'build',true,true,30);
 INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,status,pass_condition)
 SELECT op,step_id,step_order,'ACTIVE','{"v":1}'::jsonb FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_id,judge_code,clean_result_value,status)
 SELECT op,step_id,'J-'||step_id,'STEP_CLEAN_PASS','ACTIVE_ENFORCEMENT' FROM public.lf_operation_steps WHERE operation_code=op;
 INSERT INTO plataforma.nucleo_nodos VALUES('ETAPA.CONSTRUCCION','GLOBAL','ETAPA') ON CONFLICT DO NOTHING;
 INSERT INTO plataforma.nucleo_reglas VALUES('FIXTURE_CONTEXTUAL_CONTROL','FIXTURE_CONTEXTUAL_CONTROL','VIGENTE');
 INSERT INTO plataforma.nucleo_regla_versiones VALUES('FIXTURE_CONTEXTUAL_CONTROL',1,
 '{"op":"!=","izq":{"hecho":"later_fact"},"der":{"lit":true}}','BLOQUEAR','fixture-context-v1',now()-interval '1 day',NULL);
 INSERT INTO plataforma.nucleo_aplicaciones VALUES('FIXTURE_CONTEXTUAL_CONTROL','ETAPA.CONSTRUCCION','SOLO_AQUI');
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(id,op,'OTHER','OPTIONAL-FIXTURE','r','optional','IN_PROGRESS','{}');
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES(id,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
 r:=public.lf_execution_admit_v1(id,'{"costo_cero_acreditado":true}');
 PERFORM pg_temp.ok(r->>'outcome'='ADMITTED','optional op admitted '||r::text);
 r:=public.lf_execution_step_transition_check_v1(id,'optional_review','PRODUCE','{"costo_cero_acreditado":true,"later_fact":true}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'HARNESS_OPTIONAL_PREDECESSOR_PENDING'
  AND r->>'required_next_step'='design','optional cannot skip design '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1(id,'design','PRODUCE','{"costo_cero_acreditado":false,"later_fact":true}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r->'codes' ? 'LIFECYCLE_NORMATIVE_VIOLATION'
  AND EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{normative,violated}') z WHERE z->>'regla'='ZERO_COST_ONLY'),'fixed rule still blocks '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1(id,'design','PRODUCE','{"costo_cero_acreditado":true,"later_fact":false}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{normative,violated}') z WHERE z->>'regla'='FIXTURE_CONTEXTUAL_CONTROL' AND z->>'version'='1'),'contextual rule by version '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1(id,'design','PRODUCE','{"costo_cero_acreditado":true,"later_fact":true}');
 PERFORM pg_temp.ok(r->>'decision'='ALLOW' AND (r#>>'{normative,satisfied}')::int>=2 AND r->>'effect_authority'='false','both applicable controls satisfied '||r::text);n:=n+1;
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload)
 VALUES(id,1,'design','STEP_CLEAN_PASS','fixture://fresh-design-judge','{}');
 r:=public.lf_execution_step_transition_check_v1(id,'optional_review','PRODUCE','{"costo_cero_acreditado":true,"later_fact":true}');
 PERFORM pg_temp.ok(r->>'decision'='ALLOW' AND r->>'required_next_step'='build' AND r->>'requested_step_contract_sha256'~'^[0-9a-f]{64}$','optional eligible without advancing cursor '||r::text);n:=n+1;
 r:=public.lf_execution_step_transition_check_v1(id,'build','PRODUCE','{"costo_cero_acreditado":true,"later_fact":true}');
 PERFORM pg_temp.ok(r->>'decision'='ALLOW' AND r->>'required_next_step'='build' AND NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=id AND step_id='optional_review'),'optional not compulsory '||r::text);n:=n+1;
 RAISE NOTICE 'D08_ADAPTIVE_OPTIONAL_RESULT %',jsonb_build_object('operation',op,'required_next_step',r->>'required_next_step','normative',r->'normative','effect_authority',false,'fixture_only',true);
 RAISE NOTICE 'LF_HARNESS_D08_ADAPTIVE_OPTIONAL_PG17_PASS cases=% elapsed_ms=% fixture_only=true',n,round(extract(epoch FROM clock_timestamp()-t0)*1000,3);
END $adaptive_optional$;

ROLLBACK;
\endif
