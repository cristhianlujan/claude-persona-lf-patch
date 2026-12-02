-- EKB only: actual V4.3 rollout observations, no product changes.
BEGIN;
DO $ekb$
DECLARE v_n integer;
BEGIN
 IF EXISTS (SELECT 1 FROM public.lf_error_knowledge WHERE codigo IN
 ('SALY-V43-CANDIDATE-LOG-TRANSPORT-20261202-001','SALY-V43-CI-PATH-COVERAGE-20261202-001')) THEN
   RAISE EXCEPTION 'SALY_V43_EKB_DUPLICATE';
 END IF;
 UPDATE public.lf_error_knowledge SET frecuencia=coalesce(frecuencia,0)+1,
 ultima_vez=clock_timestamp(),updated_at=clock_timestamp(),
 evidencia=concat_ws(' | ',nullif(evidencia,''),'Recurrencia 2026-12-02 SALY V4.3: sustitución JavaScript interpretó secuencia de reemplazo y duplicó texto YAML; run push 46901062183 falló tras PR #5046. PR #5047 corrige y agrega parseo PyYAML, bash -n y marcadores únicos. CI optical 143532448143 PASS; brief operativo 46902351867 SUCCESS.')
 WHERE codigo='CI-004';
 GET DIAGNOSTICS v_n=ROW_COUNT;
 IF v_n<>1 THEN RAISE EXCEPTION 'SALY_V43_EKB_CI004_CARDINALITY'; END IF;
 INSERT INTO public.lf_error_knowledge
 (id,codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,primera_vez,ultima_vez,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref,created_at,updated_at)
 VALUES
 (gen_random_uuid(),'SALY-V43-CANDIDATE-LOG-TRANSPORT-20261202-001','TRANSPORT',
 'Recuperación de candidato entre ejecuciones falla aunque el render original fue exitoso',
 'Pedido 28, candidato 1 exitoso y OCR 9/9; la iteración 2 falló antes de renderizar al recuperar el log del job 143536513423.',
 'La única ruta gh api actions/jobs/id/logs devolvió exit 1. El motivo remoto exacto no fue expuesto por el proceso.',
 'SINGLE_CROSS_RUN_LOG_TRANSPORT',
 'Probar el transporte entre ejecuciones reales; usar alternativas acotadas al run/job autorizado, proteger credenciales en redirecciones y comprobar SHA del PNG y recibo. Fallar cerrado sin regenerar ni sustituir el candidato.',
 'PR #5048: test ART_CANDIDATE_LOG_TRANSPORT_FALLBACK_PASS y 17 checks verdes. Reintento operativo 46904287574 SUCCESS y candidato 2 con OCR 9/9, QA 5/6.',
 'HIGH',1,clock_timestamp(),clock_timestamp(),'SALY_V43_20261202','#5048','RESUELTO',
 'Run fallido 46903030205 job 143537546177; reintento 46904287574 job 143542087535; SHA b4be61e5f3ea085482cd4e59c18c838d18561cbc78162555f2ffb06e7ee238ec.',
 'VALIDATION',ARRAY['PROGRAMADOR','CI_ROUTER']::text[],'R5_EROSION_PROCESO','LOUD_EARLY','SALY Fábrica Digital V4.3','https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5048',clock_timestamp(),clock_timestamp()),
 (gen_random_uuid(),'SALY-V43-CI-PATH-COVERAGE-20261202-001','CI_EVIDENCE',
 'Los cambios en el director V4.3 no disparaban su workflow de pruebas',
 'El primer HEAD del PR #5048 no lanzó optical porque el filtro paths omitía el runtime y test V4.3.',
 'Dependencias nuevas no incluidas en el filtro de activación del workflow de pruebas.',
 'CI_TRIGGER_PATH_INCOMPLETE',
 'Inventariar runtime, tests y carrier en paths; verificar que la corrida corresponde al HEAD y contiene las pruebas específicas antes de Train.',
 'PR #5048 agrega rutas; HEAD 49024fbb54a891a1104584f16ba107f2990d9b18 con optical 143539955186 SUCCESS y marcador ART_DIRECTOR_AND_POSTPRODUCTION_PASS.',
 'HIGH',1,clock_timestamp(),clock_timestamp(),'SALY_V43_20261202','#5048','RESUELTO',
 'HEAD inicial d39e72b1bdc52e39a6e91cd135780358b2d5ff82 sin optical; HEAD corregido con 17 SUCCESS y 3 SKIPPED.',
 'VALIDATION',ARRAY['PROGRAMADOR','CI_ROUTER']::text[],'R5_EROSION_PROCESO','PROCESS_DEPENDENT','SALY Fábrica Digital V4.3','https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5048',clock_timestamp(),clock_timestamp());
 IF (SELECT count(*) FROM public.lf_error_knowledge WHERE codigo IN
 ('SALY-V43-CANDIDATE-LOG-TRANSPORT-20261202-001','SALY-V43-CI-PATH-COVERAGE-20261202-001'))<>2 THEN
 RAISE EXCEPTION 'SALY_V43_EKB_READBACK'; END IF;
END $ekb$;
COMMIT;
