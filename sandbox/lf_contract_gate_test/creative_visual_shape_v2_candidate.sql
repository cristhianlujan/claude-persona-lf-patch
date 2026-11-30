-- Candidate only. Not a production migration. No order/copy mutations.
-- Run against an isolated database with the actual v1 constraint present.
-- B2: promote as a separately classified, single migration PR through Train.
BEGIN;
ALTER TABLE saly.creative_render_copy_v1
  DROP CONSTRAINT creative_render_copy_visual_shape_v1;
ALTER TABLE saly.creative_render_copy_v1
  ADD CONSTRAINT creative_render_copy_visual_shape_v1 CHECK (
    jsonb_typeof(visual) = 'object'
    AND (visual - ARRAY['icon','steps','otp_error','field_error','sheet',
                       'components','composition','theme_roles','theme_shape']) = '{}'::jsonb
    AND (NOT visual ? 'components' OR jsonb_typeof(visual->'components') = 'object')
    AND (NOT visual ? 'composition' OR jsonb_typeof(visual->'composition') = 'object')
    AND (NOT visual ? 'theme_roles' OR jsonb_typeof(visual->'theme_roles') = 'object')
    AND (NOT visual ? 'theme_shape' OR jsonb_typeof(visual->'theme_shape') = 'object')
    AND NOT (visual ? 'components' AND visual ? 'composition')
  );
-- Verify the actual installed CHECK, using a temp table with the same constraint,
-- not synthetic inserts into real order tables.
CREATE TEMP TABLE creative_visual_shape_probe (visual jsonb NOT NULL);
DO $$
DECLARE
  definition text;
  row_case record;
  actual boolean;
BEGIN
  SELECT pg_get_constraintdef(oid) INTO STRICT definition
  FROM pg_constraint
  WHERE conrelid='saly.creative_render_copy_v1'::regclass
    AND conname='creative_render_copy_visual_shape_v1';
  EXECUTE 'ALTER TABLE creative_visual_shape_probe ADD CONSTRAINT visual_probe ' || definition;
  FOR row_case IN SELECT * FROM (VALUES
    ('legacy','{"icon":"ok","steps":[],"otp_error":false,"field_error":false,"sheet":true}'::jsonb,true),
    ('empty','{}'::jsonb,true),
    ('home','{"components":{"hero":{}}}'::jsonb,true),
    ('compose','{"composition":{"blocks":[]},"theme_roles":{},"theme_shape":{}}'::jsonb,true),
    ('unknown_key','{"arbitrary_html":"x"}'::jsonb,false),
    ('components_array','{"components":[]}'::jsonb,false),
    ('composition_null','{"composition":null}'::jsonb,false),
    ('roles_string','{"theme_roles":"x"}'::jsonb,false),
    ('shape_number','{"theme_shape":1}'::jsonb,false),
    ('non_object','[]'::jsonb,false),
    ('both_layouts','{"components":{},"composition":{}}'::jsonb,false)
  ) AS c(name,visual,expected) LOOP
    actual := true;
    BEGIN
      INSERT INTO creative_visual_shape_probe VALUES (row_case.visual);
    EXCEPTION WHEN check_violation THEN
      actual := false;
    END;
    IF actual IS DISTINCT FROM row_case.expected THEN
      RAISE EXCEPTION 'creative_visual_shape_test_failed:%',row_case.name;
    END IF;
  END LOOP;
END $$;
ROLLBACK;
