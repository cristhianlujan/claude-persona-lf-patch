-- Existing lifecycle/D03 test transaction; all inputs, source authority and
-- ledger rows below are disposable fixtures, never official runtime claims.
-- Exact predecessor implementation from 20261216115029 is not otherwise
-- installed in this reduced lifecycle fixture. No new predecessor behavior.
CREATE FUNCTION private.lf_execution_facts_minor_v1(p_execution_id text,p_stage text) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path=pg_catalog,private AS $minor$
DECLARE f jsonb;
BEGIN
 f:=public.lf_execution_facts_v1(p_execution_id,p_stage);
 IF f->>'outcome' IS DISTINCT FROM 'RESOLVED' THEN RETURN f; END IF;
 f:=jsonb_set(f,'{resolved,canonical_terminal_readback_present}',
   coalesce(f#>'{continuity_readback,terminal,canonical_terminal_readback}','null'::jsonb),true);
 RETURN jsonb_set(f,'{resolved_count}',to_jsonb((SELECT count(*) FROM jsonb_each(f->'resolved') x WHERE x.value<>'null'::jsonb)));
END $minor$;
\ir zero_cost_producer_candidate.sql
DO $zero$
DECLARE e text; le text; orch text; cap text:='FIXTURE_D03_PRODUCER';
 plan text:=private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())); 
 revision text:=substr(private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())),1,40);
 mode0 text; req text; i int; n int:=0; d jsonb; out0 jsonb; conf jsonb; auth jsonb;
 prep jsonb; mat jsonb; rb jsonb; a jsonb; p jsonb; f jsonb; before0 jsonb; old0 jsonb; safe jsonb;
 output_code text:='ZERO_COST_PREFLIGHT'; gate0 text:='PRODUCER_READBACK';
 kind0 text:='SOURCE_PRODUCER_READBACK'; subject0 text:='HARNESS_OCCURRENCE'; resolver0 text:='LF_SUPABASE_READBACK_V1';
 keys0 text[]:=ARRAY['runtime_real_autorizado','costo_cero_acreditado','openai_api_live','evidencia_sustituta','bypass_generador','atestacion_requerida_disponible'];
 added text[]:=ARRAY['runtime_real_autorizado','costo_cero_acreditado','evidencia_sustituta','bypass_generador','atestacion_requerida_disponible'];
 condition0 jsonb:='{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"atestacion_requerida_disponible"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":false},"izq":{"hecho":"bypass_generador"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":false},"izq":{"hecho":"evidencia_sustituta"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":false},"izq":{"hecho":"openai_api_live"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"costo_cero_acreditado"}},"izq":{"op":"!=","der":{"lit":true},"izq":{"hecho":"runtime_real_autorizado"}}}}}}}';
