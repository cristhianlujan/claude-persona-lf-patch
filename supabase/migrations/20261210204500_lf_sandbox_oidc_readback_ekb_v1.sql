-- EKB only: resolved OIDC request composition failure; no runtime or ACL changes.
BEGIN;
DO $ekb$
BEGIN
 IF EXISTS (SELECT 1 FROM public.lf_error_knowledge
 WHERE codigo='LF-SANDBOX-OIDC-EMPTY-READBACK-20261210-001'
 OR patron='OIDC_COMPONENT_READBACK_EMPTY_QUERY') THEN
   RAISE EXCEPTION 'LF_SANDBOX_OIDC_EKB_DUPLICATE';
 END IF;
 INSERT INTO public.lf_error_knowledge
 (id,codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,primera_vez,ultima_vez,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref,created_at,updated_at)
 VALUES
 (gen_random_uuid(),'LF-SANDBOX-OIDC-EMPTY-READBACK-20261210-001','TRANSPORT',
 'Solicitud OIDC de descubrimiento modular rechazada por consulta de componentes vacía',
 'Dos solicitudes de descubrimiento CURRENT del descriptor Sandbox devolvieron HTTP 400 antes de obtener un readback verificado; la segunda ocurrió con V2 ya CURRENT.',
 'La solicitud contenía components=[] y no incluía dependency_checks, comparisons, CHECKPOINT ni PINNED_REVISION. El contrato vigente component_readback_contract.mjs rechaza esa combinación como INVALID_REQUEST: empty query. La respuesta HTTP no expuso el detalle en el log; el cambio focal a la consulta válida produjo HTTP 200 con verified=true.',
 'OIDC_COMPONENT_READBACK_EMPTY_QUERY',
 'Antes de enviar, validar la consulta con el contrato canónico: incluir componentes o consultas permitidas, o CHECKPOINT/PINNED_REVISION con execution_id según corresponda. No rotar OIDC ni ampliar ACL por un HTTP 400 contractual. Capturar fallo, reproducir, contrastar fuente exacta, corregir solo el input y verificar el readback; no confundir HTTP 200 con selección de oferta ni autorización de efectos.',
 'Negativos reales: run 48584610177 y run 48639409099, HTTP 400 verified=false. Positivo focal #5730: run 48639768384 job 149485801112, HTTP 200 verified=true, 4524.77 ms. La selección exacta requiere el contenido del recibo; no se acredita por esta entrada EKB.',
 'HIGH',2,'2026-12-10T15:47:00Z'::timestamptz,'2026-12-10T20:24:02Z'::timestamptz,'LF_SANDBOX_20261210','#5730','RESUELTO',
 'https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48639768384 | artifact 16452004468 | SHA256 26db4461fe23906b9741d6e514f3a1c1710826328b876c82cd3fbe4831842126 | fuente main 9c166abbb578abf9c70e5817fa1add600b9cab72 | checkpoint #5680/7599501035',
 'VALIDATION',ARRAY['PROGRAMADOR','CI_ROUTER']::text[],'R5_EROSION_PROCESO','LOUD_EARLY','LF Sandbox V2 / LF_COMPONENT_READBACK_V1','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5730',clock_timestamp(),clock_timestamp());
 IF (SELECT count(*) FROM public.lf_error_knowledge WHERE codigo='LF-SANDBOX-OIDC-EMPTY-READBACK-20261210-001' AND frecuencia=2 AND estado='RESUELTO')<>1 THEN
   RAISE EXCEPTION 'LF_SANDBOX_OIDC_EKB_READBACK';
 END IF;
END $ekb$;
COMMIT;
