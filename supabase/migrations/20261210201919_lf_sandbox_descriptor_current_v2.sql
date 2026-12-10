-- Promote the exact qualified descriptor-only offer. No effect activation.
-- #5727 qualification Train 48637104493, receipt c763d8ae-7257-4a77-ac2a-c58d2ea0c77d.
BEGIN;
DO $promote$
DECLARE
 component constant text:='SANDBOX_CONSTRUCTION';
 revision constant text:='c6c4a478991e064830dc0a80166b42b53c59cbb7dce92115a50808c45749d426';
 previous_revision constant text:='5381e856889ff3893bad038e2bd7a46c5e8c6299555a000df4874c84868ad2ae';
 contract_digest constant text:='292394ef23f8c954d7e9662bf80790696ceacd90a9791d06276a97c36784fe7e';
 qualification constant uuid:='c763d8ae-7257-4a77-ac2a-c58d2ea0c77d';
 train text; n integer; v_manifest jsonb; result jsonb;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_sandbox_descriptor_current_v2$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_PROMOTION_TRAIN_REQUIRED'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(component,0));
 SELECT v.manifest INTO STRICT v_manifest FROM public.lf_capability_version_registry v
 JOIN public.lf_capability_registry c USING(capability_code)
 WHERE v.capability_code=component AND v.version='2.0.0' AND v.manifest_sha256=revision AND v.release_state='RELEASED' AND c.status='ACTIVE';
 IF private.lf_component_digest_v1(v_manifest) IS DISTINCT FROM revision
 OR private.lf_component_digest_v1(v_manifest->'contract') IS DISTINCT FROM contract_digest
 OR jsonb_array_length(v_manifest#>'{compatibility,provided_interfaces}') IS DISTINCT FROM 1
 OR v_manifest#>>'{compatibility,provided_interfaces,0,interface_code}' IS DISTINCT FROM 'SANDBOX_OPERATION_DESCRIPTOR_V1'
 OR v_manifest#>>'{compatibility,provided_interfaces,0,contract_sha256}' IS DISTINCT FROM 'd74b6e9ce08cd4dc44dd874f527a5c510a1b158aa788c3ba6c9790ade027f75a'
 OR v_manifest#>>'{delivery,pre_reservation,state}' IS DISTINCT FROM 'INSTALLATION_HOLD'
 OR NOT EXISTS (SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('private.lf_sandbox_construction_apply_v2(text,uuid,jsonb,jsonb,text,bigint,text)') AND strpos(prosrc,'SANDBOX_PRE_RESERVATION_AUTHORITY_NOT_CONNECTED')>0)
 OR EXISTS(SELECT 1 FROM public.lf_operation_contracts WHERE status='ACTIVE_ENFORCEMENT' AND allowed ? 'sandbox_construction')
 OR EXISTS(SELECT 1 FROM public.lf_capability_binding WHERE capability_code=component)
 THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_PROMOTION_SCOPE_DRIFT'; END IF;
 IF NOT EXISTS (SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id='EXEC-DB-TRAIN-PR5727-20261210201500-R48637104493' AND e.status='COMPLETED')
 OR NOT EXISTS (SELECT 1 FROM public.lf_qualification_receipts q WHERE q.qualification_id=qualification AND q.subject_type='CAPABILITY' AND q.subject_code=component AND q.revision_sha256=revision AND q.classification_fingerprint=contract_digest AND q.invalidated_at IS NULL AND q.qualified_at IS NOT NULL AND q.lifecycle_state_code='QUAL_QUALIFIED')
 OR public.lf_qualification_current_v1('CAPABILITY',component,revision) IS NOT TRUE
 OR public.lf_qualification_current_v1('CAPABILITY',component,previous_revision) IS NOT TRUE
 OR public.lf_required_test_suite_fingerprint_v1('CAPABILITY',component,previous_revision) IS DISTINCT FROM 'd6d05f9dbb141cd4856b703c627531cb75d3c1240738a97d69ac0ebb602d4e39'
 THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_PROMOTION_QUALIFICATION_REQUIRED'; END IF;
 -- NULL expected hash alone is not a no-current CAS in the legacy writer.
 -- Check absence under the same capability advisory lock before calling it.
 IF EXISTS (SELECT 1 FROM public.lf_capability_current WHERE capability_code=component)
 THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_PROMOTION_CURRENT_DRIFT'; END IF;
 result:=public.fn_lf_capability_promote_v1(component,'2.0.0',NULL,train,
 'QUALIFIED_DESCRIPTOR_ONLY_NO_AUTHENTICATED_EFFECT_AUTHORITY');
 IF result->'ready' IS DISTINCT FROM 'true'::jsonb OR result->>'decision' IS DISTINCT FROM 'PROMOTED_CURRENT'
 OR result->>'manifest_sha256' IS DISTINCT FROM revision
 OR NOT EXISTS (SELECT 1 FROM public.lf_capability_current c WHERE c.capability_code=component AND c.version='2.0.0' AND c.manifest_sha256=revision AND c.promoted_by_execution_id=train)
 OR EXISTS (SELECT 1 FROM public.lf_capability_binding WHERE capability_code=component)
 OR EXISTS (SELECT 1 FROM public.lf_operation_contracts WHERE status='ACTIVE_ENFORCEMENT' AND allowed ? 'sandbox_construction')
 THEN RAISE EXCEPTION 'LF_SANDBOX_DESCRIPTOR_PROMOTION_READBACK_INVALID'; END IF;
END $promote$;
COMMIT;