BEGIN
 INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato) SELECT x,'boolean' FROM unnest(keys0) x ON CONFLICT(codigo) DO NOTHING;
 UPDATE plataforma.nucleo_hechos SET tipo_dato='boolean' WHERE codigo=ANY(keys0);
 -- Positive explicit no requirement, positive required/available, and required/unavailable.
 FOR i IN 1..3 LOOP
   e:='EXEC-ZERO-'||gen_random_uuid()::text; le:='EXEC-ZERO-LEDGER-'||gen_random_uuid()::text;
   orch:='EXEC-ZERO-ORCH-'||gen_random_uuid()::text;
   mode0:=CASE WHEN i=1 THEN 'GPT_NATIVE' ELSE 'CLAUDE_NATIVE' END;
   req:=CASE WHEN i=1 THEN 'NOT_REQUIRED' ELSE 'REQUIRED' END;
   auth:=jsonb_build_object('authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1',
      'request_sha256',private.lf_sha256_jsonb_v1(to_jsonb(gen_random_uuid())));
   INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
   VALUES(e,'OP_GENERICA','PERFIL',e,'fixture','profiles/fixture','IN_PROGRESS',
     jsonb_build_object('executor_mode',mode0,'capability_code',cap,'orchestrator_execution_id',orch,'plan_digest',plan,
       'executor_admission_receipt',jsonb_build_object('admitted',true,'executor_mode',mode0,'profile_code',e,
       'code','PROFILE_EXECUTION_NATIVE_MODE_ADMITTED','remote_runtime_required',false))),
   (le,'OP_GENERICA','CAPABILITY',le,'fixture','fixture/ledger','IN_PROGRESS',
     jsonb_build_object('capability_code','EVIDENCE_LEDGER','orchestrator_execution_id',orch,'plan_digest',plan));
   INSERT INTO public.lf_capability_binding SELECT le,capability_code,version,manifest_sha256,'BOUND'
    FROM public.lf_capability_current WHERE capability_code='EVIDENCE_LEDGER';
   INSERT INTO private.lf_orchestrator_dispatch_receipts_v1 VALUES(orch,le,'EVIDENCE_LEDGER',plan);
   INSERT INTO public.lf_operation_execution_steps VALUES(e,0,'init_execution','STEP_CLEAN_PASS','fixture://init','{}');
   PERFORM public.lf_execution_admit_v1(e);
   before0:=private.lf_execution_facts_minor_v1(e,'E1');
   conf:=jsonb_build_object('schema_version','LF_ZERO_COST_RUNTIME_ADMISSION_CANDIDATE_V1',
      'pre_invocation',jsonb_build_object('lifecycle_stage','E1','step_id','init_execution','harness_action','ADMIT','output_code',output_code),
      'modes',jsonb_build_object(mode0,jsonb_build_object('attestation_requirement',req,'requirement_authority_ref','fixture://explicit-contract-decision')));
   SELECT jsonb_object_agg(k,'fixture://admission/'||k) INTO out0 FROM unnest(keys0) k
     WHERE req='REQUIRED' OR k<>'atestacion_requerida_disponible';
   out0:=jsonb_build_object('output_code',output_code,'resolver_id',resolver0,'fact_resolver_refs',out0,
      'material_source',jsonb_build_object('mode','VERIFIED_LEDGER_READBACK','gate_code',gate0,'receipt_kind',kind0,'subject_type',subject0));
   d:=jsonb_build_object('step_id','init_execution','harness_action','ADMIT','event_code','EXECUTION_REGISTERED',
     'event_contract_sha256',(SELECT contract_sha256 FROM private.lf_event_type_contracts_v2 WHERE event_type='EXECUTION_REGISTERED'),
     'step_contract_sha256',(private.lf_execution_pin_current_v1(e,'STEP_CONTRACT_SET')).pin_payload->'steps'->>'init_execution',
     'producer_ref','public.fixture_stage_producer_v1(text)',
     'producer_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.fixture_stage_producer_v1(text)'::regprocedure),'UTF8')),'hex'),
     'normative_outputs',jsonb_build_array(out0));
   UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{lifecycle,events}',jsonb_build_array(d))
     ||jsonb_build_object('zero_cost_runtime_v1',conf) WHERE contract_code='CONTRACT-OP';
   prep:=public.lf_execution_transition_decide_v1(e,'init_execution','ADMIT',auth);
   PERFORM pg_temp.ok(prep#>>'{occurrence_binding,phase}'='PREPARED','zero cost sealed candidate occurrence');
   f:=private.lf_execution_facts_zero_cost_candidate_v1(e,'E1');
   PERFORM pg_temp.ok(f#>'{resolved,atestacion_requerida_disponible}'='null'::jsonb
     AND f#>'{resolved,runtime_real_autorizado}'='null'::jsonb,'no trusted source remains unknown');n:=n+1;
   SELECT jsonb_object_agg(k,jsonb_build_object('resolver_ref','fixture://admission/'||k,'value',
      CASE WHEN k IN ('runtime_real_autorizado','costo_cero_acreditado') THEN true
      WHEN k='atestacion_requerida_disponible' THEN i=2 ELSE false END)) INTO safe
    FROM unnest(keys0) k WHERE req='REQUIRED' OR k<>'atestacion_requerida_disponible';
   rb:=jsonb_build_object('schema_version','LF_DECLARED_PRODUCER_READBACK_V1','occurrence',prep->'occurrence',
    'output_code',output_code,'producer_revision',prep#>>'{occurrence,operation_revision_sha256}',
    'producer_digest',d->>'producer_definition_sha256','resolver_id',resolver0,'source_head_sha',revision,
    'fixture_only',false,'effect_authority',false,'facts',safe);
   -- The local registry/writer fixtures are explicit; no official receipt or validator authority.
   -- Preserve the append-only Ledger: an unverified observation is a separate
   -- canonical receipt, never an UPDATE of the eventual verified receipt.
   a:=public.fn_lf_evidence_ledger_anchor_v1(e,cap,gate0,kind0,subject0,prep#>>'{occurrence,event_id}',
    private.lf_sha256_jsonb_v1(rb),revision,prep#>>'{occurrence,authority_receipt_ref}',resolver0,
    'SUPABASE','supabase://fixture/zero-cost/unverified','SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','ANCHORED',
    '{"fixture_authority_only":true}',jsonb_build_object('producer_readback',rb),le);
   PERFORM pg_temp.ok(a->>'decision'='ANCHORED' AND a->>'verification_state'='ANCHORED'
     AND private.lf_execution_facts_zero_cost_candidate_v1(e,'E1')#>'{resolved,atestacion_requerida_disponible}'='null'::jsonb,
     'unverified source unavailable');n:=n+1;
   a:=public.fn_lf_evidence_ledger_anchor_v1(e,cap,gate0,kind0,subject0,prep#>>'{occurrence,event_id}',
    private.lf_sha256_jsonb_v1(rb),revision,prep#>>'{occurrence,authority_receipt_ref}',resolver0,
    'SUPABASE','supabase://fixture/zero-cost/source','SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
    '{"provider_readback_verified":true,"digest_recomputed":true,"fixture_authority_only":true}',
    jsonb_build_object('producer_readback',rb),le);
   PERFORM pg_temp.ok(a->>'decision'='ANCHORED','zero cost fixture source anchored');
   mat:=private.lf_harness_prepare_fact_material_candidate_v1(e,'init_execution','ADMIT',prep->>'receipt_sha256',output_code);
   PERFORM pg_temp.ok(mat->>'state'='MATERIAL_PREPARED' AND mat->'effect_authority'='false'::jsonb,'D03 generic source material');n:=n+1;
   f:=private.lf_execution_facts_zero_cost_candidate_v1(e,'E1');
   PERFORM pg_temp.ok(f#>'{resolved,atestacion_requerida_disponible}'=to_jsonb(i<>3)
     AND f#>'{resolved,runtime_real_autorizado}'='true'::jsonb
     AND f#>'{resolved,costo_cero_acreditado}'='true'::jsonb
     AND f#>'{resolved,bypass_generador}'='false'::jsonb
     AND f#>'{resolved,evidencia_sustituta}'='false'::jsonb
     AND f#>'{resolved,openai_api_live}'='false'::jsonb,'six observed candidate facts '||f::text);n:=n+1;
   old0:=private.lf_execution_facts_minor_v1(e,'E1');
   PERFORM pg_temp.ok(((f->'resolved')-added)=(old0->'resolved') AND f->>'schema_version'=old0->>'schema_version',
     'old reader fields preserved');n:=n+1;
   -- Existing evaluator, original published condition copied by reference in candidate spec.
   PERFORM pg_temp.ok(plataforma.nucleo_eval_v1(condition0,jsonb_strip_nulls(f->'resolved'))=to_jsonb(i=3),
      'all-six safe tuple allowed, required/unavailable violates');n:=n+1;
   -- Missing requirement and wrong stage must retain unknown; no fallback to not required.
   UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{zero_cost_runtime_v1,modes}','{}')
      WHERE contract_code='CONTRACT-OP';
   PERFORM pg_temp.ok(private.lf_execution_facts_zero_cost_candidate_v1(e,'E1')#>'{resolved,atestacion_requerida_disponible}'='null'::jsonb,
     'undeclared mode remains unknown');n:=n+1;
   UPDATE public.lf_operation_contracts SET allowed=jsonb_set(allowed,'{zero_cost_runtime_v1}',conf)
      WHERE contract_code='CONTRACT-OP';
   PERFORM pg_temp.ok(private.lf_execution_facts_zero_cost_candidate_v1(e,'E2')#>'{resolved,atestacion_requerida_disponible}'='null'::jsonb,
     'wrong stage unknown');n:=n+1;
 END LOOP;
 PERFORM pg_temp.ok(NOT has_function_privilege('service_role','private.lf_execution_facts_zero_cost_candidate_v1(text,text)','EXECUTE'),
   'no new grant');n:=n+1;
 RAISE NOTICE 'LF_ZERO_COST_PRODUCER_CANDIDATE_PASS cases=% fixture_only=true effect_authority=false',n;
END $zero$;
