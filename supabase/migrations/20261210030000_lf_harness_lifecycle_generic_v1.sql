-- LF Adaptive Harness, Macrolote 1: generic lifecycle admission and transition (any operation, stage and event).
-- The Harness is a policy enforcement point (PEP): it never decides norms. The Núcleo (plataforma.nucleo_*) is the only
-- decision point; this migration consumes nucleo_reglas_efectivas_v1 / nucleo_eval_v1 / nucleo_hash_paquete_v1 as they are.
--  * Stages E1..E13 are a catalog; each names the Núcleo node that holds its applicability (declared by the Núcleo owner).
--  * Progressive pinning: admission pins only what already exists (operation revision, step contract set, effect scope,
--    rule package hash); artifacts and receipts are pinned when produced. Pins are append-only.
--  * Same execution by default; a successor is required only for a material incompatibility (contract of a pending step
--    changed, effect scope changed, execution no longer continuable).
--  * Continuity sweep + dispatch queue: IN_PROGRESS executions without a live lease are classified and queued for their
--    owning native lane, so continuation does not depend on a human "continue".
-- No execution ids, PR numbers, candidates, Git trees or pilot targets are referenced. Legacy routes are not modified.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_lifecycle_generic_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_LIFECYCLE_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
BEGIN
 IF to_regprocedure('plataforma.nucleo_reglas_efectivas_v1(text,timestamptz)') IS NULL
  OR to_regprocedure('plataforma.nucleo_eval_v1(jsonb,jsonb)') IS NULL
  OR to_regprocedure('plataforma.nucleo_hash_paquete_v1(text,integer)') IS NULL
  OR to_regprocedure('public.lf_operation_revision_sha256_v1(text)') IS NULL
  OR to_regclass('plataforma.nucleo_hechos') IS NULL OR to_regclass('plataforma.nucleo_nodos') IS NULL
  OR to_regclass('public.lf_operation_step_contracts') IS NULL OR to_regclass('public.lf_operation_step_judge_bindings') IS NULL
  OR to_regclass('public.lf_operation_steps') IS NULL OR to_regclass('public.lf_operation_execution_steps') IS NULL THEN
  RAISE EXCEPTION 'HARNESS_LIFECYCLE_PREFLIGHT_DEPENDENCY_MISSING'; END IF;
 IF to_regclass('private.lf_lifecycle_stages_v1') IS NOT NULL THEN RAISE EXCEPTION 'HARNESS_LIFECYCLE_ALREADY_PRESENT'; END IF;
END $preflight$;

-- 1. Stage catalog. Structural prerequisites are Harness-owned (which pins must exist); norms live in the Núcleo node.
CREATE TABLE private.lf_lifecycle_stages_v1(
 stage text PRIMARY KEY CHECK (stage ~ '^E([1-9]|1[0-3])$'),
 ordinal integer NOT NULL UNIQUE,
 code text NOT NULL UNIQUE CHECK (code ~ '^[A-Z][A-Z_]{2,40}$'),
 nucleo_nodo text NOT NULL,
 effect_stage boolean NOT NULL,
 normative_basis text NOT NULL CHECK (normative_basis IN ('PINNED','CURRENT')),
 required_pins text[] NOT NULL DEFAULT '{}',
 allowed_status text[] NOT NULL DEFAULT '{IN_PROGRESS}');
