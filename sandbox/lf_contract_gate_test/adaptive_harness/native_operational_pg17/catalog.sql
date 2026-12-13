-- Static, selected rule/catalog material only; no live execution data.
-- The sandbox projects ZERO_COST_ONLY, not the full live normative package.
INSERT INTO private.lf_lifecycle_stages_v1 SELECT * FROM jsonb_populate_recordset(NULL::private.lf_lifecycle_stages_v1,'[{"code":"ADMISSION","stage":"E1","ordinal":1,"nucleo_nodo":"ETAPA.ADMISION","effect_stage":false,"required_pins":[],"allowed_status":["IN_PROGRESS"],"normative_basis":"CURRENT"},{"code":"DISCOVERY","stage":"E2","ordinal":2,"nucleo_nodo":"ETAPA.DESCUBRIMIENTO","effect_stage":false,"required_pins":["OPERATION_REVISION","RULE_PACKAGE"],"allowed_status":["IN_PROGRESS"],"normative_basis":"PINNED"},{"code":"DESIGN","stage":"E3","ordinal":3,"nucleo_nodo":"ETAPA.DISENO","effect_stage":false,"required_pins":["OPERATION_REVISION","RULE_PACKAGE"],"allowed_status":["IN_PROGRESS"],"normative_basis":"PINNED"},{"code":"BUILD","stage":"E4","ordinal":4,"nucleo_nodo":"ETAPA.CONSTRUCCION","effect_stage":false,"required_pins":["OPERATION_REVISION","RULE_PACKAGE","EFFECT_SCOPE"],"allowed_status":["IN_PROGRESS"],"normative_basis":"PINNED"},{"code":"DETERMINISTIC_VALIDATION","stage":"E5","ordinal":5,"nucleo_nodo":"ETAPA.VALIDACION","effect_stage":false,"required_pins":["OPERATION_REVISION","RULE_PACKAGE"],"allowed_status":["IN_PROGRESS"],"normative_basis":"PINNED"},{"code":"COGNITIVE_EVALUATION","stage":"E6","ordinal":6,"nucleo_nodo":"ETAPA.EVALUACION","effect_stage":false,"required_pins":["OPERATION_REVISION","RULE_PACKAGE"],"allowed_status":["IN_PROGRESS"],"normative_basis":"PINNED"},{"code":"CORRECTION","stage":"E7","ordinal":7,"nucleo_nodo":"ETAPA.CORRECCION","effect_stage":false,"required_pins":["OPERATION_REVISION","RULE_PACKAGE"],"allowed_status":["IN_PROGRESS"],"normative_basis":"PINNED"},{"code":"RECOVERY","stage":"E8","ordinal":8,"nucleo_nodo":"ETAPA.RECUPERACION","effect_stage":false,"required_pins":["OPERATION_REVISION","RULE_PACKAGE"],"allowed_status":["IN_PROGRESS"],"normative_basis":"PINNED"},{"code":"FORMALIZATION","stage":"E9","ordinal":9,"nucleo_nodo":"ETAPA.FORMALIZACION","effect_stage":true,"required_pins":["OPERATION_REVISION","RULE_PACKAGE","EFFECT_SCOPE","CANDIDATE","VALIDATION_RECEIPT","EVALUATION_RECEIPT"],"allowed_status":["IN_PROGRESS"],"normative_basis":"CURRENT"},{"code":"ACTIVATION","stage":"E10","ordinal":10,"nucleo_nodo":"ETAPA.ACTIVACION","effect_stage":true,"required_pins":["PUBLICATION"],"allowed_status":["IN_PROGRESS","COMPLETED"],"normative_basis":"CURRENT"},{"code":"OPERATION","stage":"E11","ordinal":11,"nucleo_nodo":"ETAPA.OPERACION","effect_stage":false,"required_pins":["ACTIVATION"],"allowed_status":["IN_PROGRESS","COMPLETED"],"normative_basis":"PINNED"},{"code":"UPDATE","stage":"E12","ordinal":12,"nucleo_nodo":"ETAPA.ACTUALIZACION","effect_stage":false,"required_pins":["OPERATION_REVISION","RULE_PACKAGE"],"allowed_status":["IN_PROGRESS"],"normative_basis":"PINNED"},{"code":"RETIREMENT","stage":"E13","ordinal":13,"nucleo_nodo":"ETAPA.RETIRO","effect_stage":true,"required_pins":[],"allowed_status":["IN_PROGRESS","COMPLETED"],"normative_basis":"CURRENT"}]'::jsonb);
INSERT INTO private.lf_harness_normalization_keys_v1 SELECT * FROM jsonb_populate_recordset(NULL::private.lf_harness_normalization_keys_v1,'[{"reason":"JUDGE_ENVELOPE","key_name":"step_result","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"blocking_codes","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"blocking_findings","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"derived_result","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"derived_by_judge","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"mini_judge_code","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"mini_judge_result","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"assertions_checked","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"hard_fails_checked","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"missing_pass_items","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"triggered_fail_items","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"return_to_worker_reasons","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"judge_jsonb_shape_compatibility","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"manual_status_accepted_only_if_matches_derived","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"caller_assertions_ignored","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"trust_validation","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"RECORDER_ENVELOPE","key_name":"attempt_history","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"RECORDER_ENVELOPE","key_name":"recorded_by_rpc","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"RECORDER_ENVELOPE","key_name":"core_recorder","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"RECORDER_ENVELOPE","key_name":"blocked_by_recorder","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"RECORDER_ENVELOPE","key_name":"harness_telemetry","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"EXECUTION_IDENTIFIER","key_name":"execution_id","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"EXECUTION_IDENTIFIER","key_name":"observed_at","created_at":"2026-12-09T01:52:50.848636+00:00","normalization_version":1},{"reason":"JUDGE_ENVELOPE","key_name":"step_result","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"blocking_codes","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"blocking_findings","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"derived_result","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"derived_by_judge","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"mini_judge_code","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"mini_judge_result","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"assertions_checked","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"hard_fails_checked","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"missing_pass_items","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"triggered_fail_items","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"return_to_worker_reasons","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"judge_jsonb_shape_compatibility","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"manual_status_accepted_only_if_matches_derived","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"caller_assertions_ignored","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"trust_validation","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"RECORDER_ENVELOPE","key_name":"attempt_history","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"RECORDER_ENVELOPE","key_name":"recorded_by_rpc","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"RECORDER_ENVELOPE","key_name":"core_recorder","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"RECORDER_ENVELOPE","key_name":"blocked_by_recorder","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"RECORDER_ENVELOPE","key_name":"harness_telemetry","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"EXECUTION_IDENTIFIER","key_name":"execution_id","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"EXECUTION_IDENTIFIER","key_name":"observed_at","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"RECORDER_ENVELOPE","key_name":"harness_reuse","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"RECORDER_ENVELOPE","key_name":"baseline_source","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"RECORDER_ENVELOPE","key_name":"snapshot_source","created_at":"2026-12-09T05:33:42.279356+00:00","normalization_version":2},{"reason":"JUDGE_ENVELOPE","key_name":"step_result","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"blocking_codes","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"blocking_findings","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"derived_result","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"derived_by_judge","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"mini_judge_code","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"mini_judge_result","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"assertions_checked","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"hard_fails_checked","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"missing_pass_items","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"triggered_fail_items","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"return_to_worker_reasons","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"judge_jsonb_shape_compatibility","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"manual_status_accepted_only_if_matches_derived","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"caller_assertions_ignored","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"JUDGE_ENVELOPE","key_name":"trust_validation","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"RECORDER_ENVELOPE","key_name":"attempt_history","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"RECORDER_ENVELOPE","key_name":"recorded_by_rpc","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"RECORDER_ENVELOPE","key_name":"core_recorder","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"RECORDER_ENVELOPE","key_name":"blocked_by_recorder","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"RECORDER_ENVELOPE","key_name":"harness_telemetry","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"EXECUTION_IDENTIFIER","key_name":"execution_id","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"EXECUTION_IDENTIFIER","key_name":"observed_at","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"RECORDER_ENVELOPE","key_name":"harness_reuse","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"RECORDER_ENVELOPE","key_name":"baseline_source","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3},{"reason":"RECORDER_ENVELOPE","key_name":"snapshot_source","created_at":"2026-12-09T15:07:15.133716+00:00","normalization_version":3}]'::jsonb);
INSERT INTO private.lf_harness_evidence_integrity_patterns_v1 SELECT * FROM jsonb_populate_recordset(NULL::private.lf_harness_evidence_integrity_patterns_v1,'[{"code":"EVID-HOST-BACKTICK-URL-CORRUPTION-001","active":true,"created_at":"2026-12-09T01:52:50.848636+00:00","pattern_regex":"://` "}]'::jsonb);
INSERT INTO plataforma.nucleo_nodos SELECT * FROM jsonb_populate_recordset(NULL::plataforma.nucleo_nodos,'[{"nota":"Raíz independiente de Plataforma","nivel":"GLOBAL","padre":null,"codigo":"GLOBAL","created_at":"2026-12-09T21:40:46.807131+00:00","pantalla_id":null},{"nota":"Referencia de etapa E1/ADMISSION de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.ADMISION","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E2/DISCOVERY de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.DESCUBRIMIENTO","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E3/DESIGN de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.DISENO","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E4/BUILD de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.CONSTRUCCION","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E5/DETERMINISTIC_VALIDATION de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.VALIDACION","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E6/COGNITIVE_EVALUATION de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.EVALUACION","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E7/CORRECTION de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.CORRECCION","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E8/RECOVERY de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.RECUPERACION","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E9/FORMALIZATION de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.FORMALIZACION","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E10/ACTIVATION de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.ACTIVACION","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E11/OPERATION de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.OPERACION","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E12/UPDATE de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.ACTUALIZACION","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null},{"nota":"Referencia de etapa E13/RETIREMENT de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.","nivel":"AMBITO","padre":"GLOBAL","codigo":"ETAPA.RETIRO","created_at":"2026-12-10T13:42:00.236004+00:00","pantalla_id":null}]'::jsonb);
INSERT INTO plataforma.nucleo_reglas SELECT * FROM jsonb_populate_recordset(NULL::plataforma.nucleo_reglas,'[{"clave":"zero_cost_only","codigo":"ZERO_COST_ONLY","estado":"VIGENTE","familia":"RUNTIME_CONFIG","created_at":"2026-12-09T22:41:03.099489+00:00","naturaleza":"CONDUCTA","capa_ejecucion":null,"regla_legacy_id":null}]'::jsonb);
INSERT INTO plataforma.nucleo_regla_versiones SELECT * FROM jsonb_populate_recordset(NULL::plataforma.nucleo_regla_versiones,'[{"hash":"7e820d6d89034d246d2c34b4818ac53eabaf864b93baf66cda55ae5afb1f6b51","ficha":{"modo":"FIJA","tipo":"CAMBIO","clase":"TRANSVERSAL","clave":"zero_cost_only","dueno":"LF_GOVERNANCE","codigo":"ZERO_COST_ONLY","efecto":"BLOQUEAR","origen":{"ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5663","tipo":"CHAT","solicitante":"Cristhian Lujan"},"titulo":"Bloqueo de ejecución operativa de perfiles sin runtime real autorizado de costo cero acreditado","alcance":"GLOBAL","familia":"RUNTIME_CONFIG","impacto":"IMPLEMENTAR","autoridad":"POL-ZERO-COST-RUNTIME","condicion":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"atestacion_requerida_disponible"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":false},"izq":{"hecho":"bypass_generador"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":false},"izq":{"hecho":"evidencia_sustituta"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":false},"izq":{"hecho":"openai_api_live"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"costo_cero_acreditado"}},"izq":{"op":"!=","der":{"lit":true},"izq":{"hecho":"runtime_real_autorizado"}}}}}}},"naturaleza":"CONDUCTA","plazo_dias":0,"descripcion":"Antes de invocar un runtime operativo de perfiles, exigir proveedor real autorizado y costo monetario incremental cero acreditado en el entorno actual. Bloquear API, hosted model, servicio externo, crédito, add-on o endpoint que pueda generar un cargo o cuyo costo cero no esté acreditado. OpenAI API live está deshabilitada aun con credenciales; su implementación anterior solo se conserva como referencia o prueba offline, y run_openai_profile.py debe fallar cerrado con PAID_PROVIDER_DISABLED_BY_ZERO_COST_POLICY sin efectuar requests. Si no existe runtime real autorizado de costo cero, o no está disponible el verificador de atestación independiente exigido por el contrato, devolver BLOCK_PIPELINE; nunca fallback pagado, adaptador/verificador de prueba, fixture, resultado esperado, resumen de decisión, reconstrucción manual de profile_output ni salto directo al generador. Solo se permite continuar cuando los seis hechos tienen los valores booleanos seguros acreditados; un valor nulo, inválido o un hecho ausente no autoriza la ejecución. No atribuir un error de disponibilidad o cuota al juicio semántico. Exigibilidad desde la publicación de esta versión por homologación de obligación operativa existente; sin retiro de controles previos ni certificación de consumo.","aplicabilidad":{"groups":[{"requirements":[{"fact_code":"atestacion_requerida_disponible","value_type":"boolean","when_due_semantic":"Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad."},{"fact_code":"bypass_generador","value_type":"boolean","when_due_semantic":"Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad."},{"fact_code":"costo_cero_acreditado","value_type":"boolean","when_due_semantic":"Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad."},{"fact_code":"evidencia_sustituta","value_type":"boolean","when_due_semantic":"Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad."},{"fact_code":"openai_api_live","value_type":"boolean","when_due_semantic":"Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad."},{"fact_code":"runtime_real_autorizado","value_type":"boolean","when_due_semantic":"Conjuntamente con los otros cinco hechos, antes de cada invocación de runtime operativo de perfiles; acreditar el valor seguro exigido por la condición original, sin diferir controles ni sustituir evidencia por no aplicabilidad."}],"condition_path":[],"required_facts":["atestacion_requerida_disponible","bypass_generador","costo_cero_acreditado","evidencia_sustituta","openai_api_live","runtime_real_autorizado"]}],"binding_state":"UNBOUND","schema_version":"NUCLEO_APPLICABILITY_V1","scope_semantic":"Antes de cada invocación de runtime operativo de perfiles: los seis hechos se evalúan en una sola obligación indivisible. No se admite invocación por cumplimiento parcial, evidencia ausente ni fallback pagado."}},"regla":"ZERO_COST_ONLY","efecto":"BLOQUEAR","estado":"PUBLICADA","origen":{"ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5663","tipo":"CHAT","solicitante":"Cristhian Lujan"},"titulo":"Bloqueo de ejecución operativa de perfiles sin runtime real autorizado de costo cero acreditado","impacto":"IMPLEMENTAR","version":3,"autoridad":"POL-ZERO-COST-RUNTIME","condicion":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"atestacion_requerida_disponible"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":false},"izq":{"hecho":"bypass_generador"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":false},"izq":{"hecho":"evidencia_sustituta"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":false},"izq":{"hecho":"openai_api_live"}},"izq":{"op":"o","der":{"op":"!=","der":{"lit":true},"izq":{"hecho":"costo_cero_acreditado"}},"izq":{"op":"!=","der":{"lit":true},"izq":{"hecho":"runtime_real_autorizado"}}}}}}},"created_at":"2026-12-10T12:19:50.105147+00:00","plazo_dias":0,"descripcion":"Antes de invocar un runtime operativo de perfiles, exigir proveedor real autorizado y costo monetario incremental cero acreditado en el entorno actual. Bloquear API, hosted model, servicio externo, crédito, add-on o endpoint que pueda generar un cargo o cuyo costo cero no esté acreditado. OpenAI API live está deshabilitada aun con credenciales; su implementación anterior solo se conserva como referencia o prueba offline, y run_openai_profile.py debe fallar cerrado con PAID_PROVIDER_DISABLED_BY_ZERO_COST_POLICY sin efectuar requests. Si no existe runtime real autorizado de costo cero, o no está disponible el verificador de atestación independiente exigido por el contrato, devolver BLOCK_PIPELINE; nunca fallback pagado, adaptador/verificador de prueba, fixture, resultado esperado, resumen de decisión, reconstrucción manual de profile_output ni salto directo al generador. Solo se permite continuar cuando los seis hechos tienen los valores booleanos seguros acreditados; un valor nulo, inválido o un hecho ausente no autoriza la ejecución. No atribuir un error de disponibilidad o cuota al juicio semántico. Exigibilidad desde la publicación de esta versión por homologación de obligación operativa existente; sin retiro de controles previos ni certificación de consumo.","vigente_hasta":null,"exigible_desde":"2026-12-10T12:19:50.105147+00:00","publicada_desde":"2026-12-10T12:19:50.105147+00:00"}]'::jsonb);
INSERT INTO plataforma.nucleo_regla_pruebas SELECT * FROM jsonb_populate_recordset(NULL::plataforma.nucleo_regla_pruebas,'[{"n":1,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":false,"evidencia_sustituta":false,"costo_cero_acreditado":true,"runtime_real_autorizado":true,"atestacion_requerida_disponible":true},"version":3,"esperado":false,"casuistica":"NO_SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":2,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":false,"evidencia_sustituta":false,"costo_cero_acreditado":true,"runtime_real_autorizado":false,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":3,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":false,"evidencia_sustituta":false,"costo_cero_acreditado":false,"runtime_real_autorizado":true,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":4,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":true,"bypass_generador":false,"evidencia_sustituta":false,"costo_cero_acreditado":true,"runtime_real_autorizado":true,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":5,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":false,"evidencia_sustituta":true,"costo_cero_acreditado":true,"runtime_real_autorizado":true,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":6,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":true,"evidencia_sustituta":false,"costo_cero_acreditado":true,"runtime_real_autorizado":true,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":7,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":false,"evidencia_sustituta":false,"costo_cero_acreditado":true,"runtime_real_autorizado":true,"atestacion_requerida_disponible":false},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":8,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":false,"evidencia_sustituta":false,"costo_cero_acreditado":true,"runtime_real_autorizado":null,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":9,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":false,"evidencia_sustituta":false,"costo_cero_acreditado":null,"runtime_real_autorizado":true,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":10,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":null,"bypass_generador":false,"evidencia_sustituta":false,"costo_cero_acreditado":true,"runtime_real_autorizado":true,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":11,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":false,"evidencia_sustituta":null,"costo_cero_acreditado":true,"runtime_real_autorizado":true,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":12,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":null,"evidencia_sustituta":false,"costo_cero_acreditado":true,"runtime_real_autorizado":true,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":13,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":false,"evidencia_sustituta":false,"costo_cero_acreditado":true,"runtime_real_autorizado":true,"atestacion_requerida_disponible":null},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"},{"n":14,"regla":"ZERO_COST_ONLY","entrada":{"openai_api_live":false,"bypass_generador":false,"evidencia_sustituta":false,"costo_cero_acreditado":"true","runtime_real_autorizado":true,"atestacion_requerida_disponible":true},"version":3,"esperado":true,"casuistica":"SE_CUMPLE","created_at":"2026-12-10T12:19:50.105147+00:00"}]'::jsonb);
INSERT INTO plataforma.nucleo_aplicaciones SELECT * FROM jsonb_populate_recordset(NULL::plataforma.nucleo_aplicaciones,'[{"modo":"FIJA","nodo":"GLOBAL","regla":"ZERO_COST_ONLY","created_at":"2026-12-09T22:41:03.099489+00:00"}]'::jsonb);
INSERT INTO plataforma.nucleo_hechos SELECT * FROM jsonb_populate_recordset(NULL::plataforma.nucleo_hechos,'[{"codigo":"runtime_real_autorizado","unidad":"ninguna","campo_id":null,"tabla_ref":null,"tipo_dato":"boolean","created_at":"2026-12-09T22:41:03.099489+00:00","columna_ref":null,"descripcion":"Existe un runtime real, disponible y autorizado para la ejecución operativa; falso cuando no existe o no se acredita."},{"codigo":"costo_cero_acreditado","unidad":"ninguna","campo_id":null,"tabla_ref":null,"tipo_dato":"boolean","created_at":"2026-12-09T22:41:03.099489+00:00","columna_ref":null,"descripcion":"El costo monetario incremental cero está acreditado para el proveedor y entorno actual; falso ante costo, riesgo de cargo o incertidumbre."},{"codigo":"openai_api_live","unidad":"ninguna","campo_id":null,"tabla_ref":null,"tipo_dato":"boolean","created_at":"2026-12-09T22:41:03.099489+00:00","columna_ref":null,"descripcion":"Se pretende ejecutar OpenAI API live, incluso cuando hay credenciales."},{"codigo":"evidencia_sustituta","unidad":"ninguna","campo_id":null,"tabla_ref":null,"tipo_dato":"boolean","created_at":"2026-12-09T22:41:03.099489+00:00","columna_ref":null,"descripcion":"Se pretende usar adaptador o verificador de prueba, fixture, resultado esperado, resumen o reconstrucción manual como ejecución real."},{"codigo":"bypass_generador","unidad":"ninguna","campo_id":null,"tabla_ref":null,"tipo_dato":"boolean","created_at":"2026-12-09T22:41:03.099489+00:00","columna_ref":null,"descripcion":"Se pretende saltar la ejecución real del perfil e ir directamente a un generador downstream."},{"codigo":"atestacion_requerida_disponible","unidad":"ninguna","campo_id":null,"tabla_ref":null,"tipo_dato":"boolean","created_at":"2026-12-09T22:41:03.099489+00:00","columna_ref":null,"descripcion":"El verificador de atestación independiente requerido está disponible; verdadero si no es requerido por el contrato."}]'::jsonb);
CREATE VIEW public.v_lf_operation_execution_checklist AS SELECT e.execution_id,
    e.operation_code,
    e.target_type,
    e.target_code,
    e.target_repo,
    e.target_path,
    s.step_order,
    s.step_id,
    s.required,
    s.evidence_required,
    COALESCE(es.status, 'MISSING'::text) AS execution_step_status,
    es.evidence_ref,
    es.evidence_payload,
        CASE
            WHEN s.required = true AND es.status IS NULL THEN 'FAIL_MISSING_REQUIRED_STEP'::text
            WHEN s.required = true AND NOT ((es.status = ANY (ARRAY['PASS'::text, 'NO_APLICA_CON_MOTIVO'::text])) OR b.status = 'ACTIVE_ENFORCEMENT'::text AND es.status = b.clean_result_value) THEN 'FAIL_STEP_NOT_PASS'::text
            WHEN s.required = false AND es.status IS NULL THEN 'OPTIONAL_NOT_RECORDED'::text
            ELSE 'OK'::text
        END AS checklist_result
   FROM lf_operation_execution e
     JOIN lf_operation_steps s ON s.operation_code = e.operation_code AND s.active = true
     LEFT JOIN lf_operation_execution_steps es ON es.execution_id = e.execution_id AND es.step_order = s.step_order AND es.step_id = s.step_id
     LEFT JOIN lf_operation_step_judge_bindings b ON b.operation_code = e.operation_code AND b.step_order = s.step_order AND b.step_id = s.step_id AND b.status = 'ACTIVE_ENFORCEMENT'::text;
