-- PG17. Run within the disposable IG fixture after V1 and the quiz migration.
DO $assert$
DECLARE
  old_suite constant text:='TS-IG-OP-ADMISSION-V1';
  new_suite constant text:='TS-IG-OP-ADMISSION-V2';
  q jsonb;
  failures text[]:='{}';
BEGIN
  IF current_setting('server_version_num')::int/10000<>17 OR current_setting('listen_addresses')<>'' THEN
    RAISE EXCEPTION 'PG17_ISOLATED_ONLY';
  END IF;
  IF (SELECT count(*) FROM public.lf_test_suite_cases a JOIN public.lf_test_suite_cases b USING(test_code)
      WHERE a.suite_code=old_suite AND b.suite_code=new_suite AND a.test_order BETWEEN 1 AND 10
      AND (to_jsonb(a)-ARRAY['suite_code','created_by_execution_id','created_at','updated_at'])
        = (to_jsonb(b)-ARRAY['suite_code','created_by_execution_id','created_at','updated_at']))<>10 THEN
    failures:=array_append(failures,'Preserve Q01 through Q10');
  END IF;
  SELECT input_payload INTO q FROM public.lf_test_suite_cases
    WHERE suite_code=new_suite AND test_code='Q11' AND test_type='SEMANTIC' AND execution_mode='NATIVE_REVIEW';
  IF (q @> '{"review_type":"QUALITY_PACK","independence_claimed":false,"review_context":"SAME_CONTEXT_NON_INDEPENDENT","exact_revision":true}'
     AND q->'subjects'='["SCREEN","MODULE","PROCESS","FLOW","API"]'::jsonb
     AND (SELECT count(DISTINCT (s,o)) FROM jsonb_array_elements_text(q->'subjects') s,
           jsonb_array_elements_text(q->'required') o WHERE length(trim(q->'questions'->>o))>0)=40) IS NOT TRUE THEN
    failures:=array_append(failures,'Reconcile native questions and subjects');
  END IF;
  IF (SELECT count(*) FROM public.lf_test_requirement_bindings
      WHERE suite_code IN (old_suite,new_suite) AND status='CANDIDATO' AND required AND rollback_required
      AND independent_review_required=(suite_code=old_suite))<>2
    OR EXISTS (SELECT FROM public.lf_test_suite_runs WHERE suite_code=new_suite) THEN
    failures:=array_append(failures,'Keep both candidates inactive without transferring results');
  END IF;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',array_to_string(failures,' | '); END IF;
END $assert$;
