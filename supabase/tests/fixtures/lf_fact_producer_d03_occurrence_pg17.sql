-- Explicit synthetic occurrence boundary, following the existing D03 fixture
-- declaration and receipt shapes. No real occurrence authority is asserted.
DO $seed$
DECLARE o jsonb; b jsonb; ctx jsonb; decision0 jsonb;
BEGIN
 o:=jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1','execution_id','fact-fixture-unknown','event_id','fixture-event','authority_receipt_ref','github-oidc://fixture/repo/actions/runs/1','request_sha256',repeat('c',64),'effect_scope','NO_EFFECT','operation_revision_sha256',repeat('a',64),'event_contract_ref','fixture-event-contract','event_contract_sha256',repeat('d',64),'event_contract_version',1,'step_id','init_execution','step_contract_sha256',repeat('b',64),'harness_action','ADMIT','domain','plataforma');
 b:=jsonb_build_object('state','DECLARATION_VERIFIED','producer_ref','public.lf_execution_facts_v1(text,text)','producer_definition_sha256',encode(sha256(convert_to(pg_get_functiondef('public.lf_execution_facts_v1(text,text)'::regprocedure),'UTF8')),'hex'),'operation_revision_sha256',repeat('a',64),'step_contract_sha256',repeat('b',64),'event_contract_sha256',repeat('d',64),'normative_outputs',jsonb_build_array(jsonb_build_object('output_code','HARNESS_FACTS','resolver_id','FIXTURE_SUPABASE','fact_resolver_refs',jsonb_build_object('execution_pinned_required_contract_preserved','fixture/pin-preserved'))));
 ctx:=jsonb_build_object('stage',jsonb_build_object('lifecycle_stage','E1'),'harness',jsonb_build_object('producer_binding',b));
 decision0:=jsonb_build_object('occurrence',o,'occurrence_binding',jsonb_build_object('phase','PREPARED'));
 INSERT INTO private.lf_fact_test_context VALUES('fact-fixture-unknown',ctx);
 INSERT INTO private.lf_execution_transition_receipts_v1 VALUES('fact-fixture-unknown','init_execution','ADMIT',private.lf_sha256_jsonb_v1(decision0),decision0,o,private.lf_sha256_jsonb_v1(ctx),1,NULL);
END $seed$;