CREATE VIEW public.v_lf_operation_execution_judge AS SELECT c.execution_id,
    c.operation_code,
    c.target_type,
    c.target_code,
    count(*) FILTER (WHERE c.required = true) AS required_steps,
    count(*) FILTER (WHERE c.required = true AND c.checklist_result = 'OK'::text) AS required_steps_pass,
    count(*) FILTER (WHERE c.checklist_result ~~ 'FAIL%'::text) AS fail_count,
    count(*) FILTER (WHERE c.execution_step_status = 'BLOCKED'::text OR b.blocked_result_value IS NOT NULL AND c.execution_step_status = b.blocked_result_value) AS blocked_count,
        CASE
            WHEN count(*) FILTER (WHERE c.execution_step_status = 'BLOCKED'::text OR b.blocked_result_value IS NOT NULL AND c.execution_step_status = b.blocked_result_value) > 0 THEN 'BLOCKED'::text
            WHEN count(*) FILTER (WHERE c.checklist_result ~~ 'FAIL%'::text) > 0 THEN 'FAIL'::text
            ELSE 'PASS'::text
        END AS judge_result
   FROM v_lf_operation_execution_checklist c
     LEFT JOIN lf_operation_step_judge_bindings b ON b.operation_code = c.operation_code AND b.step_order = c.step_order AND b.step_id = c.step_id AND b.status = 'ACTIVE_ENFORCEMENT'::text
  GROUP BY c.execution_id, c.operation_code, c.target_type, c.target_code;

