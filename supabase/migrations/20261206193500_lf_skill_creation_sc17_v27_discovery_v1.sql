-- SC17: exact shared V2.7 gate, discovery and six active Skill Creator bindings.
-- DRAFT until exact revision, parity and qualification tests pass. Train authority only.
DO $guard$
DECLARE tr public.lf_operation_execution%ROWTYPE;
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
 AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_skill_creation_sc17_v27_discovery_v1 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$' FOR UPDATE;
 IF public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF') IS DISTINCT FROM '87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72'
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION','CREACION_SKILL_LF') IS DISTINCT FROM '790cde6bbdd0245bc453eb24b74a0ba8acbb089f886afb2e302d34dbd4e7f783'
 OR public.lf_qualification_current_v1('OPERATION','CREACION_SKILL_LF','87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72') IS DISTINCT FROM true
 OR md5(pg_get_functiondef('public.lf_creation_factory_trust_validation_v1(text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '8811f9620760110936fd41c7b620de59'
 OR to_regprocedure('public.lf_skill_v27_gate_packet_v1(text,text,jsonb)') IS NOT NULL
 OR to_regprocedure('public.lf_skill_v27_gate_validate_v1(text,text,jsonb)') IS NOT NULL
 THEN RAISE EXCEPTION 'SC17_LIVE_PREIMAGE_DRIFT'; END IF;
END $guard$;
-- SC17_GATE_BEGIN
CREATE OR REPLACE FUNCTION public.lf_skill_v27_gate_packet_v1(p_execution_id text,p_step_id text,p_evidence jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','public' AS $fn$
DECLARE
 e public.lf_operation_execution%ROWTYPE;
 par public.lf_operation_execution%ROWTYPE;
 b public.lf_operation_step_judge_bindings%ROWTYPE;
 v_order integer; v_ledger jsonb; v_design jsonb; v_plan jsonb; v_hash text; v_files jsonb;
 v_revision text; v_business text; v_prior jsonb; v_scope jsonb; v_packet jsonb; v_readback jsonb; v_write jsonb;
 v_policy constant text:='b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97';
 v_rubric constant text:='e257131557c15567ef6f63293f948e509761fcf13d8f16d679e9ebf38ddb2247';
BEGIN
 IF p_step_id NOT IN ('pre_write_execution_binding_gate','contract_judge') OR p_step_id IS NULL
 OR jsonb_typeof(p_evidence) IS DISTINCT FROM 'object' THEN
   RETURN jsonb_build_object('valid',false,'code','SKILL_V27_GATE_INPUT_INVALID');
 END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM 'CREACION_SKILL_LF' OR e.target_type IS DISTINCT FROM 'SKILL'
 OR e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.manifest#>>'{profile_handoff,source_execution_id}' IS DISTINCT FROM e.created_by_execution_id
 OR e.target_path !~ '^skills/[a-z0-9][a-z0-9_-]*$'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_EXECUTION_INVALID'); END IF;
 SELECT * INTO par FROM public.lf_operation_execution WHERE execution_id=e.created_by_execution_id;
 v_business:=par.manifest#>>'{router_profile_handoff,business}';
 IF NOT FOUND OR par.target_code IS DISTINCT FROM 'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
 OR par.status IS DISTINCT FROM 'IN_PROGRESS' OR par.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
 OR par.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM 'PROGRAMACION'
 OR coalesce(v_business,'') NOT IN ('LF','SALY')
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_PARENT_INVALID'); END IF;
 SELECT * INTO b FROM public.lf_operation_step_judge_bindings WHERE operation_code=e.operation_code AND step_id=p_step_id AND status='ACTIVE_ENFORCEMENT';
 IF NOT FOUND OR NOT coalesce(b.required_evidence_keys?'skill_v27_receipt',false)
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_step_contracts c WHERE c.operation_code=e.operation_code AND c.step_id=p_step_id AND c.status='ACTIVE' AND c.step_order=b.step_order AND c.required_evidence_keys?'skill_v27_receipt')
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_BINDING_NOT_ACTIVE'); END IF;
 SELECT coalesce(execution_order,step_order) INTO v_order FROM public.lf_operation_steps WHERE operation_code=e.operation_code AND step_id=p_step_id AND active;
 IF v_order IS NULL OR EXISTS(
 SELECT 1 FROM public.lf_operation_steps s
 LEFT JOIN public.lf_operation_step_judge_bindings pb ON pb.operation_code=s.operation_code AND pb.step_id=s.step_id AND pb.step_order=s.step_order AND pb.status='ACTIVE_ENFORCEMENT'
 WHERE s.operation_code=e.operation_code AND s.active AND s.required AND coalesce(s.execution_order,s.step_order)<v_order
 AND (SELECT count(*) FROM public.lf_operation_execution_steps es WHERE es.execution_id=p_execution_id AND es.step_id=s.step_id AND es.step_order=s.step_order AND es.status=pb.clean_result_value AND jsonb_typeof(es.evidence_payload)='object')<>1)
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_PREDECESSOR_NOT_CLEAN'); END IF;
 SELECT coalesce(jsonb_object_agg(es.step_id,jsonb_build_object('ref',es.evidence_ref,'status',es.status,'payload',es.evidence_payload)),'{}'::jsonb) INTO v_ledger
 FROM public.lf_operation_execution_steps es JOIN public.lf_operation_steps s ON s.operation_code=e.operation_code AND s.step_id=es.step_id AND s.step_order=es.step_order
 WHERE es.execution_id=p_execution_id AND s.active AND coalesce(s.execution_order,s.step_order)<v_order
 AND es.step_id IN ('repo_inventory_full','intake','classification','generic_vs_specific','research_pack','research_to_rules_matrix','decision_matrix','canonical_design','contract_read','compatibility','rubric','sandbox','manifest','rule_trace','pre_write_execution_binding_gate','github_write','github_readback','evidence_log');
 v_design:=v_ledger#>'{canonical_design,payload,canonical_design_done}';
 v_files:=v_design#>'{candidate,files}';
 v_revision:=v_design->>'source_revision';
 IF jsonb_typeof(v_files) IS DISTINCT FROM 'object' OR coalesce(v_revision,'') !~ '^[a-f0-9]{40}$'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_DESIGN_MISSING'); END IF;
 IF p_step_id='pre_write_execution_binding_gate' THEN
   v_plan:=p_evidence->'write_plan'; v_hash:=p_evidence->>'write_plan_hash';
 ELSE
   v_plan:=v_ledger#>'{pre_write_execution_binding_gate,payload,write_plan}';
   v_hash:=v_ledger#>>'{pre_write_execution_binding_gate,payload,write_plan_hash}';
   v_prior:=v_ledger#>'{pre_write_execution_binding_gate,payload,skill_v27_receipt,receipt}';
   IF v_prior->>'decision' IS DISTINCT FROM 'SIN_BLOQUEO_EN_PUERTA_CANDIDATA'
   OR v_prior->>'execution_id' IS DISTINCT FROM p_execution_id OR v_prior->>'step_id' IS DISTINCT FROM 'pre_write_execution_binding_gate'
   OR v_prior->>'policy_hash' IS DISTINCT FROM v_policy OR coalesce(v_prior->>'receipt_hash','') !~ '^[a-f0-9]{64}$'
   THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_PREWRITE_RECEIPT_REQUIRED'); END IF;
 END IF;
 IF jsonb_typeof(v_plan) IS DISTINCT FROM 'array' OR coalesce(v_hash,'') !~ '^[a-f0-9]{64}$'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_PLAN_INVALID'); END IF;
 IF jsonb_array_length(v_plan)<1 OR v_hash IS DISTINCT FROM encode(extensions.digest(convert_to(v_plan::text,'UTF8'),'sha256'),'hex')
 OR v_design#>'{candidate,write_plan}' IS DISTINCT FROM v_plan OR v_design#>>'{candidate,write_plan_hash}' IS DISTINCT FROM v_hash
 OR v_ledger#>>'{sandbox,payload,exact_candidate_revision}' IS DISTINCT FROM v_hash
 OR (SELECT count(*) FROM jsonb_object_keys(v_files))<>jsonb_array_length(v_plan)
 OR (SELECT count(DISTINCT x->>'path') FROM jsonb_array_elements(v_plan) x)<>jsonb_array_length(v_plan)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plan) x
 WHERE jsonb_typeof(x) IS DISTINCT FROM 'object' OR coalesce(x->>'path','') NOT LIKE e.target_path||'/%'
 OR position('..' in coalesce(x->>'path',''))>0 OR position('//' in coalesce(x->>'path',''))>0
 OR jsonb_typeof(v_files->substring(x->>'path' from length(e.target_path)+2)) IS DISTINCT FROM 'string'
 OR x->>'sha256' IS DISTINCT FROM encode(extensions.digest(convert_to(v_files->>substring(x->>'path' from length(e.target_path)+2),'UTF8'),'sha256'),'hex'))
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_CANDIDATE_PLAN_DRIFT'); END IF;
 IF p_step_id='contract_judge' THEN
   v_write:=v_ledger#>'{github_write,payload}';v_readback:=v_ledger#>'{github_readback,payload}';
   IF v_write->>'repo' IS DISTINCT FROM e.target_repo OR v_readback->>'repo' IS DISTINCT FROM e.target_repo
   OR coalesce(v_write->>'commit_sha','') !~ '^[a-f0-9]{40}$' OR v_readback->>'commit_sha' IS DISTINCT FROM v_write->>'commit_sha'
   OR v_write->>'write_plan_hash' IS DISTINCT FROM v_hash OR v_readback->>'write_plan_hash' IS DISTINCT FROM v_hash
   OR v_readback->>'sha_match_status' IS DISTINCT FROM 'PASS'
   OR jsonb_typeof(v_write->'written_files') IS DISTINCT FROM 'array' OR jsonb_typeof(v_readback->'readback_files') IS DISTINCT FROM 'array'
   THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_POSTWRITE_BINDING_INVALID'); END IF;
   IF jsonb_array_length(v_write->'written_files')<>jsonb_array_length(v_plan) OR jsonb_array_length(v_readback->'readback_files')<>jsonb_array_length(v_plan)
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plan) p WHERE NOT EXISTS(
     SELECT 1 FROM jsonb_array_elements(v_write->'written_files') w JOIN jsonb_array_elements(v_readback->'readback_files') r ON w->>'path'=r->>'path' AND w->>'file_sha'=r->>'file_sha'
     WHERE p->>'path'=w->>'path' AND p->>'sha256'=w->>'content_sha256' AND p->>'sha256'=r->>'content_sha256'
       AND w->>'file_sha' ~ '^[a-f0-9]{40}$'))
   THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_POSTWRITE_CONTENT_DRIFT'); END IF;
 END IF;
 v_scope:=jsonb_build_object('execution_id',p_execution_id,'operation_code',e.operation_code,'step_id',p_step_id,'business',v_business,
 'candidate',jsonb_build_object('target_code',e.target_code,'write_plan_hash',v_hash,'source_revision',v_revision),
 'scope_ref','supabase://public/lf_operation_execution/'||p_execution_id||'/'||p_step_id,
 'policy_revision',v_policy,'prior_prewrite_receipt',v_prior);
 v_packet:=jsonb_build_object('schema_version','LF_SKILL_V27_DB_PACKET_CANDIDATE_V1','scope',v_scope,'parent_execution_id',e.created_by_execution_id,
 'repository',e.target_repo,'target_path',e.target_path,'workflow_ref',e.target_repo||'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main',
 'policy_hash',v_policy,'rubric_sha256',v_rubric,'write_plan',v_plan,'ledger',v_ledger,
 'policy_binding',jsonb_build_object('judge_code',b.judge_code,'status',b.status,'required_evidence_keys',b.required_evidence_keys,'step_order',b.step_order),
 'execution_binding',jsonb_build_object('execution_id',e.execution_id,'target_code',e.target_code,'target_path',e.target_path,'manifest',e.manifest,'parent_business',v_business));
 RETURN jsonb_build_object('valid',true,'packet',v_packet,'packet_sha256',encode(extensions.digest(convert_to(v_packet::text,'UTF8'),'sha256'),'hex'));
