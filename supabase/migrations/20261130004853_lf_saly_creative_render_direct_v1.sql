-- Fase 1 del plan aprobado por el dueño (29/11/2026 19:26 Lima): canal directo.
--
-- Una imagen = 0 PR. El render es determinista (scripts/saly_creative_render_v1.py)
-- y corre en GitHub Actions; la Edge Function lf-saly-creative-render-gateway-v1
-- recibe los BYTES del PNG, calcula ella misma SHA-256 y dimensiones, los guarda
-- en Storage y recién entonces registra aquí. Nunca se acepta un SHA o una
-- referencia escrita por el ejecutor (EKB SALY-CREATIVE-CLOSURE-WITHOUT-MATERIAL-ARTIFACT-20261130-001).
--
-- Solo se puede renderizar un pedido presente en creative_render_authorizations_v1.
-- Los pedidos 12-21 siguen congelados: no se autorizan aquí.
BEGIN;

-- 1. Autorización explícita por pedido (lista cerrada).
CREATE TABLE saly.creative_render_authorizations_v1 (
  order_id      bigint PRIMARY KEY REFERENCES saly.creative_orders(id),
  item_id       bigint NOT NULL REFERENCES saly.creative_order_items(id),
  source_run_id bigint NOT NULL REFERENCES saly.creative_runs(id),
  layout        text   NOT NULL CHECK (layout ~ '^[A-Z0-9_]{3,64}$'),
  authorized_by text   NOT NULL CHECK (length(btrim(authorized_by)) > 0),
  reason        text   NOT NULL CHECK (length(btrim(reason)) > 0),
  created_at    timestamptz NOT NULL DEFAULT clock_timestamp()
);
COMMENT ON TABLE saly.creative_render_authorizations_v1 IS
  'Pedidos autorizados para el canal directo de render. source_run_id fija el spec sellado (input_snapshot) contra el que se renderiza.';

-- 2. Registro de renders con evidencia calculada por el sistema (append-only).
CREATE TABLE saly.creative_renders_v1 (
  id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_id        bigint NOT NULL REFERENCES saly.creative_render_authorizations_v1(order_id),
  item_id         bigint NOT NULL REFERENCES saly.creative_order_items(id),
  layout          text   NOT NULL,
  spec_sha256     text   NOT NULL CHECK (spec_sha256 ~ '^[0-9a-f]{64}$'),
  png_sha256      text   NOT NULL CHECK (png_sha256 ~ '^[0-9a-f]{64}$'),
  png_bytes       integer NOT NULL CHECK (png_bytes > 0),
  width           integer NOT NULL CHECK (width > 0),
  height          integer NOT NULL CHECK (height > 0),
  storage_path    text   NOT NULL UNIQUE,
  evidence_source text   NOT NULL CHECK (evidence_source = 'EDGE_COMPUTED_FROM_BYTES'),
  render_receipt  jsonb  NOT NULL CHECK (jsonb_typeof(render_receipt) = 'object'),
  workflow_run_id text   NOT NULL CHECK (workflow_run_id ~ '^[0-9]{1,20}$'),
  created_at      timestamptz NOT NULL DEFAULT clock_timestamp()
);
COMMENT ON TABLE saly.creative_renders_v1 IS
  'Append-only. Cada fila es un PNG cuyos bytes existen en Storage (bucket saly-creative-renders) y cuyo SHA-256 y dimensiones calculó la Edge Function.';

-- 3. Fe de erratas append-only para invalidaciones (corrige texto sin reescribir).
CREATE TABLE saly.creative_closure_invalidation_errata_v1 (
  id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  invalidation_id bigint NOT NULL REFERENCES saly.creative_closure_invalidations_v1(id),
  corrected_field text   NOT NULL CHECK (corrected_field IN ('reason','evidence')),
  corrected_text  text   NOT NULL CHECK (length(btrim(corrected_text)) > 0),
  note            text   NOT NULL CHECK (length(btrim(note)) > 0),
  created_at      timestamptz NOT NULL DEFAULT clock_timestamp()
);

