-- PG17 desechable. Juicio sintético exclusivamente para el ensayo con rollback.
DO $test$
DECLARE
 req jsonb;
 seq integer:=0;
 hp text;
 j jsonb;
 v jsonb;
 x jsonb;
 flujo constant text := 'FLUJO.B2B_CARGA_VALIDACION';
 a jsonb := jsonb_build_object('subject_ref','fixture-lote','attempt_ref','fixture-intento',
   'state','B2B_LOAD_VALIDANDO','started_at',now(),'operation_code','PG17',
   'operation_revision_sha256',repeat('a',64));
 ok jsonb;
 t record;
BEGIN
 SELECT jsonb_build_object('attempt',a,'result','SUCCESS','receipt_ref','fixture-result',
   'control',entrada->'control','control_result','COMPLIANT','control_receipt_ref','fixture-control')
 INTO STRICT ok FROM plataforma.nucleo_contratos WHERE puerta=flujo AND version=1;
 IF plataforma.nucleo_flujo_paso_v1(flujo,1,a,ok,now())->>'effect' IS DISTINCT FROM 'UNDETERMINED'
 THEN RAISE EXCEPTION 'sin publicación'; END IF;
 FOR req IN SELECT value FROM jsonb_array_elements(current_setting('lf.d2_requests')::jsonb) LOOP
   seq:=seq+1;
   v:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),
     current_setting('lf.r_p2_extra'||seq));
   IF v#>>'{receipt,disposition}' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'propuesta %',v; END IF;
   hp:=v#>>'{receipt,package_sha256}';
   j:=jsonb_build_object(
    'regla',req->>'regla','hash_evaluado',hp,
    'juez','PG_TEST','modo','INDEPENDIENTE','veredicto','PASS','llamadas_modelo',1,
    'revisor_es_productor',false,'evidencia_ref','pg17://synthetic-rubric-test-only',
    'puntajes',(SELECT jsonb_object_agg(codigo,jsonb_build_object('puntaje',1))
                FROM plataforma.nucleo_rubrica WHERE estado='ACTIVO'));
   req:=req||jsonb_build_object('op','juzgar','expected_version',1,'expected_hash',hp,'payload',j);
   seq:=seq+1;
   v:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),
     current_setting('lf.r_p2_extra'||seq));
   IF v#>>'{receipt,disposition}' IS DISTINCT FROM 'JUICIO_REGISTRADO' THEN RAISE EXCEPTION 'juicio %',v; END IF;
   req:=req||'{"op":"promover","payload":{}}';
   seq:=seq+1;
   v:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),
     current_setting('lf.r_p2_extra'||seq));
   IF v#>>'{receipt,disposition}' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN RAISE EXCEPTION 'promoción %',v; END IF;
 END LOOP;
 IF seq<>6 THEN RAISE EXCEPTION 'faltan recibos de prueba'; END IF;
 FOR t IN SELECT * FROM (VALUES
    (ok,1,'SUCCESS','B2B_LOAD_VALIDADO'),
    (ok||'{"result":"FAILED"}',2,'CORREGIR','B2B_LOAD_DEVUELTO_CORRECCION'),
    (null::jsonb,299,'ESPERAR','B2B_LOAD_VALIDANDO'),
    (null::jsonb,300,'CORREGIR','B2B_LOAD_DEVUELTO_CORRECCION'),
    (ok,301,'CORREGIR','B2B_LOAD_DEVUELTO_CORRECCION'),
    (ok||'{"result":"UNAVAILABLE"}',1,'ESPERAR','B2B_LOAD_VALIDANDO'),
    (ok||'{"result":"UNAVAILABLE"}',300,'CORREGIR','B2B_LOAD_DEVUELTO_CORRECCION'),
    (ok||'{"control_result":"BLOQUEAR"}',1,'CORREGIR','B2B_LOAD_DEVUELTO_CORRECCION'),
    (ok-'control',1,'CORREGIR','B2B_LOAD_DEVUELTO_CORRECCION'),
    (jsonb_set(ok,'{attempt,attempt_ref}','"otro"'),1,'CORREGIR','B2B_LOAD_DEVUELTO_CORRECCION')
 ) cases(receipt,age,expected,dest) LOOP
    x:=plataforma.nucleo_flujo_paso_v1(flujo,1,a,t.receipt,now()+make_interval(secs=>t.age));
    IF x->>'effect' IS DISTINCT FROM t.expected OR x#>>'{transition,to}' IS DISTINCT FROM t.dest
       OR x->'effect_authority' IS DISTINCT FROM 'false'::jsonb
       OR (x->>'deadline')::timestamptz IS DISTINCT FROM now()+interval '300 seconds'
       OR (t.expected<>'SUCCESS' AND (x->>'action' IS NULL OR x->>'code' IS NULL))
       OR (t.expected='ESPERAR' AND (x->>'next_at')::timestamptz IS DISTINCT FROM
          now()+make_interval(secs=>least(300,t.age+15)))
    THEN RAISE EXCEPTION 'D2 % -> %',t.expected,x; END IF;
 END LOOP;
 RAISE NOTICE 'D2 PG17: 10/10 + sin publicación';
END $test$;