INSERT INTO private.lf_lifecycle_stages_v1 VALUES
 ('E1',1,'ADMISSION','ETAPA.ADMISION',false,'CURRENT','{}','{IN_PROGRESS}'),
 ('E2',2,'DISCOVERY','ETAPA.DESCUBRIMIENTO',false,'PINNED','{OPERATION_REVISION,RULE_PACKAGE}','{IN_PROGRESS}'),
 ('E3',3,'DESIGN','ETAPA.DISENO',false,'PINNED','{OPERATION_REVISION,RULE_PACKAGE}','{IN_PROGRESS}'),
 ('E4',4,'BUILD','ETAPA.CONSTRUCCION',false,'PINNED','{OPERATION_REVISION,RULE_PACKAGE,EFFECT_SCOPE}','{IN_PROGRESS}'),
 ('E5',5,'DETERMINISTIC_VALIDATION','ETAPA.VALIDACION',false,'PINNED','{OPERATION_REVISION,RULE_PACKAGE}','{IN_PROGRESS}'),
 ('E6',6,'COGNITIVE_EVALUATION','ETAPA.EVALUACION',false,'PINNED','{OPERATION_REVISION,RULE_PACKAGE}','{IN_PROGRESS}'),
 ('E7',7,'CORRECTION','ETAPA.CORRECCION',false,'PINNED','{OPERATION_REVISION,RULE_PACKAGE}','{IN_PROGRESS}'),
 ('E8',8,'RECOVERY','ETAPA.RECUPERACION',false,'PINNED','{OPERATION_REVISION,RULE_PACKAGE}','{IN_PROGRESS}'),
 ('E9',9,'FORMALIZATION','ETAPA.FORMALIZACION',true,'CURRENT','{OPERATION_REVISION,RULE_PACKAGE,EFFECT_SCOPE,CANDIDATE,VALIDATION_RECEIPT,EVALUATION_RECEIPT}','{IN_PROGRESS}'),
 ('E10',10,'ACTIVATION','ETAPA.ACTIVACION',true,'CURRENT','{PUBLICATION}','{IN_PROGRESS,COMPLETED}'),
 ('E11',11,'OPERATION','ETAPA.OPERACION',false,'PINNED','{ACTIVATION}','{IN_PROGRESS,COMPLETED}'),
 ('E12',12,'UPDATE','ETAPA.ACTUALIZACION',false,'PINNED','{OPERATION_REVISION,RULE_PACKAGE}','{IN_PROGRESS}'),
 ('E13',13,'RETIREMENT','ETAPA.RETIRO',true,'CURRENT','{}','{IN_PROGRESS,COMPLETED}');

-- 2. Step -> stage (contract data, not code). Unmapped steps default to E4 (reversible build); init_execution is E1.
CREATE TABLE private.lf_operation_step_stages_v1(
 operation_code text NOT NULL, step_id text NOT NULL,
 stage text NOT NULL REFERENCES private.lf_lifecycle_stages_v1(stage),
 PRIMARY KEY(operation_code,step_id));
INSERT INTO private.lf_operation_step_stages_v1(operation_code,step_id,stage)
SELECT 'CREACION_PERFIL_LF',s,st FROM (VALUES
 ('init_execution','E1'),('router','E2'),('operational_source','E2'),('creator_asset','E2'),('repo_matrix_read','E2'),
 ('contract_read','E2'),('repo_inventory_full','E2'),('destination_validate','E2'),('intake','E3'),('duplicate_check','E3'),
 ('classification','E3'),('generic_vs_specific','E3'),('research_pack','E3'),('research_to_rules_matrix','E3'),
 ('decision_matrix','E3'),('canonical_design','E3'),('operational_evidence_pack_check','E5'),('step_depth_validation','E5'),
 ('pack_internal_depth_validation','E5'),('examples_depth_validation','E5'),('evals_depth_validation','E5'),
 ('judge_depth_validation','E5'),('schema_depth_validation','E5'),('output_modes_validation','E5'),
 ('blocking_overrides_validation','E5'),('completeness','E5'),('compatibility','E5'),('rubric','E6'),('sandbox','E4'),
 ('manifest','E5'),('rule_trace','E5'),('partial_scope_guard','E5'),('pre_destination_resolution_gate','E5'),
 ('pre_write_execution_binding_gate','E5'),('github_write','E4'),('github_readback','E5'),('evidence_log','E5'),
 ('contract_judge','E6'),('close','E6'),('report_output','E6')) v(s,st)
UNION ALL
SELECT 'EJECUCION_PERFIL_LF',s,st FROM (VALUES
 ('init_execution','E1'),('router','E2'),('profile_resolve','E2'),('profile_source_read','E2'),('input_validate','E5'),
 ('context_admission','E2'),('research_baseline_freeze','E3'),('execute_profile','E4'),('output_validate','E5'),
 ('semantic_judge','E6'),('report_output','E6')) v(s,st);