DO $acl$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['creative_render_authorizations_v1','creative_renders_v1',
                           'creative_closure_invalidation_errata_v1'] LOOP
    EXECUTE format('ALTER TABLE saly.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON saly.%I FROM PUBLIC, anon, authenticated', t);
  END LOOP;
END
$acl$;

CREATE FUNCTION saly.creative_render_append_only_v1()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
BEGIN
  RAISE EXCEPTION 'SALY_RENDER_REGISTRY_APPEND_ONLY:%', TG_TABLE_NAME;
END
$function$;
REVOKE ALL ON FUNCTION saly.creative_render_append_only_v1() FROM PUBLIC;

CREATE TRIGGER trg_creative_renders_append_only_v1
BEFORE UPDATE OR DELETE ON saly.creative_renders_v1
FOR EACH ROW EXECUTE FUNCTION saly.creative_render_append_only_v1();
CREATE TRIGGER trg_creative_render_authorizations_append_only_v1
BEFORE UPDATE OR DELETE ON saly.creative_render_authorizations_v1
FOR EACH ROW EXECUTE FUNCTION saly.creative_render_append_only_v1();
CREATE TRIGGER trg_creative_closure_invalidation_errata_append_only_v1
BEFORE UPDATE OR DELETE ON saly.creative_closure_invalidation_errata_v1
FOR EACH ROW EXECUTE FUNCTION saly.creative_render_append_only_v1();

-- 4. Spec sellado para el render (lectura, solo service_role).
CREATE FUNCTION saly.creative_render_spec_v1(p_order_id bigint)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
DECLARE
  a saly.creative_render_authorizations_v1%ROWTYPE;
  s jsonb;
  v_copy jsonb;
  v_spec jsonb;
