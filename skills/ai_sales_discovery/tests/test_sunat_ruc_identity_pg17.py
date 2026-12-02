#!/usr/bin/env python3
"""Exact view DDL, synthetic PG17 isolated database; no production credentials."""
import os
from pathlib import Path
import subprocess
ROOT=Path(__file__).resolve().parents[3]
def sql(s):
    return subprocess.run(['psql','-X','-v','ON_ERROR_STOP=1','-Atqc',s],check=True,
                          capture_output=True,text=True,timeout=30).stdout.strip()
def main():
    sql("""CREATE SCHEMA saly;
    CREATE TABLE saly.ventas_hallazgos(id uuid PRIMARY KEY, ingesta_id uuid, evidencia_ref text,
      captura_empresarial jsonb,ruc_literal text,ruc_candidato text,derechos_verificados boolean);
    CREATE TABLE saly.ventas_discovery_ingestas(id uuid PRIMARY KEY,run_ref text,source_id text,
      source_version text,actualizada_en timestamptz,derechos_verificados boolean,estado text);
    CREATE TABLE saly.ventas_discovery_runs(run_ref text PRIMARY KEY,estado text,finished_at timestamptz);
    CREATE TABLE public.lf_operation_execution(execution_id text PRIMARY KEY,status text,completed_at timestamptz);
    CREATE TABLE saly.ventas_sunat_comercial_v1(ruc text,razon_social text,nrotrab int,hallazgo_id uuid,ingesta_id uuid,run_ref text);""")
    writer=(ROOT/'supabase/migrations/20261121224500_lf_saly_ventas_sunat_writer_core_v1.sql').read_text()
    start=writer.index('CREATE FUNCTION saly.ventas_capture_canonical_v1')
    sql(writer[start:writer.index('$canonical$;',start)+len('$canonical$;')])
    paths=list((ROOT/'supabase/migrations').glob('*_lf_saly_sunat_ruc_consolidation_v1.sql'))
    assert len(paths)==1,paths
    m=paths[0].read_text()
    sql(m[m.index('CREATE VIEW saly.ventas_sunat_identidad_ruc_v1'):m.index('REVOKE ALL ON saly.ventas_sunat_identidad_ruc_v1')])
    sql("""INSERT INTO saly.ventas_discovery_runs VALUES ('closed','CERRADO','2026-11-27 UTC'),('held','HOLD',NULL),('bad','CERRADO','2026-11-27 UTC');
    INSERT INTO public.lf_operation_execution VALUES ('closed','COMPLETED','2026-11-27 UTC'),('held','IN_PROGRESS',NULL),('bad','IN_PROGRESS',NULL);
    INSERT INTO saly.ventas_discovery_ingestas SELECT gen_random_uuid(),run_ref,'PE-SUNAT-RUC',repeat('a',64)||'.'||repeat('b',64),now(),true,'VALIDADA' FROM saly.ventas_discovery_runs;
    WITH fixture(n,run_ref,geo,ruc_bad,hash_bad) AS (VALUES (1,'closed','110101',false,false),(2,'closed','110102',false,false),(3,'closed','110101',true,false),(4,'closed','110101',false,true),(5,'held','110101',false,false),(6,'bad','110101',false,false)),
    f AS (SELECT i.id ingesta_id, n, '20'||lpad(n::text,9,'0') ruc,geo,ruc_bad,hash_bad FROM fixture JOIN saly.ventas_discovery_ingestas i USING(run_ref)),
    c AS (SELECT *,jsonb_build_object('version','sunat.company.v1','source','SUNAT','normalized',jsonb_build_object('ruc',ruc,'razon_social','Fixture'),
      'observations',jsonb_build_object('monthly',jsonb_build_object('raw',jsonb_build_object('RUC',ruc,'UBIGEO','110101'),'evidence',jsonb_build_object('zip_sha256',repeat('a',64))),
      'reduced',jsonb_build_object('raw',jsonb_build_object('RUC',CASE WHEN ruc_bad THEN '20000009999' ELSE ruc END,'nombre','Fixture','ubigeo',geo),'evidence',jsonb_build_object('zip_sha256',repeat('b',64))))) capture FROM f)
    INSERT INTO saly.ventas_hallazgos SELECT gen_random_uuid(),ingesta_id,'fixture',jsonb_build_object('capture',capture,'capture_sha256',CASE WHEN hash_bad THEN repeat('0',64) ELSE encode(sha256(convert_to(saly.ventas_capture_canonical_v1(capture),'UTF8')),'hex') END),ruc,ruc,true FROM c;
    INSERT INTO saly.ventas_sunat_comercial_v1 SELECT h.ruc_candidato,'Fixture',50,h.id,i.id,i.run_ref FROM saly.ventas_hallazgos h JOIN saly.ventas_discovery_ingestas i ON i.id=h.ingesta_id;""")
    def row(n):
        return sql("SELECT estado_registral||':'||estado_ubicacion||':'||coalesce(ubigeo_concordante,'NULL') FROM saly.ventas_sunat_identidad_ruc_v1 WHERE ruc='20"+str(n).zfill(9)+"'")
    assert row(1)=='RUC_CONCORDANTE:CONCORDANTE:110101',row(1)
    assert row(2)=='RUC_CONCORDANTE:DISCREPANCIA:NULL',row(2)
    assert row(3)=='REVISAR_EVIDENCIA:PENDIENTE:NULL',row(3)
    assert row(4)=='REVISAR_EVIDENCIA:PENDIENTE:NULL',row(4)
    assert row(5)=='' and row(6)==''
    sql("""WITH dupe AS (INSERT INTO saly.ventas_hallazgos SELECT gen_random_uuid(),ingesta_id,evidencia_ref,captura_empresarial,ruc_literal,ruc_candidato,derechos_verificados FROM saly.ventas_hallazgos WHERE ruc_candidato='20000000001' RETURNING id,ingesta_id,ruc_candidato)
      INSERT INTO saly.ventas_sunat_comercial_v1 SELECT d.ruc_candidato,'Fixture',50,d.id,d.ingesta_id,'closed' FROM dupe d""")
    assert row(1)=='REVISAR_MULTIPLES_OBSERVACIONES:PENDIENTE:NULL',row(1)
    assert sql("SELECT observaciones||':'||jsonb_array_length(evidencias)||':'||(razon_social IS NULL)::text FROM saly.ventas_sunat_identidad_ruc_v1 WHERE ruc='20000000001'")=='2:2:true'
    assert sql('SELECT sum(observaciones) FROM saly.ventas_sunat_identidad_ruc_v1')=='5'
    print('PASS_SALY_RUC_CONCORDANCE_GEOGRAPHIC_CONFLICT_TAMPER_RUC_HOLD_INCOMPLETE_DUPLICATE_PG17')
if __name__=='__main__': main()
