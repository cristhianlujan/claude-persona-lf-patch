-- Habilita SECURITY_ACCESS_REVIEW y DATA_IMPACT_REVIEW para sus dos perfiles, solo lectura, LF y SALY.
-- La comparación la calcula la sesión nativa con runtime/review.py; PostgreSQL no ejecuta Python.
-- El manejador comprueba lo que recibe contra el núcleo y el catálogo, y lo declara así en su salida.
BEGIN;
-- Lectura directa de un objeto: columnas, reglas de integridad, filas y permisos por fila. No devuelve datos de las filas.
CREATE FUNCTION private.lf_skill_object_facts_v1(p_object regclass)
 RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $facts$
DECLARE c record; o text; n bigint; v text;
BEGIN
 SELECT relkind,relrowsecurity,relforcerowsecurity,relnamespace::regnamespace::text||'.'||relname AS nombre INTO c FROM pg_class WHERE oid=p_object;
 IF c.relkind NOT IN ('r','p','v','m') THEN RETURN NULL; END IF;
 o:='ESTRUCTURA de '||c.nombre||', OBSERVADO el '||to_char(statement_timestamp() AT TIME ZONE 'America/Lima','YYYY-MM-DD HH24:MI')||' (Lima). ';
 SELECT string_agg(attname||' '||format_type(atttypid,atttypmod)||CASE WHEN attnotnull THEN ' obligatorio' ELSE ' admite vacío' END
   ||CASE WHEN adbin IS NOT NULL AND attgenerated='' THEN ' con valor inicial '||pg_get_expr(adbin,adrelid) ELSE '' END,'; ' ORDER BY attnum) INTO v
  FROM pg_attribute LEFT JOIN pg_attrdef ON adrelid=attrelid AND adnum=attnum WHERE attrelid=p_object AND attnum>0 AND NOT attisdropped;
 o:=o||'Columnas: '||coalesce(v,'ninguna')||'. ';
 IF c.relkind IN ('v','m') THEN o:=o||'Definición: '||left(regexp_replace(pg_get_viewdef(p_object),'\s+',' ','g'),2000)||' ';
 ELSE
  SELECT string_agg(pg_get_constraintdef(oid),'; ' ORDER BY contype,conname) INTO v FROM pg_constraint WHERE conrelid=p_object;
  o:=o||'Restricciones: '||coalesce(v,'ninguna')||'. Seguridad por filas '||CASE WHEN c.relrowsecurity THEN 'activa' ELSE 'inactiva' END||CASE WHEN c.relforcerowsecurity THEN ' y forzada. ' ELSE ' y no forzada. ' END;
 END IF;
 EXECUTE format('SELECT count(*) FROM (SELECT 1 FROM %s LIMIT 100001) z',p_object) INTO n;
 RETURN o||'Filas: '||CASE WHEN n>100000 THEN 'más de 100000' ELSE n::text END||'.';
