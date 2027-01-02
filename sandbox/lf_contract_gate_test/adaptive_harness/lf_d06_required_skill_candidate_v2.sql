-- PUBLIC_SOURCE_SANDBOX_NON_EFFECT. Apply inside a PG17 fixture transaction only.
-- Registration does not qualify a revision, publish a rule or activate a pin.
-- Keep V1 and its descriptor byte-for-byte available for admitted executions.
DO $check$
DECLARE drift text;
BEGIN
 SELECT string_agg(sig, ', ' ORDER BY sig) INTO drift
 FROM (VALUES
   ('private.lf_profile_required_skills_completed_v1(text)','6e731032622a2a4a832d55ed56f1285d319d81711596c1f2ae02dff7bb8fd2c4'),
   ('private.lf_d06_validation_run_v1(text,text,text,jsonb,jsonb)','67081e4e305028d4e0c50df8c5a3fd40f3e5d94aaecb3b9a432a02f2af6d6099'),
   ('private.lf_validator_descriptor_v1(text)','a3329c7a7e26f7a07a01b086a2d3a97ee085cfd7abfa28048365f5d19792747c'),
   ('private.lf_validator_implementation_valid_v1(jsonb)','c35fd04f4e218ae59266a064d3f54591f66f7b0d26b3aab5b21a6089a6a8c33a')
 ) x(sig,expected)
 WHERE (SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') FROM pg_proc WHERE oid=to_regprocedure(sig))
 IS DISTINCT FROM expected;
 IF drift IS NOT NULL THEN RAISE EXCEPTION 'D06_PREDECESSOR_DRIFT %',drift; END IF;
END $check$;

CREATE FUNCTION private.lf_profile_required_skills_completed_v2(p_execution_id text)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 WITH input AS (
   SELECT s.evidence_payload->'skill_execution_receipts' AS items, e.target_code AS profile,
          e.manifest#>>'{router_profile_handoff,channel}' AS channel,
          e.manifest#>'{skill_selection_decision,descriptor_revisions}' AS selected_revisions
   FROM public.lf_operation_execution_steps s
   JOIN public.lf_operation_execution e USING (execution_id)
   WHERE s.execution_id=p_execution_id AND s.step_id='input_validate'
     AND s.status='STEP_PASS_WITH_EVIDENCE' AND e.operation_code='EJECUCION_PERFIL_LF'
 ), receipts AS (
   SELECT r, profile, channel, selected_revisions
   FROM input CROSS JOIN LATERAL jsonb_array_elements(
     CASE WHEN jsonb_typeof(items)='array' THEN items END) AS v(r)
 )
 SELECT CASE
   WHEN (SELECT count(*) FROM input)<>1
     OR (SELECT bool_and(jsonb_typeof(items)='array') FROM input) IS NOT TRUE
     OR EXISTS (
       SELECT FROM receipts WHERE (
         jsonb_typeof(r)='object' AND jsonb_typeof(r->'skill_code')='string'
         AND r->>'skill_code' ~ '^[^[:space:]]+$'
         AND (NOT (r ? 'effect_authorized') OR r->'effect_authorized'='false'::jsonb)
         AND CASE WHEN r ? 'status' THEN
           NOT (r ? 'result') AND r->'effect_authorized'='false'::jsonb
           AND r->>'status' IN ('DEFERRED_NATIVE_SPEC_REQUIRED','DEFERRED_NOT_STEP40')
         ELSE jsonb_typeof(r->'result')='object'
           AND (NOT (r->'result' ? 'effect_authorized') OR r#>'{result,effect_authorized}'='false'::jsonb)
           AND r#>>'{result,status}' IN ('READY','COMPLETED','SKIPPED','PASS','SKILL_FAILED_AS_FINDING')
           AND (NOT (r->'result' ? 'skill_code') OR r#>'{result,skill_code}'=r->'skill_code')
         END
       ) IS NOT TRUE
     ) THEN NULL
   ELSE NOT EXISTS (
     SELECT FROM receipts d WHERE d.r->>'status'='DEFERRED_NATIVE_SPEC_REQUIRED'
     AND NOT EXISTS (
       SELECT FROM public.lf_skill_invocation_v1 i
       JOIN public.lf_profile_skill_selection_receipt_v1 c USING (skill_run_id)
       WHERE i.parent_execution_id=p_execution_id AND c.parent_execution_id=p_execution_id
         AND i.profile_code=d.profile AND c.profile_code=i.profile_code
         AND i.skill_code=d.r->>'skill_code' AND c.skill_code=i.skill_code
         AND i.status='COMPLETED' AND jsonb_typeof(i.output)='object'
         AND i.output<>'{}'::jsonb AND i.skill_run_id ~ '[^[:space:]]'
         AND i.evidence_ref='SKILLRUN:'||i.skill_run_id||':'||encode(sha256(convert_to(i.output::text,'UTF8')),'hex')
         AND c.selection_sha256=encode(sha256(convert_to(c.selection_evidence::text,'UTF8')),'hex')
         AND c.selection_evidence->'execution_id'=to_jsonb(p_execution_id)
         AND c.selection_evidence->'skill_code'=to_jsonb(i.skill_code)
         AND c.selection_evidence->'selection_mode'=to_jsonb(c.selection_mode)
         AND c.channel=d.channel AND c.selection_evidence->'channel'=to_jsonb(c.channel)
         AND CASE
           WHEN c.selection_mode IN ('DETERMINISTIC_INPUT_UNIQUE','DETERMINISTIC_POLICY')
             THEN jsonb_typeof(c.selection_evidence#>'{selection_evidence,source_revision}')='string'
              AND c.selection_evidence#>>'{selection_evidence,source_revision}' ~ '[^[:space:]]'
           WHEN c.selection_mode='SEMANTIC_DESCRIPTOR'
             THEN jsonb_typeof(c.selection_evidence#>'{selection_evidence,descriptor_revision}')='string'
              AND c.selection_evidence#>>'{selection_evidence,descriptor_revision}' ~ '[^[:space:]]'
              AND (d.selected_revisions IS NULL OR (d.selected_revisions->i.skill_code)=
                   c.selection_evidence#>'{selection_evidence,descriptor_revision}')
           ELSE false END
     )
   )
 END
$$;
REVOKE ALL ON FUNCTION private.lf_profile_required_skills_completed_v2(text) FROM PUBLIC;

-- Static binding. No code or signature supplied by a caller is executed.
CREATE FUNCTION private.lf_required_skill_descriptor_v2() RETURNS jsonb
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('interface','LF_DETERMINISTIC_VALIDATOR_V1','fact','required_skills_completed',
   'signature','private.lf_profile_required_skills_completed_v2(text)',
   'definition_sha256',encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex'))
 FROM pg_proc p WHERE p.oid=to_regprocedure('private.lf_profile_required_skills_completed_v2(text)')
   AND p.prokind='f' AND p.prorettype='boolean'::regtype
$$;
REVOKE ALL ON FUNCTION private.lf_required_skill_descriptor_v2() FROM PUBLIC;

CREATE OR REPLACE FUNCTION private.lf_validator_implementation_valid_v1(p_implementation jsonb) RETURNS boolean
LANGUAGE sql STABLE SET search_path=pg_catalog AS $$
 SELECT coalesce(p_implementation=private.lf_validator_descriptor_v1(p_implementation->>'fact'),false)
   OR coalesce(p_implementation=private.lf_required_skill_descriptor_v2(),false)
$$;

INSERT INTO private.lf_component_revisions_v1(component_type,component_code,contract,implementation)
 SELECT 'VALIDATOR','required_skills_completed',private.lf_validator_contract_v1('required_skills_completed'),
        private.lf_required_skill_descriptor_v2();

-- D06 must execute only the implementation the resolver actually pinned.
-- Use the deployed single-anchor pattern and preserve the other domains and ACL.
DO $patch$
DECLARE
 fn regprocedure:='private.lf_d06_validation_run_v1(text,text,text,jsonb,jsonb)'::regprocedure;
 original text; acl aclitem[];
 anchor constant text:=$old$ok:=private.lf_profile_required_skills_completed_v1(p_execution_id);$old$;
 replacement constant text:=$new$IF private.lf_validator_implementation_valid_v1(validator#>'{component,implementation}')
                 AND validator#>>'{component,revision_sha256}'=private.lf_component_revision_digest_v1(
                   'VALIDATOR',fact,private.lf_validator_contract_v1(fact),validator#>'{component,implementation}')
               THEN
                 ok:=CASE validator#>>'{component,implementation,signature}'
                   WHEN 'private.lf_profile_required_skills_completed_v1(text)'
                     THEN private.lf_profile_required_skills_completed_v1(p_execution_id)
                   WHEN 'private.lf_profile_required_skills_completed_v2(text)'
                     THEN private.lf_profile_required_skills_completed_v2(p_execution_id)
                 END;
               END IF;$new$;
BEGIN
 SELECT pg_get_functiondef(oid),proacl INTO STRICT original,acl FROM pg_proc WHERE oid=fn;
 IF (length(original)-length(replace(original,anchor,'')))<>length(anchor) THEN
   RAISE EXCEPTION 'D06_SKILL_RUNNER_ANCHOR_DRIFT';
 END IF;
 EXECUTE replace(original,anchor,replacement);
 IF (SELECT proacl FROM pg_proc WHERE oid=fn) IS DISTINCT FROM acl
   OR pg_get_functiondef(fn) IS DISTINCT FROM replace(original,anchor,replacement)
 THEN RAISE EXCEPTION 'D06_SKILL_RUNNER_READBACK_DRIFT'; END IF;
END $patch$;
