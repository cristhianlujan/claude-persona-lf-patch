-- Uses the real P4 clone and production recorder. Fixture-only, rolled back.
UPDATE public.lf_operation_registry SET applies_to_asset_type='CAPABILITY' WHERE operation_code='P4_FIXTURE';
INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,evidence_required,source_path,execution_order)
 VALUES('P4_FIXTURE',1,'stage','PG17 only','fixture/a1',1),
       ('P4_FIXTURE',2,'local','PG17 only','fixture/a1',2);
INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_path,pass_if,fail_if,result_values,status)
 VALUES('P4_FIXTURE','A1_JUDGE','fixture/a1','[]','[]','["STEP_CLEAN_PASS","BLOCKED","RETURN_TO_ROUTER"]','ACTIVE_ENFORCEMENT');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,blocked_result_value,return_result_value)
 SELECT operation_code,step_order,step_id,'A1_JUDGE','STEP_CLEAN_PASS','BLOCKED','RETURN_TO_ROUTER'
 FROM public.lf_operation_steps WHERE operation_code='P4_FIXTURE' AND step_id IN ('stage','local');
CREATE FUNCTION pg_temp.a1_record(s text, p jsonb, trusted boolean)
 RETURNS jsonb LANGUAGE sql AS $$
 SELECT public.lf_record_operation_step_core_v1('ZZT-P4',s,'fixture/a1/'||s,p,'ZZT-P4',
  'P4_FIXTURE','CAPABILITY','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
  jsonb_build_object('valid',trusted,'server_assertions','[]'::jsonb,'server_hard_fails','[]'::jsonb),false,'A1_PG17')
$$;
CREATE TEMP TABLE a1_outputs(n int, data jsonb);
INSERT INTO a1_outputs VALUES(1,pg_temp.a1_record('stage','{"value":"first"}',true));
INSERT INTO a1_outputs VALUES(2,pg_temp.a1_record('stage','{"value":"first"}',true));
INSERT INTO a1_outputs VALUES(3,pg_temp.a1_record('local','{"value":"retry"}',false));
INSERT INTO a1_outputs VALUES(4,pg_temp.a1_record('local','{"value":"retry"}',true));
INSERT INTO a1_outputs VALUES(5,pg_temp.a1_record('local','{"value":"different"}',true));
INSERT INTO a1_outputs VALUES(6,public.lf_record_operation_step_core_v1('ZZT-P4','stage','fixture/a1/stage','{}','ZZT-P4',
  'WRONG_OPERATION','CAPABILITY','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT','{"valid":true}',false,'A1_PG17'));
SELECT jsonb_build_object(
 'outputs',(SELECT jsonb_agg(data ORDER BY n) FROM a1_outputs),
 'steps',(SELECT jsonb_agg(jsonb_build_object('step',step_id,'status',status,'ref',evidence_ref,
   'payload',(evidence_payload-'attempt_history')||jsonb_build_object('attempt_history',
      (SELECT coalesce(jsonb_agg(v-'at' ORDER BY n),'[]'::jsonb)
       FROM jsonb_array_elements(evidence_payload->'attempt_history') WITH ORDINALITY x(v,n)))) ORDER BY step_order)
   FROM public.lf_operation_execution_steps WHERE execution_id='ZZT-P4'),
 'receipts',(SELECT coalesce(jsonb_agg(jsonb_build_object('step',step_id,'event',event,'decision',decision,
   'node',decision_material#>>'{live_validation,plan,node}','live',decision_material->'live_validation',
   'integrity',receipt_sha256=private.lf_sha256_jsonb_v1(decision_material),
   'observed',decision_material->'recorder_observation','authority',decision_material->'effect_authority',
   'occurrence',decision_material->'occurrence','d07',decision_material->'d07_recovery') ORDER BY seq),'[]'::jsonb)
   FROM private.lf_execution_transition_receipts_v1 WHERE execution_id='ZZT-P4'
   AND (decision_material ? 'recorder_observation'))
);
