-- Pone al día el registro de PROGRAMMING_ANALYSIS_LF con la v0.7 (diez dimensiones) que trae este mismo PR.
-- En la función de 20261224164124 solo cambia la huella del programa (carpeta runtime). Sigue de solo lectura.
-- Va junto con el código: por separado, el Analista respondería RUNTIME_NOT_CURRENT.
-- Vuelta atrás: revertir el código y repetir esta migración con los valores de metadata.previous y la huella 3e129ec0b1a5c50caccdddbc6bbd565c251c1fcd.
BEGIN;
DO $fn$
DECLARE f regprocedure:='public.lf_skill_h_programming_analysis_v1(jsonb)'::regprocedure;
BEGIN
 -- Reemplaza una sola huella y comprueba el cuerpo exacto antes y después; permisos y dueño se conservan.
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'b6418656812a386e271ee086bacdd923' THEN RAISE EXCEPTION 'SKILL_HANDLER_CHANGED_SINCE_REVIEW'; END IF;
 EXECUTE replace(pg_get_functiondef(f),'3e129ec0b1a5c50caccdddbc6bbd565c251c1fcd','260219a25d7559bcdee48fa17a9c384b180c620c');
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=f) IS DISTINCT FROM 'f2e56c93bbb5c21407a97e7f5584606c' THEN RAISE EXCEPTION 'SKILL_HANDLER_READBACK_FAILED'; END IF;
END $fn$;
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
