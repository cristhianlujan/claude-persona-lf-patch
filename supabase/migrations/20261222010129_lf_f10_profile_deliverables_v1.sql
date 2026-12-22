-- F10 #6045. Solo datos. El paso 70 consume collections.
-- Las referencias documentan el cotejo de oficio y no activan lógica nueva.
BEGIN;
DO $load$
DECLARE
  item record;
  current_value jsonb;
BEGIN
  -- El catálogo reducido solo materializa datos. Si hay consumidor, vínculo
  -- de perfiles o contrato de Procesos, exigir la revisión exacta de #6374.
  IF (to_regprocedure('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)') IS NOT NULL
      OR to_regclass('public.lf_operation_step_judge_bindings') IS NOT NULL
      OR EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO'
        AND config_key='DELIVERABLE_REQUIRED:PERFIL-PROCESS-ARCHITECT-LF'))
  AND (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
      WHERE oid=to_regprocedure('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'))
     IS DISTINCT FROM '736ac79a698bc466742512e0d292d46efa158c88dbb9e33fc416d9454f03d778'
  THEN RAISE EXCEPTION 'F10: revisar el consumidor del paso 70 y repetir la prueba de compatibilidad'; END IF;
  FOR item IN SELECT * FROM (VALUES
  ('DELIVERABLE_REQUIRED:PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',
   $ref${
  "type": "repair",
  "version": 1,
  "collections": [
    "causal_chain",
    "closure_proof.proof_obligations"
  ],
  "references": [
    {
      "subject": "Vínculo del validador de Evidence Lineage",
      "sources": [
        "github:issues/6439",
        "github:pull/6387",
        "profiles/systemic_root_cause_repair_lf/contracts/main_contract.md"
      ],
      "expected": [
        "Rastrear síntoma, primer control y escape hasta la fuente.",
        "Acreditar vínculo, autoridad y efecto con pruebas de cierre.",
        "Si ya está resuelto, explicar con evidencia por qué no se necesita otra reparación."
      ]
    }
  ]
}$ref$::jsonb),
  ('DELIVERABLE_REQUIRED:PERFIL-QUALITY-PACK',
   $ref${
  "type": "quality_review",
  "version": 1,
  "collections": [
    "evidence_map"
  ],
  "references": [
    {
      "subject": "SALY Carga Masiva",
      "sources": [
        "supabase://saly.nucleo_regla_versiones",
        "github:pull/5000@e0468cc6b76d063cfb08e22d8e2c5fde5e0e8202",
        "github:issues/6325"
      ],
      "rule_ids": [
        "SALY-CMO-001",
        "SALY-CMO-002",
        "SALY-CMO-003",
        "SALY-CMO-004",
        "SALY-CMO-005",
        "SALY-CMO-006",
        "SALY-CMO-007",
        "SALY-CMO-008",
        "SALY-CMO-009",
        "SALY-CMO-011",
        "SALY-CMO-012",
        "SALY-CMO-013",
        "SALY-CMO-014",
        "SALY-CMO-015",
        "SALY-CMO-016",
        "SALY-CMO-017",
        "SALY-CMO-018",
        "SALY-CMO-019",
        "SALY-CMO-020",
        "SALY-CMO-021",
        "SALY-CMO-022",
        "SALY-CMO-023",
        "SALY-CMO-024",
        "SALY-CMO-025",
        "SALY-CMO-026",
        "SALY-CMO-027",
        "SALY-CMO-028",
        "SALY-CMO-029",
        "SALY-CMO-031",
        "SALY-CMO-032",
        "SALY-CMO-033",
        "SALY-CMO-034",
        "SALY-CMO-035",
        "SALY-CMO-036",
        "SALY-CMO-037",
        "SALY-CMO-038",
        "SALY-CMO-039",
        "SALY-CMO-040",
        "SALY-CMO-041",
        "SALY-CMO-042",
        "SALY-CMO-043",
        "SALY-CMO-044",
        "SALY-CMO-045",
        "SALY-CMO-046",
        "SALY-CMO-047",
        "SALY-CMO-048",
        "SALY-CMO-049",
        "SALY-CMO-050",
        "SALY-CMO-051",
        "SALY-CMO-052",
        "SALY-CMO-053",
        "SALY-CMO-054",
        "SALY-CMO-055",
        "SALY-CMO-056",
        "SALY-CMO-057",
        "SALY-CMO-058"
      ],
      "expected": [
        "Una evidencia comprobable por regla proyectada, identificador, revisión, hallazgo y fuente.",
        "Distinguir regla candidata de regla vigente y detectar cruces por dependencia."
      ]
    }
  ]
}$ref$::jsonb),
  ('DELIVERABLE_REQUIRED:PERFIL-PRODUCT-DIRECTOR-LF',
   $ref${
  "type": "product_decision",
  "version": 1,
  "collections": [
    "deliverable_created.acceptance_criteria"
  ],
  "references": [
    {
      "subject": "Homologación CMO con ONB y RGL",
      "sources": [
        "github:issues/6362",
        "github:pull/5000@e0468cc6b76d063cfb08e22d8e2c5fde5e0e8202",
        "supabase://saly.nucleo_regla_versiones"
      ],
      "rule_ids": [
        "CMO-005",
        "CMO-009",
        "CMO-011",
        "CMO-016",
        "CMO-042",
        "CMO-043",
        "CMO-044"
      ],
      "expected": [
        "Por regla, condición y comprobación observable, dependencia y límite de autoridad."
      ]
    }
  ]
}$ref$::jsonb),
  ('DELIVERABLE_REQUIRED:PERFIL-EVIDENCE-LINEAGE-REVIEWER-LF',
   $ref${
  "type": "evidence_lineage",
  "version": 1,
  "collections": [
    "evidence_map"
  ],
  "references": [
    {
      "subject": "Alcance GATE2 OIDC de D06 fuera de Procesos",
      "sources": [
        "github:pull/6341",
        "github:issues/6350",
        "supabase://private.lf_execution_transition_receipts_v1"
      ],
      "expected": [
        "Correlacionar ejecución, emisor, paso, modo y hash verificable por tramo.",
        "Contrastar n de m, bloqueos y órdenes de recuperación con los recibos de la ventana solicitada."
      ]
    }
  ]
}$ref$::jsonb),
  ('DELIVERABLE_REQUIRED:PERFIL-UI-ARCHITECT',
   $ref${
  "type": "ui_spec",
  "version": 1,
  "collections": [
    "deliverable_created.component_tree",
    "deliverable_created.states"
  ],
  "references": [
    {
      "subject": "SALY Home v2 pedido 25",
      "sources": [
        "supabase://saly.creative_orders/25",
        "supabase://saly.creative_order_items?order_id=25"
      ],
      "state": "ADELANTO_EN_PROCESO",
      "expected": [
        "Aviso y enlace Ver estado.",
        "Saldo disponible, CTA y próximo descuento.",
        "Cuatro accesos y cuatro destinos de navegación del pedido.",
        "Relacionar estado y componente sin inventar acciones."
      ]
    }
  ]
}$ref$::jsonb)
  ) AS items(k,v) ORDER BY k LOOP
    PERFORM pg_advisory_xact_lock(hashtextextended('NUCLEO:'||item.k,0));
    IF EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key=item.k) THEN
      IF NOT EXISTS (SELECT FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key=item.k
         AND value_type='JSON' AND value_status='REAL' AND valid_from<=now() AND config_value::jsonb=item.v)
         OR (SELECT count(*) FROM plataforma.config_global WHERE scope='NUCLEO' AND config_key=item.k)<>1
      THEN RAISE EXCEPTION 'F10: reconciliar versión existente o programada de % antes de reintentar',item.k; END IF;
    ELSE
      INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description)
      VALUES ('NUCLEO',item.k,item.v::text,'JSON','REAL','Paso 70 · colecciones obligatorias por perfil y referencia documental de oficio. F10 #6045.');
    END IF;
    SELECT config_value::jsonb INTO STRICT current_value FROM plataforma.config_global
     WHERE scope='NUCLEO' AND config_key=item.k AND value_type='JSON' AND value_status='REAL' AND valid_from<=now();
    IF current_value IS DISTINCT FROM item.v
    THEN RAISE EXCEPTION 'F10: recuperar valor efectivo de % y contrastar con la fuente',item.k; END IF;
  END LOOP;
END $load$;
COMMIT;
