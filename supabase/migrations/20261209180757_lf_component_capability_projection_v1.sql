-- LF managed candidate. Apply only through the authorized migration path.
-- Base: ceac3e9be3a1c1ede0ca73c52bbb3e468327f48d, migration 20261209162032.
-- Existing public RPC, transport auth, grants and persistence are untouched.
BEGIN;
DO $preimage$
BEGIN
  IF md5(pg_get_functiondef(to_regprocedure('private.lf_component_readback_projection_v1(jsonb)')))
       IS DISTINCT FROM '87bc8aefb0dd3fc1a9394d5890305cca' THEN
    RAISE EXCEPTION 'LF_COMPONENT_PROJECTION_PREIMAGE_MISMATCH';
  END IF;
END;
$preimage$;

CREATE OR REPLACE FUNCTION private.lf_component_manifest_dependency_refs_v1(p_dependencies jsonb)
RETURNS TABLE(
  category text, capability_code text, declared_version text,
  declared_manifest_sha256 text, reference_code text, reason text
)
LANGUAGE sql IMMUTABLE STRICT SECURITY INVOKER SET search_path = pg_catalog
AS $dependencies$
  WITH groups AS (
    SELECT d.key AS category, d.value
    FROM jsonb_each(CASE WHEN jsonb_typeof(p_dependencies)='object' THEN p_dependencies END) d
    UNION ALL
    SELECT 'dependencies', p_dependencies WHERE jsonb_typeof(p_dependencies)='array'
  ), entries AS (
    SELECT g.category, e.value
    FROM groups g
    CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(g.value)='array'
      THEN g.value ELSE jsonb_build_array(g.value) END) e
    WHERE e.value <> '{}'::jsonb OR g.category IN ('capabilities','composes_with')
  ), classified AS (
    SELECT e.*, CASE
      WHEN jsonb_typeof(e.value)='object' AND e.value ? 'capability_code'
        THEN e.value->>'capability_code'
      WHEN jsonb_typeof(e.value)='string' AND (
        e.category IN ('capabilities','composes_with')
        OR e.value#>>'{}' ~ '^[A-Z][A-Z0-9_-]{1,99}@[0-9]+\.[0-9]+\.[0-9]+$')
        THEN split_part(e.value#>>'{}','@',1)
    END AS code, CASE
      WHEN jsonb_typeof(e.value)='object' THEN e.value->>'version'
      WHEN jsonb_typeof(e.value)='string' THEN nullif(split_part(e.value#>>'{}','@',2),'')
    END AS version,
    CASE WHEN jsonb_typeof(e.value)='object' THEN e.value->>'manifest_sha256' END AS digest
    FROM entries e
  ), validated AS (
    SELECT c.*, CASE
      WHEN c.category !~ '^[A-Za-z0-9_][A-Za-z0-9_.-]{0,99}$' THEN 'MANIFEST_DEPENDENCY_SHAPE_INVALID'
      WHEN c.code IS NOT NULL AND (c.code !~ '^[A-Z][A-Z0-9_-]{1,99}$'
        OR c.version IS NOT NULL AND c.version !~ '^[0-9]+\.[0-9]+\.[0-9]+$'
        OR c.digest IS NOT NULL AND c.digest !~ '^[0-9a-f]{64}$'
        OR jsonb_typeof(c.value)='object' AND (
          jsonb_typeof(c.value->'capability_code') IS DISTINCT FROM 'string'
          OR c.value ? 'version' AND jsonb_typeof(c.value->'version') IS DISTINCT FROM 'string'
          OR c.value ? 'manifest_sha256' AND jsonb_typeof(c.value->'manifest_sha256') IS DISTINCT FROM 'string')
        OR jsonb_typeof(c.value)='string' AND c.value#>>'{}' IS DISTINCT FROM c.code
          AND c.value#>>'{}' IS DISTINCT FROM c.code||'@'||c.version)
        THEN 'MANIFEST_DEPENDENCY_SHAPE_INVALID'
      WHEN c.code IS NULL AND (
        c.category IN ('capabilities','composes_with') OR jsonb_typeof(c.value) NOT IN ('string','boolean','number')
        OR char_length(c.value#>>'{}') NOT BETWEEN 1 AND 200 OR c.value#>>'{}' ~ '[[:cntrl:]]')
        THEN 'MANIFEST_DEPENDENCY_SHAPE_INVALID'
    END AS invalid_reason
    FROM classified c
  )
  SELECT DISTINCT
    CASE WHEN v.category ~ '^[A-Za-z0-9_][A-Za-z0-9_.-]{0,99}$' THEN v.category ELSE 'dependencies' END,
    CASE WHEN v.invalid_reason IS NULL THEN v.code END,
    CASE WHEN v.invalid_reason IS NULL AND v.code IS NOT NULL THEN v.version END,
    CASE WHEN v.invalid_reason IS NULL AND v.code IS NOT NULL THEN v.digest END,
    CASE WHEN v.invalid_reason IS NULL AND v.code IS NULL THEN v.value#>>'{}' END,
    v.invalid_reason
  FROM validated v;
$dependencies$;

REVOKE ALL ON FUNCTION private.lf_component_manifest_dependency_refs_v1(jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

  CREATE OR REPLACE FUNCTION private.lf_component_readback_projection_v1(p_query jsonb)
  RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER
  SET search_path = pg_catalog, public, private AS $projection$
  -- Local read adapter. Run inside the existing authorization boundary with one
-- validated JSON argument. No grants, DDL, runtime calls that write, or stores.
WITH request AS MATERIALIZED (
  SELECT $1::jsonb AS body, $1::jsonb->>'mode' AS mode, $1::jsonb->>'execution_id' AS execution_id
), keys AS MATERIALIZED (
  SELECT k.*, split_part(k.code, '/', 1) AS scope, split_part(k.code, '/', 2) AS local_code
  FROM request, jsonb_to_recordset(body->'keys') AS k(type text, code text, detail boolean)
), execution AS MATERIALIZED (
  SELECT e.execution_id, e.operation_code, e.status, e.checkpoint_seq,
         r.body->'include' ? 'CHECKPOINT' AS with_checkpoint
  FROM request r JOIN public.lf_operation_execution e USING (execution_id)
  WHERE r.mode = 'PINNED' OR r.body->'include' ? 'CHECKPOINT'
), creator AS MATERIALIZED (
  SELECT p.execution_id IS NOT NULL AS recorded,
    CASE WHEN p.execution_id IS NOT NULL THEN public.lf_creator_pinned_context_v1(e.execution_id) END AS context
  FROM execution e CROSS JOIN request r
  LEFT JOIN public.lf_creator_execution_revision_pin_v1 p ON p.execution_id=e.execution_id
  WHERE r.mode='PINNED' AND e.operation_code='CREACION_PERFIL_LF'
    AND (r.body->'include' ? 'PINNED_REVISION' OR EXISTS (
      SELECT FROM keys k WHERE k.scope=e.operation_code AND k.type IN ('EVALUATOR','OPERATION')
    ))
), facts AS MATERIALIZED (
  SELECT k.*, r.mode, r.execution_id, r.body->'include' AS include,
    CASE k.type
      WHEN 'EVALUATOR' THEN j.status
      WHEN 'OPERATION' THEN op.lifecycle_state_code
      WHEN 'SKILL' THEN sk.status
      WHEN 'PROFILE' THEN coalesce(p.descriptor_status, asset.estado_operativo)
      WHEN 'CAPABILITY' THEN cap.status
    END AS catalog_status,
    CASE k.type
      WHEN 'EVALUATOR' THEN j.judge_code IS NOT NULL OR old_judge.found
      WHEN 'OPERATION' THEN op.operation_code IS NOT NULL
      WHEN 'SKILL' THEN sk.skill_code IS NOT NULL
      WHEN 'PROFILE' THEN p.profile_code IS NOT NULL OR asset.found
      WHEN 'CAPABILITY' THEN cap.capability_code IS NOT NULL
    END IS TRUE AS known,
    CASE k.type
      WHEN 'EVALUATOR' THEN CASE WHEN j.judge_code IS NOT NULL THEN 'lf_operation_judges' ELSE 'lf_creator_revision_history_v1' END
      WHEN 'OPERATION' THEN 'lf_operation_registry'
      WHEN 'SKILL' THEN 'lf_skill_catalog_v1'
      WHEN 'PROFILE' THEN CASE WHEN p.profile_code IS NOT NULL THEN 'lf_profile_selection_registry_v1' ELSE 'lf_activos' END
      WHEN 'CAPABILITY' THEN 'lf_capability_registry'
    END AS identity_source,
    p.canonical_profile_key, sk.required_operation, sk.effect, sd.descriptor_status,
    CASE k.type WHEN 'SKILL' THEN sd.source_ref WHEN 'PROFILE' THEN p.source_ref END AS descriptor_ref,
    CASE k.type WHEN 'SKILL' THEN sd.source_revision WHEN 'PROFILE' THEN p.source_revision END AS descriptor_revision,
    cv.version AS cap_version, cv.manifest_sha256, (cap_selection.version IS NOT NULL) AS cap_attested,
    cv.manifest->'dependencies' AS manifest_dependencies,
    cv.source_ref AS cap_source_ref, cv.docs_ref AS cap_docs_ref, cv.validator_ref AS cap_validator_ref,
    op_rev.sha AS operation_revision, pinned.context AS creator_context,
    act.activation_id, act.qualification_id, q.invalidated_at,
    act.current_or_pinned IS TRUE AS activation_valid, act.qualified IS TRUE AS evaluator_qualified,
    ev.revision_sha256 AS evaluator_revision, ev.contract_sha256 AS evaluator_contract, ev.contract AS evaluator_material,
    old_judge.found IS TRUE AS frozen_evaluator,
    CASE WHEN r.mode='PINNED' THEN old_judge.judge_sha
      WHEN j.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') AND act.activation_id IS NULL THEN j.judge_sha
      END AS legacy_judge_sha,
    op_q.qualification_id AS operation_qualification_id
  FROM keys k CROSS JOIN request r
  LEFT JOIN public.lf_operation_judges j ON k.type='EVALUATOR' AND j.operation_code=k.scope AND j.judge_code=k.local_code
  LEFT JOIN public.lf_operation_registry op ON k.type='OPERATION' AND op.operation_code=k.code
  LEFT JOIN public.lf_skill_catalog_v1 sk ON k.type='SKILL' AND sk.skill_code=k.code
  LEFT JOIN public.lf_skill_selection_registry_v1 sd ON sd.skill_code=sk.skill_code
  LEFT JOIN public.lf_profile_selection_registry_v1 p ON k.type='PROFILE' AND p.profile_code=k.code
  LEFT JOIN LATERAL (
    SELECT true AS found, a.estado_operativo
    FROM public.lf_activos a
    WHERE k.type='PROFILE' AND p.profile_code IS NULL AND a.codigo_activo=k.code AND a.tipo_activo='PERFIL'
    ORDER BY (a.archived_at IS NULL) DESC, a.id LIMIT 1
  ) asset ON true
  LEFT JOIN public.lf_capability_registry cap ON k.type='CAPABILITY' AND cap.capability_code=k.code
  LEFT JOIN LATERAL (
    SELECT c.version, c.manifest_sha256 FROM public.lf_capability_current c
    WHERE r.mode='CURRENT' AND cap.status='ACTIVE' AND c.capability_code=cap.capability_code
    UNION ALL
    SELECT b.bound_version, b.bound_manifest_sha256 FROM public.lf_capability_binding b
    JOIN execution e USING (execution_id)
    WHERE r.mode='PINNED' AND b.capability_code=cap.capability_code
      AND b.binding_state IN ('BOUND','PINNED')
  ) cap_selection ON true
  LEFT JOIN public.lf_capability_version_registry cv ON cv.capability_code=cap.capability_code
    AND cv.version=cap_selection.version AND cv.manifest_sha256=cap_selection.manifest_sha256
    AND cv.release_state IN ('RELEASED','LEGACY_IMPORTED')
  LEFT JOIN creator pinned ON k.type IN ('OPERATION','EVALUATOR')
    AND pinned.context#>>'{revision_payload,registry,operation_code}'=k.scope
  LEFT JOIN LATERAL (
    SELECT true AS found,nullif(judge->>'judge_sha','') AS judge_sha
    FROM jsonb_array_elements(coalesce(pinned.context->'effective_judges',pinned.context#>'{revision_payload,judges}')) judge
    WHERE k.type='EVALUATOR' AND judge->>'judge_code'=k.local_code LIMIT 1
  ) old_judge ON true
  LEFT JOIN LATERAL (
    SELECT a.activation_id, a.revision_sha256, a.qualification_id,
      CASE r.mode
        WHEN 'CURRENT' THEN private.lf_component_activation_current_v1(a.activation_id)
        ELSE private.lf_component_pin_valid_v1(a.activation_id)
      END AS current_or_pinned,
      CASE r.mode
        WHEN 'CURRENT' THEN private.lf_component_pin_valid_v1(a.activation_id) AND
          qr.suite_set_fingerprint=public.lf_required_test_suite_fingerprint_v1(qr.subject_type, qr.subject_code) AND
          private.lf_component_proof_v1(qr.subject_type, qr.subject_code, a.revision_sha256,
             qr.classification_fingerprint, qr.suite_run_ids)
        ELSE private.lf_component_pin_valid_v1(a.activation_id)
      END AS qualified
    FROM private.lf_component_activations_v1 a
    JOIN public.lf_qualification_receipts qr USING (qualification_id)
    WHERE k.type='EVALUATOR' AND (k.detail OR r.mode='PINNED')
      AND a.component_type=k.type AND a.component_code=k.code AND a.consumer_scope=k.scope
      AND (r.mode='CURRENT' OR a.activation_id::text=pinned.context->'evaluator_pins'->>k.code)
    ORDER BY a.activation_id DESC LIMIT 1
  ) act ON true
  LEFT JOIN public.lf_qualification_receipts q USING (qualification_id)
  LEFT JOIN private.lf_component_revisions_v1 ev ON ev.component_type=k.type AND ev.component_code=k.code
    AND ev.revision_sha256=act.revision_sha256
  LEFT JOIN LATERAL (
    SELECT CASE WHEN r.mode='CURRENT' AND op.operation_code IS NOT NULL AND k.detail
                THEN public.lf_operation_revision_sha256_v1(op.operation_code)
                WHEN r.mode='PINNED' THEN pinned.context->>'revision_sha256' END AS sha
    WHERE op.operation_code IS NOT NULL AND k.detail
  ) op_rev ON true
  LEFT JOIN LATERAL (
    SELECT qr.qualification_id FROM public.lf_qualification_receipts qr
    WHERE qr.subject_type='OPERATION' AND qr.subject_code=op.operation_code
      AND qr.revision_sha256=op_rev.sha AND qr.invalidated_at IS NULL AND qr.qualified_at IS NOT NULL
      AND qr.lifecycle_state_code=public.lf_lifecycle_action_target_state_v1('QUALIFICATION_LIFECYCLE','PASS_QUALIFICATION')
      AND CASE WHEN op.operation_code IS NOT NULL AND op_rev.sha IS NOT NULL
               THEN public.lf_qualification_current_v1('OPERATION',op.operation_code,op_rev.sha) ELSE false END
    ORDER BY qr.qualified_at DESC, qr.qualification_id DESC LIMIT 1
  ) op_q ON true
), graph_facts AS MATERIALIZED (
  SELECT f.* FROM facts f,request r
  WHERE (f.detail AND f.include ? 'DEPENDENCIES') OR EXISTS (
    SELECT FROM jsonb_array_elements(r.body->'checks') c
    WHERE c#>>'{from,type}'=f.type AND c#>>'{from,code}'=f.code
  )
), legacy_edges AS (
  SELECT f.type, f.code, 'CONSUMED_BY' AS relation, 'OPERATION_STEP' AS to_type,
         f.scope||'/'||b.step_id AS to_code,
         CASE WHEN c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') THEN 'PRESENT' ELSE 'UNDETERMINED' END AS state,
         CASE WHEN c.status NOT IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO') OR c.step_id IS NULL THEN CASE WHEN EXISTS (
           SELECT FROM public.lf_operation_step_contracts alt
           WHERE alt.operation_code=b.operation_code AND (alt.step_id=b.step_id OR alt.step_order=b.step_order)
         ) THEN 'STEP_CONTRACT_NOT_ACTIVE_OR_MISMATCHED' ELSE 'STEP_CONTRACT_MISSING' END END AS reason,
         'lf_operation_step_judge_bindings' AS source, b.step_order AS binding_step_order,
         b.judge_code AS binding_judge_code
  FROM graph_facts f JOIN public.lf_operation_step_judge_bindings b
    ON b.operation_code=f.scope AND b.judge_code=f.local_code AND b.status='ACTIVE_ENFORCEMENT'
  LEFT JOIN public.lf_operation_step_contracts c USING (operation_code, step_id, step_order)
  WHERE f.type='EVALUATOR' AND f.mode='CURRENT' AND f.known
  UNION ALL
  SELECT f.type,f.code,'CONSUMED_BY','OPERATION_STEP',f.scope||'/'||(c->>'consumer_ref'),
    'PRESENT',NULL,'lf_component_revisions_v1',NULL,NULL
  FROM graph_facts f, jsonb_array_elements(CASE WHEN jsonb_typeof(f.evaluator_material->'consumers')='array'
    THEN f.evaluator_material->'consumers' END) c
  WHERE f.type='EVALUATOR' AND f.mode='PINNED' AND f.activation_valid AND nullif(c->>'consumer_ref','') IS NOT NULL
  UNION ALL
  SELECT f.type,f.code,'CONTAINS_STEP','OPERATION_STEP',f.code||'/'||c.step_id,
    'PRESENT',NULL,'lf_operation_step_contracts',NULL,NULL
  FROM graph_facts f JOIN public.lf_operation_step_contracts c ON c.operation_code=f.code
  WHERE f.type='OPERATION' AND f.mode='CURRENT' AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
  UNION ALL
  SELECT f.type,f.code,'CONTAINS_STEP','OPERATION_STEP',f.code||'/'||b.step_id,
    'UNDETERMINED','STEP_CONTRACT_MISSING','lf_operation_step_judge_bindings',b.step_order,b.judge_code
  FROM graph_facts f JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=f.code
  WHERE f.type='OPERATION' AND f.mode='CURRENT' AND f.known
    AND b.status='ACTIVE_ENFORCEMENT' AND NOT EXISTS (
      SELECT FROM public.lf_operation_step_contracts c WHERE c.operation_code=b.operation_code
        AND (c.step_id=b.step_id OR c.step_order=b.step_order)
    )
  UNION ALL
  SELECT f.type,f.code,'CONTAINS_STEP','OPERATION_STEP',f.code||'/'||(c->>'step_id'),
    'PRESENT',NULL,'lf_creator_revision_history_v1',NULL,NULL
  FROM graph_facts f, jsonb_array_elements(f.creator_context#>'{revision_payload,steps}') c
  WHERE f.type='OPERATION' AND f.mode='PINNED' AND c->>'step_id' IS NOT NULL
  UNION ALL
  SELECT f.type,f.code,'REQUIRES_OPERATION','OPERATION', f.required_operation,
    CASE WHEN op.operation_code IS NULL THEN 'UNDETERMINED' ELSE 'PRESENT' END,
    CASE WHEN op.operation_code IS NULL THEN 'DEPENDENCY_EVIDENCE_MISSING' END, 'lf_skill_catalog_v1',NULL,NULL
  FROM graph_facts f LEFT JOIN public.lf_operation_registry op ON op.operation_code=f.required_operation
  WHERE f.type='SKILL' AND f.mode='CURRENT' AND f.required_operation IS NOT NULL
  UNION ALL
  SELECT f.type,f.code,'USES_CAPABILITY','CAPABILITY',pc.capability_code,
    CASE WHEN cap.capability_code IS NULL THEN 'UNDETERMINED' ELSE 'PRESENT' END,
    CASE WHEN cap.capability_code IS NULL THEN 'DEPENDENCY_EVIDENCE_MISSING' END,'lf_profile_capability_registry_v1',NULL,NULL
  FROM graph_facts f JOIN private.lf_profile_capability_registry_v1 pc ON pc.profile_code=f.code AND pc.status='CURRENT'
  LEFT JOIN public.lf_capability_registry cap USING (capability_code)
  WHERE f.type='PROFILE' AND f.mode='CURRENT' AND f.known
), edges AS MATERIALIZED (
  SELECT e.*, NULL::text AS manifest_category, NULL::text AS declared_version,
    NULL::text AS declared_manifest_sha256
  FROM legacy_edges e
  UNION ALL
  SELECT f.type,f.code,
    CASE WHEN d.capability_code IS NOT NULL THEN 'REQUIRES_CAPABILITY' ELSE 'DECLARES_REFERENCE' END,
    CASE WHEN d.capability_code IS NOT NULL THEN 'CAPABILITY' ELSE 'MANIFEST_REFERENCE' END,
    coalesce(d.capability_code,d.reference_code,d.category),
    CASE WHEN verification.reason IS NULL THEN 'PRESENT' ELSE 'UNDETERMINED' END,
    verification.reason, 'lf_capability_version_registry',NULL,NULL,
    d.category,d.declared_version,d.declared_manifest_sha256
  FROM graph_facts f
  CROSS JOIN LATERAL private.lf_component_manifest_dependency_refs_v1(
    CASE WHEN f.type='CAPABILITY' AND f.cap_version IS NOT NULL THEN f.manifest_dependencies END
  ) d
  CROSS JOIN LATERAL (
    SELECT coalesce(d.reason, CASE WHEN d.capability_code IS NOT NULL AND (
      NOT EXISTS (SELECT FROM public.lf_capability_registry c WHERE c.capability_code=d.capability_code)
      OR (d.declared_version IS NOT NULL OR d.declared_manifest_sha256 IS NOT NULL) AND NOT EXISTS (
        SELECT FROM public.lf_capability_version_registry v
        WHERE v.capability_code=d.capability_code
          AND (d.declared_version IS NULL OR v.version=d.declared_version)
          AND (d.declared_manifest_sha256 IS NULL OR v.manifest_sha256=d.declared_manifest_sha256)
          AND v.release_state IN ('RELEASED','LEGACY_IMPORTED')
      )) THEN 'DEPENDENCY_EVIDENCE_MISSING' END) AS reason
  ) verification
), edges_ranked AS (
  SELECT e.*, row_number() OVER (PARTITION BY type,code ORDER BY (state='UNDETERMINED') DESC,
    relation,to_code,binding_step_order,binding_judge_code,to_type,manifest_category,
    declared_version,declared_manifest_sha256) AS n
  FROM edges e
), coverage AS (
  SELECT f.type,f.code, coalesce(summary.total,0) AS total, details.items,
    CASE WHEN NOT f.known OR coalesce(summary.incomplete,false) THEN false
         WHEN f.type='CAPABILITY' THEN f.cap_version IS NOT NULL
           AND jsonb_typeof(f.manifest_dependencies) IN ('object','array')
         WHEN f.mode='PINNED' THEN CASE f.type
           WHEN 'EVALUATOR' THEN f.activation_valid AND jsonb_typeof(f.evaluator_material->'consumers')='array'
             AND NOT EXISTS (SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(f.evaluator_material->'consumers')='array'
               THEN f.evaluator_material->'consumers' END) c
                             WHERE nullif(c->>'consumer_ref','') IS NULL)
           WHEN 'OPERATION' THEN jsonb_typeof(f.creator_context#>'{revision_payload,steps}')='array'
           ELSE false END
         WHEN f.type='SKILL' THEN f.required_operation IS NOT NULL OR f.effect='READ_ONLY'
         ELSE f.type IN ('EVALUATOR','OPERATION','PROFILE') END IS TRUE AS complete
  FROM facts f
  LEFT JOIN LATERAL (
    SELECT count(*) AS total, bool_or(e.state='UNDETERMINED') AS incomplete
    FROM edges e WHERE e.type=f.type AND e.code=f.code
  ) summary ON true
  LEFT JOIN LATERAL (
    SELECT coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
      'relation',e.relation,'to',jsonb_build_object('type',e.to_type,'code',e.to_code),
      'state',e.state,'reason',e.reason,'source',e.source,
      'binding_step_order',e.binding_step_order,'binding_judge_code',e.binding_judge_code,
      'manifest_category',e.manifest_category,'declared_version',e.declared_version,
      'declared_manifest_sha256',e.declared_manifest_sha256
    )) ORDER BY e.n),'[]'::jsonb) AS items
    FROM edges_ranked e WHERE e.type=f.type AND e.code=f.code
  ) details ON f.detail AND f.include ? 'DEPENDENCIES'
), operation_contracts AS (
  SELECT f.code, c.contract_code AS code_ref, c.contract_sha AS sha, c.contract_path AS path
  FROM facts f JOIN public.lf_operation_contracts c ON c.operation_code=f.code
  WHERE f.type='OPERATION' AND f.detail AND f.mode='CURRENT' AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
  UNION ALL
  SELECT f.code, c->>'contract_code',c->>'contract_sha',c->>'contract_path'
  FROM facts f,jsonb_array_elements(f.creator_context#>'{revision_payload,contracts}') c
  WHERE f.type='OPERATION' AND f.detail AND f.mode='PINNED'
), result_components AS (
  SELECT jsonb_strip_nulls(jsonb_build_object(
    'key',jsonb_build_object('type',f.type,'code',f.code),
    'identity',CASE WHEN f.known THEN jsonb_build_object('state','PRESENT','source',f.identity_source,
      'catalog_status',f.catalog_status,'canonical_profile_key',f.canonical_profile_key)
      ELSE jsonb_build_object('state','ABSENT','reason','NOT_IN_CATALOG') END,
    'contract',CASE
      WHEN f.activation_valid THEN jsonb_build_object('state','KNOWN','kind','EXACT_SHA256',
        'sha256',f.evaluator_contract,'source','lf_component_revisions_v1')
      WHEN c.total > 0 THEN jsonb_build_object('state','KNOWN','kind','REFERENCE_SET','count',c.total,
        'source',CASE f.mode WHEN 'CURRENT' THEN 'lf_operation_contracts' ELSE 'lf_creator_revision_history_v1' END)
      ELSE jsonb_build_object('state','UNDETERMINED','reason',
        CASE WHEN f.mode='PINNED' AND f.creator_context IS NULL THEN 'PIN_NOT_ATTESTED' ELSE 'CONTRACT_EVIDENCE_MISSING' END) END,
    'revision',CASE
      WHEN f.activation_valid THEN jsonb_build_object('state','KNOWN','kind','COMPONENT_SHA256','sha256',f.evaluator_revision)
      WHEN f.operation_revision IS NOT NULL OR f.frozen_evaluator THEN jsonb_build_object('state','KNOWN',
        'kind','OPERATION_SNAPSHOT_SHA256','sha256',coalesce(f.operation_revision,f.creator_context->>'revision_sha256'))
      WHEN f.cap_version IS NOT NULL THEN jsonb_build_object('state','KNOWN','kind','CAPABILITY_VERSION',
        'version',f.cap_version,'manifest_sha256',f.manifest_sha256)
      WHEN f.mode='CURRENT' AND f.descriptor_revision IS NOT NULL AND f.known AND
           (f.descriptor_status='CURRENT' OR (f.type='PROFILE' AND f.catalog_status='CURRENT'))
        THEN jsonb_build_object('state','KNOWN','kind','SOURCE_REVISION','source_revision',f.descriptor_revision,'source_ref',f.descriptor_ref)
      ELSE jsonb_build_object('state','UNDETERMINED','reason',CASE
        WHEN f.cap_attested THEN 'CAPABILITY_MANIFEST_MISMATCH'
        WHEN f.mode='PINNED' THEN 'PIN_NOT_ATTESTED' ELSE 'REVISION_EVIDENCE_MISSING' END) END,
    'qualification',CASE
      WHEN f.evaluator_qualified OR f.operation_qualification_id IS NOT NULL THEN jsonb_build_object(
        'state','QUALIFIED','receipt_id',coalesce(f.qualification_id,f.operation_qualification_id),
        'revision_sha256',coalesce(f.evaluator_revision,f.operation_revision))
      WHEN f.invalidated_at IS NOT NULL THEN jsonb_build_object('state','REVOKED','receipt_id',f.qualification_id,
        'revision_sha256',f.evaluator_revision)
      ELSE jsonb_build_object('state','UNDETERMINED','reason','QUALIFICATION_EVIDENCE_MISSING') END,
    'activation',CASE
      WHEN f.activation_valid OR f.cap_version IS NOT NULL THEN jsonb_build_object(
        'state',CASE f.mode WHEN 'CURRENT' THEN 'ACTIVE' ELSE 'PINNED' END, 'activation_id', f.activation_id::text,
        'source',CASE WHEN f.activation_valid THEN 'lf_component_activations_v1'
                      WHEN f.mode='PINNED' THEN 'lf_capability_binding' ELSE 'lf_capability_current' END)
      WHEN f.activation_id IS NOT NULL AND f.mode='CURRENT' THEN jsonb_build_object(
        'state','INACTIVE','activation_id',f.activation_id::text,'reason','ACTIVATION_NOT_CURRENT')
      ELSE jsonb_build_object('state','UNDETERMINED','reason',
        CASE f.mode WHEN 'PINNED' THEN 'PIN_NOT_ATTESTED' ELSE 'ACTIVATION_EVIDENCE_MISSING' END) END,
    'details',CASE WHEN f.include ? 'CONTRACT' THEN
      CASE
        WHEN f.activation_valid THEN jsonb_build_object('contract',jsonb_build_object('consumer_count',
          CASE WHEN jsonb_typeof(f.evaluator_material->'consumers')='array'
            THEN jsonb_array_length(f.evaluator_material->'consumers') END))
        WHEN c.total > 0 THEN jsonb_build_object('contract',jsonb_build_object('references',c.items))
        WHEN f.cap_version IS NOT NULL THEN jsonb_build_object('version_references',jsonb_build_object(
          'source_ref',f.cap_source_ref,'docs_ref',f.cap_docs_ref,'validator_ref',f.cap_validator_ref))
        WHEN f.mode='CURRENT' AND f.descriptor_ref IS NOT NULL THEN jsonb_build_object('descriptor_ref',f.descriptor_ref)
        ELSE '{}'::jsonb END
      END,
    'dependencies',CASE WHEN f.include ? 'DEPENDENCIES' THEN jsonb_build_object(
      'coverage',CASE
        WHEN f.type='CAPABILITY' AND dc.complete AND dc.total=0 THEN 'NOT_APPLICABLE'
        WHEN dc.complete THEN 'COMPLETE'
        WHEN dc.total>0 THEN 'PARTIAL'
        ELSE 'UNDETERMINED' END,
      'reason',CASE
        WHEN f.type='CAPABILITY' AND dc.complete AND dc.total=0 THEN 'NO_DECLARED_DEPENDENCIES'
        WHEN NOT dc.complete THEN CASE
          WHEN f.type='CAPABILITY' AND f.cap_attested AND f.cap_version IS NULL THEN 'CAPABILITY_MANIFEST_MISMATCH'
          WHEN f.mode='PINNED' AND dc.total=0 AND f.cap_version IS NULL THEN 'PIN_NOT_ATTESTED'
          ELSE 'DEPENDENCY_EVIDENCE_MISSING' END END,
      'items',dc.items) END,
    'evidence',CASE WHEN f.include ? 'EVIDENCE' THEN jsonb_build_object(
      'qualification_receipt_id',coalesce(f.qualification_id,f.operation_qualification_id),
      'execution_pin_ref',CASE WHEN f.mode='PINNED' AND f.creator_context IS NOT NULL THEN f.execution_id END,
      'effective_judge',CASE WHEN f.type='EVALUATOR' THEN CASE
        WHEN f.activation_valid THEN jsonb_build_object('state','PRESENT','kind','COMPONENT_SHA256','judge_sha',f.evaluator_revision)
        WHEN nullif(f.legacy_judge_sha,'') IS NOT NULL AND f.activation_id IS NULL
          THEN jsonb_build_object('state','PRESENT','kind','LEGACY_JUDGE_SHA','judge_sha',f.legacy_judge_sha)
        ELSE jsonb_build_object('state','UNDETERMINED','reason','JUDGE_REVISION_NOT_ATTESTED') END END
    ) END
  )) AS item
  FROM facts f JOIN coverage dc USING (type,code)
  LEFT JOIN LATERAL (
    SELECT count(*) AS total, jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
      'code',oc.code_ref,'sha',oc.sha,'path',oc.path)) ORDER BY oc.n) FILTER (WHERE f.include ? 'CONTRACT') AS items
    FROM (
      SELECT oc.*, row_number() OVER (ORDER BY oc.code_ref) AS n FROM operation_contracts oc WHERE oc.code=f.code
    ) oc
  ) c ON f.type='OPERATION'
  WHERE f.detail
), exact_checks AS (
  SELECT jsonb_strip_nulls(jsonb_build_object('index',q.index,
    'state',coalesce(e.state,CASE WHEN c.complete THEN 'ABSENT' ELSE 'UNDETERMINED' END),
    'reason',CASE WHEN e.state='PRESENT' THEN NULL
      WHEN e.state IS NOT NULL THEN e.reason
      WHEN c.complete THEN 'RELATION_NOT_FOUND'
      WHEN r.mode='PINNED' AND c.total=0 THEN 'PIN_NOT_ATTESTED'
      ELSE 'DEPENDENCY_EVIDENCE_MISSING' END,
    'source',e.source,'binding_step_order',e.binding_step_order,'binding_judge_code',e.binding_judge_code)) AS item
  FROM request r CROSS JOIN jsonb_to_recordset(r.body->'checks') q(index integer,"from" jsonb,relation text,"to" jsonb)
  JOIN coverage c ON c.type=q."from"->>'type' AND c.code=q."from"->>'code'
  LEFT JOIN LATERAL (
    SELECT e.state,e.reason,e.source,e.binding_step_order,e.binding_judge_code FROM edges e
    WHERE e.type=c.type AND e.code=c.code AND e.relation=q.relation
      AND e.to_type=q."to"->>'type' AND e.to_code=q."to"->>'code'
    ORDER BY (e.state='UNDETERMINED'),e.binding_step_order,e.binding_judge_code LIMIT 1
  ) e ON true
), comparison_requests AS MATERIALIZED (
  SELECT q.n, q.item, q.item#>>'{component,type}' AS family, q.item#>>'{component,code}' AS code
  FROM request r CROSS JOIN jsonb_array_elements(r.body->'comparisons') WITH ORDINALITY q(item,n)
), requested_revisions AS MATERIALIZED (
  SELECT DISTINCT q.family,q.code,s.sha,s.source_revision
  FROM comparison_requests q CROSS JOIN LATERAL (VALUES
    (q.item->>'base_revision_sha256',q.item->>'base_source_revision'),
    (q.item->>'candidate_revision_sha256',q.item->>'candidate_source_revision')
  ) s(sha,source_revision)
), revision_material AS MATERIALIZED (
  SELECT s.*, CASE
    WHEN reg.revision_sha256 IS NOT NULL THEN 'REGISTERED_CONTRACT'
    WHEN cap.version IS NOT NULL THEN 'CAPABILITY_MANIFEST_CONTRACT'
    WHEN op.snapshot IS NOT NULL THEN 'OPERATION_INTERFACE'
    WHEN descriptor.material IS NOT NULL THEN 'SELECTION_DESCRIPTOR' END AS basis,
    CASE
      WHEN reg.revision_sha256 IS NOT NULL AND jsonb_typeof(reg.contract)='object' THEN reg.contract-'consumers'
      WHEN jsonb_typeof(cap.manifest->'contract')='object' THEN jsonb_strip_nulls(jsonb_build_object(
        'contract',cap.manifest->'contract','dependencies',cap.manifest->'dependencies','entry',cap.manifest->'entry'))
      WHEN jsonb_typeof(op.snapshot->'contracts')='array' AND jsonb_typeof(op.snapshot->'router')='array'
        THEN op.snapshot-'router'
      WHEN jsonb_typeof(descriptor.material)='object' THEN descriptor.material END AS surface,
    CASE
      WHEN reg.revision_sha256 IS NOT NULL THEN reg.contract->'consumers'
      WHEN op.snapshot IS NOT NULL THEN op_consumers.material
      ELSE '[]'::jsonb END AS consumers
  FROM requested_revisions s
  LEFT JOIN private.lf_component_revisions_v1 reg ON reg.component_type=s.family AND reg.component_code=s.code
    AND reg.revision_sha256=s.sha
  LEFT JOIN LATERAL (
    SELECT cap.version,cap.manifest FROM public.lf_capability_version_registry cap
    WHERE s.family='CAPABILITY' AND reg.revision_sha256 IS NULL AND cap.capability_code=s.code
      AND cap.manifest_sha256=s.sha AND cap.release_state IN ('RELEASED','LEGACY_IMPORTED')
    ORDER BY cap.version LIMIT 1
  ) cap ON true
  LEFT JOIN public.lf_operation_registry o ON s.family='OPERATION' AND o.operation_code=s.code
  LEFT JOIN public.lf_creator_revision_history_v1 history ON s.family='OPERATION' AND history.revision_sha256=s.sha
    AND history.revision_payload#>>'{registry,operation_code}'=s.code
  LEFT JOIN LATERAL (
    SELECT CASE WHEN history.revision_sha256 IS NOT NULL THEN history.revision_payload
      WHEN s.family='OPERATION' AND reg.revision_sha256 IS NULL AND o.operation_code IS NOT NULL AND s.sha IS NOT NULL
        AND CASE WHEN o.operation_code IS NOT NULL THEN public.lf_operation_revision_sha256_v1(o.operation_code)=s.sha ELSE false END
      THEN jsonb_build_object(
        'registry',to_jsonb(o),
        'contracts',coalesce((SELECT jsonb_agg(to_jsonb(c) ORDER BY c.contract_code) FROM public.lf_operation_contracts c
          WHERE c.operation_code=s.code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')),'[]'::jsonb),
        'steps',coalesce((SELECT jsonb_agg(to_jsonb(st) ORDER BY st.step_id) FROM public.lf_operation_step_contracts st
          WHERE st.operation_code=s.code AND st.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')),'[]'::jsonb),
        'router',coalesce((SELECT jsonb_agg(to_jsonb(rt) ORDER BY rt.asset_type,rt.action_code) FROM public.lf_router_action_registry rt
          WHERE rt.operation_code=s.code AND rt.status='ACTIVE'),'[]'::jsonb)) END AS raw
  ) raw_op ON true
  LEFT JOIN LATERAL (
    SELECT jsonb_build_object(
      'registry', jsonb_build_object('operation_code',s.code,'operation_family',raw_op.raw#>'{registry,operation_family}',
        'operation_domain',raw_op.raw#>'{registry,operation_domain}','operation_type',raw_op.raw#>'{registry,operation_type}',
        'applies_to_asset_type',raw_op.raw#>'{registry,applies_to_asset_type}'),
      'contracts',coalesce((SELECT jsonb_agg(c-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c->>'contract_code')
        FROM jsonb_array_elements(raw_op.raw->'contracts') c),'[]'::jsonb),
      'router',coalesce((SELECT jsonb_agg(rt-ARRAY['notes','created_at','updated_at','created_by_execution_id','updated_by_execution_id']
        ORDER BY rt->>'asset_type',rt->>'action_code') FROM jsonb_array_elements(raw_op.raw->'router') rt),'[]'::jsonb)
    ) AS snapshot
    WHERE jsonb_typeof(raw_op.raw->'contracts')='array' AND jsonb_typeof(raw_op.raw->'router')='array'
      AND jsonb_typeof(raw_op.raw->'steps')='array'
  ) op ON true
  LEFT JOIN LATERAL (
    SELECT coalesce(jsonb_agg(member ORDER BY member->>'consumer_ref'),'[]'::jsonb) AS material
    FROM (
      SELECT jsonb_build_object('consumer_ref',nullif(st->>'step_id',''),
        'step',st-ARRAY['execution_sql','notes','created_at','updated_at','created_by_execution_id','updated_by_execution_id']) AS member
      FROM jsonb_array_elements(CASE WHEN op.snapshot IS NOT NULL THEN raw_op.raw->'steps' END) st
      UNION ALL
      SELECT jsonb_build_object('consumer_ref','ROUTER/'||(rt->>'asset_type')||'/'||(rt->>'action_code'),'binding',rt)
      FROM jsonb_array_elements(op.snapshot->'router') rt
    ) declared
  ) op_consumers ON true
  LEFT JOIN LATERAL (
    SELECT d.descriptor AS material FROM public.lf_skill_selection_registry_v1 d
    WHERE s.family='SKILL' AND d.skill_code=s.code AND d.descriptor_status='CURRENT' AND d.source_revision=s.source_revision
    UNION ALL
    SELECT d.descriptor FROM public.lf_profile_selection_registry_v1 d
    WHERE s.family='PROFILE' AND d.profile_code=s.code AND d.descriptor_status='CURRENT' AND d.source_revision=s.source_revision
  ) descriptor ON true
), comparison_material AS (
  SELECT q.*,b.basis AS base_basis,c.basis AS candidate_basis,b.surface AS baseline,c.surface AS candidate,
    b.sha AS base_sha,b.consumers AS base_consumers,c.consumers AS candidate_consumers
  FROM comparison_requests q
  LEFT JOIN revision_material b ON b.family=q.family AND b.code=q.code
    AND b.sha IS NOT DISTINCT FROM (q.item->>'base_revision_sha256')
    AND b.source_revision IS NOT DISTINCT FROM (q.item->>'base_source_revision')
  LEFT JOIN revision_material c ON c.family=q.family AND c.code=q.code
    AND c.sha IS NOT DISTINCT FROM (q.item->>'candidate_revision_sha256')
    AND c.source_revision IS NOT DISTINCT FROM (q.item->>'candidate_source_revision')
), comparison_states AS MATERIALIZED (
  SELECT m.*,
    CASE WHEN m.base_basis=m.candidate_basis THEN m.base_basis END AS basis,
    CASE
      WHEN m.base_basis IS NULL OR m.candidate_basis IS NULL THEN 'REVISION_EVIDENCE_MISSING'
      WHEN m.base_basis<>m.candidate_basis THEN 'COMPARISON_EVIDENCE_MISMATCH'
      WHEN m.baseline IS NULL OR m.candidate IS NULL OR jsonb_typeof(m.base_consumers) IS DISTINCT FROM 'array'
        OR jsonb_typeof(m.candidate_consumers) IS DISTINCT FROM 'array' OR EXISTS (
          SELECT FROM jsonb_array_elements(
            CASE WHEN jsonb_typeof(m.base_consumers)='array' AND jsonb_typeof(m.candidate_consumers)='array'
              THEN m.base_consumers||m.candidate_consumers END) member
          WHERE jsonb_typeof(member->'consumer_ref') IS DISTINCT FROM 'string' OR nullif(member->>'consumer_ref','') IS NULL
        ) THEN 'CONTRACT_EVIDENCE_MISSING'
    END AS missing_reason
  FROM comparison_material m
), comparison_deltas AS MATERIALIZED (
  SELECT m.*, dep.changed, dep.refs
  FROM comparison_states m
  LEFT JOIN LATERAL (
    WITH members AS (
      SELECT c AS material,true AS historical FROM jsonb_array_elements(
        CASE WHEN m.missing_reason IS NULL THEN m.base_consumers END) c
      UNION ALL
      SELECT c,false FROM jsonb_array_elements(
        CASE WHEN m.missing_reason IS NULL THEN m.candidate_consumers END) c
    ), deltas AS (
      SELECT material->>'consumer_ref' AS ref,
        jsonb_agg(material ORDER BY material) FILTER (WHERE historical)
          IS DISTINCT FROM jsonb_agg(material ORDER BY material) FILTER (WHERE NOT historical) AS changed
      FROM members GROUP BY 1
    )
    SELECT m.baseline IS DISTINCT FROM m.candidate OR coalesce(bool_or(d.changed),false) AS changed,
      coalesce(jsonb_agg(to_jsonb(d.ref) ORDER BY d.ref COLLATE "C")
        FILTER (WHERE d.changed OR m.baseline IS DISTINCT FROM m.candidate),'[]'::jsonb) AS refs
    FROM deltas d
  ) dep ON true
), comparison_impact AS MATERIALIZED (
  SELECT m.*, coalesce(impact.items,'[]'::jsonb) AS affected
  FROM comparison_deltas m
  LEFT JOIN LATERAL (
    SELECT jsonb_agg(CASE WHEN m.basis='CAPABILITY_MANIFEST_CONTRACT' THEN
      jsonb_strip_nulls(jsonb_build_object('consumer_ref',a.ref,'sources',a.sources,
        'active_bindings',a.active,'historical_bindings',a.historical))
      ELSE to_jsonb(a.ref) END ORDER BY a.ref COLLATE "C") AS items
    FROM (
      SELECT e.ref, jsonb_agg(DISTINCT e.source ORDER BY e.source) AS sources,
        sum(e.active) FILTER (WHERE e.source='EXECUTION_BINDING') AS active,
        sum(e.historical) FILTER (WHERE e.source='EXECUTION_BINDING') AS historical
      FROM (
      SELECT ref, 'CONTRACT_DECLARATION' AS source, NULL::bigint AS active, NULL::bigint AS historical
        FROM jsonb_array_elements_text(m.refs) ref
      UNION ALL
      SELECT 'PROFILE/'||pc.profile_code, 'PROFILE_DECLARATION', NULL, NULL
        FROM private.lf_profile_capability_registry_v1 pc
        WHERE m.basis='CAPABILITY_MANIFEST_CONTRACT' AND pc.capability_code=m.code AND pc.status='CURRENT'
      UNION ALL
      SELECT 'CAPABILITY/'||c.capability_code, 'MANIFEST_DECLARATION', NULL, NULL
        FROM public.lf_capability_current c
        JOIN public.lf_capability_registry k ON k.capability_code=c.capability_code AND k.status='ACTIVE'
        JOIN public.lf_capability_version_registry v ON v.capability_code=c.capability_code
          AND v.version=c.version AND v.manifest_sha256=c.manifest_sha256
        CROSS JOIN LATERAL private.lf_component_manifest_dependency_refs_v1(
          CASE WHEN m.basis='CAPABILITY_MANIFEST_CONTRACT' THEN v.manifest->'dependencies' END
        ) d
        WHERE m.basis='CAPABILITY_MANIFEST_CONTRACT' AND v.release_state IN ('RELEASED','LEGACY_IMPORTED')
          AND d.capability_code=m.code AND c.capability_code<>m.code
          AND (d.declared_version IS NULL OR EXISTS (
            SELECT FROM public.lf_capability_version_registry base WHERE base.capability_code=m.code
              AND base.manifest_sha256=m.base_sha AND base.version=d.declared_version
          ))
          AND (d.declared_manifest_sha256 IS NULL OR d.declared_manifest_sha256=m.base_sha)
      UNION ALL
      SELECT coalesce('PROFILE/'||p.profile_code,'OPERATION/'||op.operation_code),
        'EXECUTION_BINDING', count(*) FILTER (WHERE e.status='IN_PROGRESS'),
        count(*) FILTER (WHERE e.status IS DISTINCT FROM 'IN_PROGRESS')
        FROM public.lf_capability_binding b
        JOIN public.lf_capability_version_registry v ON v.capability_code=b.capability_code
          AND v.version=b.bound_version AND v.manifest_sha256=b.bound_manifest_sha256
        JOIN public.lf_operation_execution e USING (execution_id)
        LEFT JOIN public.lf_profile_selection_registry_v1 p ON e.target_type IN ('PERFIL','PROFILE')
          AND p.profile_code=e.target_code
        LEFT JOIN public.lf_operation_registry op ON op.operation_code=e.operation_code
        WHERE m.basis='CAPABILITY_MANIFEST_CONTRACT' AND b.capability_code=m.code
          AND b.bound_manifest_sha256=m.base_sha AND b.binding_state IN ('BOUND','PINNED')
          AND (p.profile_code IS NOT NULL OR op.operation_code IS NOT NULL)
        GROUP BY 1
      UNION ALL
      SELECT 'SKILL/'||s.skill_code, 'CONTRACT_DECLARATION', NULL, NULL FROM public.lf_skill_catalog_v1 s
        WHERE m.basis='OPERATION_INTERFACE' AND s.required_operation=m.code AND s.status='READY'
      ) e GROUP BY e.ref
    ) a
  ) impact ON m.missing_reason IS NULL AND m.changed
), comparison_results AS (
  SELECT m.n,m.item || jsonb_strip_nulls(jsonb_build_object(
    'basis',m.basis,
    'state',CASE WHEN m.missing_reason IS NOT NULL THEN 'UNDETERMINED'
      WHEN m.changed THEN 'INCOMPATIBLE' ELSE 'COMPATIBLE' END,
    'reason',coalesce(m.missing_reason,CASE WHEN m.changed THEN 'EXACT_CONTRACT_CHANGED' END),
    'coverage', CASE WHEN m.missing_reason IS NOT NULL THEN 'UNDETERMINED'
      WHEN m.basis='REGISTERED_CONTRACT' THEN 'COMPLETE' ELSE 'PARTIAL' END,
    'affected_consumers',m.affected)) AS item
  FROM comparison_impact m
), checkpoint AS (
  SELECT jsonb_strip_nulls(jsonb_build_object(
    'state','KNOWN','ledger_ref',e.execution_id,'execution_status',e.status,'seq',e.checkpoint_seq::text,
    'payload_ref',CASE WHEN e.checkpoint_seq>0 THEN jsonb_build_object('execution_id',e.execution_id,'seq',e.checkpoint_seq::text) END,
    'last_observed_step',s.item,'effects',effects.items
  )) AS item
  FROM execution e
  LEFT JOIN LATERAL (
    SELECT jsonb_build_object('step_id',s.step_id,'step_order',s.step_order,'status',s.status,
      'evidence_ref',s.evidence_ref) AS item
    FROM public.lf_operation_execution_steps s WHERE s.execution_id=e.execution_id
    ORDER BY s.observed_at DESC NULLS LAST,s.step_order DESC,s.step_id LIMIT 1
  ) s ON true
  LEFT JOIN LATERAL (
    SELECT coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
      'scope',g.effect_scope,'state',g.state,'dispatch_key',g.dispatch_key,'request_sha256',g.effect_request_sha256,
      'receipt_ref',CASE WHEN g.state='SUCCEEDED' AND g.has_receipt
        THEN jsonb_build_object('execution_id',g.execution_id,'scope',g.effect_scope,'request_sha256',g.effect_request_sha256) END))
      ORDER BY g.n),'[]'::jsonb) AS items
    FROM (
      SELECT g.execution_id,g.effect_scope,g.state,g.dispatch_key,g.effect_request_sha256,
        g.receipt IS NOT NULL AND g.receipt<>'null'::jsonb AS has_receipt,
        row_number() OVER (ORDER BY (g.state='RESERVED') DESC,g.effect_scope,g.effect_request_sha256) AS n
      FROM public.lf_operation_effect_guard g WHERE g.execution_id=e.execution_id
    ) g
  ) effects ON true
  WHERE e.with_checkpoint
), page_collections AS (
  -- A cursor covers the projected list. Effects also bind to the ledger's
  -- checkpoint sequence so recovery cannot mix pages across checkpoints.
  SELECT 'DEPENDENCIES' AS section,c.item->'key' AS selector,c.item#>'{dependencies,items}' AS items,
    c.item#>'{dependencies,coverage}' AS anchor
  FROM result_components c WHERE c.item ? 'dependencies'
  UNION ALL
  SELECT 'CONTRACT_REFERENCES',c.item->'key',c.item#>'{details,contract,references}',NULL
  FROM result_components c WHERE c.item#>'{details,contract,references}' IS NOT NULL
  UNION ALL
  SELECT 'AFFECTED_CONSUMERS',to_jsonb(m.n-1),m.item->'affected_consumers',
    jsonb_build_array(m.item->'basis',m.item->'state',m.item->'coverage') FROM comparison_results m
  UNION ALL
  SELECT 'EFFECTS','null'::jsonb,c.item->'effects',c.item->'seq' FROM checkpoint c
), page_offsets AS (
  SELECT o.section,coalesce(o.selector,'null'::jsonb) AS selector,o."offset",o.snapshot
  FROM request r CROSS JOIN jsonb_to_recordset(r.body#>'{page,after}')
    o(section text,selector jsonb,"offset" bigint,snapshot text)
), page_keys AS (
  SELECT section,selector FROM page_collections
  UNION
  SELECT section,selector FROM page_offsets
), page_material AS (
  SELECT k.*,coalesce(c.items,'[]'::jsonb) AS items,coalesce(o."offset",0) AS start_pos,
    (r.body#>>'{page,size}')::bigint AS page_size,o.snapshot AS attested_snapshot,
    CASE WHEN o.snapshot IS NOT NULL OR jsonb_array_length(c.items)>(r.body#>>'{page,size}')::integer
      THEN encode(sha256(convert_to(jsonb_build_array(c.anchor,coalesce(c.items,'[]'::jsonb))::text,'UTF8')),'hex') END AS snapshot
  FROM page_keys k CROSS JOIN request r
  LEFT JOIN page_collections c USING (section,selector)
  LEFT JOIN page_offsets o USING (section,selector)
), page_window AS (
  SELECT m.*,m.attested_snapshot IS NOT NULL AND m.attested_snapshot IS DISTINCT FROM m.snapshot AS stale
  FROM page_material m
), pages AS MATERIALIZED (
  SELECT p.section,p.selector,coalesce(i.items,'[]'::jsonb) AS items,
    coalesce(NOT p.stale AND jsonb_array_length(p.items)>p.start_pos+p.page_size,false) AS more,
    jsonb_strip_nulls(jsonb_build_object(
      'page_state',CASE WHEN p.stale THEN 'STALE' END,
      '__page',CASE WHEN NOT p.stale AND jsonb_array_length(p.items)>p.start_pos+p.page_size THEN
        jsonb_build_object('next_offset',p.start_pos+p.page_size,'snapshot',p.snapshot) END
    )) AS meta
  FROM page_window p
  LEFT JOIN LATERAL (
    SELECT jsonb_agg(e.item ORDER BY e.n) AS items
    FROM jsonb_array_elements(CASE WHEN NOT p.stale THEN p.items END) WITH ORDINALITY e(item,n)
    WHERE e.n>p.start_pos AND e.n<=p.start_pos+p.page_size
  ) i ON true
), final_components AS (
  SELECT c.item
    || CASE WHEN dep.section IS NOT NULL THEN jsonb_build_object('dependencies',c.item->'dependencies'
      || jsonb_build_object('items',dep.items,'truncated',dep.more) || dep.meta) ELSE '{}'::jsonb END
    || CASE WHEN cr.section IS NOT NULL THEN jsonb_build_object('details',coalesce(c.item->'details','{}'::jsonb)
      || jsonb_build_object('contract',jsonb_build_object('references',cr.items,'truncated',cr.more)||cr.meta)) ELSE '{}'::jsonb END AS item
  FROM result_components c
  LEFT JOIN pages dep ON dep.section='DEPENDENCIES' AND dep.selector=c.item->'key'
  LEFT JOIN pages cr ON cr.section='CONTRACT_REFERENCES' AND cr.selector=c.item->'key'
), final_comparisons AS (
  SELECT m.n,m.item || jsonb_build_object('affected_consumers',
    CASE WHEN m.item->>'basis'='CAPABILITY_MANIFEST_CONTRACT' THEN coalesce((
      SELECT jsonb_agg(e.item->'consumer_ref' ORDER BY e.n)
      FROM jsonb_array_elements(p.items) WITH ORDINALITY e(item,n)
    ),'[]'::jsonb) ELSE p.items END,'truncated',p.more) || p.meta
    || CASE WHEN m.item->>'basis'='CAPABILITY_MANIFEST_CONTRACT' AND r.body->'include' ? 'EVIDENCE'
      THEN jsonb_build_object('consumer_evidence',p.items) ELSE '{}'::jsonb END AS item
  FROM comparison_results m JOIN pages p ON p.section='AFFECTED_CONSUMERS' AND p.selector=to_jsonb(m.n-1)
  CROSS JOIN request r
), final_checkpoint AS (
  SELECT c.item || jsonb_build_object('effects',p.items,'effects_truncated',p.more) || p.meta AS item
  FROM checkpoint c JOIN pages p ON p.section='EFFECTS' AND p.selector='null'::jsonb
), pinned_revision AS (
  SELECT CASE
    WHEN c.context->>'revision_sha256' IS NOT NULL THEN jsonb_build_object(
      'state','PRESENT','sha256',c.context->>'revision_sha256','source','lf_creator_pinned_context_v1')
    WHEN c.recorded IS FALSE THEN jsonb_build_object('state','ABSENT','reason','PIN_NOT_RECORDED')
    WHEN e.execution_id IS NULL THEN jsonb_build_object('state','UNDETERMINED','reason','EXECUTION_NOT_ATTESTED')
    ELSE jsonb_build_object('state','UNDETERMINED','reason','PIN_NOT_ATTESTED') END AS item
  FROM request r LEFT JOIN execution e ON true LEFT JOIN creator c ON true
  WHERE r.body->'include' ? 'PINNED_REVISION'
)
SELECT jsonb_build_object(
  'components',coalesce((SELECT jsonb_agg(item) FROM final_components),'[]'::jsonb),
  'checks',coalesce((SELECT jsonb_agg(item) FROM exact_checks),'[]'::jsonb),
  'comparisons',coalesce((SELECT jsonb_agg(item ORDER BY n) FROM final_comparisons),'[]'::jsonb),
  'checkpoint',(SELECT item FROM final_checkpoint),
  'pinned_revision',(SELECT item FROM pinned_revision)
) AS result;

  $projection$;
  REVOKE ALL ON FUNCTION private.lf_component_readback_projection_v1(jsonb)
    FROM PUBLIC, anon, authenticated, service_role;

COMMIT;