END $facts$;
REVOKE ALL ON FUNCTION private.lf_skill_object_facts_v1(regclass) FROM PUBLIC,anon,authenticated;
CREATE FUNCTION private.lf_skill_native_review_accept_v1(p_skill text,p_blob text,p_input jsonb)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog','public','private','extensions'
AS $accept$
DECLARE e public.lf_operation_execution%rowtype; b text; q jsonb:=p_input->'request'; r jsonb:=p_input->'result'; t jsonb:=p_input->'runtime';
 s jsonb; ref text; v_regla text; v_version integer; v_estado text; v_texto text; faults jsonb:='[]'::jsonb; refs text[]; rules integer:=0; objects integer:=0; others text[]:=ARRAY[]::text[]; srcs jsonb:='{}'::jsonb; v_obj text; st text; n_find integer; n_prob integer;
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution x WHERE x.execution_id=p_input->>'execution_id' AND x.operation_code='EJECUCION_PERFIL_LF' AND x.status='IN_PROGRESS';
 b:=e.manifest#>>'{router_profile_handoff,business}';
 IF b IS NULL OR b NOT IN ('LF','SALY') THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_PARENT_BUSINESS_NOT_RESOLVED'); END IF;
 IF jsonb_typeof(q) IS DISTINCT FROM 'object' OR jsonb_typeof(r) IS DISTINCT FROM 'object' OR jsonb_typeof(t) IS DISTINCT FROM 'object'
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_NATIVE_RESULT_REQUIRED','next_action','RUN_REVIEW_RUNTIME_AND_SEND_REQUEST_RESULT_RUNTIME'); END IF;
 -- 1. Alcance e identidad.
 IF q->>'business' IS DISTINCT FROM b OR r->>'business' IS DISTINCT FROM b THEN faults:=faults||jsonb_build_object('code','BUSINESS_MISMATCH','where','business'); END IF;
 IF q->>'effect' IS DISTINCT FROM 'READ_ONLY' OR r->'no_write' IS DISTINCT FROM 'true'::jsonb THEN faults:=faults||jsonb_build_object('code','EFFECT_NOT_READ_ONLY','where','effect'); END IF;
 IF r->>'skill_code' IS DISTINCT FROM p_skill OR nullif(btrim(q->>'review_id'),'') IS NULL OR r->>'review_id' IS DISTINCT FROM q->>'review_id'
  OR nullif(q->>'as_of','') IS NULL OR r->>'as_of' IS DISTINCT FROM q->>'as_of' THEN faults:=faults||jsonb_build_object('code','RESULT_NOT_FROM_REQUEST','where','result'); END IF;
 IF t->>'blob_sha' IS DISTINCT FROM p_blob OR coalesce(t->>'executor_mode','') NOT IN ('GPT_NATIVE','CLAUDE_NATIVE') THEN faults:=faults||jsonb_build_object('code','RUNTIME_NOT_CURRENT','where','runtime'); END IF;
 -- 2. Forma del resultado.
 st:=r->>'status';
 IF jsonb_typeof(r->'findings') IS DISTINCT FROM 'array' OR jsonb_typeof(r->'problems') IS DISTINCT FROM 'array'
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_RESULT_SHAPE_INVALID','faults',faults); END IF;
 n_find:=jsonb_array_length(r->'findings'); n_prob:=jsonb_array_length(r->'problems');
 IF NOT coalesce(CASE st WHEN 'REVIEW_READY' THEN n_find=0 AND n_prob=0 WHEN 'REVIEW_READY_WITH_FINDINGS' THEN n_find>0 AND n_prob=0
   WHEN 'NEEDS_SOURCE_CONTEXT' THEN n_prob>0 WHEN 'RETURN_TO_WORKER' THEN n_prob>0 WHEN 'BLOCKED_SCOPE' THEN n_prob>0 END,false)
 THEN faults:=faults||jsonb_build_object('code','STATUS_INCONSISTENT','where','result.status'); END IF;
 -- 3. Fuentes: cada regla citada existe con ese estado y ese texto; cada objeto citado existe.
 SELECT coalesce(array_agg(DISTINCT v),ARRAY[]::text[]) INTO refs FROM (
  SELECT x#>>'{}' v FROM jsonb_path_query(q,'$.**.source_ref') x UNION SELECT x#>>'{}' FROM jsonb_path_query(q,'$.**.ref') x) z WHERE v IS NOT NULL;
 FOR s IN SELECT x FROM jsonb_path_query(q,'$.sources[*]') x UNION ALL SELECT x FROM jsonb_path_query(q,'$.definitions[*]') x LOOP
  ref:=s->>'ref';
  IF ref ~ '^(lf_ops|saly)\.nucleo_regla_versiones/[^@]+@[0-9]{1,6}$' THEN
   IF split_part(ref,'.',1) IS DISTINCT FROM (CASE b WHEN 'LF' THEN 'lf_ops' ELSE 'saly' END) THEN faults:=faults||jsonb_build_object('code','FOREIGN_BUSINESS_SOURCE','where',ref); CONTINUE; END IF;
   v_regla:=split_part(split_part(ref,'/',2),'@',1); v_version:=split_part(ref,'@',2)::integer; v_estado:=NULL; v_texto:=NULL;
   IF b='LF' THEN SELECT estado,concat_ws(' ',titulo,descripcion) INTO v_estado,v_texto FROM lf_ops.nucleo_regla_versiones WHERE regla=v_regla AND version=v_version;
   ELSE SELECT estado,concat_ws(' ',titulo,descripcion) INTO v_estado,v_texto FROM saly.nucleo_regla_versiones WHERE regla=v_regla AND version=v_version; END IF;
   IF v_estado IS NULL THEN faults:=faults||jsonb_build_object('code','RULE_NOT_FOUND','where',ref);
   ELSIF v_estado IS DISTINCT FROM s->>'status' THEN faults:=faults||jsonb_build_object('code','RULE_STATE_DIFFERS','where',ref,'current',v_estado);
   ELSIF nullif(btrim(s->>'statement'),'') IS NULL OR strpos(regexp_replace(v_texto,'\s+',' ','g'),btrim(regexp_replace(s->>'statement','\s+',' ','g')))=0
   THEN faults:=faults||jsonb_build_object('code','RULE_TEXT_DIFFERS','where',ref);
   ELSE rules:=rules+1; srcs:=srcs||jsonb_build_object('supabase://'||ref,jsonb_build_object('business',b,'state',v_estado,'text',v_texto)); END IF;
  END IF;
 END LOOP;
 FOREACH ref IN ARRAY refs LOOP
  IF ref ~ '^pg_catalog/[a-z_][a-z0-9_]*\.[a-z_][a-z0-9_]*$' THEN
   v_obj:=split_part(ref,'/',2);
   IF split_part(v_obj,'.',1) IS DISTINCT FROM (CASE b WHEN 'LF' THEN 'lf_ops' ELSE 'saly' END) THEN faults:=faults||jsonb_build_object('code','FOREIGN_BUSINESS_SOURCE','where',ref);
   ELSIF to_regclass(v_obj) IS NULL THEN faults:=faults||jsonb_build_object('code','OBJECT_NOT_FOUND','where',ref);
   ELSE objects:=objects+1; srcs:=srcs||jsonb_build_object('supabase://'||ref,jsonb_build_object('business',b,'text',private.lf_skill_object_facts_v1(to_regclass(v_obj)))); END IF;
  ELSIF ref !~ '^(lf_ops|saly)\.nucleo_regla_versiones/[^@]+@[0-9]{1,6}$' THEN others:=others||ref; END IF;
 END LOOP;
 -- 4. Lecturas y hallazgos: nada citado que no esté en el pedido.
 FOR s IN SELECT x FROM jsonb_path_query(q,'$.readings[*]') x LOOP
  IF NOT EXISTS(SELECT 1 FROM jsonb_path_query(q,'$.sources[*]') z WHERE z->>'ref'=s->>'source_ref' AND nullif(btrim(s->>'quote'),'') IS NOT NULL
    AND strpos(regexp_replace(z->>'statement','\s+',' ','g'),btrim(regexp_replace(s->>'quote','\s+',' ','g')))>0)
  THEN faults:=faults||jsonb_build_object('code','QUOTE_NOT_IN_SOURCE','where',s->>'id'); END IF;
 END LOOP;
 FOR ref IN SELECT DISTINCT x#>>'{}' FROM jsonb_path_query(r,'$.findings[*].source_refs[*]') x LOOP
  IF ref IS NULL OR NOT ref=ANY(refs) THEN faults:=faults||jsonb_build_object('code','FINDING_SOURCE_NOT_IN_REQUEST','where',ref); END IF;
 END LOOP;
 IF jsonb_array_length(faults)>0 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_RESULT_NOT_SUPPORTED_BY_SOURCES','faults',faults); END IF;
 IF st NOT IN ('REVIEW_READY','REVIEW_READY_WITH_FINDINGS') THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_'||st,'problems',r->'problems'); END IF;
 RETURN jsonb_build_object('status','COMPLETED','schema_version','LF_SKILL_NATIVE_REVIEW_OUTPUT_V1','skill_code',p_skill,'business',b,'result',r,'sources',srcs,
  'computed_by',t->>'executor_mode','runtime_blob_sha',p_blob,'server_recomputed',false,
  'server_checks',jsonb_build_object('rules_matched',rules,'objects_found',objects,'refs_not_checked',to_jsonb(others),'request_sha256',encode(extensions.digest(convert_to(q::text,'UTF8'),'sha256'),'hex')),
  'effect_authority',false,'write_performed',false,'native_judge_required',true);
END $accept$;
REVOKE ALL ON FUNCTION private.lf_skill_native_review_accept_v1(text,text,jsonb) FROM PUBLIC,anon,authenticated;

CREATE FUNCTION public.lf_skill_h_security_access_review_v1(p_input jsonb) RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public','private'
AS $h$ SELECT private.lf_skill_native_review_accept_v1('SECURITY_ACCESS_REVIEW','8d339a3c61f7a79ec389894453d405f714277ea5',p_input) $h$;
REVOKE ALL ON FUNCTION public.lf_skill_h_security_access_review_v1(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_h_security_access_review_v1(jsonb) TO service_role;
INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status)
VALUES('SECURITY_ACCESS_REVIEW','Comparar reglas de seguridad entre sí y con los permisos observados. Encontrar choques por significado, permisos sin respaldo, controles que se repiten y situaciones de abuso sin control.','EJECUCION_PERFIL_LF','lf_skill_h_security_access_review_v1','READ_ONLY',ARRAY['execution_id','request','result','runtime'],'READY');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status)
VALUES('SECURITY_ACCESS_REVIEW','{"schema_version": "LF_SKILL_SELECTION_DESCRIPTOR_V1", "description": "Comparar reglas de seguridad entre sí y con los permisos observados. Encontrar choques por significado, permisos sin respaldo, controles que se repiten y situaciones de abuso sin control.", "selection_evidence": [{"kind": "PURPOSE", "value": "Comparar reglas de seguridad entre sí y con los permisos observados. Encontrar choques por significado, permisos sin respaldo, controles que se repiten y situaciones de abuso sin control.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Se usa cuando un perfil ya reunió las reglas vigentes y necesita comprobar un tema de acceso, sesión, segundo factor o permisos de datos. No se usa por una palabra clave ni para un cambio de texto sin efecto en accesos.", "source_section": "Activation"}, {"kind": "BOUNDARY", "value": "Es una herramienta con entrada y salida definidas. No interpreta el pedido, no elige qué regla gana, no crea reglas, no acepta riesgos y no cambia permisos. Esas decisiones son del perfil o del dueño. No recibe secretos ni datos personales, y no ejecuta ataques.", "source_section": "Boundary"}]}'::jsonb,'GITHUB_SKILL','github://cristhianlujan/claude-persona-lf-patch/skills/security_access_review/SKILL.md','gitblob:0a604dbf993fe993a1d65cfbd54af6ebea281b4a','CURRENT');
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
SELECT p.profile_code,'SECURITY_ACCESS_REVIEW',p.channels,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,
 '{"evaluation":"PARENT_RUN_BUSINESS_EXACT","selection_businesses":["LF","SALY"],"only_if_applicable":false,"scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false,"native_spec_preparation":{"next_action":"PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT","request_schema":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1","required_input":["execution_id","request","result","runtime"],"runtime":"skills/security_access_review/runtime/review.py","preparation_owner":"SELECTED_NATIVE_PROFILE","generic_auto_invoke":false}}',
 'owner://lf/2026-12-22/1500/seguridad-datos',false
