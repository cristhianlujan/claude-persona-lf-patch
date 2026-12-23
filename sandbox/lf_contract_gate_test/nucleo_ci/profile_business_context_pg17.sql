-- Isolated ports for the business knowledge sources. The business starts unregistered, so the
-- complete typed-context suite runs first on the new function and must keep every old decision.
CREATE TABLE public.lf_router_business_catalog_v1(business_code text PRIMARY KEY,status text);
ALTER TABLE saly.proyecto ADD COLUMN objetivo text, ADD COLUMN estado text;
CREATE TABLE saly.reglas(estado text,vigente boolean);
CREATE TABLE saly.decisiones(estado text,vigente boolean);
CREATE TABLE saly.documentos(tipo text);
CREATE TABLE saly.evidencias(estado text);
CREATE TABLE lf_ops.nucleo_reglas(codigo text,estado text);
CREATE TABLE lf_ops.pantallas(codigo text,estado text,activa boolean);
ALTER TABLE public.lf_operation_execution ADD COLUMN updated_at timestamptz DEFAULT now();
INSERT INTO saly.proyecto(id,codigo,objetivo,estado) VALUES(9001,'SALY-001','Adelantos de sueldo','ACTIVO'),(9002,'LF','Negociación de deuda','ACTIVO');
INSERT INTO saly.decisiones VALUES('VALIDADO',true),('PROPUESTA',true),('VALIDADO',false);
INSERT INTO lf_ops.pantallas VALUES('B2B-1','CANDIDATO',true);
-- CANDIDATE
INSERT INTO public.lf_router_business_catalog_v1 VALUES('SALY','ENABLED'),('LF','ENABLED'),('NUEVO','ENABLED');
CREATE OR REPLACE FUNCTION public.lf_profile_execution_channel_context_lf_v1(text,jsonb,jsonb) RETURNS jsonb LANGUAGE sql AS $$
 SELECT CASE WHEN $3->>'channel'<>'PRODUCTO'
   THEN $2||jsonb_build_object('channel_context_mode','NOT_REQUIRED','channel',$3->>'channel')
   ELSE '{"status":"BLOCKED","blocking_code":"BLOCK_PRODUCT_CHANNEL_CONTEXT_SCREEN_SELECTION_INVALID"}'::jsonb END$$;
CREATE FUNCTION public.fixture_run(p_id text,p_channel text,p_business text,p_kind text,p_hint text,p_state text DEFAULT 'IN_PROGRESS',p_write boolean DEFAULT false)
 RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE h jsonb;
BEGIN
 h:=jsonb_build_object('channel',p_channel,'business',p_business,'profile_code','PROFILE_'||p_channel,
  'literal_request','Pedido de prueba','scope',jsonb_build_object('target_type',p_kind,'target_hint',p_hint),'effect_authority',false,
  'semantic_request','{"router_action_binding":{"channel_effect_authority":false}}'::jsonb);
 INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest,target_code)
 VALUES(p_id,'EJECUCION_PERFIL_LF',p_state,jsonb_build_object('router_profile_handoff',h,'no_write',NOT p_write,'read_only',NOT p_write,'governed_repair_write',p_write),'PROFILE_'||p_channel);
 RETURN h;
END$$;
DO $business$
DECLARE
 base jsonb:='{"status":"READY","context_capsule":{"delivery":{"jit_only":true}},"soft_limit_tokens":1500,"hard_limit_tokens":3000}';
 h jsonb; x jsonb; y jsonb; k jsonb; n bigint; before_run jsonb; err text[]:='{}'; t record;
