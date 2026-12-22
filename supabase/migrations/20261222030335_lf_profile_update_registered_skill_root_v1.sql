-- #6045 | PROFILE_UPDATE_APPLY | preserve exact ownership for file registrations.
BEGIN;
DO $patch$
DECLARE
  src text := pg_get_functiondef('public.lf_skill_o_profile_update_v1(text,jsonb,text,text,text)'::regprocedure);
  old_guard constant text := $old$ if not found or asset.tipo_activo is distinct from 'PERFIL' or v_root='' or not (v_path like v_root||'/%') then$old$;
  new_guard constant text := $new$ -- A file registration owns only that file. Downstream expects its directory.
 if right(v_root,9)='/SKILL.md' then
  if v_path <> v_root then
   raise exception 'SKILL_TARGET_NOT_OWNED_BY_PROFILE: usa el SKILL.md exacto registrado para %', v_code;
  end if;
  v_root := left(v_root,-9);
 end if;
 if not found or asset.tipo_activo is distinct from 'PERFIL' or v_root=''
    or not starts_with(v_path,v_root||'/') or v_path ~ '(^|/)[.]{1,2}(/|$)' then$new$;
BEGIN
  IF encode(sha256(convert_to(src,'UTF8')),'hex') IS DISTINCT FROM '4f9a362ad043b67a2ee05668e86ded0ea88360e61cd9b1429ee1d517f74a5b43'
     OR strpos(src,old_guard)=0 THEN
    RAISE EXCEPTION 'PROFILE_UPDATE_SOURCE_DRIFT: releer la función productiva y recalificar la guarda antes de reintentar';
  END IF;
  EXECUTE replace(src,old_guard,new_guard);
END
$patch$;
COMMIT;
