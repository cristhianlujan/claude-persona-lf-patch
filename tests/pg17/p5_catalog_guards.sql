CREATE OR REPLACE FUNCTION saly.creative_context_set_guard_l2a()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'saly', 'extensions'
AS $function$
DECLARE v_all int; v_official int; v_drift int; v_distinct_codes int;
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'CREATIVE_CONTEXT_SET_DELETE_FORBIDDEN'; END IF;
 IF TG_OP='UPDATE' THEN
  IF OLD.state='SEALED' THEN RAISE EXCEPTION 'CREATIVE_CONTEXT_SET_IMMUTABLE'; END IF;
  IF NEW.project_id IS DISTINCT FROM OLD.project_id
   OR NEW.code IS DISTINCT FROM OLD.code
   OR NEW.version_label IS DISTINCT FROM OLD.version_label
   OR NEW.mode IS DISTINCT FROM OLD.mode
   OR NEW.provenance IS DISTINCT FROM OLD.provenance
  THEN RAISE EXCEPTION 'CREATIVE_CONTEXT_IDENTITY_IMMUTABLE'; END IF;
 END IF;
 IF NEW.state='SEALED' THEN
  IF EXISTS (SELECT 1 FROM saly.proyecto WHERE id=NEW.project_id AND codigo='LF') THEN
    SELECT count(*),count(DISTINCT e.code),count(*) FILTER(WHERE e.project_id<>NEW.project_id OR e.code NOT LIKE 'lf.source.%' OR v.approval_status<>'APPROVED' OR t.role<>'OFFICIAL' OR t.value_sha256<>encode(extensions.digest(v.value_json::text,'sha256'),'hex'))
    INTO v_all,v_distinct_codes,v_drift FROM saly.creative_context_tokens t JOIN saly.identity_versions v ON v.id=t.identity_version_id JOIN saly.identity_elements e ON e.id=v.element_id WHERE t.context_set_id=NEW.id;
    IF v_all<1 OR v_all<>v_distinct_codes OR v_drift<>0 THEN RAISE EXCEPTION 'LF_CONTEXT_SEAL_INCOMPLETE'; END IF;
    NEW.sealed_at:=now(); RETURN NEW;
  END IF;
  -- OLD is read only in the UPDATE-only guard above.
  -- Universal seal rule: two effective SALY official colors, no duplicate codes,
  -- verified immutable values; no 41-token hardcode for future EXPLORE sets.
  SELECT count(*)::int,
    count(*) FILTER(WHERE t.role='OFFICIAL')::int,
    count(DISTINCT e.code)::int,
    count(*) FILTER(WHERE t.value_sha256<>encode(extensions.digest(v.value_json::text,'sha256'),'hex'))::int
  INTO v_all,v_official,v_distinct_codes,v_drift
  FROM saly.creative_context_tokens t
  JOIN saly.identity_versions v ON v.id=t.identity_version_id
  JOIN saly.identity_elements e ON e.id=v.element_id
  WHERE t.context_set_id=NEW.id;
  IF v_all<2 OR v_official<>2 OR v_all<>v_distinct_codes OR v_drift<>0
  THEN RAISE EXCEPTION 'CREATIVE_CONTEXT_SEAL_INCOMPLETE_DUPLICATE_OR_DRIFT'; END IF;
  IF EXISTS (
    SELECT 1 FROM saly.creative_context_tokens t
    WHERE t.context_set_id=NEW.id AND t.role='OFFICIAL'
    AND NOT EXISTS (SELECT 1 FROM saly.v_identity_current effective
       WHERE effective.project_code='SALY-001'
       AND effective.version_id=t.identity_version_id))
  THEN RAISE EXCEPTION 'CREATIVE_CONTEXT_OFFICIAL_NOT_EFFECTIVE'; END IF;
  IF EXISTS (
   SELECT 1 FROM saly.creative_context_tokens alias_link
   JOIN saly.identity_versions alias_v ON alias_v.id=alias_link.identity_version_id
   WHERE alias_link.context_set_id=NEW.id
    AND alias_v.metadata->>'kind'='ALIAS'
    AND NOT EXISTS (
       SELECT 1 FROM saly.creative_context_tokens target_link
       JOIN saly.identity_versions target_v ON target_v.id=target_link.identity_version_id
       JOIN saly.identity_elements target_e ON target_e.id=target_v.element_id
       WHERE target_link.context_set_id=NEW.id
        AND target_e.code=alias_v.metadata->>'alias_target_code'))
  THEN RAISE EXCEPTION 'CREATIVE_CONTEXT_ALIAS_TARGET_MISSING'; END IF;
  NEW.sealed_at:=now();
 END IF;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION saly.creative_context_token_guard_l2a()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'saly', 'extensions'
