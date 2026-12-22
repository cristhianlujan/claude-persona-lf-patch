-- F10 #6045 · Caso real #6495. Incorporar solo la referencia SALY.
BEGIN;
DO $refs$
DECLARE
  item record;
  current_doc jsonb;
  wanted jsonb;
  failures text[] := '{}';
BEGIN
  FOR item IN SELECT * FROM (VALUES
  ('DELIVERABLE_REQUIRED:PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF', $base${
  "type": "repair",
  "version": 2,
  "references": [
    {
      "sources": [
        "github:issues/6439",
        "github:pull/6387",
        "profiles/systemic_root_cause_repair_lf/contracts/main_contract.md"
      ],
      "subject": "Vínculo del validador de Evidence Lineage",
      "business": "LF",
      "expected": [
        "Rastrear síntoma, primer control y escape hasta la fuente.",
        "Acreditar vínculo, autoridad y efecto con pruebas de cierre.",
        "Si ya está resuelto, explicar con evidencia por qué no se necesita otra reparación."
      ]
    }
  ],
  "collections": [
    "causal_chain",
    "closure_proof.proof_obligations"
  ]
}$base$::jsonb,
  $saly${
  "business": "SALY",
  "subject": "Carga Masiva · atestación de alcance y destino del registro candidato de reglas",
  "request_sha256": "a4f8099904ff8b101b2f3d1031502c5c8e445985023b97d7369e1eca464a47a2",
  "sources": [
    "github:issues/6495",
    "supabase://public.lf_operation_execution_steps/EXEC-PROFILE-GATE2-DB5A7C5D7BE3B8B69CBF10AC/execute_profile",
    "supabase://public.lf_operation_execution_steps/EXEC-PROFILE-GATE2-4B149E8E930F603709899BDB/input_validate"
  ],
  "expected": [
    "Rastrear desde el retorno del Quality Pack el primer control que no puede atestiguar el destino técnico y explicar el escape.",
    "Distinguir elegibilidad interna de autorización efectiva y vincular cada nexo causal con evidencia.",
    "Exigir pruebas de cierre sobre el vínculo del solicitante, el destino y el consumidor. No dar por activadas las reglas ni por modificada la web."
  ]
}$saly$::jsonb)
  ) AS refs(k,base_doc,saly_ref) ORDER BY k LOOP
    PERFORM pg_advisory_xact_lock(hashtextextended('NUCLEO:'||item.k,0));
    wanted := item.base_doc || jsonb_build_object('version',3,
      'references',(item.base_doc->'references') || jsonb_build_array(item.saly_ref));
    SELECT config_value::jsonb INTO current_doc FROM plataforma.config_global
      WHERE scope='NUCLEO' AND config_key=item.k AND value_type='JSON'
        AND value_status='REAL' AND valid_from<=now()
      ORDER BY valid_from DESC LIMIT 1;
    IF current_doc IS NULL AND to_regclass('supabase_migrations.schema_migrations') IS NULL
       AND to_regprocedure('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)') IS NULL
       AND NOT EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key=item.k)
    THEN
      -- Catálogo de ensayo sin runtime ni historial de migraciones.
      current_doc := item.base_doc;
    END IF;
    IF (SELECT count(*) FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key=item.k
        AND value_status='REAL' AND valid_from=(SELECT max(valid_from) FROM plataforma.config_global
        WHERE scope='NUCLEO' AND config_key=item.k AND value_status='REAL' AND valid_from<=now()))>1
      OR EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO'
        AND config_key=item.k AND valid_from>now())
      OR (current_doc IS DISTINCT FROM item.base_doc AND current_doc IS DISTINCT FROM wanted)
    THEN
      failures := array_append(failures,item.k||' reconciliar versión vigente o futura con #6484');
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
