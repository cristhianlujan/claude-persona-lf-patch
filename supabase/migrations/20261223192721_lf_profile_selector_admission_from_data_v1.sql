-- PROGRAMACION admite sus pedidos iniciales con los datos de cada perfil, igual que los demás canales.
-- Antes un nombre fijo (20261109122115) dejaba pasar solo al Reparador: Datos, Seguridad, UI y cualquier
-- perfil nuevo se podían elegir, pero la admisión los bloqueaba aunque su política dijera DIRECT.
-- El Reparador sigue atendiendo el canal porque es el FALLBACK_PROFILE configurado, no por su nombre.
-- Declara además qué perfil responde hoy por datos, seguridad, procesos y calidad, para que una entrega
-- nombre la responsabilidad y no el código. Usa el registro que ya existe y ninguna política lee esos nombres.
-- No cambia PRODUCTO, OPERACIONES, las derivaciones, los permisos de escritura ni quién crea perfiles.
BEGIN;
DO $patch$
DECLARE
 sig CONSTANT regprocedure:='public.lf_profile_selector_semantic_prepare_v2(text,text,jsonb,jsonb)'::regprocedure;
 phrase CONSTANT text:='Comprobación de admisión por datos, sin efectos';
 def text; acl aclitem[]; same_before jsonb; prog_before jsonb; prog_after jsonb;
 old_rule CONSTANT text:=$o$      -- Temporary owner for INITIAL programming requests only, not a new
      -- entrypoint. Preserve the actual DERIVATION_ONLY policy; admission and
      -- every business/write action are still governed by their own contracts.
      (v_channel='PROGRAMACION' AND v_deriv IS NULL
        AND p->>'profile_code'='PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF'
        AND p->>'entry_policy'='DERIVATION_ONLY'
        AND EXISTS (
          SELECT 1 FROM public.lf_profile_write_authority_v1 a
          WHERE a.profile_code=p->>'profile_code'
            AND a.operation_code='EJECUCION_PERFIL_LF'
            AND a.status='ACTIVE'
        )
      )
      OR
      -- Do not intercept valid derived returns or change other channels.
      ((v_channel IS DISTINCT FROM 'PROGRAMACION' OR v_deriv IS NOT NULL)
        AND (p->>'entry_policy'='DIRECT' OR v_deriv IS NOT NULL
             OR (p->>'profile_code')=ANY(v_entry))
      )
    );$o$;
 new_rule CONSTANT text:=$n$      -- Admission comes from each profile's own data; no profile is named here.
      p->>'entry_policy'='DIRECT' OR v_deriv IS NOT NULL
      OR (p->>'profile_code')=ANY(v_entry)
      -- The configured profile for requests without a destination keeps
      -- serving INITIAL programming requests. This grants no write authority.
      OR (v_channel='PROGRAMACION'
        AND p->>'profile_code'=(SELECT c.value->>'profile_code'
          FROM public.lf_router_architecture_config_v1 c WHERE c.config_key='FALLBACK_PROFILE')
        AND EXISTS (
          SELECT 1 FROM public.lf_profile_write_authority_v1 a
          WHERE a.profile_code=p->>'profile_code'
            AND a.operation_code='EJECUCION_PERFIL_LF'
            AND a.status='ACTIVE'
        )
      )
    );$n$;
BEGIN
 SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid=sig;
 IF md5(def) IS DISTINCT FROM 'a4e6092ec85075f9fb6efcb3e832412c' THEN RAISE EXCEPTION 'SELECTOR_ADMISSION_PREIMAGE_DRIFT'; END IF;
 IF (length(def)-length(replace(def,old_rule,'')))/length(old_rule)<>1 THEN RAISE EXCEPTION 'SELECTOR_ADMISSION_ANCHOR_DRIFT'; END IF;
 same_before:=jsonb_build_array(
  public.lf_profile_selector_semantic_prepare_v2(phrase,'PRODUCTO',NULL,NULL),
  public.lf_profile_selector_semantic_prepare_v2(phrase,'OPERACIONES',NULL,NULL),
  public.lf_profile_selector_semantic_prepare_v2(phrase,NULL,NULL,NULL));
 prog_before:=public.lf_profile_selector_semantic_prepare_v2(phrase,'PROGRAMACION',NULL,NULL);
 EXECUTE replace(def,old_rule,new_rule);
 IF (SELECT proacl FROM pg_proc WHERE oid=sig) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'SELECTOR_ADMISSION_ACL_DRIFT'; END IF;
 IF same_before IS DISTINCT FROM jsonb_build_array(
  public.lf_profile_selector_semantic_prepare_v2(phrase,'PRODUCTO',NULL,NULL),
  public.lf_profile_selector_semantic_prepare_v2(phrase,'OPERACIONES',NULL,NULL),
  public.lf_profile_selector_semantic_prepare_v2(phrase,NULL,NULL,NULL))
 THEN RAISE EXCEPTION 'SELECTOR_ADMISSION_OTHER_CHANNEL_CHANGED'; END IF;
 prog_after:=public.lf_profile_selector_semantic_prepare_v2(phrase,'PROGRAMACION',NULL,NULL);
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(prog_before->'candidate_profiles') b
   WHERE NOT (prog_after->'candidate_profiles') @> jsonb_build_array(b))
 THEN RAISE EXCEPTION 'SELECTOR_ADMISSION_PROGRAMMING_CANDIDATE_LOST'; END IF;
END $patch$;
DO $owners$
DECLARE n integer;
BEGIN
 INSERT INTO private.lf_profile_capability_registry_v1(profile_code,capability_code,status,source_ref)
 SELECT a.codigo_activo,x.responsibility,'CURRENT','supabase://public.lf_activos/'||a.codigo_activo
 FROM (VALUES('PERFIL-DATA-ARCHITECT-LF','DATA_ANALYSIS'),('PERFIL-SECURITY-ARCHITECT-LF','SECURITY_ANALYSIS'),
  ('PERFIL-PROCESS-ARCHITECT-LF','PROCESS_ANALYSIS'),('PERFIL-QUALITY-PACK','QUALITY_REVIEW')) x(code,responsibility)
 JOIN public.lf_activos a ON a.codigo_activo=x.code AND a.tipo_activo='PERFIL' AND a.archived_at IS NULL;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>4 THEN RAISE EXCEPTION 'SELECTOR_RESPONSIBILITY_OWNER_MISSING'; END IF;
END $owners$;
COMMIT;
