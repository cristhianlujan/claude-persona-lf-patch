"""Emit rollback-only PG17 tests of the actual policy and transition predicates."""
from pathlib import Path

base = Path(__file__).resolve().parents[3] / "supabase/migrations"
migration, = base.glob("*_lf_d06_gate2_enforcement_v1.sql")
sql = migration.read_text()
scope = sql.split("$scope$")[1]
gate = sql.split("$gate$")[1]
print("""
BEGIN;
CREATE TABLE public.lf_operation_contracts(operation_code text, allowed jsonb, status text, contract_sha text);
INSERT INTO public.lf_operation_contracts VALUES ('EJECUCION_PERFIL_LF',
 '{"lifecycle":{"recorder":{"mode":"ENFORCED","scope":"GATE2_OIDC","from":"2026-12-21T15:00Z",
 "previous":{"from":"2026-12-21T12:00Z","target":"pilot"}}}}','ACTIVE',repeat('a',64));
DO $test$
DECLARE
 v_execution record; e record; v_policy jsonb; v_enforce boolean;
 failures text[]:='{}'; rejected boolean:=false;
BEGIN
 FOR v_execution IN SELECT id, target_code, at_time::timestamptz AS created_at,
  CASE WHEN id=7 THEN 'other' ELSE 'EJECUCION_PERFIL_LF' END operation_code,
  jsonb_build_object('gate2_auto_materialized',g,'governed_caller_method',
   CASE WHEN oidc THEN 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1' ELSE 'direct' END) manifest,
  expected FROM (VALUES
   (1,'pilot','2026-12-21T11:59Z',true,true,false),
   (2,'pilot','2026-12-21T12:00Z',true,true,true),
   (3,'second','2026-12-21T14:59Z',true,true,false),
   (4,'second','2026-12-21T15:00Z',true,true,true),
   (5,'third','2026-12-22T15:00Z',true,false,false),
   (6,'third','2026-12-22T15:00Z',false,true,false),
   (7,'third','2026-12-22T15:00Z',true,true,false),
   (8,'future','2026-12-22T15:00Z',true,true,true),
   (9,'pilot','2026-12-22T15:00Z',true,true,true),
   (10,'absent','2026-12-22T15:00Z',null,true,false),
   (11,'broken','2026-12-22T15:00Z',true,true,false)
  ) t(id,target_code,at_time,g,oidc,expected) ORDER BY id LOOP
  v_enforce:=false;
  e:=v_execution;
  IF e.id=11 THEN UPDATE public.lf_operation_contracts SET allowed='{"lifecycle":{}}'; END IF;
  BEGIN
""" + scope + """
  end if;
  EXCEPTION WHEN raise_exception THEN
   IF e.id<>11 OR SQLERRM NOT LIKE 'Restore the qualified%' THEN RAISE; END IF;
   rejected:=true;
  END;
  IF v_enforce IS DISTINCT FROM e.expected OR
   (v_enforce AND (e.operation_code IS DISTINCT FROM 'EJECUCION_PERFIL_LF'
""" + gate + """
    )) THEN failures:=array_append(failures,'Review scope case '||e.id); END IF;
 END LOOP;
 IF NOT rejected THEN failures:=array_append(failures,'Reject missing recorder policy'); END IF;
 IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',failures; END IF;
END $test$;
ROLLBACK;
""")
