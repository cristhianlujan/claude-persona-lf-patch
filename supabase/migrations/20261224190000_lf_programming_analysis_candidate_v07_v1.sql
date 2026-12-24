-- Pone al día el registro de PROGRAMMING_ANALYSIS_LF con la v0.7 (diez dimensiones) que trae este mismo PR.
-- La función es la misma de 20261224164124; solo cambia la huella del programa (carpeta runtime). Sigue de solo lectura.
-- Va junto con el código: por separado, el Analista respondería RUNTIME_NOT_CURRENT.
-- Vuelta atrás: revertir el código y repetir esta migración con los valores de metadata.previous y la huella 3e129ec0b1a5c50caccdddbc6bbd565c251c1fcd.
BEGIN;
DO $pre$
BEGIN
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.lf_skill_h_programming_analysis_v1(jsonb)'::regprocedure) IS DISTINCT FROM 'b6418656812a386e271ee086bacdd923'
 THEN RAISE EXCEPTION 'SKILL_HANDLER_CHANGED_SINCE_REVIEW'; END IF;
END $pre$;
CREATE OR REPLACE FUNCTION public.lf_skill_h_programming_analysis_v1(p_input jsonb)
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
 o:=private.lf_skill_native_review_accept_v1('PROGRAMMING_ANALYSIS_LF','260219a25d7559bcdee48fa17a9c384b180c620c',jsonb_build_object('execution_id',p_input->>'execution_id','runtime',p_input->'runtime',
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
DO $reg$
DECLARE n integer;
BEGIN
 UPDATE public.lf_skill_selection_registry_v1 SET source_revision='gitblob:87897bde2d88329044299118a2c5ad957381c332',synced_at=now()
  WHERE skill_code='PROGRAMMING_ANALYSIS_LF' AND descriptor_status='CURRENT' AND source_revision='gitblob:6e823287bf1cd30200511827d6c372acd108544e';
 GET DIAGNOSTICS n = ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'Se esperaba actualizar 1 ficha de búsqueda y fueron %',n; END IF;
 -- El commit de fusión todavía no existe: la procedencia queda en las huellas de los archivos.
 UPDATE public.lf_activos a
    SET version='v0.7-candidate',
        rol_arquitectura='Skill del Analista: llena la ficha para programar, responde diez dimensiones, la controla y la revisa con su juez, en cinco pasos. Registro de inventario sin runtime.',
        raw_payload=(a.raw_payload-'source_pr'-'source_merge_sha')||jsonb_build_object('source_blob_sha1','87897bde2d88329044299118a2c5ad957381c332','manifest_blob_sha1','f74ca7b3c82965baaabe7fb9ba9110fc49dad328'),
        metadata=(a.metadata-'source_merge_sha')||jsonb_build_object('source_blob_sha1','87897bde2d88329044299118a2c5ad957381c332','previous',jsonb_build_object(
         'version',a.version,'rol_arquitectura',a.rol_arquitectura,'source_pr',a.raw_payload->'source_pr','source_merge_sha',a.raw_payload->'source_merge_sha',
         'source_blob_sha1',a.raw_payload->'source_blob_sha1','manifest_blob_sha1',a.raw_payload->'manifest_blob_sha1')),
        updated_at=now(),updated_by_execution_id='MIG-LF-PROGRAMMING-ANALYSIS-CANDIDATE-V07-V1'
  WHERE a.codigo_activo='PROGRAMMING_ANALYSIS_LF' AND a.tipo_activo='SKILL' AND a.version='v0.6-candidate' AND a.archived_at IS NULL;
 GET DIAGNOSTICS n = ROW_COUNT;
 IF n<>1 THEN RAISE EXCEPTION 'Se esperaba actualizar 1 registro y fueron %',n; END IF;
END $reg$;
COMMIT;