END $fn$;
REVOKE ALL ON FUNCTION public.lf_skill_v27_gate_packet_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_v27_gate_packet_v1(text,text,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.lf_skill_v27_gate_validate_v1(p_execution_id text,p_step_id text,p_evidence jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','public' AS $fn$
DECLARE
 v_env jsonb:=p_evidence->'skill_v27_receipt';v_rec jsonb;v_raw jsonb;v_j jsonb;v_packet jsonb;v_ids text[];v_results jsonb;v_rows jsonb;
BEGIN
 IF jsonb_typeof(v_env) IS DISTINCT FROM 'object' THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_RECEIPT_REQUIRED'); END IF;
 v_packet:=public.lf_skill_v27_gate_packet_v1(p_execution_id,p_step_id,p_evidence);
 IF v_packet->'valid' IS DISTINCT FROM 'true'::jsonb THEN RETURN v_packet; END IF;
 IF v_env->>'schema_version' IS DISTINCT FROM 'LF_SKILL_V27_OIDC_RECEIPT_CANDIDATE_V1'
 OR v_env->>'source' IS DISTINCT FROM 'EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE'
 OR v_env->>'execution_id' IS DISTINCT FROM p_execution_id OR v_env->>'step_id' IS DISTINCT FROM p_step_id
 OR v_env->>'parent_execution_id' IS DISTINCT FROM v_packet#>>'{packet,parent_execution_id}'
 OR v_env->>'repository' IS DISTINCT FROM v_packet#>>'{packet,repository}' OR v_env->>'workflow_ref' IS DISTINCT FROM v_packet#>>'{packet,workflow_ref}'
 OR coalesce(v_env->>'workflow_sha','') !~ '^[a-f0-9]{40}$' OR coalesce(v_env->>'run_id','') !~ '^[1-9][0-9]{4,19}$'
 OR v_env->>'packet_sha256' IS DISTINCT FROM v_packet->>'packet_sha256'
 OR v_env->>'rubric_sha256' IS DISTINCT FROM v_packet#>>'{packet,rubric_sha256}'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_TRANSPORT_BINDING_INVALID'); END IF;
 v_rec:=v_env->'receipt';v_raw:=v_env->'raw';v_j:=v_raw->'judgment';v_results:=v_rec->'required_results';v_rows:=v_j->'resultados';
 IF jsonb_typeof(v_rec) IS DISTINCT FROM 'object' OR jsonb_typeof(v_raw) IS DISTINCT FROM 'object'
 OR v_rec->>'schema_version' IS DISTINCT FROM 'LF_SKILL_V27_RECEIPT_CANDIDATE_V1'
 OR v_rec->>'execution_id' IS DISTINCT FROM p_execution_id OR v_rec->>'step_id' IS DISTINCT FROM p_step_id
 OR v_rec->>'policy_hash' IS DISTINCT FROM v_packet#>>'{packet,policy_hash}'
 OR v_rec->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 OR v_raw->>'request_hash' IS DISTINCT FROM v_rec->>'request_hash'
 OR v_j->>'schema_version' IS DISTINCT FROM 'LF_SPECIALIST_JUDGMENT_V1' OR v_j->>'codigo' IS DISTINCT FROM 'JUDGE_CONTRATO_SKILL_LF'
 OR v_j->>'candidato_hash' IS DISTINCT FROM v_rec->>'candidate_hash'
 OR EXISTS(SELECT 1 FROM unnest(ARRAY['receipt_hash','record_hash','candidate_hash','request_hash','raw_hash','evidence_snapshot_hash']) k WHERE coalesce(v_rec->>k,'') !~ '^[a-f0-9]{64}$')
 OR jsonb_typeof(v_results) IS DISTINCT FROM 'array' OR jsonb_typeof(v_rows) IS DISTINCT FROM 'array'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_RECEIPT_INVALID'); END IF;
 v_ids:=CASE WHEN p_step_id='pre_write_execution_binding_gate' THEN ARRAY['SKL-I01.01','SKL-I01.02','SKL-R01.01','SKL-D01.01','SKL-D01.02','SKL-C01.01','SKL-F01.01','SKL-P01.01','SKL-A01.01','SKL-T01.01'] ELSE ARRAY['SKL-T01.02','SKL-T01.03'] END;
 IF jsonb_array_length(v_results)<>cardinality(v_ids) OR jsonb_array_length(v_rows)<>cardinality(v_ids)
 OR EXISTS(SELECT 1 FROM unnest(v_ids) i WHERE (SELECT count(*) FROM jsonb_array_elements(v_results) r WHERE r->>'criterion_id'=i AND r->>'obligation_id'=i||'::ACTUAL')<>1
 OR (SELECT count(*) FROM jsonb_array_elements(v_rows) j WHERE j->>'obligacion_id'=i||'::ACTUAL')<>1)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_results) r WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_rows) j WHERE j->>'obligacion_id'=r->>'obligation_id' AND j->>'veredicto'=r->>'verdict' AND nullif(btrim(j->>'motivo'),'') IS NOT NULL))
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_CRITERION_COVERAGE_INVALID'); END IF;
 IF v_rec->>'decision' IS DISTINCT FROM 'SIN_BLOQUEO_EN_PUERTA_CANDIDATA' OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_results) r WHERE r->>'verdict' IS DISTINCT FROM 'PASS')
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_JUDGMENT_NOT_CLEAN','results',v_results); END IF;
 IF p_step_id='contract_judge' AND v_rec->>'candidate_hash' IS DISTINCT FROM v_packet#>>'{packet,scope,prior_prewrite_receipt,candidate_hash}'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_PRIOR_CANDIDATE_DRIFT'); END IF;
 RETURN jsonb_build_object('valid',true,'code','SKILL_V27_RECEIPT_VERIFIED','receipt_hash',v_rec->>'receipt_hash','packet_sha256',v_packet->>'packet_sha256');
END $fn$;
REVOKE ALL ON FUNCTION public.lf_skill_v27_gate_validate_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_v27_gate_validate_v1(text,text,jsonb) TO service_role;

-- Scope exact: only skill creation and only the existing gate bindings opt in.
-- The original structural checks still run. A clean semantic receipt becomes a prerequisite
-- to deriving the existing gate's assertions; no Cards or other operation changes.
DO $patch$
DECLARE f text; anchor text; replacement text;
BEGIN
 f:=pg_get_functiondef('public.lf_creation_factory_trust_validation_v1(text,text,jsonb)'::regprocedure);
 IF md5(f) IS DISTINCT FROM '8811f9620760110936fd41c7b620de59' THEN RAISE EXCEPTION 'SC17_TRUST_PREIMAGE_DRIFT'; END IF;
 anchor:='  if jsonb_array_length(v_hard)>0 then';
 replacement:=$new$  if e.operation_code='CREACION_SKILL_LF' and p_step_id in ('pre_write_execution_binding_gate','contract_judge')
     and b.required_evidence_keys?'skill_v27_receipt' then
    v_expertise:=public.lf_skill_v27_gate_validate_v1(p_execution_id,p_step_id,p_evidence_payload);
    if v_expertise->'valid' is distinct from 'true'::jsonb then
      v_hard:=v_hard||jsonb_build_array(coalesce(v_expertise->>'code','SKILL_V27_RECEIPT_INVALID'));
    end if;
  end if;

  if e.operation_code='CREACION_SKILL_LF' and p_step_id in ('github_write','github_readback','close')
     and exists(select 1 from public.lf_operation_step_judge_bindings sb where sb.operation_code=e.operation_code
       and sb.step_id='pre_write_execution_binding_gate' and sb.status='ACTIVE_ENFORCEMENT' and sb.required_evidence_keys?'skill_v27_receipt') then
    if not exists(select 1 from public.lf_operation_execution_steps se where se.execution_id=p_execution_id
       and se.step_id='pre_write_execution_binding_gate' and se.status='STEP_CLEAN_PASS'
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,decision}'='SIN_BLOQUEO_EN_PUERTA_CANDIDATA'
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,execution_id}'=p_execution_id
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,receipt_hash}' ~ '^[a-f0-9]{64}$') then
      v_hard:=v_hard||jsonb_build_array('SKILL_V27_PREWRITE_RECEIPT_REQUIRED');
    end if;
    if p_step_id='close' and not exists(select 1 from public.lf_operation_execution_steps se where se.execution_id=p_execution_id
       and se.step_id='contract_judge' and se.status='STEP_CLEAN_PASS'
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,decision}'='SIN_BLOQUEO_EN_PUERTA_CANDIDATA'
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,execution_id}'=p_execution_id
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,receipt_hash}' ~ '^[a-f0-9]{64}$') then
      v_hard:=v_hard||jsonb_build_array('SKILL_V27_FINAL_RECEIPT_REQUIRED');
    end if;
  end if;

  if jsonb_array_length(v_hard)>0 then$new$;
 IF length(f)-length(replace(f,anchor,''))<>length(anchor) THEN RAISE EXCEPTION 'SC17_TRUST_ANCHOR_DRIFT'; END IF;
 f:=replace(f,anchor,replacement);
 EXECUTE f;
