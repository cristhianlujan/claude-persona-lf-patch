-- Issue #5082, L6-R2 candidate, exact main 162994d595f5f15dd273798b2f09111adebb3676.
-- Support only; activation requires real approved decision and scoped Train applications.
BEGIN;
DO $install$
BEGIN
 IF (SELECT count(*) FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF'
 AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_profile_native_evidence_support_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql' AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID')<>1
 THEN RAISE EXCEPTION 'PROFILE_L6_INSTALL_TRAIN_REQUIRED'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_profile_qualification_subject_v1(text)')) IS DISTINCT FROM '81ddacc7459cde89caeae4a2ea8b692e' THEN RAISE EXCEPTION 'PROFILE_L6_PREIMAGE_DRIFT:lf_profile_qualification_subject_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_profile_qualification_bundle_v1(uuid,text)')) IS DISTINCT FROM '6cf879dfb8d83801b17b40ec47ec6d89' THEN RAISE EXCEPTION 'PROFILE_L6_PREIMAGE_DRIFT:lf_profile_qualification_bundle_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_profile_qualification_review_ready_v1(uuid,text,jsonb,text)')) IS DISTINCT FROM '79311accd1f02f3018ab9c2a63b09bb2' THEN RAISE EXCEPTION 'PROFILE_L6_PREIMAGE_DRIFT:lf_profile_qualification_review_ready_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_profile_qualification_effect_guard_v1()')) IS DISTINCT FROM '97425fcd6bd420f0e56d6ea990d9dfa0' THEN RAISE EXCEPTION 'PROFILE_L6_PREIMAGE_DRIFT:lf_profile_qualification_effect_guard_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_profile_creation_integral_readback_v1(text,text)')) IS DISTINCT FROM '1573edff1d6e02e06e7ba0713a0a5f89' THEN RAISE EXCEPTION 'PROFILE_L6_PREIMAGE_DRIFT:lf_profile_creation_integral_readback_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_finalize_qualification_independent_review_v1(uuid,text,jsonb)')) IS DISTINCT FROM 'e7d2ca272bf054ca8657f3a2a956060e' THEN RAISE EXCEPTION 'PROFILE_L6_PREIMAGE_DRIFT:lf_finalize_qualification_independent_review_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_profile_formalization_plan_v1(text,text,uuid)')) IS DISTINCT FROM 'b76a8bade56a3c4f513149ac96ec1092' THEN RAISE EXCEPTION 'PROFILE_L6_PREIMAGE_DRIFT:lf_profile_formalization_plan_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_profile_integral_admission_v1(text)')) IS DISTINCT FROM 'c55e129e83fd136a25fb53171645b856' THEN RAISE EXCEPTION 'PROFILE_L6_PREIMAGE_DRIFT:lf_profile_integral_admission_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.lf_profile_formalization_apply_v1(text,text,uuid,text)')) IS DISTINCT FROM 'db33ff7cb1e7167736212a0791c735b0' THEN RAISE EXCEPTION 'PROFILE_L6_PREIMAGE_DRIFT:lf_profile_formalization_apply_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_profile_creation_integral_completion_v1(text,text,uuid,text)')) IS DISTINCT FROM '64ec8922a3cb05ef8f7750b29dc77903' THEN RAISE EXCEPTION 'PROFILE_L6_PREIMAGE_DRIFT:lf_profile_creation_integral_completion_v1'; END IF;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.lf_record_independent_review_step_v3(text,text,text,jsonb,text,text)')) IS DISTINCT FROM '3e73aace98776b5f65c0dc05e76801c2'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('public.fn_lf_evidence_ledger_anchor_v1(text,text,text,text,text,text,text,text,text,text,text,text,text,text,jsonb,jsonb,text)')) IS DISTINCT FROM '730d37e8698885335228c91d00231b1f'
 OR (SELECT md5(prosrc) FROM pg_proc WHERE oid=to_regprocedure('private.fn_lf_evidence_ledger_guard_v1()')) IS DISTINCT FROM '7ec8d886bb6a45676549d7f5db8f69bd'
 OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('public.lf_record_independent_review_step_v3(text,text,text,jsonb,text,text)') AND p.prosecdef AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}')
 THEN RAISE EXCEPTION 'PROFILE_L6_TRANSPORT_PREIMAGE_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_qualification_receipts WHERE subject_type='PERFIL') OR EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings WHERE subject_type='PERFIL')
 OR EXISTS(SELECT 1 FROM lf_ops.estados_catalogo WHERE entity_type='PROFILE_LIFECYCLE')
 OR EXISTS(SELECT 1 FROM lf_ops.estados_transiciones WHERE entity_type='PROFILE_LIFECYCLE')
 OR EXISTS(SELECT 1 FROM lf_ops.permisos WHERE action_code='FORMALIZE_PROFILE')
 THEN RAISE EXCEPTION 'PROFILE_L6_BASELINE_DRIFT'; END IF;
END $install$;

CREATE FUNCTION private.lf_profile_native_rubric_v1() RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog' AS $fn$
SELECT $rubric${"schema_version":"LF_PROFILE_NATIVE_QUALITY_PACK_RUBRIC_V1","method":"JUEZ_DATOS_V2_7_RUBRICA_V1_5_PATTERN","scope":["ESTRUCTURA","COMPOSICION","ESPECIFICACIONES"],"review_context":"SAME_CONTEXT_NON_INDEPENDENT","independence_claimed":false,"effect_authority":false,"criteria":[{"id":"STR-01","dimension":"ESTRUCTURA","title":"Identidad y piezas obligatorias","pattern":"Identidad, entrypoint, manifiesto, contratos, validadores y dependencias exigibles aparecen completos y trazables; no archivos obligatorios ausentes.","positive":"Un pack con cada pieza exigida en su manifiesto.","negative":"Falta un contrato obligatorio.","evidence_required":"Referencia exacta a archivo y blob del pack congelado; locator y justificación por criterio; requisito autorizado cuando aplica.","binding":"ACTIVE_ENFORCEMENT"},{"id":"STR-02","dimension":"ESTRUCTURA","title":"Esquema y referencias","pattern":"Tipos, formatos y referencias internas cumplen el contrato de pack; IDs y rutas resuelven sin duplicados ni referencias huérfanas.","positive":"Cada referencia identifica una pieza existente.","negative":"Referencia a un esquema inexistente.","evidence_required":"Referencia exacta a archivo y blob del pack congelado; locator y justificación por criterio; requisito autorizado cuando aplica.","binding":"ACTIVE_ENFORCEMENT"},{"id":"COM-01","dimension":"COMPOSICION","title":"Responsabilidades y límites","pattern":"Rol, activación, exclusiones, delegación y dependencias están delimitados; no se confunde diseño, ejecución ni autoridad.","positive":"El perfil define diseño y delega el efecto.","negative":"El perfil reclama un efecto no autorizado.","evidence_required":"Referencia exacta a archivo y blob del pack congelado; locator y justificación por criterio; requisito autorizado cuando aplica.","binding":"ACTIVE_ENFORCEMENT"},{"id":"COM-02","dimension":"COMPOSICION","title":"Coherencia entre piezas","pattern":"Entrypoint, manifiesto, instrucciones, contratos, ejemplos y validadores se corresponden; no hay instrucciones incompatibles.","positive":"El mismo alcance aparece en instrucciones y contrato.","negative":"El ejemplo contradice una exclusión del contrato.","evidence_required":"Referencia exacta a archivo y blob del pack congelado; locator y justificación por criterio; requisito autorizado cuando aplica.","binding":"ACTIVE_ENFORCEMENT"},{"id":"ESP-01","dimension":"ESPECIFICACIONES","title":"Cobertura de requisitos","pattern":"Cada requisito y restricción autorizada tiene trazabilidad en la especificación; brechas se declaran, no se inventan decisiones.","positive":"Requisito obligatorio vinculado a sección exacta.","negative":"Se omite una restricción explícita.","evidence_required":"Referencia exacta a archivo y blob del pack congelado; locator y justificación por criterio; requisito autorizado cuando aplica.","binding":"ACTIVE_ENFORCEMENT"},{"id":"ESP-02","dimension":"ESPECIFICACIONES","title":"Contrato verificable","pattern":"Entradas, salidas, criterios de aceptación y bloqueos exigibles están definidos, con positivos y negativos trazables.","positive":"Una entrada inválida tiene resultado de bloqueo definido.","negative":"Se declara PASS sin criterio verificable.","evidence_required":"Referencia exacta a archivo y blob del pack congelado; locator y justificación por criterio; requisito autorizado cuando aplica.","binding":"ACTIVE_ENFORCEMENT"}]}$rubric$::jsonb;
$fn$;

