-- Learning only. Reuse governed Migration Train and existing EKB. No runtime changes.
BEGIN;
DO $ekb$
DECLARE tr public.lf_operation_execution%ROWTYPE; r record; m constant text := '[HARNESS_CONTINUITY_TRANSPORT_V1]';
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_harness_continuity_transport_ekb_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'EKB_TRAIN_AUTHORITY_REQUIRED'; END IF;
 -- Extend existing generic network finding, rather than duplicate its root cause.
 UPDATE transversal.error_knowledge k
 SET prevencion=concat_ws(E'\n\n',k.prevencion,m||' Si Git local falla por DNS, comprobar el conector autorizado. Usar Git Data API: leer head/tree, construir árbol mínimo, verificar bytes y actualizar ref sin force con head esperado; reconsultar ref y PR. No confundir fallo de transporte con rechazo de gobernanza.'),
 validacion=concat_ws(E'\n\n',k.validacion,m||' SALY P4: seis archivos leídos remotamente, cinco hashes declarados coincidentes, cero binarios privados; recuperación observada. No prueba automatización universal.'),
 evidencia=concat_ws(E'\n\n',k.evidencia,m||' https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5951')
 WHERE k.codigo='SCHEDULED-TASK-SANDBOX-EGRESS-NONDIAGNOSTIC-001' AND strpos(coalesce(k.evidencia,''),m)=0;
 IF NOT EXISTS(SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo='SCHEDULED-TASK-SANDBOX-EGRESS-NONDIAGNOSTIC-001' AND strpos(k.prevencion,m)>0 AND strpos(k.validacion,m)>0 AND strpos(k.evidencia,m)>0) THEN RAISE EXCEPTION 'EKB_COMPLEMENT_READBACK_MISMATCH'; END IF;
 FOR r IN SELECT * FROM (VALUES
 ('GIT_PR_READBACK_TRANSIENT_STALE','TRANSPORT','Readback remoto transitorio después de actualizar referencia Git','El update_ref fue exitoso pero la primera consulta del PR devolvió el SHA anterior.','Observaciones remotas temporalmente inconsistentes; no se aisló si fue caché o propagación.','GIT_REF_UPDATED_PR_READBACK_PREVIOUS_HEAD','No repetir el push: consultar ref Git directo y head del PR, aceptar sólo revisión esperada, tolerar revisión anterior conocida en ventana acotada; escalar divergencia persistente o revisión ajena.','Se observó convergencia de ref y PR al commit esperado sin otro push. El Train ya contiene comprobación acotada de propagación; no se cambia su lógica.','https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5951'),
 ('CI_CHANGESET_COVERAGE_INCOMPLETE','VALIDATION','Manifiesto de solución incompleto frente al diff real','PASE rechazó aplicabilidad por seis archivos nuevos no declarados.','La persistencia añadió archivos sin completar el manifiesto de la misma solución.','FAIL_CI_PLAN_APPLICABILITY_UNRESOLVED:CLASSIFICATION_REQUIRED','Antes de publicar, cotejar diff base/head con manifiesto único y familias fijas vigentes; clasificar cada ruta nueva, sin cambiar controles ni incluir rutas ajenas. Revalidar revisión exacta.','Cobertura corregida 15/15; PASE, Merge Gate y Merge Train exitosos. No se modificó el router ni se omitieron controles.','https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49427140243')
 ) AS u(codigo,categoria,titulo,descripcion,causa,patron,prevencion,validacion,source_ref) LOOP
 IF EXISTS(SELECT 1 FROM transversal.error_knowledge k WHERE k.codigo<>r.codigo AND k.patron=r.patron) THEN RAISE EXCEPTION 'EKB_SEMANTIC_DUPLICATE_PATTERN:%',r.codigo; END IF;
 INSERT INTO transversal.error_knowledge(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
 VALUES(r.codigo,r.categoria,r.titulo,r.descripcion,r.causa,r.patron,r.prevencion,r.validacion,'HIGH',1,'HARNESS_CONTINUITY','ACTIVO',m||' '||r.source_ref,'VALIDATION',ARRAY['GPT_NATIVE','CLAUDE_NATIVE','PROGRAMADOR'],'R2_NO_VE','PROCESS_DEPENDENT','Continuidad transversal de persistencia y CI',r.source_ref)
 ON CONFLICT(codigo) DO NOTHING;
 IF NOT EXISTS(SELECT 1 FROM public.lf_error_knowledge k WHERE k.codigo=r.codigo AND k.patron=r.patron AND k.causa_raiz=r.causa AND k.prevencion=r.prevencion AND k.validacion=r.validacion AND strpos(k.evidencia,m)>0) THEN RAISE EXCEPTION 'EKB_NEW_READBACK_MISMATCH:%',r.codigo; END IF;
 END LOOP;
END $ekb$;
COMMIT;
