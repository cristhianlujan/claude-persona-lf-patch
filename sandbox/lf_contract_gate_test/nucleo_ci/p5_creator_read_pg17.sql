-- Disposable clone only. Snapshot of the deployed preimages for the focused test.
-- These functions are used to verify definition digests. The P5b native fixture
-- still owns the isolated lease adapter and calls the common recorder.
SET check_function_bodies=off;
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
        and p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar')
        and jsonb_typeof(p_payload->'regla')='string'
        and p_payload->>'regla' ~ '^[A-Z][A-Z0-9_-]{1,159}$'
        and jsonb_typeof(p_payload->'expected_version')='number'
        and p_payload->>'expected_version' ~ '^(0|[1-9][0-9]{0,8})$'
        and ((p_payload->>'expected_version'='0' and p_payload->'expected_hash'='null'::jsonb)
             or (p_payload->>'expected_version'<>'0' and p_payload->>'expected_hash' ~ '^[0-9a-f]{64}$'))
        and jsonb_typeof(p_payload->'payload')='object'
        and case p_payload->>'op'
          when 'proponer' then p_payload#>>'{payload,codigo}'=p_payload->>'regla'
          when 'modulo_proponer' then ((p_payload->'payload') - array['proponente','nodos','ficha','contratos'])='{}'::jsonb
            and coalesce(p_payload#>>'{payload,proponente}','') ~ '^PERFIL-[A-Z0-9-]{1,79}$'
            and jsonb_typeof(p_payload#>'{payload,ficha}')='object'
            and jsonb_typeof(coalesce(p_payload#>'{payload,ficha,externos}','{}'))='object'
            and jsonb_typeof(coalesce(p_payload#>'{payload,contratos}','[]'))='array'
            and not exists(select 1 from jsonb_array_elements(coalesce(p_payload#>'{payload,contratos}','[]')) c(v)
              where jsonb_typeof(c.v) is distinct from 'object' or (c.v - array['codigo','entrega','recibe','que','si_falla','fuentes'])<>'{}'::jsonb)
            and jsonb_typeof(coalesce(p_payload#>'{payload,nodos}','[]'))='array'
            and not exists(select 1 from jsonb_array_elements(coalesce(p_payload#>'{payload,nodos}','[]')) n(v)
              where jsonb_typeof(n.v) is distinct from 'object' or (n.v - array['codigo','padre','nivel','nota'])<>'{}'::jsonb
              or coalesce(n.v->>'codigo','') !~ '^[A-Z][A-Z0-9_]{1,79}$' or coalesce(n.v->>'padre','') !~ '^[A-Z][A-Z0-9_]{1,79}$'
              or coalesce(n.v->>'nivel','') not in ('AMBITO','MODULO') or btrim(coalesce(n.v->>'nota',''))='')
          when 'implementacion_registrar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['nodos','evento','entorno','revision','evidencia_ref','ocurrido_en'])='{}'::jsonb
            and jsonb_typeof(p_payload#>'{payload,nodos}')='array'
            and not exists(select 1 from jsonb_array_elements(case when jsonb_typeof(p_payload#>'{payload,nodos}')='array' then p_payload#>'{payload,nodos}' else '[]' end) n(v) where jsonb_typeof(n.v) is distinct from 'string')
            and not exists(select 1 from unnest(array['evento','entorno','revision','evidencia_ref','ocurrido_en']) k
              where jsonb_typeof(p_payload->'payload'->k) is distinct from 'string')
          when 'modulo_aprobar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['perfil','ejecucion'])='{}'::jsonb
            and coalesce(p_payload#>>'{payload,perfil}','') ~ '^PERFIL-[A-Z0-9-]{1,79}$'
            and coalesce(p_payload#>>'{payload,ejecucion}','') ~ '^[A-Z][A-Z0-9_-]{4,159}$'
          when 'promover' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['decision'])='{}'::jsonb
            and (not ((p_payload->'payload') ? 'decision') or p_payload#>'{payload,decision}'='null'::jsonb
              or (jsonb_typeof(p_payload#>'{payload,decision}')='object'
               and ((p_payload#>'{payload,decision}') - array['autoridad','decision','motivo'])='{}'::jsonb
               and p_payload#>>'{payload,decision,decision}' in ('APROBAR','RECHAZAR')
               and length(btrim(p_payload#>>'{payload,decision,autoridad}'))>0
               and length(btrim(p_payload#>>'{payload,decision,motivo}'))>=10))
          when 'juzgar' then p_payload->>'expected_version'<>'0'
            and ((p_payload->'payload') - array['regla','hash_evaluado','veredicto','puntajes','juez','modo','revisor_es_productor','llamadas_modelo','evidencia_ref','aprobacion_perfil'])='{}'::jsonb
            and (not ((p_payload->'payload') ? 'aprobacion_perfil') or (
              p_payload#>>'{payload,veredicto}'='PASS'
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil}')='object'
              and ((p_payload#>'{payload,aprobacion_perfil}') - array['perfil','ejecucion'])='{}'::jsonb
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil,perfil}')='string'
              and p_payload#>>'{payload,aprobacion_perfil,perfil}' ~ '^PERFIL-[A-Z0-9-]{1,79}$'
              and jsonb_typeof(p_payload#>'{payload,aprobacion_perfil,ejecucion}')='string'
              and p_payload#>>'{payload,aprobacion_perfil,ejecucion}' ~ '^[A-Z][A-Z0-9_-]{4,159}$'))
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
        and ((p_payload->>'op' in ('proponer','promover','deprecar','juzgar','modulo_proponer','modulo_aprobar','implementacion_registrar')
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

CREATE OR REPLACE FUNCTION private.lf_d06_validation_plan_v1(p_execution_id text, p_step_id text, p_event text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ctx jsonb; st private.lf_lifecycle_stages_v1; node0 text; module0 text; schema0 text;
 at0 timestamptz:=statement_timestamp(); pin0 jsonb; pkg jsonb; moment jsonb; item jsonb;
 v record; g jsonb; groups0 jsonb; pair record; resolved jsonb; refs jsonb; disposition0 text;
 mode0 text; entry jsonb; plan0 jsonb; sets jsonb:='{"DUE":[],"SHADOW":[],"NOT_APPLICABLE":[]}';
 op0 text; step0 jsonb; step_count bigint; rules0 jsonb; verified boolean; no_rules boolean:=true;
BEGIN
 -- Discovery cannot require the very contract that a selected rule may need.
 SELECT operation_code INTO op0 FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(op0,p_step_id);
 node0:=st.nucleo_nodo;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 moment:=jsonb_build_object('operation_code',op0,'operation_revision_sha256',ctx->'operation_revision_sha256',
   'lifecycle_stage',st.stage,'event_contract_ref',ctx#>'{event,contract_ref}',
   'event_contract_sha256',ctx#>'{event,contract_sha256}','event_contract_version',ctx#>'{event,contract_version}',
   'effect_scope',CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END,'domain',ctx->'domain',
   'harness_action',p_event,'occurrence_schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1');
 -- An optional module only narrows CURRENT. An absent step leaves inherited
 -- rules visible. No mapped stage means no node from which to select a rule.
 SELECT c.output_payload,count(*) OVER () INTO step0,step_count FROM public.lf_operation_step_contracts c
 WHERE c.operation_code=op0 AND c.step_id=p_step_id AND c.status IN ('ACTIVE','ACTIVE_ENFORCEMENT')
 AND c.contract_code=ctx#>>'{stage,contract_code}';
 IF st.normative_basis='PINNED' THEN
   pin0:=private.lf_harness_normative_reference_readback_v1(p_execution_id,st.stage);
   IF pin0->>'state'='PINNED_REFERENCES_RESOLVED' THEN
     at0:=(pin0#>>'{manifest,at_utc}')::timestamptz;
   ELSE
     -- Inspect only the admitted references for membership. An unverifiable
     -- snapshot cannot authorize evaluation or a switch to CURRENT.
     rules0:=(private.lf_execution_pin_current_v1(p_execution_id,'RULE_PACKAGE','GLOBAL')).pin_payload
       #>ARRAY['normative_reference_snapshot','scopes',st.stage,'manifest','rules'];
     at0:=NULL;
   END IF;
 ELSIF st.normative_basis='CURRENT' THEN
   IF step_count=1 THEN module0:=step0->>'nucleo_nodo'; END IF;
   IF EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=module0 AND padre=node0 AND codigo LIKE 'MODULO.%')
   THEN node0:=module0; END IF;
 END IF;
 IF at0 IS NOT NULL AND EXISTS(SELECT FROM plataforma.nucleo_nodos WHERE codigo=node0) THEN
   pkg:=plataforma.nucleo_consumo_paquete_v1(node0,at0,moment);
   rules0:=pkg#>'{manifest,rules}';
   IF pkg->>'status' IS DISTINCT FROM 'COMPOSED' THEN
     -- The same selector used by the composer can still identify obligations
     -- when a parameter or historical reference prevents materialization.
     SELECT jsonb_agg(jsonb_build_object('rule_code',a.regla,'revision',a.version,'disposition',a.detalle))
       INTO rules0 FROM plataforma.nucleo_aplicabilidad_current_v1(node0,at0,moment) a;
   END IF;
   IF pin0 IS NOT NULL THEN
     -- Membership is fixed at admission, even when recomposition lost a rule.
     -- Only the matching revision can supply the current moment's disposition.
     SELECT jsonb_agg(coalesce(cur.ref,admitted.ref)) INTO rules0
     FROM jsonb_array_elements(pin0#>'{manifest,rules}') admitted(ref)
     LEFT JOIN jsonb_array_elements(rules0) cur(ref)
       ON cur.ref->>'rule_code'=admitted.ref->>'rule_code' AND cur.ref->'revision'=admitted.ref->'revision';
   END IF;
 END IF;
 -- Match the condition's actual facts, never a caller or resolver prefix.
 FOR v IN
   SELECT DISTINCT r.ref,x.condicion,x.ficha,x.efecto FROM jsonb_array_elements(rules0) r(ref)
   JOIN plataforma.nucleo_regla_versiones x ON x.regla=r.ref->>'rule_code'
     AND x.version::text=r.ref->>'revision' AND x.estado='PUBLICADA'
   WHERE EXISTS(SELECT FROM jsonb_path_query(x.condicion,'$.**.hecho') f(fact)
     JOIN plataforma.nucleo_hechos h ON h.codigo=f.fact#>>'{}'
     JOIN private.lf_component_revisions_v1 c ON c.component_code=h.codigo AND c.component_type='VALIDATOR')
   ORDER BY r.ref
 LOOP
   no_rules:=false;
   item:=v.ref;
   groups0:=item->'disposition';
   IF item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN
     groups0:=plataforma.nucleo_aplicabilidad_grupos_v1(v.condicion,v.ficha->'aplicabilidad',moment);
   END IF;
   FOR g IN SELECT value FROM jsonb_array_elements(CASE
     WHEN jsonb_typeof(v.ficha#>'{aplicabilidad,groups}')='array' AND v.ficha#>'{aplicabilidad,groups}'<>'[]'::jsonb
     THEN v.ficha#>'{aplicabilidad,groups}' ELSE '[{"condition_path":[]}]'::jsonb END) LOOP
     IF NOT EXISTS(SELECT FROM jsonb_path_query(v.condicion#>ARRAY(SELECT jsonb_array_elements_text(g->'condition_path')),
         '$.**.hecho') f(fact) JOIN private.lf_component_revisions_v1 c
         ON c.component_type='VALIDATOR' AND c.component_code=f.fact#>>'{}')
     THEN CONTINUE; END IF;
     SELECT x->>'disposition' INTO disposition0 FROM jsonb_array_elements(groups0->'groups') x
      WHERE x->'condition_path'=g->'condition_path';
     mode0:=CASE WHEN disposition0='NOT_DUE' THEN 'NOT_APPLICABLE'
       WHEN item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT' THEN 'SHADOW' ELSE 'DUE' END;
     refs:='[]';
     FOR pair IN SELECT * FROM jsonb_each_text(g->'fact_resolver_refs') ORDER BY key LOOP
       BEGIN
         resolved:=private.lf_d06_validator_resolve_v1(pair.key,pair.value,st.normative_basis);
       EXCEPTION WHEN OTHERS THEN resolved:=NULL; END;
       refs:=refs||jsonb_build_array(jsonb_build_object('fact',pair.key,'ref',pair.value,'component',resolved));
     END LOOP;
     entry:=jsonb_build_object('domain',(item->>'rule_code')||'/'||(g->'condition_path')::text,
       'rule',item-'disposition','path',g->'condition_path','node',v.ficha->>'alcance',
       'disposition',disposition0,'validators',refs,'code',v.ficha->>'codigo_resultado','effect',v.efecto);
     sets:=jsonb_set(sets,ARRAY[mode0],(sets->mode0)||jsonb_build_array(entry));
   END LOOP;
 END LOOP;
 -- Contract, schema and replay checks are requirements of executable groups
 -- only. Missing evidence in a shadow must never become a required failure.
 IF sets->'DUE'<>'[]'::jsonb OR sets->'SHADOW'<>'[]'::jsonb THEN
   SELECT CASE WHEN step0 ? 'evidence_schema_version' THEN
     CASE WHEN (step0->>'evidence_schema_version')=ANY(e.allowed_evidence_schemas)
       THEN step0->>'evidence_schema_version' END
     WHEN cardinality(e.allowed_evidence_schemas)=1 THEN e.allowed_evidence_schemas[1] END
   INTO schema0 FROM private.lf_event_type_contracts_v2 e
   WHERE e.event_type=ctx#>>'{event,event_code}' AND e.active AND e.contract_sha256=ctx#>>'{event,contract_sha256}'
     AND e.contract_version::text=ctx#>>'{event,contract_version}';
   verified:=step_count=1 AND (module0 IS NULL OR module0=node0)
     AND ctx->>'state'='PRESENT' AND ctx->>'execution_id'=p_execution_id AND ctx->>'operation_code'=op0
     AND ctx#>>'{stage,lifecycle_stage}'=st.stage AND ctx#>>'{stage,step_id}'=p_step_id
     AND ctx#>>'{event,state}'='PRESENT' AND ctx#>>'{harness,lifecycle_contract_state}'='DECLARED'
     AND ctx#>>'{harness,step_contract_pin_match}' IS DISTINCT FROM 'false'
     AND pkg->>'status'='COMPOSED' AND pkg#>>'{manifest,node_ref}'=node0
     AND pkg->>'digest'=private.lf_sha256_jsonb_v1(pkg->'manifest')
     AND plataforma.nucleo_consumo_paquete_releer_v1(pkg->'manifest',pkg->>'digest')->>'status'='REPLAYABLE_REFERENCES';
   IF pin0 IS NOT NULL THEN
     verified:=verified AND pin0->>'state'='PINNED_REFERENCES_RESOLVED'
       AND ctx#>>'{harness,step_contract_pin_match}'='true'
       AND private.lf_recorder_revision_matches_v1(p_execution_id,(private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256,ctx->>'operation_revision_sha256')
       AND (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
         FROM jsonb_array_elements(pin0#>'{manifest,rules}') r) IS NOT DISTINCT FROM
        (SELECT jsonb_agg(r-ARRAY['applicability','disposition'] ORDER BY r->>'rule_code')
         FROM jsonb_array_elements(pkg#>'{manifest,rules}') r);
   END IF;
   IF sets->'DUE'<>'[]'::jsonb AND (verified IS NOT TRUE OR
      EXISTS(SELECT FROM jsonb_array_elements(sets->'DUE') d WHERE d->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE') OR
      (schema0 IS NULL AND jsonb_path_exists(sets,'$.DUE[*].validators[*] ? (@.fact == "live_evidence_valid")')))
   THEN RAISE EXCEPTION 'DUE_PLAN_UNVERIFIED'; END IF;
 END IF;
 plan0:=sets||jsonb_build_object('state','PLANNED','basis',st.normative_basis,'node',node0,
   'execution_id',p_execution_id,'step_id',p_step_id,'event',p_event,'context_sha256',private.lf_sha256_jsonb_v1(ctx),
   'package_digest',pkg->>'digest','at_utc',pkg#>>'{manifest,at_utc}','pin_digest',pin0->>'digest',
   'schema',schema0,'registry_sha256',(SELECT registry_sha256 FROM private.lf_typed_evidence_schema_registry_v3
     WHERE schema_version=schema0 AND active),'effect_authority',false);
 IF no_rules THEN plan0:=plan0||'{"reason":"NO_VALIDATOR_RULES"}'::jsonb;
 ELSIF verified IS NOT TRUE AND sets->'SHADOW'<>'[]'::jsonb THEN
   plan0:=plan0||'{"reason":"SHADOW_PLAN_UNVERIFIED"}'::jsonb;
 END IF;
 RETURN plan0||jsonb_build_object('digest',private.lf_sha256_jsonb_v1(plan0));
EXCEPTION WHEN OTHERS THEN
 RETURN jsonb_build_object('state','INVALID','code','TESTING_OBLIGATIONS_LIVE_PLAN','effect_authority',false);
END $function$;

CREATE OR REPLACE FUNCTION public.lf_record_creacion_perfil_step_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_blocking_codes jsonb := '[]'::jsonb;
  v_result jsonb;
  v_trust jsonb;
  v_native_assertions jsonb;
  v_judge public.lf_operation_judges%rowtype;
  v_evidence_key text;
  v_gate jsonb;
  v_depth_design jsonb;
  v_depth_evidence jsonb;
  v_depth_matrix jsonb;
  v_depth_valid boolean;
begin
  if p_execution_id is null or p_execution_id = '' or p_step_id is null or p_step_id = '' then return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_MISSING'); end if;
  if p_step_id = 'init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE'); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload) <> 'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID'); end if;
  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code <> 'CREACION_PERFIL_LF' or v_execution.target_type <> 'PERFIL' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID'); end if;
  if v_execution.status <> 'IN_PROGRESS' and not (
    p_step_id='report_output' and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;
  select * into v_step from public.lf_operation_steps where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE'); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and status='ACTIVE';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_MISSING'); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code='CREACION_PERFIL_LF' and step_id=p_step_id and status='ACTIVE_ENFORCEMENT';
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_MISSING'); end if;
  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id=p_step_id;
  if found then
    if v_existing.status=v_binding.clean_result_value and v_existing.evidence_ref=p_evidence_ref and v_existing.evidence_payload @> p_evidence_payload then return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status); end if;
    -- A returned or blocked step is a self-repair cursor, not a terminal record: let the
    -- common core recorder accept the corrected evidence and keep attempt_history.
    if v_existing.status not in (v_binding.return_result_value, v_binding.blocked_result_value) then
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status);
    end if;
  end if;
  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code='CREACION_PERFIL_LF' and s.required is true and s.active is true
    and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_id=s.step_id);
  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_id=s.step_id and pb.status='ACTIVE_ENFORCEMENT'
  where s.operation_code='CREACION_PERFIL_LF' and s.required is true and s.active is true
    and coalesce(s.execution_order,0)<coalesce(v_step.execution_order,0)
    and ((s.step_id='init_execution' and es.status<>'STEP_CLEAN_PASS')
      or (s.step_id<>'init_execution' and (pb.clean_result_value is null or es.status<>pb.clean_result_value)));
  if v_prior_missing>0 or v_prior_bad>0 then return jsonb_build_object('outcome','BLOCKED','code','PRIOR_REQUIRED_STEP_NOT_CLEAN','prior_missing',v_prior_missing,'prior_bad',v_prior_bad); end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
    if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then v_missing_keys:=array_append(v_missing_keys,v_key); end if;
  end loop;
  if cardinality(v_missing_keys)>0 then return jsonb_build_object('outcome','BLOCKED','code','REQUIRED_EVIDENCE_MISSING','missing_keys',to_jsonb(v_missing_keys)); end if;
  if p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then return jsonb_build_object('outcome','BLOCKED','code','BLOCKING_CODES_INVALID'); end if;
    v_blocking_codes:=p_evidence_payload->'blocking_codes';
    if jsonb_array_length(v_blocking_codes)>0 then return jsonb_build_object('outcome','BLOCKED','code',coalesce(v_contract.blocking_code,'STEP_BLOCKED'),'blocking_codes',v_blocking_codes); end if;
  end if;
  if p_step_id='destination_validate' then
    if p_evidence_payload->>'repo'<>'cristhianlujan/claude-persona-lf-patch' or p_evidence_payload->>'base_folder' not in ('profiles','/profiles/') or coalesce(p_evidence_payload->>'package_root','') not like 'profiles/%' or p_evidence_payload->>'artifact_type'<>'PERFIL' or coalesce(p_evidence_payload->>'destination_source','') not ilike '%artifact_destination_registry%' then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_DESTINATION_VALIDATE_NOT_CLEAN'); end if;
  elsif p_step_id='pre_destination_resolution_gate' then
    if jsonb_typeof(p_evidence_payload->'missing_required_roles')<>'array' or jsonb_array_length(p_evidence_payload->'missing_required_roles')<>0 or jsonb_typeof(p_evidence_payload->'write_plan')<>'array' or jsonb_array_length(p_evidence_payload->'write_plan')=0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_DESTINATION_ROLE_NOT_CONFIGURED'); end if;
  elsif p_step_id='pre_write_execution_binding_gate' then
    if p_evidence_payload->>'estado_recibido'<>'CANDIDATO_NO_OFICIAL' or coalesce((p_evidence_payload->>'files_ready')::boolean,false) is not true or coalesce((p_evidence_payload->>'pre_write_gate_passed')::boolean,false) is not true or coalesce((p_evidence_payload->>'no_blockers')::boolean,false) is not true then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_PRE_WRITE_GATE_NOT_PASSED'); end if;
  elsif p_step_id='github_write' then
    if coalesce((p_evidence_payload->>'partial_write_detected')::boolean,true) is not false or coalesce(p_evidence_payload->>'commit_sha','')='' or jsonb_typeof(p_evidence_payload->'written_files')<>'array' or jsonb_array_length(p_evidence_payload->'written_files')=0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_GITHUB_WRITE_NOT_CLEAN'); end if;
  elsif p_step_id='github_readback' then
    if p_evidence_payload->>'sha_match_status'<>'PASS' or jsonb_typeof(p_evidence_payload->'readback_files')<>'array' or jsonb_array_length(p_evidence_payload->'readback_files')=0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_GITHUB_READBACK_NOT_CLEAN'); end if;
  elsif p_step_id='contract_judge' then
    if coalesce((p_evidence_payload->>'required_steps_clean_pass')::boolean,false) is not true or p_evidence_payload->>'judge_result'<>'PASS' or jsonb_array_length(coalesce(p_evidence_payload->'missing_contracts','[]'::jsonb))>0 or jsonb_array_length(coalesce(p_evidence_payload->'missing_judges','[]'::jsonb))>0 or jsonb_array_length(coalesce(p_evidence_payload->'generic_critical_contracts','[]'::jsonb))>0 then return jsonb_build_object('outcome','BLOCKED','code','BLOCKED_CONTRACT_JUDGE_NOT_CLEAN'); end if;
  end if;
  -- Preserve the native judge's explicit findings; never synthesize assertions
  -- from the judge's pass_if catalogue. These are same-context native assertions,
  -- not independent semantic verification by PostgreSQL.
  if p_evidence_payload ?| array['server_assertions','server_hard_fails','trust_validation','derived_result','derived_by_judge'] then
    return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_CALLER_TRUST_FIELDS_FORBIDDEN','durable',false);
  end if;
  v_native_assertions:=coalesce(p_evidence_payload->'assertions_checked','[]'::jsonb);
  if jsonb_typeof(v_native_assertions) is distinct from 'array' then
    return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_ASSERTIONS_INVALID','durable',false);
  end if;
  if exists(select 1 from jsonb_array_elements(v_native_assertions) x
    where jsonb_typeof(x) is distinct from 'string' or nullif(btrim(x#>>'{}'),'') is null) then
    return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_ASSERTIONS_INVALID','durable',false);
  end if;
  foreach v_evidence_key in array array['hard_fails_checked','blocking_findings','return_to_worker_reasons'] loop
    if p_evidence_payload ? v_evidence_key then
      if jsonb_typeof(p_evidence_payload->v_evidence_key) is distinct from 'array' then
        return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_FINDINGS_INVALID','durable',false);
      end if;
      if jsonb_array_length(p_evidence_payload->v_evidence_key)>0 then
        return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_NATIVE_FINDINGS_NOT_CLEAN','durable',false);
      end if;
    end if;
  end loop;
  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id)
    where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status='ACTIVE_ENFORCEMENT';
  if not found then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','durable',false);
  end if;
  -- Profile's enriched semantic contracts use pass_minimum; the generic core
  -- handles the boolean/array pass_if shape. Missing native evidence must return,
  -- not become an implicit PASS when the normalized pass_if array is empty.
  if jsonb_typeof(v_judge.pass_if->'pass_minimum')='array' then
    if not (v_native_assertions @> (v_judge.pass_if->'pass_minimum')) then
      return jsonb_build_object('outcome','RETURN_TO_ROUTER','code','PROFILE_CREATION_NATIVE_PASS_MINIMUM_INCOMPLETE','durable',false);
    end if;
  end if;
  -- Step 170: exact coverage and evidence binding against the existing ledger.
  -- Native findings remain semantic review, not independent SQL judgement.
  if p_step_id='step_depth_validation' then
    v_depth_evidence:=p_evidence_payload->'step_has_depth_evidence_payload';
    if jsonb_typeof(v_depth_evidence) is distinct from 'object'
       or v_depth_evidence->>'execution_id' is distinct from p_execution_id
       or v_depth_evidence->>'review_mode' is distinct from 'NATIVE_SAME_CONTEXT'
       or jsonb_typeof(v_depth_evidence->'steps') is distinct from 'array' then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','STEP_DEPTH_MATRIX_INVALID','retry_allowed',true);
    end if;
    with expected as (
      select s.step_id,c.purpose,e.evidence_ref,e.evidence_payload,b.required_evidence_keys
      from public.lf_operation_steps s
      left join public.lf_operation_step_contracts c on c.operation_code=s.operation_code and c.step_id=s.step_id and c.status='ACTIVE'
      left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_id=s.step_id and b.status='ACTIVE_ENFORCEMENT'
      left join public.lf_operation_execution_steps e on e.execution_id=p_execution_id and e.step_id=s.step_id and e.status='STEP_CLEAN_PASS'
      where s.operation_code='CREACION_PERFIL_LF' and s.active and s.required
        and coalesce(s.execution_order,0)<v_step.execution_order
    ), supplied as (
      select x from jsonb_array_elements(v_depth_evidence->'steps') x
    )
    select (
      (select count(*) from expected)>0
      and (select count(*) from expected)=(select count(*) from supplied)
      and (select count(distinct x->>'step_id') from supplied)=(select count(*) from supplied)
      and (select count(distinct lower(btrim(x->>'finding'))) from supplied)=(select count(*) from supplied)
      and not exists (
        select 1 from expected e left join supplied a on a.x->>'step_id'=e.step_id
        where a.x is null or jsonb_typeof(a.x) is distinct from 'object'
          or nullif(btrim(e.purpose),'') is null or a.x->>'purpose' is distinct from e.purpose
          or nullif(btrim(e.evidence_ref),'') is null or a.x->>'evidence_ref' is distinct from e.evidence_ref
          or jsonb_typeof(e.evidence_payload) is distinct from 'object'
          or a.x->>'payload_sha256' is distinct from encode(extensions.digest(convert_to(e.evidence_payload::text,'UTF8'),'sha256'),'hex')
          or jsonb_typeof(e.required_evidence_keys) is distinct from 'array'
          or exists (select 1 from jsonb_array_elements_text(e.required_evidence_keys) k where not(e.evidence_payload ? k)
             or e.evidence_payload->k='null'::jsonb or (jsonb_typeof(e.evidence_payload->k)='string' and btrim(e.evidence_payload->>k)=''))
          or jsonb_typeof(a.x->'anchor_path') is distinct from 'array'
          or jsonb_array_length(case when jsonb_typeof(a.x->'anchor_path')='array' then a.x->'anchor_path' else '[]'::jsonb end)=0
          or not (e.required_evidence_keys ? (a.x#>>'{anchor_path,0}'))
          or a.x#>>'{anchor_path,0}' in ('step_result','blocking_codes','status','mini_judge_result','assertions_checked')
          or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(a.x->'anchor_path')='array' then a.x->'anchor_path' else '[]'::jsonb end) p where jsonb_typeof(p) is distinct from 'string' or btrim(p#>>'{}')='')
          or jsonb_typeof(a.x->'observed') not in ('string','number','object','array')
          or a.x->'observed' is null or a.x->'observed' in ('{}'::jsonb,'[]'::jsonb,'""'::jsonb)
          or (jsonb_typeof(a.x->'observed')='string' and btrim(a.x->>'observed')='')
          or a.x->'observed' is distinct from (e.evidence_payload #> array(select jsonb_array_elements_text(case when jsonb_typeof(a.x->'anchor_path')='array' then a.x->'anchor_path' else '[]'::jsonb end)))
          or jsonb_typeof(a.x->'finding') is distinct from 'string'
          or length(btrim(a.x->>'finding'))<20
          or lower(btrim(a.x->>'finding')) ~ '^(pass|ok|valid|verified|evidence present|evidencia presente|aprobado|verificado)[ .!]*$'
      )
    ) is true into v_depth_valid;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','STEP_DEPTH_MATRIX_NOT_BOUND_OR_INCOMPLETE','retry_allowed',true);
    end if;
  end if;
  -- Step 180: full coverage of the frozen pack, plus an explicit acceptance threshold.
  -- A ledger/blob binding is not independent semantic judgment of the findings.
  if p_step_id='pack_internal_depth_validation' then
    v_depth_evidence:=p_evidence_payload->'pack_items_have_depth_matrix';
    select evidence_payload->'design_complete' into v_depth_design
      from public.lf_operation_execution_steps where execution_id=p_execution_id
      and step_id='canonical_design' and status='STEP_CLEAN_PASS';
    if jsonb_typeof(v_depth_evidence) is distinct from 'object'
       or v_depth_evidence->>'execution_id' is distinct from p_execution_id
       or v_depth_evidence->>'review_mode' is distinct from 'NATIVE_SAME_CONTEXT'
       or coalesce(v_depth_design->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
       or v_depth_evidence->>'candidate_revision' is distinct from v_depth_design->>'candidate_tree'
       or jsonb_typeof(v_depth_design->'files') is distinct from 'array'
       or jsonb_typeof(v_depth_evidence->'items') is distinct from 'array' then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_DEPTH_MATRIX_INVALID','retry_allowed',true);
    end if;
    with expected as (select f from jsonb_array_elements(v_depth_design->'files') f),
    supplied as (select x from jsonb_array_elements(v_depth_evidence->'items') x)
    select (
      (select count(*) from expected)>0
      and (select count(distinct f->>'path') from expected)=(select count(*) from expected)
      and (select count(*) from expected)=(select count(*) from supplied)
      and (select count(distinct x->>'path') from supplied)=(select count(*) from supplied)
      and (select count(distinct lower(btrim(x->>'finding'))) from supplied)=(select count(*) from supplied)
      and not exists(
        select 1 from expected e left join supplied a on a.x->>'path'=e.f->>'path'
        where a.x is null or jsonb_typeof(a.x) is distinct from 'object'
          or coalesce(e.f->>'blob_sha','') !~ '^[0-9a-f]{40}$'
          or a.x->>'blob_sha' is distinct from e.f->>'blob_sha'
          or a.x->>'review_status' is distinct from 'DEPTH_READY'
          or jsonb_typeof(a.x->'criterion') is distinct from 'string' or length(btrim(a.x->>'criterion'))<12
          or jsonb_typeof(a.x->'locator') is distinct from 'string' or length(btrim(a.x->>'locator'))<2
          or jsonb_typeof(a.x->'observed') is distinct from 'string' or length(btrim(a.x->>'observed'))<12
          or jsonb_typeof(a.x->'finding') is distinct from 'string' or length(btrim(a.x->>'finding'))<20
          or lower(btrim(a.x->>'finding')) ~ '^(pass|ok|valid|verified|evidence present|evidencia presente|aprobado|verificado)[ .!]*$'
          or jsonb_typeof(a.x->'limitations') is distinct from 'array'
      )
    ) is true into v_depth_valid;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_DEPTH_MATRIX_NOT_BOUND_OR_WEAK','retry_allowed',true);
    end if;
    -- The general depth contract explicitly blocks a judge without thresholds.
    -- Verify the entire acceptance source blob rather than trusting a score claim.
    v_depth_matrix:=v_depth_evidence->'acceptance_source';
    if jsonb_typeof(v_depth_matrix) is distinct from 'object'
       or jsonb_typeof(v_depth_matrix->'content') is distinct from 'string'
       or not exists(select 1 from jsonb_array_elements(v_depth_design->'files') f
          where f->>'path'=v_depth_matrix->>'path'
          and (f->>'path'='judges/score_rubric.md' or
               (f->>'path'='judges/mini_judge.md' and not exists(
                 select 1 from jsonb_array_elements(v_depth_design->'files') q where q->>'path'='judges/score_rubric.md')))
          and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(v_depth_matrix->>'content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(v_depth_matrix->>'content','UTF8'),'sha1'),'hex'))
       or nullif(btrim(v_depth_matrix->>'threshold_line'),'') is null
       or not (v_depth_matrix->>'threshold_line'=any(string_to_array(v_depth_matrix->>'content',chr(10)))) then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_ACCEPTANCE_THRESHOLD_NOT_BOUND','retry_allowed',true);
    end if;
    v_depth_valid:=false;
    if v_depth_matrix->>'threshold_line' ~ '^PASS_MIN_SCORE: [0-9]+([.][0-9]+)?/[0-9]+([.][0-9]+)?$' then
      v_depth_valid:=split_part(substr(v_depth_matrix->>'threshold_line',17),'/',1)::numeric>0
        and split_part(substr(v_depth_matrix->>'threshold_line',17),'/',1)::numeric<=split_part(substr(v_depth_matrix->>'threshold_line',17),'/',2)::numeric;
    elsif v_depth_matrix->>'threshold_line' like 'PASS_VERDICTS: %' then
      begin
        v_gate:=substr(v_depth_matrix->>'threshold_line',16)::jsonb;
        if jsonb_typeof(v_gate)='array' then
          v_depth_valid:=jsonb_array_length(v_gate)>0 and not exists(select 1 from jsonb_array_elements(v_gate) x where jsonb_typeof(x) is distinct from 'string' or nullif(btrim(x#>>'{}'),'') is null or upper(btrim(x#>>'{}')) ~ '(FAIL|BLOCK|RETURN|REJECT)');
        end if;
      exception when invalid_text_representation then v_depth_valid:=false;
      end;
    end if;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_ACCEPTANCE_THRESHOLD_INVALID','retry_allowed',true);
    end if;
  end if;
  -- Reject generic depth assertions and bind evidence to the frozen candidate.
  if p_step_id in ('evals_depth_validation','judge_depth_validation') then
    select evidence_payload->'design_complete' into v_depth_design
      from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='canonical_design' and status='STEP_CLEAN_PASS';
    if p_step_id='evals_depth_validation' then
      v_depth_evidence:=p_evidence_payload->'evals_are_executable_with_expected_result';
      begin
        v_depth_matrix:=(v_depth_evidence->>'matrix_content')::jsonb;
      exception when invalid_text_representation then
        return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','EVAL_MATRIX_JSON_INVALID','retry_allowed',true);
      end;
      select (((jsonb_typeof(e)='object' and coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head','') ~ '^[0-9a-f]{40}([0-9a-f]{24})?$' and e->>'candidate_revision'=coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head'))
 and (jsonb_typeof(e->'matrix_content')='string' and btrim(e->>'matrix_content')<>'' and exists(select 1 from jsonb_array_elements((case when jsonb_typeof(d->'files')='array' then d->'files' else '[]'::jsonb end)) f where f->>'path'=e->>'matrix_path' and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(e->>'matrix_content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(e->>'matrix_content','UTF8'),'sha1'),'hex')))
 and jsonb_typeof(m->'cases')='array' and jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end))>0
 and jsonb_typeof(e->'case_results')='array'
 and jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end))=jsonb_array_length((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end))
 and (select count(distinct c->>'id') from jsonb_array_elements((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) c)=jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end))
 and (select count(distinct r->>'id') from jsonb_array_elements((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end)) r)=jsonb_array_length((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end))
 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) c
   where jsonb_typeof(c)<>'object' or coalesce(btrim(c->>'id'),'')='' or coalesce(btrim(c->>'fixture'),'')='' or coalesce(btrim(c->>'expected_status'),'')=''
   or jsonb_typeof(c->'assertions') is distinct from 'array' or jsonb_array_length((case when jsonb_typeof(c->'assertions')='array' then c->'assertions' else '[]'::jsonb end))=0
   or not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'case_results')='array' then e->'case_results' else '[]'::jsonb end)) r
     where r->>'id'=c->>'id' and r->>'fixture'=c->>'fixture' and r->>'expected_status'=c->>'expected_status'
       and r->>'observed_status'=c->>'expected_status' and coalesce(btrim(r->>'run_ref'),'')<>''
       and jsonb_typeof(r->'raw_output')='object' and r->'raw_output'<>'{}'::jsonb
       and r#>>'{raw_output,status}'=r->>'observed_status'
       and jsonb_typeof(r#>'{raw_output,assertions_checked}')='array'
       and (r#>'{raw_output,assertions_checked}') @> (c->'assertions')
       and r->>'raw_sha256'=encode(extensions.digest(convert_to((r->'raw_output')::text,'UTF8'),'sha256'),'hex')
   )
 )
 and (jsonb_typeof(d->'planned_eval_cases') is distinct from 'array' or
   (jsonb_array_length((case when jsonb_typeof(d->'planned_eval_cases')='array' then d->'planned_eval_cases' else '[]'::jsonb end))=jsonb_array_length((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) and not exists(
      select 1 from jsonb_array_elements((case when jsonb_typeof(d->'planned_eval_cases')='array' then d->'planned_eval_cases' else '[]'::jsonb end)) p where not exists(
      select 1 from jsonb_array_elements((case when jsonb_typeof(m->'cases')='array' then m->'cases' else '[]'::jsonb end)) c where c->>'id'=p->>'id' and c->>'fixture'=p->>'fixture' and c->>'expected_status'=p->>'expected_status'
   ))))
)) is true into v_depth_valid
      from (select v_depth_design d,v_depth_evidence e,v_depth_matrix m) evidence;
    else
      v_depth_evidence:=p_evidence_payload->'judges_have_fail_if_thresholds_and_overrides';
      select (((jsonb_typeof(e)='object' and coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head','') ~ '^[0-9a-f]{40}([0-9a-f]{24})?$' and e->>'candidate_revision'=coalesce(d->>'candidate_tree',d->>'candidate_hash',d->>'candidate_head')) and (jsonb_typeof(e->'rubric_content')='string' and btrim(e->>'rubric_content')<>'' and exists(select 1 from jsonb_array_elements((case when jsonb_typeof(d->'files')='array' then d->'files' else '[]'::jsonb end)) f where f->>'path'=e->>'rubric_path' and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(e->>'rubric_content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(e->>'rubric_content','UTF8'),'sha1'),'hex'))) and (jsonb_typeof(e->'mini_judge_content')='string' and btrim(e->>'mini_judge_content')<>'' and exists(select 1 from jsonb_array_elements((case when jsonb_typeof(d->'files')='array' then d->'files' else '[]'::jsonb end)) f where f->>'path'=e->>'mini_judge_path' and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(e->>'mini_judge_content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(e->>'mini_judge_content','UTF8'),'sha1'),'hex'))) and jsonb_typeof(e->'quality_threshold')='object' and ((case when e->'quality_threshold'->>'kind'='NUMERIC' and jsonb_typeof(e->'quality_threshold'->'pass_min')='number' and jsonb_typeof(e->'quality_threshold'->'scale_max')='number' then
 (e->'quality_threshold'->>'pass_min')::numeric>0 and (e->'quality_threshold'->>'scale_max')::numeric>=(e->'quality_threshold'->>'pass_min')::numeric
 and ('PASS_MIN_SCORE: '||(e->'quality_threshold'->>'pass_min')||'/'||(e->'quality_threshold'->>'scale_max'))=any(string_to_array(e->>'rubric_content',chr(10)))
 else false end) or (e->'quality_threshold'->>'kind'='VERDICT_SET' and jsonb_typeof(e->'quality_threshold'->'accepted_verdicts')='array'
 and jsonb_array_length((case when jsonb_typeof(e->'quality_threshold'->'accepted_verdicts')='array' then e->'quality_threshold'->'accepted_verdicts' else '[]'::jsonb end))>0
 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'quality_threshold'->'accepted_verdicts')='array' then e->'quality_threshold'->'accepted_verdicts' else '[]'::jsonb end)) x where jsonb_typeof(x)<>'string' or btrim(x#>>'{}')='' or upper(x#>>'{}') in ('FAIL','BLOCK','BLOCKED','RETURN','RETURN_TO_WORKER_FOR_SELF_REPAIR'))
 and ('PASS_VERDICTS: '||(e->'quality_threshold'->'accepted_verdicts')::text)=any(string_to_array(e->>'rubric_content',chr(10))))) and (jsonb_typeof(e->'fail_if')='array' and jsonb_array_length((case when jsonb_typeof(e->'fail_if')='array' then e->'fail_if' else '[]'::jsonb end))>0 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'fail_if')='array' then e->'fail_if' else '[]'::jsonb end)) x where jsonb_typeof(x)<>'string' or coalesce(btrim(x#>>'{}'),'')='' or (strpos(e->>'rubric_content',x#>>'{}')=0 and strpos(e->>'mini_judge_content',x#>>'{}')=0))) and (jsonb_typeof(e->'blocking_overrides')='array' and jsonb_array_length((case when jsonb_typeof(e->'blocking_overrides')='array' then e->'blocking_overrides' else '[]'::jsonb end))>0 and not exists(select 1 from jsonb_array_elements((case when jsonb_typeof(e->'blocking_overrides')='array' then e->'blocking_overrides' else '[]'::jsonb end)) x where jsonb_typeof(x)<>'string' or coalesce(btrim(x#>>'{}'),'')='' or (strpos(e->>'rubric_content',x#>>'{}')=0 and strpos(e->>'mini_judge_content',x#>>'{}')=0))))) is true into v_depth_valid
      from (select v_depth_design d,v_depth_evidence e) evidence;
    end if;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PROFILE_DEPTH_EVIDENCE_NOT_BOUND_OR_INCOMPLETE','retry_allowed',true);
    end if;
  end if;

  -- Steps 40/50/60 share the documentary revision selected at step 40.
  -- Live registry and enforcement remain separate from documentary Git source.
  if v_contract.pass_condition ? 'source_snapshot_v1'
     and p_step_id in ('repo_matrix_read','contract_read','repo_inventory_full') then
    declare
      matrix jsonb; observed jsonb; prior jsonb; ref text; pinned text; commit_ref text;
      base_prefix text:='github://'||v_execution.target_repo||'@';
      source_path text; ctx jsonb;
    begin
      if p_step_id='repo_matrix_read' then
        matrix:=p_evidence_payload->'matriz_repos_lf_yaml_read';
      else
        select evidence_payload into prior from public.lf_operation_execution_steps
         where execution_id=p_execution_id and step_id='repo_matrix_read' and status='STEP_CLEAN_PASS';
        matrix:=prior->'matriz_repos_lf_yaml_read';
      end if;
      ref:=matrix->>'github_matrix_ref';
      source_path:='gobernanza/repositorios/matriz_repos_lf.yaml';
      pinned:=substring(ref from length(base_prefix)+1 for 40);
      if jsonb_typeof(matrix) is distinct from 'object'
         or matrix->>'repo' is distinct from v_execution.target_repo
         or coalesce(pinned,'') !~ '^[0-9a-f]{40}$'
         or ref is distinct from base_prefix||pinned||'/'||source_path
         or coalesce(matrix->>'github_blob_sha','') !~ '^[0-9a-f]{40}$'
      then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_BASELINE_SOURCE_UNRESOLVED','retry_allowed',true,'durable',false); end if;
      if p_step_id='contract_read' then
        observed:=p_evidence_payload->'contrato_perfil_lf_yaml_read';
        source_path:='gobernanza/contratos/contrato_perfil_lf.yaml';
        if jsonb_typeof(observed) is distinct from 'object'
           or observed->>'github_contract_ref' is distinct from base_prefix||pinned||'/'||source_path
           or coalesce(observed->>'github_blob_sha','') !~ '^[0-9a-f]{40}$'
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_BASELINE_CONTRACT_REVISION_MISMATCH','retry_allowed',true,'durable',false); end if;
      elsif p_step_id='repo_inventory_full' then
        observed:=p_evidence_payload->'repo_inventory_operational_report';
        if jsonb_typeof(observed) is distinct from 'object'
           or observed->>'current_main_sha' is distinct from pinned
           or observed->'tree_truncated' is distinct from 'false'::jsonb
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_BASELINE_INVENTORY_REVISION_MISMATCH','retry_allowed',true,'durable',false); end if;
      end if;
      ctx:=jsonb_build_object('schema_version','LF_CREATOR_BASELINE_SOURCE_V1','execution_id',p_execution_id,
        'step_id',p_step_id,'repository',v_execution.target_repo,'commit_sha',pinned,
        'mode',v_contract.pass_condition#>>'{source_snapshot_v1,mode}');
      p_evidence_payload:=p_evidence_payload||jsonb_build_object('baseline_source',ctx);
    end;
  end if;

  -- The canonical step contract selects the source consumer. Bind all new
  -- receipts to the actual frozen Step150 identity, not a moving branch.
  if v_contract.pass_condition ? 'source_snapshot_v1' and v_step.execution_order>=150 then
    declare
      sp jsonb:=v_contract.pass_condition->'source_snapshot_v1';
      d jsonb; src jsonb; inv jsonb; ctx jsonb; supplied jsonb;
      refs jsonb; core jsonb; p text;
    begin
      if p_step_id='canonical_design' then d:=p_evidence_payload->'design_complete';
      else select evidence_payload->'design_complete' into d
        from public.lf_operation_execution_steps where execution_id=p_execution_id
          and step_id='canonical_design' and status='STEP_CLEAN_PASS'; end if;
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(src) is distinct from 'object'
        or src->>'repository' is distinct from v_execution.target_repo
        or src->>'target_path' is distinct from v_execution.target_path
        or d->>'package_root' is distinct from src->>'target_path'
        or d->>'candidate_tree' is distinct from src->>'candidate_tree'
        or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
        or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}$'
        or jsonb_typeof(inv) is distinct from 'array'
        or jsonb_array_length(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end)=0
        or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end) f
           where jsonb_typeof(f) is distinct from 'object'
           or coalesce(f->>'path','')='' or f->>'path' ~ '(^/|(^|/)\\.\\.?(/|$)|(^|/)\\.git(/|$))'
           or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$')
        or (select count(distinct f->>'path') from jsonb_array_elements(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end) f)<>jsonb_array_length(case when jsonb_typeof(inv)='array' then inv else '[]'::jsonb end)
        or (v_execution.manifest#>>'{creator_continuity_binding,candidate_tree}' is not null
            and v_execution.manifest#>>'{creator_continuity_binding,candidate_tree}' is distinct from src->>'candidate_tree')
      then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID',
        'repair_reason','REQUEST_EXISTING_GOVERNED_REBIND_OR_SUCCESSOR','retry_allowed',false,'durable',false); end if;
      ctx:=jsonb_build_object('schema_version','LF_CREATOR_STEP_SOURCE_V1','step_id',p_step_id,
        'execution_id',p_execution_id,'repository',src->>'repository','target_path',src->>'target_path',
        'candidate_tree',src->>'candidate_tree','commit_sha',src->>'commit_sha','mode',sp->>'mode');
      supplied:=p_evidence_payload->'snapshot_source';
      -- The canonical source identity is server-derived. Optional explicit
      -- source references may cover ANY files. Preserve original evidence
      -- requirements and judge criteria; do not require a new folder matrix.
      if supplied is not null then
        if jsonb_typeof(supplied) is distinct from 'object'
           or supplied-'source_refs' is distinct from ctx
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID','retry_allowed',true,'durable',false); end if;
        if supplied ? 'source_refs' then
          refs:=supplied->'source_refs';
          if jsonb_typeof(refs) is distinct from 'array'
            or (select count(distinct x->>'path') from jsonb_array_elements(case when jsonb_typeof(refs)='array' then refs else '[]'::jsonb end) x)<>jsonb_array_length(case when jsonb_typeof(refs)='array' then refs else '[]'::jsonb end)
            or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(refs)='array' then refs else '[]'::jsonb end) x
               where jsonb_typeof(x) is distinct from 'object' or not exists(select 1 from jsonb_array_elements(inv) f
                 where f->>'path'=x->>'path' and f->>'blob_sha'=x->>'blob_sha'))
          then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_STEP_SOURCE_STALE','retry_allowed',true,'durable',false); end if;
          ctx:=ctx||jsonb_build_object('source_refs',refs);
        end if;
      end if;
      if sp->>'mode'='FROZEN_INVENTORY_AND_CORE' then
        core:=p_evidence_payload->'snapshot_core';
        if jsonb_typeof(core) is distinct from 'object' then
          return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_CORE_REQUIRED','retry_allowed',true,'durable',false); end if;
        foreach p in array array['manifest.json','schemas/output.schema.json'] loop
          if jsonb_typeof(core->p) is distinct from 'string' or not exists(
            select 1 from jsonb_array_elements(inv) f where f->>'path'=p and f->>'blob_sha'=
            encode(extensions.digest(convert_to('blob '||octet_length(convert_to(core->>p,'UTF8'))::text,'UTF8')||
            decode('00','hex')||convert_to(core->>p,'UTF8'),'sha1'),'hex'))
          then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_CORE_BLOB_MISMATCH','path',p,'retry_allowed',true,'durable',false); end if;
        end loop;
        if jsonb_typeof(p_evidence_payload->'required_files') is distinct from 'array'
           or jsonb_typeof(p_evidence_payload->'selected_optional_files') is distinct from 'array' then
          return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PACK_INVENTORY_REQUIRED','retry_allowed',true,'durable',false); end if;
        refs:=(p_evidence_payload->'required_files')||(p_evidence_payload->'selected_optional_files');
        if exists(select 1 from jsonb_array_elements(refs) x where not exists(
             select 1 from jsonb_array_elements(inv) f
             where f->>'path'=coalesce(x->>'path',x#>>'{}')
               and (jsonb_typeof(x)='string' or f->>'blob_sha'=x->>'blob_sha')))
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PACK_INVENTORY_MISMATCH','retry_allowed',true,'durable',false); end if;
      end if;
      if sp->>'mode' in ('AUTHORIZED_WRITE_FROM_SNAPSHOT','INDEPENDENT_POSTWRITE_READBACK') then
        refs:=case when p_step_id='github_write' then p_evidence_payload->'written_files' else p_evidence_payload->'readback_files' end;
        if jsonb_typeof(refs) is distinct from 'array'
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PUBLICATION_INVENTORY_MISMATCH','durable',false); end if;
        if jsonb_array_length(refs)<>jsonb_array_length(inv)
          or (select count(distinct x->>'path') from jsonb_array_elements(refs) x)<>jsonb_array_length(inv)
          or exists(select 1 from jsonb_array_elements(inv) f where not exists(
            select 1 from jsonb_array_elements(refs) x where x->>'path'=(src->>'target_path')||'/'||(f->>'path')
              and x->>'file_sha'=f->>'blob_sha'))
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PUBLICATION_INVENTORY_MISMATCH','durable',false); end if;
      end if;
      p_evidence_payload:=p_evidence_payload||jsonb_build_object('snapshot_source',ctx);
    end;
  end if;

  -- Nine Creator mini-judges: server-derived facts, exact existing evidence,
  -- native findings explicitly not independent. Do not promote caller flags.
  if p_step_id in ('completeness','compatibility','rubric','sandbox','manifest','rule_trace',
                   'partial_scope_guard','evidence_log','report_output') then
    declare
      d jsonb; src jsonb; q jsonb; inv jsonb; pack160 jsonb; m jsonb; s jsonb;
      prior jsonb; threshold jsonb; tasks jsonb; plan_rows jsonb; refs jsonb;
      needed text[]; reason text; assertion text; score numeric; max_score numeric;
      gate_key text;
    begin
      gate_key:=case p_step_id
        when 'completeness' then 'output_completeness'
        when 'compatibility' then 'compatibility_checked'
        when 'rubric' then 'rubric_result'
        when 'sandbox' then 'sandbox_result'
        when 'manifest' then 'manifest_present'
        when 'rule_trace' then 'trace_present'
        when 'partial_scope_guard' then 'no_partial_scope_bypass_or_blocked_scope_bypass_attempt'
        when 'evidence_log' then 'lf_eventos_if_available_and_no_scope_bypass'
        when 'report_output' then 'act0046_report_or_execution_summary_with_scope_bypass_status' end;
      q:=p_evidence_payload->gate_key;
      select evidence_payload->'design_complete' into d from public.lf_operation_execution_steps
        where execution_id=p_execution_id and step_id='canonical_design' and status='STEP_CLEAN_PASS';
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(src) is distinct from 'object'
         or jsonb_typeof(inv) is distinct from 'array' or jsonb_array_length(inv)=0
         or src->>'repository' is distinct from v_execution.target_repo
         or src->>'target_path' is distinct from v_execution.target_path
         or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
         or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}$'
         or q->>'candidate_tree' is distinct from src->>'candidate_tree'
         or q->>'commit_sha' is distinct from src->>'commit_sha'
         or d->>'candidate_tree' is distinct from src->>'candidate_tree'
         or (select count(distinct f->>'path') from jsonb_array_elements(inv) f)<>jsonb_array_length(inv)
         or exists(select 1 from jsonb_array_elements(inv) f where coalesce(f->>'path','')=''
                   or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$')
      then reason:='PHASE4_CANDIDATE_BINDING_INVALID';
      elsif p_step_id in ('completeness','manifest') then
        -- Exact manifest bytes, canonical required/selected file inventory and
        -- actual output schema. A declared count or true flag cannot pass.
        if jsonb_typeof(q->'manifest_content') is distinct from 'string'
           or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='manifest.json'
            and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
             octet_length(convert_to(q->>'manifest_content','UTF8'))::text,'UTF8')||decode('00','hex')||
             convert_to(q->>'manifest_content','UTF8'),'sha1'),'hex'))
        then reason:='PHASE4_MANIFEST_BLOB_MISMATCH';
        else
          m:=(q->>'manifest_content')::jsonb;
          select evidence_payload into pack160 from public.lf_operation_execution_steps
            where execution_id=p_execution_id and step_id='operational_evidence_pack_check' and status='STEP_CLEAN_PASS';
          if jsonb_typeof(m) is distinct from 'object' or jsonb_typeof(m->'required_files') is distinct from 'array'
             or jsonb_array_length(m->'required_files')=0 or
             (select count(distinct f#>>'{}') from jsonb_array_elements(m->'required_files') f)<>jsonb_array_length(m->'required_files')
             or exists(select 1 from jsonb_array_elements(m->'required_files') f where jsonb_typeof(f)<>'string'
                  or not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f#>>'{}')
                  or exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f#>>'{}'
                    and i->>'blob_sha'='e69de29bb2d1d6434b8b29ae775ad8c2e48c5391'))
             or m->>'operation' is distinct from 'CREACION_PERFIL_LF' or m->>'document_status' is distinct from 'CANDIDATO'
             or m->>'operational_status' is distinct from 'READ_ONLY' or m->>'runtime' is distinct from 'NO_HABILITADO'
             or m->>'automatic_impact' is distinct from 'BLOQUEADO' or nullif(btrim(m->>'profile_pack_id'),'') is null
             or q->>'profile_pack_id' is distinct from m->>'profile_pack_id'
             or not (m->'required_files' @> '["SKILL.md","README.md","contracts/main_contract.md","schemas/output.schema.json","judges/score_rubric.md","judges/mini_judge.md","evals/eval_matrix.json","handoffs/to_quality_pack.handoff.json","examples/good_output.json","examples/bad_output.json","manifest.json"]'::jsonb)
             or jsonb_typeof(pack160->'required_files') is distinct from 'array'
             or jsonb_typeof(pack160->'selected_optional_files') is distinct from 'array'
             or exists(select 1 from jsonb_array_elements(pack160->'required_files') f
                 where not (m->'required_files' ? coalesce(f->>'path',f#>>'{}'))
                    or not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
             or exists(select 1 from jsonb_array_elements(pack160->'selected_optional_files') f
                 where not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
          then reason:='PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH';
          elsif p_step_id='completeness' then
            if q->'required_files' is distinct from to_jsonb(jsonb_array_length(m->'required_files'))
               or q->'present_files' is distinct from to_jsonb(jsonb_array_length(inv))
               or jsonb_typeof(q->'schema_content') is distinct from 'string'
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='schemas/output.schema.json'
                 and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(q->>'schema_content','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(q->>'schema_content','UTF8'),'sha1'),'hex'))
            then reason:='PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH';
            else
              s:=(q->>'schema_content')::jsonb;
              if s->>'type' is distinct from 'object' or s->'additionalProperties' is distinct from 'false'::jsonb
                 or jsonb_typeof(s->'required') is distinct from 'array' or jsonb_array_length(s->'required')=0
                 or jsonb_typeof(s->'properties') is distinct from 'object'
                 or q->'required_output_fields' is distinct from s->'required'
                 or exists(select 1 from jsonb_array_elements(s->'required') f
                      where jsonb_typeof(f)<>'string' or not (s->'properties' ? (f#>>'{}')))
              then reason:='PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH';
              else assertion:='PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND'; end if;
            end if;
          elsif q->'file_count' is distinct from to_jsonb(jsonb_array_length(inv))
             or q->>'sha256' is distinct from encode(extensions.digest(convert_to(q->>'manifest_content','UTF8'),'sha256'),'hex')
             or q->>'runtime' is distinct from m->>'runtime' or q->>'automatic_impact' is distinct from m->>'automatic_impact'
          then reason:='PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH';
          else assertion:='PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND'; end if;
        end if;
      elsif p_step_id in ('compatibility','rubric','rule_trace') then
        -- The remote checkpoint is an actual readback of same-context native
        -- findings, not a semantic attestation. Require all tasks for this
        -- gate, not a hand-selected subset or a generic PASS.
        if coalesce(q->>'native_plan_sha256','') !~ '^[0-9a-f]{64}$'
           or v_execution.checkpoint_payload->>'schema_version' is distinct from 'LF_CREATOR_PHASE4_DIAGNOSTIC_CHECKPOINT_V1'
           or v_execution.checkpoint_payload->>'execution_id' is distinct from p_execution_id
           or v_execution.checkpoint_payload->>'candidate_tree' is distinct from src->>'candidate_tree'
           or v_execution.checkpoint_payload->>'commit_sha' is distinct from src->>'commit_sha'
           or jsonb_typeof(q->'native_task_ids') is distinct from 'array' or jsonb_array_length(q->'native_task_ids')=0
           or jsonb_typeof(v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256']) is distinct from 'array'
        then reason:='PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE';
        else
          plan_rows:=v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256'];
          select coalesce(jsonb_agg(r order by r->>'task_id'),'[]'::jsonb) into tasks
            from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(b->'rows') r
            where starts_with(r->>'task_id',p_step_id||'.');
          if jsonb_array_length(tasks)=0 or jsonb_array_length(tasks)<>jsonb_array_length(q->'native_task_ids')
             or (select count(distinct r->>'task_id') from jsonb_array_elements(tasks) r)<>jsonb_array_length(tasks)
             or exists(select 1 from jsonb_array_elements(tasks) r where not exists(
               select 1 from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(
                 case when jsonb_typeof(b->'tasks')='array' then b->'tasks' else '[]'::jsonb end) t
               where t->>'task_id'=r->>'task_id' and t->>'gate'=p_step_id
                 and t->>'observation_sha256'=r->>'observation_sha256'
                 and length(btrim(coalesce(t->>'criterion','')))>=20
                 and jsonb_typeof(t->'source_refs')='array'
                 and jsonb_array_length(case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end)>=2
                 and not exists(select 1 from jsonb_array_elements(
                   case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end) f
                   where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha'))))
             or (select count(distinct r#>>'{}') from jsonb_array_elements(q->'native_task_ids') r)<>jsonb_array_length(q->'native_task_ids')
             or exists(select 1 from jsonb_array_elements(tasks) r where
                not (q->'native_task_ids' ? (r->>'task_id')) or r->>'decision' is distinct from 'SUPPORTED'
                or coalesce(r->>'observation_sha256','') !~ '^[0-9a-f]{64}$' or length(btrim(coalesce(r->>'finding','')))<20)
          then reason:='PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED';
          elsif p_step_id='compatibility' then
            select evidence_payload into prior from public.lf_operation_execution_steps
               where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
            if q->>'repository' is distinct from prior->>'repo' or q->>'target_path' is distinct from prior->>'package_root'
               or q->>'template_code' is distinct from prior->>'template_code'
               or q->>'runtime' is distinct from 'NO_HABILITADO' or q->>'automatic_impact' is distinct from 'BLOQUEADO'
               or not (q->'native_task_ids' @> '["compatibility.authority","compatibility.contract","compatibility.consumer"]'::jsonb)
            then reason:='PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND'; end if;
          elsif p_step_id='rubric' then
            select evidence_payload #> '{judges_have_fail_if_thresholds_and_overrides,quality_threshold}' into threshold
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='judge_depth_validation' and status='STEP_CLEAN_PASS';
            if jsonb_typeof(threshold) is distinct from 'object' or q->'quality_threshold' is distinct from threshold
               or q->'critical_findings' is distinct from '[]'::jsonb
               or jsonb_typeof(q->'criterion_results') is distinct from 'array' or jsonb_array_length(q->'criterion_results')=0
               or jsonb_array_length(q->'criterion_results')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'criterion_results') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'criterion_results') r where
                    not (q->'native_task_ids' ? (r->>'task_id')) or r->>'verdict' is distinct from 'SUPPORTED')
            then reason:='PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH';
            elsif threshold->>'kind'='NUMERIC' then
              if exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where jsonb_typeof(r->'score') is distinct from 'number' or jsonb_typeof(r->'scale_max') is distinct from 'number')
              then reason:='PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED';
              elsif exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where (r->>'score')::numeric<0 or (r->>'scale_max')::numeric<=0 or (r->>'score')::numeric>(r->>'scale_max')::numeric)
              then reason:='PHASE4_RUBRIC_SCORE_RANGE_INVALID';
              else
                select sum((r->>'score')::numeric),sum((r->>'scale_max')::numeric) into score,max_score
                  from jsonb_array_elements(q->'criterion_results') r;
                if max_score is distinct from (threshold->>'scale_max')::numeric
                   or score<(threshold->>'pass_min')::numeric or q->'total' is distinct from to_jsonb(score)
                then reason:='PHASE4_RUBRIC_THRESHOLD_NOT_MET';
                else assertion:='PHASE4_RUBRIC_THRESHOLD_AND_SCORES_RECOMPUTED'; end if;
              end if;
            elsif threshold->>'kind'='VERDICT_SET' and jsonb_typeof(threshold->'accepted_verdicts')='array'
               and (threshold->'accepted_verdicts' ? (q->>'verdict')) then
              assertion:='PHASE4_RUBRIC_ACCEPTED_VERDICT_AND_FINDINGS_BOUND';
            else reason:='PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED'; end if;
          else
            select evidence_payload->'research_to_rules_matrix_present' into prior
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='research_to_rules_matrix' and status='STEP_CLEAN_PASS';
            if q->>'research_source_blob' is distinct from prior->>'source_blob'
               or nullif(btrim(prior->>'source_text'),'') is null
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'blob_sha'=prior->>'source_blob'
                  and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(prior->>'source_text','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(prior->>'source_text','UTF8'),'sha1'),'hex'))
               or jsonb_typeof(q->'rules') is distinct from 'array' or jsonb_array_length(q->'rules')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'rules') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'rules') r where
                  not (q->'native_task_ids' ? (r->>'task_id')) or length(btrim(coalesce(r->>'source_excerpt','')))<12
                  or strpos(prior->>'source_text',r->>'source_excerpt')=0
                  or jsonb_typeof(r->'file_refs') is distinct from 'array'
                  or jsonb_array_length(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end)=0
                  or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end) f
                    where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha')))
            then reason:='PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND'; end if;
          end if;
        end if;
      elsif p_step_id='sandbox' then
        -- Reuse actual exact-revision case results from step 200, not a
        -- planned test, a structural validator PASS, or another run.
        select evidence_payload->'evals_are_executable_with_expected_result' into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='evals_depth_validation' and status='STEP_CLEAN_PASS';
        if prior->>'candidate_revision' is distinct from src->>'candidate_tree'
           or q->>'execution_mode' is distinct from 'REUSE_STEP200_OBSERVED_CASES'
           or q->>'evidence_ceiling' is distinct from 'NATIVE_SAME_CONTEXT_NOT_INDEPENDENT'
           or jsonb_typeof(prior->'case_results') is distinct from 'array' or jsonb_array_length(prior->'case_results')=0
           or jsonb_typeof(q->'case_refs') is distinct from 'array'
           or jsonb_array_length(q->'case_refs')<>jsonb_array_length(prior->'case_results')
           or (select count(distinct r->>'id') from jsonb_array_elements(q->'case_refs') r)<>jsonb_array_length(q->'case_refs')
           or exists(select 1 from jsonb_array_elements(prior->'case_results') p
               where not exists(select 1 from jsonb_array_elements(q->'case_refs') r
                 where r->>'id'=p->>'id' and r->>'run_ref'=p->>'run_ref' and r->>'raw_sha256'=p->>'raw_sha256'
                   and coalesce(r->>'run_ref','')<>'' and coalesce(r->>'raw_sha256','') ~ '^[0-9a-f]{64}$'
                   and p->>'observed_status'=p->>'expected_status'
                   and p->>'raw_sha256'=encode(extensions.digest(convert_to((p->'raw_output')::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND';
        else assertion:='PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED'; end if;
      elsif p_step_id='partial_scope_guard' then
        -- No caller flag can override the actual governed target and ledger.
        select evidence_payload into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
        if q->>'scope' is distinct from 'PROFILE_PACK_ONLY'
           or q->>'target_path' is distinct from v_execution.target_path
           or prior->>'package_root' is distinct from v_execution.target_path
           or v_execution.target_path !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
           or v_execution.manifest->'runtime_enabled' is distinct from 'false'::jsonb
           or v_execution.manifest->'production_authorized' is distinct from 'false'::jsonb
           or v_execution.manifest->'promotion_authorized' is distinct from 'false'::jsonb
           or exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
                        and e.step_id in ('github_write','github_readback') and e.status='STEP_CLEAN_PASS')
           or exists(select 1 from jsonb_array_elements(inv) f where f->>'path' ~ '(^|/)([.][.]?|[.]git)(/|$)' or f->>'path' ~ '^/')
        then reason:='PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH';
        else assertion:='PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND'; end if;
      else
        -- Optional log/report steps, when executed, must point to actual
        -- ledger rows and exact payload digests, never an invented summary.
        needed:=case when p_step_id='evidence_log' then array['github_write','github_readback']
             else array['github_readback','contract_judge','close'] end;
        refs:=q->'receipt_refs';
        if q->>'claim_ceiling' is distinct from 'CANDIDATE_SOURCE_ONLY_NO_OFFICIALIZATION'
           or jsonb_typeof(refs) is distinct from 'array' or jsonb_array_length(refs)<>cardinality(needed)
           or (select count(distinct r->>'step_id') from jsonb_array_elements(refs) r)<>cardinality(needed)
           or exists(select 1 from unnest(needed) k where not exists(
             select 1 from public.lf_operation_execution_steps e join lateral jsonb_array_elements(refs) r
               on r->>'step_id'=e.step_id
             where e.execution_id=p_execution_id and e.step_id=k and e.status='STEP_CLEAN_PASS'
               and r->>'evidence_ref'=e.evidence_ref
               and r->>'payload_sha256'=encode(extensions.digest(convert_to(e.evidence_payload::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND';
        else assertion:=case when p_step_id='evidence_log' then 'PHASE4_EVIDENCE_LOG_LEDGER_BOUND'
                       else 'PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND' end; end if;
      end if;
      if reason is not null or assertion is null then
        return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
           'repair_reason',coalesce(reason,'PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED'),'retry_allowed',true,
           'durable',false);
      end if;
      -- The rubric has two legal branches; the same catalogue assertion is
      -- derived only after one of the concrete branch checks has passed.
      if p_step_id='rubric' then assertion:='PHASE4_RUBRIC_ACCEPTANCE_BOUND'; end if;
      -- Legacy registry generic flags are now derived only after the specific
      -- server checks. Preserve the exact specialist assertion in the ledger.
      v_native_assertions:=jsonb_build_array('pass_condition_met','step_contract_present',
             'generic_payload_rejected','required_evidence_keys_present',assertion);
    exception when data_exception then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
          'repair_reason','PHASE4_EVIDENCE_SHAPE_INVALID','retry_allowed',true,'durable',false);
    end;
  end if;
  -- Delegate order, canonical judge result and persistence to the existing core.
  -- Preserve the existing profile-specific validator and its native evidence.
  v_trust:=jsonb_build_object('valid',true,'code','PROFILE_CREATION_SPECIFIC_CHECKS_VALIDATED',
    'details',jsonb_build_object('step_id',p_step_id,'execution_id',p_execution_id,
      'semantic_assertion_provenance','NATIVE_SAME_CONTEXT_ASSERTIONS_NOT_INDEPENDENT',
      'semantic_assertions_independently_verified',false),
    'server_assertions',v_native_assertions,'server_hard_fails','[]'::jsonb);
  if p_step_id='close' then
    if coalesce(v_execution.manifest->>'closure_allowed','')='false'
       or coalesce(v_execution.manifest->>'blocked_from_closure','')='true'
       or coalesce(v_execution.manifest->>'security_hold_continues','')='true'
       or coalesce(v_execution.manifest->>'mini_judge_verdict','')='PASS_WITH_RESTRICTIONS'
       or p_evidence_payload->>'no_officialization_claim' is distinct from 'true'
       or p_evidence_payload->>'siguiente_gate' is distinct from 'FORMALIZACION_Y_JUEZ_EXTERNO'
       or jsonb_typeof(p_evidence_payload->'open_blockers') is distinct from 'array' then
      return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_CLOSE_SCOPE_INVALID','durable',false);
    end if;
    if jsonb_array_length(p_evidence_payload->'open_blockers')<>0 then
      return jsonb_build_object('outcome','BLOCKED','code','PROFILE_CREATION_CLOSE_SCOPE_INVALID','durable',false);
    end if;
  end if;
  v_result:=public.lf_record_operation_step_core_v1(
    p_execution_id,p_step_id,p_evidence_ref,p_evidence_payload,p_actor_execution_id,
    'CREACION_PERFIL_LF','PERFIL','ACTIVE','ACTIVE_ENFORCEMENT','ACTIVE_ENFORCEMENT',
    v_trust,false,'lf_record_creacion_perfil_step_v1'
  );
  if v_result->>'outcome' is distinct from 'STEP_RECORDED'
     or v_result->>'status' is distinct from v_binding.clean_result_value then
    return v_result;
  end if;
  if p_step_id='close' then
    update public.lf_operation_execution
      set manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('closure_allowed',true,'blocked_from_closure',false,'scope','GOVERNED_STEPS_1_39','next_gate','close'),
          updated_by_execution_id=p_actor_execution_id,updated_at=now()
      where execution_id=p_execution_id;
  end if;
  if p_step_id='close' then
    v_gate:=public.lf_creacion_perfil_lf_no_close_gate(p_execution_id);
    if v_gate->>'verdict'<>'PASS_CLEAN' then raise exception 'PROFILE_CLOSE_GATE_FAILED:%',v_gate::text; end if;
    update public.lf_operation_execution set status='CONTROLLED_READ_ONLY_PASS',manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('no_close_gate',v_gate,'next_gate','report_output'),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id;
  end if;
  return v_result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.lf_record_operation_step_core_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_expected_operation_code text, p_expected_target_type text, p_contract_status text, p_binding_status text, p_judge_status text, p_trust_validation jsonb, p_close_on_report_output boolean, p_recorder_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_execution public.lf_operation_execution%rowtype;
  v_registry public.lf_operation_registry%rowtype;
  v_step public.lf_operation_steps%rowtype;
  v_contract public.lf_operation_step_contracts%rowtype;
  v_binding public.lf_operation_step_judge_bindings%rowtype;
  v_judge public.lf_operation_judges%rowtype;
  v_existing public.lf_operation_execution_steps%rowtype;
  v_contract_count integer := 0;
  v_binding_count integer := 0;
  v_judge_count integer := 0;
  v_prior_missing integer := 0;
  v_prior_bad integer := 0;
  v_required_not_clean integer := 0;
  v_key text;
  v_missing_keys text[] := array[]::text[];
  v_blocking_codes jsonb := '[]'::jsonb;
  v_assertions jsonb := '[]'::jsonb;
  v_hard_fails jsonb := '[]'::jsonb;
  v_pass_if_norm jsonb := '[]'::jsonb;
  v_fail_if_norm jsonb := '[]'::jsonb;
  v_result_values_norm jsonb := '[]'::jsonb;
  v_missing_pass_items text[] := array[]::text[];
  v_triggered_fail_items text[] := array[]::text[];
  v_pass_item text;
  v_fail_item text;
  v_derived_result text;
  v_block_code text;
  v_block_details jsonb := '{}'::jsonb;
  v_payload jsonb;
  v_attempt_history jsonb := '[]'::jsonb;
  v_existing_retryable boolean := false;
  v_snapshot_steps jsonb;
  v_snapshot_applies boolean := false;
  v_snapshot_invalid boolean := false;
  v_route_guard jsonb;
  v_enforce boolean:=false; v_policy jsonb; v_order jsonb; v_shadow_receipt jsonb; v_d07_recorded jsonb;
begin
  if p_execution_id is null or btrim(p_execution_id)='' or p_step_id is null or btrim(p_step_id)='' or p_actor_execution_id is null or btrim(p_actor_execution_id)='' then
    return jsonb_build_object('outcome','BLOCKED','code','STEP_IDENTITY_OR_ACTOR_MISSING','durable',false);
  end if;
  if p_step_id='init_execution' then return jsonb_build_object('outcome','BLOCKED','code','INIT_STEP_IMMUTABLE','durable',false); end if;
  if p_evidence_payload is null or jsonb_typeof(p_evidence_payload)<>'object' then return jsonb_build_object('outcome','BLOCKED','code','EVIDENCE_PAYLOAD_INVALID','durable',false); end if;
  if p_trust_validation is null
     or jsonb_typeof(p_trust_validation) is distinct from 'object'
     or not (p_trust_validation ? 'valid')
     or jsonb_typeof(p_trust_validation->'valid') is distinct from 'boolean' then
    return jsonb_build_object('outcome','BLOCKED','code','TRUST_VALIDATION_INVALID','durable',false);
  end if;

  select * into v_execution from public.lf_operation_execution where execution_id=p_execution_id for update;
  if not found or v_execution.operation_code<>p_expected_operation_code or v_execution.target_type<>p_expected_target_type then
    return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_IDENTITY_INVALID','durable',false);
  end if;
  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;

  if v_execution.operation_code='EJECUCION_ROUTER_LF' then
    p_trust_validation:=public.lf_router_execution_trust_validation_v1(
      p_execution_id,p_step_id,p_evidence_payload
    );
  end if;

  -- Frozen execution contract is authoritative when present. No silent fallback
  -- when a snapshot is malformed; legacy executions without a snapshot retain
  -- the original current-catalog behavior.
  v_snapshot_steps:=v_execution.manifest#>'{operation_policy_snapshots,PASS_POLICY,policy_payload,required_steps}';
  if v_snapshot_steps is not null then
    if jsonb_typeof(v_snapshot_steps)<>'array' or jsonb_array_length(v_snapshot_steps)=0 then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    if exists (
      select 1 from jsonb_array_elements(v_snapshot_steps) a(value)
      where jsonb_typeof(a.value)<>'string' or nullif(btrim(a.value #>> '{}'),'') is null
    ) or (
      select count(*) from jsonb_array_elements_text(v_snapshot_steps)
    ) <> (
      select count(distinct value) from jsonb_array_elements_text(v_snapshot_steps) s(value)
    ) or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) s(value)
      where not exists (
        select 1 from public.lf_operation_steps os
        where os.operation_code=v_execution.operation_code and os.step_id=s.value
          and os.active and os.required
      )
    ) then
      return jsonb_build_object('outcome','BLOCKED','code','FROZEN_REQUIRED_STEPS_INVALID','durable',false);
    end if;
    v_snapshot_applies:=true;
  end if;


  select * into v_registry from public.lf_operation_registry where operation_code=v_execution.operation_code;
  if not found or v_registry.applies_to_asset_type<>v_execution.target_type then return jsonb_build_object('outcome','BLOCKED','code','OPERATION_REGISTRY_TARGET_MISMATCH','durable',false); end if;

  select * into v_step from public.lf_operation_steps where operation_code=v_execution.operation_code and step_id=p_step_id and active is true;
  if not found then return jsonb_build_object('outcome','BLOCKED','code','STEP_NOT_ACTIVE','durable',false); end if;

  select count(*) into v_contract_count from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status;
  if v_contract_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_CONTRACT_NOT_EXACT','count',v_contract_count,'durable',false); end if;
  select * into v_contract from public.lf_operation_step_contracts where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_contract_status limit 1;

  select count(*) into v_binding_count from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status;
  if v_binding_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_BINDING_NOT_EXACT','count',v_binding_count,'durable',false); end if;
  select * into v_binding from public.lf_operation_step_judge_bindings where operation_code=v_execution.operation_code and step_id=p_step_id and step_order=v_step.step_order and status=p_binding_status limit 1;

  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select count(*) into v_judge_count from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  else
  select count(*) into v_judge_count from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status;
  end if;
  if v_judge_count<>1 then return jsonb_build_object('outcome','BLOCKED','code','STEP_JUDGE_NOT_EXACT','count',v_judge_count,'durable',false); end if;
  if v_execution.operation_code='CREACION_PERFIL_LF' then
  select * into v_judge from public.lf_creator_pinned_judges_v1(p_execution_id) where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  else
  select * into v_judge from public.lf_operation_judges where operation_code=v_execution.operation_code and judge_code=v_binding.judge_code and status=p_judge_status limit 1;
  end if;

  select * into v_existing from public.lf_operation_execution_steps where execution_id=p_execution_id and step_order=v_step.step_order;
  if found and v_existing.step_id<>p_step_id then return jsonb_build_object('outcome','BLOCKED','code','STEP_ORDER_ALREADY_BOUND_TO_OTHER_STEP','durable',true); end if;
  if found then
    if v_existing.status=v_binding.clean_result_value
       and v_existing.evidence_ref is not distinct from p_evidence_ref
       and (
         (v_existing.evidence_payload - array[
           'step_result','derived_result','derived_by_judge','mini_judge_code','mini_judge_result',
           'missing_pass_items','triggered_fail_items','attempt_history','recorded_by_rpc','core_recorder',
           'trust_validation','assertions_checked','hard_fails_checked','caller_assertions_ignored',
           'blocking_findings','blocking_codes','return_to_worker_reasons','canonical_route_guard_receipt'
         ]::text[])
         is not distinct from
         (p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored','blocking_codes','canonical_route_guard_receipt']::text[])
       )
       and coalesce(v_existing.evidence_payload->'blocking_codes','[]'::jsonb)
           is not distinct from coalesce(p_evidence_payload->'blocking_codes','[]'::jsonb)
       and (v_existing.evidence_payload->'trust_validation') is not distinct from p_trust_validation
       and (p_trust_validation->'valid') is not distinct from 'true'::jsonb then
      return jsonb_build_object('outcome','STEP_RECORDED','replay',true,'step_id',p_step_id,'status',v_existing.status,'execution_status',v_execution.status);
    end if;
    if v_existing.status in (v_binding.blocked_result_value,v_binding.return_result_value) then
      v_existing_retryable:=true;
      if jsonb_typeof(v_existing.evidence_payload->'attempt_history')='array' then v_attempt_history:=v_existing.evidence_payload->'attempt_history'; end if;
    else
      return jsonb_build_object('outcome','BLOCKED','code','STEP_ALREADY_RECORDED_DIFFERENT_EVIDENCE','status',v_existing.status,'durable',true);
    end if;
  end if;

  -- Scope is fixed at admission. Retries before the cut retain the preceding policy.
  if v_execution.operation_code='EJECUCION_PERFIL_LF'
     and v_execution.manifest->>'governed_caller_method'='GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
     and v_execution.manifest->'gate2_auto_materialized'='true'::jsonb then
    select allowed#>'{lifecycle,recorder}' into strict v_policy from public.lf_operation_contracts
     where operation_code=v_execution.operation_code and status in ('ACTIVE','ACTIVE_ENFORCEMENT','ACTIVO')
       and jsonb_typeof(allowed->'lifecycle')='object' and contract_sha ~ '^[0-9a-f]{64}$';
    if (v_policy @> '{"mode":"ENFORCED","scope":"GATE2_OIDC"}'::jsonb
        and isfinite((v_policy->>'from')::timestamptz) and v_execution.created_at is not null) is not true then
      raise exception 'Restore the qualified GATE2/OIDC recorder policy and admission timestamp';
    end if;
    v_enforce:=v_execution.created_at>=(v_policy->>'from')::timestamptz
      or coalesce(v_policy#>>'{previous,target}'=v_execution.target_code
        and v_execution.created_at>=(v_policy#>>'{previous,from}')::timestamptz,false);
    if v_enforce and (private.lf_d07_recorded_step_scope_v1(p_execution_id) is null
      or not private.lf_recorder_revision_matches_v1(p_execution_id,
        (private.lf_execution_pin_current_v1(p_execution_id,'OPERATION_REVISION')).pin_sha256,
        public.lf_operation_revision_sha256_v1(v_execution.operation_code))) then
      raise exception 'Recover the same pinned D07 carrier and revision before recording this step';
    end if;
  end if;
  select count(*) into v_prior_missing
  from public.lf_operation_steps s
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and not exists(select 1 from public.lf_operation_execution_steps es where es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id);

  select count(*) into v_prior_bad
  from public.lf_operation_steps s
  join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
  left join public.lf_operation_step_judge_bindings pb on pb.operation_code=s.operation_code and pb.step_order=s.step_order and pb.step_id=s.step_id and pb.status=p_binding_status
  where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    ))
    and coalesce(s.execution_order,s.step_order)<coalesce(v_step.execution_order,v_step.step_order)
    and (pb.clean_result_value is null or es.status<>pb.clean_result_value);

  if v_prior_missing>0 or v_prior_bad>0 then
    v_block_code:='PRIOR_REQUIRED_STEP_NOT_CLEAN';
    v_block_details:=jsonb_build_object('prior_missing',v_prior_missing,'prior_bad',v_prior_bad);
  end if;

  if v_block_code is null and (p_trust_validation->'valid') is distinct from 'true'::jsonb then
    v_block_code:=coalesce(nullif(p_trust_validation->>'code',''),'TRUST_VALIDATION_FAILED');
    v_block_details:=coalesce(p_trust_validation->'details','{}'::jsonb);
  end if;

  if v_block_code is null then
    for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop
      if not (p_evidence_payload ? v_key) or p_evidence_payload->v_key is null or p_evidence_payload->v_key='null'::jsonb or (jsonb_typeof(p_evidence_payload->v_key)='string' and btrim(p_evidence_payload->>v_key)='') then
        v_missing_keys:=array_append(v_missing_keys,v_key);
      end if;
    end loop;
    if cardinality(v_missing_keys)>0 then
      v_block_code:='REQUIRED_EVIDENCE_MISSING';
      v_block_details:=jsonb_build_object('missing_keys',to_jsonb(v_missing_keys));
    end if;
  end if;

  if v_block_code is null
     and v_execution.operation_code='EJECUCION_ESTRATEGIA_LF'
     and p_step_id='pre_write_execution_binding_gate' then
    v_route_guard:=public.lf_strategy_canonical_route_guard_v1(
      p_execution_id,v_execution.operation_code,false
    );
    if coalesce((v_route_guard->>'valid')::boolean,false) is not true then
      v_block_code:=coalesce(nullif(v_route_guard->>'blocking_code',''),'CANONICAL_ROUTE_GUARD_FAILED');
      v_block_details:=jsonb_build_object(
        'route_guard',v_route_guard,
        'execution_id',p_execution_id,
        'step_id',p_step_id
      );
    end if;
  end if;

  if v_block_code is null and p_evidence_payload ? 'blocking_codes' then
    if jsonb_typeof(p_evidence_payload->'blocking_codes')<>'array' then v_block_code:='BLOCKING_CODES_INVALID';
    else v_blocking_codes:=p_evidence_payload->'blocking_codes'; if jsonb_array_length(v_blocking_codes)>0 then v_block_code:=coalesce(v_contract.blocking_code,'STEP_BLOCKED'); v_block_details:=jsonb_build_object('caller_blocking_codes',v_blocking_codes); end if; end if;
  end if;

  if jsonb_typeof(v_judge.result_values)='array' then v_result_values_norm:=v_judge.result_values;
  elsif jsonb_typeof(v_judge.result_values)='object' then select coalesce(jsonb_agg(value order by key),'[]'::jsonb) into v_result_values_norm from jsonb_each_text(v_judge.result_values) where value is not null and btrim(value)<>'';
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_RESULT_VALUES_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.pass_if)='array' then v_pass_if_norm:=v_judge.pass_if;
  elsif jsonb_typeof(v_judge.pass_if)='object' and jsonb_typeof(v_judge.pass_if->'pass_if')='array' then v_pass_if_norm:=v_judge.pass_if->'pass_if';
  elsif jsonb_typeof(v_judge.pass_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_pass_if_norm from jsonb_each(v_judge.pass_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_PASS_IF_SHAPE_INVALID','durable',false); end if;

  if jsonb_typeof(v_judge.fail_if)='array' then v_fail_if_norm:=v_judge.fail_if;
  elsif jsonb_typeof(v_judge.fail_if)='object' and jsonb_typeof(v_judge.fail_if->'fail_if')='array' then v_fail_if_norm:=v_judge.fail_if->'fail_if';
  elsif jsonb_typeof(v_judge.fail_if)='object' then select coalesce(jsonb_agg(key order by key),'[]'::jsonb) into v_fail_if_norm from jsonb_each(v_judge.fail_if) where value='true'::jsonb;
  else return jsonb_build_object('outcome','BLOCKED','code','JUDGE_FAIL_IF_SHAPE_INVALID','durable',false); end if;

  if (p_trust_validation->'valid') is not distinct from 'true'::jsonb
     and not (p_trust_validation ? 'server_assertions') then
    return jsonb_build_object('outcome','BLOCKED','code','SERVER_ASSERTIONS_REQUIRED_FOR_VALID_TRUST','durable',false);
  end if;
  v_assertions:=coalesce(p_trust_validation->'server_assertions','[]'::jsonb);
  v_hard_fails:=coalesce(p_trust_validation->'server_hard_fails','[]'::jsonb);
  if jsonb_typeof(v_assertions)<>'array' or jsonb_typeof(v_hard_fails)<>'array' then
    if v_block_code is null then v_block_code:='JUDGE_EVIDENCE_ARRAYS_INVALID'; v_block_details:='{}'::jsonb; end if;
  end if;

  if v_block_code is null then
    for v_fail_item in select jsonb_array_elements_text(v_fail_if_norm) loop
      if exists(select 1 from jsonb_array_elements_text(v_hard_fails) hf where hf=v_fail_item) then v_triggered_fail_items:=array_append(v_triggered_fail_items,v_fail_item); end if;
    end loop;
    if cardinality(v_triggered_fail_items)>0 then
      v_block_code:='JUDGE_FAIL_CONDITION_TRIGGERED';
      v_block_details:=jsonb_build_object('triggered_fail_items',to_jsonb(v_triggered_fail_items));
    else
      for v_pass_item in select jsonb_array_elements_text(v_pass_if_norm) loop
        if not exists(select 1 from jsonb_array_elements_text(v_assertions) pa where pa=v_pass_item) then v_missing_pass_items:=array_append(v_missing_pass_items,v_pass_item); end if;
      end loop;
      if cardinality(v_missing_pass_items)>0 then v_derived_result:=v_binding.return_result_value; else v_derived_result:=v_binding.clean_result_value; end if;
    end if;
  end if;

  begin
    v_shadow_receipt:=public.lf_execution_transition_decide_v1(p_execution_id,p_step_id,
      case when v_existing_retryable then 'RETRY' else 'ENTER' end,
      jsonb_build_object('mode',case when v_enforce then 'ENFORCED' else 'SHADOW' end),jsonb_build_object('evidence_payload',p_evidence_payload) ||
      case when v_block_code is not null or cardinality(v_missing_pass_items)>0 then
        jsonb_build_object('recorder_failure',coalesce(v_block_code,'JUDGE_PASS_CONDITIONS_INCOMPLETE'))
      else '{}'::jsonb end,'{}'::jsonb);
  exception when others then
    if v_enforce then raise; end if; -- Observation cannot become a new execution gate. Do not present a missing
    -- receipt as PASS. Preserve a bounded diagnostic without payload or secrets.
    raise warning 'D06_A1_SHADOW_RECEIPT_UNAVAILABLE execution=% step=% sqlstate=%; action=RECONCILE_TRANSITION_RECEIPT_AND_REVALIDATE',p_execution_id,p_step_id,SQLSTATE;
  end;

  if v_enforce then
    if (v_shadow_receipt->>'receipt_sha256'=private.lf_sha256_jsonb_v1(v_shadow_receipt-'receipt_sha256')
       and v_shadow_receipt->>'execution_id'=p_execution_id and v_shadow_receipt->>'step_id'=p_step_id
       and v_shadow_receipt->>'event'=case when v_existing_retryable then 'RETRY' else 'ENTER' end
       and v_shadow_receipt @> '{"recorder_observation":{"mode":"ENFORCED","applied":true},"effect_authority":false}'::jsonb
       and v_shadow_receipt#>>'{recorder_observation,payload_sha256}'=private.lf_sha256_jsonb_v1(p_evidence_payload)
       and v_shadow_receipt#>>'{stage_context,harness,producer_binding,state}'='DECLARATION_VERIFIED'
       and v_shadow_receipt#>>'{stage_context,harness,step_contract_pin_match}'='true'
       and v_shadow_receipt#>>'{occurrence,execution_id}'=p_execution_id
       and v_shadow_receipt#>>'{occurrence,step_id}'=p_step_id
       and v_shadow_receipt#>>'{occurrence,authority_receipt_ref}' like 'github-oidc://'||v_execution.target_repo||'/actions/runs/%'
       and v_shadow_receipt#>>'{occurrence,request_sha256}' ~ '^[0-9a-f]{64}$'
       and v_shadow_receipt->>'decision' in ('ALLOW','ALLOW_WITH_UNDETERMINED','BLOCK','REPAIR')) is not true then
      raise exception 'Reconcile D06 identity, envelope, pins and OIDC on the same step';
    end if;
    if v_shadow_receipt->>'decision' in ('BLOCK','REPAIR') then
      v_block_code:=coalesce(v_block_code,v_shadow_receipt#>>'{codes,0}',v_contract.blocking_code,'STEP_BLOCKED');
      v_block_details:=coalesce(v_block_details,'{}'::jsonb)||jsonb_build_object(
        'd06_receipt',v_shadow_receipt->>'receipt_sha256','d06_codes',v_shadow_receipt->'codes',
        'd06_decision',v_shadow_receipt->>'decision');
    end if;
  end if;
  if v_block_code is not null then v_derived_result:=v_binding.blocked_result_value; end if;
  if not exists(select 1 from jsonb_array_elements_text(v_result_values_norm) rv where rv=v_derived_result) then return jsonb_build_object('outcome','BLOCKED','code','DERIVED_RESULT_NOT_ALLOWED_BY_JUDGE','derived_result',v_derived_result,'durable',false); end if;

  v_payload:=(p_evidence_payload - array['assertions_checked','hard_fails_checked','caller_assertions_ignored']::text[])
    || jsonb_build_object(
      'assertions_checked',v_assertions,
      'hard_fails_checked',v_hard_fails,
      'caller_assertions_ignored',true
    );
  if v_route_guard is not null then
    v_payload:=v_payload||jsonb_build_object('canonical_route_guard_receipt',v_route_guard);
  end if;
  for v_key in select jsonb_array_elements_text(v_binding.required_evidence_keys) loop if not (v_payload ? v_key) then v_payload:=v_payload||jsonb_build_object(v_key,null); end if; end loop;

  if v_derived_result=v_binding.blocked_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','BLOCKED','code',v_block_code,'evidence_ref',p_evidence_ref,'details',v_block_details));
    v_payload:=v_payload||jsonb_build_object('blocking_findings',jsonb_build_array(v_block_code),'blocking_codes',jsonb_build_array(v_block_code),'return_to_worker_reasons','[]'::jsonb);
  elsif v_derived_result=v_binding.return_result_value then
    v_attempt_history:=v_attempt_history||jsonb_build_array(jsonb_build_object('at',clock_timestamp(),'outcome','RETURN','code','JUDGE_PASS_CONDITIONS_INCOMPLETE','evidence_ref',p_evidence_ref,'details',jsonb_build_object('missing_pass_items',to_jsonb(v_missing_pass_items))));
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons',to_jsonb(v_missing_pass_items));
  else
    v_payload:=v_payload||jsonb_build_object('blocking_findings','[]'::jsonb,'blocking_codes','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb);
  end if;

  v_payload:=v_payload||jsonb_build_object('step_result',v_derived_result,'derived_result',v_derived_result,'derived_by_judge',v_binding.judge_code,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'missing_pass_items',to_jsonb(v_missing_pass_items),'triggered_fail_items',to_jsonb(v_triggered_fail_items),'attempt_history',v_attempt_history,'recorded_by_rpc',p_recorder_name,'core_recorder','lf_record_operation_step_core_v1','trust_validation',p_trust_validation);

  if v_existing_retryable then
    update public.lf_operation_execution_steps set status=v_derived_result,evidence_ref=p_evidence_ref,evidence_payload=v_payload,notes='Retry persisted transactionally by operation-neutral recorder core.' where execution_id=p_execution_id and step_order=v_step.step_order and step_id=p_step_id;
  else
    insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
    values(p_execution_id,v_step.step_order,p_step_id,v_derived_result,p_evidence_ref,v_payload,'Recorded transactionally by operation-neutral recorder core.',p_actor_execution_id);
  end if;

  -- A3: observe the durable outcome, not a shadow denial on a clean step.
  begin
    if v_shadow_receipt->>'receipt_sha256' is not null then
      v_d07_recorded:=public.lf_d07_recorded_step_recovery_v1(p_execution_id,p_step_id,v_shadow_receipt->>'receipt_sha256');
    end if;
  exception when others then
    if v_enforce then raise; end if; raise warning 'D07_RECORDED_STEP_ORDER_UNAVAILABLE execution=% step=% sqlstate=%; action=RECONCILE_D06_AND_DURABLE_STEP',p_execution_id,p_step_id,SQLSTATE;
  end;

  if v_enforce and v_shadow_receipt->>'decision' in ('BLOCK','REPAIR') then
    v_order:=v_d07_recorded->'order';
    if (v_order->>'execution_id'=p_execution_id and v_order->>'step_id'=p_step_id
      and v_order->>'source_d06_receipt_sha256'=v_shadow_receipt->>'receipt_sha256'
      and v_order->>'state' in ('OFFERED','BLOCKED') and nullif(btrim(v_order->>'action'),'') is not null
      and v_order->>'deadline' is not null and isfinite((v_order->>'deadline')::timestamptz)
      and (v_order->>'state'='BLOCKED' or (v_order->>'deadline')::timestamptz>clock_timestamp())
      and v_order->'budget' ?& array['max_attempts','attempts_used','remaining']
      and v_order->'carrier'=private.lf_d07_recorded_step_scope_v1(p_execution_id)) is not true then
      raise exception 'Recover the same D07 order with its original deadline, carrier and budget';
    end if;
  end if;
  if v_derived_result=v_binding.clean_result_value and p_close_on_report_output and p_step_id='report_output' then
    select count(*) into v_required_not_clean
    from public.lf_operation_steps s
    left join public.lf_operation_execution_steps es on es.execution_id=p_execution_id and es.step_order=s.step_order and es.step_id=s.step_id
    left join public.lf_operation_step_judge_bindings b on b.operation_code=s.operation_code and b.step_order=s.step_order and b.step_id=s.step_id and b.status=p_binding_status
    where s.operation_code=v_execution.operation_code and s.required is true and s.active is true
    and (not v_snapshot_applies or exists (
      select 1 from jsonb_array_elements_text(v_snapshot_steps) frozen(step_id)
      where frozen.step_id=s.step_id
    )) and (es.step_id is null or b.clean_result_value is null or es.status<>b.clean_result_value);
    if v_required_not_clean>0 then raise exception 'OPERATION_COMPLETION_NOT_CLEAN execution=% required_not_clean=%',p_execution_id,v_required_not_clean; end if;
    update public.lf_operation_execution set status='COMPLETED',completed_at=coalesce(completed_at,now()),manifest=coalesce(manifest,'{}'::jsonb)||jsonb_build_object('operation_closed',true,'next_gate',coalesce(p_evidence_payload->'next_gate',manifest->'next_gate')),updated_by_execution_id=p_actor_execution_id,updated_at=now() where execution_id=p_execution_id and status='IN_PROGRESS';
  end if;

  return jsonb_build_object('outcome',case when v_derived_result=v_binding.clean_result_value then 'STEP_RECORDED' when v_derived_result=v_binding.return_result_value then 'RETURN_TO_ROUTER' else 'BLOCKED' end,'replay',false,'execution_id',p_execution_id,'operation_code',v_execution.operation_code,'step_id',p_step_id,'step_order',v_step.step_order,'execution_order',v_step.execution_order,'status',v_derived_result,'mini_judge_code',v_binding.judge_code,'mini_judge_result',v_derived_result,'next_gate',v_contract.next_if_pass,'resumed_from_blocked',v_existing_retryable,'prior_attempt_count',jsonb_array_length(v_attempt_history),'code',v_block_code)||case when v_d07_recorded is not null then jsonb_build_object('d07_step_recovery',v_d07_recorded) else '{}'::jsonb end;
end;
$function$;
CREATE OR REPLACE FUNCTION private.lf_recorder_revision_matches_v1(p_id text, p_pin text, p_current text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; admission private.lf_execution_pins_v1;
 steps private.lf_execution_pins_v1; owner0 private.lf_execution_pins_v1; scope0 private.lf_execution_pins_v1;
BEGIN
 IF coalesce(p_pin,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_current,'') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_id;
 IF p_pin=p_current THEN
   IF NOT FOUND THEN RETURN false; END IF;
   IF e.operation_code='EJECUCION_PERFIL_LF' AND e.manifest->'gate2_auto_materialized'='true'::jsonb THEN
     RETURN public.lf_qualification_current_v1('OPERATION',e.operation_code,p_current) IS TRUE
       AND (private.lf_execution_pin_current_v1(p_id,'OPERATION_REVISION')).pin_sha256 IS NOT DISTINCT FROM p_pin;
   END IF;
   RETURN true;
 END IF;
 IF NOT FOUND OR e.status IS DISTINCT FROM 'IN_PROGRESS' OR e.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
    OR e.manifest->'gate2_auto_materialized' IS DISTINCT FROM 'true'::jsonb
    OR e.manifest->>'governed_caller_method' IS DISTINCT FROM 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1'
    OR e.manifest->>'caller_repository' IS DISTINCT FROM e.target_repo
    OR nullif(e.manifest->>'caller_workflow_ref','') IS NULL
    OR p_current IS DISTINCT FROM public.lf_operation_revision_sha256_v1(e.operation_code)
    OR public.lf_qualification_current_v1('OPERATION',e.operation_code,p_current) IS NOT TRUE
 THEN RETURN false; END IF;
 admission:=private.lf_execution_pin_current_v1(p_id,'OPERATION_REVISION');
 steps:=private.lf_execution_pin_current_v1(p_id,'STEP_CONTRACT_SET');
 owner0:=private.lf_execution_pin_current_v1(p_id,'OWNER_LANE');
 scope0:=private.lf_execution_pin_current_v1(p_id,'EFFECT_SCOPE');
 -- No call through D07 here: D07 itself consumes the continuation decision.
 IF admission.pin_key IS DISTINCT FROM e.operation_code OR admission.pin_sha256 IS DISTINCT FROM p_pin
    OR admission.pinned_at IS NULL OR steps.pin_sha256 IS NULL OR scope0.pin_sha256 IS NULL
    OR steps.pin_payload->'steps' IS DISTINCT FROM private.lf_step_contract_set_v1(e.operation_code)
    OR steps.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(steps.pin_payload->'steps')
    OR scope0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(private.lf_effect_scope_v1(e))
    OR owner0.pin_key IS DISTINCT FROM private.lf_execution_lane_v1(p_id)
    OR coalesce(owner0.pin_key,'') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE')
    OR owner0.pin_payload->>'owner' IS DISTINCT FROM p_id
    OR owner0.pin_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(jsonb_build_object('lane',owner0.pin_key,'owner',p_id))
 THEN RETURN false; END IF;
 -- Only the legacy pair established by the two successful Train receipts.
 -- The PR numbers identify provenance, never the hashes being compared.
 RETURN EXISTS (
   SELECT 1 FROM public.lf_qualification_receipts before0
   JOIN public.lf_qualification_receipts after0 ON after0.subject_code=before0.subject_code
   JOIN public.lf_operation_execution t0 ON before0.created_by_execution_id='EXEC-D06-GATE2-TRAIN-'||(t0.manifest->>'train_run_id')
   JOIN public.lf_operation_execution t1 ON after0.created_by_execution_id='EXEC-D06-REPINS-TRAIN-'||(t1.manifest->>'train_run_id')
   WHERE before0.subject_type='OPERATION' AND after0.subject_type='OPERATION'
    AND before0.subject_code=e.operation_code AND before0.revision_sha256=p_pin AND after0.revision_sha256=p_current
    AND before0.invalidated_at IS NULL AND after0.invalidated_at IS NULL
    AND admission.pinned_at BETWEEN before0.qualified_at AND after0.qualified_at
    AND t0.operation_code='ACTUALIZACION_DB_LF' AND t1.operation_code=t0.operation_code
    AND t0.target_repo=e.target_repo AND t1.target_repo=e.target_repo
    AND t0.manifest->>'producer'='lf-migration-merge-train' AND t1.manifest->>'producer'='lf-migration-merge-train'
    AND t0.status='COMPLETED' AND t1.status='COMPLETED'
    AND t0.manifest->>'pr'='6341' AND t1.manifest->>'pr'='6366'
    AND t0.target_code='20261221184600_lf_d06_gate2_enforcement_v1'
    AND t1.target_code='20261221215431_lf_d06_recorder_pin_successor_v1'
 ) OR EXISTS (
   SELECT FROM private.lf_component_activations_v1 a
   JOIN private.lf_component_succession_v1 s ON s.predecessor_activation_id=a.activation_id
   JOIN private.lf_component_activations_v1 b ON b.activation_id=s.successor_activation_id
   WHERE a.component_type='OPERATION' AND b.component_type=a.component_type
    AND a.component_code=e.operation_code AND b.component_code=a.component_code
    AND b.consumer_scope=a.consumer_scope AND s.disposition='COMPATIBLE'
    AND a.revision_sha256=p_pin AND b.revision_sha256=p_current
    AND private.lf_component_pin_valid_v1(a.activation_id)
    AND private.lf_component_activation_current_v1(b.activation_id)
 );
END
$function$;
SET check_function_bodies=on;

-- PG17 only. The known Creator contract and the two step contracts are
-- seeded before the candidate. The operator has no production effect.
INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,lifecycle_state_code)
 VALUES('CREACION_PERFIL_LF','1','PRODUCCION_CONTROLADA_READ_ONLY','fixture/repo','OP_ACTIVE') ON CONFLICT DO NOTHING;
INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,
 required_before_write,required_after_write,blocked,status)
 VALUES('CREACION_PERFIL_LF','CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1','supabase/public/lf_operation_contracts/CREACION_PERFIL_LF/CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1','551112730f1caa77100c9210612010a7a04be83b1d201b9990f32f7bf2de4e95',
 $prior${"lifecycle":{"domain":"plataforma","events":[{"step_id":"init_execution","event_code":"EXECUTION_REGISTERED","producer_ref":"lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)","harness_action":"ADMIT","step_contract_sha256":"35e9be0940a422dfad9a44913e6c5ecdcea551142eb128531f67ca13fffd5187","event_contract_sha256":"9b7d7e8799a0975ee90a04ccf0de27da92a12c18de551c71992cd519cdbcb0c9","producer_definition_sha256":"ea7d4b4d43759519b9f18b8a9c0904ad158983b2d6e960f918d7c70f8490eb98"},{"step_id":"sandbox","event_code":"STEP_EVIDENCE","producer_ref":"lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)","execution_mode":"REUSE_STEP200_OBSERVED_CASES","harness_action":"PRODUCE","source_step_id":"evals_depth_validation","evidence_ceiling":"NATIVE_SAME_CONTEXT_NOT_INDEPENDENT","recorder_core_ref":"lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)","step_contract_sha256":"debba5974dc88097ea31a73c6dbbb6873c358e8337ae76aadf482177dc22f355","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","producer_definition_sha256":"8ebc78da7ab17860333df56ac1754d9e89ef1defb6d95aac68fbb33e8e3719df","recorder_core_definition_sha256":"bf3b991dcf0eede3a38d9edf2d0a9820bb51c33cd727bd28ce5f81e93fd10d6a"}],"version":1,"policy_refs":[{"code":"POL-LF-OPERATION-LIFECYCLE","sha256":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00"},{"code":"POL-LF-POLICY-CONSUMPTION","sha256":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f"}]},"validated_allowed":false,"runtime_enable_allowed":false,"production_general_allowed":false,"minimal_contract_first_required":true,"small_patch_preferred_when_sufficient":true,"close_allowed_only_after_all_depth_gates_pass":true,"pass_allowed_only_with_concrete_depth_evidence":true,"write_allowed_only_after_canonical_execution_binding":true,"pack_pass_allowed_only_if_each_internal_item_has_depth_matrix":true,"github_required_only_when operation scope includes repository write":true}$prior$::jsonb,
 '["router_read","v_lf_fuente_operativa_read","contract_read","execution_bound_to_target_before_change","all_required_depth_steps_registered","step_depth_validation_required","pack_internal_depth_validation_required","examples_depth_validation_required","evals_depth_validation_required","judge_depth_validation_required","schema_depth_validation_required","output_modes_validation_required","blocking_overrides_validation_required","minimal_contract_first_check"]','["readback_contract_active","readback_depth_judge_active","negative_profile_weak_evidence_blocked","negative_score_without_evidence_blocked","negative_symbolic_pass_blocked","positive_full_depth_pass_documented","no_github_write","no_lf_activos_write","no_runtime","no_validated","minimal_patch_scope_readback"]','["direct_write_without_lf_operation_execution","step_pass_without_depth_evidence","pack_pass_with_weak_internal_item","symbolic_PASS","symbolic_VALIDATED","score_without_evidence","generic_or_basic_examples_as_depth","non_executable_eval_as_depth","judge_without_fail_if_thresholds","schema_allowing_generic_evidence","freeform_output_mode_without_closed_template","override_not_enforced","runtime_enable","validated_mark","production_general_claim","new_layer_without_minimal_contract_first_check","oversized_example_when_small_contract_patch_sufficient"]','ACTIVE_ENFORCEMENT');
-- Preserve the existing v0.2 candidate alongside the active v0.1 contract.
INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,allowed,
 required_before_write,required_after_write,blocked,status)
 SELECT operation_code,'CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.2','supabase://public/lf_operation_contracts/CREACION_PERFIL_LF/CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.2','81f3e12a4367e6681dc060a1b836a5f1a29b09dc78f9b39278459885c3213ac2',
  $candidate${"artifact_pins":[{"step_id":"completeness","schema_ref":"github://cristhianlujan/claude-persona-lf-patch@c49faa6fe0eb1bb281e6ab42667b573b0d008d1f/skills/profile_creator/validators/phase4_evidence_v1.py","artifact_type":"PROFILE_KNOWLEDGE_PRESERVATION_READBACK","schema_sha256":"0d67d987ecb5c708ee60acb0d824148c8e4c06244635aae9672594e3c481c2f0"},{"step_id":"rubric","schema_ref":"github://cristhianlujan/claude-persona-lf-patch@c49faa6fe0eb1bb281e6ab42667b573b0d008d1f/sandbox/lf_contract_gate_test/adaptive_harness/lf_native_evaluation_plan_artifact_v1.py","artifact_type":"NATIVE_EVALUATION_PLAN","schema_sha256":"0ee3686d130c04c515187b7fc48f1f53625d3483cdc127bd5e04875d0d9c0b33"}],"validated_allowed":false,"runtime_enable_allowed":false,"production_general_allowed":false,"minimal_contract_first_required":true,"small_patch_preferred_when_sufficient":true,"close_allowed_only_after_all_depth_gates_pass":true,"pass_allowed_only_with_concrete_depth_evidence":true,"write_allowed_only_after_canonical_execution_binding":true,"pack_pass_allowed_only_if_each_internal_item_has_depth_matrix":true,"github_required_only_when operation scope includes repository write":true,"lifecycle":{"domain":"plataforma","events":[{"step_id":"init_execution","event_code":"EXECUTION_REGISTERED","producer_ref":"lf_profile_creation_begin_v1(text,text,text,text,text,text,text,jsonb)","harness_action":"ADMIT","step_contract_sha256":"35e9be0940a422dfad9a44913e6c5ecdcea551142eb128531f67ca13fffd5187","event_contract_sha256":"9b7d7e8799a0975ee90a04ccf0de27da92a12c18de551c71992cd519cdbcb0c9","producer_definition_sha256":"ea7d4b4d43759519b9f18b8a9c0904ad158983b2d6e960f918d7c70f8490eb98"},{"step_id":"sandbox","event_code":"STEP_EVIDENCE","producer_ref":"lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)","execution_mode":"REUSE_STEP200_OBSERVED_CASES","harness_action":"PRODUCE","source_step_id":"evals_depth_validation","evidence_ceiling":"NATIVE_SAME_CONTEXT_NOT_INDEPENDENT","recorder_core_ref":"lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)","step_contract_sha256":"debba5974dc88097ea31a73c6dbbb6873c358e8337ae76aadf482177dc22f355","event_contract_sha256":"8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde","producer_definition_sha256":"8ebc78da7ab17860333df56ac1754d9e89ef1defb6d95aac68fbb33e8e3719df","recorder_core_definition_sha256":"bf3b991dcf0eede3a38d9edf2d0a9820bb51c33cd727bd28ce5f81e93fd10d6a"}],"version":1,"policy_refs":[{"code":"POL-LF-OPERATION-LIFECYCLE","sha256":"2adb62f8b47a599fd6a6ce2ed1f7b545678b15b0283a07dccdc235bea37e3c00"},{"code":"POL-LF-POLICY-CONSUMPTION","sha256":"a6bd42d3f6d94c4ae9c16bf1792d26fe85300d038382906f81cca079e77aa22f"}]}}$candidate$::jsonb,
  required_before_write,required_after_write,blocked,'CANDIDATO_READ_ONLY'
 FROM public.lf_operation_contracts WHERE operation_code='CREACION_PERFIL_LF'
 AND contract_code='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';
INSERT INTO public.lf_operation_steps(operation_code,step_order,step_id,required,evidence_required,source_path,execution_order)
 VALUES('CREACION_PERFIL_LF',2,'operational_source',true,'G05','fixture',20),
       ('CREACION_PERFIL_LF',7,'creator_asset',true,'act0045_checked','fixture',30),
       ('CREACION_PERFIL_LF',3,'repo_matrix_read',true,'G05','fixture',40),
       ('CREACION_PERFIL_LF',4,'contract_read',true,'contract_read','fixture',50);
INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,purpose,
 blocking_code,mini_judge_code,output_payload,required_evidence_keys)
 VALUES
 ('CREACION_PERFIL_LF','operational_source',2,20,'CONTRACT_CREACION_PERFIL_LF_OPERATIONAL_SOURCE_V1','Leer fuente operativa vigente en Supabase y confirmar que la operación puede continuar con activo vigente.','FIXTURE_BLOCK','P5B_JUDGE','["source_read","step_result","blocking_codes","next_gate"]','["source_read","step_result","blocking_codes"]'),
 ('CREACION_PERFIL_LF','creator_asset',7,30,'CONTRACT_CREACION_PERFIL_LF_CREATOR_ASSET_V1','Verificar ACT-0045.','FIXTURE_BLOCK','P5B_JUDGE','["act0045_checked","step_result","blocking_codes","next_gate"]','["act0045_checked","step_result","blocking_codes"]'),
 ('CREACION_PERFIL_LF','contract_read',4,50,'CONTRACT_CREACION_PERFIL_LF_CONTRACT_READ_V1','Límite del piloto.','FIXTURE_BLOCK','P5B_JUDGE','["contract_read","step_result","blocking_codes"]','["contract_read","step_result","blocking_codes"]'),
 ('CREACION_PERFIL_LF','repo_matrix_read',3,40,'CONTRACT_CREACION_PERFIL_LF_REPO_MATRIX_READ_V1','Resolver matriz/repositorios autorizados para el tipo de artefacto sin hardcodear destino en instrucciones.','FIXTURE_BLOCK','P5B_JUDGE','["matriz_repos_lf_yaml_read","step_result","blocking_codes","next_gate"]','["matriz_repos_lf_yaml_read","step_result","blocking_codes"]');
INSERT INTO public.lf_operation_judges(operation_code,judge_code,judge_path,pass_if,fail_if,result_values,status)
 VALUES('CREACION_PERFIL_LF','P5B_JUDGE','fixture','{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true}','{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true}','["STEP_CLEAN_PASS","STEP_BLOCKED","RETURN_TO_ROUTER"]','ACTIVE_ENFORCEMENT');
INSERT INTO public.lf_operation_step_judge_bindings(operation_code,step_order,step_id,judge_code,clean_result_value,
 blocked_result_value,return_result_value,status)
 VALUES('CREACION_PERFIL_LF',2,'operational_source','P5B_JUDGE','STEP_CLEAN_PASS','STEP_BLOCKED','RETURN_TO_ROUTER','ACTIVE_ENFORCEMENT'),
       ('CREACION_PERFIL_LF',7,'creator_asset','P5B_JUDGE','STEP_CLEAN_PASS','STEP_BLOCKED','RETURN_TO_ROUTER','ACTIVE_ENFORCEMENT'),
       ('CREACION_PERFIL_LF',4,'contract_read','P5B_JUDGE','STEP_CLEAN_PASS','STEP_BLOCKED','RETURN_TO_ROUTER','ACTIVE_ENFORCEMENT'),
       ('CREACION_PERFIL_LF',3,'repo_matrix_read','P5B_JUDGE','STEP_CLEAN_PASS','STEP_BLOCKED','RETURN_TO_ROUTER','ACTIVE_ENFORCEMENT');
ALTER TABLE public.lf_operation_step_judge_bindings ADD COLUMN IF NOT EXISTS required_evidence_keys jsonb;
UPDATE public.lf_operation_step_judge_bindings b SET required_evidence_keys=c.required_evidence_keys
 FROM public.lf_operation_step_contracts c WHERE b.operation_code=c.operation_code AND b.step_id=c.step_id
 AND b.operation_code='CREACION_PERFIL_LF';
UPDATE public.lf_operation_step_contracts SET pass_condition='{"must_have_evidence":"matriz_repos_lf_yaml_read","source_snapshot_v1":{"mode":"PIN_BASELINE_SOURCE","step_id":"repo_matrix_read","guidance":"Resolve current destination from Supabase; pin one exact repository commit and read only the matrix document from Git.","execution_order":40,"revision_change_action":"PRESERVE_HISTORICAL_BASELINE_AND_RESOLVE_NEW_LIVE_AUTHORITY"},"must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true}'
 WHERE operation_code='CREACION_PERFIL_LF' AND step_id='repo_matrix_read';
UPDATE public.lf_operation_step_contracts SET pass_condition='{"must_have_evidence":"source_read","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true}'
 WHERE operation_code='CREACION_PERFIL_LF' AND step_id='operational_source';
UPDATE public.lf_operation_step_contracts SET pass_condition='{"must_have_evidence":"act0045_checked","must_not_be_generic":true,"must_match_step_purpose":true,"required_if_step_required":true}'
 WHERE operation_code='CREACION_PERFIL_LF' AND step_id='creator_asset';
INSERT INTO private.lf_harness_execution_status_map_v1 VALUES('CREACION_PERFIL_LF','IN_PROGRESS','ACTIVE') ON CONFLICT DO NOTHING;
-- Reuse the isolated PG17 schema. Its registry fixture can be narrower
-- than the production catalog. Only the disposable clone is extended.
ALTER TABLE private.lf_typed_evidence_schema_registry_v3
 ADD COLUMN IF NOT EXISTS validator_version text,
 ADD COLUMN IF NOT EXISTS description text,
 ADD COLUMN IF NOT EXISTS registered_by_execution_id text;
-- Isolated clone only. Reproduce the owner and the separation guard.
DO $registry$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='lf_governance_owner_v3') THEN
  CREATE ROLE lf_governance_owner_v3 NOLOGIN NOINHERIT;
 END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='lf_writer_verifier_v7') THEN
  CREATE ROLE lf_writer_verifier_v7 NOLOGIN NOINHERIT;
 END IF;
END $registry$;
-- Disposable PG17 cluster only. Earlier native fixtures use the legacy
-- membership defaults. Reproduce the current v7 restrictions before replay.
ALTER ROLE lf_governance_owner_v3 NOLOGIN NOINHERIT NOBYPASSRLS;
ALTER ROLE lf_writer_verifier_v7 NOLOGIN NOINHERIT NOBYPASSRLS;
GRANT lf_governance_owner_v3 TO postgres WITH INHERIT FALSE, SET FALSE;
GRANT lf_writer_verifier_v7 TO postgres WITH INHERIT FALSE, SET FALSE;
ALTER FUNCTION private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb) OWNER TO lf_governance_owner_v3;
CREATE OR REPLACE FUNCTION private.fn_governance_role_separation_v7_valid()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select
    (
      select count(*)=2
      from pg_catalog.pg_roles r
      where r.rolname in ('lf_governance_owner_v3','lf_writer_verifier_v7')
    )
    and not exists (
      select 1
      from pg_catalog.pg_roles r
      where r.rolname in ('lf_governance_owner_v3','lf_writer_verifier_v7')
        and (r.rolcanlogin or r.rolinherit or r.rolbypassrls)
    )
    and not exists (
      select 1
      from pg_catalog.pg_auth_members m
      join pg_catalog.pg_roles member_role on member_role.oid=m.member
      join pg_catalog.pg_roles granted_role on granted_role.oid=m.roleid
      where granted_role.rolname in ('lf_governance_owner_v3','lf_writer_verifier_v7')
        and (
          member_role.rolname <> 'postgres'
          or m.inherit_option
          or m.set_option
        )
    )
    and not exists (
      select 1
      from pg_catalog.pg_auth_members m
      join pg_catalog.pg_roles member_role on member_role.oid=m.member
      where member_role.rolname in ('lf_governance_owner_v3','lf_writer_verifier_v7')
    );
$function$;

CREATE OR REPLACE FUNCTION private.fn_guard_governed_relation_v3()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
begin
  if not pg_has_role(current_user, 'lf_governance_owner_v3', 'MEMBER') then
    raise exception using
      errcode='42501',
      message=format('governed relation %I.%I only accepts writes through an authorized v3 writer', tg_table_schema, tg_table_name);
  end if;

  if tg_argv[0]='APPEND_ONLY' and tg_op in ('UPDATE','DELETE') then
    raise exception using
      errcode='55000',
      message=format('%I.%I is append-only',tg_table_schema,tg_table_name);
  end if;

  if tg_op='DELETE' then return old; end if;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.lf_validator_descriptor_v1(p_code text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT jsonb_build_object('interface','LF_DETERMINISTIC_VALIDATOR_V1','fact',p_code,
   'signature',v.signature,'definition_sha256',encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex'))
 FROM (VALUES
   ('live_evidence_valid','private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb)','boolean'::regtype),
   ('live_transition_valid','public.lf_execution_step_transition_check_v1(text,text,text,jsonb)','jsonb'::regtype),
   ('live_step_pin_valid','public.lf_execution_stage_context_v1(text,text,text)','jsonb'::regtype),
   ('required_skills_completed','private.lf_profile_required_skills_completed_v1(text)','boolean'::regtype),
   ('child_operations_closed','private.lf_profile_open_child_operations_v1(text)','jsonb'::regtype)
 ) v(fact,signature,return_type)
 JOIN pg_proc p ON p.oid=to_regprocedure(v.signature) AND p.prokind='f' AND p.prorettype=v.return_type
 WHERE v.fact=p_code
$function$;

CREATE OR REPLACE FUNCTION private.lf_d06_validation_run_v1(p_execution_id text, p_step_id text, p_event text, p_payload jsonb, p_structural jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE plan0 jsonb; ctx jsonb; mode0 text; entry jsonb; validator jsonb; fact text; ok boolean;
 facts0 jsonb; rule0 jsonb; result0 jsonb; condition0 jsonb; domain0 text; code0 text;
 action0 text; decision0 text; domains0 jsonb; failures0 jsonb; missing0 jsonb; reports jsonb:='{}';
 unavailable constant text:='TESTING_OBLIGATIONS_LIVE_UNAVAILABLE';
 invalid constant text:='TESTING_OBLIGATIONS_LIVE_PLAN';
BEGIN
 plan0:=private.lf_d06_validation_plan_v1(p_execution_id,p_step_id,p_event);
 IF plan0->>'state' IS DISTINCT FROM 'PLANNED'
 OR plan0->>'digest' IS DISTINCT FROM private.lf_sha256_jsonb_v1(plan0-'digest') THEN
   plan0:=plan0||'{"DUE":[{"domain":"plan"}],"SHADOW":[]}'::jsonb;
 ELSIF plan0->'DUE'='[]'::jsonb AND plan0->'SHADOW'='[]'::jsonb THEN
   RETURN jsonb_build_object('state','SKIPPED','reason',coalesce(plan0->>'reason','NOT_APPLICABLE'),
     'plan',plan0,'decision','PRESERVE','validation_report',NULL,'effect_authority',false);
 END IF;
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 FOREACH mode0 IN ARRAY ARRAY['DUE','SHADOW'] LOOP
   domains0:='{}'; failures0:='[]'; missing0:='[]';
   FOR entry IN SELECT value FROM jsonb_array_elements(plan0->mode0) LOOP
     domain0:=entry->>'domain'; code0:=NULL; facts0:='{}'; rule0:=entry->'rule';
     BEGIN
       IF plan0->>'reason'='SHADOW_PLAN_UNVERIFIED' OR entry->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE'
       OR coalesce(jsonb_array_length(entry->'validators'),0)=0
       OR plan0->>'context_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(ctx) THEN code0:=invalid; END IF;
       FOR validator IN SELECT value FROM jsonb_array_elements(entry->'validators') WHERE code0 IS NULL LOOP
         fact:=validator->>'fact'; ok:=NULL;
         BEGIN
           IF validator#>>'{component,implementation,interface}'='LF_DETERMINISTIC_VALIDATOR_V1'
           AND validator#>>'{component,implementation,fact}'=fact THEN
             CASE fact
             WHEN 'live_evidence_valid' THEN
               IF plan0->>'registry_sha256' ~ '^[0-9a-f]{64}$' THEN
                 ok:=coalesce(private.fn_lf_typed_evidence_payload_valid_v3(plan0->>'schema',p_payload),false);
               END IF;
             WHEN 'live_transition_valid' THEN
               -- Reuse the exact result already obtained by the official gate.
               ok:=(p_structural->>'decision' IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
                   AND p_structural->'codes'='[]'::jsonb);
             WHEN 'live_step_pin_valid' THEN
               ok:=ctx#>'{harness,step_contract_pin_match}'='true'::jsonb;
             WHEN 'required_skills_completed' THEN
               -- Server tables only; neither the payload nor the caller is read.
               ok:=private.lf_profile_required_skills_completed_v1(p_execution_id);
             WHEN 'child_operations_closed' THEN
               ok:=private.lf_profile_open_child_operations_v1(p_execution_id)='[]'::jsonb;
             ELSE ok:=NULL;
             END CASE;
           END IF;
           IF ok IS NULL THEN code0:=unavailable;
           ELSE facts0:=facts0||jsonb_build_object(fact,ok); END IF;
         EXCEPTION WHEN OTHERS THEN code0:='TESTING_OBLIGATIONS_LIVE_ERROR'; END;
       END LOOP;
       IF code0 IS NULL THEN
         IF entry->'path'='[]'::jsonb THEN
           result0:=plataforma.nucleo_evaluacion_historica_v1(rule0->>'rule_code',(rule0->>'revision')::int,
             rule0->>'digest',rule0->'parameter_refs',facts0);
           ok:=CASE WHEN result0->>'status'='HISTORICAL_EVALUATED' THEN (result0->>'result')::boolean END;
         ELSE
           -- Use the official parameter substitution on each disjoint OR group.
           condition0:=(plataforma.nucleo_detalle_historico_v1(rule0->>'rule_code',
             (rule0->>'revision')::int,rule0->>'digest')->'condition')#>ARRAY(SELECT jsonb_array_elements_text(entry->'path'));
           condition0:=plataforma.nucleo_condicion_parametros_fijados_v1(condition0,rule0->'parameter_refs');
           ok:=plataforma.nucleo_eval_v1(condition0,facts0)::boolean;
         END IF;
         IF ok IS NULL THEN code0:=invalid;
         ELSIF ok THEN code0:=coalesce(entry->>'code',invalid); END IF;
       END IF;
     EXCEPTION WHEN OTHERS THEN code0:='TESTING_OBLIGATIONS_LIVE_ERROR'; END;
     IF code0 IS NOT NULL THEN
       SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=code0;
       IF nullif(btrim(action0),'') IS NULL THEN
         code0:=unavailable;
         SELECT accion INTO STRICT action0 FROM plataforma.nucleo_errores WHERE codigo=code0;
       END IF;
       IF code0 IN (unavailable,invalid,'TESTING_OBLIGATIONS_LIVE_ERROR') THEN
         missing0:=missing0||to_jsonb(domain0);
       END IF;
       failures0:=failures0||jsonb_build_array(jsonb_build_object('domain',domain0,'code',code0,
         'action',action0,'detail',jsonb_build_object('action',action0)));
       IF mode0='DUE' THEN
         -- No passive wait: only P3b owns the bounded reconsultation port.
         decision0:=CASE WHEN decision0='BLOQUEAR' OR entry->>'effect'='BLOQUEAR'
           OR code0 IN (invalid,unavailable,'TESTING_OBLIGATIONS_LIVE_ERROR') THEN 'BLOQUEAR' ELSE 'CORREGIR' END;
       END IF;
     END IF;
     domains0:=domains0||jsonb_build_object(domain0,CASE WHEN code0 IS NULL THEN 'PASS' ELSE 'FAIL' END);
   END LOOP;
   reports:=reports||jsonb_build_object(mode0,jsonb_build_object('schema_version','lf-validation-report/v1',
     'name','d06-live-'||lower(mode0),'domains',domains0,'failures',failures0,
     'failure_count',jsonb_array_length(failures0),'domains_not_run',missing0,
     'verdict',CASE WHEN failures0='[]'::jsonb THEN 'PASS' ELSE 'FAIL' END));
 END LOOP;
 RETURN jsonb_build_object('plan',plan0,'input_sha256',private.lf_sha256_jsonb_v1(coalesce(p_payload,'null')),
   'structural_sha256',private.lf_sha256_jsonb_v1(p_structural),'validation_report',reports->'DUE',
   'shadow_report',reports->'SHADOW','decision',coalesce(decision0,'PRESERVE'),'effect_authority',false);
END $function$;

CREATE OR REPLACE FUNCTION public.lf_harness_agent_result_v1(p_execution_id text, p_lane text, p_owner text, p_caller jsonb, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution; p private.lf_execution_pins_v1; old private.lf_execution_pins_v1;
 owner0 private.lf_execution_pins_v1; d private.lf_harness_dispatch_v1; s public.lf_operation_execution_steps;
 t private.lf_execution_transition_receipts_v1; b jsonb; material jsonb; rep jsonb;
 r jsonb; live0 jsonb; structural jsonb; context0 jsonb; occurrence0 jsonb; pre jsonb; decided jsonb; ref0 text;
 projection jsonb; digest0 text; receipt jsonb; id0 text; step0 text; gate0 jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id FOR UPDATE;
 owner0:=private.lf_execution_pin_current_v1(p_execution_id,'OWNER_LANE');
 IF e.execution_id IS NULL OR NOT private.lf_p5_caller_v1(e,p_caller) OR NOT private.lf_p5_enrolled_v1(p_execution_id)
 OR owner0.pin_key IS DISTINCT FROM p_lane OR owner0.pin_payload->>'owner' IS DISTINCT FROM p_owner
 THEN RETURN private.lf_p5_fail_v1('GOVERNANCE_APPROVAL_P5_RECEIVER_AUTH'); END IF;
 rep:='{"schema_version":"lf-validation-report/v1","name":"p5-receiver","verdict":"PASS","domains":{},"failures":[],"failure_count":0,"domains_not_run":["cognitive"]}';
 id0:=p_result#>>'{binding,dispatch_id}';
 IF coalesce(id0,'') !~ '^[1-9][0-9]{0,18}$' THEN RETURN private.lf_p5_fail_v1('API_DATA_CONTRACT_P5_PACKET_MISMATCH'); END IF;
 p:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','p5b:claim:'||id0);
 IF p.seq IS NULL OR p.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(p.pin_payload)
 THEN RETURN private.lf_p5_fail_v1('API_DATA_CONTRACT_P5_PACKET_MISMATCH'); END IF;
 b:=p.pin_payload->'binding'; step0:=b->>'step_id'; material:=p_result->'material';
 IF jsonb_typeof(p_result) IS DISTINCT FROM 'object' OR p_result->>'schema_version' IS DISTINCT FROM 'LF_HARNESS_AGENT_RESULT_V1'
 OR p_result-'schema_version'-'binding'-'packet_sha256'-'material'-'material_sha256'<>'{}'
 OR p_result->'binding' IS DISTINCT FROM b OR p_result->>'packet_sha256' IS DISTINCT FROM p.pin_sha256
 THEN rep:=private.lf_agent_report_add_v1(rep,'binding','API_DATA_CONTRACT_P5_PACKET_MISMATCH');
 ELSE rep:=jsonb_set(rep,'{domains,binding}','"PASS"',true); END IF;
 IF jsonb_typeof(material) IS DISTINCT FROM 'object' OR octet_length(material::text)>(p.pin_payload#>>'{limits,P5_RESULT_MAX_BYTES,value}')::int
 THEN rep:=private.lf_agent_report_add_v1(rep,'size','CONTEXT_BUDGET_RETRIEVAL_POLICY_P5_CONTEXT_OVERSIZE');
 ELSE
  BEGIN digest0:=private.lf_canonical_sha256_v1(material);
  EXCEPTION WHEN OTHERS THEN digest0:=NULL; END;
  IF digest0 IS NULL OR digest0 IS DISTINCT FROM p_result->>'material_sha256' THEN rep:=private.lf_agent_report_add_v1(rep,'digest','API_DATA_CONTRACT_P5_RESULT_DIGEST');
  ELSE rep:=jsonb_set(rep,'{domains,digest}','"PASS"',true); END IF;
 END IF;
 SELECT * INTO d FROM private.lf_harness_dispatch_v1 WHERE execution_id=p_execution_id AND dispatch_id::text=id0 FOR UPDATE;
 old:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','p5b:consumed:'||id0);
 IF old.seq IS NOT NULL THEN
  -- Replay the exact consumed material even after the lease and execution completed.
  SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id=step0;
  IF rep->>'verdict'='PASS' AND old.pin_sha256=private.lf_canonical_sha256_v1(old.pin_payload)
   AND old.pin_payload->>'packet_sha256'=p.pin_sha256 AND old.pin_payload->>'material_sha256'=digest0
   AND d.status='DONE' AND s.evidence_ref=old.pin_payload->>'evidence_ref'
   AND private.lf_step_is_clean_v1(e.operation_code,step0,s.status)
   AND private.lf_sha256_jsonb_v1(to_jsonb(s))=old.pin_payload->>'recorder_row_sha256'
   AND EXISTS(SELECT FROM private.lf_execution_transition_receipts_v1 x WHERE x.execution_id=p_execution_id
    AND x.step_id=step0 AND x.receipt_sha256=old.pin_payload->>'transition_receipt_sha256'
    AND x.receipt_sha256=private.lf_sha256_jsonb_v1(x.decision_material))
  THEN RETURN old.pin_payload||jsonb_build_object('receipt_sha256',old.pin_sha256,'replay',true); END IF;
  RETURN private.lf_p5_fail_v1('AUDIT_P5_READBACK_REQUIRED')||jsonb_build_object('validation_report',rep);
 END IF;
 IF d.status IS DISTINCT FROM 'CLAIMED' OR d.lane IS DISTINCT FROM p_lane OR d.claimed_by IS DISTINCT FROM p_owner
 OR d.cursor_step IS DISTINCT FROM step0 OR e.status IS DISTINCT FROM 'IN_PROGRESS'
 OR private.lf_execution_cursor_v1(p_execution_id)->>'next_step' IS DISTINCT FROM step0
 OR e.lease_owner IS DISTINCT FROM b->>'lease_owner' OR e.lease_fence::text IS DISTINCT FROM b->>'lease_fence'
 OR e.lease_expires_at IS NULL OR e.lease_expires_at<=clock_timestamp() OR e.lease_expires_at IS DISTINCT FROM (b->>'lease_expires_at')::timestamptz
 THEN rep:=private.lf_agent_report_add_v1(rep,'fence','FRESHNESS_INVALIDATION_P5_FENCE_STALE');
 ELSE rep:=jsonb_set(rep,'{domains,fence}','"PASS"',true); END IF;
 r:=public.lf_harness_agent_resolve_v1(p_execution_id,p_lane,p_owner,p_caller);
 projection:=private.lf_p5_projection_v1(p_execution_id,step0,r->'component');
 IF r->>'outcome'<>'RESOLVED' OR projection->>'outcome' IS DISTINCT FROM 'PROJECTED'
 OR ((projection->'contract')-'rule_package_sha256'::text) IS DISTINCT FROM ((p.pin_payload->'contract')-'rule_package_sha256'::text)
 OR projection->'limits' IS DISTINCT FROM p.pin_payload->'limits'
 OR r->'component' IS DISTINCT FROM p.pin_payload->'component'
 THEN rep:=private.lf_agent_report_add_v1(rep,'contract','DEPENDENCIES_P5_CONTRACT_UNAVAILABLE');
 ELSE rep:=jsonb_set(rep,'{domains,contract}','"PASS"',true); END IF;
 IF (CASE WHEN jsonb_typeof(material)='object' AND octet_length(material::text)<=(p.pin_payload#>>'{limits,P5_RESULT_MAX_BYTES,value}')::int THEN private.fn_lf_typed_evidence_payload_valid_v3(p.pin_payload#>>'{contract,evidence_schema_version}',material) ELSE false END) IS NOT TRUE
 THEN rep:=private.lf_agent_report_add_v1(rep,'g05','API_DATA_CONTRACT_P5_G05_INVALID');
 ELSE rep:=jsonb_set(rep,'{domains,g05}','"PASS"',true); END IF;
 -- All independent deterministic failures precede any operation registrar or semantic judgment.
 structural:=public.lf_execution_step_transition_check_v1(p_execution_id,step0,'PRODUCE','{}');
 live0:=private.lf_d06_validation_run_v1(p_execution_id,step0,'PRODUCE',material,structural);
 IF live0#>>'{validation_report,verdict}'='FAIL' THEN
  rep:=rep||jsonb_build_object('verdict','FAIL','domains',(rep->'domains')||(live0#>'{validation_report,domains}'),
   'failures',(rep->'failures')||(live0#>'{validation_report,failures}'),
   'failure_count',(rep->>'failure_count')::integer+(live0#>>'{validation_report,failure_count}')::integer);
 END IF;
 IF structural->>'decision' NOT IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
 THEN rep:=private.lf_agent_report_add_v1(rep,'transition','GOVERNANCE_APPROVAL_P5_D06_REFUSED'); END IF;
 IF rep->>'verdict'<>'PASS' THEN RETURN private.lf_p5_fail_v1(coalesce(rep#>>'{failures,0,code}','API_DATA_CONTRACT_P5_G05_INVALID'))
  ||jsonb_build_object('validation_report',rep,'live_validation',live0,'recorder_called',false); END IF;
 occurrence0:=jsonb_build_object('authority_receipt_ref','github-oidc://'||(p_caller->>'repository')||'/actions/runs/'||(p_caller->>'run_id'),
 'request_sha256',private.lf_canonical_sha256_v1(p_result));
 pre:=public.lf_execution_transition_decide_v1(p_execution_id,step0,'PRODUCE',occurrence0,jsonb_build_object('evidence_payload',material),'{}');
 IF pre#>>'{occurrence_binding,phase}'='PREPARED' AND pre->>'decision' IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
 THEN decided:=public.lf_execution_transition_decide_v1(p_execution_id,step0,'PRODUCE',
  occurrence0||jsonb_build_object('event_id',pre#>>'{occurrence,event_id}'),jsonb_build_object('evidence_payload',material),'{}');
 ELSE decided:=pre; END IF;
 IF decided->>'decision'='WAIT' AND coalesce(decided#>>'{d06_ci,deadline}','')<>''
 THEN RETURN jsonb_build_object('outcome','WAIT','code','GOVERNANCE_APPROVAL_P5_D06_REFUSED','deadline',decided#>>'{d06_ci,deadline}',
 'action','Reconsult exact CI subject by the published D06 server reader.','transition_receipt_sha256',decided->>'receipt_sha256','effect_authority',false); END IF;
 IF decided->>'decision' NOT IN ('ALLOW','ALLOW_WITH_UNDETERMINED','ALLOW_NORMATIVE_NODE_UNDECLARED')
 OR decided#>>'{occurrence_binding,phase}' IS DISTINCT FROM 'REUSED'
 THEN RETURN private.lf_p5_fail_v1('GOVERNANCE_APPROVAL_P5_D06_REFUSED')||jsonb_build_object('transition_receipt_sha256',decided->>'receipt_sha256','decision',decided->>'decision'); END IF;
 SELECT * INTO t FROM private.lf_execution_transition_receipts_v1 WHERE execution_id=p_execution_id AND step_id=step0
 AND receipt_sha256=decided->>'receipt_sha256' AND receipt_sha256=private.lf_sha256_jsonb_v1(decision_material);
 IF t.seq IS NULL THEN RETURN private.lf_p5_fail_v1('AUDIT_P5_READBACK_REQUIRED'); END IF;
 -- Recheck time after validation. Only the statically linked leased registrar can record.
 IF e.lease_expires_at<=clock_timestamp() THEN RETURN private.lf_p5_fail_v1('FRESHNESS_INVALIDATION_P5_FENCE_STALE'); END IF;
 ref0:=(occurrence0->>'authority_receipt_ref')||'#'||digest0;
 BEGIN
  r:=public.lf_creator_record_step_leased_v1(p_execution_id,step0,ref0,material,p_execution_id,e.lease_owner,e.lease_fence);
  IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' THEN RETURN private.lf_p5_fail_v1('TESTING_OBLIGATIONS_P5_RECORDER_REFUSED')
   ||jsonb_build_object('recorder_code',r->>'code','transition_receipt_sha256',t.receipt_sha256); END IF;
  SELECT * INTO s FROM public.lf_operation_execution_steps WHERE execution_id=p_execution_id AND step_id=step0;
  IF s.evidence_ref IS DISTINCT FROM ref0 OR private.lf_step_is_clean_v1(e.operation_code,step0,s.status) IS NOT TRUE
   THEN RAISE EXCEPTION USING ERRCODE='P5004',MESSAGE='P5 recorder readback required'; END IF;
  receipt:=jsonb_build_object('outcome','CONSUMED','execution_id',p_execution_id,'step_id',step0,'dispatch_id',d.dispatch_id,
   'lease_fence',e.lease_fence,'packet_sha256',p.pin_sha256,'material_sha256',digest0,'evidence_ref',s.evidence_ref,
   'recorder_row_sha256',private.lf_sha256_jsonb_v1(to_jsonb(s)),'transition_receipt_sha256',t.receipt_sha256,
   'next_cursor',private.lf_execution_cursor_v1(p_execution_id)->>'next_step','effect_authority',false);
  UPDATE private.lf_harness_dispatch_v1 SET status='DONE',closed_at=clock_timestamp() WHERE dispatch_id=d.dispatch_id;
  PERFORM public.fn_lf_operation_release_lease_v1(p_execution_id,e.lease_owner,e.lease_fence,p_execution_id);
  INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
  VALUES(p_execution_id,'ARTIFACT','p5b:consumed:'||id0,private.lf_canonical_sha256_v1(receipt),receipt,p.stage);
  old:=private.lf_execution_pin_current_v1(p_execution_id,'ARTIFACT','p5b:consumed:'||id0);
  IF old.pin_sha256 IS DISTINCT FROM private.lf_canonical_sha256_v1(receipt) OR old.pin_payload IS DISTINCT FROM receipt
   THEN RAISE EXCEPTION USING ERRCODE='P5004',MESSAGE='P5 consumption readback required'; END IF;
 EXCEPTION WHEN SQLSTATE 'P5004' THEN RETURN private.lf_p5_fail_v1('AUDIT_P5_READBACK_REQUIRED'); END;
 -- Scheduled tick obtains the updated cursor; no new execution and no approval transfer.
 RETURN old.pin_payload||jsonb_build_object('receipt_sha256',old.pin_sha256,'replay',false);
END $function$;
DROP TRIGGER IF EXISTS trg_00_guard_lf_typed_evidence_schema_registry_v3 ON private.lf_typed_evidence_schema_registry_v3;
CREATE TRIGGER trg_00_guard_lf_typed_evidence_schema_registry_v3 BEFORE INSERT OR DELETE OR UPDATE ON private.lf_typed_evidence_schema_registry_v3 FOR EACH ROW EXECUTE FUNCTION private.fn_guard_governed_relation_v3('APPEND_ONLY');
CREATE TABLE IF NOT EXISTS private.lf_harness_event_map_v1(harness_event text PRIMARY KEY,event_code text NOT NULL);
INSERT INTO private.lf_harness_event_map_v1(harness_event,event_code) VALUES('PRODUCE','STEP_EVIDENCE');
INSERT INTO private.lf_event_type_contracts_v2(event_type,contract_version,contract_sha256,allowed_evidence_schemas,active)
 VALUES('STEP_EVIDENCE',1,'8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde',ARRAY['operational-event/v2'],true);

-- The common recorder requires the Creator revision and its exact pinned judges.
CREATE TABLE IF NOT EXISTS public.lf_creator_revision_history_v1(
 revision_sha256 text PRIMARY KEY,revision_payload jsonb,structure_sha256 text,captured_at timestamptz);
CREATE TABLE IF NOT EXISTS public.lf_creator_execution_revision_pin_v1(
 execution_id text PRIMARY KEY,revision_sha256 text,identity_sha256 text,pin_source text,pinned_at timestamptz,evaluator_pins jsonb);
CREATE OR REPLACE FUNCTION public.lf_creator_current_revision_material_v1()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
WITH r AS (SELECT * FROM public.lf_operation_registry WHERE operation_code='CREACION_PERFIL_LF'),
 p AS (SELECT jsonb_build_object('registry',to_jsonb(r)-ARRAY['status','lifecycle_state_code','version','notes','created_at','updated_at','created_by_execution_id','updated_by_execution_id'],'contracts',coalesce((SELECT jsonb_agg(to_jsonb(c)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY c.contract_code) FROM public.lf_operation_contracts c WHERE c.operation_code='CREACION_PERFIL_LF' AND c.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY coalesce(s.execution_order,s.step_order),s.step_id) FROM public.lf_operation_step_contracts s WHERE s.operation_code='CREACION_PERFIL_LF' AND s.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'judges',coalesce((SELECT jsonb_agg(to_jsonb(j)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY j.judge_code) FROM public.lf_operation_judges j WHERE j.operation_code='CREACION_PERFIL_LF' AND j.status IN ('ACTIVE_ENFORCEMENT','ACTIVE','ACTIVO')),'[]'::jsonb),'router',coalesce((SELECT jsonb_agg(to_jsonb(a)-ARRAY['created_at','updated_at'] ORDER BY a.asset_type,a.action_code) FROM public.lf_router_action_registry a WHERE a.operation_code='CREACION_PERFIL_LF' AND a.status='ACTIVE'),'[]'::jsonb)) AS payload FROM r),
 shape AS (
 SELECT payload, jsonb_build_object(
 'nonjudge_revision',payload-'judges',
 'operational_steps',coalesce((SELECT jsonb_agg(to_jsonb(s)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY s.step_order,s.step_id) FROM public.lf_operation_steps s WHERE s.operation_code='CREACION_PERFIL_LF' AND s.active),'[]'::jsonb),
 'bindings',coalesce((SELECT jsonb_agg(to_jsonb(b)-ARRAY['created_at','updated_at','created_by_execution_id','updated_by_execution_id'] ORDER BY b.step_order,b.step_id,b.judge_code) FROM public.lf_operation_step_judge_bindings b WHERE b.operation_code='CREACION_PERFIL_LF' AND b.status='ACTIVE_ENFORCEMENT'),'[]'::jsonb)
 ) AS structure FROM p
 )
SELECT jsonb_build_object('revision_payload',payload,'revision_sha256',encode(extensions.digest(convert_to(payload::text,'UTF8'),'sha256'),'hex'),
 'structure_sha256',encode(extensions.digest(convert_to(structure::text,'UTF8'),'sha256'),'hex')) FROM shape;
$function$;
CREATE OR REPLACE FUNCTION public.lf_creator_execution_identity_v1(e public.lf_operation_execution)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
SELECT encode(extensions.digest(convert_to(jsonb_build_object(
'execution_id',e.execution_id,'operation_code',e.operation_code,'target_type',e.target_type,'target_code',e.target_code,
'target_repo',e.target_repo,'target_path',e.target_path,'request_sha256',e.request_sha256,'created_by_execution_id',e.created_by_execution_id
)::text,'UTF8'),'sha256'),'hex');
$function$;
CREATE OR REPLACE FUNCTION public.lf_creator_pinned_context_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'extensions'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; k public.lf_creator_execution_revision_pin_v1%ROWTYPE; h public.lf_creator_revision_history_v1%ROWTYPE; m jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND OR e.operation_code IS DISTINCT FROM 'CREACION_PERFIL_LF' OR e.target_type IS DISTINCT FROM 'PERFIL' OR NOT (
 e.status='IN_PROGRESS' OR (e.status='CONTROLLED_READ_ONLY_PASS' AND EXISTS(
 SELECT 1 FROM public.lf_operation_execution_steps es WHERE es.execution_id=e.execution_id AND es.step_id='close' AND es.status='STEP_CLEAN_PASS'))
 ) THEN RETURN NULL; END IF;
 -- The original recorders restrict CONTROLLED_READ_ONLY_PASS to report_output only.
 -- Legacy unpinned records fail closed; no fabricated historical revision.
 SELECT * INTO k FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id=p_execution_id;
 IF NOT FOUND OR k.identity_sha256 IS DISTINCT FROM public.lf_creator_execution_identity_v1(e) THEN RETURN NULL; END IF;
 IF e.manifest ? 'creator_continuity_binding' AND e.manifest#>>'{creator_continuity_binding,operation_revision_sha256}' IS DISTINCT FROM k.revision_sha256 THEN RETURN NULL; END IF;
 SELECT * INTO h FROM public.lf_creator_revision_history_v1 WHERE revision_sha256=k.revision_sha256;
 IF NOT FOUND OR h.revision_sha256 IS DISTINCT FROM encode(extensions.digest(convert_to(h.revision_payload::text,'UTF8'),'sha256'),'hex') THEN RETURN NULL; END IF;
 m:=public.lf_creator_current_revision_material_v1();
 IF (h.structure_sha256 IS DISTINCT FROM m->>'structure_sha256' AND NOT (h.structure_sha256='e241d16a8e48597b5105d80f257822162a5ab165ebf48fb554645029e2065ca1' AND m->>'structure_sha256'='a725d06f19ca43880391075726450dfdc3ce1236cd9385a5afdeb24cb30a863b')) OR public.lf_qualification_current_v1('OPERATION','CREACION_PERFIL_LF',h.revision_sha256) IS NOT TRUE THEN RETURN NULL; END IF;
 IF private.lf_component_base_revoked_v1('EVALUATOR',e.operation_code,h.revision_payload->'judges',coalesce(k.evaluator_pins,'{}'::jsonb)) IS NOT NULL THEN RETURN NULL; END IF;
 IF k.evaluator_pins IS NOT NULL AND k.evaluator_pins <> '{}'::jsonb THEN
  m := private.lf_component_resolve_pins_v1('EVALUATOR',h.revision_payload->'judges',k.evaluator_pins);
  IF m IS NULL THEN RETURN NULL; END IF;
  RETURN jsonb_build_object('revision_sha256',h.revision_sha256,'revision_payload',h.revision_payload,
                            'effective_judges',m,'evaluator_pins',k.evaluator_pins);
 END IF;
 RETURN jsonb_build_object('revision_sha256',h.revision_sha256,'revision_payload',h.revision_payload);
END $function$;
CREATE OR REPLACE FUNCTION public.lf_creator_pinned_revision_read_v1(p_execution_id text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
SELECT public.lf_creator_pinned_context_v1(p_execution_id)->>'revision_sha256';
$function$;
CREATE OR REPLACE FUNCTION public.lf_creator_pinned_judges_v1(p_execution_id text)
 RETURNS SETOF public.lf_operation_judges
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  WITH pinned AS MATERIALIZED (SELECT public.lf_creator_pinned_context_v1(p_execution_id) AS context)
  SELECT jsonb_populate_record(NULL::public.lf_operation_judges, judges.value)
    FROM pinned, jsonb_array_elements(coalesce(context->'effective_judges', context#>'{revision_payload,judges}', '[]'::jsonb)) judges(value);
$function$;
CREATE OR REPLACE FUNCTION public.lf_creator_pinned_revision_read_v1(p_execution_id text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public'
AS $function$
SELECT public.lf_creator_pinned_context_v1(p_execution_id)->>'revision_sha256';
$function$;
-- Only the clone simulates the qualification authority. The Train runs the actual suite.
ALTER TABLE public.lf_qualification_receipts ADD COLUMN IF NOT EXISTS suite_run_ids uuid[],
 ADD COLUMN IF NOT EXISTS suite_set_fingerprint text, ADD COLUMN IF NOT EXISTS created_by_execution_id text;
CREATE TABLE IF NOT EXISTS public.lf_test_suite_runs(suite_run_id uuid,execution_id text,suite_code text,status text,tests_total int,
      tests_passed int,tests_failed int,tests_blocked int,tests_review_required int,metadata jsonb);
    CREATE TABLE IF NOT EXISTS public.lf_test_runs(suite_run_id uuid,status text);
CREATE OR REPLACE FUNCTION public.lf_qualification_current_v1(p_subject_type text,p_subject_code text,p_revision_sha256 text)
RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT (p_subject_type='AGENT' AND p_subject_code IN ('p5b-fixture','LF-P5C-CODEX-CREATOR-READ-V1'))
 OR EXISTS (SELECT FROM public.lf_qualification_receipts q WHERE q.subject_type=p_subject_type AND q.subject_code=p_subject_code AND q.revision_sha256=p_revision_sha256 AND q.lifecycle_state_code='QUAL_QUALIFIED' AND q.invalidated_at IS NULL)
$$;

CREATE OR REPLACE FUNCTION public.lf_required_test_suite_fingerprint_v1(text,text) RETURNS text LANGUAGE sql STABLE AS $$ SELECT 'ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9'::text $$;
CREATE OR REPLACE FUNCTION public.lf_test_suite_revision_sha256_v1(text) RETURNS text LANGUAGE sql STABLE AS $$ SELECT '6afe78d11d4467917f463076620adf96ebefbb7e9d42ba8953de4203d82881cc'::text $$;
CREATE OR REPLACE FUNCTION public.lf_operation_revision_sha256_v1(p_operation_code text) RETURNS text LANGUAGE sql STABLE AS $$
 SELECT CASE WHEN p_operation_code='CREACION_PERFIL_LF' THEN public.lf_creator_current_revision_material_v1()->>'revision_sha256' ELSE repeat('a',64) END
$$;
CREATE FUNCTION public.lf_operation_requalification_bootstrap_v1(text,text,text,text,text,text,text)
    RETURNS jsonb LANGUAGE plpgsql AS $fixture$
    DECLARE revision text := public.lf_operation_revision_sha256_v1($2);
      fp text := public.lf_required_test_suite_fingerprint_v1('OPERATION',$2);
      sid uuid := gen_random_uuid(); qid uuid := gen_random_uuid();
    BEGIN
      IF $2<>'CREACION_PERFIL_LF' OR $3<>'PROFILE_CREATE' OR $4 !~ '^[a-f0-9]{64}$' OR $1<>$5 OR $1<>$6 OR $7 !~ '^[a-f0-9]{40}$'
         OR public.lf_qualification_current_v1('OPERATION',$2,revision)
         OR current_setting('lf_test.fail_qualification',true)='yes' THEN
        RAISE EXCEPTION 'FIXTURE_BOOTSTRAP_REJECTED';
      END IF;
      INSERT INTO public.lf_qualification_receipts(qualification_id,suite_run_ids,qualification_authority,classification_fingerprint,qualified_at,subject_type,subject_code,revision_sha256,suite_set_fingerprint,lifecycle_state_code,created_by_execution_id,invalidated_at) VALUES(qid,ARRAY[sid],'FIXTURE',fp,now(),'OPERATION',$2,revision,fp,'QUAL_QUALIFIED',$1,NULL);
      INSERT INTO public.lf_test_suite_runs VALUES(sid,$1,'TS-PROFILE-OP-CREATE-V1','PASSED',13,13,0,0,0,
        jsonb_build_object('suite_revision_sha256',public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1')));
      INSERT INTO public.lf_test_runs SELECT sid,'PASS' FROM generate_series(1,13);
      RETURN jsonb_build_object('execution_id',$1,'revision_sha256',revision,'suite_set_fingerprint',fp,
        'bootstrap_execution_status','COMPLETED','qualification_current',true,'qualification',jsonb_build_object('qualification_id',qid),
        'runtime_activation',false,'production_activation',false,'promotion_authorized',false,'router_activation_authorized',false);
    END $fixture$;
INSERT INTO public.lf_qualification_receipts(qualification_id,subject_type,subject_code,qualification_authority,revision_sha256,classification_fingerprint,lifecycle_state_code,invalidated_at,qualified_at)
 SELECT gen_random_uuid(),'OPERATION','CREACION_PERFIL_LF','FIXTURE',public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9','QUAL_QUALIFIED',NULL,now();


CREATE OR REPLACE FUNCTION public.lf_profile_creation_begin_v1(p_execution_id text, p_target_code text, p_target_repo text, p_package_root text, p_request_sha256 text, p_idempotency_key text, p_actor_execution_id text, p_manifest jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
declare
  r jsonb;
  x public.lf_operation_execution%rowtype;
  actor public.lf_operation_execution%rowtype;
  st public.lf_operation_steps%rowtype;
  b public.lf_operation_step_judge_bindings%rowtype;
  oc public.lf_operation_contracts%rowtype;
  existing public.lf_operation_execution_steps%rowtype;
  route_count int;
  primary_count int;
  supplement_count int;
  ep jsonb;
begin
  if btrim(coalesce(p_execution_id,''))='' or btrim(coalesce(p_target_code,''))=''
     or btrim(coalesce(p_target_repo,''))='' or btrim(coalesce(p_package_root,''))=''
     or coalesce(p_request_sha256,'') !~ '^[0-9a-f]{64}$'
     or btrim(coalesce(p_idempotency_key,''))='' or btrim(coalesce(p_actor_execution_id,''))=''
     or p_manifest is null or jsonb_typeof(p_manifest)<>'object' then raise exception 'LF_PROFILE_CREATION_BEGIN_INPUT_INVALID'; end if;
  if p_target_code !~ '^PERFIL-[A-Z0-9-]+-LF$' then raise exception 'LF_PROFILE_CREATION_TARGET_CODE_INVALID:%',p_target_code; end if;
  if p_target_repo <> 'cristhianlujan/claude-persona-lf-patch' then raise exception 'LF_PROFILE_CREATION_REPO_INVALID'; end if;
  if p_package_root !~ '^profiles/[a-z0-9][a-z0-9_/-]*$' or position('..' in p_package_root)>0 then raise exception 'LF_PROFILE_CREATION_PACKAGE_ROOT_INVALID'; end if;

  select * into actor from public.lf_operation_execution where execution_id=p_actor_execution_id;
  if not found or actor.status<>'IN_PROGRESS' then raise exception 'LF_PROFILE_CREATION_PARENT_EXECUTION_INVALID'; end if;

  select count(*) into route_count from public.lf_router_action_registry where asset_type='PERFIL' and action_code='PROFILE_CREATE' and operation_code='CREACION_PERFIL_LF' and status='ACTIVE' and write_allowed is true;
  if route_count<>1 then raise exception 'LF_PROFILE_CREATION_ROUTE_NOT_ACTIVE:%',route_count; end if;
  if not exists(select 1 from public.lf_operation_registry where operation_code='CREACION_PERFIL_LF' and applies_to_asset_type='PERFIL' and lifecycle_state_code='OP_OPERATIONAL') then raise exception 'LF_PROFILE_CREATION_OPERATION_NOT_OPERATIONAL'; end if;

  select count(*) into primary_count from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and contract_code='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';
  select count(*) into supplement_count from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and contract_code='CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1';
  if primary_count<>1 or supplement_count<>1 then raise exception 'LF_PROFILE_CREATION_CONTRACT_ROLES_INVALID:primary=% supplement=%',primary_count,supplement_count; end if;
  select * into oc from public.lf_operation_contracts where operation_code='CREACION_PERFIL_LF' and status='ACTIVE_ENFORCEMENT' and contract_code='CONTRACT-PROFILE-GENERAL-DEPTH-LF-v0.1';

  r:=public.fn_lf_operation_reserve_execution_v1(
    p_execution_id,'CREACION_PERFIL_LF','PERFIL',p_target_code,p_idempotency_key,p_request_sha256,p_actor_execution_id,p_target_repo,p_package_root,
    p_manifest || jsonb_build_object('contract_code',oc.contract_code,'contract_sha',oc.contract_sha,'supplemental_contract_code','CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1','parent_execution_id',p_actor_execution_id)
  );

  select * into x from public.lf_operation_execution where execution_id=r->>'execution_id' for update;
  if not found or x.operation_code<>'CREACION_PERFIL_LF' or x.target_type<>'PERFIL' or x.target_code is distinct from p_target_code or x.target_repo is distinct from p_target_repo or x.target_path is distinct from p_package_root or x.status<>'IN_PROGRESS' then raise exception 'LF_PROFILE_CREATION_EXECUTION_BINDING_MISMATCH'; end if;
  if public.lf_creator_pinned_revision_read_v1(x.execution_id) is null then raise exception 'CREATOR_EXECUTION_REVISION_INVALID'; end if;

  select * into st from public.lf_operation_steps where operation_code='CREACION_PERFIL_LF' and step_id='init_execution' and active=true;
  if not found then raise exception 'LF_PROFILE_CREATION_INIT_STEP_NOT_ACTIVE'; end if;
  select * into b from public.lf_operation_step_judge_bindings where operation_code='CREACION_PERFIL_LF' and step_id='init_execution' and step_order=st.step_order and status='ACTIVE_ENFORCEMENT';
  if not found then raise exception 'LF_PROFILE_CREATION_INIT_BINDING_NOT_ACTIVE'; end if;

  select * into existing from public.lf_operation_execution_steps where execution_id=x.execution_id and step_order=st.step_order;
  if found then
    if existing.step_id='init_execution' and existing.status=b.clean_result_value then return r || jsonb_build_object('init_step','ALREADY_RECORDED_IDEMPOTENT','next_step','router'); end if;
    raise exception 'LF_PROFILE_CREATION_INIT_STEP_CONFLICT';
  end if;

  ep:=jsonb_build_object(
    'execution_row_created',true,'execution_id',x.execution_id,'operation_code','CREACION_PERFIL_LF','target_type','PERFIL','status',x.status,
    'target_code',p_target_code,'target_repo',p_target_repo,'target_path',p_package_root,'parent_execution_id',p_actor_execution_id,
    'assertions_checked',jsonb_build_array('execution_row_created','operation_code_exact','target_type_perfil','status_in_progress'),
    'hard_fails_checked','[]'::jsonb,'blocking_findings','[]'::jsonb,'return_to_worker_reasons','[]'::jsonb,
    'step_result',b.clean_result_value,'blocking_codes','[]'::jsonb,'mini_judge_code',b.judge_code,'mini_judge_result',b.clean_result_value,'recorded_by_rpc','lf_profile_creation_begin_v1'
  );

  insert into public.lf_operation_execution_steps(execution_id,step_order,step_id,status,evidence_ref,evidence_payload,notes,created_by_execution_id)
  values(x.execution_id,st.step_order,'init_execution',b.clean_result_value,format('supabase://public/lf_operation_execution/%s',x.execution_id),ep,'Initialized transactionally by governed Profile Creation begin RPC.',p_actor_execution_id);

  select * into existing from public.lf_operation_execution_steps where execution_id=x.execution_id and step_order=st.step_order and step_id='init_execution';
  if not found or existing.status<>b.clean_result_value then raise exception 'LF_PROFILE_CREATION_BEGIN_READBACK_FAILED'; end if;

  return r || jsonb_build_object('init_step','RECORDED','contract_code',oc.contract_code,'contract_sha',oc.contract_sha,'supplemental_contract_code','CONTRACT-CREACION-PERFIL-LF-NO-CLOSE-IF-REQUIRED-STEP-NOT-CLEAN-PASS-v0.1','next_step','router');
end;
$function$;
-- Replay the production compatibility predicate for the candidate check in the clone.
CREATE OR REPLACE FUNCTION private.lf_component_compatibility_v1(p_type text, p_code text, p_revision text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
  WITH material AS (
    SELECT r.contract AS expected, private.lf_component_contract_v1(p_type, p_code) AS live
      FROM private.lf_component_revisions_v1 r
     WHERE r.component_type=p_type AND r.component_code=p_code AND r.revision_sha256=p_revision
  ), consumers AS (
    SELECT jsonb_array_elements(coalesce(expected->'consumers','[]')) AS item, true AS historical FROM material
    UNION ALL
    SELECT jsonb_array_elements(coalesce(live->'consumers','[]')), false FROM material
  ), affected AS (
    SELECT item->>'consumer_ref' AS consumer_ref
      FROM consumers CROSS JOIN material
     GROUP BY item->>'consumer_ref', expected - 'consumers', live - 'consumers'
    HAVING (expected - 'consumers') IS DISTINCT FROM (live - 'consumers')
        OR jsonb_agg(item ORDER BY item) FILTER (WHERE historical)
           IS DISTINCT FROM jsonb_agg(item ORDER BY item) FILTER (WHERE NOT historical)
  )
  SELECT jsonb_build_object('compatible', expected=live AND live IS NOT NULL,
    'component_type', p_type, 'component_code', p_code,
    'affected_consumers', coalesce((SELECT jsonb_agg(consumer_ref ORDER BY consumer_ref) FROM affected), '[]'::jsonb))
    FROM material;
$function$;
-- APPLY CREATOR READ MIGRATION
CREATE OR REPLACE FUNCTION private.lf_d07_recorded_step_latest_v1(p_execution_id text, p_step_id text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT CASE WHEN r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
  THEN jsonb_build_object('receipt_sha256',r.receipt_sha256,'order',r.decision_material->'d07_step_recovery') END
 FROM private.lf_execution_transition_receipts_v1 r WHERE r.execution_id=p_execution_id
 AND r.step_id=p_step_id AND r.decision_material ? 'd07_step_recovery'
 ORDER BY r.seq DESC LIMIT 1
$function$;
-- Only in this clone, qualify and activate the exact new descriptor.
-- The real migration only registers the candidate. Preserve the older revision.
INSERT INTO public.lf_qualification_receipts(qualification_id,subject_type,subject_code,qualification_authority,revision_sha256,classification_fingerprint,lifecycle_state_code,invalidated_at,qualified_at)
 SELECT gen_random_uuid(),component_type,component_code,'LF_COMPONENT_QUALIFICATION_V1',revision_sha256,
 contract_sha256,'FIXTURE',NULL,now() FROM private.lf_component_revisions_v1
 WHERE component_type='VALIDATOR' AND component_code='live_evidence_valid'
 AND implementation=private.lf_validator_descriptor_v1(component_code);
INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
 VALUES('fixture-p5c-live-evidence','P4_FIXTURE','CAPABILITY','live_evidence_valid','IN_PROGRESS');
INSERT INTO private.lf_component_activations_v1(component_type,component_code,consumer_scope,revision_sha256,qualification_id,promotion_execution_id)
 SELECT r.component_type,r.component_code,'MODULO.D06',r.revision_sha256,q.qualification_id,'fixture-p5c-live-evidence'
 FROM private.lf_component_revisions_v1 r JOIN public.lf_qualification_receipts q ON q.revision_sha256=r.revision_sha256
 AND q.subject_code=r.component_code AND q.subject_type=r.component_type
 WHERE r.component_type='VALIDATOR' AND r.component_code='live_evidence_valid'
 AND r.implementation=private.lf_validator_descriptor_v1(r.component_code);
-- Focused run in the receiver clone.
-- Creator uses the real leased producer. No synthetic dispatch or receipt.
-- These tables and the state readback are disposable. The leased registrar,
-- its durable gate and the Creator producer use the published definitions.
CREATE TABLE IF NOT EXISTS private.lf_harness_normalization_keys_v1(normalization_version integer,key_name text,reason text,created_at timestamp with time zone);
CREATE TABLE IF NOT EXISTS private.lf_harness_shadow_scope_v1(operation_code text,enabled boolean,classification_version integer,dependency_version integer,normalization_version integer,input_locators jsonb,mode text,updated_at timestamp with time zone,reuse_targets text[]);
CREATE TABLE IF NOT EXISTS private.lf_harness_step_refusals_v1(refusal_id bigint,execution_id text,step_id text,refused_at timestamp with time zone,lease_owner text,lease_fence bigint,refused_by text,code text,output_sha256 text,block_sha256 text,step_contract_sha256 text,result jsonb);
CREATE OR REPLACE FUNCTION public.lf_harness_execution_state_v1(p_execution_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
BEGIN RETURN '{}'::jsonb; END
$function$;
CREATE OR REPLACE FUNCTION public.lf_creator_record_step_leased_v1(p_execution_id text, p_step_id text, p_evidence_ref text, p_evidence_payload jsonb, p_actor_execution_id text, p_lease_owner text, p_lease_fence bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE a jsonb; r jsonb;
BEGIN
 a := private.lf_harness_durable_admit_v1(p_execution_id, p_step_id, p_evidence_payload, p_lease_owner, p_lease_fence);
 IF (a->>'admitted')::boolean IS NOT TRUE THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code',a->>'code','step_id',p_step_id,'execution_id',p_execution_id,'write_executed',false,
   'harness_durable',a,'execution_state',public.lf_harness_execution_state_v1(p_execution_id));
 END IF;
 PERFORM set_config('lf.harness_lease', p_lease_owner || '#' || p_lease_fence, true);
 r := public.lf_record_creacion_perfil_step_v1(p_execution_id, p_step_id, p_evidence_ref, p_evidence_payload, p_actor_execution_id);
 PERFORM set_config('lf.harness_lease', '', true);
 IF r->>'outcome' IS DISTINCT FROM 'STEP_RECORDED' OR r->>'status' IS DISTINCT FROM 'STEP_CLEAN_PASS' THEN
  PERFORM private.lf_harness_durable_refusal_v1(p_execution_id, p_step_id, p_lease_owner, p_lease_fence, a, r);
 END IF;
 RETURN r || jsonb_build_object('harness_durable', jsonb_build_object('output_sha256',a->>'output_sha256','lease_owner',p_lease_owner,'lease_fence',p_lease_fence),
  'execution_state', public.lf_harness_execution_state_v1(p_execution_id));
END $function$;
CREATE OR REPLACE FUNCTION private.lf_harness_durable_admit_v1(p_execution_id text, p_step_id text, p_evidence jsonb, p_lease_owner text, p_lease_fence bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE ex public.lf_operation_execution%ROWTYPE; v_norm integer; v_art text; v_eval text; v_out text; v_eff jsonb; v_contract text;
 v_rep private.lf_harness_step_refusals_v1%ROWTYPE; v_typed jsonb; v_judge_keys text[];
BEGIN
 SELECT * INTO ex FROM public.lf_operation_execution WHERE execution_id = p_execution_id FOR UPDATE;
 IF ex.execution_id IS NULL THEN RETURN jsonb_build_object('admitted',false,'code','LF_HARNESS_EXECUTION_NOT_FOUND'); END IF;
 IF ex.operation_code <> 'CREACION_PERFIL_LF' THEN RETURN jsonb_build_object('admitted',false,'code','LF_HARNESS_OPERATION_NOT_IN_SCOPE'); END IF;
 IF ex.lease_owner IS DISTINCT FROM p_lease_owner OR ex.lease_fence IS DISTINCT FROM p_lease_fence
  OR ex.lease_expires_at IS NULL OR ex.lease_expires_at <= clock_timestamp() THEN
  RETURN jsonb_build_object('admitted',false,'code','LF_HARNESS_STALE_OR_MISSING_LEASE','lease_owner',ex.lease_owner,'lease_fence',ex.lease_fence); END IF;
 SELECT normalization_version INTO v_norm FROM private.lf_harness_shadow_scope_v1 WHERE operation_code = ex.operation_code;
 v_norm := coalesce(v_norm, 3);
 SELECT array_agg(k.key_name) INTO v_judge_keys FROM private.lf_harness_normalization_keys_v1 k WHERE k.normalization_version = v_norm AND k.reason = 'JUDGE_ENVELOPE';
 v_art := private.lf_canonical_sha256_v1(private.lf_harness_artifact_v1(coalesce(p_evidence,'{}'::jsonb), p_execution_id, v_norm));
 v_eval := private.lf_canonical_sha256_v1(coalesce((SELECT jsonb_object_agg(e.key, e.value) FROM jsonb_each(coalesce(p_evidence,'{}'::jsonb)) e
   WHERE e.key = ANY (coalesce(v_judge_keys, ARRAY[]::text[]))), '{}'::jsonb));
 v_out := private.lf_canonical_sha256_v1(jsonb_build_object('artifact', v_art, 'evaluation', v_eval));
 v_eff := private.lf_harness_effective_step_contract_v1(ex, p_step_id);
 v_contract := private.lf_canonical_sha256_v1(v_eff - 'source');
 v_typed := private.lf_harness_typed_check_v1(v_eff->'contract', p_evidence);
 IF jsonb_array_length(v_typed) > 0 THEN
  INSERT INTO private.lf_harness_step_refusals_v1 (execution_id, step_id, lease_owner, lease_fence, refused_by, code, output_sha256, block_sha256, step_contract_sha256, result)
  VALUES (p_execution_id, p_step_id, p_lease_owner, p_lease_fence, 'HARNESS_TYPED', 'HARNESS_TYPED_EVIDENCE_INVALID', v_out, NULL, v_contract,
   jsonb_build_object('errors', v_typed, 'contract_source', v_eff->'source'));
  RETURN jsonb_build_object('admitted',false,'code','HARNESS_TYPED_EVIDENCE_INVALID','step_id',p_step_id,'contract_source',v_eff->'source',
   'typed_check', jsonb_build_object('schema_version','LF_HARNESS_TYPED_EVIDENCE_CHECK_V1','valid',false,'errors',v_typed));
 END IF;
 SELECT r.* INTO v_rep FROM private.lf_harness_step_refusals_v1 r
  WHERE r.execution_id = p_execution_id AND r.step_id = p_step_id AND r.refused_by = 'RECORDER'
    AND r.output_sha256 = v_out AND r.step_contract_sha256 = v_contract
    AND NOT EXISTS (SELECT 1 FROM public.lf_operation_execution_steps s WHERE s.execution_id = p_execution_id AND s.step_id = p_step_id
                    AND s.status = 'STEP_CLEAN_PASS' AND s.observed_at > r.refused_at)
  ORDER BY r.refusal_id DESC LIMIT 1;
 IF v_rep.refusal_id IS NOT NULL THEN
  INSERT INTO private.lf_harness_step_refusals_v1 (execution_id, step_id, lease_owner, lease_fence, refused_by, code, output_sha256, block_sha256, step_contract_sha256, result)
  VALUES (p_execution_id, p_step_id, p_lease_owner, p_lease_fence, 'HARNESS_NO_PROGRESS', 'LF_HARNESS_NO_PROGRESS_REPEATED_SUBMISSION', v_out, v_rep.block_sha256, v_contract,
   jsonb_build_object('previous_refusal_id', v_rep.refusal_id, 'previous_code', v_rep.code, 'artifact_sha256', v_art, 'evaluation_sha256', v_eval));
  RETURN jsonb_build_object('admitted',false,'code','LF_HARNESS_NO_PROGRESS_REPEATED_SUBMISSION','step_id',p_step_id,'output_sha256',v_out,
   'artifact_sha256',v_art,'evaluation_sha256',v_eval,'step_contract_sha256',v_contract,'contract_source',v_eff->'source',
   'previous_refusal', jsonb_build_object('refusal_id',v_rep.refusal_id,'code',v_rep.code,'result',v_rep.result),
   'resolution','A materially different output, a corrected judge evaluation, or a change in the step contract or judge.');
 END IF;
 RETURN jsonb_build_object('admitted',true,'output_sha256',v_out,'artifact_sha256',v_art,'evaluation_sha256',v_eval,
  'step_contract_sha256',v_contract,'contract_source',v_eff->'source');
END $function$;
CREATE OR REPLACE FUNCTION private.lf_harness_durable_refusal_v1(p_execution_id text, p_step_id text, p_lease_owner text, p_lease_fence bigint, p_admit jsonb, p_result jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
 INSERT INTO private.lf_harness_step_refusals_v1 (execution_id, step_id, lease_owner, lease_fence, refused_by, code, output_sha256, block_sha256, step_contract_sha256, result)
 VALUES (p_execution_id, p_step_id, p_lease_owner, p_lease_fence, 'RECORDER', coalesce(p_result->>'code', p_result->>'status', p_result->>'outcome'),
  p_admit->>'output_sha256',
  private.lf_canonical_sha256_v1(jsonb_strip_nulls(jsonb_build_object('outcome',p_result->'outcome','status',p_result->'status','code',p_result->'code',
   'blocking_codes',p_result->'blocking_codes','return_to_worker_reasons',p_result->'return_to_worker_reasons',
   'missing_pass_items',p_result->'missing_pass_items','triggered_fail_items',p_result->'triggered_fail_items','missing',p_result->'missing'))),
  p_admit->>'step_contract_sha256', p_result) $function$;
CREATE OR REPLACE FUNCTION private.lf_harness_effective_step_contract_v1(p_exec lf_operation_execution, p_step_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'public', 'private'
AS $function$
DECLARE v_ctx jsonb; v_contract jsonb; v_judge jsonb; v_binding jsonb; v_source text := 'LIVE_CONTRACT';
BEGIN
 BEGIN v_ctx := public.lf_creator_pinned_context_v1(p_exec.execution_id); EXCEPTION WHEN OTHERS THEN v_ctx := NULL; END;
 IF v_ctx IS NOT NULL THEN
  SELECT st INTO v_contract FROM jsonb_array_elements(v_ctx #> '{revision_payload,steps}') st WHERE st->>'step_id' = p_step_id LIMIT 1;
  IF v_contract IS NOT NULL THEN
   SELECT jd INTO v_judge FROM jsonb_array_elements(coalesce(v_ctx->'effective_judges', v_ctx #> '{revision_payload,judges}')) jd
    WHERE jd->>'judge_code' = v_contract->>'mini_judge_code' LIMIT 1;
   v_source := 'PINNED_REVISION';
  END IF;
 END IF;
 IF v_contract IS NULL THEN
  SELECT to_jsonb(c) INTO v_contract FROM public.lf_operation_step_contracts c
   WHERE c.operation_code = p_exec.operation_code AND c.step_id = p_step_id AND c.status = 'ACTIVE';
  SELECT to_jsonb(j) INTO v_judge FROM public.lf_operation_judges j
   WHERE j.operation_code = p_exec.operation_code AND j.judge_code = v_contract->>'mini_judge_code';
 END IF;
 SELECT to_jsonb(b) - 'created_at' - 'updated_at' INTO v_binding FROM public.lf_operation_step_judge_bindings b
  WHERE b.operation_code = p_exec.operation_code AND b.step_id = p_step_id AND b.status = 'ACTIVE_ENFORCEMENT';
 RETURN jsonb_build_object('source', v_source,
  'contract', v_contract - 'created_at' - 'updated_at' - 'created_by_execution_id' - 'updated_by_execution_id',
  'judge', jsonb_build_object('judge_code', v_judge->'judge_code', 'pass_if', v_judge->'pass_if', 'fail_if', v_judge->'fail_if'),
  'binding', v_binding);
END $function$;
CREATE OR REPLACE FUNCTION private.lf_harness_typed_check_v1(p_contract jsonb, p_evidence jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e jsonb := '[]'::jsonb; k text; v jsonb; t text; i integer; x jsonb;
BEGIN
 IF jsonb_typeof(p_evidence) IS DISTINCT FROM 'object' THEN
  RETURN jsonb_build_array(jsonb_build_object('code','EVIDENCE_NOT_OBJECT','path','$','expected','object','observed',coalesce(jsonb_typeof(p_evidence),'absent'))); END IF;
 k := CASE WHEN jsonb_typeof(p_contract #> '{pass_condition,must_have_evidence}') = 'string' THEN p_contract #>> '{pass_condition,must_have_evidence}' END;
 IF k IS NOT NULL AND p_evidence ? k AND jsonb_typeof(p_evidence->k) <> 'null' THEN
  v := p_evidence->k; t := jsonb_typeof(v);
  IF t NOT IN ('object','array') THEN
   e := e || jsonb_build_object('code','PRIMARY_EVIDENCE_NOT_STRUCTURED','path','$.'||k,'expected','object|array','observed',t);
  ELSIF (t = 'object' AND v = '{}'::jsonb) OR (t = 'array' AND jsonb_array_length(v) = 0) THEN
   e := e || jsonb_build_object('code','PRIMARY_EVIDENCE_EMPTY','path','$.'||k,'expected','non-empty','observed',t); END IF;
 END IF;
 IF p_evidence ? 'step_result' AND jsonb_typeof(p_evidence->'step_result') <> 'string' THEN
  e := e || jsonb_build_object('code','ENVELOPE_TYPE','path','$.step_result','expected','string','observed',jsonb_typeof(p_evidence->'step_result')); END IF;
 IF p_evidence ? 'blocking_codes' THEN
  IF jsonb_typeof(p_evidence->'blocking_codes') <> 'array' THEN
   e := e || jsonb_build_object('code','ENVELOPE_TYPE','path','$.blocking_codes','expected','array<string>','observed',jsonb_typeof(p_evidence->'blocking_codes'));
  ELSE
   FOR x, i IN SELECT a.value, a.ordinality - 1 FROM jsonb_array_elements(p_evidence->'blocking_codes') WITH ORDINALITY a LOOP
    IF jsonb_typeof(x) <> 'string' THEN e := e || jsonb_build_object('code','ENVELOPE_TYPE','path','$.blocking_codes['||i||']','expected','string','observed',jsonb_typeof(x)); END IF;
   END LOOP;
  END IF;
 END IF;
 IF p_evidence ? 'consumed_refs' THEN
  IF jsonb_typeof(p_evidence->'consumed_refs') <> 'array' THEN
   e := e || jsonb_build_object('code','CONSUMED_REFS_TYPE','path','$.consumed_refs','expected','array','observed',jsonb_typeof(p_evidence->'consumed_refs'));
  ELSE
   FOR x, i IN SELECT a.value, a.ordinality - 1 FROM jsonb_array_elements(p_evidence->'consumed_refs') WITH ORDINALITY a LOOP
    IF NOT ((jsonb_typeof(x) = 'string' AND x #>> '{}' <> '') OR (jsonb_typeof(x) = 'object' AND jsonb_typeof(x->'step_id') = 'string' AND x->>'step_id' <> '')) THEN
     e := e || jsonb_build_object('code','CONSUMED_REFS_TYPE','path','$.consumed_refs['||i||']','expected','step_id string|{step_id}','observed',jsonb_typeof(x)); END IF;
   END LOOP;
  END IF;
 END IF;
 IF p_evidence ? 'harness_telemetry' THEN
  IF jsonb_typeof(p_evidence->'harness_telemetry') <> 'object' THEN
   e := e || jsonb_build_object('code','TELEMETRY_TYPE','path','$.harness_telemetry','expected','object','observed',jsonb_typeof(p_evidence->'harness_telemetry'));
  ELSE
   FOR k IN SELECT unnest(ARRAY['worker','judge']) LOOP
    v := p_evidence #> ARRAY['harness_telemetry',k];
    CONTINUE WHEN v IS NULL;
    IF jsonb_typeof(v) <> 'object' THEN e := e || jsonb_build_object('code','TELEMETRY_TYPE','path','$.harness_telemetry.'||k,'expected','object','observed',jsonb_typeof(v)); CONTINUE; END IF;
    FOR t IN SELECT unnest(ARRAY['tokens_in','tokens_out','model_calls','ms']) LOOP
     IF v ? t AND NOT (jsonb_typeof(v->t) = 'number' AND (v->>t)::numeric >= 0) THEN
      e := e || jsonb_build_object('code','TELEMETRY_TYPE','path','$.harness_telemetry.'||k||'.'||t,'expected','number>=0','observed',jsonb_typeof(v->t)); END IF;
    END LOOP;
   END LOOP;
  END IF;
 END IF;
 RETURN e;
END $function$;
CREATE OR REPLACE FUNCTION private.lf_harness_artifact_v1(p_evidence jsonb, p_execution_id text, p_normalization_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_drop text[]; v_art jsonb;
BEGIN
 SELECT array_agg(k.key_name) INTO v_drop FROM private.lf_harness_normalization_keys_v1 k
  WHERE k.normalization_version = p_normalization_version;
 v_art := p_evidence - coalesce(v_drop, ARRAY[]::text[]);
 IF p_normalization_version >= 3 AND p_execution_id IS NOT NULL AND p_execution_id <> '' THEN
  -- Exact id only: not part of a longer identifier (EXEC-...-005 never matches inside EXEC-...-0051), and only
  -- where a JSON string or a path segment ends.
  v_art := regexp_replace(v_art::text,
   '(^|[^A-Za-z0-9_-])' || regexp_replace(p_execution_id, '([^A-Za-z0-9])', '\\\1', 'g') || '(?=["/])',
   '\1{{LF_HARNESS_SELF_EXECUTION_ID}}', 'g')::jsonb;
 END IF;
 RETURN v_art;
END $function$;
CREATE OR REPLACE FUNCTION public.lf_harness_continuity_sweep_v1(p_limit integer DEFAULT 500)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e record; cur jsonb; dec jsonb; blk_step text; blk_code text; cls text; items jsonb := '[]'::jsonb; counts jsonb := '{}'::jsonb;
BEGIN
 FOR e IN SELECT * FROM public.lf_operation_execution WHERE status='IN_PROGRESS'
   AND NOT EXISTS (SELECT 1 FROM private.lf_harness_execution_deprecation_v1 dx WHERE dx.execution_id=lf_operation_execution.execution_id)
   AND NOT EXISTS (SELECT 1 FROM private.lf_harness_execution_escalation_v1 ex WHERE ex.execution_id=lf_operation_execution.execution_id AND ex.resolved_at IS NULL)
   ORDER BY started_at LIMIT greatest(1,least(coalesce(p_limit,500),2000)) LOOP
  IF e.lease_owner IS NOT NULL AND e.lease_expires_at>clock_timestamp() THEN cls:='LEASE_LIVE'; cur:=NULL; dec:=NULL; blk_code:=NULL;
  ELSE
   cur := private.lf_execution_cursor_v1(e.execution_id);
   dec := public.lf_execution_continuation_decide_v1(e.execution_id);
   blk_step := NULL; blk_code := NULL;
   SELECT x.step_id,coalesce(x.evidence_payload->>'blocking_code',x.evidence_payload->>'code',x.status) INTO blk_step,blk_code
   FROM public.lf_operation_execution_steps x WHERE x.execution_id=e.execution_id
    AND (x.status ~ '^(BLOCKED|RETURN_TO_)' ) AND x.step_id=(cur->>'next_step') LIMIT 1;
   cls := CASE WHEN (cur->>'required')::int=0 THEN 'NO_STEP_CONTRACT'
    WHEN blk_step IS NOT NULL THEN 'BLOCKED_ACCREDITED'
    WHEN dec->>'code'='HISTORICAL_ADMISSION_EVIDENCE_REQUIRED' THEN 'HISTORICAL_EVIDENCE_REQUIRED'
    WHEN (cur->>'pending')::int=0 THEN 'CLOSE_PENDING'
    WHEN dec->>'decision'='SUCCESSOR_REQUIRED' THEN 'SUCCESSOR_REQUIRED'
    ELSE 'RESUME_SAME_EXECUTION' END;
  END IF;
  counts := counts||jsonb_build_object(cls,coalesce((counts->>cls)::int,0)+1);
  items := items||jsonb_build_object('execution_id',e.execution_id,'operation_code',e.operation_code,'classification',cls,
   'next_step',cur->>'next_step','pending',(cur->>'pending')::int,'admitted',CASE WHEN dec IS NOT NULL THEN (private.lf_execution_pin_current_v1(e.execution_id,'OPERATION_REVISION')).seq IS NOT NULL END,
   'continuity',dec->>'code','blocking_code',CASE WHEN cls='BLOCKED_ACCREDITED' THEN blk_code WHEN cls='HISTORICAL_EVIDENCE_REQUIRED' THEN dec->>'code' END,
   'lane',private.lf_execution_lane_v1(e.execution_id),
   'idle_hours',round(extract(epoch FROM clock_timestamp()-greatest(e.updated_at,e.started_at))/3600.0,1));
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_CONTINUITY_SWEEP_V1','at',clock_timestamp(),'counts',counts,'items',items,
   'deprecated_excluded',(SELECT count(*) FROM private.lf_harness_execution_deprecation_v1 dx JOIN public.lf_operation_execution ex USING (execution_id) WHERE ex.status='IN_PROGRESS'),
   'escalated_excluded',(SELECT count(*) FROM private.lf_harness_execution_escalation_v1 es JOIN public.lf_operation_execution ex USING (execution_id) WHERE ex.status='IN_PROGRESS' AND es.resolved_at IS NULL));
END $function$;
CREATE OR REPLACE FUNCTION public.lf_harness_dispatch_enqueue_v1(p_limit integer DEFAULT 500)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sw jsonb; it jsonb; n int := 0; s int := 0; due record; expired int:=0; rr jsonb;
BEGIN
 -- The existing dispatch sweep closes elapsed D07 orders through the same recorder.
 FOR due IN SELECT DISTINCT ON (r.execution_id,r.step_id) r.execution_id,r.step_id,r.event,r.occurrence,r.decision_material
   FROM private.lf_execution_transition_receipts_v1 r JOIN public.lf_operation_execution e USING(execution_id)
   WHERE e.status='IN_PROGRESS' AND r.decision_material ? 'd07_recovery'
   AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
   AND private.lf_d07_ci_latest_v1(r.execution_id,r.step_id)->>'receipt_sha256'=r.receipt_sha256
   AND r.decision_material#>>'{d07_recovery,state}' IN ('DISPATCHED','DEFERRED')
   AND (r.decision_material#>>'{d07_recovery,deadline}')::timestamptz<=clock_timestamp()
   ORDER BY r.execution_id,r.step_id,r.seq DESC LIMIT greatest(1,least(coalesce(p_limit,500),500))
 LOOP
   rr:=public.lf_execution_transition_decide_v1(due.execution_id,due.step_id,due.event,
     jsonb_build_object('event_id',due.occurrence->>'event_id','authority_receipt_ref',due.occurrence->>'authority_receipt_ref',
       'request_sha256',due.occurrence->>'request_sha256'),'{}'::jsonb,'{}'::jsonb);
   IF rr->>'decision'='BLOCK' AND rr#>>'{d07_recovery,state}'='BLOCKED' THEN expired:=expired+1; END IF;
 END LOOP;
 -- Reuse the existing sweep for the fixed recorded-evidence deadline.
 FOR due IN SELECT r.execution_id,r.step_id,r.decision_material FROM private.lf_execution_transition_receipts_v1 r
   WHERE r.decision_material ? 'd07_step_recovery'
   AND private.lf_d07_recorded_step_latest_v1(r.execution_id,r.step_id)->>'receipt_sha256'=r.receipt_sha256
   AND r.decision_material#>>'{d07_step_recovery,state}' IN ('OFFERED','DISPATCHED')
   AND (r.decision_material#>>'{d07_step_recovery,deadline}')::timestamptz<=clock_timestamp()
   ORDER BY r.seq LIMIT greatest(1,least(coalesce(p_limit,500),500))
 LOOP
   rr:=public.lf_d07_recorded_step_recovery_v1(due.execution_id,due.step_id,
    due.decision_material#>>'{d07_step_recovery,source_d06_receipt_sha256}');
   IF rr#>>'{order,state}'='BLOCKED' THEN expired:=expired+1; END IF;
 END LOOP;
 sw := public.lf_harness_continuity_sweep_v1(p_limit);
 FOR it IN SELECT value FROM jsonb_array_elements(sw->'items') LOOP
  -- An open item whose cursor moved or whose execution is no longer resumable is superseded.
  UPDATE private.lf_harness_dispatch_v1 d SET status='SUPERSEDED',closed_at=clock_timestamp()
   WHERE d.execution_id=it->>'execution_id' AND d.status IN ('QUEUED','CLAIMED')
   AND NOT (d.status='CLAIMED' AND coalesce(private.lf_d07_recorded_step_latest_v1(d.execution_id,d.cursor_step)#>>'{order,state}','')='DISPATCHED'
     AND private.lf_d07_recorded_step_latest_v1(d.execution_id,d.cursor_step)#>>'{order,dispatch_id}'=d.dispatch_id::text)
   AND (it->>'classification' NOT IN ('RESUME_SAME_EXECUTION','LEASE_LIVE') OR (it->>'classification'='RESUME_SAME_EXECUTION' AND d.cursor_step IS DISTINCT FROM it->>'next_step'));
  GET DIAGNOSTICS s = ROW_COUNT;
  IF it->>'classification'='RESUME_SAME_EXECUTION'
   AND coalesce(private.lf_d07_ci_latest_v1(it->>'execution_id',it->>'next_step')#>>'{order,state}','') NOT IN ('BLOCKED','DISPATCHED')
   AND coalesce(private.lf_d07_recorded_step_latest_v1(it->>'execution_id',it->>'next_step')#>>'{order,state}','') NOT IN ('OFFERED','BLOCKED','DISPATCHED') THEN
   INSERT INTO private.lf_harness_dispatch_v1(execution_id,operation_code,cursor_step,lane,classification)
   VALUES (it->>'execution_id',it->>'operation_code',it->>'next_step',it->>'lane',it->>'classification') ON CONFLICT DO NOTHING;
   IF FOUND THEN n:=n+1; END IF;
  END IF;
 END LOOP;
 RETURN jsonb_build_object('schema_version','LF_HARNESS_DISPATCH_ENQUEUE_V1','enqueued',n,'counts',sw->'counts','d07_canonical_expired',expired);
END $function$;
-- Only the qualification authority and stage readback have isolated inputs.
-- The real resolver, projection, G05, P5 admission, claims, transition receipts,
-- common recorder, cursor and enqueue are exercised in this clone.
-- The P4 fixture maps every ordinary step to E1. Creator reads use E2,
-- with the pinned Discovery package captured at admission.
INSERT INTO private.lf_lifecycle_stages_v1(stage,ordinal,code,nucleo_nodo,effect_stage,normative_basis,required_pins)
 VALUES ('E2',2,'DISCOVERY','ETAPA.DESCUBRIMIENTO',false,'PINNED',ARRAY['OPERATION_REVISION','RULE_PACKAGE'])
 ON CONFLICT DO NOTHING;
ALTER FUNCTION private.lf_step_stage_v1(text,text) RENAME TO p5c_previous_stage;
CREATE FUNCTION private.lf_step_stage_v1(p_operation_code text,p_step_id text)
RETURNS text LANGUAGE sql STABLE AS $stage$
 SELECT CASE WHEN p_operation_code='CREACION_PERFIL_LF'
 AND p_step_id IN ('operational_source','repo_matrix_read') THEN 'E2'
 ELSE private.p5c_previous_stage(p_operation_code,p_step_id) END
$stage$;
CREATE OR REPLACE FUNCTION public.lf_execution_stage_context_v1(p_execution_id text,p_step_id text,p_event text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('state','PRESENT','execution_id',p_execution_id,'operation_code','CREACION_PERFIL_LF','domain','PLATAFORMA',
 'operation_revision_sha256',public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),
 'stage',jsonb_build_object('contract_sha256',private.lf_step_contract_set_v1('CREACION_PERFIL_LF')->>p_step_id,
 'contract_code',c.contract_code,'step_id',p_step_id,'lifecycle_stage','E2'),
 'event',jsonb_build_object('state','PRESENT','contract_ref','supabase://private/lf_event_type_contracts_v2/STEP_EVIDENCE','event_code','STEP_EVIDENCE','contract_sha256','8393579f9814bd94a938bcd086c0758a9e3699a1024e4604aebb04c71df30fde','contract_version',1),
 'harness',jsonb_build_object('lifecycle_contract_state','DECLARED','step_contract_pin_match',true,
 'producer_binding',d.value||jsonb_build_object('state','DECLARATION_VERIFIED','normative_outputs','[]'::jsonb)))
 FROM public.lf_operation_contracts l
 CROSS JOIN LATERAL jsonb_array_elements(l.allowed#>'{lifecycle,events}') d(value)
 JOIN public.lf_operation_step_contracts c ON c.operation_code=l.operation_code AND c.step_id=d.value->>'step_id'
 WHERE l.operation_code='CREACION_PERFIL_LF' AND l.status='ACTIVE_ENFORCEMENT' AND c.step_id=p_step_id
$$;
DO $setup$
DECLARE eid text:='ZZT-P5B-CREATOR-READ'; caller jsonb:=private.p5b_caller('9400'); b jsonb;
 pkg jsonb; rules0 jsonb; snapshot jsonb;
BEGIN
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
 VALUES(eid,'CREACION_PERFIL_LF','PERFIL','PERFIL-FIXTURE',caller->>'repository','profiles/fixture','IN_PROGRESS',
 jsonb_build_object('governed_caller_method','GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1',
 'router_governed_caller_code','CALLER-GHA-NATIVE-PROFILE-CREATE-V1',
 'caller_repository',caller->>'repository','caller_workflow_ref',caller->>'workflow_ref',
 'production_authorized',false,'runtime_enabled',false,'promotion_authorized',false,'github_write_executed',false,
 'promotion_allowed',false,'runtime_write_executed',false,'automatic_impact_authorized',false));
 INSERT INTO public.lf_creator_revision_history_v1(revision_sha256,revision_payload,structure_sha256,captured_at)
 SELECT m->>'revision_sha256',m->'revision_payload',m->>'structure_sha256',now()
 FROM (SELECT public.lf_creator_current_revision_material_v1() m) v;
 INSERT INTO public.lf_creator_execution_revision_pin_v1(execution_id,revision_sha256,identity_sha256,pin_source,pinned_at,evaluator_pins)
 SELECT eid,public.lf_creator_current_revision_material_v1()->>'revision_sha256',
 public.lf_creator_execution_identity_v1(e),'PG17_FIXTURE',now(),'{}' FROM public.lf_operation_execution e WHERE e.execution_id=eid;
 IF (SELECT count(*) FROM public.lf_creator_pinned_judges_v1(eid))<>1 THEN RAISE EXCEPTION 'P5C_READ_JUDGE_PIN'; END IF;
 pkg:=plataforma.nucleo_consumo_paquete_v1('ETAPA.DESCUBRIMIENTO',now(),'{}');
 SELECT coalesce(jsonb_object_agg(r->>'rule_code',jsonb_build_object('version',r->'revision','hash',r->'digest')),'{}')
 INTO rules0 FROM jsonb_array_elements(pkg#>'{manifest,rules}') r;
 snapshot:=jsonb_build_object('at',now(),'state','CAPTURED_REFERENCES','package_hash',private.lf_sha256_jsonb_v1(rules0),
    'rules',rules0,'operation_revision_sha256',public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),
    'operation_code','CREACION_PERFIL_LF','scopes',jsonb_build_object('E2',pkg));
 INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_key,pin_sha256,pin_payload,stage)
 VALUES(eid,'OPERATION_REVISION','CREACION_PERFIL_LF',public.lf_operation_revision_sha256_v1('CREACION_PERFIL_LF'),'{}','E1'),
 (eid,'STEP_CONTRACT_SET','CREACION_PERFIL_LF',private.lf_sha256_jsonb_v1(private.lf_step_contract_set_v1('CREACION_PERFIL_LF')),
 jsonb_build_object('steps',private.lf_step_contract_set_v1('CREACION_PERFIL_LF')),'E1'),
 (eid,'RULE_PACKAGE','GLOBAL',private.lf_sha256_jsonb_v1(rules0),
 jsonb_build_object('at',now(),'normative_reference_snapshot',snapshot,'normative_reference_snapshot_sha256',private.lf_sha256_jsonb_v1(snapshot)),'E1');
 b:=public.lf_harness_agent_bind_v1(eid,'fixture:p5b','fixture:owner',caller);
 IF b->>'outcome' IS DISTINCT FROM 'BOUND' THEN RAISE EXCEPTION 'P5C_READ_BIND %',b; END IF;
END $setup$;
