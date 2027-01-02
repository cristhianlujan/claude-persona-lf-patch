-- Test projection only. Within a disposable transaction after candidate registration.
-- Caller supplies the existing IG fixture and rolls back. Not a deployment script.
DO $trial$
DECLARE
  op constant text := 'EJECUCION_INPUT_GOVERNANCE_LF';
  a text := pg_get_functiondef('public.lf_attach_operation_policy_snapshot_v1()'::regprocedure);
  g text := pg_get_functiondef('public.lf_operation_policy_snapshot_guard_v1()'::regprocedure);
  anchor constant text := '  if v_snapshots is not null then';
  guard_anchor constant text := 'BEGIN IF OLD.manifest';
  errors text[] := '{}';
BEGIN
  IF current_setting('server_version_num')::int/10000<>17 OR current_setting('listen_addresses')<>''
    OR to_regclass('supabase_migrations.schema_migrations') IS NOT NULL
    OR to_regclass('pg_temp.ig_cases') IS NULL THEN RAISE EXCEPTION 'IG_ISOLATION_REQUIRED'; END IF;
  IF encode(sha256(convert_to(a,'UTF8')),'hex') IS DISTINCT FROM '483451ba3aa1cfd4c9c4fe767325ac54bedde2f4b1362ea17d22cfba1beec674'
    OR position(anchor IN a)=0 THEN errors:=array_append(errors,'Check admission definition'); END IF;
  IF encode(sha256(convert_to(g,'UTF8')),'hex') IS DISTINCT FROM 'ae20acb4a9dc778281122922d36e0c27c87d507f6fab8a4bb12b8b6070241f78'
    OR position(guard_anchor IN g)=0 THEN errors:=array_append(errors,'Check guard definition'); END IF;
  IF EXISTS (SELECT FROM public.v_lf_operation_policy_snapshot WHERE operation_code=op) OR
    (SELECT count(*) FROM public.lf_operation_policy_bindings b JOIN public.lf_policy_versions p USING(policy_code)
      WHERE b.operation_code=op AND b.binding_status='INACTIVE' AND b.required
        AND p.status='CANDIDATE' AND p.policy_version='v0.1'
        AND p.policy_sha=encode(sha256(convert_to(p.policy_payload::text,'UTF8')),'hex')
        AND p.policy_payload->>'policy_role'=b.policy_role
        AND (b.policy_code,b.policy_role) IN (('POL-LF-IG-SCREEN-PASS','SCREEN_PASS_POLICY'),
          ('POL-LF-IG-OBJECT-PASS','OBJECT_PASS_POLICY')))<>2
    THEN errors:=array_append(errors,'Check inactive policy pair'); END IF;
  IF NOT EXISTS (SELECT FROM public.lf_test_requirement_bindings b WHERE b.subject_type='OPERATION'
      AND b.subject_code=op AND b.status='CANDIDATO' AND b.suite_code='TS-IG-OP-ADMISSION-V1'
      AND b.required AND b.independent_review_required AND b.rollback_required)
    THEN errors:=array_append(errors,'Check candidate matrix binding'); END IF;
  IF cardinality(errors)>0 THEN RAISE EXCEPTION '%',array_to_string(errors,' | '); END IF;

  -- Project the catalog only in this fixture. Do not rewrite signed payloads.
  UPDATE public.lf_policy_versions SET status='ACTIVE'
    WHERE policy_code IN ('POL-LF-IG-SCREEN-PASS','POL-LF-IG-OBJECT-PASS') AND policy_version='v0.1';
  UPDATE public.lf_operation_policy_bindings SET binding_status='ACTIVE'
    WHERE operation_code=op AND policy_code IN ('POL-LF-IG-SCREEN-PASS','POL-LF-IG-OBJECT-PASS')
      AND binding_status='INACTIVE';
  UPDATE public.lf_test_requirement_bindings SET status='ACTIVE'
    WHERE binding_code='BIND-OP-IG-ADMISSION-V1' AND subject_code=op AND status='CANDIDATO';

  EXECUTE replace(a,anchor,$object$
  IF new.operation_code='EJECUCION_INPUT_GOVERNANCE_LF' THEN
    DECLARE
      subject jsonb := new.manifest->'ig_subject';
      keys constant text[] := ARRAY['execution_id','instancia','tipo','codigo','alcance_ref','sha256'];
      role_key text;
    BEGIN
      IF jsonb_typeof(new.manifest) IS DISTINCT FROM 'object' OR new.manifest ? 'operation_policy_snapshots'
        OR new.started_at IS NULL OR NOT isfinite(new.started_at) THEN
        RAISE EXCEPTION 'IG_INVALID_ENVELOPE';
      END IF;
      IF subject IS NOT NULL THEN
        IF jsonb_typeof(subject) IS DISTINCT FROM 'object' OR new.target_type IS DISTINCT FROM 'CAPABILITY'
          OR new.manifest ?| ARRAY['pantalla_id','run_id','screen_code','resolved_screen_code','pantalla_codigo']
          OR subject-keys<>'{}'::jsonb
          OR EXISTS (SELECT FROM unnest(keys) k WHERE jsonb_typeof(subject->k) IS DISTINCT FROM 'string'
                OR btrim(subject->>k)='' OR subject->>k<>btrim(subject->>k))
          OR subject->>'tipo' NOT IN ('MODULE','PROCESS','FLOW','API')
          OR subject->>'instancia' NOT IN ('lf_ops','saly','plataforma')
          OR subject->>'sha256' !~ '^[a-f0-9]{64}$'
          OR subject->>'execution_id' IS DISTINCT FROM new.execution_id THEN
          RAISE EXCEPTION 'IG_INVALID_SUBJECT';
        END IF;
        role_key:='OBJECT_PASS_POLICY';
      ELSIF new.target_type='CAPABILITY' THEN
        role_key:='SCREEN_PASS_POLICY';
      ELSIF new.target_type IS DISTINCT FROM 'OPERATION'
        OR new.manifest->>'mode' IS DISTINCT FROM 'OPERATION_REQUALIFICATION_BOOTSTRAP_ONLY'
        OR new.manifest->'operation_requalification_bootstrap_only' IS DISTINCT FROM 'true'::jsonb
        OR new.target_code IS DISTINCT FROM new.operation_code THEN
        RAISE EXCEPTION 'IG_INVALID_TARGET';
      END IF;
      -- Qualification requires the pair. Functional runs use only the selected
      -- branch, retaining every other snapshot demanded by the catalog.
      IF v_snapshots ? 'PASS_POLICY' OR
        (SELECT count(DISTINCT p.policy_role) FROM public.v_lf_operation_policy_snapshot p
          JOIN public.lf_policy_versions v USING(policy_code,policy_version,policy_sha)
          WHERE p.operation_code=new.operation_code AND p.required AND p.binding_updated_at IS NOT NULL
            AND p.policy_role IN ('SCREEN_PASS_POLICY','OBJECT_PASS_POLICY')
            AND (role_key IS NULL OR p.policy_role=role_key)
            AND p.policy_payload->>'policy_role'=p.policy_role
            AND p.policy_payload->>'applies_to_operation_code'=new.operation_code
            AND v.status='ACTIVE' AND v.effective_at<=new.started_at
            AND (v.superseded_at IS NULL OR v.superseded_at>new.started_at))<> (CASE WHEN role_key IS NULL THEN 2 ELSE 1 END)
        OR ((role_key IS NULL OR role_key='SCREEN_PASS_POLICY') AND v_snapshots#>'{SCREEN_PASS_POLICY,policy_payload,required_steps}'
          IS DISTINCT FROM '["resolve_screen","execute_input_governance"]'::jsonb)
        OR ((role_key IS NULL OR role_key='OBJECT_PASS_POLICY') AND v_snapshots#>'{OBJECT_PASS_POLICY,policy_payload,required_steps}'
          IS DISTINCT FROM '["resolve_object","report_output"]'::jsonb) THEN
        RAISE EXCEPTION 'IG_POLICY_SET_INVALID';
      END IF;
      IF role_key IS NOT NULL THEN
        v_snapshots:=jsonb_set(v_snapshots,'{PASS_POLICY}',v_snapshots->role_key);
      END IF;
    END;
  END IF;
$object$||anchor);
  EXECUTE replace(g,guard_anchor,$immutable$BEGIN
  IF (OLD.operation_code='EJECUCION_INPUT_GOVERNANCE_LF' OR NEW.operation_code='EJECUCION_INPUT_GOVERNANCE_LF')
    AND (OLD.execution_id IS DISTINCT FROM NEW.execution_id OR OLD.operation_code IS DISTINCT FROM NEW.operation_code
      OR OLD.target_code IS DISTINCT FROM NEW.target_code OR OLD.target_type IS DISTINCT FROM NEW.target_type
      OR OLD.started_at IS DISTINCT FROM NEW.started_at
      OR OLD.manifest->'ig_subject' IS DISTINCT FROM NEW.manifest->'ig_subject'
      OR (NEW.manifest ? 'ig_subject' AND NEW.manifest ?| ARRAY['pantalla_id','run_id','screen_code','resolved_screen_code','pantalla_codigo']))
  THEN RAISE EXCEPTION 'IG_ADMISSION_IMMUTABLE'; END IF;
  IF OLD.manifest$immutable$);
  CREATE OR REPLACE TRIGGER trg_01_lf_operation_policy_snapshot_guard_v1
    BEFORE UPDATE OF status,manifest,started_at,execution_id,operation_code,target_code,target_type
    ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_operation_policy_snapshot_guard_v1();
