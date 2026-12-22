-- PG17 only. Deployed definitions from pg_get_functiondef, 2026-12-22. No credentials or production data.
CREATE OR REPLACE FUNCTION private.fn_lf_evidence_ledger_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'private', 'public', 'extensions'
AS $function$
declare
  v_producer_status text;
  v_ledger_status text;
  v_producer_manifest jsonb;
  v_ledger_manifest jsonb;
  v_orchestrator_execution_id text;
  v_plan_digest text;
  v_resolver_id text;
  v_resolver_count integer;
  v_envelope jsonb;
  v_digest text;
  v_composition_preimage jsonb;
  v_composition_sha256 text;
  v_ref_sha text;
  v_subject_ref_sha text;
begin
  if tg_op <> 'INSERT' then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_APPEND_ONLY'; end if;
  select status,manifest into v_producer_status,v_producer_manifest from public.lf_operation_execution where execution_id=new.execution_id;
  if v_producer_status is null or v_producer_status not in ('IN_PROGRESS','COMPLETED') then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_PRODUCER_EXECUTION_INVALID'; end if;
  select status,manifest into v_ledger_status,v_ledger_manifest from public.lf_operation_execution where execution_id=new.created_by_execution_id;
  if v_ledger_status is distinct from 'IN_PROGRESS' then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_EXECUTION_INVALID'; end if;
  if v_ledger_manifest->>'capability_code' is distinct from 'EVIDENCE_LEDGER' then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_EXECUTION_CAPABILITY_MISMATCH'; end if;
  v_orchestrator_execution_id:=nullif(v_ledger_manifest->>'orchestrator_execution_id','');
  v_plan_digest:=nullif(v_ledger_manifest->>'plan_digest','');
  if v_orchestrator_execution_id is null or coalesce(v_plan_digest,'') !~ '^[0-9a-f]{64}$' then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_ORCHESTRATOR_CONTEXT_INVALID'; end if;
  if not exists(select 1 from private.lf_orchestrator_dispatch_receipts_v1 d where d.orchestrator_execution_id=v_orchestrator_execution_id and d.consumer_execution_id=new.created_by_execution_id and d.capability_code='EVIDENCE_LEDGER' and d.plan_digest=v_plan_digest) then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_DISPATCH_RECEIPT_MISSING'; end if;
  if not exists(select 1 from public.lf_capability_binding b join public.lf_capability_current c on c.capability_code=b.capability_code and c.version=b.bound_version and c.manifest_sha256=b.bound_manifest_sha256 where b.execution_id=new.created_by_execution_id and b.capability_code='EVIDENCE_LEDGER' and b.binding_state in ('BOUND','PINNED')) then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_CURRENT_BINDING_MISSING'; end if;
  if v_producer_manifest->>'orchestrator_execution_id' is distinct from v_orchestrator_execution_id or v_producer_manifest->>'plan_digest' is distinct from v_plan_digest or v_producer_manifest->>'capability_code' is distinct from new.capability_code then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_PRODUCER_CROSSBIND_MISMATCH'; end if;
  if not exists(select 1 from public.lf_capability_registry where capability_code=new.capability_code and status='ACTIVE') then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_CAPABILITY_INVALID'; end if;
  select count(*),min(resolver_id) into v_resolver_count,v_resolver_id from private.lf_evidence_resolver_registry_v1 where provider=new.provider and verification_method=new.verification_method and trust_level='TRUSTED_PROVIDER_BOUND' and active;
  if v_resolver_count<>1 or v_resolver_id is null then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_TRUSTED_RESOLVER_NOT_UNIQUE'; end if;
  if new.resolver_id is distinct from v_resolver_id then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_RESOLVER_IDENTITY_MISMATCH'; end if;
  if new.receipt_payload->>'execution_id' is distinct from new.execution_id or new.receipt_payload->>'producer_execution_id' is distinct from new.execution_id or new.receipt_payload->>'capability_code' is distinct from new.capability_code or new.receipt_payload->>'producer_capability_code' is distinct from new.capability_code or new.receipt_payload->>'ledger_execution_id' is distinct from new.created_by_execution_id or new.receipt_payload->>'orchestrator_execution_id' is distinct from v_orchestrator_execution_id or new.receipt_payload->>'plan_digest' is distinct from v_plan_digest or new.receipt_payload->>'gate_code' is distinct from new.gate_code or new.receipt_payload->>'receipt_kind' is distinct from new.receipt_kind or new.receipt_payload->>'subject_type' is distinct from new.subject_type or new.receipt_payload->>'subject_ref' is distinct from new.subject_ref or new.receipt_payload->>'subject_sha256' is distinct from new.subject_sha256 or new.receipt_payload->>'source_head_sha' is distinct from new.source_head_sha or new.receipt_payload->>'authority_ref' is distinct from new.authority_ref or new.receipt_payload->>'resolver_id' is distinct from v_resolver_id or new.receipt_payload->>'provider' is distinct from new.provider or new.receipt_payload->>'provider_ref' is distinct from new.provider_ref then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_PAYLOAD_BINDING_MISMATCH'; end if;
  if new.provider='GITHUB' then
    v_ref_sha:=substring(new.provider_ref from '@([0-9a-f]{40})(/|$)');
    if v_ref_sha is null or v_ref_sha is distinct from new.source_head_sha then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_GITHUB_PROVIDER_REF_HEAD_MISMATCH'; end if;
    if new.subject_ref like 'github://%' then v_subject_ref_sha:=substring(new.subject_ref from '@([0-9a-f]{40})(/|#|$)'); if v_subject_ref_sha is null or v_subject_ref_sha is distinct from new.source_head_sha then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_GITHUB_SUBJECT_REF_HEAD_MISMATCH'; end if; end if;
    if new.verification_payload->>'resolved_main_sha' is not null and new.verification_payload->>'resolved_main_sha' is distinct from new.source_head_sha then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_RESOLVED_MAIN_HEAD_MISMATCH'; end if;
    if new.receipt_payload#>>'{source_attestation,commit_sha}' is not null and new.receipt_payload#>>'{source_attestation,commit_sha}' is distinct from new.source_head_sha then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_SOURCE_ATTESTATION_HEAD_MISMATCH'; end if;
    if new.receipt_payload#>>'{source_attestation,resolved_revision}' is not null and new.receipt_payload#>>'{source_attestation,resolved_revision}' is distinct from new.source_head_sha then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_SOURCE_ATTESTATION_REVISION_MISMATCH'; end if;
    if new.receipt_payload#>>'{attestation,commit_sha}' is not null and new.receipt_payload#>>'{attestation,commit_sha}' is distinct from new.source_head_sha then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_ATTESTATION_HEAD_MISMATCH'; end if;
    if new.receipt_payload#>>'{attestation,resolved_revision}' is not null and new.receipt_payload#>>'{attestation,resolved_revision}' is distinct from new.source_head_sha then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_ATTESTATION_REVISION_MISMATCH'; end if;
    if new.receipt_payload#>>'{hydrated_authority,resolved_revision}' is not null and new.receipt_payload#>>'{hydrated_authority,resolved_revision}' is distinct from new.source_head_sha then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_HYDRATED_AUTHORITY_REVISION_MISMATCH'; end if;
    if new.receipt_payload#>>'{hydrated_authority,current_revision}' is not null and new.receipt_payload#>>'{hydrated_authority,current_revision}' is distinct from new.source_head_sha then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_HYDRATED_AUTHORITY_CURRENT_MISMATCH'; end if;
  end if;
  v_composition_preimage:=jsonb_build_object('schema_version','LF_EVIDENCE_COMPOSITION_V1','orchestrator_execution_id',v_orchestrator_execution_id,'plan_digest',v_plan_digest,'ledger_execution_id',new.created_by_execution_id,'producer_execution_id',new.execution_id,'producer_capability_code',new.capability_code,'gate_code',new.gate_code,'receipt_kind',new.receipt_kind,'subject_type',new.subject_type,'subject_ref',new.subject_ref,'subject_sha256',new.subject_sha256,'source_head_sha',new.source_head_sha,'authority_ref',new.authority_ref,'resolver_id',v_resolver_id,'provider',new.provider,'provider_ref',new.provider_ref,'verification_method',new.verification_method);
  v_composition_sha256:=encode(extensions.digest(convert_to(v_composition_preimage::text,'UTF8'),'sha256'),'hex');
  if new.receipt_payload->>'composition_sha256' is distinct from v_composition_sha256 then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_COMPOSITION_DIGEST_MISMATCH'; end if;
  if new.verification_state='ANCHORED' and new.verified_at is not null then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_PREMATURE_VERIFIED_AT'; end if;
  if new.verification_state='VERIFIED' and (new.verified_at is null or new.verification_payload->'provider_readback_verified' is distinct from 'true'::jsonb or new.verification_payload->'digest_recomputed' is distinct from 'true'::jsonb) then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_VERIFICATION_PROOF_INCOMPLETE'; end if;
  v_envelope:=jsonb_build_object('schema_version','LF_EVIDENCE_LEDGER_RECEIPT_V1','execution_id',new.execution_id,'capability_code',new.capability_code,'gate_code',new.gate_code,'receipt_kind',new.receipt_kind,'subject_type',new.subject_type,'subject_ref',new.subject_ref,'subject_sha256',new.subject_sha256,'source_head_sha',new.source_head_sha,'authority_ref',new.authority_ref,'resolver_id',new.resolver_id,'provider',new.provider,'provider_ref',new.provider_ref,'verification_method',new.verification_method,'verification_state',new.verification_state,'verification_payload',new.verification_payload,'receipt_payload',new.receipt_payload,'created_by_execution_id',new.created_by_execution_id);
  v_digest:=encode(extensions.digest(convert_to(v_envelope::text,'UTF8'),'sha256'),'hex');
  if new.receipt_sha256 is distinct from v_digest then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_RECEIPT_DIGEST_MISMATCH'; end if;
  return new;
