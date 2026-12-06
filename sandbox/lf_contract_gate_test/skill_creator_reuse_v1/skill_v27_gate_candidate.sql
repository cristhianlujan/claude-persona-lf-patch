-- SC17 candidate only. No production migration, role grant or operation activation.
-- The existing native OIDC runner evaluates the shared V2.7 engine.
-- The database resolves exact material, requires its receipt and rejects stale/negative results.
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
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,receipt_hash}' ~ '^[a-f0-9]{64}
 IF length(f)-length(replace(f,anchor,''))<>length(anchor) THEN RAISE EXCEPTION 'SC17_TRUST_ANCHOR_DRIFT'; END IF;
 f:=replace(f,anchor,replacement);
 EXECUTE f;
END $patch$;
) then
      v_hard:=v_hard||jsonb_build_array('SKILL_V27_PREWRITE_RECEIPT_REQUIRED');
    end if;
    if p_step_id='close' and not exists(select 1 from public.lf_operation_execution_steps se where se.execution_id=p_execution_id
       and se.step_id='contract_judge' and se.status='STEP_CLEAN_PASS'
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,decision}'='SIN_BLOQUEO_EN_PUERTA_CANDIDATA'
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,execution_id}'=p_execution_id
       and se.evidence_payload#>>'{skill_v27_receipt,receipt,receipt_hash}' ~ '^[a-f0-9]{64}
 IF length(f)-length(replace(f,anchor,''))<>length(anchor) THEN RAISE EXCEPTION 'SC17_TRUST_ANCHOR_DRIFT'; END IF;
 f:=replace(f,anchor,replacement);
 EXECUTE f;
END $patch$;
) then
      v_hard:=v_hard||jsonb_build_array('SKILL_V27_FINAL_RECEIPT_REQUIRED');
    end if;
  end if;

  if jsonb_array_length(v_hard)>0 then$new$;
 IF length(f)-length(replace(f,anchor,''))<>length(anchor) THEN RAISE EXCEPTION 'SC17_TRUST_ANCHOR_DRIFT'; END IF;
 f:=replace(f,anchor,replacement);
 EXECUTE f;
END $patch$;
