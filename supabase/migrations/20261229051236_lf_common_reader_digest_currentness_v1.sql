-- El lector común entrega también la huella y la vigencia de cada regla, y la admisión de contexto
-- (paso 45) de una ejecución terminada. Lo usan todos los perfiles; no crea lectores ni permisos.
-- Una versión reemplazada conserva el estado PUBLICADA: por eso la vigencia va aparte, en `current`.
BEGIN;
DO $preimage$
BEGIN
 IF md5(pg_get_functiondef('private.lf_rule_source_read_v1(text,text)'::regprocedure)) IS DISTINCT FROM '72b1e41e3963f05049b3a0cea33ffe6e'
  OR md5(pg_get_functiondef('public.lf_profile_rule_sources_read_v1(text,jsonb)'::regprocedure)) IS DISTINCT FROM 'e4826cb96c03076393700dcbbc9c5d0f'
  OR md5(pg_get_functiondef('private.lf_profile_reviewed_execution_evidence_v1(text,jsonb)'::regprocedure)) IS DISTINCT FROM '21da10268421807d0d67c05437e3ba9a'
 THEN RAISE EXCEPTION 'COMMON_READER_PREIMAGE_DRIFT' USING HINT='Volver a leer las funciones vigentes y rehacer el candidato.'; END IF;
