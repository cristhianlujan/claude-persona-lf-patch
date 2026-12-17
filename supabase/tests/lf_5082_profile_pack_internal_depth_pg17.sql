-- Appended to the existing PG17 step 170 rollback replay before its final ROLLBACK.
-- The existing 18-step ledger is a structural fixture. No live data writes.
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
VALUES ('EXEC-DB-TRAIN-PR0-'||left(:'pack_migration_code',14)||'-R1','ACTUALIZACION_DB_LF','MIGRATION',:'pack_migration_code','cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'pack_migration_code'||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":0,"train_run_id":"1"}');
\i :pack_migration
CREATE TEMP TABLE pack_preserved AS SELECT * FROM public.lf_operation_execution_steps;
DO $tests$
DECLARE e text:='EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001'; p jsonb; m jsonb; bad jsonb; v jsonb; n int; rev text; rubric text:='PASS_MIN_SCORE: 80/100'||chr(10)||'Fixture thresholds only; no real candidate claim.'; rubric_path text:='judges/score_rubric.md'; rubric_sha text; actual_rubric text:=$actual_rubric$# Score Rubric — Process Architect LF/SALY

## PASS / ready for semantic review

| Dimensión | Peso | Evidencia que debe revisar Quality Pack |
|---|---:|---|
| Coherencia funcional | 20% | Los resultados y decisiones satisfacen la necesidad validada por su owner |
| Cobertura del proceso | 20% | Actores, inicio, finales, variantes, transiciones y controles ejercitados |
| Trazabilidad | 15% | Reglas, actividades, decisiones y escenarios ligados a source refs exactas |
| Gestión de excepciones | 15% | Rechazo, reintento, recuperación, fallback y responsabilidad explícitos |
| Reutilización y desacoplamiento | 10% | Comparación con activos existentes y consumidores separados |
| Capacidad de análisis crítico | 10% | Contradicciones, opciones, supuestos y riesgos relevantes fundamentados |
| Simplicidad operativa | 10% | Número de handoffs, observabilidad, responsabilidad y coste proporcionados |

Cada dimensión se puede puntuar 0–5 y ponderar sobre 100 durante la evaluación del candidato. Esta propuesta se adjunta a Quality Pack para homologación conforme a su escala vigente.

## RETURN / FAIL / BLOCK

