-- Conecta PROGRAMMING_ANALYSIS_LF (v0.6) por el mismo camino de SECURITY_ACCESS_REVIEW y DATA_IMPACT_REVIEW.
-- La ficha la llena y controla la sesión nativa con runtime/entregar.py; PostgreSQL no ejecuta Python.
-- El manejador recibe un resumen sin textos ni nombres de pendientes y lo compara con las reglas vigentes del módulo. Solo lectura.
-- Nadie puede usarla todavía: la asignación al perfil llega con su formalización.
-- Vuelta atrás: borrar las dos filas de PROGRAMMING_ANALYSIS_LF y esta función.
BEGIN;
CREATE FUNCTION public.lf_skill_h_programming_analysis_v1(p_input jsonb)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog','public','private'
AS $h$
DECLARE d jsonb:=p_input->'entrega'; b text:=d->>'negocio'; m text:=d->>'modulo'; sc text; st text; live jsonb; faults jsonb; f jsonb:='[]'; p jsonb:='[]'; o jsonb;
BEGIN
 IF jsonb_typeof(d) IS DISTINCT FROM 'object' OR jsonb_typeof(d->'reglas') IS DISTINCT FROM 'array' OR jsonb_typeof(d->'fuera') IS DISTINCT FROM 'array'
  OR jsonb_typeof(d->'en_espera') IS DISTINCT FROM 'array' OR jsonb_typeof(d->'pendientes') IS DISTINCT FROM 'array' OR jsonb_typeof(d->'puentes') IS DISTINCT FROM 'number' OR jsonb_typeof(d->'preguntas') IS DISTINCT FROM 'number'
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_NATIVE_RESULT_REQUIRED','next_action','RUN_ENTREGAR_AND_SEND_SUMMARY_WITHOUT_TEXTS'); END IF;
 sc:=CASE b WHEN 'LF' THEN 'lf_ops' WHEN 'SALY' THEN 'saly' END;
 -- El estado de la entrega decide si el perfil puede seguir, con qué pendientes o si vuelve a la ficha.
 st:=CASE d->>'estado' WHEN 'FICHA_LISTA' THEN 'REVIEW_READY' WHEN 'CON_VACIOS' THEN 'REVIEW_READY_WITH_FINDINGS' WHEN 'LISTA_PARA_PRUEBAS' THEN 'REVIEW_READY_WITH_FINDINGS'
  WHEN 'CON_PREGUNTAS' THEN 'REVIEW_READY_WITH_FINDINGS' WHEN 'CON_CORRECCIONES' THEN 'RETURN_TO_WORKER' WHEN 'FALTA_REVISION' THEN 'RETURN_TO_WORKER' WHEN 'ENTRADA_INVALIDA' THEN 'NEEDS_SOURCE_CONTEXT' END;
 IF st IN ('RETURN_TO_WORKER','NEEDS_SOURCE_CONTEXT') THEN p:=jsonb_build_array(jsonb_build_object('code',d->>'estado'));
 ELSE
  SELECT coalesce(jsonb_agg(x),'[]') INTO f FROM (
   SELECT jsonb_build_object('kind','PENDIENTE','owner',v->>'define','count',v->'cantidad') x FROM jsonb_array_elements(d->'pendientes') v
   UNION ALL SELECT jsonb_build_object('kind','PUENTE','count',d->'puentes') WHERE coalesce(d->>'puentes','0')<>'0'
   UNION ALL SELECT jsonb_build_object('kind','PREGUNTA_AL_DUENO','count',d->'preguntas') WHERE coalesce(d->>'preguntas','0')<>'0') z;
 END IF;
 o:=private.lf_skill_native_review_accept_v1('PROGRAMMING_ANALYSIS_LF','3e129ec0b1a5c50caccdddbc6bbd565c251c1fcd',jsonb_build_object('execution_id',p_input->>'execution_id','runtime',p_input->'runtime',
  'request',jsonb_build_object('business',b,'effect','READ_ONLY','review_id',m,'as_of',d->>'leido_en','ficha_sha256',d->>'ficha_sha256'),
  'result',jsonb_build_object('skill_code','PROGRAMMING_ANALYSIS_LF','business',b,'review_id',m,'as_of',d->>'leido_en','no_write',true,'status',st,'estado',d->>'estado','modulo',m,
   'cambia',d->'cambia','en_espera',d->'en_espera','ficha_sha256',d->>'ficha_sha256','findings',f,'problems',p)));
 IF o->>'status' IS DISTINCT FROM 'COMPLETED' THEN RETURN o; END IF;
 IF NOT EXISTS(SELECT 1 FROM saly.nucleo_nodos n WHERE sc='saly' AND n.codigo=m UNION ALL SELECT 1 FROM lf_ops.nucleo_nodos n WHERE sc='lf_ops' AND n.codigo=m)
 THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_RESULT_NOT_SUPPORTED_BY_SOURCES','faults',jsonb_build_array(jsonb_build_object('code','MODULE_NOT_FOUND','where',m))); END IF;
 IF sc='saly' THEN SELECT jsonb_object_agg(e.regla,jsonb_build_object('version',e.version,'hash',v.hash)) INTO live FROM saly.nucleo_reglas_efectivas_v1(m,now()) e JOIN saly.nucleo_regla_versiones v USING(regla,version);
 ELSE SELECT jsonb_object_agg(e.regla,jsonb_build_object('version',e.version,'hash',v.hash)) INTO live FROM lf_ops.nucleo_reglas_efectivas_v1(m,now()) e JOIN lf_ops.nucleo_regla_versiones v USING(regla,version); END IF;
 -- Todos los defectos juntos: revisión del juez, regla que cambió, regla ajena al módulo y regla sin ubicar.
 SELECT coalesce(jsonb_agg(z.x ORDER BY z.x->>'where'),'[]') INTO faults FROM (
  SELECT jsonb_build_object('code','MODULE_WITHOUT_CURRENT_RULES','where',m) x WHERE live IS NULL
  UNION ALL SELECT jsonb_build_object('code','FICHA_WITHOUT_REVIEW','where','juez') WHERE d#>'{juez,completo}' IS DISTINCT FROM 'true'::jsonb OR d#>'{validador,ejecutado}' IS DISTINCT FROM 'true'::jsonb
   OR coalesce(d#>>'{juez,huella}','') !~ '^[0-9a-f]{64}$' OR coalesce(d->>'ficha_sha256','') !~ '^[0-9a-f]{64}$'
  UNION ALL SELECT jsonb_build_object('code','RULE_NOT_CURRENT_IN_MODULE','where',r->>'regla') FROM jsonb_array_elements(d->'reglas') r WHERE live IS NOT NULL AND NOT live ? coalesce(r->>'regla','')
  UNION ALL SELECT jsonb_build_object('code','RULE_VERSION_DIFFERS','where',r->>'regla','current',live->(r->>'regla')->'version') FROM jsonb_array_elements(d->'reglas') r
   WHERE live ? coalesce(r->>'regla','') AND jsonb_build_object('version',r->'version','hash',r->'hash') IS DISTINCT FROM live->(r->>'regla')
  UNION ALL SELECT jsonb_build_object('code','RULE_NOT_COVERED','where',k) FROM jsonb_object_keys(live) k
   WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(d->'reglas') r WHERE r->>'regla'=k) AND NOT (d->'fuera') ? k AND NOT (d->'en_espera') ? k) z;
 IF faults<>'[]' THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','SKILL_RESULT_NOT_SUPPORTED_BY_SOURCES','faults',faults); END IF;
 -- Las fuentes van sin texto: la respuesta puede quedar en un registro público.
 RETURN o||jsonb_build_object('sources',(SELECT jsonb_object_agg(format('supabase://%s.nucleo_regla_versiones/%s@%s',sc,r->>'regla',r->>'version'),jsonb_build_object('business',b,'state','PUBLICADA','sha256',r->>'hash')) FROM jsonb_array_elements(d->'reglas') r),
  'server_checks',(o->'server_checks')||jsonb_build_object('rules_matched',jsonb_array_length(d->'reglas'),'module_rules',(SELECT count(*) FROM jsonb_object_keys(live))));
