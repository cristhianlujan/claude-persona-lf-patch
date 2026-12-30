"""PG08: projected native PG17 columns, synthetic data, actual read-only report."""
import json
import runpy

DATABASE = "pg08_query_observability"
SOURCE = "sandbox/lf_contract_gate_test/adaptive_harness/pg08_query_observability.sql"

SETUP = """
CREATE SCHEMA extensions;
CREATE TABLE extensions.pg_stat_statements(
 dbid oid, userid oid, queryid bigint, toplevel boolean, query text,
 calls bigint, total_exec_time double precision, max_exec_time double precision,
 temp_blks_read bigint, temp_blks_written bigint, stats_since timestamptz,
 minmax_stats_since timestamptz
);
CREATE TABLE extensions.pg_stat_statements_info(dealloc bigint, stats_reset timestamptz);
INSERT INTO extensions.pg_stat_statements_info VALUES(7,'2000-01-01T00:00:00Z');
INSERT INTO extensions.pg_stat_statements
SELECT (SELECT oid FROM pg_database WHERE datname=current_database()),u,q,top,txt,
 calls,ms,maxms,rb,wb,'2000-01-01T00:00:00Z'::timestamptz,'2000-01-02T00:00:00Z'::timestamptz
FROM (VALUES
 (1::oid,9007199254740993::bigint,true,'SELECT lf_demo(''SYNTHETIC_SECRET'')',2::bigint,22,20,4::bigint,7::bigint),
 (2,9007199254740993,true,'SELECT LF_DEMO($1)',8,98,30,6,3),
 (1,9007199254740993,false,'SELECT lf_demo($1)',1,500,500,1,1),
 (1,100,true,'SELECT demo($1)',10,120,40,10,10),
 (1,NULL,true,NULL,3,3,1,2,2),
 (1,200,true,'SELECT demo_zero()',0,0,0,0,0),
 (1,300,true,'<insufficient privilege>',9223372036854775807,1,1,0,9223372036854775807),
 (2,300,true,'SELECT demo_large()',1,1,1,0,2)
) v(u,q,top,txt,calls,ms,maxms,rb,wb);
INSERT INTO extensions.pg_stat_statements
SELECT (SELECT oid FROM pg_database WHERE datname=current_database()),1,500+i,true,
 'SELECT lf_small($1)',1,1,1,1,1,'2000-01-01T00:00:00Z','2000-01-02T00:00:00Z'
FROM generate_series(1,12)i;
INSERT INTO extensions.pg_stat_statements VALUES(0,1,1,true,'SELECT lf_other_db()',99,99,99,99,99,now(),now());
"""

