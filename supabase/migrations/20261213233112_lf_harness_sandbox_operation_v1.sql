-- Isolated Harness operation declaration only. Never an effect admission.
-- The Train owns the migration. The existing protocol-repair reservation
-- supplies registry provenance, not the future sandbox parent or its lease.
BEGIN;
DO $declaration$
DECLARE
  tr public.lf_operation_execution%ROWTYPE;
  op constant text := 'HARNESS_SANDBOX_AUDIT_LF';
  candidate constant text := 'CANDIDATO_READ_ONLY';
  contract_id constant text := 'CONTRACT-HARNESS-SANDBOX-AUDIT-LF-v0.1';
  bootstrap_id text;
  reservation jsonb;
  declaration jsonb := $contract$
{
  "operation_code": "HARNESS_SANDBOX_AUDIT_LF",
  "contract_code": "CONTRACT-HARNESS-SANDBOX-AUDIT-LF-v0.1",
  "contract_path": "sandbox/lf_contract_gate_test/adaptive_harness/harness_sandbox_audit_contract_candidate.json",
  "required_before_write": [
    "AUTHENTICATED_NATIVE_TRANSPORT",
    "EXACT_OPERATION_REVISION",
    "CANONICAL_DISPATCH_RECEIPT_AND_BINDING",
    "APPLICABLE_NUCLEUS_EFFECT_DECISION",
    "LIVE_LEASE_AND_FENCE",
    "PINNED_PAYLOAD_SHA256",
    "INSERT_TARGET_ABSENT"
  ],
  "allowed": {
    "runtime_effect_enabled": false,
    "sandbox_only": true,
    "production_allowed": false,
    "sandbox_construction": {
      "domain_code": "LF",
      "targets": [
        {
          "code": "REGISTER_RUN_LF",
          "schema": "public",
          "relation": "lf_sandbox_runs",
          "invoker_ref": "private.lf_sandbox_run_record_v2(text,jsonb,jsonb)",
          "actions": {
            "REGISTER_RUN": {
              "effect": "MUTATION",
              "mutation_kind": "INSERT_NEW",
              "invoker_definition_sha256": "00891d6640d440487801ac668861feca6b3380e0dbb88883684ce59ebb123a5a",
              "columns": [
                "created_by",
                "execution_mode",
                "operation_code",
                "production_blocked",
                "run_id",
                "run_notes",
                "run_status",
                "updated_by_execution_id"
              ],
              "max_rows": 1,
              "row_constraint": {
                "key": "run_id",
                "fixed_equals": {
                  "operation_code": "HARNESS_SANDBOX_AUDIT_LF",
                  "execution_mode": "DRY_RUN",
                  "production_blocked": true,
                  "run_notes": "SANDBOX_DOMAIN:LF"
                }
              }
            }
          }
        }
      ]
    }
  },
  "blocked": [
    "BUSINESS_TABLE_EFFECT",
    "CROSS_DOMAIN",
    "UPDATE",
    "DELETE",
    "DDL",
    "UNREGISTERED_WRITER",
    "UNAUTHORIZED_PUBLICATION",
    "REUSE_EXISTING_ROW"
  ],
  "required_after_write": [
    "EXACT_ONE_ROW_READBACK",
    "CANONICAL_EFFECT_RECEIPT",
    "NO_BUSINESS_EFFECT"
  ]
}
$contract$::jsonb;
  declaration_sha text := private.lf_sha256_jsonb_v1(declaration);