END $patch$;
-- SC17_GATE_END
-- SC17_BINDINGS_BEGIN
DO $bindings$
DECLARE tr public.lf_operation_execution%ROWTYPE; p record; n int; op constant text:='CREACION_SKILL_LF';
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
 AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code='20261206193500_lf_skill_creation_sc17_v27_discovery_v1' AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$' FOR UPDATE;
 FOR p IN SELECT * FROM jsonb_to_recordset($patches$[{"step_id":"repo_inventory_full","old_keys":["repo_inventory_read","step_result","blocking_codes"],"new_keys":["repo_inventory_read","step_result","blocking_codes","discovery_snapshot","discovery_runner_binding"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Define required functional capabilities and meaningful synonyms before choosing implementation. Use discovery_request.capabilities [{id,need,terms}]. Submit this step alone via the existing native runner; it reads pinned Git skills, profiles, scripts, services, migrations, sandbox and the catalog. Do not certify semantic completeness or operational status from matches. Refine excessive searches; never treat a partial search as complete.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"generic_vs_specific","old_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification","naming_validated"],"new_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification","naming_validated","discovery_assessment_receipt"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Read persisted discovery_snapshot and every material hit. reuse_assessment must bind execution_id,revision,snapshot_sha256 and contain one decision per capability and one assessment per hit: hit_id,readback_ref,fit FIT/PARTIAL/INCOMPATIBLE,finding,validation_ref,claims_operational. Decide REUSE/ADAPT/NEW with evidence. The existing runner and Edge derive the assessment receipt. A new implementation requires evidence for rejecting all compatible candidates.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"rubric","old_keys":["rubric_scored","step_result","blocking_codes"],"new_keys":["rubric_scored","step_result","blocking_codes","initial_evaluation","correction_or_clean_evidence"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Build cases and an initial differentiated same-LLM evaluation, with obligations, results and findings. If a finding exists, repair its generating cause, freeze the new candidate and repeat the original cases and criteria unchanged. If no finding, provide the initial clean evidence; do not invent a repair.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"sandbox","old_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"new_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision","test_matrix","mutation_receipts"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Execute actual candidate cases, not only descriptions. test_matrix maps obligations to positive, negative, boundary and adversarial cases. mutation_receipts is {candidate_revision,cases:[actual executed mutation results]}; bind exact_candidate_revision to write_plan_hash. State limits; fixtures are not real admission or invocation.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"pre_write_execution_binding_gate","old_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"new_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes","skill_v27_receipt"],"old_output":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"new_output":{"step_result":"PASS|BLOCKED","blocking_codes":[],"sc17":{"engine":"V2.7","guidance":"After all prior steps are clean, submit this step alone with skill_v27_mode PREPARE through the existing native Issue/OIDC route. Read the existing profile-native-continuation.json artifact, its exact request and material. Same GPT_NATIVE/CLAUDE_NATIVE acts as differentiated judge and produces complete LF_SPECIALIST_JUDGMENT_V1 RAW. Submit the same gate with skill_v27_mode SUBMIT and skill_v27_native_judgment {request_hash,judgment}. Do not submit derived receipts or assertions. No Git write before clean server readback. If FAIL/REVIEW/BLOCKED repair cause or missing evidence and re-evaluate; no threshold reduction.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"contract_judge","old_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"new_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs","skill_v27_receipt"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Use same PREPARE/SUBMIT method for the final two V2.7 criteria, with clean previous gate receipt, exact Git commit/file-content readback and lifecycle evidence. Same judge, no new model. Documentary pass does not imply promotion, catalog READY, association, real invocation or A05/A08/A10. Do not close without integral acceptance.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}}]$patches$::jsonb) AS x(step_id text,old_keys jsonb,new_keys jsonb,old_output jsonb,new_output jsonb) LOOP
   UPDATE public.lf_operation_step_contracts SET required_evidence_keys=p.new_keys,output_payload=p.new_output,updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
   WHERE operation_code=op AND step_id=p.step_id AND status='ACTIVE' AND required_evidence_keys=p.old_keys AND output_payload=p.old_output;
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC17_CONTRACT_PREIMAGE:%',p.step_id; END IF;
   UPDATE public.lf_operation_step_judge_bindings SET required_evidence_keys=p.new_keys,updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
   WHERE operation_code=op AND step_id=p.step_id AND status='ACTIVE_ENFORCEMENT' AND required_evidence_keys=p.old_keys;
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC17_BINDING_PREIMAGE:%',p.step_id; END IF;
 END LOOP;
 UPDATE public.lf_operation_judges SET judge_sha='478ebe922a1182de2d8823ebb07a1164073f2b71',updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
 WHERE operation_code=op AND judge_code='JUDGE_CONTRATO_SKILL_LF' AND status='ACTIVE_ENFORCEMENT' AND judge_sha='825a4368d3ddfec20bb2cab392563d8a392d1845'
 AND result_values='{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"}'::jsonb;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC17_JUDGE_PREIMAGE'; END IF;
 IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 THEN RAISE EXCEPTION 'SC17_NEW_REVISION_DRIFT:%',public.lf_operation_revision_sha256_v1(op); END IF;

END $bindings$;
-- SC17_BINDINGS_END
-- SC17_REQUALIFICATION_BEGIN
DO $requal$
DECLARE tr public.lf_operation_execution%ROWTYPE; op constant text:='CREACION_SKILL_LF'; n int; c record; fp text; sr text; eid text; result jsonb; qid uuid; sid uuid; foreign_before jsonb; foreign_after jsonb;
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
 AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code='20261206193500_lf_skill_creation_sc17_v27_discovery_v1' AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$' FOR UPDATE;
 IF coalesce(tr.manifest->>'head_sha','') !~ '^[0-9a-f]{40}$' OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM '790cde6bbdd0245bc453eb24b74a0ba8acbb089f886afb2e302d34dbd4e7f783'
 OR public.lf_qualification_current_v1('OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS DISTINCT FROM false
 OR md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM 'e59e4204606243e5c7d51354c414deb8'
 OR md5(pg_get_functiondef('public.lf_operation_requalification_bootstrap_v1(text,text,text,text,text,text,text)'::regprocedure)) IS DISTINCT FROM '19ed5446c3bf9ebc0ae9c8a068856635'
 OR md5(pg_get_functiondef('public.lf_run_operation_qualification_v1(text,text)'::regprocedure)) IS DISTINCT FROM 'ecd049a3950ff6226acae41e8e425731'
 OR md5(pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure)) IS DISTINCT FROM 'fe08a25c8e3c023d7181194d2dfdee0d'
 THEN RAISE EXCEPTION 'SC17_REQUAL_PREIMAGE_DRIFT'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_before FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
-- SC17_REBIND_BEGIN
 UPDATE public.lf_test_suite_cases SET metadata=jsonb_set(metadata||jsonb_build_object('sc17_previous_revision_binding',metadata->'sc12_revision_binding'),'{sc12_revision_binding}',(metadata->'sc12_revision_binding')||jsonb_build_object('revision_sha256','a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60','sc17_delta_evidence',$ev${"kind":"SC17_PG17_SHARED_ENGINE_GATE_DELTA","source_pr":5127,"head":"489518fdf207e05c3d36ee0af038920af9f6769f","ci_run_id":"47691091556","ci_job_id":"146213492993","old_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","new_revision":"a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60","shared_judge_tests":225,"pg17_gate_cases":17,"parser_tests":47,"deno_tests":69,"policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97","historical_diagnostic_receipt":"bc8421c83cd0fa53504f8910c43fcc4dc76ce8dc84b811bcb3c2c0270c6f31c3","scope":"ISOLATED_PG17_AND_NATIVE_TRANSPORT_FIXTURES; no actual skill invocation, no lifecycle acceptance","sc17_exact_binding_replay":{"head":"9c195dd0b6217a06ebf9c1c4013fb55d244d5685","run":"47692403351","job":"146217638839","qualification_probes":20,"scoped_bindings":6,"discovery_searches":12,"discovery_hits":9,"discovery_bytes":8099,"ocr_p0_blob":"66afdae222e9a071efe0c52ac5d7997e5ebd9a61","factory_blob":"d07ef95735a9425ec9630602f67a327ae5379c8f","scope":"ISOLATED_PG17 + REAL_REPO_GIT_DISCOVERY; NOT_LIVE_QUALIFICATION_OR_INVOCATION"}}$ev$::jsonb)),
 updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
 WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code IN ('A01','A02','A03','A04','A06','A07','A09') AND status='CANDIDATO' AND input_payload->>'probe_code'='SKILL_FACTORY_ACCEPTANCE_CASE'
 AND metadata#>>'{sc12_revision_binding,revision_sha256}'='87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72' AND metadata#>>'{sc12_revision_binding,result}'='PASS'
 AND metadata#>>'{sc12_revision_binding,guard_md5}'='f971dce47692f8b83279cffe8884023c'
 AND metadata#>>'{sc12_revision_binding,contract_sha}'='4969d85792ac42fab66672d7b99c8de809297408'
 AND NOT metadata?'sc17_previous_revision_binding';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>7 THEN RAISE EXCEPTION 'SC17_REQUAL_CASE_COUNT:%',n; END IF;
-- SC17_REBIND_END
-- SC17_PROBE_CHECK_BEGIN
 n:=0;
 FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND status='CANDIDATO' ORDER BY test_order LOOP
 IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60')->>'passed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC17_NEW_REVISION_CASE_FAILED:%',c.test_code; END IF;
 IF c.test_code LIKE 'A%' THEN
 IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,'87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72')->>'passed' IS DISTINCT FROM 'false' OR public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,repeat('a',64))->>'passed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC17_REVISION_BYPASS:%',c.test_code; END IF;
 END IF; n:=n+1; RAISE NOTICE 'PASS SC17_REQUAL_CASE %',c.test_code;
 END LOOP; IF n<>20 THEN RAISE EXCEPTION 'SC17_REQUAL_TOTAL_CASE_COUNT:%',n; END IF;
