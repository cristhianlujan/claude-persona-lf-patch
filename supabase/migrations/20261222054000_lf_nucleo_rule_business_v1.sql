-- R2 A. One authenticated envelope, one subtransaction and immutable event per item.
BEGIN;
DO $pin$
BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid='public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)'::regprocedure)
    IS DISTINCT FROM 'cd0d72350da224b4c28bf3fa6764b92de4ec71506bb8faa595ec9566dd3e20ec' THEN
  RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT' USING HINT='Comparar con la última puerta publicada y conservar sus ramas.';
 END IF;
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid='private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)'::regprocedure)
    IS DISTINCT FROM '834729a6f9a6a430752ba6dcbc98818b38c080bfddf42ecf87465b313acb1508' THEN
  RAISE EXCEPTION 'NUCLEO_G05_DRIFT' USING HINT='Reincorporar todas las ramas G05 publicadas antes del cambio de recibo.';
 END IF;
END $pin$;
GRANT lf_governance_owner_v3 TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA private TO lf_governance_owner_v3;
SET LOCAL ROLE lf_governance_owner_v3;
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
        and not ((p_payload->'final_normalized') ? 'readiness')
        and not ((p_payload->'trace') ? 'readiness')
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,subject_ref}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,property_path}','')),'') is not null
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,operation}','')),'') is not null
        and ((p_payload->'final_normalized') ? 'final_value_or_ref')
        and p_payload#>'{final_normalized,final_value_or_ref}' is not null
        and p_payload#>'{final_normalized,final_value_or_ref}' <> 'null'::jsonb
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,resolution_type}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,authority_refs}')='array'
        and jsonb_typeof(p_payload#>'{final_normalized,evidence_refs}')='array'
        and nullif(btrim(coalesce(p_payload#>>'{final_normalized,verification_status}','')),'') is not null
        and jsonb_typeof(p_payload#>'{final_normalized,human_required}')='boolean'
        and ((p_payload->'final_normalized') ? 'canonical_effect')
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
        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar')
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
            and (not ((p_payload->'payload') ? 'decision') or p_payload#>'{payload,decision}'='null'::jsonb
              or (jsonb_typeof(p_payload#>'{payload,decision}')='object'
               and ((p_payload#>'{payload,decision}') - array['autoridad','decision','motivo'])='{}'::jsonb
               and p_payload#>>'{payload,decision,decision}' in ('APROBAR','RECHAZAR')
               and length(btrim(p_payload#>>'{payload,decision,autoridad}'))>0
               and length(btrim(p_payload#>>'{payload,decision,motivo}'))>=10))
          when 'juzgar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref'])='{}'::jsonb
            and ((p_payload->'payload') ?& array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref'])
            and p_payload#>>'{payload,regla}'=p_payload->>'regla'
            and p_payload#>>'{payload,hash_evaluado}' ~ '^[0-9a-f]{64}$'
            and p_payload#>>'{payload,veredicto}' in ('PASS','DEVOLVER')
            and jsonb_typeof(p_payload#>'{payload,puntajes}')='object'
            and jsonb_typeof(p_payload#>'{payload,juez}')='string'
            and p_payload#>>'{payload,juez}' ~ '^[A-Z][A-Z0-9_-]{1,79}$'
            and p_payload#>>'{payload,modo}'='CONTEXTO_ACTUAL'
            and p_payload#>'{payload,revisor_es_productor}'='true'::jsonb
            and jsonb_typeof(p_payload#>'{payload,llamadas_modelo}')='number'
            and p_payload#>>'{payload,llamadas_modelo}'='0'
            and jsonb_typeof(p_payload#>'{payload,evidencia_ref}')='string'
            and length(btrim(p_payload#>>'{payload,evidencia_ref}'))>=5
            and not exists(select 1 from jsonb_each(p_payload#>'{payload,puntajes}') j(k,v)
               where jsonb_typeof(j.v) is distinct from 'object'
               or jsonb_typeof(j.v->'puntaje') is distinct from 'number'
               or (j.v->>'puntaje')::numeric not between 0 and 1
               or ((j.v->>'puntaje')::numeric<1 and length(btrim(coalesce(j.v->>'observacion','')))<10))
          when 'deprecar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['autoridad','motivo'])='{}'::jsonb
            and length(btrim(p_payload#>>'{payload,autoridad}'))>0
            and length(btrim(p_payload#>>'{payload,motivo}'))>=10
          else false end;
    when 'nucleo-rule-governed-receipt/v1' then
      return p_payload->>'evidence_schema_version'='nucleo-rule-governed-receipt/v1'
        and (p_payload - array['evidence_schema_version','identity','op','regla','version','package_sha256','version_sha256','request_sha256','disposition','receipt_sha256'])='{}'::jsonb
        and jsonb_typeof(p_payload->'identity')='object'
        and ((p_payload->'identity') ?& array['repository','workflow_ref','workflow_sha','run_id','run_attempt','actor_id'])
        and p_payload#>>'{identity,repository}'='cristhianlujan/claude-persona-lf-patch'
        and p_payload#>>'{identity,workflow_sha}' ~ '^[0-9a-f]{40}$'
        and p_payload#>>'{identity,run_id}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,run_attempt}' ~ '^[1-9][0-9]*$'
        and p_payload#>>'{identity,actor_id}' ~ '^[1-9][0-9]*$'
        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar')
          and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$')
          or (p_payload->>'op'='rechazo_fila' and p_payload->>'disposition'='RECHAZADA'
            and p_payload->>'version'='0' and p_payload->'regla'='null'::jsonb
            and p_payload#>>'{identity,negocio}' in ('plataforma','lf_ops','saly')
            and p_payload#>>'{identity,indice}' ~ '^[1-9][0-9]*$'))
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
$function$;

RESET ROLE;
REVOKE CREATE ON SCHEMA private FROM lf_governance_owner_v3;
REVOKE lf_governance_owner_v3 FROM postgres GRANTED BY postgres;

INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO','PROPUESTA','Falta proponente acreditado','Enviar REVISION con origen.proponente real y su referencia.'),
 ('NUCLEO_DOOR_REJECTED','PROPUESTA','Puerta o catálogo rechazado','Revisar los controles y referencias del catálogo del negocio y reenviar solo la fila corregida.'),
 ('NUCLEO_REQUEST_PIN_STALE','PROPUESTA','Versión de paquete obsoleta','Recuperar versión y hash de paquete actuales antes de reemitir.'),
 ('NUCLEO_REQUEST_SCHEMA_INVALID','PROPUESTA','La fila no cumple G05','Corregir los campos de la operación y reenviar la fila.'),
 ('NUCLEO_BUSINESS_INVALID','PROPUESTA','Negocio desconocido','Indicar plataforma, lf_ops o saly.')
 ON CONFLICT (codigo) DO NOTHING;
INSERT INTO saly.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO','PROPUESTA','Falta proponente acreditado','Enviar REVISION con origen.proponente real y su referencia.'),
 ('NUCLEO_DOOR_REJECTED','PROPUESTA','Puerta o catálogo rechazado','Revisar los controles y referencias del catálogo del negocio y reenviar solo la fila corregida.'),
 ('NUCLEO_REQUEST_PIN_STALE','PROPUESTA','Versión de paquete obsoleta','Recuperar versión y hash de paquete actuales antes de reemitir.'),
 ('NUCLEO_REQUEST_SCHEMA_INVALID','PROPUESTA','La fila no cumple G05','Corregir los campos de la operación y reenviar la fila.'),
 ('NUCLEO_BUSINESS_INVALID','PROPUESTA','Negocio desconocido','Indicar plataforma, lf_ops o saly.')
 ON CONFLICT (codigo) DO NOTHING;
INSERT INTO lf_ops.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO','PROPUESTA','Falta proponente acreditado','Enviar REVISION con origen.proponente real y su referencia.'),
 ('NUCLEO_DOOR_REJECTED','PROPUESTA','Puerta o catálogo rechazado','Revisar los controles y referencias del catálogo del negocio y reenviar solo la fila corregida.'),
 ('NUCLEO_REQUEST_PIN_STALE','PROPUESTA','Versión de paquete obsoleta','Recuperar versión y hash de paquete actuales antes de reemitir.'),
 ('NUCLEO_REQUEST_SCHEMA_INVALID','PROPUESTA','La fila no cumple G05','Corregir los campos de la operación y reenviar la fila.'),
 ('NUCLEO_BUSINESS_INVALID','PROPUESTA','Negocio desconocido','Indicar plataforma, lf_ops o saly.')
 ON CONFLICT (codigo) DO NOTHING;
CREATE OR REPLACE FUNCTION public.lf_nucleo_rule_governed_v1(p_request jsonb, p_request_preimage text, p_request_sha256 text, p_oidc_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 f jsonb:='[]'; report jsonb; claims jsonb; caller0 jsonb; receipt jsonb; prior jsonb;
 op0 text:=p_request->>'op'; code0 text:=p_request->>'regla'; data0 jsonb:=p_request->'payload';
 v integer; expected0 integer; package0 text; hash0 text; result0 jsonb;
 execution0 text; now0 bigint:=extract(epoch FROM clock_timestamp())::bigint;
 disposition0 text; message0 text; error0 text; action0 text; signature0 text; proposer0 text;
 negocio0 text:=CASE WHEN p_request ? 'negocio' THEN p_request->>'negocio' ELSE 'plataforma' END;
 batch0 boolean:=p_request ? 'reglas';
 items jsonb; item jsonb; pos int:=0; cat jsonb; outputs jsonb:='[]';
 base_identity jsonb; original jsonb;
BEGIN
 IF negocio0 IS NULL OR negocio0 NOT IN ('plataforma','lf_ops','saly') THEN
  f:=f||jsonb_build_object('domain','negocio','code','NUCLEO_BUSINESS_INVALID','action','Indicar plataforma, lf_ops o saly.');
 END IF;
 IF batch0 THEN
  items:=p_request->'reglas';
  IF p_request->>'schema_version' IS DISTINCT FROM 'LF_NUCLEO_RULE_REQUEST_V1'
     OR (p_request-array['schema_version','negocio','reglas'])<>'{}'::jsonb
     OR jsonb_typeof(items) IS DISTINCT FROM 'array' OR items='[]'::jsonb THEN
   f:=f||jsonb_build_object('domain','envelope','code','NUCLEO_REQUEST_SCHEMA_INVALID','action','Enviar reglas como lista no vacía con negocio único.');
  END IF;
 ELSE
  items:=jsonb_build_array(p_request-'negocio');
 END IF;
 BEGIN
  IF p_request_sha256 IS NULL OR p_request_sha256 !~ '^[0-9a-f]{64}$'
    OR octet_length(p_request_preimage)>65536 OR p_request_preimage::jsonb IS DISTINCT FROM p_request
    OR encode(sha256(convert_to(p_request_preimage,'UTF8')),'hex') IS DISTINCT FROM p_request_sha256 THEN
   RAISE EXCEPTION 'request hash invalid';
  END IF;
 EXCEPTION WHEN others THEN
  f:=f||jsonb_build_object('domain','request_hash','code','NUCLEO_REQUEST_HASH_INVALID','action','Reenviar el Issue exacto por el Edge gobernado para recalcular la huella.');
 END;
 BEGIN
  signature0:=private.fn_lf_pg01_rs256_verify_v1(p_oidc_token);
  claims:=private.fn_lf_pg01_jwt_part_v1(p_oidc_token,2);
 EXCEPTION WHEN others THEN
  f:=f||jsonb_build_object('domain','oidc_signature','code','NUCLEO_OIDC_SIGNATURE_INVALID','action','Obtener un token OIDC vigente del workflow autorizado y reconciliar su clave pública.');
 END;
 IF claims IS NOT NULL THEN
  IF claims->>'iss' IS DISTINCT FROM 'https://token.actions.githubusercontent.com'
   OR claims->>'aud' IS DISTINCT FROM 'lf-profiles-governance-caller-v1'
   OR claims->>'repository' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
   OR claims->>'repository_id' IS DISTINCT FROM '1244397752'
   OR claims->>'ref' IS DISTINCT FROM 'refs/heads/main'
   OR claims->>'workflow_ref' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
   OR claims->>'event_name' IS DISTINCT FROM 'issues'
   OR claims->>'environment' IS DISTINCT FROM 'lf-edge-deploy'
   OR (claims ? 'job_workflow_ref' AND claims->>'job_workflow_ref' IS DISTINCT FROM claims->>'workflow_ref') THEN
   f:=f||jsonb_build_object('domain','oidc_scope','code','NUCLEO_OIDC_SCOPE_INVALID','action','Usar el workflow main, evento Issue y entorno autorizados.');
  END IF;
  IF coalesce(claims->>'run_id','') !~ '^[1-9][0-9]{0,29}$'
   OR coalesce(claims->>'run_attempt','') !~ '^[1-9][0-9]{0,9}$'
   OR coalesce(claims->>'workflow_sha','') !~ '^[0-9a-f]{40}$' THEN
   f:=f||jsonb_build_object('domain','oidc_identity','code','NUCLEO_OIDC_IDENTITY_INVALID','action','Recuperar identidad firmada del run y revisión del workflow.');
  END IF;
  -- The technical lane alone is not human approval; only the repository owner
  -- may authorize a mutation by labeling the exact Issue event.
  IF claims->>'repository_owner_id' IS DISTINCT FROM '259964988'
    OR claims->>'actor_id' IS DISTINCT FROM claims->>'repository_owner_id' THEN
   f:=f||jsonb_build_object('domain','owner_authority','code','NUCLEO_OIDC_OWNER_REQUIRED','action','El dueño debe autorizar el Issue exacto mediante el workflow gobernado.');
  END IF;
  IF coalesce(claims->>'exp','') !~ '^[0-9]{1,12}$'
    OR coalesce(claims->>'iat','') !~ '^[0-9]{1,12}$'
    OR coalesce(claims->>'nbf','') !~ '^[0-9]{1,12}$' THEN
   f:=f||jsonb_build_object('domain','oidc_clock','code','NUCLEO_OIDC_CLOCK_INVALID','action','Solicitar un token OIDC nuevo.');
  ELSIF (claims->>'exp')::bigint<=now0 OR (claims->>'iat')::bigint>now0+60
    OR (claims->>'nbf')::bigint>now0+60 THEN
   f:=f||jsonb_build_object('domain','oidc_clock','code','NUCLEO_OIDC_CLOCK_INVALID','action','Solicitar un token OIDC nuevo.');
  END IF;
 END IF;
 IF jsonb_array_length(f)>0 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','NUCLEO_GOVERNED_ADMISSION_FAILED','action','Corregir todos los fallos y reemitir por el Issue gobernado.',
    'validation_report',jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f)));
 END IF;
 caller0:=jsonb_build_object('repository',claims->>'repository','workflow_ref',claims->>'workflow_ref','workflow_sha',claims->>'workflow_sha',
   'run_id',claims->>'run_id','run_attempt',claims->>'run_attempt','actor_id',claims->>'actor_id');
 execution0:='GITHUB-OIDC-NUCLEO-'||(claims->>'run_id')||'-R'||(claims->>'run_attempt');
 PERFORM pg_advisory_xact_lock(hashtextextended(execution0,0));

 base_identity:=caller0;
 SELECT jsonb_agg(e.payload ORDER BY e.id) INTO prior FROM public.lf_eventos e
 WHERE e.evento_tipo='GOVERNANCE_AUDIT' AND e.created_by_execution_id=execution0
   AND e.payload->>'producer'='NUCLEO_RULE_GOVERNED_OIDC_V1';
 IF prior IS NOT NULL THEN
  IF jsonb_array_length(prior)<>jsonb_array_length(items) OR EXISTS(
   SELECT FROM jsonb_array_elements(prior) WITH ORDINALITY a(e,i)
   CROSS JOIN LATERAL (SELECT e->'nucleo_receipt' AS r) t
   WHERE r->>'request_sha256' IS DISTINCT FROM p_request_sha256
     OR ((r->'identity')-array['negocio','indice']) IS DISTINCT FROM base_identity
     OR coalesce(r#>>'{identity,negocio}','plataforma')<>negocio0
     OR coalesce(r#>>'{identity,indice}','1')<>i::text
     OR private.fn_lf_typed_evidence_payload_valid_v3('nucleo-rule-governed-receipt/v1',r) IS NOT TRUE
  ) THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','NUCLEO_OIDC_RUN_REPLAY_MISMATCH','action','Usar un Issue y run nuevos para otra solicitud.');
  END IF;
  SELECT jsonb_agg(jsonb_build_object('outcome','OK','receipt',e->'nucleo_receipt','result',e->'result','replayed',true) ORDER BY i)
    INTO outputs FROM jsonb_array_elements(prior) WITH ORDINALITY a(e,i);
  RETURN CASE WHEN batch0 THEN jsonb_build_object('outcome','OK','results',outputs,'replayed',true) ELSE outputs->0 END;
 END IF;
 -- Lock in stable order, sharing the exact promotion key used by each existing door.
 PERFORM pg_advisory_xact_lock(k) FROM (
   SELECT DISTINCT hashtextextended('nucleo_promover:'||(x->>'regla'),0) k FROM jsonb_array_elements(items) x
   ORDER BY 1) locks;
 FOR original IN SELECT value FROM jsonb_array_elements(items) LOOP
  pos:=pos+1;
  caller0:=base_identity||jsonb_build_object('negocio',negocio0,'indice',pos);
  item:=CASE WHEN batch0 AND jsonb_typeof(original)='object' THEN
    jsonb_build_object('schema_version',p_request->'schema_version')||original ELSE original END;
  cat:=item->'catalogo';
  IF jsonb_typeof(item)='object' THEN item:=item-'catalogo'; END IF;
  op0:=item->>'op'; code0:=item->>'regla'; data0:=item->'payload';
  v:=0; hash0:=NULL; package0:=NULL; result0:=NULL; f:='[]'; action0:=NULL;
  BEGIN
 IF private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',item) IS NOT TRUE THEN
  f:=f||jsonb_build_object('domain','G05','code','NUCLEO_REQUEST_SCHEMA_INVALID','action','Corregir los campos y tipos del esquema LF_NUCLEO_RULE_REQUEST_V1.');
 END IF;
 IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar') THEN
  f:=f||jsonb_build_object('domain','operation','code','NUCLEO_REQUEST_OP_INVALID','action','Usar proponer, juzgar, promover o deprecar.');
 END IF;
 IF code0 IS NULL OR code0 !~ '^[A-Z][A-Z0-9_-]{1,159}$' THEN
  f:=f||jsonb_build_object('domain','rule','code','NUCLEO_REQUEST_RULE_INVALID','action','Indicar el código exacto de la regla.');
 END IF;
 IF coalesce(item->>'expected_version','') !~ '^(0|[1-9][0-9]{0,8})$' THEN
  f:=f||jsonb_build_object('domain','version','code','NUCLEO_REQUEST_VERSION_INVALID','action','Indicar versión actual o 0 para NUEVA.');
 ELSE expected0:=(item->>'expected_version')::integer; END IF;
 IF jsonb_typeof(data0) IS DISTINCT FROM 'object' THEN
  f:=f||jsonb_build_object('domain','payload','code','NUCLEO_REQUEST_PAYLOAD_INVALID','action','Enviar el payload de la puerta como objeto.');
 END IF;

 IF cat IS NOT NULL AND (op0 IS DISTINCT FROM 'proponer' OR jsonb_typeof(cat)<>'object'
    OR (cat-array['nodos','familias','autoridades','hechos','vocabulario','casuisticas'])<>'{}'::jsonb) THEN
  f:=f||jsonb_build_object('domain','catalogo','code','NUCLEO_REQUEST_SCHEMA_INVALID','action','Adjuntar altas de catálogo solo a proponer.');
 END IF;
 IF jsonb_array_length(f)>0 THEN
  result0:=jsonb_build_object('validation_report',jsonb_build_object('schema_version','lf-validation-report/v1',
    'verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f)));
  RAISE EXCEPTION 'NUCLEO_REQUEST_SCHEMA_INVALID';
 END IF;
 CASE negocio0
 WHEN 'plataforma' THEN
 SELECT x.version,x.hash,x.origen->>'proponente' INTO v,hash0,proposer0 FROM plataforma.nucleo_regla_versiones x
  WHERE x.regla=code0 AND (op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')
  AND (op0<>'deprecar' OR (x.estado='PUBLICADA' AND x.vigente_hasta IS NULL))
  ORDER BY x.version DESC LIMIT 1;
 v:=coalesce(v,0);
 IF v>0 THEN package0:=plataforma.nucleo_hash_paquete_v1(code0,v); END IF;
 WHEN 'lf_ops' THEN
 SELECT x.version,x.hash,x.origen->>'proponente' INTO v,hash0,proposer0 FROM lf_ops.nucleo_regla_versiones x
  WHERE x.regla=code0 AND (op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')
  AND (op0<>'deprecar' OR (x.estado='PUBLICADA' AND x.vigente_hasta IS NULL))
  ORDER BY x.version DESC LIMIT 1;
 v:=coalesce(v,0);
 IF v>0 THEN package0:=lf_ops.nucleo_hash_paquete_v1(code0,v); END IF;
 WHEN 'saly' THEN
 SELECT x.version,x.hash,x.origen->>'proponente' INTO v,hash0,proposer0 FROM saly.nucleo_regla_versiones x
  WHERE x.regla=code0 AND (op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')
  AND (op0<>'deprecar' OR (x.estado='PUBLICADA' AND x.vigente_hasta IS NULL))
  ORDER BY x.version DESC LIMIT 1;
 v:=coalesce(v,0);
 IF v>0 THEN package0:=saly.nucleo_hash_paquete_v1(code0,v); END IF;
 END CASE;

 IF v IS DISTINCT FROM expected0 OR package0 IS DISTINCT FROM item->>'expected_hash' THEN
  RAISE EXCEPTION 'NUCLEO_REQUEST_PIN_STALE';
 END IF;
 IF op0='proponer' THEN
  IF upper(data0->>'tipo')='REVISION' AND coalesce(data0#>>'{origen,proponente}','') !~ '^[A-Z][A-Z0-9_-]{1,79}$' THEN
   RAISE EXCEPTION 'NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO';
  END IF;
  -- Static SQL. Insert-only, never change a pre-existing catalog row.
 CASE negocio0
 WHEN 'plataforma' THEN
  IF cat IS NOT NULL THEN
   INSERT INTO plataforma.nucleo_nodos(codigo,padre,nivel,nota)
    SELECT codigo,padre,'MODULO',nota FROM jsonb_to_recordset(cat->'nodos') x(codigo text,padre text,nota text);
   INSERT INTO plataforma.nucleo_familias(codigo,dominio,origen,descripcion,tipo,estado,min_pruebas)
    SELECT codigo,dominio,origen,descripcion,tipo,coalesce(estado,'EN_FORMACION'),coalesce(min_pruebas,2)
    FROM jsonb_to_recordset(cat->'familias') x(codigo text,dominio text,origen text,descripcion text,tipo text,estado text,min_pruebas int);
   INSERT INTO plataforma.nucleo_autoridades(codigo,tipo,descripcion)
    SELECT codigo,tipo,descripcion FROM jsonb_to_recordset(cat->'autoridades') x(codigo text,tipo text,descripcion text);
   INSERT INTO plataforma.nucleo_hechos(codigo,campo_id,tipo_dato,unidad,descripcion,tabla_ref,columna_ref)
    SELECT * FROM jsonb_to_recordset(cat->'hechos') x(codigo text,campo_id int,tipo_dato text,unidad text,descripcion text,tabla_ref text,columna_ref text);
   INSERT INTO plataforma.nucleo_familia_vocabulario(familia,hecho,origen)
    SELECT * FROM jsonb_to_recordset(cat->'vocabulario') x(familia text,hecho text,origen text);
   INSERT INTO plataforma.nucleo_casuisticas(familia,naturaleza,codigo,descripcion,forma)
    SELECT familia,naturaleza,codigo,descripcion,coalesce(forma,'TODAS')
    FROM jsonb_to_recordset(cat->'casuisticas') x(familia text,naturaleza text,codigo text,descripcion text,forma text);
  END IF;
  result0:=plataforma.nucleo_regla_proponer_v1(data0,true);
 WHEN 'lf_ops' THEN
  IF cat IS NOT NULL THEN
   INSERT INTO lf_ops.nucleo_nodos(codigo,padre,nivel,nota)
    SELECT codigo,padre,'MODULO',nota FROM jsonb_to_recordset(cat->'nodos') x(codigo text,padre text,nota text);
   INSERT INTO lf_ops.nucleo_familias(codigo,dominio,origen,descripcion,tipo,estado,min_pruebas)
    SELECT codigo,dominio,origen,descripcion,tipo,coalesce(estado,'EN_FORMACION'),coalesce(min_pruebas,2)
    FROM jsonb_to_recordset(cat->'familias') x(codigo text,dominio text,origen text,descripcion text,tipo text,estado text,min_pruebas int);
   INSERT INTO lf_ops.nucleo_autoridades(codigo,tipo,descripcion)
    SELECT codigo,tipo,descripcion FROM jsonb_to_recordset(cat->'autoridades') x(codigo text,tipo text,descripcion text);
   INSERT INTO lf_ops.nucleo_hechos(codigo,campo_id,tipo_dato,unidad,descripcion,tabla_ref,columna_ref)
    SELECT * FROM jsonb_to_recordset(cat->'hechos') x(codigo text,campo_id int,tipo_dato text,unidad text,descripcion text,tabla_ref text,columna_ref text);
   INSERT INTO lf_ops.nucleo_familia_vocabulario(familia,hecho,origen)
    SELECT * FROM jsonb_to_recordset(cat->'vocabulario') x(familia text,hecho text,origen text);
   INSERT INTO lf_ops.nucleo_casuisticas(familia,naturaleza,codigo,descripcion,forma)
    SELECT familia,naturaleza,codigo,descripcion,coalesce(forma,'TODAS')
    FROM jsonb_to_recordset(cat->'casuisticas') x(familia text,naturaleza text,codigo text,descripcion text,forma text);
  END IF;
  result0:=lf_ops.nucleo_regla_proponer_v1(data0,true);
 WHEN 'saly' THEN
  IF cat IS NOT NULL THEN
   INSERT INTO saly.nucleo_nodos(codigo,padre,nivel,nota)
    SELECT codigo,padre,'MODULO',nota FROM jsonb_to_recordset(cat->'nodos') x(codigo text,padre text,nota text);
   INSERT INTO saly.nucleo_familias(codigo,dominio,origen,descripcion,tipo,estado,min_pruebas)
    SELECT codigo,dominio,origen,descripcion,tipo,coalesce(estado,'EN_FORMACION'),coalesce(min_pruebas,2)
    FROM jsonb_to_recordset(cat->'familias') x(codigo text,dominio text,origen text,descripcion text,tipo text,estado text,min_pruebas int);
   INSERT INTO saly.nucleo_autoridades(codigo,tipo,descripcion)
    SELECT codigo,tipo,descripcion FROM jsonb_to_recordset(cat->'autoridades') x(codigo text,tipo text,descripcion text);
   INSERT INTO saly.nucleo_hechos(codigo,campo_id,tipo_dato,unidad,descripcion,tabla_ref,columna_ref)
    SELECT * FROM jsonb_to_recordset(cat->'hechos') x(codigo text,campo_id int,tipo_dato text,unidad text,descripcion text,tabla_ref text,columna_ref text);
   INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen)
    SELECT * FROM jsonb_to_recordset(cat->'vocabulario') x(familia text,hecho text,origen text);
   INSERT INTO saly.nucleo_casuisticas(familia,naturaleza,codigo,descripcion,forma)
    SELECT familia,naturaleza,codigo,descripcion,coalesce(forma,'TODAS')
    FROM jsonb_to_recordset(cat->'casuisticas') x(familia text,naturaleza text,codigo text,descripcion text,forma text);
  END IF;
  result0:=saly.nucleo_regla_proponer_v1(data0,true);
 END CASE;

  -- PROPUESTA v2 returns controles only. Keep native v3 report without rewriting it.
  IF NOT (result0 ? 'validation_report') THEN
   SELECT coalesce(jsonb_agg(jsonb_build_object('domain',x->>'control','code','NUCLEO_DOOR_REJECTED',
     'action',coalesce(nullif(x->>'detalle',''),'Revisar '||(x->>'control'))) ORDER BY i),'[]')
    INTO f FROM jsonb_array_elements(result0->'controles') WITH ORDINALITY a(x,i)
    WHERE (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean;
   result0:=result0||jsonb_build_object('validation_report',jsonb_build_object('schema_version','lf-validation-report/v1',
    'verdict',CASE WHEN f='[]'::jsonb THEN 'PASS' ELSE 'FAIL' END,'failure_count',jsonb_array_length(f),'failures',f));
  END IF;
  IF result0->>'resultado'='RECHAZADA' THEN RAISE EXCEPTION 'NUCLEO_DOOR_REJECTED'; END IF;
 ELSE
  IF op0='juzgar' THEN
   IF proposer0 IS NULL OR proposer0 !~ '^[A-Z][A-Z0-9_-]{1,79}$' THEN RAISE EXCEPTION 'NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO'; END IF;
   IF data0->>'hash_evaluado' IS DISTINCT FROM package0 THEN RAISE EXCEPTION 'NUCLEO_JUICIO_HASH_DISTINTO'; END IF;
  END IF;
 CASE negocio0
 WHEN 'plataforma' THEN
  result0:=CASE op0
   WHEN 'juzgar' THEN plataforma.nucleo_juicio_registrar_v1(data0)||jsonb_build_object('resultado','JUICIO_REGISTRADO')
   WHEN 'promover' THEN plataforma.nucleo_regla_promover_v1(code0,nullif(data0->'decision','null'::jsonb))
   WHEN 'deprecar' THEN plataforma.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo') END;
 WHEN 'lf_ops' THEN
  result0:=CASE op0
   WHEN 'juzgar' THEN lf_ops.nucleo_juicio_registrar_v1(data0)||jsonb_build_object('resultado','JUICIO_REGISTRADO')
   WHEN 'promover' THEN lf_ops.nucleo_regla_promover_v1(code0,nullif(data0->'decision','null'::jsonb))
   WHEN 'deprecar' THEN lf_ops.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo') END;
 WHEN 'saly' THEN
  result0:=CASE op0
   WHEN 'juzgar' THEN saly.nucleo_juicio_registrar_v1(data0)||jsonb_build_object('resultado','JUICIO_REGISTRADO')
   WHEN 'promover' THEN saly.nucleo_regla_promover_v1(code0,nullif(data0->'decision','null'::jsonb))
   WHEN 'deprecar' THEN saly.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo') END;
 END CASE;

 END IF;
 disposition0:=coalesce(result0->>'resultado',result0->>'estado','INDETERMINADA');
 IF result0->>'version' ~ '^[1-9][0-9]*$' THEN v:=(result0->>'version')::integer; END IF;
 IF v>0 THEN
 CASE negocio0
 WHEN 'plataforma' THEN
  SELECT x.hash INTO hash0 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v;
  package0:=plataforma.nucleo_hash_paquete_v1(code0,v);
 WHEN 'lf_ops' THEN
  SELECT x.hash INTO hash0 FROM lf_ops.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v;
  package0:=lf_ops.nucleo_hash_paquete_v1(code0,v);
 WHEN 'saly' THEN
  SELECT x.hash INTO hash0 FROM saly.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v;
  package0:=saly.nucleo_hash_paquete_v1(code0,v);
 END CASE;

 END IF;
 EXCEPTION WHEN others THEN

  error0:=split_part(SQLERRM,':',1);
 CASE negocio0
 WHEN 'plataforma' THEN
  SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=error0;
 WHEN 'lf_ops' THEN
  SELECT accion INTO action0 FROM lf_ops.nucleo_errores WHERE codigo=error0;
 WHEN 'saly' THEN
  SELECT accion INTO action0 FROM saly.nucleo_errores WHERE codigo=error0;
 END CASE;

  IF v IS NULL OR package0 IS NULL OR hash0 IS NULL THEN v:=0; hash0:=NULL; package0:=NULL; END IF;
  IF action0 IS NULL THEN error0:='NUCLEO_DOOR_REJECTED'; action0:='Revisar puerta, catálogo y referencias del negocio antes de reenviar la fila.'; END IF;
  result0:=coalesce(result0,'{}')||jsonb_build_object('code',error0,'action',action0); disposition0:='RECHAZADA';
  IF NOT batch0 AND error0 IN ('NUCLEO_REQUEST_PIN_STALE','NUCLEO_REQUEST_SCHEMA_INVALID') THEN
   RETURN result0||jsonb_build_object('outcome','BLOCKED');
  END IF;
 END;
 -- A malformed row is identified by its signed envelope and ordinal, never by a fabricated rule.
 IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar')
    OR code0 IS NULL OR code0 !~ '^[A-Z][A-Z0-9_-]{1,159}$' THEN
  op0:='rechazo_fila'; code0:=NULL;
 END IF;
 receipt:=jsonb_build_object('evidence_schema_version','nucleo-rule-governed-receipt/v1','identity',caller0,'op',op0,'regla',code0,
  'version',v,'package_sha256',package0,'version_sha256',hash0,'request_sha256',p_request_sha256,'disposition',disposition0);
 receipt:=receipt||jsonb_build_object('receipt_sha256',encode(sha256(convert_to(receipt::text,'UTF8')),'hex'));
 IF private.fn_lf_typed_evidence_payload_valid_v3('nucleo-rule-governed-receipt/v1',receipt) IS NOT TRUE THEN
  RAISE EXCEPTION 'NUCLEO_RECEIPT_INVALID' USING HINT='Revisar el registro G05 y la identidad de la versión; toda la operación se revierte.';
 END IF;
 -- Existing immutable operational audit; no acceptance declared. The nested
 -- receipt has independently passed G05. Audit and door are atomic.
 INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,created_by_execution_id)
 VALUES('GOVERNANCE_AUDIT','NUCLEO_RULE',coalesce(code0,execution0||'-'||pos),'Operación de regla mediante autoridad OIDC','INFO',
  jsonb_build_object('evidence_schema_version','operational-event/v2','execution_id',execution0,
   'producer','NUCLEO_RULE_GOVERNED_OIDC_V1','purpose','Auditar operación normativa con identidad y huella',
   'acceptance_declared',false,'negocio',negocio0,'result',result0,'occurred_at',clock_timestamp(),'nucleo_receipt',receipt),
  'GITHUB_OIDC',execution0);

 outputs:=outputs||jsonb_build_object('outcome','OK','receipt',receipt,'result',result0,'replayed',false);
 END LOOP;
 RETURN CASE WHEN batch0 THEN jsonb_build_object('outcome','OK','results',outputs,'replayed',false) ELSE outputs->0 END;
END $function$;
COMMIT;