def qualify(root, psql, container):
    report_text = (root / SOURCE).read_text(encoding="utf-8")
    common = runpy.run_path(str(root / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"))
    names = ("single_read_equivalence", "scope_coverage", "role_merge_weighted", "nested_separate",
             "ranking_ties_bound", "unknown_identity", "numeric_overflow", "lossless_queryid",
             "no_text_or_userid", "metadata", "empty", "missing_metadata", "read_only")
    report = common["ValidationReport"](names, name="PG08-query-observability")
    psql(container, "CREATE DATABASE " + DATABASE + ";")
    def execute(sql):
        return psql(container, sql, database=DATABASE).stdout
    def read_json(sql):
        raw = execute("BEGIN READ ONLY; \n" + sql + "\nCOMMIT;")
        rows = [line for line in raw.splitlines() if line.startswith(("{", "["))]
        if len(rows) != 1:
            raise RuntimeError("PG08_OBSERVATION_RESULT_SHAPE")
        return json.loads(rows[0]), raw
    def check(name, ok, action):
        report.check(name, bool(ok), "PG08_" + name.upper(), {"action": action})
    try:
        execute(SETUP)
        # Baseline: manual three independent aggregate reads, same dataset and
        # metric ordering. This tests read consolidation, not production time.
        baseline = {}
        for metric, expr in (("total_exec_ms", "sum(total_exec_time::numeric)"),
                             ("calls", "sum(calls)"),
                             ("temp_blks_written", "sum(temp_blks_written)")):
            baseline[metric] = read_json("""
              SELECT coalesce(jsonb_agg(jsonb_build_array(queryid::text,toplevel)
                       ORDER BY score DESC,queryid,toplevel DESC),'[]'::jsonb)
              FROM (SELECT queryid,toplevel,""" + expr + """ AS score
                    FROM extensions.pg_stat_statements
                    WHERE dbid=(SELECT oid FROM pg_database WHERE datname=current_database())
                      AND queryid IS NOT NULL AND toplevel IS NOT NULL
                    GROUP BY queryid,toplevel
                    HAVING """ + expr + """>0
                    ORDER BY score DESC,queryid,toplevel DESC LIMIT 10) k;
            """)[0]
        observed, raw = read_json(report_text)
        data = observed["rankings"]
        by_axis = {(scope,metric): [r for r in data if r["scope"]==scope and r["metric"]==metric]
                   for scope in ("database", "lf_name_hint") for metric in baseline}
        comparable = {metric: [[r["queryid"],r["toplevel"]] for r in by_axis[("database",metric)]]
                      for metric in baseline}
        check("single_read_equivalence", comparable==baseline,
              "Restore all three rankings under one materialized observation.")
        c = observed["coverage"]
        check("scope_coverage", c["entries"]==20 and c["keyed_groups"]==17 and
              c["nested_entries"]==1 and c["lexical_hint_groups"]==14 and
              c["lexical_hint_entries"]==15 and c["text_unavailable"]==2,
              "Include the current database only; preserve role and lexical coverage.")
        rows = by_axis["database","total_exec_ms"]
        top = [r for r in rows if r["queryid"]=="9007199254740993" and r["toplevel"]]
        nested = [r for r in rows if r["queryid"]=="9007199254740993" and not r["toplevel"]]
        check("role_merge_weighted", len(top)==1 and top[0]["calls"]=="10" and
              top[0]["source_rows"]==2 and top[0]["mean_exec_ms"]==12 and top[0]["max_exec_ms"]==30,
              "Aggregate calls and total time before calculating the mean; max is not summed.")
        check("nested_separate", len(nested)==1 and nested[0]["calls"]=="1" and nested[0]["total_exec_ms"]==500,
              "Keep top-level and nested query identities distinct.")
        check("ranking_ties_bound", all(len(x)<=10 and [r["position"] for r in x]==list(range(1,len(x)+1))
              for x in by_axis.values()) and [r["queryid"] for r in rows[:3]]==["9007199254740993","100","9007199254740993"]
              and all(int(r["calls"])>0 for r in data),
              "Preserve score ordering then numeric queryid/toplevel, with bounded nonzero rankings.")
        check("unknown_identity", c["unkeyed"]==1 and all(r["queryid"] not in (None,"200") for r in data),
              "Count unkeyed rows separately; do not invent identities or divide by zero.")
        big_rows = by_axis["database","temp_blks_written"]
        big = big_rows[0] if big_rows else {}
        check("numeric_overflow", big.get("queryid")=="300" and big.get("calls")=="9223372036854775808"
              and big.get("temp_blks_written")=="9223372036854775809",
              "Use overflow-safe numeric aggregates for counters.")
        check("lossless_queryid", all(isinstance(r["queryid"],str) for r in data)
              and any(r["queryid"]=="9007199254740993" for r in data),
              "Emit queryid as a lossless decimal string.")
        check("no_text_or_userid", "SYNTHETIC_SECRET" not in raw and "<insufficient privilege>" not in raw
              and all("query" not in r and "userid" not in r for r in data),
              "Never serialize SQL text, literal data or role identity.")
        check("metadata", observed["metadata_present"] is True and observed["dealloc"]=="7"
              and observed["stats_reset"].startswith("2000-01-01") and
              all(r["earliest_minmax_stats_since"].startswith("2000-01-02") for r in data)
              and observed["kind"]=="CUMULATIVE_OBSERVATION_NOT_EXECUTION_ATTRIBUTION",
              "Preserve reset, eviction, min/max window and scope limitations.")
        check("read_only", raw.startswith("BEGIN") and raw.rstrip().endswith("COMMIT"),
              "Use the exact report in a read-only transaction.")
        execute("DELETE FROM extensions.pg_stat_statements;")
        empty, _ = read_json(report_text)
        check("empty", empty["coverage"]["entries"]==0 and empty["coverage"]["calls"]=="0"
              and empty["rankings"]==[], "Keep a valid empty result with zero coverage.")
        execute("DELETE FROM extensions.pg_stat_statements_info;")
        missing, _ = read_json(report_text)
        check("missing_metadata", missing["metadata_present"] is False
              and missing["stats_reset"] is None and missing["dealloc"] is None,
              "Do not invent the statistics reset or eviction count.")
        report.raise_if_failed()
        print("PG08_QUERY_OBSERVABILITY_PG17_PASS 13/13 baseline_reads=3 candidate_reads=1 "
              "role_dedup=true stats_projected=true read_only=true", flush=True)
    finally:
        psql(container, "DROP DATABASE " + DATABASE + " WITH (FORCE);")
