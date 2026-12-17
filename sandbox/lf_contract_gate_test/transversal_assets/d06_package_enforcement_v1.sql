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
