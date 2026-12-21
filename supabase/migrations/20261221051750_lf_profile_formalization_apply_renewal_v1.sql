-- Profile renewal: only a FORMALIZATION Train may materialize a successor.
-- No change to the Router, historical executions, original proof or runtime flags.
DO $guard$
DECLARE tr text;
BEGIN
 SELECT e.execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_renewal_v1$'
 AND e.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(e.execution_id,'FORMALIZATION');
 IF (SELECT encode(extensions.digest(convert_to(prosrc,'UTF8'),'sha256'),'hex')
     FROM pg_proc WHERE oid='private.lf_profile_integral_admission_v1(text)'::regprocedure)
    IS DISTINCT FROM '2251bdc098824781d37fff64ff11ae023882d192dde734d2e7970eb9f472360d'
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_ADMISSION_DRIFT' USING HINT='Rebase on the current admission and repeat the checks.'; END IF;
END $guard$;

CREATE FUNCTION private.lf_profile_renewal_check_v1(p_code text, p_update text, p_tree text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog,public,private AS $check$
DECLARE
 a public.lf_activos%rowtype; e public.lf_operation_execution%rowtype;
 q public.lf_qualification_receipts%rowtype; h text; s jsonb; d text;
 missing text[]:=ARRAY[]::text[]; review_id uuid; auth_id uuid; canary_id uuid;
BEGIN
 SELECT * INTO a FROM public.lf_activos WHERE codigo_activo=p_code
   AND tipo_activo='PERFIL' AND archived_at IS NULL;
 IF NOT FOUND OR a.metadata->>'last_update_execution_id' IS DISTINCT FROM p_update
   OR a.metadata#>>'{integral_creation,qualification_id}' IS NULL
   OR coalesce(p_tree,'') !~ '^[a-f0-9]{40}$'
 THEN RETURN jsonb_build_object('status','BLOCKED','actions',jsonb_build_array('RESOLVE_CURRENT_UPDATE_AND_QUALIFIED_SOURCE')); END IF;
 h:=a.metadata->>'last_governed_merge_sha';
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_update
   AND target_code=p_code AND operation_code='ACTUALIZACION_PERFIL_LF' AND target_type='PERFIL'
   AND status='COMPLETED' AND completed_at IS NOT NULL;
 IF NOT FOUND OR coalesce(h,'') !~ '^[a-f0-9]{40}$'
 THEN RETURN jsonb_build_object('status','BLOCKED','actions',jsonb_build_array('RECOVER_COMPLETED_GOVERNED_UPDATE')); END IF;
 SELECT jsonb_object_agg(z.step_id,z.evidence_payload) INTO s
 FROM public.lf_operation_execution_steps z
 JOIN public.lf_operation_step_judge_bindings j ON j.step_id=z.step_id
  AND j.operation_code=e.operation_code AND j.status='ACTIVE_ENFORCEMENT' AND j.clean_result_value=z.status
 WHERE z.execution_id=p_update;
 IF (s ?& ARRAY['github_readback','deterministic_validation','semantic_judge','regression_after',
    'post_merge_reconcile','close','report_output']) IS NOT TRUE
 OR s#>>'{post_merge_reconcile,merge_sha}' IS DISTINCT FROM h
 OR s#>>'{post_merge_reconcile,entrypoint_sha}' IS DISTINCT FROM a.metadata->>'entrypoint_sha'
 OR s#>>'{post_merge_reconcile,manifest_sha}' IS DISTINCT FROM a.metadata->>'manifest_sha'
 OR s#>>'{deterministic_validation,proof,technical_validation}' IS DISTINCT FROM 'PASS'
 OR coalesce(s#>>'{deterministic_validation,proof,proof_sha256}','') !~ '^[0-9a-f]{64}$'
 THEN missing:=array_append(missing,'RECOVER_EXACT_UPDATE_EVIDENCE'); END IF;
 s:=jsonb_build_object('profile_code',p_code,'update_execution_id',p_update,
   'creation_execution_id',a.metadata#>>'{integral_creation,creation_execution_id}',
   'merge_sha',h,'tree_sha',p_tree,'entrypoint_sha',a.metadata->>'entrypoint_sha',
   'manifest_sha',a.metadata->>'manifest_sha','proof_sha256',s#>>'{deterministic_validation,proof,proof_sha256}');
 d:=encode(extensions.digest(convert_to(s::text,'UTF8'),'sha256'),'hex');
 SELECT * INTO q FROM public.lf_qualification_receipts
 WHERE subject_type='PERFIL' AND subject_code=p_code AND revision_sha256=d
 AND source_execution_id=p_update AND lifecycle_state_code='QUAL_QUALIFIED'
 AND qualified_at IS NOT NULL AND invalidated_at IS NULL
 AND qualification_input->'source_binding'=s;
 IF NOT FOUND THEN missing:=array_append(missing,'QUALIFY_AFFECTED_DEPENDENCIES'); END IF;
 SELECT r.receipt_id INTO review_id FROM private.lf_evidence_ledger_v1 r
 JOIN public.lf_operation_execution j ON j.execution_id=r.execution_id
 JOIN private.lf_evidence_ledger_v1 prior ON prior.receipt_id::text=r.receipt_payload->>'review_record_receipt_id'
 WHERE r.capability_code='INDEPENDENT_ASSURANCE' AND r.receipt_kind='INDEPENDENT_REVIEW_RECEIPT'
 AND r.subject_type='PERFIL' AND r.subject_ref=p_code AND r.subject_sha256=d AND r.source_head_sha=h
 AND r.verification_state='VERIFIED' AND r.verified_at IS NOT NULL AND r.receipt_payload->>'verdict'='PASS'
 AND prior.receipt_kind='REVIEW_DECISION' AND prior.verification_state='VERIFIED'
 AND prior.execution_id=r.execution_id AND prior.subject_sha256=d AND prior.source_head_sha=h
 AND prior.receipt_payload->>'verdict'='PASS' AND j.execution_id<>p_update
 AND j.operation_code='REVISION_INDEPENDIENTE_ESTRATEGIA_LF' AND j.status='COMPLETED'
 AND j.completed_at IS NOT NULL AND j.manifest->>'producer_execution_id'=p_update
 AND r.receipt_id::text=q.independent_review_ref->>'review_receipt_id';
 IF review_id IS NULL THEN missing:=array_append(missing,'OBTAIN_BOUND_INDEPENDENT_REVIEW'); END IF;
 SELECT v.receipt_id INTO canary_id FROM private.lf_evidence_ledger_v1 v
 WHERE v.receipt_payload->'renewal_binding'=s AND v.receipt_payload->>'verdict'='PASS'
 AND private.lf_profile_evidence_bound_v1(v.receipt_id,s->>'creation_execution_id',
 'CONSUMER_ADMISSION','PROFILE_ADMISSION_CANARY',p_code,d,h);
 IF canary_id IS NULL THEN missing:=array_append(missing,'VERIFY_REVISION_CANARY'); END IF;
 SELECT v.receipt_id INTO auth_id FROM private.lf_evidence_ledger_v1 v
 WHERE v.receipt_payload->'renewal_binding'=s AND v.receipt_payload->>'decision'='APPROVE'
 AND v.receipt_payload->>'qualification_id'=q.qualification_id::text
 AND v.receipt_payload->>'review_receipt_id'=review_id::text
 AND v.receipt_payload->>'canary_receipt_id'=canary_id::text
 AND private.lf_profile_evidence_bound_v1(v.receipt_id,s->>'creation_execution_id',
 'AUTHORITY_READBACK','PROFILE_FORMALIZATION_AUTHORIZATION',p_code,d,h);
 IF auth_id IS NULL THEN missing:=array_append(missing,'OBTAIN_RENEWAL_AUTHORIZATION'); END IF;
 RETURN jsonb_build_object('status',CASE WHEN cardinality(missing)=0 THEN 'READY' ELSE 'BLOCKED' END,
 'actions',missing,'source_binding',s,'revision_sha256',d,'qualification_id',q.qualification_id,
 'review_receipt_id',review_id,'canary_receipt_id',canary_id,'authority_receipt_id',auth_id);
END $check$;
REVOKE ALL ON FUNCTION private.lf_profile_renewal_check_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- The original plan, registration, descriptor, state, ACL and proof stay mandatory.
-- Only the source pointers may advance under a verified successor.
CREATE OR REPLACE FUNCTION private.lf_profile_integral_admission_v1(p_code text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE a public.lf_activos%rowtype; proof jsonb; p jsonb; v jsonb; b jsonb; tr public.lf_operation_execution%rowtype; cur jsonb; renewal jsonb; checked jsonb;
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
  renewal:=a.metadata->'integral_renewal';
  IF renewal IS NOT NULL THEN
    IF renewal->>'schema_version' IS DISTINCT FROM 'LF_PROFILE_RENEWAL_V1'
       OR NOT EXISTS (SELECT 1 FROM public.lf_operation_execution t
           WHERE t.execution_id=renewal->>'train_execution_id' AND t.operation_code='ACTUALIZACION_DB_LF'
             AND t.target_type='MIGRATION' AND t.manifest->>'producer'='lf-migration-merge-train'
             AND t.target_code ~ '^[0-9]{14}_lf_profile_formalization_apply_[a-z0-9_]+$'
             AND t.manifest->>'head_sha'=renewal->>'train_head_sha'
             AND ((t.status='COMPLETED' AND t.completed_at IS NOT NULL
               AND t.manifest#>>'{closure_evidence,parity}'='PASS'
               AND t.manifest#>>'{closure_evidence,ledger,version}'=left(t.target_code,14)
               AND t.manifest#>>'{closure_evidence,ledger,name}'=substring(t.target_code from 16)
               AND t.manifest#>>'{closure_evidence,train_run_id}'=t.manifest->>'train_run_id'
               AND t.manifest#>>'{closure_evidence,merge_sha}' ~ '^[0-9a-f]{40}$')
               OR (t.status='IN_PROGRESS' AND private.lf_profile_support_train_v1(t.execution_id,'FORMALIZATION'))))
    THEN RETURN false; END IF;
    checked:=private.lf_profile_renewal_check_v1(p_code,a.metadata->>'last_update_execution_id',
         renewal#>>'{plan,source_binding,tree_sha}');
    IF checked->>'status' IS DISTINCT FROM 'READY' OR checked IS DISTINCT FROM renewal->'plan'
    THEN RETURN false; END IF;
    b:=b||jsonb_build_object('commit_sha',checked#>>'{source_binding,merge_sha}',
       'entrypoint_blob_sha',checked#>>'{source_binding,entrypoint_sha}');
  END IF;
  RETURN (p#>>'{subject,subject_code}'=p_code AND proof->>'revision_sha256'=p#>>'{subject,revision_sha256}'
    AND a.owner_name=v#>>'{registration,owner_name}' AND a.nombre_canonico=v#>>'{registration,nombre_canonico}'
    AND a.subtipo_activo=v#>>'{registration,subtipo_activo}' AND a.version=v#>>'{registration,version}'
    AND a.metadata->>'profile_pack_id'=b->>'profile_pack_id' AND a.ruta_esperada=b->>'repo_path'
    AND a.metadata->>'entrypoint_path'=(b->>'repo_path')||'/SKILL.md'
    AND a.metadata->'runtime_enabled'='false'::jsonb AND a.metadata->'automatic_impact_enabled'='false'::jsonb
    AND a.estado_original=v#>>'{state_projection,estado_original}' AND a.nivel_control=v#>>'{state_projection,nivel_control}'
    AND a.raw_payload->'formalization_receipt'=proof AND a.raw_payload->'source_binding'=p#>'{subject,binding}'
    AND a.metadata->>'entrypoint_sha'=b->>'entrypoint_blob_sha' AND a.metadata->>'repo_path'=b->>'repo_path'
    AND a.metadata->>'canonical_profile_key'=b->>'canonical_profile_key' AND a.metadata->>'profile_slug'=b->>'profile_slug'
    AND EXISTS(SELECT 1 FROM public.lf_profile_selection_registry_v1 r JOIN public.lf_profile_selector_policy_v1 sp USING(profile_code)
      WHERE r.profile_code=p_code AND r.descriptor_status='CURRENT' AND r.descriptor=v->'descriptor'
        AND r.source_kind='GITHUB_SKILL' AND r.source_revision=b->>'entrypoint_blob_sha'
        AND r.canonical_profile_key=b->>'canonical_profile_key' AND r.profile_slug=b->>'profile_slug'
        AND r.source_ref='github://'||(b->>'repo')||'@'||(b->>'commit_sha')||'/'||(b->>'repo_path')||'/SKILL.md'
        AND to_jsonb(ARRAY(SELECT unnest(sp.channels) ORDER BY 1))=p->'channels' AND sp.entry_policy=v->>'entry_policy')) IS TRUE;
END $function$;

CREATE FUNCTION private.lf_profile_renewal_issue_v1(p_code text,p_update text,p_tree text,p_train text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,public,private AS $issue$
DECLARE a public.lf_activos%rowtype; plan jsonb; receipt jsonb; head text; expected_ref text;
 sel public.lf_profile_selection_registry_v1%rowtype;
BEGIN
 IF private.lf_profile_support_train_v1(p_train,'FORMALIZATION') IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_TRAIN_REQUIRED' USING HINT='Use an authorized FORMALIZATION migration through Merge Train.'; END IF;
 SELECT * INTO STRICT a FROM public.lf_activos WHERE codigo_activo=p_code
   AND tipo_activo='PERFIL' AND archived_at IS NULL FOR UPDATE;
 plan:=private.lf_profile_renewal_check_v1(p_code,p_update,p_tree);
 IF plan->>'status' IS DISTINCT FROM 'READY' THEN RETURN plan; END IF;
 IF a.metadata#>'{integral_renewal,plan}'=plan AND private.lf_profile_integral_admission_v1(p_code)
 THEN RETURN jsonb_build_object('status','ALREADY_VERIFIED','receipt',a.metadata->'integral_renewal'); END IF;
 SELECT * INTO STRICT sel FROM public.lf_profile_selection_registry_v1
   WHERE profile_code=p_code FOR UPDATE;
 expected_ref:='github://'||(a.raw_payload#>>'{source_binding,repo}')||'@'||
     (plan#>>'{source_binding,merge_sha}')||'/'||(a.metadata->>'repo_path')||'/SKILL.md';
 IF sel.source_kind IS DISTINCT FROM 'GITHUB_SKILL' OR sel.descriptor_status IS DISTINCT FROM 'CURRENT'
    OR sel.source_revision IS DISTINCT FROM a.metadata->>'entrypoint_sha'
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_SELECTOR_DRIFT' USING HINT='Verify the current descriptor and entrypoint before renewal.'; END IF;
 IF sel.source_ref IS DISTINCT FROM expected_ref THEN
   PERFORM public.lf_profile_selector_descriptor_sync_v1(p_code,sel.descriptor,
     'GITHUB_SKILL',expected_ref,sel.source_revision,p_train);
 END IF;
 SELECT manifest->>'head_sha' INTO STRICT head FROM public.lf_operation_execution WHERE execution_id=p_train;
 receipt:=jsonb_build_object('schema_version','LF_PROFILE_RENEWAL_V1','train_execution_id',p_train,
     'train_head_sha',head,'plan',plan);
 UPDATE public.lf_activos SET metadata=jsonb_set(metadata,'{integral_renewal}',receipt),
     updated_by_execution_id=p_train WHERE codigo_activo=p_code AND tipo_activo='PERFIL'
     AND archived_at IS NULL AND metadata->>'last_update_execution_id'=p_update;
 IF NOT FOUND OR private.lf_profile_integral_admission_v1(p_code) IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_READBACK_FAILED' USING HINT='Reconcile the current selector, authority and source under the existing governed operations.'; END IF;
 RETURN jsonb_build_object('status','ISSUED_TRAIN_CLOSE_PENDING','receipt',receipt);
END $issue$;
REVOKE ALL ON FUNCTION private.lf_profile_renewal_issue_v1(text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;

-- Installation readback only. No profile is promoted by this migration.
DO $verify$
DECLARE r jsonb;
BEGIN
 IF has_function_privilege('service_role','private.lf_profile_renewal_issue_v1(text,text,text,text)','EXECUTE')
 OR has_function_privilege('anon','private.lf_profile_renewal_issue_v1(text,text,text,text)','EXECUTE')
 OR has_function_privilege('authenticated','private.lf_profile_renewal_issue_v1(text,text,text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'PROFILE_RENEWAL_PRIVILEGE_DRIFT' USING HINT='Restore the owner-only Train writer.'; END IF;
 r:=private.lf_profile_renewal_check_v1(NULL,NULL,NULL);
 IF r->>'status' IS DISTINCT FROM 'BLOCKED' THEN
   RAISE EXCEPTION 'PROFILE_RENEWAL_NEGATIVE_CHECK_FAILED' USING HINT='Require a current profile and bound update.'; END IF;
END $verify$;
