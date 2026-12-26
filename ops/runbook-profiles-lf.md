# Profiles LF — automation runbook

## Scope
Operate Profiles LF in this repository and the authorized LF Supabase sandbox. Non-production only. Reconstruct current state from GitHub, Supabase and EKB on every run; conversation context is not operational evidence.

## EJECUCION_PERFIL_LF — interfaz única (PR #3845, DRAFT NO-GO)
**Disparo del dueño:** `Ejecuta EJECUCION_PERFIL_LF para <solicitud + contexto>`.

El Router selecciona PERFIL y transporta Gate2 intacto. Nunca selecciona skills. El perfil es dueño del RUN y de toda la operación. Leer el plan dinámico desde `lf_operation_steps` + `lf_operation_step_contracts`; aplicar `lf_skill_selector_policy_v1` (perfil, canal autenticado, operación requerida, efectos y obligatoriedad) y `lf_skill_selection_registry_v1` (`LF_SKILL_SELECTION_DESCRIPTOR_V1` con fuente, versión, evidencias y CURRENT). Usar `lf_profile_execution_plan_v1` como candidato SQL para resolver secuencia/skills sin codificar IG en 40/50.

Antes de invocar: status READY del catálogo, autorización de perfil/operación, función handler real, input_required y descriptor CURRENT. Para skills SEMANTIC_OPTIONAL, el mismo chat nativo debe evaluar los descriptores permitidos en el contexto vigente, entregar elección **única** y justificación con evidencia+revisión del descriptor; el servidor bloquea ambigüedad/stale o selección ajena a la política, sin fingir independencia. Para obligatorias, `DETERMINISTIC_REQUIRED` selecciona por política verificada. La función candidata `lf_profile_skill_invoke_selected_v1` vuelve a resolver y llama la función oficial `lf_skill_invoke_v1`, cuyo ledger `lf_skill_invocation_v1` conserva el RUN padre; el recibo adicional enlaza selección, motivo, `skill_run_id` y `execution_id`.

El transporte del chat nativo existente es GitHub Issue `lf-profile-resume-governed` → Actions/OIDC → Edge; `profile_native_source_bind_v1` obtiene plan; `profile_native_skill_invoke_v1` llama al wrapper gobernado. RAW/V3 del mismo chat y ejecución 50→60→70→80 vía bridges oficiales. Sin modelos externos/API ni secretos visibles.

**Estado medido:** `lf_skill_catalog_v1` = 8 y `lf_skill_invocation_v1` = 14 en Supabase actual; IG ausente del catálogo. En el PR la IG queda CANDIDATO `DRAFT`, descriptor `STALE_SOURCE_CHANGED` hasta fuente y handler acreditados. La asociación no proviene de `lf_activo_relaciones`; el diagnóstico previo se corrige. NO-GO de ejecución real hasta selector/handlers integrados, autoridad verificada y E2E nativo probado; no confundir fixture 11/11 con cierre operativo.

## Evidence
Evidence is tool output produced during the current run. Report unqueried fields as `NO_EJECUTADO`. Record identifiers, receipts, SHAs, CI states and query results only when observed in current-run tool output.

## Canonical execution-transport process
This runbook MUST apply `ops/runbook-execution-transport.md` whenever a code/runtime/profile/adapter change is expected to reach CI, a dispatcher, queue, worker or runner.

`NO_RUN`, `NO_STATUS`, `PENDING`, `NO_EVIDENCE` or a missing workflow run MUST NOT be classified as an evidence-only problem until the execution-transport trace has isolated the first failed or missing hop.

Keep these layers separate in every applicable run:
`TRANSPORT -> DISPATCH -> EXECUTION -> QUALITY -> SEMANTIC_UTILITY`.

A success in an earlier layer never proves a later one.

## 1. Connectivity
First operation: run `SELECT now(), current_database(), current_user;` against the configured LF Supabase sandbox.