-- 3. Progressive, append-only pins. The current pin of (kind,key) is the latest seq.
CREATE TABLE private.lf_execution_pins_v1(
 seq bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 execution_id text NOT NULL REFERENCES public.lf_operation_execution(execution_id),
 pin_kind text NOT NULL CHECK (pin_kind IN ('OPERATION_REVISION','STEP_CONTRACT_SET','EFFECT_SCOPE','RULE_PACKAGE','CANDIDATE',
   'ARTIFACT','VALIDATION_RECEIPT','EVALUATION_RECEIPT','PUBLICATION','ACTIVATION','RETIREMENT')),
 pin_key text NOT NULL DEFAULT '' CHECK (length(pin_key)<=200),
 pin_sha256 text NOT NULL CHECK (pin_sha256 ~ '^[0-9a-f]{64}$'),
 pin_payload jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(pin_payload)='object' AND octet_length(pin_payload::text)<=24000),
 stage text NOT NULL REFERENCES private.lf_lifecycle_stages_v1(stage),
 pinned_at timestamptz NOT NULL DEFAULT clock_timestamp());
CREATE INDEX lf_execution_pins_v1_cur ON private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,seq DESC);
CREATE FUNCTION private.lf_execution_pins_append_only_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $fn$
BEGIN RAISE EXCEPTION 'LF_EXECUTION_PIN_APPEND_ONLY'; END $fn$;
CREATE TRIGGER trg_lf_execution_pins_append_only_v1 BEFORE UPDATE OR DELETE ON private.lf_execution_pins_v1
 FOR EACH ROW EXECUTE FUNCTION private.lf_execution_pins_append_only_v1();

-- 4. Dispatch queue for the continuity sweep (one open item per execution and cursor).
CREATE TABLE private.lf_harness_dispatch_v1(
 dispatch_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 execution_id text NOT NULL REFERENCES public.lf_operation_execution(execution_id),
 operation_code text NOT NULL, cursor_step text, lane text NOT NULL, classification text NOT NULL,
 status text NOT NULL DEFAULT 'QUEUED' CHECK (status IN ('QUEUED','CLAIMED','DONE','SUPERSEDED')),
 claimed_by text, claimed_at timestamptz, created_at timestamptz NOT NULL DEFAULT clock_timestamp(), closed_at timestamptz);
CREATE UNIQUE INDEX lf_harness_dispatch_v1_open ON private.lf_harness_dispatch_v1(execution_id) WHERE status IN ('QUEUED','CLAIMED');

-- 5. Helpers.
CREATE FUNCTION private.lf_sha256_jsonb_v1(p jsonb) RETURNS text LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS
$fn$ SELECT encode(sha256(convert_to(p::text,'UTF8')),'hex') $fn$;

CREATE FUNCTION private.lf_execution_pin_current_v1(p_execution_id text,p_kind text,p_key text DEFAULT NULL)
RETURNS private.lf_execution_pins_v1 LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT p.* FROM private.lf_execution_pins_v1 p WHERE p.execution_id=p_execution_id AND p.pin_kind=p_kind
 AND (p_key IS NULL OR p.pin_key=p_key) ORDER BY p.seq DESC LIMIT 1 $fn$;

CREATE FUNCTION private.lf_step_stage_v1(p_operation_code text,p_step_id text) RETURNS text
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT coalesce((SELECT s.stage FROM private.lf_operation_step_stages_v1 s WHERE s.operation_code=p_operation_code AND s.step_id=p_step_id),
  CASE WHEN p_step_id='init_execution' THEN 'E1' ELSE 'E4' END) $fn$;

