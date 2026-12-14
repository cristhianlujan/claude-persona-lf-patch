-- D03: governed declaration of a non-effect stage/event contract, not runtime admission.
-- Existing effect candidate remains inactive and byte-identical. No new grant or effect.
BEGIN;
DO $bind$
DECLARE tr public.lf_operation_execution%ROWTYPE; r public.lf_operation_registry%ROWTYPE;
 old public.lf_operation_contracts%ROWTYPE; source_event record; actor text; reserve0 jsonb;
 p jsonb; event0 jsonb; allowed0 jsonb; decl jsonb; step_sha text; producer_sha text; revision text;
 ctx jsonb; mapped jsonb; proof jsonb; rule0 record; norm0 jsonb; n int; new_c text:='CONTRACT-HARNESS-SANDBOX-AUDIT-D03-READBACK-v0.1';
 op text:='HARNESS_SANDBOX_AUDIT_LF'; st text:='normative_readback'; fact0 text:='execution_pinned_required_contract_preserved';
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_d03_readonly_stage_binding_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND EXISTS(SELECT 1 FROM public.lf_operation_execution_steps s WHERE s.execution_id=e.execution_id AND s.step_id='preflight' AND s.status='PASS_CLEAN')
 FOR SHARE;
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'D03_STAGE_TRAIN_AUTHORITY_REQUIRED'; END IF;
 SELECT * INTO STRICT r FROM public.lf_operation_registry WHERE operation_code=op FOR UPDATE;
 SELECT * INTO STRICT old FROM public.lf_operation_contracts WHERE operation_code=op AND contract_code='CONTRACT-HARNESS-SANDBOX-AUDIT-LF-v0.1' FOR SHARE;
 IF r.status IS DISTINCT FROM 'CANDIDATO_READ_ONLY' OR r.lifecycle_state_code IS DISTINCT FROM 'OP_CANDIDATE'
 OR r.source_repo IS DISTINCT FROM tr.target_repo OR old.status IS DISTINCT FROM 'CANDIDATO_READ_ONLY'
 OR old.contract_sha IS DISTINCT FROM 'da6fffe60c2a6c337ab1eebaaf83775a66242403d627b4795f77b2db4c9ca79c'
 OR old.allowed->'runtime_effect_enabled' IS DISTINCT FROM 'false'::jsonb
 OR old.allowed->'production_allowed' IS DISTINCT FROM 'false'::jsonb
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution b WHERE b.execution_id=r.created_by_execution_id AND b.status='COMPLETED'
 AND b.manifest#>>'{bootstrap_closure_proof,scope}'='CANDIDATE_DECLARATION_PROVENANCE_ONLY')
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.operation_code=op)
 OR EXISTS(SELECT 1 FROM public.lf_operation_steps s WHERE s.operation_code=op)
 OR EXISTS(SELECT 1 FROM public.lf_operation_step_contracts s WHERE s.operation_code=op)
 OR (SELECT count(*) FROM public.lf_operation_contracts c WHERE c.operation_code=op)<>1
 THEN RAISE EXCEPTION 'D03_STAGE_DECLARATION_PREIMAGE_DRIFT'; END IF;
 SELECT e.event_type,e.contract_version,e.contract_sha256 INTO STRICT source_event
 FROM private.lf_event_type_contracts_v2 e WHERE e.event_type='STEP_EVIDENCE' AND e.active;
 IF source_event.contract_sha256 !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'D03_EVENT_CONTRACT_UNATTESTED';END IF;
 producer_sha:=encode(sha256(convert_to(pg_get_functiondef('public.lf_execution_facts_v1(text,text)'::regprocedure),'UTF8')),'hex');
 IF coalesce(producer_sha,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'D03_PRODUCER_DEFINITION_UNATTESTED';END IF;
 p:=jsonb_build_object('scope','D03_READONLY_STAGE_DECLARATION','operation_code',op,'step_id',st,'prior_contract_sha256',old.contract_sha,
 'event_contract_sha256',source_event.contract_sha256,'producer_sha256',producer_sha,'runtime_activation',false,
 'source_train_execution_id',tr.execution_id,'source_train_request_sha256',tr.request_sha256);
 actor:='EXEC-BOOTSTRAP-D03-STAGE-R'||(tr.manifest->>'train_run_id');
 reserve0:=public.fn_lf_operation_reserve_execution_v1(actor,'VULNERABILITY_COVERAGE_REPAIR_LF','OPERATION_PROTOCOL_REPAIR',op,
 'governed-d03-stage-declaration:'||tr.execution_id,private.lf_sha256_jsonb_v1(p),tr.execution_id,tr.target_repo,tr.target_path,
 p||jsonb_build_object('governance_bootstrap',true,'bootstrap_operation_code',op,'bootstrap_status_ceiling','SANDBOX_ACTIVE',
 'candidate_only',true,'production_allowed',false,'runtime_activation',false));
 IF reserve0->>'execution_id' IS DISTINCT FROM actor OR reserve0->>'status' IS DISTINCT FROM 'IN_PROGRESS'
 THEN RAISE EXCEPTION 'D03_STAGE_PROVENANCE_RESERVATION_FAILED'; END IF;
 -- ACTIVE is a current contract declaration for the reader only; registry remains
 -- OP_CANDIDATE, no activation, writer, admission, or active operational judge.
 INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,execution_order,required,evidence_required,source_path,active,created_by_execution_id)
 VALUES(op,1,st,1,true,'EXACT_NORMATIVE_READBACK',tr.target_path,true,actor);
 INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,input_required,resolver_ref,
 output_payload,blocking_code,mini_judge_code,required_evidence_keys,status,notes,created_by_execution_id)
 VALUES(op,st,1,1,'CONTRACT_D03_NORMATIVE_READBACK','Read the pinned execution revision and its normative evidence; no mutation.',
 '["sealed_occurrence","operation_revision_pin","step_contract_pin"]'::jsonb,'public.lf_execution_facts_v1(text,text)',
 '{"normative_fact_material":"object","effect_authority":false}'::jsonb,'D03_NORMATIVE_AUTHORITY_UNATTESTED','J_D03_NORMATIVE_READBACK',
 '["prepared_receipt_sha256","ledger_receipt_ref","normative_decision_receipt"]'::jsonb,'ACTIVE',
 'Context declaration only. No operation admission or effect qualification.',actor);
 INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_path,pass_if,fail_if,status,created_by_execution_id)
 VALUES(op,'J_D03_NORMATIVE_READBACK',tr.target_path,
 '["exact prepared occurrence","provider-bound ledger readback","competent normative decision"]'::jsonb,
 '["missing authority or mismatch","unbound or undetermined normative result","effect authority inferred"]'::jsonb,
 'CANDIDATO_READ_ONLY',actor);
 step_sha:=private.lf_step_contract_set_v1(op)->>st;
 IF coalesce(step_sha,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'D03_STEP_CONTRACT_DIGEST_UNRESOLVED'; END IF;
 event0:=jsonb_build_object('step_id',st,'harness_action','PRODUCE','event_code',source_event.event_type,
 'event_contract_sha256',source_event.contract_sha256,'step_contract_sha256',step_sha,
 'producer_ref','public.lf_execution_facts_v1(text,text)','producer_definition_sha256',producer_sha,
 'normative_outputs',jsonb_build_array(jsonb_build_object('output_code','PIN_PRESERVED','resolver_id','LF_SUPABASE_READBACK_V1',
 'fact_resolver_refs',jsonb_build_object(fact0,'supabase://public/lf_execution_facts_v1#resolved/execution_pinned_required_contract_preserved'))));
 allowed0:=jsonb_build_object('runtime_effect_enabled',false,'sandbox_only',true,'production_allowed',false,
 'authority_ceiling','CONTEXT_DECLARATION_ONLY','lifecycle',jsonb_build_object('domain','plataforma','version',1,'events',jsonb_build_array(event0)));
 decl:=jsonb_build_object('operation_code',op,'contract_code',new_c,'contract_path',tr.target_path,
 'allowed',allowed0,'required_before_write','[]'::jsonb,'required_after_write','[]'::jsonb,
 'blocked','["ALL_MUTATION","RUNTIME_ADMISSION","EFFECT_AUTHORIZATION","PRODUCTION"]'::jsonb);
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,blocked,status,created_by_execution_id)
 VALUES(op,new_c,tr.target_path,private.lf_sha256_jsonb_v1(decl),allowed0,decl->'blocked','ACTIVE',actor);
 revision:=public.lf_operation_revision_sha256_v1(op);
 ctx:=private.lf_operation_stage_contract_readback_v1(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1',
 'mode','CURRENT','operation_code',op,'step_id',st,'operation_contract_code',new_c,'event_code',source_event.event_type,
 'request_ref','supabase://public/lf_operation_execution/'||actor));
 mapped:=plataforma.nucleo_contexto_consumo_v1(ctx,'NO_EFFECT');
 IF ctx->>'state' IS DISTINCT FROM 'PRESENT' OR ctx->>'operation_revision_sha256' IS DISTINCT FROM revision
 OR ctx#>>'{stage,contract_sha256}' IS DISTINCT FROM step_sha OR ctx#>>'{event,contract_sha256}' IS DISTINCT FROM source_event.contract_sha256
 OR mapped->>'status' IS DISTINCT FROM 'CONTEXT_MAPPED' OR mapped->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 OR mapped->'context_authority_verified' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'D03_STAGE_READBACK_FAILED input=% output=%',decl,ctx||jsonb_build_object('mapped',mapped); END IF;
 SELECT v.regla,v.version,v.condicion,v.ficha INTO STRICT rule0 FROM plataforma.nucleo_regla_versiones v
 WHERE v.regla='VERSIONED_CONTRACT_BOUNDARY' AND v.estado='PUBLICADA' AND v.vigente_hasta IS NULL;
 norm0:=plataforma.nucleo_aplicabilidad_grupos_v1(rule0.condicion,rule0.ficha->'aplicabilidad',mapped->'context');
 -- A mapped request is not an occurrence. Do not set BOUND or create a false
 -- normative decision. Preserve the real output for the next binding obligation.
 IF norm0->'effect_authority' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'D03_UNEXPECTED_NORMATIVE_EFFECT_AUTHORITY';END IF;
 proof:=jsonb_build_object('schema_version','LF_D03_STAGE_DECLARATION_READBACK_V1','scope','CONTEXT_DECLARATION_ONLY',
 'source_train_execution_id',tr.execution_id,'operation_revision_sha256',revision,'step_contract_sha256',step_sha,
 'declaration_sha256',private.lf_sha256_jsonb_v1(decl),'stage_input',jsonb_build_object('operation_code',op,'step_id',st,'contract_code',new_c,'event_code',source_event.event_type),
 'stage_output',ctx,'normative_context',mapped,'rule',rule0.regla,'rule_version',rule0.version,'normative_output',norm0,
 'effect_authority',false,'runtime_activation',false);
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_registry x WHERE x.operation_code=op AND x.status='CANDIDATO_READ_ONLY' AND x.lifecycle_state_code='OP_CANDIDATE')
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_contracts x WHERE x.operation_code=op AND x.contract_code=old.contract_code AND to_jsonb(x)=to_jsonb(old))
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution x WHERE x.operation_code=op)
 OR EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings x WHERE x.operation_code=op AND x.status='ACTIVE_ENFORCEMENT')
 OR EXISTS(SELECT 1 FROM public.lf_operation_contracts x WHERE x.operation_code=op AND x.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
 AND (x.allowed->'runtime_effect_enabled' IS DISTINCT FROM 'false'::jsonb OR x.allowed ? 'sandbox_construction'))
 THEN RAISE EXCEPTION 'D03_DECLARATION_SCOPE_EXCEEDED'; END IF;
 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),updated_by_execution_id=actor,
 manifest=manifest||jsonb_build_object('registration_result','D03_READONLY_STAGE_DECLARED','stage_declaration_readback',proof,'stage_declaration_receipt_sha256',private.lf_sha256_jsonb_v1(proof))
 WHERE execution_id=actor AND status='IN_PROGRESS' AND lease_owner IS NULL AND lease_fence=0;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=actor AND e.status='COMPLETED'
 AND e.manifest->>'stage_declaration_receipt_sha256'=private.lf_sha256_jsonb_v1(proof))
 THEN RAISE EXCEPTION 'D03_STAGE_PROVENANCE_CLOSE_FAILED'; END IF;
 RAISE NOTICE 'D03_STAGE_DECLARATION_READBACK=%',proof;
END $bind$;
COMMIT;
