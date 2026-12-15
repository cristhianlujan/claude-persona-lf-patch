-- EKB candidate only; do not apply outside the authorized migration train.
BEGIN;
INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
SELECT 'SALY-P5-RECEIPT-SCOPE-20261215-001','TRANSPORT',
 'Recibo CI de productor ajeno no acredita al productor objetivo',
 'El job paginado del Harness verificó Shadow Ledger, no SALY P5, aunque compartían SHA y run. El productor P5 sí emitió su marcador terminal.',
 'El job consumidor estaba ligado al nombre y artefacto del productor Shadow Ledger. La identidad OIDC nativa de perfiles además tiene alcance PROFILE_NATIVE_CONTINUATION_ONLY, no autorización P5 acreditada.',
 'CI_RECEIPT_FOREIGN_PRODUCER_SCOPE',
 'Vincular repositorio, SHA, run, intento, nombre de job, artefacto y digest exactos; consumir con el lector canónico y preservar fixture_only=true y effect_authority=false. Resolver autoridad del Edge por contrato; no ampliar ACL ni convertir CI en juicio independiente.',
 'Auditoría: job P5 152275965842 y consumidor 152276471826 del run 49466451397; readback consumido apunta al job 152275965850. Reparación candidata pendiente de CI exacto y acreditación OIDC, Ledger y juicio.',
 'HIGH',1,'SALY_P5_RECONCILIATION','ACTIVO',
 'Merge 511312a76ea508438cef7d4464131aef3564de91; readback Supabase 6 SEALED, 272 vínculos, 27 pedidos, 0 activaciones; 0 recibos Ledger para SHA candidato y merge.',
 'VALIDATION',ARRAY['PROGRAMADOR','CI_ROUTER']::text[],'R5_EROSION_PROCESO','LOUD_EARLY',
 'SALY P5 / Harness specialized receipt',
 'https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49466451397'
WHERE NOT EXISTS (SELECT 1 FROM transversal.error_knowledge WHERE codigo='SALY-P5-RECEIPT-SCOPE-20261215-001' OR patron='CI_RECEIPT_FOREIGN_PRODUCER_SCOPE');
DO $qa$
BEGIN
 IF (SELECT count(*) FROM transversal.error_knowledge WHERE codigo='SALY-P5-RECEIPT-SCOPE-20261215-001')<>1 THEN
   RAISE EXCEPTION 'SALY_P5_EKB_READBACK_INVALID';
 END IF;
END $qa$;
COMMIT;
