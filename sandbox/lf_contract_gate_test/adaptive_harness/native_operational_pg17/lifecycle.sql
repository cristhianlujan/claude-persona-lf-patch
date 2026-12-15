-- Existing live lifecycle function definitions, read-only source projection.
-- Local PG17 sandbox only; no stub return values or live deployment.
SET check_function_bodies=off;
CREATE OR REPLACE FUNCTION private.lf_effect_scope_v1(p lf_operation_execution)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_build_object('operation_code',p.operation_code,'target_type',p.target_type,'target_code',p.target_code,
  'target_repo',p.target_repo,'target_path',p.target_path,'governed_caller_method',p.manifest->>'governed_caller_method') $function$;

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

CREATE OR REPLACE FUNCTION private.lf_execution_pin_current_v1(p_execution_id text, p_kind text, p_key text DEFAULT NULL::text)
 RETURNS private.lf_execution_pins_v1
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT p.* FROM private.lf_execution_pins_v1 p WHERE p.execution_id=p_execution_id AND p.pin_kind=p_kind
 AND (p_key IS NULL OR p.pin_key=p_key) ORDER BY p.seq DESC LIMIT 1 $function$;

CREATE OR REPLACE FUNCTION private.lf_execution_pins_append_only_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN RAISE EXCEPTION 'LF_EXECUTION_PIN_APPEND_ONLY'; END $function$;

CREATE OR REPLACE FUNCTION private.lf_operation_revision_material_v1(p_operation_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  r public.lf_operation_registry%rowtype;
BEGIN
  SELECT * INTO r FROM public.lf_operation_registry WHERE operation_code=p_operation_code;
  IF NOT FOUND THEN RAISE EXCEPTION 'LF_OPERATION_REVISION_TARGET_MISSING:%',p_operation_code; END IF;
  RETURN jsonb_build_object(
    'registry',to_jsonb(r)-ARRAY['status','lifecycle_state_code','version','notes','created_at','updated_at',
      'created_by_execution_id','updated_by_execution_id'],
    'contracts',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id',
      'updated_by_execution_id'] ORDER BY c.contract_code) FROM public.lf_operation_contracts c
      WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),
    'steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id',
      'updated_by_execution_id'] ORDER BY coalesce(s.execution_order,s.step_order),s.step_id)
      FROM public.lf_operation_step_contracts s
      WHERE s.operation_code=p_operation_code AND s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),
    'judges',coalesce((SELECT jsonb_agg(to_jsonb(j)-ARRAY['created_at','updated_at','created_by_execution_id',
      'updated_by_execution_id'] ORDER BY j.judge_code) FROM public.lf_operation_judges j
      WHERE j.operation_code=p_operation_code AND j.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),
    'router',coalesce((SELECT jsonb_agg(to_jsonb(a)-ARRAY['created_at','updated_at'] ORDER BY a.asset_type,a.action_code)
      FROM public.lf_router_action_registry a WHERE a.operation_code=p_operation_code AND a.status='ACTIVE'),'[]'::jsonb)
  );
END
$function$;