BEGIN
  SELECT * INTO a FROM saly.creative_render_authorizations_v1 WHERE order_id=p_order_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'SALY_RENDER_ORDER_NOT_AUTHORIZED:%', p_order_id; END IF;

  SELECT r.input_snapshot INTO s
  FROM saly.creative_runs r
  WHERE r.id=a.source_run_id AND r.order_id=a.order_id AND r.item_id=a.item_id;
  IF s IS NULL THEN RAISE EXCEPTION 'SALY_RENDER_SOURCE_SNAPSHOT_MISSING'; END IF;

  SELECT jsonb_object_agg(e->>'component', e->>'value')
  INTO v_copy
  FROM jsonb_array_elements(s#>'{screen_spec,visual_blueprint,copy_locked,overrides}') e;

  IF v_copy IS NULL
     OR s#>>'{visual_contract,official_cta,background}' !~ '^#[0-9A-F]{6}$'
     OR s#>>'{visual_contract,official_cta,foreground}' !~ '^#[0-9A-F]{6}$'
     OR jsonb_array_length(s#>'{screen_spec,visual_blueprint,output,dimensions}') <> 2
  THEN RAISE EXCEPTION 'SALY_RENDER_SOURCE_SNAPSHOT_INCOMPLETE'; END IF;

  v_spec := jsonb_build_object(
    'schema_version','SALY_RENDER_SPEC_V1',
    'order_id',a.order_id,
    'item_id',a.item_id,
    'source_run_id',a.source_run_id,
    'layout',a.layout,
    'width',(s#>>'{screen_spec,visual_blueprint,output,dimensions,0}')::integer,
    'height',(s#>>'{screen_spec,visual_blueprint,output,dimensions,1}')::integer,
    'copy',v_copy,
    'cta_bg',s#>>'{visual_contract,official_cta,background}',
    'cta_fg',s#>>'{visual_contract,official_cta,foreground}',
    'brand',s#>>'{visual_contract,brand_color,value}',
    'logo_asset_id',9,
    'logo_sha256',(SELECT b.sha256 FROM saly.brand_assets b WHERE b.id=9),
    'restrictions',s#>'{screen_spec,visual_blueprint,restrictions}'
  );
  RETURN v_spec || jsonb_build_object(
    'spec_sha256', encode(sha256(convert_to(v_spec::text,'UTF8')),'hex'));
END
$function$;

-- 5. Registro del render (solo service_role, evidencia calculada por la Edge).
CREATE FUNCTION saly.creative_render_record_v1(p jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
DECLARE
  v_spec jsonb;
  v_id bigint;
BEGIN
  IF jsonb_typeof(p) IS DISTINCT FROM 'object'
     OR p->>'evidence_source' IS DISTINCT FROM 'EDGE_COMPUTED_FROM_BYTES'
     OR coalesce(p->>'png_sha256','') !~ '^[0-9a-f]{64}$'
     OR coalesce(p->>'png_bytes','') !~ '^[1-9][0-9]{0,8}$'
     OR coalesce(p->>'workflow_run_id','') !~ '^[0-9]{1,20}$'
     OR coalesce(p->>'storage_path','') !~ '^saly-creative-renders/order-[0-9]+/[0-9a-f]{64}\.png$'
     OR jsonb_typeof(p->'render_receipt') IS DISTINCT FROM 'object'
  THEN RAISE EXCEPTION 'SALY_RENDER_RECORD_INPUT_INVALID'; END IF;

  v_spec := saly.creative_render_spec_v1((p->>'order_id')::bigint);

  IF p->>'spec_sha256' IS DISTINCT FROM v_spec->>'spec_sha256'
  THEN RAISE EXCEPTION 'SALY_RENDER_SPEC_SHA_MISMATCH'; END IF;
  IF (p->>'width')::integer IS DISTINCT FROM (v_spec->>'width')::integer
     OR (p->>'height')::integer IS DISTINCT FROM (v_spec->>'height')::integer
  THEN RAISE EXCEPTION 'SALY_RENDER_DIMENSIONS_MISMATCH'; END IF;
  IF p->>'storage_path' IS DISTINCT FROM
       format('saly-creative-renders/order-%s/%s.png', v_spec->>'order_id', p->>'png_sha256')
  THEN RAISE EXCEPTION 'SALY_RENDER_STORAGE_PATH_MISMATCH'; END IF;
  IF p#>>'{render_receipt,literals_missing}' IS DISTINCT FROM '0'
     OR p#>>'{render_receipt,logo_sha256}' IS DISTINCT FROM v_spec->>'logo_sha256'
  THEN RAISE EXCEPTION 'SALY_RENDER_RECEIPT_CHECKS_FAILED'; END IF;

  INSERT INTO saly.creative_renders_v1
    (order_id,item_id,layout,spec_sha256,png_sha256,png_bytes,width,height,
     storage_path,evidence_source,render_receipt,workflow_run_id)
  VALUES
    ((v_spec->>'order_id')::bigint,(v_spec->>'item_id')::bigint,v_spec->>'layout',
     v_spec->>'spec_sha256',p->>'png_sha256',(p->>'png_bytes')::integer,
     (p->>'width')::integer,(p->>'height')::integer,p->>'storage_path',
     'EDGE_COMPUTED_FROM_BYTES',p->'render_receipt',p->>'workflow_run_id')
  ON CONFLICT (storage_path) DO NOTHING
  RETURNING id INTO v_id;

  IF v_id IS NULL THEN
    SELECT id INTO v_id FROM saly.creative_renders_v1 WHERE storage_path=p->>'storage_path';
    RETURN jsonb_build_object('status','ALREADY_RECORDED','render_id',v_id,
                              'png_sha256',p->>'png_sha256');
  END IF;
  RETURN jsonb_build_object('status','RECORDED','render_id',v_id,
                            'png_sha256',p->>'png_sha256','storage_path',p->>'storage_path');
END
$function$;

REVOKE ALL ON FUNCTION saly.creative_render_spec_v1(bigint) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION saly.creative_render_record_v1(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION saly.creative_render_spec_v1(bigint) TO service_role;
GRANT EXECUTE ON FUNCTION saly.creative_render_record_v1(jsonb) TO service_role;
GRANT USAGE ON SCHEMA saly TO service_role;

-- Puerta PostgREST en public (la Edge llama /rest/v1/rpc/...).
CREATE FUNCTION public.lf_saly_creative_render_spec_v1(p_order_id bigint)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER
SET search_path TO 'pg_catalog', 'pg_temp'
AS $$ SELECT saly.creative_render_spec_v1(p_order_id) $$;
CREATE FUNCTION public.lf_saly_creative_render_record_v1(p jsonb)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER
SET search_path TO 'pg_catalog', 'pg_temp'
AS $$ SELECT saly.creative_render_record_v1(p) $$;
REVOKE ALL ON FUNCTION public.lf_saly_creative_render_spec_v1(bigint) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.lf_saly_creative_render_record_v1(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_creative_render_spec_v1(bigint) TO service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_creative_render_record_v1(jsonb) TO service_role;

-- 6. Bucket privado para los PNG.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('saly-creative-renders','saly-creative-renders',false,5242880,ARRAY['image/png'])
ON CONFLICT (id) DO NOTHING;

-- 7. Datos: autorizar SOLO los pedidos 11 y 22 (regeneración aprobada por el dueño).
INSERT INTO saly.creative_render_authorizations_v1
  (order_id,item_id,source_run_id,layout,authorized_by,reason)
VALUES
  (11,15,21,'SOLICITAR_ADELANTO_V1','OWNER_PLAN_20261129',
   'Regenerar imagen real del pedido 11 (cierre invalidado en fase 0).'),
  (22,26,22,'HOME_COMPACTO_V1','OWNER_PLAN_20261129',
   'Regenerar imagen real del pedido 22 (cierre invalidado en fase 0).');

-- 8. Fe de erratas de la fase 0: el contrato del pedido 22 es 1086x1448, no 390x844.
INSERT INTO saly.creative_closure_invalidation_errata_v1
  (invalidation_id,corrected_field,corrected_text,note)
SELECT i.id,'reason',
  'Mismo patrón que el pedido 11: cierre por migración con evidencia escrita a mano; el PNG declarado no se observó ni es recuperable.',
  'Corrige la afirmación de que el PNG no cumplía 390x844: el contrato del pedido 22 (RUN 22) exige 1086x1448 y eso fue lo declarado.'
FROM saly.creative_closure_invalidations_v1 i WHERE i.run_id=22;

UPDATE transversal.error_knowledge
SET evidencia='Pedido 11: RUN 21 provider_attested=false, native_prompt_byte_match_proven=false; el ejecutor admitió no haber generado la imagen. Pedido 22: RUN 22 con evidencia escrita en la migración de cierre (#4880); PNG no visible ni recuperable. (Corrección: su contrato es 1086x1448, coincide con lo declarado.)',
    updated_at=clock_timestamp()
WHERE codigo='SALY-CREATIVE-CLOSURE-WITHOUT-MATERIAL-ARTIFACT-20261130-001';

DO $readback$
BEGIN
  IF (SELECT count(*) FROM saly.creative_render_authorizations_v1) <> 2
     OR EXISTS (SELECT 1 FROM saly.creative_render_authorizations_v1 WHERE order_id BETWEEN 12 AND 21)
     OR (SELECT count(*) FROM saly.creative_closure_invalidation_errata_v1) <> 1
     OR NOT EXISTS (SELECT 1 FROM storage.buckets WHERE id='saly-creative-renders' AND NOT public)
  THEN RAISE EXCEPTION 'SALY_PHASE1_READBACK_FAILED'; END IF;
  PERFORM saly.creative_render_spec_v1(11);
  RAISE NOTICE 'SALY_PHASE1|PASS|authorized=11,22|frozen=12-21';
END
$readback$;

COMMIT;
