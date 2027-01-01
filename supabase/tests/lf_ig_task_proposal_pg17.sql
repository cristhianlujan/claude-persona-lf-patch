-- Disposable PG17 only, inside the fixture transaction, after the migration.
-- Caller collects all rows from ig_results and rolls back even on failure.
DO $guard$
BEGIN
 IF current_setting('server_version_num')::int/10000<>17
    OR current_setting('listen_addresses')<>''
    OR EXISTS (SELECT FROM public.lf_operation_execution)
    OR to_regclass('supabase_migrations.schema_migrations') IS NOT NULL
 THEN RAISE EXCEPTION 'DISPOSABLE_EMPTY_PG17_REQUIRED'; END IF;
END $guard$;
CREATE TEMP TABLE ig_cases AS
WITH subjects(actor,channel) AS (VALUES
 ('PERFIL-PROCESS-ARCHITECT-LF','OPERACIONES'),('PERFIL-DATA-ARCHITECT-LF','PROGRAMACION'),
 ('PERFIL-PRODUCT-DIRECTOR-LF','PRODUCTO'),('PERFIL-QUALITY-PACK','PRODUCTO'),
 ('PERFIL-SECURITY-ARCHITECT-LF','OPERACIONES'))
 SELECT actor||'-'||kind scenario,actor,channel,kind,'REVISAR' task,'SALY' business,true expected
 FROM subjects CROSS JOIN unnest(ARRAY['MODULE','PROCESS','FLOW','API']) t(kind)
 UNION ALL SELECT name,actor,channel,kind,task,business,expected FROM (VALUES
 ('source-contract','PERFIL-DATA-ARCHITECT-LF','OPERACIONES','MODULE','IDENTIFICAR PRODUCTORES DE INVENTARIO','LF',true),
 ('functional','PERFIL-PROCESS-ARCHITECT-LF','OPERACIONES','PROCESS','EVALUACIÓN FUNCIONAL DE COMPRAS','SALY',true),
 ('guards','PERFIL-PROCESS-ARCHITECT-LF','OPERACIONES','FLOW','COMPLETAR GUARDAS DE PEDIDOS','LF',true),
 ('validate-contract','PERFIL-DATA-ARCHITECT-LF','OPERACIONES','API','VALIDAR CONTRATOS DE ENTRADA','SALY',true),
 ('not-contract','PERFIL-DATA-ARCHITECT-LF','OPERACIONES','API','VALIDAR CONTRATOSX','SALY',false),
 ('exclude-contract','PERFIL-DATA-ARCHITECT-LF','OPERACIONES','API','NO VALIDAR CONTRATOS','SALY',false),
 ('bad-prefix','PERFIL-PROCESS-ARCHITECT-LF','OPERACIONES','FLOW','NO COMPLETAR GUARDAS','LF',false),
 ('false-match','PERFIL-DATA-ARCHITECT-LF','OPERACIONES','API','REVISAR MARCA VISUAL','SALY',false),
 ('lf','PERFIL-DATA-ARCHITECT-LF','PRODUCTO','MODULE','REVIEW_INPUTS','LF',true),
 ('same-profile-other-task','PERFIL-DATA-ARCHITECT-LF','PRODUCTO','MODULE','EXPORT','LF',false),
 ('visual','PERFIL-UI-ARCHITECT','PRODUCTO','MODULE','EVALUAR','SALY',false),
 ('unrelated','PERFIL-QUALITY-PACK','PRODUCTO','API','RENDER','SALY',false),
 ('unknown','PERFIL-QUALITY-PACK','PRODUCTO','DOC','VALIDAR','SALY',false),
 ('screen','PERFIL-PRODUCT-DIRECTOR-LF','PRODUCTO','PANTALLA','REVISAR','LF',false),
 ('bad-channel','PERFIL-PROCESS-ARCHITECT-LF','PRODUCTO','FLOW','REVISAR','SALY',false),
 ('no-authority','PERFIL-GAMIFICATION-SYSTEM-ARCHITECT','PRODUCTO','FLOW','REVISAR','LF',false),
 ('other-domain','PERFIL-PROCESS-ARCHITECT-LF','OPERACIONES','API','EVALUAR','OTHER',false),
 ('missing-business','PERFIL-DATA-ARCHITECT-LF','PRODUCTO','MODULE','REVIEW',NULL,false),
 ('missing-task','PERFIL-DATA-ARCHITECT-LF','PRODUCTO','MODULE',NULL,'LF',false),
 ('legacy','PERFIL-QUALITY-PACK','PRODUCTO','MODULE','VALIDAR','SALY',false),
 ('wrong-profile','PERFIL-PROCESS-ARCHITECT-LF','OPERACIONES','MODULE','EVALUAR','SALY',false),
 ('crossed-scope','PERFIL-DATA-ARCHITECT-LF','PROGRAMACION','MODULE','ANALIZAR','SALY',false),
 ('not-admitted','PERFIL-DATA-ARCHITECT-LF','PROGRAMACION','API','VALIDAR','SALY',false),
 ('withdrawn','PERFIL-DATA-ARCHITECT-LF','PROGRAMACION','API','VALIDAR','SALY',false),
 ('one-left','PERFIL-QUALITY-PACK','OPERACIONES','FLOW','VALIDAR','SALY',true)
 ) s(name,actor,channel,kind,task,business,expected);
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,started_at,manifest)
 SELECT 'ZZT-IG-'||scenario,'EJECUCION_PERFIL_LF','PERFIL',actor,
   CASE WHEN scenario='withdrawn' THEN 'COMPLETED' ELSE 'IN_PROGRESS' END,
   CASE WHEN scenario='legacy' THEN '-infinity'::timestamptz ELSE clock_timestamp() END,
   jsonb_build_object('executor_mode','GPT_NATIVE','router_profile_handoff',jsonb_build_object(
    'profile_code',CASE WHEN scenario='wrong-profile' THEN 'OTHER' ELSE actor END,
    'operation_code','EJECUCION_PERFIL_LF','channel',channel,'business',business,
    'profile_execution_allowed',scenario<>'not-admitted',
    'literal_request','Input Governance alone is not evidence of applicability',
    'semantic_request',jsonb_build_object('router_action_binding',jsonb_build_object('profile_task_intent',task)),
    'scope',jsonb_build_object('target_type',kind,'resolution_status','UNRESOLVED')))
 FROM ig_cases;
INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload)
 SELECT 'ZZT-IG-'||scenario,'input_validate','STEP_PASS_WITH_EVIDENCE',jsonb_build_object(
   'resolved_scope',jsonb_build_object('target_type',CASE WHEN scenario='crossed-scope' THEN 'FLOW' ELSE kind END,
   'resolution_status','RESOLVED','resolved_screen_code',CASE WHEN kind='PANTALLA' THEN 'TEST' END))
 FROM ig_cases;
CREATE TEMP TABLE ig_results(scenario text,passed boolean,details jsonb);
GRANT SELECT ON ig_cases TO service_role;
GRANT INSERT,SELECT ON ig_results TO service_role;
SET LOCAL ROLE service_role;
DO $cases$
DECLARE
 t record; eid text; plan jsonb; req jsonb; result jsonb; proposal jsonb; rejected jsonb; action jsonb;
 code constant text:='LF-IG-OBJECT-REVIEW-V1'; screen constant text:='INPUT_GOVERNANCE_CONTEXT_PACK';
BEGIN
 FOR t IN SELECT * FROM ig_cases ORDER BY scenario LOOP
 BEGIN
  eid:='ZZT-IG-'||t.scenario;
  plan:=public.lf_profile_execution_plan_for_run_v1(eid,NULL);
  req:=public.lf_profile_policy_selection_prepare_v1(eid);
  SELECT x INTO proposal FROM jsonb_array_elements(nullif(plan->'content_findings','null'::jsonb)) x
   WHERE x->>'finding_code'='INPUT_GOVERNANCE_PROPOSED';
  action:=jsonb_build_object('decision','SELECTED','selected_policy_codes',jsonb_build_array(code),
    'reason','Check the source and the producer contract before claiming readiness');
  result:=public.lf_profile_policy_selection_finalize_v1(req,action);
  INSERT INTO ig_results VALUES (t.scenario,
    (proposal IS NOT NULL)=t.expected
    AND (coalesce(result->>'status','')='VALID')=t.expected
    AND (t.scenario NOT IN ('unknown','unrelated','visual','same-profile-other-task') OR
      NOT (plan->'skill_candidates' @> jsonb_build_array(jsonb_build_object('skill_code',screen))))
    AND (NOT t.expected OR (
       plan->>'status'='READY' AND proposal->>'target_type'=t.kind
       AND proposal->>'execution_id'=eid AND proposal->>'profile_code'=t.actor
       AND proposal->>'candidate_set_sha256'=req->>'candidate_set_sha256'
       AND proposal->'policy'=result#>'{selected_policies,0}' AND proposal->'effect_authority'='false'::jsonb
       AND NOT (plan->'skill_candidates' @> jsonb_build_array(jsonb_build_object('skill_code',screen)))
       AND NOT (plan->'skills' @> jsonb_build_array(jsonb_build_object('skill_code',screen))))),
    jsonb_build_object('expected',t.expected,'proposal',proposal IS NOT NULL,
      'plan',plan->>'status','decision',result->>'status','error',result->>'blocking_code'));
  IF t.scenario='screen' THEN
    INSERT INTO ig_results VALUES ('screen-skill-retained',plan->'skill_candidates' @>
     jsonb_build_array(jsonb_build_object('skill_code',screen)),plan->'selected_skill_codes');
  ELSIF t.scenario='legacy' THEN
    INSERT INTO ig_results VALUES ('legacy-digest-retained',req->>'candidate_set_sha256'=
      encode(sha256(convert_to('[]','UTF8')),'hex') AND NOT(req?'task_target_type'),req->'candidate_count');
  ELSIF t.scenario='lf' THEN
    result:=public.lf_profile_policy_selection_finalize_v1(req,
      '{"decision":"NONE","selected_policy_codes":[],"reason":"No material dependency"}');
    rejected:=public.lf_profile_policy_selection_finalize_v1(req||'{"candidate_count":99}',action);
    INSERT INTO ig_results VALUES ('semantic-none-and-forgery',result->>'status'='VALID'
      AND result->>'decision'='NONE' AND rejected->>'blocking_code'='POLICY_SELECTION_REQUEST_STALE_OR_FORGED',
      jsonb_build_array(result->>'status',rejected->>'blocking_code'));
  ELSIF t.scenario='one-left' THEN
    result:=public.lf_profile_execution_plan_for_run_v1(eid,jsonb_build_object(
      'selected_skill_codes',jsonb_build_array(screen),'reason','Test incompatibility',
      'evidence_refs',jsonb_build_array('fixture://scope'),'review_mode','CURRENT_CONTEXT_REVIEW',
      'descriptor_revisions',jsonb_build_object(screen,'sha256:invalid')));
    INSERT INTO ig_results VALUES ('selection-rejected',
      result->>'blocking_code'='SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES',
      result->'blocking_code');
  END IF;
 EXCEPTION WHEN others THEN
  INSERT INTO ig_results VALUES(t.scenario,false,jsonb_build_object('sqlstate',SQLSTATE,'message',SQLERRM));
 END;
 END LOOP;