FROM public.lf_profile_selector_policy_v1 p WHERE p.profile_code='PERFIL-SECURITY-ARCHITECT-LF';

CREATE FUNCTION public.lf_skill_h_data_impact_review_v1(p_input jsonb) RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog','public','private'
AS $h$ SELECT private.lf_skill_native_review_accept_v1('DATA_IMPACT_REVIEW','0c8eb8dccbcbb0312a5bd269f59dc2303747c676',p_input) $h$;
REVOKE ALL ON FUNCTION public.lf_skill_h_data_impact_review_v1(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_h_data_impact_review_v1(jsonb) TO service_role;
INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status)
VALUES('DATA_IMPACT_REVIEW','Calcular qué le pasa a los datos con una consulta, un cambio de estructura, una escritura, una métrica o un permiso. Encuentra filas que se pierden, totales inflados, consumidores que se rompen, duplicados posibles y métricas que no se pueden medir.','EJECUCION_PERFIL_LF','lf_skill_h_data_impact_review_v1','READ_ONLY',ARRAY['execution_id','request','result','runtime'],'READY');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status)
VALUES('DATA_IMPACT_REVIEW','{"schema_version": "LF_SKILL_SELECTION_DESCRIPTOR_V1", "description": "Calcular qué le pasa a los datos con una consulta, un cambio de estructura, una escritura, una métrica o un permiso. Encuentra filas que se pierden, totales inflados, consumidores que se rompen, duplicados posibles y métricas que no se pueden medir.", "selection_evidence": [{"kind": "PURPOSE", "value": "Calcular qué le pasa a los datos con una consulta, un cambio de estructura, una escritura, una métrica o un permiso. Encuentra filas que se pierden, totales inflados, consumidores que se rompen, duplicados posibles y métricas que no se pueden medir.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Se usa cuando un perfil ya leyó la estructura de las tablas y necesita comprobar un efecto. No se usa por una palabra clave ni para un cambio de texto sin efecto en datos.", "source_section": "Activation"}, {"kind": "BOUNDARY", "value": "Es una herramienta con entrada y salida definidas. No consulta la base de datos, no lee SQL, no decide quién debe acceder, no define métricas y no escribe migraciones. Recibe estructura y conteos; nunca filas, secretos ni datos personales.", "source_section": "Boundary"}]}'::jsonb,'GITHUB_SKILL','github://cristhianlujan/claude-persona-lf-patch/skills/data_impact_review/SKILL.md','gitblob:f15b1a779b17200ef12629021fcdd6d4454b06c4','CURRENT');
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
SELECT p.profile_code,'DATA_IMPACT_REVIEW',p.channels,'EJECUCION_PERFIL_LF',ARRAY['READ_ONLY'],'SEMANTIC_OPTIONAL',true,
 '{"evaluation":"PARENT_RUN_BUSINESS_EXACT","selection_businesses":["LF","SALY"],"only_if_applicable":false,"scope_evidence":"RUN_MANIFEST_ROUTER_PROFILE_HANDOFF","effect_authority":false,"native_spec_preparation":{"next_action":"PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT","request_schema":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1","required_input":["execution_id","request","result","runtime"],"runtime":"skills/data_impact_review/runtime/review.py","preparation_owner":"SELECTED_NATIVE_PROFILE","generic_auto_invoke":false}}',
 'owner://lf/2026-12-22/1500/seguridad-datos',false
