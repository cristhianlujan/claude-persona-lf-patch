-- Disposable PG17 proof for Macrolote 2a: Harness-owned facts and per-stage rule package.
-- Reuses the Macrolote 1 proof (-v migration=<1>) as fixture, then applies 2a exactly as committed (-v migration_facts=<2a>).
\i supabase/tests/lf_harness_lifecycle_generic_pg17.sql
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
SELECT 'EXEC-DB-TRAIN-PR3-'||left(:'migration_facts_code',14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',:'migration_facts_code',
 'cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'migration_facts_code'||'.sql','IN_PROGRESS',
 jsonb_build_object('producer','lf-migration-merge-train','pr','3','train_run_id','9');
UPDATE public.lf_operation_execution SET status='COMPLETED' WHERE execution_id LIKE 'EXEC-DB-TRAIN-PR1-%';
-- Package before 2a (GLOBAL only), to prove the hash is unchanged while stage nodes only inherit.
CREATE TEMP TABLE pkg_before AS SELECT private.lf_rule_package_v1(clock_timestamp())->>'hash' h;

\i :migration_facts

DO $t$
DECLARE r jsonb; f jsonb; h0 text;
BEGIN
 -- 1. Same hash while declared stage nodes only inherit GLOBAL.
 PERFORM pg_temp.ok((SELECT h FROM pkg_before)=private.lf_rule_package_v1(clock_timestamp())->>'hash','package unchanged by inheritance');
 -- 2. Fresh execution: resolved facts from pins, continuity and manifest.
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest) VALUES
  ('EXEC-F','OP_GENERICA','PERFIL','PERFIL-F','r','profiles/f','IN_PROGRESS','{"executor_mode":"CLAUDE_NATIVE"}');
 INSERT INTO public.lf_operation_execution_steps VALUES ('EXEC-F',0,'init_execution','STEP_CLEAN_PASS','r','{}');
 f := public.lf_execution_facts_v1('EXEC-F','E4')->'resolved';
 PERFORM pg_temp.ok(f->'execution_pinned_required_contract_preserved'='null'::jsonb,'not admitted = undetermined '||f::text);
 PERFORM public.lf_execution_admit_v1('EXEC-F');
 f := public.lf_execution_facts_v1('EXEC-F','E4')->'resolved';
 PERFORM pg_temp.ok((f->>'execution_pinned_required_contract_preserved')::boolean AND (f->>'recovery_cursor_and_revision_valid')::boolean
  AND (f->>'mutation_target_explicit_and_read_only_preserved')::boolean AND (f->>'canonical_task_identity_owner_unique')::boolean
  AND f->>'native_executor_mode'='CLAUDE_NATIVE' AND f->'openai_api_live'='false'::jsonb AND (f->>'operation_lifecycle_layers_valid')::boolean
  AND f->'effective_verdict_current_evidence'='null'::jsonb,'admitted facts '||f::text);
 -- 3. Receipts follow the current candidate; a new candidate makes the old verdict stale.
 PERFORM public.lf_execution_pin_produce_v1('EXEC-F','CANDIDATE','tree',repeat('c',64),'E4');
 PERFORM public.lf_execution_pin_produce_v1('EXEC-F','EVALUATION_RECEIPT','judge',repeat('e',64),'E6',jsonb_build_object('candidate_sha256',repeat('c',64)));
 f := public.lf_execution_facts_v1('EXEC-F','E6')->'resolved';
 PERFORM pg_temp.ok((f->>'effective_verdict_current_evidence')::boolean AND (f->>'invalidation_material_graph_propagated')::boolean,'verdict current');
 PERFORM public.lf_execution_pin_produce_v1('EXEC-F','CANDIDATE','tree',repeat('a',64),'E7');
 f := public.lf_execution_facts_v1('EXEC-F','E6')->'resolved';
 PERFORM pg_temp.ok(f->'effective_verdict_current_evidence'='false'::jsonb AND f->'invalidation_material_graph_propagated'='false'::jsonb,'verdict stale '||f::text);
 -- 4. Duplicate owner for the same target is contradicted.
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status) VALUES
  ('EXEC-F2','OP_GENERICA','PERFIL','PERFIL-F','r','profiles/f','IN_PROGRESS');
 PERFORM pg_temp.ok(public.lf_execution_facts_v1('EXEC-F','E4')#>'{resolved,canonical_task_identity_owner_unique}'='false'::jsonb,'duplicate owner');
 UPDATE public.lf_operation_execution SET status='CANCELLED' WHERE execution_id='EXEC-F2';
 -- 5. The caller cannot override a Harness-owned fact: a stage rule on it decides with the resolved value.
 INSERT INTO plataforma.nucleo_hechos(codigo) VALUES ('execution_pinned_required_contract_preserved');
 INSERT INTO plataforma.nucleo_reglas VALUES ('PIN_PRESERVED','PIN_PRESERVED','VIGENTE');
 INSERT INTO plataforma.nucleo_regla_versiones VALUES ('PIN_PRESERVED',1,'{"op":"!=","izq":{"hecho":"execution_pinned_required_contract_preserved"},"der":{"lit":true}}','BLOQUEAR','h3',clock_timestamp()-interval '1 second',NULL);
 h0 := private.lf_rule_package_v1(clock_timestamp())->>'hash';
 INSERT INTO plataforma.nucleo_aplicaciones VALUES ('PIN_PRESERVED','ETAPA.DISENO','SOLO_AQUI');
 PERFORM pg_temp.ok(h0<>private.lf_rule_package_v1(clock_timestamp())->>'hash','stage rule changes package');
 r := public.lf_execution_transition_check_v1('EXEC-F','E3','PRODUCE','{"costo_cero_acreditado":true,"later_fact":true,"execution_pinned_required_contract_preserved":false}');
 PERFORM pg_temp.ok(r->>'decision'='ALLOW' AND r#>>'{normative,package_drift}'='true','build keeps pinned package, drift reported '||r::text);
 r := public.lf_execution_transition_check_v1('EXEC-F','E9','ENTER','{"costo_cero_acreditado":true,"later_fact":true,"execution_pinned_required_contract_preserved":false}');
 PERFORM pg_temp.ok(NOT (r#>'{normative,violated}' @> '[{"regla":"PIN_PRESERVED"}]'),'E9 does not inherit SOLO_AQUI');
 -- Re-pin to the current package and check at the stage: resolved true beats caller false.
 PERFORM public.lf_execution_pin_produce_v1('EXEC-F','RULE_PACKAGE','GLOBAL',private.lf_rule_package_v1(clock_timestamp())->>'hash','E7');
 r := public.lf_execution_transition_check_v1('EXEC-F','E3','PRODUCE','{"costo_cero_acreditado":true,"later_fact":true,"execution_pinned_required_contract_preserved":false}');
 PERFORM pg_temp.ok(r->>'decision'='ALLOW' AND (r#>>'{normative,harness_facts_resolved}')::int>=5,'resolved fact wins '||r::text);
 -- A real incompatibility (pending step contract changed) makes the same rule block.
 UPDATE public.rev SET sha=repeat('5',64) WHERE op='OP_GENERICA';
 UPDATE public.lf_operation_step_contracts SET pass_condition='{"v":3}' WHERE operation_code='OP_GENERICA' AND step_id='build';
 r := public.lf_execution_transition_check_v1('EXEC-F','E3','PRODUCE','{"costo_cero_acreditado":true,"later_fact":true,"execution_pinned_required_contract_preserved":true}');
 PERFORM pg_temp.ok(r->>'decision'='BLOCK' AND r#>'{normative,violated}' @> '[{"regla":"PIN_PRESERVED"}]','incompatible blocks '||r::text);
 -- 6. Grants.
 PERFORM pg_temp.ok(NOT has_function_privilege('anon','public.lf_execution_facts_v1(text,text)','EXECUTE')
  AND has_function_privilege('service_role','public.lf_execution_facts_v1(text,text)','EXECUTE'),'grants');
END $t$;
\echo LF_HARNESS_LIFECYCLE_FACTS_PG17_PASS
