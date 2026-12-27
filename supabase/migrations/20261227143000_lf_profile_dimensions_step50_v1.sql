-- Candidate: enforce received analysis dimensions before sealing step 50.
-- Reuses the existing data-driven obligation, cutover logic and non-delivery exemption.
-- No historical step, business rule, pin, judge or privilege is changed by this migration.
BEGIN;
DO $patch$
DECLARE def text; acl aclitem[]; owner_oid oid;
 sig constant regprocedure:='public.lf_profile_execution_trust_validation_v2(text,text,jsonb)'::regprocedure;
 old_text constant text:=$old$  elsif p_step_id='semantic_judge' then$old$;
 new_text constant text:=$new$  elsif p_step_id='execute_profile' then
    -- Same admitted dimension authority and DELIVERABLE_NOT_DUE exception as step 70.
    -- Fail before the core recorder can seal a clean output; retain the step 70 check.
    if not coalesce((select jsonb_path_exists(p_evidence_payload->'profile_output',
                                 (c.config_value::jsonb->>'when')::jsonpath,'{}',true)
          from plataforma.config_global c
         where c.scope='NUCLEO' and c.config_key='DELIVERABLE_NOT_DUE'
           and c.value_type='JSON' and c.value_status='REAL' and c.valid_from<=now()
         order by c.valid_from desc limit 1),false) then
      hard:=hard||private.lf_profile_dimensions_unanswered_v1(p_execution_id,p_evidence_payload->'profile_output');
    end if;

  elsif p_step_id='semantic_judge' then$new$;
BEGIN
 SELECT pg_get_functiondef(oid),proacl,proowner INTO def,acl,owner_oid FROM pg_proc WHERE oid=sig;
 IF md5(def) IS DISTINCT FROM '3c996da3a6ecdf5b4da961f28b26fc81' OR array_length(string_to_array(def,old_text),1)<>2 THEN
  RAISE EXCEPTION 'Reconcile the exact live trust validator before applying (%)',md5(def)
    USING HINT='Recover the current source and rerun compatibility and migration parity.';
 END IF;
 EXECUTE replace(def,old_text,new_text);
 IF EXISTS(SELECT FROM pg_proc WHERE oid=sig AND (proacl IS DISTINCT FROM acl OR proowner IS DISTINCT FROM owner_oid)) THEN
  RAISE EXCEPTION 'Trust validator authority changed' USING HINT='Restore the original ACL and owner; do not publish.';
 END IF;
END $patch$;
COMMIT;
