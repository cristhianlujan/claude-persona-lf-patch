-- #5685: precisión transversal de identidad técnica desde chat; sin grants ni activación.
BEGIN;
DO $stage$
DECLARE v record; p jsonb; r jsonb; e jsonb; tests jsonb; j jsonb; 
  other_before jsonb; other_after jsonb; lf_before jsonb; saly_before jsonb;
  missing_key text; missing_input jsonb; rejected boolean; error_message text;
  code constant text := 'AUTHORIZED_RESTRICTION_PROVENANCE';
  previous_hash constant text := '3ac5dd52b5ffe592d7d605cf96bfa09d9d38118e7084415b447a8bbcaeb99c51';
  version_hash constant text := 'c41b825f9935eb434d9e091137ce7e0f777ea85b047cd54921235babba318853';
  package_hash constant text := '01ec24a8344629e0b508077fcb6ec30e669fd085ec1d740d7e08575547476bd2';
BEGIN
  SELECT * INTO STRICT v FROM plataforma.nucleo_regla_versiones WHERE regla=code AND estado='PUBLICADA' AND vigente_hasta IS NULL;
  IF v.version<>1 OR v.hash IS DISTINCT FROM previous_hash OR v.plazo_dias<>0
     OR plataforma.nucleo_config_num_v1('NUCLEO.PLAZO_IMPLEMENTACION_DIAS')<>15
     OR NOT EXISTS (SELECT 1 FROM plataforma.nucleo_reglas WHERE codigo=code AND familia='GOVERNANCE_APPROVAL' AND estado='VIGENTE')
     OR NOT EXISTS (SELECT 1 FROM plataforma.nucleo_aplicaciones WHERE regla=code AND nodo='GLOBAL' AND modo='FIJA') THEN
    RAISE EXCEPTION 'CHAT_SERVICE_AUTHORITY_PREIMAGE_DRIFT';
  END IF;
  SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) INTO other_before FROM plataforma.nucleo_regla_versiones x WHERE regla<>code;
  SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) INTO lf_before FROM lf_ops.nucleo_regla_versiones x;
  SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) INTO saly_before FROM saly.nucleo_regla_versiones x;
  SELECT jsonb_agg(jsonb_build_object('casuistica',casuistica,'entrada',entrada,'esperado',esperado) ORDER BY n) INTO tests
  FROM plataforma.nucleo_regla_pruebas WHERE regla=code AND version=1;
  IF jsonb_array_length(tests) IS DISTINCT FROM 16 THEN RAISE EXCEPTION 'CHAT_SERVICE_AUTHORITY_TEST_PREIMAGE'; END IF;
  -- Missing facts are exceptions in the canonical evaluator, not boolean results.
  -- Keep the prior 16 canonical cases; assert all 5 missing facts separately.
  FOREACH missing_key IN ARRAY ARRAY['restriction_decision_semantic_parity','restriction_approval_and_origin_valid','human_decision_authority_receipt_valid','applicability_exclusion_positive_authority','restriction_scope_and_existing_controls_valid'] LOOP
    missing_input:='{"restriction_decision_semantic_parity":true,"restriction_approval_and_origin_valid":true,"human_decision_authority_receipt_valid":true,"applicability_exclusion_positive_authority":true,"restriction_scope_and_existing_controls_valid":true}'::jsonb - missing_key;
    rejected:=false;
    BEGIN
      PERFORM plataforma.nucleo_eval_v1(v.condicion,missing_input);
    EXCEPTION WHEN SQLSTATE 'P0001' THEN
      GET STACKED DIAGNOSTICS error_message=MESSAGE_TEXT;
      IF error_message IS DISTINCT FROM 'NUCLEO_EVAL_HECHO_SIN_VALOR: '||missing_key THEN RAISE; END IF;
      rejected:=true;
    END;
    IF rejected IS NOT TRUE THEN RAISE EXCEPTION 'CHAT_SERVICE_AUTHORITY_MISSING_FACT_NOT_REJECTED %',missing_key; END IF;
  END LOOP;
  RAISE NOTICE 'CHAT_SERVICE_AUTHORITY_MISSING_FACT_PASS 5/5';
  p:=v.ficha||jsonb_build_object('tipo','CAMBIO','descripcion',v.descripcion||$delta$ Precisión de autoridad para operaciones originadas en chat (mandato #5685): cuando el canal no provea identidad humana autenticada, no exigir enrolamiento o login individual como precondición de una operación técnica ya autorizada por contrato. Resolver la identidad técnica administrativa o delegada desde el registro y transporte autenticado existentes bajo LF_GOVERNANCE, con rol y alcance efectivos acreditados; no asumir que LF_GOVERNANCE o SUPER_ADMIN_GOVERNANCE sean credenciales, ni codificar un usuario humano fijo. Vincular identidad técnica, operación, capacidad, dominio, entorno, efecto permitido y recibo a la ejecución exacta; reutilizar el mecanismo común con mínimo privilegio y bloqueo ante autoridad ausente, cruce de alcance o efecto no autorizado. Registrar por separado origen conversacional, procedencia nativa y ejecutor técnico. Si se requiere decisión humana, conservar el recibo auténtico exigido por contrato; nombre de chat, propietario registrado o rol técnico no sustituyen autenticación ni decisión. Si no se requiere, acreditar su no aplicabilidad mediante el contrato, sin fabricar un recibo humano. No conceder permisos, activar autoridades candidatas ni habilitar producción por esta precisión. Complementa NATIVE_EXECUTOR_PROVENANCE, DATABASE_ACCESS_ISOLATION y STAGE_APPROPRIATE_GENERIC_CONTRACT. Homologación de la distinción vigente entre autoridad, rol y procedencia; no certifica consumo.$delta$,'plazo_dias',0,
      'origen',jsonb_build_object('tipo','CHAT','ref','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5685','solicitante','Cristhian Lujan'),'pruebas',tests);
  r:=plataforma.nucleo_regla_proponer_v1(p,false);
  IF r->>'resultado' IS DISTINCT FROM 'EVALUADA_SIN_ESCRIBIR' OR (r->>'bloqueantes')::int IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'CHAT_SERVICE_AUTHORITY_PREFLIGHT %',r; END IF;
  r:=plataforma.nucleo_regla_proponer_v1(p,true);
  IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' OR (r->>'version')::int IS DISTINCT FROM 2 THEN RAISE EXCEPTION 'CHAT_SERVICE_AUTHORITY_PROPOSAL %',r; END IF;
  IF plataforma.nucleo_hash_paquete_v1(code,2) IS DISTINCT FROM package_hash
     OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones WHERE regla=code AND version=2 AND hash=version_hash AND estado='CANDIDATA' AND condicion=v.condicion AND efecto=v.efecto AND autoridad=v.autoridad AND impacto=v.impacto)
     OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') x WHERE x.regla=code AND x.version=1)
     OR EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') x WHERE x.regla=code AND x.version<>1) THEN RAISE EXCEPTION 'CHAT_SERVICE_AUTHORITY_PACKAGE_OR_PREMATURE_PUBLICATION'; END IF;
  e:=plataforma.nucleo_regla_evaluar_v1(code,false);
  IF e->>'decision' IS DISTINCT FROM 'BLOQUEADA' THEN RAISE EXCEPTION 'CHAT_SERVICE_AUTHORITY_UNJUDGED_NOT_BLOCKED %',e; END IF;
  RAISE NOTICE 'CHAT_SERVICE_AUTHORITY_PROPOSAL_PASS 16/16 %',package_hash;
  j:=jsonb_build_object('regla',code,'hash_evaluado',package_hash,'veredicto','PASS','juez','GPT-6.2','modo','CONTEXTO_ACTUAL','revisor_es_productor',true,'llamadas_modelo',0,
    'evidencia_ref','https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5685#issuecomment-7571918837',
    'puntajes',$scores${"CAL_CLARIDAD":{"puntaje":1},"CAL_ACCIONABLE":{"puntaje":1},"CAL_ALCANCE":{"puntaje":1},"SEM_NO_DUPLICA":{"puntaje":1},"SEM_NO_CONTRADICE":{"puntaje":1},"COH_TEXTO_CONDICION":{"puntaje":0.9,"observacion":"Hechos existentes acreditados por contrato, recibo y alcance; no certifica identidad real ni runtime."},"COH_EFECTO":{"puntaje":1}}$scores$::jsonb);
  PERFORM plataforma.nucleo_juicio_registrar_v1(j);
  e:=plataforma.nucleo_regla_promover_v1(code);
  IF e->>'resultado' IS DISTINCT FROM 'PROMOVIDA_AUTO' THEN RAISE EXCEPTION 'CHAT_SERVICE_AUTHORITY_PROMOTION %',e; END IF;
  IF NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones a JOIN plataforma.nucleo_regla_versiones b ON b.regla=a.regla AND b.version=2
      WHERE a.regla=code AND a.version=1 AND a.hash=previous_hash AND a.estado='PUBLICADA' AND a.vigente_hasta=b.publicada_desde
        AND b.hash=version_hash AND b.estado='PUBLICADA' AND b.vigente_hasta IS NULL AND b.plazo_dias=0 AND b.publicada_desde=b.exigible_desde
        AND b.condicion=a.condicion AND b.efecto=a.efecto)
     OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') x WHERE x.regla=code AND x.version=2)
     OR EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') x WHERE x.regla=code AND x.version<>2)
     OR (SELECT count(*) FROM plataforma.nucleo_regla_pruebas WHERE regla=code AND version=2)<>16
     OR plataforma.nucleo_config_num_v1('NUCLEO.PLAZO_IMPLEMENTACION_DIAS')<>15 THEN RAISE EXCEPTION 'CHAT_SERVICE_AUTHORITY_READBACK'; END IF;
  SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) INTO other_after FROM plataforma.nucleo_regla_versiones x WHERE regla<>code;
  IF other_after IS DISTINCT FROM other_before
    OR lf_before IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) FROM lf_ops.nucleo_regla_versiones x)
    OR saly_before IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(x) ORDER BY regla,version) FROM saly.nucleo_regla_versiones x) THEN RAISE EXCEPTION 'CHAT_SERVICE_AUTHORITY_UNRELATED_DRIFT'; END IF;
  RAISE NOTICE 'CHAT_SERVICE_AUTHORITY_PROMOTION_PASS V2; 16/16 normative cases; no changes LF/SALY';
END $stage$;
COMMIT;
