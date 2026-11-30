-- Canal directo de render: soporte LF con identidad propia (no SALY).
-- Pedido 23 (LF Tu oferta) se autoriza para regenerarse por el canal directo.
-- Su snapshot sellado (RUN 14) no trae copy por componente, así que el copy se
-- registra aparte y CADA valor se verifica, aquí y en cada spec, como texto
-- literal contenido en scope_json.literal_request del pedido (no se inventa copy).
BEGIN;

CREATE TABLE saly.creative_render_copy_v1 (
  order_id     bigint PRIMARY KEY REFERENCES saly.creative_orders(id),
  copy         jsonb  NOT NULL CHECK (jsonb_typeof(copy)='object'),
  cta_bg       text   NOT NULL CHECK (cta_bg ~ '^#[0-9A-F]{6}$'),
  cta_fg       text   NOT NULL CHECK (cta_fg ~ '^#[0-9A-F]{6}$'),
  logo_source  text   NOT NULL CHECK (logo_source IN ('saly.brand_assets','lf_design.brand_assets')),
  logo_id      bigint NOT NULL,
  logo_sha256  text   NOT NULL CHECK (logo_sha256 ~ '^[0-9a-f]{64}$'),
  source_note  text   NOT NULL,
  created_at   timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE saly.creative_render_copy_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON saly.creative_render_copy_v1 FROM PUBLIC, anon, authenticated;
CREATE TRIGGER trg_creative_render_copy_append_only_v1
BEFORE UPDATE OR DELETE ON saly.creative_render_copy_v1
FOR EACH ROW EXECUTE FUNCTION saly.creative_render_append_only_v1();

CREATE OR REPLACE FUNCTION saly.creative_render_spec_v1(p_order_id bigint)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
DECLARE
  a saly.creative_render_authorizations_v1%ROWTYPE;
  k saly.creative_render_copy_v1%ROWTYPE;
  s jsonb;
  v_literal text;
  v_copy jsonb;
  v_w integer; v_h integer;
  v_cta_bg text; v_cta_fg text; v_brand text; v_logo_sha text; v_logo_id bigint;
  v_spec jsonb;
BEGIN
  SELECT * INTO a FROM saly.creative_render_authorizations_v1 WHERE order_id=p_order_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY_RENDER_ORDER_NOT_AUTHORIZED:%', p_order_id; END IF;

  SELECT r.input_snapshot INTO s
  FROM saly.creative_runs r
  WHERE r.id=a.source_run_id AND r.order_id=a.order_id AND r.item_id=a.item_id;
  IF s IS NULL THEN RAISE EXCEPTION 'SALY_RENDER_SOURCE_SNAPSHOT_MISSING'; END IF;

  SELECT * INTO k FROM saly.creative_render_copy_v1 WHERE order_id=p_order_id;

  IF k.order_id IS NOT NULL THEN
    -- Copy registrado: cada valor debe seguir siendo literal del pedido.
    SELECT o.scope_json->>'literal_request' INTO v_literal
    FROM saly.creative_orders o WHERE o.id=p_order_id;
    IF v_literal IS NULL OR EXISTS (
         SELECT 1 FROM jsonb_each_text(k.copy) e WHERE strpos(v_literal, e.value)=0)
    THEN RAISE EXCEPTION 'SALY_RENDER_COPY_NOT_LITERAL'; END IF;
    v_copy := k.copy;
    v_cta_bg := k.cta_bg; v_cta_fg := k.cta_fg; v_brand := k.cta_bg;
    v_logo_sha := k.logo_sha256; v_logo_id := k.logo_id;
    v_w := coalesce((s#>>'{screen_spec,width}')::integer,
                    (s#>>'{screen_spec,visual_blueprint,output,dimensions,0}')::integer);
    v_h := coalesce((s#>>'{screen_spec,height}')::integer,
                    (s#>>'{screen_spec,visual_blueprint,output,dimensions,1}')::integer);
  ELSE
    -- Comportamiento SALY original (pedidos 11 y 22): copy por componente del snapshot.
    SELECT jsonb_object_agg(e->>'component', e->>'value') INTO v_copy
    FROM jsonb_array_elements(s#>'{screen_spec,visual_blueprint,copy_locked,overrides}') e;
    v_cta_bg := s#>>'{visual_contract,official_cta,background}';
    v_cta_fg := s#>>'{visual_contract,official_cta,foreground}';
    v_brand := s#>>'{visual_contract,brand_color,value}';
    v_logo_id := 9;
    v_logo_sha := (SELECT b.sha256 FROM saly.brand_assets b WHERE b.id=9);
    v_w := (s#>>'{screen_spec,visual_blueprint,output,dimensions,0}')::integer;
    v_h := (s#>>'{screen_spec,visual_blueprint,output,dimensions,1}')::integer;
  END IF;

  IF v_copy IS NULL OR v_cta_bg !~ '^#[0-9A-F]{6}$' OR v_cta_fg !~ '^#[0-9A-F]{6}$'
     OR v_w IS NULL OR v_h IS NULL OR v_logo_sha !~ '^[0-9a-f]{64}$'
  THEN RAISE EXCEPTION 'SALY_RENDER_SOURCE_SNAPSHOT_INCOMPLETE'; END IF;

  v_spec := jsonb_build_object(
    'schema_version','SALY_RENDER_SPEC_V1',
    'order_id',a.order_id,
    'item_id',a.item_id,
    'source_run_id',a.source_run_id,
    'layout',a.layout,
    'width',v_w,
    'height',v_h,
    'copy',v_copy,
    'cta_bg',v_cta_bg,
    'cta_fg',v_cta_fg,
    'brand',v_brand,
    'logo_asset_id',v_logo_id,
    'logo_sha256',v_logo_sha,
    'restrictions',s#>'{screen_spec,visual_blueprint,restrictions}'
  );
  RETURN v_spec || jsonb_build_object(
    'spec_sha256', encode(sha256(convert_to(v_spec::text,'UTF8')),'hex'));
END
$function$;
REVOKE ALL ON FUNCTION saly.creative_render_spec_v1(bigint) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION saly.creative_render_spec_v1(bigint) TO service_role;

DO $data$
DECLARE v_lit text;
BEGIN
  SELECT scope_json->>'literal_request' INTO v_lit FROM saly.creative_orders
  WHERE id=23 AND project_id=3 AND status='TERMINADO';
  IF v_lit IS NULL THEN RAISE EXCEPTION 'LF23_ORDER_DRIFT'; END IF;

  IF NOT EXISTS (SELECT 1 FROM saly.creative_runs r WHERE r.id=14 AND r.order_id=23
                 AND r.item_id=27 AND r.state='EXITOSO'
                 AND (r.input_snapshot#>>'{screen_spec,width}')::int=390
                 AND (r.input_snapshot#>>'{screen_spec,height}')::int=844)
  THEN RAISE EXCEPTION 'LF23_SOURCE_RUN_DRIFT'; END IF;

  -- Logo LF de una línea para fondo oscuro (cabecera navy): vigente y con SHA fijo.
  IF NOT EXISTS (SELECT 1 FROM lf_design.brand_assets b WHERE b.brand_asset_id=4
                 AND b.status='VIGENTE' AND b.is_current
                 AND b.checksum_sha256='503441bbfa1b1614dec23513504e4c45af35fb4b0e7c257b7d0e7b344f653e19')
  THEN RAISE EXCEPTION 'LF23_LOGO_ASSET_DRIFT'; END IF;

  -- CTA principal LF: green_action #109044 (token oficial del snapshot sellado).
  IF NOT EXISTS (SELECT 1 FROM saly.creative_runs r,
                   jsonb_array_elements(r.input_snapshot#>'{visual_contract,tokens}') t
                 WHERE r.id=14 AND t->>'code'='lf.source.colors.green_action'
                   AND t#>>'{value_json,value,hex_value}'='#109044')
  THEN RAISE EXCEPTION 'LF23_CTA_TOKEN_DRIFT'; END IF;

  INSERT INTO saly.creative_render_authorizations_v1
    (order_id,item_id,source_run_id,layout,authorized_by,reason)
  VALUES (23,27,14,'LF_TU_OFERTA_V1','OWNER_20261129_2041',
    'Comprobar que LF sale con identidad propia y no igual a SALY (pedido del dueño 29/11 20:41).');

  INSERT INTO saly.creative_render_copy_v1
    (order_id,copy,cta_bg,cta_fg,logo_source,logo_id,logo_sha256,source_note)
  VALUES (23,
    jsonb_build_object(
      'Titulo','Tu oferta',
      'Cuota','S/ 189.00',
      'Plazo','por 12 meses',
      'Total','total S/ 2,268.00',
      'Traslado','Tu deuda de BBVA pasa a Finanty',
      'Carta','Te la entregamos al cerrar tu deuda',
      'CTA','Cerrar mi deuda y recibir mi carta ahora'),
    '#109044','#FFFFFF','lf_design.brand_assets',4,
    '503441bbfa1b1614dec23513504e4c45af35fb4b0e7c257b7d0e7b344f653e19',
    'Copy tomado textualmente de scope_json.literal_request del pedido 23; CTA token lf.source.colors.green_action.');

  -- La skill pasó a v1.1 (#4892): actualizar su revisión en el registro del Router.
  UPDATE public.lf_skill_selection_registry_v1
  SET source_revision='gitblob:031c8a6ee1686b4612cc233a5fd92a5cebfe6bb3',
      descriptor=jsonb_set(descriptor,'{description}',
        to_jsonb('Genera la imagen (PNG) de un pedido gráfico SALY o LF autorizado, por el canal directo de render, en menos de 2 minutos y sin PR; cada negocio con su propia identidad.'::text))
  WHERE skill_code='SALY_CREATIVE_FACTORY'
    AND source_revision='gitblob:8a0b36b007a4c6148eca4fc6d7fd37b52f507215';
  IF NOT FOUND THEN RAISE EXCEPTION 'LF23_SKILL_REGISTRY_REVISION_DRIFT'; END IF;

  -- Readback: el spec de 23 se arma y su copy es literal; 11 y 22 no cambian de fuente.
  PERFORM saly.creative_render_spec_v1(23);
  IF saly.creative_render_spec_v1(11)->>'logo_sha256' IS DISTINCT FROM
     '5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995'
     OR saly.creative_render_spec_v1(23)->>'layout' IS DISTINCT FROM 'LF_TU_OFERTA_V1'
     OR (saly.creative_render_spec_v1(23)->>'width')::int<>390
     OR EXISTS (SELECT 1 FROM saly.creative_render_authorizations_v1 WHERE order_id BETWEEN 12 AND 21)
  THEN RAISE EXCEPTION 'LF23_SPEC_READBACK_FAILED'; END IF;

  RAISE NOTICE 'LF23_RENDER_IDENTITY|PASS|layout=LF_TU_OFERTA_V1|logo=lf_design.4';
END
$data$;

COMMIT;
