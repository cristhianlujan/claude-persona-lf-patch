-- Read-only Harness transit retention inventory. No new tables, policy, scheduler or writer.
-- Classification is a preflight, never deletion authority. Use the existing
-- operational retention procedure only after a governed policy extension,
-- consolidated durable summary, dependency readback and exact-batch approval.
WITH classified AS (
 SELECT d.dispatch_id, d.execution_id, pg_column_size(d) AS logical_bytes,
  CASE
   WHEN e.execution_id IS NULL THEN 'PRESERVE_UNKNOWN_PARENT'
   WHEN d.operation_code IS DISTINCT FROM e.operation_code THEN 'PRESERVE_IDENTITY_MISMATCH'
   WHEN d.status IS NULL OR d.status NOT IN ('DONE','SUPERSEDED') OR d.closed_at IS NULL
    OR EXISTS (SELECT 1 FROM private.lf_harness_dispatch_v1 pending
       WHERE pending.execution_id=d.execution_id
       AND (pending.status IS NULL OR pending.status NOT IN ('DONE','SUPERSEDED') OR pending.closed_at IS NULL))
     THEN 'PRESERVE_TRANSIT_OPEN'
   WHEN e.lease_expires_at > statement_timestamp()
        OR (e.lease_owner IS NOT NULL AND e.lease_expires_at IS NULL)
     THEN 'PRESERVE_LEASE'
   WHEN x.execution_id IS NOT NULL THEN 'PRESERVE_DEPRECATED_UNTIL_ARCHIVE_READBACK'
   WHEN m.closed_state IS NULL THEN 'PRESERVE_UNCLASSIFIED_RUN'
   WHEN m.closed_state NOT IN ('COMPLETED','VOID','SUPERSEDED','CLOSED_OTHER')
     OR e.completed_at IS NULL OR e.completed_at > statement_timestamp() THEN 'PRESERVE_NONTERMINAL_RUN'
   ELSE 'REVIEW_CLOSED_TRANSIT'
  END AS disposition
 FROM private.lf_harness_dispatch_v1 d
 LEFT JOIN public.lf_operation_execution e ON e.execution_id=d.execution_id
 LEFT JOIN private.lf_harness_execution_status_map_v1 m
   ON m.operation_code=e.operation_code AND m.status=e.status
 LEFT JOIN private.lf_harness_execution_deprecation_v1 x ON x.execution_id=d.execution_id
), grouped AS (
 SELECT disposition,count(*) AS rows,coalesce(sum(logical_bytes),0) AS logical_bytes
 FROM classified GROUP BY disposition
)
SELECT jsonb_build_object(
 'mode','DRY_RUN_ONLY',
 'dispatch_rows',coalesce((SELECT sum(rows) FROM grouped),0),
 'dispatch_logical_bytes',coalesce((SELECT sum(logical_bytes) FROM grouped),0),
 'reviewable_rows',coalesce((SELECT rows FROM grouped WHERE disposition='REVIEW_CLOSED_TRANSIT'),0),
 'authorized_delete_rows',0,
 'deletion_authority',false,
 'groups',coalesce((SELECT jsonb_agg(to_jsonb(g) ORDER BY disposition) FROM grouped g),'[]'::jsonb)
) AS retention_inventory;
