-- Caller supplies the exact governed execution(s) as text[] in $1.
-- Returns projections only. Empty selection and missing evidence cannot qualify.
with requested as (
  select distinct unnest($1::text[]) as id
), steps as (
  select id, jsonb_object_agg(step_order::text,evidence_payload)
    filter (where status='STEP_PASS_WITH_EVIDENCE') as data
  from requested left join public.lf_operation_execution_steps on execution_id=id
  group by id
), selected as (
  select id, data, entry->>'skill_code' as producer, entry->'result' as result,
    entry#>'{result,selection_receipt}' as selection,
    entry#>'{result,selection_receipt,selection_evidence}' as evidence,
    data#>'{50,profile_output}' as candidate
  from steps left join lateral jsonb_array_elements(
    case when jsonb_typeof(data#>'{40,skill_execution_receipts}')='array'
         then data#>'{40,skill_execution_receipts}' end) entry on true
), resolved as (
  select s.*, i.skill_run_id, i.evidence_ref, i.output,
    case selection->>'selection_mode'
      when 'DETERMINISTIC_INPUT_UNIQUE' then evidence->>'source_revision'
      when 'SEMANTIC_DESCRIPTOR' then (
        select min(x->>'source_revision')
        from jsonb_array_elements(case when jsonb_typeof(evidence->'evidence_refs')='array'
          then evidence->'evidence_refs' end) x
        where x->>'skill_code'=producer
        having count(distinct x->>'source_revision')=1
          and bool_and(coalesce(x->>'source_revision','')<>''))
    end as revision
  from selected s left join public.lf_skill_invocation_v1 i
    on i.parent_execution_id=id and i.skill_run_id=result->>'skill_run_id'
    and i.skill_code=producer and i.profile_code=data#>>'{0,profile_code}'
    and i.status='COMPLETED'
), scope as (
  select array_agg(distinct regla order by regla) as rules
  from plataforma.nucleo_aplicaciones a join plataforma.nucleo_reglas n on n.codigo=a.regla
  where a.nodo=any($2::text[]) and n.estado='VIGENTE'
)
select candidate, id, producer, revision, skill_run_id, evidence_ref,
  data#>>'{0,profile_code}' as profile, data#>>'{10,action}' as action,
  data#>>'{50,candidate_digest}' as candidate_digest,
  candidate->>'status' as decision,
  coalesce(selection->>'execution_id'=id and selection->>'skill_code'=producer
    and selection->>'selection_mode'=result->>'selection_mode'
    and result->>'status'='COMPLETED' and output=result->'output'
    and evidence_ref=result->>'evidence_ref'
    and evidence_ref='SKILLRUN:'||skill_run_id||':'||encode(sha256(convert_to(output::text,'UTF8')),'hex')
    and nullif(revision,'') is not null and position(skill_run_id in candidate::text)>0
    and data#>>'{50,candidate_digest}'='sha256:'||encode(sha256(convert_to(candidate::text,'UTF8')),'hex')
    and nullif(data#>>'{10,action}','') is not null, false) as linked,
  rules, reg.schema_version, reg.registry_sha256,
  output as skill_output
from resolved cross join scope
left join private.lf_typed_evidence_schema_registry_v3 reg
  on reg.schema_version=output->>'evidence_schema_version' and reg.active
order by id,producer