BEGIN
  IF declaration_sha IS DISTINCT FROM 'da6fffe60c2a6c337ab1eebaaf83775a66242403d627b4795f77b2db4c9ca79c'
     OR declaration->>'operation_code' IS DISTINCT FROM op
     OR declaration->>'contract_code' IS DISTINCT FROM contract_id THEN
    RAISE EXCEPTION 'HARNESS_SANDBOX_DECLARATION_DRIFT';
  END IF;
  SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
  WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.status='IN_PROGRESS'
    AND e.target_type='MIGRATION'
    AND e.target_code ~ '^[0-9]{14}_lf_harness_sandbox_operation_v1$'
    AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
    AND e.manifest->>'producer'='lf-migration-merge-train'
    AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
    AND EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s
                WHERE s.execution_id=e.execution_id AND s.step_id='preflight' AND s.status='PASS_CLEAN')
  FOR SHARE;
  IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code'
       IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN
    RAISE EXCEPTION 'HARNESS_DB_MATERIALIZATION_TRAIN_AUTHORITY_REQUIRED';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.lf_operation_registry WHERE operation_code=op) THEN
    bootstrap_id := 'EXEC-BOOTSTRAP-'||op||'-R'||(tr.manifest->>'train_run_id');
    reservation := public.fn_lf_operation_reserve_execution_v1(
      bootstrap_id,'VULNERABILITY_COVERAGE_REPAIR_LF','OPERATION_PROTOCOL_REPAIR',
      op,'governed-operation-bootstrap:'||tr.execution_id,
      private.lf_sha256_jsonb_v1(jsonb_build_array(op,declaration_sha,tr.execution_id,tr.request_sha256)),
      tr.execution_id,tr.target_repo,tr.target_path,
      jsonb_build_object('governance_bootstrap',true,'bootstrap_operation_code',op,
        'bootstrap_status_ceiling','SANDBOX_ACTIVE','candidate_only',true,
        'production_allowed',false,'runtime_activation',false,
        'source_train_execution_id',tr.execution_id,'source_train_request_sha256',tr.request_sha256));
    IF reservation->>'execution_id' IS DISTINCT FROM bootstrap_id
       OR reservation->>'status' IS DISTINCT FROM 'IN_PROGRESS' THEN
      RAISE EXCEPTION 'HARNESS_SANDBOX_BOOTSTRAP_NOT_ACTIVE';
    END IF;
    INSERT INTO public.lf_operation_registry
      (operation_code,version,status,source_model,source_repo,source_paths,notes,
       operation_family,operation_domain,operation_type,applies_to_asset_type,created_by_execution_id)
    VALUES (op,'v0.1',candidate,'SUPABASE_STRUCTURED_OPERATION',tr.target_repo,
      jsonb_build_array(declaration->>'contract_path'),'Isolated dry-run audit. No active writer or authority.',
      'HARNESS','SANDBOX','AUDIT','CAPABILITY',bootstrap_id);
    INSERT INTO public.lf_operation_contracts
      (operation_code,contract_code,contract_path,contract_sha,allowed,status,created_by_execution_id,
       required_before_write,blocked,required_after_write)
    VALUES (op,contract_id,declaration->>'contract_path',declaration_sha,declaration->'allowed',candidate,bootstrap_id,
      declaration->'required_before_write',declaration->'blocked',declaration->'required_after_write');
  END IF;

  -- A replay must find the same isolated declaration. Do not repair drift by overwrite.
  IF NOT EXISTS (
    SELECT 1 FROM public.lf_operation_registry r
    JOIN public.lf_operation_contracts c USING (operation_code)
    JOIN public.lf_operation_execution b ON b.execution_id=r.created_by_execution_id
    WHERE r.operation_code=op AND r.status=candidate AND r.lifecycle_state_code='OP_CANDIDATE'
      AND r.version='v0.1' AND r.source_repo=tr.target_repo
      AND r.source_paths=jsonb_build_array(c.contract_path)
      AND c.contract_code=contract_id AND c.status=candidate
      AND c.contract_sha=declaration_sha AND c.allowed=declaration->'allowed'
      AND c.contract_path=declaration->>'contract_path'
      AND c.blocked=declaration->'blocked'
      AND c.required_before_write=declaration->'required_before_write'
      AND c.required_after_write=declaration->'required_after_write'
      AND c.created_by_execution_id=b.execution_id
      AND b.operation_code='VULNERABILITY_COVERAGE_REPAIR_LF' AND b.target_code=op
      AND b.manifest->>'bootstrap_operation_code'=op
      AND b.manifest->>'source_train_execution_id'=b.created_by_execution_id
  ) OR (SELECT count(*) FROM public.lf_operation_contracts WHERE operation_code=op)<>1 THEN
    RAISE EXCEPTION 'HARNESS_SANDBOX_DECLARATION_DRIFT';
  END IF;
END $declaration$;
COMMIT;