AS $function$
DECLARE v_set record; v_version record; v_expected_role text;
BEGIN
 IF TG_OP<>'INSERT' THEN
   RAISE EXCEPTION 'CREATIVE_CONTEXT_TOKEN_IMMUTABLE';
 END IF;
 SELECT * INTO v_set FROM saly.creative_context_sets WHERE id=NEW.context_set_id FOR UPDATE;
 IF NOT FOUND OR v_set.state<>'DRAFT' THEN
   RAISE EXCEPTION 'CREATIVE_CONTEXT_NOT_DRAFT';
 END IF;
 SELECT e.project_id,e.code,v.approval_status,v.value_json INTO v_version
 FROM saly.identity_versions v JOIN saly.identity_elements e ON e.id=v.element_id
 WHERE v.id=NEW.identity_version_id;
 IF NOT FOUND OR v_version.project_id<>v_set.project_id THEN
   RAISE EXCEPTION 'CREATIVE_CONTEXT_WRONG_PROJECT_OR_VERSION';
 END IF;
 IF EXISTS (SELECT 1 FROM saly.proyecto WHERE id=v_set.project_id AND codigo='LF') THEN
   IF v_version.code NOT LIKE 'lf.source.%' OR v_version.approval_status<>'APPROVED' OR NEW.role<>'OFFICIAL' THEN RAISE EXCEPTION 'LF_CONTEXT_SOURCE_NOT_AUTHORIZED'; END IF;
   NEW.value_sha256:=encode(extensions.digest(v_version.value_json::text,'sha256'),'hex');
   RETURN NEW;
 END IF;
 v_expected_role:=CASE
  WHEN v_version.code IN ('color.brand.primary','color.action.primary.bg')
       AND v_version.approval_status='APPROVED' THEN 'OFFICIAL'
  WHEN v_version.code LIKE 'candidate.saly_ds_v1.%'
       AND (v_version.approval_status='CANDIDATE' OR (v_version.approval_status='APPROVED' AND EXISTS (SELECT 1 FROM saly.v_identity_current c WHERE c.version_id=NEW.identity_version_id AND c.project_code='SALY-001'))) THEN 'EXISTING'
  WHEN v_version.code LIKE 'candidate.saly_home_v3.%'
       AND (v_version.approval_status='CANDIDATE' OR (v_version.approval_status='APPROVED' AND EXISTS (SELECT 1 FROM saly.v_identity_current c WHERE c.version_id=NEW.identity_version_id AND c.project_code='SALY-001'))) THEN 'HOME'
  ELSE NULL END;
 IF v_expected_role IS NULL OR NEW.role<>v_expected_role THEN
   RAISE EXCEPTION 'CREATIVE_CONTEXT_ROLE_NOT_AUTHORIZED';
 END IF;
 NEW.value_sha256:=encode(extensions.digest(v_version.value_json::text,'sha256'),'hex');
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION saly.creative_order_context_guard_l2a()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'saly'
AS $function$
DECLARE v_context record; v_tokens jsonb;
BEGIN
 IF TG_OP='UPDATE' THEN
   IF OLD.status<>'BORRADOR'
      AND (NEW.context_set_id IS DISTINCT FROM OLD.context_set_id
       OR NEW.identity_snapshot IS DISTINCT FROM OLD.identity_snapshot)
   THEN RAISE EXCEPTION 'CREATIVE_ORDER_CONTEXT_FROZEN'; END IF;
 END IF;
 IF NEW.status<>'BORRADOR' THEN
  SELECT project_id,mode,state INTO v_context FROM saly.creative_context_sets
  WHERE id=NEW.context_set_id;
  IF NOT FOUND OR v_context.project_id<>NEW.project_id
   OR v_context.mode<>NEW.design_mode OR v_context.state<>'SEALED'
  THEN RAISE EXCEPTION 'CREATIVE_ORDER_CONTEXT_NOT_SEALED'; END IF;
  IF TG_OP='INSERT' THEN
    SELECT jsonb_agg(jsonb_build_object('version_id',identity_version_id,
      'sha256',value_sha256,'role',role) ORDER BY identity_version_id)
    INTO v_tokens
    FROM saly.creative_context_tokens WHERE context_set_id=NEW.context_set_id;
    NEW.identity_snapshot:=jsonb_build_object('context_set_id',NEW.context_set_id,
      'selected_versions',v_tokens);
  ELSIF OLD.status='BORRADOR' THEN
    SELECT jsonb_agg(jsonb_build_object('version_id',identity_version_id,
      'sha256',value_sha256,'role',role) ORDER BY identity_version_id)
    INTO v_tokens
    FROM saly.creative_context_tokens WHERE context_set_id=NEW.context_set_id;
    NEW.identity_snapshot:=jsonb_build_object('context_set_id',NEW.context_set_id,
      'selected_versions',v_tokens);
  END IF;
 END IF;
 RETURN NEW;
END $function$;

CREATE OR REPLACE FUNCTION visual.guard_append_only_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'visual'
AS $function$
BEGIN
  RAISE EXCEPTION 'VISUAL_APPEND_ONLY_%',TG_TABLE_NAME;
END
$function$;

