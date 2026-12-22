-- Rollback test for lf_saly_company_profile_v3 (run after the migration).
-- Every case runs inside one transaction that is rolled back; nothing persists.
\set ON_ERROR_STOP on
BEGIN;
DO $t$
DECLARE v jsonb; v_id bigint; q text[];
BEGIN
 v:=saly.company_profile_v1('SALY-001');
 -- T1: v3 is what a reader gets; v1 and v2 stay readable.
 IF v->>'version_label'<>'v3' OR saly.company_profile_v1('SALY-001','v1')->>'version_label'<>'v1'
 OR saly.company_profile_v1('SALY-001','v2')->>'version_label'<>'v2'
 THEN RAISE EXCEPTION 'T1_VERSIONS'; END IF;
 -- T2: the quoted phrases, which the pieces may not say, are exactly these three.
 SELECT array_agg(m[1] ORDER BY m[1]) INTO q
 FROM jsonb_array_elements(v#>'{fields,AFIRMACIONES_PROHIBIDAS}') s,
      regexp_matches(s->>'statement','«([^»]+)»','g') m;
 IF NOT (q @> ARRAY['sin intereses','sin trámites','Sin impactar tu flujo de caja'] AND cardinality(q)=3)
 THEN RAISE EXCEPTION 'T2_QUOTED %', q; END IF;
 -- T3: the rule still asks for desde and IGV.
 IF v#>>'{fields,AFIRMACIONES_PROHIBIDAS,6,statement}' NOT LIKE '%con la palabra desde e incluido IGV.%'
 THEN RAISE EXCEPTION 'T3_RULE'; END IF;
 -- T4: v3 is sealed.
 SELECT cp.id INTO v_id FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
  WHERE p.codigo='SALY-001' AND cp.version_label='v3';
 BEGIN UPDATE saly.company_profiles SET provenance='x' WHERE id=v_id; RAISE EXCEPTION 'T4_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'COMPANY_PROFILE_IMMUTABLE' THEN RAISE; END IF; END;
 RAISE NOTICE 'SALY_COMPANY_PROFILE_V3_ROLLBACK_PASS 4/4';
END $t$;
ROLLBACK;
