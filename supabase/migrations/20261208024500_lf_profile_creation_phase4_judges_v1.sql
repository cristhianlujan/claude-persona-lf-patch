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
