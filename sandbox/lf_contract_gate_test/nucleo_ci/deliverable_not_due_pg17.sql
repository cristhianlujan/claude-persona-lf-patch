-- Paso 70 con salidas de varios perfiles que declaran que no hay entrega completa. Funciones y contratos publicados, datos de prueba.
DO $roles$BEGIN
 IF to_regrole('service_role') IS NULL THEN CREATE ROLE service_role; END IF;
END$roles$;
ALTER TABLE public.lf_operation_execution ADD COLUMN IF NOT EXISTS created_at timestamptz;
UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object('business','SALY',
 'input_sha256','sha256:'||repeat('c',64),'router_profile_handoff',
 jsonb_build_object('business','SALY','request_sha256',repeat('c',64))) WHERE execution_id='run';

CREATE FUNCTION pg_temp.paso70(perfil text, salida jsonb) RETURNS jsonb LANGUAGE plpgsql AS $f$
DECLARE hash text:=encode(sha256(convert_to(salida::text,'UTF8')),'hex'); v jsonb; j jsonb;
BEGIN
 UPDATE public.lf_operation_execution SET target_code=perfil WHERE execution_id='run';
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_build_object(
  'raw_output_sha256',hash,'candidate_digest','sha256:'||hash,'profile_output',salida)
  WHERE execution_id='run' AND step_id='execute_profile';
 v:=jsonb_build_object('review_mode','CURRENT_CONTEXT_REVIEW','verdict','PASS_REVIEWED_CURRENT_CONTEXT',
  'candidate_sha256',hash,'scope_packet_sha256',repeat('b',64),'reviewer_is_producer',true,
  'producer_independence_proven',false,'model_call_count',0,'blocking_codes','[]'::jsonb,'unsupported_claims','[]'::jsonb);
 j:=v||jsonb_build_object('source_refs',jsonb_build_array('fixture'),'resolved_context_refs',jsonb_build_array('fixture'),
  'router_direct_consistency','NOT_TESTED','counterfactual_result','PASS','decision_checks',
  (SELECT jsonb_object_agg(k,'{"result":true}'::jsonb) FROM unnest(string_to_array('context_resolution_valid evidence_supported decision_resolves_objective authority_resolution_valid constraints_preserved claims_authorized materiality_handled_correctly tradeoff_defensible acceptance_detects_wrong_implementation handoff_implementation_ready counterfactual_trajectory',' ')) k)
  ||'{"router_direct_consistency":{"result":"not_applicable","applicability":"ROUTER_ONLY"}}'::jsonb);
 RETURN public.lf_profile_step70_clean_eval_context_verify_v1('run',
  v||jsonb_build_object('status','PASS','validator_status','PASS','judge_v3_evidence',j,'result',v));
END $f$;

CREATE TEMP TABLE casos(n int, perfil text, salida jsonb, falta text[]);
INSERT INTO casos VALUES
 -- Forma de EXEC-PROFILE-GATE2-510B47AF426245E32CBB6B2D, con contenido de prueba.
 (1,'PERFIL-PRODUCT-DIRECTOR-LF','{"worker":"product_director_lf","output_type":"PRODUCT_MISSING_INPUT_STATE","self_verdict":"NEEDS_INPUT","deliverable_created":{"why_blocking":"Falta decidir quién confirma la baja.","why_required":["Autoridad de la baja"],"missing_fields":[{"id":"P1","missing_field":"Autoridad de la baja","options":["RRHH","Soporte"]}],"safe_next_gate":{"action":"RETURN_TO_ORCHESTRATOR","target":"Orchestrator"},"risk_if_assumed":["Baja errónea"],"next_input_needed":"Resolver P1"}}','{}'),
 (2,'PERFIL-PRODUCT-DIRECTOR-LF','{"output_type":"BLOCKED_PRODUCT_RISK","self_verdict":"BLOCKED_PRODUCT_RISK","deliverable_created":{"blockers":["Promesa financiera no autorizada"]}}','{}'),
 (3,'PERFIL-PRODUCT-DIRECTOR-LF','{"output_type":"PRODUCT_DIRECTION_SPEC","deliverable_created":{"acceptance_criteria":[{"id":"A1"}]}}','{}'),
 -- La entrega completa sigue exigiendo sus criterios, y un tipo desconocido no se libra.
 (4,'PERFIL-PRODUCT-DIRECTOR-LF','{"output_type":"PRODUCT_DIRECTION_SPEC","deliverable_created":{}}','{deliverable_created.acceptance_criteria}'),
 (5,'PERFIL-PRODUCT-DIRECTOR-LF','{"output_type":"OTRO","deliverable_created":{"missing_fields":["x"]}}','{deliverable_created.acceptance_criteria}'),
 (6,'PERFIL-UI-ARCHITECT','{"self_verdict":"NEEDS_INPUT","blocked":true,"missing_inputs":["estado"],"safe_assumptions_available":false,"question_to_orchestrator":"¿Qué estado rige?","pipeline_action":"RETURN_TO_ORCHESTRATOR"}','{}'),
 (7,'PERFIL-UI-ARCHITECT','{"output_type":"PRODUCTION_UI_SPEC","pipeline_action":"CONTINUE","deliverable_created":{"states":[{"id":"s"}]}}','{deliverable_created.component_tree}'),
 (8,'PERFIL-UI-ARCHITECT','{"output_type":"PRODUCTION_UI_SPEC","deliverable_created":{"states":[{"id":"s"}],"component_tree":[{"id":"c"}]}}','{}'),
 -- Procesos devuelve sin mapa, como EXEC-PROFILE-GATE2-65B90140C481A7B6646432FE.
 (9,'PERFIL-PROCESS-ARCHITECT-LF','{"status":"RETURN_TO_ORCHESTRATOR","process":{"nodes":[],"transitions":[],"decisions":[]}}','{}'),
 (10,'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','{"status":"NEEDS_MORE_EVIDENCE","causal_chain":[]}','{}'),
 (11,'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','{"status":"SYSTEMIC_REPAIR_SPEC","causal_chain":[]}','{causal_chain,closure_proof.proof_obligations}'),
 -- Un dictamen de devolución sobre otra entrega no libra a Quality Pack de traer su evidencia.
 (12,'PERFIL-QUALITY-PACK','{"verdict":"RETURN_TO_ORCHESTRATOR","evidence_map":[]}','{evidence_map}'),
 -- Un perfil nuevo, sin nada escrito para él en la regla.
 (13,'PERFIL-NUEVO','{"status":"NEEDS_INPUT","missing_inputs":["plazo"],"blocking_reason":"Sin plazo no hay cálculo."}','{}'),
 (14,'PERFIL-NUEVO','{"status":"READY_FOR_REVIEW","informe":[]}','{informe}');
INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,valid_from)
 VALUES('NUCLEO','DELIVERABLE_REQUIRED:PERFIL-NUEVO','{"type":"nuevo","collections":["informe"]}','JSON','REAL',now()-interval '1 day');

-- Control negativo: antes del arreglo, las salidas sin entrega se rechazan sin decir por qué.
DO $antes$
DECLARE c record; r jsonb;
BEGIN
 FOR c IN SELECT * FROM casos WHERE n IN (1,2,6,9,10,13) LOOP
  r:=pg_temp.paso70(c.perfil,c.salida);
  ASSERT r->>'blocking_code'='BLOCK_PROFILE_NATIVE_SEMANTIC_JUDGE_NOT_PASS' AND NOT r?'details',c.n||r::text;
 END LOOP;
 -- La devolución salía sin decir qué decisiones faltan.
 FOR c IN SELECT * FROM casos WHERE n IN (1,6) LOOP
  r:=public.lf_profile_result_router_return_classify_v1(c.salida,'pedido','run',c.perfil);
  ASSERT r->>'status'='RETURN_TO_ROUTER' AND
   r#>'{router_return_request,unresolved_payload,missing_fields}'='null'::jsonb,c.n||r::text;
 END LOOP;
 ASSERT public.lf_profile_result_router_return_classify_v1((SELECT salida FROM casos WHERE n=13),'pedido','run',
  'PERFIL-NUEVO')->>'code'='PROFILE_RESULT_UNTYPED_ROUTING_SIGNAL';
END $antes$;

-- MIGRATION
DO $despues$
DECLARE c record; r jsonb; d jsonb; base jsonb; f jsonb;
BEGIN
 FOR c IN SELECT * FROM casos ORDER BY n LOOP
  r:=pg_temp.paso70(c.perfil,c.salida);
  IF c.falta='{}' THEN
   ASSERT r->>'status'='CLEAN_CONTEXT_EVAL_VERIFIED',c.n||r::text;
  ELSE
   ASSERT r->>'status'='BLOCKED' AND r#>'{details,hard_fails}'=
    (SELECT jsonb_agg('DELIVERABLE_REQUIRED:'||x) FROM unnest(c.falta) x),c.n||r::text;
  END IF;
 END LOOP;
 -- Devolución al orquestador: forma del esquema de Producto, forma anterior en la raíz y UI.
 base:=(SELECT salida FROM casos WHERE n=1);
 d:=public.lf_profile_result_router_return_classify_v1(base,'pedido','run','PERFIL-PRODUCT-DIRECTOR-LF');
 ASSERT d->>'status'='RETURN_TO_ROUTER' AND d#>'{router_return_request,unresolved_payload,missing_fields}'
  =base#>'{deliverable_created,missing_fields}',d::text;
 f:='{"output_type":"PRODUCT_MISSING_INPUT_STATE","missing_fields":["a"],"why_required":["b"],"risk_if_assumed":["c"],"safe_next_gate":{"action":"d"}}';
 d:=public.lf_profile_result_router_return_classify_v1(f,'pedido','run','PERFIL-PRODUCT-DIRECTOR-LF');
 ASSERT (d#>'{router_return_request,unresolved_payload}') @> (f-'output_type'),d::text;
 d:=public.lf_profile_result_router_return_classify_v1((SELECT salida FROM casos WHERE n=6),'pedido','run','PERFIL-UI-ARCHITECT');
 ASSERT d->>'status'='RETURN_TO_ROUTER' AND d#>>'{router_return_request,unresolved_payload,missing_fields,0}'='estado',d::text;
 d:=public.lf_profile_result_router_return_classify_v1((SELECT salida FROM casos WHERE n=13),'pedido','run','PERFIL-NUEVO');
 ASSERT d->>'redirect_kind'='PROFILE_MISSING_INPUT' AND d#>>'{router_return_request,unresolved_payload,missing_fields,0}'='plazo',d::text;
 -- Sin decir qué falta sigue sin poder devolverse.
 d:=public.lf_profile_result_router_return_classify_v1('{"status":"NEEDS_INPUT"}','pedido','run','PERFIL-NUEVO');
 ASSERT d->>'code'='PROFILE_RESULT_UNTYPED_ROUTING_SIGNAL',d::text;
 d:=public.lf_profile_result_router_return_classify_v1(jsonb_set(f,'{missing_fields}','[]'),'pedido','run','PERFIL-PRODUCT-DIRECTOR-LF');
 ASSERT d->>'code'='PROFILE_RESULT_PRODUCT_MISSING_INPUT_CONTRACT_INVALID',d::text;
END $despues$;
ROLLBACK;
