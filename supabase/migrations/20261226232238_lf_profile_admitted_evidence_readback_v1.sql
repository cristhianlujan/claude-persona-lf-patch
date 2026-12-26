-- Repair only the existing governed native evidence reader (EKB HARNESS-PROFILE-BOUND-EVIDENCE-RESOLUTION-001).
-- Scope: read-only projections, no new resolver, grants, Router, profile or operational write.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_profile_admitted_evidence_readback_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'ADMITTED_EVIDENCE_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
 IF md5(pg_get_functiondef('private.lf_profile_reviewed_execution_evidence_v1(text,jsonb)'::regprocedure)) IS DISTINCT FROM '8e1467d53d9fe904b0c723b4583509c2'
 THEN RAISE EXCEPTION 'ADMITTED_EVIDENCE_PREIMAGE_DRIFT' USING HINT='Recover the current reader and requalify the candidate.'; END IF;
END $authority$;

-- Preserve the named reviewed-execution path. Add only references frozen by the owning
-- execution's verified step 45, not by RAW, caller hints or a live search for similar work.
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
    'candidate_sha256',CASE s.step_order WHEN 70 THEN s.evidence_payload#>>'{semantic_judge_result,candidate_sha256}'
      ELSE s.evidence_payload->>'raw_output_sha256' END)
   ||CASE s.step_order
     WHEN 50 THEN jsonb_build_object('profile_status',s.evidence_payload#>'{profile_output,status}')
     WHEN 60 THEN jsonb_build_object('output_contract_result',s.evidence_payload->'output_contract_result')
     ELSE jsonb_build_object('verdict',s.evidence_payload#>'{semantic_judge_result,verdict}',
       'review_mode',s.evidence_payload#>'{semantic_judge_result,review_mode}',
       'blocking_codes',s.evidence_payload->'blocking_codes') END AS material
   FROM public.lf_operation_execution r JOIN public.lf_operation_execution_steps s USING(execution_id)
   JOIN authorized au ON au.id=r.execution_id
   WHERE r.operation_code='EJECUCION_PERFIL_LF' AND r.status='COMPLETED' AND r.execution_id<>p_execution_id
    AND s.step_order IN (50,60,70) AND s.status='STEP_PASS_WITH_EVIDENCE'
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
-- CREATE OR REPLACE preserves the existing owner-only ACL. No additional grants.
COMMIT;