-- Rule package of one Núcleo root at a date: rules effective at GLOBAL, one version per rule, hashed with its tests.
CREATE FUNCTION private.lf_rule_package_v1(p_at timestamptz) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE v_rules jsonb;
BEGIN
 SELECT coalesce(jsonb_object_agg(x.regla,jsonb_build_object('version',x.version,'hash',plataforma.nucleo_hash_paquete_v1(x.regla,x.version))),'{}'::jsonb)
 INTO v_rules FROM (SELECT r.regla,max(r.version) version FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL',p_at) r GROUP BY r.regla) x;
 RETURN jsonb_build_object('root','GLOBAL','at',p_at,'rules',v_rules,'hash',private.lf_sha256_jsonb_v1(v_rules));
END $fn$;

-- Step contract set of an operation: step_id -> sha256 of its active contract and judge binding.
CREATE FUNCTION private.lf_step_contract_set_v1(p_operation_code text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT coalesce(jsonb_object_agg(c.step_id,private.lf_sha256_jsonb_v1(jsonb_build_object('c',to_jsonb(c)-'created_at'-'updated_at'
   -'created_by_execution_id'-'updated_by_execution_id','j',(SELECT jsonb_agg(to_jsonb(b)-'created_at'-'updated_at'-'created_by_execution_id'
   -'updated_by_execution_id' ORDER BY b.judge_code) FROM public.lf_operation_step_judge_bindings b
   WHERE b.operation_code=c.operation_code AND b.step_id=c.step_id AND b.status='ACTIVE_ENFORCEMENT')))),'{}'::jsonb)
 FROM public.lf_operation_step_contracts c WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT') $fn$;

CREATE FUNCTION private.lf_effect_scope_v1(p public.lf_operation_execution) RETURNS jsonb
LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $fn$
 SELECT jsonb_build_object('operation_code',p.operation_code,'target_type',p.target_type,'target_code',p.target_code,
  'target_repo',p.target_repo,'target_path',p.target_path,'governed_caller_method',p.manifest->>'governed_caller_method') $fn$;

-- Clean = the active judge binding's clean value; without a binding, the canonical clean statuses.
CREATE FUNCTION private.lf_step_is_clean_v1(p_operation_code text,p_step_id text,p_status text) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 SELECT coalesce((SELECT bool_or(b.clean_result_value=p_status) FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code=p_operation_code AND b.step_id=p_step_id AND b.status='ACTIVE_ENFORCEMENT'),
  p_status IN ('STEP_CLEAN_PASS','STEP_PASS_WITH_EVIDENCE')) $fn$;

CREATE FUNCTION private.lf_execution_cursor_v1(p_execution_id text) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 WITH e AS (SELECT * FROM public.lf_operation_execution WHERE execution_id=p_execution_id),
 req AS (SELECT s.step_id,s.step_order,s.execution_order FROM public.lf_operation_steps s,e
   WHERE s.operation_code=e.operation_code AND s.active AND s.required),
 pend AS (SELECT r.* FROM req r,e WHERE NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps x
   WHERE x.execution_id=e.execution_id AND x.step_id=r.step_id AND private.lf_step_is_clean_v1(e.operation_code,x.step_id,x.status)))
 SELECT jsonb_build_object('required',(SELECT count(*) FROM req),'pending',(SELECT count(*) FROM pend),
  'next_step',(SELECT p.step_id FROM pend p ORDER BY p.execution_order,p.step_order LIMIT 1),
  'pending_steps',(SELECT coalesce(jsonb_agg(p.step_id ORDER BY p.execution_order,p.step_order),'[]'::jsonb) FROM pend p)) $fn$;

-- PIP: facts the Núcleo registered with a resolver (tabla_ref/columna_ref on a table keyed by execution_id).
CREATE FUNCTION private.lf_nucleo_facts_resolve_v1(p_execution_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE h record; v jsonb; out jsonb := '{}'::jsonb; sch text; tbl text;
BEGIN
 FOR h IN SELECT codigo,tabla_ref,columna_ref FROM plataforma.nucleo_hechos
  WHERE tabla_ref ~ '^(public|private|plataforma)\.[a-z_][a-z0-9_]{0,62}$' AND columna_ref ~ '^[a-z_][a-z0-9_]{0,62}$' LOOP
  sch:=split_part(h.tabla_ref,'.',1); tbl:=split_part(h.tabla_ref,'.',2);
  CONTINUE WHEN NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema=sch AND table_name=tbl AND column_name='execution_id')
   OR NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema=sch AND table_name=tbl AND column_name=h.columna_ref);
  EXECUTE format('SELECT to_jsonb(t.%I) FROM %I.%I t WHERE t.execution_id=$1 LIMIT 1',h.columna_ref,sch,tbl) INTO v USING p_execution_id;
  IF v IS NOT NULL AND v<>'null'::jsonb THEN out:=out||jsonb_build_object(h.codigo,v); END IF;
 END LOOP;
 RETURN out;
END $fn$;

