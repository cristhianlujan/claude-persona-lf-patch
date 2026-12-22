-- #6614: separar el informe de validación del evento operativo.
BEGIN;
DO $pin$
BEGIN
 IF (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc
     WHERE oid='public.lf_nucleo_rule_governed_v1(jsonb,text,text,text)'::regprocedure)
    IS DISTINCT FROM '38b8e93dff56a75079f82a9c38e30b0924361bfa5fd6097050e4e4404f87cc15' THEN
  RAISE EXCEPTION 'NUCLEO_PREDECESSOR_DRIFT' USING HINT='Comparar con la última puerta publicada y conservar sus ramas.';
 END IF;
END $pin$;
CREATE OR REPLACE FUNCTION public.lf_nucleo_rule_governed_v1(p_request jsonb, p_request_preimage text, p_request_sha256 text, p_oidc_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
 f jsonb:='[]'; envelope_failures jsonb; failures jsonb[]; normalized jsonb[]; claims jsonb; caller0 jsonb; receipt jsonb; prior jsonb;
 op0 text:=p_request->>'op'; code0 text:=p_request->>'regla'; data0 jsonb:=p_request->'payload';
 v integer; expected0 integer; package0 text; hash0 text; result0 jsonb;
 execution0 text; now0 bigint:=extract(epoch FROM clock_timestamp())::bigint;
 disposition0 text; error0 text; action0 text; signature0 text; proposer0 text;
 negocio0 text:=CASE WHEN p_request ? 'negocio' THEN p_request->>'negocio' ELSE 'plataforma' END;
 batch0 boolean:=p_request ? 'reglas';
 items jsonb; item jsonb; pos int:=0; cat jsonb; outputs jsonb:='[]';
 base_identity jsonb; original jsonb;
BEGIN
 IF negocio0 IS NULL OR negocio0 NOT IN ('plataforma','lf_ops','saly') THEN
  f:=f||jsonb_build_object('domain','negocio','code','NUCLEO_BUSINESS_INVALID','action','Indicar plataforma, lf_ops o saly.');
 END IF;
 IF batch0 THEN
  items:=p_request->'reglas';
  IF p_request->>'schema_version' IS DISTINCT FROM 'LF_NUCLEO_RULE_REQUEST_V1'
     OR (p_request-array['schema_version','negocio','reglas'])<>'{}'::jsonb
     OR jsonb_typeof(items) IS DISTINCT FROM 'array' OR items='[]'::jsonb THEN
   f:=f||jsonb_build_object('domain','envelope','code','NUCLEO_REQUEST_SCHEMA_INVALID','action','Enviar reglas como lista no vacía con negocio único.');
  END IF;
 ELSE
  items:=jsonb_build_array(CASE WHEN jsonb_typeof(p_request)='object' THEN p_request-'negocio' ELSE p_request END);
 END IF;
 BEGIN
  IF p_request_sha256 IS NULL OR p_request_sha256 !~ '^[0-9a-f]{64}$'
    OR octet_length(p_request_preimage)>65536 OR p_request_preimage::jsonb IS DISTINCT FROM p_request
    OR encode(sha256(convert_to(p_request_preimage,'UTF8')),'hex') IS DISTINCT FROM p_request_sha256 THEN
   RAISE EXCEPTION 'request hash invalid';
  END IF;
 EXCEPTION WHEN others THEN
  f:=f||jsonb_build_object('domain','request_hash','code','NUCLEO_REQUEST_HASH_INVALID','action','Reenviar el Issue exacto por el Edge gobernado para recalcular la huella.');
 END;
 BEGIN
  signature0:=private.fn_lf_pg01_rs256_verify_v1(p_oidc_token);
  claims:=private.fn_lf_pg01_jwt_part_v1(p_oidc_token,2);
 EXCEPTION WHEN others THEN
  f:=f||jsonb_build_object('domain','oidc_signature','code','NUCLEO_OIDC_SIGNATURE_INVALID','action','Obtener un token OIDC vigente del workflow autorizado y reconciliar su clave pública.');
 END;
 IF claims IS NOT NULL THEN
  IF claims->>'iss' IS DISTINCT FROM 'https://token.actions.githubusercontent.com'
   OR claims->>'aud' IS DISTINCT FROM 'lf-profiles-governance-caller-v1'
   OR claims->>'repository' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch'
   OR claims->>'repository_id' IS DISTINCT FROM '1244397752'
   OR claims->>'ref' IS DISTINCT FROM 'refs/heads/main'
   OR claims->>'workflow_ref' IS DISTINCT FROM 'cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main'
   OR claims->>'event_name' IS DISTINCT FROM 'issues'
   OR claims->>'environment' IS DISTINCT FROM 'lf-edge-deploy'
   OR (claims ? 'job_workflow_ref' AND claims->>'job_workflow_ref' IS DISTINCT FROM claims->>'workflow_ref') THEN
   f:=f||jsonb_build_object('domain','oidc_scope','code','NUCLEO_OIDC_SCOPE_INVALID','action','Usar el workflow main, evento Issue y entorno autorizados.');
  END IF;
  IF coalesce(claims->>'run_id','') !~ '^[1-9][0-9]{0,29}$'
   OR coalesce(claims->>'run_attempt','') !~ '^[1-9][0-9]{0,9}$'
   OR coalesce(claims->>'workflow_sha','') !~ '^[0-9a-f]{40}$' THEN
   f:=f||jsonb_build_object('domain','oidc_identity','code','NUCLEO_OIDC_IDENTITY_INVALID','action','Recuperar identidad firmada del run y revisión del workflow.');
  END IF;
  -- The technical lane alone is not human approval; only the repository owner
  -- may authorize a mutation by labeling the exact Issue event.
  IF claims->>'repository_owner_id' IS DISTINCT FROM '259964988'
    OR claims->>'actor_id' IS DISTINCT FROM claims->>'repository_owner_id' THEN
   f:=f||jsonb_build_object('domain','owner_authority','code','NUCLEO_OIDC_OWNER_REQUIRED','action','El dueño debe autorizar el Issue exacto mediante el workflow gobernado.');
  END IF;
  IF coalesce(claims->>'exp','') !~ '^[0-9]{1,12}$'
    OR coalesce(claims->>'iat','') !~ '^[0-9]{1,12}$'
    OR coalesce(claims->>'nbf','') !~ '^[0-9]{1,12}$' THEN
   f:=f||jsonb_build_object('domain','oidc_clock','code','NUCLEO_OIDC_CLOCK_INVALID','action','Solicitar un token OIDC nuevo.');
  ELSIF (claims->>'exp')::bigint<=now0 OR (claims->>'iat')::bigint>now0+60
    OR (claims->>'nbf')::bigint>now0+60 THEN
   f:=f||jsonb_build_object('domain','oidc_clock','code','NUCLEO_OIDC_CLOCK_INVALID','action','Solicitar un token OIDC nuevo.');
  END IF;
 END IF;
 -- Collect every row's deterministic failures before any door. Preserve
 -- the original single-request admission report even for invalid OIDC.
 envelope_failures:=f;
 IF jsonb_typeof(items)='array' THEN
  FOR original IN SELECT value FROM jsonb_array_elements(items) LOOP
   f:='[]';
   item:=CASE WHEN batch0 AND jsonb_typeof(original)='object' THEN
     jsonb_build_object('schema_version',p_request->'schema_version')||original ELSE original END;
   cat:=item->'catalogo';
   IF jsonb_typeof(item)='object' THEN item:=item-'catalogo'; END IF;
   normalized:=array_append(normalized,item);
   op0:=item->>'op'; code0:=item->>'regla'; data0:=item->'payload';
   IF private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1',item) IS NOT TRUE THEN
    f:=f||jsonb_build_object('domain','G05','code','NUCLEO_REQUEST_SCHEMA_INVALID','action','Corregir los campos y tipos del esquema LF_NUCLEO_RULE_REQUEST_V1.');
   END IF;
   IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar') THEN
    f:=f||jsonb_build_object('domain','operation','code','NUCLEO_REQUEST_OP_INVALID','action','Usar proponer, juzgar, promover o deprecar.');
   END IF;
   IF code0 IS NULL OR code0 !~ '^[A-Z][A-Z0-9_-]{1,159}$' THEN
    f:=f||jsonb_build_object('domain','rule','code','NUCLEO_REQUEST_RULE_INVALID','action','Indicar el código exacto de la regla.');
   END IF;
   IF coalesce(item->>'expected_version','') !~ '^(0|[1-9][0-9]{0,8})$' THEN
    f:=f||jsonb_build_object('domain','version','code','NUCLEO_REQUEST_VERSION_INVALID','action','Indicar versión actual o 0 para NUEVA.');
   END IF;
   IF jsonb_typeof(data0) IS DISTINCT FROM 'object' THEN
    f:=f||jsonb_build_object('domain','payload','code','NUCLEO_REQUEST_PAYLOAD_INVALID','action','Enviar el payload de la puerta como objeto.');
   END IF;

   IF cat IS NOT NULL AND (op0 IS DISTINCT FROM 'proponer' OR CASE WHEN jsonb_typeof(cat)='object' THEN (cat-array['nodos','familias','autoridades','hechos','vocabulario','casuisticas'])<>'{}'::jsonb ELSE true END) THEN
    f:=f||jsonb_build_object('domain','catalogo','code','NUCLEO_REQUEST_SCHEMA_INVALID','action','Adjuntar altas de catálogo solo a proponer.');
   END IF;
   failures:=array_append(failures,f);
   IF NOT batch0 THEN envelope_failures:=envelope_failures||f; END IF;
  END LOOP;
 END IF;
 f:=envelope_failures;
 IF jsonb_array_length(f)>0 THEN
  RETURN jsonb_build_object('outcome','BLOCKED','code','NUCLEO_GOVERNED_ADMISSION_FAILED','action','Corregir todos los fallos y reemitir por el Issue gobernado.',
    'validation_report',jsonb_build_object('schema_version','lf-validation-report/v1','verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f)));
 END IF;
 caller0:=jsonb_build_object('repository',claims->>'repository','workflow_ref',claims->>'workflow_ref','workflow_sha',claims->>'workflow_sha',
   'run_id',claims->>'run_id','run_attempt',claims->>'run_attempt','actor_id',claims->>'actor_id');
 execution0:='GITHUB-OIDC-NUCLEO-'||(claims->>'run_id')||'-R'||(claims->>'run_attempt');
 PERFORM pg_advisory_xact_lock(hashtextextended(execution0,0));

 base_identity:=caller0;
 SELECT jsonb_agg(e.payload ORDER BY e.id) INTO prior FROM public.lf_eventos e
 WHERE e.evento_tipo='GOVERNANCE_AUDIT' AND e.created_by_execution_id=execution0
   AND e.payload->>'producer'='NUCLEO_RULE_GOVERNED_OIDC_V1';
 IF prior IS NOT NULL THEN
  IF jsonb_array_length(prior)<>jsonb_array_length(items) OR EXISTS(
   SELECT FROM jsonb_array_elements(prior) WITH ORDINALITY a(e,i)
   CROSS JOIN LATERAL (SELECT e->'nucleo_receipt' AS r) t
   WHERE r->>'request_sha256' IS DISTINCT FROM p_request_sha256
     OR ((r->'identity')-array['negocio','indice']) IS DISTINCT FROM base_identity
     OR coalesce(r#>>'{identity,negocio}','plataforma')<>negocio0
     OR coalesce(r#>>'{identity,indice}','1')<>i::text
     OR private.fn_lf_typed_evidence_payload_valid_v3('nucleo-rule-governed-receipt/v1',r) IS NOT TRUE
  ) THEN
   RETURN jsonb_build_object('outcome','BLOCKED','code','NUCLEO_OIDC_RUN_REPLAY_MISMATCH','action','Usar un Issue y run nuevos para otra solicitud.');
  END IF;
  SELECT jsonb_agg(jsonb_build_object('outcome','OK','receipt',e->'nucleo_receipt','result',e->'result','replayed',true) ORDER BY i)
    INTO outputs FROM jsonb_array_elements(prior) WITH ORDINALITY a(e,i);
  RETURN CASE WHEN batch0 THEN jsonb_build_object('outcome','OK','results',outputs,'replayed',true) ELSE outputs->0 END;
 END IF;
 -- Lock in stable order, sharing the exact promotion key used by each existing door.
 PERFORM pg_advisory_xact_lock(k) FROM (
   SELECT DISTINCT hashtextextended('nucleo_promover:'||(x->>'regla'),0) k FROM jsonb_array_elements(items) x
   ORDER BY 1) locks;
 FOR original IN SELECT value FROM jsonb_array_elements(items) LOOP
  pos:=pos+1;
  caller0:=base_identity||jsonb_build_object('negocio',negocio0,'indice',pos);
  item:=normalized[pos];
  cat:=original->'catalogo';
  op0:=item->>'op'; code0:=item->>'regla'; data0:=item->'payload';
  v:=0; hash0:=NULL; package0:=NULL; result0:=NULL; f:='[]'; action0:=NULL;
  BEGIN
   f:=failures[pos];
   IF jsonb_array_length(f)>0 THEN
    result0:=jsonb_build_object('validation_report',jsonb_build_object('schema_version','lf-validation-report/v1',
      'verdict','FAIL','failures',f,'failure_count',jsonb_array_length(f)));
    RAISE EXCEPTION 'NUCLEO_REQUEST_SCHEMA_INVALID';
   END IF;
   expected0:=(item->>'expected_version')::integer;
   CASE negocio0
   WHEN 'plataforma' THEN
   SELECT x.version,x.hash,x.origen->>'proponente' INTO v,hash0,proposer0 FROM plataforma.nucleo_regla_versiones x
    WHERE x.regla=code0 AND (op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')
    AND (op0<>'deprecar' OR (x.estado='PUBLICADA' AND x.vigente_hasta IS NULL))
    ORDER BY x.version DESC LIMIT 1;
   v:=coalesce(v,0);
   IF v>0 THEN package0:=plataforma.nucleo_hash_paquete_v1(code0,v); END IF;
   WHEN 'lf_ops' THEN
   SELECT x.version,x.hash,x.origen->>'proponente' INTO v,hash0,proposer0 FROM lf_ops.nucleo_regla_versiones x
    WHERE x.regla=code0 AND (op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')
    AND (op0<>'deprecar' OR (x.estado='PUBLICADA' AND x.vigente_hasta IS NULL))
    ORDER BY x.version DESC LIMIT 1;
   v:=coalesce(v,0);
   IF v>0 THEN package0:=lf_ops.nucleo_hash_paquete_v1(code0,v); END IF;
   WHEN 'saly' THEN
   SELECT x.version,x.hash,x.origen->>'proponente' INTO v,hash0,proposer0 FROM saly.nucleo_regla_versiones x
    WHERE x.regla=code0 AND (op0 NOT IN ('promover','juzgar') OR x.estado='CANDIDATA')
    AND (op0<>'deprecar' OR (x.estado='PUBLICADA' AND x.vigente_hasta IS NULL))
    ORDER BY x.version DESC LIMIT 1;
   v:=coalesce(v,0);
   IF v>0 THEN package0:=saly.nucleo_hash_paquete_v1(code0,v); END IF;
   END CASE;

   IF v IS DISTINCT FROM expected0 OR package0 IS DISTINCT FROM item->>'expected_hash' THEN
    RAISE EXCEPTION 'NUCLEO_REQUEST_PIN_STALE';
   END IF;
   IF op0='proponer' THEN
    IF upper(data0->>'tipo')='REVISION' AND coalesce(data0#>>'{origen,proponente}','') !~ '^[A-Z][A-Z0-9_-]{1,79}$' THEN
     RAISE EXCEPTION 'NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO';
    END IF;
    -- Static SQL. Insert-only, never change a pre-existing catalog row.
   CASE negocio0
   WHEN 'plataforma' THEN
    IF cat IS NOT NULL THEN
     INSERT INTO plataforma.nucleo_nodos(codigo,padre,nivel,nota)
      SELECT codigo,padre,'MODULO',nota FROM jsonb_to_recordset(cat->'nodos') x(codigo text,padre text,nota text);
     INSERT INTO plataforma.nucleo_familias(codigo,dominio,origen,descripcion,tipo,estado,min_pruebas)
      SELECT codigo,dominio,origen,descripcion,tipo,coalesce(estado,'EN_FORMACION'),coalesce(min_pruebas,2)
      FROM jsonb_to_recordset(cat->'familias') x(codigo text,dominio text,origen text,descripcion text,tipo text,estado text,min_pruebas int);
     INSERT INTO plataforma.nucleo_autoridades(codigo,tipo,descripcion)
      SELECT codigo,tipo,descripcion FROM jsonb_to_recordset(cat->'autoridades') x(codigo text,tipo text,descripcion text);
     INSERT INTO plataforma.nucleo_hechos(codigo,campo_id,tipo_dato,unidad,descripcion,tabla_ref,columna_ref)
      SELECT * FROM jsonb_to_recordset(cat->'hechos') x(codigo text,campo_id int,tipo_dato text,unidad text,descripcion text,tabla_ref text,columna_ref text);
     INSERT INTO plataforma.nucleo_familia_vocabulario(familia,hecho,origen)
      SELECT * FROM jsonb_to_recordset(cat->'vocabulario') x(familia text,hecho text,origen text);
     INSERT INTO plataforma.nucleo_casuisticas(familia,naturaleza,codigo,descripcion,forma)
      SELECT familia,naturaleza,codigo,descripcion,coalesce(forma,'TODAS')
      FROM jsonb_to_recordset(cat->'casuisticas') x(familia text,naturaleza text,codigo text,descripcion text,forma text);
    END IF;
    result0:=plataforma.nucleo_regla_proponer_v1(data0,true);
   WHEN 'lf_ops' THEN
    IF cat IS NOT NULL THEN
     INSERT INTO lf_ops.nucleo_nodos(codigo,padre,nivel,nota)
      SELECT codigo,padre,'MODULO',nota FROM jsonb_to_recordset(cat->'nodos') x(codigo text,padre text,nota text);
     INSERT INTO lf_ops.nucleo_familias(codigo,dominio,origen,descripcion,tipo,estado,min_pruebas)
      SELECT codigo,dominio,origen,descripcion,tipo,coalesce(estado,'EN_FORMACION'),coalesce(min_pruebas,2)
      FROM jsonb_to_recordset(cat->'familias') x(codigo text,dominio text,origen text,descripcion text,tipo text,estado text,min_pruebas int);
     INSERT INTO lf_ops.nucleo_autoridades(codigo,tipo,descripcion)
      SELECT codigo,tipo,descripcion FROM jsonb_to_recordset(cat->'autoridades') x(codigo text,tipo text,descripcion text);
     INSERT INTO lf_ops.nucleo_hechos(codigo,campo_id,tipo_dato,unidad,descripcion,tabla_ref,columna_ref)
      SELECT * FROM jsonb_to_recordset(cat->'hechos') x(codigo text,campo_id int,tipo_dato text,unidad text,descripcion text,tabla_ref text,columna_ref text);
     INSERT INTO lf_ops.nucleo_familia_vocabulario(familia,hecho,origen)
      SELECT * FROM jsonb_to_recordset(cat->'vocabulario') x(familia text,hecho text,origen text);
     INSERT INTO lf_ops.nucleo_casuisticas(familia,naturaleza,codigo,descripcion,forma)
      SELECT familia,naturaleza,codigo,descripcion,coalesce(forma,'TODAS')
      FROM jsonb_to_recordset(cat->'casuisticas') x(familia text,naturaleza text,codigo text,descripcion text,forma text);
    END IF;
    result0:=lf_ops.nucleo_regla_proponer_v1(data0,true);
   WHEN 'saly' THEN
    IF cat IS NOT NULL THEN
     INSERT INTO saly.nucleo_nodos(codigo,padre,nivel,nota)
      SELECT codigo,padre,'MODULO',nota FROM jsonb_to_recordset(cat->'nodos') x(codigo text,padre text,nota text);
     INSERT INTO saly.nucleo_familias(codigo,dominio,origen,descripcion,tipo,estado,min_pruebas)
      SELECT codigo,dominio,origen,descripcion,tipo,coalesce(estado,'EN_FORMACION'),coalesce(min_pruebas,2)
      FROM jsonb_to_recordset(cat->'familias') x(codigo text,dominio text,origen text,descripcion text,tipo text,estado text,min_pruebas int);
     INSERT INTO saly.nucleo_autoridades(codigo,tipo,descripcion)
      SELECT codigo,tipo,descripcion FROM jsonb_to_recordset(cat->'autoridades') x(codigo text,tipo text,descripcion text);
     INSERT INTO saly.nucleo_hechos(codigo,campo_id,tipo_dato,unidad,descripcion,tabla_ref,columna_ref)
      SELECT * FROM jsonb_to_recordset(cat->'hechos') x(codigo text,campo_id int,tipo_dato text,unidad text,descripcion text,tabla_ref text,columna_ref text);
     INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen)
      SELECT * FROM jsonb_to_recordset(cat->'vocabulario') x(familia text,hecho text,origen text);
     INSERT INTO saly.nucleo_casuisticas(familia,naturaleza,codigo,descripcion,forma)
      SELECT familia,naturaleza,codigo,descripcion,coalesce(forma,'TODAS')
      FROM jsonb_to_recordset(cat->'casuisticas') x(familia text,naturaleza text,codigo text,descripcion text,forma text);
    END IF;
    result0:=saly.nucleo_regla_proponer_v1(data0,true);
   END CASE;

    -- PROPUESTA v2 returns controles only. Keep native v3 report without rewriting it.
    IF NOT (result0 ? 'validation_report') THEN
     SELECT coalesce(jsonb_agg(jsonb_build_object('domain',x->>'control','code','NUCLEO_DOOR_REJECTED',
       'action',coalesce(nullif(x->>'detalle',''),'Revisar '||(x->>'control'))) ORDER BY i),'[]')
      INTO f FROM jsonb_array_elements(result0->'controles') WITH ORDINALITY a(x,i)
      WHERE (x->>'ok')::boolean IS NOT TRUE AND (x->>'bloqueante')::boolean;
     result0:=result0||jsonb_build_object('validation_report',jsonb_build_object('schema_version','lf-validation-report/v1',
      'verdict',CASE WHEN f='[]'::jsonb THEN 'PASS' ELSE 'FAIL' END,'failure_count',jsonb_array_length(f),'failures',f));
    END IF;
    IF result0->>'resultado'='RECHAZADA' THEN RAISE EXCEPTION 'NUCLEO_DOOR_REJECTED'; END IF;
   ELSE
    IF op0='juzgar' THEN
     IF proposer0 IS NULL OR proposer0 !~ '^[A-Z][A-Z0-9_-]{1,79}$' THEN RAISE EXCEPTION 'NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO'; END IF;
     IF data0->>'hash_evaluado' IS DISTINCT FROM package0 THEN RAISE EXCEPTION 'NUCLEO_JUICIO_HASH_DISTINTO'; END IF;
    END IF;
   CASE negocio0
   WHEN 'plataforma' THEN
    result0:=CASE op0
     WHEN 'juzgar' THEN plataforma.nucleo_juicio_registrar_v1(data0)||jsonb_build_object('resultado','JUICIO_REGISTRADO')
     WHEN 'promover' THEN plataforma.nucleo_regla_promover_v1(code0,nullif(data0->'decision','null'::jsonb))
     WHEN 'deprecar' THEN plataforma.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo') END;
   WHEN 'lf_ops' THEN
    result0:=CASE op0
     WHEN 'juzgar' THEN lf_ops.nucleo_juicio_registrar_v1(data0)||jsonb_build_object('resultado','JUICIO_REGISTRADO')
     WHEN 'promover' THEN lf_ops.nucleo_regla_promover_v1(code0,nullif(data0->'decision','null'::jsonb))
     WHEN 'deprecar' THEN lf_ops.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo') END;
   WHEN 'saly' THEN
    result0:=CASE op0
     WHEN 'juzgar' THEN saly.nucleo_juicio_registrar_v1(data0)||jsonb_build_object('resultado','JUICIO_REGISTRADO')
     WHEN 'promover' THEN saly.nucleo_regla_promover_v1(code0,nullif(data0->'decision','null'::jsonb))
     WHEN 'deprecar' THEN saly.nucleo_regla_deprecar_v1(code0,v,hash0,data0->>'autoridad',data0->>'motivo') END;
   END CASE;

   END IF;
   disposition0:=coalesce(result0->>'resultado',result0->>'estado','INDETERMINADA');
   IF result0->>'version' ~ '^[1-9][0-9]*$' THEN v:=(result0->>'version')::integer; END IF;
   IF v>0 THEN
   CASE negocio0
   WHEN 'plataforma' THEN
    SELECT x.hash INTO hash0 FROM plataforma.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v;
    package0:=plataforma.nucleo_hash_paquete_v1(code0,v);
   WHEN 'lf_ops' THEN
    SELECT x.hash INTO hash0 FROM lf_ops.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v;
    package0:=lf_ops.nucleo_hash_paquete_v1(code0,v);
   WHEN 'saly' THEN
    SELECT x.hash INTO hash0 FROM saly.nucleo_regla_versiones x WHERE x.regla=code0 AND x.version=v;
    package0:=saly.nucleo_hash_paquete_v1(code0,v);
   END CASE;

   END IF;
   EXCEPTION WHEN others THEN

    error0:=split_part(SQLERRM,':',1);
   CASE negocio0
   WHEN 'plataforma' THEN
    SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=error0;
   WHEN 'lf_ops' THEN
    SELECT accion INTO action0 FROM lf_ops.nucleo_errores WHERE codigo=error0;
   WHEN 'saly' THEN
    SELECT accion INTO action0 FROM saly.nucleo_errores WHERE codigo=error0;
   END CASE;

    -- T2 owns only errors raised by each native schema. The public transport
    -- uses the platform catalog exclusively for its own routing errors.
    IF action0 IS NULL AND error0 IN ('NUCLEO_DOOR_REJECTED','NUCLEO_REQUEST_SCHEMA_INVALID',
      'NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO','NUCLEO_REQUEST_PIN_STALE') THEN
     SELECT accion INTO action0 FROM plataforma.nucleo_errores WHERE codigo=error0;
    END IF;
    IF v IS NULL OR package0 IS NULL OR hash0 IS NULL THEN v:=0; hash0:=NULL; package0:=NULL; END IF;
    IF action0 IS NULL THEN error0:='NUCLEO_DOOR_REJECTED'; action0:='Revisar puerta, catálogo y referencias del negocio antes de reenviar la fila.'; END IF;
    result0:=coalesce(result0,'{}')||jsonb_build_object('code',error0,'action',action0); disposition0:='RECHAZADA';
    IF NOT batch0 AND error0 IN ('NUCLEO_REQUEST_PIN_STALE','NUCLEO_REQUEST_SCHEMA_INVALID') THEN
     RETURN result0||jsonb_build_object('outcome','BLOCKED');
    END IF;
 END;
  -- A malformed row is identified by its signed envelope and ordinal, never by a fabricated rule.
  IF op0 IS NULL OR op0 NOT IN ('proponer','promover','deprecar','juzgar')
     OR code0 IS NULL OR code0 !~ '^[A-Z][A-Z0-9_-]{1,159}$' THEN
   op0:='rechazo_fila'; code0:=NULL;
  END IF;
  receipt:=jsonb_build_object('evidence_schema_version','nucleo-rule-governed-receipt/v1','identity',caller0,'op',op0,'regla',code0,
   'version',v,'package_sha256',package0,'version_sha256',hash0,'request_sha256',p_request_sha256,'disposition',disposition0);
  receipt:=receipt||jsonb_build_object('receipt_sha256',encode(sha256(convert_to(receipt::text,'UTF8')),'hex'));
  IF private.fn_lf_typed_evidence_payload_valid_v3('nucleo-rule-governed-receipt/v1',receipt) IS NOT TRUE THEN
   RAISE EXCEPTION 'NUCLEO_RECEIPT_INVALID' USING HINT='Revisar el registro G05 y la identidad de la versión; toda la operación se revierte.';
  END IF;
  -- Existing immutable operational audit; no acceptance declared. The nested
  -- receipt has independently passed G05. Audit and door are atomic.
  INSERT INTO public.lf_eventos(evento_tipo,entidad_tipo,entidad_codigo,descripcion,severidad,payload,origen,created_by_execution_id)
  VALUES('GOVERNANCE_AUDIT','NUCLEO_RULE',coalesce(code0,execution0||'-'||pos),'Operación de regla mediante autoridad OIDC','INFO',
   jsonb_build_object('evidence_schema_version','operational-event/v2','execution_id',execution0,
    'producer','NUCLEO_RULE_GOVERNED_OIDC_V1','purpose','Auditar operación normativa con identidad y huella',
    'acceptance_declared',false,'negocio',negocio0,'result',
    jsonb_strip_nulls(jsonb_build_object('code',result0->>'code','action',result0->>'action',
      'juicio_id',result0->'juicio_id','version',v,'resultado',disposition0)),
    'occurred_at',clock_timestamp(),'nucleo_receipt',receipt),
   'GITHUB_OIDC',execution0);

 outputs:=outputs||jsonb_build_object('outcome','OK','receipt',receipt,'result',result0,'replayed',false);
 END LOOP;
 RETURN CASE WHEN batch0 THEN jsonb_build_object('outcome','OK','results',outputs,'replayed',false) ELSE outputs->0 END;
END $function$;
COMMIT;