END $preimage$;
CREATE OR REPLACE FUNCTION private.lf_rule_source_read_v1(p_business text, p_ref text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_schema text; v_rule text; v_version integer; v_state text; v_text text; v_hash text; v_until timestamptz;
BEGIN
 IF p_ref IS NULL OR p_ref !~ '^(lf_ops|saly)\.nucleo_regla_versiones/[^@]+@[0-9]{1,6}$' THEN RETURN NULL; END IF;
 v_schema:=CASE p_business WHEN 'LF' THEN 'lf_ops' WHEN 'SALY' THEN 'saly' END;
 IF v_schema IS NULL OR split_part(p_ref,'.',1) IS DISTINCT FROM v_schema THEN RETURN jsonb_build_object('code','FOREIGN_BUSINESS_SOURCE'); END IF;
 v_rule:=split_part(split_part(p_ref,'/',2),'@',1); v_version:=split_part(p_ref,'@',2)::integer;
 IF v_schema='lf_ops' THEN
  SELECT estado,concat_ws(' ',titulo,descripcion),hash,vigente_hasta INTO v_state,v_text,v_hash,v_until FROM lf_ops.nucleo_regla_versiones WHERE regla=v_rule AND version=v_version;
 ELSE
  SELECT estado,concat_ws(' ',titulo,descripcion),hash,vigente_hasta INTO v_state,v_text,v_hash,v_until FROM saly.nucleo_regla_versiones WHERE regla=v_rule AND version=v_version;
 END IF;
 IF v_state IS NULL THEN RETURN jsonb_build_object('code','RULE_NOT_FOUND'); END IF;
 RETURN jsonb_build_object('state',v_state,'text',v_text,'sha256',v_hash,
  'current',v_state='PUBLICADA' AND (v_until IS NULL OR v_until>now()));
END $function$;
CREATE OR REPLACE FUNCTION public.lf_profile_rule_sources_read_v1(p_execution_id text,p_refs jsonb)
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $read$
 WITH run AS (
  SELECT e.execution_id,e.manifest#>>'{router_profile_handoff,business}' AS business
  FROM public.lf_operation_execution e
  WHERE e.execution_id=p_execution_id AND e.operation_code='EJECUCION_PERFIL_LF' AND e.status='IN_PROGRESS'
   AND e.manifest @> '{"read_only":true,"no_write":true}'::jsonb
 ), asked AS (
  SELECT DISTINCT r.ref FROM jsonb_array_elements_text(
   CASE WHEN jsonb_typeof(p_refs)='array' AND jsonb_array_length(p_refs)<=200 THEN p_refs ELSE '[]'::jsonb END) r(ref)
  WHERE r.ref LIKE 'supabase://%'
 ), found AS (
  SELECT a.ref,run.execution_id,run.business,
   private.lf_rule_source_read_v1(run.business,substr(a.ref,length('supabase://')+1)) AS row
  FROM asked a CROSS JOIN run
 )
 SELECT coalesce(jsonb_object_agg(ref,jsonb_build_object('schema','LF_RULE_SOURCE_V1','ref',ref,
  'consumer_execution_id',execution_id,'business',business,'state',row->'state','text',row->'text',
  'sha256',row->'sha256','current',row->'current')),'{}'::jsonb)
 FROM found WHERE row->>'state' IS NOT NULL
$read$;
CREATE OR REPLACE FUNCTION private.lf_profile_reviewed_execution_evidence_v1(p_execution_id text,p_input jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $fn$
 WITH owning AS (
   SELECT e.* FROM public.lf_operation_execution e
   WHERE e.execution_id=p_execution_id AND e.operation_code='EJECUCION_PERFIL_LF'
 ), admitted AS (
   SELECT e.execution_id,e.target_code,e.manifest,ev.id,ev.payload->'context_receipt' AS capsule,
     st.evidence_payload->>'jit_resolver_ref' AS jit_resolver_ref
   FROM owning e
   JOIN public.lf_operation_execution_steps st ON st.execution_id=e.execution_id AND st.step_order=45
   JOIN public.lf_eventos ev ON ev.id::text=st.evidence_payload->>'context_event_id'
     AND ev.created_by_execution_id=e.execution_id AND ev.payload->>'execution_id'=e.execution_id
   WHERE e.status='IN_PROGRESS' AND e.manifest @> '{"read_only":true,"no_write":true}'::jsonb
     AND st.status='STEP_PASS_WITH_EVIDENCE' AND st.evidence_payload->>'server_validated'='true'
     AND st.evidence_payload->>'context_receipt_ref'='supabase://public.lf_eventos/'||ev.id::text||'#context_receipt'
     AND st.evidence_payload->>'context_receipt_digest'='sha256:'||encode(sha256(convert_to((ev.payload->'context_receipt')::text,'UTF8')),'hex')
     AND st.evidence_payload->'context_capsule'=ev.payload->'context_receipt'
     AND ev.payload#>>'{context_receipt,execution_id}'=e.execution_id
     AND ev.payload#>>'{context_receipt,status}'='READY'
     AND ev.payload#>>'{context_receipt,target,target_code}'=e.target_code
 ), jit_authority AS (
   -- JIT detail is a different, bounded use of the existing resolver, not
   -- an expansion of the mandatory preflight controls. Pin the policy by
   -- the admitted capsule, not a current-policy guess or caller input.
   SELECT a.execution_id,(jsonb_agg(jsonb_build_object(
     'detail_mode',p.policy_payload#>'{context_compilation,ekb,detail_mode}',
     'max_items',p.policy_payload#>'{context_compilation,ekb,max_items}',
     'full_entries_to_model',p.policy_payload#>'{context_compilation,ekb,full_entries_to_model}',
     'policy_sha',p.policy_sha,'resolver_id',rr.resolver_id))->0) AS authority
   FROM admitted a
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(a.capsule->'policy_refs')='array'
     THEN a.capsule->'policy_refs' ELSE '[]'::jsonb END) pr
   JOIN public.lf_policy_versions p ON p.policy_code=pr->>'policy_code'
     AND p.policy_version=pr->>'policy_version' AND p.policy_sha=pr->>'policy_sha'
   JOIN private.lf_evidence_resolver_registry_v1 rr ON rr.resolver_id='LF_SUPABASE_READBACK_V1'
     AND rr.provider='SUPABASE' AND rr.trust_level='TRUSTED_PROVIDER_BOUND' AND rr.active
   WHERE p.policy_code='POL-LF-POLICY-CONSUMPTION'
     AND a.jit_resolver_ref='supabase://public.v_lf_fuente_operativa/EVIDENCE_RESOLVER_REGISTRY'
     AND a.capsule#>>'{lazy_refs,ekb}'='supabase://public.lf_error_knowledge/{codigo}'
     AND a.capsule#>'{delivery,jit_only}'='true'::jsonb
     AND a.capsule#>'{delivery,full_ekb_entries}'='false'::jsonb
     AND p.policy_payload#>>'{context_compilation,ekb,detail_mode}'='JIT_BY_CODE'
     AND p.policy_payload#>'{context_compilation,ekb,full_entries_to_model}'='false'::jsonb
     AND jsonb_typeof(p.policy_payload#>'{context_compilation,ekb,max_items}')='number'
   GROUP BY a.execution_id HAVING count(*)=1
 ), named AS (
   SELECT DISTINCT m[1] id FROM owning e
   CROSS JOIN LATERAL regexp_matches(concat_ws(' ',e.manifest#>>'{router_profile_handoff,literal_request}',
     p_input#>>'{resolved_scope}'),'EXEC-PROFILE-GATE2-[0-9A-F]{24}','g') m
 ), qualified_deliverables AS (
   SELECT DISTINCT d->>'execution_id' id
   FROM admitted a
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(a.capsule#>'{business_context,deliverables}')='array'
     THEN a.capsule#>'{business_context,deliverables}' ELSE '[]'::jsonb END) d
   JOIN public.lf_operation_execution origin ON origin.execution_id=d->>'execution_id'
     AND origin.target_code=d->>'profile' AND origin.operation_code='EJECUCION_PERFIL_LF' AND origin.status='COMPLETED'
   JOIN public.lf_operation_execution_steps os ON os.execution_id=origin.execution_id
     AND os.step_order=50 AND os.status='STEP_PASS_WITH_EVIDENCE'
   WHERE d->>'output_sha256' ~ '^[0-9a-f]{64}$'
     AND os.evidence_payload->>'raw_output_sha256'=d->>'output_sha256'
     AND a.capsule#>>'{business_context,business}'=a.manifest#>>'{router_profile_handoff,business}'
     AND origin.manifest#>>'{router_profile_handoff,business}'=a.capsule#>>'{business_context,business}'
     AND d->>'kind'=a.manifest#>>'{router_profile_handoff,scope,target_type}'
 ), authorized AS (SELECT id FROM named UNION SELECT id FROM qualified_deliverables),
 reviewed AS (
   SELECT 'supabase://public.lf_operation_execution_steps/'||r.execution_id||'#'||s.step_order AS ref,
   jsonb_build_object('schema','LF_REVIEWED_EXECUTION_STEP_V1','execution_id',r.execution_id,'profile_code',r.target_code,
    'operation_code',r.operation_code,'execution_status',r.status,'step_order',s.step_order,'step_status',s.status,
    'candidate_sha256',CASE s.step_order
      WHEN 45 THEN substr(s.evidence_payload->>'context_receipt_digest',length('sha256:')+1)
      WHEN 70 THEN s.evidence_payload#>>'{semantic_judge_result,candidate_sha256}'
      ELSE s.evidence_payload->>'raw_output_sha256' END)
   ||CASE s.step_order
     WHEN 45 THEN jsonb_build_object('context_receipt_ref',s.evidence_payload->'context_receipt_ref')
     WHEN 50 THEN jsonb_build_object('profile_status',s.evidence_payload#>'{profile_output,status}')
     WHEN 60 THEN jsonb_build_object('output_contract_result',s.evidence_payload->'output_contract_result')
     ELSE jsonb_build_object('verdict',s.evidence_payload#>'{semantic_judge_result,verdict}',
       'review_mode',s.evidence_payload#>'{semantic_judge_result,review_mode}',
       'blocking_codes',s.evidence_payload->'blocking_codes') END AS material
   FROM public.lf_operation_execution r JOIN public.lf_operation_execution_steps s USING(execution_id)
   JOIN authorized au ON au.id=r.execution_id
   WHERE r.operation_code='EJECUCION_PERFIL_LF' AND r.status='COMPLETED' AND r.execution_id<>p_execution_id
    AND s.step_order IN (45,50,60,70) AND s.status='STEP_PASS_WITH_EVIDENCE'
 ), context_sources AS (
   SELECT 'supabase://public.lf_eventos/'||a.id||'#context_receipt' AS ref,
     jsonb_build_object('schema','LF_ADMITTED_PROFILE_CONTEXT_V1','consumer_execution_id',a.execution_id,
       'context_receipt',a.capsule,'jit_ekb',j.authority) AS material
   FROM admitted a LEFT JOIN jit_authority j USING(execution_id)
   UNION ALL
   SELECT 'supabase://public.lf_operation_execution/'||a.execution_id||'#manifest',
     jsonb_build_object('schema','LF_ADMITTED_PROFILE_MANIFEST_V1','consumer_execution_id',a.execution_id,
       'manifest_sha256',encode(sha256(convert_to(a.manifest::text,'UTF8')),'hex'),
       'projection','READ_ONLY_SCOPE','read_only',a.manifest->'read_only','no_write',a.manifest->'no_write',
       'business',a.manifest#>'{router_profile_handoff,business}','literal_request',a.manifest#>'{router_profile_handoff,literal_request}',
       'effect_authority',a.manifest#>'{router_profile_handoff,effect_authority}')
   FROM admitted a JOIN public.lf_operation_execution_steps st ON st.execution_id=a.execution_id AND st.step_order=40
   WHERE st.status='STEP_PASS_WITH_EVIDENCE' AND st.evidence_payload->>'server_validated'='true'
     AND st.evidence_payload#>'{scope_authority_packet,source_refs}' ? ('supabase://public.lf_operation_execution/'||a.execution_id||'#manifest')
   UNION ALL
   SELECT DISTINCT 'supabase://public.lf_error_knowledge/'||k.codigo,
     jsonb_build_object('schema','LF_ADMITTED_PROFILE_EKB_V1','consumer_execution_id',a.execution_id,
       'projection','PREVENTIVE_CONTROL','codigo',k.codigo,'estado',k.estado,'titulo',k.titulo,
       'prevencion',k.prevencion,'validacion',k.validacion)
   FROM admitted a
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(a.capsule->'ekb_controles')='array'
     THEN a.capsule->'ekb_controles' ELSE '[]'::jsonb END) ctrl
   JOIN public.lf_error_knowledge k ON k.codigo=ctrl->>'codigo'
   WHERE upper(k.estado) IN ('ACTIVO','ACTIVE','ABIERTO','OPEN')
     AND a.capsule#>>'{lazy_refs,ekb}'='supabase://public.lf_error_knowledge/{codigo}'
 )
 SELECT coalesce(jsonb_object_agg(ref,material),'{}'::jsonb)
 FROM (SELECT * FROM reviewed UNION ALL SELECT * FROM context_sources) bound
$fn$;
-- CREATE OR REPLACE conserva los permisos actuales.
COMMIT;
