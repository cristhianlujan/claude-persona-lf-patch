-- ACTUALIZACION_DB_LF / MIGRATION_VIA_MERGE_TRAIN.
-- Extend the existing immutable component registry. No new grants or effect authority.
BEGIN;
CREATE TABLE private.lf_component_succession_v1 (
 predecessor_activation_id bigint NOT NULL REFERENCES private.lf_component_activations_v1(activation_id),
 successor_activation_id bigint NOT NULL REFERENCES private.lf_component_activations_v1(activation_id),
 disposition text NOT NULL CHECK (disposition IN ('COMPATIBLE','INCOMPATIBLE')),
 PRIMARY KEY (predecessor_activation_id,successor_activation_id),
 CHECK (successor_activation_id > predecessor_activation_id)
);
-- A compatible line cannot branch or merge. Major versions are separate lines.
CREATE UNIQUE INDEX lf_component_succession_out_v1 ON private.lf_component_succession_v1(predecessor_activation_id) WHERE disposition='COMPATIBLE';
CREATE UNIQUE INDEX lf_component_succession_in_v1 ON private.lf_component_succession_v1(successor_activation_id) WHERE disposition='COMPATIBLE';
ALTER TABLE private.lf_component_succession_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lf_component_succession_v1 FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER lf_component_succession_immutable_v1 BEFORE UPDATE OR DELETE OR TRUNCATE
 ON private.lf_component_succession_v1 FOR EACH STATEMENT EXECUTE FUNCTION private.lf_component_immutable_v1();

CREATE FUNCTION private.lf_component_succession_admit_v1() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog,private AS $fn$
DECLARE a private.lf_component_activations_v1%ROWTYPE;
 b private.lf_component_activations_v1%ROWTYPE;
 ra private.lf_component_revisions_v1%ROWTYPE;
 rb private.lf_component_revisions_v1%ROWTYPE;
 q public.lf_qualification_receipts%ROWTYPE;
BEGIN
 SELECT * INTO STRICT a FROM private.lf_component_activations_v1 WHERE activation_id=NEW.predecessor_activation_id;
 SELECT * INTO STRICT b FROM private.lf_component_activations_v1 WHERE activation_id=NEW.successor_activation_id;
 IF a.component_type IS DISTINCT FROM b.component_type OR a.component_code IS DISTINCT FROM b.component_code
 OR a.consumer_scope IS DISTINCT FROM b.consumer_scope OR a.revision_sha256=b.revision_sha256
 OR NEW.successor_activation_id<=NEW.predecessor_activation_id
 OR private.lf_component_train_authorized_v1(b.promotion_execution_id,'ACTIVATE',b.component_type,b.revision_sha256) IS NOT TRUE
 OR private.lf_component_pin_valid_v1(a.activation_id) IS NOT TRUE
 OR private.lf_component_activation_current_v1(b.activation_id) IS NOT TRUE
 THEN RAISE EXCEPTION 'LF_COMPONENT_SUCCESSION_AUTHORITY_INVALID'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:'||b.component_type||':'||b.component_code,0));
 SELECT * INTO STRICT ra FROM private.lf_component_revisions_v1 WHERE component_type=a.component_type AND component_code=a.component_code AND revision_sha256=a.revision_sha256;
 SELECT * INTO STRICT rb FROM private.lf_component_revisions_v1 WHERE component_type=b.component_type AND component_code=b.component_code AND revision_sha256=b.revision_sha256;
 IF NEW.disposition='INCOMPATIBLE' THEN
  -- A separately qualified major activation remains addressable by its own pin.
  -- An incompatible relation is history, never a traversal edge.
  IF ra.contract IS NOT DISTINCT FROM rb.contract THEN RAISE EXCEPTION 'LF_COMPONENT_SUCCESSION_MAJOR_NOT_PROVEN'; END IF;
  RETURN NEW;
 END IF;
 IF NEW.disposition IS DISTINCT FROM 'COMPATIBLE' OR ra.contract IS DISTINCT FROM rb.contract THEN
  RAISE EXCEPTION 'LF_COMPONENT_SUCCESSION_INCOMPATIBLE';
 END IF;
 SELECT * INTO STRICT q FROM public.lf_qualification_receipts WHERE qualification_id=b.qualification_id;
 -- Reuse the qualified suite; require positive and negative pair-specific evidence
 -- in that exact suite, not a caller's compatibility label or identical hash alone.
 IF private.lf_component_proof_v1(q.subject_type,q.subject_code,rb.revision_sha256,rb.contract_sha256,q.suite_run_ids) IS NOT TRUE
 OR NOT EXISTS (
  SELECT 1 FROM public.lf_test_runs t JOIN public.lf_test_suite_cases c USING(suite_code,test_code)
  WHERE t.suite_run_id=ANY(q.suite_run_ids) AND t.status='PASS'
    AND c.status IN ('CANDIDATO','ACTIVE','VIGENTE')
    AND c.metadata->>'qualification_role'='POSITIVE'
    AND t.actual_output->>'predecessor_revision_sha256'=ra.revision_sha256
    AND t.actual_output->>'revision_sha256'=rb.revision_sha256
    AND t.actual_output->>'compatibility'='COMPATIBLE')
 OR NOT EXISTS (
  SELECT 1 FROM public.lf_test_runs t JOIN public.lf_test_suite_cases c USING(suite_code,test_code)
  WHERE t.suite_run_id=ANY(q.suite_run_ids) AND t.status='PASS'
    AND c.status IN ('CANDIDATO','ACTIVE','VIGENTE')
    AND c.metadata->>'qualification_role'='NEGATIVE'
    AND t.actual_output->>'predecessor_revision_sha256'=ra.revision_sha256
    AND t.actual_output->>'revision_sha256'=rb.revision_sha256
    AND t.actual_output->>'compatibility'='COMPATIBLE')
 THEN RAISE EXCEPTION 'LF_COMPONENT_SUCCESSION_UNDETERMINED'; END IF;
 RETURN NEW;