Classify the result:
- `OK`: PostgreSQL returned a result; continue.
- `SQL_ERROR`: PostgreSQL returned a query/schema/constraint error; inspect schema/source, correct minimally, retry the affected operation and continue.
- `CONNECTOR_DENIED`: the connector rejected the request before PostgreSQL; record the literal response and time, retry once with a minimal probe, then continue independent GitHub work if still unavailable.
- `PROVIDER_BLOCKED`: classify by the literal sender; do not attribute an OpenAI safety block to GitHub, Supabase or Router. For an **explicit OpenAI tool safety block only**, follow [`lf-openai-tool-safety-review-v1.md`](lf-openai-tool-safety-review-v1.md): preserve exact error, prepare an evidence-backed legitimacy explanation, and use official support review when appropriate. Do not retry the same blocked payload in a loop or bypass platform controls; resume only after normal authorization and successful readback. Record `PROMPT_BLOCKED_BY_PROVIDER` and `PROVIDER_BLOCKED_PENDING_REVIEW` when unresolved. Other providers' errors retain their own diagnosis.

**Mandatory LF internal-agent context on an explicit OpenAI safety rejection:** after verifying the exact error is emitted by OpenAI, state in the current trace that this is an **internal LF agent**, identify the authorized action, prove why that action is necessary to operate/verify the system, and describe why the requested effects are bounded and do not seek to circumvent security. Record `OPENAI_SAFETY_BLOCK_REVIEW`; attach only verifiable references (operation/PR/asset, no tokens). Distinguish `POSSIBLE_FALSE_POSITIVE` from cleared/approved. **Do not declare the rejected call executed, do not invent a safety exemption, and never bypass a real block.** Follow the existing [safety review protocol](lf-openai-tool-safety-review-v1.md) for retries or official review; this is not a new Router/IG stage.

A single failed invocation does not establish a Supabase outage. A PostgreSQL response establishes that the database route is reachable for that invocation.

## 2. Run continuity
Record `INICIO — <hora Lima> — <prioridad>/<gate>/<tarea>/<subtarea>`.
Locate the Profiles LF run-report mechanism schema-first. If a valid RUNNING execution updated within 24 hours exists for the same scope without a concurrent owner, resume that execution and read back its cursor. Otherwise use the canonical run-opening mechanism. Keep one run report updated with cursor, backlog, waits and next subtask. Never report a finished run without durable evidence.

## 3. EKB
Read focal EKB entries before governed mutations. Search using the observed error/scope/operation/root-cause family/consumer role as applicable; apply current prevention and best-practice records and read back the relevant state. If Supabase access is unavailable, continue independent safe GitHub work rather than making EKB an impossible prerequisite.

Error recovery: observed error -> focal EKB when reachable -> schema/source inspection -> cause -> minimal authorized reversible correction -> targeted retry -> readback -> continue.

## 4. Work priority
### P0 — Input Governance
Read the live `INPUT_GOVERNANCE_EXECUTION_CONTRACT`. Establish CURRENT input readiness for ONB_002, ONB_003, ONB_004 and HOME_002 through the canonical mechanism. Use `MANUAL` only when allowed by the live contract. CURATING/VALIDATING blocks only that unit; execute another safe unit and recheck later.

### P0b — Pilot
As soon as all four screens are CURRENT, reread `public.lf_activos_demo` for `CLIENT_SCREEN_FACTORY_PILOT_001` and advance the pilot with existing profiles and adapters resolved from the live chain. Do not infer new profiles for the pilot and do not wait for lower-priority work.

### P1 — Throughput
Work differentially from the durable cursor and freshness delta. Reuse stable snapshots and batch safe work. Revalidate unchanged gates only when necessary. For C3/PR341 perform only the freshness needed for the current decision. Prefer units that reduce real backlog.

### P2 — Durable continuity
Inspect the live run/closure contract. Use its canonical checkpoint mechanism when it supports backlog and cursor persistence. Otherwise persist the identified gap and continue safe work.

### P3 — Runtime dispatch
When higher priorities have no immediately executable unit, advance `PROFILE-RUNTIME-DISPATCH-001` through its canonical lifecycle and apply the canonical execution-transport trace from `ops/runbook-execution-transport.md`.

Trace at minimum:
`source/commit -> branch/ref -> trigger eligibility -> event/dispatch -> workflow run -> job -> runner -> checkout exact-head -> artifact/input -> test discovery -> test execution -> gate -> published status`.

If the HEAD exists but no run is created, classify the first failed hop as an execution-transport/dispatch problem until proven otherwise; do not report it merely as missing evidence. If the run exists but no job/runner/checkout/test occurs, isolate that hop. Only after tests actually execute may runtime/gate/quality results be interpreted.

Compute distribution metrics only with a real denominator. Reopen prior regressions only with new reproducible evidence.

### P4 — New-profile inventory and active deferred work
Reconstruct the canonical inventory of required/new profiles from Supabase and GitHub rather than from conversation context.