END $cases$;
RESET ROLE;
-- Exercise the unique-input shortcut with a single remaining explicit
-- READ_ONLY neighbour. This is the last case in the disposable transaction.
SAVEPOINT singleton;
UPDATE public.lf_skill_selector_policy_v1 SET enabled=false
 WHERE profile_code='PERFIL-QUALITY-PACK' AND skill_code='*';
UPDATE public.lf_skill_catalog_v1 SET input_required=ARRAY['execution_id']
 WHERE skill_code='SCREEN_RULES_SNAPSHOT';
SET LOCAL ROLE service_role;
INSERT INTO ig_results
 SELECT 'no-implicit-neighbour',jsonb_array_length(p->'skill_candidates')=1
   AND p#>>'{skill_candidates,0,skill_code}'='SCREEN_RULES_SNAPSHOT'
   AND p->>'skill_selection_status'='SKILL_SELECTION_PENDING_FINDING'
   AND NOT (p->'skills' @> '[{"skill_code":"SCREEN_RULES_SNAPSHOT"}]'),
   p->'skill_selection_status'
 FROM (SELECT public.lf_profile_execution_plan_for_run_v1('ZZT-IG-one-left',NULL) p) q;
RESET ROLE;
RELEASE SAVEPOINT singleton;
DO $assert$
DECLARE errors text[];
BEGIN
 SELECT array_agg(scenario ORDER BY scenario) INTO errors FROM ig_results WHERE passed IS NOT TRUE;
 IF cardinality(errors)>0 THEN RAISE EXCEPTION 'IG_TASK_PROPOSAL_FAIL %',errors; END IF;
END $assert$;
