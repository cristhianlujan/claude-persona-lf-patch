-- Generic immutable source reuse, no Merge Train change. Preserve legacy receipt V1,
-- qualification/authorization/canary, exact runtime-tree fallback and effect boundaries.
DO $guard$
BEGIN
  IF (SELECT encode(extensions.digest(convert_to(p.prosrc,'UTF8'),'sha256'),'hex') FROM pg_proc p WHERE p.oid='public.lf_profile_creation_integral_completion_v1(text,text,uuid,text)'::regprocedure) IS DISTINCT FROM '063ef21a461b7238ba94ef8158b2006a05f98a580e32b3f106b6fa8a61beff3f'
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_PREDECESSOR_DRIFT:lf_profile_creation_integral_completion_v1' USING HINT='Read the current definition and reconcile the exact source-reuse delta.'; END IF;
  IF (SELECT encode(extensions.digest(convert_to(p.prosrc,'UTF8'),'sha256'),'hex') FROM pg_proc p WHERE p.oid='private.lf_profile_formalization_apply_v1(text,text,uuid,text)'::regprocedure) IS DISTINCT FROM '442addeccdb9ebdcb759fa93fae0cb6c0dd2854a19f3078eb9d4b1e9736f24e2'
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_PREDECESSOR_DRIFT:lf_profile_formalization_apply_v1' USING HINT='Read the current definition and reconcile the exact source-reuse delta.'; END IF;
  IF (SELECT encode(extensions.digest(convert_to(p.prosrc,'UTF8'),'sha256'),'hex') FROM pg_proc p WHERE p.oid='private.lf_profile_formalization_plan_v1(text,text,uuid)'::regprocedure) IS DISTINCT FROM '3bd8f2c7f5a05df877830cbe8f1cbc7da7caef5ccd3faf8d4c7fd86b32b1d9be'
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_PREDECESSOR_DRIFT:lf_profile_formalization_plan_v1' USING HINT='Read the current definition and reconcile the exact source-reuse delta.'; END IF;
  IF (SELECT encode(extensions.digest(convert_to(p.prosrc,'UTF8'),'sha256'),'hex') FROM pg_proc p WHERE p.oid='private.lf_profile_integral_admission_v1(text)'::regprocedure) IS DISTINCT FROM '927e486fc358d2972b9d5e867fc9af881d41c6e8781fa64b75f83f4ccf5d6035'
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_PREDECESSOR_DRIFT:lf_profile_integral_admission_v1' USING HINT='Read the current definition and reconcile the exact source-reuse delta.'; END IF;
END $guard$;

