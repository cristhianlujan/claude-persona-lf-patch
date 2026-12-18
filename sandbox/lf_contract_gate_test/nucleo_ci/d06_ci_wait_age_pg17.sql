-- PG17 clone only; the recorded_at fixtures shift the server clock boundary
-- while preserving the two canonical receipt digests and execution/step/run.
INSERT INTO public.lf_qualification_receipts
 SELECT gen_random_uuid(),component_type,component_code,'LF_COMPONENT_QUALIFICATION_V1',revision_sha256,
 contract_sha256,'FIXTURE',NULL,now() FROM private.lf_component_revisions_v1
 WHERE component_type='FACT_PRODUCER' AND component_code='ci_wait_age_seconds';
INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
 SELECT subject_type,subject_code,'MODULO.D06',revision_sha256,qualification_id,
 (SELECT execution_id FROM public.lf_operation_execution WHERE target_code LIKE '%_lf_d06_ci_wait_age_producer_v1' LIMIT 1)
 FROM public.lf_qualification_receipts WHERE subject_code='ci_wait_age_seconds';
CREATE TEMP TABLE p2c_results(value jsonb);
DO $tests$
DECLARE reqs jsonb:=current_setting('lf.p2c_requests')::jsonb;
 ctx jsonb; meta jsonb; refs jsonb; req jsonb; r jsonb; ev jsonb; pts jsonb; rev text;
 prior plataforma.nucleo_regla_versiones%ROWTYPE; a int; run0 text; src jsonb; age0 jsonb;
 old private.lf_execution_transition_receipts_v1%ROWTYPE; core jsonb; ci jsonb; occ jsonb;
 eid text:='ZZT-P4'; step0 text:='local'; now0 timestamptz:=statement_timestamp();
 subject0 jsonb:='{"repository":"fixture/repo","pr":37,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","run_id":"9001","run_attempt":1,"workflow_ref":".github/workflows/pase.yml","check_name":"PASE"}';
 legacy_result jsonb; parity_ok boolean:=true;
 obs jsonb; obs_base jsonb; state0 text; effect0 text; code0 text; applied jsonb; outcome jsonb:='{}';
 threshold0 int:=plataforma.nucleo_param_valor_v1('NUCLEO.CI_STALL_AFTER_SECONDS')::integer;
 limit0 timestamptz:=now0+interval '1 hour'; count0 int; key0 text; ok0 boolean; observations jsonb:='[]';
