-- DISPOSABLE PG17 ONLY. No Supabase connection or production credentials.
-- Exact current definitions and catalog; external authority and resolver are explicitly isolated fixtures.
\set ON_ERROR_STOP on
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_operation_execution(execution_id text, operation_code text, target_type text,target_code text,status text,target_repo text,target_path text,manifest jsonb,request_sha256 text);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,status text,evidence_payload jsonb);
CREATE TABLE public.lf_profile_selector_policy_v1(profile_code text,entry_policy text,channels text[]);
CREATE TABLE public.lf_profile_write_authority_v1(profile_code text,operation_code text,status text);
CREATE TABLE public.lf_router_action_registry(operation_code text,asset_type text,status text,write_allowed boolean);
CREATE TABLE public.lf_router_business_catalog_v1(business_code text,status text);
CREATE TABLE public.lf_activos(codigo_activo text,estado_operativo text,tipo_activo text,archived_at timestamptz,metadata jsonb);
CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text,descriptor_status text);
CREATE TABLE public.lf_router_architecture_config_v1(config_key text,value jsonb);
INSERT INTO public.lf_router_architecture_config_v1 VALUES ('FALLBACK_PROFILE',jsonb_build_object('profile_code','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'));
CREATE FUNCTION public.lf_profile_selector_catalog_v1() RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT $snapshot${"profiles":[{"version":"v0.1","channels":["PRODUCTO","PROGRAMACION"],"descriptor":{"description":"Convert approved product and UI specifications into implementation advice or static, reviewable frontend prototypes for LF sandbox use. This worker is not only an HTML generator: it may advise on frontend structure, components, responsive behavior, states, accessibility, implementation risks and acceptance criteria. When it claims a prototype was created, that claim must be backed by real artifact readback.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Convert approved product and UI specifications into implementation advice or static, reviewable frontend prototypes for LF sandbox use. This worker is not only an HTML generator: it may advise on frontend structure, components, responsive behavior, states, accessibility, implementation risks and acceptance criteria. When it claims a prototype was created, that claim must be backed by real artifact readback.","source_section":"Purpose"},{"kind":"ACTIVATION","value":"Activate this worker when the request involves: frontend implementation advice, translating UI decisions into components/states, static HTML preview, HTML/CSS sandbox, frontend prototype, clickable static section, visual implementation preview, designer/developer handoff prototype, or converting an approved UI spec into a local browser artifact.","source_section":"Activation triggers"},{"kind":"EXCLUSION","value":"- Product scope is not defined by Product Director and cannot be recovered from governed context.\n- UI structure is not defined by UI Architect and cannot be recovered from governed context.\n- The request requires backend, API, authentication, database, deployment, tracking, payment, production app, runtime or real user data.\n- The task is only product strategy, UI direction, copywriting, legal review, QA review or image prompt generation.\n\nFor these cases, do not silently terminate or improvise ownership: return a typed routing/block state so the orchestrator can resolve the next governed capability.","source_section":"Do not activate when"}]},"entry_policy":"DERIVATION_ONLY","profile_code":"ACT-0051","profile_name":"PERFIL_FRONTEND_PROTOTYPE_ARCHITECT_LF","profile_slug":"frontend_prototype_architect_lf","runtime_status":"NO_APLICA","document_status":"CANDIDATO","profile_subtype":"Frontend Prototype Architect LF","descriptor_status":"CURRENT","operational_status":"READ_ONLY","selection_eligible":true,"canonical_profile_key":"frontend_prototype_architect_lf","descriptor_source_ref":"github://cristhianlujan/claude-persona-lf-patch@33684cc36e6ca0a7d74e3d547fce50898a16f0a5/profiles/frontend_prototype_architect_lf/SKILL.md","descriptor_source_kind":"GITHUB_SKILL","execution_source_eligible":true,"descriptor_source_revision":"cc1ac8c6d0455c1b9d9e225e5e1382a084be6cd4","execution_source_eligibility":{"reason":"PROFILE_EXECUTION_SOURCE_READY","eligible":true,"repo_path":"profiles/frontend_prototype_architect_lf","profile_code":"ACT-0051","profile_slug":"frontend_prototype_architect_lf","runtime_status":"NO_APLICA","entrypoint_path":"profiles/frontend_prototype_architect_lf/SKILL.md","descriptor_status":"CURRENT"}},{"version":null,"channels":["PRODUCTO"],"descriptor":{"description":"Produce an implementation-ready customer financial decision specification for LF journeys such as settlement offers, installment options, due dates, discounts, payment timing, debt-resolution paths and financial next-step choices.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Produce an implementation-ready customer financial decision specification for LF journeys such as settlement offers, installment options, due dates, discounts, payment timing, debt-resolution paths and financial next-step choices.","source_section":"Purpose"},{"kind":"OWNERSHIP","value":"Separate decision meaning from presentation. This profile owns financial decision semantics; UI Architect owns visual layout/components.","source_section":"Workflow / route"},{"kind":"BOUNDARY","value":"This profile may decide customer financial decision semantics only from supplied governed authority. It must not design UI layout, execute payments, issue legal conclusions, decide privacy consent, create gamification mechanics, invent authority, bypass Router/Orchestrator, enable runtime, mark VALIDATED/VIGENTE, or authorize production. Deterministic validators and fixtures prove contract consistency only; behavioral PASS requires RAW output plus an execution receipt bound to exact source/input/output and applicable semantic review.","source_section":"Authority limits / boundaries"}]},"entry_policy":"DIRECT","profile_code":"PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING","profile_name":"PERFIL_CUSTOMER_FINANCIAL_UX_DECISIONING","profile_slug":"customer_financial_ux_decisioning","runtime_status":"NO_HABILITADO","document_status":"CANDIDATO","profile_subtype":"Customer Financial UX & Decisioning","descriptor_status":"CURRENT","operational_status":"READ_ONLY","selection_eligible":true,"canonical_profile_key":"customer_financial_ux_decisioning","descriptor_source_ref":"github://cristhianlujan/claude-persona-lf-patch@33684cc36e6ca0a7d74e3d547fce50898a16f0a5/profiles/customer_financial_ux_decisioning/SKILL.md","descriptor_source_kind":"GITHUB_SKILL","execution_source_eligible":true,"descriptor_source_revision":"8729433b02b0905da0ea29f94073144273ee5b88","execution_source_eligibility":{"reason":"PROFILE_EXECUTION_SOURCE_READY","eligible":true,"repo_path":"profiles/customer_financial_ux_decisioning","profile_code":"PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING","profile_slug":"customer_financial_ux_decisioning","runtime_status":"NO_HABILITADO","entrypoint_path":"profiles/customer_financial_ux_decisioning/SKILL.md","descriptor_status":"CURRENT"}},{"version":"v0.1","channels":["PRODUCTO"],"descriptor":{"description":"Disenar, revisar y gobernar experiencias CX/Trust en activos LF con foco en confianza, soporte, reputacion, riesgo percibido y continuidad relacional.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Disenar, revisar y gobernar experiencias CX/Trust en activos LF con foco en confianza, soporte, reputacion, riesgo percibido y continuidad relacional.","source_section":"raw_payload.purpose"},{"kind":"RESPONSIBILITIES","value":["mapear puntos de confianza y friccion CX","definir senales de credibilidad, transparencia y seguridad percibida","revisar promesas, objeciones, soporte y expectativas de usuario","producir recomendaciones accionables sin habilitar runtime","derivar necesidades especificas hacia cards/adapters sin crear duplicidad"],"source_section":"raw_payload.responsibilities"},{"kind":"APPLIES_TO","value":["marketplace_lf","experiencia_cliente","trust_layers","soporte","onboarding","cards_especificas","documentacion_operativa"],"source_section":"raw_payload.applies_to"},{"kind":"BOUNDARY","value":["no reemplaza legal/compliance","no declara produccion","no toca GitHub","no habilita runtime","no marca VALIDATED"],"source_section":"raw_payload.boundaries"}]},"entry_policy":"DIRECT","profile_code":"PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531","profile_name":"PERFIL_CX_TRUST_EXPERIENCE_ARCHITECT_LF","profile_slug":"cx_trust_experience_architect_lf","runtime_status":"NO_HABILITADO","document_status":"CANDIDATO","profile_subtype":"CX Trust Experience Architect LF","descriptor_status":"CURRENT","operational_status":"READ_ONLY","selection_eligible":false,"canonical_profile_key":"cx_trust_experience_architect_lf","descriptor_source_ref":"supabase://public/lf_activos/PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531#raw_payload","descriptor_source_kind":"LF_ACTIVOS_RAW_PAYLOAD","execution_source_eligible":false,"descriptor_source_revision":"sha256:468721d2388d54e902b0c8b0072e553abca61873c7ce39c7dfd28afd802f2f2d","execution_source_eligibility":{"reason":"PROFILE_EXECUTION_SOURCE_UNRESOLVED","eligible":false,"repo_path":null,"profile_code":"PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531","profile_slug":"cx_trust_experience_architect_lf","runtime_status":"NO_HABILITADO","entrypoint_path":"profiles/cx_trust_experience_architect_lf/SKILL.md","descriptor_status":"CURRENT"}},{"version":null,"channels":["OPERACIONES"],"descriptor":{"description":"Review operational claims that depend on GitHub, Supabase, CI, EKB, or governing LF assets. Determine whether the claim is supported by direct, current, revision-bound evidence.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"ROLE","value":"Review operational claims that depend on GitHub, Supabase, CI, EKB, or governing LF assets. Determine whether the claim is supported by direct, current, revision-bound evidence.","source_section":"Role"},{"kind":"BOUNDARY","value":"- Direct current readback outranks handoff prose.\n- `read=true`, `current=true`, `artifact_verified=true`, matching declared hashes, or a declared receipt-valid flag are not evidence by themselves.\n- A translated or rephrased structural identifier is not canonical until reconciled against governing authority.\n- Evidence from another commit/run cannot prove an exact-revision claim.\n- Missing or conflicting authority blocks a definitive PASS.\n- A semantic assertion can use only an `authority_ref` that belongs to the resolver-backed material authority universe.\n- This profile cannot merge, mutate Supabase, enable runtime, promote candidates, or authorize production.","source_section":"Non-negotiable rules"}]},"entry_policy":"DIRECT","profile_code":"PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF","profile_name":"PERFIL_EVIDENCE_LINEAGE_REVIEWER_LF","profile_slug":"evidence_lineage_reviewer_lf","runtime_status":"NO_HABILITADO","document_status":"CANDIDATO","profile_subtype":"Evidence Lineage Reviewer LF","descriptor_status":"CURRENT","operational_status":"READ_ONLY","selection_eligible":true,"canonical_profile_key":"evidence_lineage_reviewer_lf","descriptor_source_ref":"github://cristhianlujan/claude-persona-lf-patch@33684cc36e6ca0a7d74e3d547fce50898a16f0a5/profiles/evidence_lineage_reviewer_lf/SKILL.md","descriptor_source_kind":"GITHUB_SKILL","execution_source_eligible":true,"descriptor_source_revision":"2acf40bb9130a76a1b8cf3dc5a71dae1f0da0b3c","execution_source_eligibility":{"reason":"PROFILE_EXECUTION_SOURCE_READY","eligible":true,"repo_path":"profiles/evidence_lineage_reviewer_lf","profile_code":"PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF","profile_slug":"evidence_lineage_reviewer_lf","runtime_status":"NO_HABILITADO","entrypoint_path":"profiles/evidence_lineage_reviewer_lf/SKILL.md","descriptor_status":"CURRENT"}},{"version":null,"channels":["PRODUCTO"],"descriptor":{"description":"Convert an authorized product/UX objective into an ethical, measurable and testable gamification system. The worker produces executable mechanics, not decorative ideas, and cannot invent eligibility, debt, payment, urgency or success claims.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Convert an authorized product/UX objective into an ethical, measurable and testable gamification system. The worker produces executable mechanics, not decorative ideas, and cannot invent eligibility, debt, payment, urgency or success claims.","source_section":"Purpose"},{"kind":"BOUNDARY","value":"Block or route unresolved material input when:\n- the objective or healthy target behavior remains materially unresolved after context resolution;\n- a material financial claim lacks current authority;\n- the mechanic requires pressure, punitive loss or harmful financial incentive;\n- activation/deactivation is unsafe or unreachable;\n- a required guardrail is absent or would be lost downstream;\n- the metric has no decision use;\n- the worker re-asks a resolved objective/guardrail/authority;\n- a noncanonical proposal is represented as current product/financial authority.","source_section":"Automatic block / missing input"},{"kind":"BOUNDARY","value":"Runtime remains disabled. Automatic promotion remains disabled. No Router, UI/Frontend, Quality/Evidence or cross-runtime changes are authorized by this pack.","source_section":"Runtime and impact"}]},"entry_policy":"DIRECT","profile_code":"PERFIL-GAMIFICATION-SYSTEM-ARCHITECT","profile_name":"PERFIL_GAMIFICATION_SYSTEM_ARCHITECT","profile_slug":"gamification_system_architect","runtime_status":"NO_HABILITADO","document_status":"CANDIDATO","profile_subtype":"Gamification System Architect","descriptor_status":"CURRENT","operational_status":"READ_ONLY","selection_eligible":true,"canonical_profile_key":"gamification_system_architect","descriptor_source_ref":"github://cristhianlujan/claude-persona-lf-patch@33684cc36e6ca0a7d74e3d547fce50898a16f0a5/profiles/gamification_system_architect/SKILL.md","descriptor_source_kind":"GITHUB_SKILL","execution_source_eligible":true,"descriptor_source_revision":"09deca7a98efaa1efb836a53b087eecaa4d805ce","execution_source_eligibility":{"reason":"PROFILE_EXECUTION_SOURCE_READY","eligible":true,"repo_path":"profiles/gamification_system_architect","profile_code":"PERFIL-GAMIFICATION-SYSTEM-ARCHITECT","profile_slug":"gamification_system_architect","runtime_status":"NO_HABILITADO","entrypoint_path":"profiles/gamification_system_architect/SKILL.md","descriptor_status":"CURRENT"}},{"version":null,"channels":["PRODUCTO"],"descriptor":{"description":"Define product direction, scope, priority, functional trade-offs, acceptance criteria and handoff for LF deliverables. This worker defines what should be built, what should not be built, why, which source authorizes each material decision, and what the next worker may safely assume. It does not replace UX/UI, Copy, Legal, Tech, Data, QA or human approval.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Define product direction, scope, priority, functional trade-offs, acceptance criteria and handoff for LF deliverables. This worker defines what should be built, what should not be built, why, which source authorizes each material decision, and what the next worker may safely assume. It does not replace UX/UI, Copy, Legal, Tech, Data, QA or human approval.","source_section":"Purpose"},{"kind":"ACTIVATION","value":"Use for product scope/priority decisions, MVP vs future scope, product conflicts, acceptance criteria, or translation of business intent into an operational brief.","source_section":"Activation triggers"},{"kind":"EXCLUSION","value":"- The task is only visual design, copywriting, legal approval, technical architecture, data modeling, financial advice or document audit.\n- A product decision is already closed and verified.\n- The request needs a specialist first and the product question is not defined.","source_section":"Do not activate when"}]},"entry_policy":"DIRECT","profile_code":"PERFIL-PRODUCT-DIRECTOR-LF","profile_name":"PERFIL_PRODUCT_DIRECTOR_LF","profile_slug":"product_director_lf","runtime_status":"CANDIDATE_READ_ONLY","document_status":"CANDIDATO","profile_subtype":"Product Director LF","descriptor_status":"CURRENT","operational_status":"READ_ONLY","selection_eligible":true,"canonical_profile_key":"product_director_lf","descriptor_source_ref":"github://cristhianlujan/claude-persona-lf-patch@2384d0f6e077310bdf6d3444f45c4357ee2dcf1c/profiles/product_director_lf/SKILL.md","descriptor_source_kind":"GITHUB_SKILL","execution_source_eligible":true,"descriptor_source_revision":"c9501679bdcd08d80cebf4a107a6a9a5282084d0","execution_source_eligibility":{"reason":"PROFILE_EXECUTION_SOURCE_READY","eligible":true,"repo_path":"profiles/product_director_lf","profile_code":"PERFIL-PRODUCT-DIRECTOR-LF","profile_slug":"product_director_lf","runtime_status":"CANDIDATE_READ_ONLY","entrypoint_path":"profiles/product_director_lf/SKILL.md","descriptor_status":"CURRENT"}},{"version":null,"channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"descriptor":{"description":"Act as the mandatory quality gate before Composer, final prompt, image generation, document impact or render. Quality Pack does not design the solution; it validates whether the upstream worker output is evidenced, complete, safe and usable.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Act as the mandatory quality gate before Composer, final prompt, image generation, document impact or render. Quality Pack does not design the solution; it validates whether the upstream worker output is evidenced, complete, safe and usable.","source_section":"Purpose"},{"kind":"ACTIVATION","value":"Activate this worker when an upstream profile returns a deliverable, score, PASS/PASS_WITH_RESTRICTIONS, handoff, prompt draft, UI spec, render spec, image prompt, document patch, or any artifact that may proceed to Composer, Final Judge or generation.","source_section":"Activation triggers"},{"kind":"EXCLUSION","value":"- There is no upstream artifact to review.\n- The task is simple prose with no operational impact.\n- The orchestrator has not provided the worker output, contract, expected schema or acceptance criteria.","source_section":"Do not activate when"}]},"entry_policy":"DERIVATION_ONLY","profile_code":"PERFIL-QUALITY-PACK","profile_name":"PERFIL_QUALITY_PACK","profile_slug":"quality_pack","runtime_status":"NO_HABILITADO","document_status":"CANDIDATO","profile_subtype":"Quality Pack","descriptor_status":"CURRENT","operational_status":"READ_ONLY","selection_eligible":true,"canonical_profile_key":"quality_pack","descriptor_source_ref":"github://cristhianlujan/claude-persona-lf-patch@33684cc36e6ca0a7d74e3d547fce50898a16f0a5/profiles/quality_pack/SKILL.md","descriptor_source_kind":"GITHUB_SKILL","execution_source_eligible":true,"descriptor_source_revision":"de455eaba3fa7e4bbca01a368a506c8764ebc75d","execution_source_eligibility":{"reason":"PROFILE_EXECUTION_SOURCE_READY","eligible":true,"repo_path":"profiles/quality_pack","profile_code":"PERFIL-QUALITY-PACK","profile_slug":"quality_pack","runtime_status":"NO_HABILITADO","entrypoint_path":"profiles/quality_pack/SKILL.md","descriptor_status":"CURRENT"}},{"version":"v0.2","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"descriptor":{"description":"Resolve recurrent or architecturally material incidents with evidence-grounded systemic root-cause reasoning and produce the minimum sufficient, implementable repair specification that eliminates the failure class rather than the first plausible local fix.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Resolve recurrent or architecturally material incidents with evidence-grounded systemic root-cause reasoning and produce the minimum sufficient, implementable repair specification that eliminates the failure class rather than the first plausible local fix.","source_section":"Purpose"},{"kind":"ACTIVATION","value":"Use for recurrent failures, repeated local repairs, cross-run regressions, bypasses, replay/duplicate failures, partial-failure recovery defects, stale-state defects, authority/source contradictions, or incidents whose immediate cause is not sufficient to explain recurrence.","source_section":"Activation"},{"kind":"ACTIVATION","value":"When ACT-0001 selects this profile for an LF profile update request, the profile MAY select and invoke only `PROFILE_UPDATE_APPLY`, exclusively for operation `ACTUALIZACION_PERFIL_LF`. This is a governed skill invocation, not a direct invocation of another profile and not authorization to write or activate any asset.","source_section":"Governed profile update skill invocation"},{"kind":"EXCLUSION","value":"Do not use for simple deterministic defects whose cause and repair are already classified and covered by an existing EKB rule.","source_section":"Activation"},{"kind":"BOUNDARY","value":"The profile designs and specifies the repair. By default it remains read-only. When the Router-selected execution carries a valid `repair_execution_authority` for an in-scope governed repair, the profile may also implement the minimum sufficient repair, perform required readback, and return control to the Router. It never self-authorizes writes, broadens scope, promotes/activates the repaired asset, or claims verification that was not observed.","source_section":"Purpose"},{"kind":"ACTIVATION","value":"Resolve literal task, exact target, owner, active operation/step/binding and revision from authority. Preserve signed Router scope/authority packet; bind separate narrowing to parent/request/packet digest/current source.","source_section":"Runtime method capsule"}]},"entry_policy":"DERIVATION_ONLY","profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","profile_name":"PERFIL_SYSTEMIC_ROOT_CAUSE_REPAIR_LF","profile_slug":"systemic_root_cause_repair_lf","runtime_status":"CANDIDATE_READ_ONLY","document_status":"CANDIDATO","profile_subtype":"Systemic Root Cause Repair LF","descriptor_status":"CURRENT","operational_status":"READ_ONLY","selection_eligible":true,"canonical_profile_key":"systemic_root_cause_repair_lf","descriptor_source_ref":"github://cristhianlujan/claude-persona-lf-patch@f990c1615607b5806a402039d6552587fdc1d3ab/profiles/systemic_root_cause_repair_lf/SKILL.md","descriptor_source_kind":"GITHUB_SKILL","execution_source_eligible":true,"descriptor_source_revision":"6b807068294da6e589e2f69b3329249e8bf5a6fe","execution_source_eligibility":{"reason":"PROFILE_EXECUTION_SOURCE_READY","eligible":true,"repo_path":"profiles/systemic_root_cause_repair_lf","profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","profile_slug":"systemic_root_cause_repair_lf","runtime_status":"CANDIDATE_READ_ONLY","entrypoint_path":"profiles/systemic_root_cause_repair_lf/SKILL.md","descriptor_status":"CURRENT"}},{"version":"v0.6","channels":null,"descriptor":null,"entry_policy":null,"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF-V06-CANDIDATE","profile_name":"PERFIL_SYSTEMIC_ROOT_CAUSE_REPAIR_LF_V0_6_CANDIDATE","profile_slug":null,"runtime_status":"CANDIDATE_READ_ONLY","document_status":"CANDIDATO","profile_subtype":null,"descriptor_status":"NONCANONICAL_PROFILE_RECORD","operational_status":"READ_ONLY","selection_eligible":false,"canonical_profile_key":null,"descriptor_source_ref":null,"descriptor_source_kind":null,"execution_source_eligible":false,"descriptor_source_revision":null,"execution_source_eligibility":{"reason":"PROFILE_IDENTITY_NOT_CANONICAL","eligible":false,"repo_path":"sandbox/lf_contract_gate_test/srcr_v06_candidate_20260922","profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF-V06-CANDIDATE","profile_slug":null,"runtime_status":"CANDIDATE_READ_ONLY","entrypoint_path":null,"descriptor_status":"MISSING"}},{"version":null,"channels":["PRODUCTO","PROGRAMACION"],"descriptor":{"description":"Convert product and UX decisions into executable UI specifications. Existing-screen findings become concrete remediation actions. New-screen requests become executable UI specifications without inventing domain truth.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Convert product and UX decisions into executable UI specifications. Existing-screen findings become concrete remediation actions. New-screen requests become executable UI specifications without inventing domain truth.","source_section":"Purpose"},{"kind":"OWNERSHIP","value":"Keep domain truth from upstream profiles intact; UI owns presentation, hierarchy, components, states, tokens and responsive behavior, not financial/legal/privacy truth.","source_section":"New-screen invariants"},{"kind":"BOUNDARY","value":"Candidate remediation evidence lives under `profiles/ui_architect/evals/<remediation_lot>/`.\nFuture profile writes require `ACTUALIZACION_PERFIL_LF` bound to `PERFIL-UI-ARCHITECT` before the first GitHub write.\nRuntime enablement, `VALIDATED`, production promotion, and automatic promotion remain blocked unless separately governed and authorized.","source_section":"Traceability and lifecycle"}]},"entry_policy":"DIRECT","profile_code":"PERFIL-UI-ARCHITECT","profile_name":"PERFIL_UI_ARCHITECT","profile_slug":"ui_architect","runtime_status":"CANDIDATE_READ_ONLY","document_status":"CANDIDATO","profile_subtype":"UI Architect","descriptor_status":"CURRENT","operational_status":"READ_ONLY","selection_eligible":true,"canonical_profile_key":"ui_architect","descriptor_source_ref":"github://cristhianlujan/claude-persona-lf-patch@f09b239941ecd91a65bef198b8041790c9997213/profiles/ui_architect/SKILL.md","descriptor_source_kind":"GITHUB_SKILL","execution_source_eligible":true,"descriptor_source_revision":"eddf372e2bb8c1f7dd8cc7dd7b1b0cb007024da8","execution_source_eligibility":{"reason":"PROFILE_EXECUTION_SOURCE_READY","eligible":true,"repo_path":"profiles/ui_architect","profile_code":"PERFIL-UI-ARCHITECT","profile_slug":"ui_architect","runtime_status":"CANDIDATE_READ_ONLY","entrypoint_path":"profiles/ui_architect/SKILL.md","descriptor_status":"CURRENT"}},{"version":"v0.1","channels":["PRODUCTO"],"descriptor":{"description":"Disenar, revisar y gobernar experiencias UX/Product en activos LF con foco en claridad, flujo, usabilidad, conversion y consistencia operacional.","schema_version":"LF_PROFILE_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"Disenar, revisar y gobernar experiencias UX/Product en activos LF con foco en claridad, flujo, usabilidad, conversion y consistencia operacional.","source_section":"raw_payload.purpose"},{"kind":"RESPONSIBILITIES","value":["mapear journeys y fricciones UX/Product","definir criterios de arquitectura de experiencia y navegacion","revisar consistencia entre propuesta de valor, flujo, copy funcional y accion esperada","producir recomendaciones accionables sin habilitar runtime","derivar necesidades especificas hacia cards/adapters sin crear duplicidad"],"source_section":"raw_payload.responsibilities"},{"kind":"APPLIES_TO","value":["marketplace_lf","funnels","product_surfaces","cards_especificas","prototipos_read_only","documentacion_operativa"],"source_section":"raw_payload.applies_to"},{"kind":"BOUNDARY","value":["no reemplaza validacion de negocio","no declara produccion","no toca GitHub","no habilita runtime","no marca VALIDATED"],"source_section":"raw_payload.boundaries"}]},"entry_policy":"DIRECT","profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531","profile_name":"PERFIL_UX_PRODUCT_EXPERIENCE_ARCHITECT_LF","profile_slug":"ux_product_experience_architect_lf","runtime_status":"NO_HABILITADO","document_status":"CANDIDATO","profile_subtype":"UX Product Experience Architect LF","descriptor_status":"CURRENT","operational_status":"READ_ONLY","selection_eligible":true,"canonical_profile_key":"ux_product_experience_architect_lf","descriptor_source_ref":"supabase://public/lf_activos/PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531#raw_payload","descriptor_source_kind":"LF_ACTIVOS_RAW_PAYLOAD","execution_source_eligible":true,"descriptor_source_revision":"sha256:78f2d6fe1f9edf522eea7ea88c68baeb949745e649ac3a512a73e199648f6589","execution_source_eligibility":{"reason":"PROFILE_EXECUTION_SOURCE_READY","eligible":true,"repo_path":"profiles/ux_product_experience_architect_lf","profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531","profile_slug":"ux_product_experience_architect_lf","runtime_status":"NO_HABILITADO","entrypoint_path":"profiles/ux_product_experience_architect_lf/SKILL.md","descriptor_status":"CURRENT"}}],"schema_version":"LF_PROFILE_SELECTOR_CATALOG_V1","selection_mode":"DETERMINISTIC_DISCOVERY_ONLY","total_profile_records":11,"canonical_profile_count":10,"selectable_profile_count":9,"semantic_selection_performed":false,"all_canonical_descriptors_complete":true}$snapshot$::jsonb $$;
INSERT INTO public.lf_profile_selector_policy_v1 SELECT p->>'profile_code',p->>'entry_policy',ARRAY(SELECT jsonb_array_elements_text(CASE WHEN jsonb_typeof(p->'channels')='array' THEN p->'channels' ELSE '[]'::jsonb END)) FROM jsonb_array_elements(public.lf_profile_selector_catalog_v1()->'profiles') p WHERE p->>'entry_policy' IS NOT NULL;
INSERT INTO public.lf_activos SELECT p->>'profile_code',p->>'operational_status','PERFIL',NULL,jsonb_build_object('canonical_profile_key',p->>'canonical_profile_key') FROM jsonb_array_elements(public.lf_profile_selector_catalog_v1()->'profiles') p;
INSERT INTO public.lf_profile_selection_registry_v1 SELECT p->>'profile_code',p->>'descriptor_status' FROM jsonb_array_elements(public.lf_profile_selector_catalog_v1()->'profiles') p;
INSERT INTO public.lf_profile_write_authority_v1 SELECT * FROM jsonb_to_recordset($snapshot$[{"profile_code":"ACT-0051","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-GAMIFICATION-SYSTEM-ARCHITECT","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-PRODUCT-DIRECTOR-LF","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-QUALITY-PACK","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-UI-ARCHITECT","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"},{"profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531","operation_code":"EJECUCION_PERFIL_LF","status":"ACTIVE"}]$snapshot$::jsonb) x(profile_code text,operation_code text,status text);
INSERT INTO public.lf_router_action_registry SELECT * FROM jsonb_to_recordset($snapshot$[{"operation_code":"EJECUCION_PERFIL_LF","asset_type":"PERFIL","status":"ACTIVE","write_allowed":false}]$snapshot$::jsonb) x(operation_code text,asset_type text,status text,write_allowed boolean);
INSERT INTO public.lf_router_business_catalog_v1 SELECT * FROM jsonb_to_recordset($snapshot$[{"business_code":"LF","status":"ENABLED"},{"business_code":"SALY","status":"ENABLED"}]$snapshot$::jsonb) x(business_code text,status text);
-- Only simulated in isolated test: admission authority never leaves this DB.
INSERT INTO public.lf_operation_execution VALUES ('EXEC-DB-TRAIN-PR5428-20261208072116-R1','ACTUALIZACION_DB_LF','MIGRATION','20261208072116_lf_profile_selector_global_cognitive_admission_v1','IN_PROGRESS','cristhianlujan/claude-persona-lf-patch','supabase/migrations/20261208072116_lf_profile_selector_global_cognitive_admission_v1.sql',jsonb_build_object('producer','lf-migration-merge-train','pr','5428','train_run_id','1'),NULL);
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(p_execution_id text) RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT jsonb_build_object('code',CASE WHEN p_execution_id='EXEC-DB-TRAIN-PR5428-20261208072116-R1' THEN 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' ELSE 'FIXTURE_BLOCKED' END) $$;
-- Snapshot exact production read-only resolver reply, remap currentness to this isolated resolver definition only.
CREATE FUNCTION public.lf_router_resolve_v1(p_request_text text,p_target_hint text,p_action_hint text,p_asset_type_hint text,p_distribution_mode text) RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT CASE WHEN p_request_text='Ingresa por el router Actualiza el juez 18 del Profile Creator de LF' AND p_target_hint='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND p_action_hint='PROFILE_EXECUTION' AND p_asset_type_hint='PERFIL' AND p_distribution_mode='ROUTER' THEN jsonb_set($snapshot${"router":"ACT-0001","source":"SUPABASE","status":"BLOCKED","message":"La operacion aun no esta lista para ejecutarse","asset_type":null,"action_code":null,"disposition":"BLOCK_NOT_READY","blocking_code":"BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED","operation_code":null,"request_sha256":"00d5ea912e349af20785043969e9331bbf62f79ee4931da02266edf76590a87e","siguiente_paso":{"tipo":"REPETIR_SOLO_CON_TEXTO_LITERAL","input_literal":"Ingresa por el router Actualiza el juez 18 del Profile Creator de LF","instruccion_es":"No envies target, accion ni tipo de activo: el Router no los usa como evidencia. Repite la llamada con SOLO el texto literal del usuario; el Router resuelve la pantalla/activo y el perfil por si mismo y te devuelve el siguiente paso.","llamada_correcta":"lf_router_resolve_v1(<texto literal del usuario>)"},"operation_ready":false,"semantic_handoff":{"router":"ACT-0001","allowed_scope":null,"reference_kind":"CANONICAL_ASSET","request_sha256":"00d5ea912e349af20785043969e9331bbf62f79ee4931da02266edf76590a87e","schema_version":"LF_ROUTER_INTENT_HANDOFF_V1","forbidden_scope":null,"literal_request":"Ingresa por el router Actualiza el juez 18 del Profile Creator de LF","candidate_subjects":[{"asset_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","asset_type":"PERFIL"}],"scope_binding_state":"UNATTESTED","excluded_target_refs":[],"positive_target_refs":[],"executor_binding_state":"NOT_SELECTED","semantic_consumer_receipt":null,"downstream_execution_allowed":false},"semantic_gap_code":"EXPLICIT_TARGET_IS_NOT_SCOPE_AUTHORITY","subject_candidates":[{"asset_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","asset_type":"PERFIL"}],"semantic_handoff_v2":{"router":"ACT-0001","conditions":[],"allowed_scope":["PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF"],"reference_kind":"CANONICAL_ASSET","request_sha256":"00d5ea912e349af20785043969e9331bbf62f79ee4931da02266edf76590a87e","schema_version":"LF_ROUTER_SEMANTIC_REQUEST_V1","forbidden_scope":[],"literal_request":"Ingresa por el router Actualiza el juez 18 del Profile Creator de LF","candidate_subjects":[{"asset_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","asset_type":"PERFIL"}],"source_currentness":{"status":"CURRENT","authority":"ACT-0001_DB_CURRENT","router_source_md5":"b7a3ecf6fb9d00d5f0474771d98f25a4"},"excluded_target_refs":[],"positive_target_refs":[],"router_action_binding":{"source":"ACT-0001_PRE_SEMANTIC_DERIVATION","asset_type":"PERFIL","binding_sha256":"sha256:699d58c457468a7c829440e3a78989a4f59b3db6f5aedf5707df6a964fc569e2","request_sha256":"00d5ea912e349af20785043969e9331bbf62f79ee4931da02266edf76590a87e","schema_version":"LF_ROUTER_ACTION_BINDING_V1","router_source_md5":"b7a3ecf6fb9d00d5f0474771d98f25a4","candidate_action_code":"PROFILE_EXECUTION","action_registry_status":"ACTIVE","action_registry_operation_code":"EJECUCION_PERFIL_LF"}},"candidate_asset_type":"PERFIL","candidate_action_code":"PROFILE_EXECUTION","subject_binding_state":"CANDIDATE","implementation_guidance":{"not_allowed":["inferir la intencion en el Router"],"owner_layer":"CALLER","implement_in":"Adjuntar la atestacion explicita de objetivo en el sobre de entrada.","common_contract":{"exit":"LF_PROFILE_RESULT_ROUTER_RETURN_PREPARE_V1","rule":"Toda operacion o habilidad entra y sale por el perfil con el mismo sobre; cada una hace su trabajo por dentro.","entry":"LF_ROUTER_PROFILE_EXECUTION_HANDOFF_V1","router_role":"DERIVE_ONLY","direct_routes_allowed":false,"input_governance_owner":"PROFILE"}},"executor_selection_state":"NOT_SELECTED","downstream_execution_allowed":false,"semantic_resolution_required":true}$snapshot$::jsonb,'{semantic_handoff_v2,source_currentness,router_source_md5}',to_jsonb(md5(pg_get_functiondef('public.lf_router_resolve_v1(text,text,text,text,text)'::regprocedure)))) ELSE jsonb_build_object('blocking_code','FIXTURE_UNSUPPORTED_RESOLVE') END $$;
SET check_function_bodies=off;
CREATE OR REPLACE FUNCTION public.lf_parse_semantic_judge_output_v1(p_raw text)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
AS $function$
declare
  v_trim text;
  v_body text;
  v_obj jsonb;
  v_fence text := repeat(chr(96), 3);
  v_prefix text;
  v_suffix text := chr(10) || repeat(chr(96), 3);
begin
  if p_raw is null or btrim(p_raw) = '' then
    return jsonb_build_object('status','FAIL','code','MODEL_OUTPUT_EMPTY','normalization','NONE');
  end if;
  v_trim := replace(btrim(p_raw), chr(13) || chr(10), chr(10));
  begin
    v_obj := v_trim::jsonb;
    if jsonb_typeof(v_obj) <> 'object' then
      return jsonb_build_object('status','FAIL','code','MODEL_OUTPUT_ROOT_NOT_OBJECT','normalization','NONE');
    end if;
    return jsonb_build_object('status','PASS','code',null,'normalization','NONE','payload',v_obj);
  exception when others then
    v_obj := null;
  end;
  if left(lower(v_trim), length(v_fence || 'json' || chr(10))) = v_fence || 'json' || chr(10) then
    v_prefix := v_fence || 'json' || chr(10);
  elsif left(v_trim, length(v_fence || chr(10))) = v_fence || chr(10) then
    v_prefix := v_fence || chr(10);
  else
    return jsonb_build_object('status','FAIL','code','MODEL_OUTPUT_NOT_EXACT_JSON','normalization','NONE');
  end if;
  if right(v_trim, length(v_suffix)) <> v_suffix then
    return jsonb_build_object('status','FAIL','code','MODEL_OUTPUT_NOT_EXACT_JSON','normalization','NONE');
  end if;
  v_body := substring(v_trim from length(v_prefix) + 1 for length(v_trim) - length(v_prefix) - length(v_suffix));
  if strpos(v_body, v_fence) > 0 then
    return jsonb_build_object('status','FAIL','code','MODEL_OUTPUT_NOT_EXACT_JSON','normalization','NONE');
  end if;
  begin
    v_obj := btrim(v_body)::jsonb;
  exception when others then
    return jsonb_build_object('status','FAIL','code','MODEL_OUTPUT_JSON_INVALID','normalization','EXACT_SINGLE_MARKDOWN_JSON_FENCE');
  end;
  if jsonb_typeof(v_obj) <> 'object' then
    return jsonb_build_object('status','FAIL','code','MODEL_OUTPUT_ROOT_NOT_OBJECT','normalization','EXACT_SINGLE_MARKDOWN_JSON_FENCE');
  end if;
  return jsonb_build_object('status','PASS','code',null,'normalization','EXACT_SINGLE_MARKDOWN_JSON_FENCE','payload',v_obj);
end;
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_selector_semantic_consume_raw_v1(p_request jsonb, p_raw text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_parse jsonb;
BEGIN
  v_parse:=public.lf_parse_semantic_judge_output_v1(p_raw);

  IF v_parse->>'status'<>'PASS' THEN
    RETURN jsonb_build_object(
      'schema_version','LF_PROFILE_SELECTOR_SEMANTIC_CONSUME_RAW_V1',
      'status','BLOCKED',
      'blocking_code','PROFILE_SELECTOR_MODEL_OUTPUT_PARSE_FAILED',
      'parse',v_parse
    );
  END IF;

  RETURN public.lf_profile_selector_semantic_finalize_v1(
    p_request,
    v_parse->'payload'
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_selector_semantic_finalize_v1(p_request jsonb, p_draft jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_result jsonb;
  v_receipt text;
  v_validation jsonb;
BEGIN
  IF jsonb_typeof(p_draft)<>'object' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','PROFILE_SELECTOR_DRAFT_NOT_OBJECT'
    );
  END IF;

  IF p_draft ?| ARRAY[
       'schema_version','request_sha256','catalog_sha256','catalog_profile_count',
       'semantic_receipt_sha256','operation_code','action_code','candidate_action_code',
       'executor','executor_mode','router_action_binding',
       'route_authority','effect_authority','downstream_execution_allowed'
     ]
  THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','PROFILE_SELECTOR_DRAFT_CONTROL_FIELD_FORBIDDEN'
    );
  END IF;

  v_result:=jsonb_build_object(
    'schema_version','LF_PROFILE_SELECTOR_SEMANTIC_RESULT_V1',
    'request_sha256',p_request->>'request_sha256',
    'catalog_sha256',p_request->>'catalog_sha256',
    'catalog_profile_count',coalesce((p_request->>'catalog_profile_count')::integer,0),
    'decision',upper(coalesce(p_draft->>'decision','')),
    'selected_profile_code',case
      when nullif(btrim(coalesce(p_draft->>'selected_profile_code','')),'') is null
        then null
      else p_draft->>'selected_profile_code'
    end,
    'ambiguous_profile_codes',coalesce(p_draft->'ambiguous_profile_codes','[]'::jsonb),
    'reason',p_draft->>'reason',
    'evidence_refs',coalesce(p_draft->'evidence_refs','[]'::jsonb),
    'material_ambiguities',coalesce(p_draft->'material_ambiguities','[]'::jsonb)
  );

  v_receipt:=encode(
    extensions.digest(convert_to(v_result::text,'UTF8'),'sha256'),
    'hex'
  );
  v_result:=v_result||jsonb_build_object('semantic_receipt_sha256',v_receipt);

  v_validation:=public.lf_profile_selector_semantic_validate_v1(
    p_request,v_result
  );

  RETURN jsonb_build_object(
    'schema_version','LF_PROFILE_SELECTOR_SEMANTIC_FINALIZE_V1',
    'status',v_validation->>'status',
    'result',v_result,
    'validation',v_validation
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_profile_selector_semantic_prepare_v2(p_literal_request text, p_channel text, p_derivation jsonb, p_stage1 jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
declare
  v_catalog jsonb; v_all jsonb; v_profiles jsonb; v_request_sha text; v_catalog_sha text;
  v_channel text:=nullif(btrim(coalesce(p_channel,'')),'');
  v_src text:=nullif(btrim(coalesce(p_derivation->>'source_execution_id','')),'');
  v_ok boolean; v_deriv jsonb:=NULL;
  v_asset text:=upper(nullif(btrim(coalesce(p_stage1#>>'{alcance,target_type}','')),''));
  v_entry text[]:='{}';
  v_next_stage jsonb:=NULL;
  v_source_output jsonb;
  v_source_profile text;
  v_redirect jsonb;
  v_fallback text;
begin
  if nullif(btrim(coalesce(p_literal_request,'')),'') is null then
    raise exception 'LF_PROFILE_SELECTOR_LITERAL_REQUEST_REQUIRED';
  end if;
  if v_channel is not null and v_channel not in ('PRODUCTO','PROGRAMACION','OPERACIONES') then
    raise exception 'LF_PROFILE_SELECTOR_CHANNEL_INVALID';
  end if;
  v_catalog:=public.lf_profile_selector_catalog_v1();
  if coalesce((v_catalog->>'selectable_profile_count')::integer,0)<=0
     or v_catalog->>'selection_mode'<>'DETERMINISTIC_DISCOVERY_ONLY'
     or coalesce((v_catalog->>'semantic_selection_performed')::boolean,true) is true
  then
    raise exception 'LF_PROFILE_SELECTOR_CATALOG_NOT_READY:%',left(v_catalog::text,1200);
  end if;
  v_request_sha:=encode(extensions.digest(convert_to(p_literal_request,'UTF8'),'sha256'),'hex');
  if v_src is not null then
    select true into v_ok
    from public.lf_operation_execution e
    join public.lf_profile_selector_policy_v1 sp on sp.profile_code=e.target_code
    where e.execution_id=v_src and e.operation_code='EJECUCION_PERFIL_LF' and e.status='COMPLETED'
      and e.request_sha256=v_request_sha
      and (
        sp.entry_policy='DIRECT'
        OR (
          sp.entry_policy='DERIVATION_ONLY'
          AND e.manifest#>>'{router_profile_handoff,profile_code}'=e.target_code
          AND e.manifest#>>'{router_profile_handoff,request_sha256}'=e.request_sha256
          AND e.manifest#>>'{router_profile_handoff,return_to_router_after_profile_result}'='true'
          AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,authority_ref}'='ROUTER_PROFILE_EXECUTION_AUTHORIZATION'
          AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,profile_code}'=e.target_code
          AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,request_sha256}'=e.request_sha256
          AND e.manifest#>>'{router_profile_handoff,router_authorization_receipt,fingerprint_sha256}'=
            encode(extensions.digest(convert_to(
              ((e.manifest#>'{router_profile_handoff,router_authorization_receipt}')-'fingerprint_sha256')::text,
              'UTF8'),'sha256'),'hex')
          AND e.manifest#>>'{router_profile_handoff,semantic_result,decision}'='RESOLVED'
          AND e.manifest#>>'{router_profile_handoff,semantic_result,positive_target_refs,0}'=e.target_code
        )
      );
    -- Only a source-bound completed run, with DIRECT or verified Router-derived authority.
    IF v_ok IS TRUE AND jsonb_typeof(p_derivation)='object'
       AND (SELECT count(*) FROM jsonb_object_keys(p_derivation))=1
    THEN
      v_deriv:=jsonb_build_object('source_execution_id',v_src);
    END IF;
  end if;
  -- Source identity was already checked above: COMPLETED, DIRECT and same request SHA.
  IF v_deriv IS NOT NULL THEN
    SELECT e.target_code,s.evidence_payload->'profile_output'
      INTO v_source_profile,v_source_output
    FROM public.lf_operation_execution e
    JOIN public.lf_operation_execution_steps s
      ON s.execution_id=e.execution_id AND s.step_id='execute_profile'
     AND s.status='STEP_PASS_WITH_EVIDENCE'
    WHERE e.execution_id=v_src AND e.status='COMPLETED';
    IF jsonb_typeof(v_source_output)='object' THEN
      v_redirect:=public.lf_profile_result_router_return_classify_v1(
        v_source_output,p_literal_request,v_src,v_source_profile);
      IF v_redirect->>'status'='RETURN_TO_ROUTER'
         AND v_redirect->>'redirect_kind'='PRODUCT_EXECUTOR_HANDOFF'
      THEN
        v_next_stage:=jsonb_build_object(
          'phase','EXECUTOR_BEFORE_QUALITY',
          'source_execution_id',v_src,
          'source_profile_code',v_source_profile,
          'solution_readiness',
          v_redirect#>>'{router_return_request,unresolved_payload,solution_readiness}',
          'source_output_sha256',
          v_redirect#>>'{router_return_request,unresolved_payload,upstream_profile_output_sha256}',
          'executor_selection_instruction','SELECT_SPECIALIST_IF_CURRENT_AND_APPLICABLE_ELSE_CONFIGURED_FALLBACK',
          'quality_allowed',false,
          'automatic_promotion_allowed',false
        );
        SELECT value->>'profile_code' INTO v_fallback
          FROM public.lf_router_architecture_config_v1
          WHERE config_key='FALLBACK_PROFILE';
        IF nullif(v_fallback,'') IS NULL THEN
          RAISE EXCEPTION 'PD_EXECUTOR_FALLBACK_CONFIG_MISSING';
        END IF;
      ELSIF v_redirect->>'status'='RETURN_TO_ROUTER'
            AND v_redirect->>'redirect_kind'='SYSTEMIC_REPAIR_EXECUTED_WITH_READBACK'
      THEN
        v_next_stage:=jsonb_build_object(
          'phase','QUALITY_ON_EXECUTED_ARTIFACT',
          'source_execution_id',v_src,
          'source_profile_code',v_source_profile,
          'quality_required',true,
          'automatic_promotion_allowed',false
        );
      END IF;
    END IF;
  END IF;
  select coalesce(jsonb_agg(p order by p->>'profile_code'),'[]'::jsonb) into v_all
  from jsonb_array_elements(v_catalog->'profiles') p
  where coalesce((p->>'selection_eligible')::boolean,false) is true
    and p->>'descriptor_status'='CURRENT' and jsonb_typeof(p->'descriptor')='object'
    and nullif(btrim(coalesce(p#>>'{descriptor,description}','')),'') is not null;
  if jsonb_array_length(v_all)<>coalesce((v_catalog->>'selectable_profile_count')::integer,-1) then
    raise exception 'LF_PROFILE_SELECTOR_PREPARE_CARDINALITY_DRIFT';
  end if;
  -- Perfiles que entran por AUTORIDAD: el tipo de activo que pide la solicitud tiene operaciones de escritura
  -- activas en la tabla de rutas, y NINGUN perfil de entrada directa tiene esa operacion en la matriz de autoridad.
  -- Entonces se ofrecen los perfiles de solo derivacion que si la tienen.
  if v_asset is not null and v_deriv is null then
    select coalesce(array_agg(distinct a.profile_code),'{}') into v_entry
    from public.lf_profile_write_authority_v1 a
    join public.lf_router_action_registry r on r.operation_code=a.operation_code
    join public.lf_profile_selector_policy_v1 sp on sp.profile_code=a.profile_code
    where a.status='ACTIVE' and r.status='ACTIVE' and r.write_allowed is true
      and r.asset_type=v_asset and sp.entry_policy='DERIVATION_ONLY'
      and not exists (
        select 1 from public.lf_profile_write_authority_v1 a2
        join public.lf_profile_selector_policy_v1 sp2 on sp2.profile_code=a2.profile_code
        where a2.operation_code=a.operation_code and a2.status='ACTIVE' and sp2.entry_policy='DIRECT');
  end if;
  select coalesce(jsonb_agg(p order by p->>'profile_code'),'[]'::jsonb) into v_profiles
  from jsonb_array_elements(v_catalog->'profiles') p
  where nullif(p->>'canonical_profile_key','') is not null
    and nullif(p->>'entry_policy','') is not null
    and (v_channel is null or (p->'channels') ? v_channel)
    and (
      v_next_stage IS NULL
      OR (
        v_next_stage->>'phase'='EXECUTOR_BEFORE_QUALITY'
        AND (
          (v_next_stage->>'solution_readiness'='MISSING_EXECUTABLE_PACKAGE'
           AND p->>'profile_code'=v_fallback)
          OR
          (v_next_stage->>'solution_readiness'='PROPOSED_IMPLEMENTATION_PACKAGE'
           AND p->>'canonical_profile_key' NOT IN ('product_director_lf','quality_pack'))
        )
      )
      OR (v_next_stage->>'phase'='QUALITY_ON_EXECUTED_ARTIFACT'
          AND p->>'canonical_profile_key'='quality_pack')
    )
    and (
      -- Temporary owner for INITIAL programming requests only, not a new
      -- entrypoint. Preserve the actual DERIVATION_ONLY policy; admission and
      -- every business/write action are still governed by their own contracts.
      (v_channel='PROGRAMACION' AND v_deriv IS NULL
        AND p->>'profile_code'='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
        AND p->>'entry_policy'='DERIVATION_ONLY'
        AND EXISTS (
          SELECT 1 FROM public.lf_profile_write_authority_v1 a
          WHERE a.profile_code=p->>'profile_code'
            AND a.operation_code='EJECUCION_PERFIL_LF'
            AND a.status='ACTIVE'
        )
      )
      OR
      -- Do not intercept valid derived returns or change other channels.
      ((v_channel IS DISTINCT FROM 'PROGRAMACION' OR v_deriv IS NOT NULL)
        AND (p->>'entry_policy'='DIRECT' OR v_deriv IS NOT NULL
             OR (p->>'profile_code')=ANY(v_entry))
      )
    );
  -- Apply the existing route/policy filters once, then fail closed only for
  -- relevant canonical descriptors. Never offer a stale candidate or use
  -- another profile as a substitute when a relevant competitor is unknown.
  if exists (select 1 from jsonb_array_elements(v_profiles) p
             where p->>'descriptor_status' is distinct from 'CURRENT'
                or jsonb_typeof(p->'descriptor') is distinct from 'object'
                or nullif(btrim(coalesce(p#>>'{descriptor,description}','')),'') is null)
  then
    raise exception 'LF_PROFILE_SELECTOR_CATALOG_NOT_READY:%',
      (select jsonb_build_object('scope','RELEVANT_PROFILE_SET','channel',v_channel,
         'profiles',jsonb_agg(jsonb_build_object('profile_code',p->>'profile_code',
                                                'descriptor_status',p->>'descriptor_status')
                              order by p->>'profile_code'))
       from jsonb_array_elements(v_profiles) p
       where p->>'descriptor_status' is distinct from 'CURRENT'
          or jsonb_typeof(p->'descriptor') is distinct from 'object'
          or nullif(btrim(coalesce(p#>>'{descriptor,description}','')),'') is null);
  end if;
  -- Preserve the original eligibility and source-currentness check without
  -- duplicating the route/policy predicates or introducing another selector.
  select coalesce(jsonb_agg(p order by p->>'profile_code'),'[]'::jsonb) into v_profiles
  from jsonb_array_elements(v_profiles) p
  where p in (select a from jsonb_array_elements(v_all) a);
  v_catalog_sha:=encode(extensions.digest(convert_to(v_profiles::text,'UTF8'),'sha256'),'hex');
  return jsonb_build_object(
    'schema_version','LF_PROFILE_SELECTOR_SEMANTIC_REQUEST_V1','selector','PROFILE_SELECTOR_LF',
    'literal_request',p_literal_request,'request_sha256',v_request_sha,'channel',v_channel,'derivation',v_deriv,
    'catalog_schema_version',v_catalog->>'schema_version','catalog_sha256',v_catalog_sha,
    'catalog_profile_count',jsonb_array_length(v_profiles),'candidate_profiles',v_profiles,
    'authority_entry_profiles',to_jsonb(v_entry),'authority_asset_type',v_asset,
    'allowed_decisions',jsonb_build_array('SELECTED','AMBIGUOUS','NO_MATCH'),
    'semantic_rules',jsonb_build_array('COMPARE_LITERAL_REQUEST_AGAINST_ALL_CANDIDATE_DESCRIPTORS','DO_NOT_PRESELECT_BY_KEYWORD_OR_PROFILE_NAME','USE_ONLY_DECLARED_DESCRIPTOR_EVIDENCE','SELECTED_REQUIRES_ONE_PROFILE','AMBIGUOUS_REQUIRES_TWO_OR_MORE_MATERIAL_CANDIDATES','NO_MATCH_WHEN_NO_DECLARED_PROFILE_CAPABILITY_FITS','NO_ROUTE_OR_EFFECT_AUTHORITY','CANDIDATES_ALREADY_FILTERED_BY_CHANNEL_AND_ENTRY_POLICY','MUTATION_REQUESTS_SELECT_ANALYSIS_PROFILE_FIRST'),
    'semantic_output_contract',jsonb_build_object('decision','SELECTED|AMBIGUOUS|NO_MATCH','selected_profile_code','string|null','ambiguous_profile_codes','array<string>','reason','non-empty string',
      'evidence_refs',jsonb_build_array(jsonb_build_object('profile_code','candidate profile code','kind','selection_evidence.kind','source_section','selection_evidence.source_section')),'material_ambiguities','array<object>'),
    'derivation_next_stage',v_next_stage,
    'configured_fallback_profile',CASE WHEN v_next_stage->>'phase'='EXECUTOR_BEFORE_QUALITY'
      THEN v_fallback ELSE NULL END,
    'route_authority',false,'effect_authority',false,'downstream_execution_allowed',false);
end $function$;

CREATE OR REPLACE FUNCTION public.lf_profile_selector_semantic_validate_v1(p_request jsonb, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_current jsonb;
  v_decision text;
  v_selected text;
  v_ambiguous jsonb;
  v_evidence jsonb;
  v_material jsonb;
  v_reason text;
  v_expected_receipt text;
  v_blocking jsonb:='[]'::jsonb;
  v_bad integer:=0;
BEGIN
  IF jsonb_typeof(p_request)<>'object'
     OR jsonb_typeof(p_result)<>'object'
  THEN
    RETURN jsonb_build_object(
      'schema_version','LF_PROFILE_SELECTOR_SEMANTIC_VALIDATION_V1',
      'status','BLOCKED',
      'blocking_codes',jsonb_build_array('PROFILE_SELECTOR_SEMANTIC_OBJECT_REQUIRED'),
      'route_authority',false,
      'effect_authority',false,
      'downstream_execution_allowed',false
    );
  END IF;

  BEGIN
    v_current:=public.lf_profile_selector_semantic_prepare_v2(p_request->>'literal_request', nullif(p_request->>'channel',''), p_request->'derivation', case when nullif(p_request->>'authority_asset_type','') is null then NULL::jsonb else jsonb_build_object('alcance',jsonb_build_object('target_type',p_request->>'authority_asset_type')) end);
  EXCEPTION WHEN OTHERS THEN
    RETURN jsonb_build_object(
      'schema_version','LF_PROFILE_SELECTOR_SEMANTIC_VALIDATION_V1',
      'status','BLOCKED',
      'blocking_codes',jsonb_build_array('PROFILE_SELECTOR_CURRENT_CATALOG_UNAVAILABLE'),
      'route_authority',false,
      'effect_authority',false,
      'downstream_execution_allowed',false
    );
  END;

  IF p_request->>'schema_version'<>'LF_PROFILE_SELECTOR_SEMANTIC_REQUEST_V1'
     OR p_request->>'selector'<>'PROFILE_SELECTOR_LF'
     OR p_request->>'request_sha256' IS DISTINCT FROM v_current->>'request_sha256'
     OR p_request->>'catalog_sha256' IS DISTINCT FROM v_current->>'catalog_sha256'
     OR p_request->'candidate_profiles' IS DISTINCT FROM v_current->'candidate_profiles'
     OR p_request->>'catalog_profile_count' IS DISTINCT FROM v_current->>'catalog_profile_count'
  THEN
    v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_REQUEST_STALE_OR_INVALID');
  END IF;

  IF p_result ?| ARRAY[
       'operation_code','action_code','candidate_action_code',
       'executor','executor_mode','router_action_binding',
       'route_authority','effect_authority','downstream_execution_allowed'
     ]
  THEN
    v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_RESULT_AUTHORITY_FIELD_FORBIDDEN');
  END IF;

  IF p_result->>'schema_version'<>'LF_PROFILE_SELECTOR_SEMANTIC_RESULT_V1'
     OR p_result->>'request_sha256' IS DISTINCT FROM p_request->>'request_sha256'
     OR p_result->>'catalog_sha256' IS DISTINCT FROM p_request->>'catalog_sha256'
     OR p_result->>'catalog_profile_count' IS DISTINCT FROM p_request->>'catalog_profile_count'
  THEN
    v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_RESULT_BINDING_INVALID');
  END IF;

  v_decision:=upper(coalesce(p_result->>'decision',''));
  v_selected:=nullif(btrim(coalesce(p_result->>'selected_profile_code','')),'');
  v_ambiguous:=coalesce(p_result->'ambiguous_profile_codes','[]'::jsonb);
  v_evidence:=coalesce(p_result->'evidence_refs','[]'::jsonb);
  v_material:=coalesce(p_result->'material_ambiguities','[]'::jsonb);
  v_reason:=nullif(btrim(coalesce(p_result->>'reason','')),'');

  IF v_decision NOT IN ('SELECTED','AMBIGUOUS','NO_MATCH')
     OR jsonb_typeof(v_ambiguous)<>'array'
     OR jsonb_typeof(v_evidence)<>'array'
     OR jsonb_typeof(v_material)<>'array'
     OR v_reason IS NULL
  THEN
    v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_RESULT_SHAPE_INVALID');
  END IF;

  IF v_selected IS NOT NULL AND NOT EXISTS(
    SELECT 1
    FROM jsonb_array_elements(p_request->'candidate_profiles') p
    WHERE p->>'profile_code'=v_selected
      AND coalesce((p->>'selection_eligible')::boolean,false) IS TRUE
      AND p->>'descriptor_status'='CURRENT'
  ) THEN
    v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_SELECTED_OUTSIDE_CATALOG');
  END IF;

  IF jsonb_typeof(v_ambiguous)='array' THEN
    SELECT count(*) INTO v_bad
    FROM jsonb_array_elements(v_ambiguous) x(item)
    WHERE jsonb_typeof(x.item)<>'string'
       OR NOT EXISTS(
          SELECT 1
          FROM jsonb_array_elements(p_request->'candidate_profiles') p
          WHERE p->>'profile_code'=x.item#>>'{}'
            AND coalesce((p->>'selection_eligible')::boolean,false) IS TRUE
            AND p->>'descriptor_status'='CURRENT'
       );

    IF v_bad>0 THEN
      v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_AMBIGUOUS_OUTSIDE_CATALOG');
    END IF;

    IF (
      SELECT count(*) FROM (
        SELECT DISTINCT x.item#>>'{}' AS code
        FROM jsonb_array_elements(v_ambiguous) x(item)
      ) q
    ) <> jsonb_array_length(v_ambiguous)
    THEN
      v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_AMBIGUOUS_DUPLICATE');
    END IF;
  END IF;

  IF jsonb_typeof(v_evidence)='array' THEN
    SELECT count(*) INTO v_bad
    FROM jsonb_array_elements(v_evidence) e(item)
    WHERE jsonb_typeof(e.item)<>'object'
       OR nullif(e.item->>'profile_code','') IS NULL
       OR nullif(e.item->>'kind','') IS NULL
       OR nullif(e.item->>'source_section','') IS NULL
       OR NOT EXISTS(
          SELECT 1
          FROM jsonb_array_elements(p_request->'candidate_profiles') p,
               LATERAL jsonb_array_elements(p#>'{descriptor,selection_evidence}') se(item)
          WHERE p->>'profile_code'=e.item->>'profile_code'
            AND se.item->>'kind'=e.item->>'kind'
            AND se.item->>'source_section'=e.item->>'source_section'
       );

    IF v_bad>0 THEN
      v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_EVIDENCE_REF_INVALID');
    END IF;
  END IF;

  IF v_decision='SELECTED' THEN
    IF v_selected IS NULL
       OR jsonb_array_length(v_ambiguous)<>0
       OR jsonb_array_length(v_material)<>0
       OR NOT EXISTS(
          SELECT 1
          FROM jsonb_array_elements(v_evidence) e(item)
          WHERE e.item->>'profile_code'=v_selected
       )
    THEN
      v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_SELECTED_CONTRACT_INVALID');
    END IF;
  ELSIF v_decision='AMBIGUOUS' THEN
    IF v_selected IS NOT NULL
       OR jsonb_array_length(v_ambiguous)<2
       OR jsonb_array_length(v_material)=0
       OR EXISTS(
          SELECT 1
          FROM jsonb_array_elements(v_ambiguous) x(item)
          WHERE NOT EXISTS(
            SELECT 1
            FROM jsonb_array_elements(v_evidence) e(item)
            WHERE e.item->>'profile_code'=x.item#>>'{}'
          )
       )
    THEN
      v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_AMBIGUOUS_CONTRACT_INVALID');
    END IF;
  ELSIF v_decision='NO_MATCH' THEN
    IF v_selected IS NOT NULL OR jsonb_array_length(v_ambiguous)<>0 THEN
      v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_NO_MATCH_CONTRACT_INVALID');
    END IF;
  END IF;

  v_expected_receipt:=encode(
    extensions.digest(
      convert_to((p_result-'semantic_receipt_sha256')::text,'UTF8'),
      'sha256'
    ),
    'hex'
  );

  IF coalesce(p_result->>'semantic_receipt_sha256','') !~ '^[0-9a-f]{64}$'
     OR p_result->>'semantic_receipt_sha256' IS DISTINCT FROM v_expected_receipt
  THEN
    v_blocking:=v_blocking||jsonb_build_array('PROFILE_SELECTOR_SEMANTIC_RECEIPT_INVALID');
  END IF;

  RETURN jsonb_build_object(
    'schema_version','LF_PROFILE_SELECTOR_SEMANTIC_VALIDATION_V1',
    'status',case when jsonb_array_length(v_blocking)=0 then 'VALID' else 'BLOCKED' end,
    'decision',v_decision,
    'selected_profile_code',v_selected,
    'ambiguous_profile_codes',v_ambiguous,
    'blocking_codes',v_blocking,
    'request_sha256',p_request->>'request_sha256',
    'catalog_sha256',p_request->>'catalog_sha256',
    'catalog_profile_count',p_request->>'catalog_profile_count',
    'route_authority',false,
    'effect_authority',false,
    'downstream_execution_allowed',false,
    'next_action',case
      when jsonb_array_length(v_blocking)>0 then 'STAY_BLOCKED'
      when v_decision='SELECTED' then 'PROFILE_SELECTION_READY_FOR_GATE2'
      when v_decision='AMBIGUOUS' then 'HUMAN_OR_CALLER_DECISION_REQUIRED'
      else 'NO_PROFILE_MATCH_BLOCKED'
    end
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_pipeline_context_begin_v2(p_request_text text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_request text:=btrim(coalesce(p_request_text,''));
  v_begin jsonb;
BEGIN
  IF v_request='' THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_ROUTER_REQUEST_REQUIRED'
    );
  END IF;

  -- Pure read-only derivation: no execution row, step row or manifest update.
  -- Explicit governed effects continue through the existing writer, opted in
  -- only by its already-authorized service-role entrypoint.
    v_begin:=jsonb_build_object(
         'schema_version','LF_ROUTER_EXECUTION_CONTEXT_V2',
         'original_request_text',v_request,
         'request_sha256',encode(extensions.digest(convert_to(v_request,'UTF8'),'sha256'),'hex'),
         'next_step','stage1_seal',
         'effect_authority',false
    );
    RETURN jsonb_build_object(
      'status','STAGE1_REQUIRED',
      'schema_version','LF_ROUTER_EXECUTION_PIPELINE_V1',
      'transport_mode','CONTEXT_TRANSPORT',
      'request_context',v_begin,
      'context_token','RCTX2:'||encode(convert_to(v_begin::text,'UTF8'),'base64'),
      'current_step','request_intake',
      'next_step','stage1_seal',
      'stage1_contract','LF_ROUTER_STAGE1_V2',
      'effect_authority',false,
      'downstream_execution_allowed',false
    );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_pipeline_context_profile_semantic_prepare_v2(p_context_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
BEGIN
    DECLARE
      v_ctx jsonb; v_stage1 jsonb; v_route jsonb;
      v_trans jsonb; v_req jsonb; v_literal text;
    BEGIN
      IF left(coalesce(p_context_token,''),6)<>'RCTX2:' THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_CONTEXT_TRANSPORT_REQUIRED');
      END IF;
      BEGIN
        v_ctx:=convert_from(decode(substr(p_context_token,7),'base64'),'UTF8')::jsonb;
      EXCEPTION WHEN OTHERS THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_CONTEXT_TRANSPORT_INVALID');
      END;
      v_literal:=v_ctx->>'original_request_text';
      v_stage1:=v_ctx->'stage1_payload';
      v_route:=v_ctx->'stage2_route';
      v_trans:=v_ctx->'transition';
      IF v_ctx->>'schema_version'<>'LF_ROUTER_EXECUTION_CONTEXT_V2'
        OR nullif(btrim(coalesce(v_literal,'')),'') IS NULL
        OR v_ctx->>'request_sha256' IS DISTINCT FROM
           encode(extensions.digest(convert_to(v_literal,'UTF8'),'sha256'),'hex')
        OR v_stage1->>'texto_original' IS DISTINCT FROM v_literal
        OR coalesce((public.lf_router_stage1_validate_v2(v_stage1)->>'valid')::boolean,false) IS NOT TRUE
        OR v_route IS DISTINCT FROM public.lf_router_route_v1(v_stage1,'{}'::jsonb,false)
        OR v_trans IS DISTINCT FROM public.lf_router_route_transition_resolve_v1(v_route)
        OR v_trans->>'next_step'<>'profile_semantic_selection'
        OR v_trans->>'transition_code'<>'PROFILE_SELECTION_REQUIRED'
      THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_CONTEXT_TRANSPORT_NOT_VERIFIED');
      END IF;
      v_req:=v_route->'profile_selection_request';
      IF jsonb_typeof(v_req)<>'object'
         OR v_req->>'schema_version'<>'LF_PROFILE_SELECTOR_SEMANTIC_REQUEST_V1'
         OR v_req->>'literal_request' IS DISTINCT FROM v_literal
      THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_CONTEXT_PROFILE_REQUEST_INVALID');
      END IF;
      RETURN jsonb_build_object(
         'status','PROFILE_SELECTION_REQUESTED',
         'schema_version','LF_ROUTER_EXECUTION_PIPELINE_V1',
         'transport_mode','CONTEXT_TRANSPORT',
         'context_token',p_context_token,
         'current_step','resolve_next_transition',
         'next_step','profile_semantic_selection',
         'profile_selection_request',v_req,
         'profile_selection_request_sha256',
             encode(extensions.digest(convert_to(v_req::text,'UTF8'),'sha256'),'hex'),
         'stage1_payload',v_stage1,
         'transition',v_trans,
         'persistence_policy','CONTRACT_CONTROLLED',
         'effect_authority',false,
         'downstream_execution_allowed',false
      );
    END;
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_pipeline_context_profile_semantic_submit_v2(p_context_token text, p_raw text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
BEGIN
    DECLARE
      v_prep jsonb; v_ctx jsonb; v_raw_result jsonb; v_sel jsonb;
      v_after jsonb; v_gate jsonb; v_literal text;
      v_sha text;
    BEGIN
      v_prep:=public.lf_router_pipeline_context_profile_semantic_prepare_v2(p_context_token);
      IF v_prep->>'status'<>'PROFILE_SELECTION_REQUESTED' THEN
        RETURN v_prep;
      END IF;
      IF nullif(btrim(coalesce(p_raw,'')),'') IS NULL THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ROUTER_PROFILE_SELECTION_RAW_REQUIRED');
      END IF;
      v_raw_result:=public.lf_profile_selector_semantic_consume_raw_v1(
        v_prep->'profile_selection_request',p_raw);
      IF v_raw_result->>'status'<>'VALID'
         OR jsonb_typeof(v_raw_result->'result')<>'object'
         OR jsonb_typeof(v_raw_result->'validation')<>'object'
      THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_ROUTER_PROFILE_SEMANTIC_SELECTION_INVALID',
         'semantic_consume_result',v_raw_result);
      END IF;
      v_sel:=v_raw_result->'result';
      IF v_sel->>'decision'<>'SELECTED' THEN
        RETURN jsonb_build_object(
          'status',CASE WHEN v_sel->>'decision'='AMBIGUOUS' THEN 'PROFILE_SELECTION_AMBIGUOUS' ELSE 'PROFILE_SELECTION_NO_MATCH' END,
          'current_step','profile_semantic_selection',
          'semantic_result',v_sel,
          'semantic_validation',v_raw_result->'validation',
          'persistence_policy','CONTRACT_CONTROLLED','effect_authority',false,
          'downstream_execution_allowed',false);
      END IF;
      BEGIN
        v_ctx:=convert_from(decode(substr(p_context_token,7),'base64'),'UTF8')::jsonb;
      EXCEPTION WHEN OTHERS THEN
        RETURN jsonb_build_object('status','BLOCKED','blocking_code','BLOCK_CONTEXT_TRANSPORT_INVALID');
      END;
      v_after:=public.lf_router_profile_after_selection_v1(v_ctx->'stage1_payload',v_sel);
      IF v_after->>'status'<>'READY_FOR_GATE2' THEN
        RETURN jsonb_build_object('status','BLOCKED',
          'blocking_code',coalesce(v_after->>'blocking_code','BLOCK_ROUTER_PROFILE_AFTER_SELECTION_NOT_READY'),
          'after_selection_result',v_after,'effect_authority',false);
      END IF;
      v_gate:=public.lf_router_profile_gate2_result_from_selection_v1(
          v_after->'gate2_request',v_sel);
      IF v_gate->>'status'<>'READY' THEN
        RETURN jsonb_build_object('status','BLOCKED',
          'blocking_code','BLOCK_GATE2_DERIVATION_FAILED',
          'gate2_derivation',v_gate,'effect_authority',false);
      END IF;
      RETURN jsonb_build_object(
         'status','GATE2_DERIVED_PENDING_GOVERNED_ADMISSION',
         'schema_version','LF_ROUTER_EXECUTION_PIPELINE_V1',
         'transport_mode','CONTEXT_TRANSPORT',
         'current_step','profile_gate2',
          'next_step','PROFILE_HANDOFF_REQUIRED',
          'next_action','HANDOFF_CONTEXT_TO_SELECTED_PROFILE',
          'terminal',false,
          'continuation_required',true,
          'stop_allowed',false,
          'execution_owner','EJECUCION_PERFIL_LF',
          'router_execution_authority',false,
         'stage1_payload',v_ctx->'stage1_payload',
         'route_result',v_ctx->'stage2_route',
         'transition',v_ctx->'transition',
         'semantic_result',v_sel,
         'semantic_validation',v_raw_result->'validation',
         'after_selection_result',v_after,
         'gate2_derivation',v_gate,
         'persistence_policy','CONTRACT_CONTROLLED',
         'effect_authority',false,
         'downstream_execution_allowed',false,
         'handoff_authorized',false
      );
    END;
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_pipeline_context_stage1_submit_v2(p_context_token text, p_stage1 jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_validation jsonb;
BEGIN
  -- The read-only user supplies an encoded JSON envelope in the existing
  -- execution-id parameter. It does not qualify as an execution id or receipt.
    DECLARE
      v_ctx jsonb;
      v_route jsonb;
      v_transition jsonb;
      v_literal text;
    BEGIN
      IF left(coalesce(p_context_token,''),6)<>'RCTX2:' THEN
        RETURN jsonb_build_object('status','BLOCKED',
          'blocking_code','BLOCK_CONTEXT_TRANSPORT_REQUIRED');
      END IF;
      BEGIN
        v_ctx:=convert_from(decode(substr(p_context_token,7),'base64'),'UTF8')::jsonb;
      EXCEPTION WHEN OTHERS THEN
        RETURN jsonb_build_object('status','BLOCKED',
          'blocking_code','BLOCK_CONTEXT_TRANSPORT_INVALID');
      END;
      v_literal:=v_ctx->>'original_request_text';
      IF v_ctx->>'schema_version'<>'LF_ROUTER_EXECUTION_CONTEXT_V2'
         OR nullif(btrim(coalesce(v_literal,'')),'') IS NULL
         OR v_ctx->>'request_sha256' IS DISTINCT FROM
           encode(extensions.digest(convert_to(v_literal,'UTF8'),'sha256'),'hex')
         OR p_stage1->>'texto_original' IS DISTINCT FROM v_literal
         OR p_stage1->>'schema_version'<>'LF_ROUTER_STAGE1_V2'
      THEN
        RETURN jsonb_build_object('status','BLOCKED',
          'blocking_code','BLOCK_CONTEXT_TRANSPORT_REQUEST_MISMATCH');
      END IF;
      v_validation:=public.lf_router_stage1_validate_v2(p_stage1);
      IF v_validation->>'valid'='true'
         AND jsonb_typeof(v_validation->'effective_stage1')='object' THEN
         p_stage1:=v_validation->'effective_stage1';
      END IF;
      IF v_validation->>'valid'<>'true' THEN
        RETURN jsonb_build_object('status','BLOCKED',
          'blocking_code','BLOCK_ROUTER_STAGE1_INVALID',
          'stage1_validation',v_validation);
      END IF;
      v_route:=public.lf_router_route_v1(p_stage1,'{}'::jsonb,false);
      v_transition:=public.lf_router_route_transition_resolve_v1(v_route);
      IF v_transition->>'status'<>'RESOLVED' THEN
        RETURN jsonb_build_object('status','BLOCKED',
           'blocking_code','BLOCK_ROUTER_TRANSITION_INVALID',
           'stage1_validation',v_validation,
           'route_result',v_route,'transition',v_transition);
      END IF;
      RETURN jsonb_build_object(
        'status','NEXT_TRANSITION_READY',
        'schema_version','LF_ROUTER_EXECUTION_PIPELINE_V1',
        'transport_mode','CONTEXT_TRANSPORT',
        'current_step','resolve_next_transition',
        'next_step',v_transition->>'next_step',
        'stage1_validation',v_validation,
        'stage1_payload',p_stage1,
        'route_result',v_route,
        'transition',v_transition,
        'profile_selection_request',v_route->'profile_selection_request',
        'context_token','RCTX2:'||encode(convert_to(jsonb_build_object(
           'schema_version','LF_ROUTER_EXECUTION_CONTEXT_V2',
           'original_request_text',v_literal,
           'request_sha256',v_ctx->>'request_sha256',
           'stage1_payload',p_stage1,
           'stage2_route',v_route,
           'transition',v_transition,
           'next_step',v_transition->>'next_step',
           'effect_authority',false
        )::text,'UTF8'),'base64'),
        'persistence_policy','CONTRACT_CONTROLLED',
        'effect_authority',false,
        'downstream_execution_allowed',false
      );
    END;
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_profile_after_selection_v1(p_stage1 jsonb, p_selection_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_stage1_validation jsonb;
  v_selection_request jsonb;
  v_selection_validation jsonb;
  v_base jsonb;
  v_decision text;
  v_profile text;
  v_profile_mode text;
  v_rs jsonb;
  v_profile_task_intent text;
  v_profile_ig_requirement text;
  v_profile_action_binding jsonb;
  v_channel text;
  v_schema text;
  v_channel_precondition jsonb;
BEGIN
  v_stage1_validation:=public.lf_router_stage1_validate_v2(p_stage1);
  v_channel:=upper(coalesce(p_stage1->>'canal_candidato',''));
  v_schema:='LF_ROUTER_CHANNEL_PROFILE_AFTER_SELECTION_V1';

  v_base:=jsonb_build_object(
    'schema_version',v_schema,
    'router','ACT-0001',
    'channel',v_channel,
    'downstream_execution_allowed',false
  );

  IF coalesce((v_stage1_validation->>'valid')::boolean,false) IS NOT TRUE THEN
    RETURN v_base||jsonb_build_object(
      'status','BLOCKED',
      'paso',v_channel||'_PROFILE_SELECTION_STAGE1_INVALID',
      'blocking_code','BLOCK_'||v_channel||'_PROFILE_SELECTION_STAGE1_INVALID',
      'stage1_validation',v_stage1_validation
    );
  END IF;

  IF p_stage1->>'schema_version'<>'LF_ROUTER_STAGE1_V2'
     OR v_channel NOT IN ('PRODUCTO','PROGRAMACION','OPERACIONES')
     OR NOT (p_stage1->>'negocio_codigo'='LF'
             OR (p_stage1->>'negocio_codigo'='SALY' AND v_channel='PRODUCTO'))
     OR jsonb_array_length(coalesce(p_stage1->'negocios_afectados','[]'::jsonb))<>0
  THEN
    RETURN v_base||jsonb_build_object(
      'status','BLOCKED',
      'paso',v_channel||'_PROFILE_SELECTION_ROUTE_MISMATCH',
      'blocking_code','BLOCK_'||coalesce(nullif(v_channel,''),'UNKNOWN')||'_PROFILE_SELECTION_ROUTE_MISMATCH'
    );
  END IF;

  v_selection_request:=public.lf_profile_selector_semantic_prepare_v2(p_stage1->>'texto_original', v_channel, CASE
          WHEN nullif(btrim(coalesce(p_stage1#>>'{alcance,source_execution_id}','')),'') IS NOT NULL
          THEN jsonb_build_object('source_execution_id',p_stage1#>>'{alcance,source_execution_id}')
          ELSE NULL::jsonb
        END, p_stage1);

  v_selection_validation:=public.lf_profile_selector_semantic_validate_v1(
    v_selection_request,
    p_selection_result
  );

  IF v_selection_validation->>'status'<>'VALID' THEN
    RETURN v_base||jsonb_build_object(
      'status','BLOCKED',
      'paso',v_channel||'_PROFILE_SELECTION_INVALID',
      'blocking_code','BLOCK_'||v_channel||'_PROFILE_SELECTION_INVALID',
      'profile_selection_validation',v_selection_validation
    );
  END IF;

  v_decision:=p_selection_result->>'decision';

  IF v_decision='AMBIGUOUS' THEN
    RETURN v_base||jsonb_build_object(
      'status','WAITING_DECISION',
      'paso',v_channel||'_PROFILE_SELECTION_AMBIGUOUS',
      'decision','AMBIGUOUS',
      'candidatos',p_selection_result->'ambiguous_profile_codes',
      'material_ambiguities',p_selection_result->'material_ambiguities',
      'reason',p_selection_result->>'reason',
      'profile_selection_receipt_sha256',p_selection_result->>'semantic_receipt_sha256',
      'siguiente_paso_es','Resolver la ambiguedad material antes de Gate2.',
      'downstream_execution_allowed',false
    );
  END IF;

  IF v_decision='NO_MATCH' THEN
    RETURN v_base||jsonb_build_object(
      'status','BLOCKED',
      'paso',v_channel||'_PROFILE_SELECTION_NO_MATCH',
      'decision','NO_MATCH',
      'reason',p_selection_result->>'reason',
      'profile_selection_receipt_sha256',p_selection_result->>'semantic_receipt_sha256',
      'siguiente_paso_es','No ejecutar perfil; registrar la brecha de capacidad o revisar el canal.',
      'downstream_execution_allowed',false
    );
  END IF;

  IF v_decision<>'SELECTED'
     OR nullif(btrim(coalesce(p_selection_result->>'selected_profile_code','')),'') IS NULL
  THEN
    RETURN v_base||jsonb_build_object(
      'status','BLOCKED',
      'paso',v_channel||'_PROFILE_SELECTION_DECISION_INVALID',
      'blocking_code','BLOCK_'||v_channel||'_PROFILE_SELECTION_DECISION_INVALID'
    );
  END IF;

  v_profile:=p_selection_result->>'selected_profile_code';

  SELECT a.estado_operativo
    INTO v_profile_mode
  FROM public.lf_activos a
  JOIN public.lf_profile_selection_registry_v1 r
    ON r.profile_code=a.codigo_activo
   AND r.descriptor_status='CURRENT'
  WHERE a.codigo_activo=v_profile
    AND a.tipo_activo='PERFIL'
    AND a.archived_at IS NULL
    AND nullif(a.metadata->>'canonical_profile_key','') IS NOT NULL
  LIMIT 1;

  IF nullif(v_profile_mode,'') IS NULL THEN
    RETURN v_base||jsonb_build_object(
      'status','BLOCKED',
      'paso',v_channel||'_PROFILE_SELECTION_PROFILE_NOT_CURRENT',
      'blocking_code','BLOCK_'||v_channel||'_PROFILE_SELECTION_PROFILE_NOT_CURRENT',
      'perfil_candidato',v_profile
    );
  END IF;

  v_channel_precondition:=case v_channel
    when 'PRODUCTO' then jsonb_build_object(
      'code','PRODUCTO_PROFILE_ADMINISTRATION',
      'required_before_profile_execution',false,
      'required_before_channel_effect',true,
      'effect_boundary','SEPARATE_GOVERNED_OPERATION'
    )
    when 'PROGRAMACION' then jsonb_build_object(
      'code','PROGRAMACION_PRECHECK_DEFINICION',
      'precondition_required','EXACT_CANONICAL_DEFINITION_REF_AND_CURRENTNESS',
      'if_definition_missing_or_differs','PRODUCTO_PRIMERO',
      'if_definition_current','PROGRAMACION_ADMISION_REQUERIDA',
      'programming_entry_contract','PROGRAMMING_ENTRY_CONTRACT_V1',
      'upstream_required','ANALYSIS_IMPLEMENTATION_PACKAGE_V1',
      'required_before_profile_execution',false,
      'required_before_channel_effect',true,
      'profile_execution_role','READ_ONLY_CHANNEL_ADMINISTRATION'
    )
    else jsonb_build_object(
      'code','OPERACIONES_CAPACIDAD_REQUERIDA',
      'capability_status_required','ACTIVE',
      'actor_scope_authorization_required',true,
      'required_before_profile_execution',false,
      'required_before_channel_effect',true,
      'profile_execution_role','READ_ONLY_CHANNEL_ADMINISTRATION'
    )
  end;

  v_rs:=public.lf_router_resolve_v1(
    p_stage1->>'texto_original',
    v_profile,
    'PROFILE_EXECUTION',
    'PERFIL',
    'ROUTER'
  );

  v_profile_task_intent:=upper(coalesce(p_stage1->>'accion',''));
  v_profile_ig_requirement:=case
    when v_channel='PRODUCTO'
      and v_profile_task_intent='READ_PRODUCT_DEFINITION'
      then 'NOT_REQUIRED_CANONICAL_READ'
    else 'REQUIRED_BY_TASK'
  end;

  IF jsonb_typeof(v_rs#>'{semantic_handoff_v2,router_action_binding}')='object' THEN
    v_profile_action_binding:=
      (v_rs#>'{semantic_handoff_v2,router_action_binding}')
      ||jsonb_build_object(
        'profile_task_intent',v_profile_task_intent,
        'input_governance_requirement',v_profile_ig_requirement,
        'channel',v_channel,
        'channel_precondition',v_channel_precondition,
        'channel_effect_authority',false
      );

    v_profile_action_binding:=v_profile_action_binding||jsonb_build_object(
      'binding_sha256',
      'sha256:'||encode(
        extensions.digest(
          convert_to((v_profile_action_binding-'binding_sha256')::text,'UTF8'),
          'sha256'
        ),
        'hex'
      )
    );

    v_rs:=jsonb_set(
      v_rs,
      '{semantic_handoff_v2,router_action_binding}',
      v_profile_action_binding,
      true
    );
  END IF;

  IF v_rs->>'blocking_code'<>'BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED'
     OR v_rs#>>'{semantic_handoff_v2,schema_version}'<>'LF_ROUTER_SEMANTIC_REQUEST_V1'
     OR v_rs#>>'{semantic_handoff_v2,candidate_subjects,0,asset_code}' IS DISTINCT FROM v_profile
  THEN
    RETURN v_base||jsonb_build_object(
      'status','BLOCKED',
      'paso',v_channel||'_GATE2_NO_LISTO',
      'blocking_code','BLOCK_'||v_channel||'_PROFILE_GATE2_NOT_READY',
      'perfil_candidato',v_profile,
      'router_resolve',v_rs,
      'channel_precondition',v_channel_precondition,
      'profile_selection_receipt_sha256',p_selection_result->>'semantic_receipt_sha256',
      'siguiente_paso_es','Bloquear; la seleccion no pudo materializar un Gate2 ligado al perfil elegido.'
    );
  END IF;

  RETURN v_base||jsonb_build_object(
    'status','READY_FOR_GATE2',
    'paso',v_channel||'_GATE2_PERFIL',
    'perfil_candidato',v_profile,
    'perfil_modo',v_profile_mode,
    'profile_selection_result',p_selection_result,
    'profile_selection_validation',v_selection_validation,
    'profile_selection_receipt_sha256',p_selection_result->>'semantic_receipt_sha256',
    'canonical_investigation_owner','SELECTED_PROFILE_READ_ONLY',
    'profile_context_hydrator','public.lf_profile_execution_channel_context_v1',
    'channel_precondition',v_channel_precondition,
    'channel_precondition_enforcement','BEFORE_CHANNEL_EFFECT_NOT_BEFORE_READ_ONLY_PROFILE_ADMINISTRATION',
    'gate2_request',v_rs->'semantic_handoff_v2',
    'gate2_result_contract','LF_ROUTER_SEMANTIC_RESULT_V1',
    'gate2_result_deriver','public.lf_router_profile_gate2_result_from_selection_v1',
    'after_gate2_handoff_builder','public.lf_router_profile_execution_handoff_v1',
    'gate2_pass_entrypoint','public.lf_router_pipeline_context_profile_admit_v2',
    'siguiente_operacion',jsonb_build_object(
      'operation_code','EJECUCION_PERFIL_LF',
      'execution_owner','SELECTED_PROFILE',
      'context_hydrator','public.lf_profile_execution_channel_context_v1',
      'router_reentry_before_execution',false,
      'return_to_router_after_profile_result',true,
      'effect_authority',false
    ),
    'motivo_es','La seleccion semantica eligio un perfil CURRENT para administrar el canal en solo lectura; las precondiciones del canal siguen siendo obligatorias antes de cualquier efecto.',
    'siguiente_paso_es','Resolver Gate2 para EJECUCION_PERFIL_LF; cualquier efecto posterior debe satisfacer la precondicion del canal y su operacion gobernada.',
    'downstream_execution_allowed',false
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_profile_gate2_result_from_selection_v1(p_gate2_request jsonb, p_profile_selection_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE
  v_profile text;
  v_body jsonb;
  v_result jsonb;
  v_receipt text;
  v_validation jsonb;
BEGIN
  IF jsonb_typeof(p_gate2_request)<>'object'
     OR jsonb_typeof(p_profile_selection_result)<>'object'
     OR p_gate2_request->>'schema_version'<>'LF_ROUTER_SEMANTIC_REQUEST_V1'
     OR p_profile_selection_result->>'schema_version'<>'LF_PROFILE_SELECTOR_SEMANTIC_RESULT_V1'
     OR p_profile_selection_result->>'decision'<>'SELECTED'
  THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_GATE2_DERIVATION_INPUT_INVALID'
    );
  END IF;

  v_profile:=nullif(btrim(coalesce(
    p_profile_selection_result->>'selected_profile_code',''
  )),'');

  IF v_profile IS NULL
     OR jsonb_array_length(coalesce(
       p_gate2_request->'candidate_subjects','[]'::jsonb
     ))<>1
     OR p_gate2_request#>>'{candidate_subjects,0,asset_code}'
          IS DISTINCT FROM v_profile
     OR p_gate2_request#>>'{candidate_subjects,0,asset_type}'
          IS DISTINCT FROM 'PERFIL'
  THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_GATE2_DERIVATION_TARGET_MISMATCH',
      'selected_profile_code',v_profile
    );
  END IF;

  v_body:=jsonb_build_object(
    'schema_version','LF_ROUTER_SEMANTIC_RESULT_V1',
    'request_sha256',p_gate2_request->>'request_sha256',
    'decision','RESOLVED',
    'positive_target_refs',jsonb_build_array(v_profile),
    'excluded_target_refs',coalesce(
      p_gate2_request->'excluded_target_refs','[]'::jsonb
    ),
    'allowed_scope',coalesce(
      p_gate2_request->'allowed_scope',jsonb_build_array(v_profile)
    ),
    'forbidden_scope',coalesce(
      p_gate2_request->'forbidden_scope','[]'::jsonb
    ),
    'conditions',coalesce(
      p_gate2_request->'conditions','[]'::jsonb
    ),
    'material_ambiguities','[]'::jsonb,
    'clarification_question',null
  );

  v_receipt:=encode(
    extensions.digest(convert_to(v_body::text,'UTF8'),'sha256'),
    'hex'
  );

  v_result:=v_body||jsonb_build_object(
    'semantic_receipt_sha256',v_receipt
  );

  v_validation:=public.lf_router_semantic_resume_validate_v1(
    p_gate2_request,v_result
  );

  IF v_validation->>'status'<>'VALID'
     OR coalesce((v_validation->>'router_resume_allowed')::boolean,false)
        IS NOT TRUE
  THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_PROFILE_GATE2_DERIVATION_VALIDATION_FAILED',
      'validation',v_validation
    );
  END IF;

  RETURN jsonb_build_object(
    'status','READY',
    'derivation_mode','DETERMINISTIC_FROM_VALIDATED_PROFILE_SELECTION',
    'second_model_call_required',false,
    'gate2_result',v_result,
    'validation',v_validation
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_route_transition_resolve_v1(p_route_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_step text;
  v_channel text;
  v_transition_code text;
  v_transition_class text;
  v_next_step text;
BEGIN
  IF p_route_result IS NULL
     OR jsonb_typeof(p_route_result)<>'object'
     OR p_route_result->>'schema_version'<>'LF_ROUTER_ROUTE_V1'
     OR p_route_result->>'router'<>'ACT-0001'
  THEN
    RETURN jsonb_build_object(
      'status','BLOCKED',
      'blocking_code','BLOCK_ROUTER_ROUTE_RESULT_INVALID',
      'schema_version','LF_ROUTER_NEXT_TRANSITION_V1'
    );
  END IF;

  v_step:=nullif(btrim(coalesce(p_route_result->>'paso','')),'');
  v_channel:=nullif(btrim(coalesce(p_route_result->>'canal_candidato','')),'');

  CASE v_step
    WHEN 'PRODUCTO_PROFILE_SELECTION_REQUIRED' THEN
      v_transition_code:='PROFILE_SELECTION_REQUIRED';
      v_transition_class:='CONTINUE';
      v_next_step:='profile_semantic_selection';
    WHEN 'PROGRAMACION_PROFILE_SELECTION_REQUIRED' THEN
      v_transition_code:='PROFILE_SELECTION_REQUIRED';
      v_transition_class:='CONTINUE';
      v_next_step:='profile_semantic_selection';
    WHEN 'OPERACIONES_PROFILE_SELECTION_REQUIRED' THEN
      v_transition_code:='PROFILE_SELECTION_REQUIRED';
      v_transition_class:='CONTINUE';
      v_next_step:='profile_semantic_selection';
    WHEN 'DIRECT_ANSWER' THEN
      v_transition_code:='DIRECT_RESULT';
      v_transition_class:='TERMINAL';
      v_next_step:='result_direct';
    WHEN 'ASK_USER' THEN
      v_transition_code:='CLARIFICATION_REQUIRED';
      v_transition_class:='WAIT_USER';
      v_next_step:='clarification';
    WHEN 'MULTINEGOCIO_PENDIENTE' THEN
      v_transition_code:='BUSINESS_AUTHORITY_REQUIRED';
      v_transition_class:='WAIT_GOVERNANCE';
      v_next_step:='business_authority';
    WHEN 'NEGOCIO_NO_HABILITADO' THEN
      v_transition_code:='BUSINESS_NOT_ENABLED';
      v_transition_class:='BLOCKED';
      v_next_step:='blocked_business';
    WHEN 'PROPUESTA_PERFIL' THEN
      v_transition_code:='PROFILE_PROPOSAL_REQUIRED';
      v_transition_class:='CONTINUE';
      v_next_step:='profile_proposal';
    WHEN 'CANDIDATO_UNICO' THEN
      v_transition_code:='IDENTITY_CONFIRMATION_REQUIRED';
      v_transition_class:='CONTINUE';
      v_next_step:='identity_confirmation';
    WHEN 'ELEGIR_O_PROFUNDIZAR' THEN
      v_transition_code:='CANDIDATE_DISAMBIGUATION_REQUIRED';
      v_transition_class:='CONTINUE';
      v_next_step:='candidate_disambiguation';
    WHEN 'NIVEL_2_CONSENTIMIENTO' THEN
      v_transition_code:='LEVEL2_CONSENT_REQUIRED';
      v_transition_class:='WAIT_USER';
      v_next_step:='level2_consent';
    WHEN 'NIVEL_2_RESULTADO' THEN
      v_transition_code:='LEVEL2_RESULT_READY';
      v_transition_class:='CONTINUE';
      v_next_step:='level2_result';
    WHEN 'INVALID_STAGE1_V2' THEN
      v_transition_code:='INVALID_STAGE1_BLOCKED';
      v_transition_class:='BLOCKED';
      v_next_step:='blocked_invalid_stage1';
    WHEN 'INVALID_STAGE1' THEN
      v_transition_code:='INVALID_STAGE1_BLOCKED';
      v_transition_class:='BLOCKED';
      v_next_step:='blocked_invalid_stage1';
    WHEN 'SYSTEM_NOT_SUPPORTED' THEN
      v_transition_code:='LEGACY_ROUTE_FORBIDDEN';
      v_transition_class:='BLOCKED';
      v_next_step:='blocked_legacy_route';
    WHEN 'DISPATCHED' THEN
      v_transition_code:='LEGACY_ROUTE_FORBIDDEN';
      v_transition_class:='BLOCKED';
      v_next_step:='blocked_legacy_route';
    ELSE
      RETURN jsonb_build_object(
        'status','BLOCKED',
        'blocking_code','BLOCK_ROUTER_ROUTE_STEP_UNMAPPED',
        'schema_version','LF_ROUTER_NEXT_TRANSITION_V1',
        'route_step',v_step
      );
  END CASE;

  RETURN jsonb_build_object(
    'status','RESOLVED',
    'schema_version','LF_ROUTER_NEXT_TRANSITION_V1',
    'router','ACT-0001',
    'route_step',v_step,
    'channel',v_channel,
    'transition_code',v_transition_code,
    'transition_class',v_transition_class,
    'next_step',v_next_step,
    'caller_selects_next_step',false,
    'effect_authority',false
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_route_v1(p_stage1 jsonb, p_caller jsonb DEFAULT '{}'::jsonb, p_nivel2_consentido boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_rs jsonb;
  v jsonb;
  v_formas text[];
  v_hint text;
  v_cands jsonb;
  v_n int;
  v_l2 jsonb;
  v_d jsonb;
  v_schema text;
  v_channel text;
  v_business text;
  v_scope jsonb;
  v_is_v2 boolean := false;
  v_base jsonb;
  v_profile_selection_request jsonb;
BEGIN
  v_schema := p_stage1->>'schema_version';
  v_is_v2 := v_schema='LF_ROUTER_STAGE1_V2';

  IF v_is_v2 THEN
    v := public.lf_router_stage1_validate_v2(p_stage1);
    IF v->>'valid'='true' AND jsonb_typeof(v->'effective_stage1')='object' THEN
      p_stage1:=v->'effective_stage1';
    END IF;
  ELSE
    v := public.lf_router_stage1_validate_v1(p_stage1);
  END IF;

  v_base := jsonb_build_object(
    'schema_version','LF_ROUTER_ROUTE_V1',
    'router','ACT-0001',
    'stage1_schema_version',v_schema,
    'downstream_execution_allowed',false
  );

  IF (v->>'valid')::boolean IS NOT TRUE THEN
    RETURN v_base || jsonb_build_object(
      'paso',CASE WHEN v_is_v2 THEN 'INVALID_STAGE1_V2' ELSE 'INVALID_STAGE1' END,
      'codigos',v->'codes',
      'motivo_es','La salida de la etapa 1 no cumple el contrato.',
      'siguiente_paso_es','Rehacer la etapa 1 corrigiendo los codigos indicados.'
    );
  END IF;

  IF (p_stage1->>'es_operacion')::boolean IS FALSE THEN
    RETURN v_base || jsonb_build_object(
      'paso','DIRECT_ANSWER',
      'motivo_es','No es una operacion: se responde sin inventario.',
      'siguiente_paso_es','Responder directamente al usuario.'
    );
  END IF;

  IF (p_stage1->>'ambiguo')::boolean IS TRUE THEN
    RETURN v_base || jsonb_build_object(
      'paso','ASK_USER',
      'pregunta_usuario',p_stage1->'pregunta_usuario',
      'alternativas',p_stage1->'alternativas',
      'motivo_es','La solicitud tiene mas de una lectura posible.',
      'siguiente_paso_es','Hacer esa unica pregunta y repetir la etapa 1.'
    );
  END IF;

  IF v_is_v2 THEN
    v_channel := nullif(p_stage1->>'canal_candidato','');
    v_business := nullif(p_stage1->>'negocio_codigo','');
    v_scope := p_stage1->'alcance';

    v_base := v_base || jsonb_build_object(
      'canal_candidato',v_channel,
      'negocio_codigo',v_business,
      'alcance',v_scope
    );

    IF jsonb_array_length(coalesce(p_stage1->'negocios_afectados','[]'::jsonb))>0 THEN
      RETURN v_base || jsonb_build_object(
        'paso','MULTINEGOCIO_PENDIENTE',
        'negocios_afectados',p_stage1->'negocios_afectados',
        'motivo_es','Solicitud multinegocio requiere validacion de autoridad por separado.',
        'siguiente_paso_es','Resolver autoridad por negocio antes de habilitar otras operaciones.'
      );
    END IF;

    IF NOT EXISTS (SELECT 1 FROM public.lf_router_business_catalog_v1 b WHERE b.business_code=v_business AND b.status='ENABLED')
       OR (v_business='SALY' AND v_channel<>'PRODUCTO') THEN
      RETURN v_base || jsonb_build_object(
        'paso','NEGOCIO_NO_HABILITADO',
        'motivo_es','Negocio o canal no habilitado para esta ruta.',
        'siguiente_paso_es','No despachar; otros negocios se habilitan en una fase separada.'
      );
    END IF;

    IF v_channel='PROGRAMACION' THEN
      v_profile_selection_request:=
        public.lf_profile_selector_semantic_prepare_v2(p_stage1->>'texto_original', v_channel, CASE
          WHEN nullif(btrim(coalesce(p_stage1#>>'{alcance,source_execution_id}','')),'') IS NOT NULL
          THEN jsonb_build_object('source_execution_id',p_stage1#>>'{alcance,source_execution_id}')
          ELSE NULL::jsonb
        END, p_stage1);

      RETURN v_base || jsonb_build_object(
        'paso','PROGRAMACION_PROFILE_SELECTION_REQUIRED',
        'router_work_mode','DERIVATION_ONLY',
        'channel_precondition',jsonb_build_object(
          'code','PROGRAMACION_PRECHECK_DEFINICION',
          'precondicion_requerida','EXACT_CANONICAL_DEFINITION_REF_AND_CURRENTNESS',
          'si_definicion_falta_o_difiere','PRODUCTO_PRIMERO',
          'si_definicion_vigente','PROGRAMACION_ADMISION_REQUERIDA',
          'contrato_entrada_despues_precheck','PROGRAMMING_ENTRY_CONTRACT_V1',
          'upstream_requerido_despues_precheck','ANALYSIS_IMPLEMENTATION_PACKAGE_V1',
          'alcance_requiere_ready',v_scope IS NOT NULL,
          'required_before_channel_effect',true,
          'profile_execution_role','READ_ONLY_CHANNEL_ADMINISTRATION'
        ),
        'canonical_investigation_owner','SELECTED_PROFILE_READ_ONLY',
        'profile_context_hydrator','public.lf_profile_execution_channel_context_v1',
        'profile_selection_request',v_profile_selection_request,
        'profile_selection_result_contract','LF_PROFILE_SELECTOR_SEMANTIC_RESULT_V1',
        'profile_selection_consumer','public.lf_profile_selector_semantic_consume_raw_v1',
        'profile_selection_resume_entrypoint','public.lf_router_profile_after_selection_raw_v1',
        'profile_selection_candidate_count',
          (v_profile_selection_request->>'catalog_profile_count')::integer,
        'gate2_after_profile_selection',true,
        'gate2_authorizes_profile_effects',false,
        'motivo_es','Programacion se administra por perfiles. El perfil puede investigar en solo lectura; definicion/currentness y PG-01 siguen siendo obligatorios antes de cualquier efecto tecnico.',
        'siguiente_paso_es','Seleccionar perfil CURRENT, resolver Gate2 para administracion READ_ONLY y exigir la precondicion de Programacion antes de implementar/probar/desplegar.',
        'downstream_execution_allowed',false
      );
    END IF;

    IF v_channel='OPERACIONES' THEN
      v_profile_selection_request:=
        public.lf_profile_selector_semantic_prepare_v2(p_stage1->>'texto_original', v_channel, CASE
          WHEN nullif(btrim(coalesce(p_stage1#>>'{alcance,source_execution_id}','')),'') IS NOT NULL
          THEN jsonb_build_object('source_execution_id',p_stage1#>>'{alcance,source_execution_id}')
          ELSE NULL::jsonb
        END, p_stage1);

      RETURN v_base || jsonb_build_object(
        'paso','OPERACIONES_PROFILE_SELECTION_REQUIRED',
        'router_work_mode','DERIVATION_ONLY',
        'channel_precondition',jsonb_build_object(
          'code','OPERACIONES_CAPACIDAD_REQUERIDA',
          'capability_hint_candidato',nullif(p_stage1->>'capability_hint',''),
          'capability_hint_autoridad','CANDIDATE_ONLY',
          'alcance_requiere_autorizacion',v_scope IS NOT NULL,
          'capability_status_required','ACTIVE',
          'actor_scope_authorization_required',true,
          'required_before_channel_effect',true,
          'profile_execution_role','READ_ONLY_CHANNEL_ADMINISTRATION'
        ),
        'canonical_investigation_owner','SELECTED_PROFILE_READ_ONLY',
        'profile_context_hydrator','public.lf_profile_execution_channel_context_v1',
        'profile_selection_request',v_profile_selection_request,
        'profile_selection_result_contract','LF_PROFILE_SELECTOR_SEMANTIC_RESULT_V1',
        'profile_selection_consumer','public.lf_profile_selector_semantic_consume_raw_v1',
        'profile_selection_resume_entrypoint','public.lf_router_profile_after_selection_raw_v1',
        'profile_selection_candidate_count',
          (v_profile_selection_request->>'catalog_profile_count')::integer,
        'gate2_after_profile_selection',true,
        'gate2_authorizes_profile_effects',false,
        'motivo_es','Operaciones se administra por perfiles. Gate2 autoriza solo la investigacion del perfil; la capacidad ACTIVE y el alcance del actor siguen siendo obligatorios antes de ejecutar una operacion.',
        'siguiente_paso_es','Seleccionar perfil CURRENT y resolver Gate2 READ_ONLY; cualquier efecto operativo exige capacidad/actor/alcance autorizados.',
        'downstream_execution_allowed',false
      );
    END IF;


    IF v_channel='PRODUCTO' THEN
      v_profile_selection_request:=
        public.lf_profile_selector_semantic_prepare_v2(p_stage1->>'texto_original', v_channel, CASE
          WHEN nullif(btrim(coalesce(p_stage1#>>'{alcance,source_execution_id}','')),'') IS NOT NULL
          THEN jsonb_build_object('source_execution_id',p_stage1#>>'{alcance,source_execution_id}')
          ELSE NULL::jsonb
        END, p_stage1);

      RETURN v_base||jsonb_build_object(
        'paso','PRODUCTO_PROFILE_SELECTION_REQUIRED',
        'router_work_mode','DERIVATION_ONLY',
        'canonical_investigation_owner','SELECTED_PROFILE_READ_ONLY',
        'profile_context_hydrator','public.lf_profile_execution_channel_context_v1',
        'profile_selection_request',v_profile_selection_request,
        'profile_selection_result_contract','LF_PROFILE_SELECTOR_SEMANTIC_RESULT_V1',
        'profile_selection_consumer','public.lf_profile_selector_semantic_consume_raw_v1',
        'profile_selection_resume_entrypoint','public.lf_router_profile_after_selection_raw_v1',
        'profile_selection_candidate_count',
          (v_profile_selection_request->>'catalog_profile_count')::integer,
        'gate2_after_profile_selection',true,
        'motivo_es','ACT-0001 clasifica y deriva. El perfil seleccionado investiga la fuente canonica en solo lectura.',
        'siguiente_paso_es','Seleccionar un perfil CURRENT y derivar investigacion READ_ONLY; cualquier cambio posterior usa una operacion gobernada separada.',
        'downstream_execution_allowed',false
      );
    END IF;




    -- If no exact aggregate product context is available, preserve the bounded
    -- canonical search fallback. target_type never narrows the search by itself.
    v_hint := NULL;
  ELSE
    -- Legacy V1 compatibility only. V2 never reads or emits this field.
    IF p_stage1->>'sistema'<>'LF' THEN
      RETURN v_base || jsonb_build_object(
        'paso','SYSTEM_NOT_SUPPORTED',
        'sistema',p_stage1->'sistema',
        'motivo_es','El contrato V1 heredado solo atiende LF.',
        'siguiente_paso_es','Informar al usuario; no despachar.'
      );
    END IF;

    v_hint := nullif(p_stage1->>'capability_hint','');
    IF v_hint IS NOT NULL THEN
      v_d := public.lf_router_dispatch_v1(
        p_stage1->>'texto_original',
        v_hint,
        coalesce(p_caller,'{}'::jsonb)
      );
      RETURN v_base || jsonb_build_object(
        'paso','DISPATCHED',
        'despacho',v_d,
        'motivo_es','Se conserva el despacho del contrato V1 heredado.',
        'siguiente_paso_es','Seguir el resultado del despacho.'
      );
    END IF;
  END IF;

  IF coalesce(p_stage1->>'accion','') ~* '(cambi|modific|actualiz|edit|correg|renombr|update|change|modify|fix|rename)' THEN
    v_rs := public.lf_router_resolve_v1(p_stage1->>'texto_original');
    IF v_rs->>'subject_binding_state'='RESOLVED'
       AND jsonb_array_length(coalesce(v_rs->'executor_candidates','[]'::jsonb))>0
       AND v_rs->>'blocking_code'='BLOCK_EXECUTOR_CAPABILITY_UNATTESTED' THEN
      RETURN v_base || jsonb_build_object(
        'paso','PROPUESTA_PERFIL',
        'sujeto',v_rs->'subject_candidates',
        'perfil_candidato',v_rs#>'{executor_candidates,0}',
        'modo','PROPUESTA_SOLO_LECTURA',
        'instruccion_literal',p_stage1->>'texto_original',
        'router_resolve',jsonb_build_object(
          'status',v_rs->>'status',
          'blocking_code',v_rs->>'blocking_code',
          'semantic_gap_code',v_rs->>'semantic_gap_code',
          'request_sha256',v_rs->>'request_sha256'
        ),
        'siguiente_operacion',jsonb_build_object(
          'operation_code','EJECUCION_PERFIL_LF',
          'entrypoint','ROUTER_ONLY',
          'executor_mode','GPT_NATIVE',
          'read_only',true,
          'no_write',true
        ),
        'motivo_es','El sujeto esta resuelto y el perfil candidato solo puede trabajar en propuesta.',
        'siguiente_paso_es','Trabajar la propuesta y volver al Router para cualquier efecto.'
      );
    END IF;
  END IF;

  SELECT array_agg(e#>>'{}')
  INTO v_formas
  FROM jsonb_array_elements(p_stage1->'formas_busqueda') e;

  SELECT coalesce(
    jsonb_agg(
      x ORDER BY
      (x->>'exacto')::boolean DESC,
      (x->>'cobertura')::numeric DESC,
      (x->>'apariciones')::int DESC,
      (x->>'mejor_posicion')::int ASC,
      x->>'codigo'
    ),
    '[]'::jsonb
  )
  INTO v_cands
  FROM (
    SELECT jsonb_build_object(
      'origen',min(c->>'origen'),
      'codigo',c->>'codigo',
      'tipo',min(c->>'tipo'),
      'titulo',min(c->>'titulo'),
      'exacto',bool_or((c->>'exacto')::boolean),
      'cobertura',round(max((c->>'coinciden')::numeric/nullif((c->>'de')::numeric,0)),2),
      'apariciones',count(*),
      'mejor_posicion',min(pos)
    ) AS x
    FROM unnest(v_formas) f,
         LATERAL jsonb_array_elements(public.lf_router_search_v1(f,5)->'candidatos')
           WITH ORDINALITY AS t(c,pos)
    GROUP BY c->>'codigo'
  ) s;

  v_n := jsonb_array_length(v_cands);
  IF v_n=1 OR (
    v_n>1
    AND (v_cands->0->>'exacto')::boolean IS TRUE
    AND (v_cands->1->>'exacto')::boolean IS NOT TRUE
  ) THEN
    RETURN v_base || jsonb_build_object(
      'paso','CANDIDATO_UNICO',
      'candidatos',jsonb_build_array(v_cands->0),
      'motivo_es','El nivel 1 dio un candidato unico o exacto. Es una pista, no autoridad.',
      'siguiente_paso_es','Confirmar identidad y continuar por la autoridad correspondiente.'
    );
  ELSIF v_n>1 THEN
    RETURN v_base || jsonb_build_object(
      'paso','ELEGIR_O_PROFUNDIZAR',
      'candidatos',v_cands,
      'sondeo_sugerido',jsonb_build_object(
        'leer_juntos',(
          SELECT jsonb_agg(x->>'codigo')
          FROM (SELECT x FROM jsonb_array_elements(v_cands) x LIMIT 3) t
        ),
        'max_sondeos_por_duda',3,
        'cuarto_sondeo_requiere_autorizacion_del_propietario',true,
        'solo_lectura',true
      ),
      'motivo_es','El nivel 1 dio varios candidatos.',
      'siguiente_paso_es','Elegir con evidencia acotada; preguntar solo si persiste ambiguedad material.'
    );
  END IF;

  IF NOT coalesce(p_nivel2_consentido,false) THEN
    RETURN v_base || jsonb_build_object(
      'paso','NIVEL_2_CONSENTIMIENTO',
      'candidatos','[]'::jsonb,
      'pregunta_usuario','Busque en el inventario y no lo encuentro. ¿Busco fuera del inventario (repo y tablas, solo lectura)?',
      'motivo_es','El nivel 1 no dio candidatos.',
      'siguiente_paso_es','Pedir consentimiento antes del nivel 2.'
    );
  END IF;

  SELECT coalesce(
    jsonb_agg(x ORDER BY (x->>'coinciden')::int DESC,x->>'ref'),
    '[]'::jsonb
  )
  INTO v_l2
  FROM (
    SELECT DISTINCT ON (c->>'ref') c AS x
    FROM unnest(v_formas) f,
         LATERAL jsonb_array_elements(public.lf_router_search_nivel2_v1(f,5)->'candidatos') c
    ORDER BY c->>'ref',(c->>'coinciden')::int DESC
  ) d;

  RETURN v_base || jsonb_build_object(
    'paso','NIVEL_2_RESULTADO',
    'resultado',CASE
      WHEN jsonb_array_length(v_l2)>0 THEN 'ENCONTRADO_FUERA_DE_INVENTARIO'
      ELSE 'NO_ENCONTRADO_EN_INDICE'
    END,
    'candidatos',(
      SELECT coalesce(jsonb_agg(x),'[]'::jsonb)
      FROM (SELECT x FROM jsonb_array_elements(v_l2) x LIMIT 5) t
    ),
    'downstream_execution_allowed',false
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_semantic_resume_validate_v1(p_request jsonb, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
 c jsonb:='[]'::jsonb; bad int:=0; h text; cur text; ok boolean:=true; d text;
BEGIN
 IF jsonb_typeof(p_request)<>'object' OR jsonb_typeof(p_result)<>'object' THEN ok:=false; END IF;
 IF ok AND (NOT(p_request ?& ARRAY['schema_version','router','literal_request','request_sha256','reference_kind',
   'candidate_subjects','positive_target_refs','excluded_target_refs','allowed_scope','forbidden_scope','conditions','source_currentness'])
   OR NOT(p_result ?& ARRAY['schema_version','request_sha256','decision','positive_target_refs','excluded_target_refs',
   'allowed_scope','forbidden_scope','conditions','material_ambiguities','clarification_question','semantic_receipt_sha256']))
 THEN ok:=false; END IF;
 IF ok AND (p_request->>'schema_version'<>'LF_ROUTER_SEMANTIC_REQUEST_V1'
   OR p_request->>'router'<>'ACT-0001' OR p_result->>'schema_version'<>'LF_ROUTER_SEMANTIC_RESULT_V1') THEN ok:=false; END IF;
 IF ok AND (jsonb_typeof(p_request->'candidate_subjects')<>'array'
   OR jsonb_typeof(p_request->'excluded_target_refs')<>'array' OR jsonb_typeof(p_request->'allowed_scope')<>'array'
   OR jsonb_typeof(p_request->'forbidden_scope')<>'array' OR jsonb_typeof(p_request->'conditions')<>'array'
   OR jsonb_typeof(p_request->'source_currentness')<>'object'
   OR jsonb_typeof(p_result->'positive_target_refs')<>'array' OR jsonb_typeof(p_result->'excluded_target_refs')<>'array'
   OR jsonb_typeof(p_result->'allowed_scope')<>'array' OR jsonb_typeof(p_result->'forbidden_scope')<>'array'
   OR jsonb_typeof(p_result->'conditions')<>'array' OR jsonb_typeof(p_result->'material_ambiguities')<>'array') THEN ok:=false; END IF;
 IF ok AND p_result ?| ARRAY['operation_code','action_code','candidate_action_code','router_action_binding','executor','executor_mode','effect_authority','downstream_execution_allowed','route_authority'] THEN ok:=false; END IF;

 IF ok THEN
   h:=encode(extensions.digest(convert_to(coalesce(p_request->>'literal_request',''),'UTF8'),'sha256'),'hex');
   cur:=md5(pg_get_functiondef('public.lf_router_resolve_v1(text,text,text,text,text)'::regprocedure));
   IF p_request->>'request_sha256'<>h OR p_result->>'request_sha256'<>h
      OR p_request#>>'{source_currentness,status}'<>'CURRENT'
      OR p_request#>>'{source_currentness,router_source_md5}'<>cur THEN ok:=false; END IF;
 END IF;

 IF ok THEN
   SELECT coalesce(jsonb_agg(to_jsonb(ref) ORDER BY ord) FILTER(WHERE ref IS NOT NULL),'[]'::jsonb) INTO c
   FROM jsonb_array_elements(p_request->'candidate_subjects') WITH ORDINALITY x(item,ord)
   LEFT JOIN LATERAL (SELECT nullif(coalesce(x.item->>'asset_code',x.item->>'artifact_ref',x.item->>'path',
     x.item->>'screen_code',x.item->>'operation_code',x.item->>'codigo_activo',x.item->>'code',x.item->>'name'),'') ref) r ON true;

   SELECT count(*) INTO bad FROM jsonb_array_elements_text(p_result->'positive_target_refs') z(v)
    WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(c) q(v) WHERE q.v=z.v);
   IF bad>0 THEN ok:=false; END IF;
   SELECT count(*) INTO bad FROM jsonb_array_elements_text(p_result->'allowed_scope') z(v)
    WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(p_request->'allowed_scope') q(v) WHERE q.v=z.v);
   IF bad>0 THEN ok:=false; END IF;
   SELECT count(*) INTO bad FROM jsonb_array_elements_text(p_request->'excluded_target_refs') z(v)
    WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(p_result->'excluded_target_refs') q(v) WHERE q.v=z.v);
   IF bad>0 THEN ok:=false; END IF;
   SELECT count(*) INTO bad FROM jsonb_array_elements_text(p_request->'forbidden_scope') z(v)
    WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements_text(p_result->'forbidden_scope') q(v) WHERE q.v=z.v);
   IF bad>0 THEN ok:=false; END IF;
   SELECT count(*) INTO bad FROM jsonb_array_elements_text(p_result->'positive_target_refs') p(v)
    JOIN jsonb_array_elements_text(p_result->'excluded_target_refs') e(v) ON e.v=p.v;
   IF bad>0 OR NOT((p_result->'conditions') @> (p_request->'conditions')) THEN ok:=false; END IF;
 END IF;

 d:=p_result->>'decision';
 IF ok AND d NOT IN('RESOLVED','CLARIFICATION_REQUIRED','BLOCKED') THEN ok:=false; END IF;
 IF ok AND coalesce(p_result->>'semantic_receipt_sha256','')!~'^[0-9a-f]{64}$' THEN ok:=false; END IF;
 IF ok AND d='CLARIFICATION_REQUIRED' AND nullif(btrim(coalesce(p_result->>'clarification_question','')),'') IS NULL THEN ok:=false; END IF;
 IF ok AND d='RESOLVED' AND jsonb_array_length(p_result->'material_ambiguities')<>0 THEN ok:=false; END IF;

 RETURN jsonb_build_object(
  'schema_version','LF_ROUTER_SEMANTIC_RESUME_VALIDATION_V1',
  'status',CASE WHEN ok THEN 'VALID' ELSE 'BLOCKED' END,
  'router_resume_allowed',(ok AND d='RESOLVED'),'route_authority',false,'effect_authority',false,
  'downstream_execution_allowed',false,'request_sha256',p_request->>'request_sha256',
  'next_action',CASE WHEN NOT ok THEN 'STAY_BLOCKED' WHEN d='RESOLVED' THEN 'ACT0001_REDERIVE_ROUTE_AND_AUTHORITY'
                     WHEN d='CLARIFICATION_REQUIRED' THEN 'CALLER_INTERACTION_REQUIRED' ELSE 'STAY_BLOCKED' END
 );
END
$function$;

CREATE OR REPLACE FUNCTION public.lf_router_stage1_validate_v2(p_stage1 jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_codes text[] := '{}';
  v_es_op jsonb;
  v_amb jsonb;
  v_formas jsonb;
  v_alts jsonb;
  v_corr jsonb;
  v_preg jsonb;
  v_hint jsonb;
  v_scope jsonb;
  v_businesses jsonb;
  v_channel text;
  v_business text;
  v_reason text;
  v_scope_state text;
  v_nformas int := 0;
  v_nalts int := 0;
  v_content_findings jsonb := '[]'::jsonb;
  v_normalized_formas jsonb;
BEGIN
  IF p_stage1 IS NULL OR jsonb_typeof(p_stage1) <> 'object' THEN
    RETURN jsonb_build_object('valid',false,'codes',jsonb_build_array('NOT_AN_OBJECT'));
  END IF;

  IF p_stage1->>'schema_version' IS DISTINCT FROM 'LF_ROUTER_STAGE1_V2' THEN
    v_codes := array_append(v_codes,'BAD_V2_SCHEMA_VERSION');
  END IF;
  IF p_stage1 ? 'sistema' THEN
    v_codes := array_append(v_codes,'CAMPO_LEGACY_SISTEMA_NO_PERMITIDO_EN_V2');
  END IF;
  -- Closed schema: all inputs not declared in the active contract fail closed.
  IF EXISTS (
    SELECT 1 FROM jsonb_object_keys(p_stage1) AS field(field_name)
    WHERE field.field_name <> ALL (ARRAY[
      'schema_version','texto_original','es_operacion','ambiguo',
      'respuesta_directa','sujeto','accion','formas_busqueda',
      'alternativas','correcciones','pregunta_usuario','capability_hint',
      'downstream_execution_allowed','canal_candidato','negocio_codigo',
      'negocios_afectados','razon_seleccion','alcance'
    ]::text[])
  ) THEN
    v_codes := array_append(v_codes,'CAMPO_NO_PERMITIDO_EN_V2');
  END IF;
  IF nullif(btrim(coalesce(p_stage1->>'texto_original','')),'') IS NULL THEN
    v_codes := array_append(v_codes,'ORIGINAL_TEXT_REQUIRED');
  END IF;
  IF p_stage1->'downstream_execution_allowed' IS DISTINCT FROM 'false'::jsonb THEN
    v_codes := array_append(v_codes,'DOWNSTREAM_EXECUTION_MUST_BE_FALSE');
  END IF;

  v_es_op := p_stage1->'es_operacion';
  v_amb := p_stage1->'ambiguo';
  IF jsonb_typeof(v_es_op) IS DISTINCT FROM 'boolean' THEN
    v_codes := array_append(v_codes,'ES_OPERACION_BOOL_REQUIRED');
  END IF;
  IF jsonb_typeof(v_amb) IS DISTINCT FROM 'boolean' THEN
    v_codes := array_append(v_codes,'AMBIGUO_BOOL_REQUIRED');
  END IF;

  v_formas := coalesce(p_stage1->'formas_busqueda','[]'::jsonb);
  IF jsonb_typeof(v_formas) <> 'array' THEN
    v_codes := array_append(v_codes,'FORMAS_BUSQUEDA_INVALID');
    v_formas := '[]'::jsonb;
  ELSIF EXISTS (
    SELECT 1 FROM jsonb_array_elements(v_formas) e
    WHERE jsonb_typeof(e) <> 'string' OR btrim(e#>>'{}')=''
  ) THEN
    v_codes := array_append(v_codes,'FORMAS_BUSQUEDA_INVALID');
    v_formas := '[]'::jsonb;
  END IF;
  v_nformas := jsonb_array_length(v_formas);
  IF v_nformas > 4 THEN
    SELECT coalesce(jsonb_agg(e.value ORDER BY e.ord),'[]'::jsonb)
    INTO v_normalized_formas
    FROM jsonb_array_elements(v_formas) WITH ORDINALITY e(value,ord) WHERE e.ord<=4;
    v_content_findings := v_content_findings||jsonb_build_array(jsonb_build_object(
      'finding_code','TOO_MANY_FORMAS','cause','INPUT_SEARCH_FORMS_EXCEED_CONTRACT',
      'original_count',v_nformas,'retained_count',4,
      'action','TRUNCATE_TO_FIRST_FOUR_PRESERVING_ORDER','continuation_allowed',true,
      'production_authorized',false));
    v_formas:=v_normalized_formas;
    v_nformas:=4;
  END IF;

  v_alts := coalesce(p_stage1->'alternativas','[]'::jsonb);
  IF jsonb_typeof(v_alts) <> 'array' THEN
    v_codes := array_append(v_codes,'ALTERNATIVAS_INVALID');
    v_alts := '[]'::jsonb;
  ELSIF EXISTS (
    SELECT 1 FROM jsonb_array_elements(v_alts) e
    WHERE jsonb_typeof(e) <> 'string' OR btrim(e#>>'{}')=''
  ) THEN
    v_codes := array_append(v_codes,'ALTERNATIVAS_INVALID');
    v_alts := '[]'::jsonb;
  END IF;
  v_nalts := jsonb_array_length(v_alts);
  IF v_nalts > 3 THEN v_codes := array_append(v_codes,'TOO_MANY_ALTERNATIVAS'); END IF;

  v_preg := p_stage1->'pregunta_usuario';
  IF v_preg IS NOT NULL AND jsonb_typeof(v_preg) IS DISTINCT FROM 'null' THEN
    IF jsonb_typeof(v_preg) <> 'string' OR btrim(v_preg#>>'{}')='' THEN
      v_codes := array_append(v_codes,'PREGUNTA_INVALID');
    END IF;
  END IF;

  v_hint := p_stage1->'capability_hint';
  IF v_hint IS NOT NULL AND jsonb_typeof(v_hint) IS DISTINCT FROM 'null' THEN
    IF jsonb_typeof(v_hint) <> 'string' OR (v_hint#>>'{}') !~ '^[A-Z][A-Z0-9_]{2,63}$' THEN
      v_codes := array_append(v_codes,'CAPABILITY_HINT_INVALID');
    END IF;
  END IF;

  v_corr := coalesce(p_stage1->'correcciones','[]'::jsonb);
  IF jsonb_typeof(v_corr) <> 'array' THEN
    v_codes := array_append(v_codes,'CORRECCIONES_INVALID');
  ELSIF EXISTS (
    SELECT 1 FROM jsonb_array_elements(v_corr) e
    WHERE jsonb_typeof(e)<>'object'
       OR jsonb_typeof(e->'de')<>'string'
       OR jsonb_typeof(e->'a')<>'string'
       OR btrim(e->>'de')=''
       OR btrim(e->>'a')=''
       OR lower(btrim(e->>'de'))=lower(btrim(e->>'a'))
  ) THEN
    v_codes := array_append(v_codes,'CORRECCIONES_INVALID');
  END IF;

  v_channel := nullif(btrim(coalesce(p_stage1->>'canal_candidato','')),'');
  v_business := nullif(btrim(coalesce(p_stage1->>'negocio_codigo','')),'');
  v_reason := nullif(btrim(coalesce(p_stage1->>'razon_seleccion','')),'');
  v_scope := p_stage1->'alcance';
  v_businesses := coalesce(p_stage1->'negocios_afectados','[]'::jsonb);

  IF jsonb_typeof(v_businesses) <> 'array' THEN
    v_codes := array_append(v_codes,'NEGOCIOS_AFECTADOS_INVALIDOS');
    v_businesses := '[]'::jsonb;
  ELSE
    IF EXISTS (
      SELECT 1 FROM jsonb_array_elements(v_businesses) e
      WHERE jsonb_typeof(e)<>'string' OR NOT EXISTS (SELECT 1 FROM public.lf_router_business_catalog_v1 b WHERE b.business_code=(e#>>'{}'))
    ) THEN
      v_codes := array_append(v_codes,'NEGOCIOS_AFECTADOS_INVALIDOS');
      v_businesses := '[]'::jsonb;
    ELSIF (
      SELECT count(*) FROM jsonb_array_elements(v_businesses)
    ) <> (
      SELECT count(DISTINCT e#>>'{}') FROM jsonb_array_elements(v_businesses) e
    ) THEN
      v_codes := array_append(v_codes,'NEGOCIOS_AFECTADOS_INVALIDOS');
      v_businesses := '[]'::jsonb;
    END IF;
  END IF;

  IF v_scope IS NOT NULL AND jsonb_typeof(v_scope) IS DISTINCT FROM 'null' THEN
    IF jsonb_typeof(v_scope) <> 'object' THEN
      v_codes := array_append(v_codes,'ALCANCE_INVALID');
    ELSE
      IF coalesce(v_scope->>'target_type','') !~ '^[A-Z][A-Z0-9_]{1,63}$' THEN
        v_codes := array_append(v_codes,'ALCANCE_TIPO_INVALIDO');
      END IF;
      IF v_scope ? 'target_hint'
         AND jsonb_typeof(v_scope->'target_hint') IS DISTINCT FROM 'null'
         AND (jsonb_typeof(v_scope->'target_hint')<>'string' OR btrim(v_scope->>'target_hint')='') THEN
        v_codes := array_append(v_codes,'ALCANCE_PISTA_INVALIDA');
      END IF;
      v_scope_state := coalesce(v_scope->>'resolution_status','UNRESOLVED');
      IF v_scope_state NOT IN ('NOT_REQUIRED','UNRESOLVED','MULTIPLE_MATCHES') THEN
        v_codes := array_append(v_codes,'ALCANCE_ESTADO_NO_PERMITIDO_EN_STAGE1');
      END IF;
      IF nullif(v_scope->>'target_ref','') IS NOT NULL OR v_scope->'verified'='true'::jsonb THEN
        v_codes := array_append(v_codes,'ALCANCE_NO_PUEDE_CERTIFICARSE_EN_STAGE1');
      END IF;
    END IF;
  END IF;

  IF v_es_op='false'::jsonb THEN
    IF p_stage1->'respuesta_directa' IS DISTINCT FROM 'true'::jsonb THEN
      v_codes := array_append(v_codes,'NON_OPERATION_REQUIRES_DIRECT_ANSWER');
    END IF;
    IF v_nformas>0 OR (v_hint IS NOT NULL AND jsonb_typeof(v_hint) IS DISTINCT FROM 'null') THEN
      v_codes := array_append(v_codes,'NON_OPERATION_MUST_NOT_SEARCH');
    END IF;
    IF v_channel IS NOT NULL OR v_business IS NOT NULL THEN
      v_codes := array_append(v_codes,'NO_OPERACION_NO_TIENE_RUTA');
    END IF;
    IF jsonb_array_length(v_businesses)>0 THEN
      v_codes := array_append(v_codes,'NO_OPERACION_NO_TIENE_NEGOCIOS');
    END IF;
    IF v_scope IS NOT NULL AND jsonb_typeof(v_scope) IS DISTINCT FROM 'null' THEN
      v_codes := array_append(v_codes,'NO_OPERACION_NO_TIENE_ALCANCE');
    END IF;
  ELSIF v_es_op='true'::jsonb THEN
    IF p_stage1->'respuesta_directa'='true'::jsonb THEN
      v_codes := array_append(v_codes,'OPERATION_CANNOT_BE_DIRECT_ANSWER');
    END IF;
    IF NOT (
      nullif(btrim(coalesce(p_stage1->>'sujeto','')),'') IS NOT NULL
      OR nullif(btrim(coalesce(p_stage1->>'accion','')),'') IS NOT NULL
    ) THEN
      v_codes := array_append(v_codes,'SUBJECT_OR_ACTION_REQUIRED');
    END IF;
    IF v_nformas=0 THEN v_codes := array_append(v_codes,'FORMAS_BUSQUEDA_REQUIRED'); END IF;

    IF v_channel IS NULL OR v_channel NOT IN ('PRODUCTO','PROGRAMACION','OPERACIONES') THEN
      v_codes := array_append(v_codes,'CANAL_NO_RECONOCIDO');
    END IF;

    IF v_reason IS NULL THEN v_codes := array_append(v_codes,'RAZON_SELECCION_REQUERIDA'); END IF;
    IF v_business IS NULL AND jsonb_array_length(v_businesses)=0 THEN
      v_codes := array_append(v_codes,'NEGOCIO_REQUERIDO_EN_V2');
    END IF;
    IF v_business IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.lf_router_business_catalog_v1 b WHERE b.business_code=v_business) THEN
      v_codes := array_append(v_codes,'NEGOCIO_CODIGO_INVALIDO');
    END IF;
    IF jsonb_array_length(v_businesses)>0 AND (v_business IS NOT NULL OR jsonb_array_length(v_businesses)<2) THEN
      v_codes := array_append(v_codes,'MULTINEGOCIO_INCONSISTENTE');
    END IF;
  END IF;

  IF v_amb='true'::jsonb AND NOT (
    v_nalts BETWEEN 2 AND 3
    AND jsonb_typeof(v_preg)='string'
    AND btrim(v_preg#>>'{}')<>''
  ) THEN
    v_codes := array_append(v_codes,'AMBIGUOUS_REQUIRES_ALTERNATIVES_AND_ONE_QUESTION');
  END IF;
  IF v_amb='false'::jsonb AND v_nalts>0 THEN
    v_codes := array_append(v_codes,'ALTERNATIVES_WITHOUT_AMBIGUITY');
  END IF;

  SELECT coalesce(array_agg(DISTINCT c ORDER BY c),'{}') INTO v_codes FROM unnest(v_codes) c;
  RETURN jsonb_build_object('valid',cardinality(v_codes)=0,'codes',to_jsonb(v_codes),
     'content_findings',v_content_findings,
     'effective_stage1', CASE WHEN jsonb_array_length(v_content_findings)>0
       THEN jsonb_set(p_stage1,'{formas_busqueda}',v_formas) ELSE p_stage1 END);
END
$function$;

SET check_function_bodies=on;
DO $verify$ BEGIN
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_parse_semantic_judge_output_v1') IS DISTINCT FROM 'a4359bdd780a3c7f0a63024b475a82a5' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_parse_semantic_judge_output_v1'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_profile_selector_semantic_consume_raw_v1') IS DISTINCT FROM '94ad81b357882a19c92a0bcac8febe5e' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_profile_selector_semantic_consume_raw_v1'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_profile_selector_semantic_finalize_v1') IS DISTINCT FROM '4e5e30b1935741bf52e6c6d363820856' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_profile_selector_semantic_finalize_v1'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_profile_selector_semantic_prepare_v2') IS DISTINCT FROM '5db387f11a2519c57f789d7c63fa9fb5' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_profile_selector_semantic_prepare_v2'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_profile_selector_semantic_validate_v1') IS DISTINCT FROM '2be57e3f7147b7f2feda1a634fc08440' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_profile_selector_semantic_validate_v1'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_router_pipeline_context_begin_v2') IS DISTINCT FROM 'f689a5982978988b5a02baa262bedcbf' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_router_pipeline_context_begin_v2'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_router_pipeline_context_profile_semantic_prepare_v2') IS DISTINCT FROM '4dc8fe063762616985d51a7d6954fa15' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_router_pipeline_context_profile_semantic_prepare_v2'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_router_pipeline_context_profile_semantic_submit_v2') IS DISTINCT FROM 'ed882ae63da334294ea4a1bd275ff280' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_router_pipeline_context_profile_semantic_submit_v2'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_router_pipeline_context_stage1_submit_v2') IS DISTINCT FROM 'a5a022606429e25801f0f2729e149e4c' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_router_pipeline_context_stage1_submit_v2'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_router_profile_after_selection_v1') IS DISTINCT FROM 'fd8ee08cf8be636537fc4e4749d55631' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_router_profile_after_selection_v1'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_router_profile_gate2_result_from_selection_v1') IS DISTINCT FROM 'a0f91145ce8491eba282262052b81211' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_router_profile_gate2_result_from_selection_v1'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_router_route_transition_resolve_v1') IS DISTINCT FROM '3395cd2f5eae88afbe161ad31134155c' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_router_route_transition_resolve_v1'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_router_route_v1') IS DISTINCT FROM 'cc63a1c359776572e49f4ab93e6d2d9f' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_router_route_v1'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_router_semantic_resume_validate_v1') IS DISTINCT FROM '42e385535e5a8f32d31cc7447a62b860' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_router_semantic_resume_validate_v1'; END IF;
IF (SELECT md5(pg_get_functiondef(p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='lf_router_stage1_validate_v2') IS DISTINCT FROM '5b9f55cf78065a46f1ce3e8cb7e3ef26' THEN RAISE EXCEPTION 'FIXTURE_PREIMAGE_DRIFT:lf_router_stage1_validate_v2'; END IF;
END $verify$;
SELECT 'FIXTURE_EXACT_SOURCE_PREIMAGES_15_PASS' AS verdict;
