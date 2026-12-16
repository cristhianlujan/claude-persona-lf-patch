-- PG17 isolated, actual RS256 verification and G05. No live effects.
BEGIN;
DO $test$
DECLARE signed0 text:=current_setting('lf.r_p2_valid'); r0 jsonb; p2 jsonb; digest0 text; before0 bigint; p jsonb:='{"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","op":"proponer","regla":"R_P2_PROBE","expected_version":0,"expected_hash":null,"payload":{"codigo":"R_P2_PROBE"}}'; r jsonb; n int:=0;
BEGIN
 IF private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',p) IS NOT TRUE THEN
  RAISE EXCEPTION 'R_P2_G05_POSITIVE registry=% required=%', (SELECT to_jsonb(x) FROM private.lf_typed_evidence_schema_registry_v3 x WHERE schema_version='LF_NUCLEO_RULE_REQUEST_V1'),(SELECT p ?& x.required_keys FROM private.lf_typed_evidence_schema_registry_v3 x WHERE schema_version='LF_NUCLEO_RULE_REQUEST_V1');
 END IF;n:=n+1;
 IF private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',p||'{"authority":"forged"}') IS TRUE THEN RAISE EXCEPTION 'R_P2_G05_FORGED'; END IF;n:=n+1;
 r:=public.lf_nucleo_rule_governed_v1(p,p::text,encode(sha256(convert_to(p::text,'UTF8')),'hex'),'fake');
 IF r->>'outcome'<>'BLOCKED' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{validation_report,failures}') x WHERE x->>'code'='NUCLEO_OIDC_SIGNATURE_INVALID') THEN RAISE EXCEPTION 'R_P2_UNSIGNED'; END IF;n:=n+1;
 r:=public.lf_nucleo_rule_governed_v1('{}','{}',repeat('0',64),'fake');
 IF (r#>>'{validation_report,failure_count}')::integer<5 THEN RAISE EXCEPTION 'R_P2_ALL_FAIL'; END IF;n:=n+1;
 IF has_function_privilege('anon','public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','EXECUTE') OR has_function_privilege('authenticated','public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','EXECUTE') OR NOT has_function_privilege('service_role','public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','EXECUTE') THEN RAISE EXCEPTION 'R_P2_ACL'; END IF;n:=n+1;
 IF EXISTS(SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo='R_P2_PROBE') THEN RAISE EXCEPTION 'R_P2_UNAUTHORIZED_WRITE'; END IF;n:=n+1;
 -- A genuine fixture RS256 token passes the actual cryptographic verifier and the
 -- exact claims policy. The proposal is deliberately incomplete: no rule effect.
 digest0:=encode(sha256(convert_to(p::text,'UTF8')),'hex');
 SELECT count(*) INTO before0 FROM public.lf_eventos;
 r:=public.lf_nucleo_rule_governed_v1(p,p::text,digest0,signed0);
 IF r->>'outcome' IS DISTINCT FROM 'OK' OR r#>>'{receipt,disposition}' IS DISTINCT FROM 'RECHAZADA'
    OR r#>>'{receipt,version}' IS DISTINCT FROM '0'
    OR private.fn_lf_typed_evidence_payload_valid_v3('nucleo-rule-governed-receipt/v1',r->'receipt') IS NOT TRUE
    OR r#>>'{receipt,identity,run_id}' IS DISTINCT FROM '999000001'
    OR r#>>'{receipt,request_sha256}' IS DISTINCT FROM digest0
    OR (SELECT count(*) FROM public.lf_eventos WHERE payload->'nucleo_receipt'=r->'receipt')<>1
    OR EXISTS(SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo='R_P2_PROBE') THEN
   RAISE EXCEPTION 'R_P2_SIGNED_ADMISSION %',r;
 END IF;n:=n+1;
 r0:=public.lf_nucleo_rule_governed_v1(p,p::text,digest0,signed0);
 IF r0->>'replayed' IS DISTINCT FROM 'true' OR r0->'receipt' IS DISTINCT FROM r->'receipt'
    OR (SELECT count(*) FROM public.lf_eventos)<>before0+1 THEN RAISE EXCEPTION 'R_P2_REPLAY %',r0; END IF;n:=n+1;
 p2:=p||jsonb_build_object('regla','R_P2_OTHER','payload',jsonb_build_object('codigo','R_P2_OTHER'));
 r0:=public.lf_nucleo_rule_governed_v1(p2,p2::text,encode(sha256(convert_to(p2::text,'UTF8')),'hex'),signed0);
 IF r0->>'code' IS DISTINCT FROM 'NUCLEO_OIDC_RUN_REPLAY_MISMATCH' THEN RAISE EXCEPTION 'R_P2_REPLAY_MISMATCH %',r0; END IF;n:=n+1;
 r0:=public.lf_nucleo_rule_governed_v1(p,p::text,digest0,current_setting('lf.r_p2_wrong_owner'));
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r0#>'{validation_report,failures}') x WHERE x->>'code'='NUCLEO_OIDC_OWNER_REQUIRED') THEN RAISE EXCEPTION 'R_P2_OWNER %',r0; END IF;n:=n+1;
 r0:=public.lf_nucleo_rule_governed_v1(p,p::text,digest0,current_setting('lf.r_p2_expired'));
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r0#>'{validation_report,failures}') x WHERE x->>'code'='NUCLEO_OIDC_CLOCK_INVALID') THEN RAISE EXCEPTION 'R_P2_EXPIRED %',r0; END IF;n:=n+1;
 p2:=p||jsonb_build_object('expected_version',1,'expected_hash',repeat('f',64));
 r0:=public.lf_nucleo_rule_governed_v1(p2,p2::text,encode(sha256(convert_to(p2::text,'UTF8')),'hex'),current_setting('lf.r_p2_other'));
 IF r0->>'code' IS DISTINCT FROM 'NUCLEO_REQUEST_PIN_STALE' OR (SELECT count(*) FROM public.lf_eventos)<>before0+1 THEN RAISE EXCEPTION 'R_P2_STALE %',r0; END IF;n:=n+1;
 IF n<>12 THEN RAISE EXCEPTION 'R_P2_COUNT'; END IF;
 RAISE NOTICE 'R_P2_PG17_PASS %/12',n;
END $test$;
ROLLBACK;
