-- R-P2b: single additive installation for CI CALLER_EVIDENCE.
-- No rule proposal, promotion, D06/D07 binding, effects or workflow changes.
BEGIN;
GRANT lf_governance_owner_v3 TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA private TO lf_governance_owner_v3;
SET LOCAL ROLE lf_governance_owner_v3;
WITH schemas(schema_version,required_keys,description) AS (VALUES
 ('ci-run-observation/v1',ARRAY['evidence_schema_version','repository','pr','head_sha','run_id','run_attempt','workflow_ref','check_name','status','conclusion','created_at','observed_at','validation_report'],'Caller evidence of exact CI run and original terminal validation report; no fact or effect authority'))
INSERT INTO private.lf_typed_evidence_schema_registry_v3(schema_version,validator_version,required_keys,description,active,registry_sha256,registered_by_execution_id)
SELECT schema_version,'v3.3',required_keys,description,true,
 encode(sha256(convert_to(jsonb_build_object('schema_version',schema_version,'validator_version','v3.3','required_keys',to_jsonb(required_keys),'description',description,'active',true)::text,'UTF8')),'hex'),
 'MIGRATION:20261217004500_lf_nucleo_ci_observation_v1' FROM schemas;
CREATE OR REPLACE FUNCTION private.fn_lf_typed_evidence_payload_valid_v3(p_schema text, p_payload jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private', 'extensions'
AS $function$
declare
  r private.lf_typed_evidence_schema_registry_v3%rowtype;
begin
  select * into r from private.lf_typed_evidence_schema_registry_v3 where schema_version=p_schema and active;
  if not found or jsonb_typeof(p_payload)<>'object' or not (p_payload ?& r.required_keys) then return false; end if;
  case p_schema
    when 'architecture-baseline/v1' then return jsonb_typeof(p_payload->'blocked')='number' and jsonb_typeof(p_payload->'not_validated')='number' and jsonb_typeof(p_payload->'pass_with_evidence')='number' and private.fn_lf_try_timestamptz(p_payload->>'frozen_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'architecture-gate-test/v1' then return jsonb_typeof(p_payload->'all_confirmed')='boolean' and jsonb_typeof(p_payload->'probe_persistence')='boolean' and jsonb_typeof(p_payload->'positive_control_count')='number' and jsonb_typeof(p_payload->'negative_rejection_count')='number';
    when 'architecture-program/v2' then return jsonb_typeof(p_payload->'gate_tests')='object' and jsonb_typeof(p_payload->'capabilities')='object' and jsonb_typeof(p_payload->'stored_status')='object' and jsonb_typeof(p_payload->'effective_status')='object' and private.fn_lf_try_timestamptz(p_payload->>'completed_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'architecture-reconciliation/v2' then return jsonb_typeof(p_payload->'artifact_count')='number' and jsonb_typeof(p_payload->'closure_ready')='boolean' and private.fn_lf_try_timestamptz(p_payload->>'reconciled_at') is not null and nullif(p_payload->>'skill_code','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'context-budget/v1' then return jsonb_typeof(p_payload->'estimated_tokens')='number' and p_payload->>'context_status' in ('GREEN','YELLOW','RED') and private.fn_lf_try_timestamptz(p_payload->>'recorded_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'dependency-auto-reopen/v2' then return jsonb_typeof(p_payload->'artifact_id')='number' and jsonb_typeof(p_payload->'root_artifact_id')='number' and private.fn_lf_try_timestamptz(p_payload->>'reopened_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'event-type-contract-governance/v1' then return p_payload->>'decision'='APPROVED' and jsonb_typeof(p_payload->'request_id')='number' and nullif(p_payload->>'event_type','') is not null and coalesce(p_payload->>'proposed_contract_sha256','') ~ '^[0-9a-f]{64}$' and private.fn_lf_try_timestamptz(p_payload->>'approved_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'gate-test-run/v3' then return jsonb_typeof(p_payload->'artifact_id')='number' and jsonb_typeof(p_payload->'probe_preimage')='object' and p_payload->'probe_preimage'<>'{}'::jsonb and jsonb_typeof(p_payload->'expected_outcome')='object' and jsonb_typeof(p_payload->'observed_outcome')='object' and jsonb_typeof(p_payload->'persisted_effects')='object' and jsonb_typeof(p_payload->'passed')='boolean' and coalesce(p_payload->>'probe_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'persisted_effects_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'evidence_payload_sha256','') ~ '^[0-9a-f]{64}$' and p_payload->>'writer_authentication'='GITHUB_OIDC_HMAC_NONCE_V7'
      and coalesce(p_payload->>'writer_signature_sha256','') ~ '^[0-9a-f]{64}$'
      and coalesce(p_payload->>'writer_nonce_sha256','') ~ '^[0-9a-f]{64}$'
      and private.fn_lf_try_timestamptz(p_payload->>'writer_proof_expires_at') is not null;
    when 'github-reconciliation/v2' then return jsonb_typeof(p_payload->'results')='array' and jsonb_typeof(p_payload->'result_count')='number' and p_payload->>'connector_mode'='CONNECTOR_LIVE_READBACK' and private.fn_lf_try_timestamptz(p_payload->>'reconciled_at') is not null and nullif(p_payload->>'repository','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'legacy-reaudit/v2' then return jsonb_typeof(p_payload->'legacy_event_id')='number' and nullif(p_payload->>'classification','') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'test-evidence/v2' then return jsonb_typeof(p_payload->'row_id')='number' and jsonb_typeof(p_payload->'test_no')='number' and jsonb_typeof(p_payload->'actual')='object' and jsonb_typeof(p_payload->'expected')='object' and jsonb_typeof(p_payload->'comparison_passed')='boolean' and coalesce(p_payload->>'artifact_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'artifact_git_blob','') ~ '^[0-9a-f]{40}$' and private.fn_lf_try_timestamptz(p_payload->>'executed_at') is not null;
    when 'validation-exemption-governance/v1' then return p_payload->>'decision'='APPROVED' and nullif(p_payload->>'event_type','') is not null and coalesce(p_payload->>'exemption_sha256','') ~ '^[0-9a-f]{64}$' and nullif(p_payload->>'execution_id','') is not null;
    when 'event-contract-baseline/v3' then return jsonb_typeof(p_payload->'contract_count')='number' and coalesce(p_payload->>'registry_sha256','') ~ '^[0-9a-f]{64}$' and jsonb_typeof(p_payload->'contract_versions')='object' and private.fn_lf_try_timestamptz(p_payload->>'approved_at') is not null and nullif(p_payload->>'execution_id','') is not null;
    when 'artifact-repository-sync/v3' then return jsonb_typeof(p_payload->'artifact_id')='number' and nullif(p_payload->>'relative_path','') is not null and coalesce(p_payload->>'previous_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'repository_sha256','') ~ '^[0-9a-f]{64}$' and coalesce(p_payload->>'artifact_git_blob','') ~ '^[0-9a-f]{40}$' and coalesce(p_payload->>'merge_commit_sha','') ~ '^[0-9a-f]{40}$' and jsonb_typeof(p_payload->'workflow_run_id')='number' and jsonb_typeof(p_payload->'repository_sync_run_id')='number' and private.fn_lf_try_timestamptz(p_payload->>'synced_at') is not null and nullif(p_payload->>'execution_id','') is not null;

    when 'semantic-resolution/v1' then
      return p_payload->>'evidence_schema_version'='semantic-resolution/v1'
        and (p_payload - array['evidence_schema_version','final_normalized','trace']) = '{}'::jsonb
        and jsonb_typeof(p_payload->'final_normalized')='object'
        and ((p_payload->'final_normalized') - array['subject_ref','property_path','operation','final_value_or_ref','resolution_type','authority_refs','evidence_refs','verification_status','human_required','canonical_effect']) = '{}'::jsonb
        and ((p_payload->'trace') - array['research','alternatives','contradictions']) = '{}'::jsonb
        and jsonb_typeof(p_payload->'trace')='object'
        and not (p_payload ? 'readiness')
        and not (p_payload->'final_normalized' ? 'readiness')
        and not (p_payload->'trace' ? 'readiness')
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,subject_ref}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,property_path}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,operation}','')),'') is not null
        and (p_payload->'final_normalized' ? 'final_value_or_ref')
        and p_payload#>'{final_normalized,final_value_or_ref}' is not null
        and p_payload#>'{final_normalized,final_value_or_ref}' <> 'null'::jsonb
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,resolution_type}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,authority_refs}')='array'
        and jsonb_typeof(p_payload#>'{final_normalized,evidence_refs}')='array'
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,verification_status}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,human_required}')='boolean'
        and (p_payload->'final_normalized' ? 'canonical_effect')
        and jsonb_typeof(p_payload#>'{trace,research}')='array'
        and jsonb_typeof(p_payload#>'{trace,alternatives}')='array'
        and jsonb_typeof(p_payload#>'{trace,contradictions}')='array'
        and lower((p_payload->'final_normalized')::text) !~ '(buscar|revisar|investigar|recomendar|considerar)';


    when 'ig-shadow-receipt/v1' then
      return p_payload->>'evidence_schema_version'='ig-shadow-receipt/v1'
        and (p_payload - array['evidence_schema_version','current_release_ref','candidate_release_ref','current_release_sha256','candidate_release_sha256','source_snapshot_sha256','comparison','duration_ms','recorded_at'])='{}'::jsonb
        and nullif(btrim(coalesce(p_payload->>'current_release_ref','')),'') is not null
        and nullif(btrim(coalesce(p_payload->>'candidate_release_ref','')),'') is not null
        and coalesce(p_payload->>'current_release_sha256','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload->>'candidate_release_sha256','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload->>'source_snapshot_sha256','') ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(p_payload->'comparison')='object'
        and ((p_payload->'comparison') - array['result','method_version','current_output_sha256','candidate_output_sha256','difference_count'])='{}'::jsonb
        and p_payload#>>'{comparison,result}' in ('MATCH','MISMATCH','INCONCLUSIVE')
        and nullif(btrim(coalesce(p_payload#>>'{comparison,method_version}','')),'') is not null
        and coalesce(p_payload#>>'{comparison,current_output_sha256}','') ~ '^[0-9a-f]{64}$'
        and coalesce(p_payload#>>'{comparison,candidate_output_sha256}','') ~ '^[0-9a-f]{64}$'
        and jsonb_typeof(p_payload#>'{comparison,difference_count}')='number'
        and (p_payload#>>'{comparison,difference_count}')::numeric >= 0
        and (p_payload#>>'{comparison,difference_count}')::numeric = trunc((p_payload#>>'{comparison,difference_count}')::numeric)
        and (p_payload#>>'{comparison,result}' <> 'MATCH'
             or ((p_payload#>>'{comparison,current_output_sha256}')=(p_payload#>>'{comparison,candidate_output_sha256}')
                 and (p_payload#>>'{comparison,difference_count}')::numeric=0))
        and (p_payload#>>'{comparison,result}' <> 'MISMATCH'
             or ((p_payload#>>'{comparison,current_output_sha256}')<>(p_payload#>>'{comparison,candidate_output_sha256}')
                 and (p_payload#>>'{comparison,difference_count}')::numeric>0))
        and jsonb_typeof(p_payload->'duration_ms')='number'
        and (p_payload->>'duration_ms')::numeric >= 0
        and private.fn_lf_try_timestamptz(p_payload->>'recorded_at') is not null;

    when 'LF_NUCLEO_RULE_REQUEST_V1' then
      return p_payload->>'schema_version'='LF_NUCLEO_RULE_REQUEST_V1'
        and (p_payload - array['schema_version','op','regla','expected_version','expected_hash','payload'])='{}'::jsonb
        and p_payload->>'op' in ('proponer','promover','deprecar')
        and jsonb_typeof(p_payload->'regla')='string'
        and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$'
        and jsonb_typeof(p_payload->'expected_version')='number'
        and p_payload->>'expected_version' ~ '^(0|[1-9][0-9]{0,8})$'
        and ((p_payload->>'expected_version'='0' and p_payload->'expected_hash'='null'::jsonb)
             or (p_payload->>'expected_version'<>'0' and p_payload->>'expected_hash' ~ '^[0-9a-f]{64}$'))
        and jsonb_typeof(p_payload->'payload')='object'
        and case p_payload->>'op'
          when 'proponer' then p_payload#>>'{payload,codigo}'=p_payload->>'regla'
          when 'promover' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['decision'])='{}'::jsonb
            and (not (p_payload->'payload' ? 'decision') or p_payload#>'{payload,decision}'='null'::jsonb
              or (jsonb_typeof(p_payload#>'{payload,decision}')='object'
               and ((p_payload#>'{payload,decision}') - array['autoridad','decision','motivo'])='{}'::jsonb
               and p_payload#>>'{payload,decision,decision}' in ('APROBAR','RECHAZAR')
               and length(btrim(p_payload#>>'{payload,decision,autoridad}'))>0
               and length(btrim(p_payload#>>'{payload,decision,motivo}'))>=10))
          when 'deprecar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['autoridad','motivo'])='{}'::jsonb
            and length(btrim(p_payload#>>'{payload,autoridad}'))>0
            and length(btrim(p_payload#>>'{payload,motivo}'))>=10
          else false end;
    when 'nucleo-rule-governed-receipt/v1' then
      return p_payload->>'evidence_schema_version'='nucleo-rule-governed-receipt/v1'
        and (p_payload - array['evidence_schema_version','identity','op','regla','version','package_sha256','version_sha256','request_sha256','disposition','receipt_sha256'])='{}'::jsonb
        and jsonb_typeof(p_payload->'identity')='object'
        and (p_payload->'identity' ?& array['repository','workflow_ref','workflow_sha','run_id','run_attempt','actor_id'])
        and p_payload#>>'{identity,repository}'='cristhianlujan/claude-persona-lf-patch'
        and p_payload#>>'{identity,workflow_sha}' ~ '^[0-9a-f]{40}$'
        and p_payload#>>'{identity,run_id}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,run_attempt}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,actor_id}' ~ '^[1-9][0-9]*$'
        and p_payload->>'op' in ('proponer','promover','deprecar')
        and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$'
        and jsonb_typeof(p_payload->'version')='number'
        and p_payload->>'version' ~ '^(0|[1-9][0-9]*)$'
        and ((p_payload->>'version'='0' and p_payload->'package_sha256'='null'::jsonb and p_payload->'version_sha256'='null'::jsonb)
          or (p_payload->>'version'<>'0' and p_payload->>'package_sha256' ~ '^[0-9a-f]{64}$' and p_payload->>'version_sha256' ~ '^[0-9a-f]{64}$'))
        and p_payload->>'request_sha256' ~ '^[0-9a-f]{64}$'
        and length(btrim(p_payload->>'disposition'))>0
        and p_payload->>'receipt_sha256'=encode(sha256(convert_to((p_payload-'receipt_sha256')::text,'UTF8')),'hex');
    when 'ci-run-observation/v1' then
      return coalesce(
        p_payload->>'evidence_schema_version'='ci-run-observation/v1'
        and (p_payload - ARRAY['evidence_schema_version','repository','pr','head_sha','run_id','run_attempt','workflow_ref','check_name','status','conclusion','created_at','observed_at','validation_report'])='{}'::jsonb
        and jsonb_typeof(p_payload->'repository')='string'
        and p_payload->>'repository' ~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
        and jsonb_typeof(p_payload->'pr')='number' and p_payload->>'pr' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'head_sha')='string' and p_payload->>'head_sha' ~ '^[0-9a-f]{40}$'
        and jsonb_typeof(p_payload->'run_id')='string' and p_payload->>'run_id' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'run_attempt')='number' and p_payload->>'run_attempt' ~ '^[1-9][0-9]*$'
        and jsonb_typeof(p_payload->'workflow_ref')='string' and length(btrim(p_payload->>'workflow_ref'))>0
        and jsonb_typeof(p_payload->'check_name')='string' and length(btrim(p_payload->>'check_name'))>0
        and jsonb_typeof(p_payload->'status')='string'
        and p_payload->>'status' in ('queued','in_progress','waiting','pending','requested','completed')
        and jsonb_typeof(p_payload->'created_at')='string' and jsonb_typeof(p_payload->'observed_at')='string'
        and private.fn_lf_try_timestamptz(p_payload->>'created_at') is not null
        and private.fn_lf_try_timestamptz(p_payload->>'observed_at') >= private.fn_lf_try_timestamptz(p_payload->>'created_at')
        and ((p_payload->>'status'<>'completed' and p_payload->'conclusion'='null'::jsonb)
          or (p_payload->>'status'='completed' and jsonb_typeof(p_payload->'conclusion')='string'
            and p_payload->>'conclusion' in ('success','failure','cancelled','timed_out','action_required','neutral','skipped','stale','startup_failure')))
        and (p_payload->'validation_report'='null'::jsonb
          or (p_payload->>'status'='completed' and p_payload->>'conclusion'='failure'
            and jsonb_typeof(p_payload->'validation_report')='object'
            and p_payload#>>'{validation_report,verdict}'='FAIL'
            and jsonb_typeof(p_payload#>'{validation_report,failures}')='array'
            and jsonb_typeof(p_payload#>'{validation_report,failure_count}')='number'
            and p_payload#>>'{validation_report,failure_count}'=jsonb_array_length(p_payload#>'{validation_report,failures}')::text
            and not exists(select 1 from jsonb_array_elements(p_payload#>'{validation_report,failures}') f(v)
              where jsonb_typeof(f.v) is distinct from 'object'
                or jsonb_typeof(f.v->'domain') is distinct from 'string' or nullif(btrim(f.v->>'domain'),'') is null
                or jsonb_typeof(f.v->'code') is distinct from 'string' or nullif(btrim(f.v->>'code'),'') is null
                or (f.v ? 'action' and (jsonb_typeof(f.v->'action') is distinct from 'string' or nullif(btrim(f.v->>'action'),'') is null)))
            and (not ((p_payload->'validation_report') ? 'domains_not_run')
              or (jsonb_typeof(p_payload#>'{validation_report,domains_not_run}')='array'
                and not exists(select 1 from jsonb_array_elements(p_payload#>'{validation_report,domains_not_run}') f(v)
                  where jsonb_typeof(f.v) is distinct from 'string' or nullif(btrim(f.v#>>'{}'),'') is null)))
            and (jsonb_array_length(p_payload#>'{validation_report,failures}')>0
              or (jsonb_typeof(p_payload#>'{validation_report,domains_not_run}')='array'
                  and jsonb_array_length(p_payload#>'{validation_report,domains_not_run}')>0)))),false);
    else return false;
  end case;
exception when others then return false;
end
$function$

;
RESET ROLE;
REVOKE CREATE ON SCHEMA private FROM lf_governance_owner_v3;
REVOKE lf_governance_owner_v3 FROM postgres GRANTED BY postgres;

-- Pure projection. Expected subject must come independently from governed
-- context; G05 proves shape, not source truth or authority.
CREATE FUNCTION private.lf_ci_run_observation_facts_v1(p_observation jsonb,p_expected_subject jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog AS $facts$
DECLARE state0 text:='UNDETERMINED'; age0 numeric; reason0 text:='CI_EVIDENCE_MISSING_OR_INVALID'; report0 jsonb;
BEGIN
 IF private.fn_lf_typed_evidence_payload_valid_v3('ci-run-observation/v1',p_observation) IS TRUE
    AND jsonb_typeof(p_expected_subject)='object' THEN
   reason0:='CI_SUBJECT_MISMATCH';
   IF NOT EXISTS(SELECT 1 FROM unnest(ARRAY['repository','pr','head_sha','run_id','run_attempt','workflow_ref','check_name']) f(k)
      WHERE p_expected_subject->f.k IS NULL OR p_observation->f.k IS DISTINCT FROM p_expected_subject->f.k) THEN
     age0:=extract(epoch FROM (private.fn_lf_try_timestamptz(p_observation->>'observed_at')-
                               private.fn_lf_try_timestamptz(p_observation->>'created_at')));
     IF p_observation->>'status'<>'completed' THEN
       state0:='NONTERMINAL'; reason0:='CI_NONTERMINAL';
     ELSIF p_observation->>'conclusion'='success' THEN
       state0:='TERMINAL_PASS'; reason0:='CI_TERMINAL_SUCCESS';
     ELSIF p_observation->>'conclusion'='failure' AND p_expected_subject->>'check_name'='PASE'
       AND jsonb_typeof(p_observation->'validation_report')='object' THEN
       state0:='PASE_REJECTED'; reason0:='CI_PASE_REJECTED'; report0:=p_observation->'validation_report';
     ELSE
       age0:=NULL; reason0:='CI_TERMINAL_WITHOUT_PASE_VERDICT';
     END IF;
   END IF;
 END IF;
 RETURN jsonb_build_object('source_kind','CALLER_EVIDENCE','reason',reason0,
   'facts',jsonb_build_object('ci_observation_state',state0,'ci_run_age_seconds',age0),
   'validation_report',report0,'fact_authority_verified',false,'effect_authority',false);
END $facts$;
REVOKE ALL ON FUNCTION private.lf_ci_run_observation_facts_v1(jsonb,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.lf_ci_run_observation_facts_v1(jsonb,jsonb) TO service_role;

-- Catalog data only. No D06 consumer binding and no live rule insertion.
INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES
 ('ci_observation_state','text','ninguna','CALLER_EVIDENCE ci-run-observation/v1: estado proyectado de corrida exacta o UNDETERMINED; no equivale a autorización.'),
 ('ci_run_age_seconds','number','segundos','CALLER_EVIDENCE ci-run-observation/v1: antigüedad de corrida derivada de tiempos observados y ligados al sujeto.');
INSERT INTO plataforma.nucleo_familia_vocabulario(familia,hecho,origen) VALUES
 ('TIMEOUT_RETRY','ci_observation_state','CURADO'),
 ('TIMEOUT_RETRY','ci_run_age_seconds','CURADO'),
 ('TESTING_OBLIGATIONS','ci_observation_state','CURADO');
-- Candidate value; explicit owner review before merge. No rule uses it live.
INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
VALUES('NUCLEO','CI_STALL_AFTER_SECONDS','1800','INTEGER','REAL','Umbral candidato CI no terminal en segundos; revisar por dueño antes de publicación.');
INSERT INTO plataforma.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno)
VALUES('NUCLEO','CI_STALL_AFTER_SECONDS','ci_run_age_seconds',1,NULL,'LF_GOVERNANCE');
INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('TIMEOUT_RETRY_CI_PENDING','MODULO.D06','CI no terminal dentro del plazo o evidencia indeterminada','Consultar la misma corrida exacta o recuperar evidencia vigente; mantener ESPERAR y no cerrar el turno.'),
 ('TIMEOUT_RETRY_CI_STALLED','MODULO.D06','CI no terminal alcanzó el plazo del Núcleo','Diagnosticar y recuperar la corrida mediante D07 autorizado; conservar el mismo alcance.'),
 ('TESTING_OBLIGATIONS_CI_REJECTED','MODULO.D06','PASE emitió rechazo terminal para el candidato exacto','Aplicar todas las correcciones del validation_report de PASE y volver a empujar, sin repetir el juicio del PR ni cerrar el turno.');
COMMIT;
