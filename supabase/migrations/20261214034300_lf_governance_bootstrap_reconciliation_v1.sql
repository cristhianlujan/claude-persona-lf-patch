-- D03: one exact declaration provenance closure; no asset activation or business effect.
-- Exact qualified helper blob b76606609d3160ee49c9df8444526583415f7c87.
-- Helper exists only in this atomic migration; no persistent function/grant change.
BEGIN;
-- Sandbox qualification only; no deployment or new caller privilege.
-- Reuse the governed Train protocol-repair pattern. Close ONLY a proven
-- non-effect declaration provenance record, never an operational parent.
CREATE FUNCTION private.lf_governed_bootstrap_reconcile_candidate_v1(
 p_bootstrap text,p_actor text,p_declaration jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $fn$
DECLARE b public.lf_operation_execution%ROWTYPE; a public.lf_operation_execution%ROWTYPE;
 s public.lf_operation_execution%ROWTYPE; r public.lf_operation_registry%ROWTYPE;
 c public.lf_operation_contracts%ROWTYPE; dsha text; proof jsonb; psha text; n int;
BEGIN
 IF jsonb_typeof(p_declaration) IS DISTINCT FROM 'object'
 OR nullif(p_declaration->>'operation_code','') IS NULL
 OR nullif(p_declaration->>'contract_code','') IS NULL
 OR p_declaration#>'{allowed,runtime_effect_enabled}' IS DISTINCT FROM 'false'::jsonb
 OR p_declaration#>'{allowed,sandbox_only}' IS DISTINCT FROM 'true'::jsonb
 OR p_declaration#>'{allowed,production_allowed}' IS DISTINCT FROM 'false'::jsonb
 THEN RAISE EXCEPTION 'BOOTSTRAP_DECLARATION_INVALID'; END IF;
 dsha:=private.lf_sha256_jsonb_v1(p_declaration);
 SELECT * INTO STRICT a FROM public.lf_operation_execution WHERE execution_id=p_actor FOR SHARE;
 IF a.operation_code<>'ACTUALIZACION_DB_LF' OR a.status<>'IN_PROGRESS'
 OR a.target_type<>'MIGRATION'
 OR a.target_code !~ '^[0-9]{14}_lf_governance_bootstrap_reconciliation_v1$'
 OR a.target_path IS DISTINCT FROM 'supabase/migrations/'||a.target_code||'.sql'
 OR a.manifest->>'producer' IS DISTINCT FROM 'lf-migration-merge-train'
 OR a.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',a.manifest->>'pr','-',left(a.target_code,14),'-R',a.manifest->>'train_run_id')
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution_steps x WHERE x.execution_id=a.execution_id AND x.step_id='preflight' AND x.status='PASS_CLEAN')
 OR public.lf_router_downstream_authority_validate_v1(a.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'BOOTSTRAP_RECONCILIATION_AUTHORITY_REQUIRED'; END IF;
 SELECT * INTO STRICT b FROM public.lf_operation_execution WHERE execution_id=p_bootstrap FOR UPDATE;
 IF b.operation_code<>'VULNERABILITY_COVERAGE_REPAIR_LF' OR b.target_type<>'OPERATION_PROTOCOL_REPAIR'
 OR b.target_code IS DISTINCT FROM p_declaration->>'operation_code'
 OR b.manifest->'governance_bootstrap' IS DISTINCT FROM 'true'::jsonb
 OR b.manifest->>'bootstrap_operation_code' IS DISTINCT FROM b.target_code
 OR b.manifest->>'bootstrap_status_ceiling' IS DISTINCT FROM 'SANDBOX_ACTIVE'
 OR b.manifest->'candidate_only' IS DISTINCT FROM 'true'::jsonb
 OR b.manifest->'production_allowed' IS DISTINCT FROM 'false'::jsonb
 OR b.manifest->'runtime_activation' IS DISTINCT FROM 'false'::jsonb
 OR b.created_by_execution_id IS DISTINCT FROM b.manifest->>'source_train_execution_id'
 OR b.created_by_execution_id=a.execution_id OR b.target_repo IS DISTINCT FROM a.target_repo
 THEN RAISE EXCEPTION 'BOOTSTRAP_SCOPE_MISMATCH'; END IF;
 SELECT * INTO STRICT s FROM public.lf_operation_execution WHERE execution_id=b.created_by_execution_id FOR SHARE;
 IF s.operation_code<>'ACTUALIZACION_DB_LF' OR s.target_type<>'MIGRATION' OR s.status<>'COMPLETED'
 OR s.completed_at IS NULL OR s.lease_owner IS NOT NULL OR s.lease_expires_at IS NOT NULL
 OR s.manifest->>'producer' IS DISTINCT FROM 'lf-migration-merge-train'
 OR s.manifest->'operation_closed' IS DISTINCT FROM 'true'::jsonb
 OR s.manifest->>'closed_by' IS DISTINCT FROM 'lf_close_db_operation_execution_v1'
 OR s.target_repo IS DISTINCT FROM b.target_repo OR s.target_path IS DISTINCT FROM b.target_path
 OR s.target_path IS DISTINCT FROM 'supabase/migrations/'||s.target_code||'.sql'
 OR s.execution_id IS DISTINCT FROM concat('EXEC-DB-TRAIN-PR',s.manifest->>'pr','-',left(s.target_code,14),'-R',s.manifest->>'train_run_id')
 OR s.manifest#>>'{closure_evidence,parity}' IS DISTINCT FROM 'PASS'
 OR s.manifest#>>'{closure_evidence,pr}' IS DISTINCT FROM s.manifest->>'pr'
 OR s.manifest#>>'{closure_evidence,train_run_id}' IS DISTINCT FROM s.manifest->>'train_run_id'
 OR s.manifest#>>'{closure_evidence,ledger,version}' IS DISTINCT FROM left(s.target_code,14)
 OR s.manifest#>>'{closure_evidence,ledger,name}' IS DISTINCT FROM substr(s.target_code,16)
 OR coalesce(s.manifest#>>'{closure_evidence,merge_sha}','') !~ '^[0-9a-f]{40}$'
 OR b.manifest->>'source_train_request_sha256' IS DISTINCT FROM s.request_sha256
 OR b.idempotency_key IS DISTINCT FROM 'governed-operation-bootstrap:'||s.execution_id
 OR b.request_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_array(b.target_code,dsha,s.execution_id,s.request_sha256))
 OR (SELECT count(*) FROM public.lf_operation_execution_steps x WHERE x.execution_id=s.execution_id)<>3
 OR (SELECT count(DISTINCT x.step_id) FROM public.lf_operation_execution_steps x WHERE x.execution_id=s.execution_id AND x.step_id IN ('preflight','patch','verify') AND x.status='PASS_CLEAN')<>3
 THEN RAISE EXCEPTION 'BOOTSTRAP_SOURCE_TRAIN_UNPROVEN'; END IF;
 SELECT * INTO STRICT r FROM public.lf_operation_registry WHERE operation_code=b.target_code FOR SHARE;
 SELECT * INTO STRICT c FROM public.lf_operation_contracts WHERE operation_code=b.target_code FOR SHARE;
 IF r.status<>'CANDIDATO_READ_ONLY' OR r.lifecycle_state_code<>'OP_CANDIDATE'
 OR r.created_by_execution_id IS DISTINCT FROM b.execution_id OR r.source_repo IS DISTINCT FROM b.target_repo
 OR r.source_paths IS DISTINCT FROM jsonb_build_array(p_declaration->>'contract_path')
 OR c.created_by_execution_id IS DISTINCT FROM b.execution_id OR c.status<>'CANDIDATO_READ_ONLY'
 OR c.contract_code IS DISTINCT FROM p_declaration->>'contract_code' OR c.contract_sha IS DISTINCT FROM dsha
 OR c.contract_path IS DISTINCT FROM p_declaration->>'contract_path'
 OR c.allowed IS DISTINCT FROM p_declaration->'allowed'
 OR c.required_before_write IS DISTINCT FROM p_declaration->'required_before_write'
 OR c.blocked IS DISTINCT FROM p_declaration->'blocked'
 OR c.required_after_write IS DISTINCT FROM p_declaration->'required_after_write'
 THEN RAISE EXCEPTION 'BOOTSTRAP_MATERIALIZATION_DRIFT'; END IF;
 IF b.lease_owner IS NOT NULL OR b.lease_expires_at IS NOT NULL OR b.lease_fence<>0 OR b.checkpoint_seq<>0
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution_steps x WHERE x.execution_id=b.execution_id)
 OR EXISTS(SELECT 1 FROM public.lf_operation_effect_guard x WHERE x.execution_id=b.execution_id)
 OR EXISTS(SELECT 1 FROM public.lf_operation_execution x WHERE x.created_by_execution_id=b.execution_id AND x.execution_id<>b.execution_id)
 THEN RAISE EXCEPTION 'BOOTSTRAP_HAS_OPERATIONAL_WORK'; END IF;
 proof:=jsonb_build_object('schema_version','LF_BOOTSTRAP_DECLARATION_CLOSURE_V1','bootstrap_execution_id',b.execution_id,
 'source_train_execution_id',s.execution_id,'source_train_request_sha256',s.request_sha256,
 'source_train_closure',s.manifest->'closure_evidence','declaration_sha256',dsha,'operation_code',b.target_code,
 'contract_code',c.contract_code,'scope','CANDIDATE_DECLARATION_PROVENANCE_ONLY','effect_authority',false);
 psha:=private.lf_sha256_jsonb_v1(proof);
 IF b.status='COMPLETED' AND b.completed_at IS NOT NULL
 AND b.manifest->'bootstrap_closure_proof' IS NOT DISTINCT FROM proof
 AND b.manifest->>'bootstrap_closure_sha256' IS NOT DISTINCT FROM psha
 THEN RETURN jsonb_build_object('result','REPLAY_ALREADY_COMPLETED','execution_id',b.execution_id,'receipt_sha256',psha,'effect_authority',false); END IF;
 IF b.status<>'IN_PROGRESS' OR b.completed_at IS NOT NULL OR b.manifest ? 'bootstrap_closure_proof'
 THEN RAISE EXCEPTION 'BOOTSTRAP_TERMINAL_STATE_CONFLICT'; END IF;
 -- Guarded transition under a separately validated repair Train, not a direct
 -- administrative write, fake step, lease transfer or authorization of effect.
 UPDATE public.lf_operation_execution SET status='COMPLETED',completed_at=clock_timestamp(),
 updated_by_execution_id=a.execution_id,manifest=manifest||jsonb_build_object(
 'bootstrap_closure_proof',proof,'bootstrap_closure_sha256',psha,'bootstrap_closed_by',a.execution_id)
 WHERE execution_id=b.execution_id AND status='IN_PROGRESS' AND lease_owner IS NULL AND lease_fence=0;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>1 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution x WHERE x.execution_id=b.execution_id AND x.status='COMPLETED'
 AND x.completed_at IS NOT NULL AND x.manifest->>'bootstrap_closure_sha256'=psha AND x.updated_by_execution_id=a.execution_id)
 THEN RAISE EXCEPTION 'BOOTSTRAP_CLOSURE_READBACK_MISMATCH'; END IF;
 RETURN jsonb_build_object('result','BOOTSTRAP_DECLARATION_COMPLETED','execution_id',b.execution_id,
 'receipt_sha256',psha,'effect_authority',false,'parent_completion_attested',false);
