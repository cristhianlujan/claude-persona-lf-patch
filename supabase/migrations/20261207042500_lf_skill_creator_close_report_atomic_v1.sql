-- ACT-0043 #5193 candidate: steps 370/380 only; PASE and isolated PG17 required before admission.
BEGIN;
DO $pre$
DECLARE train_id text; n integer;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,train_id FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code~'^[0-9]{14}_lf_skill_creator_close_report_atomic_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql' AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(train_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'SC_CLOSE_TRAIN_REQUIRED'; END IF;
 IF md5(pg_get_functiondef('public.lf_record_creation_factory_step_v1(text,text,text,jsonb,text)'::regprocedure)) IS DISTINCT FROM '894db4ffde39362de941bb3eca102718'
 OR md5(pg_get_functiondef('public.lf_creation_factory_trust_validation_v1(text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '8811f9620760110936fd41c7b620de59'
 OR md5(pg_get_functiondef('public.lf_skill_creation_integral_acceptance_v1(text)'::regprocedure)) IS DISTINCT FROM 'f5a7a03a8362ea3ac05c7f52b8f21442'
 OR md5(pg_get_functiondef('public.lf_skill_creation_integral_close_step_guard_v1()'::regprocedure)) IS DISTINCT FROM 'f971dce47692f8b83279cffe8884023c'
 OR md5(pg_get_functiondef('public.lf_skill_creation_integral_close_execution_guard_v1()'::regprocedure)) IS DISTINCT FROM 'f08a751cc6c06239695b7dd182fa5a16'
 OR md5(pg_get_functiondef('public.fn_lf_operation_provenance_guard_v1()'::regprocedure)) IS DISTINCT FROM '1837873ff152a31db399327dec0f6c11'
 OR md5(pg_get_functiondef('public.fn_lf_operation_reserve_execution_v1(text,text,text,text,text,text,text,text,text,jsonb)'::regprocedure)) IS DISTINCT FROM '311a0377c43c0698ec12826c1a7f6a78' THEN RAISE EXCEPTION 'SC_CLOSE_PREIMAGE_DRIFT'; END IF;
 IF (SELECT count(*) FROM public.lf_operation_step_contracts WHERE operation_code='CREACION_SKILL_LF' AND status='ACTIVE' AND ((step_id='close' AND execution_order=370) OR (step_id='report_output' AND execution_order=380)) AND notes='GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.')<>2 THEN RAISE EXCEPTION 'SC_CLOSE_CONTRACT_PREIMAGE'; END IF;
 IF (SELECT count(*) FROM public.lf_operation_step_judge_bindings b JOIN public.lf_operation_judges j USING(operation_code,judge_code)
 WHERE b.operation_code='CREACION_SKILL_LF' AND b.step_id='close' AND b.status='ACTIVE_ENFORCEMENT' AND j.status='ACTIVE_ENFORCEMENT'
 AND b.judge_code='JUDGE-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1' AND b.clean_result_value='STEP_CLEAN_PASS' AND b.return_result_value='RETURN_TO_WORKER_FOR_SELF_REPAIR' AND b.blocked_result_value='BLOCKED_CLOSE_NOT_CLEAN'
 AND j.result_values='["PASS_CLEAN","BLOCKED_BY_ENFORCEMENT","FAIL_ENFORCEMENT_STILL_VISIBLE_IN_CHECKLIST"]'::jsonb)<>1 THEN RAISE EXCEPTION 'SC_CLOSE_JUDGE_PREIMAGE'; END IF;
END $pre$;
CREATE OR REPLACE FUNCTION public.lf_skill_creation_integral_close_execution_guard_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v jsonb;
BEGIN
 IF NEW.operation_code='CREACION_SKILL_LF' AND NEW.target_type='SKILL' AND (NEW.status IN ('COMPLETED','CONTROLLED_READ_ONLY_PASS') OR NEW.manifest->>'operation_closed'='true') AND (TG_OP='INSERT' OR OLD.status IS DISTINCT FROM NEW.status OR OLD.manifest->>'operation_closed' IS DISTINCT FROM NEW.manifest->>'operation_closed') THEN
  -- Exact administrative registration lane; not a created skill or closure of its package.
  IF NEW.target_code='SKILL_CREATOR_SC10_CONTRACT_REGISTRATION' AND NEW.target_path='gobernanza/contratos/contrato_skill_lf.yaml' AND NEW.manifest->>'governance_scope'='SKILL_CREATOR_SC10_CONTRACT_REGISTRATION' AND NEW.manifest->>'no_asset_creation'='true' AND NEW.manifest->>'activation_authorized'='false' AND EXISTS(SELECT 1 FROM public.lf_operation_execution tr WHERE tr.execution_id=NEW.manifest->>'governance_transport_execution_id' AND tr.operation_code='ACTUALIZACION_DB_LF' AND tr.status='IN_PROGRESS' AND tr.target_code~'^[0-9]{14}_lf_skill_create_governed_transport_and_integral_close_v1$' AND tr.manifest->>'producer'='lf-migration-merge-train') THEN RETURN NEW;END IF;
  -- Exact administrative registration; no asset creation or runtime authorization.
  IF NEW.target_code='SKILL_CREATOR_CLOSE_REPORT_REGISTRATION_V1' AND NEW.target_path='gobernanza/contratos/contrato_skill_lf.yaml'
    AND NEW.status='COMPLETED' AND NEW.manifest->>'governance_scope'='SKILL_CREATOR_CLOSE_REPORT_REGISTRATION_V1'
    AND NEW.manifest->>'no_asset_creation'='true' AND NEW.manifest->>'activation_authorized'='false'
    AND NEW.manifest->>'registration_result'='CLOSE_REPORT_METADATA_REGISTERED'
    AND NEW.execution_id='EXEC-SKILL-CLOSE-REPORT-REG-TRAIN-'||(NEW.manifest->>'governance_transport_run_id')
    AND EXISTS(SELECT 1 FROM public.lf_operation_execution tr WHERE tr.execution_id=NEW.manifest->>'governance_transport_execution_id'
      AND tr.operation_code='ACTUALIZACION_DB_LF' AND tr.target_type='MIGRATION' AND tr.status='IN_PROGRESS'
      AND tr.target_repo=NEW.target_repo AND tr.target_code~'^[0-9]{14}_lf_skill_creator_close_report_atomic_v1$'
      AND tr.target_path='supabase/migrations/'||tr.target_code||'.sql'
      AND tr.manifest->>'producer'='lf-migration-merge-train'
      AND tr.manifest->>'train_run_id'=NEW.manifest->>'governance_transport_run_id'
      AND public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code'='ROUTER_DOWNSTREAM_AUTHORITY_VALID')
    AND (SELECT count(*) FROM public.lf_operation_step_contracts c WHERE c.operation_code=NEW.operation_code AND c.step_id in ('close','report_output') AND c.updated_by_execution_id=NEW.execution_id)=2
    AND EXISTS(SELECT 1 FROM public.lf_operation_judges j WHERE j.operation_code=NEW.operation_code AND j.judge_code='JUDGE-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1' AND j.updated_by_execution_id=NEW.execution_id AND j.result_values='{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CLOSE_NOT_CLEAN"}'::jsonb)
  THEN RETURN NEW; END IF;
  v:=public.lf_skill_creation_integral_acceptance_v1(NEW.execution_id);
  IF v->>'valid' IS DISTINCT FROM 'true' OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps st JOIN public.lf_operation_step_judge_bindings b ON b.operation_code=NEW.operation_code AND b.step_id=st.step_id AND b.step_order=st.step_order AND b.status='ACTIVE_ENFORCEMENT' AND st.status=b.clean_result_value WHERE st.execution_id=NEW.execution_id AND st.step_id='close' AND st.evidence_payload->>'integral_delivery_status'='INTEGRAL_DELIVERY_VERIFIED' AND st.evidence_payload->'pending_receipts'='[]'::jsonb AND st.evidence_payload#>>'{server_positive_acceptance,valid}'='true') THEN RAISE EXCEPTION 'SKILL_INTEGRAL_EXECUTION_CLOSE_BLOCKED:%',coalesce(v->>'code','CLEAN_CLOSE_RECEIPT_REQUIRED');END IF;
  IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps st JOIN public.lf_operation_step_judge_bindings b
    ON b.operation_code=NEW.operation_code AND b.step_id=st.step_id AND b.step_order=st.step_order AND b.status='ACTIVE_ENFORCEMENT' AND st.status=b.clean_result_value
    WHERE st.execution_id=NEW.execution_id AND st.step_id='report_output'
    AND st.evidence_payload#>>'{report_generated,schema_version}'='LF_SKILL_CREATION_REPORT_V1'
    AND st.evidence_payload#>>'{report_generated,execution_id}'=NEW.execution_id
    AND st.evidence_payload#>>'{report_generated,skill_code}'=NEW.target_code
    AND st.evidence_payload#>>'{report_generated,integral_acceptance,valid}'='true'
    AND st.evidence_payload#>>'{report_generated,source_revision}'=v->>'source_revision')
  THEN RAISE EXCEPTION 'SKILL_INTEGRAL_REPORT_REQUIRED'; END IF;
 END IF;
 RETURN NEW;
END $function$;
CREATE OR REPLACE FUNCTION public.lf_record_creation_factory_step_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  e public.lf_operation_execution%rowtype;
  v_trust jsonb;
  v_result jsonb;
  v_required_not_clean integer;
  v_evidence jsonb;
  v_acceptance jsonb;
  v_documentary jsonb;
  v_close_payload jsonb;
  v_report_payload jsonb;
  v_report_result jsonb;
  v_report_trust jsonb;
  v_invocation_results jsonb;
  v_catalog jsonb;
begin
  select * into e from public.lf_operation_execution where execution_id=p_execution_id;
  if not found or e.operation_code not in ('CREACION_CARD_LF','CREACION_SKILL_LF') then
    return jsonb_build_object('outcome','BLOCKED','code','CREATION_FACTORY_EXECUTION_IDENTITY_INVALID','durable',false);
  end if;

  v_evidence:=p_evidence_payload;
  if e.operation_code='CREACION_SKILL_LF' and e.target_type='SKILL' and p_step_id='close' and e.status='IN_PROGRESS' then
    if jsonb_typeof(p_evidence_payload) is distinct from 'object' or coalesce(p_evidence_payload->'blocking_codes','[]'::jsonb) is distinct from '[]'::jsonb then
      return jsonb_build_object('outcome','BLOCKED','code','SKILL_CLOSE_INPUT_OR_BLOCKERS_INVALID','durable',false);
    end if;
    select * into strict e from public.lf_operation_execution where execution_id=p_execution_id for update;
    if e.status is distinct from 'IN_PROGRESS' then
      return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','durable',false);
    end if;
    v_acceptance:=public.lf_skill_creation_integral_acceptance_v1(p_execution_id);
    if v_acceptance->>'valid' is distinct from 'true' then
      return jsonb_build_object('outcome','BLOCKED','code',coalesce(v_acceptance->>'code','SKILL_INTEGRAL_ACCEPTANCE_UNRESOLVED'),'durable',false,'acceptance',v_acceptance);
    end if;
    select jsonb_object_agg(st.step_id,jsonb_build_object('status',st.status,'evidence_ref',st.evidence_ref))
      into v_documentary
    from public.lf_operation_execution_steps st
    join public.lf_operation_step_judge_bindings b on b.operation_code=e.operation_code and b.step_id=st.step_id and b.step_order=st.step_order and b.status='ACTIVE_ENFORCEMENT' and b.clean_result_value=st.status
    where st.execution_id=p_execution_id and st.step_id in ('github_readback','contract_judge');
    if v_documentary is null or not(v_documentary ?& array['github_readback','contract_judge']) then
      return jsonb_build_object('outcome','BLOCKED','code','SKILL_DOCUMENTARY_CLOSE_RECEIPT_REQUIRED','durable',false);
    end if;
    v_evidence:=coalesce(v_evidence,'{}'::jsonb)||jsonb_build_object(
      'close_verified',true,'documentary_gate_receipt',v_documentary,
      'integral_delivery_status','INTEGRAL_DELIVERY_VERIFIED','pending_receipts','[]'::jsonb,
      'blocking_codes','[]'::jsonb);
  end if;
  v_trust:=public.lf_creation_factory_trust_validation_v1(p_execution_id,p_step_id,v_evidence);

  v_result:=public.lf_record_operation_step_core_v1(
    p_execution_id,p_step_id,p_evidence_ref,v_evidence,p_actor_execution_id,
    e.operation_code,e.target_type,
    'ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
    v_trust,false,'lf_record_creation_factory_step_v1'
  );

  if v_result->>'outcome'='STEP_RECORDED' and p_step_id='close' then
    if e.operation_code='CREACION_SKILL_LF' and e.target_type='SKILL' then
      select evidence_payload into strict v_close_payload from public.lf_operation_execution_steps
        where execution_id=p_execution_id and step_id='close' and status='STEP_CLEAN_PASS';
      v_acceptance:=v_close_payload->'server_positive_acceptance';
      if v_acceptance->>'valid' is distinct from 'true' or v_close_payload->'pending_receipts' is distinct from '[]'::jsonb then
        raise exception 'SKILL_REPORT_CLOSE_RECEIPT_REQUIRED';
      end if;
      select jsonb_build_object('status',status,'effect',effect,'handler_fn',handler_fn,'required_operation',required_operation)
        into strict v_catalog from public.lf_skill_catalog_v1 where skill_code=e.target_code and status='READY';
      select coalesce(jsonb_agg(jsonb_build_object('business',r->>'business','profile_code',i.profile_code,
        'parent_execution_id',i.parent_execution_id,'skill_run_id',i.skill_run_id,'status',i.status,
        'output_status',i.output->>'status','evidence_ref',i.evidence_ref,
        'semantic_certified',i.output->'semantic_certified','scope',i.output#>'{binding_receipt,scope}','case_execution_attested',i.output#>'{binding_receipt,case_execution_attested}','write_performed',i.output#>'{binding_receipt,write_performed}') order by r->>'business'),'[]'::jsonb)
        into v_invocation_results
      from jsonb_array_elements(v_acceptance->'receipts') r
      join public.lf_skill_invocation_v1 i on i.skill_run_id=r->>'skill_run_id'
        and i.skill_code=e.target_code and i.parent_execution_id=r->>'parent_execution_id' and i.status='COMPLETED';
      if jsonb_array_length(v_invocation_results)<>jsonb_array_length(v_acceptance->'receipts') or jsonb_array_length(v_invocation_results)=0 then
        raise exception 'SKILL_REPORT_INVOCATION_READBACK_REQUIRED';
      end if;
      v_report_payload:=jsonb_build_object('step_result','PENDING_SERVER_JUDGE','blocking_codes','[]'::jsonb,
        'report_generated',jsonb_build_object(
          'schema_version','LF_SKILL_CREATION_REPORT_V1','execution_id',p_execution_id,'skill_code',e.target_code,
          'repository',e.target_repo,'path',e.target_path,'source_revision',v_acceptance->>'source_revision',
          'catalog',v_catalog,'documentary_gate_receipt',v_close_payload->'documentary_gate_receipt',
          'integral_acceptance',v_acceptance,'invocations',v_invocation_results,
          'creation_automatic_impact',e.manifest->'automatic_impact',
          'scope','INTEGRAL_SKILL_DELIVERY_ONLY_NOT_PROMOTION_OR_SEMANTIC_CERTIFICATION',
          'pending_receipts','[]'::jsonb));
      v_report_trust:=public.lf_creation_factory_trust_validation_v1(p_execution_id,'report_output',v_report_payload);
      v_report_result:=public.lf_record_operation_step_core_v1(
        p_execution_id,'report_output',p_evidence_ref,v_report_payload,p_actor_execution_id,
        e.operation_code,e.target_type,'ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
        v_report_trust,false,'lf_record_creation_factory_step_v1');
      if v_report_result->>'outcome' is distinct from 'STEP_RECORDED' or v_report_result->>'status' is distinct from 'STEP_CLEAN_PASS' then
        raise exception 'SKILL_REPORT_ATOMIC_RECORD_FAILED:%',coalesce(v_report_result->>'code','NOT_CLEAN');
      end if;
      v_result:=v_result||jsonb_build_object('report_status','STEP_CLEAN_PASS','report_result',v_report_result);
    end if;
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es
      on es.execution_id=p_execution_id and es.step_id=s.step_id and es.step_order=s.step_order
    left join public.lf_operation_step_judge_bindings b
      on b.operation_code=s.operation_code and b.step_id=s.step_id and b.step_order=s.step_order
      and b.status='ACTIVE_ENFORCEMENT'
    where s.operation_code=e.operation_code and s.required is true and s.active is true
      and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);

    if v_required_not_clean>0 then
      raise exception 'CREATION_FACTORY_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',
        p_execution_id,v_required_not_clean;
    end if;

    update public.lf_operation_execution
    set status='CONTROLLED_READ_ONLY_PASS',
        completed_at=coalesce(completed_at,now()),
        manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object(
          'operation_closed',true,
          'closure_allowed',true,
          'blocked_from_closure',false,
          'next_gate',case when e.operation_code='CREACION_SKILL_LF' and e.target_type='SKILL' then 'RETURN_TO_PARENT_PROFILE' else 'report_output_optional' end
        ),
        updated_by_execution_id=p_actor_execution_id,
        updated_at=now()
    where execution_id=p_execution_id and status='IN_PROGRESS';

    v_result:=v_result||jsonb_build_object('execution_status','CONTROLLED_READ_ONLY_PASS');
  end if;

  return v_result;
end
$function$;
DO $register$
DECLARE train_id text; a text; tr public.lf_operation_execution%ROWTYPE; packet jsonb; reserved jsonb; n integer; parity jsonb;
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS' AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code~'^[0-9]{14}_lf_skill_creator_close_report_atomic_v1$' AND e.target_path='supabase/migrations/'||e.target_code||'.sql' AND e.manifest->>'producer'='lf-migration-merge-train' FOR UPDATE;
 train_id:=tr.execution_id;
 IF public.lf_router_downstream_authority_validate_v1(train_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'SC_CLOSE_TRAIN_AUTHORITY_STALE'; END IF;
 a:='EXEC-SKILL-CLOSE-REPORT-REG-TRAIN-'||(tr.manifest->>'train_run_id');
 packet:=jsonb_build_object('governance_scope','SKILL_CREATOR_CLOSE_REPORT_REGISTRATION_V1','governance_target','CREACION_SKILL_LF','governance_repair_only',true,'no_asset_creation',true,'runtime_enabled',false,'activation_authorized',false,
 'governance_transport_operation','ACTUALIZACION_DB_LF','governance_transport_execution_id',train_id,'governance_transport_run_id',tr.manifest->>'train_run_id','governance_registration_pr',tr.manifest->>'pr','governance_transport_head_sha',tr.manifest->>'head_sha','governance_transport_target_path',tr.target_path,'governance_transport_router_fingerprint',tr.manifest#>>'{router_authority_receipt,fingerprint_sha256}');
 reserved:=public.fn_lf_operation_reserve_execution_v1(a,'CREACION_SKILL_LF','SKILL','SKILL_CREATOR_CLOSE_REPORT_REGISTRATION_V1',a,encode(extensions.digest(convert_to(packet::text,'UTF8'),'sha256'),'hex'),a,tr.target_repo,'gobernanza/contratos/contrato_skill_lf.yaml',packet);
 IF reserved->>'result' IS DISTINCT FROM 'RESERVED_NEW_EXECUTION' OR reserved->>'execution_id' IS DISTINCT FROM a OR reserved->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN RAISE EXCEPTION 'SC_CLOSE_REGISTRATION_RESERVATION'; END IF;
 UPDATE public.lf_operation_step_contracts SET notes=CASE step_id WHEN 'close' THEN '370 CLOSE — LF_PROFILE_NATIVE_SKILL_STEP_BATCH_REQUEST_V1: close último y único en el lote de cierre. Recuperar github_readback y contract_judge limpios del mismo execution_id. Resolver A05/A08/A10 por lf_skill_creation_integral_acceptance_v1. A05: asociación autorizada real; A08: invocación por perfil y negocio con selected_skill_codes y descriptor_revisions vigentes, hash y output auténticos; A10: readback exacto, catálogo READY, handler, descriptor CURRENT. Si falta evidencia, devolver código exacto y recuperar por la ruta autorizada, sin reiniciar pasos limpios ni conceder permisos. El servidor deriva los recibos y registra 380 antes del estado terminal. No enviar flags de juez. Readback de ambas filas y del estado terminal.' ELSE '380 REPORT_OUTPUT — Generación por el registrador de fábrica en la misma transacción de close y mientras IN_PROGRESS. Fuente: close STEP_CLEAN_PASS y server_positive_acceptance, catálogo READY e invocaciones reales. LF_SKILL_CREATION_REPORT_V1: identidad, repo/path, source_revision, catálogo/efecto, recibos documentales, aceptación, invocaciones por negocio y output real, límites de certificación/impacto. No reenviar después de close. Si no es limpio, rollback del cierre y reintento del mismo execution_id. Readback obligatorio de close y report_output STEP_CLEAN_PASS y CONTROLLED_READ_ONLY_PASS. Entrega no es promoción.' END,updated_by_execution_id=a,updated_at=now()
 WHERE operation_code='CREACION_SKILL_LF' AND status='ACTIVE' AND ((step_id='close' AND execution_order=370) OR (step_id='report_output' AND execution_order=380)) AND notes='GPT_COGNITIVE_STEP_NO_SQL_REQUIRED: este paso es ejecutado por GPT con razonamiento propio. No requiere SQL de Supabase.';
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>2 THEN RAISE EXCEPTION 'SC_CLOSE_CONTRACT_UPDATE_COUNT'; END IF;
 UPDATE public.lf_operation_judges j SET result_values='{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CLOSE_NOT_CLEAN"}'::jsonb,
 judge_sha=encode(extensions.digest(convert_to(jsonb_build_object('judge_code',j.judge_code,'pass_if',j.pass_if,'fail_if',j.fail_if,'result_values','{"pass":"STEP_CLEAN_PASS","return":"RETURN_TO_WORKER_FOR_SELF_REPAIR","blocked":"BLOCKED_CLOSE_NOT_CLEAN"}'::jsonb)::text,'UTF8'),'sha256'),'hex'),updated_by_execution_id=a,updated_at=now()
 WHERE j.operation_code='CREACION_SKILL_LF' AND j.judge_code='JUDGE-CREACION_SKILL_LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1' AND j.status='ACTIVE_ENFORCEMENT' AND j.result_values='["PASS_CLEAN","BLOCKED_BY_ENFORCEMENT","FAIL_ENFORCEMENT_STILL_VISIBLE_IN_CHECKLIST"]'::jsonb;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC_CLOSE_JUDGE_UPDATE_COUNT'; END IF;
 parity:=public.lf_creation_factory_parity_guard_v1('CREACION_SKILL_LF');
 IF parity->>'verdict' IS DISTINCT FROM 'PASS' OR (parity->>'active_steps')::integer IS DISTINCT FROM 39 THEN RAISE EXCEPTION 'SC_CLOSE_PARITY'; END IF;
 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=now(),updated_by_execution_id=a,manifest=manifest||jsonb_build_object('registration_result','CLOSE_REPORT_METADATA_REGISTERED','factory_parity_result',parity)
 WHERE execution_id=a AND status='IN_PROGRESS' AND manifest->>'governance_transport_execution_id'=train_id;
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'SC_CLOSE_REGISTRATION_CLOSE'; END IF;
END $register$;
COMMIT;
