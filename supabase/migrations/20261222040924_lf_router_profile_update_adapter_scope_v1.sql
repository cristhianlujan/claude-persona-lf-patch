-- #6045. Keep inspection and execution on their existing paths.
BEGIN;
DO $migration$
DECLARE
  src text := pg_get_functiondef('public.lf_router_resolve_core_v1(text,text,text,text,text)'::regprocedure);
  before_sql constant text := $before$
  if v_asset_found then select coalesce(jsonb_agg(to_jsonb(x) order by x.adapter_code),'[]'::jsonb) into v_adapters from public.v_lf_router_adapter_bindings x where x.target_asset_code=v_asset.codigo_activo; end if;$before$;
  after_sql constant text := $after$
  -- Profile maintenance has no adapter execution payload.
  if v_asset_found and v_action is distinct from 'PROFILE_UPDATE' then
    select coalesce(jsonb_agg(to_jsonb(x) order by x.adapter_code),'[]'::jsonb) into v_adapters from public.v_lf_router_adapter_bindings x where x.target_asset_code=v_asset.codigo_activo;
  end if;$after$;
BEGIN
  IF encode(sha256(convert_to(src,'UTF8')),'hex') IS DISTINCT FROM 'c6ee9cc2e1e046a5a5d7ebfb7799af6e68582843ee7967411a96abfb0337d0fc'
     OR array_length(string_to_array(src,before_sql),1) IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'ROUTER_SOURCE_DRIFT' USING HINT='Releer la definición vigente y recalificar la sustitución única antes del Train.';
  END IF;
  EXECUTE replace(src,before_sql,after_sql);
END
$migration$;
COMMIT;
