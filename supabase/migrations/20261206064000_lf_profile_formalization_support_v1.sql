-- L4-R1 candidate, main f0eb32525ce72ffc905b611b13ca56fa7a1f5e06.
-- Filename: <version>_lf_profile_formalization_support_v1.sql.
-- Separate PR after qualification support. No data registration in this installer.
-- PROFILE_LIFECYCLE/FORMALIZE_PROFILE and receipt shapes are proposed contracts;
-- the writer blocks until they exist under actual approved authority.
BEGIN;
DO $install$
BEGIN
  IF (SELECT count(*) FROM public.lf_operation_execution e
    WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
      AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
      AND e.target_code ~ '^[0-9]{14}_lf_profile_formalization_support_v1$'
      AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
      AND e.manifest->>'producer'='lf-migration-merge-train'
      AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
      AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID') <> 1
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_INSTALL_TRAIN_REQUIRED'; END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_profile_execution_source_eligibility_v1(text)'::regprocedure)
       IS DISTINCT FROM '5dda5c3bd94d4781d07e466a6cfb40c5'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_profile_execution_executor_admission_v1(text,text)'::regprocedure)
       IS DISTINCT FROM '0d4829e0e422e82238fbbf5390b5b2ba'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_profile_selector_descriptor_sync_v1(text,jsonb,text,text,text,text)'::regprocedure)
       IS DISTINCT FROM '812287c222701f35d55b1987ad3773f7'
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_PREIMAGE_DRIFT'; END IF;
  IF to_regprocedure('public.lf_profile_creation_integral_readback_v1(text,text)') IS NULL
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgrelid='public.lf_qualification_receipts'::regclass
       AND tgname='lf_profile_qualification_effect_guard_v1' AND tgenabled='O')
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_QUALIFICATION_SUPPORT_REQUIRED'; END IF;
  IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_profile_creation_integral_readback_v1(text,text)'))
       IS DISTINCT FROM '1573edff1d6e02e06e7ba0713a0a5f89'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_profile_qualification_effect_guard_v1()'))
       IS DISTINCT FROM '97425fcd6bd420f0e56d6ea990d9dfa0'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_profile_selector_catalog_v1()'))
       IS DISTINCT FROM '0b24585b28444d1caf78a28af27ad995'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_router_pipeline_context_profile_admit_v2(jsonb,text)'))
       IS DISTINCT FROM 'b43c2f91f7dfa1046aefb6888ec49f83'
     OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_profile_execution_terminal_authority_receipt_v1(text)'))
       IS DISTINCT FROM '61f0a780fc2920c67598fe097e2325be'
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_DEPENDENCY_DRIFT'; END IF;
  IF encode(extensions.digest(convert_to(public.lf_profile_selector_catalog_v1()::text,'UTF8'),'sha256'),'hex')
       IS DISTINCT FROM '96bc780c7cc58b2e0c8c1e20d2ccf313e57d2d4ad1f19ad2485add0c25b978d3'
     OR EXISTS (SELECT 1 FROM public.lf_qualification_receipts WHERE subject_type='PERFIL')
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_BASELINE_DRIFT'; END IF;
END $install$;

