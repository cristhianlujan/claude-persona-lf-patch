-- F10 #6045. PRE_EKB_GATE via lf_write_pipeline_ekb_v1.
BEGIN;
-- lf_selector_descriptor_resync (PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF)
-- Generada por gen_selector_descriptor_resync.py: cada texto de evidencia del descriptor es literal en el
-- SKILL.md de github://cristhianlujan/claude-persona-lf-patch@9036c6c0a926646281b35bf59b386a94ad8f2700/profiles/systemic_root_cause_repair_lf/SKILL.md (blob dbe9f35f6b7ae4c63e7831d92c8db8bbd11d317d). Sin cambios de runtime, SKILL ni contrato.
DO $resync$
DECLARE
  n integer;
  v jsonb;
BEGIN
  SELECT count(*) INTO n FROM public.lf_profile_selection_registry_v1 WHERE profile_code='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND descriptor_status='STALE_SOURCE_CHANGED';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_PRESTATE_DRIFT:PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF:%', n; END IF;
  SELECT count(*) INTO n FROM public.lf_activos WHERE codigo_activo='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF' AND tipo_activo='PERFIL' AND archived_at IS NULL AND raw_payload->>'skill_sha'='dbe9f35f6b7ae4c63e7831d92c8db8bbd11d317d' AND metadata->>'entrypoint_sha'='dbe9f35f6b7ae4c63e7831d92c8db8bbd11d317d';
  IF n <> 1 THEN RAISE EXCEPTION 'SELECTOR_RESYNC_SOURCE_SHA_MISMATCH:PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF:%', n; END IF;
  v := public.lf_profile_selector_descriptor_sync_v1(
    'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF',
    '{"description": "Resolve recurrent or architecturally material incidents with evidence-grounded systemic root-cause reasoning and produce the minimum sufficient, implementable repair specification that eliminates the failure class rather than the first plausible local fix.", "schema_version": "LF_PROFILE_SELECTION_DESCRIPTOR_V1", "selection_evidence": [{"kind": "PURPOSE", "value": "Resolve recurrent or architecturally material incidents with evidence-grounded systemic root-cause reasoning and produce the minimum sufficient, implementable repair specification that eliminates the failure class rather than the first plausible local fix.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Use for recurrent failures, repeated local repairs, cross-run regressions, bypasses, replay/duplicate failures, partial-failure recovery defects, stale-state defects, authority/source contradictions, or incidents whose immediate cause is not sufficient to explain recurrence.", "source_section": "Activation"}, {"kind": "ACTIVATION", "value": "When ACT-0001 selects this profile for an LF profile update request, the profile MAY select and invoke only `PROFILE_UPDATE_APPLY`, exclusively for operation `ACTUALIZACION_PERFIL_LF`. This is a governed skill invocation, not a direct invocation of another profile and not authorization to write or activate any asset.", "source_section": "Governed profile update skill invocation"}, {"kind": "EXCLUSION", "value": "Do not use for simple deterministic defects whose cause and repair are already classified and covered by an existing EKB rule.", "source_section": "Activation"}, {"kind": "BOUNDARY", "value": "The profile designs and specifies the repair. By default it remains read-only. When the Router-selected execution carries a valid `repair_execution_authority` for an in-scope governed repair, the profile may also implement the minimum sufficient repair, perform required readback, and return control to the Router. It never self-authorizes writes, broadens scope, promotes/activates the repaired asset, or claims verification that was not observed.", "source_section": "Purpose"}, {"kind": "ACTIVATION", "value": "Resolve literal task, exact target, owner, active operation/step/binding and revision from authority. Preserve signed Router scope/authority packet; bind separate narrowing to parent/request/packet digest/current source.", "source_section": "Runtime method capsule"}]}'::jsonb,
    'GITHUB_SKILL',
    'github://cristhianlujan/claude-persona-lf-patch@9036c6c0a926646281b35bf59b386a94ad8f2700/profiles/systemic_root_cause_repair_lf/SKILL.md',
    'dbe9f35f6b7ae4c63e7831d92c8db8bbd11d317d',
    'SELECTOR-DESCRIPTOR-RESYNC');
  IF v->>'outcome' <> 'SYNCED' THEN RAISE EXCEPTION 'SELECTOR_RESYNC_FAILED:%', v; END IF;

  v := public.lf_profile_selector_catalog_v1();
  IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(v->'profiles') p
    WHERE p->>'profile_code'='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
      AND p->>'descriptor_status'='CURRENT'
      AND p->>'descriptor_source_revision'='dbe9f35f6b7ae4c63e7831d92c8db8bbd11d317d') THEN
    RAISE EXCEPTION 'SELECTOR_RESYNC_TARGET_NOT_CURRENT:%', 'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF';
  END IF;
