-- PG08: native, read-only observation; no reset, setting change, writer or view.
-- Requires the existing PG17 pg_stat_statements extension in schema extensions.
-- The lexical hint is a triage aid, never attribution to a Harness execution.
WITH source_rows AS MATERIALIZED (
  SELECT queryid, toplevel, calls, total_exec_time::numeric AS exec_ms,
         max_exec_time::numeric AS max_ms, temp_blks_read, temp_blks_written,
         stats_since, minmax_stats_since,
         query IS NOT NULL AND query <> '<insufficient privilege>' AS text_visible,
         coalesce(query ~* '\mlf_[a-z0-9_]+\M', false) AS lf_name_hint
  FROM extensions.pg_stat_statements
  WHERE dbid = (SELECT oid FROM pg_catalog.pg_database WHERE datname = current_database())
), meta AS MATERIALIZED (
  SELECT count(*) AS slots, max(stats_reset) AS stats_reset, max(dealloc) AS dealloc
  FROM extensions.pg_stat_statements_info
), groups AS MATERIALIZED (
  SELECT queryid, toplevel, count(*) AS source_rows, sum(calls) AS calls,
         sum(exec_ms) AS total_exec_ms,
         round(sum(exec_ms) / nullif(sum(calls), 0), 3) AS mean_exec_ms,
         max(max_ms) AS max_exec_ms,
         sum(temp_blks_read) AS temp_blks_read,
         sum(temp_blks_written) AS temp_blks_written,
         min(stats_since) AS earliest_stats_since,
         max(stats_since) AS latest_stats_since,
         min(minmax_stats_since) AS earliest_minmax_stats_since,
         max(minmax_stats_since) AS latest_minmax_stats_since,
         bool_or(lf_name_hint) AS lf_name_hint
  FROM source_rows
  WHERE queryid IS NOT NULL AND toplevel IS NOT NULL
  GROUP BY queryid, toplevel
), scoped AS (
  SELECT s.scope, g.*
  FROM groups g
  CROSS JOIN (VALUES ('database'), ('lf_name_hint')) s(scope)
  WHERE s.scope = 'database' OR g.lf_name_hint
), ranked AS (
  SELECT s.scope, m.metric, m.score, s.queryid, s.toplevel,
         s.source_rows, s.calls, s.total_exec_ms, s.mean_exec_ms, s.max_exec_ms,
         s.temp_blks_read, s.temp_blks_written, s.earliest_stats_since, s.latest_stats_since,
         s.earliest_minmax_stats_since, s.latest_minmax_stats_since,
         row_number() OVER (PARTITION BY s.scope, m.metric
                            ORDER BY m.score DESC, s.queryid, s.toplevel DESC) AS position
  FROM scoped s
  CROSS JOIN LATERAL (VALUES
    ('total_exec_ms', s.total_exec_ms),
    ('calls', s.calls::numeric),
    ('temp_blks_written', s.temp_blks_written::numeric)
  ) m(metric,score)
  WHERE m.score > 0
), coverage AS (
  SELECT count(*) AS entries, count(*) FILTER (WHERE queryid IS NULL OR toplevel IS NULL) AS unkeyed,
         count(*) FILTER (WHERE NOT text_visible) AS text_unavailable,
         count(*) FILTER (WHERE lf_name_hint) AS lexical_hint_entries,
         count(*) FILTER (WHERE toplevel IS FALSE) AS nested_entries,
         count(*) FILTER (WHERE stats_since IS NULL) AS missing_stats_since,
         coalesce(sum(calls), 0) AS calls,
         coalesce(sum(exec_ms), 0) AS total_exec_ms,
         coalesce(sum(temp_blks_read), 0) AS temp_blks_read,
         coalesce(sum(temp_blks_written), 0) AS temp_blks_written
  FROM source_rows
)
SELECT jsonb_build_object(
  'observed_at', statement_timestamp(),
  'database_scope', 'current_database',
  'kind', 'CUMULATIVE_OBSERVATION_NOT_EXECUTION_ATTRIBUTION',
  'tracking', current_setting('pg_stat_statements.track', true),
  'track_planning', current_setting('pg_stat_statements.track_planning', true),
  'track_io_timing', current_setting('track_io_timing', true),
  'block_size_bytes', current_setting('block_size')::integer,
  'stats_reset', meta.stats_reset, 'dealloc', meta.dealloc::text,
  'metadata_present', (meta.slots = 1 AND meta.stats_reset IS NOT NULL AND meta.dealloc IS NOT NULL),
  'coverage', to_jsonb(coverage)-'calls'-'temp_blks_read'-'temp_blks_written' || jsonb_build_object(
    'calls', coverage.calls::text, 'temp_blks_read', coverage.temp_blks_read::text,
    'temp_blks_written', coverage.temp_blks_written::text,
    'keyed_groups', (SELECT count(*) FROM groups),
    'lexical_hint_groups', (SELECT count(*) FROM groups WHERE lf_name_hint)),
  'rankings', coalesce((SELECT jsonb_agg((to_jsonb(r)-'score'-'queryid'-'calls'-'temp_blks_read'-'temp_blks_written') ||
      jsonb_build_object('queryid', r.queryid::text, 'calls', r.calls::text,
        'temp_blks_read', r.temp_blks_read::text, 'temp_blks_written', r.temp_blks_written::text)
      ORDER BY scope, metric, position) FROM ranked r WHERE position <= 10), '[]'::jsonb)
) AS observation
FROM coverage CROSS JOIN meta;
