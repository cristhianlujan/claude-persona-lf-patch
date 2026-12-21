-- Rollback test for 20261221040000_lf_saly_client_companies_v1.sql (run after the migration).
-- Every case runs inside one transaction that is rolled back; nothing persists.
\set ON_ERROR_STOP on
BEGIN;
DO $t$
DECLARE v jsonb; v2 jsonb; v_id bigint; v_real bigint; v_sim bigint; ok boolean;
BEGIN
 -- 1. The simulated test client reads back complete, marked simulated, with a facts hash.
 v:=saly.client_company_v1('SALY-001','SIM-ALTO-HUARANGO');
 IF v->>'schema'<>'SALY_CLIENT_COMPANY_V1' OR v->>'data_kind'<>'SIMULATED' OR (v->>'is_simulated')::boolean IS NOT TRUE
 OR v#>>'{fields,NOMBRE_COMERCIAL,0,statement}'<>'Colegio Alto Huarango'
 OR v#>>'{fields,MODALIDAD_ADELANTO,0,status}'<>'SIMULATED'
 OR jsonb_array_length(v#>'{fields,SITUACION_DEL_PERSONAL}')<>5
 OR jsonb_array_length(v#>'{fields,CANAL_INTERNO}')<>4
 OR (SELECT count(*) FROM jsonb_object_keys(v->'fields'))<>26
 OR jsonb_array_length(v->'pending')<>0 OR length(v->>'facts_sha256')<>64
 OR (v->>'effect_authority')::boolean IS NOT FALSE
 THEN RAISE EXCEPTION 'T1_SEED_READBACK'; END IF;
 -- every seeded fact is SIMULATED
 IF EXISTS (SELECT 1 FROM saly.client_company_fields f JOIN saly.client_companies c ON c.id=f.client_id
            WHERE c.client_code='SIM-ALTO-HUARANGO' AND f.status<>'SIMULATED') THEN RAISE EXCEPTION 'T1B_NOT_ALL_SIMULATED'; END IF;

 -- 2. Same read twice gives the same hash (deterministic).
 v2:=saly.client_company_v1('SALY-001','SIM-ALTO-HUARANGO');
 IF v2->>'facts_sha256'<>v->>'facts_sha256' THEN RAISE EXCEPTION 'T2_NOT_DETERMINISTIC'; END IF;

 -- 3. A sealed client cannot change, lose or gain facts, or be deleted.
 SELECT id INTO v_sim FROM saly.client_companies WHERE client_code='SIM-ALTO-HUARANGO';
 BEGIN UPDATE saly.client_companies SET provenance='x' WHERE id=v_sim; RAISE EXCEPTION 'T3A_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'CLIENT_COMPANY_IMMUTABLE' THEN RAISE; END IF; END;
 BEGIN DELETE FROM saly.client_company_fields WHERE client_id=v_sim; RAISE EXCEPTION 'T3B_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'CLIENT_COMPANY_FIELD_IMMUTABLE' THEN RAISE; END IF; END;
 BEGIN INSERT INTO saly.client_company_fields(client_id,field,ordinal,status,statement,source)
   VALUES (v_sim,'HORARIO',2,'SIMULATED','Turno tarde','prueba'); RAISE EXCEPTION 'T3C_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'CLIENT_COMPANY_NOT_DRAFT' THEN RAISE; END IF; END;
 BEGIN DELETE FROM saly.client_companies WHERE id=v_sim; RAISE EXCEPTION 'T3D_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'CLIENT_COMPANY_DELETE_FORBIDDEN' THEN RAISE; END IF; END;

 -- 4. Invented data never enters a real client; a simulated client holds no "real" facts.
 INSERT INTO saly.client_companies(project_id,client_code,data_kind,version_label,provenance)
 SELECT id,'EMPRESA-REAL-PRUEBA','REAL','v1','prueba' FROM saly.proyecto WHERE codigo='SALY-001' RETURNING id INTO v_real;
 BEGIN INSERT INTO saly.client_company_fields(client_id,field,ordinal,status,statement,source)
   VALUES (v_real,'RUBRO',1,'SIMULATED','Colegio','prueba'); RAISE EXCEPTION 'T4A_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'CLIENT_COMPANY_DATA_KIND_MISMATCH' THEN RAISE; END IF; END;
 INSERT INTO saly.client_companies(project_id,client_code,data_kind,version_label,provenance)
 SELECT id,'SIM-OTRO','SIMULATED','v1','prueba' FROM saly.proyecto WHERE codigo='SALY-001' RETURNING id INTO v_id;
 BEGIN INSERT INTO saly.client_company_fields(client_id,field,ordinal,status,statement,source)
   VALUES (v_id,'RUBRO',1,'CONFIRMED','Colegio','prueba'); RAISE EXCEPTION 'T4B_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'CLIENT_COMPANY_DATA_KIND_MISMATCH' THEN RAISE; END IF; END;
 -- a simulated client must carry the SIM- prefix and a real one must not
 ok:=false;
 BEGIN INSERT INTO saly.client_companies(project_id,client_code,data_kind,version_label,provenance)
   SELECT id,'COLEGIO-X','SIMULATED','v1','prueba' FROM saly.proyecto WHERE codigo='SALY-001';
 EXCEPTION WHEN check_violation THEN ok:=true; END;
 IF NOT ok THEN RAISE EXCEPTION 'T4C_SIM_WITHOUT_PREFIX'; END IF;

 -- 5. A client cannot be sealed with a required fact missing; a draft is never read.
 INSERT INTO saly.client_company_fields(client_id,field,ordinal,status,statement,source)
 VALUES (v_real,'NOMBRE_COMERCIAL',1,'CONFIRMED','Empresa de prueba','prueba');
 BEGIN UPDATE saly.client_companies SET state='SEALED' WHERE id=v_real; RAISE EXCEPTION 'T5A_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'CLIENT_COMPANY_SEAL_INCOMPLETE' THEN RAISE; END IF; END;
 BEGIN PERFORM saly.client_company_v1('SALY-001','EMPRESA-REAL-PRUEBA'); RAISE EXCEPTION 'T5B_DRAFT_READ';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'CLIENT_COMPANY_NOT_FOUND' THEN RAISE; END IF; END;

 -- 6. A pending fact carries only a question; a stated fact needs a source; pending is read as a question.
 ok:=false;
 BEGIN INSERT INTO saly.client_company_fields(client_id,field,ordinal,status,statement,pending_question)
   VALUES (v_real,'MODALIDAD_ADELANTO',1,'PENDING','Quincenal','¿?');
 EXCEPTION WHEN check_violation THEN ok:=true; END;
 IF NOT ok THEN RAISE EXCEPTION 'T6A_PENDING_WITH_TEXT'; END IF;
 ok:=false;
 BEGIN INSERT INTO saly.client_company_fields(client_id,field,ordinal,status,statement)
   VALUES (v_real,'RUBRO',1,'CONFIRMED','Sin fuente');
 EXCEPTION WHEN check_violation THEN ok:=true; END;
 IF NOT ok THEN RAISE EXCEPTION 'T6B_STATED_WITHOUT_SOURCE'; END IF;
 INSERT INTO saly.client_company_fields(client_id,field,ordinal,status,statement,source,pending_question)
 SELECT v_real,f,1,CASE WHEN f='MODALIDAD_ADELANTO' THEN 'PENDING' ELSE 'CONFIRMED' END,
        CASE WHEN f='MODALIDAD_ADELANTO' THEN NULL ELSE 'dato' END,
        CASE WHEN f='MODALIDAD_ADELANTO' THEN NULL ELSE 'prueba' END,
        CASE WHEN f='MODALIDAD_ADELANTO' THEN '¿Qué modalidad eligió la empresa?' END
 FROM unnest(ARRAY['RUBRO','CIUDAD','PERSONAL_TOTAL','PERSONAL_PERFIL','CONVENIO_ESTADO','MODALIDAD_ADELANTO',
                   'FECHAS_DE_PAGO','LOGO','PERMISO_DE_MARCA','CANAL_INTERNO','CONTACTO','SITUACION_DEL_PERSONAL']) f;
 UPDATE saly.client_companies SET state='SEALED' WHERE id=v_real;
 v:=saly.client_company_v1('SALY-001','EMPRESA-REAL-PRUEBA');
 IF v->>'data_kind'<>'REAL' OR (v->>'is_simulated')::boolean OR jsonb_array_length(v->'pending')<>1
 OR v->'fields' ? 'MODALIDAD_ADELANTO' THEN RAISE EXCEPTION 'T6C_PENDING_READ'; END IF;

 -- 7. A newer sealed version wins; the older one stays readable by label.
 INSERT INTO saly.client_companies(project_id,client_code,data_kind,version_label,provenance)
 SELECT id,'SIM-ALTO-HUARANGO','SIMULATED','v2','prueba v2' FROM saly.proyecto WHERE codigo='SALY-001' RETURNING id INTO v_id;
 INSERT INTO saly.client_company_fields(client_id,field,ordinal,status,statement,source)
 SELECT v_id,field,ordinal,status,CASE WHEN field='MODALIDAD_ADELANTO' THEN 'Semanal' ELSE statement END,source
 FROM saly.client_company_fields WHERE client_id=v_sim;
 UPDATE saly.client_companies SET state='SEALED' WHERE id=v_id;
 IF saly.client_company_v1('SALY-001','SIM-ALTO-HUARANGO')#>>'{fields,MODALIDAD_ADELANTO,0,statement}'<>'Semanal'
 OR saly.client_company_v1('SALY-001','SIM-ALTO-HUARANGO','v1')#>>'{fields,MODALIDAD_ADELANTO,0,statement}'<>'Quincenal'
 THEN RAISE EXCEPTION 'T7_VERSIONING'; END IF;
 -- 8. Client roles get no access to the tables or the reader.
 IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN
  IF has_table_privilege('anon','saly.client_companies','SELECT') OR has_table_privilege('authenticated','saly.client_company_fields','SELECT')
  OR has_function_privilege('anon','saly.client_company_v1(text,text,text)','EXECUTE')
  OR has_function_privilege('authenticated','saly.client_company_v1(text,text,text)','EXECUTE')
  THEN RAISE EXCEPTION 'T8_CLIENT_ROLE_ACCESS'; END IF;
 END IF;
 IF NOT (SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='saly.client_companies'::regclass)
 THEN RAISE EXCEPTION 'T8_RLS_NOT_FORCED'; END IF;
 RAISE NOTICE 'SALY_CLIENT_COMPANIES_V1_ROLLBACK_OK 8/8';
END $t$;
ROLLBACK;