FROM public.lf_profile_selector_policy_v1 p WHERE p.profile_code='PERFIL-DATA-ARCHITECT-LF';

-- Mismas capacidades comunes que ya reciben todos los perfiles activos (20261221155530).
INSERT INTO public.lf_skill_selector_policy_v1(profile_code,skill_code,channels,required_operation,allowed_effects,selection_mode,enabled,applicability_contract,policy_evidence_ref,owner_decision_required)
SELECT p.profile_code,'*',p.channels,u.required_operation,u.allowed_effects,u.selection_mode,true,
 jsonb_set(u.applicability_contract,'{subscription,channels}',to_jsonb(p.channels)),'owner://lf/2026-12-22/1500/seguridad-datos',false
FROM public.lf_profile_selector_policy_v1 p JOIN public.lf_skill_selector_policy_v1 u ON u.profile_code='PERFIL-PROCESS-ARCHITECT-LF' AND u.skill_code='*' AND u.required_operation='EJECUCION_PERFIL_LF'
WHERE p.profile_code IN ('PERFIL-SECURITY-ARCHITECT-LF','PERFIL-DATA-ARCHITECT-LF');
DO $post$
BEGIN
 IF (SELECT count(*) FROM public.lf_skill_selector_policy_v1 p WHERE (p.profile_code,p.skill_code) IN (('PERFIL-SECURITY-ARCHITECT-LF','SECURITY_ACCESS_REVIEW'),('PERFIL-DATA-ARCHITECT-LF','DATA_IMPACT_REVIEW'),('PERFIL-SECURITY-ARCHITECT-LF','*'),('PERFIL-DATA-ARCHITECT-LF','*')) AND p.enabled)<>4
 OR (SELECT count(*) FROM public.lf_skill_catalog_v1 c JOIN public.lf_skill_selection_registry_v1 d USING(skill_code) WHERE c.skill_code IN ('SECURITY_ACCESS_REVIEW','DATA_IMPACT_REVIEW') AND c.status='READY' AND c.effect='READ_ONLY' AND d.descriptor_status='CURRENT')<>2
 THEN RAISE EXCEPTION 'SKILL_ENABLE_READBACK_FAILED'; END IF;
END $post$;
COMMIT;
