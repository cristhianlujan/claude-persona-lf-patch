-- Read-only candidate projection for four published ENF_CI successors.
-- Caller supplies observed current rule pins, exact proposed event context,
-- origin and execution/step/RUN. No rule is written, published or granted authority.
WITH input AS (
 SELECT current_setting('lf.d06_binding_request')::jsonb p
), codes(code) AS (
 VALUES ('ENF_CI_PENDING'),('ENF_CI_REJECTED'),('ENF_CI_STALLED'),('ENF_CI_UNDETERMINED_EXPIRED')
), producer AS (
 SELECT private.lf_d06_ci_wait_fact_v1(p->>'execution_id',p->>'step_id',p->>'run_id') proof FROM input
), sources AS (
 SELECT c.code,v.version,v.hash,v.ficha,v.condicion,v.descripcion,v.plazo_dias,
        p,proof,
        (SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n)
         FROM plataforma.nucleo_regla_pruebas t WHERE t.regla=v.regla AND t.version=v.version) trials
 FROM input CROSS JOIN producer CROSS JOIN codes c
 JOIN plataforma.nucleo_regla_versiones v ON v.regla=c.code
 WHERE v.estado='PUBLICADA' AND v.publicada_desde<=now()
 AND (v.vigente_hasta IS NULL OR v.vigente_hasta>now())
 AND (p#>ARRAY['pins',c.code])=jsonb_build_object('version',v.version,'hash',v.hash)
 AND NOT EXISTS(SELECT 1 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=v.regla AND x.estado='CANDIDATA')
), proposals AS (
 SELECT *,jsonb_build_object('schema_version','NUCLEO_APPLICABILITY_V1','binding_state','BOUND',
 'groups',jsonb_build_array(jsonb_build_object('condition_path','[]'::jsonb,
   'fact_resolver_refs',(SELECT jsonb_object_agg(h,
      CASE WHEN h='ci_wait_age_seconds' THEN proof->>'resolver_ref'
           WHEN h IN ('ci_observation_state','ci_run_age_seconds') THEN 'CALLER_EVIDENCE/ci-run-observation/v1/'||h
           ELSE NULL END)
      FROM (SELECT DISTINCT x#>>'{}' h FROM jsonb_path_query(condicion,'$.**.hecho') x) ref),
   'moments',jsonb_build_array(jsonb_build_object('context',p->'context','disposition','APPLICABLE_DUE'))))) meta
 FROM sources
), validated AS (
 SELECT *,plataforma.nucleo_aplicabilidad_metadata_problema_v1(condicion,meta) problem
 FROM proposals
 WHERE jsonb_typeof(p->'context')='object'
 AND NOT (p->'context' ? 'selector_kind')
 AND p#>>'{context,lifecycle_stage}'='E1'
 AND p#>>'{context,effect_scope}'='NO_EFFECT'
 AND p#>>'{context,event_contract_sha256}' ~ '^[a-f0-9]{64}$'
 AND nullif(p#>>'{context,domain}','') IS NOT NULL
 AND jsonb_typeof(p->'origin')='object'
 AND jsonb_typeof(proof#>'{resolved,ci_wait_age_seconds}')='number'
 AND proof->>'resolver_ref' ~ '^FACT_PRODUCER/ci_wait_age_seconds/[a-f0-9]{64}$'
)
SELECT CASE WHEN count(*)=4 AND count(DISTINCT code)=4 AND bool_and(problem IS NULL)
 THEN jsonb_build_object('status','PROPOSALS_ONLY','effect_authority',false,
 'proposals',jsonb_agg(jsonb_build_object('predecessor',jsonb_build_object('code',code,'version',version,'hash',hash),
 'request',ficha||jsonb_build_object('tipo','CAMBIO','origen',p->'origin','descripcion',descripcion,
 'condicion',condicion,'pruebas',trials,'plazo_dias',plazo_dias,'aplicabilidad',meta))
 ORDER BY code))
 ELSE jsonb_build_object('status','UNDETERMINED','effect_authority',false,'proposals','[]'::jsonb,
 'action','Revalidar los cuatro pins vigentes, contexto exacto y productor en el RUN autorizado.')
 END
FROM validated