-- 6. Same execution or successor. Successor only for a material incompatibility; everything else continues in place.
CREATE FUNCTION public.lf_execution_continuation_decide_v1(p_execution_id text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; rev private.lf_execution_pins_v1; cs private.lf_execution_pins_v1;
 es private.lf_execution_pins_v1; cur jsonb; cur_rev text; pend jsonb; changed jsonb := '[]'::jsonb; s text;
 lease_live boolean; out jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_CONTINUATION_V1','execution_id',p_execution_id,'decision','NOT_FOUND'); END IF;
 lease_live := e.lease_owner IS NOT NULL AND e.lease_expires_at > clock_timestamp();
 out := jsonb_build_object('schema_version','LF_EXECUTION_CONTINUATION_V1','execution_id',p_execution_id,'status',e.status,
  'operation_code',e.operation_code,'lease_live',lease_live);
 IF e.status<>'IN_PROGRESS' THEN RETURN out||jsonb_build_object('decision','NOT_CONTINUABLE','code','EXECUTION_STATUS_'||e.status); END IF;
 rev := private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 IF rev.seq IS NULL THEN RETURN out||jsonb_build_object('decision','ADMIT_REQUIRED','code','EXECUTION_NOT_PINNED'); END IF;
 es := private.lf_execution_pin_current_v1(p_execution_id,'EFFECT_SCOPE');
 IF es.seq IS NOT NULL AND es.pin_sha256<>private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e)) THEN
  RETURN out||jsonb_build_object('decision','SUCCESSOR_REQUIRED','code','EFFECT_SCOPE_CHANGED'); END IF;
 cur_rev := public.lf_operation_revision_sha256_v1(e.operation_code);
 IF cur_rev IS DISTINCT FROM rev.pin_sha256 THEN
  -- Revision drift is incompatible only if the contract of a step still pending changed (done steps keep their pins).
  cs := private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET');
  cur := private.lf_step_contract_set_v1(e.operation_code);
  pend := private.lf_execution_cursor_v1(p_execution_id)->'pending_steps';
  FOR s IN SELECT jsonb_array_elements_text(pend) LOOP
   IF cs.seq IS NULL OR (cs.pin_payload->'steps'->>s) IS DISTINCT FROM (cur->>s) THEN changed := changed||to_jsonb(s); END IF;
  END LOOP;
  IF jsonb_array_length(changed)>0 THEN
   RETURN out||jsonb_build_object('decision','SUCCESSOR_REQUIRED','code','OPERATION_REVISION_INCOMPATIBLE','changed_pending_steps',changed); END IF;
  RETURN out||jsonb_build_object('decision','SAME_EXECUTION','code','OPERATION_REVISION_COMPATIBLE_DRIFT');
 END IF;
 RETURN out||jsonb_build_object('decision','SAME_EXECUTION','code',CASE WHEN lease_live THEN 'LEASE_LIVE' ELSE 'RESUMABLE' END);
END $fn$;

-- 7. Transition check (PEP): structural prerequisites + continuity + Núcleo decision over pinned or current package.
CREATE FUNCTION public.lf_execution_transition_check_v1(p_execution_id text,p_stage text,p_event text,p_facts jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE; codes jsonb := '[]'::jsonb;
 k text; cont jsonb; pkg private.lf_execution_pins_v1; at timestamptz; facts jsonb; node_declared boolean; r record;
 cond jsonb; res jsonb; satisfied int := 0; violated jsonb := '[]'::jsonb; undet jsonb := '[]'::jsonb; err text;
 cur_pkg jsonb; normative jsonb; decision text; core jsonb;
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
 facts := coalesce(CASE WHEN jsonb_typeof(p_facts)='object' THEN p_facts END,'{}'::jsonb)
  -- caller facts are restricted to the registered vocabulary; server-resolved facts win.
  - ARRAY(SELECT jsonb_object_keys(coalesce(CASE WHEN jsonb_typeof(p_facts)='object' THEN p_facts END,'{}'::jsonb))
          EXCEPT SELECT codigo FROM plataforma.nucleo_hechos)
  || private.lf_nucleo_facts_resolve_v1(p_execution_id);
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
  'undetermined_count',jsonb_array_length(undet));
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
END $fn$;

