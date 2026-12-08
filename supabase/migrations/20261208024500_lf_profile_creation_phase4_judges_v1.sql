-- Creator-only effective mini-judge specialization. No catalog/qualification
-- rewrite, no execution replay, no change to other operation recorders.
DO $guard$
DECLARE actor text; n integer; original text; marker text; patch text; core_original text; core_marker text; core_patch text;
BEGIN
 SELECT count(*),min(e.execution_id) INTO n,actor FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch' AND e.target_code ~ '^[0-9]{14}_lf_profile_creation_phase4_judges_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF n<>1 OR public.lf_router_downstream_authority_validate_v1(actor)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGES_TRAIN_REQUIRED'; END IF;
 original:=pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure);
 IF encode(extensions.digest(convert_to(original,'UTF8'),'sha256'),'hex') IS DISTINCT FROM
 'abc7c19a11e51cb50afefae3f57dd18dfa33bce8a262a69884e470984b9228be'
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGES_PREIMAGE_DRIFT'; END IF;
 marker:=$anchor$  -- Delegate order, canonical judge result and persistence to the existing core.$anchor$;
 IF (length(original)-length(replace(original,marker,'')))/length(marker)<>1
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGES_ANCHOR_NOT_UNIQUE'; END IF;
 patch:=$patch$
  -- The canonical step contract selects the source consumer. Bind all new
  -- receipts to the actual frozen Step150 identity, not a moving branch.
  if v_contract.pass_condition ? 'source_snapshot_v1' then
    declare
      sp jsonb:=v_contract.pass_condition->'source_snapshot_v1';
      d jsonb; src jsonb; inv jsonb; ctx jsonb; supplied jsonb;
      refs jsonb; grp jsonb; core jsonb; p text; sha text; item jsonb;
    begin
      if p_step_id='canonical_design' then d:=p_evidence_payload->'design_complete';
      else select evidence_payload->'design_complete' into d
        from public.lf_operation_execution_steps where execution_id=p_execution_id
          and step_id='canonical_design' and status='STEP_CLEAN_PASS'; end if;
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(src) is distinct from 'object'
        or src->>'repository' is distinct from v_execution.target_repo
        or src->>'target_path' is distinct from v_execution.target_path
        or d->>'package_root' is distinct from src->>'target_path'
        or d->>'candidate_tree' is distinct from src->>'candidate_tree'
        or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}
  -- native findings explicitly not independent. Do not promote caller flags.
  if p_step_id in ('completeness','compatibility','rubric','sandbox','manifest','rule_trace',
                   'partial_scope_guard','evidence_log','report_output') then
    declare
      d jsonb; src jsonb; q jsonb; inv jsonb; pack160 jsonb; m jsonb; s jsonb;
      prior jsonb; threshold jsonb; tasks jsonb; plan_rows jsonb; refs jsonb;
      needed text[]; reason text; assertion text; score numeric; max_score numeric;
      gate_key text;
    begin
      gate_key:=case p_step_id
        when 'completeness' then 'output_completeness'
        when 'compatibility' then 'compatibility_checked'
        when 'rubric' then 'rubric_result'
        when 'sandbox' then 'sandbox_result'
        when 'manifest' then 'manifest_present'
        when 'rule_trace' then 'trace_present'
        when 'partial_scope_guard' then 'no_partial_scope_bypass_or_blocked_scope_bypass_attempt'
        when 'evidence_log' then 'lf_eventos_if_available_and_no_scope_bypass'
        when 'report_output' then 'act0046_report_or_execution_summary_with_scope_bypass_status' end;
      q:=p_evidence_payload->gate_key;
      select evidence_payload->'design_complete' into d from public.lf_operation_execution_steps
        where execution_id=p_execution_id and step_id='canonical_design' and status='STEP_CLEAN_PASS';
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(src) is distinct from 'object'
         or jsonb_typeof(inv) is distinct from 'array' or jsonb_array_length(inv)=0
         or src->>'repository' is distinct from v_execution.target_repo
         or src->>'target_path' is distinct from v_execution.target_path
         or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
         or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}$'
         or q->>'candidate_tree' is distinct from src->>'candidate_tree'
         or q->>'commit_sha' is distinct from src->>'commit_sha'
         or d->>'candidate_tree' is distinct from src->>'candidate_tree'
         or (select count(distinct f->>'path') from jsonb_array_elements(inv) f)<>jsonb_array_length(inv)
         or exists(select 1 from jsonb_array_elements(inv) f where coalesce(f->>'path','')=''
                   or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$')
      then reason:='PHASE4_CANDIDATE_BINDING_INVALID';
      elsif p_step_id in ('completeness','manifest') then
        -- Exact manifest bytes, canonical required/selected file inventory and
        -- actual output schema. A declared count or true flag cannot pass.
        if jsonb_typeof(q->'manifest_content') is distinct from 'string'
           or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='manifest.json'
            and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
             octet_length(convert_to(q->>'manifest_content','UTF8'))::text,'UTF8')||decode('00','hex')||
             convert_to(q->>'manifest_content','UTF8'),'sha1'),'hex'))
        then reason:='PHASE4_MANIFEST_BLOB_MISMATCH';
        else
          m:=(q->>'manifest_content')::jsonb;
          select evidence_payload into pack160 from public.lf_operation_execution_steps
            where execution_id=p_execution_id and step_id='operational_evidence_pack_check' and status='STEP_CLEAN_PASS';
          if jsonb_typeof(m) is distinct from 'object' or jsonb_typeof(m->'required_files') is distinct from 'array'
             or jsonb_array_length(m->'required_files')=0 or
             (select count(distinct f#>>'{}') from jsonb_array_elements(m->'required_files') f)<>jsonb_array_length(m->'required_files')
             or exists(select 1 from jsonb_array_elements(m->'required_files') f where jsonb_typeof(f)<>'string'
                  or not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f#>>'{}'))
             or m->>'operation' is distinct from 'CREACION_PERFIL_LF' or m->>'document_status' is distinct from 'CANDIDATO'
             or m->>'operational_status' is distinct from 'READ_ONLY' or m->>'runtime' is distinct from 'NO_HABILITADO'
             or m->>'automatic_impact' is distinct from 'BLOQUEADO' or nullif(btrim(m->>'profile_pack_id'),'') is null
             or q->>'profile_pack_id' is distinct from m->>'profile_pack_id'
             or not (m->'required_files' @> '["SKILL.md","README.md","contracts/main_contract.md","schemas/output.schema.json","judges/score_rubric.md","judges/mini_judge.md","evals/eval_matrix.json","handoffs/to_quality_pack.handoff.json","examples/good_output.json","examples/bad_output.json","manifest.json"]'::jsonb)
             or jsonb_typeof(pack160->'required_files') is distinct from 'array'
             or jsonb_typeof(pack160->'selected_optional_files') is distinct from 'array'
             or exists(select 1 from jsonb_array_elements(pack160->'required_files') f
                 where not (m->'required_files' ? coalesce(f->>'path',f#>>'{}'))
                    or not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
             or exists(select 1 from jsonb_array_elements(pack160->'selected_optional_files') f
                 where not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
          then reason:='PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH';
          elsif p_step_id='completeness' then
            if q->'required_files' is distinct from to_jsonb(jsonb_array_length(m->'required_files'))
               or q->'present_files' is distinct from to_jsonb(jsonb_array_length(inv))
               or jsonb_typeof(q->'schema_content') is distinct from 'string'
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='schemas/output.schema.json'
                 and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(q->>'schema_content','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(q->>'schema_content','UTF8'),'sha1'),'hex'))
            then reason:='PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH';
            else
              s:=(q->>'schema_content')::jsonb;
              if s->>'type' is distinct from 'object' or s->'additionalProperties' is distinct from 'false'::jsonb
                 or jsonb_typeof(s->'required') is distinct from 'array' or jsonb_array_length(s->'required')=0
                 or jsonb_typeof(s->'properties') is distinct from 'object'
                 or q->'required_output_fields' is distinct from s->'required'
                 or exists(select 1 from jsonb_array_elements(s->'required') f
                      where jsonb_typeof(f)<>'string' or not (s->'properties' ? (f#>>'{}')))
              then reason:='PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH';
              else assertion:='PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND'; end if;
            end if;
          elsif q->'file_count' is distinct from to_jsonb(jsonb_array_length(inv))
             or q->>'sha256' is distinct from encode(extensions.digest(convert_to(q->>'manifest_content','UTF8'),'sha256'),'hex')
             or q->>'runtime' is distinct from m->>'runtime' or q->>'automatic_impact' is distinct from m->>'automatic_impact'
          then reason:='PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH';
          else assertion:='PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND'; end if;
        end if;
      elsif p_step_id in ('compatibility','rubric','rule_trace') then
        -- The remote checkpoint is an actual readback of same-context native
        -- findings, not a semantic attestation. Require all tasks for this
        -- gate, not a hand-selected subset or a generic PASS.
        if coalesce(q->>'native_plan_sha256','') !~ '^[0-9a-f]{64}$'
           or v_execution.checkpoint_payload->>'schema_version' is distinct from 'LF_CREATOR_PHASE4_DIAGNOSTIC_CHECKPOINT_V1'
           or v_execution.checkpoint_payload->>'execution_id' is distinct from p_execution_id
           or v_execution.checkpoint_payload->>'candidate_tree' is distinct from src->>'candidate_tree'
           or v_execution.checkpoint_payload->>'commit_sha' is distinct from src->>'commit_sha'
           or jsonb_typeof(q->'native_task_ids') is distinct from 'array' or jsonb_array_length(q->'native_task_ids')=0
           or jsonb_typeof(v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256']) is distinct from 'array'
        then reason:='PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE';
        else
          plan_rows:=v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256'];
          select coalesce(jsonb_agg(r order by r->>'task_id'),'[]'::jsonb) into tasks
            from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(b->'rows') r
            where starts_with(r->>'task_id',p_step_id||'.');
          if jsonb_array_length(tasks)=0 or jsonb_array_length(tasks)<>jsonb_array_length(q->'native_task_ids')
             or (select count(distinct r->>'task_id') from jsonb_array_elements(tasks) r)<>jsonb_array_length(tasks)
             or exists(select 1 from jsonb_array_elements(tasks) r where not exists(
               select 1 from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(
                 case when jsonb_typeof(b->'tasks')='array' then b->'tasks' else '[]'::jsonb end) t
               where t->>'task_id'=r->>'task_id' and t->>'gate'=p_step_id
                 and t->>'observation_sha256'=r->>'observation_sha256'
                 and length(btrim(coalesce(t->>'criterion','')))>=20
                 and jsonb_typeof(t->'source_refs')='array'
                 and jsonb_array_length(case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end)>=2
                 and not exists(select 1 from jsonb_array_elements(
                   case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end) f
                   where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha'))))
             or (select count(distinct r#>>'{}') from jsonb_array_elements(q->'native_task_ids') r)<>jsonb_array_length(q->'native_task_ids')
             or exists(select 1 from jsonb_array_elements(tasks) r where
                not (q->'native_task_ids' ? (r->>'task_id')) or r->>'decision' is distinct from 'SUPPORTED'
                or coalesce(r->>'observation_sha256','') !~ '^[0-9a-f]{64}$' or length(btrim(coalesce(r->>'finding','')))<20)
          then reason:='PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED';
          elsif p_step_id='compatibility' then
            select evidence_payload into prior from public.lf_operation_execution_steps
               where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
            if q->>'repository' is distinct from prior->>'repo' or q->>'target_path' is distinct from prior->>'package_root'
               or q->>'template_code' is distinct from prior->>'template_code'
               or q->>'runtime' is distinct from 'NO_HABILITADO' or q->>'automatic_impact' is distinct from 'BLOQUEADO'
               or not (q->'native_task_ids' @> '["compatibility.authority","compatibility.contract","compatibility.consumer"]'::jsonb)
            then reason:='PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND'; end if;
          elsif p_step_id='rubric' then
            select evidence_payload #> '{judges_have_fail_if_thresholds_and_overrides,quality_threshold}' into threshold
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='judge_depth_validation' and status='STEP_CLEAN_PASS';
            if jsonb_typeof(threshold) is distinct from 'object' or q->'quality_threshold' is distinct from threshold
               or q->'critical_findings' is distinct from '[]'::jsonb
               or jsonb_typeof(q->'criterion_results') is distinct from 'array' or jsonb_array_length(q->'criterion_results')=0
               or jsonb_array_length(q->'criterion_results')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'criterion_results') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'criterion_results') r where
                    not (q->'native_task_ids' ? (r->>'task_id')) or r->>'verdict' is distinct from 'SUPPORTED')
            then reason:='PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH';
            elsif threshold->>'kind'='NUMERIC' then
              if exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where jsonb_typeof(r->'score') is distinct from 'number' or jsonb_typeof(r->'scale_max') is distinct from 'number')
              then reason:='PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED';
              elsif exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where (r->>'score')::numeric<0 or (r->>'scale_max')::numeric<=0 or (r->>'score')::numeric>(r->>'scale_max')::numeric)
              then reason:='PHASE4_RUBRIC_SCORE_RANGE_INVALID';
              else
                select sum((r->>'score')::numeric),sum((r->>'scale_max')::numeric) into score,max_score
                  from jsonb_array_elements(q->'criterion_results') r;
                if max_score is distinct from (threshold->>'scale_max')::numeric
                   or score<(threshold->>'pass_min')::numeric or q->'total' is distinct from to_jsonb(score)
                then reason:='PHASE4_RUBRIC_THRESHOLD_NOT_MET';
                else assertion:='PHASE4_RUBRIC_THRESHOLD_AND_SCORES_RECOMPUTED'; end if;
              end if;
            elsif threshold->>'kind'='VERDICT_SET' and jsonb_typeof(threshold->'accepted_verdicts')='array'
               and (threshold->'accepted_verdicts' ? (q->>'verdict')) then
              assertion:='PHASE4_RUBRIC_ACCEPTED_VERDICT_AND_FINDINGS_BOUND';
            else reason:='PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED'; end if;
          else
            select evidence_payload->'research_to_rules_matrix_present' into prior
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='research_to_rules_matrix' and status='STEP_CLEAN_PASS';
            if q->>'research_source_blob' is distinct from prior->>'source_blob'
               or nullif(btrim(prior->>'source_text'),'') is null
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'blob_sha'=prior->>'source_blob'
                  and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(prior->>'source_text','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(prior->>'source_text','UTF8'),'sha1'),'hex'))
               or jsonb_typeof(q->'rules') is distinct from 'array' or jsonb_array_length(q->'rules')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'rules') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'rules') r where
                  not (q->'native_task_ids' ? (r->>'task_id')) or length(btrim(coalesce(r->>'source_excerpt','')))<12
                  or strpos(prior->>'source_text',r->>'source_excerpt')=0
                  or jsonb_typeof(r->'file_refs') is distinct from 'array'
                  or jsonb_array_length(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end)=0
                  or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end) f
                    where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha')))
            then reason:='PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND'; end if;
          end if;
        end if;
      elsif p_step_id='sandbox' then
        -- Reuse actual exact-revision case results from step 200, not a
        -- planned test, a structural validator PASS, or another run.
        select evidence_payload->'evals_are_executable_with_expected_result' into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='evals_depth_validation' and status='STEP_CLEAN_PASS';
        if prior->>'candidate_revision' is distinct from src->>'candidate_tree'
           or q->>'execution_mode' is distinct from 'REUSE_STEP200_OBSERVED_CASES'
           or q->>'evidence_ceiling' is distinct from 'NATIVE_SAME_CONTEXT_NOT_INDEPENDENT'
           or jsonb_typeof(prior->'case_results') is distinct from 'array' or jsonb_array_length(prior->'case_results')=0
           or jsonb_typeof(q->'case_refs') is distinct from 'array'
           or jsonb_array_length(q->'case_refs')<>jsonb_array_length(prior->'case_results')
           or (select count(distinct r->>'id') from jsonb_array_elements(q->'case_refs') r)<>jsonb_array_length(q->'case_refs')
           or exists(select 1 from jsonb_array_elements(prior->'case_results') p
               where not exists(select 1 from jsonb_array_elements(q->'case_refs') r
                 where r->>'id'=p->>'id' and r->>'run_ref'=p->>'run_ref' and r->>'raw_sha256'=p->>'raw_sha256'
                   and coalesce(r->>'run_ref','')<>'' and coalesce(r->>'raw_sha256','') ~ '^[0-9a-f]{64}$'
                   and p->>'observed_status'=p->>'expected_status'
                   and p->>'raw_sha256'=encode(extensions.digest(convert_to((p->'raw_output')::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND';
        else assertion:='PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED'; end if;
      elsif p_step_id='partial_scope_guard' then
        -- No caller flag can override the actual governed target and ledger.
        select evidence_payload into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
        if q->>'scope' is distinct from 'PROFILE_PACK_ONLY'
           or q->>'target_path' is distinct from v_execution.target_path
           or prior->>'package_root' is distinct from v_execution.target_path
           or v_execution.target_path !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
           or v_execution.manifest->'runtime_enabled' is distinct from 'false'::jsonb
           or v_execution.manifest->'production_authorized' is distinct from 'false'::jsonb
           or v_execution.manifest->'promotion_authorized' is distinct from 'false'::jsonb
           or exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
                        and e.step_id in ('github_write','github_readback') and e.status='STEP_CLEAN_PASS')
           or exists(select 1 from jsonb_array_elements(inv) f where f->>'path' ~ '(^|/)([.][.]?|[.]git)(/|$)' or f->>'path' ~ '^/')
        then reason:='PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH';
        else assertion:='PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND'; end if;
      else
        -- Optional log/report steps, when executed, must point to actual
        -- ledger rows and exact payload digests, never an invented summary.
        needed:=case when p_step_id='evidence_log' then array['github_write','github_readback']
             else array['github_readback','contract_judge','close'] end;
        refs:=q->'receipt_refs';
        if q->>'claim_ceiling' is distinct from 'CANDIDATE_SOURCE_ONLY_NO_OFFICIALIZATION'
           or jsonb_typeof(refs) is distinct from 'array' or jsonb_array_length(refs)<>cardinality(needed)
           or (select count(distinct r->>'step_id') from jsonb_array_elements(refs) r)<>cardinality(needed)
           or exists(select 1 from unnest(needed) k where not exists(
             select 1 from public.lf_operation_execution_steps e join lateral jsonb_array_elements(refs) r
               on r->>'step_id'=e.step_id
             where e.execution_id=p_execution_id and e.step_id=k and e.status='STEP_CLEAN_PASS'
               and r->>'evidence_ref'=e.evidence_ref
               and r->>'payload_sha256'=encode(extensions.digest(convert_to(e.evidence_payload::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND';
        else assertion:=case when p_step_id='evidence_log' then 'PHASE4_EVIDENCE_LOG_LEDGER_BOUND'
                       else 'PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND' end; end if;
      end if;
      if reason is not null or assertion is null then
        return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
           'repair_reason',coalesce(reason,'PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED'),'retry_allowed',true,
           'durable',false);
      end if;
      -- The rubric has two legal branches; the same catalogue assertion is
      -- derived only after one of the concrete branch checks has passed.
      if p_step_id='rubric' then assertion:='PHASE4_RUBRIC_ACCEPTANCE_BOUND'; end if;
      -- Legacy registry generic flags are now derived only after the specific
      -- server checks. Preserve the exact specialist assertion in the ledger.
      v_native_assertions:=jsonb_build_array('pass_condition_met','step_contract_present',
             'generic_payload_rejected','required_evidence_keys_present',assertion);
    exception when data_exception then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
          'repair_reason','PHASE4_EVIDENCE_SHAPE_INVALID','retry_allowed',true,'durable',false);
    end;
  end if;
  -- Delegate order, canonical judge result and persistence to the existing core.$patch$;
 -- The existing close sets CONTROLLED_READ_ONLY_PASS before optional report.
 -- Permit only this report through the same recorder/core, never reopen or
 -- alter the lifecycle of any other operation.
 original:=replace(original,marker,patch);
 marker:=$state$  if v_execution.status <> 'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;$state$;
 IF (length(original)-length(replace(original,marker,'')))/length(marker)<>1
 THEN RAISE EXCEPTION 'PROFILE_REPORT_STATUS_ANCHOR_NOT_UNIQUE'; END IF;
 patch:=$state$  if v_execution.status <> 'IN_PROGRESS' and not (
    p_step_id='report_output' and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;$state$;
 core_original:=pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure);
 IF encode(extensions.digest(convert_to(core_original,'UTF8'),'sha256'),'hex') IS DISTINCT FROM
 'c20723d984d66fdcf08bdd658cd3678115a4a1f864e9f7bcb3c1ed22d55a60ad'
 THEN RAISE EXCEPTION 'PROFILE_REPORT_CORE_PREIMAGE_DRIFT'; END IF;
 core_marker:=$core$  if v_execution.status<>'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;$core$;
 IF (length(core_original)-length(replace(core_original,core_marker,'')))/length(core_marker)<>1
 THEN RAISE EXCEPTION 'PROFILE_REPORT_CORE_ANCHOR_NOT_UNIQUE'; END IF;
 core_patch:=$core$  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;$core$;
 EXECUTE replace(original,marker,patch);
 EXECUTE replace(core_original,core_marker,core_patch);
END $guard$;


-- Atomic catalogue reconciliation, using the existing qualification runner.
-- No invented suite result, no manual qualification receipt, no disabled
-- provenance guard and no change to other operation definitions.
DO $catalog$
DECLARE
 op constant text:='CREACION_PERFIL_LF';
 old_rev constant text:='a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300';
 old_fp constant text:='ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9';
 specs constant jsonb:=$specs$[{"step_id":"completeness","assertion":"PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND","fields":["candidate_tree","commit_sha","manifest_content","schema_content","required_files","present_files","required_output_fields","profile_pack_id"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_MANIFEST_BLOB_MISMATCH","PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH","PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH","PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Match exact manifest and schema Git blobs to step 150; reconcile all required and selected optional artifacts from step 160; derive counts and schema fields, not caller flags."},{"step_id":"compatibility","assertion":"PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","repository","target_path","template_code","runtime","automatic_impact"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Reconcile destination step 70 and exact remote native findings for authority, contract and consumer. No missing or unresolved material tasks. No independent semantic claim."},{"step_id":"rubric","assertion":"PHASE4_RUBRIC_ACCEPTANCE_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","quality_threshold","critical_findings","criterion_results"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH","PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED","PHASE4_RUBRIC_SCORE_RANGE_INVALID","PHASE4_RUBRIC_THRESHOLD_NOT_MET","PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Use exact step 210 threshold, per-criterion source-bound findings, recompute numeric total and maximum or check allowed categorical verdict; no critical findings."},{"step_id":"sandbox","assertion":"PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED","fields":["candidate_tree","commit_sha","execution_mode","evidence_ceiling","case_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND"],"mode":"DETERMINISTIC_RECEIPT_REUSE","guidance":"Reconcile all observed cases from step 200 on the same frozen revision, matching case ID, run reference, expected/observed status and RAW SHA256. No plan-only or independent sandbox claim."},{"step_id":"manifest","assertion":"PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND","fields":["candidate_tree","commit_sha","manifest_content","profile_pack_id","file_count","sha256","runtime","automatic_impact"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_MANIFEST_BLOB_MISMATCH","PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH","PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Hash exact manifest bytes, reconcile step 150/160 inventory, candidate identity and read-only/no automatic impact states."},{"step_id":"rule_trace","assertion":"PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","research_source_blob","rules"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Bind each declared material rule to actual step 130 source excerpt and exact candidate file blobs plus remote native findings. No independent semantic or exhaustive coverage claim."},{"step_id":"partial_scope_guard","assertion":"PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND","fields":["candidate_tree","commit_sha","scope","target_path"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Check exact target path, destination ledger, prewrite state, no runtime/production/promotion authority and no write/readback PASS. No effect authorization."},{"step_id":"evidence_log","assertion":"PHASE4_EVIDENCE_LOG_LEDGER_BOUND","fields":["candidate_tree","commit_sha","claim_ceiling","receipt_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND"],"mode":"DETERMINISTIC_OPTIONAL","guidance":"When applicable, verify actual github_write and github_readback ledger evidence_ref and canonical JSONB SHA256. Does not create lf_eventos or authorize effects."},{"step_id":"report_output","assertion":"PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND","fields":["candidate_tree","commit_sha","claim_ceiling","receipt_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND"],"mode":"DETERMINISTIC_OPTIONAL","guidance":"When applicable, verify github_readback, contract_judge and close receipts with canonical JSONB SHA256. Preserve CONTROLLED_READ_ONLY_PASS; no officialization or re-opening."}]$specs$::jsonb;
 snapshot_specs constant jsonb:=$snapshot_specs$[{"execution_order":150,"step_id":"canonical_design","mode":"SEAL_FROZEN_SOURCE","required_path_groups":[],"guidance":"Sell exact candidate commit, tree, inventory and source bytes once.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":160,"step_id":"operational_evidence_pack_check","mode":"FROZEN_INVENTORY_AND_CORE","required_path_groups":[],"guidance":"Use step150 inventory; attach exact manifest/schema from local snapshot for later deterministic consumers.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":170,"step_id":"step_depth_validation","mode":"LEDGER_ONLY","required_path_groups":[],"guidance":"Review prior ledger receipts; do not extract candidate files.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":180,"step_id":"pack_internal_depth_validation","mode":"SNAPSHOT_NATIVE_ALL","required_path_groups":[],"guidance":"Read bounded selections from snapshot; existing matrix must cover every exact path/blob.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":190,"step_id":"examples_depth_validation","mode":"SNAPSHOT_NATIVE_SELECT","required_path_groups":[["examples/"],["evals/"],["schemas/"]],"guidance":"Read positive/negative examples, related cases and schema only; select related fixtures/contracts/validators as needed.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":200,"step_id":"evals_depth_validation","mode":"SNAPSHOT_NATIVE_SELECT","required_path_groups":[["evals/"],["fixtures/","examples/"],["schemas/"]],"guidance":"Use cases, inputs and output schema from the snapshot; actual execution receipts remain mandatory.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":210,"step_id":"judge_depth_validation","mode":"SNAPSHOT_NATIVE_SELECT","required_path_groups":[["judges/"],["contracts/","SKILL.md"]],"guidance":"Use exact judge and controlling contract from the snapshot.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":220,"step_id":"schema_depth_validation","mode":"SNAPSHOT_NATIVE_SELECT","required_path_groups":[["schemas/"],["contracts/","SKILL.md"]],"guidance":"Use schema and its material contract.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":230,"step_id":"output_modes_validation","mode":"SNAPSHOT_NATIVE_SELECT","required_path_groups":[["schemas/"],["contracts/","SKILL.md"]],"guidance":"Use mode definitions, schemas and templates; no full pack reread.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":240,"step_id":"blocking_overrides_validation","mode":"SNAPSHOT_NATIVE_SELECT","required_path_groups":[["judges/"],["contracts/","SKILL.md"]],"guidance":"Use acceptance, failures and controlling guardrails.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":250,"step_id":"completeness","mode":"SNAPSHOT_CORE_REUSE","required_path_groups":[],"guidance":"Use step160 exact core bytes and frozen inventory; historical receipts without core may recover exact Git source once.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":260,"step_id":"compatibility","mode":"SNAPSHOT_NATIVE_CHECKPOINT","required_path_groups":[],"guidance":"Use snapshot anchors in exact native checkpoint and current destination authority.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":270,"step_id":"rubric","mode":"SNAPSHOT_NATIVE_CHECKPOINT","required_path_groups":[],"guidance":"Use snapshot anchors and step210 acceptance threshold.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":280,"step_id":"sandbox","mode":"LEDGER_STEP200","required_path_groups":[],"guidance":"Use actual observed case receipts from step200; no source extraction or independent execution claim.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":290,"step_id":"manifest","mode":"LEDGER_STEP250","required_path_groups":[],"guidance":"Reuse exact manifest bytes from clean step250 receipt; no Git reread.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":300,"step_id":"rule_trace","mode":"SNAPSHOT_NATIVE_CHECKPOINT","required_path_groups":[],"guidance":"Use snapshot anchors, step130 sources and exact native checkpoint.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":310,"step_id":"partial_scope_guard","mode":"LEDGER_SCOPE_ONLY","required_path_groups":[],"guidance":"Use target, frozen source identity, effect ledger and current scope; no pack reread.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":315,"step_id":"pre_destination_resolution_gate","mode":"LIVE_DESTINATION_AND_FROZEN_INVENTORY","required_path_groups":[],"guidance":"Use frozen file set; re-resolve live destination authority.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":320,"step_id":"pre_write_execution_binding_gate","mode":"LIVE_AUTHORITY_AND_FROZEN_WRITE_PLAN","required_path_groups":[],"guidance":"Verify exact frozen source and current write authorization; do not recreate the pack.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":330,"step_id":"github_write","mode":"AUTHORIZED_WRITE_FROM_SNAPSHOT","required_path_groups":[],"guidance":"Existing authorized writer writes exact frozen paths and blob bytes only.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"},{"execution_order":340,"step_id":"github_readback","mode":"INDEPENDENT_POSTWRITE_READBACK","required_path_groups":[],"guidance":"Read actual published commit independently and compare exact frozen inventory.","revision_change_action":"NEW_IMMUTABLE_SNAPSHOT_GOVERNED_REBIND_NO_APPROVAL_TRANSFER"}]$snapshot_specs$::jsonb;
 tr public.lf_operation_execution%rowtype; p jsonb; c public.lf_operation_step_contracts%rowtype;
 b public.lf_operation_step_judge_bindings%rowtype; j public.lf_operation_judges%rowtype;
 n int; rev text; fp text; eid text; result jsonb; qid uuid; sid uuid;
 foreign_before jsonb; foreign_after jsonb;
 generic_pass constant jsonb:='{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true}';
 generic_fail constant jsonb:='{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true}';
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_profile_creation_phase4_judges_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id') FOR UPDATE;
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 OR coalesce(tr.manifest->>'head_sha','') !~ '^[0-9a-f]{40}$'
 OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM old_rev
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM old_fp
 OR public.lf_qualification_current_v1('OPERATION',op,old_rev) IS NOT TRUE
 OR jsonb_array_length(specs)<>9 OR jsonb_array_length(snapshot_specs)<>21
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_PREIMAGE_OR_AUTHORITY_DRIFT'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),
    'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256))
    ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_before
 FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 FOR p IN SELECT value FROM jsonb_array_elements(specs) LOOP
   SELECT * INTO STRICT c FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=op AND sc.step_id=p->>'step_id' AND sc.status='ACTIVE' FOR UPDATE;
   SELECT * INTO STRICT b FROM public.lf_operation_step_judge_bindings sb WHERE sb.operation_code=op AND sb.step_id=c.step_id AND sb.status='ACTIVE_ENFORCEMENT' FOR UPDATE;
   SELECT * INTO STRICT j FROM public.lf_operation_judges sj WHERE sj.operation_code=op AND sj.judge_code=b.judge_code AND sj.status='ACTIVE_ENFORCEMENT' FOR UPDATE;
   IF b.required_evidence_keys IS DISTINCT FROM c.required_evidence_keys
      OR j.pass_if IS DISTINCT FROM generic_pass OR j.fail_if IS DISTINCT FROM generic_fail
      OR j.judge_sha IS DISTINCT FROM c.contract_code
      OR c.pass_condition ? 'phase4_specialist_v1'
      OR strpos(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),p->>'assertion')=0
   THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_ROW_DRIFT:%',c.step_id; END IF;
   UPDATE public.lf_operation_step_contracts sc SET
      pass_condition=c.pass_condition||jsonb_build_object('phase4_specialist_v1',p-'failure_codes'),
      block_condition=c.block_condition||jsonb_build_object('phase4_specialist_failure_codes',p->'failure_codes'),
      updated_at=clock_timestamp()
   WHERE sc.operation_code=op AND sc.step_id=c.step_id AND sc.status='ACTIVE';
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CONTRACT_COUNT:%',c.step_id; END IF;
   UPDATE public.lf_operation_judges sj SET
      pass_if=generic_pass||jsonb_build_object(p->>'assertion',true),
      fail_if=generic_fail||coalesce((select jsonb_object_agg(x,true) from jsonb_array_elements_text(p->'failure_codes') x),'{}'::jsonb),
      judge_sha=encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex'),
      updated_at=clock_timestamp()
   WHERE sj.operation_code=op AND sj.judge_code=b.judge_code AND sj.status='ACTIVE_ENFORCEMENT';
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGE_COUNT:%',c.step_id; END IF;
 END LOOP;
 -- The source policy is operational: the recorder above reads it before
 -- each gate and binds a compact source receipt. Preserve existing criteria.
 FOR p IN SELECT value FROM jsonb_array_elements(snapshot_specs) LOOP
   UPDATE public.lf_operation_step_contracts sc SET
      pass_condition=sc.pass_condition||jsonb_build_object('source_snapshot_v1',p),
      block_condition=sc.block_condition||jsonb_build_object('snapshot_source_stale','CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID'),
      updated_at=clock_timestamp()
   WHERE sc.operation_code=op AND sc.step_id=p->>'step_id' AND sc.execution_order=(p->>'execution_order')::int
     AND sc.status='ACTIVE' AND NOT(sc.pass_condition ? 'source_snapshot_v1');
   GET DIAGNOSTICS n=ROW_COUNT;
   IF n<>1 THEN RAISE EXCEPTION 'PROFILE_SNAPSHOT_STEP_CONTRACT_COUNT:%',p->>'step_id'; END IF;
 END LOOP;
 rev:=public.lf_operation_revision_sha256_v1(op);
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op);
 IF rev IS DISTINCT FROM 'ed6f4e2138705a2af36912adeab675c4038953b819eb3831588cafe3fbe36d19' OR fp IS DISTINCT FROM old_fp OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT FALSE
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_NEW_REVISION_NOT_EXACT'; END IF;
 eid:='EXEC-PROFILE-PHASE4-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(eid,op,'PROFILE_CREATE',
   encode(extensions.digest(convert_to(eid||rev||fp||tr.execution_id,'UTF8'),'sha256'),'hex'),
   eid,eid,tr.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM eid OR result->>'revision_sha256' IS DISTINCT FROM rev
 OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
 OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_REQUALIFICATION_FAILED:%',result; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q
 WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op
 AND q.revision_sha256=rev AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s
    WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code='TS-PROFILE-OP-CREATE-V1'
    AND s.status='PASSED' AND s.tests_total=13 AND s.tests_passed=13 AND s.tests_failed=0
    AND s.tests_blocked=0 AND s.tests_review_required=0
    AND s.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1'))
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>13
 OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_REQUALIFICATION_READBACK_FAILED'; END IF;
 -- Same-operation actor, not the DB Train actor, owns the catalogue provenance.
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=eid AND e.operation_code=op
 AND e.target_type='OPERATION' AND e.target_code=op AND e.status='COMPLETED'
 AND e.manifest->>'operation_requalification_bootstrap_only'='true'
 AND e.manifest->>'qualification_target_revision_sha256'=rev
 AND e.manifest->>'exact_source_head'=tr.manifest->>'head_sha')
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_PROVENANCE_ACTOR_INVALID'; END IF;
 UPDATE public.lf_operation_step_contracts sc SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sc.operation_code=op AND sc.status='ACTIVE'
 AND (EXISTS(SELECT 1 FROM jsonb_array_elements(specs) x WHERE x->>'step_id'=sc.step_id AND sc.pass_condition->'phase4_specialist_v1'=x-'failure_codes')
   OR EXISTS(SELECT 1 FROM jsonb_array_elements(snapshot_specs) x WHERE x->>'step_id'=sc.step_id AND sc.pass_condition->'source_snapshot_v1'=x));
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>23 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CONTRACT_PROVENANCE_COUNT:%',n; END IF;
 UPDATE public.lf_operation_step_judge_bindings sb SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sb.operation_code=op AND sb.status='ACTIVE_ENFORCEMENT'
 AND EXISTS(SELECT 1 FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=sb.operation_code
 AND sc.step_id=sb.step_id AND sc.required_evidence_keys=sb.required_evidence_keys AND sc.updated_by_execution_id=eid);
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>23 THEN RAISE EXCEPTION 'PROFILE_PHASE4_BINDING_PROVENANCE_COUNT:%',n; END IF;
 UPDATE public.lf_operation_judges sj SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sj.operation_code=op AND sj.status='ACTIVE_ENFORCEMENT'
 AND EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings sb WHERE sb.operation_code=sj.operation_code
 AND sb.judge_code=sj.judge_code AND sb.updated_by_execution_id=eid
 AND EXISTS(SELECT 1 FROM jsonb_array_elements(specs) x WHERE x->>'step_id'=sb.step_id));
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>9 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGE_PROVENANCE_COUNT:%',n; END IF;
 IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(snapshot_specs) x WHERE NOT EXISTS(
   SELECT 1 FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=op AND sc.step_id=x->>'step_id'
   AND sc.status='ACTIVE' AND sc.updated_by_execution_id=eid AND sc.pass_condition->'source_snapshot_v1'=x))
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(specs) x WHERE NOT EXISTS(
 SELECT 1 FROM public.lf_operation_step_contracts sc JOIN public.lf_operation_step_judge_bindings sb
 ON sb.operation_code=sc.operation_code AND sb.step_id=sc.step_id
 JOIN public.lf_operation_judges sj ON sj.operation_code=sb.operation_code AND sj.judge_code=sb.judge_code
 WHERE sc.operation_code=op AND sc.step_id=x->>'step_id' AND sc.status='ACTIVE'
 AND sb.status='ACTIVE_ENFORCEMENT' AND sj.status='ACTIVE_ENFORCEMENT'
 AND sc.updated_by_execution_id=eid AND sb.updated_by_execution_id=eid AND sj.updated_by_execution_id=eid
 AND sc.required_evidence_keys=sb.required_evidence_keys
 AND sc.pass_condition->'phase4_specialist_v1'=x-'failure_codes'
 AND sj.pass_if->(x->>'assertion')='true'::jsonb
 AND sj.judge_sha=encode(extensions.digest(convert_to(x::text,'UTF8'),'sha256'),'hex')))
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),
    'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256))
    ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_after
 FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 IF foreign_after IS DISTINCT FROM foreign_before THEN RAISE EXCEPTION 'PROFILE_PHASE4_FOREIGN_QUALIFICATION_DRIFT'; END IF;
 PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
 RAISE NOTICE 'PROFILE_PHASE4_CATALOG_REQUALIFIED revision=% qualification=% suite=% structural_only=true',rev,qid,sid;
 -- Publication coordinator must renew each historical direct continuity
 -- grant against this new revision. Never silently amend old grant receipts.
END $catalog$;

        or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}
  -- native findings explicitly not independent. Do not promote caller flags.
  if p_step_id in ('completeness','compatibility','rubric','sandbox','manifest','rule_trace',
                   'partial_scope_guard','evidence_log','report_output') then
    declare
      d jsonb; src jsonb; q jsonb; inv jsonb; pack160 jsonb; m jsonb; s jsonb;
      prior jsonb; threshold jsonb; tasks jsonb; plan_rows jsonb; refs jsonb;
      needed text[]; reason text; assertion text; score numeric; max_score numeric;
      gate_key text;
    begin
      gate_key:=case p_step_id
        when 'completeness' then 'output_completeness'
        when 'compatibility' then 'compatibility_checked'
        when 'rubric' then 'rubric_result'
        when 'sandbox' then 'sandbox_result'
        when 'manifest' then 'manifest_present'
        when 'rule_trace' then 'trace_present'
        when 'partial_scope_guard' then 'no_partial_scope_bypass_or_blocked_scope_bypass_attempt'
        when 'evidence_log' then 'lf_eventos_if_available_and_no_scope_bypass'
        when 'report_output' then 'act0046_report_or_execution_summary_with_scope_bypass_status' end;
      q:=p_evidence_payload->gate_key;
      select evidence_payload->'design_complete' into d from public.lf_operation_execution_steps
        where execution_id=p_execution_id and step_id='canonical_design' and status='STEP_CLEAN_PASS';
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(src) is distinct from 'object'
         or jsonb_typeof(inv) is distinct from 'array' or jsonb_array_length(inv)=0
         or src->>'repository' is distinct from v_execution.target_repo
         or src->>'target_path' is distinct from v_execution.target_path
         or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
         or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}$'
         or q->>'candidate_tree' is distinct from src->>'candidate_tree'
         or q->>'commit_sha' is distinct from src->>'commit_sha'
         or d->>'candidate_tree' is distinct from src->>'candidate_tree'
         or (select count(distinct f->>'path') from jsonb_array_elements(inv) f)<>jsonb_array_length(inv)
         or exists(select 1 from jsonb_array_elements(inv) f where coalesce(f->>'path','')=''
                   or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$')
      then reason:='PHASE4_CANDIDATE_BINDING_INVALID';
      elsif p_step_id in ('completeness','manifest') then
        -- Exact manifest bytes, canonical required/selected file inventory and
        -- actual output schema. A declared count or true flag cannot pass.
        if jsonb_typeof(q->'manifest_content') is distinct from 'string'
           or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='manifest.json'
            and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
             octet_length(convert_to(q->>'manifest_content','UTF8'))::text,'UTF8')||decode('00','hex')||
             convert_to(q->>'manifest_content','UTF8'),'sha1'),'hex'))
        then reason:='PHASE4_MANIFEST_BLOB_MISMATCH';
        else
          m:=(q->>'manifest_content')::jsonb;
          select evidence_payload into pack160 from public.lf_operation_execution_steps
            where execution_id=p_execution_id and step_id='operational_evidence_pack_check' and status='STEP_CLEAN_PASS';
          if jsonb_typeof(m) is distinct from 'object' or jsonb_typeof(m->'required_files') is distinct from 'array'
             or jsonb_array_length(m->'required_files')=0 or
             (select count(distinct f#>>'{}') from jsonb_array_elements(m->'required_files') f)<>jsonb_array_length(m->'required_files')
             or exists(select 1 from jsonb_array_elements(m->'required_files') f where jsonb_typeof(f)<>'string'
                  or not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f#>>'{}'))
             or m->>'operation' is distinct from 'CREACION_PERFIL_LF' or m->>'document_status' is distinct from 'CANDIDATO'
             or m->>'operational_status' is distinct from 'READ_ONLY' or m->>'runtime' is distinct from 'NO_HABILITADO'
             or m->>'automatic_impact' is distinct from 'BLOQUEADO' or nullif(btrim(m->>'profile_pack_id'),'') is null
             or q->>'profile_pack_id' is distinct from m->>'profile_pack_id'
             or not (m->'required_files' @> '["SKILL.md","README.md","contracts/main_contract.md","schemas/output.schema.json","judges/score_rubric.md","judges/mini_judge.md","evals/eval_matrix.json","handoffs/to_quality_pack.handoff.json","examples/good_output.json","examples/bad_output.json","manifest.json"]'::jsonb)
             or jsonb_typeof(pack160->'required_files') is distinct from 'array'
             or jsonb_typeof(pack160->'selected_optional_files') is distinct from 'array'
             or exists(select 1 from jsonb_array_elements(pack160->'required_files') f
                 where not (m->'required_files' ? coalesce(f->>'path',f#>>'{}'))
                    or not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
             or exists(select 1 from jsonb_array_elements(pack160->'selected_optional_files') f
                 where not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
          then reason:='PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH';
          elsif p_step_id='completeness' then
            if q->'required_files' is distinct from to_jsonb(jsonb_array_length(m->'required_files'))
               or q->'present_files' is distinct from to_jsonb(jsonb_array_length(inv))
               or jsonb_typeof(q->'schema_content') is distinct from 'string'
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='schemas/output.schema.json'
                 and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(q->>'schema_content','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(q->>'schema_content','UTF8'),'sha1'),'hex'))
            then reason:='PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH';
            else
              s:=(q->>'schema_content')::jsonb;
              if s->>'type' is distinct from 'object' or s->'additionalProperties' is distinct from 'false'::jsonb
                 or jsonb_typeof(s->'required') is distinct from 'array' or jsonb_array_length(s->'required')=0
                 or jsonb_typeof(s->'properties') is distinct from 'object'
                 or q->'required_output_fields' is distinct from s->'required'
                 or exists(select 1 from jsonb_array_elements(s->'required') f
                      where jsonb_typeof(f)<>'string' or not (s->'properties' ? (f#>>'{}')))
              then reason:='PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH';
              else assertion:='PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND'; end if;
            end if;
          elsif q->'file_count' is distinct from to_jsonb(jsonb_array_length(inv))
             or q->>'sha256' is distinct from encode(extensions.digest(convert_to(q->>'manifest_content','UTF8'),'sha256'),'hex')
             or q->>'runtime' is distinct from m->>'runtime' or q->>'automatic_impact' is distinct from m->>'automatic_impact'
          then reason:='PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH';
          else assertion:='PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND'; end if;
        end if;
      elsif p_step_id in ('compatibility','rubric','rule_trace') then
        -- The remote checkpoint is an actual readback of same-context native
        -- findings, not a semantic attestation. Require all tasks for this
        -- gate, not a hand-selected subset or a generic PASS.
        if coalesce(q->>'native_plan_sha256','') !~ '^[0-9a-f]{64}$'
           or v_execution.checkpoint_payload->>'schema_version' is distinct from 'LF_CREATOR_PHASE4_DIAGNOSTIC_CHECKPOINT_V1'
           or v_execution.checkpoint_payload->>'execution_id' is distinct from p_execution_id
           or v_execution.checkpoint_payload->>'candidate_tree' is distinct from src->>'candidate_tree'
           or v_execution.checkpoint_payload->>'commit_sha' is distinct from src->>'commit_sha'
           or jsonb_typeof(q->'native_task_ids') is distinct from 'array' or jsonb_array_length(q->'native_task_ids')=0
           or jsonb_typeof(v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256']) is distinct from 'array'
        then reason:='PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE';
        else
          plan_rows:=v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256'];
          select coalesce(jsonb_agg(r order by r->>'task_id'),'[]'::jsonb) into tasks
            from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(b->'rows') r
            where starts_with(r->>'task_id',p_step_id||'.');
          if jsonb_array_length(tasks)=0 or jsonb_array_length(tasks)<>jsonb_array_length(q->'native_task_ids')
             or (select count(distinct r->>'task_id') from jsonb_array_elements(tasks) r)<>jsonb_array_length(tasks)
             or exists(select 1 from jsonb_array_elements(tasks) r where not exists(
               select 1 from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(
                 case when jsonb_typeof(b->'tasks')='array' then b->'tasks' else '[]'::jsonb end) t
               where t->>'task_id'=r->>'task_id' and t->>'gate'=p_step_id
                 and t->>'observation_sha256'=r->>'observation_sha256'
                 and length(btrim(coalesce(t->>'criterion','')))>=20
                 and jsonb_typeof(t->'source_refs')='array'
                 and jsonb_array_length(case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end)>=2
                 and not exists(select 1 from jsonb_array_elements(
                   case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end) f
                   where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha'))))
             or (select count(distinct r#>>'{}') from jsonb_array_elements(q->'native_task_ids') r)<>jsonb_array_length(q->'native_task_ids')
             or exists(select 1 from jsonb_array_elements(tasks) r where
                not (q->'native_task_ids' ? (r->>'task_id')) or r->>'decision' is distinct from 'SUPPORTED'
                or coalesce(r->>'observation_sha256','') !~ '^[0-9a-f]{64}$' or length(btrim(coalesce(r->>'finding','')))<20)
          then reason:='PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED';
          elsif p_step_id='compatibility' then
            select evidence_payload into prior from public.lf_operation_execution_steps
               where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
            if q->>'repository' is distinct from prior->>'repo' or q->>'target_path' is distinct from prior->>'package_root'
               or q->>'template_code' is distinct from prior->>'template_code'
               or q->>'runtime' is distinct from 'NO_HABILITADO' or q->>'automatic_impact' is distinct from 'BLOQUEADO'
               or not (q->'native_task_ids' @> '["compatibility.authority","compatibility.contract","compatibility.consumer"]'::jsonb)
            then reason:='PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND'; end if;
          elsif p_step_id='rubric' then
            select evidence_payload #> '{judges_have_fail_if_thresholds_and_overrides,quality_threshold}' into threshold
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='judge_depth_validation' and status='STEP_CLEAN_PASS';
            if jsonb_typeof(threshold) is distinct from 'object' or q->'quality_threshold' is distinct from threshold
               or q->'critical_findings' is distinct from '[]'::jsonb
               or jsonb_typeof(q->'criterion_results') is distinct from 'array' or jsonb_array_length(q->'criterion_results')=0
               or jsonb_array_length(q->'criterion_results')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'criterion_results') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'criterion_results') r where
                    not (q->'native_task_ids' ? (r->>'task_id')) or r->>'verdict' is distinct from 'SUPPORTED')
            then reason:='PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH';
            elsif threshold->>'kind'='NUMERIC' then
              if exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where jsonb_typeof(r->'score') is distinct from 'number' or jsonb_typeof(r->'scale_max') is distinct from 'number')
              then reason:='PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED';
              elsif exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where (r->>'score')::numeric<0 or (r->>'scale_max')::numeric<=0 or (r->>'score')::numeric>(r->>'scale_max')::numeric)
              then reason:='PHASE4_RUBRIC_SCORE_RANGE_INVALID';
              else
                select sum((r->>'score')::numeric),sum((r->>'scale_max')::numeric) into score,max_score
                  from jsonb_array_elements(q->'criterion_results') r;
                if max_score is distinct from (threshold->>'scale_max')::numeric
                   or score<(threshold->>'pass_min')::numeric or q->'total' is distinct from to_jsonb(score)
                then reason:='PHASE4_RUBRIC_THRESHOLD_NOT_MET';
                else assertion:='PHASE4_RUBRIC_THRESHOLD_AND_SCORES_RECOMPUTED'; end if;
              end if;
            elsif threshold->>'kind'='VERDICT_SET' and jsonb_typeof(threshold->'accepted_verdicts')='array'
               and (threshold->'accepted_verdicts' ? (q->>'verdict')) then
              assertion:='PHASE4_RUBRIC_ACCEPTED_VERDICT_AND_FINDINGS_BOUND';
            else reason:='PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED'; end if;
          else
            select evidence_payload->'research_to_rules_matrix_present' into prior
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='research_to_rules_matrix' and status='STEP_CLEAN_PASS';
            if q->>'research_source_blob' is distinct from prior->>'source_blob'
               or nullif(btrim(prior->>'source_text'),'') is null
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'blob_sha'=prior->>'source_blob'
                  and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(prior->>'source_text','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(prior->>'source_text','UTF8'),'sha1'),'hex'))
               or jsonb_typeof(q->'rules') is distinct from 'array' or jsonb_array_length(q->'rules')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'rules') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'rules') r where
                  not (q->'native_task_ids' ? (r->>'task_id')) or length(btrim(coalesce(r->>'source_excerpt','')))<12
                  or strpos(prior->>'source_text',r->>'source_excerpt')=0
                  or jsonb_typeof(r->'file_refs') is distinct from 'array'
                  or jsonb_array_length(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end)=0
                  or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end) f
                    where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha')))
            then reason:='PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND'; end if;
          end if;
        end if;
      elsif p_step_id='sandbox' then
        -- Reuse actual exact-revision case results from step 200, not a
        -- planned test, a structural validator PASS, or another run.
        select evidence_payload->'evals_are_executable_with_expected_result' into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='evals_depth_validation' and status='STEP_CLEAN_PASS';
        if prior->>'candidate_revision' is distinct from src->>'candidate_tree'
           or q->>'execution_mode' is distinct from 'REUSE_STEP200_OBSERVED_CASES'
           or q->>'evidence_ceiling' is distinct from 'NATIVE_SAME_CONTEXT_NOT_INDEPENDENT'
           or jsonb_typeof(prior->'case_results') is distinct from 'array' or jsonb_array_length(prior->'case_results')=0
           or jsonb_typeof(q->'case_refs') is distinct from 'array'
           or jsonb_array_length(q->'case_refs')<>jsonb_array_length(prior->'case_results')
           or (select count(distinct r->>'id') from jsonb_array_elements(q->'case_refs') r)<>jsonb_array_length(q->'case_refs')
           or exists(select 1 from jsonb_array_elements(prior->'case_results') p
               where not exists(select 1 from jsonb_array_elements(q->'case_refs') r
                 where r->>'id'=p->>'id' and r->>'run_ref'=p->>'run_ref' and r->>'raw_sha256'=p->>'raw_sha256'
                   and coalesce(r->>'run_ref','')<>'' and coalesce(r->>'raw_sha256','') ~ '^[0-9a-f]{64}$'
                   and p->>'observed_status'=p->>'expected_status'
                   and p->>'raw_sha256'=encode(extensions.digest(convert_to((p->'raw_output')::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND';
        else assertion:='PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED'; end if;
      elsif p_step_id='partial_scope_guard' then
        -- No caller flag can override the actual governed target and ledger.
        select evidence_payload into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
        if q->>'scope' is distinct from 'PROFILE_PACK_ONLY'
           or q->>'target_path' is distinct from v_execution.target_path
           or prior->>'package_root' is distinct from v_execution.target_path
           or v_execution.target_path !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
           or v_execution.manifest->'runtime_enabled' is distinct from 'false'::jsonb
           or v_execution.manifest->'production_authorized' is distinct from 'false'::jsonb
           or v_execution.manifest->'promotion_authorized' is distinct from 'false'::jsonb
           or exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
                        and e.step_id in ('github_write','github_readback') and e.status='STEP_CLEAN_PASS')
           or exists(select 1 from jsonb_array_elements(inv) f where f->>'path' ~ '(^|/)([.][.]?|[.]git)(/|$)' or f->>'path' ~ '^/')
        then reason:='PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH';
        else assertion:='PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND'; end if;
      else
        -- Optional log/report steps, when executed, must point to actual
        -- ledger rows and exact payload digests, never an invented summary.
        needed:=case when p_step_id='evidence_log' then array['github_write','github_readback']
             else array['github_readback','contract_judge','close'] end;
        refs:=q->'receipt_refs';
        if q->>'claim_ceiling' is distinct from 'CANDIDATE_SOURCE_ONLY_NO_OFFICIALIZATION'
           or jsonb_typeof(refs) is distinct from 'array' or jsonb_array_length(refs)<>cardinality(needed)
           or (select count(distinct r->>'step_id') from jsonb_array_elements(refs) r)<>cardinality(needed)
           or exists(select 1 from unnest(needed) k where not exists(
             select 1 from public.lf_operation_execution_steps e join lateral jsonb_array_elements(refs) r
               on r->>'step_id'=e.step_id
             where e.execution_id=p_execution_id and e.step_id=k and e.status='STEP_CLEAN_PASS'
               and r->>'evidence_ref'=e.evidence_ref
               and r->>'payload_sha256'=encode(extensions.digest(convert_to(e.evidence_payload::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND';
        else assertion:=case when p_step_id='evidence_log' then 'PHASE4_EVIDENCE_LOG_LEDGER_BOUND'
                       else 'PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND' end; end if;
      end if;
      if reason is not null or assertion is null then
        return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
           'repair_reason',coalesce(reason,'PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED'),'retry_allowed',true,
           'durable',false);
      end if;
      -- The rubric has two legal branches; the same catalogue assertion is
      -- derived only after one of the concrete branch checks has passed.
      if p_step_id='rubric' then assertion:='PHASE4_RUBRIC_ACCEPTANCE_BOUND'; end if;
      -- Legacy registry generic flags are now derived only after the specific
      -- server checks. Preserve the exact specialist assertion in the ledger.
      v_native_assertions:=jsonb_build_array('pass_condition_met','step_contract_present',
             'generic_payload_rejected','required_evidence_keys_present',assertion);
    exception when data_exception then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
          'repair_reason','PHASE4_EVIDENCE_SHAPE_INVALID','retry_allowed',true,'durable',false);
    end;
  end if;
  -- Delegate order, canonical judge result and persistence to the existing core.$patch$;
 -- The existing close sets CONTROLLED_READ_ONLY_PASS before optional report.
 -- Permit only this report through the same recorder/core, never reopen or
 -- alter the lifecycle of any other operation.
 original:=replace(original,marker,patch);
 marker:=$state$  if v_execution.status <> 'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;$state$;
 IF (length(original)-length(replace(original,marker,'')))/length(marker)<>1
 THEN RAISE EXCEPTION 'PROFILE_REPORT_STATUS_ANCHOR_NOT_UNIQUE'; END IF;
 patch:=$state$  if v_execution.status <> 'IN_PROGRESS' and not (
    p_step_id='report_output' and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;$state$;
 core_original:=pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure);
 IF encode(extensions.digest(convert_to(core_original,'UTF8'),'sha256'),'hex') IS DISTINCT FROM
 'c20723d984d66fdcf08bdd658cd3678115a4a1f864e9f7bcb3c1ed22d55a60ad'
 THEN RAISE EXCEPTION 'PROFILE_REPORT_CORE_PREIMAGE_DRIFT'; END IF;
 core_marker:=$core$  if v_execution.status<>'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;$core$;
 IF (length(core_original)-length(replace(core_original,core_marker,'')))/length(core_marker)<>1
 THEN RAISE EXCEPTION 'PROFILE_REPORT_CORE_ANCHOR_NOT_UNIQUE'; END IF;
 core_patch:=$core$  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;$core$;
 EXECUTE replace(original,marker,patch);
 EXECUTE replace(core_original,core_marker,core_patch);
END $guard$;


-- Atomic catalogue reconciliation, using the existing qualification runner.
-- No invented suite result, no manual qualification receipt, no disabled
-- provenance guard and no change to other operation definitions.
DO $catalog$
DECLARE
 op constant text:='CREACION_PERFIL_LF';
 old_rev constant text:='a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300';
 old_fp constant text:='ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9';
 specs constant jsonb:=$specs$[{"step_id":"completeness","assertion":"PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND","fields":["candidate_tree","commit_sha","manifest_content","schema_content","required_files","present_files","required_output_fields","profile_pack_id"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_MANIFEST_BLOB_MISMATCH","PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH","PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH","PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Match exact manifest and schema Git blobs to step 150; reconcile all required and selected optional artifacts from step 160; derive counts and schema fields, not caller flags."},{"step_id":"compatibility","assertion":"PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","repository","target_path","template_code","runtime","automatic_impact"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Reconcile destination step 70 and exact remote native findings for authority, contract and consumer. No missing or unresolved material tasks. No independent semantic claim."},{"step_id":"rubric","assertion":"PHASE4_RUBRIC_ACCEPTANCE_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","quality_threshold","critical_findings","criterion_results"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH","PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED","PHASE4_RUBRIC_SCORE_RANGE_INVALID","PHASE4_RUBRIC_THRESHOLD_NOT_MET","PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Use exact step 210 threshold, per-criterion source-bound findings, recompute numeric total and maximum or check allowed categorical verdict; no critical findings."},{"step_id":"sandbox","assertion":"PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED","fields":["candidate_tree","commit_sha","execution_mode","evidence_ceiling","case_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND"],"mode":"DETERMINISTIC_RECEIPT_REUSE","guidance":"Reconcile all observed cases from step 200 on the same frozen revision, matching case ID, run reference, expected/observed status and RAW SHA256. No plan-only or independent sandbox claim."},{"step_id":"manifest","assertion":"PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND","fields":["candidate_tree","commit_sha","manifest_content","profile_pack_id","file_count","sha256","runtime","automatic_impact"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_MANIFEST_BLOB_MISMATCH","PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH","PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Hash exact manifest bytes, reconcile step 150/160 inventory, candidate identity and read-only/no automatic impact states."},{"step_id":"rule_trace","assertion":"PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","research_source_blob","rules"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Bind each declared material rule to actual step 130 source excerpt and exact candidate file blobs plus remote native findings. No independent semantic or exhaustive coverage claim."},{"step_id":"partial_scope_guard","assertion":"PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND","fields":["candidate_tree","commit_sha","scope","target_path"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Check exact target path, destination ledger, prewrite state, no runtime/production/promotion authority and no write/readback PASS. No effect authorization."},{"step_id":"evidence_log","assertion":"PHASE4_EVIDENCE_LOG_LEDGER_BOUND","fields":["candidate_tree","commit_sha","claim_ceiling","receipt_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND"],"mode":"DETERMINISTIC_OPTIONAL","guidance":"When applicable, verify actual github_write and github_readback ledger evidence_ref and canonical JSONB SHA256. Does not create lf_eventos or authorize effects."},{"step_id":"report_output","assertion":"PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND","fields":["candidate_tree","commit_sha","claim_ceiling","receipt_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND"],"mode":"DETERMINISTIC_OPTIONAL","guidance":"When applicable, verify github_readback, contract_judge and close receipts with canonical JSONB SHA256. Preserve CONTROLLED_READ_ONLY_PASS; no officialization or re-opening."}]$specs$::jsonb;
 tr public.lf_operation_execution%rowtype; p jsonb; c public.lf_operation_step_contracts%rowtype;
 b public.lf_operation_step_judge_bindings%rowtype; j public.lf_operation_judges%rowtype;
 n int; rev text; fp text; eid text; result jsonb; qid uuid; sid uuid;
 foreign_before jsonb; foreign_after jsonb;
 generic_pass constant jsonb:='{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true}';
 generic_fail constant jsonb:='{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true}';
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_profile_creation_phase4_judges_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id') FOR UPDATE;
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 OR coalesce(tr.manifest->>'head_sha','') !~ '^[0-9a-f]{40}$'
 OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM old_rev
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM old_fp
 OR public.lf_qualification_current_v1('OPERATION',op,old_rev) IS NOT TRUE
 OR jsonb_array_length(specs)<>9
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_PREIMAGE_OR_AUTHORITY_DRIFT'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),
    'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256))
    ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_before
 FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 FOR p IN SELECT value FROM jsonb_array_elements(specs) LOOP
   SELECT * INTO STRICT c FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=op AND sc.step_id=p->>'step_id' AND sc.status='ACTIVE' FOR UPDATE;
   SELECT * INTO STRICT b FROM public.lf_operation_step_judge_bindings sb WHERE sb.operation_code=op AND sb.step_id=c.step_id AND sb.status='ACTIVE_ENFORCEMENT' FOR UPDATE;
   SELECT * INTO STRICT j FROM public.lf_operation_judges sj WHERE sj.operation_code=op AND sj.judge_code=b.judge_code AND sj.status='ACTIVE_ENFORCEMENT' FOR UPDATE;
   IF b.required_evidence_keys IS DISTINCT FROM c.required_evidence_keys
      OR j.pass_if IS DISTINCT FROM generic_pass OR j.fail_if IS DISTINCT FROM generic_fail
      OR j.judge_sha IS DISTINCT FROM c.contract_code
      OR c.pass_condition ? 'phase4_specialist_v1'
      OR strpos(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),p->>'assertion')=0
   THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_ROW_DRIFT:%',c.step_id; END IF;
   UPDATE public.lf_operation_step_contracts sc SET
      pass_condition=c.pass_condition||jsonb_build_object('phase4_specialist_v1',p-'failure_codes'),
      block_condition=c.block_condition||jsonb_build_object('phase4_specialist_failure_codes',p->'failure_codes'),
      updated_at=clock_timestamp()
   WHERE sc.operation_code=op AND sc.step_id=c.step_id AND sc.status='ACTIVE';
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CONTRACT_COUNT:%',c.step_id; END IF;
   UPDATE public.lf_operation_judges sj SET
      pass_if=generic_pass||jsonb_build_object(p->>'assertion',true),
      fail_if=generic_fail||coalesce((select jsonb_object_agg(x,true) from jsonb_array_elements_text(p->'failure_codes') x),'{}'::jsonb),
      judge_sha=encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex'),
      updated_at=clock_timestamp()
   WHERE sj.operation_code=op AND sj.judge_code=b.judge_code AND sj.status='ACTIVE_ENFORCEMENT';
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGE_COUNT:%',c.step_id; END IF;
 END LOOP;
 rev:=public.lf_operation_revision_sha256_v1(op);
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op);
 IF rev IS DISTINCT FROM '930ae6273604797cfb9255141b414b9438fd87062020c591a3309d0c225fd4e1' OR fp IS DISTINCT FROM old_fp OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT FALSE
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_NEW_REVISION_NOT_EXACT'; END IF;
 eid:='EXEC-PROFILE-PHASE4-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(eid,op,'PROFILE_CREATE',
   encode(extensions.digest(convert_to(eid||rev||fp||tr.execution_id,'UTF8'),'sha256'),'hex'),
   eid,eid,tr.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM eid OR result->>'revision_sha256' IS DISTINCT FROM rev
 OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
 OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_REQUALIFICATION_FAILED:%',result; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q
 WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op
 AND q.revision_sha256=rev AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s
    WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code='TS-PROFILE-OP-CREATE-V1'
    AND s.status='PASSED' AND s.tests_total=13 AND s.tests_passed=13 AND s.tests_failed=0
    AND s.tests_blocked=0 AND s.tests_review_required=0
    AND s.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1'))
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>13
 OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_REQUALIFICATION_READBACK_FAILED'; END IF;
 -- Same-operation actor, not the DB Train actor, owns the catalogue provenance.
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=eid AND e.operation_code=op
 AND e.target_type='OPERATION' AND e.target_code=op AND e.status='COMPLETED'
 AND e.manifest->>'operation_requalification_bootstrap_only'='true'
 AND e.manifest->>'qualification_target_revision_sha256'=rev
 AND e.manifest->>'exact_source_head'=tr.manifest->>'head_sha')
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_PROVENANCE_ACTOR_INVALID'; END IF;
 UPDATE public.lf_operation_step_contracts sc SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sc.operation_code=op AND sc.status='ACTIVE'
 AND EXISTS(SELECT 1 FROM jsonb_array_elements(specs) x WHERE x->>'step_id'=sc.step_id AND sc.pass_condition->'phase4_specialist_v1'=x-'failure_codes');
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>9 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CONTRACT_PROVENANCE_COUNT:%',n; END IF;
 UPDATE public.lf_operation_step_judge_bindings sb SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sb.operation_code=op AND sb.status='ACTIVE_ENFORCEMENT'
 AND EXISTS(SELECT 1 FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=sb.operation_code
 AND sc.step_id=sb.step_id AND sc.required_evidence_keys=sb.required_evidence_keys AND sc.updated_by_execution_id=eid);
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>9 THEN RAISE EXCEPTION 'PROFILE_PHASE4_BINDING_PROVENANCE_COUNT:%',n; END IF;
 UPDATE public.lf_operation_judges sj SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sj.operation_code=op AND sj.status='ACTIVE_ENFORCEMENT'
 AND EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings sb WHERE sb.operation_code=sj.operation_code
 AND sb.judge_code=sj.judge_code AND sb.updated_by_execution_id=eid);
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>9 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGE_PROVENANCE_COUNT:%',n; END IF;
 IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(specs) x WHERE NOT EXISTS(
 SELECT 1 FROM public.lf_operation_step_contracts sc JOIN public.lf_operation_step_judge_bindings sb
 ON sb.operation_code=sc.operation_code AND sb.step_id=sc.step_id
 JOIN public.lf_operation_judges sj ON sj.operation_code=sb.operation_code AND sj.judge_code=sb.judge_code
 WHERE sc.operation_code=op AND sc.step_id=x->>'step_id' AND sc.status='ACTIVE'
 AND sb.status='ACTIVE_ENFORCEMENT' AND sj.status='ACTIVE_ENFORCEMENT'
 AND sc.updated_by_execution_id=eid AND sb.updated_by_execution_id=eid AND sj.updated_by_execution_id=eid
 AND sc.required_evidence_keys=sb.required_evidence_keys
 AND sc.pass_condition->'phase4_specialist_v1'=x-'failure_codes'
 AND sj.pass_if->(x->>'assertion')='true'::jsonb
 AND sj.judge_sha=encode(extensions.digest(convert_to(x::text,'UTF8'),'sha256'),'hex')))
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),
    'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256))
    ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_after
 FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 IF foreign_after IS DISTINCT FROM foreign_before THEN RAISE EXCEPTION 'PROFILE_PHASE4_FOREIGN_QUALIFICATION_DRIFT'; END IF;
 PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
 RAISE NOTICE 'PROFILE_PHASE4_CATALOG_REQUALIFIED revision=% qualification=% suite=% structural_only=true',rev,qid,sid;
 -- Publication coordinator must renew each historical direct continuity
 -- grant against this new revision. Never silently amend old grant receipts.
END $catalog$;

        or jsonb_typeof(inv) is distinct from 'array' or jsonb_array_length(inv)=0
        or exists(select 1 from jsonb_array_elements(inv) f where jsonb_typeof(f) is distinct from 'object'
           or coalesce(f->>'path','')='' or f->>'path' ~ '(^/|(^|/)\\.\\.?(/|$)|(^|/)\\.git(/|$))'
           or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}
  -- native findings explicitly not independent. Do not promote caller flags.
  if p_step_id in ('completeness','compatibility','rubric','sandbox','manifest','rule_trace',
                   'partial_scope_guard','evidence_log','report_output') then
    declare
      d jsonb; src jsonb; q jsonb; inv jsonb; pack160 jsonb; m jsonb; s jsonb;
      prior jsonb; threshold jsonb; tasks jsonb; plan_rows jsonb; refs jsonb;
      needed text[]; reason text; assertion text; score numeric; max_score numeric;
      gate_key text;
    begin
      gate_key:=case p_step_id
        when 'completeness' then 'output_completeness'
        when 'compatibility' then 'compatibility_checked'
        when 'rubric' then 'rubric_result'
        when 'sandbox' then 'sandbox_result'
        when 'manifest' then 'manifest_present'
        when 'rule_trace' then 'trace_present'
        when 'partial_scope_guard' then 'no_partial_scope_bypass_or_blocked_scope_bypass_attempt'
        when 'evidence_log' then 'lf_eventos_if_available_and_no_scope_bypass'
        when 'report_output' then 'act0046_report_or_execution_summary_with_scope_bypass_status' end;
      q:=p_evidence_payload->gate_key;
      select evidence_payload->'design_complete' into d from public.lf_operation_execution_steps
        where execution_id=p_execution_id and step_id='canonical_design' and status='STEP_CLEAN_PASS';
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(src) is distinct from 'object'
         or jsonb_typeof(inv) is distinct from 'array' or jsonb_array_length(inv)=0
         or src->>'repository' is distinct from v_execution.target_repo
         or src->>'target_path' is distinct from v_execution.target_path
         or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
         or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}$'
         or q->>'candidate_tree' is distinct from src->>'candidate_tree'
         or q->>'commit_sha' is distinct from src->>'commit_sha'
         or d->>'candidate_tree' is distinct from src->>'candidate_tree'
         or (select count(distinct f->>'path') from jsonb_array_elements(inv) f)<>jsonb_array_length(inv)
         or exists(select 1 from jsonb_array_elements(inv) f where coalesce(f->>'path','')=''
                   or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$')
      then reason:='PHASE4_CANDIDATE_BINDING_INVALID';
      elsif p_step_id in ('completeness','manifest') then
        -- Exact manifest bytes, canonical required/selected file inventory and
        -- actual output schema. A declared count or true flag cannot pass.
        if jsonb_typeof(q->'manifest_content') is distinct from 'string'
           or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='manifest.json'
            and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
             octet_length(convert_to(q->>'manifest_content','UTF8'))::text,'UTF8')||decode('00','hex')||
             convert_to(q->>'manifest_content','UTF8'),'sha1'),'hex'))
        then reason:='PHASE4_MANIFEST_BLOB_MISMATCH';
        else
          m:=(q->>'manifest_content')::jsonb;
          select evidence_payload into pack160 from public.lf_operation_execution_steps
            where execution_id=p_execution_id and step_id='operational_evidence_pack_check' and status='STEP_CLEAN_PASS';
          if jsonb_typeof(m) is distinct from 'object' or jsonb_typeof(m->'required_files') is distinct from 'array'
             or jsonb_array_length(m->'required_files')=0 or
             (select count(distinct f#>>'{}') from jsonb_array_elements(m->'required_files') f)<>jsonb_array_length(m->'required_files')
             or exists(select 1 from jsonb_array_elements(m->'required_files') f where jsonb_typeof(f)<>'string'
                  or not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f#>>'{}'))
             or m->>'operation' is distinct from 'CREACION_PERFIL_LF' or m->>'document_status' is distinct from 'CANDIDATO'
             or m->>'operational_status' is distinct from 'READ_ONLY' or m->>'runtime' is distinct from 'NO_HABILITADO'
             or m->>'automatic_impact' is distinct from 'BLOQUEADO' or nullif(btrim(m->>'profile_pack_id'),'') is null
             or q->>'profile_pack_id' is distinct from m->>'profile_pack_id'
             or not (m->'required_files' @> '["SKILL.md","README.md","contracts/main_contract.md","schemas/output.schema.json","judges/score_rubric.md","judges/mini_judge.md","evals/eval_matrix.json","handoffs/to_quality_pack.handoff.json","examples/good_output.json","examples/bad_output.json","manifest.json"]'::jsonb)
             or jsonb_typeof(pack160->'required_files') is distinct from 'array'
             or jsonb_typeof(pack160->'selected_optional_files') is distinct from 'array'
             or exists(select 1 from jsonb_array_elements(pack160->'required_files') f
                 where not (m->'required_files' ? coalesce(f->>'path',f#>>'{}'))
                    or not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
             or exists(select 1 from jsonb_array_elements(pack160->'selected_optional_files') f
                 where not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
          then reason:='PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH';
          elsif p_step_id='completeness' then
            if q->'required_files' is distinct from to_jsonb(jsonb_array_length(m->'required_files'))
               or q->'present_files' is distinct from to_jsonb(jsonb_array_length(inv))
               or jsonb_typeof(q->'schema_content') is distinct from 'string'
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='schemas/output.schema.json'
                 and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(q->>'schema_content','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(q->>'schema_content','UTF8'),'sha1'),'hex'))
            then reason:='PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH';
            else
              s:=(q->>'schema_content')::jsonb;
              if s->>'type' is distinct from 'object' or s->'additionalProperties' is distinct from 'false'::jsonb
                 or jsonb_typeof(s->'required') is distinct from 'array' or jsonb_array_length(s->'required')=0
                 or jsonb_typeof(s->'properties') is distinct from 'object'
                 or q->'required_output_fields' is distinct from s->'required'
                 or exists(select 1 from jsonb_array_elements(s->'required') f
                      where jsonb_typeof(f)<>'string' or not (s->'properties' ? (f#>>'{}')))
              then reason:='PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH';
              else assertion:='PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND'; end if;
            end if;
          elsif q->'file_count' is distinct from to_jsonb(jsonb_array_length(inv))
             or q->>'sha256' is distinct from encode(extensions.digest(convert_to(q->>'manifest_content','UTF8'),'sha256'),'hex')
             or q->>'runtime' is distinct from m->>'runtime' or q->>'automatic_impact' is distinct from m->>'automatic_impact'
          then reason:='PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH';
          else assertion:='PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND'; end if;
        end if;
      elsif p_step_id in ('compatibility','rubric','rule_trace') then
        -- The remote checkpoint is an actual readback of same-context native
        -- findings, not a semantic attestation. Require all tasks for this
        -- gate, not a hand-selected subset or a generic PASS.
        if coalesce(q->>'native_plan_sha256','') !~ '^[0-9a-f]{64}$'
           or v_execution.checkpoint_payload->>'schema_version' is distinct from 'LF_CREATOR_PHASE4_DIAGNOSTIC_CHECKPOINT_V1'
           or v_execution.checkpoint_payload->>'execution_id' is distinct from p_execution_id
           or v_execution.checkpoint_payload->>'candidate_tree' is distinct from src->>'candidate_tree'
           or v_execution.checkpoint_payload->>'commit_sha' is distinct from src->>'commit_sha'
           or jsonb_typeof(q->'native_task_ids') is distinct from 'array' or jsonb_array_length(q->'native_task_ids')=0
           or jsonb_typeof(v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256']) is distinct from 'array'
        then reason:='PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE';
        else
          plan_rows:=v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256'];
          select coalesce(jsonb_agg(r order by r->>'task_id'),'[]'::jsonb) into tasks
            from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(b->'rows') r
            where starts_with(r->>'task_id',p_step_id||'.');
          if jsonb_array_length(tasks)=0 or jsonb_array_length(tasks)<>jsonb_array_length(q->'native_task_ids')
             or (select count(distinct r->>'task_id') from jsonb_array_elements(tasks) r)<>jsonb_array_length(tasks)
             or exists(select 1 from jsonb_array_elements(tasks) r where not exists(
               select 1 from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(
                 case when jsonb_typeof(b->'tasks')='array' then b->'tasks' else '[]'::jsonb end) t
               where t->>'task_id'=r->>'task_id' and t->>'gate'=p_step_id
                 and t->>'observation_sha256'=r->>'observation_sha256'
                 and length(btrim(coalesce(t->>'criterion','')))>=20
                 and jsonb_typeof(t->'source_refs')='array'
                 and jsonb_array_length(case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end)>=2
                 and not exists(select 1 from jsonb_array_elements(
                   case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end) f
                   where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha'))))
             or (select count(distinct r#>>'{}') from jsonb_array_elements(q->'native_task_ids') r)<>jsonb_array_length(q->'native_task_ids')
             or exists(select 1 from jsonb_array_elements(tasks) r where
                not (q->'native_task_ids' ? (r->>'task_id')) or r->>'decision' is distinct from 'SUPPORTED'
                or coalesce(r->>'observation_sha256','') !~ '^[0-9a-f]{64}$' or length(btrim(coalesce(r->>'finding','')))<20)
          then reason:='PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED';
          elsif p_step_id='compatibility' then
            select evidence_payload into prior from public.lf_operation_execution_steps
               where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
            if q->>'repository' is distinct from prior->>'repo' or q->>'target_path' is distinct from prior->>'package_root'
               or q->>'template_code' is distinct from prior->>'template_code'
               or q->>'runtime' is distinct from 'NO_HABILITADO' or q->>'automatic_impact' is distinct from 'BLOQUEADO'
               or not (q->'native_task_ids' @> '["compatibility.authority","compatibility.contract","compatibility.consumer"]'::jsonb)
            then reason:='PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND'; end if;
          elsif p_step_id='rubric' then
            select evidence_payload #> '{judges_have_fail_if_thresholds_and_overrides,quality_threshold}' into threshold
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='judge_depth_validation' and status='STEP_CLEAN_PASS';
            if jsonb_typeof(threshold) is distinct from 'object' or q->'quality_threshold' is distinct from threshold
               or q->'critical_findings' is distinct from '[]'::jsonb
               or jsonb_typeof(q->'criterion_results') is distinct from 'array' or jsonb_array_length(q->'criterion_results')=0
               or jsonb_array_length(q->'criterion_results')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'criterion_results') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'criterion_results') r where
                    not (q->'native_task_ids' ? (r->>'task_id')) or r->>'verdict' is distinct from 'SUPPORTED')
            then reason:='PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH';
            elsif threshold->>'kind'='NUMERIC' then
              if exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where jsonb_typeof(r->'score') is distinct from 'number' or jsonb_typeof(r->'scale_max') is distinct from 'number')
              then reason:='PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED';
              elsif exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where (r->>'score')::numeric<0 or (r->>'scale_max')::numeric<=0 or (r->>'score')::numeric>(r->>'scale_max')::numeric)
              then reason:='PHASE4_RUBRIC_SCORE_RANGE_INVALID';
              else
                select sum((r->>'score')::numeric),sum((r->>'scale_max')::numeric) into score,max_score
                  from jsonb_array_elements(q->'criterion_results') r;
                if max_score is distinct from (threshold->>'scale_max')::numeric
                   or score<(threshold->>'pass_min')::numeric or q->'total' is distinct from to_jsonb(score)
                then reason:='PHASE4_RUBRIC_THRESHOLD_NOT_MET';
                else assertion:='PHASE4_RUBRIC_THRESHOLD_AND_SCORES_RECOMPUTED'; end if;
              end if;
            elsif threshold->>'kind'='VERDICT_SET' and jsonb_typeof(threshold->'accepted_verdicts')='array'
               and (threshold->'accepted_verdicts' ? (q->>'verdict')) then
              assertion:='PHASE4_RUBRIC_ACCEPTED_VERDICT_AND_FINDINGS_BOUND';
            else reason:='PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED'; end if;
          else
            select evidence_payload->'research_to_rules_matrix_present' into prior
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='research_to_rules_matrix' and status='STEP_CLEAN_PASS';
            if q->>'research_source_blob' is distinct from prior->>'source_blob'
               or nullif(btrim(prior->>'source_text'),'') is null
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'blob_sha'=prior->>'source_blob'
                  and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(prior->>'source_text','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(prior->>'source_text','UTF8'),'sha1'),'hex'))
               or jsonb_typeof(q->'rules') is distinct from 'array' or jsonb_array_length(q->'rules')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'rules') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'rules') r where
                  not (q->'native_task_ids' ? (r->>'task_id')) or length(btrim(coalesce(r->>'source_excerpt','')))<12
                  or strpos(prior->>'source_text',r->>'source_excerpt')=0
                  or jsonb_typeof(r->'file_refs') is distinct from 'array'
                  or jsonb_array_length(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end)=0
                  or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end) f
                    where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha')))
            then reason:='PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND'; end if;
          end if;
        end if;
      elsif p_step_id='sandbox' then
        -- Reuse actual exact-revision case results from step 200, not a
        -- planned test, a structural validator PASS, or another run.
        select evidence_payload->'evals_are_executable_with_expected_result' into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='evals_depth_validation' and status='STEP_CLEAN_PASS';
        if prior->>'candidate_revision' is distinct from src->>'candidate_tree'
           or q->>'execution_mode' is distinct from 'REUSE_STEP200_OBSERVED_CASES'
           or q->>'evidence_ceiling' is distinct from 'NATIVE_SAME_CONTEXT_NOT_INDEPENDENT'
           or jsonb_typeof(prior->'case_results') is distinct from 'array' or jsonb_array_length(prior->'case_results')=0
           or jsonb_typeof(q->'case_refs') is distinct from 'array'
           or jsonb_array_length(q->'case_refs')<>jsonb_array_length(prior->'case_results')
           or (select count(distinct r->>'id') from jsonb_array_elements(q->'case_refs') r)<>jsonb_array_length(q->'case_refs')
           or exists(select 1 from jsonb_array_elements(prior->'case_results') p
               where not exists(select 1 from jsonb_array_elements(q->'case_refs') r
                 where r->>'id'=p->>'id' and r->>'run_ref'=p->>'run_ref' and r->>'raw_sha256'=p->>'raw_sha256'
                   and coalesce(r->>'run_ref','')<>'' and coalesce(r->>'raw_sha256','') ~ '^[0-9a-f]{64}$'
                   and p->>'observed_status'=p->>'expected_status'
                   and p->>'raw_sha256'=encode(extensions.digest(convert_to((p->'raw_output')::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND';
        else assertion:='PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED'; end if;
      elsif p_step_id='partial_scope_guard' then
        -- No caller flag can override the actual governed target and ledger.
        select evidence_payload into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
        if q->>'scope' is distinct from 'PROFILE_PACK_ONLY'
           or q->>'target_path' is distinct from v_execution.target_path
           or prior->>'package_root' is distinct from v_execution.target_path
           or v_execution.target_path !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
           or v_execution.manifest->'runtime_enabled' is distinct from 'false'::jsonb
           or v_execution.manifest->'production_authorized' is distinct from 'false'::jsonb
           or v_execution.manifest->'promotion_authorized' is distinct from 'false'::jsonb
           or exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
                        and e.step_id in ('github_write','github_readback') and e.status='STEP_CLEAN_PASS')
           or exists(select 1 from jsonb_array_elements(inv) f where f->>'path' ~ '(^|/)([.][.]?|[.]git)(/|$)' or f->>'path' ~ '^/')
        then reason:='PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH';
        else assertion:='PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND'; end if;
      else
        -- Optional log/report steps, when executed, must point to actual
        -- ledger rows and exact payload digests, never an invented summary.
        needed:=case when p_step_id='evidence_log' then array['github_write','github_readback']
             else array['github_readback','contract_judge','close'] end;
        refs:=q->'receipt_refs';
        if q->>'claim_ceiling' is distinct from 'CANDIDATE_SOURCE_ONLY_NO_OFFICIALIZATION'
           or jsonb_typeof(refs) is distinct from 'array' or jsonb_array_length(refs)<>cardinality(needed)
           or (select count(distinct r->>'step_id') from jsonb_array_elements(refs) r)<>cardinality(needed)
           or exists(select 1 from unnest(needed) k where not exists(
             select 1 from public.lf_operation_execution_steps e join lateral jsonb_array_elements(refs) r
               on r->>'step_id'=e.step_id
             where e.execution_id=p_execution_id and e.step_id=k and e.status='STEP_CLEAN_PASS'
               and r->>'evidence_ref'=e.evidence_ref
               and r->>'payload_sha256'=encode(extensions.digest(convert_to(e.evidence_payload::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND';
        else assertion:=case when p_step_id='evidence_log' then 'PHASE4_EVIDENCE_LOG_LEDGER_BOUND'
                       else 'PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND' end; end if;
      end if;
      if reason is not null or assertion is null then
        return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
           'repair_reason',coalesce(reason,'PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED'),'retry_allowed',true,
           'durable',false);
      end if;
      -- The rubric has two legal branches; the same catalogue assertion is
      -- derived only after one of the concrete branch checks has passed.
      if p_step_id='rubric' then assertion:='PHASE4_RUBRIC_ACCEPTANCE_BOUND'; end if;
      -- Legacy registry generic flags are now derived only after the specific
      -- server checks. Preserve the exact specialist assertion in the ledger.
      v_native_assertions:=jsonb_build_array('pass_condition_met','step_contract_present',
             'generic_payload_rejected','required_evidence_keys_present',assertion);
    exception when data_exception then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
          'repair_reason','PHASE4_EVIDENCE_SHAPE_INVALID','retry_allowed',true,'durable',false);
    end;
  end if;
  -- Delegate order, canonical judge result and persistence to the existing core.$patch$;
 -- The existing close sets CONTROLLED_READ_ONLY_PASS before optional report.
 -- Permit only this report through the same recorder/core, never reopen or
 -- alter the lifecycle of any other operation.
 original:=replace(original,marker,patch);
 marker:=$state$  if v_execution.status <> 'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;$state$;
 IF (length(original)-length(replace(original,marker,'')))/length(marker)<>1
 THEN RAISE EXCEPTION 'PROFILE_REPORT_STATUS_ANCHOR_NOT_UNIQUE'; END IF;
 patch:=$state$  if v_execution.status <> 'IN_PROGRESS' and not (
    p_step_id='report_output' and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;$state$;
 core_original:=pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure);
 IF encode(extensions.digest(convert_to(core_original,'UTF8'),'sha256'),'hex') IS DISTINCT FROM
 'c20723d984d66fdcf08bdd658cd3678115a4a1f864e9f7bcb3c1ed22d55a60ad'
 THEN RAISE EXCEPTION 'PROFILE_REPORT_CORE_PREIMAGE_DRIFT'; END IF;
 core_marker:=$core$  if v_execution.status<>'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;$core$;
 IF (length(core_original)-length(replace(core_original,core_marker,'')))/length(core_marker)<>1
 THEN RAISE EXCEPTION 'PROFILE_REPORT_CORE_ANCHOR_NOT_UNIQUE'; END IF;
 core_patch:=$core$  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;$core$;
 EXECUTE replace(original,marker,patch);
 EXECUTE replace(core_original,core_marker,core_patch);
END $guard$;


-- Atomic catalogue reconciliation, using the existing qualification runner.
-- No invented suite result, no manual qualification receipt, no disabled
-- provenance guard and no change to other operation definitions.
DO $catalog$
DECLARE
 op constant text:='CREACION_PERFIL_LF';
 old_rev constant text:='a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300';
 old_fp constant text:='ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9';
 specs constant jsonb:=$specs$[{"step_id":"completeness","assertion":"PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND","fields":["candidate_tree","commit_sha","manifest_content","schema_content","required_files","present_files","required_output_fields","profile_pack_id"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_MANIFEST_BLOB_MISMATCH","PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH","PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH","PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Match exact manifest and schema Git blobs to step 150; reconcile all required and selected optional artifacts from step 160; derive counts and schema fields, not caller flags."},{"step_id":"compatibility","assertion":"PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","repository","target_path","template_code","runtime","automatic_impact"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Reconcile destination step 70 and exact remote native findings for authority, contract and consumer. No missing or unresolved material tasks. No independent semantic claim."},{"step_id":"rubric","assertion":"PHASE4_RUBRIC_ACCEPTANCE_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","quality_threshold","critical_findings","criterion_results"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH","PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED","PHASE4_RUBRIC_SCORE_RANGE_INVALID","PHASE4_RUBRIC_THRESHOLD_NOT_MET","PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Use exact step 210 threshold, per-criterion source-bound findings, recompute numeric total and maximum or check allowed categorical verdict; no critical findings."},{"step_id":"sandbox","assertion":"PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED","fields":["candidate_tree","commit_sha","execution_mode","evidence_ceiling","case_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND"],"mode":"DETERMINISTIC_RECEIPT_REUSE","guidance":"Reconcile all observed cases from step 200 on the same frozen revision, matching case ID, run reference, expected/observed status and RAW SHA256. No plan-only or independent sandbox claim."},{"step_id":"manifest","assertion":"PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND","fields":["candidate_tree","commit_sha","manifest_content","profile_pack_id","file_count","sha256","runtime","automatic_impact"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_MANIFEST_BLOB_MISMATCH","PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH","PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Hash exact manifest bytes, reconcile step 150/160 inventory, candidate identity and read-only/no automatic impact states."},{"step_id":"rule_trace","assertion":"PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","research_source_blob","rules"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Bind each declared material rule to actual step 130 source excerpt and exact candidate file blobs plus remote native findings. No independent semantic or exhaustive coverage claim."},{"step_id":"partial_scope_guard","assertion":"PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND","fields":["candidate_tree","commit_sha","scope","target_path"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Check exact target path, destination ledger, prewrite state, no runtime/production/promotion authority and no write/readback PASS. No effect authorization."},{"step_id":"evidence_log","assertion":"PHASE4_EVIDENCE_LOG_LEDGER_BOUND","fields":["candidate_tree","commit_sha","claim_ceiling","receipt_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND"],"mode":"DETERMINISTIC_OPTIONAL","guidance":"When applicable, verify actual github_write and github_readback ledger evidence_ref and canonical JSONB SHA256. Does not create lf_eventos or authorize effects."},{"step_id":"report_output","assertion":"PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND","fields":["candidate_tree","commit_sha","claim_ceiling","receipt_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND"],"mode":"DETERMINISTIC_OPTIONAL","guidance":"When applicable, verify github_readback, contract_judge and close receipts with canonical JSONB SHA256. Preserve CONTROLLED_READ_ONLY_PASS; no officialization or re-opening."}]$specs$::jsonb;
 tr public.lf_operation_execution%rowtype; p jsonb; c public.lf_operation_step_contracts%rowtype;
 b public.lf_operation_step_judge_bindings%rowtype; j public.lf_operation_judges%rowtype;
 n int; rev text; fp text; eid text; result jsonb; qid uuid; sid uuid;
 foreign_before jsonb; foreign_after jsonb;
 generic_pass constant jsonb:='{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true}';
 generic_fail constant jsonb:='{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true}';
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_profile_creation_phase4_judges_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id') FOR UPDATE;
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 OR coalesce(tr.manifest->>'head_sha','') !~ '^[0-9a-f]{40}$'
 OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM old_rev
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM old_fp
 OR public.lf_qualification_current_v1('OPERATION',op,old_rev) IS NOT TRUE
 OR jsonb_array_length(specs)<>9
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_PREIMAGE_OR_AUTHORITY_DRIFT'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),
    'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256))
    ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_before
 FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 FOR p IN SELECT value FROM jsonb_array_elements(specs) LOOP
   SELECT * INTO STRICT c FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=op AND sc.step_id=p->>'step_id' AND sc.status='ACTIVE' FOR UPDATE;
   SELECT * INTO STRICT b FROM public.lf_operation_step_judge_bindings sb WHERE sb.operation_code=op AND sb.step_id=c.step_id AND sb.status='ACTIVE_ENFORCEMENT' FOR UPDATE;
   SELECT * INTO STRICT j FROM public.lf_operation_judges sj WHERE sj.operation_code=op AND sj.judge_code=b.judge_code AND sj.status='ACTIVE_ENFORCEMENT' FOR UPDATE;
   IF b.required_evidence_keys IS DISTINCT FROM c.required_evidence_keys
      OR j.pass_if IS DISTINCT FROM generic_pass OR j.fail_if IS DISTINCT FROM generic_fail
      OR j.judge_sha IS DISTINCT FROM c.contract_code
      OR c.pass_condition ? 'phase4_specialist_v1'
      OR strpos(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),p->>'assertion')=0
   THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_ROW_DRIFT:%',c.step_id; END IF;
   UPDATE public.lf_operation_step_contracts sc SET
      pass_condition=c.pass_condition||jsonb_build_object('phase4_specialist_v1',p-'failure_codes'),
      block_condition=c.block_condition||jsonb_build_object('phase4_specialist_failure_codes',p->'failure_codes'),
      updated_at=clock_timestamp()
   WHERE sc.operation_code=op AND sc.step_id=c.step_id AND sc.status='ACTIVE';
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CONTRACT_COUNT:%',c.step_id; END IF;
   UPDATE public.lf_operation_judges sj SET
      pass_if=generic_pass||jsonb_build_object(p->>'assertion',true),
      fail_if=generic_fail||coalesce((select jsonb_object_agg(x,true) from jsonb_array_elements_text(p->'failure_codes') x),'{}'::jsonb),
      judge_sha=encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex'),
      updated_at=clock_timestamp()
   WHERE sj.operation_code=op AND sj.judge_code=b.judge_code AND sj.status='ACTIVE_ENFORCEMENT';
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGE_COUNT:%',c.step_id; END IF;
 END LOOP;
 rev:=public.lf_operation_revision_sha256_v1(op);
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op);
 IF rev IS DISTINCT FROM '930ae6273604797cfb9255141b414b9438fd87062020c591a3309d0c225fd4e1' OR fp IS DISTINCT FROM old_fp OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT FALSE
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_NEW_REVISION_NOT_EXACT'; END IF;
 eid:='EXEC-PROFILE-PHASE4-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(eid,op,'PROFILE_CREATE',
   encode(extensions.digest(convert_to(eid||rev||fp||tr.execution_id,'UTF8'),'sha256'),'hex'),
   eid,eid,tr.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM eid OR result->>'revision_sha256' IS DISTINCT FROM rev
 OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
 OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_REQUALIFICATION_FAILED:%',result; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q
 WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op
 AND q.revision_sha256=rev AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s
    WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code='TS-PROFILE-OP-CREATE-V1'
    AND s.status='PASSED' AND s.tests_total=13 AND s.tests_passed=13 AND s.tests_failed=0
    AND s.tests_blocked=0 AND s.tests_review_required=0
    AND s.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1'))
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>13
 OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_REQUALIFICATION_READBACK_FAILED'; END IF;
 -- Same-operation actor, not the DB Train actor, owns the catalogue provenance.
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=eid AND e.operation_code=op
 AND e.target_type='OPERATION' AND e.target_code=op AND e.status='COMPLETED'
 AND e.manifest->>'operation_requalification_bootstrap_only'='true'
 AND e.manifest->>'qualification_target_revision_sha256'=rev
 AND e.manifest->>'exact_source_head'=tr.manifest->>'head_sha')
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_PROVENANCE_ACTOR_INVALID'; END IF;
 UPDATE public.lf_operation_step_contracts sc SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sc.operation_code=op AND sc.status='ACTIVE'
 AND EXISTS(SELECT 1 FROM jsonb_array_elements(specs) x WHERE x->>'step_id'=sc.step_id AND sc.pass_condition->'phase4_specialist_v1'=x-'failure_codes');
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>9 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CONTRACT_PROVENANCE_COUNT:%',n; END IF;
 UPDATE public.lf_operation_step_judge_bindings sb SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sb.operation_code=op AND sb.status='ACTIVE_ENFORCEMENT'
 AND EXISTS(SELECT 1 FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=sb.operation_code
 AND sc.step_id=sb.step_id AND sc.required_evidence_keys=sb.required_evidence_keys AND sc.updated_by_execution_id=eid);
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>9 THEN RAISE EXCEPTION 'PROFILE_PHASE4_BINDING_PROVENANCE_COUNT:%',n; END IF;
 UPDATE public.lf_operation_judges sj SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sj.operation_code=op AND sj.status='ACTIVE_ENFORCEMENT'
 AND EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings sb WHERE sb.operation_code=sj.operation_code
 AND sb.judge_code=sj.judge_code AND sb.updated_by_execution_id=eid);
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>9 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGE_PROVENANCE_COUNT:%',n; END IF;
 IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(specs) x WHERE NOT EXISTS(
 SELECT 1 FROM public.lf_operation_step_contracts sc JOIN public.lf_operation_step_judge_bindings sb
 ON sb.operation_code=sc.operation_code AND sb.step_id=sc.step_id
 JOIN public.lf_operation_judges sj ON sj.operation_code=sb.operation_code AND sj.judge_code=sb.judge_code
 WHERE sc.operation_code=op AND sc.step_id=x->>'step_id' AND sc.status='ACTIVE'
 AND sb.status='ACTIVE_ENFORCEMENT' AND sj.status='ACTIVE_ENFORCEMENT'
 AND sc.updated_by_execution_id=eid AND sb.updated_by_execution_id=eid AND sj.updated_by_execution_id=eid
 AND sc.required_evidence_keys=sb.required_evidence_keys
 AND sc.pass_condition->'phase4_specialist_v1'=x-'failure_codes'
 AND sj.pass_if->(x->>'assertion')='true'::jsonb
 AND sj.judge_sha=encode(extensions.digest(convert_to(x::text,'UTF8'),'sha256'),'hex')))
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),
    'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256))
    ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_after
 FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 IF foreign_after IS DISTINCT FROM foreign_before THEN RAISE EXCEPTION 'PROFILE_PHASE4_FOREIGN_QUALIFICATION_DRIFT'; END IF;
 PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
 RAISE NOTICE 'PROFILE_PHASE4_CATALOG_REQUALIFIED revision=% qualification=% suite=% structural_only=true',rev,qid,sid;
 -- Publication coordinator must renew each historical direct continuity
 -- grant against this new revision. Never silently amend old grant receipts.
END $catalog$;
)
        or (select count(distinct f->>'path') from jsonb_array_elements(inv) f)<>jsonb_array_length(inv)
        or (v_execution.manifest#>>'{creator_continuity_binding,candidate_tree}' is not null
            and v_execution.manifest#>>'{creator_continuity_binding,candidate_tree}' is distinct from src->>'candidate_tree')
      then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID',
        'repair_reason','REQUEST_EXISTING_GOVERNED_REBIND_OR_SUCCESSOR','retry_allowed',false,'durable',false); end if;
      ctx:=jsonb_build_object('schema_version','LF_CREATOR_STEP_SOURCE_V1','step_id',p_step_id,
        'execution_id',p_execution_id,'repository',src->>'repository','target_path',src->>'target_path',
        'candidate_tree',src->>'candidate_tree','commit_sha',src->>'commit_sha','mode',sp->>'mode');
      supplied:=p_evidence_payload->'snapshot_source';
      if sp->>'mode'='SNAPSHOT_NATIVE_SELECT' then
        refs:=supplied->'source_refs';
        if jsonb_typeof(supplied) is distinct from 'object' or supplied-'source_refs' is distinct from ctx
          or jsonb_typeof(refs) is distinct from 'array' or jsonb_array_length(refs)=0
          or (select count(distinct x->>'path') from jsonb_array_elements(refs) x)<>jsonb_array_length(refs)
          or exists(select 1 from jsonb_array_elements(refs) x where jsonb_typeof(x) is distinct from 'object'
             or not exists(select 1 from jsonb_array_elements(inv) f
               where f->>'path'=x->>'path' and f->>'blob_sha'=x->>'blob_sha'))
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_STEP_SOURCE_MISSING_OR_STALE','retry_allowed',true,'durable',false); end if;
        for grp in select value from jsonb_array_elements(sp->'required_path_groups') loop
          if not exists(select 1 from jsonb_array_elements(refs) x cross join jsonb_array_elements_text(grp) a(prefix)
             where x->>'path'=a.prefix or (right(a.prefix,1)='/' and starts_with(x->>'path',a.prefix)))
          then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_STEP_SOURCE_GROUP_MISSING',
            'missing_path_group',grp,'retry_allowed',true,'durable',false); end if;
        end loop;
        ctx:=ctx||jsonb_build_object('source_refs',refs);
      elsif supplied is not null and supplied is distinct from ctx then
        return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_SOURCE_STALE_OR_INVALID','retry_allowed',false,'durable',false);
      end if;
      if sp->>'mode'='FROZEN_INVENTORY_AND_CORE' then
        core:=p_evidence_payload->'snapshot_core';
        if jsonb_typeof(core) is distinct from 'object' then
          return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_CORE_REQUIRED','retry_allowed',true,'durable',false); end if;
        foreach p in array array['manifest.json','schemas/output.schema.json'] loop
          if jsonb_typeof(core->p) is distinct from 'string' or not exists(
            select 1 from jsonb_array_elements(inv) f where f->>'path'=p and f->>'blob_sha'=
            encode(extensions.digest(convert_to('blob '||octet_length(convert_to(core->>p,'UTF8'))::text,'UTF8')||
            decode('00','hex')||convert_to(core->>p,'UTF8'),'sha1'),'hex'))
          then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_CORE_BLOB_MISMATCH','path',p,'retry_allowed',true,'durable',false); end if;
        end loop;
      end if;
      if sp->>'mode' in ('AUTHORIZED_WRITE_FROM_SNAPSHOT','INDEPENDENT_POSTWRITE_READBACK') then
        refs:=case when p_step_id='github_write' then p_evidence_payload->'written_files' else p_evidence_payload->'readback_files' end;
        if jsonb_typeof(refs) is distinct from 'array' or jsonb_array_length(refs)<>jsonb_array_length(inv)
          or (select count(distinct x->>'path') from jsonb_array_elements(refs) x)<>jsonb_array_length(inv)
          or exists(select 1 from jsonb_array_elements(inv) f where not exists(
            select 1 from jsonb_array_elements(refs) x where x->>'path'=src->>'target_path'||'/'||(f->>'path')
              and x->>'file_sha'=f->>'blob_sha'))
        then return jsonb_build_object('outcome','BLOCKED','code','CREATOR_SNAPSHOT_PUBLICATION_INVENTORY_MISMATCH','durable',false); end if;
      end if;
      p_evidence_payload:=p_evidence_payload||jsonb_build_object('snapshot_source',ctx);
    end;
  end if;

  -- Nine Creator mini-judges: server-derived facts, exact existing evidence,
  -- native findings explicitly not independent. Do not promote caller flags.
  if p_step_id in ('completeness','compatibility','rubric','sandbox','manifest','rule_trace',
                   'partial_scope_guard','evidence_log','report_output') then
    declare
      d jsonb; src jsonb; q jsonb; inv jsonb; pack160 jsonb; m jsonb; s jsonb;
      prior jsonb; threshold jsonb; tasks jsonb; plan_rows jsonb; refs jsonb;
      needed text[]; reason text; assertion text; score numeric; max_score numeric;
      gate_key text;
    begin
      gate_key:=case p_step_id
        when 'completeness' then 'output_completeness'
        when 'compatibility' then 'compatibility_checked'
        when 'rubric' then 'rubric_result'
        when 'sandbox' then 'sandbox_result'
        when 'manifest' then 'manifest_present'
        when 'rule_trace' then 'trace_present'
        when 'partial_scope_guard' then 'no_partial_scope_bypass_or_blocked_scope_bypass_attempt'
        when 'evidence_log' then 'lf_eventos_if_available_and_no_scope_bypass'
        when 'report_output' then 'act0046_report_or_execution_summary_with_scope_bypass_status' end;
      q:=p_evidence_payload->gate_key;
      select evidence_payload->'design_complete' into d from public.lf_operation_execution_steps
        where execution_id=p_execution_id and step_id='canonical_design' and status='STEP_CLEAN_PASS';
      src:=d->'candidate_source_ref'; inv:=d->'files';
      if jsonb_typeof(q) is distinct from 'object' or jsonb_typeof(src) is distinct from 'object'
         or jsonb_typeof(inv) is distinct from 'array' or jsonb_array_length(inv)=0
         or src->>'repository' is distinct from v_execution.target_repo
         or src->>'target_path' is distinct from v_execution.target_path
         or coalesce(src->>'candidate_tree','') !~ '^[0-9a-f]{40}$'
         or coalesce(src->>'commit_sha','') !~ '^[0-9a-f]{40}$'
         or q->>'candidate_tree' is distinct from src->>'candidate_tree'
         or q->>'commit_sha' is distinct from src->>'commit_sha'
         or d->>'candidate_tree' is distinct from src->>'candidate_tree'
         or (select count(distinct f->>'path') from jsonb_array_elements(inv) f)<>jsonb_array_length(inv)
         or exists(select 1 from jsonb_array_elements(inv) f where coalesce(f->>'path','')=''
                   or coalesce(f->>'blob_sha','') !~ '^[0-9a-f]{40}$')
      then reason:='PHASE4_CANDIDATE_BINDING_INVALID';
      elsif p_step_id in ('completeness','manifest') then
        -- Exact manifest bytes, canonical required/selected file inventory and
        -- actual output schema. A declared count or true flag cannot pass.
        if jsonb_typeof(q->'manifest_content') is distinct from 'string'
           or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='manifest.json'
            and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
             octet_length(convert_to(q->>'manifest_content','UTF8'))::text,'UTF8')||decode('00','hex')||
             convert_to(q->>'manifest_content','UTF8'),'sha1'),'hex'))
        then reason:='PHASE4_MANIFEST_BLOB_MISMATCH';
        else
          m:=(q->>'manifest_content')::jsonb;
          select evidence_payload into pack160 from public.lf_operation_execution_steps
            where execution_id=p_execution_id and step_id='operational_evidence_pack_check' and status='STEP_CLEAN_PASS';
          if jsonb_typeof(m) is distinct from 'object' or jsonb_typeof(m->'required_files') is distinct from 'array'
             or jsonb_array_length(m->'required_files')=0 or
             (select count(distinct f#>>'{}') from jsonb_array_elements(m->'required_files') f)<>jsonb_array_length(m->'required_files')
             or exists(select 1 from jsonb_array_elements(m->'required_files') f where jsonb_typeof(f)<>'string'
                  or not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f#>>'{}'))
             or m->>'operation' is distinct from 'CREACION_PERFIL_LF' or m->>'document_status' is distinct from 'CANDIDATO'
             or m->>'operational_status' is distinct from 'READ_ONLY' or m->>'runtime' is distinct from 'NO_HABILITADO'
             or m->>'automatic_impact' is distinct from 'BLOQUEADO' or nullif(btrim(m->>'profile_pack_id'),'') is null
             or q->>'profile_pack_id' is distinct from m->>'profile_pack_id'
             or not (m->'required_files' @> '["SKILL.md","README.md","contracts/main_contract.md","schemas/output.schema.json","judges/score_rubric.md","judges/mini_judge.md","evals/eval_matrix.json","handoffs/to_quality_pack.handoff.json","examples/good_output.json","examples/bad_output.json","manifest.json"]'::jsonb)
             or jsonb_typeof(pack160->'required_files') is distinct from 'array'
             or jsonb_typeof(pack160->'selected_optional_files') is distinct from 'array'
             or exists(select 1 from jsonb_array_elements(pack160->'required_files') f
                 where not (m->'required_files' ? coalesce(f->>'path',f#>>'{}'))
                    or not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
             or exists(select 1 from jsonb_array_elements(pack160->'selected_optional_files') f
                 where not exists(select 1 from jsonb_array_elements(inv) i
                       where i->>'path'=coalesce(f->>'path',f#>>'{}')
                         and (jsonb_typeof(f)='string' or i->>'blob_sha'=f->>'blob_sha')))
          then reason:='PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH';
          elsif p_step_id='completeness' then
            if q->'required_files' is distinct from to_jsonb(jsonb_array_length(m->'required_files'))
               or q->'present_files' is distinct from to_jsonb(jsonb_array_length(inv))
               or jsonb_typeof(q->'schema_content') is distinct from 'string'
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'path'='schemas/output.schema.json'
                 and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(q->>'schema_content','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(q->>'schema_content','UTF8'),'sha1'),'hex'))
            then reason:='PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH';
            else
              s:=(q->>'schema_content')::jsonb;
              if s->>'type' is distinct from 'object' or s->'additionalProperties' is distinct from 'false'::jsonb
                 or jsonb_typeof(s->'required') is distinct from 'array' or jsonb_array_length(s->'required')=0
                 or jsonb_typeof(s->'properties') is distinct from 'object'
                 or q->'required_output_fields' is distinct from s->'required'
                 or exists(select 1 from jsonb_array_elements(s->'required') f
                      where jsonb_typeof(f)<>'string' or not (s->'properties' ? (f#>>'{}')))
              then reason:='PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH';
              else assertion:='PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND'; end if;
            end if;
          elsif q->'file_count' is distinct from to_jsonb(jsonb_array_length(inv))
             or q->>'sha256' is distinct from encode(extensions.digest(convert_to(q->>'manifest_content','UTF8'),'sha256'),'hex')
             or q->>'runtime' is distinct from m->>'runtime' or q->>'automatic_impact' is distinct from m->>'automatic_impact'
          then reason:='PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH';
          else assertion:='PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND'; end if;
        end if;
      elsif p_step_id in ('compatibility','rubric','rule_trace') then
        -- The remote checkpoint is an actual readback of same-context native
        -- findings, not a semantic attestation. Require all tasks for this
        -- gate, not a hand-selected subset or a generic PASS.
        if coalesce(q->>'native_plan_sha256','') !~ '^[0-9a-f]{64}$'
           or v_execution.checkpoint_payload->>'schema_version' is distinct from 'LF_CREATOR_PHASE4_DIAGNOSTIC_CHECKPOINT_V1'
           or v_execution.checkpoint_payload->>'execution_id' is distinct from p_execution_id
           or v_execution.checkpoint_payload->>'candidate_tree' is distinct from src->>'candidate_tree'
           or v_execution.checkpoint_payload->>'commit_sha' is distinct from src->>'commit_sha'
           or jsonb_typeof(q->'native_task_ids') is distinct from 'array' or jsonb_array_length(q->'native_task_ids')=0
           or jsonb_typeof(v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256']) is distinct from 'array'
        then reason:='PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE';
        else
          plan_rows:=v_execution.checkpoint_payload #> array['plans',q->>'native_plan_sha256'];
          select coalesce(jsonb_agg(r order by r->>'task_id'),'[]'::jsonb) into tasks
            from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(b->'rows') r
            where starts_with(r->>'task_id',p_step_id||'.');
          if jsonb_array_length(tasks)=0 or jsonb_array_length(tasks)<>jsonb_array_length(q->'native_task_ids')
             or (select count(distinct r->>'task_id') from jsonb_array_elements(tasks) r)<>jsonb_array_length(tasks)
             or exists(select 1 from jsonb_array_elements(tasks) r where not exists(
               select 1 from jsonb_array_elements(plan_rows) b cross join lateral jsonb_array_elements(
                 case when jsonb_typeof(b->'tasks')='array' then b->'tasks' else '[]'::jsonb end) t
               where t->>'task_id'=r->>'task_id' and t->>'gate'=p_step_id
                 and t->>'observation_sha256'=r->>'observation_sha256'
                 and length(btrim(coalesce(t->>'criterion','')))>=20
                 and jsonb_typeof(t->'source_refs')='array'
                 and jsonb_array_length(case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end)>=2
                 and not exists(select 1 from jsonb_array_elements(
                   case when jsonb_typeof(t->'source_refs')='array' then t->'source_refs' else '[]'::jsonb end) f
                   where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha'))))
             or (select count(distinct r#>>'{}') from jsonb_array_elements(q->'native_task_ids') r)<>jsonb_array_length(q->'native_task_ids')
             or exists(select 1 from jsonb_array_elements(tasks) r where
                not (q->'native_task_ids' ? (r->>'task_id')) or r->>'decision' is distinct from 'SUPPORTED'
                or coalesce(r->>'observation_sha256','') !~ '^[0-9a-f]{64}$' or length(btrim(coalesce(r->>'finding','')))<20)
          then reason:='PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED';
          elsif p_step_id='compatibility' then
            select evidence_payload into prior from public.lf_operation_execution_steps
               where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
            if q->>'repository' is distinct from prior->>'repo' or q->>'target_path' is distinct from prior->>'package_root'
               or q->>'template_code' is distinct from prior->>'template_code'
               or q->>'runtime' is distinct from 'NO_HABILITADO' or q->>'automatic_impact' is distinct from 'BLOQUEADO'
               or not (q->'native_task_ids' @> '["compatibility.authority","compatibility.contract","compatibility.consumer"]'::jsonb)
            then reason:='PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND'; end if;
          elsif p_step_id='rubric' then
            select evidence_payload #> '{judges_have_fail_if_thresholds_and_overrides,quality_threshold}' into threshold
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='judge_depth_validation' and status='STEP_CLEAN_PASS';
            if jsonb_typeof(threshold) is distinct from 'object' or q->'quality_threshold' is distinct from threshold
               or q->'critical_findings' is distinct from '[]'::jsonb
               or jsonb_typeof(q->'criterion_results') is distinct from 'array' or jsonb_array_length(q->'criterion_results')=0
               or jsonb_array_length(q->'criterion_results')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'criterion_results') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'criterion_results') r where
                    not (q->'native_task_ids' ? (r->>'task_id')) or r->>'verdict' is distinct from 'SUPPORTED')
            then reason:='PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH';
            elsif threshold->>'kind'='NUMERIC' then
              if exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where jsonb_typeof(r->'score') is distinct from 'number' or jsonb_typeof(r->'scale_max') is distinct from 'number')
              then reason:='PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED';
              elsif exists(select 1 from jsonb_array_elements(q->'criterion_results') r
                 where (r->>'score')::numeric<0 or (r->>'scale_max')::numeric<=0 or (r->>'score')::numeric>(r->>'scale_max')::numeric)
              then reason:='PHASE4_RUBRIC_SCORE_RANGE_INVALID';
              else
                select sum((r->>'score')::numeric),sum((r->>'scale_max')::numeric) into score,max_score
                  from jsonb_array_elements(q->'criterion_results') r;
                if max_score is distinct from (threshold->>'scale_max')::numeric
                   or score<(threshold->>'pass_min')::numeric or q->'total' is distinct from to_jsonb(score)
                then reason:='PHASE4_RUBRIC_THRESHOLD_NOT_MET';
                else assertion:='PHASE4_RUBRIC_THRESHOLD_AND_SCORES_RECOMPUTED'; end if;
              end if;
            elsif threshold->>'kind'='VERDICT_SET' and jsonb_typeof(threshold->'accepted_verdicts')='array'
               and (threshold->'accepted_verdicts' ? (q->>'verdict')) then
              assertion:='PHASE4_RUBRIC_ACCEPTED_VERDICT_AND_FINDINGS_BOUND';
            else reason:='PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED'; end if;
          else
            select evidence_payload->'research_to_rules_matrix_present' into prior
              from public.lf_operation_execution_steps where execution_id=p_execution_id and step_id='research_to_rules_matrix' and status='STEP_CLEAN_PASS';
            if q->>'research_source_blob' is distinct from prior->>'source_blob'
               or nullif(btrim(prior->>'source_text'),'') is null
               or not exists(select 1 from jsonb_array_elements(inv) f where f->>'blob_sha'=prior->>'source_blob'
                  and f->>'blob_sha'=encode(extensions.digest(convert_to('blob '||
                  octet_length(convert_to(prior->>'source_text','UTF8'))::text,'UTF8')||decode('00','hex')||
                  convert_to(prior->>'source_text','UTF8'),'sha1'),'hex'))
               or jsonb_typeof(q->'rules') is distinct from 'array' or jsonb_array_length(q->'rules')<>jsonb_array_length(tasks)
               or (select count(distinct r->>'task_id') from jsonb_array_elements(q->'rules') r)<>jsonb_array_length(tasks)
               or exists(select 1 from jsonb_array_elements(q->'rules') r where
                  not (q->'native_task_ids' ? (r->>'task_id')) or length(btrim(coalesce(r->>'source_excerpt','')))<12
                  or strpos(prior->>'source_text',r->>'source_excerpt')=0
                  or jsonb_typeof(r->'file_refs') is distinct from 'array'
                  or jsonb_array_length(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end)=0
                  or exists(select 1 from jsonb_array_elements(case when jsonb_typeof(r->'file_refs')='array' then r->'file_refs' else '[]'::jsonb end) f
                    where not exists(select 1 from jsonb_array_elements(inv) i where i->>'path'=f->>'path' and i->>'blob_sha'=f->>'blob_sha')))
            then reason:='PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH';
            else assertion:='PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND'; end if;
          end if;
        end if;
      elsif p_step_id='sandbox' then
        -- Reuse actual exact-revision case results from step 200, not a
        -- planned test, a structural validator PASS, or another run.
        select evidence_payload->'evals_are_executable_with_expected_result' into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='evals_depth_validation' and status='STEP_CLEAN_PASS';
        if prior->>'candidate_revision' is distinct from src->>'candidate_tree'
           or q->>'execution_mode' is distinct from 'REUSE_STEP200_OBSERVED_CASES'
           or q->>'evidence_ceiling' is distinct from 'NATIVE_SAME_CONTEXT_NOT_INDEPENDENT'
           or jsonb_typeof(prior->'case_results') is distinct from 'array' or jsonb_array_length(prior->'case_results')=0
           or jsonb_typeof(q->'case_refs') is distinct from 'array'
           or jsonb_array_length(q->'case_refs')<>jsonb_array_length(prior->'case_results')
           or (select count(distinct r->>'id') from jsonb_array_elements(q->'case_refs') r)<>jsonb_array_length(q->'case_refs')
           or exists(select 1 from jsonb_array_elements(prior->'case_results') p
               where not exists(select 1 from jsonb_array_elements(q->'case_refs') r
                 where r->>'id'=p->>'id' and r->>'run_ref'=p->>'run_ref' and r->>'raw_sha256'=p->>'raw_sha256'
                   and coalesce(r->>'run_ref','')<>'' and coalesce(r->>'raw_sha256','') ~ '^[0-9a-f]{64}$'
                   and p->>'observed_status'=p->>'expected_status'
                   and p->>'raw_sha256'=encode(extensions.digest(convert_to((p->'raw_output')::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND';
        else assertion:='PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED'; end if;
      elsif p_step_id='partial_scope_guard' then
        -- No caller flag can override the actual governed target and ledger.
        select evidence_payload into prior from public.lf_operation_execution_steps
          where execution_id=p_execution_id and step_id='destination_validate' and status='STEP_CLEAN_PASS';
        if q->>'scope' is distinct from 'PROFILE_PACK_ONLY'
           or q->>'target_path' is distinct from v_execution.target_path
           or prior->>'package_root' is distinct from v_execution.target_path
           or v_execution.target_path !~ '^profiles/[a-z0-9][a-z0-9_-]*$'
           or v_execution.manifest->'runtime_enabled' is distinct from 'false'::jsonb
           or v_execution.manifest->'production_authorized' is distinct from 'false'::jsonb
           or v_execution.manifest->'promotion_authorized' is distinct from 'false'::jsonb
           or exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
                        and e.step_id in ('github_write','github_readback') and e.status='STEP_CLEAN_PASS')
           or exists(select 1 from jsonb_array_elements(inv) f where f->>'path' ~ '(^|/)([.][.]?|[.]git)(/|$)' or f->>'path' ~ '^/')
        then reason:='PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH';
        else assertion:='PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND'; end if;
      else
        -- Optional log/report steps, when executed, must point to actual
        -- ledger rows and exact payload digests, never an invented summary.
        needed:=case when p_step_id='evidence_log' then array['github_write','github_readback']
             else array['github_readback','contract_judge','close'] end;
        refs:=q->'receipt_refs';
        if q->>'claim_ceiling' is distinct from 'CANDIDATE_SOURCE_ONLY_NO_OFFICIALIZATION'
           or jsonb_typeof(refs) is distinct from 'array' or jsonb_array_length(refs)<>cardinality(needed)
           or (select count(distinct r->>'step_id') from jsonb_array_elements(refs) r)<>cardinality(needed)
           or exists(select 1 from unnest(needed) k where not exists(
             select 1 from public.lf_operation_execution_steps e join lateral jsonb_array_elements(refs) r
               on r->>'step_id'=e.step_id
             where e.execution_id=p_execution_id and e.step_id=k and e.status='STEP_CLEAN_PASS'
               and r->>'evidence_ref'=e.evidence_ref
               and r->>'payload_sha256'=encode(extensions.digest(convert_to(e.evidence_payload::text,'UTF8'),'sha256'),'hex')))
        then reason:='PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND';
        else assertion:=case when p_step_id='evidence_log' then 'PHASE4_EVIDENCE_LOG_LEDGER_BOUND'
                       else 'PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND' end; end if;
      end if;
      if reason is not null or assertion is null then
        return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
           'repair_reason',coalesce(reason,'PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED'),'retry_allowed',true,
           'durable',false);
      end if;
      -- The rubric has two legal branches; the same catalogue assertion is
      -- derived only after one of the concrete branch checks has passed.
      if p_step_id='rubric' then assertion:='PHASE4_RUBRIC_ACCEPTANCE_BOUND'; end if;
      -- Legacy registry generic flags are now derived only after the specific
      -- server checks. Preserve the exact specialist assertion in the ledger.
      v_native_assertions:=jsonb_build_array('pass_condition_met','step_contract_present',
             'generic_payload_rejected','required_evidence_keys_present',assertion);
    exception when data_exception then
      return jsonb_build_object('outcome','BLOCKED','code',v_contract.blocking_code,
          'repair_reason','PHASE4_EVIDENCE_SHAPE_INVALID','retry_allowed',true,'durable',false);
    end;
  end if;
  -- Delegate order, canonical judge result and persistence to the existing core.$patch$;
 -- The existing close sets CONTROLLED_READ_ONLY_PASS before optional report.
 -- Permit only this report through the same recorder/core, never reopen or
 -- alter the lifecycle of any other operation.
 original:=replace(original,marker,patch);
 marker:=$state$  if v_execution.status <> 'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;$state$;
 IF (length(original)-length(replace(original,marker,'')))/length(marker)<>1
 THEN RAISE EXCEPTION 'PROFILE_REPORT_STATUS_ANCHOR_NOT_UNIQUE'; END IF;
 patch:=$state$  if v_execution.status <> 'IN_PROGRESS' and not (
    p_step_id='report_output' and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status); end if;$state$;
 core_original:=pg_get_functiondef('public.lf_record_operation_step_core_v1(text,text,text,jsonb,text,text,text,text,text,text,jsonb,boolean,text)'::regprocedure);
 IF encode(extensions.digest(convert_to(core_original,'UTF8'),'sha256'),'hex') IS DISTINCT FROM
 'c20723d984d66fdcf08bdd658cd3678115a4a1f864e9f7bcb3c1ed22d55a60ad'
 THEN RAISE EXCEPTION 'PROFILE_REPORT_CORE_PREIMAGE_DRIFT'; END IF;
 core_marker:=$core$  if v_execution.status<>'IN_PROGRESS' then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;$core$;
 IF (length(core_original)-length(replace(core_original,core_marker,'')))/length(core_marker)<>1
 THEN RAISE EXCEPTION 'PROFILE_REPORT_CORE_ANCHOR_NOT_UNIQUE'; END IF;
 core_patch:=$core$  if v_execution.status<>'IN_PROGRESS' and not (
    v_execution.operation_code='CREACION_PERFIL_LF' and p_expected_operation_code='CREACION_PERFIL_LF'
    and p_recorder_name='lf_record_creacion_perfil_step_v1' and p_step_id='report_output'
    and p_close_on_report_output is false and v_execution.status='CONTROLLED_READ_ONLY_PASS'
    and exists(select 1 from public.lf_operation_execution_steps e where e.execution_id=p_execution_id
      and e.step_id='close' and e.status='STEP_CLEAN_PASS')
  ) then return jsonb_build_object('outcome','BLOCKED','code','EXECUTION_NOT_IN_PROGRESS','status',v_execution.status,'durable',false); end if;$core$;
 EXECUTE replace(original,marker,patch);
 EXECUTE replace(core_original,core_marker,core_patch);
END $guard$;


-- Atomic catalogue reconciliation, using the existing qualification runner.
-- No invented suite result, no manual qualification receipt, no disabled
-- provenance guard and no change to other operation definitions.
DO $catalog$
DECLARE
 op constant text:='CREACION_PERFIL_LF';
 old_rev constant text:='a7d0c2060933df7e5f13467ae846923e04d87842ce2f85a2a55620a06f6e0300';
 old_fp constant text:='ea6de23129000bcb2df9172dffb6cac51f1c6fd2c7d06326edabf0392a3008e9';
 specs constant jsonb:=$specs$[{"step_id":"completeness","assertion":"PHASE4_REQUIRED_FILES_AND_SCHEMA_BOUND","fields":["candidate_tree","commit_sha","manifest_content","schema_content","required_files","present_files","required_output_fields","profile_pack_id"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_MANIFEST_BLOB_MISMATCH","PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH","PHASE4_COMPLETENESS_SCHEMA_OR_COUNT_MISMATCH","PHASE4_COMPLETENESS_OUTPUT_FIELDS_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Match exact manifest and schema Git blobs to step 150; reconcile all required and selected optional artifacts from step 160; derive counts and schema fields, not caller flags."},{"step_id":"compatibility","assertion":"PHASE4_DESTINATION_AND_NATIVE_COMPATIBILITY_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","repository","target_path","template_code","runtime","automatic_impact"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_COMPATIBILITY_AUTHORITY_OR_COVERAGE_MISMATCH"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Reconcile destination step 70 and exact remote native findings for authority, contract and consumer. No missing or unresolved material tasks. No independent semantic claim."},{"step_id":"rubric","assertion":"PHASE4_RUBRIC_ACCEPTANCE_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","quality_threshold","critical_findings","criterion_results"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_RUBRIC_THRESHOLD_OR_CRITERIA_MISMATCH","PHASE4_RUBRIC_NUMERIC_SCORE_REQUIRED","PHASE4_RUBRIC_SCORE_RANGE_INVALID","PHASE4_RUBRIC_THRESHOLD_NOT_MET","PHASE4_RUBRIC_VERDICT_NOT_ACCEPTED"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Use exact step 210 threshold, per-criterion source-bound findings, recompute numeric total and maximum or check allowed categorical verdict; no critical findings."},{"step_id":"sandbox","assertion":"PHASE4_SANDBOX_OBSERVED_CASE_RECEIPTS_REUSED","fields":["candidate_tree","commit_sha","execution_mode","evidence_ceiling","case_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_SANDBOX_OBSERVED_CASES_NOT_BOUND"],"mode":"DETERMINISTIC_RECEIPT_REUSE","guidance":"Reconcile all observed cases from step 200 on the same frozen revision, matching case ID, run reference, expected/observed status and RAW SHA256. No plan-only or independent sandbox claim."},{"step_id":"manifest","assertion":"PHASE4_MANIFEST_IDENTITY_AND_INVENTORY_BOUND","fields":["candidate_tree","commit_sha","manifest_content","profile_pack_id","file_count","sha256","runtime","automatic_impact"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_MANIFEST_BLOB_MISMATCH","PHASE4_MANIFEST_INVENTORY_OR_SCOPE_MISMATCH","PHASE4_MANIFEST_DIGEST_OR_COUNT_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Hash exact manifest bytes, reconcile step 150/160 inventory, candidate identity and read-only/no automatic impact states."},{"step_id":"rule_trace","assertion":"PHASE4_RULE_SOURCE_AND_FILE_REFS_BOUND","fields":["candidate_tree","commit_sha","native_plan_sha256","native_task_ids","research_source_blob","rules"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_NATIVE_CHECKPOINT_MISSING_OR_STALE","PHASE4_NATIVE_FINDINGS_INCOMPLETE_OR_UNRESOLVED","PHASE4_RULE_TRACE_SOURCE_OR_COVERAGE_MISMATCH"],"mode":"HYBRID_NATIVE_SAME_CONTEXT","guidance":"Bind each declared material rule to actual step 130 source excerpt and exact candidate file blobs plus remote native findings. No independent semantic or exhaustive coverage claim."},{"step_id":"partial_scope_guard","assertion":"PHASE4_TARGET_SCOPE_AND_PREWRITE_LEDGER_BOUND","fields":["candidate_tree","commit_sha","scope","target_path"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_SCOPE_OR_PREWRITE_EFFECT_MISMATCH"],"mode":"DETERMINISTIC","guidance":"Check exact target path, destination ledger, prewrite state, no runtime/production/promotion authority and no write/readback PASS. No effect authorization."},{"step_id":"evidence_log","assertion":"PHASE4_EVIDENCE_LOG_LEDGER_BOUND","fields":["candidate_tree","commit_sha","claim_ceiling","receipt_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND"],"mode":"DETERMINISTIC_OPTIONAL","guidance":"When applicable, verify actual github_write and github_readback ledger evidence_ref and canonical JSONB SHA256. Does not create lf_eventos or authorize effects."},{"step_id":"report_output","assertion":"PHASE4_REPORT_CANDIDATE_CLOSURE_LEDGER_BOUND","fields":["candidate_tree","commit_sha","claim_ceiling","receipt_refs"],"failure_codes":["PHASE4_CANDIDATE_BINDING_INVALID","PHASE4_EVIDENCE_SHAPE_INVALID","PHASE4_SPECIFIC_EVIDENCE_NOT_VALIDATED","PHASE4_TERMINAL_LEDGER_RECEIPTS_NOT_BOUND"],"mode":"DETERMINISTIC_OPTIONAL","guidance":"When applicable, verify github_readback, contract_judge and close receipts with canonical JSONB SHA256. Preserve CONTROLLED_READ_ONLY_PASS; no officialization or re-opening."}]$specs$::jsonb;
 tr public.lf_operation_execution%rowtype; p jsonb; c public.lf_operation_step_contracts%rowtype;
 b public.lf_operation_step_judge_bindings%rowtype; j public.lf_operation_judges%rowtype;
 n int; rev text; fp text; eid text; result jsonb; qid uuid; sid uuid;
 foreign_before jsonb; foreign_after jsonb;
 generic_pass constant jsonb:='{"pass_condition_met":true,"step_contract_present":true,"generic_payload_rejected":true,"required_evidence_keys_present":true}';
 generic_fail constant jsonb:='{"scope_bypass":true,"generic_payload":true,"step_contract_missing":true,"required_evidence_missing":true,"invented_source_or_destination":true}';
BEGIN
 SELECT * INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_repo='cristhianlujan/claude-persona-lf-patch'
 AND e.target_code ~ '^[0-9]{14}_lf_profile_creation_phase4_judges_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id') FOR UPDATE;
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID'
 OR coalesce(tr.manifest->>'head_sha','') !~ '^[0-9a-f]{40}$'
 OR public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM old_rev
 OR public.lf_required_test_suite_fingerprint_v1('OPERATION',op) IS DISTINCT FROM old_fp
 OR public.lf_qualification_current_v1('OPERATION',op,old_rev) IS NOT TRUE
 OR jsonb_array_length(specs)<>9
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_PREIMAGE_OR_AUTHORITY_DRIFT'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),
    'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256))
    ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_before
 FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 FOR p IN SELECT value FROM jsonb_array_elements(specs) LOOP
   SELECT * INTO STRICT c FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=op AND sc.step_id=p->>'step_id' AND sc.status='ACTIVE' FOR UPDATE;
   SELECT * INTO STRICT b FROM public.lf_operation_step_judge_bindings sb WHERE sb.operation_code=op AND sb.step_id=c.step_id AND sb.status='ACTIVE_ENFORCEMENT' FOR UPDATE;
   SELECT * INTO STRICT j FROM public.lf_operation_judges sj WHERE sj.operation_code=op AND sj.judge_code=b.judge_code AND sj.status='ACTIVE_ENFORCEMENT' FOR UPDATE;
   IF b.required_evidence_keys IS DISTINCT FROM c.required_evidence_keys
      OR j.pass_if IS DISTINCT FROM generic_pass OR j.fail_if IS DISTINCT FROM generic_fail
      OR j.judge_sha IS DISTINCT FROM c.contract_code
      OR c.pass_condition ? 'phase4_specialist_v1'
      OR strpos(pg_get_functiondef('public.lf_record_creacion_perfil_step_v1(text,text,text,jsonb,text)'::regprocedure),p->>'assertion')=0
   THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_ROW_DRIFT:%',c.step_id; END IF;
   UPDATE public.lf_operation_step_contracts sc SET
      pass_condition=c.pass_condition||jsonb_build_object('phase4_specialist_v1',p-'failure_codes'),
      block_condition=c.block_condition||jsonb_build_object('phase4_specialist_failure_codes',p->'failure_codes'),
      updated_at=clock_timestamp()
   WHERE sc.operation_code=op AND sc.step_id=c.step_id AND sc.status='ACTIVE';
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CONTRACT_COUNT:%',c.step_id; END IF;
   UPDATE public.lf_operation_judges sj SET
      pass_if=generic_pass||jsonb_build_object(p->>'assertion',true),
      fail_if=generic_fail||coalesce((select jsonb_object_agg(x,true) from jsonb_array_elements_text(p->'failure_codes') x),'{}'::jsonb),
      judge_sha=encode(extensions.digest(convert_to(p::text,'UTF8'),'sha256'),'hex'),
      updated_at=clock_timestamp()
   WHERE sj.operation_code=op AND sj.judge_code=b.judge_code AND sj.status='ACTIVE_ENFORCEMENT';
   GET DIAGNOSTICS n=ROW_COUNT; IF n<>1 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGE_COUNT:%',c.step_id; END IF;
 END LOOP;
 rev:=public.lf_operation_revision_sha256_v1(op);
 fp:=public.lf_required_test_suite_fingerprint_v1('OPERATION',op);
 IF rev IS DISTINCT FROM '930ae6273604797cfb9255141b414b9438fd87062020c591a3309d0c225fd4e1' OR fp IS DISTINCT FROM old_fp OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT FALSE
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_NEW_REVISION_NOT_EXACT'; END IF;
 eid:='EXEC-PROFILE-PHASE4-REQUAL-TRAIN-'||(tr.manifest->>'train_run_id');
 result:=public.lf_operation_requalification_bootstrap_v1(eid,op,'PROFILE_CREATE',
   encode(extensions.digest(convert_to(eid||rev||fp||tr.execution_id,'UTF8'),'sha256'),'hex'),
   eid,eid,tr.manifest->>'head_sha');
 qid:=(result#>>'{qualification,qualification_id}')::uuid;
 IF result->>'execution_id' IS DISTINCT FROM eid OR result->>'revision_sha256' IS DISTINCT FROM rev
 OR result->>'suite_set_fingerprint' IS DISTINCT FROM fp OR result->>'bootstrap_execution_status' IS DISTINCT FROM 'COMPLETED'
 OR result->'qualification_current' IS DISTINCT FROM 'true'::jsonb OR qid IS NULL
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_REQUALIFICATION_FAILED:%',result; END IF;
 SELECT q.suite_run_ids[1] INTO sid FROM public.lf_qualification_receipts q
 WHERE q.qualification_id=qid AND q.subject_type='OPERATION' AND q.subject_code=op
 AND q.revision_sha256=rev AND q.suite_set_fingerprint=fp AND q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.created_by_execution_id=eid AND q.invalidated_at IS NULL AND cardinality(q.suite_run_ids)=1;
 IF sid IS NULL OR NOT EXISTS(SELECT 1 FROM public.lf_test_suite_runs s
    WHERE s.suite_run_id=sid AND s.execution_id=eid AND s.suite_code='TS-PROFILE-OP-CREATE-V1'
    AND s.status='PASSED' AND s.tests_total=13 AND s.tests_passed=13 AND s.tests_failed=0
    AND s.tests_blocked=0 AND s.tests_review_required=0
    AND s.metadata->>'suite_revision_sha256'=public.lf_test_suite_revision_sha256_v1('TS-PROFILE-OP-CREATE-V1'))
 OR (SELECT count(*) FROM public.lf_test_runs WHERE suite_run_id=sid AND status='PASS')<>13
 OR public.lf_qualification_current_v1('OPERATION',op,rev) IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_REQUALIFICATION_READBACK_FAILED'; END IF;
 -- Same-operation actor, not the DB Train actor, owns the catalogue provenance.
 IF NOT EXISTS(SELECT 1 FROM public.lf_operation_execution e WHERE e.execution_id=eid AND e.operation_code=op
 AND e.target_type='OPERATION' AND e.target_code=op AND e.status='COMPLETED'
 AND e.manifest->>'operation_requalification_bootstrap_only'='true'
 AND e.manifest->>'qualification_target_revision_sha256'=rev
 AND e.manifest->>'exact_source_head'=tr.manifest->>'head_sha')
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_PROVENANCE_ACTOR_INVALID'; END IF;
 UPDATE public.lf_operation_step_contracts sc SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sc.operation_code=op AND sc.status='ACTIVE'
 AND EXISTS(SELECT 1 FROM jsonb_array_elements(specs) x WHERE x->>'step_id'=sc.step_id AND sc.pass_condition->'phase4_specialist_v1'=x-'failure_codes');
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>9 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CONTRACT_PROVENANCE_COUNT:%',n; END IF;
 UPDATE public.lf_operation_step_judge_bindings sb SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sb.operation_code=op AND sb.status='ACTIVE_ENFORCEMENT'
 AND EXISTS(SELECT 1 FROM public.lf_operation_step_contracts sc WHERE sc.operation_code=sb.operation_code
 AND sc.step_id=sb.step_id AND sc.required_evidence_keys=sb.required_evidence_keys AND sc.updated_by_execution_id=eid);
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>9 THEN RAISE EXCEPTION 'PROFILE_PHASE4_BINDING_PROVENANCE_COUNT:%',n; END IF;
 UPDATE public.lf_operation_judges sj SET updated_by_execution_id=eid,updated_at=clock_timestamp()
 WHERE sj.operation_code=op AND sj.status='ACTIVE_ENFORCEMENT'
 AND EXISTS(SELECT 1 FROM public.lf_operation_step_judge_bindings sb WHERE sb.operation_code=sj.operation_code
 AND sb.judge_code=sj.judge_code AND sb.updated_by_execution_id=eid);
 GET DIAGNOSTICS n=ROW_COUNT; IF n<>9 THEN RAISE EXCEPTION 'PROFILE_PHASE4_JUDGE_PROVENANCE_COUNT:%',n; END IF;
 IF public.lf_operation_revision_sha256_v1(op) IS DISTINCT FROM rev
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(specs) x WHERE NOT EXISTS(
 SELECT 1 FROM public.lf_operation_step_contracts sc JOIN public.lf_operation_step_judge_bindings sb
 ON sb.operation_code=sc.operation_code AND sb.step_id=sc.step_id
 JOIN public.lf_operation_judges sj ON sj.operation_code=sb.operation_code AND sj.judge_code=sb.judge_code
 WHERE sc.operation_code=op AND sc.step_id=x->>'step_id' AND sc.status='ACTIVE'
 AND sb.status='ACTIVE_ENFORCEMENT' AND sj.status='ACTIVE_ENFORCEMENT'
 AND sc.updated_by_execution_id=eid AND sb.updated_by_execution_id=eid AND sj.updated_by_execution_id=eid
 AND sc.required_evidence_keys=sb.required_evidence_keys
 AND sc.pass_condition->'phase4_specialist_v1'=x-'failure_codes'
 AND sj.pass_if->(x->>'assertion')='true'::jsonb
 AND sj.judge_sha=encode(extensions.digest(convert_to(x::text,'UTF8'),'sha256'),'hex')))
 THEN RAISE EXCEPTION 'PROFILE_PHASE4_CATALOG_READBACK_FAILED'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('receipt',to_jsonb(q),
    'current',public.lf_qualification_current_v1(q.subject_type,q.subject_code,q.revision_sha256))
    ORDER BY q.qualification_id),'[]'::jsonb) INTO foreign_after
 FROM public.lf_qualification_receipts q WHERE q.lifecycle_state_code='QUAL_QUALIFIED'
 AND q.invalidated_at IS NULL AND NOT(q.subject_type='OPERATION' AND q.subject_code=op);
 IF foreign_after IS DISTINCT FROM foreign_before THEN RAISE EXCEPTION 'PROFILE_PHASE4_FOREIGN_QUALIFICATION_DRIFT'; END IF;
 PERFORM public.lf_operation_execution_qualification_guard_v1(op,clock_timestamp());
 RAISE NOTICE 'PROFILE_PHASE4_CATALOG_REQUALIFIED revision=% qualification=% suite=% structural_only=true',rev,qid,sid;
 -- Publication coordinator must renew each historical direct continuity
 -- grant against this new revision. Never silently amend old grant receipts.
END $catalog$;