end
$function$;
CREATE OR REPLACE FUNCTION public.fn_lf_evidence_ledger_anchor_v1(p_execution_id text, p_capability_code text, p_gate_code text, p_receipt_kind text, p_subject_type text, p_subject_ref text, p_subject_sha256 text, p_source_head_sha text, p_authority_ref text, p_resolver_id text, p_provider text, p_provider_ref text, p_verification_method text, p_verification_state text, p_verification_payload jsonb, p_receipt_payload jsonb, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'private', 'public', 'extensions'
AS $function$
declare v_ledger_manifest jsonb; v_orchestrator_execution_id text; v_plan_digest text; v_resolver_id text; v_resolver_count integer; v_bound_receipt_payload jsonb; v_composition_preimage jsonb; v_composition_sha256 text; v_envelope jsonb; v_receipt_sha256 text; v_receipt_id uuid; v_verified_at timestamptz; v_existing private.lf_evidence_ledger_v1%rowtype;
begin
  if p_subject_sha256 !~ '^[0-9a-f]{64}$' or p_source_head_sha !~ '^[0-9a-f]{40}$' then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_HASH_FORMAT'; end if;
  if p_verification_state not in ('ANCHORED','VERIFIED','REJECTED') then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_VERIFICATION_STATE'; end if;
  if jsonb_typeof(coalesce(p_verification_payload,'null'::jsonb))<>'object' or jsonb_typeof(coalesce(p_receipt_payload,'null'::jsonb))<>'object' then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_PAYLOAD_SHAPE'; end if;
  select manifest into v_ledger_manifest from public.lf_operation_execution where execution_id=p_actor_execution_id and status='IN_PROGRESS';
  if v_ledger_manifest is null or v_ledger_manifest->>'capability_code' is distinct from 'EVIDENCE_LEDGER' then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_EXECUTION_INVALID'; end if;
  v_orchestrator_execution_id:=nullif(v_ledger_manifest->>'orchestrator_execution_id',''); v_plan_digest:=nullif(v_ledger_manifest->>'plan_digest','');
  if v_orchestrator_execution_id is null or coalesce(v_plan_digest,'') !~ '^[0-9a-f]{64}$' then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_ORCHESTRATOR_CONTEXT_INVALID'; end if;
  select count(*),min(resolver_id) into v_resolver_count,v_resolver_id from private.lf_evidence_resolver_registry_v1 where provider=p_provider and verification_method=p_verification_method and trust_level='TRUSTED_PROVIDER_BOUND' and active;
  if v_resolver_count<>1 or v_resolver_id is null then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_TRUSTED_RESOLVER_NOT_UNIQUE'; end if;
  if p_resolver_id is distinct from v_resolver_id then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_RESOLVER_IDENTITY_MISMATCH'; end if;
  v_composition_preimage:=jsonb_build_object('schema_version','LF_EVIDENCE_COMPOSITION_V1','orchestrator_execution_id',v_orchestrator_execution_id,'plan_digest',v_plan_digest,'ledger_execution_id',p_actor_execution_id,'producer_execution_id',p_execution_id,'producer_capability_code',p_capability_code,'gate_code',p_gate_code,'receipt_kind',p_receipt_kind,'subject_type',p_subject_type,'subject_ref',p_subject_ref,'subject_sha256',p_subject_sha256,'source_head_sha',p_source_head_sha,'authority_ref',p_authority_ref,'resolver_id',v_resolver_id,'provider',p_provider,'provider_ref',p_provider_ref,'verification_method',p_verification_method);
  v_composition_sha256:=encode(extensions.digest(convert_to(v_composition_preimage::text,'UTF8'),'sha256'),'hex');
  v_bound_receipt_payload:=coalesce(p_receipt_payload,'{}'::jsonb)||jsonb_build_object('execution_id',p_execution_id,'producer_execution_id',p_execution_id,'capability_code',p_capability_code,'producer_capability_code',p_capability_code,'ledger_execution_id',p_actor_execution_id,'orchestrator_execution_id',v_orchestrator_execution_id,'plan_digest',v_plan_digest,'gate_code',p_gate_code,'receipt_kind',p_receipt_kind,'subject_type',p_subject_type,'subject_ref',p_subject_ref,'subject_sha256',p_subject_sha256,'source_head_sha',p_source_head_sha,'authority_ref',p_authority_ref,'resolver_id',v_resolver_id,'provider',p_provider,'provider_ref',p_provider_ref,'composition_sha256',v_composition_sha256);
  v_verified_at:=case when p_verification_state in ('VERIFIED','REJECTED') then now() else null end;
  v_envelope:=jsonb_build_object('schema_version','LF_EVIDENCE_LEDGER_RECEIPT_V1','execution_id',p_execution_id,'capability_code',p_capability_code,'gate_code',p_gate_code,'receipt_kind',p_receipt_kind,'subject_type',p_subject_type,'subject_ref',p_subject_ref,'subject_sha256',p_subject_sha256,'source_head_sha',p_source_head_sha,'authority_ref',p_authority_ref,'resolver_id',v_resolver_id,'provider',p_provider,'provider_ref',p_provider_ref,'verification_method',p_verification_method,'verification_state',p_verification_state,'verification_payload',p_verification_payload,'receipt_payload',v_bound_receipt_payload,'created_by_execution_id',p_actor_execution_id);
  v_receipt_sha256:=encode(extensions.digest(convert_to(v_envelope::text,'UTF8'),'sha256'),'hex');
  select * into v_existing from private.lf_evidence_ledger_v1 where receipt_payload->>'composition_sha256'=v_composition_sha256;
  if found then if v_existing.receipt_sha256 is distinct from v_receipt_sha256 then raise exception 'BLOCK_LF_EVIDENCE_LEDGER_COMPOSITION_REPLAY_CONFLICT'; end if; return jsonb_build_object('schema_version','LF_EVIDENCE_LEDGER_ANCHOR_RESULT_V1','decision','IDEMPOTENT_REPLAY','receipt_id',v_existing.receipt_id,'receipt_sha256',v_existing.receipt_sha256,'composition_sha256',v_composition_sha256,'verification_state',v_existing.verification_state,'execution_id',p_execution_id,'capability_code',p_capability_code,'gate_code',p_gate_code); end if;
  insert into private.lf_evidence_ledger_v1(execution_id,capability_code,gate_code,receipt_kind,subject_type,subject_ref,subject_sha256,source_head_sha,authority_ref,resolver_id,provider,provider_ref,verification_method,verification_state,verification_payload,receipt_payload,receipt_sha256,created_by_execution_id,verified_at) values(p_execution_id,p_capability_code,p_gate_code,p_receipt_kind,p_subject_type,p_subject_ref,p_subject_sha256,p_source_head_sha,p_authority_ref,v_resolver_id,p_provider,p_provider_ref,p_verification_method,p_verification_state,p_verification_payload,v_bound_receipt_payload,v_receipt_sha256,p_actor_execution_id,v_verified_at) returning receipt_id into v_receipt_id;
  return jsonb_build_object('schema_version','LF_EVIDENCE_LEDGER_ANCHOR_RESULT_V1','decision','ANCHORED','receipt_id',v_receipt_id,'receipt_sha256',v_receipt_sha256,'composition_sha256',v_composition_sha256,'verification_state',p_verification_state,'execution_id',p_execution_id,'capability_code',p_capability_code,'gate_code',p_gate_code);
end
$function$;
CREATE OR REPLACE FUNCTION private.lf_harness_fact_receipt_binding_v1(p_execution_id text, p_step_id text, p_event text, p_prepared_sha text, p_receipt_ref text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ctx jsonb; b jsonb; prepared private.lf_execution_transition_receipts_v1%ROWTYPE;
 l private.lf_evidence_ledger_v1%ROWTYPE; material jsonb; decl jsonb; matches int;
 refs text[]; reason0 text; item record; fact_count int;
BEGIN
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 b:=ctx#>'{harness,producer_binding}';
 IF b->>'state' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN reason0:='FACT_PRODUCER_UNDECLARED';
 ELSE
  SELECT count(*) INTO matches FROM private.lf_execution_transition_receipts_v1 r
    WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id AND r.event=p_event
      AND r.receipt_sha256=p_prepared_sha AND r.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
  IF matches<>1 THEN reason0:='FACT_OCCURRENCE_UNRESOLVED';
  ELSE
   SELECT * INTO STRICT prepared FROM private.lf_execution_transition_receipts_v1 r
    WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id AND r.event=p_event
      AND r.receipt_sha256=p_prepared_sha AND r.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
   IF prepared.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(prepared.decision_material)
      OR prepared.decision_material->'occurrence' IS DISTINCT FROM prepared.occurrence
      OR prepared.stage_context_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(ctx)
      OR prepared.occurrence->>'operation_revision_sha256' IS DISTINCT FROM b->>'operation_revision_sha256'
      OR prepared.occurrence->>'step_contract_sha256' IS DISTINCT FROM b->>'step_contract_sha256'
      OR prepared.occurrence->>'event_contract_sha256' IS DISTINCT FROM b->>'event_contract_sha256'
   THEN reason0:='FACT_OCCURRENCE_DRIFT';
   ELSE
    refs:=regexp_match(p_receipt_ref,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF refs IS NULL THEN reason0:='FACT_LEDGER_REF_INVALID';
    ELSE
     SELECT l0.* INTO l FROM private.lf_evidence_ledger_v1 l0
       JOIN private.lf_evidence_resolver_registry_v1 a ON a.resolver_id=l0.resolver_id
        AND a.active AND a.trust_level='TRUSTED_PROVIDER_BOUND'
        AND a.provider=l0.provider AND a.verification_method=l0.verification_method
       WHERE l0.receipt_id=refs[1]::uuid AND l0.receipt_sha256=refs[2]
        AND l0.execution_id=p_execution_id AND l0.verification_state='VERIFIED'
        AND l0.verification_payload->'provider_readback_verified'='true'::jsonb
        AND l0.verification_payload->'digest_recomputed'='true'::jsonb
        AND l0.receipt_payload->>'resolver_id'=l0.resolver_id;
     IF NOT FOUND THEN reason0:='FACT_LEDGER_READBACK_UNVERIFIED';
     ELSE
      material:=l.receipt_payload->'normative_fact_material';
      IF jsonb_typeof(material) IS DISTINCT FROM 'object'
        OR material->'occurrence' IS DISTINCT FROM prepared.occurrence
        OR material->>'resolver_id' IS DISTINCT FROM l.resolver_id
        OR material->>'producer_revision' IS DISTINCT FROM b->>'operation_revision_sha256'
        OR material->>'producer_digest' IS DISTINCT FROM b->>'producer_definition_sha256'
        OR l.subject_sha256 IS DISTINCT FROM encode(sha256(convert_to(material::text,'UTF8')),'hex')
      THEN reason0:='FACT_PRODUCER_MATERIAL_MISMATCH';
      ELSIF jsonb_typeof(b->'normative_outputs') IS DISTINCT FROM 'array' THEN reason0:='FACT_OUTPUT_UNDECLARED';
      ELSE
       SELECT count(*),(jsonb_agg(x.value)->0) INTO matches,decl
        FROM jsonb_array_elements(b->'normative_outputs') x
        WHERE x.value->>'output_code'=material->>'output_code'
          AND x.value->>'resolver_id'=l.resolver_id;
       IF matches<>1 THEN reason0:='FACT_OUTPUT_NOT_UNIQUE';
       ELSIF jsonb_typeof(decl->'fact_resolver_refs') IS DISTINCT FROM 'object'
         OR jsonb_typeof(material->'facts') IS DISTINCT FROM 'object'
       THEN reason0:='FACT_OUTPUT_MAPPING_INVALID';
       ELSE
        SELECT count(*) INTO fact_count FROM jsonb_object_keys(material->'facts');
        IF fact_count=0 OR fact_count>64
          OR (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(material->'facts') k)
             IS DISTINCT FROM (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(decl->'fact_resolver_refs') k)
        THEN reason0:='FACT_OUTPUT_COVERAGE_MISMATCH';
        ELSE
         FOR item IN SELECT key,value FROM jsonb_each(material->'facts') LOOP
          IF jsonb_typeof(item.value) IS DISTINCT FROM 'object'
             OR nullif(btrim(decl->'fact_resolver_refs'->>item.key),'') IS NULL
             OR item.value->>'resolver_ref' IS DISTINCT FROM decl->'fact_resolver_refs'->>item.key
             OR item.value->'value' IS NULL OR item.value->'value'='null'::jsonb
          THEN reason0:='FACT_OUTPUT_RESOLVER_MISMATCH';EXIT;END IF;
         END LOOP;
        END IF;
       END IF;
      END IF;
     END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 RETURN jsonb_build_object('state',CASE WHEN reason0 IS NULL THEN 'PRODUCER_MATERIAL_BOUND' ELSE 'UNDETERMINED' END,
  'reason',reason0,'execution_id',p_execution_id,'step_id',p_step_id,'event',p_event,
  'prepared_receipt_sha256',p_prepared_sha,'ledger_ref',p_receipt_ref,
  'producer_definition_sha256',b->>'producer_definition_sha256',
  'subject_sha256',CASE WHEN reason0 IS NULL THEN l.subject_sha256 END,
  'occurrence_authority_verified',false,'fact_authority_verified',false,'writer_authority_verified',false,'effect_authority',false);
END $function$;
CREATE OR REPLACE FUNCTION private.lf_normative_observations_readback_v1(p_manifest jsonb, p_occurrence jsonb, p_receipt_ids jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE item0 jsonb; grp jsonb; fact0 text; resolver_ref text; rr record;
 material jsonb; entry0 jsonb; val0 jsonb; fact_values jsonb; evidence_refs jsonb;
 matched int; obs jsonb:='[]'; missing jsonb:='[]'; count0 int;
BEGIN
 IF jsonb_typeof(p_manifest) IS DISTINCT FROM 'object'
 OR p_manifest->>'schema_version' IS DISTINCT FROM 'NUCLEO_PACKAGE_MANIFEST_V1'
 OR p_manifest->>'domain' IS DISTINCT FROM 'plataforma'
 OR jsonb_typeof(p_manifest->'rules') IS DISTINCT FROM 'array'
 OR jsonb_typeof(p_occurrence) IS DISTINCT FROM 'object'
 OR nullif(btrim(p_occurrence->>'execution_id'),'') IS NULL
 OR jsonb_typeof(p_receipt_ids) IS DISTINCT FROM 'array'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_EVIDENCE_INPUT_INVALID','observations','[]'::jsonb,'effect_authority',false); END IF;
 IF jsonb_array_length(p_receipt_ids)>256 OR EXISTS(
  SELECT 1 FROM jsonb_array_elements(p_receipt_ids) x
  WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'string'
    OR x.value#>>'{}' !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
 OR (SELECT count(DISTINCT value) FROM jsonb_array_elements(p_receipt_ids))<>jsonb_array_length(p_receipt_ids)
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','NORMATIVE_EVIDENCE_REFS_INVALID','observations','[]'::jsonb,'effect_authority',false);END IF;
 FOR item0 IN SELECT value FROM jsonb_array_elements(p_manifest->'rules') LOOP
  IF item0->>'applicability' IS DISTINCT FROM 'SELECTED' THEN CONTINUE;END IF;
  FOR grp IN SELECT value FROM jsonb_array_elements(coalesce(item0#>'{disposition,groups}','[]'::jsonb)) LOOP
   IF grp->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE' THEN CONTINUE;END IF;
   fact_values:='{}';evidence_refs:='{}';count0:=0;
   FOR fact0 IN SELECT jsonb_array_elements_text(grp->'required_facts') LOOP
    resolver_ref:=grp->'fact_resolver_refs'->>fact0;matched:=0;
    IF nullif(btrim(resolver_ref),'') IS NOT NULL THEN
     FOR rr IN SELECT l.receipt_id,l.subject_sha256,l.receipt_payload,l.resolver_id,l.receipt_sha256
      FROM private.lf_evidence_ledger_v1 l
      JOIN private.lf_evidence_resolver_registry_v1 a ON a.resolver_id=l.resolver_id
        AND a.active AND a.trust_level='TRUSTED_PROVIDER_BOUND'
        AND a.provider=l.provider AND a.verification_method=l.verification_method
      WHERE l.receipt_id::text IN (SELECT jsonb_array_elements_text(p_receipt_ids))
        AND l.execution_id=p_occurrence->>'execution_id' AND l.verification_state='VERIFIED'
        AND l.verification_payload->'provider_readback_verified'='true'::jsonb
        AND l.verification_payload->'digest_recomputed'='true'::jsonb
        AND l.receipt_payload->>'resolver_id'=l.resolver_id
        AND l.receipt_sha256 ~ '^[0-9a-f]{64}$'
     LOOP
      material:=rr.receipt_payload->'normative_fact_material';
      IF jsonb_typeof(material) IS DISTINCT FROM 'object'
       OR material->'occurrence' IS DISTINCT FROM p_occurrence
       OR material->>'resolver_id' IS DISTINCT FROM rr.resolver_id
       OR nullif(btrim(material->>'output_code'),'') IS NULL
       OR nullif(btrim(material->>'producer_revision'),'') IS NULL
       OR coalesce(material->>'producer_digest','') !~ '^[0-9a-f]{64}$'
       OR rr.subject_sha256 IS DISTINCT FROM encode(sha256(convert_to(material::text,'UTF8')),'hex')
      THEN CONTINUE;END IF;
      entry0:=material->'facts'->fact0;
      IF jsonb_typeof(entry0) IS DISTINCT FROM 'object'
       OR entry0->>'resolver_ref' IS DISTINCT FROM resolver_ref
       OR entry0->'value' IS NULL OR entry0->'value'='null'::jsonb
       OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=fact0
         AND jsonb_typeof(entry0->'value')=CASE h.tipo_dato WHEN 'text' THEN 'string' ELSE h.tipo_dato END)
      THEN CONTINUE;END IF;
      matched:=matched+1;val0:=entry0->'value';
      evidence_refs:=evidence_refs||jsonb_build_object(fact0,'supabase://private/lf_evidence_ledger_v1/'||rr.receipt_id::text||'#'||rr.receipt_sha256);
     END LOOP;
    END IF;
    IF matched=1 THEN fact_values:=fact_values||jsonb_build_object(fact0,val0);count0:=count0+1;
    ELSE missing:=missing||jsonb_build_array(jsonb_build_object('rule_code',item0->>'rule_code',
      'condition_path',grp->'condition_path','fact_code',fact0,'reason',CASE WHEN matched>1 THEN 'AMBIGUOUS_RECEIPT' ELSE 'EVIDENCE_UNRESOLVED' END));END IF;
   END LOOP;
   IF count0=jsonb_array_length(grp->'required_facts') AND count0>0 THEN
    obs:=obs||jsonb_build_array(jsonb_build_object('rule_code',item0->>'rule_code','revision',item0->'revision',
      'digest',item0->>'digest','condition_path',grp->'condition_path','occurrence',p_occurrence,
      'facts',fact_values,'evidence_refs',evidence_refs));
   END IF;
  END LOOP;
 END LOOP;
 RETURN jsonb_build_object('status',CASE WHEN jsonb_array_length(missing)>0 OR jsonb_array_length(obs)=0 THEN 'UNDETERMINED' ELSE 'OBSERVATIONS_READBACK' END,
  'observations',obs,'unresolved',missing,'fact_authority_verified',false,'effect_authority',false);
END $function$;
CREATE OR REPLACE FUNCTION private.lf_harness_prepare_fact_material_candidate_v1(p_execution_id text, p_step_id text, p_event text, p_prepared_sha text, p_output_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ctx jsonb; b jsonb; pr private.lf_execution_transition_receipts_v1%ROWTYPE;
 o jsonb; d jsonb; rb jsonb; m jsonb; vals jsonb:='{}'::jsonb; kv record; n int;
 reason0 text; p_oid regprocedure; required0 jsonb; shape0 boolean; shape_oid regprocedure; contract0 jsonb; mode0 boolean; mode_oid regprocedure; stage_effect0 boolean;
 source0 private.lf_execution_transition_receipts_v1%ROWTYPE; source_count0 int; source_action0 text;source_sha0 text;
 boundary0 jsonb; proof0 jsonb; ledger_parts0 text[]; ledger0 jsonb; out_decl0 jsonb;
 resolver_oid0 regprocedure; value0 boolean; source_refs0 jsonb:='{}'::jsonb;
 prior_contract0 jsonb;continuity0 jsonb;
 material_source0 jsonb; source_row0 private.lf_evidence_ledger_v1%ROWTYPE; source_id0 uuid; registry0 record;
BEGIN
 -- Provider input contract: SQL text arguments identify a sealed PREPARED
 -- receipt and declared output, not caller-supplied fact values. The three
 -- logical step inputs are recovered below from the receipt and admission pins.
 IF EXISTS (SELECT 1 FROM unnest(ARRAY[p_execution_id,p_step_id,p_event,p_output_code]) x(v)
             WHERE nullif(btrim(x.v),'') IS NULL)
 OR coalesce(p_prepared_sha,'') !~ '^[0-9a-f]{64}$'
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','FACT_MATERIAL_INPUT_SHAPE_INVALID',
   'material',NULL,'persisted',false,'provider_readback_verified',false,
   'fact_authority_verified',false,'effect_authority',false); END IF;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 b:=ctx#>'{harness,producer_binding}';
 -- Stage context resolves the declared producer's exact catalog identity and
 -- definition hash. Never execute an arbitrary producer name from a contract.
 IF b->>'state' IS DISTINCT FROM 'DECLARATION_VERIFIED'
   OR coalesce(b->>'producer_definition_sha256','') !~ '^[0-9a-f]{64}$'
 THEN reason0:='FACT_MATERIAL_PRODUCER_NOT_BOUND';
 ELSE
  SELECT count(*) INTO n FROM private.lf_execution_transition_receipts_v1 x
   WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=p_event
    AND x.receipt_sha256=p_prepared_sha AND x.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
  IF n<>1 THEN reason0:='FACT_MATERIAL_OCCURRENCE_UNRESOLVED';
  ELSE
   SELECT * INTO STRICT pr FROM private.lf_execution_transition_receipts_v1 x
    WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=p_event
     AND x.receipt_sha256=p_prepared_sha AND x.decision_material#>>'{occurrence_binding,phase}'='PREPARED';
   o:=pr.occurrence;
   -- The producer of LF_HARNESS_OCCURRENCE_BINDING_V1 is the existing
   -- transition decision function. Preserve its native JSON types; ->>
   -- alone would silently coerce number/boolean/object into text.
   IF jsonb_typeof(o) IS DISTINCT FROM 'object'
    OR o->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
    OR EXISTS(SELECT 1 FROM unnest(ARRAY['schema_version','execution_id','event_id',
       'authority_receipt_ref','request_sha256','effect_scope','operation_revision_sha256',
       'event_contract_ref','event_contract_sha256','step_id','step_contract_sha256',
       'harness_action','domain']) x(k)
      WHERE jsonb_typeof(o->x.k) IS DISTINCT FROM 'string' OR nullif(btrim(o->>x.k),'') IS NULL)
    OR jsonb_typeof(o->'event_contract_version') IS DISTINCT FROM 'number'
    OR coalesce(o->>'event_contract_version','') !~ '^[1-9][0-9]*$'
    OR coalesce(o->>'request_sha256','') !~ '^[0-9a-f]{64}$'
    OR coalesce(o->>'authority_receipt_ref','') !~ '^github-oidc://[^/]+/[^/]+/actions/runs/[0-9]+$'
    OR EXISTS(SELECT 1 FROM unnest(ARRAY['operation_revision_sha256','step_contract_sha256','event_contract_sha256']) x(k)
       WHERE coalesce(o->>x.k,'') !~ '^[0-9a-f]{64}$')
   THEN reason0:='FACT_MATERIAL_OCCURRENCE_SHAPE_INVALID';
   ELSIF pr.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(pr.decision_material)
    OR pr.decision_material->'occurrence' IS DISTINCT FROM o
    OR pr.stage_context_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(ctx)
    OR o->>'operation_revision_sha256' IS DISTINCT FROM b->>'operation_revision_sha256'
    OR o->>'step_contract_sha256' IS DISTINCT FROM b->>'step_contract_sha256'
    OR o->>'event_contract_sha256' IS DISTINCT FROM b->>'event_contract_sha256'
    OR o->>'execution_id' IS DISTINCT FROM p_execution_id
    OR o->>'step_id' IS DISTINCT FROM p_step_id OR o->>'harness_action' IS DISTINCT FROM p_event
   THEN reason0:='FACT_MATERIAL_OCCURRENCE_DRIFT';
   ELSIF jsonb_typeof(b->'normative_outputs') IS DISTINCT FROM 'array' THEN reason0:='FACT_MATERIAL_OUTPUT_UNDECLARED';
   ELSE
    SELECT count(*),jsonb_agg(x.value)->0 INTO n,d FROM jsonb_array_elements(b->'normative_outputs') x
     WHERE x.value->>'output_code'=p_output_code;
    IF n<>1 THEN reason0:='FACT_MATERIAL_OUTPUT_NOT_UNIQUE';
    ELSIF jsonb_typeof(d->'fact_resolver_refs') IS DISTINCT FROM 'object' THEN reason0:='FACT_MATERIAL_MAPPING_INVALID';
    ELSIF (SELECT count(*) FROM jsonb_object_keys(d->'fact_resolver_refs')) NOT BETWEEN 1 AND 64 THEN reason0:='FACT_MATERIAL_MAPPING_INVALID';
    -- A resolver is selected by the declared output, never a caller hint.
    ELSIF (SELECT count(*) FROM private.lf_evidence_resolver_registry_v1 x WHERE x.active
       AND x.trust_level='TRUSTED_PROVIDER_BOUND' AND x.resolver_id=d->>'resolver_id')<>1
    THEN reason0:='FACT_MATERIAL_RESOLVER_UNAVAILABLE';
    ELSIF NOT EXISTS(
      SELECT 1 FROM private.lf_evidence_resolver_registry_v1 x
      WHERE x.resolver_id=d->>'resolver_id' AND x.active AND x.trust_level='TRUSTED_PROVIDER_BOUND'
       AND nullif(btrim(x.provider),'') IS NOT NULL AND nullif(btrim(x.verification_method),'') IS NOT NULL
       AND (SELECT count(*) FROM private.lf_evidence_resolver_registry_v1 y
          WHERE y.active AND y.trust_level='TRUSTED_PROVIDER_BOUND'
            AND y.provider=x.provider AND y.verification_method=x.verification_method)=1)
    THEN reason0:='FACT_MATERIAL_RESOLVER_AMBIGUOUS';
    ELSIF d ? 'material_source' THEN
     -- Generic path: consume a distinct, already VERIFIED producer readback.
     -- This function does not contact providers, dispatch, or persist receipts.
     -- A registered resolver is necessary, but not sufficient.
     material_source0:=d->'material_source';
     IF jsonb_typeof(material_source0) IS DISTINCT FROM 'object'
       OR material_source0->>'mode' IS DISTINCT FROM 'VERIFIED_LEDGER_READBACK'
       OR EXISTS(SELECT 1 FROM unnest(ARRAY['gate_code','receipt_kind','subject_type']) x(k)
         WHERE jsonb_typeof(material_source0->x.k) IS DISTINCT FROM 'string'
           OR nullif(btrim(material_source0->>x.k),'') IS NULL)
       OR material_source0->>'receipt_kind'='NORMATIVE_FACT_MATERIAL'
     THEN reason0:='FACT_MATERIAL_SOURCE_DECLARATION_INVALID';
     ELSE
       SELECT count(*), min(l.receipt_id::text)::uuid INTO n,source_id0
       FROM private.lf_evidence_ledger_v1 l
       JOIN private.lf_evidence_resolver_registry_v1 x ON x.resolver_id=l.resolver_id
         AND x.provider=l.provider AND x.verification_method=l.verification_method
         AND x.active AND x.trust_level='TRUSTED_PROVIDER_BOUND'
       WHERE l.execution_id=p_execution_id AND l.resolver_id=d->>'resolver_id'
         AND l.gate_code=material_source0->>'gate_code'
         AND l.receipt_kind=material_source0->>'receipt_kind'
         AND l.subject_type=material_source0->>'subject_type'
         AND l.subject_ref=o->>'event_id'
         AND l.receipt_payload#>>'{producer_readback,output_code}'=p_output_code
         AND l.verification_state='VERIFIED' AND l.verified_at IS NOT NULL
         AND l.created_by_execution_id<>l.execution_id
         AND l.authority_ref=o->>'authority_receipt_ref'
         AND l.verification_payload->'provider_readback_verified'='true'::jsonb
         AND l.verification_payload->'digest_recomputed'='true'::jsonb
         AND l.receipt_payload->>'resolver_id'=l.resolver_id
         AND l.receipt_payload->>'composition_sha256' ~ '^[0-9a-f]{64}$'
         AND l.receipt_sha256 ~ '^[0-9a-f]{64}$';
       IF n<>1 THEN reason0:='FACT_MATERIAL_SOURCE_RECEIPT_NOT_UNIQUE';
       ELSE
        SELECT * INTO STRICT source_row0 FROM private.lf_evidence_ledger_v1 WHERE receipt_id=source_id0;
        rb:=source_row0.receipt_payload->'producer_readback';
        -- Recompute the canonical Ledger envelope and composition, not
        -- merely the hash shape. The append-only writer remains authoritative.
        IF source_row0.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(
          jsonb_build_object('schema_version','LF_EVIDENCE_LEDGER_RECEIPT_V1',
            'execution_id',source_row0.execution_id,'capability_code',source_row0.capability_code,
            'gate_code',source_row0.gate_code,'receipt_kind',source_row0.receipt_kind,
            'subject_type',source_row0.subject_type,'subject_ref',source_row0.subject_ref,
            'subject_sha256',source_row0.subject_sha256,'source_head_sha',source_row0.source_head_sha,
            'authority_ref',source_row0.authority_ref,'resolver_id',source_row0.resolver_id,
            'provider',source_row0.provider,'provider_ref',source_row0.provider_ref,
            'verification_method',source_row0.verification_method,'verification_state',source_row0.verification_state,
            'verification_payload',source_row0.verification_payload,'receipt_payload',source_row0.receipt_payload,
            'created_by_execution_id',source_row0.created_by_execution_id))
          OR source_row0.receipt_payload->>'composition_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(
          jsonb_build_object('schema_version','LF_EVIDENCE_COMPOSITION_V1',
            'orchestrator_execution_id',source_row0.receipt_payload->>'orchestrator_execution_id',
            'plan_digest',source_row0.receipt_payload->>'plan_digest',
            'ledger_execution_id',source_row0.created_by_execution_id,
            'producer_execution_id',source_row0.execution_id,'producer_capability_code',source_row0.capability_code,
            'gate_code',source_row0.gate_code,'receipt_kind',source_row0.receipt_kind,
            'subject_type',source_row0.subject_type,'subject_ref',source_row0.subject_ref,
            'subject_sha256',source_row0.subject_sha256,'source_head_sha',source_row0.source_head_sha,
            'authority_ref',source_row0.authority_ref,'resolver_id',source_row0.resolver_id,
            'provider',source_row0.provider,'provider_ref',source_row0.provider_ref,
            'verification_method',source_row0.verification_method))
        THEN reason0:='FACT_MATERIAL_LEDGER_DIGEST_MISMATCH';
        ELSIF jsonb_typeof(rb) IS DISTINCT FROM 'object'
          OR rb->>'schema_version' IS DISTINCT FROM 'LF_DECLARED_PRODUCER_READBACK_V1'
          OR rb->'occurrence' IS DISTINCT FROM o
          OR rb->>'producer_revision' IS DISTINCT FROM b->>'operation_revision_sha256'
          OR rb->>'producer_digest' IS DISTINCT FROM b->>'producer_definition_sha256'
          OR rb->>'resolver_id' IS DISTINCT FROM d->>'resolver_id'
          OR rb->>'source_head_sha' IS DISTINCT FROM source_row0.source_head_sha
          OR rb->'fixture_only' IS DISTINCT FROM 'false'::jsonb
          OR rb->'effect_authority' IS DISTINCT FROM 'false'::jsonb
          OR source_row0.subject_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(rb)
          OR jsonb_typeof(rb->'facts') IS DISTINCT FROM 'object'
        THEN reason0:='FACT_MATERIAL_SOURCE_READBACK_MISMATCH';
        ELSIF (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(rb->'facts') k)
           IS DISTINCT FROM (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(d->'fact_resolver_refs') k)
        THEN reason0:='FACT_MATERIAL_SOURCE_COVERAGE_MISMATCH';
        ELSE
         FOR kv IN SELECT key,value FROM jsonb_each(d->'fact_resolver_refs') LOOP
          IF jsonb_typeof(kv.value) IS DISTINCT FROM 'string' OR nullif(btrim(kv.value#>>'{}'),'') IS NULL
            OR rb#>>ARRAY['facts',kv.key,'resolver_ref'] IS DISTINCT FROM kv.value#>>'{}'
            OR jsonb_typeof(rb#>ARRAY['facts',kv.key,'value']) IS DISTINCT FROM 'boolean'
            OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
          THEN reason0:='FACT_MATERIAL_SOURCE_FACT_UNVERIFIED';EXIT;END IF;
          vals:=vals||jsonb_build_object(kv.key,rb->'facts'->kv.key);
          source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
           'ledger_ref','supabase://private/lf_evidence_ledger_v1/'||source_row0.receipt_id||'#'||source_row0.receipt_sha256,
           'subject_sha256',source_row0.subject_sha256,'source_head_sha',source_row0.source_head_sha));
         END LOOP;
        END IF;
       END IF;
     END IF;
    -- Compatibility path: only the already installed and qualified PIP.
    -- Other producers must explicitly declare a competent source above.
    ELSIF b->>'producer_ref' NOT IN ('lf_execution_facts_v1(text,text)','public.lf_execution_facts_v1(text,text)')
      OR NOT EXISTS(SELECT 1 FROM private.lf_evidence_resolver_registry_v1 x WHERE x.active
       AND x.resolver_id=d->>'resolver_id' AND x.trust_level='TRUSTED_PROVIDER_BOUND'
       AND x.provider='SUPABASE' AND x.verification_method='SUPABASE_SQL_READBACK_PLUS_DB_DIGEST')
    THEN reason0:='FACT_MATERIAL_SOURCE_DECLARATION_REQUIRED';
    ELSE
     -- The input is the sealed occurrence; resolve values only via the
     -- installed PIP. Null remains unknown, not false or positive.
     rb:=private.lf_fact_producer_resolve_declared_v1(b,jsonb_build_object('execution_id',p_execution_id,'stage',ctx#>>'{stage,lifecycle_stage}'));
     IF rb->>'schema_version' IS DISTINCT FROM 'LF_EXECUTION_FACTS_V1'
      OR rb->>'outcome' IS DISTINCT FROM 'RESOLVED'
      OR rb->>'execution_id' IS DISTINCT FROM p_execution_id
      OR rb->>'stage' IS DISTINCT FROM ctx#>>'{stage,lifecycle_stage}'
      OR jsonb_typeof(rb->'resolved') IS DISTINCT FROM 'object'
     THEN reason0:='FACT_MATERIAL_READBACK_UNAVAILABLE';
     ELSE
      FOR kv IN SELECT key,value FROM jsonb_each(d->'fact_resolver_refs') LOOP
       IF jsonb_typeof(kv.value) IS DISTINCT FROM 'string' OR nullif(btrim(kv.value#>>'{}'),'') IS NULL THEN
        reason0:='FACT_MATERIAL_MAPPING_INVALID';EXIT;
       ELSIF kv.key='contract_input_shape_valid' THEN
        -- Only the provider's three logical inputs are supported here.
        -- The live step declaration must match; no inference from field names.
        shape_oid:=to_regprocedure('private.lf_harness_contract_input_shape_v1(jsonb,jsonb,jsonb)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_contract_input_shape_v1#resolved/contract_input_shape_valid'
        OR shape_oid IS NULL
        OR d#>>'{fact_resolver_definition_sha256,contract_input_shape_valid}' IS DISTINCT FROM
           encode(sha256(convert_to(pg_get_functiondef(shape_oid),'UTF8')),'hex')
        THEN reason0:='FACT_MATERIAL_INPUT_RESOLVER_UNVERIFIED';EXIT; END IF;
        SELECT count(*),(jsonb_agg(to_jsonb(s)->'input_required')->0) INTO n,required0
         FROM public.lf_operation_step_contracts s WHERE s.operation_code=ctx->>'operation_code'
          AND s.step_id=p_step_id AND s.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
        IF n<>1 THEN reason0:='FACT_MATERIAL_INPUT_CONTRACT_UNRESOLVED';EXIT; END IF;
        shape0:=private.lf_harness_contract_input_shape_v1(required0,
         '{"sealed_occurrence":"object","operation_revision_pin":"sha256","step_contract_pin":"sha256"}'::jsonb,
         jsonb_build_object('sealed_occurrence',o,'operation_revision_pin',b->'operation_revision_sha256',
                            'step_contract_pin',b->'step_contract_sha256'));
        IF shape0 IS NULL THEN reason0:='FACT_MATERIAL_INPUT_CONTRACT_UNSUPPORTED';EXIT; END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT; END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',shape0));
       ELSIF kv.key='operation_effect_mode_contract_valid' THEN
        mode_oid:=to_regprocedure('private.lf_harness_no_effect_mode_contract_v1(jsonb,jsonb,boolean,text)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_no_effect_mode_contract_v1#resolved/operation_effect_mode_contract_valid'
        OR mode_oid IS NULL
        OR d#>>'{fact_resolver_definition_sha256,operation_effect_mode_contract_valid}' IS DISTINCT FROM
           encode(sha256(convert_to(pg_get_functiondef(mode_oid),'UTF8')),'hex')
        THEN reason0:='FACT_MATERIAL_EFFECT_RESOLVER_UNVERIFIED';EXIT; END IF;
        SELECT count(*),(jsonb_agg(to_jsonb(c))->0) INTO n,contract0
         FROM public.lf_operation_contracts c
         WHERE c.operation_code=ctx->>'operation_code'
           AND c.contract_code=ctx#>>'{harness,lifecycle_contract_code}'
           AND c.contract_sha=b->>'operation_contract_sha256'
           AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
        IF n<>1 THEN reason0:='FACT_MATERIAL_EFFECT_CONTRACT_UNRESOLVED';EXIT; END IF;
        SELECT count(*),bool_or(s.effect_stage) INTO n,stage_effect0
         FROM private.lf_lifecycle_stages_v1 s WHERE s.stage=ctx#>>'{stage,lifecycle_stage}';
        IF n<>1 THEN reason0:='FACT_MATERIAL_EFFECT_STAGE_UNRESOLVED';EXIT; END IF;
        mode0:=private.lf_harness_no_effect_mode_contract_v1(
         contract0->'allowed',contract0->'blocked',stage_effect0,o->>'effect_scope');
        IF mode0 IS NULL THEN reason0:='FACT_MATERIAL_EFFECT_CONTRACT_UNSUPPORTED';EXIT; END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT; END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',mode0));
       ELSIF kv.key='contract_version_compatibility_valid' THEN
        resolver_oid0:=to_regprocedure('private.lf_harness_contract_version_transition_v1(jsonb,jsonb,jsonb)');
        IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_contract_version_transition_v1#resolved/'||kv.key
         OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
           encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
        THEN reason0:='FACT_MATERIAL_VERSION_RESOLVER_UNVERIFIED';EXIT;END IF;
        SELECT count(*),jsonb_agg(to_jsonb(x))->0 INTO n,contract0 FROM public.lf_operation_contracts x
         WHERE x.operation_code=ctx->>'operation_code' AND x.contract_code=ctx#>>'{harness,lifecycle_contract_code}'
          AND x.contract_sha=b->>'operation_contract_sha256' AND x.status='ACTIVE';
        IF n<>1 THEN reason0:='FACT_MATERIAL_VERSION_CURRENT_UNRESOLVED';EXIT;END IF;
        SELECT count(*),jsonb_agg(to_jsonb(x))->0 INTO n,prior_contract0 FROM public.lf_operation_contracts x
         WHERE x.operation_code=ctx->>'operation_code' AND x.contract_code=contract0#>>'{allowed,lifecycle,predecessor,contract_code}'
          AND x.status='SUPERSEDED';
        IF n<>1 THEN reason0:='FACT_MATERIAL_VERSION_PREDECESSOR_UNRESOLVED';EXIT;END IF;
        continuity0:=public.lf_execution_continuation_decide_v1(p_execution_id);
        IF continuity0->>'execution_id' IS DISTINCT FROM p_execution_id THEN reason0:='FACT_MATERIAL_VERSION_CONTINUATION_UNVERIFIED';EXIT;END IF;
        value0:=private.lf_harness_contract_version_transition_v1(prior_contract0,contract0,continuity0);
        IF value0 IS NULL THEN reason0:='FACT_MATERIAL_VERSION_VALUE_UNDETERMINED';EXIT;END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',value0));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
          'predecessor_contract_sha256',prior_contract0->>'contract_sha','current_contract_sha256',contract0->>'contract_sha',
          'continuation_sha256',private.lf_sha256_jsonb_v1(continuity0)));
       ELSIF kv.key IN ('contract_required_output_valid','contract_canonical_vocabulary_and_binding_valid',
                            'contract_structured_output_quality_separated') THEN
        -- Resolve post-production facts from a distinct, earlier calculation.
        -- The declaration names the predecessor action, never an occurrence ID.
        source_action0:=d->>'source_action';
        IF source_action0 IS NULL OR source_action0=p_event OR NOT EXISTS(
          SELECT 1 FROM private.lf_harness_event_map_v1 x WHERE x.harness_event=source_action0)
        THEN reason0:='FACT_MATERIAL_PREDECESSOR_ACTION_UNDECLARED';EXIT;END IF;
        SELECT count(*),min(x.receipt_sha256) INTO source_count0,source_sha0
         FROM private.lf_execution_transition_receipts_v1 x
         WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=source_action0
          AND x.seq<pr.seq AND x.decision_material#>>'{occurrence_binding,phase}'='REUSED'
          AND x.normative_status IN ('CALCULATED_COMPLIANT','VIOLATION')
          AND x.occurrence->>'operation_revision_sha256'=b->>'operation_revision_sha256'
          AND x.occurrence->>'step_contract_sha256'=b->>'step_contract_sha256';
        IF source_count0<>1 THEN reason0:='FACT_MATERIAL_PREDECESSOR_UNRESOLVED';EXIT;END IF;
        SELECT x.* INTO STRICT source0 FROM private.lf_execution_transition_receipts_v1 x
         WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id AND x.event=source_action0 AND x.receipt_sha256=source_sha0;
        boundary0:=private.lf_harness_contract_boundary_readback_v1(p_execution_id,p_step_id,source_action0,source_sha0);
        IF boundary0 IS NULL THEN reason0:='FACT_MATERIAL_PREDECESSOR_READBACK_UNVERIFIED';EXIT;END IF;
        proof0:=source0.decision_material#>'{normative_direct,producer_binding_receipts,0}';
        IF kv.key='contract_required_output_valid' THEN
         resolver_oid0:=to_regprocedure('private.lf_harness_required_output_v1(jsonb,jsonb)');
         IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_required_output_v1#resolved/'||kv.key
           OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
             encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         THEN reason0:='FACT_MATERIAL_POST_OUTPUT_RESOLVER_UNVERIFIED';EXIT;END IF;
         ledger_parts0:=regexp_match(proof0->>'ledger_ref','^supabase://private/lf_evidence_ledger_v1/([0-9a-f-]{36})#([0-9a-f]{64})$');
         IF ledger_parts0 IS NULL THEN reason0:='FACT_MATERIAL_PREDECESSOR_LEDGER_UNRESOLVED';EXIT;END IF;
         SELECT x.receipt_payload->'normative_fact_material' INTO ledger0 FROM private.lf_evidence_ledger_v1 x
          WHERE x.receipt_id=ledger_parts0[1]::uuid AND x.receipt_sha256=ledger_parts0[2]
           AND x.execution_id=p_execution_id AND x.subject_sha256=proof0->>'subject_sha256';
         IF NOT FOUND THEN reason0:='FACT_MATERIAL_PREDECESSOR_LEDGER_UNRESOLVED';EXIT;END IF;
         SELECT count(*),jsonb_agg(sc.output_payload)->0 INTO n,out_decl0 FROM public.lf_operation_step_contracts sc
          WHERE sc.operation_code=ctx->>'operation_code' AND sc.step_id=p_step_id
           AND sc.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO');
         IF n<>1 THEN reason0:='FACT_MATERIAL_POST_OUTPUT_CONTRACT_UNRESOLVED';EXIT;END IF;
         value0:=private.lf_harness_required_output_v1(out_decl0,
          jsonb_build_object('normative_fact_material',ledger0,'effect_authority',source0.decision_material->'effect_authority'));
        ELSE
         resolver_oid0:=to_regprocedure('private.lf_harness_contract_boundary_readback_v1(text,text,text,text)');
         IF kv.value#>>'{}' IS DISTINCT FROM 'supabase://private/lf_harness_contract_boundary_readback_v1#resolved/'||kv.key
           OR resolver_oid0 IS NULL OR d#>>ARRAY['fact_resolver_definition_sha256',kv.key] IS DISTINCT FROM
             encode(sha256(convert_to(pg_get_functiondef(resolver_oid0),'UTF8')),'hex')
         THEN reason0:='FACT_MATERIAL_POST_BOUNDARY_RESOLVER_UNVERIFIED';EXIT;END IF;
         value0:=CASE kv.key WHEN 'contract_canonical_vocabulary_and_binding_valid'
           THEN (boundary0->>'event_and_consumer_bound')::boolean
           ELSE (boundary0->>'separate_calculation_observed')::boolean END;
        END IF;
        IF value0 IS NULL THEN reason0:='FACT_MATERIAL_POST_VALUE_UNDETERMINED';EXIT;END IF;
        IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key AND h.tipo_dato='boolean')
        THEN reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;END IF;
        vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',value0));
        source_refs0:=source_refs0||jsonb_build_object(kv.key,jsonb_build_object(
           'transition_receipt_sha256',source_sha0,'ledger_ref',proof0->>'ledger_ref','source_action',source_action0));
       ELSIF rb->'resolved'->kv.key IS NULL OR rb->'resolved'->kv.key='null'::jsonb THEN
        reason0:='FACT_MATERIAL_VALUE_UNDETERMINED';EXIT;
       ELSIF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_hechos h WHERE h.codigo=kv.key
        AND h.tipo_dato='boolean' AND jsonb_typeof(rb->'resolved'->kv.key)='boolean') THEN
        -- This adapter supports boolean facts only. Other types need their
        -- competent producer contract; never guess coercion or semantics.
        reason0:='FACT_MATERIAL_TYPE_UNSUPPORTED';EXIT;
       ELSE vals:=vals||jsonb_build_object(kv.key,jsonb_build_object('resolver_ref',kv.value,'value',rb->'resolved'->kv.key));
       END IF;
      END LOOP;
     END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 IF reason0 IS NOT NULL THEN
  RETURN jsonb_build_object('state','UNDETERMINED','reason',reason0,'material',NULL,
   'persisted',false,'provider_readback_verified',false,'fact_authority_verified',false,'effect_authority',false);
 END IF;
 m:=jsonb_build_object('occurrence',o,'resolver_id',d->>'resolver_id','output_code',p_output_code,
   'producer_revision',b->>'operation_revision_sha256','producer_digest',b->>'producer_definition_sha256','facts',vals);
 IF source_refs0<>'{}'::jsonb THEN m:=m||jsonb_build_object('source_receipts',source_refs0);END IF;
 RETURN jsonb_build_object('state','MATERIAL_PREPARED','material',m,'subject_sha256',private.lf_sha256_jsonb_v1(m),
   'producer_readback_sha256',private.lf_sha256_jsonb_v1(rb),'prepared_receipt_sha256',p_prepared_sha,
   'persisted',false,'provider_readback_verified',false,'fact_authority_verified',false,'effect_authority',false);
END $function$;
CREATE OR REPLACE FUNCTION private.lf_harness_normative_reference_readback_v1(p_execution_id text, p_stage text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE pkg private.lf_execution_pins_v1; op private.lf_execution_pins_v1; s jsonb; scope0 jsonb; rr jsonb; r jsonb; st record;
BEGIN
 pkg:=private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL');
 op:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 s:=pkg.pin_payload->'normative_reference_snapshot';
 IF jsonb_typeof(s) IS DISTINCT FROM 'object' THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_SNAPSHOT_MISSING','effect_authority',false); END IF;
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=p_stage;
 IF pkg.pin_payload->>'normative_reference_snapshot_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(s)
 OR s->>'state' IS DISTINCT FROM 'CAPTURED_REFERENCES'
 OR s->>'package_hash' IS DISTINCT FROM pkg.pin_sha256
 OR s->>'package_hash' IS DISTINCT FROM private.lf_sha256_jsonb_v1(s->'rules')
 OR s->'at' IS DISTINCT FROM pkg.pin_payload->'at'
 OR s->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR s->>'operation_code' IS DISTINCT FROM op.pin_key
 OR st.effect_stage IS DISTINCT FROM false OR st.normative_basis IS DISTINCT FROM 'PINNED'
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_IDENTITY_MISMATCH','effect_authority',false); END IF;
 scope0:=s->'scopes'->p_stage;
 IF jsonb_typeof(scope0->'manifest') IS DISTINCT FROM 'object'
 OR scope0#>>'{manifest,node_ref}' IS DISTINCT FROM st.nucleo_nodo
 OR scope0#>'{manifest,context}' IS DISTINCT FROM '{}'::jsonb
 OR scope0->>'digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(scope0->'manifest')
 THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_SCOPE_MISSING','effect_authority',false); END IF;
 rr:=plataforma.nucleo_consumo_paquete_releer_v1(scope0->'manifest',scope0->>'digest');
 IF rr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES' THEN
  RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_UNREPLAYABLE','effect_authority',false); END IF;
 FOR r IN SELECT value FROM jsonb_array_elements(scope0#>'{manifest,rules}') LOOP
  IF (s#>ARRAY['rules',r->>'rule_code','version']) IS DISTINCT FROM r->'revision'
   OR (s#>>ARRAY['rules',r->>'rule_code','hash']) IS DISTINCT FROM r->>'digest'
  THEN RETURN jsonb_build_object('state','UNDETERMINED','reason','PINNED_NORMATIVE_REFERENCE_RULE_MISMATCH','effect_authority',false); END IF;
 END LOOP;
 RETURN jsonb_build_object('state','PINNED_REFERENCES_RESOLVED','stage',p_stage,
  'snapshot_sha256',pkg.pin_payload->>'normative_reference_snapshot_sha256',
  'manifest',scope0->'manifest','digest',scope0->>'digest','historical_readback',rr,
  'effect_authority',false,'normative_calculated',false);
END $function$;
CREATE OR REPLACE FUNCTION private.lf_harness_normative_calculate_pinned_v1(p_execution_id text, p_stage text, p_context jsonb, p_occurrence jsonb, p_receipt_ids jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ref0 jsonb; m jsonb; pkg jsonb; calc jsonb; rr jsonb; expected jsonb; observed jsonb; evidence jsonb; material0 jsonb;
 op private.lf_execution_pins_v1; steps private.lf_execution_pins_v1;
 e public.lf_operation_execution%ROWTYPE; event0 record; n int;
BEGIN
 ref0:=private.lf_harness_normative_reference_readback_v1(p_execution_id,p_stage);
 IF ref0->>'state' IS DISTINCT FROM 'PINNED_REFERENCES_RESOLVED' THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason',ref0->>'reason','basis','PINNED','effect_authority',false);
 END IF;
 m:=ref0->'manifest';
 op:=private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION');
 steps:=private.lf_execution_pin_current_v1(p_execution_id,'STEP_CONTRACT_SET');
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM op.pin_key
 OR jsonb_typeof(p_context) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_occurrence) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_receipt_ids) IS DISTINCT FROM 'array'
 OR p_context->>'operation_code' IS DISTINCT FROM op.pin_key
 OR p_context->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR p_context->>'lifecycle_stage' IS DISTINCT FROM p_stage
 OR p_context->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
 OR p_context->>'domain' IS DISTINCT FROM m->>'domain'
 OR p_occurrence->>'execution_id' IS DISTINCT FROM p_execution_id
 OR p_occurrence->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_OCCURRENCE_BINDING_V1'
 OR p_occurrence->>'operation_revision_sha256' IS DISTINCT FROM op.pin_sha256
 OR p_occurrence->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
 OR p_occurrence->>'domain' IS DISTINCT FROM p_context->>'domain'
 OR p_occurrence->>'event_contract_ref' IS DISTINCT FROM p_context->>'event_contract_ref'
 OR p_occurrence->>'event_contract_sha256' IS DISTINCT FROM p_context->>'event_contract_sha256'
 OR p_occurrence->'event_contract_version' IS DISTINCT FROM p_context->'event_contract_version'
 OR p_occurrence->>'harness_action' IS DISTINCT FROM p_context->>'harness_action'
 OR p_context->>'occurrence_schema_version' IS DISTINCT FROM p_occurrence->>'schema_version'
 OR coalesce(p_occurrence->>'step_contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR steps.pin_payload#>>ARRAY['steps',p_occurrence->>'step_id'] IS DISTINCT FROM p_occurrence->>'step_contract_sha256'
 OR private.lf_step_stage_v1(e.operation_code,p_occurrence->>'step_id') IS DISTINCT FROM p_stage
 OR NOT private.lf_recorder_revision_matches_v1(p_execution_id,op.pin_sha256,public.lf_operation_revision_sha256_v1(e.operation_code))
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_CONTEXT_MISMATCH',
   'basis','PINNED','effect_authority',false); END IF;
 -- Current source is used only to verify the exact operation revision, never
 -- as a normative substitute. Archive-only context remains explicitly unknown.
 SELECT count(*),min(ev.value->>'event_code') AS event_code INTO event0
 FROM public.lf_operation_contracts c
 CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(c.allowed#>'{lifecycle,events}')='array'
   THEN c.allowed#>'{lifecycle,events}' ELSE '[]'::jsonb END) ev(value)
 WHERE c.operation_code=e.operation_code AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
 AND c.allowed#>>'{lifecycle,domain}'=p_context->>'domain'
 AND ev.value->>'step_id'=p_occurrence->>'step_id'
 AND ev.value->>'harness_action'=p_occurrence->>'harness_action'
 AND ev.value->>'step_contract_sha256'=p_occurrence->>'step_contract_sha256'
 AND ev.value->>'event_contract_sha256'=p_occurrence->>'event_contract_sha256'
 AND ('supabase://private/lf_event_type_contracts_v2/'||(ev.value->>'event_code'))=p_occurrence->>'event_contract_ref';
 IF event0.count<>1 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_EVENT_UNATTESTED',
  'basis','PINNED','effect_authority',false); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('rule_code',r->'rule_code','revision',r->'revision','digest',r->'digest',
  'parameter_refs',r->'parameter_refs') ORDER BY r->>'rule_code'),'[]'::jsonb)
 INTO expected FROM jsonb_array_elements(m->'rules') r;
 pkg:=plataforma.nucleo_consumo_paquete_v1(m->>'node_ref',(m->>'at_utc')::timestamptz,p_context);
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED'
 OR pkg#>>'{manifest,node_ref}' IS DISTINCT FROM m->>'node_ref'
 OR pkg#>>'{manifest,at_utc}' IS DISTINCT FROM m->>'at_utc'
 OR pkg#>'{manifest,context}' IS DISTINCT FROM p_context
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_PACKAGE_UNAVAILABLE',
  'basis','PINNED','effect_authority',false); END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('rule_code',r->'rule_code','revision',r->'revision','digest',r->'digest',
  'parameter_refs',r->'parameter_refs') ORDER BY r->>'rule_code'),'[]'::jsonb)
 INTO observed FROM jsonb_array_elements(pkg#>'{manifest,rules}') r;
 IF expected IS DISTINCT FROM observed THEN RETURN jsonb_build_object('status','UNDETERMINED',
  'reason','PINNED_NORMATIVE_REFERENCE_DRIFT','basis','PINNED','effect_authority',false); END IF;
 -- Never accept caller facts on the pinned path. Use the same trusted
 -- observation reader as CURRENT, against the historically resolved manifest.
 IF p_receipt_ids='[]'::jsonb THEN
  evidence:=jsonb_build_object('status','UNDETERMINED','observations','[]'::jsonb,'effect_authority',false);
 ELSIF to_regprocedure('private.lf_normative_observations_readback_v1(jsonb,jsonb,jsonb)') IS NULL THEN
  RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_OBSERVATION_READER_UNAVAILABLE','basis','PINNED','effect_authority',false);
 ELSE
  evidence:=private.lf_normative_observations_readback_v1(pkg->'manifest',p_occurrence,p_receipt_ids);
  IF evidence->>'status' IS DISTINCT FROM 'OBSERVATIONS_READBACK'
    OR jsonb_typeof(evidence->'observations') IS DISTINCT FROM 'array' OR evidence->'observations'='[]'::jsonb
  THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_EVIDENCE_UNRESOLVED','basis','PINNED','effect_authority',false); END IF;
 END IF;
 calc:=plataforma.nucleo_consumo_decision_calcular_v1(m->>'node_ref',(m->>'at_utc')::timestamptz,p_context,p_occurrence,evidence->'observations');
 IF calc->>'package_digest' IS DISTINCT FROM pkg->>'digest'
 OR calc->'manifest' IS DISTINCT FROM pkg->'manifest'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_CALCULATION_DRIFT',
  'basis','PINNED','effect_authority',false); END IF;
 rr:=plataforma.nucleo_consumo_paquete_releer_v1(calc->'manifest',calc->>'package_digest');
 IF rr->>'status' IS DISTINCT FROM 'REPLAYABLE_REFERENCES'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_NORMATIVE_PACKAGE_UNREPLAYABLE',
  'basis','PINNED','effect_authority',false); END IF;
 IF calc->>'status'='CALCULATED_COMPLIANT' AND evidence->>'status' IS DISTINCT FROM 'OBSERVATIONS_READBACK'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','PINNED_EVIDENCE_UNRESOLVED','basis','PINNED','effect_authority',false); END IF;
 material0:=jsonb_build_object('occurrence',p_occurrence,'stage_context',p_context,'calculation',calc,
  'historical_readback',rr,'observation_readback',evidence,'status',calc->>'status','effect_authority',false);
 RETURN jsonb_build_object('observation_readback',evidence,'evidence_registered',false,
  'evidence_material',material0,'evidence_material_sha256',private.lf_sha256_jsonb_v1(material0),
  'status',calc->>'status','basis','PINNED','reference_snapshot_sha256',ref0->>'snapshot_sha256',
  'calculation',calc,'historical_readback',rr,'occurrence_authority_verified',false,'fact_authority_verified',false,'effect_authority',false);
END $function$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_eval_v1(c jsonb, e jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE a jsonb; b jsonb; v jsonb; x numeric; y numeric; d numeric; it jsonb;
BEGIN
  IF c IS NULL OR jsonb_typeof(c) <> 'object' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NODO_INVALIDO: %', c; END IF;
  IF c ? 'lit' THEN RETURN c->'lit'; END IF;
  IF c ? 'param' THEN
    v := to_jsonb(plataforma.nucleo_param_valor_v1(c->>'param'));
    IF v IS NULL OR v = 'null'::jsonb THEN RAISE EXCEPTION 'NUCLEO_EVAL_PARAM_INEXISTENTE: %', c->>'param'; END IF;
    RETURN CASE WHEN (v #>> '{}') ~ '^-?[0-9]+(\.[0-9]+)?$' THEN to_jsonb((v #>> '{}')::numeric) ELSE v END;
  END IF;
  IF c ? 'hecho' THEN
    v := e->(c->>'hecho');
    IF v IS NULL THEN RAISE EXCEPTION 'NUCLEO_EVAL_HECHO_SIN_VALOR: %', c->>'hecho'; END IF;
    IF jsonb_typeof(v) = 'object' AND v ? 'param' THEN
      RETURN to_jsonb(plataforma.nucleo_param_valor_v1(v->>'param')::numeric + COALESCE((v->>'mas')::numeric, 0));
    END IF;
    RETURN v;
  END IF;
  IF c->>'op' IS NULL OR c->>'op' NOT IN ('y','o','no','=','!=','>','>=','<','<=','+','-','*','/','max','min','suma','redondeo') THEN
    RAISE EXCEPTION 'NUCLEO_EVAL_OPERADOR_INVALIDO: %', c->>'op';
  END IF;
  IF c->>'op' = 'no' THEN RETURN to_jsonb(NOT (plataforma.nucleo_eval_v1(c->'izq', e))::text::boolean); END IF;
  -- Cálculo: suma de una lista (opcionalmente de un campo de cada elemento)
  IF c->>'op' = 'suma' THEN
    a := plataforma.nucleo_eval_v1(c->'lista', e);
    IF jsonb_typeof(a) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'NUCLEO_EVAL_LISTA_INVALIDA: %', a; END IF;
    x := 0;
    FOR it IN SELECT value FROM jsonb_array_elements(a) LOOP
      v := CASE WHEN c ? 'campo' THEN it->(c->>'campo') ELSE it END;
      IF jsonb_typeof(v) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: % en la lista', coalesce(v::text, 'ausente'); END IF;
      x := x + (v #>> '{}')::numeric;
    END LOOP;
    RETURN to_jsonb(x);
  END IF;
  a := plataforma.nucleo_eval_v1(c->'izq', e);
  -- Cálculo: redondeo a los decimales indicados por un parámetro
  IF c->>'op' = 'redondeo' THEN
    b := plataforma.nucleo_eval_v1(c->'decimales', e);
    IF jsonb_typeof(a) IS DISTINCT FROM 'number' THEN RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: %', a; END IF;
    IF jsonb_typeof(b) IS DISTINCT FROM 'number' OR (b #>> '{}')::numeric NOT BETWEEN 0 AND 10
       OR (b #>> '{}')::numeric <> trunc((b #>> '{}')::numeric) THEN
      RAISE EXCEPTION 'NUCLEO_EVAL_DECIMALES_INVALIDOS: %', b;
    END IF;
    x := (a #>> '{}')::numeric; d := power(10::numeric, (b #>> '{}')::int);
    RETURN to_jsonb(round(CASE c->>'modo' WHEN 'piso' THEN floor(x * d) / d WHEN 'techo' THEN ceil(x * d) / d ELSE round(x, (b #>> '{}')::int) END, (b #>> '{}')::int));
  END IF;
  b := plataforma.nucleo_eval_v1(c->'der', e);
  IF c->>'op' IN ('+','-','*','/','max','min') THEN
    IF jsonb_typeof(a) IS DISTINCT FROM 'number' OR jsonb_typeof(b) IS DISTINCT FROM 'number' THEN
      RAISE EXCEPTION 'NUCLEO_EVAL_NO_NUMERICO: % % %', a, c->>'op', b;
    END IF;
    x := (a #>> '{}')::numeric; y := (b #>> '{}')::numeric;
    IF c->>'op' = '/' AND y = 0 THEN RAISE EXCEPTION 'NUCLEO_EVAL_DIVISION_CERO: % / 0', x; END IF;
    RETURN to_jsonb(CASE c->>'op' WHEN '+' THEN x + y WHEN '-' THEN x - y WHEN '*' THEN x * y WHEN '/' THEN x / y
                                  WHEN 'max' THEN greatest(x, y) ELSE least(x, y) END);
  END IF;
  RETURN to_jsonb(CASE c->>'op'
    WHEN 'y'  THEN a::text::boolean AND b::text::boolean
    WHEN 'o'  THEN a::text::boolean OR b::text::boolean
    WHEN '='  THEN a = b
    WHEN '!=' THEN a <> b
    WHEN '>'  THEN (a #>> '{}')::numeric >  (b #>> '{}')::numeric
    WHEN '>=' THEN (a #>> '{}')::numeric >= (b #>> '{}')::numeric
    WHEN '<'  THEN (a #>> '{}')::numeric <  (b #>> '{}')::numeric
    WHEN '<=' THEN (a #>> '{}')::numeric <= (b #>> '{}')::numeric
    END);
END $function$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_condicion_parametros_fijados_v1(c jsonb, p_refs jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE k text;ref text;scope0 text;key0 text;pr jsonb;value0 text;v jsonb;out0 jsonb:=c;ts timestamptz;
BEGIN
 IF jsonb_typeof(c) IS DISTINCT FROM 'object' OR jsonb_typeof(p_refs) IS DISTINCT FROM 'object'
 THEN RAISE EXCEPTION 'NUCLEO_HISTORICAL_BINDING_INVALID';END IF;
 IF c ? 'lit' OR c ? 'hecho' THEN RETURN c;END IF;
 IF c ? 'param' THEN
  ref:=c->>'param';scope0:=split_part(ref,'.',1);key0:=substr(ref,length(scope0)+2);pr:=p_refs->ref;
  IF jsonb_typeof(pr) IS DISTINCT FROM 'object' OR pr->>'domain' IS DISTINCT FROM 'plataforma'
    OR pr->>'scope' IS DISTINCT FROM scope0 OR pr->>'config_key' IS DISTINCT FROM key0
    OR NOT coalesce(pr->>'digest' ~ '^[a-f0-9]{64}$',false) OR nullif(pr->>'valid_from','') IS NULL
  THEN RAISE EXCEPTION 'NUCLEO_HISTORICAL_PARAM_REF_REQUIRED: %',ref;END IF;
  ts:=(pr->>'valid_from')::timestamptz;
  IF plataforma.nucleo_parametro_historico_ref_v1(scope0,key0,ts,pr->>'digest') IS NULL
  THEN RAISE EXCEPTION 'NUCLEO_HISTORICAL_PARAM_DIGEST_MISMATCH: %',ref;END IF;
  SELECT config_value INTO STRICT value0 FROM plataforma.config_global
    WHERE scope=scope0 AND config_key=key0 AND valid_from=ts;
  v:=to_jsonb(value0);
  v:=CASE WHEN (v #>> '{}') ~ '^-?[0-9]+(\.[0-9]+)?$' THEN to_jsonb((v #>> '{}')::numeric) ELSE v END;
  RETURN jsonb_build_object('lit',v);
 END IF;
 FOREACH k IN ARRAY ARRAY['izq','der','lista','decimales'] LOOP
  IF c ? k THEN out0:=jsonb_set(out0,ARRAY[k],plataforma.nucleo_condicion_parametros_fijados_v1(c->k,p_refs));END IF;
 END LOOP;
 RETURN out0;
END $function$;
CREATE OR REPLACE FUNCTION plataforma.nucleo_consumo_decision_calcular_v1(p_nodo text, p_fecha timestamp with time zone, p_contexto jsonb, p_ocurrencia jsonb, p_observaciones jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'plataforma'
AS $function$
DECLARE pkg jsonb;m jsonb;h text;item0 jsonb;g jsonb;d jsonb;sub0 jsonb;facts jsonb;obs jsonb;v jsonb;fact text;typ text;
 groups0 jsonb:='[]';due0 int:=0;unknown0 int:=0;viol0 int:=0;notdue0 int:=0;st text;res jsonb;cnt int;
BEGIN
 IF jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' OR jsonb_typeof(p_ocurrencia) IS DISTINCT FROM 'object'
 OR jsonb_typeof(p_observaciones) IS DISTINCT FROM 'array' OR p_fecha IS NULL
 OR coalesce(p_ocurrencia->>'request_sha256','') !~ '^[0-9a-f]{64}$'
 OR nullif(btrim(p_ocurrencia->>'execution_id'),'') IS NULL OR nullif(btrim(p_ocurrencia->>'event_id'),'') IS NULL
 OR nullif(btrim(p_ocurrencia->>'authority_receipt_ref'),'') IS NULL
 OR p_ocurrencia->>'effect_scope' IS DISTINCT FROM p_contexto->>'effect_scope'
 OR p_ocurrencia->>'operation_revision_sha256' IS DISTINCT FROM p_contexto->>'operation_revision_sha256'
 OR p_ocurrencia->>'event_contract_ref' IS DISTINCT FROM p_contexto->>'event_contract_ref'
 THEN RETURN jsonb_build_object('status','UNDETERMINED','reason','OCCURRENCE_BINDING_INVALID','effect_authority',false);END IF;
 pkg:=plataforma.nucleo_consumo_paquete_v1(p_nodo,p_fecha,p_contexto);
 IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' THEN RETURN pkg;END IF;
 m:=pkg->'manifest';h:=pkg->>'digest';
 FOR item0 IN SELECT value FROM jsonb_array_elements(m->'rules') LOOP
  IF item0->>'applicability'='NOT_DUE' THEN notdue0:=notdue0+1;CONTINUE;END IF;
  IF item0->>'applicability' IS DISTINCT FROM 'SELECTED' THEN unknown0:=unknown0+1;END IF;
  d:=plataforma.nucleo_detalle_historico_v1(item0->>'rule_code',(item0->>'revision')::int,item0->>'digest');
  FOR g IN SELECT value FROM jsonb_array_elements(coalesce(item0#>'{disposition,groups}','[]'::jsonb)) LOOP
   IF g->>'disposition'='NOT_DUE' THEN notdue0:=notdue0+1;CONTINUE;END IF;
   IF g->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE' THEN unknown0:=unknown0+1;CONTINUE;END IF;
   due0:=due0+1;st:='UNDETERMINED';facts:='{}';
   SELECT count(*),(jsonb_agg(x.value)->0) INTO cnt,obs FROM jsonb_array_elements(p_observaciones) x
    WHERE x.value->>'rule_code'=item0->>'rule_code' AND x.value->'revision'=item0->'revision'
    AND x.value->>'digest'=item0->>'digest' AND x.value->'condition_path'=g->'condition_path'
    AND x.value->'occurrence'=p_ocurrencia;
   IF cnt=1 AND jsonb_typeof(obs->'facts')='object' AND jsonb_typeof(obs->'evidence_refs')='object' THEN
    facts:=obs->'facts';
    IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(g->'required_facts') required(f)
     LEFT JOIN plataforma.nucleo_hechos nh ON nh.codigo=required.f
     WHERE nh.codigo IS NULL OR facts->required.f IS NULL OR facts->required.f='null'::jsonb
       OR jsonb_typeof(facts->required.f) IS DISTINCT FROM (CASE nh.tipo_dato WHEN 'text' THEN 'string' ELSE nh.tipo_dato END)
       OR nullif(btrim(obs->'evidence_refs'->>required.f),'') IS NULL)
    AND NOT EXISTS(SELECT 1 FROM jsonb_object_keys(facts) f WHERE NOT g->'required_facts' ? f) THEN
     BEGIN
      sub0:=d->'condition'#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path'));
      sub0:=plataforma.nucleo_condicion_parametros_fijados_v1(sub0,item0->'parameter_refs');
      v:=plataforma.nucleo_eval_v1(sub0,facts);
      IF jsonb_typeof(v)='boolean' THEN st:=CASE WHEN v='true'::jsonb THEN 'VIOLATION' ELSE 'GROUP_COMPLIANT' END;END IF;
     EXCEPTION WHEN OTHERS THEN st:='UNDETERMINED';
     END;
    END IF;
   END IF;
   IF st='VIOLATION' THEN viol0:=viol0+1;ELSIF st='UNDETERMINED' THEN unknown0:=unknown0+1;END IF;
   groups0:=groups0||jsonb_build_array(jsonb_build_object('rule_code',item0->>'rule_code','revision',item0->'revision',
     'digest',item0->>'digest','condition_path',g->'condition_path','calculation',st));
  END LOOP;
 END LOOP;
 res:=jsonb_build_object('schema_version','NUCLEO_DECISION_CALCULATION_V1','status',
  CASE WHEN viol0>0 THEN 'VIOLATION' WHEN unknown0>0 OR due0=0 THEN 'UNDETERMINED' ELSE 'CALCULATED_COMPLIANT' END,
  'occurrence',p_ocurrencia,'package_digest',h,'manifest',m,'groups',groups0,'due',due0,
  'unresolved',unknown0,'violations',viol0,'not_due',notdue0,'observations_digest',encode(sha256(convert_to(p_observaciones::text,'UTF8')),'hex'),
  'context_authority_verified',false,'fact_authority_verified',false,'effect_authority',false);
 RETURN res||jsonb_build_object('calculation_digest',encode(sha256(convert_to(res::text,'UTF8')),'hex'));
END $function$;
CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1(p_execution_id text, p_step_id text, p_event text, p_occurrence jsonb DEFAULT '{}'::jsonb, p_facts jsonb DEFAULT '{}'::jsonb, p_evidence_refs jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE live0 jsonb; e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE;
 src private.lf_execution_transition_receipts_v1%ROWTYPE; structural jsonb; ctx jsonb; ctx_sha text;
 occ jsonb; transport jsonb; phase text:='REJECTED'; reason0 text; event0 text; scope0 text;
 ref0 jsonb; ref_text text; parts text[]; ids jsonb:='[]'::jsonb; consumer jsonb; material jsonb;
 nstatus text:='NOT_EVALUATED'; nreason text; codes jsonb; decision text; core jsonb; rsha text;
 producer_proof jsonb; producer_receipts jsonb:='[]'::jsonb;
 ci0 jsonb; ci_context jsonb; ci_at timestamptz; ci_until timestamptz; ci_source jsonb; d07 jsonb; f07 jsonb;
 recorder_enforced boolean; recorder_stack text; recorder_shadow boolean; edge_headers jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
  'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false); END IF;
 -- The caller payload has no occurrence authority. Only this exact envelope
 -- can request an observation; it cannot supply transport, evidence refs or CI assertions.
 recorder_enforced:=coalesce(p_occurrence='{"mode":"ENFORCED"}'::jsonb,false);
 IF recorder_enforced THEN
   GET DIAGNOSTICS recorder_stack = PG_CONTEXT;
   IF split_part(recorder_stack,chr(10),2) !~ '^PL/pgSQL function (public[.])?lf_record_operation_step_core_v1[(]'
      OR e.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
      OR e.manifest->'gate2_auto_materialized' IS DISTINCT FROM 'true'::jsonb
      OR e.manifest->>'governed_caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
      OR p_event NOT IN ('ENTER','RETRY') THEN
     RAISE EXCEPTION 'Use the governed profile recorder for D06 enforcement';
   END IF;
 END IF;
 IF p_facts ? 'recorder_failure' THEN
   GET DIAGNOSTICS recorder_stack = PG_CONTEXT;
   IF split_part(recorder_stack,chr(10),2) !~ '^PL/pgSQL function (public[.])?lf_record_operation_step_core_v1[(]' THEN
     RAISE EXCEPTION 'Use the operation recorder to submit a failed attempt';
   END IF;
 END IF;
 recorder_shadow:=coalesce((recorder_enforced OR p_occurrence='{"mode":"SHADOW"}'::jsonb)
  AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb
  AND jsonb_typeof(p_facts)='object' AND p_facts ? 'evidence_payload'
  AND (p_facts - ARRAY['evidence_payload','recorder_failure'])='{}'::jsonb,false);
 IF jsonb_typeof(coalesce(p_occurrence,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_facts,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_evidence_refs,'{}'::jsonb))<>'object'
 OR octet_length(coalesce(p_occurrence,'{}'::jsonb)::text)>4096
 OR (NOT recorder_shadow AND octet_length(coalesce(p_facts,'{}'::jsonb)::text)>16000)
 OR octet_length(coalesce(p_evidence_refs,'{}'::jsonb)::text)>16000 THEN
  RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
   'decision','BLOCK','codes',jsonb_build_array('LIFECYCLE_DECISION_INPUT_INVALID'),'effect_authority',false); END IF;

 -- The legacy structural gate retains its own database facts. A caller fact, even if
 -- accompanied by a URI, is not admitted to the normative path.
 BEGIN
  structural:=public.lf_execution_step_transition_check_v1(p_execution_id,p_step_id,p_event,'{}'::jsonb);
  SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step_id);
  ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
  ctx_sha:=private.lf_sha256_jsonb_v1(ctx);
  -- P4. Only shape is taken from the incoming payload. No caller-supplied
  -- selector, result or assertion is accepted as a normative fact.
  -- Check the same actual payload under the existing P4 limits. An oversized
  -- recorder observation remains a diagnostic receipt, not a fabricated validation.
  IF recorder_shadow AND octet_length(p_facts::text)>16000 THEN
   live0:=jsonb_build_object('state','SKIPPED','reason','LIFECYCLE_DECISION_INPUT_INVALID',
    'input_sha256',private.lf_sha256_jsonb_v1(p_facts->'evidence_payload'),'effect_authority',false);
  ELSE
   live0:=private.lf_d06_validation_run_v1(p_execution_id,p_step_id,p_event,p_facts->'evidence_payload',structural);
  END IF;
 EXCEPTION WHEN OTHERS THEN
  IF NOT recorder_shadow THEN RAISE; END IF;
  -- Neither a missing context nor an unavailable validator can be treated as a
  -- successful observation. The canonical receipt carries the registered error.
  structural:=coalesce(structural,jsonb_build_object('decision','BLOCK','codes',
   jsonb_build_array('TESTING_OBLIGATIONS_LIVE_ERROR'),'effect_authority',false));
  ctx:=coalesce(ctx,jsonb_build_object('state','UNDETERMINED','code','TESTING_OBLIGATIONS_LIVE_ERROR'));
  ctx_sha:=private.lf_sha256_jsonb_v1(ctx);
  live0:=jsonb_build_object('state','UNVERIFIED','decision','BLOQUEAR','effect_authority',false,
   'sqlstate',SQLSTATE,'validation_report',jsonb_build_object('verdict','FAIL','failure_count',1,
   'failures',jsonb_build_array(jsonb_build_object('domain','d06_observation',
   'code','TESTING_OBLIGATIONS_LIVE_ERROR','action',(SELECT accion FROM plataforma.nucleo_errores
    WHERE codigo='TESTING_OBLIGATIONS_LIVE_ERROR')))));
 END;
 codes:=coalesce(structural->'codes','[]'::jsonb);
 scope0:=CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END;
 transport:=jsonb_build_object('authority_receipt_ref',p_occurrence->>'authority_receipt_ref',
  'request_sha256',p_occurrence->>'request_sha256');
 -- The profile Edge verifies GitHub OIDC. PostgREST authenticates that
 -- service request. Neither the evidence payload nor a historical opener
 -- supplies the identity of this specific RPC.
 IF recorder_shadow AND e.status='IN_PROGRESS'
    AND (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'role')='service_role' THEN
   edge_headers:=nullif(current_setting('request.headers',true),'')::jsonb;
   IF (edge_headers->>'x-lf-oidc-repository')=e.target_repo
      AND (edge_headers->>'x-lf-oidc-run') ~ '^[1-9][0-9]{4,19}$'
      AND (edge_headers->>'x-lf-rpc-sha256') ~ '^[0-9a-f]{64}$' THEN
     transport:=jsonb_build_object('authority_receipt_ref',
       'github-oidc://'||e.target_repo||'/actions/runs/'||(edge_headers->>'x-lf-oidc-run'),
       'request_sha256',edge_headers->>'x-lf-rpc-sha256');
   END IF;
 END IF;
 event0:=nullif(btrim(p_occurrence->>'event_id'),'');
 IF coalesce(transport->>'authority_receipt_ref','') !~ '^github-oidc://[^/]+/[^/]+/actions/runs/[0-9]+$'
 OR coalesce(transport->>'request_sha256','') !~ '^[0-9a-f]{64}$' THEN
  reason0:='NORMATIVE_OCCURRENCE_AUTHORITY_MISSING';
 ELSIF st.stage IS NULL OR ctx->>'state' IS DISTINCT FROM 'PRESENT'
 OR nullif(btrim(ctx->>'domain'),'') IS NULL
 OR ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
 OR ctx#>>'{harness,step_contract_pin_match}'='false'
 OR ctx#>>'{harness,lifecycle_contract_state}' IS DISTINCT FROM 'DECLARED'
 OR coalesce(ctx#>>'{stage,contract_sha256}','') !~ '^[0-9a-f]{64}$'
 OR coalesce(ctx#>>'{event,contract_sha256}','') !~ '^[0-9a-f]{64}$' THEN
  phase:='UNRESOLVED';
  reason0:=coalesce(ctx->'harness'->'codes'->>0,'STAGE_CONTEXT_UNATTESTED');
 ELSIF event0 IS NULL THEN
  IF coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb THEN
   reason0:='NORMATIVE_OCCURRENCE_PREPARE_REQUIRED';
  ELSE
   occ:=jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1','execution_id',p_execution_id,
    'event_id','lf-harness://transition/'||gen_random_uuid()::text,
    'authority_receipt_ref',transport->>'authority_receipt_ref','request_sha256',transport->>'request_sha256',
    'effect_scope',scope0,'operation_revision_sha256',ctx->>'operation_revision_sha256',
    'event_contract_ref',ctx#>>'{event,contract_ref}','event_contract_sha256',ctx#>>'{event,contract_sha256}',
    'event_contract_version',ctx#>'{event,contract_version}','step_id',p_step_id,
    'step_contract_sha256',ctx#>>'{stage,contract_sha256}','harness_action',p_event,'domain',ctx->>'domain');
   phase:=CASE WHEN recorder_shadow THEN 'OBSERVED' ELSE 'PREPARED' END; reason0:='NORMATIVE_EVIDENCE_AWAITED';
  END IF;
 ELSE
  -- Never use a caller-supplied URI as the occurrence authority. Recover only a
  -- proposal sealed by this same append-only decision path, not historical v1 rows.
  SELECT * INTO src FROM private.lf_execution_transition_receipts_v1
   WHERE execution_id=p_execution_id AND step_id=p_step_id AND event=p_event
    AND occurrence->>'event_id'=event0 AND decision_material#>>'{occurrence_binding,phase}'='PREPARED'
   ORDER BY seq LIMIT 1;
  IF NOT FOUND THEN reason0:='NORMATIVE_OCCURRENCE_NOT_PREPARED';
  ELSIF src.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(src.decision_material)
   OR src.decision_material->'occurrence' IS DISTINCT FROM src.occurrence
   OR src.stage_context_sha256 IS DISTINCT FROM ctx_sha
   OR src.stage IS DISTINCT FROM st.stage
   OR src.occurrence->>'effect_scope' IS DISTINCT FROM scope0
   OR src.occurrence->>'operation_revision_sha256' IS DISTINCT FROM ctx->>'operation_revision_sha256'
   OR src.occurrence->>'event_contract_ref' IS DISTINCT FROM ctx#>>'{event,contract_ref}'
   OR src.occurrence->>'harness_action' IS DISTINCT FROM p_event
   THEN reason0:='NORMATIVE_OCCURRENCE_CONTEXT_CHANGED';
  ELSE
   occ:=src.occurrence; phase:='REUSED';
   -- Effect paths may not silently fall back to unbound caller ledger material.
   -- A declaration with no normative outputs may still be evaluated by the
   -- existing calculator with no evidence; it does not gain effect authority.
   IF st.effect_stage AND ctx#>>'{harness,producer_binding,state}' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN
    reason0:='FACT_PRODUCER_UNDECLARED';
   ELSIF st.effect_stage AND coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb
     AND jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}') IS DISTINCT FROM 'array' THEN
    reason0:='FACT_OUTPUT_UNDECLARED';
   ELSIF (CASE WHEN jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}')='array'
        THEN jsonb_array_length(ctx#>'{harness,producer_binding,normative_outputs}')>0 ELSE false END)
     AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb THEN
    reason0:='FACT_OUTPUT_EVIDENCE_MISSING';
   END IF;
   FOR ref0 IN SELECT value FROM jsonb_each(coalesce(p_evidence_refs,'{}'::jsonb)) LOOP
    EXIT WHEN reason0 IS NOT NULL;
    IF jsonb_typeof(ref0) IS DISTINCT FROM 'string' THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    ref_text:=ref0#>>'{}';
    parts:=regexp_match(ref_text,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF parts IS NULL THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid
     AND l.execution_id=p_execution_id AND l.receipt_sha256=parts[2]) THEN
     reason0:='NORMATIVE_LEDGER_REF_UNRESOLVED'; EXIT; END IF;
    IF NOT ids ? parts[1] THEN
     -- New declared producer outputs require exact material readback, before
     -- their ledger subjects can participate in the existing normative calculator.
     -- No declaration/receipt can remove the effect hold below.
     IF ctx#>'{harness,producer_binding,normative_outputs}' IS NOT NULL
       AND ctx#>'{harness,producer_binding,normative_outputs}' IS DISTINCT FROM 'null'::jsonb THEN
      producer_proof:=private.lf_harness_fact_receipt_binding_v1(
        p_execution_id,p_step_id,p_event,src.receipt_sha256,ref_text);
      producer_receipts:=producer_receipts||jsonb_build_array(producer_proof);
      IF producer_proof->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND' THEN
       reason0:=coalesce(producer_proof->>'reason','FACT_PRODUCER_MATERIAL_UNVERIFIED');EXIT;
      END IF;
     END IF;
     ids:=ids||jsonb_build_array(parts[1]);
    END IF;
   END LOOP;
   IF reason0 IS NOT NULL THEN phase:='REJECTED';
   ELSIF live0#>>'{validation_report,verdict}'='FAIL' THEN
    reason0:='DETERMINISTIC_LAYER_FAILED';
   ELSIF st.normative_basis IS DISTINCT FROM 'CURRENT' AND
    (st.normative_basis IS DISTINCT FROM 'PINNED' OR st.effect_stage IS DISTINCT FROM false
     OR occ->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
     OR to_regprocedure('private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb)') IS NULL)
   THEN reason0:='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE';
   ELSE
    IF st.normative_basis='PINNED' THEN
     consumer:=private.lf_harness_normative_calculate_pinned_v1(p_execution_id,st.stage,
      jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
       'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
       'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
       'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
       'occurrence_schema_version',occ->'schema_version'),occ,ids);
    ELSE
    consumer:=private.lf_normative_consume_receipts_current_v1(
      jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
       'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
       'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,ids);
    END IF;
    nstatus:=coalesce(consumer->>'status','UNDETERMINED'); reason0:=consumer->>'reason';
    IF consumer ? 'evidence_material' THEN
     IF consumer->>'evidence_material_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(consumer->'evidence_material') THEN
      nstatus:='UNDETERMINED'; reason0:='NORMATIVE_EVIDENCE_MATERIAL_DIGEST_MISMATCH';
     ELSE material:=consumer->'evidence_material'; END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 nreason:=reason0;
 IF phase='REJECTED' THEN codes:=codes||to_jsonb(coalesce(reason0,'NORMATIVE_OCCURRENCE_REJECTED')); END IF;
 IF nstatus='VIOLATION' THEN codes:=codes||'"LIFECYCLE_NORMATIVE_VIOLATION_DIRECT"'; END IF;
 IF st.effect_stage THEN
  IF nstatus IS DISTINCT FROM 'CALCULATED_COMPLIANT' THEN
   codes:=codes||to_jsonb('LIFECYCLE_NORMATIVE_NOT_COMPLIANT_AT_EFFECT:'||coalesce(nreason,nstatus)); END IF;
  -- A sealed proposal and a calculation are not the event/producer/PEP authority.
  -- Do not enable the effect before the existing authorized producer and writer are linked.
  codes:=codes||'"LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED"';
 END IF;
 decision:=CASE WHEN jsonb_array_length(codes)>0 OR structural->>'decision'='BLOCK' THEN 'BLOCK'
  ELSE coalesce(structural->>'decision','BLOCK') END;
 -- P3b: the existing server re-reads the same run at each dispatch tick.
 -- A previous receipt pins the run and budget; omission is not a bypass.
 IF occ IS NOT NULL AND phase IN ('PREPARED','REUSED') THEN
   ci_source:=private.lf_d06_ci_observation_readback_v1(p_execution_id,p_step_id,p_facts->'d06_ci_server');
   IF ci_source->>'state'<>'NOT_APPLICABLE' THEN
    ci_at:=clock_timestamp();ci_until:=coalesce((ci_source->>'deadline')::timestamptz,ci_at);
    ci_context:=jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
      'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
      'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
      'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
      'occurrence_schema_version',occ->'schema_version');
    ci0:=private.lf_d06_transition_ci_v1(ci_context,ci_source,ci_at,ci_until,decision);
    IF ci_source ? 'successor' THEN
      ci0:=(ci0-'receipt_sha256')||jsonb_build_object('successor',ci_source->'successor');
      ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
    END IF;
    decision:=ci0->>'transition_decision';
    -- The existing recorder owns the owner-order and terminal disposition.
    -- No caller fact can choose a lane, allocate an attempt or attest a BLOCK.
    IF decision<>'BLOCK' AND occ->>'effect_scope'='NO_EFFECT' THEN
      d07:=private.lf_d07_ci_owner_order_v1(p_execution_id,p_step_id,occ,ci0,ci_at);
      IF d07->>'state'='BLOCKED' THEN
        f07:=coalesce(ci0#>'{validation_report,failures}','[]'::jsonb)||
          jsonb_build_array(jsonb_build_object('domain','d07_recovery','code',d07->>'code','action',d07->>'action'));
        ci0:=(ci0-'receipt_sha256')||jsonb_build_object('decision','BLOQUEAR','transition_decision','BLOCK',
          'wait',NULL,'repair',NULL,'validation_report',jsonb_build_object('verdict','FAIL','failures',f07,'failure_count',jsonb_array_length(f07)));
        ci0:=ci0||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci0));
        decision:='BLOCK'; codes:=codes||to_jsonb(d07->>'code');
      END IF;
    END IF;
   END IF;
 END IF;
 -- Preserve D07's canonical terminal BLOCK and all CI material. P4
 -- never creates a CI repair order or a second wait/retry schedule.
 IF live0#>>'{validation_report,verdict}'='FAIL' THEN
   codes:=codes||(SELECT jsonb_agg(f->'code' ORDER BY n)
     FROM jsonb_array_elements(live0#>'{validation_report,failures}') WITH ORDINALITY x(f,n));
   decision:=CASE WHEN decision='BLOCK' OR live0->>'decision'='BLOQUEAR' THEN 'BLOCK' ELSE 'REPAIR' END;
 END IF;
 -- BEGIN RECORDER FAILURE
 IF recorder_shadow AND p_facts ? 'recorder_failure' THEN
   codes:=codes||jsonb_build_array(p_facts->>'recorder_failure');
   decision:='BLOCK';
 END IF;
 -- END RECORDER FAILURE
 core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'step_id',p_step_id,'stage',st.stage,'event',p_event,'decision',decision,'codes',codes,
  'structural',jsonb_build_object('decision',structural->>'decision','receipt_sha256',structural->>'receipt_sha256'),
  'authorization_guidance',structural->'authorization_guidance',
  'stage_context',jsonb_build_object('state',ctx->>'state','code',ctx->>'code','domain',ctx->>'domain',
    'operation_revision_sha256',ctx->>'operation_revision_sha256','event',ctx->'event','harness',ctx->'harness','sha256',ctx_sha),
  'occurrence',occ,'transport',transport,
  'occurrence_binding',jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'phase',phase,'source_receipt_sha256',CASE WHEN phase='REUSED' THEN src.receipt_sha256 END,
    'occurrence_authority_verified',false,'fact_authority_verified',false),
  'normative_direct',jsonb_build_object('status',nstatus,'reason',nreason,
    'producer_binding_receipts',producer_receipts,
    'observations',jsonb_array_length(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)),
    'calculation_digest',consumer#>>'{calculation,calculation_digest}','package_digest',consumer#>>'{calculation,package_digest}',
    'receipt_ids',ids,'evidence_material_sha256',CASE WHEN material IS NOT NULL THEN consumer->>'evidence_material_sha256' END,
    'evidence_registered',false,'caller_facts_used',false),
  'normative_evidence_material',material,'effect_authority',false);
 IF live0 IS NOT NULL AND (recorder_shadow OR live0->>'state' IS DISTINCT FROM 'SKIPPED') THEN core:=core||jsonb_build_object('live_validation',live0); END IF;
 IF recorder_shadow THEN
  core:=core||jsonb_build_object('recorder_observation',jsonb_build_object('mode',CASE WHEN recorder_enforced THEN 'ENFORCED' ELSE 'SHADOW' END,
   'applied',recorder_enforced,'payload_sha256',private.lf_sha256_jsonb_v1(p_facts->'evidence_payload'),
   'action',CASE WHEN live0->>'reason'='LIFECYCLE_DECISION_INPUT_INVALID'
    THEN 'RECONCILE_PAYLOAD_WITH_DECLARED_VALIDATION_LIMIT'
    ELSE 'RECONCILE_CURRENT_STEP_AUTHORITY_AND_CONTEXT' END));
 END IF;
 IF ci0 IS NOT NULL THEN core:=core||jsonb_build_object('d06_ci',ci0); END IF;
 IF d07 IS NOT NULL THEN core:=core||jsonb_build_object('d07_recovery',d07); END IF;
 rsha:=private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
  occurrence,receipt_sha256,decision_material)
 VALUES(p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',ctx_sha,
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha,core);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $function$;
CREATE OR REPLACE FUNCTION private.lf_d07_recorded_step_latest_v1(p_execution_id text, p_step_id text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT CASE WHEN r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
  THEN jsonb_build_object('receipt_sha256',r.receipt_sha256,'order',r.decision_material->'d07_step_recovery') END
 FROM private.lf_execution_transition_receipts_v1 r WHERE r.execution_id=p_execution_id
 AND r.step_id=p_step_id AND r.decision_material ? 'd07_step_recovery'
 ORDER BY r.seq DESC LIMIT 1
$function$;
CREATE OR REPLACE FUNCTION private.lf_d07_recorded_step_append_v1(p_source private.lf_execution_transition_receipts_v1, p_order jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE m jsonb; h text; before0 text; ekb0 jsonb; recipe0 jsonb;
BEGIN
 -- Bind the actual recorded payload before sealing. A direct claim may
 -- dispatch the original local order without re-reading the OFFERED row.
 IF p_order->>'state' IN ('OFFERED','DISPATCHED') THEN
   -- An offer can outlive the recipe. Rebuild from the base action at claim.
   IF p_order#>>'{ekb,base_action}' IS NOT NULL THEN
     p_order:=(p_order - 'ekb')||jsonb_build_object('action',p_order#>>'{ekb,base_action}');
   END IF;
   SELECT private.lf_sha256_jsonb_v1(s.evidence_payload) INTO before0
   FROM public.lf_operation_execution_steps s
   WHERE s.execution_id=p_source.execution_id AND s.step_id=p_source.step_id;
   ekb0:=private.lf_d07_ekb_recipe_v1(jsonb_build_array(p_order->>'recorded_error'),NULL,before0);
   recipe0:=ekb0->'repair';
   IF recipe0 IS NOT NULL THEN
     p_order:=p_order||jsonb_build_object('ekb',ekb0||jsonb_build_object('base_action',p_order->>'action'),'action',
       concat(p_order->>'action',' ',recipe0->>'instruction'));
   END IF;
 ELSIF p_order->>'state'='STEP_REVALIDATED' AND p_order#>>'{ekb,repair,from_sha}'<>p_order->>'revalidated_evidence_sha256' THEN
   recipe0:=p_order#>'{ekb,repair}';
   p_order:=p_order||jsonb_build_object('ekb_used',recipe0||jsonb_build_object(
     'to_sha',p_order->>'revalidated_evidence_sha256',
     'observed_delta_ref',concat(recipe0->>'from_sha','...',p_order->>'revalidated_evidence_sha256')));
 END IF;
 m:=p_source.decision_material||jsonb_build_object('d07_step_recovery',p_order);
 h:=private.lf_sha256_jsonb_v1(m);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
 stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,occurrence,receipt_sha256,decision_material)
 VALUES(p_source.execution_id,p_source.step_id,p_source.stage,p_source.event,p_source.decision,p_source.codes,p_source.stage_context_state,
 p_source.stage_context_sha256,p_source.structural_receipt_sha256,p_source.normative_status,p_source.normative_reason,
 p_source.normative_calculation_digest,p_source.occurrence,h,m);
 RETURN jsonb_build_object('receipt_sha256',h,'order',p_order);
END $function$;
CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_claim_exact_v1(p_execution_id text, p_dispatch_id bigint, p_lane text, p_owner text, p_order_receipt_sha256 text, p_repository text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; d private.lf_harness_dispatch_v1%ROWTYPE;
 owner0 private.lf_execution_pins_v1%ROWTYPE; order0 jsonb; carrier0 jsonb; recovery0 jsonb;
 failures jsonb := '[]'::jsonb; code0 text; action0 text; now0 timestamptz; paths0 jsonb; contract_count integer; step_order0 jsonb; step_scope0 jsonb;
BEGIN
 -- Validate all independent input domains before locking or producing any effect.
 IF p_execution_id IS NULL OR p_execution_id !~ '^[A-Za-z0-9:._-]{3,200}$' THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','API_DATA_CONTRACT_D07_DISPATCH_EXACT_EXECUTION_INVALID','action','Recover the exact execution ID.'));
 END IF;
 IF p_dispatch_id IS NULL OR p_dispatch_id<1 OR p_dispatch_id>9007199254740991 THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','API_DATA_CONTRACT_D07_DISPATCH_EXACT_ID_INVALID','action','Recover the dispatch ID from the sealed order.'));
 END IF;
 IF p_lane IS NULL OR p_lane NOT IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_LANE_INVALID','action','Recover the authorized native lane.'));
 END IF;
 IF p_owner IS NULL OR p_owner !~ '^[A-Za-z0-9:._#-]{3,160}$' THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_OWNER_INVALID','action','Recover the pinned owner.'));
 END IF;
 IF p_order_receipt_sha256 IS NULL OR p_order_receipt_sha256 !~ '^[0-9a-f]{64}$' THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','API_DATA_CONTRACT_D07_DISPATCH_EXACT_RECEIPT_INVALID','action','Recover the canonical transition receipt.'));
 END IF;
 IF p_repository IS NULL OR p_repository !~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
 THEN
  failures:=failures||jsonb_build_array(jsonb_build_object('code','SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_REPOSITORY_INVALID','action','Recover the verified OIDC repository.'));
 END IF;
 IF jsonb_array_length(failures)>0 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','API_DATA_CONTRACT_D07_DISPATCH_EXACT_INPUT_INVALID','action','Correct every invalid domain.','failures',failures,'effect_authority',false);
 END IF;
 -- Same lock order as D07 owner order; never select another execution.
 BEGIN
  SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE NOWAIT;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','DEPENDENCIES_D07_DISPATCH_EXACT_EXECUTION_NOT_FOUND','action','Reconcile the existing execution; do not create another.','effect_authority',false);
  END IF;
  SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=p_dispatch_id AND execution_id=p_execution_id FOR UPDATE NOWAIT;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','DEPENDENCIES_D07_DISPATCH_EXACT_NOT_FOUND','action','Reconcile the exact queued order; never claim a different row.','effect_authority',false);
  END IF;
 EXCEPTION WHEN lock_not_available THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_BUSY','action','Reconsult this same order within its fixed deadline; do not select another row.','effect_authority',false);
 END;
 now0:=clock_timestamp();
 -- Typed recorded-evidence order. The CI branch below remains unchanged.
 step_order0:=private.lf_d07_recorded_step_latest_v1(p_execution_id,d.cursor_step);
 IF step_order0#>>'{order,dispatch_id}'=p_dispatch_id::text AND step_order0#>>'{order,state}'='DISPATCHED' THEN
  recovery0:=step_order0->'order'; step_scope0:=private.lf_d07_recorded_step_scope_v1(p_execution_id);
  IF e.lease_owner IS NOT NULL AND e.lease_expires_at>now0 THEN
   code0:='IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE';
  ELSIF step_scope0 IS NULL OR d.lane IS DISTINCT FROM p_lane OR step_scope0->>'lane' IS DISTINCT FROM p_lane
   OR step_scope0->>'owner' IS DISTINCT FROM p_owner THEN
   code0:='GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_LANE_OWNER_MISMATCH';
  ELSIF e.status<>'IN_PROGRESS' OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM d.cursor_step THEN
   code0:='FRESHNESS_INVALIDATION_D07_DISPATCH_EXACT_ADMISSION_CHANGED';
  ELSIF step_order0->>'receipt_sha256' IS DISTINCT FROM p_order_receipt_sha256 OR recovery0->'carrier' IS DISTINCT FROM step_scope0
   OR step_scope0->>'repository' IS DISTINCT FROM p_repository OR e.target_repo IS DISTINCT FROM p_repository
   OR recovery0->'effect_authority' IS DISTINCT FROM 'false'::jsonb THEN
   code0:='SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_ORDER_MISMATCH';
  ELSIF (recovery0->>'deadline')::timestamptz<=now0 THEN
   code0:='TIMEOUT_RETRY_D07_DISPATCH_EXACT_DEADLINE_EXPIRED';
  ELSIF d.status<>'QUEUED' AND NOT (d.status='CLAIMED' AND d.claimed_by=p_owner) THEN
   code0:='IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_NOT_CLAIMABLE';
  END IF;
  IF code0 IS NOT NULL THEN RETURN jsonb_build_object('outcome','BLOCKED','code',code0,
    'action','Reconcile the exact recorded-evidence order, cursor and original carrier; preserve budget.','effect_authority',false); END IF;
  IF d.status='QUEUED' THEN
   UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=now0
    WHERE dispatch_id=p_dispatch_id AND execution_id=p_execution_id AND status='QUEUED' RETURNING * INTO d;
  END IF;
  RETURN jsonb_build_object('schema_version','LF_D07_EXACT_CLAIM_V1','outcome','CLAIMED','execution_id',p_execution_id,
   'dispatch_id',d.dispatch_id,'cursor_step',d.cursor_step,'lane',d.lane,'owner',d.claimed_by,'claimed_at',d.claimed_at,
   'allowed_paths','[]'::jsonb,'repair_order',recovery0,'repair_order_receipt_sha256',p_order_receipt_sha256,'effect_authority',false,
   'resume',jsonb_build_object('execution_id',p_execution_id,'step_id',d.cursor_step,'same_execution',true,
   'next_action','CORRECT_EVIDENCE_AND_RECONSULT_SAME_GOVERNED_RECORDER','approvals_transferred',false));
 END IF;
 owner0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 order0:=private.lf_d07_ci_latest_v1(p_execution_id,d.cursor_step);
 recovery0:=order0->'order';
 carrier0:=recovery0->'carrier';
 IF e.lease_owner IS NOT NULL AND e.lease_expires_at>now0 THEN
  code0:='IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE'; action0:='Reconsult the same execution after the existing lease expires or is released, before the order deadline.';
 ELSIF d.lane IS DISTINCT FROM p_lane OR private.lf_execution_lane_v1(p_execution_id) IS DISTINCT FROM p_lane
  OR owner0.pin_key IS DISTINCT FROM p_lane OR owner0.pin_payload->>'owner' IS DISTINCT FROM p_owner
  OR owner0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',p_lane,'owner',p_owner)) THEN
  code0:='GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_LANE_OWNER_MISMATCH'; action0:='Recover the exact pinned owner/lane; do not transfer authority.';
 ELSIF e.status IS DISTINCT FROM 'IN_PROGRESS' OR (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).seq IS NULL
  OR public.lf_execution_continuation_decide_v1(p_execution_id)->>'decision' IS DISTINCT FROM 'SAME_EXECUTION'
  OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM d.cursor_step THEN
  code0:='FRESHNESS_INVALIDATION_D07_DISPATCH_EXACT_ADMISSION_CHANGED'; action0:='Reconcile admission and the existing cursor; do not restart.';
 ELSIF order0->>'receipt_sha256' IS DISTINCT FROM p_order_receipt_sha256 OR recovery0->>'state' IS DISTINCT FROM 'DISPATCHED'
  OR recovery0->>'schema_version' IS DISTINCT FROM 'LF_D07_OWNER_REPAIR_ORDER_V1'
  OR recovery0->'effect_authority' IS DISTINCT FROM 'false'::jsonb
  OR carrier0->>'execution_id' IS DISTINCT FROM p_execution_id OR carrier0->>'step_id' IS DISTINCT FROM d.cursor_step
  OR carrier0->>'dispatch_id' IS DISTINCT FROM p_dispatch_id::text OR carrier0->>'lane' IS DISTINCT FROM p_lane
  OR carrier0->>'owner' IS DISTINCT FROM p_owner OR carrier0->>'owner_lane_sha256' IS DISTINCT FROM owner0.pin_sha256
  OR recovery0#>>'{source,expected_subject,repository}' IS DISTINCT FROM p_repository
  OR e.target_repo IS DISTINCT FROM p_repository THEN
  code0:='SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_ORDER_MISMATCH'; action0:='Read the latest sealed order and its receipt for this execution.';
 ELSIF (recovery0->>'deadline') IS NULL OR (recovery0->>'deadline')::timestamptz<=now0 THEN
  code0:='TIMEOUT_RETRY_D07_DISPATCH_EXACT_DEADLINE_EXPIRED'; action0:='Reconsult the canonical transition for the recorded expiry; preserve budget.';
 ELSIF d.status IS DISTINCT FROM 'QUEUED' AND NOT (d.status='CLAIMED' AND d.claimed_by=p_owner) THEN
  code0:='IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_NOT_CLAIMABLE'; action0:='Reconcile the exact queue row/owner; never claim a second row.';
 END IF;
 IF code0 IS NULL THEN
  SELECT count(*) INTO contract_count FROM public.lf_operation_step_contracts
   WHERE operation_code=e.operation_code AND step_id=d.cursor_step AND status='ACTIVE';
  SELECT input_required->'allowed_paths' INTO paths0 FROM public.lf_operation_step_contracts
   WHERE operation_code=e.operation_code AND step_id=d.cursor_step AND status='ACTIVE' LIMIT 1;
  IF contract_count<>1 OR jsonb_typeof(paths0) IS DISTINCT FROM 'array' THEN
   code0:='GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_SCOPE_UNRESOLVED'; action0:='Recover the unique active step contract and its allowed_paths before correcting.';
  ELSIF jsonb_array_length(paths0)=0 OR EXISTS(SELECT 1 FROM jsonb_array_elements(paths0) v WHERE jsonb_typeof(v) IS DISTINCT FROM 'string' OR length(btrim(v#>>'{}'))=0) THEN
   code0:='GOVERNANCE_APPROVAL_D07_DISPATCH_EXACT_SCOPE_UNRESOLVED'; action0:='Recover the unique active step contract and its allowed_paths before correcting.';
  END IF;
 END IF;
 IF code0 IS NOT NULL THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code',code0,'action',action0,'execution_id',p_execution_id,'dispatch_id',p_dispatch_id,'effect_authority',false);
 END IF;
 -- Reuse the existing queue/lease fence. Repair of source code does not hold
 -- an operation write lease; a later effect still requires the existing lease.
 -- Idempotent readback for the exact already-claimed row, no renewed deadline.
 IF d.status='QUEUED' THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='CLAIMED',claimed_by=p_owner,claimed_at=now0
   WHERE dispatch_id=p_dispatch_id AND execution_id=p_execution_id AND status='QUEUED' RETURNING * INTO d;
 END IF;
 RETURN jsonb_build_object('schema_version','LF_D07_EXACT_CLAIM_V1','outcome','CLAIMED','execution_id',d.execution_id,
   'dispatch_id',d.dispatch_id,'cursor_step',d.cursor_step,'lane',d.lane,'owner',d.claimed_by,'claimed_at',d.claimed_at,
   'allowed_paths',paths0,'repair_order',recovery0,'repair_order_receipt_sha256',order0->>'receipt_sha256','effect_authority',false,
   'resume',jsonb_build_object('execution_id',d.execution_id,'step_id',d.cursor_step,'event',carrier0->>'event',
    'event_id',carrier0->>'event_id','same_execution',true,'decide_with','lf_execution_transition_decide_v1',
    'ci_run_id',recovery0#>>'{source,expected_subject,run_id}','next_action','REPAIR_PUSH_AND_RECONSULT_VERIFIED_SUCCESSOR','approvals_transferred',false));
END $function$;
CREATE OR REPLACE FUNCTION public.lf_d07_recorded_step_recovery_v1(p_execution_id text, p_step_id text, p_source_receipt_sha256 text, p_repository text DEFAULT NULL::text, p_workflow_ref text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; s public.lf_operation_execution_steps%ROWTYPE;
 src private.lf_execution_transition_receipts_v1%ROWTYPE; d private.lf_harness_dispatch_v1%ROWTYPE;
 scope0 jsonb; prior jsonb; ord jsonb; attempt0 jsonb; state0 text; now0 timestamptz:=clock_timestamp();
 max_idle0 interval; limit0 int; used0 int; prior_limit int; deadline0 timestamptz; out0 jsonb; code0 text;
 failed0 boolean; clean0 boolean; bound0 jsonb; base0 jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 prior:=private.lf_d07_recorded_step_latest_v1(p_execution_id,p_step_id);
 ord:=prior->'order'; state0:=ord->>'state';
 SELECT * INTO src FROM private.lf_execution_transition_receipts_v1 r WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id
  AND r.receipt_sha256=p_source_receipt_sha256 AND NOT (r.decision_material ? 'd07_step_recovery')
  AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
  AND ( (r.decision_material#>>'{recorder_observation,mode}'='SHADOW'
       AND r.decision_material#>'{recorder_observation,applied}'='false'::jsonb)
    OR (r.decision_material#>>'{recorder_observation,mode}'='ENFORCED'
       AND r.decision_material#>'{recorder_observation,applied}'='true'::jsonb
       AND r.decision_material->>'execution_id'=r.execution_id
       AND r.decision_material->>'step_id'=r.step_id
       AND r.decision_material->>'event'=r.event
       AND r.decision_material->>'decision'=r.decision
       AND r.decision_material->>'operation_code'=e.operation_code
       AND r.decision_material->>'schema_version'='LF_EXECUTION_TRANSITION_DECISION_V1'))
  AND r.decision_material->'effect_authority'='false'::jsonb
 ORDER BY r.seq DESC LIMIT 1;
 IF NOT FOUND THEN RETURN NULL; END IF;
 SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id=p_step_id;
 IF NOT FOUND OR s.evidence_payload->>'core_recorder' IS DISTINCT FROM 'lf_record_operation_step_core_v1' THEN RETURN NULL; END IF;
 attempt0:=s.evidence_payload->'attempt_history'->-1;
 SELECT to_jsonb(j) INTO bound0 FROM public.lf_operation_step_judge_bindings j
 WHERE j.operation_code=e.operation_code AND j.step_id=p_step_id AND j.step_order=s.step_order
 AND j.judge_code=s.evidence_payload->>'derived_by_judge' AND j.status='ACTIVE_ENFORCEMENT';
 failed0:=coalesce(s.status IN (bound0->>'blocked_result_value',bound0->>'return_result_value')
  AND attempt0->>'outcome' IN ('BLOCKED','RETURN') AND nullif(attempt0->>'code','') IS NOT NULL
  AND attempt0->>'evidence_ref'=s.evidence_ref,false);
 clean0:=coalesce(s.status=bound0->>'clean_result_value' AND s.evidence_payload#>'{trust_validation,valid}'='true'::jsonb,false);
 scope0:=private.lf_d07_recorded_step_scope_v1(p_execution_id);
 -- No new validation of the operation: only bind the existing decision,
 -- durable recorder result, cursor and previously authorized carrier.
 IF p_repository IS NOT NULL AND (scope0 IS NULL OR scope0->>'repository' IS DISTINCT FROM p_repository
  OR scope0->>'workflow_ref' IS DISTINCT FROM p_workflow_ref) THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_ORDER_MISMATCH',
   'action','Recover the original authenticated carrier; do not transfer authority.','effect_authority',false);
 END IF;
 IF state0 IN ('OFFERED','DISPATCHED') AND (ord->>'deadline')::timestamptz<=now0 THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='SUPERSEDED',closed_at=now0
   WHERE execution_id=p_execution_id AND dispatch_id=(ord->>'dispatch_id')::bigint AND status IN ('QUEUED','CLAIMED');
  RETURN private.lf_d07_recorded_step_append_v1(src,ord||jsonb_build_object('state','BLOCKED',
   'code','TIMEOUT_RETRY_D07_TRANSPORT_EXHAUSTED','action','Reconcile the original repair deadline; do not restart.'));
 END IF;
 IF state0='BLOCKED' THEN RETURN prior; END IF;
 IF scope0 IS NULL OR (scope0->>'basis'='ORIGINAL_GOVERNED_HANDOFF' AND s.created_by_execution_id IS DISTINCT FROM scope0->>'owner') THEN RETURN NULL; END IF;
 IF state0='DISPATCHED' AND clean0 AND src.event='RETRY' AND src.seq>(ord->>'source_seq')::bigint
  AND ord->'carrier'=scope0 AND private.lf_sha256_jsonb_v1(attempt0)=ord->>'attempt_sha256'
  AND p_repository IS NULL THEN
  UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=now0
   WHERE execution_id=p_execution_id AND cursor_step=p_step_id AND dispatch_id=(ord->>'dispatch_id')::bigint
    AND status='CLAIMED' AND claimed_by=scope0->>'owner';
  IF FOUND THEN
   RETURN private.lf_d07_recorded_step_append_v1(src,ord||jsonb_build_object('state','STEP_REVALIDATED',
    'return_d06_receipt_sha256',src.receipt_sha256,'recorded_step_status',s.status,
    'revalidated_evidence_sha256',private.lf_sha256_jsonb_v1(s.evidence_payload),'normative_pass',src.decision='ALLOW'));
  END IF;
 END IF;
 IF NOT failed0 OR e.status<>'IN_PROGRESS' OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM p_step_id
  OR (attempt0->>'at')::timestamptz<src.recorded_at
  OR src.seq IS DISTINCT FROM (SELECT max(r.seq) FROM private.lf_execution_transition_receipts_v1 r
   WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id AND r.decision_material#>>'{recorder_observation,mode}' IN ('SHADOW','ENFORCED')
   AND NOT (r.decision_material ? 'd07_step_recovery'))
  OR src.decision NOT IN ('BLOCK','REPAIR') THEN RETURN NULL; END IF;
 IF state0='DISPATCHED' AND ord->>'source_d06_receipt_sha256'=src.receipt_sha256 THEN
  IF p_repository IS NULL THEN RETURN prior; END IF;
  RETURN public.lf_harness_dispatch_claim_exact_v1(p_execution_id,(ord->>'dispatch_id')::bigint,
   scope0->>'lane',scope0->>'owner',prior->>'receipt_sha256',p_repository);
 END IF;
 IF state0='OFFERED' AND ord->>'source_d06_receipt_sha256'=src.receipt_sha256 THEN
  IF p_repository IS NULL THEN RETURN prior; END IF;
 ELSE
  -- Reserve nothing at observation time. A distinct, real failed retry does not
  -- renew the first order's deadline or attempt budget.
  SELECT CASE WHEN config_value ~ '^[1-3]$' THEN config_value::integer END INTO limit0
   FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key='D07_REPAIR_MAX_ATTEMPTS' AND value_status='REAL' AND value_type='INTEGER';
  SELECT coalesce(max((b->>'attempts_used')::int),0),min((b->>'max_attempts')::int) INTO used0,prior_limit
   FROM private.lf_execution_transition_receipts_v1 r
   CROSS JOIN LATERAL (VALUES(r.decision_material#>'{d07_step_recovery,budget}'),(r.decision_material#>'{d07_recovery,budget}')) v(b)
   WHERE r.execution_id=p_execution_id AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material) AND b IS NOT NULL;
  IF prior_limit IS NOT NULL AND limit0 IS NOT NULL THEN limit0:=least(limit0,prior_limit); END IF;
  SELECT max_idle INTO max_idle0 FROM private.lf_harness_deadline_policy_v1 pol
   WHERE pol.active AND (pol.applies_to_started_after IS NULL OR e.started_at>=pol.applies_to_started_after)
    AND (pol.lane IS NULL OR pol.lane=scope0->>'lane') AND (pol.operation_code IS NULL OR pol.operation_code=e.operation_code)
   ORDER BY (pol.operation_code IS NULL),(pol.lane IS NULL) LIMIT 1;
  IF limit0 IS NULL OR max_idle0 IS NULL OR max_idle0<=interval '0'
   OR e.manifest ? 'prior_recovery' OR EXISTS(SELECT 1 FROM private.lf_execution_pins_v1 p WHERE p.execution_id=p_execution_id
     AND (p.pin_key LIKE 'native-external-repair:%' OR p.pin_key LIKE 'native-external-result:%')) THEN
    code0:='GOVERNANCE_APPROVAL_D07_BUDGET_UNATTESTED';
  ELSIF used0>=limit0 THEN code0:='TIMEOUT_RETRY_D07_REPAIR_BUDGET_EXHAUSTED'; END IF;
  deadline0:=least(src.recorded_at+max_idle0,coalesce((ord->>'deadline')::timestamptz,'infinity'::timestamptz));
  IF state0='DISPATCHED' AND src.seq>(ord->>'source_seq')::bigint THEN
   UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=now0
    WHERE execution_id=p_execution_id AND cursor_step=p_step_id AND dispatch_id=(ord->>'dispatch_id')::bigint
     AND status='CLAIMED' AND claimed_by=scope0->>'owner';
   IF NOT FOUND THEN RETURN NULL; END IF;
  END IF;
  ord:=jsonb_build_object('schema_version','LF_D07_RECORDED_STEP_ORDER_V1','state',CASE WHEN code0 IS NULL THEN 'OFFERED' ELSE 'BLOCKED' END,
   'source_d06_receipt_sha256',src.receipt_sha256,'source_seq',src.seq,'carrier',scope0,'execution_id',p_execution_id,'step_id',p_step_id,
   'attempt_sha256',private.lf_sha256_jsonb_v1(attempt0),'recorded_step_status',s.status,'recorded_error',attempt0->>'code',
   'code',coalesce(code0,attempt0->>'code'),'action',CASE WHEN code0 IS NULL THEN
   'Reconcile the recorded rejection against its authoritative source; submit corrected evidence to the same step through the original governed recorder and revalidate D06.'
   ELSE 'Reconcile the recorded budget or deadline; do not restart or grant authority.' END,
   'budget',jsonb_build_object('max_attempts',limit0,'attempts_used',used0,'remaining',greatest(0,limit0-used0)),
   'deadline',deadline0,'effect_authority',false);
  prior:=private.lf_d07_recorded_step_append_v1(src,ord);
  IF p_repository IS NULL OR code0 IS NOT NULL THEN RETURN prior; END IF;
 END IF;
 -- Atomic exact claim: never expose a queued evidence order to general claim.
 IF ord->'carrier' IS DISTINCT FROM scope0 THEN RETURN NULL; END IF;
 IF coalesce(private.lf_d07_ci_latest_v1(p_execution_id,p_step_id)#>>'{order,state}','') IN ('DISPATCHED','DEFERRED') THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_NOT_CLAIMABLE',
   'action','Consume the existing CI order before claiming recorded evidence.','effect_authority',false);
 END IF;
 IF e.lease_owner IS NOT NULL AND e.lease_expires_at>now0 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE',
   'action','Reconsult the exact order when the current lease releases; preserve deadline and budget.','effect_authority',false);
 END IF;
 BEGIN
  SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND status IN ('QUEUED','CLAIMED') FOR UPDATE;
  IF NOT FOUND THEN
   INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
    VALUES(p_execution_id,e.operation_code,p_step_id,scope0->>'lane','RESUME_SAME_EXECUTION') RETURNING * INTO d;
  END IF;
  IF d.cursor_step IS DISTINCT FROM p_step_id OR d.lane IS DISTINCT FROM scope0->>'lane'
    OR d.status IS DISTINCT FROM 'QUEUED' THEN RAISE EXCEPTION 'D07_RECORDED_QUEUE_CONFLICT'; END IF;
  SELECT coalesce(max((b->>'attempts_used')::int),0),min((b->>'max_attempts')::int) INTO used0,prior_limit
   FROM private.lf_execution_transition_receipts_v1 r
   CROSS JOIN LATERAL (VALUES(r.decision_material#>'{d07_step_recovery,budget}'),(r.decision_material#>'{d07_recovery,budget}')) v(b)
   WHERE r.execution_id=p_execution_id AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material) AND b IS NOT NULL;
  limit0:=least((ord#>>'{budget,max_attempts}')::int,prior_limit);
  IF limit0 IS NULL OR used0>=limit0 THEN RAISE EXCEPTION 'D07_RECORDED_BUDGET_EXHAUSTED'; END IF;
  used0:=used0+1;
  ord:=ord||jsonb_build_object('state','DISPATCHED','dispatch_id',d.dispatch_id,'budget',
    jsonb_build_object('max_attempts',limit0,'attempts_used',used0,'remaining',greatest(0,limit0-used0)));
  prior:=private.lf_d07_recorded_step_append_v1(src,ord);
  out0:=public.lf_harness_dispatch_claim_exact_v1(p_execution_id,d.dispatch_id,d.lane,scope0->>'owner',prior->>'receipt_sha256',p_repository);
  IF out0->>'outcome' IS DISTINCT FROM 'CLAIMED' THEN RAISE EXCEPTION 'D07_RECORDED_EXACT_CLAIM_REJECTED'; END IF;
 EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','DEPENDENCIES_D07_DISPATCH_EXACT_NOT_FOUND',
   'action','Reconcile the exact queue and order; no reservation committed.','effect_authority',false);
 END;
 RETURN out0;
END $function$;