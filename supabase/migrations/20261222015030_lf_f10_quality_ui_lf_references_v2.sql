-- F10 #6045. Referencias documentales LF. Preservar el contrato SALY de #6449.
BEGIN;
DO $refs$
DECLARE
  item record;
  current_doc jsonb;
  wanted jsonb;
  -- El catálogo reducido de PG17 no reproduce #6449. Las bases íntegras
  -- fijadas abajo permiten construir v2 desde cero únicamente sin runtime.
  empty_catalog boolean := to_regclass('supabase_migrations.schema_migrations') IS NULL
    AND to_regprocedure('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)') IS NULL
    AND NOT EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO'
      AND config_key IN ('DELIVERABLE_REQUIRED:PERFIL-QUALITY-PACK','DELIVERABLE_REQUIRED:PERFIL-UI-ARCHITECT'));
  failures text[] := '{}';
BEGIN
  FOR item IN SELECT * FROM (VALUES
('DELIVERABLE_REQUIRED:PERFIL-QUALITY-PACK', $base${"type": "quality_review", "version": 1, "references": [{"sources": ["supabase://saly.nucleo_regla_versiones", "github:pull/5000@e0468cc6b76d063cfb08e22d8e2c5fde5e0e8202", "github:issues/6325"], "subject": "SALY Carga Masiva", "expected": ["Una evidencia comprobable por regla proyectada, identificador, revisión, hallazgo y fuente.", "Distinguir regla candidata de regla vigente y detectar cruces por dependencia."], "rule_ids": ["SALY-CMO-001", "SALY-CMO-002", "SALY-CMO-003", "SALY-CMO-004", "SALY-CMO-005", "SALY-CMO-006", "SALY-CMO-007", "SALY-CMO-008", "SALY-CMO-009", "SALY-CMO-011", "SALY-CMO-012", "SALY-CMO-013", "SALY-CMO-014", "SALY-CMO-015", "SALY-CMO-016", "SALY-CMO-017", "SALY-CMO-018", "SALY-CMO-019", "SALY-CMO-020", "SALY-CMO-021", "SALY-CMO-022", "SALY-CMO-023", "SALY-CMO-024", "SALY-CMO-025", "SALY-CMO-026", "SALY-CMO-027", "SALY-CMO-028", "SALY-CMO-029", "SALY-CMO-031", "SALY-CMO-032", "SALY-CMO-033", "SALY-CMO-034", "SALY-CMO-035", "SALY-CMO-036", "SALY-CMO-037", "SALY-CMO-038", "SALY-CMO-039", "SALY-CMO-040", "SALY-CMO-041", "SALY-CMO-042", "SALY-CMO-043", "SALY-CMO-044", "SALY-CMO-045", "SALY-CMO-046", "SALY-CMO-047", "SALY-CMO-048", "SALY-CMO-049", "SALY-CMO-050", "SALY-CMO-051", "SALY-CMO-052", "SALY-CMO-053", "SALY-CMO-054", "SALY-CMO-055", "SALY-CMO-056", "SALY-CMO-057", "SALY-CMO-058"]}], "collections": ["evidence_map"]}$base$::jsonb,
 $lf${
  "business": "LF",
  "subject": "LF B2B-CARGA-002 Wizard de nueva carga",
  "request_sha256": "fb5904213ce57ca90c55d5c1a85e3ed364dff964ec4aea84e6be0efa875da88e",
  "sources": [
    "supabase://public.lf_operation_execution_steps/EXEC-PROFILE-GATE2-497B6E82FA5593B0F03CB10C/input_validate",
    "supabase://lf_ops.pantallas/44@v0.3",
    "supabase://lf_ops.reglas/B2B-RULE-LOAD-WIZARD-001",
    "supabase://public.lf_operation_execution_steps/EXEC-PROFILE-GATE2-100EAF5F03DA504596AC0706/execute_profile"
  ],
  "expected": [
    "Revisar el artefacto de origen antes de emitir dictamen. Distinguir reglas vigentes de candidatas sin promoverlas.",
    "Validar tres pasos: modalidad y formato, preparación del archivo y resultado de validación. Sin cuarto paso ni procesamiento definitivo.",
    "Omitir mapeo en formato LF, comprobar transición a B2B_LOAD_VALIDADO y salida a detalle o historial."
  ]
}$lf$::jsonb),
('DELIVERABLE_REQUIRED:PERFIL-UI-ARCHITECT', $base${"type": "ui_spec", "version": 1, "references": [{"state": "ADELANTO_EN_PROCESO", "sources": ["supabase://saly.creative_orders/25", "supabase://saly.creative_order_items?order_id=25"], "subject": "SALY Home v2 pedido 25", "expected": ["Aviso y enlace Ver estado.", "Saldo disponible, CTA y próximo descuento.", "Cuatro accesos y cuatro destinos de navegación del pedido.", "Relacionar estado y componente sin inventar acciones."]}], "collections": ["deliverable_created.component_tree", "deliverable_created.states"]}$base$::jsonb,
 $lf${
  "business": "LF",
  "subject": "LF B2B-AUTH-002 Recuperar acceso",
  "request_sha256": "c54ddde926fc9d61cd15b734ed00b74782b15a18d1ae0f005843bfb1e8d267e4",
  "sources": [
    "supabase://public.lf_operation_execution_steps/EXEC-PROFILE-GATE2-832249B2458ECE52B8FEDEDE/input_validate",
    "supabase://lf_ops.pantallas/52@v0.1",
    "supabase://lf_ops.reglas/B2B-RULE-AUTH-027",
    "supabase://lf_ops.reglas/B2B-RULE-AUTH-028"
  ],
  "expected": [
    "Vincular campo de correo, acción de solicitar código y estados de respuesta con el árbol de componentes.",
    "Enviar solo correo validado. No pedir contraseña en esta pantalla.",
    "Misma respuesta visible y navegación con correo válido exista o no la cuenta. AUTH-027 y AUTH-028 son candidatas."
  ]
}$lf$::jsonb)
  ) AS refs(k,base_doc,lf_ref) ORDER BY k LOOP
    PERFORM pg_advisory_xact_lock(hashtextextended('NUCLEO:'||item.k,0));
    wanted := item.base_doc || jsonb_build_object('version',2,
      'references',(item.base_doc->'references') || jsonb_build_array(item.lf_ref));
    SELECT config_value::jsonb INTO current_doc FROM plataforma.config_global
      WHERE scope='NUCLEO' AND config_key=item.k AND value_type='JSON'
        AND value_status='REAL' AND valid_from<=now()
      ORDER BY valid_from DESC LIMIT 1;
    IF empty_catalog AND current_doc IS NULL THEN
      current_doc := item.base_doc;
    END IF;
    IF EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO'
        AND config_key=item.k AND valid_from>now())
      OR (current_doc IS DISTINCT FROM item.base_doc AND current_doc IS DISTINCT FROM wanted)
    THEN
      failures := array_append(failures,item.k||' reconciliar versión vigente o futura con #6449');
      CONTINUE;
    END IF;
    IF current_doc = item.base_doc THEN
      INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
      VALUES ('NUCLEO',item.k,wanted::text,'JSON','REAL','F10 #6045 · Referencias SALY y LF, sin cambio de colecciones.');
    END IF;
    SELECT config_value::jsonb INTO current_doc FROM plataforma.config_global
      WHERE scope='NUCLEO' AND config_key=item.k AND value_status='REAL' AND valid_from<=now()
      ORDER BY valid_from DESC LIMIT 1;
    IF current_doc IS DISTINCT FROM wanted THEN
      failures := array_append(failures,item.k||' verificar vigencia y contenido antes de reintentar');
    END IF;
  END LOOP;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION 'F10 %',failures; END IF;
END $refs$;
COMMIT;
