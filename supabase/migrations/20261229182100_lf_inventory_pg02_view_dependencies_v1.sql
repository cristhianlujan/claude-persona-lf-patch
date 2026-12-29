-- PG02: resolve active relation identities once for VIEW rewrite dependencies.
-- Preserve FK, trigger, policy and index refresh, conflict updates and deactivation.
create or replace function inventory.fn_refresh_dependencies_exact_v1()
returns jsonb
language plpgsql
security invoker
set search_path=inventory,pg_catalog
as $$
declare v_start timestamptz:=clock_timestamp();
begin
  insert into inventory.dependencies(dependency_key,source_object_id,target_object_id,target_ref,relation_type,evidence_type,evidence,confidence,source_system,metadata,last_verified_at,active)
  select 'FK|'||con.oid,src.object_id,tgt.object_id,tgt.object_ref,'FK_TO','PG_CONSTRAINT',
    pg_get_constraintdef(con.oid,true),1.0,'SUPABASE_PG_CATALOG',
    jsonb_build_object('constraint_name',con.conname,'constraint_oid',con.oid),v_start,true
  from pg_constraint con
  join pg_class sc on sc.oid=con.conrelid join pg_namespace sn on sn.oid=sc.relnamespace
  join pg_class tc on tc.oid=con.confrelid join pg_namespace tn on tn.oid=tc.relnamespace
  join inventory.objects src on src.object_ref='db://'||sn.nspname||'.'||sc.relname and src.active
  join inventory.objects tgt on tgt.object_ref='db://'||tn.nspname||'.'||tc.relname and tgt.active
  where con.contype='f'
  on conflict(dependency_key) do update set
    source_object_id=excluded.source_object_id,target_object_id=excluded.target_object_id,target_ref=excluded.target_ref,
    relation_type=excluded.relation_type,evidence_type=excluded.evidence_type,evidence=excluded.evidence,
    confidence=excluded.confidence,source_system=excluded.source_system,metadata=excluded.metadata,
    last_verified_at=excluded.last_verified_at,active=true;

  with rel as materialized (
    select c.oid,c.relkind,o.object_id,o.object_ref
    from pg_class c
    join pg_namespace n on n.oid=c.relnamespace
    join inventory.objects o on o.object_ref='db://'||n.nspname||'.'||c.relname and o.active
    where c.relkind in ('r','p','v','m')
  )
  insert into inventory.dependencies(dependency_key,source_object_id,target_object_id,target_ref,relation_type,evidence_type,evidence,confidence,source_system,metadata,last_verified_at,active)
  select distinct 'VIEW|'||v.oid||'|'||ref.oid,v.object_id,ref.object_id,ref.object_ref,'READS_FROM','PG_REWRITE_DEPENDENCY',
    'PostgreSQL rewrite dependency',1.0,'SUPABASE_PG_CATALOG',
    jsonb_build_object('view_oid',v.oid,'target_oid',ref.oid),v_start,true
  from pg_rewrite rw
  join rel v on v.oid=rw.ev_class and v.relkind in ('v','m')
  join pg_depend dep on dep.classid='pg_rewrite'::regclass and dep.objid=rw.oid
  join rel ref on ref.oid=dep.refobjid
  where ref.oid<>v.oid
  on conflict(dependency_key) do update set
    source_object_id=excluded.source_object_id,target_object_id=excluded.target_object_id,target_ref=excluded.target_ref,
    relation_type=excluded.relation_type,evidence_type=excluded.evidence_type,evidence=excluded.evidence,
    confidence=excluded.confidence,source_system=excluded.source_system,metadata=excluded.metadata,
    last_verified_at=excluded.last_verified_at,active=true;

  insert into inventory.dependencies(dependency_key,source_object_id,target_object_id,target_ref,relation_type,evidence_type,evidence,confidence,source_system,metadata,last_verified_at,active)
  select 'TRIGGER_TABLE|'||o.object_id,o.object_id,tr.table_object_id,tab.object_ref,'ATTACHED_TO','PG_TRIGGER',
    tr.trigger_definition,1.0,'SUPABASE_PG_CATALOG','{}'::jsonb,v_start,true
  from inventory.triggers tr join inventory.objects o on o.object_id=tr.object_id and o.active
  join inventory.objects tab on tab.object_id=tr.table_object_id and tab.active
  on conflict(dependency_key) do update set
    target_object_id=excluded.target_object_id,target_ref=excluded.target_ref,evidence=excluded.evidence,
    last_verified_at=excluded.last_verified_at,active=true;

  insert into inventory.dependencies(dependency_key,source_object_id,target_object_id,target_ref,relation_type,evidence_type,evidence,confidence,source_system,metadata,last_verified_at,active)
  select 'TRIGGER_FN|'||o.object_id,o.object_id,fn.object_id,tr.function_ref,'EXECUTES','PG_TRIGGER',
    tr.trigger_definition,1.0,'SUPABASE_PG_CATALOG','{}'::jsonb,v_start,true
  from inventory.triggers tr join inventory.objects o on o.object_id=tr.object_id and o.active
  left join inventory.objects fn on fn.object_ref=tr.function_ref and fn.active
  on conflict(dependency_key) do update set
    target_object_id=excluded.target_object_id,target_ref=excluded.target_ref,evidence=excluded.evidence,
    last_verified_at=excluded.last_verified_at,active=true;

  insert into inventory.dependencies(dependency_key,source_object_id,target_object_id,target_ref,relation_type,evidence_type,evidence,confidence,source_system,metadata,last_verified_at,active)
  select 'POLICY|'||o.object_id,o.object_id,pol.table_object_id,t.object_ref,'GOVERNS','PG_POLICY',
    concat_ws(' | ',pol.command,pol.using_expression,pol.check_expression),1.0,'SUPABASE_PG_CATALOG','{}'::jsonb,v_start,true
  from inventory.policies pol join inventory.objects o on o.object_id=pol.object_id and o.active
  join inventory.objects t on t.object_id=pol.table_object_id and t.active
  on conflict(dependency_key) do update set
    target_object_id=excluded.target_object_id,target_ref=excluded.target_ref,evidence=excluded.evidence,
    last_verified_at=excluded.last_verified_at,active=true;

  insert into inventory.dependencies(dependency_key,source_object_id,target_object_id,target_ref,relation_type,evidence_type,evidence,confidence,source_system,metadata,last_verified_at,active)
  select 'INDEX_ON|'||idx.object_id,idx.object_id,t.object_id,t.object_ref,'INDEX_ON','PG_INDEX',
    i.definition,1.0,'SUPABASE_PG_CATALOG','{}'::jsonb,v_start,true
  from inventory.indexes i
  join inventory.objects t on t.object_id=i.object_id and t.active
  join inventory.objects idx on idx.object_ref='dbindex://'||t.schema_name||'.'||t.object_name||'/'||i.index_name and idx.active
  on conflict(dependency_key) do update set
    target_object_id=excluded.target_object_id,target_ref=excluded.target_ref,evidence=excluded.evidence,
    last_verified_at=excluded.last_verified_at,active=true;

  update inventory.dependencies
  set active=false
  where active and source_system='SUPABASE_PG_CATALOG' and last_verified_at<v_start;

  return jsonb_build_object('status','COMPLETED',
    'exact_edges',(select count(*) from inventory.dependencies where active and source_system='SUPABASE_PG_CATALOG'),
    'duration_ms',round(extract(epoch from clock_timestamp()-v_start)*1000));
end;
$$;
