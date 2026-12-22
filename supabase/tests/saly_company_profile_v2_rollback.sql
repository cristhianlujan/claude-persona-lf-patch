-- Rollback test for lf_saly_company_profile_v2 (run after the migration).
-- Every case runs inside one transaction that is rolled back; nothing persists.
\set ON_ERROR_STOP on
BEGIN;
DO $t$
DECLARE v jsonb; v1 jsonb; v_id bigint;
BEGIN
 v:=saly.company_profile_v1('SALY-001'); v1:=saly.company_profile_v1('SALY-001','v1');
 -- T1: v2 is what a reader gets; v1 stays readable with its original text.
 IF v->>'version_label'<>'v2' OR v1#>>'{fields,PRODUCTO,13,statement}' NOT LIKE '%S/ 3,90%'
 THEN RAISE EXCEPTION 'T1_VERSIONS'; END IF;
 -- T2: no old amount or blanket ban remains; the partial schedule is stated.
 IF v::text LIKE '%3,90%' OR v::text LIKE '%6,90%' OR v::text LIKE '%mientras la tabla completa%'
 OR v#>>'{fields,PRODUCTO,13,statement}' NOT LIKE '%parcial%'
 OR v#>>'{fields,AFIRMACIONES_PROHIBIDAS,6,statement}' NOT LIKE '%incluido IGV%'
 THEN RAISE EXCEPTION 'T2_COMMISSION_TEXT'; END IF;
 -- T3: the one open question asks for the missing tiers.
 IF jsonb_array_length(v->'pending')<>1 OR v#>>'{pending,0,question}' NOT LIKE '%desde S/ 700%'
 THEN RAISE EXCEPTION 'T3_PENDING'; END IF;
 -- T4: v2 is sealed.
 SELECT cp.id INTO v_id FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
  WHERE p.codigo='SALY-001' AND cp.version_label='v2';
 BEGIN UPDATE saly.company_profiles SET provenance='x' WHERE id=v_id; RAISE EXCEPTION 'T4_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'COMPANY_PROFILE_IMMUTABLE' THEN RAISE; END IF; END;
 RAISE NOTICE 'SALY_COMPANY_PROFILE_V2_ROLLBACK_PASS 4/4';
END $t$;
ROLLBACK;
