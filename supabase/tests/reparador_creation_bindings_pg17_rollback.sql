\set ON_ERROR_STOP on
-- Exact live target DDL, constraints, relevant rows and selector readback.
-- Surrounding receiver/parity functions are explicit fixture boundaries, not end-to-end creation.
SELECT current_database()='lf_reparador_bindings_sandbox' AND current_setting('server_version_num')::integer BETWEEN 170000 AND 179999 AND inet_server_addr()=:'expected_server_addr'::inet AND to_regclass('public.lf_skill_catalog_v1') IS NULL AS safe_target \gset
\if :safe_target
\else
SELECT 1/0;
\endif
BEGIN;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE SCHEMA extensions;
CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
CREATE TABLE public.lf_skill_catalog_v1 (skill_code text NOT NULL, description text NOT NULL, required_operation text NOT NULL, handler_fn text NOT NULL, effect text NOT NULL, input_required text[] DEFAULT '{}'::text[] NOT NULL, status text NOT NULL, created_at timestamp with time zone DEFAULT now() NOT NULL, opener_fn text, child_caller jsonb, runtime_slug text);
CREATE TABLE public.lf_skill_selection_registry_v1 (skill_code text NOT NULL, descriptor jsonb NOT NULL, source_kind text NOT NULL, source_ref text NOT NULL, source_revision text NOT NULL, descriptor_status text NOT NULL, stale_reason text, synced_at timestamp with time zone DEFAULT now() NOT NULL);
CREATE TABLE public.lf_skill_selector_policy_v1 (profile_code text NOT NULL, skill_code text NOT NULL, channels text[] NOT NULL, required_operation text NOT NULL, allowed_effects text[] NOT NULL, selection_mode text NOT NULL, enabled boolean DEFAULT true NOT NULL, updated_at timestamp with time zone DEFAULT now() NOT NULL, applicability_contract jsonb DEFAULT '{"evaluation": "INPUT_REQUIRED_CONTRACT", "only_if_applicable": false}'::jsonb NOT NULL, policy_evidence_ref text, owner_decision_required boolean DEFAULT true NOT NULL);
ALTER TABLE public.lf_skill_catalog_v1 ADD CONSTRAINT lf_skill_catalog_v1_child_caller_check CHECK (((child_caller IS NULL) OR ((child_caller ? 'method'::text) AND (child_caller ? 'repository'::text) AND (child_caller ? 'workflow_ref'::text))));
ALTER TABLE public.lf_skill_catalog_v1 ADD CONSTRAINT lf_skill_catalog_v1_effect_check CHECK ((effect = ANY (ARRAY['READ_ONLY'::text, 'PROPOSE_ONLY'::text, 'WRITE_GOVERNED'::text])));
ALTER TABLE public.lf_skill_catalog_v1 ADD CONSTRAINT lf_skill_catalog_v1_handler_fn_check CHECK ((handler_fn ~ '^lf_skill_h_[a-z0-9_]+$'::text));
ALTER TABLE public.lf_skill_catalog_v1 ADD CONSTRAINT lf_skill_catalog_v1_opener_fn_check CHECK (((opener_fn IS NULL) OR (opener_fn ~ '^lf_skill_o_[a-z0-9_]+$'::text)));
ALTER TABLE public.lf_skill_catalog_v1 ADD CONSTRAINT lf_skill_catalog_v1_pkey PRIMARY KEY (skill_code);
ALTER TABLE public.lf_skill_catalog_v1 ADD CONSTRAINT lf_skill_catalog_v1_skill_code_check CHECK ((skill_code ~ '^[A-Z][A-Z0-9_]{2,63}$'::text));
ALTER TABLE public.lf_skill_catalog_v1 ADD CONSTRAINT lf_skill_catalog_v1_status_check CHECK ((status = ANY (ARRAY['DRAFT'::text, 'READY'::text, 'DISABLED'::text])));
ALTER TABLE public.lf_skill_selection_registry_v1 ADD CONSTRAINT lf_skill_selection_registry_v1_descriptor_check CHECK (((descriptor ->> 'schema_version'::text) = 'LF_SKILL_SELECTION_DESCRIPTOR_V1'::text));
ALTER TABLE public.lf_skill_selection_registry_v1 ADD CONSTRAINT lf_skill_selection_registry_v1_descriptor_check1 CHECK ((jsonb_typeof((descriptor -> 'selection_evidence'::text)) = 'array'::text));
ALTER TABLE public.lf_skill_selection_registry_v1 ADD CONSTRAINT lf_skill_selection_registry_v1_descriptor_check2 CHECK ((jsonb_array_length((descriptor -> 'selection_evidence'::text)) > 0));
ALTER TABLE public.lf_skill_selection_registry_v1 ADD CONSTRAINT lf_skill_selection_registry_v1_descriptor_status_check CHECK ((descriptor_status = ANY (ARRAY['CURRENT'::text, 'STALE_SOURCE_CHANGED'::text])));
ALTER TABLE public.lf_skill_selection_registry_v1 ADD CONSTRAINT lf_skill_selection_registry_v1_pkey PRIMARY KEY (skill_code);
ALTER TABLE public.lf_skill_selector_policy_v1 ADD CONSTRAINT lf_skill_selector_policy_v1_allowed_effects_check CHECK (((cardinality(allowed_effects) > 0) AND (allowed_effects <@ ARRAY['READ_ONLY'::text, 'PROPOSE_ONLY'::text, 'WRITE_GOVERNED'::text])));
ALTER TABLE public.lf_skill_selector_policy_v1 ADD CONSTRAINT lf_skill_selector_policy_v1_channels_check CHECK (((cardinality(channels) > 0) AND (channels <@ ARRAY['PRODUCTO'::text, 'PROGRAMACION'::text, 'OPERACIONES'::text])));
ALTER TABLE public.lf_skill_selector_policy_v1 ADD CONSTRAINT lf_skill_selector_policy_v1_pkey PRIMARY KEY (profile_code, skill_code, required_operation);
ALTER TABLE public.lf_skill_selector_policy_v1 ADD CONSTRAINT lf_skill_selector_policy_v1_selection_mode_check CHECK ((selection_mode = ANY (ARRAY['DETERMINISTIC_REQUIRED'::text, 'SEMANTIC_OPTIONAL'::text])));
ALTER TABLE public.lf_skill_selection_registry_v1 ADD CONSTRAINT lf_skill_selection_registry_v1_skill_code_fkey FOREIGN KEY (skill_code) REFERENCES lf_skill_catalog_v1(skill_code);
ALTER TABLE public.lf_skill_selector_policy_v1 ADD CONSTRAINT lf_skill_selector_policy_v1_skill_code_fkey FOREIGN KEY (skill_code) REFERENCES lf_skill_catalog_v1(skill_code);
INSERT INTO public.lf_skill_catalog_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_skill_catalog_v1,$lf_snapshot$[{"effect":"READ_ONLY","status":"READY","opener_fn":null,"created_at":"2026-11-14T08:25:54.330545+00:00","handler_fn":"lf_skill_h_input_governance_context_pack_v1","skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","description":"Input Governance context readiness via profile-owned governed dependency (candidate; handler unverified)","child_caller":null,"runtime_slug":"input-governance-agent-v1","input_required":["request_text","profile_code","scope","consumer"],"required_operation":"EJECUCION_PERFIL_LF"},{"effect":"WRITE_GOVERNED","status":"READY","opener_fn":"lf_skill_o_profile_update_v1","created_at":"2026-11-04T05:54:34.989358+00:00","handler_fn":"lf_skill_h_profile_update_propose_v1","skill_code":"PROFILE_UPDATE_APPLY","description":"Abre la operacion gobernada ACTUALIZACION_PERFIL_LF desde un perfil (reemplaza la entrada directa de actualizacion de perfiles)","child_caller":{"method":"GITHUB_ACTIONS_OIDC_EXACT_PROFILE_UPDATE_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main"},"runtime_slug":null,"input_required":["target_code","target_path"],"required_operation":"ACTUALIZACION_PERFIL_LF"},{"effect":"WRITE_GOVERNED","status":"READY","opener_fn":"lf_skill_o_skill_update_v1","created_at":"2026-11-09T14:48:41.953835+00:00","handler_fn":"lf_skill_h_skill_update_propose_v1","skill_code":"SKILL_UPDATE_APPLY","description":"Perfil propietario: actualizacion gobernada de skills LF, sin Router alternativo. BOOTSTRAP INACTIVO; faltan owner binding, handler, opener, Edge, pruebas y gate prewrite.","child_caller":{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main"},"runtime_slug":null,"input_required":["target_code","target_path"],"required_operation":"ACTUALIZACION_SKILL_LF"}]$lf_snapshot$::jsonb);
INSERT INTO public.lf_skill_selection_registry_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_skill_selection_registry_v1,$lf_snapshot$[{"synced_at":"2026-11-14T15:32:38.15595+00:00","descriptor":{"description":"Resuelve preparación y evidencia de Input Governance solo cuando la política de perfil lo permite","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"PURPOSE","value":"context readiness y autoridad de entrada del perfil","source_section":"INPUT_GOVERNANCE_EXECUTION_CONTRACT"},{"kind":"BOUNDARY","value":"no crear segundo RUN de perfil, no escribir ni declarar CURRENT sin readback","source_section":"EKB/7"}]},"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","source_ref":"supabase://public.lf_skill_h_input_governance_context_pack_v1","source_kind":"SUPABASE_CONTRACT","stale_reason":null,"source_revision":"sha256:25dd30f67ed5759209b11a7e7d993d7766bd3c5cedf5f79a61976e25362980dc","descriptor_status":"CURRENT"},{"synced_at":"2026-11-14T15:32:38.150353+00:00","descriptor":{"description":"Abre la operacion gobernada ACTUALIZACION_PERFIL_LF desde un perfil (reemplaza la entrada directa de actualizacion de perfiles)","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"ACTUALIZACION_PERFIL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; no Step40 write; official authorized writer only","source_section":"public.lf_profile_skill_selection_prepare_v1"}]},"skill_code":"PROFILE_UPDATE_APPLY","source_ref":"supabase://public.lf_skill_h_profile_update_propose_v1","source_kind":"SUPABASE_CONTRACT","stale_reason":null,"source_revision":"sha256:a7e79d47faf8bdbbd358c3491401288b8613aebfff5790e2a9a0caacb6e17ae5","descriptor_status":"CURRENT"},{"synced_at":"2026-12-05T20:56:31.73583+00:00","descriptor":{"description":"Propone una actualización de skill mediante objetivo exacto y apertura gobernada de ACTUALIZACION_SKILL_LF.","schema_version":"LF_SKILL_SELECTION_DESCRIPTOR_V1","selection_evidence":[{"kind":"SOURCE_CONTRACT","value":"ACTUALIZACION_SKILL_LF","source_section":"public.lf_skill_catalog_v1"},{"kind":"BOUNDARY","value":"SEMANTIC_OPTIONAL; no Step40 write; owner verification by governed opener","source_section":"public.lf_skill_h_skill_update_propose_v1"}]},"skill_code":"SKILL_UPDATE_APPLY","source_ref":"supabase://public.lf_skill_h_skill_update_propose_v1","source_kind":"SUPABASE_CONTRACT","stale_reason":null,"source_revision":"sha256:d0f5d0d74446040b3974b449a9ceeb418085acdcfcc8b05f119e450aed326b69","descriptor_status":"CURRENT"}]$lf_snapshot$::jsonb);
INSERT INTO public.lf_skill_selector_policy_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_skill_selector_policy_v1,$lf_snapshot$[{"enabled":true,"channels":["PRODUCTO","PROGRAMACION"],"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","updated_at":"2026-11-14T19:49:22.172776+00:00","profile_code":"ACT-0051","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["READ_ONLY"],"required_operation":"EJECUCION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/router-ig-fully-decoupled-semantic-optional","applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false},{"enabled":true,"channels":["PRODUCTO"],"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","updated_at":"2026-11-14T19:49:22.172776+00:00","profile_code":"PERFIL-CUSTOMER-FINANCIAL-UX-DECISIONING","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["READ_ONLY"],"required_operation":"EJECUCION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/router-ig-fully-decoupled-semantic-optional","applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false},{"enabled":true,"channels":["PRODUCTO"],"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","updated_at":"2026-11-14T19:49:22.172776+00:00","profile_code":"PERFIL-CX-TRUST-EXPERIENCE-ARCHITECT-LF-20260531","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["READ_ONLY"],"required_operation":"EJECUCION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/router-ig-fully-decoupled-semantic-optional","applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false},{"enabled":true,"channels":["OPERACIONES"],"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","updated_at":"2026-11-14T19:49:22.172776+00:00","profile_code":"PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["READ_ONLY"],"required_operation":"EJECUCION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/router-ig-fully-decoupled-semantic-optional","applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false},{"enabled":true,"channels":["PRODUCTO"],"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","updated_at":"2026-11-14T19:49:22.172776+00:00","profile_code":"PERFIL-GAMIFICATION-SYSTEM-ARCHITECT","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["READ_ONLY"],"required_operation":"EJECUCION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/router-ig-fully-decoupled-semantic-optional","applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false},{"enabled":true,"channels":["PRODUCTO"],"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","updated_at":"2026-11-14T19:49:22.172776+00:00","profile_code":"PERFIL-PRODUCT-DIRECTOR-LF","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["READ_ONLY"],"required_operation":"EJECUCION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/router-ig-fully-decoupled-semantic-optional","applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false},{"enabled":true,"channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","updated_at":"2026-11-14T19:49:22.172776+00:00","profile_code":"PERFIL-QUALITY-PACK","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["READ_ONLY"],"required_operation":"EJECUCION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/router-ig-fully-decoupled-semantic-optional","applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false},{"enabled":true,"channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","updated_at":"2026-11-14T19:49:22.172776+00:00","profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["READ_ONLY"],"required_operation":"EJECUCION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/router-ig-fully-decoupled-semantic-optional","applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false},{"enabled":true,"channels":["PRODUCTO","PROGRAMACION","OPERACIONES"],"skill_code":"PROFILE_UPDATE_APPLY","updated_at":"2026-11-14T15:32:38.157191+00:00","profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["WRITE_GOVERNED"],"required_operation":"ACTUALIZACION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/skill-policy-18-approved","applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false},{"enabled":true,"channels":["PROGRAMACION"],"skill_code":"SKILL_UPDATE_APPLY","updated_at":"2026-12-05T20:56:31.737025+00:00","profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["WRITE_GOVERNED"],"required_operation":"ACTUALIZACION_SKILL_LF","policy_evidence_ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5075#issuecomment-7444319627","applicability_contract":{"evaluation":"INPUT_REQUIRED_CONTRACT","only_if_applicable":false},"owner_decision_required":false},{"enabled":true,"channels":["PRODUCTO","PROGRAMACION"],"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","updated_at":"2026-11-14T19:49:22.172776+00:00","profile_code":"PERFIL-UI-ARCHITECT","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["READ_ONLY"],"required_operation":"EJECUCION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/router-ig-fully-decoupled-semantic-optional","applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false},{"enabled":true,"channels":["PRODUCTO"],"skill_code":"INPUT_GOVERNANCE_CONTEXT_PACK","updated_at":"2026-11-14T19:49:22.172776+00:00","profile_code":"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531","selection_mode":"SEMANTIC_OPTIONAL","allowed_effects":["READ_ONLY"],"required_operation":"EJECUCION_PERFIL_LF","policy_evidence_ref":"owner://lf/2026-11-14/router-ig-fully-decoupled-semantic-optional","applicability_contract":{"source":"OWNER_POLICY_2026_11_14_1250_LIMA","evaluation":"PROFILE_OWNED_SEMANTIC_SKILL_SELECTION","only_if_applicable":false,"no_content_block_of_profile":true},"owner_decision_required":false}]$lf_snapshot$::jsonb);

CREATE TABLE public.lf_operation_execution(execution_id text,operation_code text,status text,target_code text,manifest jsonb);
CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text,descriptor_status text);
CREATE TABLE public.lf_profile_selector_policy_v1(profile_code text,channels text[]);
CREATE TABLE public.lf_profile_write_authority_v1(profile_code text,operation_code text,status text);
CREATE TABLE public.lf_operation_registry(operation_code text,status text,lifecycle_state_code text);
INSERT INTO public.lf_profile_selection_registry_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_profile_selection_registry_v1,$lf_snapshot$[{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","descriptor_status":"CURRENT"}]$lf_snapshot$::jsonb);
INSERT INTO public.lf_profile_selector_policy_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_profile_selector_policy_v1,$lf_snapshot$[{"profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","channels":["PRODUCTO","PROGRAMACION","OPERACIONES"]}]$lf_snapshot$::jsonb);
INSERT INTO public.lf_profile_write_authority_v1 SELECT * FROM jsonb_populate_recordset(NULL::public.lf_profile_write_authority_v1,$lf_snapshot$[{"status":"ACTIVE","profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","operation_code":"CREACION_PERFIL_LF"},{"status":"ACTIVE","profile_code":"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF","operation_code":"CREACION_SKILL_LF"}]$lf_snapshot$::jsonb);
INSERT INTO public.lf_operation_registry SELECT * FROM jsonb_populate_recordset(NULL::public.lf_operation_registry,$lf_snapshot$[{"status":"PRODUCCION_CONTROLADA_READ_ONLY","operation_code":"CREACION_PERFIL_LF","lifecycle_state_code":"OP_OPERATIONAL"},{"status":"PRODUCCION_CONTROLADA_READ_ONLY","operation_code":"CREACION_SKILL_LF","lifecycle_state_code":"OP_OPERATIONAL"}]$lf_snapshot$::jsonb);
CREATE OR REPLACE FUNCTION public.lf_profile_skill_selection_prepare_context_v1(p_profile_code text, p_channel text, p_decision jsonb, p_ctx jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE v_required jsonb:='[]'::jsonb;v_candidates jsonb:='[]'::jsonb;
 v_selected jsonb:='[]'::jsonb;v_findings jsonb:='[]'::jsonb;
 v_unavailable jsonb:='[]'::jsonb;v_input jsonb;
 v_item jsonb;v_choices jsonb;v_one jsonb;v_reason text;v_refs jsonb;
 v_ctx jsonb:=coalesce(p_ctx,'{}'::jsonb);
 r record;n integer;k text;
BEGIN
 IF nullif(btrim(coalesce(p_profile_code,'')),'') IS NULL
 OR p_channel NOT IN ('PRODUCTO','PROGRAMACION','OPERACIONES')
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PROFILE_CHANNEL_INVALID'); END IF;
 IF NOT EXISTS(SELECT 1 FROM public.lf_profile_selection_registry_v1 d
  JOIN public.lf_profile_selector_policy_v1 p USING(profile_code)
  WHERE d.profile_code=p_profile_code AND d.descriptor_status='CURRENT'
    AND p_channel=ANY(p.channels))
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PROFILE_AUTHORITY_INVALID'); END IF;
 IF jsonb_typeof(v_ctx)<>'object' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CONTEXT_TRANSPORT_INVALID'); END IF;
 IF v_ctx<>'{}'::jsonb AND (
     v_ctx->>'profile_code' IS DISTINCT FROM p_profile_code
     OR v_ctx->>'channel' IS DISTINCT FROM p_channel
     OR coalesce(v_ctx->>'step','') !~ '^(30|40|45|47|50|60|70|80)$')
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_CONTEXT_BINDING_INVALID'); END IF;
 v_input:=coalesce(v_ctx->'input','{}'::jsonb);
 IF jsonb_typeof(v_input)<>'object' THEN
   RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_INPUT_TRANSPORT_INVALID'); END IF;
 FOR r IN SELECT p.skill_code,p.selection_mode,p.required_operation,p.allowed_effects,
      c.status AS catalog_status,c.effect,c.required_operation AS catalog_operation,c.handler_fn,
      c.input_required,d.descriptor_status,d.descriptor,d.source_revision,d.source_ref
   FROM public.lf_skill_selector_policy_v1 p
   LEFT JOIN public.lf_skill_catalog_v1 c USING(skill_code)
   LEFT JOIN public.lf_skill_selection_registry_v1 d USING(skill_code)
   WHERE p.profile_code=p_profile_code AND p.enabled AND p_channel=ANY(p.channels)
     AND (
       (p.skill_code IN ('INPUT_GOVERNANCE_CONTEXT_PACK','PROFILE_UPDATE_APPLY','SCREEN_RULES_SNAPSHOT','SKILL_UPDATE_APPLY','PROFILE_RUNTIME_TRANSITION','RULE_CREATE_APPLY','RULE_LINK_APPLY','RULE_UPDATE_APPLY','RULE_UPDATE_PROPOSE')
        AND NOT (p.applicability_contract ?| ARRAY['selection_business','selection_businesses'])
        AND NOT EXISTS (SELECT 1 FROM public.lf_skill_selector_policy_v1 sp
          WHERE sp.skill_code=p.skill_code AND sp.applicability_contract ?| ARRAY['selection_business','selection_businesses']))
       OR EXISTS (
         SELECT 1
         FROM public.lf_operation_execution parent
         WHERE parent.execution_id=v_ctx#>>'{input,execution_id}'
           AND parent.operation_code='EJECUCION_PERFIL_LF'
           AND parent.status='IN_PROGRESS'
           AND parent.target_code=p_profile_code
           AND parent.manifest#>>'{router_profile_handoff,channel}'=p_channel
           AND parent.manifest#>>'{router_profile_handoff,literal_request}'=v_ctx->>'request_text'
           AND (
             (p.applicability_contract ? 'selection_business'
              AND NOT (p.applicability_contract ? 'selection_businesses')
              AND p.applicability_contract->>'selection_business' IN ('LF','SALY')
              AND parent.manifest#>>'{router_profile_handoff,business}' =
                    p.applicability_contract->>'selection_business')
             OR
             (NOT (p.applicability_contract ? 'selection_business')
              AND p.applicability_contract->'selection_businesses' IN
                    ('["LF","SALY"]'::jsonb,'["SALY","LF"]'::jsonb)
              AND parent.manifest#>>'{router_profile_handoff,business}' IN ('LF','SALY'))
           )
       )
     )
   ORDER BY p.skill_code
 LOOP
   IF r.selection_mode NOT IN ('SEMANTIC_OPTIONAL','DETERMINISTIC_REQUIRED')
   OR r.catalog_status IS DISTINCT FROM 'READY'
   OR r.descriptor_status IS DISTINCT FROM 'CURRENT'
   OR r.catalog_operation IS DISTINCT FROM r.required_operation
   OR r.effect IS NULL OR NOT r.effect=ANY(r.allowed_effects)
   OR coalesce(r.source_revision,'')='' OR r.descriptor->>'schema_version'<>'LF_SKILL_SELECTION_DESCRIPTOR_V1'
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_POLICY_CATALOG_SOURCE_INVALID',
          'skill_code',r.skill_code); END IF;
   IF EXISTS (SELECT 1 FROM public.lf_skill_selector_policy_v1 p
      WHERE p.profile_code=p_profile_code AND p.skill_code=r.skill_code
        AND p.owner_decision_required)
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_OWNER_AUTHORITY_REQUIRED'); END IF;
   IF r.catalog_operation<>'EJECUCION_PERFIL_LF' OR r.effect<>'READ_ONLY' THEN
      v_unavailable:=v_unavailable||jsonb_build_array(jsonb_build_object(
       'skill_code',r.skill_code,'reason','OTHER_OPERATION_OR_EFFECT_NOT_STEP40'));
      CONTINUE;
   END IF;
   IF EXISTS(SELECT 1 FROM unnest(r.input_required) f
      WHERE NOT (v_input ? f)
      OR v_input->f IN ('null'::jsonb,'""'::jsonb,'"{}"'::jsonb,'{}'::jsonb,'[]'::jsonb)
      OR (jsonb_typeof(v_input->f)='string' AND btrim(v_input->>f)=''))
   THEN v_unavailable:=v_unavailable||jsonb_build_array(jsonb_build_object(
      'skill_code',r.skill_code,'reason','INPUT_REQUIRED_NOT_AVAILABLE',
      'required',to_jsonb(r.input_required),'step',v_ctx->>'step'));
      CONTINUE;
   END IF;
   v_item:=jsonb_build_object('skill_code',r.skill_code,'handler_fn',r.handler_fn,
      'required_operation',r.catalog_operation,'effect',r.effect,
      'input_required',to_jsonb(r.input_required),'source_revision',r.source_revision,
      'source_ref',r.source_ref,'descriptor',r.descriptor,
      'selection_context',jsonb_build_object(
        'request_text',v_ctx->>'request_text','intent',v_ctx->>'intent',
        'profile_code',p_profile_code,'channel',p_channel,
        'step',v_ctx->>'step','input_summary',v_ctx->'input_summary'));
   IF r.selection_mode='DETERMINISTIC_REQUIRED' THEN
      v_required:=v_required||jsonb_build_array(v_item||
      jsonb_build_object('selection_mode','DETERMINISTIC_POLICY',
       'selection_evidence',jsonb_build_object('source_revision',r.source_revision)));
   ELSE v_candidates:=v_candidates||jsonb_build_array(v_item); END IF;
 END LOOP;
 IF p_decision IS NULL THEN
   IF jsonb_array_length(v_candidates)=1 AND v_candidates->0->>'effect'='READ_ONLY' THEN
     v_item:=v_candidates->0;
     v_selected:=jsonb_build_array(v_item||jsonb_build_object(
      'selection_mode','DETERMINISTIC_INPUT_UNIQUE',
      'selection_evidence',jsonb_build_object(
       'reason','ONE_ELIGIBLE_READ_ONLY_SKILL_WITH_VALID_INPUT',
       'source_revision',v_item->>'source_revision',
       'input_required',v_item->'input_required','step',v_ctx->>'step')));
   ELSE
     v_findings:=jsonb_build_array(jsonb_build_object(
       'finding_code','SKILL_SEMANTIC_SELECTION_NOT_SUBMITTED',
       'finding_alias','SKILL_SELECTION_PENDING_FINDING',
       'continuation_allowed',true,'production_authorized',false,
       'candidate_count',jsonb_array_length(v_candidates),
       'remediation_action','SUBMIT_SKILL_SELECTION'));
   END IF;
 ELSE
   IF jsonb_typeof(p_decision)<>'object' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_DECISION_TRANSPORT_INVALID'); END IF;
   IF p_decision ? 'legacy_block_code' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code',p_decision->>'legacy_block_code'); END IF;
   IF p_decision ? 'selected_skill_code' OR
      jsonb_typeof(p_decision->'selected_skill_codes')<>'array' THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_LIST_SCHEMA_INVALID'); END IF;
   v_choices:=p_decision->'selected_skill_codes';
   n:=jsonb_array_length(v_choices);
   IF n>2 THEN RETURN jsonb_build_object('status','BLOCKED',
     'blocking_code','SKILL_SELECTION_TICKET_LIMIT_EXCEEDED','maximum',2); END IF;
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_choices) v
     WHERE jsonb_typeof(v)<>'string' OR nullif(btrim(v#>>'{}'),'') IS NULL)
   OR (SELECT count(DISTINCT v#>>'{}') FROM jsonb_array_elements(v_choices) v)<>n
   THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_LIST_INVALID_OR_DUPLICATE'); END IF;
   v_reason:=nullif(btrim(coalesce(p_decision->>'reason','')),'');
   v_refs:=p_decision->'evidence_refs';
   IF v_reason IS NULL THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_REASON_MISSING'); END IF;
   IF n>0 AND (jsonb_typeof(v_refs)<>'array' OR jsonb_array_length(v_refs)=0
       OR p_decision->>'review_mode'<>'CURRENT_CONTEXT_REVIEW') THEN
     RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_EVIDENCE_INVALID'); END IF;
   FOR v_one IN SELECT value FROM jsonb_array_elements(v_choices) LOOP
      k:=v_one#>>'{}';
      SELECT x INTO v_item FROM jsonb_array_elements(v_candidates) x WHERE x->>'skill_code'=k;
      IF v_item IS NULL THEN RETURN jsonb_build_object('status','BLOCKED',
        'blocking_code','SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES','skill_code',k); END IF;
      IF (p_decision->'descriptor_revisions'->>k) IS DISTINCT FROM v_item->>'source_revision' THEN
         RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_SELECTION_SOURCE_STALE',
             'skill_code',k); END IF;
      v_selected:=v_selected||jsonb_build_array(v_item||jsonb_build_object(
        'selection_mode','SEMANTIC_DESCRIPTOR',
        'selection_evidence',jsonb_build_object('reason',v_reason,'evidence_refs',v_refs,
           'descriptor_revision',v_item->>'source_revision',
           'review_mode','CURRENT_CONTEXT_REVIEW','source_ref',v_item->>'source_ref')));
   END LOOP;
   IF n=0 THEN v_findings:=jsonb_build_array(jsonb_build_object(
     'finding_code','SKILL_EXPLICIT_NONE','reason',v_reason,
     'continuation_allowed',true,'production_authorized',false)); END IF;
 END IF;
 RETURN jsonb_build_object('status','READY','skills',v_required||v_selected,
  'selection_status',CASE WHEN jsonb_array_length(v_candidates)>1 AND p_decision IS NULL
      THEN 'SKILL_SELECTION_PENDING_FINDING' ELSE 'SKILL_SELECTION_REQUESTED' END,
  'next_action','SUBMIT_SKILL_SELECTION','selected_skill_codes',coalesce(v_choices,'[]'::jsonb),
  'skill_candidates',v_candidates,'unavailable_skills',v_unavailable,
  'content_findings',v_findings,'required_skills',v_required,
  'profile_code',p_profile_code,'channel',p_channel,'continuation_allowed',true,
  'selection_mode','OPTIONAL_FAIL_OPEN','maximum_selected_skills',2);
END $function$;

CREATE FUNCTION public.lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'FIXTURE_RECEIVER_MUST_NOT_EXECUTE'; END$$;
CREATE FUNCTION public.lf_reserve_creation_factory_execution_v1(text,text,text,text,text,text,text,text,jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$BEGIN RAISE EXCEPTION 'FIXTURE_RECEIVER_MUST_NOT_EXECUTE'; END$$;
CREATE FUNCTION public.lf_creation_factory_parity_guard_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"valid":true}'::jsonb$$;
SELECT md5(pg_get_functiondef('public.lf_profile_skill_selection_prepare_context_v1(text,text,jsonb,jsonb)'::regprocedure))='393e593fdbaf1cd37031ebd3ca429aaf' AS exact_selector \gset
\if :exact_selector
\else
SELECT 1/0;
\endif
CREATE TEMP TABLE fixture_before AS SELECT ch,public.lf_profile_skill_selection_prepare_context_v1('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',ch,NULL,'{}'::jsonb) AS result FROM unnest(ARRAY['PRODUCTO','PROGRAMACION','OPERACIONES']) AS ch;
CREATE TEMP TABLE fixture_pre_catalog AS SELECT to_jsonb(c) AS data FROM public.lf_skill_catalog_v1 c;
CREATE TEMP TABLE fixture_pre_descriptor AS SELECT to_jsonb(d) AS data FROM public.lf_skill_selection_registry_v1 d;
CREATE TEMP TABLE fixture_pre_policy AS SELECT to_jsonb(p) AS data FROM public.lf_skill_selector_policy_v1 p;
SELECT :'test_case'='authority' AS bad_authority, :'test_case'='receiver' AS bad_receiver, :'test_case'='parity' AS bad_parity, :'test_case'='duplicate' AS bad_duplicate \gset
\if :bad_authority
UPDATE public.lf_profile_write_authority_v1 SET status='PROPOSED' WHERE operation_code='CREACION_SKILL_LF';
\endif
\if :bad_receiver
DROP FUNCTION public.lf_reserve_creation_factory_execution_v1(text,text,text,text,text,text,text,text,jsonb);
\endif
\if :bad_parity
CREATE OR REPLACE FUNCTION public.lf_creation_factory_parity_guard_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"valid":false}'::jsonb$$;
\endif
\if :bad_duplicate
INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,status) VALUES ('SKILL_CREATE_APPLY','fixture duplicate','CREACION_SKILL_LF','lf_skill_h_fixture','WRITE_GOVERNED','DRAFT');
\endif
\i :migration_path
DO $verify$
DECLARE r record; probe jsonb; rejected boolean;
BEGIN
 IF (SELECT count(*) FROM public.lf_skill_catalog_v1 WHERE skill_code IN ('PROFILE_CREATE_APPLY','SKILL_CREATE_APPLY') AND status='DRAFT' AND opener_fn IS NULL AND child_caller IS NULL)<>2 THEN RAISE EXCEPTION 'FIXTURE_STAGE_COUNT'; END IF;
 IF (SELECT count(*) FROM public.lf_skill_selection_registry_v1 WHERE skill_code IN ('PROFILE_CREATE_APPLY','SKILL_CREATE_APPLY') AND descriptor_status='CURRENT')<>2 THEN RAISE EXCEPTION 'FIXTURE_DESCRIPTOR_COUNT'; END IF;
 IF (SELECT count(*) FROM public.lf_skill_selector_policy_v1 p JOIN public.lf_skill_selector_policy_v1 old ON old.profile_code=p.profile_code AND old.skill_code=replace(p.skill_code,'_CREATE_','_UPDATE_') WHERE p.profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND p.skill_code IN ('PROFILE_CREATE_APPLY','SKILL_CREATE_APPLY') AND NOT p.enabled AND p.channels=old.channels AND p.allowed_effects=old.allowed_effects AND p.selection_mode=old.selection_mode AND p.applicability_contract=old.applicability_contract)<>2 THEN RAISE EXCEPTION 'FIXTURE_POLICY_COUNT'; END IF;
 IF EXISTS(SELECT data FROM fixture_pre_catalog EXCEPT SELECT to_jsonb(c) FROM public.lf_skill_catalog_v1 c) OR EXISTS(SELECT data FROM fixture_pre_descriptor EXCEPT SELECT to_jsonb(d) FROM public.lf_skill_selection_registry_v1 d) OR EXISTS(SELECT data FROM fixture_pre_policy EXCEPT SELECT to_jsonb(p) FROM public.lf_skill_selector_policy_v1 p) THEN RAISE EXCEPTION 'FIXTURE_EXISTING_ROW_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM fixture_before WHERE result IS DISTINCT FROM public.lf_profile_skill_selection_prepare_context_v1('PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',ch,NULL,'{}'::jsonb)) THEN RAISE EXCEPTION 'FIXTURE_SELECTOR_DRIFT'; END IF;
 FOR r IN SELECT * FROM (VALUES ('lf_skill_h_profile_create_propose_v1','PERFIL-TEST-LF','profiles/test','PROFILE_CREATE_HANDLER_INVALID_TARGET'),('lf_skill_h_skill_create_propose_v1','TEST_SKILL','skills/test','SKILL_CREATE_HANDLER_INVALID_TARGET')) AS v(fn,code,path,error) LOOP
  IF has_function_privilege('anon','public.'||r.fn||'(jsonb)','EXECUTE') OR has_function_privilege('authenticated','public.'||r.fn||'(jsonb)','EXECUTE') THEN RAISE EXCEPTION 'FIXTURE_ACL_DRIFT'; END IF;
  EXECUTE format('SELECT public.%I($1)',r.fn) INTO probe USING jsonb_build_object('target_code',r.code,'target_path',r.path);
  IF probe->>'escribe' IS DISTINCT FROM 'false' THEN RAISE EXCEPTION 'FIXTURE_EFFECT'; END IF;
  rejected:=false;
  BEGIN
   EXECUTE format('SELECT public.%I($1)',r.fn) INTO probe USING jsonb_build_object('target_code',r.code,'target_path',r.path||'/../escape');
  EXCEPTION WHEN raise_exception THEN
   IF SQLERRM<>r.error THEN RAISE; END IF;
   rejected:=true;
  END;
  IF NOT rejected THEN RAISE EXCEPTION 'FIXTURE_TRAVERSAL_ALLOWED'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM public.lf_operation_execution) THEN RAISE EXCEPTION 'FIXTURE_UNEXPECTED_CHILD'; END IF;
 RAISE NOTICE 'PASS REPARADOR_BINDINGS_2_INACTIVE_EXISTING_UNCHANGED';
END $verify$;
ROLLBACK;
SELECT to_regclass('public.lf_skill_catalog_v1') IS NULL AND to_regprocedure('public.lf_skill_h_profile_create_propose_v1(jsonb)') IS NULL AND to_regprocedure('public.lf_skill_h_skill_create_propose_v1(jsonb)') IS NULL AS rollback_clean \gset
\if :rollback_clean
\echo PASS REPARADOR_BINDINGS_ROLLBACK_CLEAN
\else
SELECT 1/0;
\endif
