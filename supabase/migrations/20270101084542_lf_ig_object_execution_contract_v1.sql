-- #6045. The existing step IDs and judge are shared. Only an admitted
-- profile child may request RULE_REVIEW. No caller, routing or grant changes.
DO $migration$
DECLARE
  op constant text := 'EJECUCION_INPUT_GOVERNANCE_LF';
  prior constant text := 'd8fa7ac25fd0e9fb80ef3da876367f34cf44f5ec9473fcaebed647d3ec5680a8';
  old_steps constant jsonb := '{"resolve_screen":"d467e25cf9e19099414eca145ca082b264d5efa816e6b9b665ad5433b38ed78e","execute_input_governance":"4aac7e3e6d7f173d8d0db315b313dc3869f3501c6cde6110656d989946d0b69f"}';
  core constant regprocedure := 'public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure;
  effective constant regprocedure := 'private.lf_harness_effective_step_contract_v1(public.lf_operation_execution,text)'::regprocedure;
  proposed public.lf_operation_contracts%ROWTYPE;
  material jsonb;
  excluded constant text[] := ARRAY['contract_sha','created_at','updated_at','created_by_execution_id','updated_by_execution_id'];
  actor text;
  base public.lf_operation_contracts%ROWTYPE;
  acl jsonb;
  failures text[] := '{}';
  spec constant jsonb := $spec$
{
  "version": 1,
  "interface_code": "INPUT_GOVERNANCE_OBJECT_V1",
  "contract_sha256": "ab68031db46356dfee1d8ca0edd834b1b60ecfacd27ec3e6da441ba7355bd8b6",
  "parent_operation": "EJECUCION_PERFIL_LF",
  "consumer": "RULE_REVIEW",
  "target_types": [
    "MODULE",
    "PROCESS",
    "FLOW",
    "API"
  ],
  "subject": "manifest.ig_subject",
  "identity_keys": ["execution_id","instancia","tipo","codigo","alcance_ref","sha256"],
  "curator_ref": "public.fn_input_governance_curator_materialize_v1(jsonb,text,uuid)",
  "required_before_write": ["qualified_operation","pinned_offer","qualified_capability","ig_source","consumed_ticket"],
  "required_after_write": ["receipt_sha256","snapshot_sha256","ticket_sha256","consumer"],
  "promotion_authorized": false,
  "source": "checkpoint_payload.ig_source",
  "effect_authority": false,
  "production_authorized": false,
  "continuation_allowed": false,
  "steps": {
    "resolve_screen": {
      "purpose": "Resolve the object under the consumed profile ticket.",
      "resolver_ref": "public.fn_input_governance_execute(jsonb,text,uuid)",
      "execution_sql": "public.fn_input_governance_execute(jsonb,text,uuid)",
      "input_required": [
        "objeto",
        "consumer",
        "ticket"
      ],
      "required_evidence_keys": [
        "objeto",
        "consumer",
        "revision",
        "snapshot_sha256",
        "ticket_sha256"
      ],
      "pass_condition": {
        "status": "OBJECT_REVIEW_REQUIRED"
      },
      "block_condition": {
        "source_unattested": true,
        "ticket_invalid": true,
        "qualification_missing": true
      }
    },
    "execute_input_governance": {
      "purpose": "Verify the validator receipt for the same resolved object.",
      "resolver_ref": "public.fn_input_governance_validator_commit_v1(jsonb,text,uuid,jsonb)",
      "execution_sql": "public.fn_input_governance_validator_commit_v1(jsonb,text,uuid,jsonb)",
      "input_required": [
        "objeto",
        "consumer",
        "ticket",
        "propuesta"
      ],
      "required_evidence_keys": [
        "objeto",
        "consumer",
        "revision",
        "snapshot_sha256",
        "ticket_sha256",
        "status",
        "receipt_sha256",
        "effect_authority",
        "continuation_allowed"
      ],
      "pass_condition": {
        "status": "VALIDATED",
        "failures": [],
        "continuation_allowed": false,
        "effect_authority": false
      },
      "block_condition": {
        "binding_changed": true,
        "receipt_mismatch": true,
        "validator_not_clean": true
      }
    }
  }
}
$spec$;
BEGIN
  SELECT e.execution_id INTO STRICT actor FROM public.lf_operation_execution e
   WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION'
     AND e.status='IN_PROGRESS' AND e.manifest->>'producer'='lf-migration-merge-train'
     AND e.target_code ~ '^[0-9]{14}_lf_ig_object_execution_contract_v1$';
  SELECT * INTO STRICT base FROM public.lf_operation_contracts
   WHERE operation_code=op AND status='ACTIVE_ENFORCEMENT' FOR UPDATE;
  SELECT jsonb_object_agg(oid,to_jsonb(proacl)) INTO acl FROM pg_proc WHERE oid IN (core,effective);
  SELECT coalesce(array_agg('Restore exact producer '||sig ORDER BY sig),'{}') INTO failures
    FROM (VALUES
      (core::text,'50d04165004ff1fb4c8301a8f59822ad64967f211dd4eb90dcf86b49af5dd656'),
      (effective::text,'a7e4f00f457f9bb0acf92907dfff194672c19c2c8a511dc153b7a0773fe7e6e4'),
      ('public.fn_input_governance_execute(jsonb,text,uuid)','ff98999f877c20e7ff048d304d75495fbce7b8031f7a3d913b50cb7125f73aee'),
      ('public.fn_input_governance_curator_materialize_v1(jsonb,text,uuid)','c83e2e9722753c598a6acf523577f20e9eb41bab06af459a5b76b0e695d50be4'),
      ('public.fn_input_governance_validator_commit_v1(jsonb,text,uuid,jsonb)','16d0dafcf7612c62f71020b2e2f48772dd539371f8f96de78cdf70f94f8db320')
    ) f(sig,expected)
   WHERE encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(sig)),'UTF8')),'hex') IS DISTINCT FROM expected;
  IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior
     OR private.lf_step_contract_set_v1(op) IS DISTINCT FROM old_steps
     OR base.contract_sha IS DISTINCT FROM private.lf_sha256_jsonb_v1(base.allowed)
     OR base.allowed ? 'object_review' THEN
    failures:=array_append(failures,'Verify operation revision, screen contract and binding pins');
  END IF;
  IF EXISTS (SELECT FROM public.lf_operation_contracts WHERE operation_code=op
             AND (contract_code='CONTRACT-EJECUCION-INPUT-GOVERNANCE-LF-v0.2' OR allowed ? 'object_review')) THEN
    failures:=array_append(failures,'Reconcile the existing IG object proposal'); END IF;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',array_to_string(failures,' | '); END IF;
  IF private.lf_operation_revision_archive_v1(op,prior,actor) IS DISTINCT FROM prior THEN
    RAISE EXCEPTION 'Verify Train and preserve IG predecessor'; END IF;

  -- Use the existing candidate carrier. Do not change any live contract,
  -- recorder definition, consumer pin or screen evidence requirement.
  proposed:=base;
  proposed.contract_code:='CONTRACT-EJECUCION-INPUT-GOVERNANCE-LF-v0.2';
  proposed.contract_path:='public.lf_operation_contracts/'||op||'/'||proposed.contract_code;
  proposed.status:='CANDIDATO_READ_ONLY';
  proposed.allowed:=base.allowed||jsonb_build_object('object_review',spec);
  proposed.created_at:=clock_timestamp();
  proposed.updated_at:=proposed.created_at;
  proposed.created_by_execution_id:=actor;
  proposed.updated_by_execution_id:=actor;
  proposed.contract_sha:=private.lf_component_digest_v1(to_jsonb(proposed)-excluded);
  INSERT INTO public.lf_operation_contracts SELECT (proposed).*;
  SELECT to_jsonb(c)-excluded INTO STRICT material FROM public.lf_operation_contracts c
    WHERE c.operation_code=op AND c.contract_code=proposed.contract_code
      AND c.status='CANDIDATO_READ_ONLY' AND c.created_by_execution_id=actor
      AND c.contract_sha=proposed.contract_sha;
  IF material IS DISTINCT FROM (to_jsonb(proposed)-excluded)
    OR private.lf_component_digest_v1(material) IS DISTINCT FROM proposed.contract_sha
    OR acl IS DISTINCT FROM (SELECT jsonb_object_agg(oid,to_jsonb(proacl)) FROM pg_proc WHERE oid IN (core,effective))
    OR private.lf_step_contract_set_v1(op) IS DISTINCT FROM old_steps
    OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM prior
    OR NOT EXISTS (SELECT FROM private.lf_component_revisions_v1
       WHERE component_type='OPERATION' AND component_code=op AND contract_sha256=prior)
    THEN RAISE EXCEPTION 'Reconcile IG candidate, archived revision, permissions and screen pins'; END IF;
END
$migration$;