BEGIN
 -- Reviewed deliverable, a deliverable whose review is not clean, and one of another business.
 PERFORM public.fixture_run('up-ok','OPERACIONES','SALY','MODULE','definición de los módulos SALY','COMPLETED');
 PERFORM public.fixture_run('up-unreviewed','PROGRAMACION','SALY','MODULE','sin juicio limpio','COMPLETED');
 PERFORM public.fixture_run('up-lf','OPERACIONES','LF','MODULE','otro negocio','COMPLETED');
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload)
 SELECT e,'execute_profile','STEP_PASS_WITH_EVIDENCE',jsonb_build_object('raw_output_sha256',repeat('a',64)) FROM unnest(ARRAY['up-ok','up-unreviewed','up-lf']) e
 UNION ALL SELECT e,'semantic_judge',CASE e WHEN 'up-unreviewed' THEN 'STEP_FAIL' ELSE 'STEP_PASS_WITH_EVIDENCE' END,'{}' FROM unnest(ARRAY['up-ok','up-unreviewed','up-lf']) e;
 -- The same profile already delivered each part: joining parts must see all of them, the closest first.
 FOR n IN 1..9 LOOP
  PERFORM public.fixture_run('part-'||n,'OPERACIONES','SALY',CASE n WHEN 9 THEN 'PROCESO' ELSE 'MODULE' END,'parte '||n,'COMPLETED');
  INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload)
  VALUES('part-'||n,'execute_profile','STEP_PASS_WITH_EVIDENCE',jsonb_build_object('raw_output_sha256',repeat('b',64))),
        ('part-'||n,'semantic_judge','STEP_PASS_WITH_EVIDENCE','{}');
 END LOOP;

 -- 1. Set of modules that is not one registered object: the original request of 4A89E9F9.
 h:=public.fixture_run('set','PRODUCTO','SALY','MODULE','definición funcional genérica de los módulos SALY');
 SELECT to_jsonb(e) INTO before_run FROM public.lf_operation_execution e WHERE execution_id='set';
 x:=public.lf_profile_execution_channel_context_v1('set',base,h); k:=x#>'{context_capsule,business_context}';
 IF x->>'status' IS DISTINCT FROM 'READY' OR x#>>'{context_capsule,channel_context,product_context,status}' IS DISTINCT FROM 'NO_EXACT_MATCH'
  OR (k#>'{modules,EMPRESAS}' @> '["ADMIN_EMPRESAS","CARGA_MASIVA"]') IS NOT TRUE OR k->>'objective' IS DISTINCT FROM 'Adelantos de sueldo'
  OR k#>>'{inventory,saly.decisiones,VALIDADO}' IS DISTINCT FROM '1' OR k->>'effect_authority' IS DISTINCT FROM 'false'
  OR NOT (k->'contract' ?& ARRAY['CONSTRUIR','REVISAR_MODIFICAR_VALIDAR','INTEGRAR','CLASIFICAR','DETENER'])
 THEN err:=array_append(err,'set of objects'); END IF;
 IF jsonb_array_length(k->'deliverables') IS DISTINCT FROM 8 OR k->>'deliverables_total' IS DISTINCT FROM '10'
  OR k#>>'{deliverables,0,execution_id}' IS DISTINCT FROM 'up-ok' OR k#>>'{deliverables,7,kind}' IS DISTINCT FROM 'MODULE'
  OR (k->'deliverables')::text ~ 'up-(lf|unreviewed)'
  OR k#>>'{deliverables,0,output_sha256}' IS DISTINCT FROM repeat('a',64)
 THEN err:=array_append(err,'handoff identity'); END IF;
 IF x->>'context_receipt_digest' IS DISTINCT FROM 'sha256:'||encode(sha256(convert_to((x->'context_capsule')::text,'UTF8')),'hex')
  OR NOT EXISTS(SELECT FROM public.lf_eventos WHERE id=(x->>'context_event_id')::bigint AND payload->'context_receipt'=x->'context_capsule')
  OR before_run IS DISTINCT FROM (SELECT to_jsonb(e) FROM public.lf_operation_execution e WHERE execution_id='set')
 THEN err:=array_append(err,'receipt or execution identity'); END IF;

 -- 2. Existing object keeps its exact identity and gains the business context.
 h:=public.fixture_run('existing','PRODUCTO','SALY','MODULE','CARGA_MASIVA');
 x:=public.lf_profile_execution_channel_context_v1('existing',base,h);
 IF x#>>'{context_capsule,channel_context,product_context,resolution_method}' IS DISTINCT FROM 'EXACT_CANONICAL_MODULE'
  OR x#>>'{context_capsule,channel_context,product_context,subject_ref}' IS DISTINCT FROM 'CARGA_MASIVA'
  OR x#>>'{context_capsule,business_context,status}' IS DISTINCT FROM 'READY' THEN err:=array_append(err,'existing object'); END IF;

 -- 3. New objects: other business, other kinds, a new screen, and other channels.
 FOR t IN SELECT * FROM (VALUES ('new-module','LF','MODULE','Módulo de referidos'),('new-process','SALY','PROCESO','Cobranza por convenio'),
   ('new-flow','LF','FLUJO','Reprogramación de cuotas'),('new-saly-screen','SALY','PANTALLA','Detalle de adelanto')) f(id,business,kind,hint) LOOP
  h:=public.fixture_run(t.id,'PRODUCTO',t.business,t.kind,t.hint);
  x:=public.lf_profile_execution_channel_context_v1(t.id,base,h);
  IF x->>'status' IS DISTINCT FROM 'READY' OR x#>>'{context_capsule,channel_context,product_context,status}' IS DISTINCT FROM 'NO_EXACT_MATCH'
   OR x#>>'{context_capsule,business_context,business}' IS DISTINCT FROM t.business THEN err:=array_append(err,t.id); END IF;
 END LOOP;
 h:=public.fixture_run('new-screen','PRODUCTO','LF','PANTALLA','Pantalla de referidos');
 IF public.lf_profile_execution_channel_context_v1('new-screen',base,h)->>'blocking_code' IS DISTINCT FROM 'BLOCK_PRODUCT_CHANNEL_CONTEXT_SCREEN_SELECTION_INVALID'
 THEN err:=array_append(err,'screen without step 40 decision'); END IF;
 INSERT INTO public.lf_operation_execution_steps(execution_id,step_id,status,evidence_payload)
 VALUES('new-screen','input_validate','STEP_PASS_WITH_EVIDENCE','{"resolved_scope":{"resolution_status":"NO_MATCH"}}');
 x:=public.lf_profile_execution_channel_context_v1('new-screen',base,h);
 IF x->>'status' IS DISTINCT FROM 'READY' OR x#>>'{context_capsule,channel_context,product_context,status}' IS DISTINCT FROM 'NO_EXACT_MATCH' THEN err:=array_append(err,'new screen'); END IF;
 FOR t IN SELECT * FROM (VALUES ('ops','OPERACIONES'),('prog','PROGRAMACION')) f(id,channel) LOOP
  h:=public.fixture_run(t.id,t.channel,'SALY','MODULE','proceso de carga masiva');
  x:=public.lf_profile_execution_channel_context_v1(t.id,base,h);
  IF x->>'status' IS DISTINCT FROM 'READY' OR x->>'channel' IS DISTINCT FROM t.channel OR x#>'{context_capsule,channel_context}' IS NOT NULL
   OR (x#>'{context_capsule,business_context,related}' ? 'CARGA_MASIVA') IS NOT TRUE THEN err:=array_append(err,'channel '||t.channel); END IF;
 END LOOP;

 -- 4. Channels admitted today are never blocked or altered when knowledge cannot be added.
 h:=public.fixture_run('ops-write','OPERACIONES','SALY','MODULE','x','IN_PROGRESS',true);
 y:=base||'{"channel_context_mode":"NOT_REQUIRED","channel":"OPERACIONES"}';
 IF public.lf_profile_execution_channel_context_v1('ops-write',base,h) IS DISTINCT FROM y THEN err:=array_append(err,'write run altered'); END IF;
 h:=public.fixture_run('ops-new-business','OPERACIONES','NUEVO','MODULE','x');
 IF public.lf_profile_execution_channel_context_v1('ops-new-business',base,h) IS DISTINCT FROM y THEN err:=array_append(err,'business without knowledge altered'); END IF;
 h:=public.fixture_run('ops-tight','OPERACIONES','SALY','MODULE','x');
 IF public.lf_profile_execution_channel_context_v1('ops-tight',base||'{"soft_limit_tokens":1,"hard_limit_tokens":10}',h)->>'channel_context_mode' IS DISTINCT FROM 'NOT_REQUIRED'
 THEN err:=array_append(err,'budget omission'); END IF;

 -- 5. Budget: references only before giving up; a subject to define is not admitted blind.
 h:=public.fixture_run('tight','PRODUCTO','SALY','MODULE','módulo nuevo');
 x:=public.lf_profile_execution_channel_context_v1('tight',base,h);
 n:=(x->>'context_capsule_estimated_tokens')::bigint;
 y:=public.lf_profile_execution_channel_context_v1('tight',base||jsonb_build_object('hard_limit_tokens',n-20,'soft_limit_tokens',1),h);
 IF y->>'status' IS DISTINCT FROM 'READY' OR y#>>'{context_capsule,business_context,projection}' IS DISTINCT FROM 'REFERENCES_ONLY_BY_BUDGET'
  OR y->>'context_budget_status' IS DISTINCT FROM 'YELLOW' THEN err:=array_append(err,'budget references'); END IF;
 IF public.lf_profile_execution_channel_context_v1('tight',base||'{"soft_limit_tokens":1,"hard_limit_tokens":50}',h)->>'blocking_code'
  IS DISTINCT FROM 'BLOCK_PRODUCT_CHANNEL_CONTEXT_BUDGET_RED' THEN err:=array_append(err,'budget block'); END IF;

 -- 6. Justified blocks: missing indispensable information, not a missing object.
 SELECT count(*) INTO n FROM public.lf_eventos;
 INSERT INTO saly.nucleo_nodos VALUES('GEMELO_A','EMPRESAS','MODULO','Gemelo'),('GEMELO_B','EMPRESAS','MODULO','Gemelo');
 FOR t IN SELECT * FROM (VALUES
  ('no-purpose','SALY','MODULE','','BLOCK_SALY_MODULE_SCOPE'),('no-kind','SALY','','algo','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED'),
  ('document','SALY','DOCUMENT','H-999','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED'),('source','LF','FUENTE','tabla x','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED'),
  ('piece','LF','PIEZA_PUBLICITARIA','SALY_P5.png','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED'),
  ('twins','SALY','MODULE','Gemelo','BLOCK_SALY_MODULE_SCOPE'),('families','SALY','MODULE','Módulo nuevo, fuentes ZZZ','BLOCK_SALY_MODULE_SOURCE_SET'),
  ('families-lf','LF','MODULE','Módulo nuevo, fuentes ZZZ','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED'),
  ('no-business','NUEVO','MODULE','Módulo nuevo','BLOCK_PRODUCT_CHANNEL_CONTEXT_NOT_RESOLVED')) f(id,business,kind,hint,code) LOOP
  h:=public.fixture_run(t.id,'PRODUCTO',t.business,t.kind,t.hint);
  x:=public.lf_profile_execution_channel_context_v1(t.id,base,h);
  IF x->>'status' IS DISTINCT FROM 'BLOCKED' OR x->>'blocking_code' IS DISTINCT FROM t.code THEN err:=array_append(err,'negative '||t.id||' '||coalesce(x->>'blocking_code','READY')); END IF;
 END LOOP;
 h:=public.fixture_run('closed','PRODUCTO','SALY','MODULE','Módulo nuevo','COMPLETED');
 IF public.lf_profile_execution_channel_context_v1('closed',base,h)->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'closed run'); END IF;
 h:=public.fixture_run('writer','PRODUCTO','SALY','MODULE','Módulo nuevo','IN_PROGRESS',true);
 IF public.lf_profile_execution_channel_context_v1('writer',base,h)->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'write authority'); END IF;
 IF public.lf_profile_execution_channel_context_v1('closed',base,h)->>'status' IS DISTINCT FROM 'BLOCKED' THEN err:=array_append(err,'foreign run'); END IF;
 IF (SELECT count(*) FROM public.lf_eventos)<>n THEN err:=array_append(err,'blocked call wrote a receipt'); END IF;
 IF cardinality(err)>0 THEN RAISE EXCEPTION 'PROFILE_BUSINESS_CONTEXT_FAIL %',err; END IF;
END $business$;
