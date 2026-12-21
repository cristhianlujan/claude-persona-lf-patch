-- #6045 / #6276. Versioned selection metadata only. No permission to execute.
BEGIN;
DO $transport$
DECLARE
  method constant jsonb := '{"method_id":"EVIDENCE_TRANSPORT_D","exact_version":"1.0.0","family":"EVIDENCE_TRANSPORT","compatible_capabilities":["EVIDENCE_LEDGER"],"qualification_state":"QUALIFIED","lifecycle_state":"ACTIVE","scope":"AUTHORIZED_LOSSLESS_CONTEXT_REUSE","fallback":"A","source_head_sha":"4cea4722989f3f263b686512b8dc0692f7b4c7db","subject_sha256":"30020c9a919ad5f058b8cd3be486de2a54e7d13bf675d8a47d28495062c13dec","source_ref":"github://cristhianlujan/claude-persona-lf-patch/blob/4cea4722989f3f263b686512b8dc0692f7b4c7db/scripts/lf_profile_native_context.py","decision_ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6276","retirement":"SUPERSEDE_OR_RESTORE_PREVIOUS_REGISTRY"}'::jsonb;
  subject constant text := (method->>'method_id')||'@'||(method->>'exact_version');
  head constant text := method->>'source_head_sha';
  digest constant text := method->>'subject_sha256';
  proof constant jsonb := '{"scripts/lf_profile_native_context.py":{"blob":"a26c85f5fd5e14d5cdb9df8f910240fc6a70ac96","sha256":"30020c9a919ad5f058b8cd3be486de2a54e7d13bf675d8a47d28495062c13dec"},"scripts/lf_profile_evidence_transport.py":{"blob":"55838f5a9f0de7819653869ba613e92464d81b37","sha256":"1a6f1c615435d8e38648d01329ebc31644531c31607df1a875f4907e5eac8208"},"docs/harness/PLAN_MAESTRO.md":{"blob":"74d34d324f78cee9406cfbfe2d49bcad5945c6c3","sha256":"f257374e196dac64866c95a6c4a6e646959613d94168d0ddd991b455a06532a8"}}'::jsonb;
  plan_hash constant text := encode(extensions.digest(convert_to((method||proof)::text,'UTF8'),'sha256'),'hex');
  orch constant text := 'EXEC-LF-TD-ORCH-'||left(plan_hash,16);
  producer constant text := 'EXEC-LF-TD-PRODUCER-'||left(plan_hash,16);
  ledger constant text := 'EXEC-LF-TD-LEDGER-'||left(plan_hash,16);
  actor text;
  ledger_hash text;
  result jsonb;
  receipt text;
  previous public.lf_capability_version_registry%rowtype;
  portfolio jsonb;
  doc jsonb;