END $fn$;
CREATE TRIGGER lf_component_succession_admit_v1 BEFORE INSERT ON private.lf_component_succession_v1
 FOR EACH ROW EXECUTE FUNCTION private.lf_component_succession_admit_v1();

CREATE FUNCTION private.lf_component_successor_activation_v1(p_activation_id bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path=pg_catalog,private AS $fn$
 WITH RECURSIVE line(id) AS (
  SELECT p_activation_id WHERE private.lf_component_pin_valid_v1(p_activation_id)
  UNION ALL
  SELECT s.successor_activation_id FROM line l JOIN private.lf_component_succession_v1 s
    ON s.predecessor_activation_id=l.id AND s.disposition='COMPATIBLE'
  WHERE private.lf_component_pin_valid_v1(s.successor_activation_id)
 )
 SELECT max(id) FROM line;
$fn$;
-- Keep the pinned identity check, static adapter and revocation boundary.
CREATE OR REPLACE FUNCTION private.lf_component_resolve_pins_v1(p_type text,p_payload jsonb,p_pins jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog,private AS $fn$
DECLARE pinned record; implementation jsonb; resolved_activation bigint;
BEGIN
 IF private.lf_component_type_bound_v1(p_type) IS NULL THEN RETURN NULL; END IF;
 FOR pinned IN SELECT key AS component_code,value::bigint AS activation_id FROM jsonb_each_text(p_pins)
 LOOP
  IF NOT EXISTS(SELECT 1 FROM private.lf_component_activations_v1 a
    WHERE a.activation_id=pinned.activation_id AND a.component_type=p_type AND a.component_code=pinned.component_code)
  THEN RETURN NULL; END IF;
  resolved_activation:=private.lf_component_successor_activation_v1(pinned.activation_id);
  SELECT r.implementation INTO implementation
    FROM private.lf_component_activations_v1 a JOIN private.lf_component_revisions_v1 r
     USING(component_type,component_code,revision_sha256)
    WHERE a.activation_id=resolved_activation AND a.component_type=p_type AND a.component_code=pinned.component_code;
  IF NOT FOUND THEN RETURN NULL; END IF;
  CASE p_type WHEN 'EVALUATOR' THEN p_payload:=private.lf_evaluator_apply_v1(p_payload,pinned.component_code,implementation); END CASE;
  IF p_payload IS NULL THEN RETURN NULL; END IF;
 END LOOP;
 RETURN p_payload;
END $fn$;
REVOKE ALL ON FUNCTION private.lf_component_succession_admit_v1(),private.lf_component_successor_activation_v1(bigint)
 FROM PUBLIC,anon,authenticated,service_role;
COMMIT;
