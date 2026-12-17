-- Rollback test for 20261217060000_lf_saly_company_profile_v1.sql (run after the migration).
-- Every case runs inside one transaction that is rolled back; nothing persists.
\set ON_ERROR_STOP on
BEGIN;
DO $t$
DECLARE v jsonb; v_id bigint; v_lf bigint; ok boolean;
BEGIN
 -- 1. Seeded SALY v1 reads back with 7 stated fields and 5 questions.
 v:=saly.company_profile_v1('SALY-001');
 IF v->>'schema'<>'SALY_COMPANY_PROFILE_V1' OR v->>'version_label'<>'v1'
 OR jsonb_array_length(v->'pending')<>2 OR NOT (v->'fields' ? 'PRODUCTO') OR v->'fields' ? 'AFIRMACIONES_PERMITIDAS'
 OR v#>>'{fields,PRODUCTO,0,source}'<>'Dictado del propietario, 17/12/2026'
 OR v#>>'{fields,QUE_ES,0,source}'<>'saly.proyecto.objetivo'
 THEN RAISE EXCEPTION 'T1_SEED_READBACK'; END IF;
 SELECT id INTO v_id FROM saly.company_profiles WHERE version_label='v1';

 -- 2. A sealed version cannot change, lose fields or gain fields.
 BEGIN UPDATE saly.company_profiles SET provenance='x' WHERE id=v_id; RAISE EXCEPTION 'T2A_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'COMPANY_PROFILE_IMMUTABLE' THEN RAISE; END IF; END;
 BEGIN DELETE FROM saly.company_profile_fields WHERE profile_id=v_id; RAISE EXCEPTION 'T2B_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'COMPANY_PROFILE_FIELD_IMMUTABLE' THEN RAISE; END IF; END;
 BEGIN INSERT INTO saly.company_profile_fields(profile_id,field,ordinal,status,statement,source)
   VALUES (v_id,'TONO',2,'SOURCED','Otro tono.','prueba'); RAISE EXCEPTION 'T2C_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'COMPANY_PROFILE_NOT_DRAFT' THEN RAISE; END IF; END;
 BEGIN DELETE FROM saly.company_profiles WHERE id=v_id; RAISE EXCEPTION 'T2D_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'COMPANY_PROFILE_DELETE_FORBIDDEN' THEN RAISE; END IF; END;

 -- 3. A version cannot be sealed with a field missing.
 SELECT id INTO v_lf FROM saly.proyecto WHERE codigo='LF';
 INSERT INTO saly.company_profiles(project_id,version_label,provenance) VALUES (v_lf,'v1','prueba') RETURNING id INTO v_id;
 INSERT INTO saly.company_profile_fields(profile_id,field,ordinal,status,statement,source)
 VALUES (v_id,'QUE_ES',1,'SOURCED','Plataforma peruana de negociación de deuda castigada.','saly.proyecto.objetivo');
 BEGIN UPDATE saly.company_profiles SET state='SEALED' WHERE id=v_id; RAISE EXCEPTION 'T3_NOT_BLOCKED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'COMPANY_PROFILE_SEAL_INCOMPLETE' THEN RAISE; END IF; END;

 -- 4. A draft is never read; LF has no sealed profile yet.
 BEGIN PERFORM saly.company_profile_v1('LF'); RAISE EXCEPTION 'T4_DRAFT_READ';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'COMPANY_PROFILE_NOT_FOUND' THEN RAISE; END IF; END;

 -- 5. A pending row must carry a question and no statement; a stated row needs a source.
 ok:=false;
 BEGIN INSERT INTO saly.company_profile_fields(profile_id,field,ordinal,status,statement,pending_question)
   VALUES (v_id,'PRODUCTO',1,'PENDING','Hasta S/ 500','¿?');
 EXCEPTION WHEN check_violation THEN ok:=true; END;
 IF NOT ok THEN RAISE EXCEPTION 'T5A_PENDING_WITH_TEXT'; END IF;
 ok:=false;
 BEGIN INSERT INTO saly.company_profile_fields(profile_id,field,ordinal,status,statement)
   VALUES (v_id,'TONO',1,'SOURCED','Sin fuente.');
 EXCEPTION WHEN check_violation THEN ok:=true; END;
 IF NOT ok THEN RAISE EXCEPTION 'T5B_STATED_WITHOUT_SOURCE'; END IF;

 -- 6. A newer sealed SALY version wins; an older one stays readable by label.
 INSERT INTO saly.company_profiles(project_id,version_label,provenance)
 SELECT id,'v2','prueba v2' FROM saly.proyecto WHERE codigo='SALY-001' RETURNING id INTO v_id;
 INSERT INTO saly.company_profile_fields(profile_id,field,ordinal,status,statement,source,pending_question)
 SELECT v_id,field,ordinal,
        CASE WHEN field='AFIRMACIONES_PERMITIDAS' THEN 'CONFIRMED' ELSE status END,
        CASE WHEN field='AFIRMACIONES_PERMITIDAS' THEN 'Dato de prueba confirmado.' ELSE statement END,
        CASE WHEN field='AFIRMACIONES_PERMITIDAS' THEN 'PROPIETARIO (prueba)' ELSE source END,
        CASE WHEN field='AFIRMACIONES_PERMITIDAS' THEN NULL ELSE pending_question END
 FROM saly.company_profile_fields f JOIN saly.company_profiles p ON p.id=f.profile_id
 WHERE p.version_label='v1' AND p.project_id=(SELECT id FROM saly.proyecto WHERE codigo='SALY-001');
 UPDATE saly.company_profiles SET state='SEALED' WHERE id=v_id;
 v:=saly.company_profile_v1('SALY-001');
 IF v->>'version_label'<>'v2' OR jsonb_array_length(v->'pending')<>1
 OR v#>>'{fields,AFIRMACIONES_PERMITIDAS,0,status}'<>'CONFIRMED'
 OR saly.company_profile_v1('SALY-001','v1')->>'version_label'<>'v1'
 THEN RAISE EXCEPTION 'T6_LATEST_VERSION'; END IF;

 -- 7. Client roles cannot read the tables or call the function.
 IF has_table_privilege('anon','saly.company_profiles','SELECT')
 OR has_table_privilege('authenticated','saly.company_profile_fields','SELECT')
 OR has_function_privilege('anon','saly.company_profile_v1(text,text)','EXECUTE')
 THEN RAISE EXCEPTION 'T7_CLIENT_ACCESS'; END IF;
 RAISE NOTICE 'SALY_COMPANY_PROFILE_V1_ROLLBACK_PASS';
END $t$;
ROLLBACK;
