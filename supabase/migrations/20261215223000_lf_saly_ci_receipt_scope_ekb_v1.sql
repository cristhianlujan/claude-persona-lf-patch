-- Learning only: existing EKB and governed Merge Train. No runtime or authority changes.
BEGIN;
DO $ekb$
DECLARE tr public.lf_operation_execution%ROWTYPE; n integer;
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_saly_ci_receipt_scope_ekb_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'EKB_TRAIN_AUTHORITY_REQUIRED'; END IF;
 SELECT count(*) INTO n FROM transversal.error_knowledge
 WHERE codigo='SALY-P5-RECEIPT-SCOPE-20261215-001' OR patron='CI_RECEIPT_FOREIGN_PRODUCER_SCOPE';
 IF n>1 THEN RAISE EXCEPTION 'EKB_EXISTING_PATTERN_AMBIGUOUS'; END IF;
 IF n=0 THEN
 INSERT INTO transversal.error_knowledge
 (codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
 VALUES ('SALY-P5-RECEIPT-SCOPE-20261215-001','TRANSPORT',
 'Recibo CI de productor ajeno no acredita al productor objetivo',
 'Un run y SHA compartidos no acreditan el productor objetivo. La identidad OIDC del carrier de perfiles tampoco sustituye admisión y despacho de capacidades.',
 'Selección de recibo por run sin vincular productor/job y confusión de autenticación OIDC con autoridad operativa.',
 'CI_RECEIPT_FOREIGN_PRODUCER_SCOPE',
 'Consumir el lector canónico con repositorio, SHA, run, intento, job y digest exactos. Preservar fixture_only y effect_authority. Recuperar la declaración de productor, despacho Ledger y revisión independiente existentes antes de acreditar; no ampliar ACL ni convertir CI en juicio.',
 'Job P5 terminal 152275965842: 4 recibos sintéticos por versión; 6 SEALED, 272 vínculos, 27 pedidos, rollback PASS. El anclaje y el dictamen oficiales no están acreditados.',
 'HIGH',1,'SALY_P5_RECONCILIATION','ACTIVO',
 'Merge 511312a7; snapshot histórico readback idéntico al preflight; 0 activaciones SALY y 0 recibos Ledger para el HEAD final del PR y merge.',
 'VALIDATION',ARRAY['PROGRAMADOR','CI_ROUTER']::text[],'R5_EROSION_PROCESO','LOUD_EARLY',
 'Harness specialized receipt / SALY P5', 'https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49466451397');
 ELSE
 UPDATE transversal.error_knowledge
 SET evidencia=concat_ws(E'\n',evidencia,'Reconciliación: la evidencia CI aislada no sustituye despacho productor, Ledger o juicio independiente.')
 WHERE codigo='SALY-P5-RECEIPT-SCOPE-20261215-001' OR patron='CI_RECEIPT_FOREIGN_PRODUCER_SCOPE';
 END IF;
 IF (SELECT count(*) FROM transversal.error_knowledge WHERE codigo='SALY-P5-RECEIPT-SCOPE-20261215-001' OR patron='CI_RECEIPT_FOREIGN_PRODUCER_SCOPE')<>1
 THEN RAISE EXCEPTION 'EKB_READBACK_INVALID'; END IF;
END $ekb$;
COMMIT;
