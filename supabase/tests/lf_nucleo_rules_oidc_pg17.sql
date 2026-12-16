-- PG17 isolated, negative boundary and G05 only. No live effects.
BEGIN;
DO $test$
DECLARE p jsonb:='{"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","op":"proponer","regla":"R_P2_PROBE","expected_version":0,"expected_hash":null,"payload":{"codigo":"R_P2_PROBE"}}'; r jsonb; n int:=0;
BEGIN
 IF private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',p) IS NOT TRUE THEN RAISE EXCEPTION 'R_P2_G05_POSITIVE'; END IF;n:=n+1;
 IF private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',p||'{"authority":"forged"}') IS TRUE THEN RAISE EXCEPTION 'R_P2_G05_FORGED'; END IF;n:=n+1;
 r:=public.lf_nucleo_rule_governed_v1(p,p::text,encode(sha256(convert_to(p::text,'UTF8')),'hex'),'fake');
 IF r->>'outcome'<>'BLOCKED' OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r#>'{validation_report,failures}') x WHERE x->>'code'='NUCLEO_OIDC_SIGNATURE_INVALID') THEN RAISE EXCEPTION 'R_P2_UNSIGNED'; END IF;n:=n+1;
 r:=public.lf_nucleo_rule_governed_v1('{}','{}',repeat('0',64),'fake');
 IF (r#>>'{validation_report,failure_count}')::integer<5 THEN RAISE EXCEPTION 'R_P2_ALL_FAIL'; END IF;n:=n+1;
 IF has_function_privilege('anon','public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','EXECUTE') OR has_function_privilege('authenticated','public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','EXECUTE') OR NOT has_function_privilege('service_role','public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)','EXECUTE') THEN RAISE EXCEPTION 'R_P2_ACL'; END IF;n:=n+1;
 IF EXISTS(SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo='R_P2_PROBE') THEN RAISE EXCEPTION 'R_P2_UNAUTHORIZED_WRITE'; END IF;n:=n+1;
 RAISE NOTICE 'R_P2_PG17_NEGATIVE_PASS %/6',n;
END $test$;
ROLLBACK;
