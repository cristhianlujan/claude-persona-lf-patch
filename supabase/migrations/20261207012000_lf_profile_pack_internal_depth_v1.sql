-- LF #5082: step 180 only. Preserve existing recorder and other gates.
DO $guard$
DECLARE actor text; n integer; original text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,actor FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_profile_pack_internal_depth_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'PROFILE_PACK_DEPTH_TRAIN_REQUIRED'; END IF;
 original:=pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure);
 IF encode(extensions.digest(convert_to(original,'UTF8'),'sha256'),'hex') IS DISTINCT FROM '5e817da572de66c9318a0fabb32720a09ef051a9a589e2f43952d6231983ad38'
 THEN RAISE EXCEPTION 'PROFILE_PACK_DEPTH_PREIMAGE_DRIFT'; END IF;
 EXECUTE replace(original,$anchor$  -- Reject generic depth assertions and bind evidence to the frozen candidate.$anchor$,$patch$  -- Step 180: full coverage of the frozen pack, plus an explicit acceptance threshold.
  -- A ledger/blob binding is not independent semantic judgment of the findings.
  if p_step_id='pack_internal_depth_validation' then
    v_depth_evidence:=p_evidence_payload->'pack_items_have_depth_matrix';
    select evidence_payload->'design_complete' into v_depth_design
      from public.lf_operation_execution_steps where execution_id=p_execution_id
      and step_id='canonical_design' and status='STEP_CLEAN_PASS';
    if jsonb_typeof(v_depth_evidence) is distinct from 'object'
       or v_depth_evidence->>'execution_id' is distinct from p_execution_id
       or v_depth_evidence->>'review_mode' is distinct from 'NATIVE_SAME_CONTEXT'
       or coalesce(v_depth_design->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
       or v_depth_evidence->>'candidate_revision' is distinct from v_depth_design->>'candidate_tree'
       or jsonb_typeof(v_depth_design->'files') is distinct from 'array'
       or jsonb_typeof(v_depth_evidence->'items') is distinct from 'array' then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_DEPTH_MATRIX_INVALID','retry_allowed',true);
    end if;
    with expected as (select f from jsonb_array_elements(v_depth_design->'files') f),
    supplied as (select x from jsonb_array_elements(v_depth_evidence->'items') x)
    select (
      (select count(*) from expected)>0
      and (select count(distinct f->>'path') from expected)=(select count(*) from expected)
      and (select count(*) from expected)=(select count(*) from supplied)
      and (select count(distinct x->>'path') from supplied)=(select count(*) from supplied)
      and (select count(distinct lower(btrim(x->>'finding'))) from supplied)=(select count(*) from supplied)
      and not exists(
        select 1 from expected e left join supplied a on a.x->>'path'=e.f->>'path'
        where a.x is null or jsonb_typeof(a.x) is distinct from 'object'
          or coalesce(e.f->>'blob_sha','') !~ '^[0-9a-f]{40}$'
          or a.x->>'blob_sha' is distinct from e.f->>'blob_sha'
          or a.x->>'review_status' is distinct from 'DEPTH_READY'
          or jsonb_typeof(a.x->'criterion') is distinct from 'string' or length(btrim(a.x->>'criterion'))<12
          or jsonb_typeof(a.x->'locator') is distinct from 'string' or length(btrim(a.x->>'locator'))<2
          or jsonb_typeof(a.x->'observed') is distinct from 'string' or length(btrim(a.x->>'observed'))<12
          or jsonb_typeof(a.x->'finding') is distinct from 'string' or length(btrim(a.x->>'finding'))<20
          or lower(btrim(a.x->>'finding')) ~ '^(pass|ok|valid|verified|evidence present|evidencia presente|aprobado|verificado)[ .!]*$'
          or jsonb_typeof(a.x->'limitations') is distinct from 'array'
      )
    ) is true into v_depth_valid;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_DEPTH_MATRIX_NOT_BOUND_OR_WEAK','retry_allowed',true);
    end if;
    -- The general depth contract explicitly blocks a judge without thresholds.
    -- Verify the entire acceptance source blob rather than trusting a score claim.
    v_depth_matrix:=v_depth_evidence->'acceptance_source';
    if jsonb_typeof(v_depth_matrix) is distinct from 'object'
       or jsonb_typeof(v_depth_matrix->'content') is distinct from 'string'
       or not exists(select 1 from jsonb_array_elements(v_depth_design->'files') f
          where f->>'path'=v_depth_matrix->>'path'
          and (f->>'path'='judges/score_rubric.md' or
               (f->>'path'='judges/mini_judge.md' and not exists(
                 select 1 from jsonb_array_elements(v_depth_design->'files') q where q->>'path'='judges/score_rubric.md')))
          and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||octet_length(convert_to(v_depth_matrix->>'content','UTF8'))::text,'UTF8')||decode('00','hex')||convert_to(v_depth_matrix->>'content','UTF8'),'sha1'),'hex'))
       or nullif(btrim(v_depth_matrix->>'threshold_line'),'') is null
       or not (v_depth_matrix->>'threshold_line'=any(string_to_array(v_depth_matrix->>'content',chr(10)))) then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_ACCEPTANCE_THRESHOLD_NOT_BOUND','retry_allowed',true);
    end if;
    v_depth_valid:=false;
    if v_depth_matrix->>'threshold_line' ~ '^PASS_MIN_SCORE: [0-9]+([.][0-9]+)?/[0-9]+([.][0-9]+)?$' then
      v_depth_valid:=split_part(substr(v_depth_matrix->>'threshold_line',17),'/',1)::numeric>0
        and split_part(substr(v_depth_matrix->>'threshold_line',17),'/',1)::numeric<=split_part(substr(v_depth_matrix->>'threshold_line',17),'/',2)::numeric;
    elsif v_depth_matrix->>'threshold_line' like 'PASS_VERDICTS: %' then
      begin
        v_gate:=substr(v_depth_matrix->>'threshold_line',16)::jsonb;
        if jsonb_typeof(v_gate)='array' then
          v_depth_valid:=jsonb_array_length(v_gate)>0 and not exists(select 1 from jsonb_array_elements(v_gate) x where jsonb_typeof(x) is distinct from 'string' or nullif(btrim(x#>>'{}'),'') is null or upper(btrim(x#>>'{}')) ~ '(FAIL|BLOCK|RETURN|REJECT)');
        end if;
      exception when invalid_text_representation then v_depth_valid:=false;
      end;
    end if;
    if v_depth_valid is distinct from true then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,'repair_reason','PACK_ACCEPTANCE_THRESHOLD_INVALID','retry_allowed',true);
    end if;
  end if;
  -- Reject generic depth assertions and bind evidence to the frozen candidate.$patch$);
END $guard$;
