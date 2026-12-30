-- Minimal LF execution surface for migrations outside the Núcleo that consume it (e.g. the Adaptive Harness PEP).
-- Only what such a migration needs to replay in isolation: execution ledger, step catalog/contracts/judges,
-- operation revision and the Train authority validator. No Núcleo object is defined or altered here.
CREATE SCHEMA IF NOT EXISTS private;
CREATE TABLE IF NOT EXISTS public.lf_operation_execution(execution_id text PRIMARY KEY, operation_code text, target_type text,
 target_code text, target_repo text, target_path text, status text, started_at timestamptz DEFAULT now(), manifest jsonb DEFAULT '{}',
 updated_at timestamptz DEFAULT now(), lease_owner text, lease_expires_at timestamptz,
 created_by_execution_id text DEFAULT 'UNKNOWN'::text NOT NULL);
CREATE TABLE IF NOT EXISTS public.lf_operation_execution_steps(execution_id text, step_order int, step_id text, status text,
 evidence_ref text, evidence_payload jsonb, observed_at timestamptz DEFAULT now(), created_by_execution_id text DEFAULT 'UNKNOWN'::text NOT NULL, PRIMARY KEY(execution_id,step_order));
CREATE TABLE IF NOT EXISTS public.lf_operation_steps(operation_code text, step_order int, step_id text, required boolean, active boolean, execution_order int);
CREATE TABLE IF NOT EXISTS public.lf_operation_step_contracts(operation_code text, step_id text, step_order int, status text, pass_condition jsonb);
CREATE TABLE IF NOT EXISTS public.lf_operation_step_judge_bindings(operation_code text, step_id text, judge_code text, clean_result_value text, status text);
CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(p text) RETURNS text LANGUAGE sql STABLE AS $$ SELECT NULL::text $$;
CREATE OR REPLACE FUNCTION public.lf_router_downstream_authority_validate_v1(p text) RETURNS jsonb LANGUAGE sql STABLE AS
$$ SELECT jsonb_build_object('code',CASE WHEN EXISTS(SELECT 1 FROM public.lf_operation_execution WHERE execution_id=p AND manifest->>'producer'='lf-migration-merge-train') THEN 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' ELSE 'ROUTER_DOWNSTREAM_AUTHORITY_INVALID' END) $$;