END $fn$;
REVOKE ALL ON FUNCTION private.lf_governed_bootstrap_reconcile_candidate_v1(text,text,jsonb) FROM PUBLIC;

DO $apply$
DECLARE a public.lf_operation_execution%ROWTYPE; b text; x jsonb;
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
BEGIN
 SELECT e.* INTO STRICT a FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
 AND e.status='IN_PROGRESS' AND e.target_code ~ '^[0-9]{14}_lf_governance_bootstrap_reconciliation_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id')
 FOR SHARE;
 SELECT r.created_by_execution_id INTO STRICT b FROM public.lf_operation_registry r
 WHERE r.operation_code=declaration->>'operation_code' AND r.status='CANDIDATO_READ_ONLY'
 AND r.source_repo=a.target_repo AND r.source_paths=jsonb_build_array(declaration->>'contract_path')
 FOR SHARE;
 x:=private.lf_governed_bootstrap_reconcile_candidate_v1(b,a.execution_id,declaration);
 IF x->>'result' NOT IN ('BOOTSTRAP_DECLARATION_COMPLETED','REPLAY_ALREADY_COMPLETED')
 OR x->'effect_authority' IS DISTINCT FROM 'false'::jsonb
 OR x->>'execution_id' IS DISTINCT FROM b
 OR NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=b
 AND e.status='COMPLETED' AND e.completed_at IS NOT NULL
 AND e.manifest->>'bootstrap_closure_sha256'=x->>'receipt_sha256')
 THEN RAISE EXCEPTION 'BOOTSTRAP_GOVERNED_APPLY_READBACK_MISMATCH'; END IF;
END $apply$;
DROP FUNCTION private.lf_governed_bootstrap_reconcile_candidate_v1(text,text,jsonb);
COMMIT;