END $h$;
REVOKE ALL ON FUNCTION public.lf_skill_h_programming_analysis_v1(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_skill_h_programming_analysis_v1(jsonb) TO service_role;
INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status)
VALUES('PROGRAMMING_ANALYSIS_LF','Llenar con las reglas y módulos publicados la ficha con la que se programa, separar lo que cambió de lo que sigue igual y controlarla antes de entregarla.','EJECUCION_PERFIL_LF','lf_skill_h_programming_analysis_v1','READ_ONLY',ARRAY['execution_id'],'READY');
INSERT INTO public.lf_skill_selection_registry_v1(skill_code,descriptor,source_kind,source_ref,source_revision,descriptor_status)
VALUES('PROGRAMMING_ANALYSIS_LF',$d${"schema_version": "LF_SKILL_SELECTION_DESCRIPTOR_V1", "description": "Llenar con las reglas y módulos publicados la ficha con la que se programa, separar lo que cambió de lo que sigue igual y controlarla antes de entregarla.", "selection_evidence": [{"kind": "PURPOSE", "value": "Llenar con las reglas y módulos publicados la ficha con la que se programa, separar lo que cambió de lo que sigue igual y controlarla antes de entregarla.", "source_section": "Para qué sirve"}, {"kind": "ACTIVATION", "value": "Cuando hay que programar una pantalla o un cambio de LF o SALY. No sirve para una consulta suelta ni para escribir código.", "source_section": "Cuándo se usa"}, {"kind": "BOUNDARY", "value": "Esta skill lee, llena y comprueba; no decide. Interpretar el pedido, medir el impacto y repartir los pendientes es del perfil Analista.", "source_section": "De quién es cada cosa"}]}$d$::jsonb,'GITHUB_SKILL','github://cristhianlujan/claude-persona-lf-patch/skills/programming_analysis/SKILL.md','gitblob:6e823287bf1cd30200511827d6c372acd108544e','CURRENT');
DO $post$
BEGIN
 IF public.lf_skill_h_programming_analysis_v1('{"execution_id":"NO-EXISTE"}')->>'status' IS DISTINCT FROM 'BLOCKED'
 OR EXISTS(SELECT 1 FROM public.lf_skill_selector_policy_v1 p WHERE p.skill_code='PROGRAMMING_ANALYSIS_LF')
 THEN RAISE EXCEPTION 'SKILL_CONNECT_READBACK_FAILED'; END IF;
END $post$;
COMMIT;
