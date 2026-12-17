-- P2c: server-side wait-age producer, registration only. QUALIFY and ACTIVATE separate.
BEGIN;
DO $authority$
DECLARE n int; tr text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_d06_ci_wait_age_producer_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'CI_WAIT_AGE_TRAIN_AUTHORITY_REQUIRED' USING HINT='Recover the exact authorized Train execution.'; END IF;
END $authority$;

DO $predecessor$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM (VALUES
  ('private.lf_d06_ci_observation_readback_v1(text,text,jsonb)','f7c899f91091962a8eae7cbf284d6831c9a6a70cb84938240c0c758db808a256'),
  ('private.lf_d06_transition_ci_v1(jsonb,jsonb,timestamptz,timestamptz,text)','ad46ac63db37015b419456fa87aa046507cad5470463dfb41b1988ae41abd6bd'),
  ('private.lf_d06_package_enforcement_v1(jsonb,jsonb,jsonb,timestamptz,timestamptz)','717c42bec34902e66728e9d0d19f5925ac782649a4cdbd7cb2a6dd5290ac18d1')
 ) x(sig,sha) LOOP
  IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=to_regprocedure(r.sig))
     IS DISTINCT FROM r.sha THEN RAISE EXCEPTION 'CI_WAIT_AGE_PREDECESSOR_DRIFT:%',r.sig
       USING HINT='Recover the exact P3b/D07c.3 source and revalidate.'; END IF;
 END LOOP;
END $predecessor$;

INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES
 ('ci_wait_age_seconds','number','segundos','Edad de observación NONTERMINAL verificada o de espera UNDETERMINED anclada a recibo D06 del mismo carrier y reloj servidor.');
INSERT INTO plataforma.nucleo_familia_vocabulario(familia,hecho,origen)
 VALUES ('TIMEOUT_RETRY','ci_wait_age_seconds','CURADO');

