-- #5663/7590405568: compatible action discriminator, no rule/authority activation.
BEGIN;
CREATE OR REPLACE FUNCTION plataforma.nucleo_momento_coincide_v1(p_selector jsonb,p_contexto jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path TO pg_catalog AS $fn$
DECLARE required0 text[]:=ARRAY['lifecycle_stage','event_contract_ref','event_contract_sha256','domain','effect_scope'];
BEGIN
 IF jsonb_typeof(p_selector) IS DISTINCT FROM 'object' OR jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' THEN RETURN false;END IF;
 IF NOT p_selector ? 'selector_kind' THEN RETURN p_selector=p_contexto;END IF;
 IF p_selector->>'selector_kind'='SHARED_EVENT_ACTION_CONTRACT' THEN
  required0:=required0||ARRAY['harness_action','occurrence_schema_version'];
  IF p_selector->>'occurrence_schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
    OR coalesce(p_selector->>'harness_action','') !~ '^[A-Z][A-Z_]* OR NOT p_selector ?& required0 OR (SELECT count(*) FROM jsonb_object_keys(p_selector))<>cardinality(required0)+1
 OR EXISTS(SELECT 1 FROM unnest(required0) k WHERE jsonb_typeof(p_selector->k) IS DISTINCT FROM 'string' OR nullif(btrim(p_selector->>k),'') IS NULL)
 OR coalesce(p_selector->>'event_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(p_contexto->>'operation_revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_contexto->>'operation_code'),'') IS NULL
 THEN RETURN false;END IF;
 RETURN NOT EXISTS(SELECT 1 FROM unnest(required0) k WHERE p_selector->k IS DISTINCT FROM p_contexto->k);
END $fn$; THEN RETURN false; END IF;
 ELSIF p_selector->>'selector_kind' IS DISTINCT FROM 'SHARED_EVENT_CONTRACT' THEN RETURN false; END IF;
 IF NOT p_selector ?& required0 OR (SELECT count(*) FROM jsonb_object_keys(p_selector))<>6
 OR EXISTS(SELECT 1 FROM unnest(required0) k WHERE jsonb_typeof(p_selector->k) IS DISTINCT FROM 'string' OR nullif(btrim(p_selector->>k),'') IS NULL)
 OR coalesce(p_selector->>'event_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(p_contexto->>'operation_revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_contexto->>'operation_code'),'') IS NULL
 THEN RETURN false;END IF;
 RETURN NOT EXISTS(SELECT 1 FROM unnest(required0) k WHERE p_selector->k IS DISTINCT FROM p_contexto->k);
