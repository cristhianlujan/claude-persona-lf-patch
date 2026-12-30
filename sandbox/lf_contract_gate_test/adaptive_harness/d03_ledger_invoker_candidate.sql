-- Sandbox candidate only. No migration, public RPC, role grant or production invocation.
-- The authenticated lifecycle must supply the authority reference from its verified identity,
-- never from user material. This internal adapter consumes only an existing verified source
-- and derives the normative Ledger write through the canonical writer and dispatch binding.
CREATE FUNCTION private.lf_harness_anchor_declared_material_candidate_v1(
 p_execution_id text,p_step_id text,p_event text,p_prepared_sha text,p_output_code text,p_authority_ref text
) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $invoke$
DECLARE prep private.lf_execution_transition_receipts_v1%ROWTYPE;
 e public.lf_operation_execution%ROWTYPE; s private.lf_evidence_ledger_v1%ROWTYPE;
 prepared0 jsonb; material0 jsonb; refs0 text[]; source_ref0 text; parts0 text[];
 actor0 text; n int; anchored0 jsonb; bound0 jsonb; ledger_ref0 text; reason0 text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id AND status='IN_PROGRESS';
 IF NOT FOUND THEN reason0:='MATERIAL_EXECUTION_NOT_ACTIVE'; END IF;
 IF reason0 IS NULL THEN
  SELECT count(*) INTO n FROM private.lf_execution_transition_receipts_v1 r
   WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id AND r.event=p_event
    AND r.receipt_sha256=p_prepared_sha AND r.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
  IF n<>1 THEN reason0:='MATERIAL_OCCURRENCE_NOT_UNIQUE';
  ELSE
   SELECT * INTO STRICT prep FROM private.lf_execution_transition_receipts_v1 r
    WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id AND r.event=p_event
     AND r.receipt_sha256=p_prepared_sha AND r.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
   IF coalesce(p_authority_ref,'') !~ '^github-oidc://[^/]+/[^/]+/actions/runs/[0-9]+$'
    OR prep.occurrence->>'authority_receipt_ref' IS DISTINCT FROM p_authority_ref
    OR prep.occurrence->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
   THEN reason0:='MATERIAL_OCCURRENCE_AUTHORITY_MISMATCH'; END IF;
  END IF;
 END IF;
 IF reason0 IS NULL THEN
  prepared0:=private.lf_harness_prepare_fact_material_candidate_v1(p_execution_id,p_step_id,p_event,p_prepared_sha,p_output_code);
  IF prepared0->>'state' IS DISTINCT FROM 'MATERIAL_PREPARED' THEN
   reason0:=coalesce(prepared0->>'reason','MATERIAL_NOT_PREPARED');
  ELSE
   material0:=prepared0->'material';
   IF material0->'occurrence' IS DISTINCT FROM prep.occurrence
    OR prepared0->>'subject_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(material0)
    OR prepared0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
    OR prepared0->'persisted' IS DISTINCT FROM 'false'::jsonb
    OR jsonb_typeof(material0->'source_receipts') IS DISTINCT FROM 'object'
   THEN reason0:='MATERIAL_SOURCE_REQUIRED';
   ELSE
    SELECT array_agg(DISTINCT value->>'ledger_ref') INTO refs0
     FROM jsonb_each(material0->'source_receipts');
    IF cardinality(refs0) IS DISTINCT FROM 1 OR refs0[1] IS NULL THEN
     reason0:='MATERIAL_SOURCE_REFERENCE_NOT_UNIQUE';
    ELSE
     source_ref0:=refs0[1];
     parts0:=regexp_match(source_ref0,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f-]{36})#([0-9a-f]{64})$');
     IF parts0 IS NULL THEN reason0:='MATERIAL_SOURCE_REFERENCE_INVALID';
     ELSE
      SELECT * INTO s FROM private.lf_evidence_ledger_v1 l
       WHERE l.receipt_id::text=parts0[1] AND l.receipt_sha256=parts0[2]
        AND l.execution_id=p_execution_id AND l.verification_state='VERIFIED'
        AND l.receipt_kind<>'NORMATIVE_FACT_MATERIAL'
        AND l.authority_ref=p_authority_ref AND l.subject_ref=prep.occurrence->>'event_id';
      IF NOT FOUND THEN reason0:='MATERIAL_SOURCE_UNVERIFIED'; END IF;
     END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 IF reason0 IS NULL THEN
  -- Reuse existing orchestrator receipt and current capability binding. The caller
  -- cannot choose an actor, resolver, provider, facts, digest, or verification flags.
  SELECT count(DISTINCT l.execution_id),min(l.execution_id) INTO n,actor0
   FROM private.lf_orchestrator_dispatch_receipts_v1 d
   JOIN public.lf_operation_execution l ON l.execution_id=d.consumer_execution_id
   JOIN public.lf_capability_binding b ON b.execution_id=l.execution_id AND b.capability_code='EVIDENCE_LEDGER'
   JOIN public.lf_capability_current c ON c.capability_code=b.capability_code
    AND c.version=b.bound_version AND c.manifest_sha256=b.bound_manifest_sha256
   WHERE d.orchestrator_execution_id=e.manifest->>'orchestrator_execution_id'
    AND d.plan_digest=e.manifest->>'plan_digest' AND d.capability_code='EVIDENCE_LEDGER'
    AND l.status='IN_PROGRESS' AND l.execution_id<>p_execution_id
    AND l.manifest->>'capability_code'='EVIDENCE_LEDGER'
    AND l.manifest->>'orchestrator_execution_id'=d.orchestrator_execution_id
    AND l.manifest->>'plan_digest'=d.plan_digest
    AND b.binding_state IN ('BOUND','PINNED');
  IF n<>1 THEN reason0:='MATERIAL_LEDGER_DISPATCH_NOT_UNIQUE'; END IF;
 END IF;
 IF reason0 IS NOT NULL THEN RETURN jsonb_build_object('state','UNDETERMINED','reason',reason0,'effect_authority',false); END IF;
 anchored0:=public.fn_lf_evidence_ledger_anchor_v1(p_execution_id,s.capability_code,p_event,'NORMATIVE_FACT_MATERIAL',
   s.subject_type,s.subject_ref,prepared0->>'subject_sha256',s.source_head_sha,p_authority_ref,
   s.resolver_id,s.provider,s.provider_ref,s.verification_method,'VERIFIED',
   s.verification_payload||jsonb_build_object('derived_from_source_receipt_sha256',s.receipt_sha256,
     'materializer_subject_sha256',prepared0->>'subject_sha256','effect_authority',false),
   jsonb_build_object('normative_fact_material',material0),actor0);
 IF anchored0->>'decision' NOT IN ('ANCHORED','IDEMPOTENT_REPLAY') THEN
  RAISE EXCEPTION 'MATERIAL_LEDGER_ANCHOR_UNVERIFIED';
 END IF;
 ledger_ref0:='supabase://private/lf_evidence_ledger_v1/'||(anchored0->>'receipt_id')||'#'||(anchored0->>'receipt_sha256');
 bound0:=private.lf_harness_fact_receipt_binding_v1(p_execution_id,p_step_id,p_event,p_prepared_sha,ledger_ref0);
 IF bound0->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND' OR bound0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'MATERIAL_LEDGER_BINDING_UNVERIFIED'; END IF;
 RETURN jsonb_build_object('state','PRODUCER_MATERIAL_BOUND','ledger_ref',ledger_ref0,'anchor',anchored0,
  'binding',bound0,'source_ledger_ref',source_ref0,'effect_authority',false);
END $invoke$;
REVOKE ALL ON FUNCTION private.lf_harness_anchor_declared_material_candidate_v1(text,text,text,text,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