END
$resync$;

DO $learning$
DECLARE
 tr text; item jsonb; receipt jsonb; code0 text; expected text;
 records jsonb := $lessons$[
  {
    "codigo": "PROFILE-QUALITY-BOUND",
    "categoria": "BUENA_PRACTICA",
    "lote_origen": "F10-6045",
    "source_context": "F10 · Cotejo del árbol del Reparador y separación de la evidencia UX local",
    "source_ref": "https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7954929422",
    "evidencia": "#6582. Cotejar por separado el SHA de escritura del paso 70 y el merge del Train. 887e4a05 y 9036c6c0 coinciden en árbol fe7232d6. Comparaciones 51082268514 y 51081736082 con S26 15/15 y regresión 18/18. El paso 90 de 6C744D28 requiere la primera identidad. PROFILE-REPAIR-CAUSAL-CHAIN-EMPTY recalificado en expedientes LF 7B29ECF5 y SALY 7C328C8E, 2/2 PASS 11/11 con digest verificado, 3 y 3 vínculos, 3 y 10 obligaciones. No implica aplicar reparaciones. UX LF ABDBDFDB H-021: 5/5 criterios documentales y 2/2 validaciones locales, sin PASS de producción. Resolver el vínculo canónico de pantalla antes de reanudar context_admission."
  }
]$lessons$::jsonb;
BEGIN
 SELECT execution_id INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
   AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
   AND e.target_code ~ '^[0-9]{14}_lf_f10_repair_readback_ekb_v1$'
   AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
   AND e.manifest->>'producer'='lf-migration-merge-train'
   AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_TRAIN_REQUIRED' USING HINT='Recover the authorized Train execution for this migration.'; END IF;

 FOR item IN SELECT value FROM jsonb_array_elements(records) LOOP
   code0:=item->>'codigo';
   expected:='RECURRENCE';
   PERFORM pg_advisory_xact_lock(hashtextextended('lf-pipeline-ekb:'||code0,0));
   -- El evento de la misma fuente prueba entrega previa, aun si otra
   -- recurrencia actualizó posteriormente source_ref en la ficha.
   IF NOT EXISTS (SELECT 1 FROM public.lf_eventos ev
     WHERE ev.entidad_tipo='LF_PIPELINE_EKB' AND ev.entidad_codigo=code0
       AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
       AND ev.payload->>'source_ref'=item->>'source_ref') THEN
     receipt:=public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',item,tr);
     IF receipt->>'classification' IS DISTINCT FROM expected
        OR receipt#>>'{readback,codigo}' IS DISTINCT FROM code0
        OR receipt#>>'{readback,source_ref}' IS DISTINCT FROM item->>'source_ref'
        OR receipt->>'event_id' IS NULL
     THEN RAISE EXCEPTION 'GOVERNANCE_APPROVAL_PROFILE_EKB_WRITER_REJECTED:%',code0
       USING HINT='Reconciliar la ocurrencia con el recibo del escritor antes de reintentar.'; END IF;
   END IF;
   IF (SELECT count(*) FROM public.lf_error_knowledge k
       JOIN public.lf_eventos ev ON ev.entidad_codigo=k.codigo AND ev.entidad_tipo='LF_PIPELINE_EKB'
       WHERE k.codigo=code0 AND upper(k.estado) IN ('ACTIVO','ACTIVE')
         AND strpos(k.evidencia,item->>'evidencia')>0
         AND ev.payload->>'classification'=expected
         AND ev.payload->>'producer'='LF_PIPELINE_EKB_WRITER_V1'
         AND ev.payload->>'source_ref'=item->>'source_ref'
         AND ev.payload->>'acceptance_declared'='false')<>1
   THEN RAISE EXCEPTION 'API_DATA_CONTRACT_PROFILE_EKB_READBACK_FAILED:%',code0
     USING HINT='Verificar ficha activa, evidencia y evento único para esta fuente.'; END IF;
 END LOOP;
END $learning$;
COMMIT;