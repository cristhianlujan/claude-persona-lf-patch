-- Lectura de una regla del núcleo por su referencia exacta, para comprobar citas de skills de solo lectura.
-- Devuelve NULL si la referencia no es de una regla. No decide vigencia ni concede permisos.
BEGIN;
CREATE FUNCTION private.lf_rule_source_read_v1(p_business text,p_ref text)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'pg_catalog'
AS $read$
DECLARE v_schema text; v_rule text; v_version integer; v_state text; v_text text;
BEGIN
 IF p_ref IS NULL OR p_ref !~ '^(lf_ops|saly)\.nucleo_regla_versiones/[^@]+@[0-9]{1,6}$' THEN RETURN NULL; END IF;
 v_schema:=CASE p_business WHEN 'LF' THEN 'lf_ops' WHEN 'SALY' THEN 'saly' END;
 IF v_schema IS NULL OR split_part(p_ref,'.',1) IS DISTINCT FROM v_schema THEN RETURN jsonb_build_object('code','FOREIGN_BUSINESS_SOURCE'); END IF;
 v_rule:=split_part(split_part(p_ref,'/',2),'@',1); v_version:=split_part(p_ref,'@',2)::integer;
 IF v_schema='lf_ops' THEN
  SELECT estado,concat_ws(' ',titulo,descripcion) INTO v_state,v_text FROM lf_ops.nucleo_regla_versiones WHERE regla=v_rule AND version=v_version;
 ELSE
  SELECT estado,concat_ws(' ',titulo,descripcion) INTO v_state,v_text FROM saly.nucleo_regla_versiones WHERE regla=v_rule AND version=v_version;
 END IF;
 IF v_state IS NULL THEN RETURN jsonb_build_object('code','RULE_NOT_FOUND'); END IF;
 RETURN jsonb_build_object('state',v_state,'text',v_text);
END $read$;
REVOKE ALL ON FUNCTION private.lf_rule_source_read_v1(text,text) FROM PUBLIC,anon,authenticated;
DO $check$
BEGIN
 IF private.lf_rule_source_read_v1('LF','pg_catalog/lf_ops.x') IS NOT NULL
  OR private.lf_rule_source_read_v1('LF','saly.nucleo_regla_versiones/X@1')->>'code' IS DISTINCT FROM 'FOREIGN_BUSINESS_SOURCE'
  OR private.lf_rule_source_read_v1('LF','lf_ops.nucleo_regla_versiones/NO-EXISTE@1')->>'code' IS DISTINCT FROM 'RULE_NOT_FOUND'
 THEN RAISE EXCEPTION 'RULE_SOURCE_READ_SELFCHECK_FAILED'; END IF;
END $check$;
COMMIT;