-- SC17_PROBE_CHECK_END
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op); sr:=public.lf_test_suite_revision_sha256_v1('TS-SKILL-OP-CREATE-V1');
 IF fp IS NOT DISTINCT FROM '790cde6bbdd0245bc453eb24b74a0ba8acbb089f886afb2e302d34dbd4e7f783' THEN RAISE EXCEPTION 'SC17_SUITE_FINGERPRINT_NOT_RENEWED'; END IF;
 eid:='EXEC-SKILL-SC17-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(eid,op,'SKILL_CREATE',encode(extensions.digest(convert_to(eid||'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'||fp||tr.execution_id,'UTF8'),'sha256'),'hex'),eid,eid,tr.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM eid OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED' OR result->>'revision_sha256' IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60' OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL THEN RAISE EXCEPTION 'SC17_REQUAL_FAILED:%',result; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op AND q.revision_sha256='a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60' AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code='TS-SKILL-OP-CREATE-V1' AND s.status='PASSED' AND s.tests_total=20 AND s.tests_passed=20 AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0 AND s.metadata->>'suite_revision_sha256'=sr)
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>20
 OR EXISTS(SELECT 1 FROM public.lf_test_suite_cases sc WHERE sc.suite_code='TS-SKILL-OP-CREATE-V1' AND sc.status='CANDIDATO' AND NOT EXISTS(SELECT 1 FROM public.lf_test_runs t WHERE t.suite_run_id=sid AND t.execution_id=eid AND t.test_code=sc.test_code AND t.status='PASS' AND t.actual_output->'passed'='true'::jsonb AND t.actual_output->>'status_override' IS NULL AND t.input_payload=sc.input_payload AND t.expected_output=sc.expected_output))
 OR public.lf_qualification_current_v1('OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS NOT TRUE THEN RAISE EXCEPTION 'SC17_REQUAL_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_after FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 IF foreign_after IS DISTINCT FROM foreign_before THEN RAISE EXCEPTION 'SC17_FOREIGN_RECEIPTS_DRIFT'; END IF;
 PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
 RAISE NOTICE 'PASS SC17_REQUAL_ONLY_CREACION_SKILL_LF %',qid;
END $requal$;

-- Learning record remains a candidate until the operational replay is verified.
DO $ekb$
BEGIN
 IF public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF') IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 OR public.lf_qualification_current_v1('OPERATION','CREACION_SKILL_LF','a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS DISTINCT FROM true THEN RAISE EXCEPTION 'SC17_EKB_QUALIFICATION_REQUIRED'; END IF;
-- SC17_EKB_BEGIN

 IF EXISTS(SELECT 1 FROM public.lf_error_knowledge WHERE codigo='LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001') THEN RAISE EXCEPTION 'SC17_EKB_DUPLICATE'; END IF;
 INSERT INTO public.lf_error_knowledge
 (id,codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,primera_vez,ultima_vez,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref,created_at,updated_at)
 VALUES (gen_random_uuid(),'LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001','GOVERNANCE_JUDGE',
 'Investigación de capacidades incompleta aceptada por Skill Creator',
 'UI_VISIBLE_TEXT_CHECK: la investigación histórica omitió OCR P0 pese a 37 pasos limpios. El candidato original sigue abierto.',
 'Inventario por activos y checks de presencia no reconciliaban capacidades, fuentes, decisiones y criterios materiales de reutilización.',
 'CAPABILITY_DISCOVERY_OMISSION_AND_PRESENCE_ONLY_PASS',
 'Buscar por capacidad en repositorio y catálogo, evaluar cada hit, decidir REUSE/ADAPT/NEW y exigir juicio material V2.7 del mismo LLM con gate antes de escribir y verificación posterior; reparar causa y repetir los criterios originales.',
 'PR #5127: 225/225 pruebas de motor; 17/17 gate SQL, 47/47 parser, 69/69 Deno; 20/20 probes y 12 búsquedas reales con 9 hits. Evaluación histórica BLOQUEO_ACCION. Pendiente replay gobernado y recibos LF/SALY; no implica cierre A05/A08/A10.',
 'HIGH',1,'2026-12-06 16:26:57+00',clock_timestamp(),'SKILL_CREATOR_SC17','#5127','CANDIDATE_REPAIRED_TESTED',
 'EXEC-SKILL-6A2E32AE7AB4DCED; diagnóstico bc8421c83cd0fa53504f8910c43fcc4dc76ce8dc84b811bcb3c2c0270c6f31c3; CI 47692403351/146217638839 HEAD 9c195dd0b6217a06ebf9c1c4013fb55d244d5685; P0 blob 66afdae222e9a071efe0c52ac5d7997e5ebd9a61.',
 'VALIDATION',ARRAY['PROGRAMADOR','REPARADOR']::text[],'R5_EROSION_PROCESO','PROCESS_DEPENDENT','ACT-0043 / CREACION_SKILL_LF / SC-17','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5126',clock_timestamp(),clock_timestamp());
 IF (SELECT count(*) FROM public.lf_error_knowledge WHERE codigo='LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001' AND estado='CANDIDATE_REPAIRED_TESTED')<>1 THEN RAISE EXCEPTION 'SC17_EKB_READBACK'; END IF;
 RAISE NOTICE 'PASS SC17_EKB_CANDIDATE_RECORDED';
-- SC17_EKB_END
END $ekb$;
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$' FOR UPDATE;
 IF public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF') IS DISTINCT FROM '87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72'
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION','CREACION_SKILL_LF') IS DISTINCT FROM '790cde6bbdd0245bc453eb24b74a0ba8acbb089f886afb2e302d34dbd4e7f783'
 OR public.lf_qualification_current_v1('OPERATION','CREACION_SKILL_LF','87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72') IS DISTINCT FROM true
 OR md5(pg_get_functiondef('public.lf_creation_factory_trust_validation_v1(text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '8811f9620760110936fd41c7b620de59'
 OR to_regprocedure('public.lf_skill_v27_gate_packet_v1(text,text,jsonb)') IS NOT NULL
 OR to_regprocedure('public.lf_skill_v27_gate_validate_v1(text,text,jsonb)') IS NOT NULL
 THEN RAISE EXCEPTION 'SC17_LIVE_PREIMAGE_DRIFT'; END IF;
END $guard$;
-- SC17_GATE_BEGIN
CREATE OR REPLACE FUNCTION public.lf_skill_v27_gate_packet_v1(p_execution_id text,p_step_id text,p_evidence jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','public' AS $fn$
DECLARE
 e public.lf_operation_execution%ROWTYPE;
 par public.lf_operation_execution%ROWTYPE;
 b public.lf_operation_step_judge_bindings%ROWTYPE;
 v_order integer; v_ledger jsonb; v_design jsonb; v_plan jsonb; v_hash text; v_files jsonb;
 v_revision text; v_business text; v_prior jsonb; v_scope jsonb; v_packet jsonb; v_readback jsonb; v_write jsonb;
 v_policy constant text:='b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97';
 v_rubric constant text:='e257131557c15567ef6f63293f948e509761fcf13d8f16d679e9ebf38ddb2247';
BEGIN
 IF p_step_id NOT IN ('pre_write_execution_binding_gate','contract_judge') OR p_step_id IS NULL
 OR jsonb_typeof(p_evidence) IS DISTINCT FROM 'object' THEN
   RETURN jsonb_build_object('valid',false,'code','SKILL_V27_GATE_INPUT_INVALID');
 END IF;
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM 'CREACION_SKILL_LF' OR e.target_type IS DISTINCT FROM 'SKILL'
 OR e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.manifest#>>'{profile_handoff,source_execution_id}' IS DISTINCT FROM e.created_by_execution_id
 OR e.target_path !~ '^skills/[a-z0-9][a-z0-9_-]*$'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_EXECUTION_INVALID'); END IF;
 SELECT * INTO par FROM public.lf_operation_execution WHERE execution_id=e.created_by_execution_id;
 v_business:=par.manifest#>>'{router_profile_handoff,business}';
 IF NOT FOUND OR par.target_code IS DISTINCT FROM 'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
 OR par.status IS DISTINCT FROM 'IN_PROGRESS' OR par.manifest->'promotion_allowed' IS DISTINCT FROM 'false'::jsonb
 OR par.manifest#>>'{router_profile_handoff,channel}' IS DISTINCT FROM 'PROGRAMACION'
 OR coalesce(v_business,'') NOT IN ('LF','SALY')
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_PARENT_INVALID'); END IF;
 SELECT * INTO b FROM public.lf_operation_step_judge_bindings WHERE operation_code=e.operation_code AND step_id=p_step_id AND status='ACTIVE_ENFORCEMENT';
 IF NOT FOUND OR NOT coalesce(b.required_evidence_keys?'skill_v27_receipt',false)
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_step_contracts c WHERE c.operation_code=e.operation_code AND c.step_id=p_step_id AND c.status='ACTIVE' AND c.step_order=b.step_order AND c.required_evidence_keys?'skill_v27_receipt')
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_BINDING_NOT_ACTIVE'); END IF;
 SELECT coalesce(execution_order,step_order) INTO v_order FROM public.lf_operation_steps WHERE operation_code=e.operation_code AND step_id=p_step_id AND active;
 IF v_order IS NULL OR EXISTS(
 SELECT 1 FROM public.lf_operation_steps s
 LEFT JOIN public.lf_operation_step_judge_bindings pb ON pb.operation_code=s.operation_code AND pb.step_id=s.step_id AND pb.step_order=s.step_order AND pb.status='ACTIVE_ENFORCEMENT'
 WHERE s.operation_code=e.operation_code AND s.active AND s.required AND coalesce(s.execution_order,s.step_order)<v_order
 AND (SELECT count(*) FROM public.lf_operation_execution_steps es WHERE es.execution_id=p_execution_id AND es.step_id=s.step_id AND es.step_order=s.step_order AND es.status=pb.clean_result_value AND jsonb_typeof(es.evidence_payload)='object')<>1)
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_PREDECESSOR_NOT_CLEAN'); END IF;
 SELECT coalesce(jsonb_object_agg(es.step_id,jsonb_build_object('ref',es.evidence_ref,'status',es.status,'payload',es.evidence_payload)),'{}'::jsonb) INTO v_ledger
 FROM public.lf_operation_execution_steps es JOIN public.lf_operation_steps s ON s.operation_code=e.operation_code AND s.step_id=es.step_id AND s.step_order=es.step_order
 WHERE es.execution_id=p_execution_id AND s.active AND coalesce(s.execution_order,s.step_order)<v_order
 AND es.step_id IN ('repo_inventory_full','intake','classification','generic_vs_specific','research_pack','research_to_rules_matrix','decision_matrix','canonical_design','contract_read','compatibility','rubric','sandbox','manifest','rule_trace','pre_write_execution_binding_gate','github_write','github_readback','evidence_log');
 v_design:=v_ledger#>'{canonical_design,payload,canonical_design_done}';
 v_files:=v_design#>'{candidate,files}';
 v_revision:=v_design->>'source_revision';
 IF jsonb_typeof(v_files) IS DISTINCT FROM 'object' OR coalesce(v_revision,'') !~ '^[a-f0-9]{40}$'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_DESIGN_MISSING'); END IF;
 IF p_step_id='pre_write_execution_binding_gate' THEN
   v_plan:=p_evidence->'write_plan'; v_hash:=p_evidence->>'write_plan_hash';
 ELSE
   v_plan:=v_ledger#>'{pre_write_execution_binding_gate,payload,write_plan}';
   v_hash:=v_ledger#>>'{pre_write_execution_binding_gate,payload,write_plan_hash}';
   v_prior:=v_ledger#>'{pre_write_execution_binding_gate,payload,skill_v27_receipt,receipt}';
   IF v_prior->>'decision' IS DISTINCT FROM 'SIN_BLOQUEO_EN_PUERTA_CANDIDATA'
   OR v_prior->>'execution_id' IS DISTINCT FROM p_execution_id OR v_prior->>'step_id' IS DISTINCT FROM 'pre_write_execution_binding_gate'
   OR v_prior->>'policy_hash' IS DISTINCT FROM v_policy OR coalesce(v_prior->>'receipt_hash','') !~ '^[a-f0-9]{64}$'
   THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_PREWRITE_RECEIPT_REQUIRED'); END IF;
 END IF;
 IF jsonb_typeof(v_plan) IS DISTINCT FROM 'array' OR coalesce(v_hash,'') !~ '^[a-f0-9]{64}$'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_PLAN_INVALID'); END IF;
 IF jsonb_array_length(v_plan)<1 OR v_hash IS DISTINCT FROM encode(extensions.digest(convert_to(v_plan::text,'UTF8'),'sha256'),'hex')
 OR v_design#>'{candidate,write_plan}' IS DISTINCT FROM v_plan OR v_design#>>'{candidate,write_plan_hash}' IS DISTINCT FROM v_hash
 OR v_ledger#>>'{sandbox,payload,exact_candidate_revision}' IS DISTINCT FROM v_hash
 OR (SELECT count(*) FROM jsonb_object_keys(v_files))<>jsonb_array_length(v_plan)
 OR (SELECT count(DISTINCT x->>'path') FROM jsonb_array_elements(v_plan) x)<>jsonb_array_length(v_plan)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plan) x
 WHERE jsonb_typeof(x) IS DISTINCT FROM 'object' OR coalesce(x->>'path','') NOT LIKE e.target_path||'/%'
 OR position('..' in coalesce(x->>'path',''))>0 OR position('//' in coalesce(x->>'path',''))>0
 OR jsonb_typeof(v_files->substring(x->>'path' from length(e.target_path)+2)) IS DISTINCT FROM 'string'
 OR x->>'sha256' IS DISTINCT FROM encode(extensions.digest(convert_to(v_files->>substring(x->>'path' from length(e.target_path)+2),'UTF8'),'sha256'),'hex'))
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_CANDIDATE_PLAN_DRIFT'); END IF;
 IF p_step_id='contract_judge' THEN
   v_write:=v_ledger#>'{github_write,payload}';v_readback:=v_ledger#>'{github_readback,payload}';
   IF v_write->>'repo' IS DISTINCT FROM e.target_repo OR v_readback->>'repo' IS DISTINCT FROM e.target_repo
   OR coalesce(v_write->>'commit_sha','') !~ '^[a-f0-9]{40}$' OR v_readback->>'commit_sha' IS DISTINCT FROM v_write->>'commit_sha'
   OR v_write->>'write_plan_hash' IS DISTINCT FROM v_hash OR v_readback->>'write_plan_hash' IS DISTINCT FROM v_hash
   OR v_readback->>'sha_match_status' IS DISTINCT FROM 'PASS'
   OR jsonb_typeof(v_write->'written_files') IS DISTINCT FROM 'array' OR jsonb_typeof(v_readback->'readback_files') IS DISTINCT FROM 'array'
   THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_POSTWRITE_BINDING_INVALID'); END IF;
   IF jsonb_array_length(v_write->'written_files')<>jsonb_array_length(v_plan) OR jsonb_array_length(v_readback->'readback_files')<>jsonb_array_length(v_plan)
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_plan) p WHERE NOT EXISTS(
     SELECT 1 FROM jsonb_array_elements(v_write->'written_files') w JOIN jsonb_array_elements(v_readback->'readback_files') r ON w->>'path'=r->>'path' AND w->>'file_sha'=r->>'file_sha'
     WHERE p->>'path'=w->>'path' AND p->>'sha256'=w->>'content_sha256' AND p->>'sha256'=r->>'content_sha256'
       AND w->>'file_sha' ~ '^[a-f0-9]{40}$'))
   THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_POSTWRITE_CONTENT_DRIFT'); END IF;
 END IF;
 v_scope:=jsonb_build_object('execution_id',p_execution_id,'operation_code',e.operation_code,'step_id',p_step_id,'business',v_business,
 'candidate',jsonb_build_object('target_code',e.target_code,'write_plan_hash',v_hash,'source_revision',v_revision),
 'scope_ref','supabase://public/lf_operation_execution/'||p_execution_id||'/'||p_step_id,
 'policy_revision',v_policy,'prior_prewrite_receipt',v_prior);
 v_packet:=jsonb_build_object('schema_version','LF_SKILL_V27_DB_PACKET_CANDIDATE_V1','scope',v_scope,'parent_execution_id',e.created_by_execution_id,
 'repository',e.target_repo,'target_path',e.target_path,'workflow_ref',e.target_repo||'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main',
 'policy_hash',v_policy,'rubric_sha256',v_rubric,'write_plan',v_plan,'ledger',v_ledger,
 'policy_binding',jsonb_build_object('judge_code',b.judge_code,'status',b.status,'required_evidence_keys',b.required_evidence_keys,'step_order',b.step_order),
 'execution_binding',jsonb_build_object('execution_id',e.execution_id,'target_code',e.target_code,'target_path',e.target_path,'manifest',e.manifest,'parent_business',v_business));
 RETURN jsonb_build_object('valid',true,'packet',v_packet,'packet_sha256',encode(extensions.digest(convert_to(v_packet::text,'UTF8'),'sha256'),'hex'));
