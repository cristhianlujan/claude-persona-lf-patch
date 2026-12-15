-- Run only inside fresh PG17 transaction.
INSERT INTO saly.proyecto(codigo,nombre,fase,estado) VALUES('SALY-001','Synthetic SALY','TEST','TEST');
INSERT INTO saly.identity_elements(project_id,code,family,value_type,name,status)
SELECT p.id,x.code,'COLOR','COLOR',x.code,'ACTIVE' FROM saly.proyecto p CROSS JOIN
(VALUES ('color.brand.primary'),('color.action.primary.bg')) x(code);
INSERT INTO saly.identity_versions(element_id,version_number,value_json,approval_status,valid_from,approval_reference)
SELECT id,1,jsonb_build_object('value',CASE code WHEN 'color.brand.primary' THEN '#00C853' ELSE '#008200' END),'APPROVED',now()-interval '1 day','SYNTHETIC_TEST_ONLY' FROM saly.identity_elements;
INSERT INTO saly.identity_elements(project_id,code,family,value_type,name)
SELECT p.id,'candidate.saly_ds_v1.synthetic_'||g,'COLOR','COLOR','Synthetic '||g FROM saly.proyecto p CROSS JOIN generate_series(1,44) g;
INSERT INTO saly.identity_versions(element_id,version_number,value_json,approval_status)
SELECT id,1,'{"value":"#FFFFFF"}'::jsonb,'CANDIDATE' FROM saly.identity_elements WHERE code LIKE 'candidate.saly_ds_v1.%';
DO $seed$
DECLARE i int; ctx bigint; pid bigint;
BEGIN
 SELECT id INTO STRICT pid FROM saly.proyecto WHERE codigo='SALY-001';
 FOR i IN 1..6 LOOP
  INSERT INTO saly.creative_context_sets(project_id,code,version_label,mode,state,provenance)
  VALUES(pid,'SYNTHETIC_SEALED_'||i,'fixture','EXPLORE','DRAFT','SYNTHETIC_FIXTURE') RETURNING id INTO ctx;
  INSERT INTO saly.creative_context_tokens(context_set_id,identity_version_id,role,value_sha256)
  SELECT ctx,v.id,CASE WHEN e.code LIKE 'color.%' THEN 'OFFICIAL' ELSE 'EXISTING' END,encode(extensions.digest(v.value_json::text,'sha256'),'hex')
  FROM saly.identity_versions v JOIN saly.identity_elements e ON e.id=v.element_id
  ORDER BY CASE WHEN e.code LIKE 'color.%' THEN 0 ELSE 1 END,e.code LIMIT CASE WHEN i<=2 THEN 46 ELSE 45 END;
  UPDATE saly.creative_context_sets SET state='SEALED',sealed_at=now() WHERE id=ctx;
  INSERT INTO saly.creative_orders(project_id,code,request_key,title,requested_by,status,context_set_id)
  SELECT pid,'FIXTURE_'||i||'_'||j,'fixture-'||i||'-'||j,'Synthetic order','CI','PLANIFICADO',ctx
  FROM generate_series(1,CASE WHEN i<=3 THEN 5 ELSE 4 END) j;
 END LOOP;
 IF (SELECT count(*) FROM saly.creative_context_sets WHERE state='SEALED')<>6 OR
    (SELECT count(*) FROM saly.creative_context_tokens)<>272 OR
    (SELECT count(*) FROM saly.creative_orders)<>27 THEN
    RAISE EXCEPTION 'P5_FIXTURE_COUNTS_MISMATCH';
 END IF;
END $seed$;