-- No caller timestamps, observation age or deadline. A missing, corrupt or
-- foreign anchor is unknown, never zero/PASS; the existing deadline remains.
CREATE FUNCTION private.lf_ci_wait_age_seconds_v1(p_execution_id text,p_step_id text,p_run_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE r private.lf_execution_transition_receipts_v1%ROWTYPE;
 e public.lf_operation_execution%ROWTYPE; now0 timestamptz:=statement_timestamp();
 age0 numeric; anchor0 text;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_execution_id AND status='IN_PROGRESS';
 IF FOUND AND p_run_id ~ '^[1-9][0-9]{0,14}$' THEN
   -- Match the existing P3b receipt lineage; the first receipt of the run is
   -- the start of the observation episode. Do not restart on reconsultation.
   SELECT * INTO r FROM private.lf_execution_transition_receipts_v1 x
   WHERE x.execution_id=p_execution_id AND x.step_id=p_step_id
     AND x.decision_material#>>'{d06_ci,requested_run_id}'=p_run_id
   ORDER BY x.seq LIMIT 1;
   IF FOUND AND r.recorded_at<=now0
      AND r.receipt_sha256=private.lf_sha256_jsonb_v1(r.decision_material)
      AND r.decision_material->'occurrence'=r.occurrence
      AND r.occurrence->>'execution_id'=p_execution_id
      AND r.occurrence->>'step_id'=p_step_id
      AND r.decision_material#>>'{d06_ci,receipt_sha256}'=
          private.lf_sha256_jsonb_v1((r.decision_material->'d06_ci')-'receipt_sha256')
      AND r.decision_material#>>'{d06_ci,schema_version}'='LF_D06_TRANSITION_CI_V1'
   THEN age0:=floor(extract(epoch FROM now0-r.recorded_at)); anchor0:=r.receipt_sha256; END IF;
 END IF;
 RETURN jsonb_build_object('schema_version','LF_CI_WAIT_AGE_V1','resolved',jsonb_build_object('ci_wait_age_seconds',age0),
  'execution_id',p_execution_id,'step_id',p_step_id,'run_id',p_run_id,
  'anchor_receipt_sha256',anchor0,'started_at',CASE WHEN anchor0 IS NOT NULL THEN r.recorded_at END,
  'observed_at',now0,'effect_authority',false);
END $fn$;

CREATE OR REPLACE FUNCTION private.lf_fact_producer_contract_v1(p_code text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT CASE WHEN p_code='ci_wait_age_seconds' AND to_regprocedure('private.lf_ci_wait_age_seconds_v1(text,text,text)') IS NOT NULL THEN
 jsonb_build_object('schema','LF_FACT_PRODUCER_CONTRACT_V1','interface_major',1,
 'input',jsonb_build_object('execution_id','text','step_id','text','run_id','text'),
 'output',jsonb_build_object('schema_version','LF_CI_WAIT_AGE_V1','resolved','object','unknown','null','additive_fields',true),
 'authority','READ_ONLY_NO_EFFECT','consumers',jsonb_build_array(jsonb_build_object('consumer_ref','MODULO.D06')))
 WHEN p_code='public.lf_execution_facts_v1(text,text)'
 AND to_regprocedure(p_code) IS NOT NULL THEN
 jsonb_build_object('schema','LF_FACT_PRODUCER_CONTRACT_V1','interface_major',1,
 'input',jsonb_build_object('execution_id','text','stage','nullable text'),
 'output',jsonb_build_object('schema_version','LF_EXECUTION_FACTS_V1','resolved','object','unknown','null','additive_fields',true),
 'authority','READ_ONLY_NO_EFFECT','consumers',jsonb_build_array(jsonb_build_object('consumer_ref','D03_FACT_MATERIALIZER')))
 END
$function$;

CREATE OR REPLACE FUNCTION private.lf_fact_producer_scope_v1(p_code text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
 SELECT CASE WHEN p_code='ci_wait_age_seconds' AND private.lf_fact_producer_contract_v1(p_code) IS NOT NULL THEN 'MODULO.D06'
 WHEN private.lf_fact_producer_contract_v1(p_code) IS NOT NULL THEN 'HARNESS_FACT_PRODUCTION' END
$function$;

CREATE OR REPLACE FUNCTION private.lf_fact_producer_implementation_valid_v1(p_implementation jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce(jsonb_typeof(p_implementation)='object'
 AND p_implementation-ARRAY['entrypoint','definition_sha256']='{}'::jsonb
 AND p_implementation->>'entrypoint' IN ('public.lf_execution_facts_v1(text,text)','private.lf_execution_facts_minor_v1(text,text)','private.lf_ci_wait_age_seconds_v1(text,text,text)')
 AND p_implementation->>'definition_sha256'=encode(sha256(convert_to(pg_get_functiondef(to_regprocedure(p_implementation->>'entrypoint')),'UTF8')),'hex'),false)
$function$;

CREATE OR REPLACE FUNCTION private.lf_fact_producer_apply_v1(p_payload jsonb, p_code text, p_implementation jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'private'
AS $function$
BEGIN
 IF p_code='ci_wait_age_seconds' THEN
   IF private.lf_fact_producer_contract_v1(p_code) IS NULL
   OR p_implementation->>'entrypoint' IS DISTINCT FROM 'private.lf_ci_wait_age_seconds_v1(text,text,text)'
   OR private.lf_fact_producer_implementation_valid_v1(p_implementation) IS NOT TRUE
   OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
   OR p_payload-ARRAY['execution_id','step_id','run_id']<>'{}'::jsonb
   OR EXISTS(SELECT FROM unnest(ARRAY['execution_id','step_id','run_id']) k
      WHERE jsonb_typeof(p_payload->k) IS DISTINCT FROM 'string' OR nullif(btrim(p_payload->>k),'') IS NULL)
   THEN RETURN NULL; END IF;
   RETURN private.lf_ci_wait_age_seconds_v1(p_payload->>'execution_id',p_payload->>'step_id',p_payload->>'run_id');
 END IF;
 IF private.lf_fact_producer_contract_v1(p_code) IS NULL
 OR private.lf_fact_producer_implementation_valid_v1(p_implementation) IS NOT TRUE
 OR jsonb_typeof(p_payload) IS DISTINCT FROM 'object'
 OR p_payload-ARRAY['execution_id','stage']<>'{}'::jsonb
 OR jsonb_typeof(p_payload->'execution_id') IS DISTINCT FROM 'string'
 OR nullif(btrim(p_payload->>'execution_id'),'') IS NULL
 OR (p_payload ? 'stage' AND jsonb_typeof(p_payload->'stage') NOT IN ('string','null'))
 THEN RETURN NULL; END IF;
 CASE p_implementation->>'entrypoint'
 WHEN 'public.lf_execution_facts_v1(text,text)' THEN
  RETURN public.lf_execution_facts_v1(p_payload->>'execution_id',p_payload->>'stage');
 WHEN 'private.lf_execution_facts_minor_v1(text,text)' THEN
  RETURN private.lf_execution_facts_minor_v1(p_payload->>'execution_id',p_payload->>'stage');
 ELSE RETURN NULL;
 END CASE;
END $function$;

INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 VALUES('FACT_PRODUCER','ci_wait_age_seconds',private.lf_fact_producer_contract_v1('ci_wait_age_seconds'),
  jsonb_build_object('entrypoint','private.lf_ci_wait_age_seconds_v1(text,text,text)','definition_sha256',
    encode(sha256(convert_to(pg_get_functiondef('private.lf_ci_wait_age_seconds_v1(text,text,text)'::regprocedure),'UTF8')),'hex')));

-- Use the existing current qualified activation, exact revision and static
-- adapter. No rule-code dispatch, no use of unqualified registry rows.
CREATE FUNCTION private.lf_d06_ci_wait_fact_v1(p_execution_id text,p_step_id text,p_run_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $fn$
DECLARE a record; f jsonb;
BEGIN
 SELECT x.activation_id,r.revision_sha256,r.contract,r.implementation INTO a
 FROM private.lf_component_activations_v1 x JOIN private.lf_component_revisions_v1 r
 USING(component_type,component_code,revision_sha256)
 WHERE x.component_type='FACT_PRODUCER' AND x.component_code='ci_wait_age_seconds'
   AND x.consumer_scope='MODULO.D06'
 ORDER BY x.activation_id DESC LIMIT 1;
 IF NOT FOUND OR private.lf_component_activation_current_v1(a.activation_id) IS NOT TRUE
 OR private.lf_component_pin_valid_v1(a.activation_id) IS NOT TRUE
 OR a.contract IS DISTINCT FROM private.lf_fact_producer_contract_v1('ci_wait_age_seconds')
 OR a.revision_sha256 IS DISTINCT FROM private.lf_component_revision_digest_v1('FACT_PRODUCER','ci_wait_age_seconds',a.contract,a.implementation)
 THEN RETURN NULL; END IF;
 f:=private.lf_component_resolve_pins_v1('FACT_PRODUCER',
    jsonb_build_object('execution_id',p_execution_id,'step_id',p_step_id,'run_id',p_run_id),
    jsonb_build_object('ci_wait_age_seconds',a.activation_id));
 IF f->>'schema_version' IS DISTINCT FROM 'LF_CI_WAIT_AGE_V1' THEN RETURN NULL; END IF;
 RETURN f||jsonb_build_object('resolver_ref','FACT_PRODUCER/ci_wait_age_seconds/'||a.revision_sha256,
   'activation_id',a.activation_id);
END $fn$;

CREATE OR REPLACE FUNCTION private.lf_d06_ci_observation_readback_v1(p_execution_id text, p_step_id text, p_server jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE ctx jsonb; obs jsonb; expected0 jsonb; verified0 boolean; state0 text; source0 text; wait_fact jsonb;
BEGIN
 obs:=p_server->'observation';
 ctx:=public.lf_d06_ci_context_v1(p_execution_id,p_step_id,p_server->>'run_id',
    CASE WHEN p_server->>'state'='VERIFIED' THEN
      CASE WHEN p_server ? 'successor_proof' THEN jsonb_build_object('observation',obs,'successor_proof',p_server->'successor_proof') ELSE obs END END);
 IF ctx->>'state'='NOT_APPLICABLE' THEN RETURN ctx;END IF;
 expected0:=(ctx->'subject')-'event';
 source0:=p_server->>'source';
 verified0:=coalesce(ctx->>'state'='READY' AND p_server->>'state'='VERIFIED'
   AND p_server->'verified'='true'::jsonb AND source0 IN ('SERVER_GITHUB_PUBLIC','SERVER_BROKER_V2_INSTALLATION_READER')
   AND ctx->'g05_verified'='true'::jsonb AND ctx->'subject_verified'='true'::jsonb
   AND p_server->'expected_subject'=expected0,false);
 state0:=CASE WHEN verified0 THEN 'VERIFIED' WHEN ctx->>'state'='REJECTED' OR p_server->>'state' IN ('REJECTED','VERIFIED')
   THEN 'REJECTED' ELSE 'UNAVAILABLE' END;
 wait_fact:=private.lf_d06_ci_wait_fact_v1(p_execution_id,p_step_id,coalesce(ctx#>>'{subject,run_id}',ctx->>'run_id'));
 RETURN jsonb_build_object('state',state0,'verified',verified0,'source',source0,
   'code',CASE WHEN verified0 THEN NULL ELSE coalesce(ctx->>'code',p_server->>'code','CI_READER_UNAVAILABLE') END,
   'run_id',coalesce(ctx#>>'{subject,run_id}',ctx->>'run_id',p_server->>'run_id'),
   'expected_subject',CASE WHEN verified0 THEN expected0 WHEN ctx->>'state'='READY' AND expected0->>'run_attempt' IS NOT NULL THEN expected0 END,
   'observation',CASE WHEN verified0 THEN obs END,'g05_verified',coalesce(ctx->'g05_verified','false'::jsonb),
   'deadline',coalesce(ctx->'deadline',to_jsonb(clock_timestamp())),'stall_after_seconds',ctx->'stall_after_seconds',
   'failure_streak',coalesce((ctx->>'failure_streak')::integer,0),
   'report_source',CASE WHEN verified0 THEN p_server->'report_source' END,
   'source_refs',coalesce(p_server->'source_refs','[]'::jsonb),'read_failures',coalesce(p_server->'read_failures','[]'::jsonb),
   'effect_authority',false)||CASE WHEN ctx ? 'successor' THEN jsonb_build_object('successor',ctx->'successor') ELSE '{}'::jsonb END
 ||CASE WHEN wait_fact IS NOT NULL THEN jsonb_build_object('wait_fact',wait_fact) ELSE '{}'::jsonb END;
END $function$;
CREATE FUNCTION private.lf_d06_package_enforcement_v2(p_contexto jsonb, p_observation jsonb, p_expected_subject jsonb, p_at timestamp with time zone, p_wait_until timestamp with time zone, p_wait_fact jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE pkg jsonb; item jsonb; detail0 jsonb; facts0 jsonb; projection jsonb; evaluated jsonb;
 selected0 jsonb:='[]'; shadow0 jsonb:='[]'; active0 jsonb:='[]'; failures0 jsonb:='[]';
 used0 text[]; code0 text; action0 text; effect0 text; temporal0 text; result0 text;
 decision0 text:='LEGACY'; core jsonb; n int:=0; unknown0 boolean:=false;
 metadata0 jsonb; g05_verified boolean:=false; subject_verified boolean:=false; resolver_bound boolean; wait_bound boolean; fact0 jsonb; has_block boolean:=false; has_correct boolean:=false; has_wait boolean:=false; has_permit boolean:=false;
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
   IF p_wait_fact->>'resolver_ref' LIKE 'FACT_PRODUCER/ci_wait_age_seconds/%' THEN
     -- NONTERMINAL uses exactly the original G05-bound run age (STALLED parity).
     -- UNDETERMINED uses the separately accredited server anchor, never caller time.
     fact0:=CASE WHEN subject_verified AND facts0->>'ci_observation_state' IN ('NONTERMINAL','TERMINAL_PASS','PASE_REJECTED') THEN facts0->'ci_run_age_seconds'
       WHEN facts0->>'ci_observation_state'='UNDETERMINED' THEN p_wait_fact#>'{resolved,ci_wait_age_seconds}' END;
     facts0:=facts0||jsonb_build_object('ci_wait_age_seconds',fact0);
   END IF;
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
       wait_bound:=false;
       SELECT coalesce(bool_and(EXISTS(
         SELECT 1 FROM jsonb_array_elements(coalesce(metadata0->'groups','[]')) g
          WHERE (CASE WHEN f='ci_wait_age_seconds' THEN
            (g->'fact_resolver_refs')->>f=p_wait_fact->>'resolver_ref' AND jsonb_typeof(fact0)='number'
            ELSE (g->'fact_resolver_refs')->>f='CALLER_EVIDENCE/ci-run-observation/v1/'||f END))),false)
       INTO resolver_bound FROM unnest(used0) f;
       wait_bound:=resolver_bound AND 'ci_wait_age_seconds'=ANY(used0);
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
         'digest',item->>'digest','applicability',temporal0,'result',result0,'effect',effect0,'code',code0,'action',action0)||
         CASE WHEN wait_bound THEN jsonb_build_object('fact_producer_ref',p_wait_fact->>'resolver_ref') ELSE '{}'::jsonb END);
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
 IF EXISTS(SELECT FROM jsonb_array_elements(selected0) s WHERE s ? 'fact_producer_ref') THEN
   core:=core||jsonb_build_object('wait_fact',p_wait_fact,'ci_wait_age_seconds',fact0);
 END IF;
 RETURN core||jsonb_build_object('receipt_sha256',encode(sha256(convert_to(core::text,'UTF8')),'hex'));
END $function$;
CREATE OR REPLACE FUNCTION private.lf_d06_transition_ci_v1(p_context jsonb, p_source jsonb, p_at timestamp with time zone, p_until timestamp with time zone, p_legacy text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE source_verified boolean; pkg jsonb; effective0 text; decision0 text; failures jsonb;
 due0 boolean; action0 text; code0 text; core jsonb; wait0 jsonb; repair0 jsonb;
 timeout_code text; timeout_action text; source_reason0 text; deadline0 timestamptz;
 streak0 integer; delay0 integer; raw_failures jsonb; trusted_applied jsonb; wait_fact jsonb;
BEGIN
 source_verified:=coalesce(p_source->'verified'='true'::jsonb,false);
 wait_fact:=CASE WHEN p_source#>>'{wait_fact,run_id}'=p_source->>'run_id' THEN p_source->'wait_fact' END;
 pkg:=private.lf_d06_package_enforcement_v2(p_context,
   CASE WHEN source_verified THEN p_source->'observation' END,
   CASE WHEN source_verified THEN p_source->'expected_subject' END,p_at,p_until,wait_fact);
 SELECT coalesce(jsonb_agg(v),'[]') INTO trusted_applied FROM jsonb_array_elements(pkg->'applied') v
 WHERE source_verified OR v ? 'fact_producer_ref';
 failures:=coalesce(pkg#>'{validation_report,failures}','[]'::jsonb);
 effective0:=pkg->>'decision';
 due0:=EXISTS(SELECT 1 FROM jsonb_array_elements(pkg->'selected_rules') v
   WHERE v->>'applicability' IN ('DUE','UNCLASSIFIED'));
 deadline0:=least(p_until,coalesce((p_source->>'deadline')::timestamptz,p_until));
 -- A valid pending observation wakes at the earlier of the carrier deadline
 -- and the Núcleo age boundary. The rule, not this transport, decides CI_STALLED.
 IF source_verified AND pkg#>>'{observation_projection,facts,ci_observation_state}'='NONTERMINAL'
  AND p_source->>'stall_after_seconds' IS NOT NULL THEN
  deadline0:=least(deadline0,(p_source#>>'{observation,created_at}')::timestamptz+
    make_interval(secs=>(p_source->>'stall_after_seconds')::integer));END IF;
 -- A bound wait observation cannot extend the pre-existing carrier deadline.
 IF pkg#>>'{observation_projection,facts,ci_observation_state}'='UNDETERMINED'
  AND pkg ? 'wait_fact' AND wait_fact->>'started_at' IS NOT NULL AND p_source->>'stall_after_seconds' IS NOT NULL THEN
  deadline0:=least(deadline0,(wait_fact->>'started_at')::timestamptz+
    make_interval(secs=>(p_source->>'stall_after_seconds')::integer)); END IF;
 streak0:=CASE WHEN p_source->>'state'='UNAVAILABLE' THEN least(30,coalesce((p_source->>'failure_streak')::integer,0)+1) ELSE 0 END;
 -- Existing five-second dispatch polling; exponential backoff capped at 30 s.
 delay0:=CASE WHEN streak0>0 THEN least(30,5*(1<<least(streak0-1,3))) ELSE 5 END;
 source_reason0:=CASE WHEN source_verified THEN pkg#>>'{observation_projection,reason}' ELSE p_source->>'code' END;
 IF source_verified AND EXISTS(SELECT 1 FROM jsonb_array_elements(pkg->'applied') v WHERE v->>'code'='TIMEOUT_RETRY_CI_STALLED') THEN source_reason0:='CI_STALLED'; END IF;
 IF NOT source_verified AND (due0 OR effective0 IS DISTINCT FROM 'LEGACY') THEN
  -- A foreign/invalid observation is rejected; temporary read failures have
  -- an automatic next tick and a fixed expiration, not an accreditation loop.
  effective0:=CASE WHEN p_source->>'state'='REJECTED' OR p_at>=deadline0 OR EXISTS(SELECT FROM jsonb_array_elements(trusted_applied) x WHERE x->>'effect'='CORREGIR') THEN 'CORREGIR' ELSE 'ESPERAR' END;
  code0:=CASE WHEN p_source->>'state'='REJECTED' THEN 'TIMEOUT_RETRY_CI_OBSERVATION_INVALID'
    WHEN effective0='CORREGIR' THEN 'TIMEOUT_RETRY_CI_READER_EXHAUSTED' ELSE 'TIMEOUT_RETRY_CI_READER_RETRY' END;
 END IF;
 IF source_verified AND due0 AND pkg#>>'{observation_projection,reason}'='CI_TERMINAL_WITHOUT_PASE_VERDICT'
    AND effective0='ESPERAR' THEN
  effective0:='CORREGIR';code0:='TIMEOUT_RETRY_CI_OBSERVATION_INVALID';
 END IF;
 -- Point 11: no exhausted E5, including unclassified package, can return WAIT.
 IF effective0='ESPERAR' AND p_at>=deadline0 THEN
  effective0:='CORREGIR';code0:=coalesce(code0,'TIMEOUT_RETRY_CI_WAIT_EXPIRED');
 END IF;
 IF code0 IS NOT NULL THEN
  SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=code0;
  failures:=failures||jsonb_build_array(jsonb_build_object('domain','ci_observation','code',code0,'action',action0));
 END IF;
 -- Preserve every GitHub failure (jobs AND steps) as returned by the server.
 -- This is an Actions-derived report, not an invented original PASE report.
 IF source_verified AND jsonb_typeof(p_source#>'{observation,validation_report,failures}')='array' THEN
  raw_failures:=p_source#>'{observation,validation_report,failures}';
  failures:=failures||raw_failures;
 END IF;
 decision0:=CASE WHEN p_legacy='BLOCK' THEN 'BLOCK'
   WHEN effective0='BLOQUEAR' THEN 'BLOCK' WHEN effective0='ESPERAR' THEN 'WAIT'
   WHEN effective0='CORREGIR' THEN 'REPAIR' ELSE p_legacy END;
 timeout_code:=CASE WHEN p_source->>'state'='UNAVAILABLE' THEN 'TIMEOUT_RETRY_CI_READER_EXHAUSTED' ELSE 'TIMEOUT_RETRY_CI_WAIT_EXPIRED' END;
 SELECT accion INTO timeout_action FROM plataforma.nucleo_errores WHERE codigo=timeout_code;
 wait0:=CASE WHEN effective0='ESPERAR' THEN jsonb_build_object('until',deadline0,
    'retry_allowed',true,'next_action','RECONSULT_SAME_SUBJECT',
    'next_tick_at',least(deadline0,p_at+make_interval(secs=>delay0)),
    'backoff_seconds',delay0,'timeout_code',timeout_code,'timeout_action',timeout_action) END;
 repair0:=CASE WHEN effective0='CORREGIR' THEN jsonb_build_object('next_action','D07_CORRECT_SAME_CARRIER',
   'actions',coalesce((SELECT jsonb_agg(v) FROM jsonb_array_elements(trusted_applied||failures) v
      WHERE nullif(v->>'action','') IS NOT NULL),'[]'::jsonb),'effect_authority',false) END;
 core:=jsonb_build_object('schema_version','LF_D06_TRANSITION_CI_V1','package_digest',pkg->>'package_digest',
   'source_kind','CALLER_EVIDENCE','server_source',p_source->'source','source_verified',source_verified,'source_state',p_source->'state',
   'g05_verified',p_source->'g05_verified','requested_run_id',p_source->'run_id',
   'expected_subject',p_source->'expected_subject','deadline',deadline0,'failure_streak',streak0,
   'source_reason',source_reason0,'report_source',p_source->'report_source','source_refs',p_source->'source_refs','read_failures',p_source->'read_failures',
   'package_evaluation',pkg,'decision',effective0,'transition_decision',decision0,'legacy_decision',p_legacy,
   'legacy_gate_preserved',true,'applied',trusted_applied,
   'validation_report',jsonb_build_object('verdict',CASE WHEN jsonb_array_length(failures)>0 THEN 'FAIL' ELSE 'PASS' END,
     'failures',failures,'failure_count',jsonb_array_length(failures)),
   'wait',wait0,'repair',repair0,'terminal_response_allowed',false,'effect_authority',false);
 RETURN core||jsonb_build_object('receipt_sha256',private.lf_sha256_jsonb_v1(core));
END $function$;

REVOKE ALL ON FUNCTION private.lf_ci_wait_age_seconds_v1(text,text,text),
 private.lf_d06_ci_wait_fact_v1(text,text,text),
 private.lf_d06_package_enforcement_v2(jsonb,jsonb,jsonb,timestamptz,timestamptz,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