-- Step-level entry for PEP callers: the stage of a step comes from contract data, not from the caller.
CREATE FUNCTION public.lf_execution_step_transition_check_v1(p_execution_id text,p_step_id text,p_event text,p_facts jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
 SELECT public.lf_execution_transition_check_v1(p_execution_id,private.lf_step_stage_v1(e.operation_code,p_step_id),p_event,p_facts)
  ||jsonb_build_object('step_id',p_step_id)
 FROM public.lf_operation_execution e WHERE e.execution_id=p_execution_id $fn$;

-- 8. Admission (E1): pins what exists now. Idempotent: a retry or interruption returns the same pins.
CREATE FUNCTION public.lf_execution_admit_v1(p_execution_id text,p_facts jsonb DEFAULT '{}'::jsonb) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; chk jsonb; rev text; src text := 'OPERATION_REVISION_AT_ADMISSION';
 cs jsonb; es jsonb; pkg jsonb; adopted boolean;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_FOUND'); END IF;
 chk := public.lf_execution_transition_check_v1(p_execution_id,'E1','ADMIT',p_facts);
 IF chk->>'decision'='BLOCK' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','LIFECYCLE_ADMISSION_BLOCKED','check',chk); END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NOT NULL THEN
  RETURN jsonb_build_object('outcome','ADMITTED','idempotent',true,'execution_id',p_execution_id,'check',chk,
   'pins',(SELECT jsonb_agg(jsonb_build_object('kind',pin_kind,'key',pin_key,'sha256',pin_sha256) ORDER BY seq) FROM private.lf_execution_pins_v1 WHERE execution_id=p_execution_id));
 END IF;
 adopted := EXISTS (SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id<>'init_execution');
 -- An operation-specific revision pin taken at insert (if any) is the earlier authority and is adopted, not replaced.
 IF to_regprocedure('public.lf_creator_pinned_revision_read_v1(text)') IS NOT NULL THEN
  BEGIN EXECUTE 'SELECT public.lf_creator_pinned_revision_read_v1($1)' INTO rev USING p_execution_id;
  EXCEPTION WHEN OTHERS THEN rev := NULL; END;
  IF rev ~ '^[0-9a-f]{64}$' THEN src := 'EXISTING_EXECUTION_REVISION_PIN'; ELSE rev := NULL; END IF;
 END IF;
 rev := coalesce(rev,public.lf_operation_revision_sha256_v1(e.operation_code));
 IF rev IS NULL OR rev !~ '^[0-9a-f]{64}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','OPERATION_REVISION_UNRESOLVED','check',chk); END IF;
 cs := private.lf_step_contract_set_v1(e.operation_code);
 es := private.lf_effect_scope_v1(e);
 pkg := private.lf_rule_package_v1(clock_timestamp());
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage) VALUES
  (p_execution_id,'OPERATION_REVISION',e.operation_code,rev,jsonb_build_object('source',src,'adopted',adopted),'E1'),
  (p_execution_id,'STEP_CONTRACT_SET',e.operation_code,private.lf_sha256_jsonb_v1(cs),jsonb_build_object('steps',cs,'adopted',adopted),'E1'),
  (p_execution_id,'EFFECT_SCOPE','',private.lf_sha256_jsonb_v1(es),es,'E1'),
  (p_execution_id,'RULE_PACKAGE','GLOBAL',pkg->>'hash',jsonb_build_object('at',pkg->>'at','rule_count',(SELECT count(*) FROM jsonb_object_keys(pkg->'rules'))),'E1');
 RETURN jsonb_build_object('outcome','ADMITTED','idempotent',false,'adopted',adopted,'execution_id',p_execution_id,'check',chk,
  'pins',jsonb_build_array(jsonb_build_object('kind','OPERATION_REVISION','sha256',rev,'source',src),
   jsonb_build_object('kind','STEP_CONTRACT_SET','sha256',private.lf_sha256_jsonb_v1(cs)),
   jsonb_build_object('kind','EFFECT_SCOPE','sha256',private.lf_sha256_jsonb_v1(es)),
   jsonb_build_object('kind','RULE_PACKAGE','key','GLOBAL','sha256',pkg->>'hash')));
END $fn$;

