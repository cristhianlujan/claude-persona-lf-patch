-- SALY F3: distinguir integridad host con bytes reales de transporte/proveedor real.
BEGIN;

INSERT INTO transversal.error_knowledge
(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
VALUES
(
 'SALY-F3-HOST-HARNESS-SYNTHETIC-EVIDENCE-20261128-001',
 'TESTING',
 'Harness HOST01/HOST02 previo usaba bytes sintéticos y proveedor simulado',
 'El harness introducido en PR #4851 ejercitaba el gate de integridad con bytes sintéticos y, para HOST01, una llamada a ProviderProbe local que devolvía un recibo simulado. Sus salidas HOST01|PASS_HARNESS y HOST02|PASS_HARNESS demostraban únicamente la lógica local del harness; no acreditaban que el activo LF real hubiese sido verificado ni que existiera transporte nativo o recepción por un proveedor real.',
 'Se reutilizó una fixture sintética para validar la estructura del gate y el nombre PASS_HARNESS podía interpretarse fuera de contexto como evidencia material de transporte. Faltaba anclar el caso al archivo oficial por bytes/hash y prohibir explícitamente la llamada al proveedor en el cierre host-only.',
 'SYNTHETIC_HARNESS_MISREAD_AS_TRANSPORT_EVIDENCE',
 'Para HOST01/HOST02 materializar bytes reales de la referencia oficial, verificar tamaño y SHA-256 antes del test, alterar exactamente un byte conservando la referencia para el negativo y usar un callback de proveedor que falle si es invocado. Separar siempre evidencia de integridad host de evidencia de transporte/proveedor. No promover F3B-05/06/07 a PASS sin llamada real, recibo real y fallo real de proveedor.',
 'PR #4861 exact head 57ab846a426d2ac6460365798b38ab1b72ff70f4, SALY Creative Order PG17 run 46191973083 / job 141124597067 SUCCESS: HOST01|PASS sobre 4934 bytes reales, sha256=fea2a1315c7548d7534b52b9102706bd7e075a095bbf34c22e466af18e12fb8c, provider_calls=0, native_transmitted=false, receipt=none; HOST02|PASS con exactamente 1 byte mutado, expected_sha256=fea2a1315c7548d7534b52b9102706bd7e075a095bbf34c22e466af18e12fb8c, mutated_sha256=4e9abc9e47bbc647a4f9c229f3828abd4c9860e215e1515e95b64d5cb1f4f4dc, provider_calls=0, native_transmitted=false, receipt=none. AUTH-EXEC01 permaneció NO_ACREDITADO_HISTORICAMENTE. Merge Train PR #4861=269d2b18152d374f83cbf1a38f76c8fda2862e9b.',
 'HIGH',
 1,
 'SALY_F3_HOST_REAL_ASSET_C1_C3_20261128',
 '#4861',
 'ACTIVO',
 'PR #4851 evidenció HOST01/HOST02 como PASS_HARNESS con fixture sintética. PR #4861 sustituyó esa evidencia por el activo oficial LF_BRAND_SHIELD_GREEN_TRANSPARENT_64.png, Drive 1e0mWnZ38G9qLazIe4mCHeO0IcrMcHPmC, 4934 bytes, SHA-256 fea2a1315c7548d7534b52b9102706bd7e075a095bbf34c22e466af18e12fb8c. El negativo conserva la referencia y cambia un solo byte; SHA-256 mutado 4e9abc9e47bbc647a4f9c229f3828abd4c9860e215e1515e95b64d5cb1f4f4dc. Ningún caso llama al proveedor. F3B-05/06/07 siguen NOT_PROVEN.',
 'CONSTRUCTION',
 ARRAY['CLAUDE_NATIVE','PROGRAMADOR'],
 'R2_NO_VE',
 'PROCESS_DEPENDENT',
 'SALY Fabrica Digital F3 host integrity C1-C3',
 'https://github.com/cristhianlujan/claude-persona-lf-patch/pull/4861'
)
ON CONFLICT (codigo) DO UPDATE
SET frecuencia=transversal.error_knowledge.frecuencia+1,
    ultima_vez=clock_timestamp(),
    validacion=EXCLUDED.validacion,
    evidencia=EXCLUDED.evidencia,
    updated_at=clock_timestamp();

INSERT INTO transversal.best_practices(categoria,titulo,practica,evidencia)
SELECT
 'SALY_CREATIVE_F3',
 '[SALY-F3-BP-REAL-BYTES-BEFORE-PROVIDER-20261128] Integridad host se prueba con bytes oficiales y proveedor prohibido',
 'En un gate pre-provider, descargar/materializar el activo oficial, fijar tamaño y SHA-256, probar igualdad sin transmitir y probar divergencia alterando exactamente un byte con la misma referencia. El callback de proveedor debe fallar si se invoca. Etiquetar la evidencia como integridad host; nunca como recepción/transporte real.',
 'PR #4861 exact head 57ab846a426d2ac6460365798b38ab1b72ff70f4: HOST01 sha256 fea2a1315c7548d7534b52b9102706bd7e075a095bbf34c22e466af18e12fb8c, 4934 bytes, provider_calls=0; HOST02 expected fea2a1315c7548d7534b52b9102706bd7e075a095bbf34c22e466af18e12fb8c vs mutated 4e9abc9e47bbc647a4f9c229f3828abd4c9860e215e1515e95b64d5cb1f4f4dc, mutated_bytes=1, provider_calls=0. Merge 269d2b18152d374f83cbf1a38f76c8fda2862e9b. F3B-05/06/07 NOT_PROVEN.'
WHERE NOT EXISTS (
 SELECT 1 FROM transversal.best_practices
 WHERE titulo='[SALY-F3-BP-REAL-BYTES-BEFORE-PROVIDER-20261128] Integridad host se prueba con bytes oficiales y proveedor prohibido'
);

DO $qa$
BEGIN
 IF NOT EXISTS (
   SELECT 1 FROM public.lf_error_knowledge
   WHERE codigo='SALY-F3-HOST-HARNESS-SYNTHETIC-EVIDENCE-20261128-001'
     AND evidencia LIKE '%fea2a1315c7548d7534b52b9102706bd7e075a095bbf34c22e466af18e12fb8c%'
     AND evidencia LIKE '%4e9abc9e47bbc647a4f9c229f3828abd4c9860e215e1515e95b64d5cb1f4f4dc%'
     AND evidencia LIKE '%F3B-05/06/07 siguen NOT_PROVEN%'
     AND prevencion LIKE '%callback de proveedor que falle%'
 ) THEN
   RAISE EXCEPTION 'SALY_F3_HOST_REAL_ASSET_EKB_READBACK_MISSING';
 END IF;

 IF (SELECT count(*) FROM transversal.best_practices
     WHERE titulo='[SALY-F3-BP-REAL-BYTES-BEFORE-PROVIDER-20261128] Integridad host se prueba con bytes oficiales y proveedor prohibido')<>1
 THEN
   RAISE EXCEPTION 'SALY_F3_HOST_REAL_ASSET_BP_READBACK_INVALID';
 END IF;

 RAISE NOTICE 'SALY_F3_HOST_REAL_ASSET_EKB_READBACK|PASS';
END
$qa$;

COMMIT;
