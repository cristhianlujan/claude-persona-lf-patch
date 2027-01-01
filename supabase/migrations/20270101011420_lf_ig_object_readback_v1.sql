-- IG object readback. No registration, activation, changes to screens or table writes.
DO $guard$
DECLARE
 f regprocedure := 'private.lf_capability_interface_discovery_v1(jsonb)'::regprocedure;
 current_sha text := encode(sha256(convert_to(pg_get_functiondef(f),'UTF8')),'hex');
BEGIN
 IF current_sha <> 'a39d4516f98510363ec5034409d06707b0c2551892b17ff5d7e875b4248743ed'
 OR to_regprocedure('public.fn_input_governance_execute(jsonb,text,uuid)') IS NOT NULL OR to_regprocedure('public.fn_input_governance_curator_materialize_v1(jsonb,text,uuid)') IS NOT NULL OR to_regprocedure('public.fn_input_governance_validator_commit_v1(jsonb,text,uuid,jsonb)') IS NOT NULL THEN
   RAISE EXCEPTION 'IG_OBJECT_BASELINE_DRIFT';
 END IF;
 EXECUTE replace(pg_get_functiondef(f),$before$    || CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('need',q.need) ELSE '{}'::jsonb END END,$before$,$after$    || CASE WHEN q.need IS NOT NULL THEN jsonb_build_object('need',q.need)
            WHEN q.interface_code='INPUT_GOVERNANCE_OBJECT_V1' AND EXISTS (SELECT 1 FROM records)
              THEN jsonb_build_object('matched_requirement',jsonb_build_object(
                   'interface_code',q.interface_code,'contract_sha256',q.contract_sha256))
            ELSE '{}'::jsonb END END,$after$);
END $guard$;

