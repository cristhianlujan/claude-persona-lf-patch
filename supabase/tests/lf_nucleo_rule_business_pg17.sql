-- Only synthetic rows in the disposable PG17 database. No Issue or Edge request.
BEGIN;
DO $r2$
DECLARE
 b text; p jsonb; req jsonb; r jsonb; cat jsonb; j jsonb; hp text; first0 jsonb;
 code0 text:='R2_PROBE'; k int:=0; n int:=0; token text; oldhash text;
BEGIN
 SELECT (v.ficha-'aplicabilidad')||jsonb_build_object('codigo',code0,'clave','r2_probe','tipo','NUEVA','alcance','ETAPA.ADMISION','modo','HEREDA','impacto','REVISAR','plazo_dias',14,'codigo_resultado','NUCLEO_EFECTO_INVALIDO',
  'origen',v.origen||jsonb_build_object('proponente','GPT'),
  'pruebas',(SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n) FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version))
 INTO p FROM plataforma.nucleo_regla_versiones v WHERE v.regla='ZERO_COST_ONLY' AND v.estado='PUBLICADA' AND v.vigente_hasta IS NULL;
 req:=jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','op','proponer','regla',code0,'expected_version',0,'expected_hash',NULL,'payload',p);
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),current_setting('lf.r_p2_valid'));
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'CANDIDATA' OR r#>>'{receipt,identity,negocio}' IS DISTINCT FROM 'plataforma' THEN RAISE EXCEPTION 'R2 legacy %',r; END IF;
 n:=n+1;
 req:=req||'{"negocio":"otro"}';
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),current_setting('lf.r_p2_other'));
 IF r#>>'{validation_report,failures,0,code}' IS DISTINCT FROM 'NUCLEO_BUSINESS_INVALID' OR r#>>'{validation_report,failures,0,action}' IS NULL THEN RAISE EXCEPTION 'R2 unknown %',r; END IF;
 n:=n+1;
 FOREACH b IN ARRAY ARRAY['saly','lf_ops'] LOOP
 cat:='{"nodos":[{"codigo":"R2_LAB","padre":"GLOBAL","nota":"Módulo sintético"}],
 "familias":[{"codigo":"R2_FAMILIA","dominio":"NEGOCIO","tipo":"NEGOCIO","origen":"NUEVA","estado":"ACTIVA","descripcion":"Familia de prueba sintética del módulo"}],
 "autoridades":[{"codigo":"R2-DEC","tipo":"DECISION_DUENO","descripcion":"Autoridad sintética de la prueba aislada"}],
 "hechos":[{"codigo":"r2_cantidad","tipo_dato":"text","unidad":"ninguna","descripcion":"Cantidad sintética de prueba"}],
 "vocabulario":[{"familia":"R2_FAMILIA","hecho":"r2_cantidad","origen":"CURADO"}],
 "casuisticas":[{"familia":"R2_FAMILIA","naturaleza":"DEFINICION","codigo":"R2_CERO","descripcion":"Respuesta negativa de prueba"}]}';
 cat:=jsonb_set(cat,'{nodos,0,padre}',CASE b WHEN 'saly' THEN saly.nucleo_param_valor_v1('NUCLEO.AMBITOS_BACKEND')::jsonb->0 ELSE lf_ops.nucleo_param_valor_v1('NUCLEO.AMBITOS_BACKEND')::jsonb->0 END);
 p:='{"tipo":"NUEVA","modo":"HEREDA","clase":"BACKEND","clave":"r2_probe","dueno":"PRODUCTO","codigo":"R2_PROBE","efecto":"CLASIFICAR","origen":{"tipo":"CHAT","ref":"pg17://original","solicitante":"SOLICITANTE"},"titulo":"Clasificación de una respuesta","alcance":"R2_LAB","familia":"R2_FAMILIA","impacto":"REVISAR","plazo_dias":14,"autoridad":"R2-DEC","condicion":{"op":"=","izq":{"hecho":"r2_cantidad"},"der":{"lit":"SI"}},"naturaleza":"DEFINICION","descripcion":"Una respuesta afirmativa da verdadero, la negativa da falso.",
 "pruebas":[{"casuistica":"VALOR_TIPICO","entrada":{"r2_cantidad":"SI"},"esperado":true},{"casuistica":"VALOR_BORDE","entrada":{"r2_cantidad":"NO"},"esperado":false},{"casuistica":"R2_CERO","entrada":{"r2_cantidad":"OTRA"},"esperado":false}]}';
 req:=jsonb_build_object('op','proponer','regla',code0,'expected_version',0,'expected_hash',NULL,'payload',p,'catalogo',cat);
 req:=jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','negocio',b,'reglas',jsonb_build_array('{}'::jsonb,jsonb_set(req,'{payload,pruebas}','[]'),req,jsonb_set(req,'{expected_version}','1')||jsonb_build_object('expected_hash',repeat('f',64))));
 k:=k+1; token:=current_setting('lf.r_p2_extra'||k);
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),token);
 IF r#>>'{results,0,result,action}' IS NULL OR r#>>'{results,0,receipt,op}' IS DISTINCT FROM 'rechazo_fila'
 OR r#>>'{results,1,result,validation_report,verdict}' IS DISTINCT FROM 'FAIL'
 OR r#>>'{results,2,result,validation_report,verdict}' IS DISTINCT FROM 'PASS'
 OR r#>>'{results,3,result,code}' IS DISTINCT FROM 'NUCLEO_REQUEST_PIN_STALE' OR r#>>'{results,2,receipt,disposition}' IS DISTINCT FROM 'CANDIDATA'
 OR r#>>'{results,2,receipt,identity,negocio}' IS DISTINCT FROM b THEN RAISE EXCEPTION 'R2 batch % %',b,r; END IF;
 n:=n+1; first0:=r;
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),token);
 IF r->>'replayed' IS DISTINCT FROM 'true' OR r#>'{results,2,receipt}' IS DISTINCT FROM first0#>'{results,2,receipt}' THEN RAISE EXCEPTION 'R2 replay %',r; END IF;
 n:=n+1;
 hp:=r#>>'{results,2,receipt,package_sha256}'; oldhash:=r#>>'{results,2,receipt,version_sha256}';
 p:=jsonb_set(p,'{origen,proponente}','"AUTOR_REAL"')||jsonb_build_object('descripcion','Clasifica la respuesta SI como positiva y NO como negativa.','tipo','REVISION','version_anterior',1,'hash_anterior',oldhash,'motivo_revision','Acreditar al proponente original');
 req:=jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','negocio',b,'reglas',jsonb_build_array(jsonb_build_object('op','proponer','regla',code0,'expected_version',1,'expected_hash',hp,'payload',p)));
 k:=k+1;
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),current_setting('lf.r_p2_extra'||k));
 IF r#>>'{results,0,receipt,version}' IS DISTINCT FROM '2' THEN RAISE EXCEPTION 'R2 revision %',r; END IF;
 n:=n+1; hp:=r#>>'{results,0,receipt,package_sha256}';
 SELECT jsonb_build_object('regla',code0,'hash_evaluado',hp,'veredicto','PASS','puntajes',jsonb_object_agg(codigo,jsonb_build_object('puntaje',1)),'juez','GPT','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,'llamadas_modelo',0,'evidencia_ref','pg17://synthetic-rubric-test-only') INTO j FROM
 (SELECT codigo FROM saly.nucleo_rubrica WHERE b='saly' AND estado='ACTIVO' UNION ALL SELECT codigo FROM lf_ops.nucleo_rubrica WHERE b='lf_ops' AND estado='ACTIVO') rub;
 req:=jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','negocio',b,'op','juzgar','regla',code0,'expected_version',2,'expected_hash',hp,'payload',j);
 k:=k+1;
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),current_setting('lf.r_p2_extra'||k));
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'JUICIO_REGISTRADO' THEN RAISE EXCEPTION 'R2 juicio %',r; END IF;
 n:=n+1;
 req:=req||'{"op":"promover","payload":{}}';
 k:=k+1;
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),current_setting('lf.r_p2_extra'||k));
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN RAISE EXCEPTION 'R2 promote %',r; END IF;
 n:=n+1;
 req:=req||'{"op":"deprecar","payload":{"autoridad":"R2-DEC","motivo":"Final de la prueba aislada"}}';
 k:=k+1;
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),current_setting('lf.r_p2_extra'||k));
 IF r#>>'{receipt,disposition}' IS DISTINCT FROM 'DEPRECADA' THEN RAISE EXCEPTION 'R2 deprecate %',r; END IF;
 n:=n+1;
 END LOOP;
 IF (SELECT count(*) FROM public.lf_eventos WHERE payload->>'producer'='NUCLEO_RULE_GOVERNED_OIDC_V1'
     AND payload->>'negocio' IN ('saly','lf_ops') AND payload#>>'{nucleo_receipt,identity,negocio}'=payload->>'negocio'
     AND payload#>>'{nucleo_receipt,regla}'=code0)<>14
 OR (SELECT count(*) FROM (
    SELECT version,origen FROM lf_ops.nucleo_regla_versiones WHERE regla=code0
    UNION ALL SELECT version,origen FROM saly.nucleo_regla_versiones WHERE regla=code0) v
    WHERE (version=1 AND NOT (origen ? 'proponente')) OR (version=2 AND origen->>'proponente'='AUTOR_REAL'))<>4
 THEN RAISE EXCEPTION 'R2 auditoría e historial'; END IF;
 IF n<>14 THEN RAISE EXCEPTION 'R2 cases %',n; END IF;
 RAISE NOTICE 'R2 PASS 14/14';
END $r2$;
-- Separate volume probe with stale pins only. No business judgment.
DO $$
DECLARE req jsonb; r jsonb;
BEGIN
 SELECT jsonb_build_object('schema_version','LF_NUCLEO_RULE_REQUEST_V1','negocio','saly','reglas',
 jsonb_agg(jsonb_build_object('op','proponer','regla','VOLUMEN_'||i,'expected_version',1,'expected_hash',repeat('f',64),'payload',jsonb_build_object('codigo','VOLUMEN_'||i))))
 INTO req FROM generate_series(1,224) i;
 r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),current_setting('lf.r_p2_other'));
 IF (select count(*) from jsonb_array_elements(r->'results') with ordinality a(x,i)
 WHERE x#>>'{receipt,identity,indice}'=i::text AND x#>>'{result,code}'='NUCLEO_REQUEST_PIN_STALE')<>224 THEN RAISE EXCEPTION 'R2 volumen %',left(r::text,200);END IF;
 RAISE NOTICE 'R2 224/224 pines obsoletos, % bytes',octet_length(req::text);
END $$;
ROLLBACK;