CREATE OR REPLACE FUNCTION visual.guard_standard_activation_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'visual'
AS $function$
DECLARE v_state text;
BEGIN
  IF TG_OP='DELETE' THEN
    RAISE EXCEPTION 'VISUAL_STANDARD_ACTIVATION_HISTORY_DELETE_FORBIDDEN';
  END IF;
  IF TG_OP='UPDATE' THEN
    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.brand_code IS DISTINCT FROM OLD.brand_code
       OR NEW.kind IS DISTINCT FROM OLD.kind
       OR NEW.channel_code IS DISTINCT FROM OLD.channel_code
       OR NEW.audience_code IS DISTINCT FROM OLD.audience_code
       OR NEW.device_class IS DISTINCT FROM OLD.device_class
       OR NEW.output_target IS DISTINCT FROM OLD.output_target
       OR NEW.standard_version_id IS DISTINCT FROM OLD.standard_version_id
       OR NEW.valid_from IS DISTINCT FROM OLD.valid_from
       OR NEW.approval_ref IS DISTINCT FROM OLD.approval_ref
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
    THEN RAISE EXCEPTION 'VISUAL_STANDARD_ACTIVATION_IMMUTABLE'; END IF;
    -- Only close or shorten an existing activation, never reopen it.
    IF OLD.valid_to IS NOT NULL AND
       (NEW.valid_to IS NULL OR NEW.valid_to>OLD.valid_to) THEN
      RAISE EXCEPTION 'VISUAL_STANDARD_ACTIVATION_EXTENSION_FORBIDDEN';
    END IF;
  END IF;
  SELECT v.state INTO v_state FROM visual.standard_versions v
  WHERE v.id=NEW.standard_version_id AND v.brand_code=NEW.brand_code
    AND v.kind=NEW.kind FOR SHARE;
  IF v_state IS DISTINCT FROM 'APPROVED' THEN
    RAISE EXCEPTION 'VISUAL_STANDARD_ACTIVATION_UNAPPROVED_VERSION';
  END IF;
  RETURN NEW;
END
$function$;

CREATE OR REPLACE FUNCTION visual.guard_standard_version_history_v1()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'visual'
AS $function$
BEGIN
  IF TG_OP='DELETE' THEN
    RAISE EXCEPTION 'VISUAL_STANDARD_VERSION_DELETE_FORBIDDEN';
  END IF;
  IF NEW.standard_id IS DISTINCT FROM OLD.standard_id
    OR NEW.brand_code IS DISTINCT FROM OLD.brand_code
    OR NEW.kind IS DISTINCT FROM OLD.kind
    OR NEW.version IS DISTINCT FROM OLD.version
    OR NEW.parent_version_id IS DISTINCT FROM OLD.parent_version_id
    OR NEW.manifest_json IS DISTINCT FROM OLD.manifest_json
    OR NEW.created_at IS DISTINCT FROM OLD.created_at
  THEN RAISE EXCEPTION 'VISUAL_STANDARD_VERSION_MANIFEST_IMMUTABLE'; END IF;
  IF NEW.state IS DISTINCT FROM OLD.state
    AND NOT (
      (OLD.state='DRAFT' AND NEW.state IN ('CANDIDATE','REVOKED'))
      OR (OLD.state='CANDIDATE' AND NEW.state IN ('APPROVED','REVOKED'))
      OR (OLD.state='APPROVED' AND NEW.state='REVOKED')
    )
  THEN RAISE EXCEPTION 'VISUAL_STANDARD_VERSION_INVALID_TRANSITION'; END IF;
  IF OLD.state IN ('APPROVED','REVOKED')
     AND NEW.approval_ref IS DISTINCT FROM OLD.approval_ref
  THEN RAISE EXCEPTION 'VISUAL_STANDARD_VERSION_APPROVAL_REF_IMMUTABLE'; END IF;
  RETURN NEW;
END
$function$;
CREATE TRIGGER trg_creative_context_set_guard_l2a BEFORE INSERT OR DELETE OR UPDATE ON saly.creative_context_sets FOR EACH ROW EXECUTE FUNCTION saly.creative_context_set_guard_l2a();
CREATE TRIGGER trg_creative_context_token_guard_l2a BEFORE INSERT OR DELETE OR UPDATE ON saly.creative_context_tokens FOR EACH ROW EXECUTE FUNCTION saly.creative_context_token_guard_l2a();
CREATE TRIGGER trg_creative_order_context_guard_l2a BEFORE INSERT OR UPDATE ON saly.creative_orders FOR EACH ROW EXECUTE FUNCTION saly.creative_order_context_guard_l2a();
CREATE TRIGGER trg_visual_generation_receipts_append_only_v1 BEFORE DELETE OR UPDATE ON visual.generation_receipts FOR EACH ROW EXECUTE FUNCTION visual.guard_append_only_v1();
CREATE TRIGGER trg_visual_standard_activations_guard_v1 BEFORE INSERT OR DELETE OR UPDATE ON visual.standard_activations FOR EACH ROW EXECUTE FUNCTION visual.guard_standard_activation_v1();
CREATE TRIGGER trg_visual_standard_versions_guard_v1 BEFORE DELETE OR UPDATE ON visual.standard_versions FOR EACH ROW EXECUTE FUNCTION visual.guard_standard_version_history_v1();
CREATE TRIGGER trg_visual_standards_append_only_v1 BEFORE DELETE OR UPDATE ON visual.standards FOR EACH ROW EXECUTE FUNCTION visual.guard_append_only_v1();