RETURN si falta evidencia, una ruta comprobable o un escenario de recuperación. BLOCK si se inventa una regla, se mezclan negocios, se acredita una simulación no ejecutada, se promueve un activo sin autoridad o se habilita efecto financiero. Esos fallos prevalecen sobre el puntaje.
$actual_rubric$; actual_sha text;
BEGIN
 SELECT evidence_payload#>>'{design_complete,candidate_tree}' INTO rev FROM pack_preserved WHERE step_id='canonical_design';
 SELECT f->>'blob_sha' INTO actual_sha FROM pack_preserved s cross join lateral jsonb_array_elements(s.evidence_payload#>'{design_complete,files}') f WHERE s.step_id='canonical_design' and f->>'path'=rubric_path;
 SELECT jsonb_agg(jsonb_build_object('path',f->>'path','blob_sha',f->>'blob_sha','review_status','DEPTH_READY','criterion','Structural fixture criterion for '||(f->>'path'),'locator','fixture section','observed','Fixture observed content for '||(f->>'path'),'finding','Distinct structural fixture finding for '||(f->>'path'),'limitations','[]'::jsonb) order by f->>'path') INTO m FROM pack_preserved s cross join lateral jsonb_array_elements(s.evidence_payload#>'{design_complete,files}') f WHERE s.step_id='canonical_design';
 IF jsonb_array_length(m)<>22 THEN RAISE EXCEPTION 'PACK_FIXTURE_COUNT %',m; END IF;
 p:=jsonb_build_object('pack_items_have_depth_matrix',jsonb_build_object('execution_id',e,'review_mode','NATIVE_SAME_CONTEXT','candidate_revision',rev,'items',m,'acceptance_source',jsonb_build_object('path',rubric_path,'content',rubric,'threshold_line','PASS_MIN_SCORE: 80/100')),'step_result','PENDING_SERVER_JUDGE','blocking_codes','[]'::jsonb,'assertions_checked',jsonb_build_array('pass_condition_met','step_contract_present','generic_payload_rejected','required_evidence_keys_present'));
 -- Unmodified frozen rubric rejects invented threshold even if all 22 rows appear.
 v:=public.lf_record_creacion_perfil_step_v1(e,'pack_internal_depth_validation','fixture://unbound-threshold',p,e);
 IF v->>'repair_reason' IS DISTINCT FROM 'PACK_ACCEPTANCE_THRESHOLD_NOT_BOUND' THEN RAISE EXCEPTION 'UNBOUND_THRESHOLD %',v; END IF;
 RAISE NOTICE 'LF5082_STEP180_FROZEN_RUBRIC_REJECTED';
 IF encode(extensions.digest(convert_to('blob '||octet_length(convert_to(actual_rubric,'UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(actual_rubric,'UTF8'),'sha1'),'hex') IS DISTINCT FROM actual_sha THEN RAISE EXCEPTION 'FROZEN_RUBRIC_BYTES_DRIFT'; END IF;
 v:=public.lf_record_creacion_perfil_step_v1(e,'pack_internal_depth_validation','fixture://actual-rubric-no-threshold',jsonb_set(p,'{pack_items_have_depth_matrix,acceptance_source,content}',to_jsonb(actual_rubric)),e);
 IF v->>'repair_reason' IS DISTINCT FROM 'PACK_ACCEPTANCE_THRESHOLD_NOT_BOUND' THEN RAISE EXCEPTION 'ACTUAL_RUBRIC_MISSING_THRESHOLD %',v; END IF;
 RAISE NOTICE 'LF5082_STEP180_ACTUAL_RUBRIC_MISSING_THRESHOLD_REJECTED';
 -- For the positive transport control only, bind synthetic rubric content in the isolated fixture.
 rubric_sha:=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(rubric,'UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(rubric,'UTF8'),'sha1'),'hex');
 UPDATE public.lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{design_complete,files}',(SELECT jsonb_agg(case when f->>'path'=rubric_path then f||jsonb_build_object('blob_sha',rubric_sha) else f end order by ord) from jsonb_array_elements(evidence_payload#>'{design_complete,files}') with ordinality f(f,ord))) WHERE execution_id=e AND step_id='canonical_design';
 SELECT jsonb_agg(case when x->>'path'=rubric_path then x||jsonb_build_object('blob_sha',rubric_sha) else x end order by ord) INTO m FROM jsonb_array_elements(m) with ordinality t(x,ord);
 p:=jsonb_set(p,'{pack_items_have_depth_matrix,items}',m);
 FOR n IN 1..8 LOOP
  bad:=CASE n
   WHEN 1 THEN jsonb_set(p,'{pack_items_have_depth_matrix}','{}')
   WHEN 2 THEN jsonb_set(p,'{pack_items_have_depth_matrix,items}',m-0)
   WHEN 3 THEN jsonb_set(p,'{pack_items_have_depth_matrix,items}',(m-0)||jsonb_build_array(m->1))
   WHEN 4 THEN jsonb_set(p,'{pack_items_have_depth_matrix,items,0,blob_sha}','"wrong"')
   WHEN 5 THEN jsonb_set(p,'{pack_items_have_depth_matrix,items,0,review_status}','"WEAK"')
   WHEN 6 THEN jsonb_set(p,'{pack_items_have_depth_matrix,items,0,finding}','"PASS"')
   WHEN 7 THEN jsonb_set(p,'{pack_items_have_depth_matrix,candidate_revision}','"wrong"')
   WHEN 8 THEN jsonb_set(p,'{pack_items_have_depth_matrix,acceptance_source,threshold_line}','"PASS_MIN_SCORE: 0/100"')
  END;
  v:=public.lf_record_creacion_perfil_step_v1(e,'pack_internal_depth_validation','fixture://adversarial',bad,e);
  IF v->>'code' IS DISTINCT FROM 'BLOCKED_PACK_INTERNAL_DEPTH_VALIDATION_NOT_CLEAN' OR EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=e AND step_id='pack_internal_depth_validation') THEN RAISE EXCEPTION 'NEGATIVE % %',n,v; END IF;
  RAISE NOTICE 'LF5082_STEP180_NEGATIVE_PASS %',n;
 END LOOP;
 v:=public.lf_record_creacion_perfil_step_v1(e,'pack_internal_depth_validation','fixture://positive',p,e);
 IF v->>'status' IS DISTINCT FROM 'STEP_CLEAN_PASS' OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps WHERE execution_id=e AND step_id='pack_internal_depth_validation' AND evidence_payload->>'core_recorder'='lf_record_operation_step_core_v1') OR EXISTS(SELECT * FROM pack_preserved WHERE step_id<>'canonical_design' EXCEPT SELECT * FROM public.lf_operation_execution_steps WHERE step_id<>'canonical_design') THEN RAISE EXCEPTION 'PACK_POSITIVE %',v; END IF;
 RAISE NOTICE 'LF5082_STEP180_POSITIVE_STRUCTURAL_FIXTURE_PASS';
END $tests$;
ROLLBACK;
SELECT to_regclass('public.lf_operation_execution') IS NULL AS rolled_back \gset
\if :rolled_back
 \echo 'LF5082_STEP180_PG17_ROLLBACK_PASS'
\else
 SELECT 1/0;
\endif