END $fn$;
REVOKE ALL ON FUNCTION public.lf_skill_v27_gate_packet_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_v27_gate_packet_v1(text,text,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.lf_skill_v27_gate_validate_v1(p_execution_id text,p_step_id text,p_evidence jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path TO 'pg_catalog','public' AS $fn$
DECLARE
 v_env jsonb:=p_evidence->'skill_v27_receipt';v_rec jsonb;v_raw jsonb;v_j jsonb;v_packet jsonb;v_ids text[];v_results jsonb;v_rows jsonb;
BEGIN
 IF jsonb_typeof(v_env) IS DISTINCT FROM 'object' THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_RECEIPT_REQUIRED'); END IF;
 v_packet:=public.lf_skill_v27_gate_packet_v1(p_execution_id,p_step_id,p_evidence);
 IF v_packet->'valid' IS DISTINCT FROM 'true'::jsonb THEN RETURN v_packet; END IF;
 IF v_env->>'schema_version' IS DISTINCT FROM 'LF_SKILL_V27_OIDC_RECEIPT_CANDIDATE_V1'
 OR v_env->>'source' IS DISTINCT FROM 'EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE'
 OR v_env->>'execution_id' IS DISTINCT FROM p_execution_id OR v_env->>'step_id' IS DISTINCT FROM p_step_id
 OR v_env->>'parent_execution_id' IS DISTINCT FROM v_packet#>>'{packet,parent_execution_id}'
 OR v_env->>'repository' IS DISTINCT FROM v_packet#>>'{packet,repository}' OR v_env->>'workflow_ref' IS DISTINCT FROM v_packet#>>'{packet,workflow_ref}'
 OR coalesce(v_env->>'workflow_sha','') !~ '^[a-f0-9]{40}$' OR coalesce(v_env->>'run_id','') !~ '^[1-9][0-9]{4,19}$'
 OR v_env->>'packet_sha256' IS DISTINCT FROM v_packet->>'packet_sha256'
 OR v_env->>'rubric_sha256' IS DISTINCT FROM v_packet#>>'{packet,rubric_sha256}'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_TRANSPORT_BINDING_INVALID'); END IF;
 v_rec:=v_env->'receipt';v_raw:=v_env->'raw';v_j:=v_raw->'judgment';v_results:=v_rec->'required_results';v_rows:=v_j->'resultados';
 IF jsonb_typeof(v_rec) IS DISTINCT FROM 'object' OR jsonb_typeof(v_raw) IS DISTINCT FROM 'object'
 OR v_rec->>'schema_version' IS DISTINCT FROM 'LF_SKILL_V27_RECEIPT_CANDIDATE_V1'
 OR v_rec->>'execution_id' IS DISTINCT FROM p_execution_id OR v_rec->>'step_id' IS DISTINCT FROM p_step_id
 OR v_rec->>'policy_hash' IS DISTINCT FROM v_packet#>>'{packet,policy_hash}'
 OR v_rec->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 OR v_raw->>'request_hash' IS DISTINCT FROM v_rec->>'request_hash'
 OR v_j->>'schema_version' IS DISTINCT FROM 'LF_SPECIALIST_JUDGMENT_V1' OR v_j->>'codigo' IS DISTINCT FROM 'JUDGE_CONTRATO_SKILL_LF'
 OR v_j->>'candidato_hash' IS DISTINCT FROM v_rec->>'candidate_hash'
 OR EXISTS(SELECT 1 FROM unnest(ARRAY['receipt_hash','record_hash','candidate_hash','request_hash','raw_hash','evidence_snapshot_hash']) k WHERE coalesce(v_rec->>k,'') !~ '^[a-f0-9]{64}$')
 OR jsonb_typeof(v_results) IS DISTINCT FROM 'array' OR jsonb_typeof(v_rows) IS DISTINCT FROM 'array'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_RECEIPT_INVALID'); END IF;
 v_ids:=CASE WHEN p_step_id='pre_write_execution_binding_gate' THEN ARRAY['SKL-I01.01','SKL-I01.02','SKL-R01.01','SKL-D01.01','SKL-D01.02','SKL-C01.01','SKL-F01.01','SKL-P01.01','SKL-A01.01','SKL-T01.01'] ELSE ARRAY['SKL-T01.02','SKL-T01.03'] END;
 IF jsonb_array_length(v_results)<>cardinality(v_ids) OR jsonb_array_length(v_rows)<>cardinality(v_ids)
 OR EXISTS(SELECT 1 FROM unnest(v_ids) i WHERE (SELECT count(*) FROM jsonb_array_elements(v_results) r WHERE r->>'criterion_id'=i AND r->>'obligation_id'=i||'::ACTUAL')<>1
 OR (SELECT count(*) FROM jsonb_array_elements(v_rows) j WHERE j->>'obligacion_id'=i||'::ACTUAL')<>1)
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_results) r WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_rows) j WHERE j->>'obligacion_id'=r->>'obligation_id' AND j->>'veredicto'=r->>'verdict' AND nullif(btrim(j->>'motivo'),'') IS NOT NULL))
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_CRITERION_COVERAGE_INVALID'); END IF;
 IF v_rec->>'decision' IS DISTINCT FROM 'SIN_BLOQUEO_EN_PUERTA_CANDIDATA' OR EXISTS(SELECT 1 FROM jsonb_array_elements(v_results) r WHERE r->>'verdict' IS DISTINCT FROM 'PASS')
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_JUDGMENT_NOT_CLEAN','results',v_results); END IF;
 IF p_step_id='contract_judge' AND v_rec->>'candidate_hash' IS DISTINCT FROM v_packet#>>'{packet,scope,prior_prewrite_receipt,candidate_hash}'
 THEN RETURN jsonb_build_object('valid',false,'code','SKILL_V27_PRIOR_CANDIDATE_DRIFT'); END IF;
 RETURN jsonb_build_object('valid',true,'code','SKILL_V27_RECEIPT_VERIFIED','receipt_hash',v_rec->>'receipt_hash','packet_sha256',v_packet->>'packet_sha256');
END $fn$;
REVOKE ALL ON FUNCTION public.lf_skill_v27_gate_validate_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_v27_gate_validate_v1(text,text,jsonb) TO service_role;

-- Scope exact: only skill creation and only the existing gate bindings opt in.
-- The original structural checks still run. A clean semantic receipt becomes a prerequisite
-- to deriving the existing gate's assertions; no Cards or other operation changes.
DO $patch$
DECLARE f text; anchor text; replacement text;
BEGIN
 f:=pg_get_functiondef('public.lf_creation_factory_trust_validation_v1(text,text,jsonb)'::regprocedure);
 IF md5(f) IS DISTINCT FROM '8811f9620760110936fd41c7b620de59' THEN RAISE EXCEPTION 'SC17_TRUST_PREIMAGE_DRIFT'; END IF;
 anchor:='  if jsonb_array_length(v_hard)>0 then';
 replacement:=$new$  if e.operation_code='CREACION_SKILL_LF' and p_step_id in ('pre_write_execution_binding_gate','contract_judge')
     and b.required_evidence_keys?'skill_v27_receipt' then
    v_expertise:=public.lf_skill_v27_gate_validate_v1(p_execution_id,p_step_id,p_evidence_payload);
    if v_expertise->'valid' is distinct from 'true'::jsonb then
      v_hard:=v_hard||jsonb_build_array(coalesce(v_expertise->>'code','SKILL_V27_RECEIPT_INVALID'));
    end if;
  end if;

  if e.operation_code='CREACION_SKILL_LF' and p_step_id in ('github_write','github_readback','close')
     and exists(select 1 from public.lf_operation_step_judge_bindings sb where sb.operation_code=e.operation_code
       and sb.step_id='pre_write_execution_binding_gate' and sb.status='ACTIVE_ENFORCEMENT' and sb.required_evidence_keys?'skill_v27_receipt') then
    if not exists(select 1 from public.lf_operation_execution_steps se where se.execution_id=p_execution_id
       and se.step_id='pre_write_execution_binding_gate' and se.status='STEP_CLEAN_PASS'
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,decision}'='SIN_BLOQUEO_EN_PUERTA_CANDIDATA'
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,execution_id}'=p_execution_id
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,receipt_hash}' ~ '^[a-f0-9]{64}$') then
      v_hard:=v_hard||jsonb_build_array('SKILL_V27_PREWRITE_RECEIPT_REQUIRED');
    end if;
    if p_step_id='close' and not exists(select 1 from public.lf_operation_execution_steps se where se.execution_id=p_execution_id
       and se.step_id='contract_judge' and se.status='STEP_CLEAN_PASS'
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,decision}'='SIN_BLOQUEO_EN_PUERTA_CANDIDATA'
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,execution_id}'=p_execution_id
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,receipt_hash}' ~ '^[a-f0-9]{64}$') then
      v_hard:=v_hard||jsonb_build_array('SKILL_V27_FINAL_RECEIPT_REQUIRED');
    end if;
  end if;

  if jsonb_array_length(v_hard)>0 then$new$;
 IF length(f)-length(replace(f,anchor,''))<>length(anchor) THEN RAISE EXCEPTION 'SC17_TRUST_ANCHOR_DRIFT'; END IF;
 f:=replace(f,anchor,replacement);
 EXECUTE f;
