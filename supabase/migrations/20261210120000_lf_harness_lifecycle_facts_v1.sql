-- LF Adaptive Harness, Macrolote 2a: Harness-owned fact resolution and per-stage rule package.
-- * public.lf_execution_facts_v1 resolves, read-only, the Núcleo facts the Harness can prove from its own data (pins,
--   ledger steps, continuity decision, dispatch queue, manifest). A fact is set only when proven true or contradicted;
--   otherwise it is null (UNDETERMINED). It decides no norm: the Núcleo evaluates the conditions.
-- * The transition check merges those facts before the Núcleo evaluation; the caller cannot supply a Harness-owned fact.
-- * The pinned rule package now covers GLOBAL plus every declared stage node, so a stage-level rule change is detected
--   as drift. With no stage node declared the package (and its hash) is identical to the GLOBAL-only one.
-- No execution ids, PR numbers, candidates or Git trees are referenced.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_lifecycle_facts_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'HARNESS_FACTS_TRAIN_AUTHORITY_REQUIRED'; END IF;
END $authority$;

DO $preflight$
BEGIN
 IF to_regprocedure('public.lf_execution_transition_check_v1(text,text,text,jsonb)') IS NULL
  OR to_regprocedure('private.lf_rule_package_v1(timestamptz)') IS NULL
  OR to_regclass('private.lf_harness_dispatch_v1') IS NULL OR to_regclass('private.lf_execution_pins_v1') IS NULL THEN
  RAISE EXCEPTION 'HARNESS_FACTS_PREFLIGHT_DEPENDENCY_MISSING'; END IF;
 IF to_regprocedure('public.lf_execution_facts_v1(text,text)') IS NOT NULL THEN RAISE EXCEPTION 'HARNESS_FACTS_ALREADY_PRESENT'; END IF;
END $preflight$;

-- 1. Rule package over GLOBAL + declared stage nodes (same structure and hash when no stage node exists).
CREATE OR REPLACE FUNCTION private.lf_rule_package_v1(p_at timestamptz) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE v_rules jsonb;
BEGIN
 SELECT coalesce(jsonb_object_agg(x.regla,jsonb_build_object('version',x.version,'hash',plataforma.nucleo_hash_paquete_v1(x.regla,x.version))),'{}'::jsonb)
 INTO v_rules FROM (SELECT r.regla,max(r.version) version
  FROM (SELECT 'GLOBAL' nodo UNION SELECT s.nucleo_nodo FROM private.lf_lifecycle_stages_v1 s
        WHERE EXISTS (SELECT 1 FROM plataforma.nucleo_nodos n WHERE n.codigo=s.nucleo_nodo)) nd
  CROSS JOIN LATERAL plataforma.nucleo_reglas_efectivas_v1(nd.nodo,p_at) r GROUP BY r.regla) x;
 RETURN jsonb_build_object('root','GLOBAL','at',p_at,'rules',v_rules,'hash',private.lf_sha256_jsonb_v1(v_rules));
END $fn$;