CREATE FUNCTION private.lf_profile_support_train_v1(p_id text,p_phase text)
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog','public' AS $fn$
SELECT current_user=(SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.lf_qualification_receipts'::regclass)
 AND session_user=current_user
 AND EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=p_id
 AND e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS' AND e.target_type='MIGRATION'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 AND ((p_phase='GOVERNANCE' AND e.target_code ~ '^[0-9]{14}_lf_profile_governance_apply_[a-z0-9_]+$')
 OR (p_phase='EVIDENCE' AND e.target_code ~ '^[0-9]{14}_lf_profile_evidence_apply_[a-z0-9_]+$')
 OR (p_phase='QUALIFICATION' AND e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_[a-z0-9_]+$')
 OR (p_phase='FORMALIZATION' AND e.target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_[a-z0-9_]+$'))
 AND public.lf_router_downstream_authority_validate_v1(e.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID');
$fn$;

CREATE FUNCTION private.lf_profile_lifecycle_policy_v1()
RETURNS jsonb LANGUAGE sql STABLE SET search_path TO 'pg_catalog','private','extensions' AS $fn$
SELECT jsonb_build_object('schema_version','LF_PROFILE_LIFECYCLE_POLICY_V1','scope','NEW_PERFIL_ONLY',
 'entity_type','PROFILE_LIFECYCLE','from_state_code','PROFILE_CANDIDATE','to_state_code','PROFILE_FORMALIZED',
 'transition_code','TR_PROFILE_FORMALIZE','action_code','FORMALIZE_PROFILE','permission_code','PERM_PROFILE_FORMALIZE',
 'state_projection',jsonb_build_object('estado_original','VIGENTE','estado_documental','VIGENTE','estado_operativo','READ_ONLY',
   'nivel_control','CONTROLADO','runtime_estado','NO_HABILITADO','impacto_automatico','BLOQUEADO'),
 'rubric_sha256',encode(extensions.digest(convert_to(private.lf_profile_native_rubric_v1()::text,'UTF8'),'sha256'),'hex'),
 'review_type','QUALITY_PACK','review_context','SAME_CONTEXT_NON_INDEPENDENT','independence_claimed',false,
 'native_modes',jsonb_build_array('GPT_NATIVE','CLAUDE_NATIVE'),'effect_authority',false);
$fn$;

-- The approval is a real decision row, never a supplied boolean or fabricated ID.
CREATE FUNCTION private.lf_profile_lifecycle_apply_v1(p_decision bigint,p_train text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog','public','private','lf_ops' AS $fn$
DECLARE d public.lf_decisiones_gov%rowtype; pol jsonb:=private.lf_profile_lifecycle_policy_v1(); f bigint; t bigint; pm bigint; spec jsonb;
BEGIN
 IF private.lf_profile_support_train_v1(p_train,'GOVERNANCE') IS NOT TRUE THEN RAISE EXCEPTION 'PROFILE_LIFECYCLE_TRAIN_REQUIRED'; END IF;
 SELECT * INTO d FROM public.lf_decisiones_gov WHERE decision_number=p_decision FOR SHARE;
 IF NOT FOUND OR coalesce(d.estado_normalizado,'') NOT IN ('VIGENTE','APROBADA','APROBADO_READ_ONLY')
 OR d.raw_payload->'profile_lifecycle_policy' IS DISTINCT FROM pol THEN RAISE EXCEPTION 'PROFILE_LIFECYCLE_DECISION_REQUIRED'; END IF;
 LOCK TABLE lf_ops.estados_catalogo,lf_ops.permisos,lf_ops.estados_transiciones IN SHARE ROW EXCLUSIVE MODE;
 IF EXISTS(SELECT 1 FROM lf_ops.estados_catalogo WHERE entity_type='PROFILE_LIFECYCLE' OR state_code IN ('PROFILE_CANDIDATE','PROFILE_FORMALIZED'))
 OR EXISTS(SELECT 1 FROM lf_ops.estados_transiciones WHERE entity_type='PROFILE_LIFECYCLE' OR transition_code='TR_PROFILE_FORMALIZE')
 OR EXISTS(SELECT 1 FROM lf_ops.permisos WHERE permission_code='PERM_PROFILE_FORMALIZE' OR (resource_type='PERFIL' AND action_code='FORMALIZE_PROFILE'))
 THEN RAISE EXCEPTION 'PROFILE_LIFECYCLE_IDENTITY_CONFLICT'; END IF;
 INSERT INTO lf_ops.estados_catalogo(state_code,entity_type,state_name,description,is_initial,is_terminal,status,source_decision_id,source_decision_number)
 VALUES('PROFILE_CANDIDATE','PROFILE_LIFECYCLE','Candidato documental','No formalizado',true,false,'VIGENTE',d.id_decision,p_decision) RETURNING state_id INTO f;
 INSERT INTO lf_ops.estados_catalogo(state_code,entity_type,state_name,description,is_initial,is_terminal,status,source_decision_id,source_decision_number)
 VALUES('PROFILE_FORMALIZED','PROFILE_LIFECYCLE','Formalizado read-only','Uso nativo sin efecto',false,false,'VIGENTE',d.id_decision,p_decision) RETURNING state_id INTO t;
 INSERT INTO lf_ops.permisos(permission_code,name,description,resource_type,action_code,status,source_decision_id,source_decision_number)
 VALUES('PERM_PROFILE_FORMALIZE','Formalizar perfil read-only','Formalizacion exacta por Train; no concede ejecucion remota ni impacto','PERFIL','FORMALIZE_PROFILE','VIGENTE',d.id_decision,p_decision) RETURNING permission_id INTO pm;
 INSERT INTO lf_ops.estados_transiciones(transition_code,entity_type,from_state_code,to_state_code,action_code,required_permission_code,requires_comment,requires_idempotency_key,audit_required,condition_config,status,source_decision_id,from_state_id,to_state_id,required_permission_id,source_decision_number)
 VALUES('TR_PROFILE_FORMALIZE','PROFILE_LIFECYCLE','PROFILE_CANDIDATE','PROFILE_FORMALIZED','FORMALIZE_PROFILE','PERM_PROFILE_FORMALIZE',true,true,true,
 jsonb_build_object('requires_qualification',true,'qualification_scope','PERFIL','state_projection',pol->'state_projection','review_context',pol->>'review_context'),
 'VIGENTE',d.id_decision,f,t,pm,p_decision);
 spec:=public.lf_lifecycle_transition_spec_v1('PROFILE_LIFECYCLE','PROFILE_CANDIDATE','FORMALIZE_PROFILE');
 IF spec->>'required_permission_id' IS DISTINCT FROM pm::text OR spec->>'source_decision_number' IS DISTINCT FROM p_decision::text
 OR spec#>'{condition_config,state_projection}' IS DISTINCT FROM pol->'state_projection' THEN RAISE EXCEPTION 'PROFILE_LIFECYCLE_READBACK_FAILED'; END IF;
 RETURN jsonb_build_object('status','PROFILE_LIFECYCLE_REGISTERED','transition',spec,'permission_id',pm,'role_granted',false,'effect_authority',false);
END $fn$;

-- Child and ledger must share the actual orchestrator plan, exact dispatch and
-- capability binding. No claim that a closed documentary creation is a producer.
CREATE FUNCTION private.lf_profile_evidence_scope_v1(p_creation text,p_producer text,p_cap text,p_kind text,p_ref text,p_sha text,p_head text)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path TO 'pg_catalog' AS $fn$
SELECT jsonb_build_object('schema_version','LF_PROFILE_EVIDENCE_DISPATCH_V1','creation_execution_id',p_creation,'producer_execution_id',p_producer,
 'producer_capability_code',p_cap,'receipt_kind',p_kind,'subject_type','PERFIL','subject_ref',p_ref,'subject_sha256',p_sha,'source_head_sha',p_head);
$fn$;

CREATE FUNCTION private.lf_profile_evidence_bound_v1(p_id uuid,p_creation text,p_cap text,p_kind text,p_ref text,p_sha text,p_head text)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public','private' AS $fn$
DECLARE ev private.lf_evidence_ledger_v1%rowtype; scope jsonb; orch text; plan text;
BEGIN
 SELECT * INTO ev FROM private.lf_evidence_ledger_v1 WHERE receipt_id=p_id;
 IF NOT FOUND OR ev.verification_state IS DISTINCT FROM 'VERIFIED' OR ev.verified_at IS NULL
 OR ev.capability_code IS DISTINCT FROM p_cap OR ev.receipt_kind IS DISTINCT FROM p_kind OR ev.subject_type IS DISTINCT FROM 'PERFIL'
 OR ev.subject_ref IS DISTINCT FROM p_ref OR ev.subject_sha256 IS DISTINCT FROM p_sha OR ev.source_head_sha IS DISTINCT FROM p_head
 OR ev.receipt_payload->>'creation_execution_id' IS DISTINCT FROM p_creation
 OR ev.verification_payload->'provider_readback_verified' IS DISTINCT FROM 'true'::jsonb
 OR ev.verification_payload->'digest_recomputed' IS DISTINCT FROM 'true'::jsonb
 OR ev.execution_id=ev.created_by_execution_id OR ev.execution_id=p_creation THEN RETURN false; END IF;
 orch:=ev.receipt_payload->>'orchestrator_execution_id'; plan:=ev.receipt_payload->>'plan_digest';
 scope:=private.lf_profile_evidence_scope_v1(p_creation,ev.execution_id,p_cap,p_kind,p_ref,p_sha,p_head);
 RETURN (coalesce(plan,'') ~ '^[0-9a-f]{64}$'
 AND EXISTS(SELECT 1 FROM public.lf_operation_execution o WHERE o.execution_id=orch AND o.operation_code='ORQUESTACION_PIPELINE_LF' AND o.status IN ('IN_PROGRESS','COMPLETED'))
 AND NOT EXISTS(SELECT 1 FROM (VALUES(ev.execution_id,p_cap),(ev.created_by_execution_id,'EVIDENCE_LEDGER')) v(id,cap)
 WHERE NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e
 JOIN private.lf_orchestrator_dispatch_receipts_v1 d ON d.consumer_execution_id=e.execution_id
 JOIN public.lf_capability_binding cb ON cb.execution_id=e.execution_id AND cb.capability_code=v.cap
 WHERE e.execution_id=v.id AND e.status='COMPLETED' AND e.completed_at IS NOT NULL
 AND e.manifest->>'orchestrator_execution_id'=orch AND e.manifest->>'plan_digest'=plan AND e.manifest->>'capability_code'=v.cap
 AND d.orchestrator_execution_id=orch AND d.plan_digest=plan AND d.capability_code=v.cap AND d.dispatch_scope=scope
 AND cb.binding_state IN ('BOUND','PINNED')))) IS TRUE;
END $fn$;

-- Producer envelope derives from persisted native/provider readback, not caller
-- PASS flags. The existing trusted resolver and append-only ledger remain the
-- authority. The native executor must actually perform and persist readback.
CREATE FUNCTION private.lf_profile_evidence_anchor_native_v1(p_producer text,p_ledger text,p_train text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog','public','private' AS $fn$
BEGIN
 IF session_user::text IS DISTINCT FROM (SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.lf_qualification_receipts'::regclass)
 OR current_user IS DISTINCT FROM session_user
 OR coalesce(current_setting('role',true),'') NOT IN ('none',session_user::text)
 THEN RAISE EXCEPTION 'PROFILE_NATIVE_TRANSPORT_AUTHORITY_REQUIRED'; END IF;
 RETURN public.lf_record_independent_review_step_v3(p_producer,'profile_native_evidence_anchor_v1',
 'LF_PROFILE_NATIVE_EVIDENCE_TRANSPORT_V1','{"schema_version":"LF_PROFILE_NATIVE_EVIDENCE_TRANSPORT_V1"}'::jsonb,p_train,p_ledger);
END $fn$;

CREATE OR REPLACE FUNCTION public.lf_record_independent_review_step_v3(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_evidence_ledger_execution_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private', 'extensions'
AS $function$
declare
  x public.lf_operation_execution%rowtype;
  q public.lf_qualification_receipts%rowtype;
  tr public.lf_test_runs%rowtype;
  jr public.lf_test_judge_results%rowtype;
  subject_receipt private.lf_evidence_ledger_v1%rowtype;
  review_receipt private.lf_evidence_ledger_v1%rowtype;
  route jsonb;
  rev text;
  fp text;
  qid uuid;
  trid uuid;
  jrid uuid;
  sid bigint;
  review_receipt_id uuid;
  assertions jsonb:='[]'::jsonb;
  hard_fails jsonb:='[]'::jsonb;
  valid boolean:=true;
  code text:='OK';
  trust jsonb;
  payload jsonb;
  verdict text;
  anchor jsonb;
  step_digest text;
  required_dims jsonb;
  observed_dims jsonb;
  prior_bad integer:=0;
  c3_basis jsonb;
  c3_pair jsonb;
  c3_ids text[]:=ARRAY[]::text[];
  c3_uplift boolean:=false;
begin

  -- Explicit PROFILE transport mode on the existing CP3-permitted carrier.
  -- This is NOT an independent-review step or a new generic ledger endpoint.
  -- The envelope is resolved from the scoped producer, never from the RPC args.
  IF p_step_id='profile_native_evidence_anchor_v1' THEN
    IF p_evidence_ref IS DISTINCT FROM 'LF_PROFILE_NATIVE_EVIDENCE_TRANSPORT_V1'
       OR p_evidence_payload IS DISTINCT FROM '{"schema_version":"LF_PROFILE_NATIVE_EVIDENCE_TRANSPORT_V1"}'::jsonb
       OR session_user::text IS DISTINCT FROM (SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.lf_qualification_receipts'::regclass)
       OR coalesce(current_setting('role',true),'') NOT IN ('none',session_user::text)
       OR nullif(btrim(p_execution_id),'') IS NULL
       OR nullif(btrim(p_evidence_ledger_execution_id),'') IS NULL
       OR nullif(btrim(p_actor_execution_id),'') IS NULL
    THEN RAISE EXCEPTION 'PROFILE_NATIVE_TRANSPORT_AUTHORITY_REQUIRED'; END IF;
    DECLARE
      p_producer text:=p_execution_id;
      p_ledger text:=p_evidence_ledger_execution_id;
      p_train text:=p_actor_execution_id;
      p public.lf_operation_execution%rowtype; l public.lf_operation_execution%rowtype; e jsonb; payload jsonb; v jsonb; kind text; cap text; k text; digest text; scope jsonb; creation text; ref text; head text; method text;
    BEGIN
      SELECT * INTO p FROM public.lf_operation_execution WHERE execution_id=p_producer FOR SHARE;
      IF NOT FOUND OR p.status NOT IN ('IN_PROGRESS','COMPLETED') OR p.operation_code IS DISTINCT FROM 'ORQUESTACION_PIPELINE_LF' OR p.target_type IS DISTINCT FROM 'PERFIL' THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_PRODUCER_REQUIRED'; END IF;
      e:=p.manifest->'profile_evidence'; payload:=e->'receipt_payload'; v:=e->'verification_payload';
      kind:=e->>'receipt_kind'; creation:=e->>'creation_execution_id'; ref:=e->>'subject_ref'; head:=e->>'source_head_sha'; method:=e->>'verification_method';
      IF kind='PROFILE_CREATION_SOURCE' THEN cap:='CURRENTNESS_AUTHORITY'; k:='integral_delivery_binding';
      ELSIF kind='PROFILE_CASE_EXECUTION' THEN cap:='EVIDENCE_LEDGER'; k:='profile_case_binding';
      ELSIF kind='PROFILE_NATIVE_QUALITY_PACK' THEN cap:='EVIDENCE_LEDGER'; k:='profile_judge_binding';
      ELSIF kind='PROFILE_FORMALIZATION_AUTHORIZATION' THEN cap:='AUTHORITY_READBACK'; k:='profile_formalization_binding';
      ELSIF kind='PROFILE_ADMISSION_CANARY' THEN cap:='CONSUMER_ADMISSION'; k:='profile_canary_binding';
      ELSIF kind='PROFILE_SOURCE_CURRENTNESS' THEN cap:='CURRENTNESS_AUTHORITY'; k:='profile_source_binding';
      ELSIF kind='PROFILE_ROUTER_SELECTION' THEN cap:='CONSUMER_ADMISSION'; k:='router_context';
      ELSE RAISE EXCEPTION 'PROFILE_EVIDENCE_KIND_UNSUPPORTED'; END IF;
      IF private.lf_profile_support_train_v1(p_train,'EVIDENCE') IS NOT TRUE
      AND NOT (kind='PROFILE_SOURCE_CURRENTNESS' AND private.lf_profile_support_train_v1(p_train,'FORMALIZATION') IS TRUE)
      THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_TRAIN_REQUIRED'; END IF;
      IF e->>'schema_version' IS DISTINCT FROM 'LF_PROFILE_NATIVE_PRODUCER_ENVELOPE_V1' OR jsonb_typeof(payload->k) IS DISTINCT FROM 'object'
      OR payload->>'creation_execution_id' IS DISTINCT FROM creation OR p.manifest->>'capability_code' IS DISTINCT FROM cap
      OR p.target_code IS DISTINCT FROM split_part(ref,'/',1)
      OR coalesce(head,'') !~ '^[0-9a-f]{40}$' OR nullif(ref,'') IS NULL OR nullif(creation,'') IS NULL
      OR v->'provider_readback_verified' IS DISTINCT FROM 'true'::jsonb OR v->'digest_recomputed' IS DISTINCT FROM 'true'::jsonb
      OR coalesce(v->>'provider_result_sha256','') !~ '^[0-9a-f]{64}$' OR nullif(btrim(v->>'provider_result_ref'),'') IS NULL
      OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution c WHERE c.execution_id=creation AND c.operation_code='CREACION_PERFIL_LF'
      AND c.target_type='PERFIL' AND c.status='CONTROLLED_READ_ONLY_PASS' AND c.target_code=split_part(ref,'/',1)
      AND public.lf_creacion_perfil_lf_no_close_gate(c.execution_id)->>'verdict'='PASS_CLEAN')
      THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_ENVELOPE_INVALID'; END IF;
      IF kind IN ('PROFILE_CREATION_SOURCE','PROFILE_SOURCE_CURRENTNESS') AND e->>'provider' IS DISTINCT FROM 'GITHUB'
      THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_GITHUB_READBACK_REQUIRED'; END IF;
      IF kind='PROFILE_CREATION_SOURCE' THEN digest:=payload#>>'{integral_delivery_binding,artifact_sha256}';
      ELSE digest:=encode(extensions.digest(convert_to((payload->k)::text,'UTF8'),'sha256'),'hex'); END IF;
      IF coalesce(digest,'') !~ '^[0-9a-f]{64}$' OR e->>'subject_sha256' IS DISTINCT FROM digest THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_DIGEST_MISMATCH'; END IF;
      SELECT * INTO l FROM public.lf_operation_execution WHERE execution_id=p_ledger FOR SHARE;
      IF NOT FOUND OR l.status IS DISTINCT FROM 'IN_PROGRESS' OR p_producer=p_ledger OR p_producer=creation
      OR l.operation_code IS DISTINCT FROM 'ORQUESTACION_PIPELINE_LF' OR l.target_type IS DISTINCT FROM 'PERFIL' OR l.target_code IS DISTINCT FROM p.target_code
      OR l.manifest->>'capability_code' IS DISTINCT FROM 'EVIDENCE_LEDGER'
      OR l.manifest->>'orchestrator_execution_id' IS DISTINCT FROM p.manifest->>'orchestrator_execution_id'
      OR l.manifest->>'plan_digest' IS DISTINCT FROM p.manifest->>'plan_digest'
      OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution o JOIN public.lf_operation_registry ro ON ro.operation_code=o.operation_code
      WHERE o.execution_id=p.manifest->>'orchestrator_execution_id' AND o.operation_code='ORQUESTACION_PIPELINE_LF' AND o.status='IN_PROGRESS'
      AND ro.operation_family='ORCHESTRATION' AND ro.lifecycle_state_code='OP_OPERATIONAL')
      THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_LEDGER_CROSSBIND'; END IF;
      scope:=private.lf_profile_evidence_scope_v1(creation,p_producer,cap,kind,ref,digest,head);
      IF EXISTS(SELECT 1 FROM (VALUES(p_producer,cap),(p_ledger,'EVIDENCE_LEDGER')) x(id,capability)
      WHERE NOT EXISTS(SELECT 1 FROM private.lf_orchestrator_dispatch_receipts_v1 d
      JOIN public.lf_capability_binding b ON b.execution_id=d.consumer_execution_id AND b.capability_code=d.capability_code
      JOIN public.lf_capability_current c ON c.capability_code=b.capability_code AND c.version=b.bound_version AND c.manifest_sha256=b.bound_manifest_sha256
      WHERE d.consumer_execution_id=x.id AND d.capability_code=x.capability AND d.orchestrator_execution_id=p.manifest->>'orchestrator_execution_id'
      AND d.plan_digest=p.manifest->>'plan_digest' AND d.dispatch_scope=scope AND d.issued_by_execution_id=d.orchestrator_execution_id
      AND b.binding_state IN ('BOUND','PINNED')))
      THEN RAISE EXCEPTION 'PROFILE_EVIDENCE_DISPATCH_REQUIRED'; END IF;
      RETURN public.fn_lf_evidence_ledger_anchor_v1(p_producer,cap,kind,kind,'PERFIL',ref,digest,head,e->>'authority_ref',
      e->>'resolver_id',e->>'provider',e->>'provider_ref',method,'VERIFIED',v,payload,p_ledger);
    END;
  END IF;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload)<>'object' then
    return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false);
  end if;
  select * into x from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or x.operation_code<>'REVISION_INDEPENDIENTE_ESTRATEGIA_LF' or x.status<>'IN_PROGRESS' then
    return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  if nullif(btrim(coalesce(x.target_type,'')),'') is null then
    return jsonb_build_object('outcome','BLOCKED','code','SUBJECT_TYPE_MISSING','durable',false);
  end if;
  if x.manifest->>'producer_execution_id'=p_execution_id then
    return jsonb_build_object('outcome','BLOCKED','code','BUILDER_REVIEWER_NOT_INDEPENDENT','durable',false);
  end if;

  payload:=p_evidence_payload;

  if x.target_type='STRATEGY' then
    begin
      qid:=(x.manifest->>'qualification_id')::uuid;
      trid:=(x.manifest->>'test_run_id')::uuid;
      sid:=(x.manifest->>'snapshot_id')::bigint;
    exception when others then
      return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_MANIFEST_BINDING_INVALID','durable',false);
    end;
    rev:=public.lf_strategy_revision_sha256_v1(sid);
    fp:=public.lf_required_test_suite_fingerprint_v1('STRATEGY',x.target_code);
    select * into q from public.lf_qualification_receipts where qualification_id=qid;
    select * into tr from public.lf_test_runs where test_run_id=trid;
  else
    begin review_receipt_id:=nullif(x.manifest->>'review_receipt_id','')::uuid; exception when others then review_receipt_id:=null; end;
    select * into subject_receipt from private.lf_evidence_ledger_v1
    where receipt_id=(x.manifest->>'subject_receipt_id')::uuid;
    if not found or subject_receipt.verification_state<>'VERIFIED'
       or subject_receipt.subject_type<>x.target_type
       or subject_receipt.subject_ref<>x.target_code
       or subject_receipt.subject_sha256<>x.manifest->>'subject_sha256'
       or subject_receipt.source_head_sha<>x.manifest->>'source_head_sha' then
      valid:=false; code:='SUBJECT_PROVIDER_BOUND_RECEIPT_INVALID'; hard_fails:=hard_fails||'"subject_stale"'::jsonb;
    end if;
  end if;

  if p_step_id='route_bind' then
    if x.target_type='STRATEGY' then
      route:=public.lf_router_resolve_v1('revision independiente de qualification de estrategia',null,'STRATEGY_INDEPENDENT_REVIEW','STRATEGY','ROUTER');
      if route->>'status'='READY_TO_EXECUTE' then assertions:=assertions||'"entry_ready"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"entry_invalid"'::jsonb; code:='ROUTE_INVALID'; end if;
      if route->>'operation_code'='REVISION_INDEPENDIENTE_ESTRATEGIA_LF' then assertions:=assertions||'"operation_exact"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"entry_invalid"'::jsonb; code:='OPERATION_MISMATCH'; end if;
      payload:=payload||jsonb_build_object('entry_receipt',route,'operation_code','REVISION_INDEPENDIENTE_ESTRATEGIA_LF');
    else
      if exists (
        select 1 from public.lf_capability_binding b
        join public.lf_capability_current c on c.capability_code=b.capability_code
        where b.execution_id=p_execution_id and b.capability_code='INDEPENDENT_ASSURANCE'
          and b.bound_manifest_sha256=c.manifest_sha256 and b.binding_state in ('BOUND','PINNED')
      ) then assertions:=assertions||'"entry_ready"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"entry_invalid"'::jsonb; code:='CAPABILITY_BINDING_NOT_CURRENT'; end if;
      assertions:=assertions||'"operation_exact"'::jsonb;
      payload:=payload||jsonb_build_object('entry_receipt',x.manifest->'capability_binding_receipt','operation_code','REVISION_INDEPENDIENTE_ESTRATEGIA_LF');
    end if;

  elsif p_step_id='target_currentness' then
    if x.target_type='STRATEGY' then
      if q.qualification_id=qid and q.subject_code=x.target_code and q.lifecycle_state_code='QUAL_QUALIFYING' then assertions:=assertions||'"subject_bound"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"subject_stale"'::jsonb; code:='QUALIFICATION_NOT_BOUND'; end if;
      if rev=x.manifest->>'revision_sha256' and q.revision_sha256=rev then assertions:=assertions||'"subject_revision_current"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"subject_stale"'::jsonb; code:='REVISION_STALE'; end if;
      if fp=x.manifest->>'suite_set_fingerprint' and q.suite_set_fingerprint=fp then assertions:=assertions||'"authority_current"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"subject_stale"'::jsonb; code:='SUITE_FINGERPRINT_STALE'; end if;
      if tr.test_run_id=trid and tr.status='REVIEW_REQUIRED' and tr.test_code='A03' and tr.input_payload->>'probe_code'='INDEPENDENT_REVIEW' and tr.suite_run_id=any(q.suite_run_ids) then assertions:=assertions||'"review_required"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"subject_stale"'::jsonb; code:='TEST_NOT_REVIEW_REQUIRED'; end if;
      payload:=payload||jsonb_build_object('subject_type','STRATEGY','subject_ref',x.target_code,'subject_sha256',rev,'authority_ref','supabase://public/lf_qualification_receipts/'||qid::text,'currentness_ref','supabase://public/lf_test_runs/'||trid::text);
    else
      if valid then assertions:=assertions||'"subject_bound"'::jsonb||'"subject_revision_current"'::jsonb||'"authority_current"'::jsonb; end if;
      if coalesce((x.manifest->>'review_required')::boolean,false) then assertions:=assertions||'"review_required"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"subject_stale"'::jsonb; code:='REVIEW_NOT_REQUIRED_BY_CONTRACT'; end if;
      payload:=payload||jsonb_build_object('subject_type',x.target_type,'subject_ref',x.target_code,'subject_sha256',x.manifest->>'subject_sha256','authority_ref',subject_receipt.authority_ref,'currentness_ref','supabase://private/lf_evidence_ledger_v1/'||subject_receipt.receipt_id::text);
    end if;

  elsif p_step_id='semantic_review' then
    verdict:=upper(coalesce(payload->>'verdict',''));
    if verdict in ('PASS','FAIL') and nullif(btrim(coalesce(payload->>'rationale_summary','')),'') is not null
       and payload->>'review_type' in ('INDEPENDENT_REVIEW','INDEPENDENT_HOLDOUT') then assertions:=assertions||'"review_receipt_shape_valid"'::jsonb||'"verdict_allowed"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb; code:='REVIEW_RECEIPT_INVALID'; end if;
    if payload->>'review_context'='INDEPENDENT_OPERATION_CONTEXT' then assertions:=assertions||'"review_context_independent"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb; code:='REVIEW_CONTEXT_INVALID'; end if;
    if jsonb_typeof(payload->'evidence_refs')='array' and jsonb_array_length(payload->'evidence_refs')>0 then assertions:=assertions||'"evidence_refs_present"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb; code:='REVIEW_EVIDENCE_MISSING'; end if;
    if x.target_type<>'STRATEGY' then
      required_dims:=coalesce(x.manifest->'required_dimensions','[]'::jsonb);
      observed_dims:=coalesce(payload->'utility_dimensions_checked','[]'::jsonb);
      if jsonb_typeof(observed_dims)<>'array' or not (observed_dims @> required_dims and required_dims @> observed_dims) then
        valid:=false; hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb; code:='UTILITY_DIMENSIONS_INCOMPLETE';
      end if;
    end if;

    -- PE10_C3: enforce semantic RAW comparisons for a favorable claim.
    -- FAIL still records normally. This checks reviewer payload consistency,
    -- not origin, reviewer independence, or genuine expert improvement.
    if x.target_type='PROFILE_EVOLUTION_CUTOVER' and verdict='PASS' then
      c3_basis:=payload->'semantic_behavior_basis';
      c3_uplift:=false;
      c3_ids:=ARRAY[]::text[];
      if jsonb_typeof(c3_basis) IS DISTINCT FROM 'object'
         or c3_basis->>'schema' IS DISTINCT FROM 'PE10_C3_MATCHED_BEHAVIOR_BASIS_V1'
         or jsonb_typeof(c3_basis->'critical_regressions') IS DISTINCT FROM 'number'
         or c3_basis->>'critical_regressions' IS DISTINCT FROM '0'
         or jsonb_typeof(c3_basis->'matched_pairs') IS DISTINCT FROM 'array' then
        valid:=false;
        code:='SEMANTIC_BEHAVIOR_BASIS_INVALID';
        hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb;
      elsif jsonb_array_length(c3_basis->'matched_pairs') not between 1 and 100 then
        valid:=false;
        code:='SEMANTIC_PAIR_COUNT_INVALID';
        hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb;
      elsif jsonb_typeof(payload->'evidence_refs') IS DISTINCT FROM 'array' then
        valid:=false;
        code:='SEMANTIC_EVIDENCE_REFS_INVALID';
        hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb;
      else
        for c3_pair in select value from jsonb_array_elements(c3_basis->'matched_pairs') loop
          if jsonb_typeof(c3_pair) IS DISTINCT FROM 'object'
             or nullif(btrim(coalesce(c3_pair->>'case_id','')),'') is null
             or (c3_pair->>'case_id')=any(c3_ids)
             or nullif(btrim(coalesce(c3_pair->>'baseline_raw_ref','')),'') is null
             or nullif(btrim(coalesce(c3_pair->>'candidate_raw_ref','')),'') is null
             or nullif(btrim(coalesce(c3_pair->>'review_evidence_ref','')),'') is null
             or c3_pair->>'baseline_raw_ref'=c3_pair->>'candidate_raw_ref'
             or coalesce(c3_pair->>'outcome','') not in ('IMPROVED','PRESERVED','REGRESSION')
             or jsonb_typeof(c3_pair->'critical') IS DISTINCT FROM 'boolean'
             or (c3_pair->>'critical'='true' and c3_pair->>'outcome'='REGRESSION')
             or not (payload->'evidence_refs' @> jsonb_build_array(c3_pair->>'baseline_raw_ref'))
             or not (payload->'evidence_refs' @> jsonb_build_array(c3_pair->>'candidate_raw_ref'))
             or not (payload->'evidence_refs' @> jsonb_build_array(c3_pair->>'review_evidence_ref')) then
            valid:=false;
            code:='SEMANTIC_PAIR_PROVENANCE_OR_REGRESSION_INVALID';
            hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb;
            exit;
          end if;
          c3_ids:=array_append(c3_ids,c3_pair->>'case_id');
          if c3_pair->>'outcome'='IMPROVED' then c3_uplift:=true; end if;
        end loop;
        if valid and not c3_uplift then
          valid:=false;
          code:='SEMANTIC_NO_OBSERVED_IMPROVEMENT';
          hard_fails:=hard_fails||'"review_receipt_invalid"'::jsonb;
        elsif valid then
          assertions:=assertions||'"semantic_behavior_basis_present"'::jsonb;
        end if;
      end if;
    end if;

  elsif p_step_id='judge_record' then
    if x.target_type='STRATEGY' then
      begin jrid:=coalesce(nullif(payload->>'judge_result_id',''),x.checkpoint_payload->>'judge_result_id')::uuid; exception when others then jrid:=null; end;
      if jrid is not null then select * into jr from public.lf_test_judge_results where judge_result_id=jrid; end if;
      if jr.judge_result_id=jrid then assertions:=assertions||'"review_record_persisted"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_record_invalid"'::jsonb; code:='JUDGE_NOT_FOUND'; end if;
      if jr.test_run_id=trid and jr.created_by_execution_id=p_execution_id and jr.metadata->>'reviewer_execution_id'=p_execution_id then assertions:=assertions||'"review_record_bound"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_record_invalid"'::jsonb; code:='JUDGE_BINDING_INVALID'; end if;
      if jr.verdict=upper(coalesce(x.checkpoint_payload->>'verdict','')) then assertions:=assertions||'"review_verdict_matches"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"review_record_invalid"'::jsonb; code:='JUDGE_VERDICT_MISMATCH'; end if;
      payload:=payload||jsonb_build_object('review_record_ref','supabase://public/lf_test_judge_results/'||jrid::text,'verdict',jr.verdict,'subject_sha256',rev);
    else
      if nullif(btrim(coalesce(p_evidence_ledger_execution_id,'')),'') is null then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_LEDGER_EXECUTION_REQUIRED','durable',false); end if;
      select encode(extensions.digest(convert_to(jsonb_build_object('execution_id',p_execution_id,'semantic_step',evidence_payload)::text,'UTF8'),'sha256'),'hex') into step_digest
      from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='semantic_review' and status='STEP_PASS_WITH_EVIDENCE';
      if step_digest is null then return jsonb_build_object('outcome','BLOCKED','code','SEMANTIC_REVIEW_STEP_NOT_CLEAN','durable',false); end if;
      verdict:=upper(coalesce((select evidence_payload->>'verdict' from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='semantic_review'),''));
      anchor:=public.fn_lf_evidence_ledger_anchor_v1(
        p_execution_id,'INDEPENDENT_ASSURANCE','INDEPENDENT_REVIEW','REVIEW_DECISION',
        x.target_type,x.target_code,x.manifest->>'subject_sha256',x.manifest->>'source_head_sha',
        subject_receipt.authority_ref,'LF_SUPABASE_READBACK_V1','SUPABASE',
        'supabase://public/lf_operation_execution/'||p_execution_id,
        'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
        jsonb_build_object('operation_code',x.operation_code,'semantic_step_sha256',step_digest,'reviewer_execution_id',p_execution_id,'producer_execution_id',x.manifest->>'producer_execution_id','provider_readback_verified',true,'digest_recomputed',true),
        jsonb_build_object('verdict',verdict,'semantic_step_sha256',step_digest,'evidence_refs',(select evidence_payload->'evidence_refs' from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='semantic_review')),
        p_evidence_ledger_execution_id
      );
      review_receipt_id:=(anchor->>'receipt_id')::uuid;
      if coalesce(anchor->>'verification_state','')<>'VERIFIED' then valid:=false; hard_fails:=hard_fails||'"review_record_invalid"'::jsonb; code:='REVIEW_RECORD_NOT_VERIFIED'; else assertions:=assertions||'"review_record_persisted"'::jsonb||'"review_record_bound"'::jsonb||'"review_verdict_matches"'::jsonb; end if;
      update public.lf_operation_execution set checkpoint_payload=coalesce(checkpoint_payload,'{}'::jsonb)||jsonb_build_object('review_record_receipt_id',review_receipt_id::text,'verdict',verdict),updated_at=clock_timestamp(),updated_by_execution_id=p_actor_execution_id where execution_id=p_execution_id;
      payload:=payload||jsonb_build_object('review_record_ref','supabase://private/lf_evidence_ledger_v1/'||review_receipt_id::text,'verdict',verdict,'subject_sha256',x.manifest->>'subject_sha256');
    end if;

  elsif p_step_id='reviewer_readback' then
    if x.target_type='STRATEGY' then
      begin jrid:=coalesce(nullif(payload->>'judge_result_id',''),x.checkpoint_payload->>'judge_result_id')::uuid; exception when others then jrid:=null; end;
      if jrid is not null then select * into jr from public.lf_test_judge_results where judge_result_id=jrid; end if;
      if jr.judge_result_id=jrid and jr.test_run_id=trid and jr.created_by_execution_id=p_execution_id then assertions:=assertions||'"review_record_readback"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='JUDGE_READBACK_INVALID'; end if;
      if rev=x.manifest->>'revision_sha256' and fp=x.manifest->>'suite_set_fingerprint' and q.lifecycle_state_code='QUAL_QUALIFYING' then assertions:=assertions||'"subject_still_current"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='TARGET_STALE_AT_READBACK'; end if;
      if tr.status='REVIEW_REQUIRED' then assertions:=assertions||'"review_still_required"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='TEST_STATE_CHANGED_BEFORE_FINALIZE'; end if;
      payload:=payload||jsonb_build_object('review_record_ref','supabase://public/lf_test_judge_results/'||jrid::text,'subject_sha256',rev,'authority_readback_ref','supabase://public/lf_qualification_receipts/'||qid::text);
    else
      begin review_receipt_id:=(x.checkpoint_payload->>'review_record_receipt_id')::uuid; exception when others then review_receipt_id:=null; end;
      if review_receipt_id is not null then select * into review_receipt from private.lf_evidence_ledger_v1 where receipt_id=review_receipt_id; end if;
      if review_receipt.receipt_id=review_receipt_id and review_receipt.verification_state='VERIFIED' and review_receipt.execution_id=p_execution_id then assertions:=assertions||'"review_record_readback"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='REVIEW_RECORD_READBACK_INVALID'; end if;
      if subject_receipt.verification_state='VERIFIED' and subject_receipt.subject_sha256=x.manifest->>'subject_sha256' and subject_receipt.source_head_sha=x.manifest->>'source_head_sha' then assertions:=assertions||'"subject_still_current"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='SUBJECT_STALE_AT_READBACK'; end if;
      if coalesce((x.manifest->>'review_required')::boolean,false) then assertions:=assertions||'"review_still_required"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"readback_invalid"'::jsonb; code:='REVIEW_REQUIREMENT_CHANGED'; end if;
      payload:=payload||jsonb_build_object('review_record_ref','supabase://private/lf_evidence_ledger_v1/'||review_receipt_id::text,'subject_sha256',x.manifest->>'subject_sha256','authority_readback_ref','supabase://private/lf_evidence_ledger_v1/'||subject_receipt.receipt_id::text);
    end if;

  elsif p_step_id='report_output' then
    select count(*) into prior_bad
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_order=s.step_order and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
    where s.operation_code='REVISION_INDEPENDIENTE_ESTRATEGIA_LF' and s.required and s.active and s.step_id<>'report_output'
      and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if prior_bad=0 then assertions:=assertions||'"all_prior_clean"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='PRIOR_STEPS_NOT_CLEAN'; end if;

    if x.target_type='STRATEGY' then
      begin jrid:=coalesce(nullif(payload->>'judge_result_id',''),x.checkpoint_payload->>'judge_result_id')::uuid; exception when others then jrid:=null; end;
      if jrid is not null then select * into jr from public.lf_test_judge_results where judge_result_id=jrid; end if;
      if jr.judge_result_id=jrid and jr.created_by_execution_id=p_execution_id then assertions:=assertions||'"reviewer_ready_to_complete"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='JUDGE_NOT_BOUND_AT_COMPLETION'; end if;
      if rev=x.manifest->>'revision_sha256' and fp=x.manifest->>'suite_set_fingerprint' and q.lifecycle_state_code='QUAL_QUALIFYING' and tr.status='REVIEW_REQUIRED' then assertions:=assertions||'"subject_still_current"'::jsonb||'"authority_readback_present"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='TARGET_STALE_AT_COMPLETION'; end if;
      payload:=payload||jsonb_build_object('review_receipt',coalesce(payload->'review_receipt',jsonb_build_object('judge_result_id',jrid::text,'verdict',jr.verdict)),'authority_readback',jsonb_build_object('qualification_id',qid::text,'test_run_id',trid::text,'revision_sha256',rev,'suite_set_fingerprint',fp),'next_gate',coalesce(payload->'next_gate','QUALIFICATION_FRAMEWORK'));
    else
      if nullif(btrim(coalesce(p_evidence_ledger_execution_id,'')),'') is null then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_LEDGER_EXECUTION_REQUIRED','durable',false); end if;
      begin review_receipt_id:=(x.checkpoint_payload->>'review_record_receipt_id')::uuid; exception when others then review_receipt_id:=null; end;
      if review_receipt_id is not null then select * into review_receipt from private.lf_evidence_ledger_v1 where receipt_id=review_receipt_id; end if;
      if review_receipt.receipt_id=review_receipt_id and review_receipt.verification_state='VERIFIED' then assertions:=assertions||'"reviewer_ready_to_complete"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='REVIEW_RECORD_NOT_READY'; end if;
      if subject_receipt.verification_state='VERIFIED' and subject_receipt.subject_sha256=x.manifest->>'subject_sha256' and subject_receipt.source_head_sha=x.manifest->>'source_head_sha' then assertions:=assertions||'"subject_still_current"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='SUBJECT_STALE_AT_COMPLETION'; end if;
      if valid then
        anchor:=public.fn_lf_evidence_ledger_anchor_v1(
          p_execution_id,'INDEPENDENT_ASSURANCE','INDEPENDENT_REVIEW','INDEPENDENT_REVIEW_RECEIPT',
          x.target_type,x.target_code,x.manifest->>'subject_sha256',x.manifest->>'source_head_sha',
          subject_receipt.authority_ref,'LF_SUPABASE_READBACK_V1','SUPABASE',
          'supabase://public/lf_operation_execution/'||p_execution_id,
          'SUPABASE_SQL_READBACK_PLUS_DB_DIGEST','VERIFIED',
          jsonb_build_object('operation_code',x.operation_code,'review_record_receipt_id',review_receipt_id::text,'reviewer_execution_id',p_execution_id,'producer_execution_id',x.manifest->>'producer_execution_id','provider_readback_verified',true,'digest_recomputed',true),
          jsonb_build_object('verdict',review_receipt.receipt_payload->>'verdict','review_record_receipt_id',review_receipt_id::text,'evidence_refs',review_receipt.receipt_payload->'evidence_refs','next_gate','AUTHORITY_READBACK'),
          p_evidence_ledger_execution_id
        );
        if coalesce(anchor->>'verification_state','')='VERIFIED' then assertions:=assertions||'"authority_readback_present"'::jsonb; else valid:=false; hard_fails:=hard_fails||'"completion_invalid"'::jsonb; code:='FINAL_REVIEW_RECEIPT_NOT_VERIFIED'; end if;
        payload:=payload||jsonb_build_object('review_receipt',anchor,'evidence_refs',review_receipt.receipt_payload->'evidence_refs','authority_readback',jsonb_build_object('subject_receipt_id',subject_receipt.receipt_id::text,'review_record_receipt_id',review_receipt_id::text,'final_receipt_id',anchor->>'receipt_id','verification_state',anchor->>'verification_state'),'next_gate','AUTHORITY_READBACK');
      end if;
    end if;
  else
    return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_SUPPORTED','durable',false);
  end if;

  trust:=jsonb_build_object(
    'valid',valid,'code',code,'server_assertions',assertions,'server_hard_fails',hard_fails,
    'details',jsonb_build_object('subject_type',x.target_type,'subject_ref',x.target_code,'subject_sha256',coalesce(x.manifest->>'subject_sha256',rev))
  );

  return public.lf_record_operation_step_core_v1(
    p_execution_id,p_step_id,p_evidence_ref,payload,p_actor_execution_id,
    'REVISION_INDEPENDIENTE_ESTRATEGIA_LF',x.target_type,
    'ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',trust,true,'lf_record_independent_review_step_v3'
  );
end
$function$;

-- Install exact suite only after source is resolved and policy approved. No
-- wildcard, no independent binding, no case supplied by the judge.
CREATE FUNCTION private.lf_profile_native_suite_bind_v1(p_creation text,p_decision bigint,p_train text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE s jsonb; pol jsonb:=private.lf_profile_lifecycle_policy_v1(); rub jsonb:=private.lf_profile_native_rubric_v1(); crit jsonb; code text; rev text; sc text; bc text; n integer:=0;
BEGIN
 IF private.lf_profile_support_train_v1(p_train,'QUALIFICATION') IS NOT TRUE THEN RAISE EXCEPTION 'PROFILE_SUITE_TRAIN_REQUIRED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_decisiones_gov d WHERE d.decision_number=p_decision AND d.estado_normalizado IN ('VIGENTE','APROBADA','APROBADO_READ_ONLY') AND d.raw_payload->'profile_lifecycle_policy'=pol)
 OR NOT EXISTS(SELECT 1 FROM lf_ops.estados_transiciones t WHERE t.entity_type='PROFILE_LIFECYCLE' AND t.action_code='FORMALIZE_PROFILE' AND t.status='VIGENTE' AND t.source_decision_number=p_decision)
 THEN RAISE EXCEPTION 'PROFILE_SUITE_POLICY_REQUIRED'; END IF;
 s:=public.lf_profile_qualification_subject_v1(p_creation); code:=s->>'subject_code'; rev:=s->>'revision_sha256';
 IF s->>'status' IS DISTINCT FROM 'SUBJECT_RESOLVED' OR s#>>'{binding,rubric_sha256}' IS DISTINCT FROM pol->>'rubric_sha256'
 THEN RAISE EXCEPTION 'PROFILE_SUITE_SOURCE_REQUIRED'; END IF;
 sc:='TS-PROFILE-NATIVE-'||code||'-'||rev; bc:='BIND-'||sc;
 LOCK TABLE public.lf_test_requirement_bindings,public.lf_test_suites,public.lf_test_suite_cases IN SHARE ROW EXCLUSIVE MODE;
 IF EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings WHERE subject_type='PERFIL' AND subject_code=code AND status='ACTIVE')
 OR EXISTS(SELECT 1 FROM public.lf_test_suites WHERE suite_code=sc) THEN RAISE EXCEPTION 'PROFILE_SUITE_BINDING_CONFLICT'; END IF;
 INSERT INTO public.lf_test_suites(suite_code,module_code,name,version,status,execution_policy,metadata,created_by_execution_id,updated_by_execution_id)
 VALUES(sc,'PROFILE_GOVERNANCE','Profile native quality pack','v1','ACTIVE',
 jsonb_build_object('exact_revision',true,'false_pass_tolerance',0,'min_pass_rate',1,'review_type','QUALITY_PACK','review_context','SAME_CONTEXT_NON_INDEPENDENT'),
 jsonb_build_object('profile_code',code,'revision_sha256',rev,'rubric_sha256',pol->>'rubric_sha256','decision_number',p_decision),p_train,p_train);
 FOR crit IN SELECT value FROM jsonb_array_elements(rub->'criteria') LOOP
 n:=n+1;
 INSERT INTO public.lf_test_suite_cases(suite_code,test_code,test_order,title,test_type,execution_mode,severity,input_payload,expected_output,prohibited_output,status,metadata,created_by_execution_id,updated_by_execution_id)
 VALUES(sc,crit->>'id',n,crit->>'title','PROFILE_QUALITY_PACK','NATIVE_REVIEW','CRITICAL',
 jsonb_build_object('profile_code',code,'revision_sha256',rev,'source_binding',s->'binding','criterion_id',crit->>'id','dimension',crit->>'dimension'),
 crit,jsonb_build_object('false_pass',true,'independence_claimed',true,'effect_authority',true),'ACTIVE',
 jsonb_build_object('dimension',crit->>'dimension','rubric_sha256',pol->>'rubric_sha256'),p_train,p_train);
 END LOOP;
 INSERT INTO public.lf_test_requirement_bindings(binding_code,subject_type,subject_code,suite_code,required,min_pass_rate,false_pass_tolerance,independent_review_required,rollback_required,currentness_mode,activation_condition,status,created_by_execution_id,updated_by_execution_id)
 VALUES(bc,'PERFIL',code,sc,true,1,0,false,false,'EXACT_REVISION','{"type":"ALWAYS"}'::jsonb,'ACTIVE',p_train,p_train);
 RETURN jsonb_build_object('status','PROFILE_SUITE_BOUND','suite_code',sc,'case_count',n,'suite_revision_sha256',public.lf_test_suite_revision_sha256_v1(sc),
 'suite_set_fingerprint',public.lf_required_test_suite_fingerprint_v1('PERFIL',code),'effect_authority',false);
END $fn$;

-- Import immutable RAW receipts into canonical test tables. No PASS is accepted.
CREATE FUNCTION private.lf_profile_native_cases_import_v1(p_creation text,p_suite text,p_run uuid,p_receipts uuid[],p_train text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE s jsonb; c public.lf_test_suite_cases%rowtype; ev private.lf_evidence_ledger_v1%rowtype; pe public.lf_operation_execution%rowtype; b jsonb; raw jsonb; ident jsonb; expected jsonb; rev text; n integer; rid uuid; tid uuid; identity0 jsonb;
BEGIN
 IF private.lf_profile_support_train_v1(p_train,'QUALIFICATION') IS NOT TRUE THEN RAISE EXCEPTION 'PROFILE_CASE_IMPORT_TRAIN_REQUIRED'; END IF;
 s:=public.lf_profile_qualification_subject_v1(p_creation);
 IF s->>'status' IS DISTINCT FROM 'SUBJECT_RESOLVED' OR p_run IS NULL
 OR NOT EXISTS(SELECT 1 FROM public.lf_test_requirement_bindings b0 WHERE b0.subject_type='PERFIL' AND b0.subject_code=s->>'subject_code' AND b0.suite_code=p_suite
 AND b0.status='ACTIVE' AND b0.required AND NOT b0.independent_review_required)
 THEN RAISE EXCEPTION 'PROFILE_CASE_IMPORT_SOURCE_REQUIRED'; END IF;
 LOCK TABLE public.lf_test_requirement_bindings,public.lf_test_suites,public.lf_test_suite_cases,public.lf_test_suite_runs,public.lf_test_runs IN SHARE ROW EXCLUSIVE MODE;
 rev:=public.lf_test_suite_revision_sha256_v1(p_suite);
 SELECT count(*) INTO n FROM public.lf_test_suite_cases WHERE suite_code=p_suite AND status='ACTIVE';
 IF n=0 OR cardinality(p_receipts) IS DISTINCT FROM n OR (SELECT count(DISTINCT x) FROM unnest(p_receipts) x)<>n
 OR EXISTS(SELECT 1 FROM public.lf_test_suite_runs WHERE suite_run_id=p_run) THEN RAISE EXCEPTION 'PROFILE_CASE_IMPORT_SET_INVALID'; END IF;
 INSERT INTO public.lf_test_suite_runs(suite_run_id,suite_code,execution_id,environment,commit_sha,executor_type,status,tests_total,tests_review_required,metadata,created_by_execution_id,updated_by_execution_id)
 VALUES(p_run,p_suite,p_creation,'SANDBOX_ISOLATED',s#>>'{binding,commit_sha}','NATIVE_REVIEW','REVIEW_REQUIRED',n,n,
 jsonb_build_object('subject_type','PERFIL','subject_code',s->>'subject_code','revision_sha256',s->>'revision_sha256','suite_revision_sha256',rev),p_train,p_train);
 FOR c IN SELECT * FROM public.lf_test_suite_cases WHERE suite_code=p_suite AND status='ACTIVE' ORDER BY test_order LOOP
 SELECT receipt_id INTO STRICT rid FROM private.lf_evidence_ledger_v1 WHERE receipt_id=ANY(p_receipts) AND receipt_payload#>>'{profile_case_binding,test_code}'=c.test_code;
 SELECT * INTO STRICT ev FROM private.lf_evidence_ledger_v1 WHERE receipt_id=rid;
 b:=ev.receipt_payload->'profile_case_binding'; raw:=ev.receipt_payload->'raw_output'; ident:=b->'llm_identity';
 IF coalesce(b->>'test_run_id','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
 OR jsonb_typeof(raw) IS DISTINCT FROM 'object' OR raw='{}'::jsonb OR jsonb_typeof(ident) IS DISTINCT FROM 'object'
 OR coalesce(ident->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE') OR nullif(btrim(ident->>'provider'),'') IS NULL
 OR nullif(btrim(ident->>'model'),'') IS NULL OR nullif(btrim(ident->>'context_ref'),'') IS NULL
 THEN RAISE EXCEPTION 'PROFILE_CASE_IMPORT_RAW_INVALID'; END IF;
 IF identity0 IS NULL THEN identity0:=ident; ELSIF identity0 IS DISTINCT FROM ident THEN RAISE EXCEPTION 'PROFILE_CASE_CONTEXT_MISMATCH'; END IF;
 tid:=(b->>'test_run_id')::uuid;
 expected:=jsonb_build_object('schema_version','LF_PROFILE_CASE_EXECUTION_BINDING_V2','profile_code',s->>'subject_code','creation_execution_id',p_creation,
 'revision_sha256',s->>'revision_sha256','rubric_sha256',s#>>'{binding,rubric_sha256}','suite_code',p_suite,'suite_revision_sha256',rev,
 'suite_run_id',p_run,'test_code',c.test_code,'test_run_id',tid,'llm_identity',ident,
 'input_sha256',encode(extensions.digest(convert_to(c.input_payload::text,'UTF8'),'sha256'),'hex'),
 'raw_sha256',encode(extensions.digest(convert_to(raw::text,'UTF8'),'sha256'),'hex'));
 IF b IS DISTINCT FROM expected OR private.lf_profile_evidence_bound_v1(rid,p_creation,'EVIDENCE_LEDGER','PROFILE_CASE_EXECUTION',s->>'subject_code'||'/'||tid::text,
 encode(extensions.digest(convert_to(expected::text,'UTF8'),'sha256'),'hex'),s#>>'{binding,commit_sha}') IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_CASE_IMPORT_RECEIPT_INVALID'; END IF;
 SELECT * INTO STRICT pe FROM public.lf_operation_execution WHERE execution_id=ev.execution_id;
 IF pe.started_at IS NULL OR pe.completed_at IS NULL OR pe.completed_at<pe.started_at THEN RAISE EXCEPTION 'PROFILE_CASE_PRODUCER_TIMING_INVALID'; END IF;
 INSERT INTO public.lf_test_runs(test_run_id,suite_run_id,suite_code,test_code,execution_id,operation_code,environment,commit_sha,executor_type,executor_name,status,input_payload,expected_output,actual_output,severity,started_at,completed_at,evidence_payload,metadata,created_by_execution_id,updated_by_execution_id)
 VALUES(tid,p_run,p_suite,c.test_code,p_creation,'CREACION_PERFIL_LF','SANDBOX_ISOLATED',s#>>'{binding,commit_sha}',ident->>'executor_mode',ident->>'model','REVIEW_REQUIRED',
 c.input_payload,c.expected_output,jsonb_build_object('raw_output',raw),'CRITICAL',pe.started_at,pe.completed_at,jsonb_build_object('profile_case_receipt_id',rid),jsonb_build_object('llm_identity',ident),p_train,p_train);
 END LOOP;
 RETURN jsonb_build_object('status','PROFILE_RAW_IMPORTED','suite_run_id',p_run,'case_count',n,'effect_authority',false);
END $fn$;

-- Validate exact bundle and every criterion. Evidence locators must resolve to
-- the frozen source file set; the native judgement itself is not independent.
CREATE FUNCTION private.lf_profile_native_judge_readback_v1(p_id uuid,p_receipt uuid,p_phase text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public','private','extensions' AS $fn$
DECLARE q public.lf_qualification_receipts%rowtype; ev private.lf_evidence_ledger_v1%rowtype; b jsonb; j jsonb; x jsonb; c jsonb; items jsonb; pass_all boolean:=true; n integer;
BEGIN
 SELECT * INTO q FROM public.lf_qualification_receipts WHERE qualification_id=p_id AND subject_type='PERFIL';
 IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED'); END IF;
 b:=public.lf_profile_qualification_bundle_v1(p_id,p_phase);
 IF b->>'status' IS DISTINCT FROM 'READY_FOR_REVIEW' THEN RETURN jsonb_build_object('status','BLOCKED'); END IF;
 SELECT * INTO ev FROM private.lf_evidence_ledger_v1 WHERE receipt_id=p_receipt;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED'); END IF;
 j:=ev.receipt_payload->'profile_judge_binding'; items:=j->'criteria';
 IF j->>'schema_version' IS DISTINCT FROM 'LF_PROFILE_NATIVE_QUALITY_PACK_V1' OR j->>'creation_execution_id' IS DISTINCT FROM q.source_execution_id
 OR j->>'qualification_id' IS DISTINCT FROM p_id::text OR j->>'profile_code' IS DISTINCT FROM q.subject_code OR j->>'revision_sha256' IS DISTINCT FROM q.revision_sha256
 OR j->>'rubric_sha256' IS DISTINCT FROM q.qualification_input#>>'{binding,rubric_sha256}' OR j->>'bundle_sha256' IS DISTINCT FROM b->>'bundle_sha256'
 OR j->>'review_context' IS DISTINCT FROM 'SAME_CONTEXT_NON_INDEPENDENT' OR j->'independence_claimed' IS DISTINCT FROM 'false'::jsonb
 OR j->'effect_authority' IS DISTINCT FROM 'false'::jsonb OR jsonb_typeof(items) IS DISTINCT FROM 'array'
 OR private.lf_profile_evidence_bound_v1(p_receipt,q.source_execution_id,'EVIDENCE_LEDGER','PROFILE_NATIVE_QUALITY_PACK',q.subject_code||'/qualification/'||p_id::text,
 encode(extensions.digest(convert_to(j::text,'UTF8'),'sha256'),'hex'),q.qualification_input#>>'{binding,commit_sha}') IS NOT TRUE
 THEN RETURN jsonb_build_object('status','BLOCKED'); END IF;
 n:=jsonb_array_length(b#>'{bundle,cases}');
 IF n=0 OR jsonb_array_length(items)<>n OR (SELECT count(DISTINCT z->>'test_run_id') FROM jsonb_array_elements(items) z)<>n THEN RETURN jsonb_build_object('status','BLOCKED'); END IF;
 FOR c IN SELECT value FROM jsonb_array_elements(b#>'{bundle,cases}') LOOP
 SELECT value INTO x FROM jsonb_array_elements(items) WHERE value->>'test_run_id'=c->>'test_run_id';
 IF NOT FOUND OR x->>'test_code' IS DISTINCT FROM c->>'test_code' OR x->>'raw_sha256' IS DISTINCT FROM c->>'raw_sha256' OR x->'llm_identity' IS DISTINCT FROM c->'llm_identity'
 OR j->'llm_identity' IS DISTINCT FROM c->'llm_identity' OR coalesce(x->>'verdict','') NOT IN ('PASS','FAIL','REVIEW','BLOCKED')
 OR nullif(btrim(x->>'rationale_summary'),'') IS NULL OR jsonb_typeof(x->'findings') IS DISTINCT FROM 'array'
 OR jsonb_typeof(x->'evidence_refs') IS DISTINCT FROM 'array' THEN RETURN jsonb_build_object('status','BLOCKED'); END IF;
 IF jsonb_array_length(x->'evidence_refs')=0 OR EXISTS(SELECT 1 FROM jsonb_array_elements(x->'evidence_refs') z
 WHERE jsonb_typeof(z) IS DISTINCT FROM 'object' OR nullif(btrim(z->>'locator'),'') IS NULL
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(q.qualification_input#>'{binding,readback_files}') f WHERE f->>'path'=z->>'path' AND f->>'file_sha'=z->>'blob_sha'))
 THEN RETURN jsonb_build_object('status','BLOCKED'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_test_suite_cases cc WHERE cc.suite_code=c->>'suite_code' AND cc.test_code=c->>'test_code' AND cc.metadata->>'dimension'=x->>'dimension')
 THEN RETURN jsonb_build_object('status','BLOCKED'); END IF;
 IF x->>'verdict'<>'PASS' THEN pass_all:=false; END IF;
 END LOOP;
 RETURN jsonb_build_object('status','JUDGE_EVIDENCE_VERIFIED','strict_pass',pass_all,'bundle_sha256',b->>'bundle_sha256','criteria',items,'judge_execution_id',ev.execution_id,'effect_authority',false);
END $fn$;

CREATE OR REPLACE FUNCTION private.lf_profile_qualification_review_ready_v1(p_id uuid,p_reviewer text,p_review jsonb,p_phase text)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO 'pg_catalog','public','private' AS $fn$
DECLARE q public.lf_qualification_receipts%rowtype; j jsonb; rid text;
BEGIN
 SELECT * INTO q FROM public.lf_qualification_receipts WHERE qualification_id=p_id AND subject_type='PERFIL';
 IF NOT FOUND OR p_review->>'review_type' IS DISTINCT FROM 'QUALITY_PACK' OR p_review->>'review_context' IS DISTINCT FROM 'SAME_CONTEXT_NON_INDEPENDENT'
 OR p_review->'independence_claimed' IS DISTINCT FROM 'false'::jsonb OR p_review->>'writer_execution_id' IS DISTINCT FROM p_reviewer
 OR p_review->>'train_execution_id' IS DISTINCT FROM p_reviewer OR p_review->>'finalizer' IS DISTINCT FROM 'lf_profile_native_finalize_v1'
 THEN RETURN false; END IF;
 IF p_phase='CURRENT' THEN
 IF q.independent_review_ref IS DISTINCT FROM p_review OR q.updated_by_execution_id IS DISTINCT FROM p_reviewer
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=p_reviewer AND e.operation_code='ACTUALIZACION_DB_LF'
 AND e.target_type='MIGRATION' AND e.status='COMPLETED' AND e.completed_at IS NOT NULL AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_profile_qualification_apply_[a-z0-9_]+$' AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train' AND e.manifest#>>'{closure_evidence,parity}'='PASS'
 AND e.manifest#>>'{closure_evidence,merge_sha}' ~ '^[0-9a-f]{40}$' AND e.manifest#>>'{closure_evidence,train_run_id}'=e.manifest->>'train_run_id'
 AND e.manifest#>>'{closure_evidence,ledger,version}'=left(e.target_code,14) AND e.manifest#>>'{closure_evidence,ledger,name}'=substring(e.target_code from 16))
 THEN RETURN false; END IF;
 ELSIF p_phase IN ('PRE','POST') THEN
 IF private.lf_profile_support_train_v1(p_reviewer,'QUALIFICATION') IS NOT TRUE THEN RETURN false; END IF;
 ELSE RETURN false; END IF;
 rid:=p_review->>'review_receipt_id';
 IF coalesce(rid,'') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN RETURN false; END IF;
 j:=private.lf_profile_native_judge_readback_v1(p_id,rid::uuid,p_phase);
 IF j->>'status' IS DISTINCT FROM 'JUDGE_EVIDENCE_VERIFIED' OR j->'strict_pass' IS DISTINCT FROM 'true'::jsonb
 OR j->>'bundle_sha256' IS DISTINCT FROM p_review->>'profile_bundle_sha256' OR j->>'judge_execution_id' IS DISTINCT FROM p_review->>'judge_execution_id'
 THEN RETURN false; END IF;
 IF p_phase='PRE' THEN RETURN true; END IF;
 RETURN NOT EXISTS(SELECT 1 FROM jsonb_array_elements(j->'criteria') x WHERE NOT EXISTS(SELECT 1 FROM public.lf_test_judge_results jr
 JOIN public.lf_test_runs tr ON tr.test_run_id=jr.test_run_id WHERE jr.test_run_id=(x->>'test_run_id')::uuid AND jr.judge_code='JUDGE-PROFILE-NATIVE-QUALITY-PACK-V1'
 AND jr.judge_type='QUALITY_PACK' AND jr.verdict='PASS' AND jr.created_by_execution_id=p_reviewer
 AND jr.metadata->>'recorder'='lf_profile_native_finalize_v1' AND jr.evidence_payload->>'judge_receipt_id'=rid AND jr.evidence_payload->'criterion'=x
 AND tr.actual_output->>'materialized_by'='lf_profile_native_finalize_v1' AND tr.actual_output->>'judge_receipt_id'=rid
 AND tr.actual_output->>'writer_execution_id'=p_reviewer)
 OR EXISTS(SELECT 1 FROM public.lf_test_judge_results jr WHERE jr.test_run_id=(x->>'test_run_id')::uuid AND jr.verdict IS DISTINCT FROM 'PASS'));
END $fn$;

-- Only the profile-specific Train writer can materialize native judgements.
CREATE FUNCTION private.lf_profile_native_finalize_v1(p_id uuid,p_receipt uuid,p_train text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path TO 'pg_catalog','public','private' AS $fn$
DECLARE q public.lf_qualification_receipts%rowtype; j jsonb; ref jsonb; x jsonb; verdict text; st text; n integer; observed timestamptz;
BEGIN
 IF private.lf_profile_support_train_v1(p_train,'QUALIFICATION') IS NOT TRUE THEN RAISE EXCEPTION 'PROFILE_NATIVE_FINALIZE_TRAIN_REQUIRED'; END IF;
 SELECT * INTO q FROM public.lf_qualification_receipts WHERE qualification_id=p_id AND subject_type='PERFIL' AND lifecycle_state_code='QUAL_QUALIFYING' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'PROFILE_NATIVE_FINALIZE_NOT_STAGED'; END IF;
 LOCK TABLE public.lf_test_requirement_bindings,public.lf_test_suites,public.lf_test_suite_cases,public.lf_test_suite_runs,public.lf_test_runs,public.lf_test_judge_results IN SHARE ROW EXCLUSIVE MODE;
 j:=private.lf_profile_native_judge_readback_v1(p_id,p_receipt,'PRE');
 IF j->>'status' IS DISTINCT FROM 'JUDGE_EVIDENCE_VERIFIED' THEN RAISE EXCEPTION 'PROFILE_NATIVE_JUDGE_NOT_VERIFIED'; END IF;
 IF EXISTS(SELECT 1 FROM public.lf_test_judge_results a JOIN public.lf_test_runs t ON t.test_run_id=a.test_run_id WHERE t.suite_run_id=ANY(q.suite_run_ids))
 THEN RAISE EXCEPTION 'PROFILE_NATIVE_JUDGE_ALREADY_EXISTS'; END IF;
 SELECT completed_at INTO STRICT observed FROM public.lf_operation_execution WHERE execution_id=j->>'judge_execution_id' AND status='COMPLETED';
 ref:=jsonb_build_object('review_type','QUALITY_PACK','review_context','SAME_CONTEXT_NON_INDEPENDENT','independence_claimed',false,'finalizer','lf_profile_native_finalize_v1',
 'writer_execution_id',p_train,'train_execution_id',p_train,'review_receipt_id',p_receipt,'profile_bundle_sha256',j->>'bundle_sha256','judge_execution_id',j->>'judge_execution_id');
 FOR x IN SELECT value FROM jsonb_array_elements(j->'criteria') LOOP
 verdict:=x->>'verdict'; IF verdict='REVIEW' THEN verdict:='BLOCKED'; END IF;
 INSERT INTO public.lf_test_judge_results(test_run_id,judge_code,judge_type,verdict,severity,findings,evidence_payload,rationale_summary,observed_at,metadata,created_by_execution_id,updated_by_execution_id)
 VALUES((x->>'test_run_id')::uuid,'JUDGE-PROFILE-NATIVE-QUALITY-PACK-V1','QUALITY_PACK',verdict,'HIGH',x->'findings',
 jsonb_build_object('judge_receipt_id',p_receipt,'criterion',x,'native_verdict',x->>'verdict','review_context','SAME_CONTEXT_NON_INDEPENDENT','independence_claimed',false),
 x->>'rationale_summary',observed,jsonb_build_object('recorder','lf_profile_native_finalize_v1','judge_execution_id',j->>'judge_execution_id'),p_train,p_train);
 END LOOP;
 IF j->'strict_pass' IS DISTINCT FROM 'true'::jsonb THEN
 st:=public.lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',q.lifecycle_state_code,'FAIL_QUALIFICATION');
 UPDATE public.lf_qualification_receipts SET lifecycle_state_code=st,independent_review_ref=ref,findings=findings||jsonb_build_array(jsonb_build_object('type','NATIVE_QUALITY_PACK_NONPASS','receipt_id',p_receipt)),updated_by_execution_id=p_train,updated_at=clock_timestamp() WHERE qualification_id=p_id;
 RETURN jsonb_build_object('status','NOT_QUALIFIED','state',st,'review_receipt_id',p_receipt,'effect_authority',false);
 END IF;
 IF private.lf_profile_qualification_review_ready_v1(p_id,p_train,ref,'PRE') IS NOT TRUE THEN RAISE EXCEPTION 'PROFILE_NATIVE_PRECHECK_FAILED'; END IF;
 UPDATE public.lf_test_runs SET status='PASS',actual_output=actual_output||jsonb_build_object('materialized_by','lf_profile_native_finalize_v1','judge_receipt_id',p_receipt,'writer_execution_id',p_train),
 updated_by_execution_id=p_train,updated_at=clock_timestamp() WHERE suite_run_id=ANY(q.suite_run_ids) AND status='REVIEW_REQUIRED';
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>jsonb_array_length(j->'criteria') THEN RAISE EXCEPTION 'PROFILE_NATIVE_MATERIALIZATION_COUNT'; END IF;
 UPDATE public.lf_test_suite_runs SET status='PASSED',tests_passed=tests_total,tests_review_required=0,completed_at=clock_timestamp(),updated_by_execution_id=p_train,updated_at=clock_timestamp()
 WHERE suite_run_id=ANY(q.suite_run_ids) AND status='REVIEW_REQUIRED' AND tests_failed=0 AND tests_blocked=0;
 st:=public.lf_lifecycle_resolve_transition_v1('QUALIFICATION_LIFECYCLE',q.lifecycle_state_code,'PASS_QUALIFICATION');
 IF st IS DISTINCT FROM 'QUAL_QUALIFIED' THEN RAISE EXCEPTION 'PROFILE_NATIVE_TRANSITION_DRIFT'; END IF;
 UPDATE public.lf_qualification_receipts SET lifecycle_state_code=st,independent_review_ref=ref,qualified_at=clock_timestamp(),updated_by_execution_id=p_train,updated_at=clock_timestamp() WHERE qualification_id=p_id;
 RETURN jsonb_build_object('status','QUALIFIED_WITH_NATIVE_QUALITY_PACK_TRAIN_CLOSE_PENDING','state',st,'review_context','SAME_CONTEXT_NON_INDEPENDENT','independence_claimed',false,'effect_authority',false);
END $fn$;

DO $patch_qualification_sub$
DECLARE d text:=pg_get_functiondef('public.lf_profile_qualification_subject_v1(text)'::regprocedure); a text; b text;
BEGIN
 a:=$old$  b:=e.manifest->'integral_delivery_binding';
  source_id:=e.manifest->>'profile_source_receipt_id';$old$;
 b:=$new$  -- Consume the exact governed child receipt; creation itself is not a ledger producer.
  IF (SELECT count(*) FROM private.lf_evidence_ledger_v1 x WHERE x.receipt_kind='PROFILE_CREATION_SOURCE' AND x.capability_code='CURRENTNESS_AUTHORITY'
      AND x.subject_type='PERFIL' AND x.subject_ref=e.target_code AND x.receipt_payload->>'creation_execution_id'=e.execution_id
      AND x.verification_state='VERIFIED')<>1 THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_RECEIPT_UNIQUE_REQUIRED'); END IF;
  SELECT x.receipt_id::text,x.receipt_payload->'integral_delivery_binding' INTO source_id,b FROM private.lf_evidence_ledger_v1 x
    WHERE x.receipt_kind='PROFILE_CREATION_SOURCE' AND x.capability_code='CURRENTNESS_AUTHORITY' AND x.subject_type='PERFIL'
      AND x.subject_ref=e.target_code AND x.receipt_payload->>'creation_execution_id'=e.execution_id AND x.verification_state='VERIFIED';
  IF (e.manifest ? 'integral_delivery_binding' AND e.manifest->'integral_delivery_binding' IS DISTINCT FROM b)
    OR (e.manifest ? 'profile_source_receipt_id' AND e.manifest->>'profile_source_receipt_id' IS DISTINCT FROM source_id)
    OR b->>'rubric_sha256' IS DISTINCT FROM private.lf_profile_lifecycle_policy_v1()->>'rubric_sha256'
  THEN RETURN jsonb_build_object('status','BLOCKED','code','PROFILE_SOURCE_BINDING_CONFLICT'); END IF;$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_subject_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$OR ledger.verified_at IS NULL OR ledger.execution_id IS DISTINCT FROM e.execution_id$old$;
 b:=$new$OR ledger.verified_at IS NULL OR private.lf_profile_evidence_bound_v1(ledger.receipt_id,e.execution_id,'CURRENTNESS_AUTHORITY','PROFILE_CREATION_SOURCE',e.target_code,b->>'artifact_sha256',b->>'commit_sha') IS NOT TRUE$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_subject_v1'; END IF;
 d:=replace(d,a,b);
 EXECUTE d;
END $patch_qualification_sub$;

DO $patch_qualification_bun$
DECLARE d text:=pg_get_functiondef('public.lf_profile_qualification_bundle_v1(uuid,text)'::regprocedure); a text; b text;
BEGIN
 a:=$old$b.independent_review_required IS NOT TRUE$old$;
 b:=$new$b.independent_review_required IS NOT FALSE$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_bundle_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$OR nullif(btrim(t.metadata#>>'{llm_identity,provider}'),'') IS NULL$old$;
 b:=$new$OR nullif(btrim(t.metadata#>>'{llm_identity,provider}'),'') IS NULL
        OR nullif(btrim(t.metadata#>>'{llm_identity,context_ref}'),'') IS NULL$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_bundle_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$t.actual_output->>'materialized_by' IS DISTINCT FROM 'lf_finalize_qualification_independent_review_v1'
          OR t.actual_output->>'reviewer_execution_id' IS NULL$old$;
 b:=$new$t.actual_output->>'materialized_by' IS DISTINCT FROM 'lf_profile_native_finalize_v1'
          OR t.actual_output->>'judge_receipt_id' IS NULL OR t.actual_output->>'writer_execution_id' IS NULL$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_bundle_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$'LF_PROFILE_CASE_EXECUTION_BINDING_V1'$old$;
 b:=$new$'LF_PROFILE_CASE_EXECUTION_BINDING_V2'$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_bundle_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$'test_code',t.test_code,'test_run_id',t.test_run_id,'llm_identity'$old$;
 b:=$new$'suite_run_id',sr.suite_run_id,'test_code',t.test_code,'test_run_id',t.test_run_id,'llm_identity'$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_bundle_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$OR ev.execution_id IS DISTINCT FROM q.source_execution_id OR ev.subject_type IS DISTINCT FROM 'PERFIL'$old$;
 b:=$new$OR private.lf_profile_evidence_bound_v1(ev.receipt_id,q.source_execution_id,'EVIDENCE_LEDGER','PROFILE_CASE_EXECUTION',q.subject_code||'/'||t.test_run_id::text,digest,sr.commit_sha) IS NOT TRUE OR ev.subject_type IS DISTINCT FROM 'PERFIL'$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_bundle_v1'; END IF;
 d:=replace(d,a,b);
 EXECUTE d;
END $patch_qualification_bun$;

DO $patch_qualification_eff$
DECLARE d text:=pg_get_functiondef('private.lf_profile_qualification_effect_guard_v1()'::regprocedure); a text; b text;
BEGIN
 a:=$old$OLD.qualification_input->'binding' IS DISTINCT FROM NEW.qualification_input->'binding'$old$;
 b:=$new$OLD.qualification_input IS DISTINCT FROM NEW.qualification_input$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_effect_guard_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$NEW.independent_review_ref->>'finalizer' IS DISTINCT FROM 'lf_finalize_qualification_independent_review_v1'$old$;
 b:=$new$NEW.independent_review_ref->>'finalizer' IS DISTINCT FROM 'lf_profile_native_finalize_v1'$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_effect_guard_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$NEW.independent_review_ref->>'assessor_execution_id'$old$;
 b:=$new$NEW.independent_review_ref->>'writer_execution_id'$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_effect_guard_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$private.lf_profile_qualification_train_ok_v1(NEW.qualification_input->>'train_execution_id') IS NOT TRUE$old$;
 b:=$new$private.lf_profile_support_train_v1(NEW.updated_by_execution_id,'QUALIFICATION') IS NOT TRUE$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_qualification_effect_guard_v1'; END IF;
 d:=replace(d,a,b);
 EXECUTE d;
END $patch_qualification_eff$;

DO $patch_creation_integral$
DECLARE d text:=pg_get_functiondef('public.lf_profile_creation_integral_readback_v1(text,text)'::regprocedure); a text; b text;
BEGIN
 a:=$old$q.independent_review_ref->>'finalizer' IS DISTINCT FROM 'lf_finalize_qualification_independent_review_v1'$old$;
 b:=$new$q.independent_review_ref->>'finalizer' IS DISTINCT FROM 'lf_profile_native_finalize_v1'$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_creation_integral_readback_v1'; END IF;
 d:=replace(d,a,b);
 EXECUTE d;
END $patch_creation_integral$;

DO $patch__qualification_in$
DECLARE d text:=pg_get_functiondef('public.lf_finalize_qualification_independent_review_v1(uuid,text,jsonb)'::regprocedure); a text; b text;
BEGIN
 a:=$old$  elsif q.subject_type='PERFIL' then
    LOCK TABLE public.lf_test_requirement_bindings,public.lf_test_suites,public.lf_test_suite_cases,public.lf_test_suite_runs,public.lf_test_runs,public.lf_test_judge_results IN SHARE ROW EXCLUSIVE MODE;
    if private.lf_profile_qualification_review_ready_v1(p_qualification_id,p_reviewer_execution_id,p_review_ref,'PRE') is not true then
      return jsonb_build_object('result','BLOCKED','code','PROFILE_QUALIFICATION_REVIEW_NOT_READY');
    end if;
    v_current_revision := public.lf_profile_qualification_subject_v1(q.source_execution_id)->>'revision_sha256';$old$;
 b:=$new$  elsif q.subject_type='PERFIL' then
    return jsonb_build_object('result','BLOCKED','code','PROFILE_NATIVE_QUALITY_PACK_TRAIN_REQUIRED');$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_finalize_qualification_independent_review_v1'; END IF;
 d:=replace(d,a,b);
 EXECUTE d;
END $patch__qualification_in$;

DO $patch_formalization_pla$
DECLARE d text:=pg_get_functiondef('private.lf_profile_formalization_plan_v1(text,text,uuid)'::regprocedure); a text; b text;
BEGIN
 a:=$old$OR a.source_head_sha IS DISTINCT FROM b->>'commit_sha'$old$;
 b:=$new$OR a.source_head_sha IS DISTINCT FROM b->>'commit_sha'
    OR private.lf_profile_evidence_bound_v1(a.receipt_id,p_creation_id,'AUTHORITY_READBACK','PROFILE_FORMALIZATION_AUTHORIZATION',s->>'subject_code',a.subject_sha256,b->>'commit_sha') IS NOT TRUE$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_formalization_plan_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$OR canary.source_head_sha IS DISTINCT FROM b->>'commit_sha' OR jsonb_typeof(cb) IS DISTINCT FROM 'object'$old$;
 b:=$new$OR canary.source_head_sha IS DISTINCT FROM b->>'commit_sha' OR jsonb_typeof(cb) IS DISTINCT FROM 'object'
    OR private.lf_profile_evidence_bound_v1(canary.receipt_id,p_creation_id,'CONSUMER_ADMISSION','PROFILE_ADMISSION_CANARY',s->>'subject_code',canary.subject_sha256,b->>'commit_sha') IS NOT TRUE$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_formalization_plan_v1'; END IF;
 d:=replace(d,a,b);
 EXECUTE d;
END $patch_formalization_pla$;

DO $patch_integral_admissio$
DECLARE d text:=pg_get_functiondef('private.lf_profile_integral_admission_v1(text)'::regprocedure); a text; b text;
BEGIN
 a:=$old$AND e.source_head_sha=proof->>'train_head_sha' AND e.receipt_payload->'profile_source_binding'=cur$old$;
 b:=$new$AND e.source_head_sha=proof->>'train_head_sha' AND e.receipt_payload->'profile_source_binding'=cur
    AND private.lf_profile_evidence_bound_v1(e.receipt_id,proof->>'creation_execution_id','CURRENTNESS_AUTHORITY','PROFILE_SOURCE_CURRENTNESS',p_code,e.subject_sha256,e.source_head_sha)$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_integral_admission_v1'; END IF;
 d:=replace(d,a,b);
 EXECUTE d;
END $patch_integral_admissio$;

DO $patch_formalization_app$
DECLARE d text:=pg_get_functiondef('private.lf_profile_formalization_apply_v1(text,text,uuid,text)'::regprocedure); a text; b text;
BEGIN
 a:=$old$AND e.receipt_payload->'profile_source_binding'=cur AND e.verification_payload->'provider_readback_verified'='true'::jsonb$old$;
 b:=$new$AND e.receipt_payload->'profile_source_binding'=cur AND private.lf_profile_evidence_bound_v1(e.receipt_id,p_creation_id,'CURRENTNESS_AUTHORITY','PROFILE_SOURCE_CURRENTNESS',code,e.subject_sha256,e.source_head_sha)
    AND e.verification_payload->'provider_readback_verified'='true'::jsonb$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_formalization_apply_v1'; END IF;
 d:=replace(d,a,b);
 EXECUTE d;
END $patch_formalization_app$;

DO $patch_creation_integral$
DECLARE d text:=pg_get_functiondef('public.lf_profile_creation_integral_completion_v1(text,text,uuid,text)'::regprocedure); a text; b text;
BEGIN
 a:=$old$OR ev.receipt_payload->>'execution_id' IS DISTINCT FROM p_run_id$old$;
 b:=$new$OR ev.receipt_payload->>'profile_run_execution_id' IS DISTINCT FROM p_run_id
    OR private.lf_profile_evidence_bound_v1(ev.receipt_id,p_creation_id,'CONSUMER_ADMISSION','PROFILE_ROUTER_SELECTION',a.codigo_activo,ev.subject_sha256,ev.source_head_sha) IS NOT TRUE$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_creation_integral_completion_v1'; END IF;
 d:=replace(d,a,b);
 a:=$old$AND x.source_head_sha=src->>'source_revision' AND x.receipt_payload->'profile_source_binding'=cur$old$;
 b:=$new$AND x.source_head_sha=src->>'source_revision' AND x.receipt_payload->'profile_source_binding'=cur
    AND private.lf_profile_evidence_bound_v1(x.receipt_id,p_creation_id,'CURRENTNESS_AUTHORITY','PROFILE_SOURCE_CURRENTNESS',a.codigo_activo,x.subject_sha256,x.source_head_sha)$new$;
 IF length(d)-length(replace(d,a,''))<>length(a) THEN RAISE EXCEPTION 'PROFILE_L6_ANCHOR_DRIFT:lf_profile_creation_integral_completion_v1'; END IF;
 d:=replace(d,a,b);
 EXECUTE d;
END $patch_creation_integral$;
REVOKE ALL ON FUNCTION private.lf_profile_native_rubric_v1() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_support_train_v1(text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_lifecycle_policy_v1() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_lifecycle_apply_v1(bigint,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_evidence_scope_v1(text,text,text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_evidence_bound_v1(uuid,text,text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_evidence_anchor_native_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_suite_bind_v1(text,bigint,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_cases_import_v1(text,text,uuid,uuid[],text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_judge_readback_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.lf_profile_native_finalize_v1(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
-- Verify legacy function body after removing the exact inserted branch by length.
DO $transport_readback$
DECLARE d text;
BEGIN
 SELECT prosrc INTO d FROM pg_proc WHERE oid='public.lf_record_independent_review_step_v3(text,text,text,jsonb,text,text)'::regprocedure;
 IF d IS NULL OR md5(overlay(d placing '' from 770 for 7017)) IS DISTINCT FROM '3e73aace98776b5f65c0dc05e76801c2'
 OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid='public.lf_record_independent_review_step_v3(text,text,text,jsonb,text,text)'::regprocedure AND p.prosecdef AND pg_get_userbyid(p.proowner)='postgres' AND p.proacl::text='{postgres=X/postgres,service_role=X/postgres}')
 THEN RAISE EXCEPTION 'PROFILE_L6_LEGACY_RECORDER_REGRESSION'; END IF;
END $transport_readback$;

COMMIT;