CREATE OR REPLACE FUNCTION public.lf_profile_creation_integral_completion_v1(p_creation_id text, p_artifact_hash text, p_selection_id uuid, p_run_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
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
    OR ev.receipt_payload->>'profile_run_execution_id' IS DISTINCT FROM p_run_id
    OR private.lf_profile_evidence_bound_v1(ev.receipt_id,p_creation_id,'CONSUMER_ADMISSION','PROFILE_ROUTER_SELECTION',a.codigo_activo,ev.subject_sha256,ev.source_head_sha) IS NOT TRUE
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
  -- Only reuse source proof when the actual runtime used that same immutable
  -- revision and exact entrypoint. A different runtime revision still requires
  -- the original runtime tree receipt; do not infer it from the entrypoint alone.
  IF (jsonb_typeof(plan->'pinned_source')='object'
    AND src->>'source_revision'=plan#>>'{pinned_source,source_head_sha}'
    AND src->>'profile_source_digest'='sha256:'||(plan#>>'{pinned_source,entrypoint_sha256}')) IS NOT TRUE THEN
  cur:=jsonb_build_object('schema_version','LF_PROFILE_SOURCE_CURRENTNESS_BINDING_V1','profile_code',a.codigo_activo,
    'revision_sha256',q#>>'{subject,revision_sha256}','repo',b->>'repo','repo_path',b->>'repo_path','tree_sha',b->>'tree_sha',
    'entrypoint_blob_sha',b->>'entrypoint_blob_sha','entrypoint_sha256',v->>'entrypoint_sha256','observed_head_sha',src->>'source_revision');
  cur_sha:=encode(extensions.digest(convert_to(cur::text,'UTF8'),'sha256'),'hex');
  IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 x WHERE x.capability_code='CURRENTNESS_AUTHORITY'
    AND x.receipt_kind='PROFILE_SOURCE_CURRENTNESS' AND x.verification_state='VERIFIED' AND x.verified_at IS NOT NULL
    AND x.subject_type='PERFIL' AND x.subject_ref=a.codigo_activo AND x.subject_sha256=cur_sha
    AND x.source_head_sha=src->>'source_revision' AND x.receipt_payload->'profile_source_binding'=cur
    AND private.lf_profile_evidence_bound_v1(x.receipt_id,p_creation_id,'CURRENTNESS_AUTHORITY','PROFILE_SOURCE_CURRENTNESS',a.codigo_activo,x.subject_sha256,x.source_head_sha)
    AND x.verification_payload->'provider_readback_verified'='true'::jsonb AND x.verification_payload->'digest_recomputed'='true'::jsonb)
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_INTEGRAL_RUNTIME_TREE_PROOF_REQUIRED'); END IF;
  END IF;
  RETURN jsonb_build_object('status','INTEGRAL_DELIVERY_VERIFIED','profile_code',a.codigo_activo,'creation_execution_id',p_creation_id,
    'qualification_id',q->>'qualification_id','formalization_train_execution_id',tr.execution_id,'selection_receipt_id',p_selection_id,
    'official_execution_id',p_run_id,'terminal_authority_receipt_sha256',terminal->>'terminal_authority_receipt_sha256',
    'semantic_selection_verified',true,'official_execution_verified',true,'effect_authority',false,
    'closure_recorded',false,'next_action','RECORD_INTEGRAL_CLOSURE_VIA_GOVERNED_TRAIN');
END $function$;

CREATE OR REPLACE FUNCTION private.lf_profile_formalization_apply_v1(p_creation_id text, p_artifact_hash text, p_authority_id uuid, p_train_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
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
  IF jsonb_typeof(p->'pinned_source') IS DISTINCT FROM 'object' THEN
  -- Source proof is anchored AFTER the migration HEAD is frozen, not a literal
  -- receipt UUID baked into the source (which would create a hash cycle).
  cur:=jsonb_build_object('schema_version','LF_PROFILE_SOURCE_CURRENTNESS_BINDING_V1','profile_code',code,
    'revision_sha256',p#>>'{subject,revision_sha256}','repo',b->>'repo','repo_path',b->>'repo_path','tree_sha',b->>'tree_sha',
    'entrypoint_blob_sha',b->>'entrypoint_blob_sha','entrypoint_sha256',v->>'entrypoint_sha256','observed_head_sha',head);
  cur_sha:=encode(extensions.digest(convert_to(cur::text,'UTF8'),'sha256'),'hex');
  IF NOT EXISTS (SELECT 1 FROM private.lf_evidence_ledger_v1 e WHERE e.capability_code='CURRENTNESS_AUTHORITY'
    AND e.receipt_kind='PROFILE_SOURCE_CURRENTNESS' AND e.verification_state='VERIFIED' AND e.verified_at IS NOT NULL
    AND e.subject_type='PERFIL' AND e.subject_ref=code AND e.subject_sha256=cur_sha AND e.source_head_sha=head
    AND e.receipt_payload->'profile_source_binding'=cur AND private.lf_profile_evidence_bound_v1(e.receipt_id,p_creation_id,'CURRENTNESS_AUTHORITY','PROFILE_SOURCE_CURRENTNESS',code,e.subject_sha256,e.source_head_sha)
    AND e.verification_payload->'provider_readback_verified'='true'::jsonb
    AND e.verification_payload->'digest_recomputed'='true'::jsonb)
  THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_CURRENT_TRAIN_SOURCE_REQUIRED'; END IF;
  END IF;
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
  -- V2 binds the immutable artifact already verified, separately from the
  -- Train head which authorizes the catalog write. No synthetic currentness receipt.
  IF jsonb_typeof(p->'pinned_source')='object' THEN
    proof:=(proof-'source_currentness_sha256')||jsonb_build_object('schema_version','LF_PROFILE_FORMALIZATION_RECEIPT_V2',
      'pinned_source',p->'pinned_source');
  END IF;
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
END $function$;

CREATE OR REPLACE FUNCTION private.lf_profile_formalization_plan_v1(p_creation_id text, p_artifact_hash text, p_authority_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
DECLARE r jsonb; s jsonb; b jsonb; v jsonb; spec jsonb; d public.lf_decisiones_gov%rowtype;
  a private.lf_evidence_ledger_v1%rowtype; canary private.lf_evidence_ledger_v1%rowtype; channels text[]; n integer; registration jsonb; cb jsonb; pinned_source jsonb;
BEGIN
  r:=public.lf_profile_creation_integral_readback_v1(p_creation_id,p_artifact_hash);
  IF r->>'status' IS DISTINCT FROM 'QUALIFICATION_CURRENT' THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_FORMALIZATION_QUALIFICATION_REQUIRED'); END IF;
  s:=r->'subject'; b:=s->'binding';
  SELECT * INTO a FROM private.lf_evidence_ledger_v1 WHERE receipt_id=p_authority_id;
  IF NOT FOUND OR a.verification_state IS DISTINCT FROM 'VERIFIED' OR a.verified_at IS NULL
    OR a.capability_code IS DISTINCT FROM 'AUTHORITY_READBACK' OR a.receipt_kind IS DISTINCT FROM 'PROFILE_FORMALIZATION_AUTHORIZATION'
    OR a.subject_type IS DISTINCT FROM 'PERFIL' OR a.subject_ref IS DISTINCT FROM s->>'subject_code'
    OR a.source_head_sha IS DISTINCT FROM b->>'commit_sha'
    OR private.lf_profile_evidence_bound_v1(a.receipt_id,p_creation_id,'AUTHORITY_READBACK','PROFILE_FORMALIZATION_AUTHORIZATION',s->>'subject_code',a.subject_sha256,b->>'commit_sha') IS NOT TRUE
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
    OR private.lf_profile_evidence_bound_v1(canary.receipt_id,p_creation_id,'CONSUMER_ADMISSION','PROFILE_ADMISSION_CANARY',s->>'subject_code',canary.subject_sha256,b->>'commit_sha') IS NOT TRUE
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
  -- The qualified source resolver already verifies the unique scoped creation receipt,
  -- complete file set and exact immutable Git commit. Reuse it when its provider
  -- also attests the content digest of the entrypoint for this source revision.
  -- Older producers without this material retain the original currentness path.
  SELECT jsonb_build_object('source_receipt_id',src.receipt_id,'source_receipt_sha256',src.receipt_sha256,
    'source_head_sha',src.source_head_sha,'artifact_sha256',src.subject_sha256,'tree_sha',b->>'tree_sha',
    'entrypoint_blob_sha',b->>'entrypoint_blob_sha','entrypoint_sha256',v->>'entrypoint_sha256',
    'revision_sha256',s->>'revision_sha256') INTO pinned_source
  FROM private.lf_evidence_ledger_v1 src
  WHERE src.receipt_id=(s->>'source_receipt_id')::uuid
    AND src.receipt_kind='PROFILE_CREATION_SOURCE' AND src.capability_code='CURRENTNESS_AUTHORITY'
    AND src.subject_sha256=p_artifact_hash AND src.source_head_sha=b->>'commit_sha'
    AND src.verification_state='VERIFIED' AND src.verified_at IS NOT NULL
    AND src.receipt_payload->>'provider'='GITHUB'
    AND src.verification_payload->'provider_readback_verified'='true'::jsonb
    AND src.verification_payload->'digest_recomputed'='true'::jsonb
    AND EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(src.receipt_payload->'artifact_digest_input')='array'
      THEN src.receipt_payload->'artifact_digest_input' ELSE '[]'::jsonb END) f
      WHERE f->>'path'=(b->>'repo_path')||'/SKILL.md' AND f->>'file_sha'=b->>'entrypoint_blob_sha'
      AND f->>'sha256'=v->>'entrypoint_sha256');
  RETURN jsonb_build_object('status','PLAN_VERIFIED','subject',s,'authority_binding',v,'authority_receipt_id',a.receipt_id,
    'qualification_id',r->>'qualification_id','channels',to_jsonb(channels),'pinned_source',pinned_source,'effect_authority',false);
END $function$;

CREATE OR REPLACE FUNCTION private.lf_profile_integral_admission_v1(p_code text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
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
  IF jsonb_typeof(proof) IS DISTINCT FROM 'object' OR coalesce(proof->>'schema_version','') NOT IN ('LF_PROFILE_FORMALIZATION_RECEIPT_V1','LF_PROFILE_FORMALIZATION_RECEIPT_V2')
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
  IF proof->>'schema_version'='LF_PROFILE_FORMALIZATION_RECEIPT_V2' THEN
    IF jsonb_typeof(p->'pinned_source') IS DISTINCT FROM 'object'
      OR proof->'pinned_source' IS DISTINCT FROM p->'pinned_source'
    THEN RETURN false; END IF;
  ELSE
  cur:=jsonb_build_object('schema_version','LF_PROFILE_SOURCE_CURRENTNESS_BINDING_V1','profile_code',p_code,
    'revision_sha256',p#>>'{subject,revision_sha256}','repo',b->>'repo','repo_path',b->>'repo_path','tree_sha',b->>'tree_sha',
    'entrypoint_blob_sha',b->>'entrypoint_blob_sha','entrypoint_sha256',v->>'entrypoint_sha256','observed_head_sha',proof->>'train_head_sha');
  IF proof->>'source_currentness_sha256' IS DISTINCT FROM encode(extensions.digest(convert_to(cur::text,'UTF8'),'sha256'),'hex')
    OR NOT EXISTS (SELECT 1 FROM private.lf_evidence_ledger_v1 e WHERE e.capability_code='CURRENTNESS_AUTHORITY'
    AND e.receipt_kind='PROFILE_SOURCE_CURRENTNESS' AND e.verification_state='VERIFIED' AND e.verified_at IS NOT NULL
    AND e.subject_type='PERFIL' AND e.subject_ref=p_code AND e.subject_sha256=proof->>'source_currentness_sha256'
    AND e.source_head_sha=proof->>'train_head_sha' AND e.receipt_payload->'profile_source_binding'=cur
    AND private.lf_profile_evidence_bound_v1(e.receipt_id,proof->>'creation_execution_id','CURRENTNESS_AUTHORITY','PROFILE_SOURCE_CURRENTNESS',p_code,e.subject_sha256,e.source_head_sha)
    AND e.verification_payload->'provider_readback_verified'='true'::jsonb AND e.verification_payload->'digest_recomputed'='true'::jsonb)
  THEN RETURN false; END IF;
  END IF;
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
END $function$;
-- Register the already qualified and authorized profile after the generic
-- source-reuse correction. Same Train route; no profile source or runtime change.
DO $formalize$
DECLARE v_train text; v_creation constant text:='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-007';
 v_code constant text:='PERFIL-PROCESS-ARCHITECT-LF';
 v_artifact constant text:='f228a3d1dee0bd50a319da49c40896142b0e46ae15ea2384234df3d1f23a0824';
 v_auth uuid; v_result jsonb; v_pr text;
BEGIN
 SELECT e.execution_id,e.manifest->>'pr' INTO STRICT v_train,v_pr FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_process_architect_v2$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'FORMALIZATION');
 SELECT ev.receipt_id INTO STRICT v_auth FROM private.lf_evidence_ledger_v1 ev
 WHERE ev.receipt_kind='PROFILE_FORMALIZATION_AUTHORIZATION' AND ev.verification_state='VERIFIED'
 AND ev.receipt_payload->>'creation_execution_id'=v_creation AND ev.subject_ref=v_code;
 v_result:=private.lf_profile_formalization_apply_v1(v_creation,v_artifact,v_auth,v_train);
 IF v_result->>'status' IS DISTINCT FROM 'FORMALIZED_CATALOG_PREVIEW_VERIFIED_TRAIN_CLOSE_PENDING'
 OR v_result#>>'{receipt,schema_version}' IS DISTINCT FROM 'LF_PROFILE_FORMALIZATION_RECEIPT_V2'
 THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_REUSE_READBACK:%',v_result; END IF;
 -- Existing read-only tools, by catalog applicability. Add only the new
 -- profile's association; keep original scope, handler and selection mode.
 -- Semantic selection remains by criterion, not a mandatory invocation list.
 INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
 SELECT v_code,sp.skill_code,ARRAY['OPERACIONES']::text[],sp.required_operation,sp.allowed_effects,sp.selection_mode,sp.enabled,sp.applicability_contract,
   'https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5082#issuecomment-7863453945',sp.owner_decision_required
 FROM public.lf_skill_selector_policy_v1 sp
 JOIN public.lf_skill_catalog_v1 sc ON sc.skill_code=sp.skill_code
 JOIN public.lf_skill_selection_registry_v1 sd ON sd.skill_code=sp.skill_code
 WHERE ((sp.profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND sp.skill_code='LF_PROCESS_FLOW_MAP')
     OR (sp.profile_code='PERFIL-QUALITY-PACK' AND sp.skill_code='SCREEN_RULES_SNAPSHOT'))
 AND sp.enabled AND NOT sp.owner_decision_required AND sp.required_operation='EJECUCION_PERFIL_LF'
 AND sp.allowed_effects=ARRAY['READ_ONLY']::text[] AND 'OPERACIONES'=ANY(sp.channels)
 AND sp.selection_mode='SEMANTIC_OPTIONAL' AND sc.status='READY' AND sd.descriptor_status='CURRENT';
 IF (SELECT count(*) FROM public.lf_skill_selector_policy_v1 sp WHERE sp.profile_code=v_code AND sp.skill_code IN ('LF_PROCESS_FLOW_MAP','SCREEN_RULES_SNAPSHOT')
   AND sp.enabled AND sp.allowed_effects=ARRAY['READ_ONLY']::text[] AND sp.channels=ARRAY['OPERACIONES']::text[])<>2
 THEN RAISE EXCEPTION 'PROFILE_FORMALIZATION_SKILL_ASSOCIATION_READBACK'; END IF;
 PERFORM public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',
 jsonb_build_object('codigo','PROFILE-FORMALIZATION-PINNED-SOURCE-REUSE-001','consumer_role',jsonb_build_array('GPT_NATIVE','CLAUDE_NATIVE'),
 'lote_origen','HARNESS-FRENTE-A3-PERFIL-PROCESOS','root_cause_family','R5_EROSION_PROCESO','categoria','GOVERNANCE','severidad','Medium',
 'lifecycle_phase','VALIDATION','detectability','LOUD_EARLY','pr','#'||v_pr,
 'patron','Verificar de nuevo una fuente inmutable en un HEAD de migracion distinto no agrega autoridad de contenido',
 'titulo','Reutilizar recibo de fuente congelada para formalizacion READ_ONLY y revalidar solo si cambia la revision',
 'descripcion','El perfil 007 tenia 38/38, fuente GitHub verificada y calificacion 6/6, pero L4 exigia PROFILE_SOURCE_CURRENTNESS del HEAD final del Train de la migracion de alta.',
 'causa_raiz','Se mezclo la identidad del artefacto calificado con la identidad del transporte de escritura; el Train sano no produce el recibo de la nueva compuerta.',
 'prevencion','El plan reutiliza el recibo PROFILE_CREATION_SOURCE verificado con commit/artefacto y digest de entrypoint exactos; V2 de formalizacion registra ese recibo separado del Train. V1 y prueba externa de arbol cuando el runtime cambia se conservan. Nunca declarar currentness de otra revision ni conceder efecto.',
 'validacion','Readback GitHub del arbol aaccaf76aa7ec80611011df41c8001f4e69a93fc en main ebaed06d7b72f0014c395091d023a01a50d83ad1 y en commit original f6fb8c89. 22 archivos verificados, calificacion 6/6, comparativo #870 y #6169; aplicacion pre-close por ruta canonica V2.',
 'source_context','Mandato explicito #5082 comentario 7863453945; no modificar Merge Train. Sucede el hallazgo PROFILE-FORMALIZATION-CURRENT-HEAD-PRODUCER-GAP-001.',
 'source_ref','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5082#issuecomment-7863453945',
 'evidencia',v_result::text),v_train);
 PERFORM public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',
 jsonb_build_object('codigo','PROFILE-FORMALIZATION-BATCH-EVIDENCE-001','consumer_role',jsonb_build_array('GPT_NATIVE','CLAUDE_NATIVE'),
 'lote_origen','HARNESS-FRENTE-A3-PERFIL-PROCESOS','root_cause_family','R5_EROSION_PROCESO','categoria','GOVERNANCE','severidad','Low',
 'lifecycle_phase','VALIDATION','detectability','LOUD_EARLY','pr','#'||v_pr,
 'patron','Publicar cada subactividad de una misma fase L6 como un PR independiente',
 'titulo','Agrupar evidencia compatible de una fase y reservar PASE para publicacion',
 'descripcion','En 007 hubo seis PR de calificacion/evidencia #6164-#6169 y ocho intentos Train, dos bloqueados antes de cierre. El contrato separa fases, no exige PR por cada recibo.',
 'causa_raiz','Fragmentacion del consumo de la ruta existente y reobtencion de evidencia ya verificable; falta de agrupacion de operaciones de la misma fase.',
 'prevencion','Agrupar canary y autoridad en un lote de EVIDENCE (#6170); en el lote FORMALIZATION consumir recibos y aplicar registro atomico. Reutilizar evidencia en misma revision, no pedir microautorizacion; no fusionar fases con permisos incompatibles.',
 'validacion','Readback de #6170 con ambos recibos y plan verificado; mismo 007, #6169 calificacion sin reejecutar. No se afirma automatizacion desatendida de todo el Creator.',
 'source_context','Comparativo de formalizacion previa Reparador #870 y L6 vigente, mandato de simplificacion.',
 'source_ref','https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6170',
 'evidencia','Authority receipt '||v_auth::text||'; train '||v_train||'; estado '||(v_result->>'status')),v_train);
END $formalize$;