END $patch$;
-- SC17_GATE_END
-- SC17_BINDINGS_BEGIN
DO $bindings$
DECLARE tr public.lf_operation_execution%ROWTYPE; p record; n int; op constant text:='CREACION_SKILL_LF';
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
 AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_skill_creation_sc17_v27_discovery_v1 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$' FOR UPDATE;
 FOR p IN SELECT * FROM jsonb_to_recordset($patches$[{"step_id":"repo_inventory_full","old_keys":["repo_inventory_read","step_result","blocking_codes"],"new_keys":["repo_inventory_read","step_result","blocking_codes","discovery_snapshot","discovery_runner_binding"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Define required functional capabilities and meaningful synonyms before choosing implementation. Use discovery_request.capabilities [{id,need,terms}]. Submit this step alone via the existing native runner; it reads pinned Git skills, profiles, scripts, services, migrations, sandbox and the catalog. Do not certify semantic completeness or operational status from matches. Refine excessive searches; never treat a partial search as complete.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"generic_vs_specific","old_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification","naming_validated"],"new_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification","naming_validated","discovery_assessment_receipt"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Read persisted discovery_snapshot and every material hit. reuse_assessment must bind execution_id,revision,snapshot_sha256 and contain one decision per capability and one assessment per hit: hit_id,readback_ref,fit FIT/PARTIAL/INCOMPATIBLE,finding,validation_ref,claims_operational. Decide REUSE/ADAPT/NEW with evidence. The existing runner and Edge derive the assessment receipt. A new implementation requires evidence for rejecting all compatible candidates.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"rubric","old_keys":["rubric_scored","step_result","blocking_codes"],"new_keys":["rubric_scored","step_result","blocking_codes","initial_evaluation","correction_or_clean_evidence"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Build cases and an initial differentiated same-LLM evaluation, with obligations, results and findings. If a finding exists, repair its generating cause, freeze the new candidate and repeat the original cases and criteria unchanged. If no finding, provide the initial clean evidence; do not invent a repair.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"sandbox","old_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"new_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision","test_matrix","mutation_receipts"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Execute actual candidate cases, not only descriptions. test_matrix maps obligations to positive, negative, boundary and adversarial cases. mutation_receipts is {candidate_revision,cases:[actual executed mutation results]}; bind exact_candidate_revision to write_plan_hash. State limits; fixtures are not real admission or invocation.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"pre_write_execution_binding_gate","old_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"new_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes","skill_v27_receipt"],"old_output":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"new_output":{"step_result":"PASS|BLOCKED","blocking_codes":[],"sc17":{"engine":"V2.7","guidance":"After all prior steps are clean, submit this step alone with skill_v27_mode PREPARE through the existing native Issue/OIDC route. Read the existing profile-native-continuation.json artifact, its exact request and material. Same GPT_NATIVE/CLAUDE_NATIVE acts as differentiated judge and produces complete LF_SPECIALIST_JUDGMENT_V1 RAW. Submit the same gate with skill_v27_mode SUBMIT and skill_v27_native_judgment {request_hash,judgment}. Do not submit derived receipts or assertions. No Git write before clean server readback. If FAIL/REVIEW/BLOCKED repair cause or missing evidence and re-evaluate; no threshold reduction.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"contract_judge","old_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"new_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs","skill_v27_receipt"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Use same PREPARE/SUBMIT method for the final two V2.7 criteria, with clean previous gate receipt, exact Git commit/file-content readback and lifecycle evidence. Same judge, no new model. Documentary pass does not imply promotion, catalog READY, association, real invocation or A05/A08/A10. Do not close without integral acceptance.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}}]$patches$::jsonb) AS x(step_id text,old_keys jsonb,new_keys jsonb,old_output jsonb,new_output jsonb) LOOP
   UPDATE public.lf_operation_step_contracts SET required_evidence_keys=p.new_keys,output_payload=p.new_output,updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
   WHERE operation_code=op AND step_id=p.step_id AND status='ACTIVE' AND required_evidence_keys=p.old_keys AND output_payload=p.old_output;
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC17_CONTRACT_PREIMAGE:%',p.step_id; END IF;
   UPDATE public.lf_operation_step_judge_bindings SET required_evidence_keys=p.new_keys,updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
   WHERE operation_code=op AND step_id=p.step_id AND status='ACTIVE_ENFORCEMENT' AND required_evidence_keys=p.old_keys;
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC17_BINDING_PREIMAGE:%',p.step_id; END IF;
 END LOOP;
 UPDATE public.lf_operation_judges SET judge_sha='478ebe922a1182de2d8823ebb07a1164073f2b71',updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
 WHERE operation_code=op AND judge_code='JUDGE_CONTRATO_SKILL_LF' AND status='ACTIVE_ENFORCEMENT' AND judge_sha='825a4368d3ddfec20bb2cab392563d8a392d1845'
 AND result_values='{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"}'::jsonb;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC17_JUDGE_PREIMAGE'; END IF;
 IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 THEN RAISE EXCEPTION 'SC17_NEW_REVISION_DRIFT:%',public.lf_operation_revision_sha256_v1(op); END IF;

END $bindings$;
-- SC17_BINDINGS_END
-- SC17_REQUALIFICATION_BEGIN
DO $requal$
DECLARE tr public.lf_operation_execution%ROWTYPE; op constant text:='CREACION_SKILL_LF'; n int; c record; fp text; sr text; eid text; result jsonb; qid uuid; sid uuid; foreign_before jsonb; foreign_after jsonb;
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
 AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code='20261206193500_lf_skill_creation_sc17_v27_discovery_v1' AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$' FOR UPDATE;
 IF coalesce(tr.manifest->>'head_sha','') !~ '^[0-9a-f]{40}$' OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM '790cde6bbdd0245bc453eb24b74a0ba8acbb089f886afb2e302d34dbd4e7f783'
 OR public.lf_qualification_current_v1('OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS DISTINCT FROM false
 OR md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM 'e59e4204606243e5c7d51354c414deb8'
 OR md5(pg_get_functiondef('public.lf_operation_requalification_bootstrap_v1(text,text,text,text,text,text,text)'::regprocedure)) IS DISTINCT FROM '19ed5446c3bf9ebc0ae9c8a068856635'
 OR md5(pg_get_functiondef('public.lf_run_operation_qualification_v1(text,text)'::regprocedure)) IS DISTINCT FROM 'ecd049a3950ff6226acae41e8e425731'
 OR md5(pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure)) IS DISTINCT FROM 'fe08a25c8e3c023d7181194d2dfdee0d'
 THEN RAISE EXCEPTION 'SC17_REQUAL_PREIMAGE_DRIFT'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_before FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
-- SC17_REBIND_BEGIN
 UPDATE public.lf_test_suite_cases SET metadata=jsonb_set(metadata||jsonb_build_object('sc17_previous_revision_binding',metadata->'sc12_revision_binding'),'{sc12_revision_binding}',(metadata->'sc12_revision_binding')||jsonb_build_object('revision_sha256','a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60','sc17_delta_evidence',$ev${"kind":"SC17_PG17_SHARED_ENGINE_GATE_DELTA","source_pr":5127,"head":"489518fdf207e05c3d36ee0af038920af9f6769f","ci_run_id":"47691091556","ci_job_id":"146213492993","old_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","new_revision":"a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60","shared_judge_tests":225,"pg17_gate_cases":17,"parser_tests":47,"deno_tests":69,"policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97","historical_diagnostic_receipt":"bc8421c83cd0fa53504f8910c43fcc4dc76ce8dc84b811bcb3c2c0270c6f31c3","scope":"ISOLATED_PG17_AND_NATIVE_TRANSPORT_FIXTURES; no actual skill invocation, no lifecycle acceptance","sc17_exact_binding_replay":{"head":"9c195dd0b6217a06ebf9c1c4013fb55d244d5685","run":"47692403351","job":"146217638839","qualification_probes":20,"scoped_bindings":6,"discovery_searches":12,"discovery_hits":9,"discovery_bytes":8099,"ocr_p0_blob":"66afdae222e9a071efe0c52ac5d7997e5ebd9a61","factory_blob":"d07ef95735a9425ec9630602f67a327ae5379c8f","scope":"ISOLATED_PG17 + REAL_REPO_GIT_DISCOVERY; NOT_LIVE_QUALIFICATION_OR_INVOCATION"}}$ev$::jsonb)),
 updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
 WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code IN ('A01','A02','A03','A04','A06','A07','A09') AND status='CANDIDATO' AND input_payload->>'probe_code'='SKILL_FACTORY_ACCEPTANCE_CASE'
 AND metadata#>>'{sc12_revision_binding,revision_sha256}'='87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72' AND metadata#>>'{sc12_revision_binding,result}'='PASS'
 AND metadata#>>'{sc12_revision_binding,guard_md5}'='f971dce47692f8b83279cffe8884023c'
 AND metadata#>>'{sc12_revision_binding,contract_sha}'='4969d85792ac42fab66672d7b99c8de809297408'
 AND NOT metadata?'sc17_previous_revision_binding';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>7 THEN RAISE EXCEPTION 'SC17_REQUAL_CASE_COUNT:%',n; END IF;
-- SC17_REBIND_END
-- SC17_PROBE_CHECK_BEGIN
 n:=0;
 FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND status='CANDIDATO' ORDER BY test_order LOOP
 IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60')->>'passed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC17_NEW_REVISION_CASE_FAILED:%',c.test_code; END IF;
 IF c.test_code LIKE 'A%' THEN
 IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,'87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72')->>'passed' IS DISTINCT FROM 'false' OR public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,repeat('a',64))->>'passed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC17_REVISION_BYPASS:%',c.test_code; END IF;
 END IF; n:=n+1; RAISE NOTICE 'PASS SC17_REQUAL_CASE %',c.test_code;
 END LOOP; IF n<>20 THEN RAISE EXCEPTION 'SC17_REQUAL_TOTAL_CASE_COUNT:%',n; END IF;
