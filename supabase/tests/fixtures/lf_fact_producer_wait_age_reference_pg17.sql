-- Isolated candidate only. Existing private D06 resolver, same major, no grant or production migration.
CREATE OR REPLACE FUNCTION private.lf_d06_ci_wait_fact_v1(p_execution_id text,p_step_id text,p_run_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE a record; f jsonb; q0 record; m jsonb; refs jsonb;
BEGIN
 SELECT x.activation_id,x.qualification_id,x.promotion_execution_id,r.revision_sha256,r.contract_sha256,r.contract,r.implementation INTO a
 FROM private.lf_component_activations_v1 x JOIN private.lf_component_revisions_v1 r
 USING(component_type,component_code,revision_sha256)
 WHERE x.component_type='FACT_PRODUCER' AND x.component_code='ci_wait_age_seconds'
   AND x.consumer_scope='MODULO.D06'
 ORDER BY x.activation_id DESC LIMIT 1;
 IF NOT FOUND OR private.lf_component_activation_current_v1(a.activation_id) IS NOT TRUE
 OR private.lf_component_pin_valid_v1(a.activation_id) IS NOT TRUE
 OR a.contract IS DISTINCT FROM private.lf_fact_producer_contract_v1('ci_wait_age_seconds')
 OR a.revision_sha256 IS DISTINCT FROM private.lf_component_revision_digest_v1('FACT_PRODUCER','ci_wait_age_seconds',a.contract,a.implementation)
 THEN RETURN NULL; END IF;
 f:=private.lf_component_resolve_pins_v1('FACT_PRODUCER',
    jsonb_build_object('execution_id',p_execution_id,'step_id',p_step_id,'run_id',p_run_id),
    jsonb_build_object('ci_wait_age_seconds',a.activation_id));
 IF f->>'schema_version' IS DISTINCT FROM 'LF_CI_WAIT_AGE_V1' THEN RETURN NULL; END IF;
 f:=f||jsonb_build_object('resolver_ref','FACT_PRODUCER/ci_wait_age_seconds/'||a.revision_sha256,'activation_id',a.activation_id);
 -- A missing episode anchor retains the legacy unknown, never a proof.
 IF f->>'anchor_receipt_sha256' IS NULL THEN RETURN f; END IF;
 IF f->>'execution_id' IS DISTINCT FROM p_execution_id OR f->>'step_id' IS DISTINCT FROM p_step_id
 OR f->>'run_id' IS DISTINCT FROM p_run_id OR f->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 THEN RETURN NULL; END IF;
 SELECT q.*,private.lf_sha256_jsonb_v1(to_jsonb(q)) AS source_digest,
  e.manifest->'lf_component_activation_readback_v1' AS activation_readback INTO q0
 FROM public.lf_qualification_receipts q
 JOIN public.lf_operation_execution t ON t.execution_id=q.source_execution_id
 JOIN public.lf_operation_execution e ON e.execution_id=a.promotion_execution_id
 WHERE q.qualification_id=a.qualification_id AND q.subject_type='FACT_PRODUCER'
 AND q.subject_code='ci_wait_age_seconds' AND q.revision_sha256=a.revision_sha256
 AND q.classification_fingerprint=a.contract_sha256 AND q.qualification_authority='LF_COMPONENT_QUALIFICATION_V1'
 AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL AND q.qualified_at IS NOT NULL
 AND cardinality(q.suite_run_ids)=1 AND t.status='COMPLETED' AND e.status='COMPLETED'
 AND t.operation_code='ACTUALIZACION_DB_LF' AND e.operation_code='ACTUALIZACION_DB_LF'
 AND t.target_type='MIGRATION' AND e.target_type='MIGRATION'
 AND t.manifest->>'producer'='lf-migration-merge-train' AND e.manifest->>'producer'='lf-migration-merge-train'
 AND substr(t.target_code,15)='_lf_component_qualify_fact_producer_'||a.revision_sha256
 AND substr(e.target_code,15)='_lf_component_activate_fact_producer_'||a.revision_sha256;
 IF NOT FOUND THEN RETURN f; END IF;
 m:=q0.activation_readback;
 IF m->>'schema_version' IS DISTINCT FROM 'LF_P2C_ACTIVATION_READBACK_V1' OR m->>'result' IS DISTINCT FROM 'PASS'
 OR m->'activation_current' IS DISTINCT FROM 'true'::jsonb OR m->>'component_type' IS DISTINCT FROM 'FACT_PRODUCER'
 OR m->>'component_code' IS DISTINCT FROM 'ci_wait_age_seconds' OR m->>'consumer_scope' IS DISTINCT FROM 'MODULO.D06'
 OR m->>'revision_sha256' IS DISTINCT FROM a.revision_sha256 OR m->>'contract_sha256' IS DISTINCT FROM a.contract_sha256
 OR m->>'definition_sha256' IS DISTINCT FROM a.implementation->>'definition_sha256'
 OR m->>'qualification_id' IS DISTINCT FROM a.qualification_id::text
 OR m->>'qualification_train' IS DISTINCT FROM q0.source_execution_id
 OR m->>'suite_run_id' IS DISTINCT FROM q0.suite_run_ids[1]::text
 OR m->>'activation_id' IS DISTINCT FROM a.activation_id::text
 OR private.lf_component_proof_v1('FACT_PRODUCER','ci_wait_age_seconds',a.revision_sha256,a.contract_sha256,q0.suite_run_ids) IS NOT TRUE
 THEN RETURN f; END IF;
 -- Transfer by source identifiers and digest; no copied receipt or authority.
 refs:=jsonb_build_object('execution_id',p_execution_id,'step_id',p_step_id,'run_id',p_run_id,
 'anchor_receipt_sha256',f->>'anchor_receipt_sha256','resolver_ref',f->>'resolver_ref',
 'qualification_id',a.qualification_id,'qualification_train',q0.source_execution_id,
 'qualification_suite',q0.suite_run_ids[1],'qualification_source_sha256',q0.source_digest,
 'activation_id',a.activation_id,'activation_train',a.promotion_execution_id,
 'activation_source_sha256',private.lf_sha256_jsonb_v1(m));
 RETURN f||jsonb_build_object('source_refs',refs,'source_refs_sha256',private.lf_sha256_jsonb_v1(refs));
END $fn$;