For every identified profile record:
- canonical profile id/code and name
- originating requirement
- current state
- required adapter and adapter state
- applicable creator/executor
- pending gates
- tests completed/pending
- applicable benchmark state
- observed blocker, if any
- next safe material unit
- current-run evidence

Use one state: `NOT_STARTED | IN_PROGRESS | WAITING | READY_FOR_TEST | TESTING | READY | QUARANTINED`.

Do not collapse multiple profiles into a generic “new profiles” entry. Keep other deferred items individually visible, including parity/F05, Gate0, benchmark work and noncritical debt. Changes to quarantined creator paths must follow their live governance contract.

Any new profile with an executable safe unit enters the selector when higher-priority work has no executable unit. The final remaining-work scan must inspect each profile individually. Profiles LF is not closable while a profile required by current scope is missing from the authoritative inventory assessment.

## 5. Work loop
While a safe material unit is executable:
1. select the highest-priority unit;
2. execute it;
3. verify/read back;
4. when the unit should cause downstream execution, run the execution-transport trace and isolate the first failed/missing hop;
5. update durable cursor/state when supported;
6. scan remaining work;
7. select the next unit.

A wait blocks only its own unit. Measure progress by verifiable artifact IDs and durable state changes, not by an arbitrary batch count. Continue while a safe material unit remains executable in the current run.

## 6. Benchmark and merge
Preserve the benchmark split and do not use the holdout/hard-repeat sets before the stable set is ready. Report `160 x/160 | 40 x/40 | 20 x/20` only from current evidence. Merge only when applicable reproducible gates are green for the exact head, applicable High/Critical findings are clear, and the expected head SHA has been verified. Non-production only.

## 7. Closure
Before ending, scan P0, P0b, P1, P2, P3, every P4 profile/deferred item, waits, CI, execution transport, EKB and backlog. If a safe material unit remains executable, execute it and repeat the scan.

Allowed stop classifications:
- `NO_SAFE_WORK_REMAINING`
- `NONDELEGABLE_AUTHORITY_ONLY`
- `TOOL_ACCESS_DENIED` with the observed connector literal
- `PROMPT_BLOCKED_BY_PROVIDER` with the observed provider-block literal
- `EXECUTION_LIMIT_REACHED` only with an observed runtime/tool limit signal
- `PARTIAL_RUN` when real progress was made and the execution window ended before remaining safe work could be completed

## 6.9. Fresh Router → selected-profile execution: authorization boundary and E2E evidence

**Incident observed (2026-11-01):** a new LF Login B2B request was incorrectly stopped when a read-only inspection connection invoked `public.lf_router_pipeline_context_profile_admit_v2(jsonb,text)` and received PostgreSQL `42501`. The assistant then supplied an older `COMPLETED` execution as if that satisfied the new request. Both conclusions are wrong.

**ACL is intentional:** migration `20261028050614_lf_router_v2_profile_admission_acl_hardening_v1.sql` grants `EXECUTE` on `lf_router_pipeline_context_profile_admit_v2` to `service_role` but **not** `supabase_read_only_user`, `anon`, or `authenticated`. **Never grant these roles execute, transport `service_role` via Router or prompts, or treat `42501` from an unauthorized direct call as proof that the governed profile-owned route is unavailable.**

**Instance identity (Edge, not Router):** The existing `profile_native_begin_from_context_v1` derives `execution_id` and `idempotency_key` from the **verified GitHub OIDC workflow run_id**, canonical repository, selected profile and original request SHA, never from the request SHA alone. Two independently requested workflows with identical text receive distinct IDs; retries of the *same* workflow run retain their instance identity. Original `request_sha256` remains unchanged and lineage-bound. `service_role` continues solely inside Edge; no new RPC or intermediary is introduced.

**Mandatory process for an explicitly new execution, even when the literal input/hash matches a prior run:**

