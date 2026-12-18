import { handleSalyP5, SALY_P5_CONTEXT_ACTION, SALY_P5_BEGIN_ACTION, SALY_P5_STATE_ACTION, SALY_P5_STEP_ACTION } from "./saly_p5_executor.ts";
const respond = (b: Record<string, unknown>, s = 200) => new Response(JSON.stringify(b), { status: s });
const caller = { method: "GITHUB_ACTIONS_OIDC_PROFILE_NATIVE_CONTINUATION_V1", scope: "PROFILE_NATIVE_CONTINUATION_ONLY",
  repository: "cristhianlujan/claude-persona-lf-patch", run_id: "1", workflow_sha: "b".repeat(40) };
const xid = "EXEC-SALY-P5-1-0123456789ab";

Deno.test("SALY P5: each action calls its own RPC with the verified caller", async () => {
  const seen: [string, Record<string, unknown>][] = [];
  const rpc = async (fn: string, args: Record<string, unknown>) => { seen.push([fn, args]); return { status: 200, body: { outcome: "OK" } }; };
  for (const [action, body] of [
    [SALY_P5_CONTEXT_ACTION, { action: SALY_P5_CONTEXT_ACTION }],
    [SALY_P5_BEGIN_ACTION, { action: SALY_P5_BEGIN_ACTION, request: { request_text: "x" } }],
    [SALY_P5_STATE_ACTION, { action: SALY_P5_STATE_ACTION, execution_id: xid }],
    [SALY_P5_STEP_ACTION, { action: SALY_P5_STEP_ACTION, request: { execution_id: xid } }],
  ] as const) {
    const r = await handleSalyP5(action, body as Record<string, unknown>, caller, rpc, respond);
    if (r.status !== 200) throw Error("status " + action);
  }
  const names = seen.map((s) => s[0]).join(",");
  if (names !== "lf_saly_p5_context_v1,lf_saly_p5_begin_v1,lf_saly_p5_state_v1,lf_saly_p5_step_record_v1") throw Error(names);
  if (seen.some(([, a]) => a.p_caller !== caller)) throw Error("caller");
  if ((seen[2][1] as Record<string, unknown>).p_execution_id !== xid) throw Error("state args");
});

Deno.test("SALY P5: bad envelopes never reach the RPC", async () => {
  let calls = 0;
  const rpc = async () => { calls++; return { status: 200, body: { outcome: "OK" } }; };
  const cases: [string, Record<string, unknown>, Record<string, unknown>][] = [
    [SALY_P5_CONTEXT_ACTION, { action: SALY_P5_CONTEXT_ACTION, extra: 1 }, caller],
    [SALY_P5_BEGIN_ACTION, { action: SALY_P5_BEGIN_ACTION, request: {}, extra: 1 }, caller],
    [SALY_P5_STEP_ACTION, { action: SALY_P5_STEP_ACTION, request: [] }, caller],
    [SALY_P5_STATE_ACTION, { action: SALY_P5_STATE_ACTION, execution_id: "EXEC-OTHER" }, caller],
    [SALY_P5_BEGIN_ACTION, { action: SALY_P5_BEGIN_ACTION, request: { t: "x".repeat(1048600) } }, caller],
    [SALY_P5_BEGIN_ACTION, { action: SALY_P5_BEGIN_ACTION, request: {} }, { ...caller, scope: "INPUT_GOVERNANCE_RECURATION_ONLY" }],
    ["saly_p5_other", { action: "saly_p5_other" }, caller],
  ];
  for (const [action, body, who] of cases) {
    const r = await handleSalyP5(action, body, who, rpc, respond);
    if (r.status !== 400) throw Error("expected 400 for " + JSON.stringify(Object.keys(body)));
  }
  if (calls !== 0) throw Error("rpc called");
});

Deno.test("SALY P5: RPC errors keep only the governed code", async () => {
  const rpc = async () => ({ status: 400, body: { code: "P0001", message: "SALY_P5_CHECKPOINT_STALE:4 extra text" } });
  const r = await handleSalyP5(SALY_P5_STEP_ACTION, { action: SALY_P5_STEP_ACTION, request: {} }, caller, rpc, respond);
  const b = await r.json();
  if (r.status !== 409 || b.code !== "SALY_P5_CHECKPOINT_STALE:4") throw Error(JSON.stringify(b));
  const other = await handleSalyP5(SALY_P5_STEP_ACTION, { action: SALY_P5_STEP_ACTION, request: {} }, caller,
    async () => ({ status: 500, body: { message: "permission denied for table x" } }), respond);
  if ((await other.json()).code !== "SALY_P5_EDGE_RPC_REJECTED") throw Error("leak");
  const down = await handleSalyP5(SALY_P5_STEP_ACTION, { action: SALY_P5_STEP_ACTION, request: {} }, caller,
    async () => { throw new Error("net"); }, respond);
  if (down.status !== 502) throw Error("down");
});
