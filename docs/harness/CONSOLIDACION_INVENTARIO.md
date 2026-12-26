# Consolidación · inventario de consumidores

Corte 21/12/2026 Lima · main c17912e1ddbef00147592793c0e53fa5103dcae3 (#6368) · Supabase mhwmirqcgxxukpctffuv · [plan §0, 6–8](PLAN_MAESTRO.md) · [#6045](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045).

**Actualización DOCX.** Para consultar versiones se retira el uso del recuento manual de este corte. Consultar el [índice generado](INDEX.md) y su [contrato de lectura](consumo/indice_docx.md). Las filas siguientes conservan la evidencia original. Para verificar a quién corresponde cada vínculo, consultar [propietarios y procedencia](consumo/docx_propietarios.md).

**Decisión del paso 1.** Conservar producción. No hay retiro acreditado por este estudio. Una coincidencia de código identifica dependencia estática, no tráfico. Se separan sustitutos disponibles, composiciones y destinos pendientes. No se infiere el cierre de E6FDA4B8 ni 70EA06C6 del merge de #6368.

## Matriz por alcance

| Pieza actual | Destino y madurez | Consumidores de la anterior | Riesgo y disposición |
|---|---|---|---|
| T06 · public.lf_creator_pinned_context_v1 | public.lf_creator_pinned_context_v2 de R04 añade pins por paso y llama a v1 | lf_component_readback_projection_v1, lf_creator_pinned_context_v2, lf_creator_pinned_judges_v1, lf_creator_pinned_revision_read_v1, lf_harness_build_identity_v1, lf_harness_effective_step_contract_v1, lf_harness_recovery_plan_v1 | Alto. Conservar la base. Comparar primero lecturas sin efectos, separar revisión de contexto. |
| T06 · public.lf_harness_dispatch_claim_v1 | claim_exact_v1 de la misma familia solo con identidad exacta | scripts/lf_profile_native_resume.py:2346 usa el general, :2874 pide el exacto. lf_d07_recorded_step_recovery_v1 usa el exacto | Alto. Selección general y reentrada exacta tienen entradas distintas. Excluir del retiro. |
| T06 · activaciones por alcance | private.lf_component_succession_v1 de L09 | CREACION_PERFIL_LF → CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1, HARNESS_FACT_PRODUCTION → public.lf_execution_facts_v1(text,text), MODULO.D06 → ci_wait_age_seconds | 3 activaciones, 0 filas de sucesión. No deducir equivalencia entre revisiones ni desactivar por nombre. |
| DOCX · referencias directas a [guía Creator](consumo/creator_flexible.md) y [diseño](arquitectura/creator_flexible_v1.md) | INDEX.md generado según §7, ausente en el corte | Plan y lectores de rutas directas. Inventario externo de /mnt/project-files no accesible en este corte | Medio. Guía y arquitectura cumplen fines diferentes. Preservar enlaces y versionar antes de deprecar una ruta. |
| DOCX · private.lf_component_revisions_v1 | Ruta y versión en descriptor existente y ficha Núcleo, índice aún pendiente | Futuro generador. 0/14 revisiones con texto docs/harness/ en contract o implementation (2 EVALUATOR, 6 OPERATION, 3 VALIDATOR, 3 FACT_PRODUCER) | Medio. Esto no mide fichas del Núcleo ni rutas relativas. No editar el índice a mano. |
| CUT · public.lf_operation_revision_sha256_v1(text) | v2(text) disponible vía private.lf_operation_revision_projection_v2, sin equivalencia implícita | 39 funciones detalladas abajo, 0 vistas, 0 funciones llamando v2 en el mismo barrido | Crítico. Mantener v1 en pins históricos. Corte por dato solo con decisión del dueño. |
| INV · private.lf_profile_integral_admission_v1 | Rama vigente de evidencia integral y recibos. Migración de excepciones a política pendiente | lf_profile_execution_executor_admission_v1, lf_profile_execution_source_eligibility_v1, lf_profile_creation_integral_completion_v1, lf_profile_renewal_issue_v1 | Crítico. VALUES con 11 identidades incluye Producto y Evidence Lineage. Conservar hasta verificar cobertura y dos cierres 11/11. |
| INV · private.lf_operation_direct_root_admit_v1 | Reglas de admisión por alcance en Núcleo, sustitución no acreditada | supabase/tests/lf_direct_operation_root_admission_pg17.mjs. Única autorreferencia en prosrc es identidad del productor. Invocación externa posible | Alto. Preservar evento, alcance y autoridad. #5935 aporta prueba de política candidata, no retiro operativo. |
| INV · dos hashes literales de estructura en lf_creator_pinned_context_v1 | Sucesión calificada por alcance pendiente para ese par | Siete lectores T06, incluido v2 | Alto. Probar par histórico permitido y par ajeno rechazado antes de mover la excepción. |
| INV · runner.py y program_continuity.py | validation_report para fallos agregables. Núcleo decide aplicabilidad, G05 conserva integridad | runner carga program_continuity por run_path. 232 y 44 líneas con require( excluida definición, incluidas comprobaciones técnicas | Alto. Separar terminal_readback y recuperación. No transformar en política cada aserción. |
| INV · nucleo_ci/pase_recovery.py y guard_legacy_readers.py | Núcleo para política aplicable, mantener evidencia y controles de PASE | run_pg17.py importa runtime del primero (25 líneas require). pase.yml ejecuta el segundo con base/head y recibe A4_BLOCK | Alto. No retirar el lector ni modificar CI. |
| INV · runner.py:1385 LF_NATIVE_RESPONSE_TIMEOUT, defecto 150 s | plataforma.nucleo_parametros tiene CI_STALL_AFTER_SECONDS para estancamiento CI, sin clave equivalente acreditada para respuesta | receptor nativo del runner, vencimiento NATIVE_RESPONSE_TIMEOUT_NONTERMINAL | Alto. No confundir plazos. Preservar acción de vencimiento y presupuesto acumulado. |

Scripts relativos a sandbox/lf_contract_gate_test/ y, para runner y program_continuity, adaptive_harness/native_operational_pg17/. [Diseño de origen](arquitectura/reglas_como_datos_v1.md).

## CUT · consumidores SQL de v1

Cada fila hereda destino v2 y riesgo crítico de la matriz. El alcance protegido incluye registrador, transición, bridge, handoff y toda dependencia que cambie EJECUCION_PERFIL_LF.

| Función | Firma de entrada |
|---|---|
| private.lf_component_readback_projection_v1 | p_query jsonb |
| private.lf_creator_step_pins_v1 | p_execution_id text |
| private.lf_existing_profile_read_v1 | p_id text, h jsonb, verdict jsonb |
| private.lf_harness_build_identity_v1 | p_exec lf_operation_execution, p_scope private.lf_harness_shadow_scope_v1, p_step_id text, p_evidence jsonb |
| private.lf_harness_normative_calculate_pinned_v1 | p_execution_id text, p_stage text, p_context jsonb, p_occurrence jsonb, p_receipt_ids jsonb |
| private.lf_operation_direct_root_admit_v1 | p_scope_event_id bigint, p_caller jsonb, p_source jsonb |
| private.lf_operation_revision_archive_v1 | p_operation_code text, p_expected_revision text, p_train text |
| private.lf_operation_revision_material_ref_v1 | p_operation_code text, p_revision text, p_mode text, p_pin_source text |
| private.lf_operation_stage_contract_readback_v1 | p_query jsonb |
| private.lf_recorder_revision_matches_v1 | p_id text, p_pin text, p_current text |
| public.lf_card_update_controlled_assurance_begin_v1 | p_execution_id text, p_card_code text, p_qualification_id uuid, p_request_sha256 text, p_idempotency_key text, p_actor_execution_id text |
| public.lf_creator_pin_after_insert_v1 | () |
| public.lf_creator_pin_bind_v1 | p_execution_id text, p_revision text, p_source text |
| public.lf_enforce_lifecycle_transition_v1 | () |
| public.lf_execution_admit_v1 | p_execution_id text, p_facts jsonb |
| public.lf_execution_continuation_decide_v1 | p_execution_id text |
| public.lf_execution_pin_produce_v1 | p_execution_id text, p_kind text, p_key text, p_sha256 text, p_stage text, p_payload jsonb |
| public.lf_execution_step_transition_check_v1 | p_execution_id text, p_step_id text, p_event text, p_facts jsonb |
| public.lf_finalize_qualification_independent_review_v1 | p_qualification_id uuid, p_reviewer_execution_id text, p_review_ref jsonb |
| public.lf_j18_train_effect_capture_v1 | p_parent text, p_run text, p_train text, p_phase text, p_expected_postimage text, p_diff_sha256 text |
| public.lf_j18_train_effect_readback_v1 | p_parent text, p_run text, p_train text |
| public.lf_operation_execution_qualification_guard_v1 | p_operation_code text, p_execution_started_at timestamp with time zone |
| public.lf_operation_requalification_bootstrap_v1 | p_execution_id text, p_operation_code text, p_route_action_code text, p_request_sha256 text, p_idempotency_key text, p_actor_execution_id text, p_exact_source_head text |
| public.lf_profile_runtime_refresh_promote_v1 | p_qualification_execution_id text |
| public.lf_promote_operation_v1 | p_operation_code text, p_execution_id text |
| public.lf_record_operation_step_core_v1 | p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_expected_operation_code text, p_expected_target_type text, p_contract_status text, p_binding_status text, p_judge_status text, p_trust_validation jsonb, p_close_on_report_output boolean, p_recorder_name text |
| public.lf_router_downstream_authority_build_v1 | p_execution_id text, p_operation_code text, p_target_type text, p_target_code text, p_target_repo text, p_target_path text |
| public.lf_router_downstream_authority_validate_v1 | p_execution_id text |
| public.lf_router_profile_execution_handoff_v1 | p_request jsonb, p_result jsonb, p_channel text, p_business text, p_scope jsonb |
| public.lf_router_profile_execution_handoff_validate_v1 | p_handoff jsonb, p_literal_request text, p_profile_code text |
| public.lf_router_resolve_core_v1 | p_request_text text, p_target_hint text, p_action_hint text, p_asset_type_hint text, p_distribution_mode text |
| public.lf_run_card_update_controlled_assurance_e2e_v1 | p_execution_id text, p_new_content_text text |
| public.lf_run_operation_qualification_v1 | p_operation_code text, p_execution_id text |
| public.lf_skill_creation_integral_acceptance_v1 | p_execution_id text |
| public.lf_skill_factory_acceptance_probe_v1 | p_probe jsonb, p_subject_type text, p_subject_code text, p_revision_sha256 text |
| public.lf_skill_h_lf_judge_updater_v1 | p_input jsonb |
| public.lf_skill_o_open_successor_v1 | p_child text, p_input jsonb, p_parent text, p_run text, p_request_sha text |
| public.lf_strategy_canonical_route_guard_v1 | p_execution_id text, p_selected_route text, p_explicit_exploration boolean |
| public.lf_strategy_terminal_qualification_guard_v1 | p_snapshot_id bigint, p_terminal_action text, p_effect_started_at timestamp with time zone |

También hay referencias en skills/lf_judge_updater/SKILL.md, docs/profile_updater/pe10_c6c7_tests/run_c6_tests.sh y run_c7_tests.sh y supabase/tests/lf_creator_lifecycle_contract_pg17.mjs. Revisar fixtures por versión, sin reescribir evidencia histórica. La búsqueda indexada de GitHub (4fbfc016) es auxiliar. No cubre todos los clientes RPC, SQL construido ni repos externos.

## Contrato de consulta y reversión

Entrada del inventario: pieza, revisión, alcance y SHA de main. Salida: consumidor, destino, riesgo y disposición. Solo lectura, sin permiso de efecto. Repetir en cada cambio de base antes de retirar. Consulta reproducible sobre pg_proc, complementar con pg_views y pg_matviews sobre definition y verificar cada destino en su contrato.

```sql
select n.nspname,p.proname,pg_get_function_identity_arguments(p.oid) firma,
       p.prosrc ~* 'lf_operation_revision_sha256_v2\s*\(' usa_v2
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where p.prosrc ~* 'lf_operation_revision_sha256_v[12]\s*\('
order by 1,2,3;
```

1. Primero DOCX por ruta verificable. Resolver referencias y comparar dos generaciones idénticas. Conservar ruta anterior si faltan origen, versión o lector. No abrir sombra.
2. Después una familia INV por PR, fuera del camino protegido. Capturar definición, versión activa, consumidores y recibos previos. Probar PG17 desechable con positivo, negativo y segundo alcance intacto. Restaurar selección anterior y comparar resultados y pins con la línea base. Si difieren, descartar candidato y conservar activo.
3. T06 por alcance solo tras verificar consumidor migrado y reversión. Deprecar con evidencia y conservar historia. CUT al final con calificación y decisión expresa. No iniciar esperas ni despliegues desde este documento.

EKB consultada: DB-001 y PROFILE-QUALITY-RECEIPT-REVISION-001. Para registro gobernado al cerrar el lote: evitar interpretar v2 como reemplazo autónomo cuando llama a v1. Evidencia: cuerpo de lf_creator_pinned_context_v2. Buena práctica: cruzar prosrc, vistas, activaciones y lectores de scripts por alcance. Esta nota no es recibo EKB ni prueba de reversión.
