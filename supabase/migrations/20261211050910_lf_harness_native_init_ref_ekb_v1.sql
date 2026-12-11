-- Learning-only: real producer/consumer URI discrepancy, repaired and retested.
BEGIN;
DO $ekb$
DECLARE code constant text:='LF-NATIVE-INIT-PRODUCER-REFERENCE-FIXTURE-001'; tr public.lf_operation_execution%ROWTYPE;
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code~'^[0-9]{14}_lf_harness_native_init_ref_ekb_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'EKB_TRAIN_AUTHORITY_REQUIRED'; END IF;
 IF NOT EXISTS(SELECT FROM public.lf_operation_execution e JOIN public.lf_operation_execution_steps s USING(execution_id)
 WHERE e.execution_id='EXEC-PROFILE-GATE2-9D0A0A53F13D0EF73A73FA88' AND e.manifest->>'caller_run_id'='48716777742'
 AND s.step_id='init_execution' AND s.status='STEP_PASS_WITH_EVIDENCE'
 AND s.evidence_payload->>'recorded_by_rpc'='lf_profile_execution_begin_v1'
 AND s.evidence_ref='supabase://public.lf_operation_execution/'||e.execution_id
 AND (SELECT count(DISTINCT p.pin_kind) FROM private.lf_execution_pins_v1 p WHERE p.execution_id=e.execution_id AND p.pin_kind IN ('OPERATION_REVISION','STEP_CONTRACT_SET','EFFECT_SCOPE','RULE_PACKAGE'))=4)
 THEN RAISE EXCEPTION 'EKB_NATIVE_READBACK_REQUIRED'; END IF;
 INSERT INTO transversal.error_knowledge
 (codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,frecuencia,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context,source_ref)
 VALUES(code,'TESTING','Fixture de consumidor reproduce una referencia de evidencia distinta del productor real',
 'El run 48715498766 rechazó la admisión nativa con NATIVE_FRESH_ADMISSION_IDENTITY_UNATTESTED. El productor oficial emite supabase://public.lf_operation_execution/<id>; el consumidor esperaba supabase://public/lf_operation_execution/<id>. 198 de 198 recibos canónicos observados usaban punto y cero barra.',
 'El test aislado replicó el literal incorrecto del consumidor en el doble del productor; no contrastó la referencia con el productor vigente. Error de contrato de integración, no de identidad OIDC.',
 'Prueba aislada PASS pero integración real bloqueada por representación divergente de una referencia canónica',
 'Resolver la definición exacta del productor y contrastar sus recibos reales antes de construir fixtures. Verificar preimagen y reproducir el rechazo con el formato real antes de corregir. No aceptar alias ni relajar identidad. Usar el productor real en pruebas cuando sea viable.',
 'PG17 job149750689836 reproduce rechazo y rollback, aplica #5762 y prueba ambos modos nativos. Merge 2146dc3ff2fce2cbaaf606293739d32cc5fb33d4 y Train48716483951 PASS. Retest real #5764 run48716777742 registró los cuatro pins y siete pasos aprobados, llegó a execute_profile. No acredita cierre del perfil ni conformidad normativa directa.',
 'HIGH',1,'I05C3-B3c','5762','ACTIVO',
 'https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48715498766/job/149748889348 ; https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48716777742',
 'DESIGN',ARRAY['GPT_NATIVE','CLAUDE_NATIVE','PROGRAMADOR'],'R2_NO_VE','PROCESS_DEPENDENT',
 'Adaptive Harness: integración productor de init con admisión estructural',
 'https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5762')
 ON CONFLICT(codigo) DO NOTHING;
 IF NOT EXISTS(SELECT FROM public.lf_error_knowledge e WHERE e.codigo=code AND e.validacion LIKE '%48716777742%' AND e.prevencion LIKE '%No aceptar alias%')
 THEN RAISE EXCEPTION 'EKB_READBACK_MISSING_OR_CONFLICTING'; END IF;
END $ekb$;
COMMIT;
