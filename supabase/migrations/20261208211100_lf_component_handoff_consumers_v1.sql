-- Candidate for the governed migration lane (after 20261208211000).
-- Moves the "which component does this Router handoff target" decision from
-- the J18-specific predicate lf_j18_scope_requested_v1 to data in the generic
-- component registry. Today the registry holds exactly the J18 aliases, so the
-- decision is unchanged (proven equivalent in PG17). lf_skill_invoke_v1 is
-- rewired. lf_profile_execution_trust_validation_v2 and the judge updater keep
-- the J18 legacy path for in-flight repair executions and the historical Train
-- effect; they move to an activation readback before L6 retires lf_j18_*.
BEGIN;

DO $preflight$
BEGIN
  IF to_regclass('private.lf_component_types_v1') IS NULL
     OR md5(pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure))
        <> '09bb95dd6def15f5fbef10ca1a66cab5' THEN
    RAISE EXCEPTION 'LF_COMPONENT_HANDOFF_PREIMAGE_DRIFT';
  END IF;
END $preflight$;

-- Router handoff aliases per component. COMPONENTE hints match the component
-- code exactly; any other target type matches a normalized phrase.
CREATE TABLE private.lf_component_aliases_v1 (
  business text NOT NULL,
  channel text NOT NULL,
  handoff_target_type text NOT NULL CHECK (handoff_target_type ~ '^[A-Z_]+$'),
  alias text NOT NULL CHECK (alias = btrim(alias) AND alias <> ''),
  component_type text NOT NULL REFERENCES private.lf_component_types_v1 (component_type),
  component_code text NOT NULL,
  PRIMARY KEY (business, channel, handoff_target_type, alias),
  CHECK (handoff_target_type = 'COMPONENTE'
         OR alias = lower(regexp_replace(alias,'[[:space:]]+',' ','g')))
);
ALTER TABLE private.lf_component_aliases_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lf_component_aliases_v1 FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER lf_component_alias_immutable_v1
  BEFORE UPDATE OR DELETE OR TRUNCATE ON private.lf_component_aliases_v1
  FOR EACH STATEMENT EXECUTE FUNCTION private.lf_component_immutable_v1();

CREATE FUNCTION private.lf_component_handoff_target_v1(h jsonb) RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, private AS $fn$
  SELECT jsonb_build_object('component_type', a.component_type, 'component_code', a.component_code)
    FROM private.lf_component_aliases_v1 a
   WHERE a.business = h->>'business' AND a.channel = h->>'channel'
     AND a.handoff_target_type = h#>>'{scope,target_type}'
     AND a.alias = CASE WHEN a.handoff_target_type = 'COMPONENTE' THEN h#>>'{scope,target_hint}'
                        ELSE lower(regexp_replace(btrim(h#>>'{scope,target_hint}'),'[[:space:]]+',' ','g')) END;
$fn$;

CREATE FUNCTION private.lf_component_handoff_requested_v1(h jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, private AS $fn$
  SELECT coalesce(private.lf_component_handoff_target_v1(h) IS NOT NULL, false);
$fn$;

REVOKE ALL ON FUNCTION private.lf_component_handoff_target_v1(jsonb), private.lf_component_handoff_requested_v1(jsonb)
  FROM PUBLIC, anon, authenticated, service_role;

INSERT INTO private.lf_component_aliases_v1 (business, channel, handoff_target_type, alias, component_type, component_code)
SELECT 'LF', 'PROGRAMACION', t, a, 'EVALUATOR', 'CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'
  FROM (VALUES
    ('COMPONENTE', 'MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1'),
    ('JUDGE', 'juez 18 del profile creator'),
    ('JUDGE', 'juez número 18 del profile creator'),
    ('JUDGE', 'juez 18 del profile creator de lf'),
    ('JUDGE', 'juez número 18 del profile creator de lf')
  ) v(t, a);

-- Rewire the skill invoker: exact preimage, exact anchor count, same grants.
DO $consumers$
DECLARE
  definition text;
  anchor constant text := 'public.lf_j18_scope_requested_v1(';
BEGIN
  definition := pg_get_functiondef('public.lf_skill_invoke_v1(text,text,jsonb)'::regprocedure);
  IF (length(definition) - length(replace(definition, anchor, ''))) / length(anchor) <> 3 THEN
    RAISE EXCEPTION 'LF_COMPONENT_HANDOFF_ANCHOR_DRIFT:lf_skill_invoke_v1';
  END IF;
  EXECUTE replace(definition, anchor, 'private.lf_component_handoff_requested_v1(');
END $consumers$;

COMMIT;