BEGIN
 SELECT * INTO STRICT prior FROM plataforma.nucleo_regla_versiones
 WHERE regla='ENF_CI_PENDING' AND estado='PUBLICADA' AND vigente_hasta IS NULL;
 ctx:=prior.ficha#>'{aplicabilidad,groups,0,moments,0,context}';
 SELECT revision_sha256 INTO STRICT rev FROM private.lf_component_revisions_v1
 WHERE component_type='FACT_PRODUCER' AND component_code='ci_wait_age_seconds';
 refs:=jsonb_build_object('ci_observation_state','CALLER_EVIDENCE/ci-run-observation/v1/ci_observation_state',
  'ci_wait_age_seconds','FACT_PRODUCER/ci_wait_age_seconds/'||rev);
 meta:=jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND','groups',
  jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,'fact_resolver_refs',refs,
    'moments',jsonb_build_array(jsonb_build_object('context',ctx,'disposition','APPLICABLE_DUE')))));
 -- Compare the same installed rules before the proposed successors depend on the new fact.
 age0:=private.lf_d06_ci_wait_fact_v1(eid,step0,'9001');
 obs_base:=subject0||jsonb_build_object('evidence_schema_version','ci-run-observation/v1','status','in_progress','conclusion',NULL,'validation_report',NULL,
   'observed_at',to_char(date_trunc('second',now0) AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'));
 FOR a IN SELECT unnest(ARRAY[threshold0,threshold0+1,threshold0+2]) LOOP
   obs:=obs_base||jsonb_build_object('created_at',to_char((date_trunc('second',now0)-make_interval(secs=>a)) AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'));
   code0:='ENF_CI_STALLED';
   IF a=threshold0+2 THEN
     code0:='ENF_CI_REJECTED';
     obs:=obs||'{"status":"completed"}';
     obs:=obs||'{"conclusion":"failure","validation_report":{"verdict":"FAIL","failure_count":1,"domains_not_run":[],"failures":[{"domain":"github_actions","code":"TESTING_OBLIGATIONS_CI_JOB_FAILED","action":"Correct exact job","job_name":"fixture","job_id":42,"conclusion":"failure"}]}}';
   END IF;
   src:=jsonb_build_object('verified',true,'state','VERIFIED','source','SERVER_GITHUB_PUBLIC','run_id','9001','g05_verified',true,
      'observation',obs,'expected_subject',subject0,'deadline',limit0,'stall_after_seconds',threshold0,'wait_fact',age0);
   legacy_result:=private.lf_d06_transition_ci_v1(ctx,src-'wait_fact',now0,limit0,'ALLOW_WITH_UNDETERMINED');
   r:=private.lf_d06_transition_ci_v1(ctx,src,now0,limit0,'ALLOW_WITH_UNDETERMINED');
   parity_ok:=parity_ok AND (legacy_result->'applied')=(r->'applied') AND legacy_result->>'decision'=r->>'decision'
       AND jsonb_array_length(r->'applied')=1 AND r#>>'{applied,0,rule_code}'=code0;
   observations:=observations||jsonb_build_array(jsonb_build_object('case',code0,'age',a,'before',legacy_result->'applied','after',r->'applied'));
 END LOOP;
 outcome:=outcome||jsonb_build_object('legacy_parity',parity_ok);
 -- The D07 regression already published the v1 fixture; use its legal CAMBIO
 -- path to exercise the exact successor condition. Production #6077 remains
 -- REVISION of an unpublished candidate. No real judgment or promotion.
 FOR req IN SELECT value FROM jsonb_array_elements(reqs) LOOP
   req:=req||jsonb_build_object('plazo_dias',0,'aplicabilidad',meta);
   IF req->>'tipo'='REVISION' THEN req:=(req-ARRAY['version_anterior','hash_anterior','motivo_revision'])||jsonb_build_object('tipo','CAMBIO'); END IF;
   r:=plataforma.nucleo_regla_proponer_v1(req,true);
   IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'P2C_FIXTURE_PROPOSE %',r; END IF;
   ev:=plataforma.nucleo_regla_evaluar_v1(req->>'codigo',false);
   SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)) INTO pts FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO';
   PERFORM plataforma.nucleo_juicio_registrar_v1(jsonb_build_object('regla',req->>'codigo','hash_evaluado',ev->>'hash_paquete',
      'veredicto','PASS','juez','AUTOTEST_P2C','modo','CONTEXTO_ACTUAL','revisor_es_productor',false,'llamadas_modelo',0,
      'evidencia_ref','PG17 rolled back fixture only','puntajes',pts));
   r:=plataforma.nucleo_regla_promover_v1(req->>'codigo');
   IF r->>'resultado'='PENDIENTE_DECISION' THEN r:=plataforma.nucleo_regla_promover_v1(req->>'codigo',
     jsonb_build_object('autoridad',req->>'autoridad','decision','APROBAR','motivo','PG17 only')); END IF;
   IF r->>'resultado' NOT IN ('PROMOVIDA_AUTO','PROMOVIDA_MANUAL') THEN RAISE EXCEPTION 'P2C_FIXTURE_PROMOTE %',r; END IF;
 END LOOP;
 -- Copy the real recorder shape from the bridge. Canonical CI and outer
 -- digests are recomputed only for synthetic carriers in this transaction.
 SELECT * INTO old FROM private.lf_execution_transition_receipts_v1
 WHERE decision_material ? 'd06_ci' AND occurrence IS NOT NULL ORDER BY seq LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'P2C_MISSING_RECORDER_FIXTURE'; END IF;
 FOR a IN SELECT unnest(ARRAY[threshold0-1,threshold0,threshold0+1]) LOOP
   run0:=(10000+a)::text;
   occ:=old.occurrence||jsonb_build_object('execution_id',eid,'step_id',step0,'event_id','lf-harness://transition/p2c-'||run0);
   ci:=((old.decision_material->'d06_ci')-'receipt_sha256'::text)||jsonb_build_object('requested_run_id',run0);
   ci:=ci||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(ci));
   core:=old.decision_material||jsonb_build_object('execution_id',eid,'step_id',step0,'occurrence',occ,'d06_ci',ci);
   INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
      stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
      occurrence,receipt_sha256,recorded_at,decision_material)
   VALUES(eid,step0,old.stage,old.event,old.decision,old.codes,old.stage_context_state,old.stage_context_sha256,
      old.structural_receipt_sha256,old.normative_status,old.normative_reason,old.normative_calculation_digest,
      occ,private.lf_sha256_jsonb_v1(core),now0-make_interval(secs=>a),core);
   age0:=private.lf_d06_ci_wait_fact_v1(eid,step0,run0);
   src:=jsonb_build_object('state','UNAVAILABLE','verified',false,'run_id',run0,'deadline',limit0,'stall_after_seconds',threshold0,
      'code','CI_READER_UNAVAILABLE','wait_fact',age0);
   r:=private.lf_d06_transition_ci_v1(ctx,src,now0,limit0,'ALLOW_WITH_UNDETERMINED');
   key0:=CASE WHEN a<threshold0 THEN 'age_below' WHEN a=threshold0 THEN 'age_at' ELSE 'age_above' END;
   effect0:=CASE WHEN a<threshold0 THEN 'ESPERAR' ELSE 'CORREGIR' END;
   code0:=CASE WHEN a<threshold0 THEN 'ENF_CI_PENDING' ELSE 'ENF_CI_UNDETERMINED_EXPIRED' END;
   applied:=r->'applied';
   ok0:=age0#>>'{resolved,ci_wait_age_seconds}'=a::text AND r->>'decision'=effect0
    AND jsonb_array_length(applied)=1 AND applied->0->>'rule_code'=code0
    AND nullif(applied->0->>'action','') IS NOT NULL AND r->'effect_authority'='false'
    AND (CASE WHEN a<threshold0 THEN r#>>'{wait,next_action}'='RECONSULT_SAME_SUBJECT' AND r#>>'{wait,timeout_action}' IS NOT NULL
              ELSE r#>>'{repair,next_action}'='D07_CORRECT_SAME_CARRIER' AND r->'wait'='null' END);
   observations:=observations||jsonb_build_array(jsonb_build_object('case',key0,'age',age0,'decision',r->>'decision','applied',applied,'wait',r->'wait','repair',r->'repair','receipt_sha256',r->>'receipt_sha256'));
   outcome:=outcome||jsonb_build_object(key0,coalesce(ok0,false),
      'anchor_verified',coalesce(age0->>'anchor_receipt_sha256'=private.lf_sha256_jsonb_v1(core),false));
   IF a<threshold0 THEN
     -- An earlier carrier deadline still wins, even with a rule that waits.
     r:=private.lf_d06_transition_ci_v1(ctx,src,now0,now0,'ALLOW_WITH_UNDETERMINED');
     outcome:=outcome||jsonb_build_object('earlier_deadline',r->>'decision'='CORREGIR' AND r->'wait'='null');
     -- The next valid receipt, closer to now, cannot reset the first anchor.
     core:=core||jsonb_build_object('transport',jsonb_build_object('fixture','second'));
     INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
      stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
      occurrence,receipt_sha256,recorded_at,decision_material)
     VALUES(eid,step0,old.stage,old.event,old.decision,old.codes,old.stage_context_state,old.stage_context_sha256,
      old.structural_receipt_sha256,old.normative_status,old.normative_reason,old.normative_calculation_digest,
      occ,private.lf_sha256_jsonb_v1(core),now0,core);
     outcome:=outcome||jsonb_build_object('no_reset',private.lf_d06_ci_wait_fact_v1(eid,step0,run0)=age0);
   END IF;
 END LOOP;
 outcome:=outcome||jsonb_build_object(
   'foreign',private.lf_d06_ci_wait_fact_v1(eid,'different-step',run0)#>'{resolved,ci_wait_age_seconds}'='null',
   'missing',private.lf_d06_ci_wait_fact_v1(eid,step0,'99999')#>'{resolved,ci_wait_age_seconds}'='null',
   'forged',private.lf_fact_producer_apply_v1(jsonb_build_object('execution_id',eid,'step_id',step0,'run_id',run0,'ci_wait_age_seconds',1),
      'ci_wait_age_seconds',(SELECT implementation FROM private.lf_component_revisions_v1 WHERE revision_sha256=rev)) IS NULL);
 age0:=private.lf_d06_ci_wait_fact_v1(eid,step0,'9001');
 obs_base:=subject0||jsonb_build_object('evidence_schema_version','ci-run-observation/v1','status','in_progress','conclusion',NULL,'validation_report',NULL,
   'observed_at',to_char(date_trunc('second',now0) AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'));
 FOR a IN SELECT unnest(ARRAY[threshold0-1,threshold0,threshold0+1]) LOOP
   obs:=obs_base||jsonb_build_object('created_at',to_char((date_trunc('second',now0)-make_interval(secs=>a)) AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'));
   src:=jsonb_build_object('verified',true,'state','VERIFIED','source','SERVER_GITHUB_PUBLIC','run_id','9001','g05_verified',true,
      'observation',obs,'expected_subject',subject0,'deadline',limit0,'stall_after_seconds',threshold0,'wait_fact',age0);
   r:=private.lf_d06_transition_ci_v1(ctx,src,now0,limit0,'ALLOW_WITH_UNDETERMINED');
   key0:=CASE WHEN a<threshold0 THEN 'nonterminal_below' WHEN a=threshold0 THEN 'nonterminal_at' ELSE 'nonterminal_above' END;
   code0:=CASE WHEN a<threshold0 THEN 'ENF_CI_PENDING' ELSE 'ENF_CI_STALLED' END;
   applied:=r->'applied';
   observations:=observations||jsonb_build_array(jsonb_build_object('case',key0,'age',a,'decision',r->>'decision','applied',applied,'receipt_sha256',r->>'receipt_sha256'));
   outcome:=outcome||jsonb_build_object(key0,coalesce(jsonb_array_length(applied)=1 AND applied->0->>'rule_code'=code0,false));
 END LOOP;
 obs:=obs||'{"status":"completed","conclusion":"success"}';
 r:=private.lf_d06_transition_ci_v1(ctx,src||jsonb_build_object('observation',obs),now0,limit0,'ALLOW_WITH_UNDETERMINED');
 outcome:=outcome||jsonb_build_object('terminal_pass',r->>'decision'='LEGACY' AND jsonb_array_length(r->'applied')=0);
 obs:=obs||'{"conclusion":"failure","validation_report":{"verdict":"FAIL","failure_count":1,"domains_not_run":[],"failures":[{"domain":"github_actions","code":"TESTING_OBLIGATIONS_CI_JOB_FAILED","action":"Correct exact job","job_name":"fixture","job_id":42,"conclusion":"failure"}]}}';
 r:=private.lf_d06_transition_ci_v1(ctx,src||jsonb_build_object('observation',obs),now0,limit0,'ALLOW_WITH_UNDETERMINED');
 outcome:=outcome||jsonb_build_object('rejected',jsonb_array_length(r->'applied')=1 AND r#>>'{applied,0,rule_code}'='ENF_CI_REJECTED',
 'no_effect',r->'effect_authority'='false' AND r->'terminal_response_allowed'='false',
 'no_overlap',NOT EXISTS(SELECT FROM jsonb_each(outcome) WHERE key IN ('age_below','age_at','age_above','nonterminal_below','nonterminal_at','nonterminal_above','terminal_pass') AND value IS DISTINCT FROM 'true'::jsonb));
 INSERT INTO p2c_results VALUES(outcome||jsonb_build_object('observations',observations));
END $tests$;
SELECT value FROM p2c_results;
