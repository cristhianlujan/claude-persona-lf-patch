-- #5663 MN3-A: mirror the canonical Harness stage references as Núcleo scope nodes.
-- Source: private.lf_lifecycle_stages_v1; no new stage catalog, no grants, no rule binding or activation.
BEGIN;
DO $stage_nodes$
DECLARE source_digest text; s record; prior_versions jsonb; prior_apps jsonb; lf_before jsonb; saly_before jsonb;
BEGIN
 IF to_regclass('private.lf_lifecycle_stages_v1') IS NULL THEN RAISE EXCEPTION 'MN3_STAGE_SOURCE_ABSENT'; END IF;
 LOCK TABLE private.lf_lifecycle_stages_v1 IN SHARE MODE;
 LOCK TABLE plataforma.nucleo_nodos IN SHARE ROW EXCLUSIVE MODE;
 SELECT encode(sha256(convert_to(jsonb_agg(jsonb_build_object('stage',stage,'ordinal',ordinal,'code',code,'nucleo_nodo',nucleo_nodo) ORDER BY ordinal)::text,'UTF8')),'hex')
 INTO source_digest FROM private.lf_lifecycle_stages_v1;
 IF source_digest IS DISTINCT FROM '38b93651db3021093cca248d5e13244d059b1266489dea2cf9368a06139def39'
 OR (SELECT count(*) FROM private.lf_lifecycle_stages_v1)<>13
 OR (SELECT count(DISTINCT nucleo_nodo) FROM private.lf_lifecycle_stages_v1)<>13
 OR EXISTS(SELECT 1 FROM private.lf_lifecycle_stages_v1 WHERE nucleo_nodo !~ '^ETAPA\.[A-Z_]+$')
 THEN RAISE EXCEPTION 'MN3_STAGE_SOURCE_DRIFT'; END IF;
 IF (SELECT count(*) FROM plataforma.nucleo_nodos)<>1
 OR NOT EXISTS(SELECT 1 FROM plataforma.nucleo_nodos WHERE codigo='GLOBAL' AND padre IS NULL AND nivel='GLOBAL')
 THEN RAISE EXCEPTION 'MN3_STAGE_NODE_PREIMAGE'; END IF;
 IF (SELECT count(*) FROM plataforma.nucleo_regla_versiones WHERE estado='PUBLICADA' AND vigente_hasta IS NULL AND ficha->'aplicabilidad'->>'binding_state'='UNBOUND')<>43
 OR (SELECT count(*) FROM plataforma.nucleo_aplicaciones WHERE nodo='GLOBAL' AND modo='FIJA')<>43
 THEN RAISE EXCEPTION 'MN3_STAGE_RULE_PREIMAGE'; END IF;
 SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) INTO prior_versions FROM plataforma.nucleo_regla_versiones v;
 SELECT jsonb_agg(to_jsonb(a) ORDER BY regla,nodo) INTO prior_apps FROM plataforma.nucleo_aplicaciones a;
 SELECT jsonb_agg(to_jsonb(n) ORDER BY codigo) INTO lf_before FROM lf_ops.nucleo_nodos n;
 SELECT jsonb_agg(to_jsonb(n) ORDER BY codigo) INTO saly_before FROM saly.nucleo_nodos n;
 INSERT INTO plataforma.nucleo_nodos(codigo,padre,nivel,pantalla_id,nota)
 SELECT nucleo_nodo,'GLOBAL','AMBITO',NULL,'Referencia de etapa '||stage||'/'||code||' de private.lf_lifecycle_stages_v1; la aplicabilidad temporal y la autoridad se resuelven por contrato.'
 FROM private.lf_lifecycle_stages_v1 ORDER BY ordinal;
 FOR s IN SELECT stage,nucleo_nodo FROM private.lf_lifecycle_stages_v1 ORDER BY ordinal LOOP
   IF (SELECT count(*) FROM plataforma.nucleo_reglas_efectivas_v1(s.nucleo_nodo,transaction_timestamp()) WHERE nodo_origen='GLOBAL' AND modo='FIJA' AND conflicto IS NULL)<>43
   OR (SELECT count(*) FROM plataforma.nucleo_aplicabilidad_current_v1(s.nucleo_nodo,transaction_timestamp(),'{}') WHERE estado_aplicabilidad='UNDETERMINED' AND detalle->>'reason'='INTEGRATION_BINDING_PENDING' AND detalle->'effect_authority'='false'::jsonb)<>43
   THEN RAISE EXCEPTION 'MN3_STAGE_INHERITANCE_OR_UNBOUND %',s.stage; END IF;
 END LOOP;
 IF (SELECT count(*) FROM plataforma.nucleo_nodos WHERE codigo LIKE 'ETAPA.%' AND padre='GLOBAL' AND nivel='AMBITO')<>13
 OR prior_versions IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(v) ORDER BY regla,version) FROM plataforma.nucleo_regla_versiones v)
 OR prior_apps IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(a) ORDER BY regla,nodo) FROM plataforma.nucleo_aplicaciones a)
 OR lf_before IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(n) ORDER BY codigo) FROM lf_ops.nucleo_nodos n)
 OR saly_before IS DISTINCT FROM (SELECT jsonb_agg(to_jsonb(n) ORDER BY codigo) FROM saly.nucleo_nodos n)
 THEN RAISE EXCEPTION 'MN3_STAGE_READBACK'; END IF;
 RAISE NOTICE 'MN3_STAGE_NODES_PASS 13/13; inherited rules=43 each; no binding or effect authority';
END $stage_nodes$;
COMMIT;