-- 2. Harness-owned facts (PIP data for the Núcleo). Values: true = proven, false = contradicted, null = undetermined.
CREATE FUNCTION public.lf_execution_facts_v1(p_execution_id text,p_stage text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE; cont jsonb; cur jsonb;
 cand private.lf_execution_pins_v1; val private.lf_execution_pins_v1; ev private.lf_execution_pins_v1; art private.lf_execution_pins_v1;
 scope private.lf_execution_pins_v1; d private.lf_harness_dispatch_v1; lease_live boolean; mode text; k text;
 pins_ok boolean := true; blocked_without_code integer; blocked integer; same_target integer; f jsonb := '{}'::jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_FACTS_V1','outcome','EXECUTION_NOT_FOUND','resolved','{}'::jsonb); END IF;
 IF p_stage IS NOT NULL THEN SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=p_stage; END IF;
 cont := public.lf_execution_continuation_decide_v1(p_execution_id);
 cur := private.lf_execution_cursor_v1(p_execution_id);
 cand := private.lf_execution_pin_current_v1(p_execution_id,'CANDIDATE');
 val := private.lf_execution_pin_current_v1(p_execution_id,'VALIDATION_RECEIPT');
 ev := private.lf_execution_pin_current_v1(p_execution_id,'EVALUATION_RECEIPT');
 art := private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT');
 scope := private.lf_execution_pin_current_v1(p_execution_id,'EFFECT_SCOPE');
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 x WHERE x.execution_id=p_execution_id AND x.status IN ('QUEUED','CLAIMED');
 lease_live := e.lease_expires_at IS NOT NULL AND e.lease_expires_at>clock_timestamp();
 mode := e.manifest->>'executor_mode';
 SELECT count(*) FILTER (WHERE NOT private.lf_step_is_clean_v1(e.operation_code,x.step_id,x.status)),
        count(*) FILTER (WHERE NOT private.lf_step_is_clean_v1(e.operation_code,x.step_id,x.status)
          AND coalesce(x.evidence_payload->>'blocking_code',x.evidence_payload#>>'{step_result,blocking_codes,0}','')='')
 INTO blocked,blocked_without_code FROM public.lf_operation_execution_steps x WHERE x.execution_id=p_execution_id;
 IF e.target_code IS NOT NULL THEN
  SELECT count(*) INTO same_target FROM public.lf_operation_execution x
  WHERE x.operation_code=e.operation_code AND x.target_code=e.target_code AND x.status='IN_PROGRESS';
 END IF;
 IF st.stage IS NOT NULL THEN
  FOREACH k IN ARRAY st.required_pins LOOP
   IF (private.lf_execution_pin_current_v1(p_execution_id,k)).seq IS NULL THEN pins_ok := false; END IF;
  END LOOP;
 END IF;
 f := jsonb_build_object(
  -- continuity and contract pinning
  'execution_pinned_required_contract_preserved',CASE WHEN cont->>'decision'='SUCCESSOR_REQUIRED' THEN false
    WHEN cont->>'decision'='SAME_EXECUTION' AND (private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET')).seq IS NOT NULL THEN true END,
  'recovery_cursor_and_revision_valid',CASE WHEN cont->>'decision'='SUCCESSOR_REQUIRED' THEN false
    WHEN cont->>'decision'='SAME_EXECUTION' AND (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NOT NULL THEN true END,
  'lot_durable_cursor_current',CASE WHEN cur IS NOT NULL AND (cur->>'required')::int>0 THEN true END,
  -- dispatch and single writer
  'recovery_single_writer_idempotent',CASE WHEN lease_live AND d.status='CLAIMED' AND d.claimed_by IS DISTINCT FROM e.lease_owner THEN false
    WHEN lease_live OR d.dispatch_id IS NOT NULL THEN true END,
  'next_eligible_step_dispatched',CASE WHEN lease_live OR (d.dispatch_id IS NOT NULL AND d.cursor_step IS NOT DISTINCT FROM cur->>'next_step') THEN true END,
  'authorized_executor_and_resume_bound',CASE WHEN d.status='CLAIMED' AND mode IS NOT NULL THEN d.lane=mode END,
  'queue_claim_atomic_valid',CASE WHEN d.status='CLAIMED' THEN true END,
  'terminal_or_blocker_claim_valid',CASE WHEN blocked_without_code>0 THEN false WHEN blocked>0 OR (cur->>'pending')::int=0 THEN true END,
  -- produced artifacts and receipts bound to the current candidate
  'durable_artifact_and_state_bound',CASE WHEN cand.seq IS NOT NULL OR art.seq IS NOT NULL THEN true END,
  'durable_readback_verified',CASE WHEN art.seq IS NULL OR art.pin_payload->>'readback_sha256' IS NULL THEN NULL
    ELSE art.pin_payload->>'readback_sha256'=art.pin_sha256 END,
  'effective_verdict_current_evidence',CASE WHEN ev.seq IS NULL OR cand.seq IS NULL THEN NULL ELSE ev.pin_payload->>'candidate_sha256'=cand.pin_sha256 END,
  'judgment_exact_subject_and_evidence_valid',CASE WHEN ev.seq IS NULL OR cand.seq IS NULL THEN NULL ELSE ev.pin_payload->>'candidate_sha256'=cand.pin_sha256 END,
  'invalidation_material_graph_propagated',CASE WHEN cand.seq IS NULL OR (val.seq IS NULL AND ev.seq IS NULL) THEN NULL
    ELSE coalesce(val.pin_payload->>'candidate_sha256'=cand.pin_sha256,true) AND coalesce(ev.pin_payload->>'candidate_sha256'=cand.pin_sha256,true) END,
  -- effect scope and identity
  'mutation_target_explicit_and_read_only_preserved',CASE WHEN scope.seq IS NULL THEN NULL
    ELSE scope.pin_sha256=private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e)) END,
  'canonical_task_identity_owner_unique',CASE WHEN same_target IS NULL THEN NULL WHEN e.status='IN_PROGRESS' THEN same_target=1 END,
  -- lifecycle layers and terminal readback
  'operation_lifecycle_layers_valid',CASE WHEN st.stage IS NULL THEN NULL ELSE pins_ok AND e.status=ANY(st.allowed_status) END,
  'operation_terminal_readback_valid',CASE WHEN e.status='COMPLETED' THEN (cur->>'pending')::int=0 END,
  -- runtime facts declared by the governed manifest
  'native_executor_mode',to_jsonb(mode),
  'openai_api_live',CASE WHEN mode IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN false END,
  'source_authority_supabase',true);
 RETURN jsonb_build_object('schema_version','LF_EXECUTION_FACTS_V1','outcome','RESOLVED','execution_id',p_execution_id,
  'stage',p_stage,'resolved',f,'resolved_count',(SELECT count(*) FROM jsonb_each(f) x WHERE x.value<>'null'::jsonb));
END $fn$;

-- 3. Transition check: merges Harness-owned facts before the Núcleo evaluation.
CREATE OR REPLACE FUNCTION public.lf_execution_transition_check_v1(p_execution_id text,p_stage text,p_event text,p_facts jsonb DEFAULT '{}'::jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $fn$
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
END $fn$;

REVOKE ALL ON FUNCTION public.lf_execution_facts_v1(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_execution_facts_v1(text,text) TO service_role;
REVOKE ALL ON FUNCTION public.lf_execution_transition_check_v1(text,text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_execution_transition_check_v1(text,text,text,jsonb) TO service_role;
REVOKE ALL ON FUNCTION private.lf_rule_package_v1(timestamptz) FROM PUBLIC,anon,authenticated;
COMMIT;
