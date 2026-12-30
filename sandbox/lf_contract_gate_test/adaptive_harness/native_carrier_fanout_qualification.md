# Qualification: existing native carrier applicability before allocation

Scope: PUBLIC_SOURCE_SANDBOX_NON_EFFECT, ZERO_COST_ONLY. Candidate only. No publication or changes to Router, merge train, PASE rule authority, native receiver, credentials, or production. No new workflow, job, control or selector rule. Based on exact main 96faa6e1ee22bdac0e6c1d4dccd9032bb594fb21.

## Baseline and comparison protocol

Run 52697048902 (PG05 qualification, exact head 463f24d14e52299d7f2c13d8b136f6e8bdc7e73d), complete Actions jobs pagination: 78 total; 25 success/executed, 53 skipped; sum of executed job completed_at-started_at = 931 s (job runner elapsed aggregate, not wall clock or billed minutes). Its native receiver ran 232 s. Existing scoped no-op jobs:

| Job | Baseline Actions job | Elapsed | Evidence |
|---|---:|---:|---|
| SALY P5 isolated PG17 | 163087254396 | 26 s | service initialized/stopped, all actual tests skipped |
| LF component registry + J18 pilot PG17 (PGlite) | 163087251722 | 13 s | all registry and projection proof steps skipped |
| LF Profile Creator example quality source-bound QA | 163087252193 | 13 s | all actual QA, snapshot and binding tests skipped |

Three redundant allocations / 52 s observed; expected 22 executed jobs for a similarly non-applicable native carrier PR, subject to actual run. No assumed timing improvement; verify via candidate exact-head terminal run, compare all 78 named conclusions and per-job elapsed, report total difference separately from these three removed allocations and scope coordinator time. Native semantic evaluation execution remains independent; concurrent wall clock cannot be inferred from job sum.

## Authority and invariant

The same existing scope predicates are centralized in the existing f1-candidate-presence runner using one exact event base SHA...head SHA git diff. Original F1 candidate presence test and default merge-ref checkout remain; checkout history is expanded to make pinned refs available. Git diff failure fails the coordinator and does not emit scope_ready; only complete successful scope detection enables scoped jobs. Scope output is separate from F1 presence so a later F1 failure does not suppress eligible jobs. Job-level gates preserve all three original path predicates; the registry projection branch remains an explicit exception as before. Creator assertion on mixed validator paths stays a failing actual Creator job, not skipped; exact checkout head check remains. P5 job continues publishing applicable=true for eligible runs and downstream visual qualification/receipt conditions are unchanged. Existing jobs, names, permissions, tests, services, transport, native receiver and workflow path trigger stay in place. No source or registry authority exists to declare other unconditional jobs non-applicable; leave those tests intact.

## Preflight and contrasts (not a replacement for Actions)

Extracted original and candidate shell scripts directly from YAML, ran against temporary local Git repositories with one base and one exact head commit. Historical changed-path sets from public PRs #5367 (Creator example), #5372 (Creator binding), #5533 and #5988 (registry), #8527 and #5984 (P5). No historical PR modified; changed-path replay tests predicate equivalence only, not execution of those historical actual jobs. Fifteen further synthetic contrasts: generic workflow/qualification, empty, snapshot, invalid mixed Creator, companion-only, partial binding, projection branch, registry branch, P5 near-miss/script/catalog/rollback/migration, registry migration/near-miss. 21/21 same original applicability and qualification decisions; mixed Creator fails in both; malformed head ref fails coordinator without readiness. Existing positive P5 output, service and all actual scoped job steps after scope are retained verbatim. YAML strict parse (no duplicate keys) 78 jobs; all dependency IDs resolve. Main required statuses current ruleset 20571741: lf-merge-train/verified, lf-independent-change-admission, ig-runtime-candidate-judge, PASE, migration-source-parity; none of three scoped job IDs is independently required. No ruleset change.

## Exact-head evidence required before qualification

1. Existing PASE terminal success and real native judge on exact draft head; no publishing.
2. Existing PG17 isolated carrier terminal success for remaining applicable PG17 jobs. The three non-applicable jobs must be skipped at job level, and no loss of other eligible jobs.
3. Report actual executed/skipped counts and elapsed aggregate from full job API pagination. Positive path-selector equivalence from local Git fixtures does not claim a fresh end-to-end run for historic positives; applicable SALY/Creator tests remain source-identical.
4. Preserve explicit limits: no runtime or production effect; no generalized exclusion of unconditional jobs; no wall-time, billing or cost claim from summed job elapsed.
