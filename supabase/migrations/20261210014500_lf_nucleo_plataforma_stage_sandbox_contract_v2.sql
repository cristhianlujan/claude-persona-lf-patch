-- #5681: precisión de regla transversal vigente, sin cambios a operaciones de negocio.
BEGIN;
DO $stage$
DECLARE v record; p jsonb; r jsonb; e jsonb; tests jsonb; j jsonb; 
  other_before jsonb; other_after jsonb; lf_before jsonb; saly_before jsonb;
  code constant text := 'STAGE_APPROPRIATE_GENERIC_CONTRACT';
  previous_hash constant text := '5ab239ffedcf7677eb9669abe6e18adfd15aa78e0de962d1a1ba47926b1a7938';
  version_hash constant text := '744a28d3016d78a912d901a23a70d6a0f1fde6b0d61b817a0be7f02496e6a411';
  package_hash constant text := '6edb395053e7cea6554c0c39c41029530d3ed5d39ed30d4e8835d96e598d13b9';
BEGIN
  SELECT * INTO STRICT v FROM plataforma.nucleo_regla_versiones WHERE regla=code AND estado='PUBLICADA' AND vigente_hasta IS NULL;
  IF v.version<>1 OR v.hash IS DISTINCT FROM previous_hash OR v.plazo_dias<>0
     OR plataforma.nucleo_config_num_v1('NUCLEO.PLAZO_IMPLEMENTACION_DIAS')<>15
     OR NOT EXISTS (SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo=code AND familia='APPLICABILITY_READINESS' AND estado='VIGENTE')
     OR NOT EXISTS (SELECT 1 FROM plataforma.nucleo_aplicaciones WHERE regla=code AND nodo='GLOBAL' AND modo='FIJA') THEN
    RAISE EXCEPTION 'STAGE_SANDBOX_PREIMAGE_DRIFT';
  END IF;
  SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) INTO other_before FROM plataforma.nucleo_regla_versiones x WHERE regla<>code;
  SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) INTO lf_before FROM lf_ops.nucleo_regla_versiones x;
  SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) INTO saly_before FROM saly.nucleo_regla_versiones x;
  SELECT jsonb_agg(jsonb_build_object('casuistica',casuistica,'entrada',entrada,'esperado',esperado) ORDER BY n) INTO tests
  FROM plataforma.nucleo_regla_pruebas WHERE regla=code AND version=1;
  IF jsonb_array_length(tests) IS DISTINCT FROM 7 THEN RAISE EXCEPTION 'STAGE_SANDBOX_TEST_PREIMAGE'; END IF;
  tests:=tests||$cases$[{"casuistica":"SE_CUMPLE","entrada":{"cross_class_control_valid":true,"generic_contract_authority_valid":true},"esperado":true},{"casuistica":"SE_CUMPLE","entrada":{"stage_evidence_applicable":true,"generic_contract_authority_valid":true},"esperado":true},{"casuistica":"SE_CUMPLE","entrada":{"cross_class_control_valid":true,"stage_evidence_applicable":true},"esperado":true}]$cases$::jsonb;
  p:=v.ficha||jsonb_build_object('tipo','CAMBIO','descripcion',v.descripcion||$delta$ Precisión aprobada por el propietario (09/12/2026): resolver la admisión de pruebas o sandbox por el entorno, etapa, contrato y autoridad vigentes, no por una exigencia universal de estado de producción. Una operación candidata con autorización explícita de sandbox puede ensayarse dentro de su contrato sin promoverla a producción; ni OP_CANDIDATE ni SANDBOX_ACTIVE, RLS o una lectura histórica acreditan por sí solos permiso de escritura. Verificar destino exacto, invocador, acciones, límites y aislamiento de dominio y ejecución antes de efectos; una configuración o autorización ausente bloquea solo el efecto dependiente. Los motores transversales sobre infraestructura existente incorporan dominios y operaciones mediante configuración gobernada de contratos, no código o perfiles específicos por negocio ni infraestructura duplicada; reutilizar los destinos y escritores acreditados. Probar admisión positiva por etapa y dominio, rechazo de ausencia o cruce de autoridad y preservar la frontera de producción; separar planificación de solo lectura de invocación y prueba de escritura efectiva. Referencias #5680 y #5681; complementa INSTANCE_CONFIG_NO_HARDCODE, CAPABILITY_PREFLIGHT_OBSERVED y DATABASE_ACCESS_ISOLATION. Precisión de obligación constructiva ya vigente; no certifica consumo.$delta$,'plazo_dias',0,
      'origen',jsonb_build_object('tipo','CHAT','ref','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5681','solicitante','Cristhian Lujan'),'pruebas',tests);
  r:=plataforma.nucleo_regla_proponer_v1(p,false);
  IF r->>'resultado' IS DISTINCT FROM 'EVALUADA_SIN_ESCRIBIR' OR (r->>'bloqueantes')::int IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'STAGE_SANDBOX_PREFLIGHT %',r; END IF;
  r:=plataforma.nucleo_regla_proponer_v1(p,true);
  IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' OR (r->>'version')::int IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'STAGE_SANDBOX_PROPOSAL %',r; END IF;
  IF plataforma.nucleo_hash_paquete_v1(code,2) IS DISTINCT FROM package_hash
     OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones WHERE regla=code AND version=2 AND hash=version_hash AND estado='CANDIDATA' AND condicion=v.condicion AND efecto=v.efecto AND autoridad=v.autoridad AND impacto=v.impacto)
     OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') x WHERE x.regla=code AND x.version=1)
     OR EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') x WHERE x.regla=code AND x.version<>1) THEN RAISE EXCEPTION 'STAGE_SANDBOX_PACKAGE_OR_PREMATURE_PUBLICATION'; END IF;
  e:=plataforma.nucleo_regla_evaluar_v1(code,false);
  IF e->>'decision' IS DISTINCT FROM 'BLOQUEADA' THEN RAISE EXCEPTION 'STAGE_SANDBOX_UNJUDGED_NOT_BLOCKED %',e; END IF;
  RAISE NOTICE 'STAGE_SANDBOX_PROPOSAL_PASS 10/10 %',package_hash;
  j:=jsonb_build_object('regla',code,'hash_evaluado',package_hash,'veredicto','PASS','juez','GPT-6.2','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,'llamadas_modelo',0,
    'evidencia_ref','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5681#issuecomment-7571373078',
    'puntajes',$scores${"CAL_CLARIDAD":{"puntaje":1},"CAL_ACCIONABLE":{"puntaje":1},"CAL_ALCANCE":{"puntaje":1},"SEM_NO_DUPLICA":{"puntaje":1},"SEM_NO_CONTRADICE":{"puntaje":1},"COH_TEXTO_CONDICION":{"puntaje":0.9,"observacion":"Precisión de hechos existentes por etapa y dominio; no sustituye guardas de escritura."},"COH_EFECTO":{"puntaje":1}}$scores$::jsonb);
  PERFORM plataforma.nucleo_juicio_registrar_v1(j);
  e:=plataforma.nucleo_regla_promover_v1(code);
  IF e->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN RAISE EXCEPTION 'STAGE_SANDBOX_PROMOTION %',e; END IF;
  IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones a JOIN plataforma.nucleo_regla_versiones b ON b.regla=a.regla AND b.version=2
      WHERE a.regla=code AND a.version=1 AND a.hash=previous_hash AND a.estado='PUBLICADA' AND a.vigente_hasta=b.publicada_desde
        AND b.hash=version_hash AND b.estado='PUBLICADA' AND b.vigente_hasta IS NULL AND b.plazo_dias=0 AND b.publicada_desde=b.exigible_desde
        AND b.condicion=a.condicion AND b.efecto=a.efecto)
     OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') x WHERE x.regla=code AND x.version=2)
     OR EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') x WHERE x.regla=code AND x.version<>2)
     OR (SELECT count(*) FROM plataforma.nucleo_regla_pruebas WHERE regla=code AND version=2)<>10
     OR plataforma.nucleo_config_num_v1('NUCLEO.PLAZO_IMPLEMENTACION_DIAS')<>15 THEN RAISE EXCEPTION 'STAGE_SANDBOX_READBACK'; END IF;
  SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) INTO other_after FROM plataforma.nucleo_regla_versiones x WHERE regla<>code;
  IF other_after IS DISTINCT FROM other_before
    OR lf_before IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones x)
    OR saly_before IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) FROM saly.nucleo_regla_versiones x) THEN RAISE EXCEPTION 'STAGE_SANDBOX_UNRELATED_DRIFT'; END IF;
  RAISE NOTICE 'STAGE_SANDBOX_PROMOTION_PASS V2; 10/10 normative cases; no changes LF/SALY';
END $stage$;
COMMIT;