-- 9. Pin-on-produce: artifacts and receipts are pinned when produced. Same (kind,key,sha) is a no-op (retries).
CREATE FUNCTION public.lf_execution_pin_produce_v1(p_execution_id text,p_kind text,p_key text,p_sha256 text,p_stage text,p_payload jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; cur private.lf_execution_pins_v1; pkg jsonb; chk jsonb;
BEGIN
 IF p_kind NOT IN ('CANDIDATE','ARTIFACT','VALIDATION_RECEIPT','EVALUATION_RECEIPT','PUBLICATION','ACTIVATION','RETIREMENT','RULE_PACKAGE')
 THEN RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_KIND_NOT_PRODUCIBLE'); END IF;
 IF p_sha256 IS NULL OR p_sha256 !~ '^[0-9a-f]{64}$' OR p_key IS NULL OR length(p_key)>200 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_INPUT_INVALID'); END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_FOUND'); END IF;
 IF (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_ADMITTED'); END IF;
 IF NOT EXISTS (SELECT 1 FROM private.lf_lifecycle_stages_v1 s WHERE s.stage=p_stage AND e.status=ANY(s.allowed_status)) THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_STAGE_NOT_ALLOWED'); END IF;
 -- A rule package is re-pinned only to the current package (never to an arbitrary hash), with evidence of the drift.
 IF p_kind='RULE_PACKAGE' THEN
  pkg := private.lf_rule_package_v1(clock_timestamp());
  IF p_key<>'GLOBAL' OR p_sha256<>(pkg->>'hash') THEN RETURN jsonb_build_object('outcome','BLOCKED','code','RULE_PACKAGE_REPIN_NOT_CURRENT'); END IF;
  p_payload := jsonb_build_object('at',pkg->>'at','repin',true,'previous',(private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).pin_sha256);
 END IF;
 cur := private.lf_execution_pin_current_v1(p_execution_id,p_kind,p_key);
 IF cur.seq IS NOT NULL AND cur.pin_sha256=p_sha256 THEN
  RETURN jsonb_build_object('outcome','PINNED','idempotent',true,'kind',p_kind,'key',p_key,'sha256',p_sha256,'seq',cur.seq); END IF;
 -- Receipts bind to the current candidate: a receipt for another candidate is refused.
 IF p_kind IN ('VALIDATION_RECEIPT','EVALUATION_RECEIPT') AND (p_payload->>'candidate_sha256') IS DISTINCT FROM
    (private.lf_execution_pin_current_v1(p_execution_id,'CANDIDATE')).pin_sha256 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','RECEIPT_CANDIDATE_MISMATCH'); END IF;
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES (p_execution_id,p_kind,p_key,p_sha256,coalesce(p_payload,'{}'::jsonb),p_stage) RETURNING * INTO cur;
 RETURN jsonb_build_object('outcome','PINNED','idempotent',false,'kind',p_kind,'key',p_key,'sha256',p_sha256,'seq',cur.seq,
  'supersedes',CASE WHEN p_kind IN ('CANDIDATE','ARTIFACT') THEN true ELSE false END);
EXCEPTION WHEN check_violation THEN RETURN jsonb_build_object('outcome','BLOCKED','code','PIN_PAYLOAD_INVALID');
END $fn$;

-- 10. Continuity sweep (read-only): every IN_PROGRESS execution without a live lease gets one classification.
CREATE FUNCTION public.lf_harness_continuity_sweep_v1(p_limit integer DEFAULT 500) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e record; cur jsonb; dec jsonb; blk_step text; blk_code text; cls text; items jsonb := '[]'::jsonb; counts jsonb := '{}'::jsonb;
BEGIN
 FOR e IN SELECT * FROM public.lf_operation_execution WHERE status='IN_PROGRESS' ORDER BY started_at LIMIT greatest(1,least(coalesce(p_limit,500),2000)) LOOP
  IF e.lease_owner IS NOT NULL AND e.lease_expires_at>clock_timestamp() THEN cls:='LEASE_LIVE'; cur:=NULL; dec:=NULL; blk_code:=NULL;
  ELSE
   cur := private.lf_execution_cursor_v1(e.execution_id);
   dec := public.lf_execution_continuation_decide_v1(e.execution_id);
   blk_step := NULL; blk_code := NULL;
   SELECT x.step_id,coalesce(x.evidence_payload->>'blocking_code',x.evidence_payload->>'code',x.status) INTO blk_step,blk_code
   FROM public.lf_operation_execution_steps x WHERE x.execution_id=e.execution_id
    AND (x.status ~ '^(BLOCKED|RETURN_TO_)' ) AND x.step_id=(cur->>'next_step') LIMIT 1;
   cls := CASE WHEN (cur->>'required')::int=0 THEN 'NO_STEP_CONTRACT'
    WHEN (cur->>'pending')::int=0 THEN 'CLOSE_PENDING'
    WHEN blk_step IS NOT NULL THEN 'BLOCKED_ACCREDITED'
    WHEN dec->>'decision'='SUCCESSOR_REQUIRED' THEN 'SUCCESSOR_REQUIRED'
    ELSE 'RESUME_SAME_EXECUTION' END;
  END IF;
  counts := counts||jsonb_build_object(cls,coalesce((counts->>cls)::int,0)+1);
  items := items||jsonb_build_object('execution_id',e.execution_id,'operation_code',e.operation_code,'classification',cls,
   'next_step',cur->>'next_step','pending',(cur->>'pending')::int,'admitted',CASE WHEN dec IS NOT NULL THEN dec->>'decision'<>'ADMIT_REQUIRED' END,
   'continuity',dec->>'code','blocking_code',CASE WHEN cls='BLOCKED_ACCREDITED' THEN blk_code END,
   'lane',coalesce(e.manifest->>'executor_mode',e.manifest->>'execution_mode',e.manifest->>'governed_caller_method','UNASSIGNED'),
   'idle_hours',round(extract(epoch FROM clock_timestamp()-greatest(e.updated_at,e.started_at))/3600.0,1));
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTINUITY_SWEEP_V1','at',clock_timestamp(),'counts',counts,'items',items);
END $fn$;

-- 11. Dispatcher: queue resumable work for its owning native lane; a lane claims one item at a time.
CREATE FUNCTION public.lf_harness_dispatch_enqueue_v1(p_limit integer DEFAULT 500) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE sw jsonb; it jsonb; n int := 0; s int := 0;
BEGIN
 sw := public.lf_harness_continuity_sweep_v1(p_limit);
 FOR it IN SELECT value FROM jsonb_array_elements(sw->'items') LOOP
  -- An open item whose cursor moved or whose execution is no longer resumable is superseded.
  UPDATE private.lf_harness_dispatch_v1 d SET status='SUPERSEDED',closed_at=clock_timestamp()
   WHERE d.execution_id=it->>'execution_id' AND d.status IN ('QUEUED','CLAIMED')
   AND (it->>'classification' NOT IN ('RESUME_SAME_EXECUTION','LEASE_LIVE') OR (it->>'classification'='RESUME_SAME_EXECUTION' AND d.cursor_step IS DISTINCT FROM it->>'next_step'));
  GET DIAGNOSTICS s = ROW_COUNT;
  IF it->>'classification'='RESUME_SAME_EXECUTION' THEN
   INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
   VALUES (it->>'execution_id',it->>'operation_code',it->>'next_step',it->>'lane',it->>'classification') ON CONFLICT DO NOTHING;
   IF FOUND THEN n:=n+1; END IF;
  END IF;
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_DISPATCH_ENQUEUE_V1','enqueued',n,'counts',sw->'counts');
END $fn$;

CREATE FUNCTION public.lf_harness_dispatch_claim_v1(p_lane text,p_owner text) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE d private.lf_harness_dispatch_v1;
BEGIN
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN RETURN jsonb_build_object('outcome','BLOCKED','code','DISPATCH_OWNER_INVALID'); END IF;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE status='QUEUED' AND (p_lane IS NULL OR lane=p_lane)
 ORDER BY dispatch_id LIMIT 1 FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('outcome','EMPTY'); END IF;
 UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
 RETURN jsonb_build_object('outcome','CLAIMED','dispatch_id',d.dispatch_id,'execution_id',d.execution_id,'operation_code',d.operation_code,
  'cursor_step',d.cursor_step,'lane',d.lane,'continuation',public.lf_execution_continuation_decide_v1(d.execution_id));
END $fn$;

-- Grants: service_role (Edge) only; nothing for anon/authenticated.
REVOKE ALL ON private.lf_lifecycle_stages_v1, private.lf_operation_step_stages_v1, private.lf_execution_pins_v1, private.lf_harness_dispatch_v1 FROM PUBLIC, anon, authenticated;
DO $grants$
DECLARE f text;
BEGIN
 FOREACH f IN ARRAY ARRAY['public.lf_execution_continuation_decide_v1(text)','public.lf_execution_transition_check_v1(text,text,text,jsonb)',
  'public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','public.lf_execution_admit_v1(text,jsonb)','public.lf_execution_pin_produce_v1(text,text,text,text,text,jsonb)',
  'public.lf_harness_continuity_sweep_v1(integer)','public.lf_harness_dispatch_enqueue_v1(integer)','public.lf_harness_dispatch_claim_v1(text,text)'] LOOP
  EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated',f);
  EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role',f);
 END LOOP;
 FOREACH f IN ARRAY ARRAY['private.lf_rule_package_v1(timestamptz)','private.lf_nucleo_facts_resolve_v1(text)','private.lf_execution_pins_append_only_v1()'] LOOP
  EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC',f);
 END LOOP;
END $grants$;
COMMIT;
