-- PORT: tablas reales reducidas a las columnas que leen y escriben las funciones publicadas.
DO $$ BEGIN CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
CREATE SCHEMA private; CREATE SCHEMA transversal; CREATE SCHEMA plataforma;
CREATE TABLE transversal.error_knowledge(id uuid default gen_random_uuid() primary key,codigo text unique,categoria text not null,titulo text not null,descripcion text,causa_raiz text,patron text,prevencion text,validacion text,severidad text,frecuencia integer not null default 1,primera_vez timestamptz not null default now(),ultima_vez timestamptz not null default now(),lote_origen text,pr text,estado text not null default 'activo',evidencia text,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),lifecycle_phase text not null default 'construction',consumer_role text[] not null default array['Architect'],root_cause_family text,detectability text,source_context text,source_ref text);
CREATE VIEW public.lf_error_knowledge AS SELECT * FROM transversal.error_knowledge;
CREATE TABLE public.lf_eventos(id bigserial primary key,evento_tipo text,entidad_tipo text,entidad_codigo text,descripcion text,severidad text,payload jsonb,origen text,created_by_execution_id text,created_at timestamptz default now());
CREATE TABLE public.lf_operation_contracts(operation_code text,contract_code text,status text,required_before_write jsonb);
INSERT INTO public.lf_operation_contracts VALUES('ESCRITURA_BASE_CONOCIMIENTO_LF','CONTRACT-PRE-EKB-GATE-LF-v0.1','ACTIVE_ENFORCEMENT','{"pre_ekb_gate_required":true}');
CREATE TABLE private.lf_event_type_contracts_v2(event_type text,active boolean,contract_mode text,allowed_evidence_schemas text[]);
INSERT INTO private.lf_event_type_contracts_v2 VALUES('REMEDIACION_GOBERNANZA',true,'OPERATIONAL',array['operational-event/v2']);
CREATE TABLE public.lf_operation_execution(execution_id text primary key,operation_code text,status text,manifest jsonb,target_type text,target_code text,target_repo text,target_path text);
CREATE TABLE public.lf_operation_execution_steps(execution_id text,step_id text,evidence_payload jsonb);
CREATE TABLE private.lf_execution_transition_receipts_v1(seq bigserial,execution_id text,step_id text,stage text,event text,decision text,codes jsonb,stage_context_state text,stage_context_sha256 text,structural_receipt_sha256 text,normative_status text,normative_reason text,normative_calculation_digest text,occurrence jsonb,receipt_sha256 text,recorded_at timestamptz default now(),decision_material jsonb);
CREATE FUNCTION private.lf_sha256_jsonb_v1(jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $$SELECT encode(sha256(convert_to($1::text,'UTF8')),'hex')$$;
CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb LANGUAGE sql AS $$SELECT '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb$$;
INSERT INTO transversal.error_knowledge(codigo,categoria,titulo,patron,prevencion,validacion,source_ref,evidencia) VALUES
('D07-REQUIRED-SKILL-MISSING-001','x','x','TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING','Invocar la skill.','v','r','orig'),
('PROFILE-SUBJECT-MUST-EXIST-BLOCKS-DEFINITION','x','x','PROFILE-SUBJECT-MUST-EXIST-BLOCKS-DEFINITION','Admitir por definir.','v','r','orig'),
('DUP-A','x','x','DUP_CODE','p','v','r','orig'),('DUP-B','x','x','DUP_CODE','p','v','r','orig');
-- CASES
-- Casos del registro automático de frenos en la EKB. Requiere las funciones vigentes y la migración aplicada en PG aislado.
-- Fixture: ficha TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING activa y dos fichas con patrón DUP_CODE.
DO $t$
DECLARE s private.lf_execution_transition_receipts_v1; r jsonb; o jsonb; bad text[]:='{}'; n int; f int;
BEGIN
 s.decision_material:='{"decision":"BLOCK"}'; s.step_id:='context_admission';
 -- 1 código nuevo -> candidata, sin receta
 s.execution_id:='E1'; r:=private.lf_d07_recorded_step_append_v1(s,'{"state":"OFFERED","action":"a","recorded_error":"BRAND_NEW_CODE"}'); o:=r->'order';
 IF o#>>'{ekb_registration,status}' IS DISTINCT FROM 'CANDIDATE_CREATED' OR o ? 'ekb' OR (SELECT estado FROM public.lf_error_knowledge WHERE patron='BRAND_NEW_CODE') IS DISTINCT FROM 'CANDIDATO' THEN bad:=bad||('1 '||r::text); END IF;
 -- 2 mismo caso reintentado -> no suma
 r:=private.lf_d07_recorded_step_append_v1(s,'{"state":"OFFERED","action":"a","recorded_error":"BRAND_NEW_CODE"}');
 IF r#>>'{order,ekb_registration,status}' IS DISTINCT FROM 'ALREADY_COUNTED' THEN bad:=bad||('2 '||r::text); END IF;
 -- 3 otra ejecución -> suma en la misma candidata
 s.execution_id:='E2'; r:=private.lf_d07_recorded_step_append_v1(s,'{"state":"BLOCKED","action":"a","recorded_error":"BRAND_NEW_CODE"}');
 IF r#>>'{order,ekb_registration,frequency}' IS DISTINCT FROM '2' OR r#>>'{order,ekb_registration,next_action}' IS NULL THEN bad:=bad||('3 '||r::text); END IF;
 -- 4 ficha activa -> suma y mantiene la receta; la huella de la receta no cambia
 r:=private.lf_d07_ekb_recipe_v1('["TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING"]',NULL,'x');
 SELECT frecuencia INTO f FROM public.lf_error_knowledge WHERE codigo='D07-REQUIRED-SKILL-MISSING-001';
 INSERT INTO public.lf_operation_execution_steps VALUES('E3','context_admission','{"a":1}'); s.execution_id:='E3';
 o:=private.lf_d07_recorded_step_append_v1(s,'{"state":"OFFERED","action":"a","recorded_error":"TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING"}')->'order';
 IF (o#>>'{ekb_registration,frequency}')::int IS DISTINCT FROM f+1 OR o#>>'{ekb,repair,knowledge_sha256}' IS DISTINCT FROM r#>>'{repair,knowledge_sha256}' OR o#>>'{ekb,repair,instruction}' IS NULL THEN bad:=bad||('4 '||o::text); END IF;
 -- 5 reclamo de la misma orden -> no suma
 o:=private.lf_d07_recorded_step_append_v1(s,o||'{"state":"DISPATCHED"}')->'order';
 IF (SELECT frecuencia FROM public.lf_error_knowledge WHERE codigo='D07-REQUIRED-SKILL-MISSING-001')<>f+1 OR o#>>'{ekb,repair,instruction}' IS NULL THEN bad:=bad||('5 '||o::text); END IF;
 -- 6 dos fichas -> ambiguo, no escribe
 r:=private.lf_ekb_register_brake_v1('E4','x','DUP_CODE'); IF r->>'status' IS DISTINCT FROM 'AMBIGUOUS' THEN bad:=bad||('6 '||r::text); END IF;
 -- 7 texto libre o nulo -> omitido
 IF private.lf_ekb_register_brake_v1('E4','x','texto libre')->>'status' IS DISTINCT FROM 'SKIPPED' OR private.lf_ekb_register_brake_v1('E4','x',NULL)->>'status' IS DISTINCT FROM 'SKIPPED' THEN bad:=bad||'7'; END IF;
 -- 8 error cerrado que vuelve -> avisa
 UPDATE public.lf_error_knowledge SET estado='RESUELTO' WHERE patron='BRAND_NEW_CODE';
 r:=private.lf_ekb_register_brake_v1('E5','x','BRAND_NEW_CODE'); IF r->>'status' IS DISTINCT FROM 'CLOSED_ERROR_RECURRED' THEN bad:=bad||('8 '||r::text); END IF;
 -- 9 escritor caído -> el freno se guarda igual
 UPDATE public.lf_operation_contracts SET status='OFF'; SELECT count(*) INTO n FROM private.lf_execution_transition_receipts_v1;
 s.execution_id:='E6'; r:=private.lf_d07_recorded_step_append_v1(s,'{"state":"OFFERED","action":"a","recorded_error":"OTHER_NEW_CODE"}');
 IF r#>>'{order,ekb_registration,status}' IS DISTINCT FROM 'FAILED' OR (SELECT count(*) FROM private.lf_execution_transition_receipts_v1)<>n+1 THEN bad:=bad||('9 '||r::text); END IF;
 IF (SELECT count(*) FROM private.lf_execution_transition_receipts_v1 WHERE receipt_sha256 IS DISTINCT FROM private.lf_sha256_jsonb_v1(decision_material))<>0 THEN bad:=bad||'10 sello'; END IF;
 IF cardinality(bad)>0 THEN RAISE EXCEPTION 'FAIL %',array_to_string(bad,E'\n'); END IF; RAISE NOTICE 'BRAKE_EKB 10/10 PASS';
END $t$;
