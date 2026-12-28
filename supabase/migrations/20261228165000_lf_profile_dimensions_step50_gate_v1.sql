-- Reject omissions in admitted dimensions before accrediting step 50.
-- Keep step 70 as defense; existing operation-neutral recorder owns D06/D07.
-- No row/history change, grants, new rules or profile-specific behavior.
BEGIN;
DO $early$
DECLARE fn text; old_text text:=$old$  elsif p_step_id='semantic_judge' then$old$;
 new_text text:=$new$  elsif p_step_id='execute_profile' then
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
 SELECT pg_get_functiondef(to_regprocedure('public.lf_profile_execution_trust_validation_v2(text,text,jsonb)')) INTO fn;
 IF fn IS NULL OR to_regprocedure('private.lf_profile_dimensions_unanswered_v1(text,jsonb)') IS NULL
    OR length(fn)-length(replace(fn,old_text,''))<>length(old_text)
    OR strpos(fn,new_text)>0
    OR strpos(fn,'private.lf_profile_dimensions_unanswered_v1(p_execution_id,execute_step.evidence_payload')=0 THEN
   RAISE EXCEPTION 'STEP50_DIMENSION_SOURCE_DRIFT: recover the current trust validator and existing dimension resolver; requalify before apply';
 END IF;
 EXECUTE replace(fn,old_text,new_text);
END $early$;
COMMIT;
