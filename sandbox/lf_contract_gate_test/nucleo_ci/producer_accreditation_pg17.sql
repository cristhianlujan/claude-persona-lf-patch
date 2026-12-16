-- Disposable PG17: execute after the exact migration's proposal prefix.
-- Conditional accreditation fixture. No provider receipt is fabricated.
DO $test$
DECLARE rule0 text; ver0 int; old0 jsonb; ref0 text; fact0 text; parts0 text[]; digest0 text;
 result0 jsonb; denied0 boolean:=false; c0 public.lf_operation_contracts%ROWTYPE;
 code0 text; allowed0 jsonb; sha0 text; resolver0 text;
BEGIN
 SELECT regla,version INTO STRICT rule0,ver0 FROM plataforma.nucleo_regla_versiones
 WHERE regla='VERSIONED_CONTRACT_BOUNDARY' AND estado='CANDIDATA';
 SELECT to_jsonb(v) INTO STRICT old0 FROM plataforma.nucleo_regla_versiones v
 WHERE v.regla=rule0 AND v.estado='PUBLICADA' AND v.vigente_hasta IS NULL;
 -- No additional accreditation contract: the source and binding still
 -- must be valid, but the extra accreditation dimension must not block.
 -- Evaluation alone neither publishes the rule nor grants an effect.
 result0:=plataforma.nucleo_regla_evaluar_v1(rule0,false);
 IF result0->>'decision' IS NULL OR EXISTS(
   SELECT 1 FROM jsonb_array_elements(coalesce(result0->'motivos','[]'::jsonb)) x
   WHERE x->>'dimension'='PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION')
 THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_UNDECLARED_REQUIREMENT_BLOCKED %',result0;END IF;

 -- Negative fixture: reuse an existing resolver and actual due source, but
 -- declare a producer permanently tied to a single consumer. This must
 -- fail the scope check even before a runtime receipt is considered.
 SELECT f.fact,coalesce(m->'fact_resolver_refs',g->'fact_resolver_refs')->>f.fact
 INTO fact0,ref0
 FROM plataforma.nucleo_regla_versiones v
 CROSS JOIN LATERAL jsonb_array_elements(v.ficha#>'{aplicabilidad,groups}') g
 CROSS JOIN LATERAL jsonb_array_elements(g->'moments') m
 CROSS JOIN LATERAL jsonb_array_elements_text(g->'required_facts') f(fact)
 WHERE v.regla=rule0 AND v.version=ver0 AND m->>'disposition'='APPLICABLE_DUE'
 ORDER BY f.fact LIMIT 1;
 parts0:=regexp_match(ref0,'^supabase://([a-z_][a-z0-9_]*)/([a-z_][a-z0-9_]*)#resolved/([a-zA-Z0-9_]+)$');
 SELECT encode(sha256(convert_to(pg_get_functiondef(f.oid),'UTF8')),'hex') INTO STRICT digest0
 FROM pg_proc f JOIN pg_namespace ns ON ns.oid=f.pronamespace
 WHERE f.prokind='f' AND ns.nspname=parts0[1] AND f.proname=parts0[2];
 SELECT * INTO STRICT c0 FROM public.lf_operation_contracts
 WHERE status='ACTIVE_ENFORCEMENT' ORDER BY operation_code,contract_code LIMIT 1;
 SELECT resolver_id INTO STRICT resolver0 FROM private.lf_evidence_resolver_registry_v1
 WHERE active AND provider='SUPABASE' AND trust_level='TRUSTED_PROVIDER_BOUND';
 code0:='ISOLATED_SCOPE_NEGATIVE_'||gen_random_uuid()::text;
 allowed0:=jsonb_build_object('producer_accreditation',jsonb_build_object(
   'consumer_operation_scope',c0.operation_code,'requires_authorized_consumer_scope',true,
   'resolver_id',resolver0,'fact_resolver_definitions',jsonb_build_object(ref0,digest0)));
 sha0:=private.lf_sha256_jsonb_v1(jsonb_build_object('operation_code',c0.operation_code,
   'contract_code',code0,'contract_path',c0.contract_path,'allowed',allowed0,'blocked',c0.blocked,
   'required_before_write',c0.required_before_write,'required_after_write',c0.required_after_write));
 INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_path,contract_sha,
  allowed,blocked,required_before_write,required_after_write,status,created_by_execution_id)
 VALUES(c0.operation_code,code0,c0.contract_path,sha0,allowed0,c0.blocked,
  c0.required_before_write,c0.required_after_write,'ACTIVE_ENFORCEMENT',c0.created_by_execution_id);
 result0:=plataforma.nucleo_regla_promover_v1(rule0,NULL);
 IF result0->>'resultado' IS DISTINCT FROM 'BLOQUEADA'
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(result0->'motivos') x
   CROSS JOIN LATERAL jsonb_array_elements(coalesce(x->'gaps','[]'::jsonb)) gap
   WHERE x->>'dimension'='PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION'
     AND gap->>'reason'='PRODUCER_ACCREDITATION_SCOPE_UNVERIFIED' AND gap->>'resolver_ref'=ref0)
 THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_FIXED_SCOPE_NOT_BLOCKED';END IF;
 BEGIN
  PERFORM plataforma.nucleo_version_publicar_v1(rule0,ver0);
 EXCEPTION WHEN OTHERS THEN
  denied0:=SQLERRM='PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION';
 END;
 IF NOT denied0 THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_DIRECT_PUBLICATION_NOT_BLOCKED';END IF;
 -- A wildcard declaration alone must not turn a source reference into
 -- operational accreditation. No positive proof is inserted by this test.
 allowed0:=jsonb_set(allowed0,'{producer_accreditation,consumer_operation_scope}','"*"'::jsonb);
 sha0:=private.lf_sha256_jsonb_v1(jsonb_build_object('operation_code',c0.operation_code,
   'contract_code',code0,'contract_path',c0.contract_path,'allowed',allowed0,'blocked',c0.blocked,
   'required_before_write',c0.required_before_write,'required_after_write',c0.required_after_write));
 UPDATE public.lf_operation_contracts SET allowed=allowed0,contract_sha=sha0
 WHERE operation_code=c0.operation_code AND contract_code=code0;
 result0:=plataforma.nucleo_regla_promover_v1(rule0,NULL);
 IF result0->>'resultado' IS DISTINCT FROM 'BLOQUEADA'
 OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(result0->'motivos') x
   CROSS JOIN LATERAL jsonb_array_elements(coalesce(x->'gaps','[]'::jsonb)) gap
   WHERE x->>'dimension'='PRODUCER_ACCREDITATION_BEFORE_OFFICIALIZATION'
     AND gap->>'reason'='PRODUCER_ACCREDITATION_RUNTIME_EVIDENCE_UNVERIFIED' AND gap->>'resolver_ref'=ref0)
 THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_DECLARATION_ONLY_NOT_BLOCKED';END IF;
 IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones v
  WHERE v.regla=rule0 AND v.version=ver0 AND v.estado='CANDIDATA')
 OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones v WHERE v.regla=rule0 AND to_jsonb(v)=old0)
 THEN RAISE EXCEPTION 'PRODUCER_ACCREDITATION_PREDECESSOR_DRIFT';END IF;
 RAISE NOTICE 'PRODUCER_ACCREDITATION_CONDITIONAL_PASS undeclared=NOT_REQUIRED fixed_scope=BLOCKED declaration_only=BLOCKED direct_publish=BLOCKED';
END $test$;
ROLLBACK;