END $fn$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_contexto_consumo_v1(p_stage jsonb,p_effect_scope text)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path TO pg_catalog AS $fn$
DECLARE s jsonb;e jsonb;ctx jsonb;o jsonb;
BEGIN
 IF jsonb_typeof(p_stage) IS DISTINCT FROM 'object' OR p_stage->>'schema_version' IS DISTINCT FROM 'LF_OPERATION_STAGE_CONTEXT_V1'
 OR p_stage->>'state' IS DISTINCT FROM 'PRESENT' OR p_stage->>'mode' IS DISTINCT FROM 'CURRENT'
 OR coalesce(p_stage->>'operation_revision_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_stage->>'operation_code'),'') IS NULL OR nullif(btrim(p_stage->>'domain'),'') IS NULL
 OR (nullif(btrim(p_stage->>'execution_id'),'') IS NULL AND nullif(btrim(p_stage->>'request_ref'),'') IS NULL)
 OR nullif(btrim(p_effect_scope),'') IS NULL
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','STAGE_CONTEXT_UNATTESTED','effect_authority',false);END IF;
 s:=p_stage->'stage';e:=p_stage->'event';
 IF jsonb_typeof(s) IS DISTINCT FROM 'object' OR nullif(btrim(s->>'lifecycle_stage'),'') IS NULL
 OR nullif(btrim(s->>'step_id'),'') IS NULL OR nullif(btrim(s->>'contract_code'),'') IS NULL
 OR nullif(btrim(s->>'contract_ref'),'') IS NULL OR coalesce(s->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','STEP_CONTRACT_UNATTESTED','effect_authority',false);END IF;
 IF jsonb_typeof(e) IS DISTINCT FROM 'object' OR e->>'state' IS DISTINCT FROM 'PRESENT'
 OR nullif(btrim(e->>'event_code'),'') IS NULL OR nullif(btrim(e->>'contract_ref'),'') IS NULL
 OR coalesce(e->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR coalesce(e->>'contract_version','') !~ '^[1-9][0-9]*$'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','EVENT_CONTRACT_UNATTESTED','effect_authority',false);END IF;
 ctx:=jsonb_build_object('operation_code',p_stage->>'operation_code','operation_revision_sha256',p_stage->>'operation_revision_sha256',
 'lifecycle_stage',s->>'lifecycle_stage','event_contract_ref',e->>'contract_ref','effect_scope',p_effect_scope,
 'event_contract_sha256',e->>'contract_sha256','event_contract_version',e->'contract_version','domain',p_stage->>'domain');
 -- Action is an optional extension. Its source is the recovered Harness
 -- occurrence; this pure mapper checks identity consistency, never authority.
 IF p_stage ? 'occurrence' THEN
  o:=p_stage->'occurrence';
  IF jsonb_typeof(o) IS DISTINCT FROM 'object'
   OR o->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
   OR coalesce(o->>'harness_action','') !~ '^[A-Z][A-Z_]*'step_contract_ref',s->>'contract_ref','step_contract_sha256',s->>'contract_sha256',
 'request_ref',p_stage->'request_ref','execution_id',p_stage->'execution_id','event_id',e->'event_id',
 'context_authority_verified',false,'effect_authority',false);
END $fn$;
   OR nullif(btrim(o->>'event_id'),'') IS NULL
   OR nullif(btrim(p_stage->>'execution_id'),'') IS NULL
   OR o->>'execution_id' IS DISTINCT FROM p_stage->>'execution_id'
   OR o->>'operation_revision_sha256' IS DISTINCT FROM p_stage->>'operation_revision_sha256'
   OR o->>'step_id' IS DISTINCT FROM s->>'step_id'
   OR o->>'step_contract_sha256' IS DISTINCT FROM s->>'contract_sha256'
   OR o->>'event_contract_ref' IS DISTINCT FROM e->>'contract_ref'
   OR o->>'event_contract_sha256' IS DISTINCT FROM e->>'contract_sha256'
   OR o->'event_contract_version' IS DISTINCT FROM e->'contract_version'
   OR o->>'domain' IS DISTINCT FROM p_stage->>'domain'
   OR o->>'effect_scope' IS DISTINCT FROM p_effect_scope
   OR (e->>'event_id' IS NOT NULL AND e->>'event_id' IS DISTINCT FROM o->>'event_id')
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','HARNESS_OCCURRENCE_CONTEXT_MISMATCH','effect_authority',false);END IF;
  ctx:=ctx||jsonb_build_object('harness_action',o->>'harness_action','occurrence_schema_version',o->>'schema_version');
 END IF;
 RETURN jsonb_build_object('status','CONTEXT_MAPPED','context',ctx,'step_contract_ref',s->>'contract_ref','step_contract_sha256',s->>'contract_sha256',
 'request_ref',p_stage->'request_ref','execution_id',p_stage->'execution_id','event_id',e->'event_id',
 'context_authority_verified',false,'effect_authority',false);
END $fn$;
INSERT INTO plataforma.nucleo_contratos(puerta,version,funcion,descripcion,entrada,salida)
VALUES ('CONTEXTO_ACCION',1,'nucleo_contexto_consumo_v1',
 'Mapeo compatible de contexto CURRENT con acción de ocurrencia recuperada; no acredita productor, efecto ni autoridad.',
 $contract${"nucleo_domain":"plataforma","operation_policy_authority":{"operations":["CREACION_PERFIL_LF","EJECUCION_PERFIL_LF"],"scope":"TRANSVERSAL_LF_GOVERNANCE","policies":[{"role":"GOVERNANCE_LIFECYCLE","code":"POL-LF-OPERATION-LIFECYCLE","version":"v1.1-operational-closure","sha256":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00"},{"role":"POLICY_CONSUMPTION","code":"POL-LF-POLICY-CONSUMPTION","version":"v1.3-assurance-cutover","sha256":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f"}],"source_ref":"supabase://public/v_lf_operation_policy_snapshot","required":true},"selector_kind":"SHARED_EVENT_ACTION_CONTRACT","occurrence_schema_version":"LF_HARNESS_OCCURRENCE_BINDING_V1","occurrence_source":"https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5712","continuity_readback":{"source":"public.lf_execution_facts_v1(text,text)","schema_version":"LF_EXECUTION_FACTS_V1","definition_sha256":"84bb02cb2ece8da259bd7018474b74010bde1006b3b42e24c11dd2bf7503d52b","source_ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5713","readback_digest":"continuity_readback_sha256","candidate_fact_codes":["next_eligible_step_dispatched","authorized_executor_and_resume_bound","terminal_or_blocker_claim_valid"],"authority":"READBACK_ONLY","requires_verified_ledger_receipt":true},"effect_scope":"Preserve actual contract scope; E1 is not inherently read-only; PREPARED is not an accredited occurrence."}$contract$::jsonb,
 '{"status":"CONTEXT_MAPPED|UNDETERMINED","context":"legacy fields + optional harness_action and occurrence_schema_version","context_authority_verified":false,"effect_authority":false}'::jsonb);
DO $tests$
DECLARE st jsonb; o jsonb; legacy jsonb; a jsonb; b jsonb; sel jsonb; old_sel jsonb; k text; changed jsonb; n integer:=0;
BEGIN
 st:=jsonb_build_object('schema_version','LF_OPERATION_STAGE_CONTEXT_V1','state','PRESENT','mode','CURRENT',
  'operation_code','FIXTURE','operation_revision_sha256',repeat('a',64),'execution_id','fixture-exec','domain','plataforma',
  'stage',jsonb_build_object('lifecycle_stage','E4','step_id','fixture-step','contract_code','fixture','contract_ref','fixture/step','contract_sha256',repeat('b',64)),
  'event',jsonb_build_object('state','PRESENT','event_code','STEP_EVIDENCE','contract_ref','fixture/event','contract_sha256',repeat('c',64),'contract_version',1));
 o:=jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1','execution_id','fixture-exec','event_id','fixture-occurrence',
  'operation_revision_sha256',repeat('a',64),'step_id','fixture-step','step_contract_sha256',repeat('b',64),
  'event_contract_ref','fixture/event','event_contract_sha256',repeat('c',64),'event_contract_version',1,'domain','plataforma','effect_scope','FIXTURE_SCOPE','harness_action','ENTER');
 legacy:=plataforma.nucleo_contexto_consumo_v1(st,'FIXTURE_SCOPE');
 a:=plataforma.nucleo_contexto_consumo_v1(st||jsonb_build_object('occurrence',o),'FIXTURE_SCOPE');
 b:=plataforma.nucleo_contexto_consumo_v1(st||jsonb_build_object('occurrence',o||'{"harness_action":"COMPLETE"}'),'FIXTURE_SCOPE');
 old_sel:=jsonb_build_object('selector_kind','SHARED_EVENT_CONTRACT','lifecycle_stage','E4','event_contract_ref','fixture/event','event_contract_sha256',repeat('c',64),'domain','plataforma','effect_scope','FIXTURE_SCOPE');
 sel:=old_sel||jsonb_build_object('selector_kind','SHARED_EVENT_ACTION_CONTRACT','harness_action','ENTER','occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
 IF legacy->>'status'<>'CONTEXT_MAPPED' OR legacy->'context' ? 'harness_action'
 OR a->>'status'<>'CONTEXT_MAPPED' OR b->>'status'<>'CONTEXT_MAPPED'
 OR a->'context_authority_verified'<>'false'::jsonb OR a->'effect_authority'<>'false'::jsonb
 OR NOT plataforma.nucleo_momento_coincide_v1(old_sel,legacy->'context')
 OR NOT plataforma.nucleo_momento_coincide_v1(old_sel,a->'context')
 OR NOT plataforma.nucleo_momento_coincide_v1(sel,a->'context')
 OR plataforma.nucleo_momento_coincide_v1(sel,b->'context')
 OR plataforma.nucleo_momento_coincide_v1(sel,legacy->'context')
 OR plataforma.nucleo_momento_coincide_v1(sel-'harness_action',a->'context')
 OR plataforma.nucleo_momento_coincide_v1(sel||'{"occurrence_schema_version":"wrong"}',a->'context')
 THEN RAISE EXCEPTION 'MN3_ACTION_MATCH_OR_LEGACY'; END IF;
 FOREACH k IN ARRAY ARRAY['execution_id','operation_revision_sha256','step_id','step_contract_sha256','event_contract_ref','event_contract_sha256','event_contract_version','domain','effect_scope','schema_version','harness_action','event_id'] LOOP
   changed:=plataforma.nucleo_contexto_consumo_v1(st||jsonb_build_object('occurrence',o-k),'FIXTURE_SCOPE');
   IF changed->>'reason' IS DISTINCT FROM 'HARNESS_OCCURRENCE_CONTEXT_MISMATCH' OR changed->'effect_authority' IS DISTINCT FROM 'false'::jsonb THEN RAISE EXCEPTION 'MN3_ACTION_MISSING_FIELD %',k; END IF;
   n:=n+1;
 END LOOP;
 FOREACH k IN ARRAY ARRAY['execution_id','operation_revision_sha256','step_id','step_contract_sha256','event_contract_ref','event_contract_sha256','event_contract_version','domain','effect_scope','schema_version'] LOOP
   changed:=plataforma.nucleo_contexto_consumo_v1(st||jsonb_build_object('occurrence',o||jsonb_build_object(k,'changed')),'FIXTURE_SCOPE');
   IF changed->>'reason' IS DISTINCT FROM 'HARNESS_OCCURRENCE_CONTEXT_MISMATCH' THEN RAISE EXCEPTION 'MN3_ACTION_MISMATCH %',k; END IF;
   n:=n+1;
 END LOOP;
 IF plataforma.nucleo_contexto_consumo_v1(st||'{"mode":"PINNED"}','FIXTURE_SCOPE')->>'status' IS DISTINCT FROM 'UNDETERMINED' THEN RAISE EXCEPTION 'MN3_ACTION_PINNED_NO_IMPERSONATION'; END IF;
 IF (SELECT count(*) FROM plataforma.nucleo_regla_versiones WHERE estado='PUBLICADA' AND vigente_hasta IS NULL AND ficha->'aplicabilidad'->>'binding_state'='UNBOUND')<>43 THEN RAISE EXCEPTION 'MN3_ACTION_RULE_BASELINE'; END IF;
 RAISE NOTICE 'MN3_ACTION_PASS legacy/action split, % missing or mismatched identity fields; PINNED not substituted; 43 rules unchanged',n;
END $tests$;
COMMIT;
