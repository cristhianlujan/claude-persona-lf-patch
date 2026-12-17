-- P3b: install P3 from #6051; preserve the exact official transition/receipt path.
-- No rule promotion, global policy change, external reader grant or new table.
BEGIN;
DO $authority$
DECLARE n integer; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_d06_package_enforcement_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'D06_P3B_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;
DO $preflight$
BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid=to_regprocedure('public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)'))
    IS DISTINCT FROM '6614ac504b304272798a26bfba4ca128999508c01fec4ed05ef3b9342fa79d2e'
 THEN RAISE EXCEPTION 'D06_P3B_PREDECESSOR_DRIFT' USING HINT='Reconcile the current transition body and rerun the full regression.'; END IF;
END $preflight$;

-- BEGIN EXACT P3 CONSUMER (parity verified in PG17)
-- D06 P3 candidate. Install/test only through the authorized isolated carrier.
-- No rule insertion, grants, production effects, duplicate registry or rule AST interpreter.
-- The current package supplies spatial/temporal applicability and exact parameter refs.
CREATE FUNCTION private.lf_d06_package_enforcement_v1(
 p_contexto jsonb, p_observation jsonb, p_expected_subject jsonb,
 p_at timestamptz, p_wait_until timestamptz
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog AS $p3$
DECLARE pkg jsonb; item jsonb; detail0 jsonb; facts0 jsonb; projection jsonb; evaluated jsonb;
 selected0 jsonb:='[]'; shadow0 jsonb:='[]'; active0 jsonb:='[]'; failures0 jsonb:='[]';
 used0 text[]; code0 text; action0 text; effect0 text; temporal0 text; result0 text;
 decision0 text:='LEGACY'; core jsonb; n int:=0; unknown0 boolean:=false;
 metadata0 jsonb; g05_verified boolean:=false; subject_verified boolean:=false; resolver_bound boolean; has_block boolean:=false; has_correct boolean:=false; has_wait boolean:=false; has_permit boolean:=false;
BEGIN
 IF jsonb_typeof(p_contexto) IS DISTINCT FROM 'object' OR p_at IS NULL OR p_wait_until IS NULL THEN
   failures0:=failures0||jsonb_build_array(jsonb_build_object('domain','package','code','D06_CONTEXT_UNCLASSIFIED',
     'action','Recover the current governed context and its existing wait deadline.'));
 ELSE
   -- G05 and exact subject comparison happen before any normative evaluation.
   -- A missing or foreign observation projects UNDETERMINED, never PASS.
   -- The published G05 validates shape; the canonical projector separately binds
   -- the subject. Neither check is a FACT_PRODUCER accreditation or effect grant.
   g05_verified:=coalesce(private.fn_lf_typed_evidence_payload_valid_v3('ci-run-observation/v1',p_observation),false);
   projection:=private.lf_ci_run_observation_facts_v1(p_observation,p_expected_subject);
   subject_verified:=g05_verified AND coalesce(projection->>'reason' NOT IN ('CI_SUBJECT_MISMATCH','CI_EVIDENCE_MISSING_OR_INVALID'),false);
   projection:=projection||jsonb_build_object('g05',jsonb_build_object(
     'schema_version','ci-run-observation/v1','verified',g05_verified,'subject_verified',subject_verified));
   facts0:=projection->'facts';
   pkg:=plataforma.nucleo_consumo_paquete_v1('MODULO.D06',p_at,p_contexto);
   IF pkg->>'status' IS DISTINCT FROM 'COMPOSED'
     OR coalesce(pkg->>'digest','') !~ '^[0-9a-f]{64}$'
     OR plataforma.nucleo_consumo_paquete_releer_v1(pkg->'manifest',pkg->>'digest')->>'status'
        IS DISTINCT FROM 'REPLAYABLE_REFERENCES' THEN
      failures0:=failures0||jsonb_build_array(jsonb_build_object('domain','package','code','D06_PACKAGE_UNCLASSIFIED',
        'action','Re-consult the current Núcleo package and verify its exact digest.'));
   ELSE
     FOR item IN SELECT value FROM jsonb_array_elements(pkg#>'{manifest,rules}') LOOP
       detail0:=plataforma.nucleo_detalle_historico_v1(item->>'rule_code',(item->>'revision')::int,item->>'digest');
       -- Select by the facts supplied by the existing observation producer, not rule names.
       -- The other inherited obligations remain with their existing consumers; this
       -- scoped CI adapter never grants permission or suppresses their decisions.
       SELECT coalesce(array_agg(DISTINCT x.v#>>'{}'),ARRAY[]::text[]) INTO used0
         FROM jsonb_path_query(detail0->'condition','$.**.hecho') x(v);
       IF NOT EXISTS(SELECT 1 FROM unnest(used0) f WHERE facts0 ? f) THEN CONTINUE; END IF;
       n:=n+1;
       effect0:=detail0->>'effect';
       SELECT v.ficha->>'codigo_resultado', v.ficha->'aplicabilidad' INTO code0,metadata0
         FROM plataforma.nucleo_regla_versiones v WHERE v.regla=item->>'rule_code' AND v.version=(item->>'revision')::int;
       SELECT e.accion INTO action0 FROM plataforma.nucleo_errores e WHERE e.codigo=code0;
       temporal0:=CASE WHEN item->>'applicability'='NOT_DUE' AND item#>>'{disposition,reason}'='BEFORE_ENFORCEABLE_AT'
         THEN 'SHADOW'
         WHEN item->>'applicability'='SELECTED' AND EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(item#>'{disposition,groups}','[]')) g
             WHERE g->>'disposition'='APPLICABLE_DUE')
           AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(item#>'{disposition,groups}','[]')) g
             WHERE g->>'disposition' IS DISTINCT FROM 'APPLICABLE_DUE') THEN 'DUE'
         WHEN item->>'applicability'='SELECTED' AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(coalesce(item#>'{disposition,groups}','[]')) g
             WHERE g->>'disposition' IS DISTINCT FROM 'NOT_DUE') THEN 'NOT_APPLICABLE'
         ELSE 'UNCLASSIFIED' END;
       -- Never substitute caller evidence for a differently bound producer.
       -- The published applicability metadata, not a rule-code allowlist,
       -- binds this typed source. Unknown bindings are E5 for due rules.
       SELECT coalesce(bool_and(EXISTS(
         SELECT 1 FROM jsonb_array_elements(coalesce(metadata0->'groups','[]')) g
          WHERE (g->'fact_resolver_refs')->>f='CALLER_EVIDENCE/ci-run-observation/v1/'||f)),false)
       INTO resolver_bound FROM unnest(used0) f;
       evaluated:=NULL;
       IF temporal0 IN ('SHADOW','DUE') AND resolver_bound
          AND projection->>'source_kind'='CALLER_EVIDENCE'
          -- Unverified observations may only supply the canonical conservative
          -- UNDETERMINED projection; no caller assertion is evaluated as a fact.
          AND (subject_verified OR facts0->>'ci_observation_state'='UNDETERMINED')
          AND NOT EXISTS(SELECT 1 FROM unnest(used0) f WHERE NOT (facts0 ? f)) THEN
         -- Whole condition, exact current package references; no local AST evaluation.
         evaluated:=plataforma.nucleo_evaluacion_historica_v1(item->>'rule_code',(item->>'revision')::int,
             item->>'digest',item->'parameter_refs',facts0);
       END IF;
       result0:=CASE WHEN temporal0='NOT_APPLICABLE' THEN 'NOT_APPLICABLE'
          WHEN evaluated->>'status'='HISTORICAL_EVALUATED' AND evaluated->'result'='true'::jsonb THEN 'MATCH'
          WHEN evaluated->>'status'='HISTORICAL_EVALUATED' AND evaluated->'result'='false'::jsonb THEN 'NO_MATCH'
          ELSE 'UNCLASSIFIED' END;
       selected0:=selected0||jsonb_build_array(jsonb_build_object('rule_code',item->>'rule_code','revision',item->'revision',
         'digest',item->>'digest','applicability',temporal0,'result',result0,'effect',effect0,'code',code0,'action',action0));
       IF temporal0='SHADOW' THEN
         shadow0:=shadow0||jsonb_build_array(selected0->-1); CONTINUE;
       END IF;
       IF temporal0='NOT_APPLICABLE' OR result0='NO_MATCH' THEN CONTINUE; END IF;
       IF temporal0<>'DUE' OR result0<>'MATCH' OR effect0 IS NULL
          OR effect0 NOT IN ('ESPERAR','CORREGIR','BLOQUEAR','PERMITIR')
          OR (effect0<>'PERMITIR' AND (nullif(code0,'') IS NULL OR nullif(action0,'') IS NULL)) THEN
         unknown0:=true;
         failures0:=failures0||jsonb_build_array(jsonb_build_object('domain','rule','code',coalesce(code0,'D06_RESULT_UNCLASSIFIED'),
           'action',coalesce(action0,'Recover rule applicability, effect and catalog action from Núcleo.'),
           'rule_code',item->>'rule_code','result',result0));
         CONTINUE;
       END IF;
       active0:=active0||jsonb_build_array(selected0->-1);
       has_block:=has_block OR effect0='BLOQUEAR';
       has_correct:=has_correct OR effect0='CORREGIR';
       has_wait:=has_wait OR effect0='ESPERAR';
       has_permit:=has_permit OR effect0='PERMITIR';
     END LOOP;
   END IF;
 END IF;
 -- Effects only, not operation/agent-specific branches. Retain all findings.
 -- Unknown never authorizes closing or overriding a stronger protective effect.
 IF has_block THEN decision0:='BLOQUEAR';
 ELSIF unknown0 OR jsonb_array_length(failures0)>0 THEN decision0:='ESPERAR';
 ELSIF has_correct THEN decision0:='CORREGIR';
 ELSIF has_wait THEN decision0:='ESPERAR';
 ELSIF has_permit THEN decision0:='PERMITIR'; END IF;
 core:=jsonb_build_object('schema_version','LF_D06_PACKAGE_ENFORCEMENT_CANDIDATE_V1','node_ref','MODULO.D06',
   'package_digest',pkg->>'digest','expected_subject',p_expected_subject,'context',p_contexto,'observed_at',p_at,
   'observation_sha256',CASE WHEN p_observation IS NOT NULL THEN encode(sha256(convert_to(p_observation::text,'UTF8')),'hex') END,
   'observation_projection',projection,'selected_rules',selected0,'shadow',shadow0,'applied',active0,
   'decision',decision0,'legacy_gate_preserved',true,'terminal_response_allowed',false,'effect_authority',false,
   'validation_report',jsonb_build_object('verdict',CASE WHEN jsonb_array_length(failures0)>0 THEN 'FAIL' ELSE 'PASS' END,
      'failures',failures0,'failure_count',jsonb_array_length(failures0)),
   'wait',CASE WHEN decision0='ESPERAR' THEN jsonb_build_object('until',p_wait_until,
       'retry_allowed',coalesce(p_at<p_wait_until,false),
       'next_action',CASE WHEN p_at<p_wait_until THEN 'RECONSULT_SAME_SUBJECT' ELSE 'RECOVER_AUTHORIZED_CONTINUATION' END) END);
 RETURN core||jsonb_build_object('receipt_sha256',encode(sha256(convert_to(core::text,'UTF8')),'hex'));
END $p3$;
REVOKE ALL ON FUNCTION private.lf_d06_package_enforcement_v1(jsonb,jsonb,jsonb,timestamptz,timestamptz) FROM PUBLIC,anon,authenticated;
-- END EXACT P3 CONSUMER
REVOKE ALL ON FUNCTION private.lf_d06_package_enforcement_v1(jsonb,jsonb,jsonb,timestamptz,timestamptz) FROM service_role;

INSERT INTO plataforma.nucleo_errores(codigo,puerta,significado,accion) VALUES
 ('TIMEOUT_RETRY_CI_READER_UNVERIFIED','MODULO.D06','La observación CI no proviene de una lectura autenticada y ligada al sujeto','acreditar lector CI'),
 ('TIMEOUT_RETRY_CI_OBSERVATION_INVALID','MODULO.D06','La observación CI no satisface G05 o su sujeto exacto','Recuperar la observación tipada del mismo repositorio, PR, HEAD, corrida, intento, workflow y check.');

-- Competent provider boundary: the existing productive reader only reads files.
-- Until its Actions readback and independent subject binding are qualified, no
-- observation can be certified here. Deliberately no caller-controlled trust flag.
-- A later CONTROL_SYSTEM change must implement the readback, not bypass this port.
CREATE FUNCTION private.lf_d06_ci_observation_readback_v1(p_execution_id text,p_step_id text,p_occurrence jsonb)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path TO pg_catalog AS $source$
 SELECT jsonb_build_object('state','UNVERIFIED','source_kind','CALLER_EVIDENCE',
   'reason','TIMEOUT_RETRY_CI_READER_UNVERIFIED','effect_authority',false)
$source$;
REVOKE ALL ON FUNCTION private.lf_d06_ci_observation_readback_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;

-- Private overlay; no new RPC or trust inferred from the OIDC request.
-- p_source is returned by the private provider boundary, never the request.
CREATE FUNCTION private.lf_d06_transition_ci_v1(p_context jsonb,p_claim jsonb,p_source jsonb,
 p_at timestamptz,p_until timestamptz,p_legacy text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path TO pg_catalog AS $overlay$
DECLARE claim_valid boolean; provider_valid boolean; source_verified boolean; projection jsonb;
 observation0 jsonb; subject0 jsonb; pkg jsonb; effective0 text; decision0 text; failures jsonb;
 due0 boolean; action0 text; code0 text; core jsonb; wait0 jsonb;
BEGIN
 claim_valid:=coalesce(private.fn_lf_typed_evidence_payload_valid_v3('ci-run-observation/v1',p_claim),false);
 observation0:=p_source->'observation'; subject0:=p_source->'expected_subject';
 provider_valid:=coalesce(private.fn_lf_typed_evidence_payload_valid_v3('ci-run-observation/v1',observation0),false);
 projection:=private.lf_ci_run_observation_facts_v1(observation0,subject0);
 source_verified:=coalesce(p_source->>'state'='VERIFIED' AND provider_valid
   AND projection->>'reason' NOT IN ('CI_EVIDENCE_MISSING_OR_INVALID','CI_SUBJECT_MISMATCH'),false);
 -- G05 and independent subject verification precede evaluation. Unauthenticated
 -- material is not passed to the P3 rule evaluator; its projection is unknown.
 pkg:=private.lf_d06_package_enforcement_v1(p_context,
   CASE WHEN source_verified THEN observation0 END,CASE WHEN source_verified THEN subject0 END,p_at,p_until);
 failures:=coalesce(pkg#>'{validation_report,failures}','[]'::jsonb);
 effective0:=pkg->>'decision';
 due0:=EXISTS(SELECT 1 FROM jsonb_array_elements(pkg->'selected_rules') v
   WHERE v->>'applicability' IN ('DUE','UNCLASSIFIED'));
 IF NOT source_verified AND (due0 OR effective0 IS DISTINCT FROM 'LEGACY') THEN
  -- E5: even if an unknown-fact condition would match a stronger effect,
  -- no unauthenticated CI assertion may BLOCK, CORRECT or PERMIT.
  effective0:='ESPERAR';
  FOR code0 IN SELECT x FROM unnest(ARRAY['TIMEOUT_RETRY_CI_READER_UNVERIFIED',
   CASE WHEN (p_claim IS NOT NULL AND p_claim<>'null'::jsonb AND NOT claim_valid)
     OR (p_source->>'state'='VERIFIED' AND NOT source_verified) THEN 'TIMEOUT_RETRY_CI_OBSERVATION_INVALID' END]) x
   WHERE x IS NOT NULL LOOP
   SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=code0;
   failures:=failures||jsonb_build_array(jsonb_build_object('domain','ci_observation','code',code0,'action',action0));
  END LOOP;
 END IF;
 decision0:=CASE WHEN p_legacy='BLOCK' THEN 'BLOCK'
   WHEN effective0='BLOQUEAR' THEN 'BLOCK' WHEN effective0='ESPERAR' THEN 'WAIT'
   WHEN effective0='CORREGIR' THEN 'REPAIR' ELSE p_legacy END;
 wait0:=CASE WHEN effective0='ESPERAR' THEN jsonb_build_object('until',p_until,
    'retry_allowed',p_at<p_until,'next_action',CASE WHEN p_at<p_until THEN 'RECONSULT_SAME_SUBJECT'
       ELSE 'RECOVER_AUTHORIZED_CONTINUATION' END) END;
 core:=jsonb_build_object('schema_version','LF_D06_TRANSITION_CI_V1','package_digest',pkg->>'package_digest',
   'source_kind','CALLER_EVIDENCE','source_verified',source_verified,'g05_claim_verified',claim_valid,
   'claim_sha256',CASE WHEN p_claim IS NOT NULL THEN encode(sha256(convert_to(p_claim::text,'UTF8')),'hex') END,
   'source_reason',CASE WHEN source_verified THEN projection->>'reason' ELSE 'TIMEOUT_RETRY_CI_READER_UNVERIFIED' END,
   'package_evaluation',pkg,'decision',effective0,'transition_decision',decision0,'legacy_decision',p_legacy,
   'legacy_gate_preserved',true,'applied',CASE WHEN source_verified THEN pkg->'applied' ELSE '[]'::jsonb END,
   'validation_report',jsonb_build_object('verdict',CASE WHEN jsonb_array_length(failures)>0 THEN 'FAIL' ELSE 'PASS' END,
     'failures',failures,'failure_count',jsonb_array_length(failures)),
   'wait',wait0,'terminal_response_allowed',false,'effect_authority',false);
 RETURN core||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(core));
END $overlay$;
REVOKE ALL ON FUNCTION private.lf_d06_transition_ci_v1(jsonb,jsonb,jsonb,timestamptz,timestamptz,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.lf_execution_transition_decide_v1(p_execution_id text, p_step_id text, p_event text, p_occurrence jsonb DEFAULT '{}'::jsonb, p_facts jsonb DEFAULT '{}'::jsonb, p_evidence_refs jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE e public.lf_operation_execution%ROWTYPE; st private.lf_lifecycle_stages_v1%ROWTYPE;
 src private.lf_execution_transition_receipts_v1%ROWTYPE; structural jsonb; ctx jsonb; ctx_sha text;
 occ jsonb; transport jsonb; phase text:='REJECTED'; reason0 text; event0 text; scope0 text;
 ref0 jsonb; ref_text text; parts text[]; ids jsonb:='[]'::jsonb; consumer jsonb; material jsonb;
 nstatus text:='NOT_EVALUATED'; nreason text; codes jsonb; decision text; core jsonb; rsha text;
 producer_proof jsonb; producer_receipts jsonb:='[]'::jsonb;
 ci0 jsonb; ci_context jsonb; ci_at timestamptz; ci_until timestamptz; ci_previous timestamptz; ci_requested boolean; ci_source jsonb;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id;
 IF NOT FOUND THEN RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
  'decision','BLOCK','codes',jsonb_build_array('EXECUTION_NOT_FOUND'),'effect_authority',false); END IF;
 IF jsonb_typeof(coalesce(p_occurrence,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_facts,'{}'::jsonb))<>'object'
 OR jsonb_typeof(coalesce(p_evidence_refs,'{}'::jsonb))<>'object'
 OR octet_length(coalesce(p_occurrence,'{}'::jsonb)::text)>4096
 OR octet_length(coalesce(p_facts,'{}'::jsonb)::text)>16000
 OR octet_length(coalesce(p_evidence_refs,'{}'::jsonb)::text)>16000 THEN
  RETURN jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1',
   'decision','BLOCK','codes',jsonb_build_array('LIFECYCLE_DECISION_INPUT_INVALID'),'effect_authority',false); END IF;

 -- The legacy structural gate retains its own database facts. A caller fact, even if
 -- accompanied by a URI, is not admitted to the normative path.
 structural:=public.lf_execution_step_transition_check_v1(p_execution_id,p_step_id,p_event,'{}'::jsonb);
 SELECT * INTO st FROM private.lf_lifecycle_stages_v1 WHERE stage=private.lf_step_stage_v1(e.operation_code,p_step_id);
 ctx:=public.lf_execution_stage_context_v1(p_execution_id,p_step_id,p_event);
 ctx_sha:=private.lf_sha256_jsonb_v1(ctx);
 codes:=coalesce(structural->'codes','[]'::jsonb);
 scope0:=CASE WHEN st.effect_stage THEN 'EFFECT' ELSE 'NO_EFFECT' END;
 transport:=jsonb_build_object('authority_receipt_ref',p_occurrence->>'authority_receipt_ref',
  'request_sha256',p_occurrence->>'request_sha256');
 event0:=nullif(btrim(p_occurrence->>'event_id'),'');
 IF coalesce(transport->>'authority_receipt_ref','') !~ '^github-oidc://[^/]+/[^/]+/actions/runs/[0-9]+$'
 OR coalesce(transport->>'request_sha256','') !~ '^[0-9a-f]{64}$' THEN
  reason0:='NORMATIVE_OCCURRENCE_AUTHORITY_MISSING';
 ELSIF st.stage IS NULL OR ctx->>'state' IS DISTINCT FROM 'PRESENT'
 OR nullif(btrim(ctx->>'domain'),'') IS NULL
 OR ctx#>>'{event,state}' IS DISTINCT FROM 'PRESENT'
 OR ctx#>>'{harness,step_contract_pin_match}'='false'
 OR ctx#>>'{harness,lifecycle_contract_state}' IS DISTINCT FROM 'DECLARED'
 OR coalesce(ctx#>>'{stage,contract_sha256}','') !~ '^[0-9a-f]{64}$'
 OR coalesce(ctx#>>'{event,contract_sha256}','') !~ '^[0-9a-f]{64}$' THEN
  phase:='UNRESOLVED';
  reason0:=coalesce(ctx->'harness'->'codes'->>0,'STAGE_CONTEXT_UNATTESTED');
 ELSIF event0 IS NULL THEN
  IF coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb THEN
   reason0:='NORMATIVE_OCCURRENCE_PREPARE_REQUIRED';
  ELSE
   occ:=jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1','execution_id',p_execution_id,
    'event_id','lf-harness://transition/'||gen_random_uuid()::text,
    'authority_receipt_ref',transport->>'authority_receipt_ref','request_sha256',transport->>'request_sha256',
    'effect_scope',scope0,'operation_revision_sha256',ctx->>'operation_revision_sha256',
    'event_contract_ref',ctx#>>'{event,contract_ref}','event_contract_sha256',ctx#>>'{event,contract_sha256}',
    'event_contract_version',ctx#>'{event,contract_version}','step_id',p_step_id,
    'step_contract_sha256',ctx#>>'{stage,contract_sha256}','harness_action',p_event,'domain',ctx->>'domain');
   phase:='PREPARED'; reason0:='NORMATIVE_EVIDENCE_AWAITED';
  END IF;
 ELSE
  -- Never use a caller-supplied URI as the occurrence authority. Recover only a
  -- proposal sealed by this same append-only decision path, not historical v1 rows.
  SELECT * INTO src FROM private.lf_execution_transition_receipts_v1
   WHERE execution_id=p_execution_id AND step_id=p_step_id AND event=p_event
    AND occurrence->>'event_id'=event0 AND decision_material#>>'{occurrence_binding,phase}'='PREPARED'
   ORDER BY seq LIMIT 1;
  IF NOT FOUND THEN reason0:='NORMATIVE_OCCURRENCE_NOT_PREPARED';
  ELSIF src.receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(src.decision_material)
   OR src.decision_material->'occurrence' IS DISTINCT FROM src.occurrence
   OR src.stage_context_sha256 IS DISTINCT FROM ctx_sha
   OR src.stage IS DISTINCT FROM st.stage
   OR src.occurrence->>'effect_scope' IS DISTINCT FROM scope0
   OR src.occurrence->>'operation_revision_sha256' IS DISTINCT FROM ctx->>'operation_revision_sha256'
   OR src.occurrence->>'event_contract_ref' IS DISTINCT FROM ctx#>>'{event,contract_ref}'
   OR src.occurrence->>'harness_action' IS DISTINCT FROM p_event
   THEN reason0:='NORMATIVE_OCCURRENCE_CONTEXT_CHANGED';
  ELSE
   occ:=src.occurrence; phase:='REUSED';
   -- Effect paths may not silently fall back to unbound caller ledger material.
   -- A declaration with no normative outputs may still be evaluated by the
   -- existing calculator with no evidence; it does not gain effect authority.
   IF st.effect_stage AND ctx#>>'{harness,producer_binding,state}' IS DISTINCT FROM 'DECLARATION_VERIFIED' THEN
    reason0:='FACT_PRODUCER_UNDECLARED';
   ELSIF st.effect_stage AND coalesce(p_evidence_refs,'{}'::jsonb)<>'{}'::jsonb
     AND jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}') IS DISTINCT FROM 'array' THEN
    reason0:='FACT_OUTPUT_UNDECLARED';
   ELSIF (CASE WHEN jsonb_typeof(ctx#>'{harness,producer_binding,normative_outputs}')='array'
        THEN jsonb_array_length(ctx#>'{harness,producer_binding,normative_outputs}')>0 ELSE false END)
     AND coalesce(p_evidence_refs,'{}'::jsonb)='{}'::jsonb THEN
    reason0:='FACT_OUTPUT_EVIDENCE_MISSING';
   END IF;
   FOR ref0 IN SELECT value FROM jsonb_each(coalesce(p_evidence_refs,'{}'::jsonb)) LOOP
    EXIT WHEN reason0 IS NOT NULL;
    IF jsonb_typeof(ref0) IS DISTINCT FROM 'string' THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    ref_text:=ref0#>>'{}';
    parts:=regexp_match(ref_text,'^supabase://private/lf_evidence_ledger_v1/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})#([0-9a-f]{64})$');
    IF parts IS NULL THEN reason0:='NORMATIVE_LEDGER_REF_INVALID'; EXIT; END IF;
    IF NOT EXISTS(SELECT 1 FROM private.lf_evidence_ledger_v1 l WHERE l.receipt_id=parts[1]::uuid
     AND l.execution_id=p_execution_id AND l.receipt_sha256=parts[2]) THEN
     reason0:='NORMATIVE_LEDGER_REF_UNRESOLVED'; EXIT; END IF;
    IF NOT ids ? parts[1] THEN
     -- New declared producer outputs require exact material readback, before
     -- their ledger subjects can participate in the existing normative calculator.
     -- No declaration/receipt can remove the effect hold below.
     IF ctx#>'{harness,producer_binding,normative_outputs}' IS NOT NULL
       AND ctx#>'{harness,producer_binding,normative_outputs}' IS DISTINCT FROM 'null'::jsonb THEN
      producer_proof:=private.lf_harness_fact_receipt_binding_v1(
        p_execution_id,p_step_id,p_event,src.receipt_sha256,ref_text);
      producer_receipts:=producer_receipts||jsonb_build_array(producer_proof);
      IF producer_proof->>'state' IS DISTINCT FROM 'PRODUCER_MATERIAL_BOUND' THEN
       reason0:=coalesce(producer_proof->>'reason','FACT_PRODUCER_MATERIAL_UNVERIFIED');EXIT;
      END IF;
     END IF;
     ids:=ids||jsonb_build_array(parts[1]);
    END IF;
   END LOOP;
   IF reason0 IS NOT NULL THEN phase:='REJECTED';
   ELSIF st.normative_basis IS DISTINCT FROM 'CURRENT' AND
    (st.normative_basis IS DISTINCT FROM 'PINNED' OR st.effect_stage IS DISTINCT FROM false
     OR occ->>'effect_scope' IS DISTINCT FROM 'NO_EFFECT'
     OR to_regprocedure('private.lf_harness_normative_calculate_pinned_v1(text,text,jsonb,jsonb,jsonb)') IS NULL)
   THEN reason0:='NORMATIVE_PINNED_CONSUMER_UNAVAILABLE';
   ELSE
    IF st.normative_basis='PINNED' THEN
     consumer:=private.lf_harness_normative_calculate_pinned_v1(p_execution_id,st.stage,
      jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
       'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
       'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
       'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
       'occurrence_schema_version',occ->'schema_version'),occ,ids);
    ELSE
    consumer:=private.lf_normative_consume_receipts_current_v1(
      jsonb_strip_nulls(jsonb_build_object('schema_version','LF_OPERATION_STAGE_QUERY_V1','mode','CURRENT',
       'operation_code',e.operation_code,'execution_id',p_execution_id,'step_id',p_step_id,
       'operation_contract_code',ctx#>>'{harness,lifecycle_contract_code}','event_code',ctx#>>'{harness,event_code}')),occ,ids);
    END IF;
    nstatus:=coalesce(consumer->>'status','UNDETERMINED'); reason0:=consumer->>'reason';
    IF consumer ? 'evidence_material' THEN
     IF consumer->>'evidence_material_sha256' IS DISTINCT FROM private.lf_sha256_jsonb_v1(consumer->'evidence_material') THEN
      nstatus:='UNDETERMINED'; reason0:='NORMATIVE_EVIDENCE_MATERIAL_DIGEST_MISMATCH';
     ELSE material:=consumer->'evidence_material'; END IF;
    END IF;
   END IF;
  END IF;
 END IF;
 nreason:=reason0;
 IF phase='REJECTED' THEN codes:=codes||to_jsonb(coalesce(reason0,'NORMATIVE_OCCURRENCE_REJECTED')); END IF;
 IF nstatus='VIOLATION' THEN codes:=codes||'"LIFECYCLE_NORMATIVE_VIOLATION_DIRECT"'; END IF;
 IF st.effect_stage THEN
  IF nstatus IS DISTINCT FROM 'CALCULATED_COMPLIANT' THEN
   codes:=codes||to_jsonb('LIFECYCLE_NORMATIVE_NOT_COMPLIANT_AT_EFFECT:'||coalesce(nreason,nstatus)); END IF;
  -- A sealed proposal and a calculation are not the event/producer/PEP authority.
  -- Do not enable the effect before the existing authorized producer and writer are linked.
  codes:=codes||'"LIFECYCLE_EFFECT_AUTHORITY_UNATTESTED"';
 END IF;
 decision:=CASE WHEN jsonb_array_length(codes)>0 OR structural->>'decision'='BLOCK' THEN 'BLOCK'
  ELSE coalesce(structural->>'decision','BLOCK') END;
 -- P3b: opt-in observation on the existing route, sticky to this step once recorded.
 -- The carrier declaration and authenticated reader are separate CONTROL_SYSTEM work.
 -- Do not infer CI scope from arbitrary operation names, or trust a caller's subject.
 IF occ IS NOT NULL AND phase IN ('PREPARED','REUSED') THEN
  SELECT coalesce(bool_or(true),false),min((r.decision_material#>>'{d06_ci,wait,until}')::timestamptz)
    INTO ci_requested,ci_previous
    FROM private.lf_execution_transition_receipts_v1 r
   WHERE r.execution_id=p_execution_id AND r.step_id=p_step_id
     AND (r.decision_material ? 'd06_ci');
  IF ci_requested OR (coalesce(p_facts,'{}'::jsonb) ? 'ci_run_observation') THEN
   ci_at:=clock_timestamp();
   -- No extension of an existing bound, no fabricated duration when no lease exists.
   ci_until:=least(coalesce(e.lease_expires_at,ci_at),coalesce(ci_previous,e.lease_expires_at,ci_at));
   ci_context:=jsonb_build_object('operation_code',e.operation_code,'operation_revision_sha256',occ->'operation_revision_sha256',
     'lifecycle_stage',st.stage,'event_contract_ref',occ->'event_contract_ref',
     'event_contract_sha256',occ->'event_contract_sha256','event_contract_version',occ->'event_contract_version',
     'effect_scope',occ->'effect_scope','domain',occ->'domain','harness_action',p_event,
     'occurrence_schema_version',occ->'schema_version');
   ci_source:=private.lf_d06_ci_observation_readback_v1(p_execution_id,p_step_id,occ);
   ci0:=private.lf_d06_transition_ci_v1(ci_context,p_facts->'ci_run_observation',ci_source,ci_at,ci_until,decision);
   decision:=ci0->>'transition_decision';
  END IF;
 END IF;
 core:=jsonb_build_object('schema_version','LF_EXECUTION_TRANSITION_DECISION_V1','execution_id',p_execution_id,
  'operation_code',e.operation_code,'step_id',p_step_id,'stage',st.stage,'event',p_event,'decision',decision,'codes',codes,
  'structural',jsonb_build_object('decision',structural->>'decision','receipt_sha256',structural->>'receipt_sha256'),
  'authorization_guidance',structural->'authorization_guidance',
  'stage_context',jsonb_build_object('state',ctx->>'state','code',ctx->>'code','domain',ctx->>'domain',
    'operation_revision_sha256',ctx->>'operation_revision_sha256','event',ctx->'event','harness',ctx->'harness','sha256',ctx_sha),
  'occurrence',occ,'transport',transport,
  'occurrence_binding',jsonb_build_object('schema_version','LF_HARNESS_OCCURRENCE_BINDING_V1',
    'phase',phase,'source_receipt_sha256',CASE WHEN phase='REUSED' THEN src.receipt_sha256 END,
    'occurrence_authority_verified',false,'fact_authority_verified',false),
  'normative_direct',jsonb_build_object('status',nstatus,'reason',nreason,
    'producer_binding_receipts',producer_receipts,
    'observations',jsonb_array_length(coalesce(consumer#>'{observation_readback,observations}','[]'::jsonb)),
    'calculation_digest',consumer#>>'{calculation,calculation_digest}','package_digest',consumer#>>'{calculation,package_digest}',
    'receipt_ids',ids,'evidence_material_sha256',CASE WHEN material IS NOT NULL THEN consumer->>'evidence_material_sha256' END,
    'evidence_registered',false,'caller_facts_used',false),
  'normative_evidence_material',material,'effect_authority',false);
 IF ci0 IS NOT NULL THEN core:=core||jsonb_build_object('d06_ci',ci0); END IF;
 rsha:=private.lf_sha256_jsonb_v1(core);
 INSERT INTO private.lf_execution_transition_receipts_v1(execution_id,step_id,stage,event,decision,codes,stage_context_state,
  stage_context_sha256,structural_receipt_sha256,normative_status,normative_reason,normative_calculation_digest,
  occurrence,receipt_sha256,decision_material)
 VALUES(p_execution_id,p_step_id,st.stage,coalesce(p_event,''),decision,codes,ctx->>'state',ctx_sha,
  structural->>'receipt_sha256',nstatus,nreason,consumer#>>'{calculation,calculation_digest}',occ,rsha,core);
 RETURN core||jsonb_build_object('receipt_sha256',rsha);
END $function$;
DO $acl$
BEGIN
 IF NOT has_function_privilege('service_role','public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)','EXECUTE')
 OR has_function_privilege('authenticated','public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)','EXECUTE')
 OR has_function_privilege('anon','public.lf_execution_transition_decide_v1(text,text,text,jsonb,jsonb,jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'D06_P3B_TRANSITION_ACL_DRIFT' USING HINT='Restore the existing service-role-only ACL.'; END IF;
END $acl$;
COMMIT;