BEGIN
  SELECT * INTO STRICT previous FROM public.lf_capability_version_registry
    WHERE capability_code='METHOD_PACK_REGISTRY' AND version='1.0.0';
  SELECT manifest_sha256 INTO STRICT ledger_hash FROM public.lf_capability_current
    WHERE capability_code='EVIDENCE_LEDGER';

  FOREACH actor IN ARRAY ARRAY[orch,producer,ledger] LOOP
    result := public.fn_lf_operation_reserve_execution_v1(
      actor,'ORQUESTACION_PIPELINE_LF','METHOD_QUALIFICATION',subject,
      'transport-d:'||actor,plan_hash,orch,NULL,NULL,jsonb_build_object(
        'orchestrator_execution_id',orch,'producer_execution_id',producer,
        'plan_digest',plan_hash,'capability_code','EVIDENCE_LEDGER',
        'subject_sha256',digest,'source_head_sha',head));
    IF result->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN
      RAISE EXCEPTION 'Revisar la reserva de calificación y su recibo antes de reintentar %',result;
    END IF;
  END LOOP;
  result := public.fn_lf_orchestrator_dispatch_receipt_v1(orch,ledger,'EVIDENCE_LEDGER',plan_hash,
    jsonb_build_object('subject_type','METHOD_QUALIFICATION','subject_ref',subject,
      'subject_sha256',digest,'source_head_sha',head,'producer_execution_id',producer,
      'provider','GITHUB','resolver_id','LF_GITHUB_SOURCE_READBACK_V1'),orch);
  IF result->>'ready' IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'Restituir despacho del ledger y reintentar %',result;
  END IF;
  result := public.fn_lf_capability_bind_from_orchestrator_v1(ledger,'EVIDENCE_LEDGER',
    ledger_hash,plan_hash,(result->>'receipt_id')::uuid,orch);
  IF result->>'ready' IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'Releer la versión del ledger y renovar el vínculo %',result;
  END IF;
  result := public.fn_lf_evidence_ledger_anchor_v1(producer,'EVIDENCE_LEDGER',
    'METHOD_QUALIFICATION','METHOD_QUALIFICATION_RESULT','METHOD_QUALIFICATION',
    subject,digest,head,method->>'source_ref','LF_GITHUB_SOURCE_READBACK_V1','GITHUB',
    'github-api://repos/cristhianlujan/claude-persona-lf-patch@'||head||'/contents/scripts/lf_profile_native_context.py',
    'GITHUB_API_READBACK_PLUS_OFFLINE_HASH','VERIFIED',
    jsonb_build_object('provider_readback_verified',true,'digest_recomputed',true,
      'github_source_blob_readback','a26c85f5fd5e14d5cdb9df8f910240fc6a70ac96','github_source_sha256',digest,'sources',proof),
    jsonb_build_object('method',method,'evidence','SIMULATED_BLIND_AD','production_use_claimed',false,
      'cases',6,'rounds',3,'judges',2,'A',96.88,'D',98.54,'critical_errors',0,
      'tokens_A',6057,'tokens_D',3595,'receipts_reconstructed',3),ledger);
  receipt := result->>'receipt_id';
  IF public.lf_profile_update_verified_receipt_v1('METHOD_QUALIFICATION',subject,
      receipt,digest,head) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Releer las fuentes de #6276 y #6279 y restaurar el recibo exacto %',result;
  END IF;

  portfolio := jsonb_build_array(method||jsonb_build_object('receipt_id',receipt));
  doc := previous.manifest || jsonb_build_object('version','1.1.0',
    'qualified_method_portfolio',portfolio,
    'migration',jsonb_build_object('scope','METHOD_QUALIFICATION','method_qualification',true,'profile_runtime_cutover',false),
    'usage',(previous.manifest->'usage')||jsonb_build_object('qualified_methods_available',1),
    'contract',(previous.manifest->'contract')||jsonb_build_object(
      'release_scope','QUALIFIED_METHOD_SELECTION','qualified_method_portfolio',portfolio));
  INSERT INTO public.lf_capability_version_registry
    (capability_code,version,version_major,version_minor,version_patch,release_state,
     supersedes_version,manifest,manifest_sha256,source_ref,docs_ref,validator_ref,created_by_execution_id)
  VALUES (previous.capability_code,'1.1.0',1,1,0,'RELEASED',previous.version,doc,
    encode(extensions.digest(convert_to(doc::text,'UTF8'),'sha256'),'hex'),
    previous.source_ref,'github://cristhianlujan/claude-persona-lf-patch/blob/4cea4722989f3f263b686512b8dc0692f7b4c7db/docs/harness/PLAN_MAESTRO.md',previous.validator_ref,orch);
  result := public.fn_lf_capability_promote_v1(previous.capability_code,'1.1.0',
    previous.manifest_sha256,orch,'#6276 D para evidencia autorizada con ahorro y reconstrucción exacta, retorno A');
  IF result->>'ready' IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'Reconciliar con la versión vigente y promover por Train %',result;
  END IF;
  UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),
    checkpoint_payload=coalesce(checkpoint_payload,'{}'::jsonb)||jsonb_build_object('receipt_id',receipt,'promotion',result),
    updated_by_execution_id=orch
    WHERE execution_id IN (orch,producer,ledger) AND request_sha256=plan_hash AND status='IN_PROGRESS';
END
$transport$;
COMMIT;