\i sandbox/lf_contract_gate_test/adaptive_harness/harness_attempt_telemetry_capture_candidate.sql
\i sandbox/lf_contract_gate_test/adaptive_harness/harness_durable_state_candidate.sql
\i sandbox/lf_contract_gate_test/adaptive_harness/harness_durable_binding_config_candidate.sql
\i sandbox/lf_contract_gate_test/adaptive_harness/harness_durable_admission_candidate.sql
\i sandbox/lf_contract_gate_test/adaptive_harness/harness_durable_recorder_candidate.sql
CREATE TRIGGER trg_lf_harness_lease_guard_v1 BEFORE INSERT OR UPDATE ON public.lf_operation_execution_steps FOR EACH ROW EXECUTE FUNCTION private.fn_lf_harness_lease_guard_v1();
CREATE TRIGGER trg_lf_operation_step_attempts_shadow_v1 AFTER INSERT OR UPDATE ON public.lf_operation_execution_steps FOR EACH ROW EXECUTE FUNCTION private.fn_lf_step_attempt_shadow_capture_v1();

-- Isolated readback of the active policy in Supabase. Keep the canonical hash
-- and origin as data. Admission queries the registry, never parses this file.
INSERT INTO public.lf_policy_versions
SELECT policy_code,policy_version,policy_payload,policy_sha,status,effective_at,source_ref
FROM jsonb_populate_record(NULL::public.lf_policy_versions,$registry$
{
  "policy_code": "POL-LF-HARNESS-MODULAR-CONFIGURATION",
  "policy_version": "v1.0",
  "policy_payload": {
    "scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT",
    "modules": {
      "ci": {
        "when": "EXACT_CARRIER_CI_RUN",
        "required": true,
        "rule_refs": [
          {
            "id": "NO_LOGS_WHILE_IN_PROGRESS",
            "path": "CLAUDE.md"
          },
          {
            "id": "NO_YIELD_ON_RUNNING_CI_OR_OPEN_CLAIM",
            "path": "CLAUDE.md"
          },
          {
            "id": "WORK_WHILE_CI_RUNS",
            "path": "CLAUDE.md"
          }
        ],
        "activation": "CONDITIONAL",
        "depends_on": [
          "core"
        ]
      },
      "ddl": {
        "when": "REQUIRED_PERSISTENT_DDL",
        "required": true,
        "rule_refs": [
          {
            "id": "Mandatory database migration route",
            "path": "CLAUDE.md"
          },
          {
            "id": "GOVERNED_DB_MATERIALIZATION_REQUIRED",
            "path": "CLAUDE.md"
          }
        ],
        "activation": "DISABLED",
        "depends_on": [
          "publication"
        ]
      },
      "core": {
        "when": "AUTHORIZED_COGNITIVE_OPERATION",
        "required": true,
        "rule_refs": [
          {
            "id": "ZERO_COST_ONLY",
            "path": "AGENTS.md"
          },
          {
            "id": "PRV-CFG-001",
            "path": "AGENTS.md"
          },
          {
            "id": "MANDATE_ENTRY_REQUIRED",
            "path": "AGENTS.md"
          },
          {
            "id": "mandatory exit readback",
            "path": "AGENTS.md"
          }
        ],
        "activation": "ENABLED",
        "depends_on": []
      },
      "claim": {
        "when": "NATIVE_OFFER",
        "required": true,
        "rule_refs": [
          {
            "id": "CANONICAL_CLAIM_RESPONSE_REQUIRED",
            "path": "AGENTS.md"
          },
          {
            "id": "NO_YIELD_ON_RUNNING_CI_OR_OPEN_CLAIM",
            "path": "AGENTS.md"
          }
        ],
        "activation": "ENABLED",
        "depends_on": [
          "core",
          "lease_fence"
        ]
      },
      "parent": {
        "when": "EXPLICIT_PARENT_CONTRACT",
        "required": true,
        "rule_refs": [
          {
            "id": "PARENT_EXECUTION_ENSURE_ACTIVE",
            "path": "AGENTS.md"
          },
          {
            "id": "CIERRE JERÁRQUICO",
            "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py"
          }
        ],
        "activation": "CONDITIONAL",
        "depends_on": [
          "core",
          "recorder"
        ]
      },
      "evaluate": {
        "when": "CLAIMED_CONTRACT",
        "required": true,
        "rule_refs": [
          {
            "id": "PREVENCIÓN APLICABLE",
            "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py"
          },
          {
            "id": "REGRESIÓN SEMÁNTICA",
            "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py"
          },
          {
            "id": "EVIDENCIA DE ESTADO",
            "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py"
          }
        ],
        "activation": "ENABLED",
        "depends_on": [
          "claim"
        ]
      },
      "learning": {
        "when": "VERIFIED_DEFECT_WITH_LEARNING_OBLIGATION",
        "required": true,
        "rule_refs": [
          {
            "id": "APRENDIZAJE PREVENTIVO",
            "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py"
          },
          {
            "id": "prepare_learning",
            "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py"
          }
        ],
        "activation": "CONDITIONAL",
        "depends_on": [
          "recorder"
        ]
      },
      "recorder": {
        "when": "JUDGMENT_OR_RECOVERY_RESULT",
        "required": true,
        "rule_refs": [
          {
            "id": "resolve_refusal",
            "path": "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py"
          },
          {
            "id": "terminal_readback",
            "path": "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py"
          }
        ],
        "activation": "ENABLED",
        "depends_on": [
          "evaluate",
          "lease_fence"
        ]
      },
      "lease_fence": {
        "when": "LOCAL_DISPATCH",
        "required": true,
        "rule_refs": [
          {
            "id": "lf_native_sandbox_claim_v1",
            "path": "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/operational.sql"
          },
          {
            "id": "lf_native_sandbox_settle_v1",
            "path": "sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/operational.sql"
          }
        ],
        "activation": "ENABLED",
        "depends_on": [
          "core"
        ]
      },
      "publication": {
        "when": "AUTHORIZED_PUBLICATION",
        "required": true,
        "rule_refs": [
          {
            "id": "One merge path to `main`: the Train queue",
            "path": "CLAUDE.md"
          },
          {
            "id": "NO_PENDING_CLOSURE_AND_AUTO_MERGE",
            "path": "CLAUDE.md"
          },
          {
            "id": "PASE required check",
            "path": "CLAUDE.md"
          }
        ],
        "activation": "DISABLED",
        "depends_on": [
          "ci"
        ]
      },
      "declarative_dml": {
        "when": "REQUIRED_PERSISTENT_DECLARATION",
        "required": true,
        "rule_refs": [
          {
            "id": "GOVERNED_DB_MATERIALIZATION_REQUIRED",
            "path": "AGENTS.md"
          },
          {
            "id": "CONTRACT_SEED_BEFORE_CONSUMER",
            "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py"
          }
        ],
        "activation": "DISABLED",
        "depends_on": [
          "publication"
        ]
      },
      "effect_authority": {
        "when": "AUTHORIZED_EFFECT",
        "required": true,
        "rule_refs": [
          {
            "id": "transition_decide",
            "path": "supabase/functions/lf-profiles-governance-caller-v1/harness_lifecycle.ts"
          },
          {
            "id": "INTEGRACIÓN MATERIAL",
            "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py"
          },
          {
            "id": "prepare_judgment_anchor",
            "path": "sandbox/lf_contract_gate_test/transversal_assets/sandbox_construction/native_evaluation_consumer.py"
          }
        ],
        "activation": "DISABLED",
        "depends_on": [
          "lease_fence",
          "recorder",
          "declarative_dml"
        ]
      }
    },
    "policy_code": "POL-LF-HARNESS-MODULAR-CONFIGURATION",
    "policy_version": "v1.0"
  },
  "policy_sha": "6f6da482d12f8a4daa9004aa6248fdb7d905b898298852da39d97bdf91d144f0",
  "status": "ACTIVE",
  "effective_at": "2026-12-13 14:02:04.808114+00",
  "source_ref": "supabase/migrations/20261213140102_lf_harness_modular_configuration_v1.sql"
}
$registry$::jsonb);

-- M4.2 experiment in the disposable PG17 sandbox only.
WITH stable AS (
 UPDATE public.lf_policy_versions SET status='SUPERSEDED'
 WHERE policy_code='POL-LF-HARNESS-MODULAR-CONFIGURATION' AND status='ACTIVE'
 RETURNING policy_code,policy_version,policy_payload
), minimum AS (
 SELECT policy_code, policy_payload || jsonb_build_object(
   'policy_version',policy_version || '-sandbox-learning',
   'modules', (SELECT jsonb_object_agg(key, CASE WHEN key='learning' THEN value || '{"activation":"ENABLED"}'::jsonb WHEN value->>'activation'='CONDITIONAL'
             THEN value || '{"activation":"DISABLED"}'::jsonb ELSE value END)
              FROM jsonb_each(policy_payload->'modules'))) AS payload
 FROM stable
)
INSERT INTO public.lf_policy_versions
 (policy_code,policy_version,policy_payload,policy_sha,status,source_ref)
SELECT policy_code,payload->>'policy_version',payload,private.lf_sha256_jsonb_v1(payload),
 'ACTIVE','sandbox://harness/learning' FROM minimum;
