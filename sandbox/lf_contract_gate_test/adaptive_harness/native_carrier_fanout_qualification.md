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

## First actual exact-head attempt and configuration correction

Run 52700073700 at first candidate head 4543c32590b322fb6470c0cb597bad98a8287a59: 78 jobs, 21 success, 56 skipped and one pre-admission receiver failure. The three targeted jobs were individually completed/skipped with zero steps allocated (Creator 163097380858, registry 163097381076, P5 163097381591); f1-candidate-presence 163097050709 success. All other job conclusions except the native receiver remained identical to baseline. Scope coordinator elapsed 15 s vs 8 s before (+7 s); three avoided allocations 52 s baseline observed, net targeted 45 s in this comparison. All non-receiver executed jobs total 666 s vs 699 s baseline (-33 s, -4.7% observed job aggregate); individual runtimes vary, not wall clock/billing. Do not compare total run elapsed with the receiver's failed 30 s vs prior success 232 s.

PASE (52700073681), PASE Merge Gate (52700073668), F0 Workflow Activation Static Tests (52700073691), Harness Map (52700073655), Migration Route Guard (52700073656), Independent Change Admission (52700073708) and IG Runtime Candidate Judge (52700073638) terminal success at first head. Native carrier job 163097052668 failed before operation admission in runner.py:1911 prepare_steps, NATIVE_STEP_CONFIG_INVALID: the PR metadata step_id contained hyphens against the existing regex [a-z][a-z0-9_]{1,80}. No CLAIM/receipt archive produced. The correct step_id is native_carrier_fanout_qualification (validated regex and the same four criteria, each 1–100 chars). No rule/runner/configuration authority changes and no source selector changes; this evidence and identifier correction are the material qualification revision. Since the receiver reads event pull_request.body from GITHUB_EVENT_PATH (runner.py:4033–35), repeating the original immutable event would repeat the failure; the corrected metadata precedes this evidence revision on the same draft and a fresh exact-head PASE/native run. Do not transfer the first head's PASS statuses to a successor without its own readback.