1. Start from the user's original text. Use only the existing *read-only Router context* functions: `lf_router_pipeline_context_begin_v2`, `lf_router_pipeline_context_stage1_submit_v2`, `lf_router_pipeline_context_profile_semantic_prepare_v2`, and `lf_router_pipeline_context_profile_semantic_submit_v2`. Stage 1 is source-bound; the semantic selector must supply actual candidate evidence, and the deterministic finalize/receipt must return `VALID`. **Do not** execute `lf_router_pipeline_context_profile_admit_v2` directly with the inspection principal.
2. Require the Router response `GATE2_DERIVED_PENDING_GOVERNED_ADMISSION`, `transport_mode=CONTEXT_TRANSPORT`, `next_action=HANDOFF_CONTEXT_TO_SELECTED_PROFILE`, selected profile and `effect_authority=false`. The Router does not create the profile run, dispatch an alternative launcher, or carry a secret.
3. Hand that **unchanged** context to the **existing profile-owned** `LF_PROFILE_NATIVE_BEGIN_REQUEST_V1` JSON in a GitHub Issue, labeled `lf-profile-resume-governed`. The canonical GitHub Actions runner `scripts/lf_profile_native_resume.py` uses GitHub OIDC to call `profile_native_begin_from_context_v1` at `lf-profiles-governance-caller-v1`; only **inside Edge** may the configured `service_role` call the restricted admission RPC and the canonical `lf_profile_execution_begin_from_handoff_v1` writer. Do not create an intermediate Router dispatcher or another write path.
4. Read back the resulting **new** `EXEC-PROFILE-GATE2-...` from `public.lf_operation_execution`, linked to the original text, selected profile and source revision. If a new execution was requested, a previously `COMPLETED` row is **historical context only** and never proves new execution. If the new ID is missing or matches an old run, report `NOT_EXECUTED`, not a recycled PASS.
5. Continue the **same** new ID using `LF_PROFILE_NATIVE_RESUME_REQUEST_V1` on the existing labeled Issue/Actions path, with semantically grounded `screen_selection_draft` (if required), real GPT/Claude-native `profile_output`, then a supported V3 `semantic_judge_review`. Phase-boundary `CONTINUATION_REQUIRED_NOT_COMPLETE` (nonzero CI result and `profile-native-continuation.json`) means **not yet complete** and is a handoff for the owning agent, not an occasion to ask the owner for permissions or insert a token. No fabricated model invocation or autonomous LLM inside GitHub Actions.
6. Certify `input_validate`, `execute_profile`/50, `output_validate`/60, `semantic_judge`/70, `report_output`/80 for **that exact new ID**. Terminal PASS requires **11/11 clean + `COMPLETED` + terminal `READY`** from Supabase readback. Only a separate governed rule-update operation may change B2B business definitions.

**Observed positive E2E, not a fixture:** Router context V2 → GitHub Issue #3449 `BEGIN` → execution `EXEC-PROFILE-GATE2-31340B34D5B0E320E3B83C00` (new) → screen selection Issue #3450 → Product Director native RAW Issue #3451 → V3 current-context review Issue #3452 → GitHub Actions run `41293887404` SUCCESS → Supabase 11/11 `COMPLETED` and terminal `READY`. This proves the existing OIDC/Edge path with the original read-only connection untouched. Every subsequent execution must satisfy the same source-bound readback controls.

**Negatives to retain:** direct read-only RPC returns 42501; retired `router_profile_admit_context_v2` and `profile_execution_begin_from_router_context_v1` actions return 410 with zero backend calls; unauthorized GitHub OIDC or unvalidated context is denied; no reuse of old completed run as proof of new execution. The active automated Edge source tests `router_stage6_stage7_test.ts` and `test_profile_resume_issue_request.py` cover the canonical admission boundary.

### 6.9.1. Preferred entry: phrase BEGIN (`LF_PROFILE_RUN_FROM_PHRASE_V1`), same controls, no context copy

**Business scope (candidate, requires the matching Edge deployment).** Derive `stage1_decision.negocio_codigo` from the literal request and its governed target before selecting a profile. Use the enabled code from `public.lf_router_business_catalog_v1` under existing channel policy. Never copy the example's business, the profile suffix, the executor's business or a previous run. A SALY advertisement stays SALY even for a profile ending in LF. If scope is unclear or spans businesses, resolve it through Stage 1 before submitting a single-business BEGIN. Do not guess from keyword matches.

Keep Stage 1, Gate 2 and the admitted handoff on the same business. For `PROFILE_REQUEST_BUSINESS_MISMATCH`, rebuild Stage 1 from the original request and readmit through Router. Never edit a sealed run. On rollout, run one shared profile on separate LF and SALY requests. Check the request hash, business, context receipt and source scope of each execution independently through COMPLETED 11/11. Do not reuse another business's sources or receipts.