-- SC17_PROBE_CHECK_END
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op); sr:=public.lf_test_suite_revision_sha256_v1('TS-SKILL-OP-CREATE-V1');
 IF fp IS NOT DISTINCT FROM '790cde6bbdd0245bc453eb24b74a0ba8acbb089f886afb2e302d34dbd4e7f783' THEN RAISE EXCEPTION 'SC17_SUITE_FINGERPRINT_NOT_RENEWED'; END IF;
 eid:='EXEC-SKILL-SC17-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(eid,op,'SKILL_CREATE',encode(extensions.digest(convert_to(eid||'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'||fp||tr.execution_id,'UTF8'),'sha256'),'hex'),eid,eid,tr.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM eid OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED' OR result->>'revision_sha256' IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60' OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL THEN RAISE EXCEPTION 'SC17_REQUAL_FAILED:%',result; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op AND q.revision_sha256='a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60' AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code='TS-SKILL-OP-CREATE-V1' AND s.status='PASSED' AND s.tests_total=20 AND s.tests_passed=20 AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0 AND s.metadata->>'suite_revision_sha256'=sr)
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>20
 OR EXISTS(SELECT 1 FROM public.lf_test_suite_cases sc WHERE sc.suite_code='TS-SKILL-OP-CREATE-V1' AND sc.status='CANDIDATO' AND NOT EXISTS(SELECT 1 FROM public.lf_test_runs t WHERE t.suite_run_id=sid AND t.execution_id=eid AND t.test_code=sc.test_code AND t.status='PASS' AND t.actual_output->'passed'='true'::jsonb AND t.actual_output->>'status_override' IS NULL AND t.input_payload=sc.input_payload AND t.expected_output=sc.expected_output))
 OR public.lf_qualification_current_v1('OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS NOT TRUE THEN RAISE EXCEPTION 'SC17_REQUAL_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_after FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 IF foreign_after IS DISTINCT FROM foreign_before THEN RAISE EXCEPTION 'SC17_FOREIGN_RECEIPTS_DRIFT'; END IF;
 PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
 RAISE NOTICE 'PASS SC17_REQUAL_ONLY_CREACION_SKILL_LF %',qid;
END $requal$;

-- Learning record remains a candidate until the operational replay is verified.
DO $ekb$
BEGIN
 IF public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF') IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 OR public.lf_qualification_current_v1('OPERATION','CREACION_SKILL_LF','a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS DISTINCT FROM true THEN RAISE EXCEPTION 'SC17_EKB_QUALIFICATION_REQUIRED'; END IF;
-- SC17_EKB_BEGIN

 IF EXISTS(SELECT 1 FROM public.lf_error_knowledge WHERE codigo='LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001') THEN RAISE EXCEPTION 'SC17_EKB_DUPLICATE'; END IF;
 INSERT INTO public.lf_error_knowledge
 (id,codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,primera_vez,ultima_vez,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref,created_at,updated_at)
 VALUES (gen_random_uuid(),'LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001','GOVERNANCE_JUDGE',
 'Investigación de capacidades incompleta aceptada por Skill Creator',
 'UI_VISIBLE_TEXT_CHECK: la investigación histórica omitió OCR P0 pese a 37 pasos limpios. El candidato original sigue abierto.',
 'Inventario por activos y checks de presencia no reconciliaban capacidades, fuentes, decisiones y criterios materiales de reutilización.',
 'CAPABILITY_DISCOVERY_OMISSION_AND_PRESENCE_ONLY_PASS',
 'Buscar por capacidad en repositorio y catálogo, evaluar cada hit, decidir REUSE/ADAPT/NEW y exigir juicio material V2.7 del mismo LLM con gate antes de escribir y verificación posterior; reparar causa y repetir los criterios originales.',
 'PR #5127: 225/225 pruebas de motor; 17/17 gate SQL, 47/47 parser, 69/69 Deno; 20/20 probes y 12 búsquedas reales con 9 hits. Evaluación histórica BLOQUEO_ACCION. Pendiente replay gobernado y recibos LF/SALY; no implica cierre A05/A08/A10.',
 'HIGH',1,'2026-12-06 16:26:57+00',clock_timestamp(),'SKILL_CREATOR_SC17','#5127','CANDIDATE_REPAIRED_TESTED',
 'EXEC-SKILL-6A2E32AE7AB4DCED; diagnóstico bc8421c83cd0fa53504f8910c43fcc4dc76ce8dc84b811bcb3c2c0270c6f31c3; CI 47692403351/146217638839 HEAD 9c195dd0b6217a06ebf9c1c4013fb55d244d5685; P0 blob 66afdae222e9a071efe0c52ac5d7997e5ebd9a61.',
 'VALIDATION',ARRAY['PROGRAMADOR','REPARADOR']::text[],'R5_EROSION_PROCESO','PROCESS_DEPENDENT','ACT-0043 / CREACION_SKILL_LF / SC-17','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5126',clock_timestamp(),clock_timestamp());
 IF (SELECT count(*) FROM public.lf_error_knowledge WHERE codigo='LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001' AND estado='CANDIDATE_REPAIRED_TESTED')<>1 THEN RAISE EXCEPTION 'SC17_EKB_READBACK'; END IF;
 RAISE NOTICE 'PASS SC17_EKB_CANDIDATE_RECORDED';
-- SC17_EKB_END
END $ekb$;
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$' FOR UPDATE;
 FOR p IN SELECT * FROM jsonb_to_recordset($patches$[{"step_id":"repo_inventory_full","old_keys":["repo_inventory_read","step_result","blocking_codes"],"new_keys":["repo_inventory_read","step_result","blocking_codes","discovery_snapshot","discovery_runner_binding"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Define required functional capabilities and meaningful synonyms before choosing implementation. Use discovery_request.capabilities [{id,need,terms}]. Submit this step alone via the existing native runner; it reads pinned Git skills, profiles, scripts, services, migrations, sandbox and the catalog. Do not certify semantic completeness or operational status from matches. Refine excessive searches; never treat a partial search as complete.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"generic_vs_specific","old_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification","naming_validated"],"new_keys":["generic_vs_specific_decided","step_result","blocking_codes","reuse_assessment","scope_justification","naming_validated","discovery_assessment_receipt"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Read persisted discovery_snapshot and every material hit. reuse_assessment must bind execution_id,revision,snapshot_sha256 and contain one decision per capability and one assessment per hit: hit_id,readback_ref,fit FIT/PARTIAL/INCOMPATIBLE,finding,validation_ref,claims_operational. Decide REUSE/ADAPT/NEW with evidence. The existing runner and Edge derive the assessment receipt. A new implementation requires evidence for rejecting all compatible candidates.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"rubric","old_keys":["rubric_scored","step_result","blocking_codes"],"new_keys":["rubric_scored","step_result","blocking_codes","initial_evaluation","correction_or_clean_evidence"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Build cases and an initial differentiated same-LLM evaluation, with obligations, results and findings. If a finding exists, repair its generating cause, freeze the new candidate and repeat the original cases and criteria unchanged. If no finding, provide the initial clean evidence; do not invent a repair.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"sandbox","old_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision"],"new_keys":["sandbox_run","step_result","blocking_codes","functional_case_receipts","negative_scope_cases","exact_candidate_revision","test_matrix","mutation_receipts"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Execute actual candidate cases, not only descriptions. test_matrix maps obligations to positive, negative, boundary and adversarial cases. mutation_receipts is {candidate_revision,cases:[actual executed mutation results]}; bind exact_candidate_revision to write_plan_hash. State limits; fixtures are not real admission or invocation.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"pre_write_execution_binding_gate","old_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes"],"new_keys":["execution_binding_verified","write_plan","write_plan_hash","step_result","blocking_codes","skill_v27_receipt"],"old_output":{"step_result":"PASS|BLOCKED","blocking_codes":[]},"new_output":{"step_result":"PASS|BLOCKED","blocking_codes":[],"sc17":{"engine":"V2.7","guidance":"After all prior steps are clean, submit this step alone with skill_v27_mode PREPARE through the existing native Issue/OIDC route. Read the existing profile-native-continuation.json artifact, its exact request and material. Same GPT_NATIVE/CLAUDE_NATIVE acts as differentiated judge and produces complete LF_SPECIALIST_JUDGMENT_V1 RAW. Submit the same gate with skill_v27_mode SUBMIT and skill_v27_native_judgment {request_hash,judgment}. Do not submit derived receipts or assertions. No Git write before clean server readback. If FAIL/REVIEW/BLOCKED repair cause or missing evidence and re-evaluate; no threshold reduction.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}},{"step_id":"contract_judge","old_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs"],"new_keys":["contract_judged","step_result","blocking_codes","integral_design_judgment","material_evidence_refs","skill_v27_receipt"],"old_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED"},"new_output":{"notes":"GPT_COGNITIVE_STEP","step_result":"PASS|BLOCKED","sc17":{"engine":"V2.7","guidance":"Use same PREPARE/SUBMIT method for the final two V2.7 criteria, with clean previous gate receipt, exact Git commit/file-content readback and lifecycle evidence. Same judge, no new model. Documentary pass does not imply promotion, catalog READY, association, real invocation or A05/A08/A10. Do not close without integral acceptance.","receipt_source":"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE","policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97"}}}]$patches$::jsonb) AS x(step_id text,old_keys jsonb,new_keys jsonb,old_output jsonb,new_output jsonb) LOOP
   UPDATE public.lf_operation_step_contracts SET required_evidence_keys=p.new_keys,output_payload=p.new_output,updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
   WHERE operation_code=op AND step_id=p.step_id AND status='ACTIVE' AND required_evidence_keys=p.old_keys AND output_payload=p.old_output;
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC17_CONTRACT_PREIMAGE:%',p.step_id; END IF;
   UPDATE public.lf_operation_step_judge_bindings SET required_evidence_keys=p.new_keys,updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
   WHERE operation_code=op AND step_id=p.step_id AND status='ACTIVE_ENFORCEMENT' AND required_evidence_keys=p.old_keys;
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC17_BINDING_PREIMAGE:%',p.step_id; END IF;
 END LOOP;
 UPDATE public.lf_operation_judges SET judge_sha='478ebe922a1182de2d8823ebb07a1164073f2b71',updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
 WHERE operation_code=op AND judge_code='JUDGE_CONTRATO_SKILL_LF' AND status='ACTIVE_ENFORCEMENT' AND judge_sha='825a4368d3ddfec20bb2cab392563d8a392d1845'
 AND result_values='{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CONTRACT_JUDGE_NOT_CLEAN"}'::jsonb;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC17_JUDGE_PREIMAGE'; END IF;
 IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 THEN RAISE EXCEPTION 'SC17_NEW_REVISION_DRIFT:%',public.lf_operation_revision_sha256_v1(op); END IF;

END $bindings$;
-- SC17_BINDINGS_END
-- SC17_REQUALIFICATION_BEGIN
DO $requal$
DECLARE tr public.lf_operation_execution%ROWTYPE; op constant text:='CREACION_SKILL_LF'; n int; c record; fp text; sr text; eid text; result jsonb; qid uuid; sid uuid; foreign_before jsonb; foreign_after jsonb;
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
 AND e.target_type='MIGRATION' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_skill_creation_sc17_v27_discovery_v1 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$' FOR UPDATE;
 IF coalesce(tr.manifest->>'head_sha','') !~ '^[0-9a-f]{40}$' OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM '790cde6bbdd0245bc453eb24b74a0ba8acbb089f886afb2e302d34dbd4e7f783'
 OR public.lf_qualification_current_v1('OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS DISTINCT FROM false
 OR md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM 'e59e4204606243e5c7d51354c414deb8'
 OR md5(pg_get_functiondef('public.lf_operation_requalification_bootstrap_v1(text,text,text,text,text,text,text)'::regprocedure)) IS DISTINCT FROM '19ed5446c3bf9ebc0ae9c8a068856635'
 OR md5(pg_get_functiondef('public.lf_run_operation_qualification_v1(text,text)'::regprocedure)) IS DISTINCT FROM 'ecd049a3950ff6226acae41e8e425731'
 OR md5(pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure)) IS DISTINCT FROM 'fe08a25c8e3c023d7181194d2dfdee0d'
 THEN RAISE EXCEPTION 'SC17_REQUAL_PREIMAGE_DRIFT'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_before FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
-- SC17_REBIND_BEGIN
 UPDATE public.lf_test_suite_cases SET metadata=jsonb_set(metadata||jsonb_build_object('sc17_previous_revision_binding',metadata->'sc12_revision_binding'),'{sc12_revision_binding}',(metadata->'sc12_revision_binding')||jsonb_build_object('revision_sha256','a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60','sc17_delta_evidence',$ev${"kind":"SC17_PG17_SHARED_ENGINE_GATE_DELTA","source_pr":5127,"head":"489518fdf207e05c3d36ee0af038920af9f6769f","ci_run_id":"47691091556","ci_job_id":"146213492993","old_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","new_revision":"a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60","shared_judge_tests":225,"pg17_gate_cases":17,"parser_tests":47,"deno_tests":69,"policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97","historical_diagnostic_receipt":"bc8421c83cd0fa53504f8910c43fcc4dc76ce8dc84b811bcb3c2c0270c6f31c3","scope":"ISOLATED_PG17_AND_NATIVE_TRANSPORT_FIXTURES; no actual skill invocation, no lifecycle acceptance","sc17_exact_binding_replay":{"head":"9c195dd0b6217a06ebf9c1c4013fb55d244d5685","run":"47692403351","job":"146217638839","qualification_probes":20,"scoped_bindings":6,"discovery_searches":12,"discovery_hits":9,"discovery_bytes":8099,"ocr_p0_blob":"66afdae222e9a071efe0c52ac5d7997e5ebd9a61","factory_blob":"d07ef95735a9425ec9630602f67a327ae5379c8f","scope":"ISOLATED_PG17 + REAL_REPO_GIT_DISCOVERY; NOT_LIVE_QUALIFICATION_OR_INVOCATION"}}$ev$::jsonb)),
 updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
 WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code IN ('A01','A02','A03','A04','A06','A07','A09') AND status='CANDIDATO' AND input_payload->>'probe_code'='SKILL_FACTORY_ACCEPTANCE_CASE'
 AND metadata#>>'{sc12_revision_binding,revision_sha256}'='87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72' AND metadata#>>'{sc12_revision_binding,result}'='PASS'
 AND metadata#>>'{sc12_revision_binding,guard_md5}'='f971dce47692f8b83279cffe8884023c'
 AND metadata#>>'{sc12_revision_binding,contract_sha}'='4969d85792ac42fab66672d7b99c8de809297408'
 AND NOT metadata?'sc17_previous_revision_binding';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>7 THEN RAISE EXCEPTION 'SC17_REQUAL_CASE_COUNT:%',n; END IF;
-- SC17_REBIND_END
-- SC17_PROBE_CHECK_BEGIN
 n:=0;
 FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND status='CANDIDATO' ORDER BY test_order LOOP
 IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60')->>'passed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC17_NEW_REVISION_CASE_FAILED:%',c.test_code; END IF;
 IF c.test_code LIKE 'A%' THEN
 IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,'87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72')->>'passed' IS DISTINCT FROM 'false' OR public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,repeat('a',64))->>'passed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC17_REVISION_BYPASS:%',c.test_code; END IF;
 END IF; n:=n+1; RAISE NOTICE 'PASS SC17_REQUAL_CASE %',c.test_code;
 END LOOP; IF n<>20 THEN RAISE EXCEPTION 'SC17_REQUAL_TOTAL_CASE_COUNT:%',n; END IF;
-- SC17_PROBE_CHECK_END
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op); sr:=public.lf_test_suite_revision_sha256_v1('TS-SKILL-OP-CREATE-V1');
 IF fp IS NOT DISTINCT FROM '790cde6bbdd0245bc453eb24b74a0ba8acbb089f886afb2e302d34dbd4e7f783' THEN RAISE EXCEPTION 'SC17_SUITE_FINGERPRINT_NOT_RENEWED'; END IF;
 eid:='EXEC-SKILL-SC17-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(eid,op,'SKILL_CREATE',encode(extensions.digest(convert_to(eid||'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'||fp||tr.execution_id,'UTF8'),'sha256'),'hex'),eid,eid,tr.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM eid OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED' OR result->>'revision_sha256' IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60' OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL THEN RAISE EXCEPTION 'SC17_REQUAL_FAILED:%',result; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op AND q.revision_sha256='a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60' AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code='TS-SKILL-OP-CREATE-V1' AND s.status='PASSED' AND s.tests_total=20 AND s.tests_passed=20 AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0 AND s.metadata->>'suite_revision_sha256'=sr)
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>20
 OR EXISTS(SELECT 1 FROM public.lf_test_suite_cases sc WHERE sc.suite_code='TS-SKILL-OP-CREATE-V1' AND sc.status='CANDIDATO' AND NOT EXISTS(SELECT 1 FROM public.lf_test_runs t WHERE t.suite_run_id=sid AND t.execution_id=eid AND t.test_code=sc.test_code AND t.status='PASS' AND t.actual_output->'passed'='true'::jsonb AND t.actual_output->>'status_override' IS NULL AND t.input_payload=sc.input_payload AND t.expected_output=sc.expected_output))
 OR public.lf_qualification_current_v1('OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS NOT TRUE THEN RAISE EXCEPTION 'SC17_REQUAL_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_after FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 IF foreign_after IS DISTINCT FROM foreign_before THEN RAISE EXCEPTION 'SC17_FOREIGN_RECEIPTS_DRIFT'; END IF;
 PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
 RAISE NOTICE 'PASS SC17_REQUAL_ONLY_CREACION_SKILL_LF %',qid;
END $requal$;

-- Learning record remains a candidate until the operational replay is verified.
DO $ekb$
BEGIN
 IF public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF') IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 OR public.lf_qualification_current_v1('OPERATION','CREACION_SKILL_LF','a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS DISTINCT FROM true THEN RAISE EXCEPTION 'SC17_EKB_QUALIFICATION_REQUIRED'; END IF;
-- SC17_EKB_BEGIN

 IF EXISTS(SELECT 1 FROM public.lf_error_knowledge WHERE codigo='LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001') THEN RAISE EXCEPTION 'SC17_EKB_DUPLICATE'; END IF;
 INSERT INTO public.lf_error_knowledge
 (id,codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,primera_vez,ultima_vez,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref,created_at,updated_at)
 VALUES (gen_random_uuid(),'LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001','GOVERNANCE_JUDGE',
 'Investigación de capacidades incompleta aceptada por Skill Creator',
 'UI_VISIBLE_TEXT_CHECK: la investigación histórica omitió OCR P0 pese a 37 pasos limpios. El candidato original sigue abierto.',
 'Inventario por activos y checks de presencia no reconciliaban capacidades, fuentes, decisiones y criterios materiales de reutilización.',
 'CAPABILITY_DISCOVERY_OMISSION_AND_PRESENCE_ONLY_PASS',
 'Buscar por capacidad en repositorio y catálogo, evaluar cada hit, decidir REUSE/ADAPT/NEW y exigir juicio material V2.7 del mismo LLM con gate antes de escribir y verificación posterior; reparar causa y repetir los criterios originales.',
 'PR #5127: 225/225 pruebas de motor; 17/17 gate SQL, 47/47 parser, 69/69 Deno; 20/20 probes y 12 búsquedas reales con 9 hits. Evaluación histórica BLOQUEO_ACCION. Pendiente replay gobernado y recibos LF/SALY; no implica cierre A05/A08/A10.',
 'HIGH',1,'2026-12-06 16:26:57+00',clock_timestamp(),'SKILL_CREATOR_SC17','#5127','CANDIDATE_REPAIRED_TESTED',
 'EXEC-SKILL-6A2E32AE7AB4DCED; diagnóstico bc8421c83cd0fa53504f8910c43fcc4dc76ce8dc84b811bcb3c2c0270c6f31c3; CI 47692403351/146217638839 HEAD 9c195dd0b6217a06ebf9c1c4013fb55d244d5685; P0 blob 66afdae222e9a071efe0c52ac5d7997e5ebd9a61.',
 'VALIDATION',ARRAY['PROGRAMADOR','REPARADOR']::text[],'R5_EROSION_PROCESO','PROCESS_DEPENDENT','ACT-0043 / CREACION_SKILL_LF / SC-17','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5126',clock_timestamp(),clock_timestamp());
 IF (SELECT count(*) FROM public.lf_error_knowledge WHERE codigo='LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001' AND estado='CANDIDATE_REPAIRED_TESTED')<>1 THEN RAISE EXCEPTION 'SC17_EKB_READBACK'; END IF;
 RAISE NOTICE 'PASS SC17_EKB_CANDIDATE_RECORDED';
-- SC17_EKB_END
END $ekb$;
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND e.manifest#>>'{router_authority_receipt,operation_code}'='ACTUALIZACION_DB_LF'
 AND e.manifest#>>'{router_authority_receipt,execution_id}'=e.execution_id
 AND e.manifest#>>'{router_authority_receipt,target_path}'=e.target_path
 AND e.manifest#>>'{router_authority_receipt,fingerprint_sha256}' ~ '^[0-9a-f]{64}$' FOR UPDATE;
 IF coalesce(tr.manifest->>'head_sha','') !~ '^[0-9a-f]{40}$' OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM '790cde6bbdd0245bc453eb24b74a0ba8acbb089f886afb2e302d34dbd4e7f783'
 OR public.lf_qualification_current_v1('OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS DISTINCT FROM false
 OR md5(pg_get_functiondef('public.lf_eval_strategy_matrix_probe_v1(jsonb,text,text,text)'::regprocedure)) IS DISTINCT FROM 'e59e4204606243e5c7d51354c414deb8'
 OR md5(pg_get_functiondef('public.lf_operation_requalification_bootstrap_v1(text,text,text,text,text,text,text)'::regprocedure)) IS DISTINCT FROM '19ed5446c3bf9ebc0ae9c8a068856635'
 OR md5(pg_get_functiondef('public.lf_run_operation_qualification_v1(text,text)'::regprocedure)) IS DISTINCT FROM 'ecd049a3950ff6226acae41e8e425731'
 OR md5(pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure)) IS DISTINCT FROM 'fe08a25c8e3c023d7181194d2dfdee0d'
 THEN RAISE EXCEPTION 'SC17_REQUAL_PREIMAGE_DRIFT'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_before FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
-- SC17_REBIND_BEGIN
 UPDATE public.lf_test_suite_cases SET metadata=jsonb_set(metadata||jsonb_build_object('sc17_previous_revision_binding',metadata->'sc12_revision_binding'),'{sc12_revision_binding}',(metadata->'sc12_revision_binding')||jsonb_build_object('revision_sha256','a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60','sc17_delta_evidence',$ev${"kind":"SC17_PG17_SHARED_ENGINE_GATE_DELTA","source_pr":5127,"head":"489518fdf207e05c3d36ee0af038920af9f6769f","ci_run_id":"47691091556","ci_job_id":"146213492993","old_revision":"87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72","new_revision":"a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60","shared_judge_tests":225,"pg17_gate_cases":17,"parser_tests":47,"deno_tests":69,"policy_hash":"b8c9e5498652afc2e3c91321f0059bd7c9a4df7a1a0c33cc4f8fe12703c3bb97","historical_diagnostic_receipt":"bc8421c83cd0fa53504f8910c43fcc4dc76ce8dc84b811bcb3c2c0270c6f31c3","scope":"ISOLATED_PG17_AND_NATIVE_TRANSPORT_FIXTURES; no actual skill invocation, no lifecycle acceptance","sc17_exact_binding_replay":{"head":"9c195dd0b6217a06ebf9c1c4013fb55d244d5685","run":"47692403351","job":"146217638839","qualification_probes":20,"scoped_bindings":6,"discovery_searches":12,"discovery_hits":9,"discovery_bytes":8099,"ocr_p0_blob":"66afdae222e9a071efe0c52ac5d7997e5ebd9a61","factory_blob":"d07ef95735a9425ec9630602f67a327ae5379c8f","scope":"ISOLATED_PG17 + REAL_REPO_GIT_DISCOVERY; NOT_LIVE_QUALIFICATION_OR_INVOCATION"}}$ev$::jsonb)),
 updated_by_execution_id=tr.execution_id,updated_at=clock_timestamp()
 WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND test_code IN ('A01','A02','A03','A04','A06','A07','A09') AND status='CANDIDATO' AND input_payload->>'probe_code'='SKILL_FACTORY_ACCEPTANCE_CASE'
 AND metadata#>>'{sc12_revision_binding,revision_sha256}'='87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72' AND metadata#>>'{sc12_revision_binding,result}'='PASS'
 AND metadata#>>'{sc12_revision_binding,guard_md5}'='f971dce47692f8b83279cffe8884023c'
 AND metadata#>>'{sc12_revision_binding,contract_sha}'='4969d85792ac42fab66672d7b99c8de809297408'
 AND NOT metadata?'sc17_previous_revision_binding';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>7 THEN RAISE EXCEPTION 'SC17_REQUAL_CASE_COUNT:%',n; END IF;
-- SC17_REBIND_END
-- SC17_PROBE_CHECK_BEGIN
 n:=0;
 FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE suite_code='TS-SKILL-OP-CREATE-V1' AND status='CANDIDATO' ORDER BY test_order LOOP
 IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60')->>'passed' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'SC17_NEW_REVISION_CASE_FAILED:%',c.test_code; END IF;
 IF c.test_code LIKE 'A%' THEN
 IF public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,'87af16d44d7947f991379623e4fc5b4e6946ef526e74b41609d91a489efdbb72')->>'passed' IS DISTINCT FROM 'false' OR public.lf_eval_strategy_matrix_probe_v1(c.input_payload,'OPERATION',op,repeat('a',64))->>'passed' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'SC17_REVISION_BYPASS:%',c.test_code; END IF;
 END IF; n:=n+1; RAISE NOTICE 'PASS SC17_REQUAL_CASE %',c.test_code;
 END LOOP; IF n<>20 THEN RAISE EXCEPTION 'SC17_REQUAL_TOTAL_CASE_COUNT:%',n; END IF;
-- SC17_PROBE_CHECK_END
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op); sr:=public.lf_test_suite_revision_sha256_v1('TS-SKILL-OP-CREATE-V1');
 IF fp IS NOT DISTINCT FROM '790cde6bbdd0245bc453eb24b74a0ba8acbb089f886afb2e302d34dbd4e7f783' THEN RAISE EXCEPTION 'SC17_SUITE_FINGERPRINT_NOT_RENEWED'; END IF;
 eid:='EXEC-SKILL-SC17-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(eid,op,'SKILL_CREATE',encode(extensions.digest(convert_to(eid||'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'||fp||tr.execution_id,'UTF8'),'sha256'),'hex'),eid,eid,tr.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM eid OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED' OR result->>'revision_sha256' IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60' OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL THEN RAISE EXCEPTION 'SC17_REQUAL_FAILED:%',result; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op AND q.revision_sha256='a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60' AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code='TS-SKILL-OP-CREATE-V1' AND s.status='PASSED' AND s.tests_total=20 AND s.tests_passed=20 AND s.tests_failed=0 AND s.tests_blocked=0 AND s.tests_review_required=0 AND s.metadata->>'suite_revision_sha256'=sr)
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>20
 OR EXISTS(SELECT 1 FROM public.lf_test_suite_cases sc WHERE sc.suite_code='TS-SKILL-OP-CREATE-V1' AND sc.status='CANDIDATO' AND NOT EXISTS(SELECT 1 FROM public.lf_test_runs t WHERE t.suite_run_id=sid AND t.execution_id=eid AND t.test_code=sc.test_code AND t.status='PASS' AND t.actual_output->'passed'='true'::jsonb AND t.actual_output->>'status_override' IS NULL AND t.input_payload=sc.input_payload AND t.expected_output=sc.expected_output))
 OR public.lf_qualification_current_v1('OPERATION',op,'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS NOT TRUE THEN RAISE EXCEPTION 'SC17_REQUAL_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256)) ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_after FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 IF foreign_after IS DISTINCT FROM foreign_before THEN RAISE EXCEPTION 'SC17_FOREIGN_RECEIPTS_DRIFT'; END IF;
 PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
 RAISE NOTICE 'PASS SC17_REQUAL_ONLY_CREACION_SKILL_LF %',qid;
END $requal$;

-- Learning record remains a candidate until the operational replay is verified.
DO $ekb$
BEGIN
 IF public.lf_operation_revision_sha256_v1('CREACION_SKILL_LF') IS DISTINCT FROM 'a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60'
 OR public.lf_qualification_current_v1('OPERATION','CREACION_SKILL_LF','a915e5a5216a87a23a3937e8d9364b4fd851b11cabc4a4215de267c5768dbf60') IS DISTINCT FROM true THEN RAISE EXCEPTION 'SC17_EKB_QUALIFICATION_REQUIRED'; END IF;
-- SC17_EKB_BEGIN

 IF EXISTS(SELECT 1 FROM public.lf_error_knowledge WHERE codigo='LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001') THEN RAISE EXCEPTION 'SC17_EKB_DUPLICATE'; END IF;
 INSERT INTO public.lf_error_knowledge
 (id,codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,primera_vez,ultima_vez,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref,created_at,updated_at)
 VALUES (gen_random_uuid(),'LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001','GOVERNANCE_JUDGE',
 'Investigación de capacidades incompleta aceptada por Skill Creator',
 'UI_VISIBLE_TEXT_CHECK: la investigación histórica omitió OCR P0 pese a 37 pasos limpios. El candidato original sigue abierto.',
 'Inventario por activos y checks de presencia no reconciliaban capacidades, fuentes, decisiones y criterios materiales de reutilización.',
 'CAPABILITY_DISCOVERY_OMISSION_AND_PRESENCE_ONLY_PASS',
 'Buscar por capacidad en repositorio y catálogo, evaluar cada hit, decidir REUSE/ADAPT/NEW y exigir juicio material V2.7 del mismo LLM con gate antes de escribir y verificación posterior; reparar causa y repetir los criterios originales.',
 'PR #5127: 225/225 pruebas de motor; 17/17 gate SQL, 47/47 parser, 69/69 Deno; 20/20 probes y 12 búsquedas reales con 9 hits. Evaluación histórica BLOQUEO_ACCION. Pendiente replay gobernado y recibos LF/SALY; no implica cierre A05/A08/A10.',
 'HIGH',1,'2026-12-06 16:26:57+00',clock_timestamp(),'SKILL_CREATOR_SC17','#5127','CANDIDATE_REPAIRED_TESTED',
 'EXEC-SKILL-6A2E32AE7AB4DCED; diagnóstico bc8421c83cd0fa53504f8910c43fcc4dc76ce8dc84b811bcb3c2c0270c6f31c3; CI 47692403351/146217638839 HEAD 9c195dd0b6217a06ebf9c1c4013fb55d244d5685; P0 blob 66afdae222e9a071efe0c52ac5d7997e5ebd9a61.',
 'VALIDATION',ARRAY['PROGRAMADOR','REPARADOR']::text[],'R5_EROSION_PROCESO','PROCESS_DEPENDENT','ACT-0043 / CREACION_SKILL_LF / SC-17','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5126',clock_timestamp(),clock_timestamp());
 IF (SELECT count(*) FROM public.lf_error_knowledge WHERE codigo='LF-SKILL-CREATOR-CAPABILITY-DISCOVERY-20261206-001' AND estado='CANDIDATE_REPAIRED_TESTED')<>1 THEN RAISE EXCEPTION 'SC17_EKB_READBACK'; END IF;
 RAISE NOTICE 'PASS SC17_EKB_CANDIDATE_RECORDED';
-- SC17_EKB_END
END $ekb$;