CREATE FUNCTION public.fn_input_governance_execute(p_objeto jsonb,p_consumer text,p_ticket uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
 x text:=p_objeto->>'execution_id';
 doc jsonb; resp jsonb; sig jsonb; err text;
 result jsonb:=jsonb_build_object('objeto',p_objeto,'consumer',p_consumer,'continuation_allowed',false);
BEGIN
 IF p_consumer IS DISTINCT FROM 'RULE_REVIEW' OR jsonb_typeof(p_objeto) IS DISTINCT FROM 'object'
 OR (p_objeto->>'tipo' IN ('MODULE','PROCESS','FLOW','API') AND p_objeto->>'instancia' IN ('lf_ops','saly','plataforma')
 AND p_objeto->>'sha256' ~ '^[a-f0-9]{64}$') IS NOT TRUE THEN
   RAISE EXCEPTION 'INVALID_OBJECT_SCOPE';
 END IF;
 IF p_objeto - ARRAY['execution_id','instancia','tipo','codigo','alcance_ref','sha256'] <> '{}'::jsonb
 OR EXISTS (SELECT FROM unnest(ARRAY['execution_id','instancia','tipo','codigo','alcance_ref','sha256']) k
 WHERE jsonb_typeof(p_objeto->k) IS DISTINCT FROM 'string' OR nullif(btrim(p_objeto->>k),'') IS NULL)
 THEN RAISE EXCEPTION 'INVALID_OBJECT_IDENTITY'; END IF;
 SELECT child.checkpoint_payload->'ig_source' INTO doc
 FROM private.lf_profile_skill_runtime_ticket_v1 t
 JOIN public.lf_operation_execution parent ON parent.execution_id=t.execution_id
 JOIN public.lf_operation_execution child ON child.execution_id=x AND child.created_by_execution_id=t.execution_id
 JOIN public.lf_skill_catalog_v1 s ON s.skill_code=t.skill_code AND s.runtime_slug=t.runtime_slug
 WHERE t.ticket_id=p_ticket AND t.skill_code='INPUT_GOVERNANCE_CONTEXT_PACK'
 AND t.runtime_slug='input-governance-agent-v1' AND s.status='READY' AND s.effect='READ_ONLY'
 AND t.request_body=jsonb_build_object('objeto',p_objeto,'consumer',p_consumer)
 AND t.consumed_by='LF_PROFILES_GOVERNANCE_CALLER_V1'
 AND t.consumed_at BETWEEN t.issued_at AND clock_timestamp() AND t.expires_at>clock_timestamp()
 AND t.consumed_at>clock_timestamp()-interval '5 minutes'
 AND parent.status='IN_PROGRESS' AND parent.operation_code='EJECUCION_PERFIL_LF' AND parent.target_type='PERFIL'
 AND child.operation_code='EJECUCION_INPUT_GOVERNANCE_LF' AND child.status='IN_PROGRESS'
 AND child.manifest->'ig_subject'=p_objeto;
 IF NOT FOUND THEN RAISE EXCEPTION 'IG_OBJECT_TICKET_INVALID'; END IF;
 sig:=jsonb_build_object('interface_code','INPUT_GOVERNANCE_OBJECT_V1','contract_sha256','ab68031db46356dfee1d8ca0edd834b1b60ecfacd27ec3e6da441ba7355bd8b6');
 resp:=private.lf_capability_interface_discovery_v1(sig||jsonb_build_object(
 'schema_version','LF_CAPABILITY_INTERFACE_QUERY_V1','mode','PINNED','execution_id',x));
 IF (resp->>'state'='PRESENT' AND resp#>'{context,matched_requirement}'=sig
 AND resp#>>'{context,execution_id}'=x AND resp#>>'{context,consumer_scope}'='OPERATION/EJECUCION_INPUT_GOVERNANCE_LF'
 AND jsonb_array_length(resp->'records')=1 AND resp#>>'{records,0,capability_code}'='INPUT_GOVERNANCE') IS NOT TRUE THEN
 err:='INTERFACE_NOT_BOUND';
 ELSIF public.lf_qualification_current_v1('CAPABILITY','INPUT_GOVERNANCE',
          resp#>>'{records,0,manifest_sha256}') IS NOT TRUE THEN err:='IG_QUALIFICATION_REQUIRED';
 ELSIF doc IS NULL OR (doc @> (p_objeto-'execution_id')) IS NOT TRUE
 OR (private.lf_execution_pin_current_v1(x,'ARTIFACT','ig_source')).pin_sha256
 IS DISTINCT FROM encode(sha256(convert_to(doc::text,'UTF8')),'hex') THEN err:='SOURCE_PIN_DRIFT';
 END IF;
 IF err IS NOT NULL THEN RETURN result||jsonb_build_object('status','BLOCKED','failures',jsonb_build_array(err)); END IF;
 RETURN result||jsonb_build_object('status','OBJECT_REVIEW_REQUIRED','snapshot',doc,
 'revision',resp#>>'{records,0,manifest_sha256}');
END $$;

CREATE FUNCTION public.fn_input_governance_curator_materialize_v1(p_objeto jsonb,p_consumer text,p_ticket uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
 s jsonb:=public.fn_input_governance_execute(p_objeto,p_consumer,p_ticket);
 d jsonb:=s->'snapshot'; errs text[]:='{}'; k text;
BEGIN
 IF s->>'status'<>'OBJECT_REVIEW_REQUIRED' THEN RETURN s; END IF;
 IF d->'vigente' IS DISTINCT FROM 'true'::jsonb THEN errs:=array_append(errs,'CURRENTNESS_MISSING'); END IF;
 IF jsonb_typeof(d->'version') IS DISTINCT FROM 'number' OR d->>'version' !~ '^[1-9][0-9]*$'
 OR (d->>'fuente_ref' ~ '^(supabase|github)://[^[:space:]]+$') IS NOT TRUE THEN
 errs:=array_append(errs,'SOURCE_UNATTESTED'); END IF;
 FOREACH k IN ARRAY ARRAY['entradas','salidas','dependencias','brechas'] LOOP
 IF jsonb_typeof(d->k) IS DISTINCT FROM 'array' THEN errs:=array_append(errs,'INVALID_'||upper(k));
 ELSIF (k IN ('entradas','salidas') AND d->k='[]'::jsonb)
 OR EXISTS (SELECT FROM jsonb_array_elements(d->k) v WHERE jsonb_typeof(v)<>'string' OR btrim(v#>>'{}')='')
 OR (k='brechas' AND d->k<>'[]'::jsonb) THEN errs:=array_append(errs,'REVIEW_'||upper(k)); END IF;
 END LOOP;
 RETURN (s-'snapshot')||jsonb_build_object('status','PROPOSED','propuesta',jsonb_build_object(
 'objeto',p_objeto,'revision',s->'revision','snapshot_sha256',encode(sha256(convert_to(d::text,'UTF8')),'hex'),
 'ticket_sha256',encode(sha256(convert_to(p_ticket::text,'UTF8')),'hex'),'failures',errs));
END $$;

CREATE FUNCTION public.fn_input_governance_validator_commit_v1(p_objeto jsonb,p_consumer text,p_ticket uuid,p_propuesta jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
 fresh jsonb:=public.fn_input_governance_curator_materialize_v1(p_objeto,p_consumer,p_ticket);
 outdoc jsonb; errors jsonb; decision text;
BEGIN
 IF fresh->>'status'='BLOCKED' THEN errors:=fresh->'failures'; decision:='BLOCKED';
 ELSIF fresh->'propuesta' IS DISTINCT FROM p_propuesta THEN
 errors:='["STALE_OR_FOREIGN_HANDOFF"]'; decision:='INTERNAL_REMEDIATION_REQUIRED';
 ELSE
 errors:=fresh#>'{propuesta,failures}';
 decision:=CASE WHEN errors='[]' THEN 'VALIDATED' ELSE 'BLOCKED' END;
 END IF;
 outdoc:=jsonb_build_object('status',decision,'consumer',p_consumer,'objeto',p_objeto,
 'continuation_allowed',false,'failures',errors,'effect_authority',false);
 RETURN outdoc||jsonb_build_object('receipt_sha256',encode(sha256(convert_to(
 jsonb_build_array(outdoc,fresh->'propuesta')::text,'UTF8')),'hex'));
END $$;
REVOKE ALL ON FUNCTION public.fn_input_governance_execute(jsonb,text,uuid),
 public.fn_input_governance_curator_materialize_v1(jsonb,text,uuid),
 public.fn_input_governance_validator_commit_v1(jsonb,text,uuid,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.fn_input_governance_execute(jsonb,text,uuid),
 public.fn_input_governance_curator_materialize_v1(jsonb,text,uuid),
 public.fn_input_governance_validator_commit_v1(jsonb,text,uuid,jsonb) TO service_role;

DO $verify$
DECLARE
 f regprocedure;
BEGIN
 FOREACH f IN ARRAY ARRAY['public.fn_input_governance_execute(jsonb,text,uuid)'::regprocedure,'public.fn_input_governance_curator_materialize_v1(jsonb,text,uuid)'::regprocedure,'public.fn_input_governance_validator_commit_v1(jsonb,text,uuid,jsonb)'::regprocedure] LOOP
   IF has_function_privilege('anon',f,'EXECUTE') OR has_function_privilege('authenticated',f,'EXECUTE')
      OR NOT has_function_privilege('service_role',f,'EXECUTE') THEN
     RAISE EXCEPTION 'IG_OBJECT_GRANT_DRIFT';
   END IF;
 END LOOP;
 IF encode(sha256(convert_to(pg_get_functiondef('private.lf_capability_interface_discovery_v1(jsonb)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM '29f3f91bf2c5c5dec6d896ec736db4a6abc40a27e856264482ae05e109ab373e' THEN RAISE EXCEPTION 'IG_OBJECT_READBACK_DRIFT'; END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('public.fn_input_governance_execute(jsonb,text,uuid)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM 'ff98999f877c20e7ff048d304d75495fbce7b8031f7a3d913b50cb7125f73aee' THEN RAISE EXCEPTION 'IG_OBJECT_READBACK_DRIFT'; END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('public.fn_input_governance_curator_materialize_v1(jsonb,text,uuid)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM 'c83e2e9722753c598a6acf523577f20e9eb41bab06af459a5b76b0e695d50be4' THEN RAISE EXCEPTION 'IG_OBJECT_READBACK_DRIFT'; END IF;
 IF encode(sha256(convert_to(pg_get_functiondef('public.fn_input_governance_validator_commit_v1(jsonb,text,uuid,jsonb)'::regprocedure),'UTF8')),'hex') IS DISTINCT FROM '16d0dafcf7612c62f71020b2e2f48772dd539371f8f96de78cdf70f94f8db320' THEN RAISE EXCEPTION 'IG_OBJECT_READBACK_DRIFT'; END IF;
END $verify$;