-- Re-resolve the qualified subject, the owner decision, permission, and exact
-- source. The requested profile code is derived from the creation, not named here.
CREATE FUNCTION private.lf_profile_formalization_plan_v1(p_creation_id text,p_artifact_hash text,p_authority_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE r jsonb; s jsonb; b jsonb; v jsonb; spec jsonb; d public.lf_decisiones_gov%rowtype;
  a private.lf_evidence_ledger_v1%rowtype; canary private.lf_evidence_ledger_v1%rowtype; channels text[]; n integer; registration jsonb; cb jsonb;
BEGIN
  r:=public.lf_profile_creation_integral_readback_v1(p_creation_id,p_artifact_hash);
  IF r->>'status' IS DISTINCT FROM 'QUALIFICATION_CURRENT' THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_QUALIFICATION_REQUIRED'); END IF;
  s:=r->'subject'; b:=s->'binding';
  SELECT * INTO a FROM private.lf_evidence_ledger_v1 WHERE receipt_id=p_authority_id;
  IF NOT FOUND OR a.verification_state IS DISTINCT FROM 'VERIFIED' OR a.verified_at IS NULL
    OR a.capability_code IS DISTINCT FROM 'AUTHORITY_READBACK' OR a.receipt_kind IS DISTINCT FROM 'PROFILE_FORMALIZATION_AUTHORIZATION'
    OR a.subject_type IS DISTINCT FROM 'PERFIL' OR a.subject_ref IS DISTINCT FROM s->>'subject_code'
    OR a.source_head_sha IS DISTINCT FROM b->>'commit_sha'
    OR a.verification_payload->'digest_recomputed' IS DISTINCT FROM 'true'::jsonb
    OR a.verification_payload->'provider_readback_verified' IS DISTINCT FROM 'true'::jsonb
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_AUTHORITY_REQUIRED'); END IF;
  v:=a.receipt_payload->'profile_formalization_binding'; registration:=v->'registration';
  IF jsonb_typeof(v) IS DISTINCT FROM 'object' OR v->>'schema_version' IS DISTINCT FROM 'LF_PROFILE_FORMALIZATION_BINDING_V1'
    OR a.subject_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(v::text,'UTF8'),'sha256'),'hex')
    OR v->>'creation_execution_id' IS DISTINCT FROM p_creation_id OR v->>'profile_code' IS DISTINCT FROM s->>'subject_code'
    OR v->>'revision_sha256' IS DISTINCT FROM s->>'revision_sha256' OR v->>'qualification_id' IS DISTINCT FROM r->>'qualification_id'
    OR v->'source_binding' IS DISTINCT FROM b OR coalesce(v->>'entrypoint_sha256','') !~ '^[0-9a-f]{64}$'
    OR coalesce(v->>'decision_number','') !~ '^[1-9][0-9]{0,17}$'
    OR coalesce(v->>'state_model_decision_number','') !~ '^[1-9][0-9]{0,17}$'
    OR v->'automatic_impact_authorized' IS DISTINCT FROM 'false'::jsonb OR v->'remote_runtime_authorized' IS DISTINCT FROM 'false'::jsonb
    OR v->>'lifecycle_entity_type' IS DISTINCT FROM 'PROFILE_LIFECYCLE' OR v->>'action_code' IS DISTINCT FROM 'FORMALIZE_PROFILE'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_BINDING_INVALID'); END IF;
  IF coalesce(v->>'canary_receipt_id','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_CANARY_REQUIRED'); END IF;
  SELECT * INTO canary FROM private.lf_evidence_ledger_v1 WHERE receipt_id=(v->>'canary_receipt_id')::uuid;
  cb:=canary.receipt_payload->'profile_canary_binding';
  IF NOT FOUND OR canary.verification_state IS DISTINCT FROM 'VERIFIED' OR canary.verified_at IS NULL
    OR canary.capability_code IS DISTINCT FROM 'CONSUMER_ADMISSION' OR canary.receipt_kind IS DISTINCT FROM 'PROFILE_ADMISSION_CANARY'
    OR canary.subject_type IS DISTINCT FROM 'PERFIL' OR canary.subject_ref IS DISTINCT FROM s->>'subject_code'
    OR canary.source_head_sha IS DISTINCT FROM b->>'commit_sha' OR jsonb_typeof(cb) IS DISTINCT FROM 'object'
    OR canary.subject_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(cb::text,'UTF8'),'sha256'),'hex')
    OR cb->>'schema_version' IS DISTINCT FROM 'LF_PROFILE_ADMISSION_CANARY_V1'
    OR cb->>'profile_code' IS DISTINCT FROM s->>'subject_code' OR cb->>'revision_sha256' IS DISTINCT FROM s->>'revision_sha256'
    OR cb->'descriptor' IS DISTINCT FROM v->'descriptor' OR cb->'channels' IS DISTINCT FROM v->'channels'
    OR cb->>'entry_policy' IS DISTINCT FROM v->>'entry_policy' OR cb->>'environment' IS DISTINCT FROM 'SANDBOX_ISOLATED'
    OR cb->>'verdict' IS DISTINCT FROM 'PASS' OR cb->'effect_authority' IS DISTINCT FROM 'false'::jsonb
    OR canary.verification_payload->'provider_readback_verified' IS DISTINCT FROM 'true'::jsonb
    OR canary.verification_payload->'digest_recomputed' IS DISTINCT FROM 'true'::jsonb
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_CANARY_INVALID'); END IF;
  SELECT * INTO d FROM public.lf_decisiones_gov WHERE decision_number=(v->>'decision_number')::bigint;
  IF NOT FOUND OR coalesce(d.estado_normalizado,'') NOT IN ('VIGENTE','APROBADA','APROBADO_READ_ONLY')
    OR d.raw_payload->'profile_formalization_binding' IS DISTINCT FROM v
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_DECISION_NOT_CURRENT'); END IF;
  SELECT count(*) INTO n FROM lf_ops.estados_transiciones t JOIN lf_ops.estados_catalogo x ON x.state_code=t.to_state_code AND x.entity_type=t.entity_type
    WHERE t.entity_type='PROFILE_LIFECYCLE' AND t.from_state_code=v->>'from_state_code' AND t.action_code='FORMALIZE_PROFILE'
    AND t.status='VIGENTE' AND x.status='VIGENTE';
  IF n<>1 THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_CANONICAL_TRANSITION_REQUIRED'); END IF;
  spec:=public.lf_lifecycle_transition_spec_v1('PROFILE_LIFECYCLE',v->>'from_state_code','FORMALIZE_PROFILE');
  IF spec->>'transition_code' IS DISTINCT FROM v->>'transition_code' OR spec->>'to_state_code' IS DISTINCT FROM v->>'to_state_code'
    OR spec->>'source_decision_number' IS DISTINCT FROM v->>'state_model_decision_number'
    OR spec->>'required_permission_code' IS DISTINCT FROM v->>'permission_code' OR nullif(v->>'permission_code','') IS NULL
    OR spec#>'{condition_config,requires_qualification}' IS DISTINCT FROM 'true'::jsonb
    OR spec#>>'{condition_config,qualification_scope}' IS DISTINCT FROM 'PERFIL'
    OR spec#>'{condition_config,state_projection}' IS DISTINCT FROM v->'state_projection'
    OR NOT EXISTS(SELECT 1 FROM public.lf_decisiones_gov x WHERE x.decision_number=(v->>'state_model_decision_number')::bigint
      AND x.estado_normalizado IN ('VIGENTE','APROBADA','APROBADO_READ_ONLY'))
    OR NOT EXISTS(SELECT 1 FROM lf_ops.permisos p WHERE p.permission_code=v->>'permission_code'
      AND p.permission_id::text=spec->>'required_permission_id' AND p.status='VIGENTE')
    OR a.verification_payload->>'authorized_permission_code' IS DISTINCT FROM v->>'permission_code'
    OR a.verification_payload->>'authorized_decision_number' IS DISTINCT FROM v->>'decision_number'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_TRANSITION_OR_PERMISSION_INVALID'); END IF;
  IF v#>>'{state_projection,estado_documental}' IS DISTINCT FROM 'VIGENTE'
    OR v#>>'{state_projection,estado_operativo}' IS DISTINCT FROM 'READ_ONLY'
    OR v#>>'{state_projection,runtime_estado}' IS DISTINCT FROM 'NO_HABILITADO'
    OR v#>>'{state_projection,impacto_automatico}' IS DISTINCT FROM 'BLOQUEADO'
    OR nullif(v#>>'{state_projection,estado_original}','') IS NULL OR nullif(v#>>'{state_projection,nivel_control}','') IS NULL
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_STATE_PROJECTION_INVALID'); END IF;
  IF jsonb_typeof(v->'descriptor') IS DISTINCT FROM 'object'
    OR v#>>'{descriptor,schema_version}' IS DISTINCT FROM 'LF_PROFILE_SELECTION_DESCRIPTOR_V1'
    OR nullif(btrim(v#>>'{descriptor,description}'),'') IS NULL
    OR jsonb_typeof(v#>'{descriptor,selection_evidence}') IS DISTINCT FROM 'array'
    OR jsonb_typeof(v->'channels') IS DISTINCT FROM 'array'
    OR v->>'entry_policy' IS NULL OR v->>'entry_policy' NOT IN ('DIRECT','DERIVATION_ONLY')
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_DESCRIPTOR_POLICY_INVALID'); END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(v->'channels') x WHERE jsonb_typeof(x) IS DISTINCT FROM 'string') THEN
    RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_CHANNELS_INVALID'); END IF;
  SELECT array_agg(x ORDER BY x) INTO channels FROM jsonb_array_elements_text(v->'channels') x;
  IF coalesce(cardinality(channels),0)=0 OR EXISTS(SELECT 1 FROM unnest(channels) x WHERE x IS NULL OR x NOT IN ('PRODUCTO','PROGRAMACION','OPERACIONES'))
    OR cardinality(channels)<>(SELECT count(DISTINCT x) FROM unnest(channels) x)
    OR jsonb_array_length(v#>'{descriptor,selection_evidence}')=0
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_CHANNELS_INVALID'); END IF;
  IF jsonb_typeof(registration) IS DISTINCT FROM 'object' OR EXISTS(SELECT 1 FROM unnest(ARRAY['nombre_canonico','subtipo_activo','version','owner_name',
    'source_spreadsheet_id','source_spreadsheet_title','source_sheet_name','source_row_number','migration_batch_id']) k WHERE nullif(btrim(registration->>k),'') IS NULL)
    OR registration->>'owner_name' IS DISTINCT FROM 'LF_GOVERNANCE'
    OR registration->>'source_row_number' !~ '^[0-9]{1,9}$'
    OR registration->>'migration_batch_id' !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_REGISTRATION_PROVENANCE_REQUIRED'); END IF;
  RETURN jsonb_build_object('status','PLAN_VERIFIED','subject',s,'authority_binding',v,'authority_receipt_id',a.receipt_id,
    'qualification_id',r->>'qualification_id','channels',to_jsonb(channels),'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION private.lf_profile_formalization_plan_v1(text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;

-- New profiles are admitted only with current C1/C2. Legacy catalog entries
-- keep their current paths; qualification or the marker makes a profile managed.
CREATE FUNCTION private.lf_profile_integral_admission_v1(p_code text)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public','private' AS $fn$
DECLARE a public.lf_activos%rowtype; proof jsonb; p jsonb; v jsonb; b jsonb; tr public.lf_operation_execution%rowtype; cur jsonb;
BEGIN
  SELECT * INTO a FROM public.lf_activos WHERE codigo_activo=p_code AND tipo_activo='PERFIL' AND archived_at IS NULL;
  IF NOT FOUND THEN RETURN false; END IF;
  proof:=a.metadata->'integral_creation';
  IF proof IS NULL AND NOT EXISTS(SELECT 1 FROM public.lf_qualification_receipts q WHERE q.subject_type='PERFIL' AND q.subject_code=p_code)
  THEN
    -- Frozen legacy identities only. New profiles without proof fail closed.
    RETURN EXISTS (SELECT 1 FROM (VALUES
      ('ACT-0051','frontend_prototype_architect_lf','frontend_prototype_architect_lf'),
      ('PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING','customer_financial_ux_decisioning','customer_financial_ux_decisioning'),
      ('PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531','cx_trust_experience_architect_lf','cx_trust_experience_architect_lf'),
      ('PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF','evidence_lineage_reviewer_lf','evidence_lineage_reviewer_lf'),
      ('PERFIL-GAMIFICATION-SYSTEM-ARCHITECT','gamification_system_architect','gamification_system_architect'),
      ('PERFIL-PRODUCT-DIRECTOR-LF','product_director_lf','product_director_lf'),
      ('PERFIL-QUALITY-PACK','quality_pack','quality_pack'),
      ('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','systemic_root_cause_repair_lf','systemic_root_cause_repair_lf'),
      ('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF-V06-CANDIDATE',NULL::text,NULL::text),
      ('PERFIL-UI-ARCHITECT','ui_architect','ui_architect'),
      ('PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531','ux_product_experience_architect_lf','ux_product_experience_architect_lf')
    ) AS old(code,key,slug) WHERE old.code=a.codigo_activo
      AND old.key IS NOT DISTINCT FROM a.metadata->>'canonical_profile_key'
      AND old.slug IS NOT DISTINCT FROM a.metadata->>'profile_slug');
  END IF;
  IF jsonb_typeof(proof) IS DISTINCT FROM 'object' OR proof->>'schema_version' IS DISTINCT FROM 'LF_PROFILE_FORMALIZATION_RECEIPT_V1'
    OR coalesce(proof->>'authority_receipt_id','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    OR a.estado_documental IS DISTINCT FROM 'VIGENTE' OR a.estado_operativo IS DISTINCT FROM 'READ_ONLY'
    OR a.impacto_automatico IS DISTINCT FROM 'BLOQUEADO' OR a.runtime_estado IS DISTINCT FROM 'NO_HABILITADO'
  THEN RETURN false; END IF;
  SELECT * INTO tr FROM public.lf_operation_execution WHERE execution_id=proof->>'train_execution_id'
    AND operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND target_repo='cristhianlujan/claude-persona-lf-patch'
    AND target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_[a-z0-9_]+$' AND target_path='supabase/migrations/'||target_code||'.sql'
    AND manifest->>'producer'='lf-migration-merge-train' AND manifest->>'head_sha'=proof->>'train_head_sha';
  IF NOT FOUND OR a.created_by_execution_id IS DISTINCT FROM tr.execution_id THEN RETURN false; END IF;
  IF tr.status='IN_PROGRESS' THEN
    -- Only the actual Train DB owner session may preview the catalog inside
    -- the writer transaction. Other sessions remain ineligible until close.
    IF session_user IS DISTINCT FROM (SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.lf_activos'::regclass)
      OR current_setting('lf.profile_formalization_preview_train_id',true) IS DISTINCT FROM tr.execution_id
      OR public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
    THEN RETURN false; END IF;
  ELSIF tr.status='COMPLETED' THEN
    IF tr.completed_at IS NULL OR tr.manifest#>>'{closure_evidence,parity}' IS DISTINCT FROM 'PASS'
      OR coalesce(tr.manifest#>>'{closure_evidence,merge_sha}','') !~ '^[0-9a-f]{40}$'
      OR tr.manifest#>>'{closure_evidence,train_run_id}' IS DISTINCT FROM tr.manifest->>'train_run_id'
      OR tr.manifest#>>'{closure_evidence,ledger,version}' IS DISTINCT FROM left(tr.target_code,14)
      OR tr.manifest#>>'{closure_evidence,ledger,name}' IS DISTINCT FROM substring(tr.target_code from 16)
    THEN RETURN false; END IF;
  ELSE RETURN false; END IF;
  p:=private.lf_profile_formalization_plan_v1(proof->>'creation_execution_id',proof->>'artifact_sha256',(proof->>'authority_receipt_id')::uuid);
  IF p->>'status' IS DISTINCT FROM 'PLAN_VERIFIED' OR p->>'qualification_id' IS DISTINCT FROM proof->>'qualification_id'
  THEN RETURN false; END IF;
  v:=p->'authority_binding'; b:=p#>'{subject,binding}';
  cur:=jsonb_build_object('schema_version','LF_PROFILE_SOURCE_CURRENTNESS_BINDING_V1','profile_code',p_code,
    'revision_sha256',p#>>'{subject,revision_sha256}','repo',b->>'repo','repo_path',b->>'repo_path','tree_sha',b->>'tree_sha',
    'entrypoint_blob_sha',b->>'entrypoint_blob_sha','entrypoint_sha256',v->>'entrypoint_sha256','observed_head_sha',proof->>'train_head_sha');
  IF proof->>'source_currentness_sha256' IS DISTINCT FROM encode(extensions.digest(convert_to(cur::text,'UTF8'),'sha256'),'hex')
    OR NOT EXISTS (SELECT 1 FROM private.lf_evidence_ledger_v1 e WHERE e.capability_code='CURRENTNESS_AUTHORITY'
    AND e.receipt_kind='PROFILE_SOURCE_CURRENTNESS' AND e.verification_state='VERIFIED' AND e.verified_at IS NOT NULL
    AND e.subject_type='PERFIL' AND e.subject_ref=p_code AND e.subject_sha256=proof->>'source_currentness_sha256'
    AND e.source_head_sha=proof->>'train_head_sha' AND e.receipt_payload->'profile_source_binding'=cur
    AND e.verification_payload->'provider_readback_verified'='true'::jsonb AND e.verification_payload->'digest_recomputed'='true'::jsonb)
  THEN RETURN false; END IF;
  RETURN (p#>>'{subject,subject_code}'=p_code AND proof->>'revision_sha256'=p#>>'{subject,revision_sha256}'
    AND a.owner_name=v#>>'{registration,owner_name}' AND a.nombre_canonico=v#>>'{registration,nombre_canonico}'
    AND a.subtipo_activo=v#>>'{registration,subtipo_activo}' AND a.version=v#>>'{registration,version}'
    AND a.metadata->>'profile_pack_id'=b->>'profile_pack_id' AND a.ruta_esperada=b->>'repo_path'
    AND a.metadata->>'entrypoint_path'=(b->>'repo_path')||'/SKILL.md'
    AND a.metadata->'runtime_enabled'='false'::jsonb AND a.metadata->'automatic_impact_enabled'='false'::jsonb
    AND a.estado_original=v#>>'{state_projection,estado_original}' AND a.nivel_control=v#>>'{state_projection,nivel_control}'
    AND a.raw_payload->'formalization_receipt'=proof AND a.raw_payload->'source_binding'=b
    AND a.metadata->>'entrypoint_sha'=b->>'entrypoint_blob_sha' AND a.metadata->>'repo_path'=b->>'repo_path'
    AND a.metadata->>'canonical_profile_key'=b->>'canonical_profile_key' AND a.metadata->>'profile_slug'=b->>'profile_slug'
    AND EXISTS(SELECT 1 FROM public.lf_profile_selection_registry_v1 r JOIN public.lf_profile_selector_policy_v1 sp USING(profile_code)
      WHERE r.profile_code=p_code AND r.descriptor_status='CURRENT' AND r.descriptor=v->'descriptor'
        AND r.source_kind='GITHUB_SKILL' AND r.source_revision=b->>'entrypoint_blob_sha'
        AND r.canonical_profile_key=b->>'canonical_profile_key' AND r.profile_slug=b->>'profile_slug'
        AND r.source_ref='github://'||(b->>'repo')||'@'||(b->>'commit_sha')||'/'||(b->>'repo_path')||'/SKILL.md'
        AND to_jsonb(ARRAY(SELECT unnest(sp.channels) ORDER BY 1))=p->'channels' AND sp.entry_policy=v->>'entry_policy')) IS TRUE;
END $fn$;
REVOKE ALL ON FUNCTION private.lf_profile_integral_admission_v1(text) FROM PUBLIC,anon,authenticated,service_role;

-- Scoped source and native-executor checks. No new Router or policy table.
DO $patch$
DECLARE d text; anchor text; replacement text;
BEGIN
  d:=pg_get_functiondef('public.lf_profile_execution_source_eligibility_v1(text)'::regprocedure);
  anchor:=$a$  v_reason:=case$a$;
  replacement:=$b$  IF private.lf_profile_integral_admission_v1(p_profile_code) IS NOT TRUE THEN
    RETURN jsonb_build_object('eligible',false,'profile_code',p_profile_code,'reason','PROFILE_INTEGRAL_FORMALIZATION_NOT_CURRENT');
  END IF;

  v_reason:=case$b$;
  IF length(d)-length(replace(d,anchor,''))<>length(anchor) THEN RAISE EXCEPTION 'PROFILE_SOURCE_ADMISSION_ANCHOR_DRIFT'; END IF;
  EXECUTE replace(d,anchor,replacement);
  d:=pg_get_functiondef('public.lf_profile_execution_executor_admission_v1(text,text)'::regprocedure);
  anchor:=$a$  IF v_mode IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN$a$;
  replacement:=$b$  IF private.lf_profile_integral_admission_v1(p_profile_code) IS NOT TRUE THEN
    RETURN jsonb_build_object('admitted',false,'code','PROFILE_INTEGRAL_FORMALIZATION_NOT_CURRENT','executor_mode',v_mode);
  END IF;
  IF v_asset.metadata ? 'integral_creation' AND v_mode='REMOTE_API' THEN
    RETURN jsonb_build_object('admitted',false,'code','PROFILE_REMOTE_RUNTIME_NOT_AUTHORIZED','executor_mode',v_mode);
  END IF;

  IF v_mode IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN$b$;
  IF length(d)-length(replace(d,anchor,''))<>length(anchor) THEN RAISE EXCEPTION 'PROFILE_EXECUTOR_ADMISSION_ANCHOR_DRIFT'; END IF;
  EXECUTE replace(d,anchor,replacement);
END $patch$;
-- Fail closed if the patches alter the exact legacy catalog.
DO $legacy_readback$
BEGIN
  IF encode(extensions.digest(convert_to(public.lf_profile_selector_catalog_v1()::text,'UTF8'),'sha256'),'hex')
       IS DISTINCT FROM '96bc780c7cc58b2e0c8c1e20d2ccf313e57d2d4ad1f19ad2485add0c25b978d3'
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_LEGACY_REGRESSION'; END IF;
END $legacy_readback$;

-- Private writer, callable from one exact, profile-specific Train migration.
-- Authority and source-currentness receipts must preexist; never fabricate them.
CREATE FUNCTION private.lf_profile_formalization_apply_v1(p_creation_id text,p_artifact_hash text,p_authority_id uuid,p_train_id text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE t public.lf_operation_execution%rowtype; p jsonb; v jsonb; b jsonb; reg jsonb; projection jsonb;
  code text; head text; cur jsonb; cur_sha text; proof jsonb; before_catalog jsonb; after_catalog jsonb; hidden_catalog jsonb; sync jsonb;
BEGIN
  IF current_user IS DISTINCT FROM (SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.lf_activos'::regclass) THEN
    RAISE EXCEPTION 'PROFILE_FORMALIZATION_TRAIN_ROLE_REQUIRED'; END IF;
  SELECT * INTO t FROM public.lf_operation_execution WHERE execution_id=p_train_id AND operation_code='ACTUALIZACION_DB_LF'
    AND target_type='MIGRATION' AND status='IN_PROGRESS' AND target_repo='cristhianlujan/claude-persona-lf-patch'
    AND target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_[a-z0-9_]+$' AND target_path='supabase/migrations/'||target_code||'.sql'
    AND manifest->>'producer'='lf-migration-merge-train'
    AND execution_id=concat('EXEC-DB-TRAIN-PR',manifest->>'pr','-',left(target_code,14),'-R',manifest->>'train_run_id');
  IF NOT FOUND OR public.lf_router_downstream_authority_validate_v1(p_train_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_TRAIN_REQUIRED'; END IF;
  head:=t.manifest->>'head_sha';
  IF coalesce(head,'') !~ '^[0-9a-f]{40}$' THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_TRAIN_HEAD_REQUIRED'; END IF;
  p:=private.lf_profile_formalization_plan_v1(p_creation_id,p_artifact_hash,p_authority_id);
  IF p->>'status' IS DISTINCT FROM 'PLAN_VERIFIED' THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_PLAN_BLOCKED:%',p->>'code'; END IF;
  b:=p#>'{subject,binding}'; v:=p->'authority_binding'; reg:=v->'registration'; projection:=v->'state_projection'; code:=p#>>'{subject,subject_code}';
  -- Source proof is anchored AFTER the migration HEAD is frozen, not a literal
  -- receipt UUID baked into the source (which would create a hash cycle).
  cur:=jsonb_build_object('schema_version','LF_PROFILE_SOURCE_CURRENTNESS_BINDING_V1','profile_code',code,
    'revision_sha256',p#>>'{subject,revision_sha256}','repo',b->>'repo','repo_path',b->>'repo_path','tree_sha',b->>'tree_sha',
    'entrypoint_blob_sha',b->>'entrypoint_blob_sha','entrypoint_sha256',v->>'entrypoint_sha256','observed_head_sha',head);
  cur_sha:=encode(extensions.digest(convert_to(cur::text,'UTF8'),'sha256'),'hex');
  IF NOT EXISTS (SELECT 1 FROM private.lf_evidence_ledger_v1 e WHERE e.capability_code='CURRENTNESS_AUTHORITY'
    AND e.receipt_kind='PROFILE_SOURCE_CURRENTNESS' AND e.verification_state='VERIFIED' AND e.verified_at IS NOT NULL
    AND e.subject_type='PERFIL' AND e.subject_ref=code AND e.subject_sha256=cur_sha AND e.source_head_sha=head
    AND e.receipt_payload->'profile_source_binding'=cur AND e.verification_payload->'provider_readback_verified'='true'::jsonb
    AND e.verification_payload->'digest_recomputed'='true'::jsonb)
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_CURRENT_TRAIN_SOURCE_REQUIRED'; END IF;
  LOCK TABLE public.lf_activos,public.lf_profile_selection_registry_v1,public.lf_profile_selector_policy_v1 IN SHARE ROW EXCLUSIVE MODE;
  IF EXISTS(SELECT 1 FROM public.lf_activos a WHERE a.codigo_activo=code OR (a.tipo_activo='PERFIL' AND a.archived_at IS NULL AND
    (a.metadata->>'canonical_profile_key'=b->>'canonical_profile_key' OR a.metadata->>'profile_slug'=b->>'profile_slug')))
    OR EXISTS(SELECT 1 FROM public.lf_profile_selection_registry_v1 r WHERE r.profile_code=code OR r.canonical_profile_key=b->>'canonical_profile_key' OR r.profile_slug=b->>'profile_slug')
    OR EXISTS(SELECT 1 FROM public.lf_profile_selector_policy_v1 sp WHERE sp.profile_code=code)
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_IDENTITY_CONFLICT'; END IF;
  IF session_user IS DISTINCT FROM current_user THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_TRAIN_SESSION_REQUIRED'; END IF;
  PERFORM set_config('lf.profile_formalization_preview_train_id','',true);
  before_catalog:=public.lf_profile_selector_catalog_v1();
  IF before_catalog->'all_canonical_descriptors_complete' IS DISTINCT FROM 'true'::jsonb THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_BASELINE_CATALOG_INCOMPLETE'; END IF;
  proof:=jsonb_build_object('schema_version','LF_PROFILE_FORMALIZATION_RECEIPT_V1','creation_execution_id',p_creation_id,
    'artifact_sha256',p_artifact_hash,'revision_sha256',p#>>'{subject,revision_sha256}','qualification_id',p->>'qualification_id',
    'authority_receipt_id',p_authority_id,'train_execution_id',p_train_id,'train_head_sha',head,'source_currentness_sha256',cur_sha);
  INSERT INTO public.lf_activos(codigo_activo,nombre_canonico,tipo_activo,subtipo_activo,tipo_original,formato_nativo,
    estado_original,estado_documental,estado_operativo,nivel_control,runtime_estado,impacto_automatico,version,ruta_esperada,url,owner_name,
    source_spreadsheet_id,source_spreadsheet_title,source_sheet_name,source_row_number,migration_batch_id,raw_payload,metadata,created_by_execution_id,updated_by_execution_id)
  VALUES(code,reg->>'nombre_canonico','PERFIL',reg->>'subtipo_activo','PROFILE_PACK','MARKDOWN_PROFILE_PACK',
    projection->>'estado_original',projection->>'estado_documental',projection->>'estado_operativo',projection->>'nivel_control',
    projection->>'runtime_estado',projection->>'impacto_automatico',reg->>'version',b->>'repo_path','supabase://public/lf_activos/'||code,reg->>'owner_name',
    reg->>'source_spreadsheet_id',reg->>'source_spreadsheet_title',reg->>'source_sheet_name',(reg->>'source_row_number')::integer,(reg->>'migration_batch_id')::uuid,
    jsonb_build_object('formalization_receipt',proof,'source_binding',b),jsonb_build_object('repo',b->>'repo','repo_path',b->>'repo_path',
    'profile_slug',b->>'profile_slug','canonical_profile_key',b->>'canonical_profile_key','profile_pack_id',b->>'profile_pack_id',
    'entrypoint_path',(b->>'repo_path')||'/SKILL.md','entrypoint_sha',b->>'entrypoint_blob_sha','registry_source','SUPABASE',
    'runtime_enabled',false,'automatic_impact_enabled',false,'integral_creation',proof),p_train_id,p_train_id);
  sync:=public.lf_profile_selector_descriptor_sync_v1(code,v->'descriptor','GITHUB_SKILL',
    'github://'||(b->>'repo')||'@'||(b->>'commit_sha')||'/'||(b->>'repo_path')||'/SKILL.md',b->>'entrypoint_blob_sha',p_train_id);
  IF sync->>'outcome' IS DISTINCT FROM 'SYNCED' THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_DESCRIPTOR_WRITE_FAILED'; END IF;
  INSERT INTO public.lf_profile_selector_policy_v1(profile_code,channels,entry_policy)
  VALUES(code,ARRAY(SELECT jsonb_array_elements_text(p->'channels')),v->>'entry_policy');
  PERFORM set_config('lf.profile_formalization_preview_train_id',p_train_id,true);
  after_catalog:=public.lf_profile_selector_catalog_v1();
  IF after_catalog->'all_canonical_descriptors_complete' IS DISTINCT FROM 'true'::jsonb
    OR (after_catalog->>'canonical_profile_count')::integer<>(before_catalog->>'canonical_profile_count')::integer+1
    OR (after_catalog->>'selectable_profile_count')::integer<>(before_catalog->>'selectable_profile_count')::integer+1
    OR (SELECT jsonb_agg(x ORDER BY x->>'profile_code') FROM jsonb_array_elements(after_catalog->'profiles') x WHERE x->>'profile_code'<>code)
       IS DISTINCT FROM before_catalog->'profiles'
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(after_catalog->'profiles') x WHERE x->>'profile_code'=code AND x->'selection_eligible'='true'::jsonb)
    OR public.lf_profile_execution_executor_admission_v1(code,'GPT_NATIVE')->'admitted' IS DISTINCT FROM 'true'::jsonb
    OR public.lf_profile_execution_executor_admission_v1(code,'CLAUDE_NATIVE')->'admitted' IS DISTINCT FROM 'true'::jsonb
    OR public.lf_profile_execution_executor_admission_v1(code,'REMOTE_API')->'admitted' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_ATOMIC_READBACK_FAILED'; END IF;
  PERFORM set_config('lf.profile_formalization_preview_train_id','',true);
  hidden_catalog:=public.lf_profile_selector_catalog_v1();
  IF hidden_catalog->'all_canonical_descriptors_complete' IS DISTINCT FROM 'true'::jsonb
    OR hidden_catalog->>'selectable_profile_count' IS DISTINCT FROM before_catalog->>'selectable_profile_count'
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(hidden_catalog->'profiles') x WHERE x->>'profile_code'=code AND x->'selection_eligible'='false'::jsonb)
    OR public.lf_profile_execution_executor_admission_v1(code,'GPT_NATIVE')->'admitted' IS DISTINCT FROM 'false'::jsonb
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_PRE_CLOSE_EXPOSURE'; END IF;
  RETURN jsonb_build_object('status','FORMALIZED_CATALOG_PREVIEW_VERIFIED_TRAIN_CLOSE_PENDING','profile_code',code,'receipt',proof,
    'semantic_selection_verified',false,'official_execution_verified',false,'integral_creation_closed',false,'effect_authority',false);
END $fn$;
REVOKE ALL ON FUNCTION private.lf_profile_formalization_apply_v1(text,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
-- Read-only integral closure consumer. A semantic selection context must be
-- recorded from the actual ACT-0001 run and must match the terminal handoff.
CREATE FUNCTION public.lf_profile_creation_integral_completion_v1(p_creation_id text,p_artifact_hash text,p_selection_id uuid,p_run_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE q jsonb; a public.lf_activos%rowtype; r public.lf_operation_execution%rowtype; tr public.lf_operation_execution%rowtype;
  ev private.lf_evidence_ledger_v1%rowtype; ctx jsonb; adm jsonb; terminal jsonb; proof jsonb; plan jsonb; v jsonb; b jsonb;
  literal text; src jsonb; cur jsonb; cur_sha text;
BEGIN
  q:=public.lf_profile_creation_integral_readback_v1(p_creation_id,p_artifact_hash);
  IF q->>'status' IS DISTINCT FROM 'QUALIFICATION_CURRENT' THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_C1_NOT_CURRENT'); END IF;
  SELECT * INTO a FROM public.lf_activos WHERE codigo_activo=q#>>'{subject,subject_code}' AND tipo_activo='PERFIL' AND archived_at IS NULL;
  IF NOT FOUND OR private.lf_profile_integral_admission_v1(a.codigo_activo) IS NOT TRUE THEN
    RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_C2_NOT_CURRENT'); END IF;
  proof:=a.metadata->'integral_creation';
  IF proof->>'creation_execution_id' IS DISTINCT FROM p_creation_id OR proof->>'artifact_sha256' IS DISTINCT FROM p_artifact_hash
    OR proof->>'qualification_id' IS DISTINCT FROM q->>'qualification_id' THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_C2_BINDING_MISMATCH'); END IF;
  SELECT * INTO tr FROM public.lf_operation_execution WHERE execution_id=proof->>'train_execution_id' AND status='COMPLETED';
  IF NOT FOUND OR tr.completed_at IS NULL THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_TRAIN_NOT_CLOSED'); END IF;
  SELECT * INTO r FROM public.lf_operation_execution WHERE execution_id=p_run_id AND operation_code='EJECUCION_PERFIL_LF'
    AND target_type='PERFIL' AND target_code=a.codigo_activo AND status='COMPLETED' AND completed_at IS NOT NULL
    AND started_at>=tr.completed_at AND completed_at>=started_at;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_OFFICIAL_EXECUTION_REQUIRED'); END IF;
  SELECT * INTO ev FROM private.lf_evidence_ledger_v1 WHERE receipt_id=p_selection_id;
  IF NOT FOUND OR ev.verification_state IS DISTINCT FROM 'VERIFIED' OR ev.verified_at IS NULL
    OR ev.capability_code IS DISTINCT FROM 'CONSUMER_ADMISSION' OR ev.receipt_kind IS DISTINCT FROM 'PROFILE_ROUTER_SELECTION'
    OR ev.subject_type IS DISTINCT FROM 'PERFIL' OR ev.subject_ref IS DISTINCT FROM a.codigo_activo
    OR ev.receipt_payload->>'execution_id' IS DISTINCT FROM p_run_id
    OR ev.verification_payload->'provider_readback_verified' IS DISTINCT FROM 'true'::jsonb
    OR ev.verification_payload->'digest_recomputed' IS DISTINCT FROM 'true'::jsonb
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_SELECTION_RECEIPT_REQUIRED'); END IF;
  ctx:=ev.receipt_payload->'router_context';
  IF jsonb_typeof(ctx) IS DISTINCT FROM 'object' OR ev.subject_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(ctx::text,'UTF8'),'sha256'),'hex')
    OR ctx#>>'{semantic_result,selected_profile_code}' IS DISTINCT FROM a.codigo_activo
    OR ctx#>>'{semantic_result,decision}' IS DISTINCT FROM 'SELECTED' OR ctx#>>'{semantic_validation,status}' IS DISTINCT FROM 'VALID'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_SELECTION_INVALID'); END IF;
  -- Re-validate through the existing context consumer, without materializing a run.
  adm:=public.lf_router_pipeline_context_profile_admit_v2(ctx,r.manifest->>'executor_mode');
  IF adm->>'status' IS DISTINCT FROM 'PROFILE_HANDOFF_READY'
    OR ev.receipt_payload->'router_profile_handoff' IS DISTINCT FROM r.manifest->'router_profile_handoff'
    OR EXISTS(SELECT 1 FROM unnest(ARRAY['profile_code','operation_code','request_sha256','channel','business','literal_request',
      'scope','semantic_request','semantic_result']) k WHERE (adm->'router_profile_handoff')->k IS DISTINCT FROM (r.manifest->'router_profile_handoff')->k)
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_HANDOFF_MISMATCH'); END IF;
  literal:=ctx#>>'{stage1_payload,texto_original}';
  IF nullif(btrim(literal),'') IS NULL OR position(lower(a.codigo_activo) in lower(literal))>0
    OR position(lower(a.metadata->>'profile_slug') in lower(literal))>0
    OR position(lower(a.nombre_canonico) in lower(literal))>0
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_UNFORCED_SELECTION_REQUIRED'); END IF;
  terminal:=public.lf_profile_execution_terminal_authority_receipt_v1(p_run_id);
  IF terminal->>'status' IS DISTINCT FROM 'READY' OR terminal#>>'{terminal_authority_receipt,profile_code}' IS DISTINCT FROM a.codigo_activo
    OR terminal#>>'{terminal_authority_receipt,input_literal}' IS DISTINCT FROM literal
    OR terminal#>'{terminal_authority_receipt,router_authority_receipt}' IS DISTINCT FROM r.manifest#>'{router_profile_handoff,router_authorization_receipt}'
    OR coalesce(terminal#>>'{terminal_authority_receipt,executor_mode}','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
    OR terminal#>>'{terminal_authority_receipt,executor_mode}' IS DISTINCT FROM adm->>'executor_mode'
    OR terminal#>'{terminal_authority_receipt,router_authority_receipt,effect_authority}' IS DISTINCT FROM 'false'::jsonb
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_TERMINAL_RECEIPT_INVALID'); END IF;
  plan:=private.lf_profile_formalization_plan_v1(p_creation_id,p_artifact_hash,(proof->>'authority_receipt_id')::uuid);
  IF plan->>'status' IS DISTINCT FROM 'PLAN_VERIFIED' THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_PLAN_STALE'); END IF;
  v:=plan->'authority_binding'; b:=plan#>'{subject,binding}'; src:=terminal#>'{terminal_authority_receipt,profile_source_receipt}';
  IF src->>'profile_source_digest' IS DISTINCT FROM 'sha256:'||(v->>'entrypoint_sha256')
    OR src->>'profile_source_path' IS DISTINCT FROM (b->>'repo_path')||'/SKILL.md'
    OR coalesce(src->>'source_revision','') !~ '^[0-9a-f]{40}$'
    OR ev.source_head_sha IS DISTINCT FROM src->>'source_revision'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_RUNTIME_SOURCE_MISMATCH'); END IF;
  cur:=jsonb_build_object('schema_version','LF_PROFILE_SOURCE_CURRENTNESS_BINDING_V1','profile_code',a.codigo_activo,
    'revision_sha256',q#>>'{subject,revision_sha256}','repo',b->>'repo','repo_path',b->>'repo_path','tree_sha',b->>'tree_sha',
    'entrypoint_blob_sha',b->>'entrypoint_blob_sha','entrypoint_sha256',v->>'entrypoint_sha256','observed_head_sha',src->>'source_revision');
  cur_sha:=encode(extensions.digest(convert_to(cur::text,'UTF8'),'sha256'),'hex');
  IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 x WHERE x.capability_code='CURRENTNESS_AUTHORITY'
    AND x.receipt_kind='PROFILE_SOURCE_CURRENTNESS' AND x.verification_state='VERIFIED' AND x.verified_at IS NOT NULL
    AND x.subject_type='PERFIL' AND x.subject_ref=a.codigo_activo AND x.subject_sha256=cur_sha
    AND x.source_head_sha=src->>'source_revision' AND x.receipt_payload->'profile_source_binding'=cur
    AND x.verification_payload->'provider_readback_verified'='true'::jsonb AND x.verification_payload->'digest_recomputed'='true'::jsonb)
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_RUNTIME_TREE_PROOF_REQUIRED'); END IF;
  RETURN jsonb_build_object('status','INTEGRAL_DELIVERY_VERIFIED','profile_code',a.codigo_activo,'creation_execution_id',p_creation_id,
    'qualification_id',q->>'qualification_id','formalization_train_execution_id',tr.execution_id,'selection_receipt_id',p_selection_id,
    'official_execution_id',p_run_id,'terminal_authority_receipt_sha256',terminal->>'terminal_authority_receipt_sha256',
    'semantic_selection_verified',true,'official_execution_verified',true,'effect_authority',false,
    'closure_recorded',false,'next_action','RECORD_INTEGRAL_CLOSURE_VIA_GOVERNED_TRAIN');
END $fn$;
REVOKE ALL ON FUNCTION public.lf_profile_creation_integral_completion_v1(text,text,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_profile_creation_integral_completion_v1(text,text,uuid,text) TO service_role;
COMMIT;