CREATE OR REPLACE FUNCTION private.lf_rule_package_v1(p_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_rules jsonb;
BEGIN
 SELECT coalesce(jsonb_object_agg(x.regla,jsonb_build_object('version',x.version,'hash',plataforma.nucleo_hash_paquete_v1(x.regla,x.version))),'{}'::jsonb)
 INTO v_rules FROM (SELECT r.regla,max(r.version) version
  FROM (SELECT 'GLOBAL' nodo UNION SELECT s.nucleo_nodo FROM private.lf_lifecycle_stages_v1 s
        WHERE EXISTS (SELECT 1 FROM plataforma.nucleo_nodos n WHERE n.codigo=s.nucleo_nodo)) nd
  CROSS JOIN LATERAL plataforma.nucleo_reglas_efectivas_v1(nd.nodo,p_at) r GROUP BY r.regla) x;
 RETURN jsonb_build_object('root','GLOBAL','at',p_at,'rules',v_rules,'hash',private.lf_sha256_jsonb_v1(v_rules));
END $function$;

CREATE OR REPLACE FUNCTION private.lf_sha256_jsonb_v1(p jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$ SELECT encode(sha256(convert_to(p::text,'UTF8')),'hex') $function$;

CREATE OR REPLACE FUNCTION private.lf_step_contract_set_v1(p_operation_code text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce(jsonb_object_agg(c.step_id,private.lf_sha256_jsonb_v1(jsonb_build_object('c',to_jsonb(c)-'created_at'-'updated_at'
   -'created_by_execution_id'-'updated_by_execution_id','j',(SELECT jsonb_agg(to_jsonb(b)-'created_at'-'updated_at'-'created_by_execution_id'
   -'updated_by_execution_id' ORDER BY b.judge_code) FROM public.lf_operation_step_judge_bindings b
   WHERE b.operation_code=c.operation_code AND b.step_id=c.step_id AND b.status='ACTIVE_ENFORCEMENT')))),'{}'::jsonb)
 FROM public.lf_operation_step_contracts c WHERE c.operation_code=p_operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT') $function$;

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

CREATE OR REPLACE FUNCTION private.lf_step_is_clean_v1(p_operation_code text, p_step_id text, p_status text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT bool_or(b.clean_result_value=p_status) FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code=p_operation_code AND b.step_id=p_step_id AND b.status='ACTIVE_ENFORCEMENT'),
  p_status IN ('STEP_CLEAN_PASS','STEP_PASS_WITH_EVIDENCE')) $function$;

CREATE OR REPLACE FUNCTION private.lf_step_stage_v1(p_operation_code text, p_step_id text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT s.stage FROM private.lf_operation_step_stages_v1 s WHERE s.operation_code=p_operation_code AND s.step_id=p_step_id),
  CASE WHEN p_step_id='init_execution' THEN 'E1' ELSE 'E4' END) $function$;

CREATE OR REPLACE FUNCTION public.lf_execution_continuation_decide_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
 IF rev.seq IS NULL THEN
  IF EXISTS(SELECT 1 FROM public.lf_operation_execution_steps x WHERE x.execution_id=p_execution_id AND x.step_id<>'init_execution') THEN
   -- Same earlier-pin adapter already used by lf_execution_admit_v1; no new authority.
   cur_rev:=NULL;
   IF to_regprocedure('public.lf_creator_pinned_revision_read_v1(text)') IS NOT NULL THEN
    BEGIN cur_rev:=public.lf_creator_pinned_revision_read_v1(p_execution_id);
    EXCEPTION WHEN OTHERS THEN cur_rev:=NULL; END;
   END IF;
   IF coalesce(cur_rev,'') !~ '^[0-9a-f]{64}$' THEN
    RETURN out||jsonb_build_object('decision','NOT_CONTINUABLE','code','HISTORICAL_ADMISSION_EVIDENCE_REQUIRED');
   END IF;
  END IF;
  RETURN out||jsonb_build_object('decision','ADMIT_REQUIRED','code','EXECUTION_NOT_PINNED');
 END IF;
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
END $function$;

CREATE OR REPLACE FUNCTION public.lf_execution_facts_v1(p_execution_id text, p_stage text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE; cont jsonb; cur jsonb;
 cand private.lf_execution_pins_v1; val private.lf_execution_pins_v1; ev private.lf_execution_pins_v1; art private.lf_execution_pins_v1;
 scope private.lf_execution_pins_v1; d private.lf_harness_dispatch_v1; lease_live boolean; mode text; k text;
 pins_ok boolean := true; same_target integer; f jsonb := '{}'::jsonb;
 lane0 text; owner_pin private.lf_execution_pins_v1; revision_pin private.lf_execution_pins_v1; step_pin private.lf_execution_pins_v1;
 cursor0 text; contract0 text; pin_contract0 text; claim_exact boolean; lease_bound boolean;
 dispatched boolean; executor_bound boolean; terminal_valid boolean; terminal_readback boolean;
 blocker0 jsonb; judge0 record; report0 jsonb; dispatch_reason text; owner_reason text; terminal_reason text;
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
 -- Distinguish durable dequeue evidence from executor and terminal authority.
 lane0:=private.lf_execution_lane_v1(p_execution_id);
 cursor0:=cur->>'next_step';
 owner_pin:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 revision_pin:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 step_pin:=private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET');
 contract0:=private.lf_step_contract_set_v1(e.operation_code)->>cursor0;
 pin_contract0:=step_pin.pin_payload->'steps'->>cursor0;
 claim_exact:=d.status='CLAIMED' AND d.operation_code=e.operation_code AND cursor0 IS NOT NULL
   AND d.cursor_step=cursor0 AND d.lane=lane0 AND lane0 IN ('GPT_NATIVE','CLAUDE_NATIVE')
   AND nullif(btrim(d.claimed_by),'') IS NOT NULL AND d.claimed_at IS NOT NULL AND d.claimed_at>=d.created_at;
 lease_bound:=lease_live AND nullif(btrim(e.lease_owner),'') IS NOT NULL AND e.lease_fence>0
   AND e.lease_owner=d.claimed_by;
 dispatch_reason:='DISPATCH_ACK_UNATTESTED';
 owner_reason:='NATIVE_OWNER_RECEIPT_UNATTESTED';
 terminal_reason:='TERMINAL_OR_BLOCKER_RETURN_UNATTESTED';
 IF d.status='CLAIMED' THEN
  IF d.operation_code IS DISTINCT FROM e.operation_code
    OR d.cursor_step IS DISTINCT FROM cursor0 OR cursor0 IS NULL
    OR d.lane IS DISTINCT FROM lane0 THEN
   dispatched:=false; dispatch_reason:='DISPATCH_CURSOR_OR_LANE_MISMATCH';
  ELSIF claim_exact IS TRUE AND lease_bound IS TRUE
    AND e.status='IN_PROGRESS' AND cont->>'decision'='SAME_EXECUTION'
    AND revision_pin.seq IS NOT NULL
    AND coalesce(contract0,'') ~ '^[0-9a-f]{64}$' AND pin_contract0=contract0 THEN
   -- The destination pulled the exact queue item and holds the corresponding
   -- live fenced lease. This is dequeue/dispatch evidence, not native identity.
   dispatched:=true; dispatch_reason:='EXACT_CLAIM_AND_FENCED_LEASE_READBACK';
  END IF;
  IF d.lane IS DISTINCT FROM lane0
     OR (lease_live AND e.lease_owner IS DISTINCT FROM d.claimed_by)
     OR (owner_pin.seq IS NOT NULL AND (owner_pin.pin_key IS DISTINCT FROM d.lane
          OR owner_pin.pin_payload->>'owner' IS DISTINCT FROM d.claimed_by)) THEN
   executor_bound:=false; owner_reason:='DISPATCH_OWNER_OR_LEASE_CONTRADICTED';
  END IF;
 END IF;
 -- Owner labels, lane and a lease are insufficient to attest the authenticated
 -- receiver and exact resume receipt. Leave unknown until the existing ledger
 -- has a qualified producer/occurrence binding; do not invent a positive.
 SELECT jsonb_build_object('step_id',x.step_id,'status',x.status,
   'blocking_code',coalesce(nullif(btrim(x.evidence_payload->>'blocking_code'),''),
    nullif(btrim(x.evidence_payload#>>'{step_result,blocking_codes,0}'),''),
    nullif(btrim(x.evidence_payload#>>'{blocking_codes,0}'),''),
    nullif(btrim(x.evidence_payload->>'code'),'')),
   'evidence_ref',x.evidence_ref)
 INTO blocker0 FROM public.lf_operation_execution_steps x WHERE x.execution_id=p_execution_id
 AND x.step_id=cursor0 AND x.status ~ '^(BLOCKED|RETURN_TO_)'
 ORDER BY x.observed_at DESC NULLS LAST LIMIT 1;
 IF e.status='COMPLETED' THEN
  SELECT j.required_steps,j.required_steps_pass,j.fail_count,j.blocked_count,j.judge_result
   INTO judge0 FROM public.v_lf_operation_execution_judge j WHERE j.execution_id=p_execution_id;
  IF coalesce((cur->>'required')::int,0)>0 THEN
   IF (cur->>'pending')::int>0 OR (judge0.judge_result IS NOT NULL AND
      (judge0.judge_result<>'PASS' OR judge0.required_steps_pass IS DISTINCT FROM judge0.required_steps
       OR judge0.required_steps IS DISTINCT FROM (cur->>'required')::bigint
       OR coalesce(judge0.fail_count,0)>0 OR coalesce(judge0.blocked_count,0)>0)) THEN
    terminal_readback:=false; terminal_valid:=false; terminal_reason:='TERMINAL_READBACK_CONTRADICTED';
   ELSIF e.completed_at IS NOT NULL AND (cur->>'pending')::int=0 AND judge0.judge_result='PASS'
    AND judge0.required_steps=(cur->>'required')::bigint AND judge0.required_steps_pass=judge0.required_steps
    AND judge0.fail_count=0 AND judge0.blocked_count=0 THEN
    terminal_readback:=true; terminal_reason:='TERMINAL_READBACK_PRESENT_RETURN_UNATTESTED';
   END IF;
  END IF;
 ELSIF blocker0 IS NOT NULL THEN
  IF blocker0->>'blocking_code' IS NULL OR nullif(btrim(blocker0->>'evidence_ref'),'') IS NULL THEN
   terminal_valid:=false; terminal_reason:='BLOCKER_EVIDENCE_INCOMPLETE';
  ELSE terminal_reason:='BLOCKER_READBACK_PRESENT_RETURN_UNATTESTED'; END IF;
 END IF;
 report0:=jsonb_build_object('execution_id',p_execution_id,'operation_code',e.operation_code,
   'cursor',cursor0,'operation_revision_pin_sha256',revision_pin.pin_sha256,
   'step_contract_sha256',contract0,'pinned_step_contract_sha256',pin_contract0,
   'dispatch',jsonb_build_object('dispatch_id',d.dispatch_id,'status',d.status,'cursor_step',d.cursor_step,
     'lane',d.lane,'claimed_by',d.claimed_by,'claimed_at',d.claimed_at,'claim_exact',claim_exact,'reason',dispatch_reason),
   'owner',jsonb_build_object('declared_lane',lane0,'owner_pin_sha256',owner_pin.pin_sha256,'lease_owner',e.lease_owner,
     'lease_fence',e.lease_fence,'lease_expires_at',e.lease_expires_at,'lease_bound',lease_bound,'reason',owner_reason),
   'terminal',jsonb_build_object('status',e.status,'completed_at',e.completed_at,'cursor_readback',cur,
     'canonical_terminal_readback',terminal_readback,'blocker',blocker0,'reason',terminal_reason),
   'occurrence_authority_verified',false,'fact_authority_verified',false,'evidence_registered',false);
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
  'next_eligible_step_dispatched',dispatched,
  'authorized_executor_and_resume_bound',executor_bound,
  'queue_claim_atomic_valid',CASE WHEN d.status='CLAIMED' THEN true END,
  'terminal_or_blocker_claim_valid',terminal_valid,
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
  'stage',p_stage,'continuity_readback',report0,'continuity_readback_sha256',private.lf_sha256_jsonb_v1(report0),'resolved',f,'resolved_count',(SELECT count(*) FROM jsonb_each(f) x WHERE x.value<>'null'::jsonb));
END $function$;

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

CREATE OR REPLACE FUNCTION public.lf_harness_continuity_sweep_v1(p_limit integer DEFAULT 500)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e record; cur jsonb; dec jsonb; blk_step text; blk_code text; cls text; items jsonb := '[]'::jsonb; counts jsonb := '{}'::jsonb;
BEGIN
 FOR e IN SELECT * FROM public.lf_operation_execution WHERE status='IN_PROGRESS'
   AND NOT EXISTS (SELECT 1 FROM private.lf_harness_execution_deprecation_v1 dx WHERE dx.execution_id=lf_operation_execution.execution_id)
   AND NOT EXISTS (SELECT 1 FROM private.lf_harness_execution_escalation_v1 ex WHERE ex.execution_id=lf_operation_execution.execution_id AND ex.resolved_at IS NULL)
   ORDER BY started_at LIMIT greatest(1,least(coalesce(p_limit,500),2000)) LOOP
  IF e.lease_owner IS NOT NULL AND e.lease_expires_at>clock_timestamp() THEN cls:='LEASE_LIVE'; cur:=NULL; dec:=NULL; blk_code:=NULL;
  ELSE
   cur := private.lf_execution_cursor_v1(e.execution_id);
   dec := public.lf_execution_continuation_decide_v1(e.execution_id);
   blk_step := NULL; blk_code := NULL;
   SELECT x.step_id,coalesce(x.evidence_payload->>'blocking_code',x.evidence_payload->>'code',x.status) INTO blk_step,blk_code
   FROM public.lf_operation_execution_steps x WHERE x.execution_id=e.execution_id
    AND (x.status ~ '^(BLOCKED|RETURN_TO_)' ) AND x.step_id=(cur->>'next_step') LIMIT 1;
   cls := CASE WHEN (cur->>'required')::int=0 THEN 'NO_STEP_CONTRACT'
    WHEN blk_step IS NOT NULL THEN 'BLOCKED_ACCREDITED'
    WHEN dec->>'code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED' THEN 'HISTORICAL_EVIDENCE_REQUIRED'
    WHEN (cur->>'pending')::int=0 THEN 'CLOSE_PENDING'
    WHEN dec->>'decision'='SUCCESSOR_REQUIRED' THEN 'SUCCESSOR_REQUIRED'
    ELSE 'RESUME_SAME_EXECUTION' END;
  END IF;
  counts := counts||jsonb_build_object(cls,coalesce((counts->>cls)::int,0)+1);
  items := items||jsonb_build_object('execution_id',e.execution_id,'operation_code',e.operation_code,'classification',cls,
   'next_step',cur->>'next_step','pending',(cur->>'pending')::int,'admitted',CASE WHEN dec IS NOT NULL THEN (private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).seq IS NOT NULL END,
   'continuity',dec->>'code','blocking_code',CASE WHEN cls='BLOCKED_ACCREDITED' THEN blk_code WHEN cls='HISTORICAL_EVIDENCE_REQUIRED' THEN dec->>'code' END,
   'lane',private.lf_execution_lane_v1(e.execution_id),
   'idle_hours',round(extract(epoch FROM clock_timestamp()-greatest(e.updated_at,e.started_at))/3600.0,1));
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTINUITY_SWEEP_V1','at',clock_timestamp(),'counts',counts,'items',items,
   'deprecated_excluded',(SELECT count(*) FROM private.lf_harness_execution_deprecation_v1 dx JOIN public.lf_operation_execution ex USING (execution_id) WHERE ex.status='IN_PROGRESS'),
   'escalated_excluded',(SELECT count(*) FROM private.lf_harness_execution_escalation_v1 es JOIN public.lf_operation_execution ex USING (execution_id) WHERE ex.status='IN_PROGRESS' AND es.resolved_at IS NULL));
END $function$;

CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_enqueue_v1(p_limit integer DEFAULT 500)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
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
END $function$;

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

CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(p_operation_code text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
BEGIN
  RETURN encode(extensions.digest(convert_to(private.lf_operation_revision_material_v1(p_operation_code)::text,'UTF8'),'sha256'),'hex');
END
$function$;
SET check_function_bodies=on;
CREATE TRIGGER trg_lf_execution_pins_append_only_v1 BEFORE UPDATE OR DELETE ON private.lf_execution_pins_v1 FOR EACH ROW EXECUTE FUNCTION private.lf_execution_pins_append_only_v1();
