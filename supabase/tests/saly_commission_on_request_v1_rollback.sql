-- Rollback test for lf_saly_commission_on_request_v1 (run after the migration).
-- Every case runs inside one transaction that is rolled back; nothing persists.
\set ON_ERROR_STOP on
BEGIN;
DO $t$
DECLARE v jsonb; v_id bigint; q text[];
BEGIN
 v:=saly.company_profile_v1('SALY-001');
 -- T1: v4 is what a reader gets; v3 stays readable with its own rule.
 IF v->>'version_label'<>'v4'
 OR saly.company_profile_v1('SALY-001','v3')#>>'{fields,AFIRMACIONES_PROHIBIDAS,6,statement}' NOT LIKE '%los más baratos%'
 THEN RAISE EXCEPTION 'T1_VERSIONS'; END IF;
 -- T2: the quoted phrases, which the pieces may not say, are the same three as in v3.
 SELECT array_agg(m[1] ORDER BY m[1]) INTO q
 FROM jsonb_array_elements(v#>'{fields,AFIRMACIONES_PROHIBIDAS}') s,
      regexp_matches(s->>'statement','«([^»]+)»','g') m;
 IF NOT (q @> ARRAY['sin intereses','sin trámites','Sin impactar tu flujo de caja'] AND cardinality(q)=3)
 THEN RAISE EXCEPTION 'T2_QUOTED %', q; END IF;
 -- T3: the amount belongs to the price piece alone; the claim still serves both kinds.
 IF NOT EXISTS (SELECT 1 FROM saly.commercial_rules WHERE rule_code='MOSTRAR_COMISION_CON_IGV'
      AND status='ACTIVE' AND applies_when=ARRAY['PIEZA_DE_PRECIO'])
 OR NOT EXISTS (SELECT 1 FROM saly.commercial_rules WHERE rule_code='COMISION_MAS_BAJA'
      AND status='ACTIVE' AND applies_when=ARRAY['PIEZA_DE_PRECIO','CONCEPTO_MAS_BARATOS'])
 THEN RAISE EXCEPTION 'T3_RULES'; END IF;
 -- T4: v4 is sealed.
 SELECT cp.id INTO v_id FROM saly.company_profiles cp JOIN saly.proyecto p ON p.id=cp.project_id
  WHERE p.codigo='SALY-001' AND cp.version_label='v4';
 BEGIN UPDATE saly.company_profiles SET provenance='x' WHERE id=v_id; RAISE EXCEPTION 'T4_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'COMPANY_PROFILE_IMMUTABLE' THEN RAISE; END IF; END;
 RAISE NOTICE 'SALY_COMMISSION_ON_REQUEST_ROLLBACK_PASS 4/4';
END $t$;
ROLLBACK;