END
$trial$;

-- The fixture discards every synthetic execution in a nested transaction.
DO $regression$
DECLARE
  op constant text := 'EJECUCION_INPUT_GOVERNANCE_LF';
  kind text;
  eid text;
  input jsonb;
  snapshots jsonb;
  variant text;
  failures text[] := '{}';
BEGIN
  IF current_setting('server_version_num')::int/10000<>17 OR current_setting('listen_addresses')<>''
     OR to_regclass('supabase_migrations.schema_migrations') IS NOT NULL
     OR to_regclass('pg_temp.ig_cases') IS NULL THEN RAISE EXCEPTION 'IG_ISOLATION_REQUIRED'; END IF;
  FOREACH kind IN ARRAY ARRAY['SCREEN','MODULE','PROCESS','FLOW','API'] LOOP
    eid:='TEST-IG-POLICY-'||kind;
    variant:=CASE WHEN kind='SCREEN' THEN 'SCREEN_PASS_POLICY' ELSE 'OBJECT_PASS_POLICY' END;
    input:=CASE WHEN kind='SCREEN' THEN '{"pantalla_id":1}'::jsonb ELSE jsonb_build_object(
      'ig_subject',jsonb_build_object('instancia','lf_ops','tipo',kind,'codigo','DEMO',
        'alcance_ref','fixture://test','execution_id',eid,'sha256',repeat('a',64))) END;
    BEGIN
      INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,manifest)
      VALUES(eid,op,'CAPABILITY','EDGE_FN_INPUT_GOVERNANCE_AGENT_V1','IN_PROGRESS',input)
      RETURNING manifest->'operation_policy_snapshots' INTO snapshots;
      IF (snapshots ?& ARRAY['SCREEN_PASS_POLICY','OBJECT_PASS_POLICY','PASS_POLICY']) IS NOT TRUE
        OR snapshots->'PASS_POLICY' IS DISTINCT FROM snapshots->variant
        OR EXISTS (SELECT FROM public.v_lf_operation_policy_snapshot p WHERE p.operation_code=op AND p.required
            AND snapshots->p.policy_role->>'policy_sha' IS DISTINCT FROM p.policy_sha)
      THEN failures:=array_append(failures,'Reconcile variant snapshot '||kind); END IF;
      BEGIN
        UPDATE public.lf_operation_execution SET started_at=started_at+interval '1 second' WHERE execution_id=eid;
        failures:=array_append(failures,'Protect start time '||kind);
      EXCEPTION WHEN raise_exception THEN
        IF SQLERRM<>'IG_ADMISSION_IMMUTABLE' THEN RAISE; END IF;
      END;
      BEGIN
        UPDATE public.lf_operation_execution SET manifest=CASE WHEN kind='SCREEN'
          THEN manifest||'{"ig_subject":null}'::jsonb ELSE manifest-'ig_subject' END WHERE execution_id=eid;
        failures:=array_append(failures,'Protect subject '||kind);
      EXCEPTION WHEN raise_exception THEN
        IF SQLERRM<>'IG_ADMISSION_IMMUTABLE' THEN RAISE; END IF;
      END;
      RAISE EXCEPTION USING ERRCODE='ZIG29',MESSAGE='discard test execution';
    EXCEPTION WHEN SQLSTATE 'ZIG29' THEN NULL;
      WHEN OTHERS THEN failures:=array_append(failures,'Review '||kind||' '||SQLSTATE||' '||SQLERRM);
    END;
  END LOOP;
  IF cardinality(failures)>0 THEN RAISE EXCEPTION '%',array_to_string(failures,' | '); END IF;
END
$regression$;