**Why (observed 2026-12-08, `EXEC-PROFILE-GATE2-2CCB067B738A96454F4B39AA`, Issue #5430):** the `RCTX2:` context token is the full Router context in base64 and grows to ~40 KB per stage; `stage1_submit_v2` returns ~100 KB. Copying it into `semantic_prepare`, `semantic_submit` and a 43 KB `LF_PROFILE_NATIVE_BEGIN_REQUEST_V1` body took ~4.5 min of model output before the profile run existed. The workflow + Edge part took 16 s.

**Use instead the already deployed, already governed phrase BEGIN** (parser `LF_PROFILE_RUN_FROM_PHRASE_V1` in `scripts/lf_profile_native_resume.py`; Edge action `profile_native_begin_from_phrase_v1` in `lf-profiles-governance-caller-v1`; live since 2026-12-06, e.g. Issues #5144 and #5322, execution created ~18 s after the Issue). **No control is skipped:** Edge re-runs, with its own credential, `lf_router_pipeline_context_begin_v2` → `stage1_submit_v2` (Stage 1 validation) → `profile_semantic_submit_v2` (full semantic validation of all candidates, receipt, channel reseal, after-selection, Gate 2 `READY`) → `profile_admit_v2` → `lf_profile_execution_begin_from_handoff_v1`. Any failure blocks before a run exists. The caller never transports a Gate-2 context or a token, so it cannot alter one.

Exactly three actions, in the native chat:

1. **Router catalog, one read-only SQL** (returns only what the semantic evaluation needs; never copy `context_token`):

```sql
with r as (select public.lf_router_pipeline_context_stage1_submit_v2(
  public.lf_router_pipeline_context_begin_v2('<LITERAL_REQUEST>')->>'context_token',
  '<STAGE1_V2_JSON>'::jsonb) x)
select x->>'status' status, x#>>'{stage1_validation,valid}' stage1_valid,
  x#>'{stage1_validation,codes}' stage1_codes,
  x#>'{stage1_validation,content_findings}' stage1_findings, x#>>'{transition,next_step}' next_step,
  x#>>'{profile_selection_request,selection_scope}' selection_scope,
  x#>'{profile_selection_request,channel_policy}' channel_policy,
  x#>'{profile_selection_request,semantic_rules}' semantic_rules,
  (select jsonb_agg(jsonb_build_object('profile_code',p->>'profile_code','name',p->>'profile_name',
     'description',p#>>'{descriptor,description}','selection_evidence',p#>'{descriptor,selection_evidence}'))
   from jsonb_array_elements(x#>'{profile_selection_request,candidate_profiles}') p) candidates
from r;
```

   Require `status=NEXT_TRANSITION_READY`, `stage1_valid=true`, `next_step=profile_semantic_selection`. `texto_original` in Stage 1 must equal `<LITERAL_REQUEST>` byte for byte. This single result carries everything the two cognitive decisions need: the channel criteria (`channel_policy`: PRODUCTO / OPERACIONES / PROGRAMACION), the selector rules (`semantic_rules`) and every candidate's descriptor and selectable evidence. Do not query the catalog, descriptors or channel rules again.

   Stage 1 is authored by the model from the literal request before this query, with the shape `LF_ROUTER_STAGE1_V2`: `schema_version`, `texto_original` (literal), `negocio_codigo`, `es_operacion`, `ambiguo`, `respuesta_directa`, `sujeto`, `accion`, `alcance` (`target_type`, `target_hint`, `resolution_status`), `canal_candidato`, `razon_seleccion`, `formas_busqueda`, `alternativas`, `correcciones`, `negocios_afectados`, `downstream_execution_allowed=false`. A worked, validated example is the `stage1_payload` of Issue #5430. If `stage1_valid=false`, correct only what `stage1_codes` / `stage1_findings` name and rerun this same query once; the semantic step re-checks the channel (`recommended_channel`) against `channel_policy` and the server reseals it, so a first channel estimate never blocks the selection.

2. **Semantic selection (model judgment) + read-only pre-validation.** Evaluate **every** candidate from its description and evidence (`DO_NOT_PRESELECT_BY_KEYWORD_OR_PROFILE_NAME` still applies). Write a draft with only the cognitive fields: `decision`, `selected_profile_code`, `reason`, `evidence_refs` (one per candidate, `kind`/`source_section` from that candidate's `selection_evidence`), `candidate_evaluations` (one per candidate, `fit` MATCH/PARTIAL/NO_MATCH + `reason`), `recommended_channel`, `channel_reason`, `ambiguous_profile_codes`, `material_ambiguities`. Do **not** add `schema_version`, hashes, counts or receipt: the server binds them. Check it before filing:

```sql
with r as (select public.lf_router_pipeline_context_stage1_submit_v2(
  public.lf_router_pipeline_context_begin_v2('<LITERAL_REQUEST>')->>'context_token',
  '<STAGE1_V2_JSON>'::jsonb)->'profile_selection_request' req)
select f->>'status' status, f#>'{validation,blocking_codes}' blocking_codes,
  f#>>'{result,selected_profile_code}' selected
from r, lateral (select public.lf_profile_selector_semantic_finalize_v1(r.req,'<DRAFT_JSON>'::jsonb) f) z;
```

   Require `status=VALID`. `AMBIGUOUS` or `NO_MATCH` stops here and is reported; it is not forced.

3. **File one Issue** labeled `lf-profile-resume-governed`, body = raw JSON only (no Markdown fence):

```json
{"schema_version":"LF_PROFILE_RUN_FROM_PHRASE_V1","request_text":"<LITERAL_REQUEST>","stage1_decision":<STAGE1_V2_JSON>,"profile_semantic_decision":<DRAFT_JSON>,"executor_mode":"GPT_NATIVE"}
```

   Then apply steps 4–6 above unchanged (read back the **new** workflow-bound ID, continue the same ID 0–80).

`LF_PROFILE_NATIVE_BEGIN_REQUEST_V1` with a full `router_context` remains valid as a fallback when a complete Gate-2 context already exists (e.g. produced by an earlier step); do not build one just to file it. Validation evidence for this subsection: on 2026-12-08 the two SQL statements above, run read-only with the literal request of #5430, returned `NEXT_TRANSITION_READY` / `stage1_valid=true` / 9 candidates (~14 KB instead of ~100 KB) and `VALID` for the same selection as #5430.

### 6.9.2. Pedidos en espera, cancelados y su recuperación

Los pedidos con la etiqueta `lf-profile-resume-governed` y los despliegues gobernados esperan en una sola fila (`queue: max`, hasta 100). Se atienden de uno en uno. Un pedido en espera ya no se cancela porque llegue otro. Sí se cancela si la fila pasa de 100 o si alguien lo cancela a mano.

1. **Detectar.** Un pedido cancelado no crea ejecución ni recibo. Se lista por título y hora:

```bash
gh api 'repos/cristhianlujan/claude-persona-lf-patch/actions/workflows/lf-edge-deploy-credential-readback.yml/runs?event=issues&status=cancelled&per_page=50' \
  --jq '.workflow_runs[] | [.created_at, .display_title, .html_url] | @tsv'
```

2. **Comprobar.** Buscar una corrida posterior del mismo Issue, o de otro con el mismo cuerpo, y leer la ejecución en Supabase. Si el pedido ya se atendió, no repetirlo.
3. **Recuperar.** Quitar y volver a poner la etiqueta en el mismo Issue. No hace falta crear otro.

## 6.10. Immediate native profile execution loop — no stage-by-stage user confirmation

**Binding:** `EJECUCION_PERFIL_LF`, one exact parent `EXEC-PROFILE-GATE2-...` for an already-authorized request. The agent that owns the selected profile must consume the **next cursor itself** as soon as the preceding step's readback is clean; do not treat a GitHub nonzero continuation checkpoint as a final result or send an unnecessary handoff to the user. No alteration of ACT-0001, OIDC, Edge, selected profile, provider or write authority.

**Step contract and next action (immediately on `STEP_PASS_WITH_EVIDENCE`):**

| Order / canonical step | Next action in the SAME run |
|---|---|
| 0 `init_execution` | 10 `router` |
| 10 `router` | 20 `profile_resolve` |
| 20 `profile_resolve` | 30 `profile_source_read` |
| 30 `profile_source_read` | 40 `input_validate` |
| 40 `input_validate` | 45 `context_admission` |
| 45 `context_admission` | 47 `research_baseline_freeze` |
| 47 `research_baseline_freeze` | 50 `execute_profile`: **produce** genuine schema-bound GPT/Claude native RAW *inside the same native chat*, not inside CI |
| 50 `execute_profile` | 60 `output_validate`: run bound deterministic validator on the real RAW |
| 60 `output_validate` | 70 `semantic_judge`: source-supported V3 evaluation, honest review mode and producer provenance |
| 70 `semantic_judge` | 80 `report_output`: record only when clean and authorized |
| 80 `report_output` | Read back 11/11 + `COMPLETED` + terminal `READY`, then return the actual result |

**Handling each execution boundary, without pausing for the user:**

1. Read the exact `execution_id`, `phase`, `next_step` and `required_input` from the latest Edge/Action checkpoint or Supabase readback. If a tool call stalls, recover this cursor and resume; do **not** BEGIN another parent run.
2. If `phase=NATIVE_MODEL_INPUT_READY`, in the **current owning native chat** execute the selected profile's actual instructions now using fetched sources, create truthful RAW, validate against the exact bound runtime contract, and submit the RAW via the existing `LF_PROFILE_NATIVE_RESUME_REQUEST_V1` GitHub Issue/OIDC/Edge transport. **Never** substitute a remote API, GitHub-based synthetic inference or a historical RAW for `GPT_NATIVE`.
3. Immediately repeat the readback → next-step loop for 50/60/70/80, using the already-authorized native V3 review pathway and the exact same execution ID. A `CONTINUATION_REQUIRED_NOT_COMPLETE` artifact is a **continuation request to the owning agent**, not a failure that must be handed back to the user. One chat may open successive issues to transport separate payloads. This does not make GitHub Actions a model executor.
4. Stop only on an evidenced material blocker (security, authority, missing essential evidence after accessible-source search, failing validator, unavailable tool/provider, genuine runtime limit). Preserve the checkpoint and exact code. No false PASS, fake reviewer identity, escalation of privilege, extra executor or automatic product write.
5. No output is `DONE` until the terminal receipt for this run proves 11/11. Keep the **profile execution** and any separately authorized **implementation** distinct: this run is `read_only/no_write` unless the exact manifest and governed effect authority explicitly say otherwise.

**Regression/readback case:** `EXEC-PROFILE-GATE2-31340B34D5B0E320E3B83C00` completed 11/11 via Issues #3449–#3452. The steps were resumed under one parent identity, not an unattended GitHub model call. For the current Reparador case, `EXEC-PROFILE-GATE2-8DC96C01CF8C81DEEAB067DA` was verified 7/11 and `NATIVE_MODEL_INPUT_READY`; do not use the older completed case as this run's evidence.

**Risk guard:** EKB `LF-PROFILE-GPT-NATIVE-DISPATCH-MISSING-001`, `S26-EXECUTOR-MODE-ADAPTER-PROVENANCE-MISMATCH-001` and `GOV-010`: native-chat continuity is valid; claiming autonomous invocation of ChatGPT from GitHub without real provider evidence is not.

## 7.0. Mandatory continuation of the already-authorized profile execution (60 → 70 → 80)

A governed profile execution is **not** complete after `execute_profile`/50 or `output_validate`/60. This rule applies across LF profiles, including Product Director; it does not extend the Router's role or require a new dispatcher.

SEMANTIC_JUDGE_REQUIRED requests the existing V3 procedure in CURRENT_CONTEXT_REVIEW for both reads and authorized writes. Bind the candidate and scope digests. The receipt gives no additional write rights.

**Authorized next step within the same scope:** the current LF agent must (a) read original run 40/50/60 and the live sources, (b) evaluate all 12 V3 checks with real support, (c) preserve original hashes and honest reviewer provenance, (d) submit `LF_PROFILE_NATIVE_RESUME_REQUEST_V1` using the existing `lf-profile-resume-governed` Issue/Actions route, (e) verify exact-run 70/80 and terminal receipt in Supabase. No other run, no change to ACT-0001, no `service_role` in prompts or Router. An authorized next-step operation needs no repeated owner permission. Missing evidence or a genuine authority gap must be recorded, not guessed.

**False-green prevention:** the native executor emits `profile-native-continuation.json` and returns nonzero while any step remains incomplete. The checkpoint includes `next_step`, `execution_id`, existing transport and required input; it is a cursor, **not an accepted semantic verdict**. A red Actions job whose readback shows `CONTINUATION_REQUIRED_NOT_COMPLETE` is an actionable handoff, not a request for secret or user approval. The agent must process the next phase with its real evidence, not mark the run failed or finished merely from the GitHub job conclusion. Only `COMPLETED + 11/11 + READY` is terminal success.

## 7.1. Canonical certification — profile semantic judge (70) and report (80)

**Required for `EJECUCION_PERFIL_LF` closures, even when GitHub Actions reports SUCCESS.** Apply [the approved Supabase accreditation procedure](../docs/profile-execution/ACREDITACION_JUEZ_V3_SUPABASE_RUTA_GOBERNADA_20261101.md). Do not invent a separate reviewer, transport, gate or external certification receipt. The accepted operational certificate is the **live readback in Supabase**, for the same `execution_id` and the already registered V3 result.

1. Check that the producer RAW and deterministic validation are already persisted at steps `execute_profile` (50) and `output_validate` (60) with `STEP_PASS_WITH_EVIDENCE`.
2. Read `public.lf_operation_execution_steps` where `step_id='semantic_judge'` (70). Require `STEP_PASS_WITH_EVIDENCE`, `evidence_ref` pointing to the governed Actions artifact, `recorded_by_rpc=lf_record_profile_execution_step_v1`, `trust_validation.valid=true`, and `candidate_sha256` / `scope_packet_sha256` equal to the original hashes in steps 50/40. Inspect the V3 receipt, including the 12 checks and the `NOT_TESTED/not_applicable/ROUTER_ONLY` exception for check 11 when appropriate.
3. Read step `report_output` (80) and the run. Require step 80 `STEP_PASS_WITH_EVIDENCE`, run `COMPLETED`, **11/11 clean steps** and the existing terminal authority receipt `READY`. If any is absent, keep `IN_PROGRESS / NOT_CERTIFIED` and continue only through the governed procedure. Do not ask for an authorization already granted.
4. Report separately (a) **verified operational registration/closure** versus (b) a claimed underlying model/provider call. The accepted `model_call_count=1` / `producer_independence_proven=true` fields in the V3 receipt are part of the governed record; Supabase is not a network trace to the model provider. Do not require an extra external log to certify operational closure, and do not fabricate a new V3 result.

Read-only reference query, replace `<EXECUTION_ID>` with the run actually verified:

```sql
select e.execution_id, e.status as run_status, s.step_order, s.step_id,
       s.status as step_status, s.evidence_ref,
       s.evidence_payload->>'recorded_by_rpc' as recorded_by_rpc,
       s.evidence_payload#>>'{trust_validation,valid}' as trust_valid,
       s.evidence_payload#>>'{semantic_judge_result,candidate_sha256}' as candidate_sha256,
       s.evidence_payload#>>'{semantic_judge_result,scope_packet_sha256}' as scope_packet_sha256,
       s.evidence_payload#>>'{semantic_judge_result,model_call_count}' as declared_model_call_count,
       s.evidence_payload#>>'{semantic_judge_result,producer_independence_proven}' as declared_independence
from public.lf_operation_execution e
join public.lf_operation_execution_steps s using (execution_id)
where e.execution_id = '<EXECUTION_ID>'
  and s.step_id in ('semantic_judge', 'report_output')
order by s.step_order;
```

Read this together with steps 40, 50 and all 11 step statuses; check the `lf_profile_execution_terminal_authority_receipt_v1` result through its authorized read path. Failing EKB `PROFILE-EXECUTION-SEMANTIC-JUDGE-NOT-ENFORCED-001` remains independent of a successful single-run closeout.

## 8. Report
Persist and show:
`FIN — <hora Lima> — duración real — SUPABASE=<OK|SQL_ERROR|CONNECTOR_DENIED|PROVIDER_BLOCKED>`

Report `NO_EJECUTADO` for fields without a current-run tool call. Include priority, pilot CURRENT x/4, profiles/adapters used, P0/P0b/P1/P2/P3/P4 state, completed artifact IDs, benchmark, WAITING/RESUMED, EKB reads/writes, observed errors and recovery, PR/HEAD/CI, safe backlog, remaining safe-work count when observable, cursor, next subtask, and stop classification. Include execution-limit evidence only when an actual limit signal was observed.

When execution transport applies, report a separate table for `TRANSPORT | DISPATCH | EXECUTION | QUALITY | SEMANTIC_UTILITY`, plus `first_failed_or_missing_hop`. Missing downstream evidence caused by an upstream failed hop must be reported as a consequence, not as the root problem.

Mandatory `PERFILES NUEVOS` section: one line per discovered profile:
`<profile_code> — <estado> — adapter=<estado> — pruebas=<x/y o NO_EJECUTADO> — siguiente=<unidad>`

Use percentages only with an observable denominator. Do not claim global completion without one.
