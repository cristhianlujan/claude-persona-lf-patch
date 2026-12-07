import assert from "node:assert/strict";
import { registerHooks } from "node:module";
import test from "node:test";

const repo = "cristhianlujan/claude-persona-lf-patch";
const workflow = "LF Customer Profile Creator Governance Caller";
const workflowRef = `${repo}/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main`;
const action = "process_architect_documentary_preflight_v1";
const code = "PERFIL-PROCESS-ARCHITECT-LF";
const path = "profiles/process_architect";
const tree = "4dc4f9014895a5a29c61a9d1f44ceb65bc156767";
const candidateTree = "cf869d8f86129ae8cbe30d6ca77573e81edc8100";
const documentaryMethod = "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1";
const main = "a".repeat(40), rootTree = "b".repeat(40), profiles = "c".repeat(40);
const receipt = "d".repeat(64);
const edgeBase = "https://supabase.example.test";
const role = "fixture-service-role";
const github = `https://api.github.com/repos/${repo}`;
const claims = { repository: repo, repository_id: "1244397752", workflow, ref: "refs/heads/main",
  workflow_ref: workflowRef, event_name: "workflow_dispatch", run_id: "987", workflow_sha: "e".repeat(40) };
const verification = globalThis.lfTestJwt = { payload: claims };
const hooks = registerHooks({
  resolve(specifier, context, next) {
    if (specifier.startsWith("jsr:")) return { url: "data:text/javascript,", shortCircuit: true };
    if (specifier === "npm:jose@6.0.11") {
      const mock = `export const createRemoteJWKSet = () => null;
        export async function jwtVerify(token) {
          if (token !== "valid-fixture-token") throw new Error("bad signature");
          return {payload: globalThis.lfTestJwt.payload};
        }`;
      return { url: "data:text/javascript," + encodeURIComponent(mock), shortCircuit: true };
    }
    return next(specifier, context);
  },
});

let handler;
globalThis.Deno = {
  env: { get: (name) => ({ SUPABASE_URL: edgeBase, SUPABASE_SERVICE_ROLE_KEY: role })[name] },
  serve: (fn) => { handler = fn; },
};
await import("./index.ts");
const runtime = handler;
await import("../lf-profile-creator-governance-caller-v1/index.ts");
const edge = handler;
hooks.deregister();

const createReceipt = {
  schema_version: "LF_ROUTER_GOVERNED_CALLER_ROUTE_V1",
  router: "ACT-0001", status: "ROUTER_REDERIVED",
  caller_code: "CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1",
  downstream_execution_allowed: false, semantic_result_effect_authority: false, semantic_result_route_authority: false,
  semantic_request: { positive_target_refs: [code] },
  semantic_receipt_sha256: receipt,
  router_result: { status: "READY_TO_EXECUTE", router: "ACT-0001", asset_type: "PERFIL", action_code: "PROFILE_CREATE",
    operation_code: "CREACION_PERFIL_LF", next_step: { step_id: "init_execution" } },
};
const listing = (sha, name, child) => ({ sha, truncated: false, tree: [{ path: name, sha: child, type: "tree", mode: "040000" }] });
const fixture = {
  "/git/ref/heads/main": { ref: "refs/heads/main", object: { sha: main, type: "commit" } },
  [`/git/commits/${main}`]: { sha: main, tree: { sha: rootTree } },
  [`/git/trees/${rootTree}`]: listing(rootTree, "profiles", profiles),
  [`/git/trees/${profiles}`]: listing(profiles, "process_architect", tree),
};

function setup({ router = createReceipt, githubOverrides = {}, jwt = claims } = {}) {
  verification.payload = jwt;
  const calls = { runtime: [], github: [], router: [] };
  globalThis.fetch = async (url, init = {}) => {
    if (url === `${edgeBase}/functions/v1/run-creacion-perfil-lf`) {
      calls.runtime.push(JSON.parse(init.body));
      return runtime(new Request(url, init));
    }
    if (url.startsWith(github)) {
      const suffix = url.slice(github.length);
      assert.ok(suffix in fixture, suffix);
      assert.equal(init.method ?? "GET", "GET");
      calls.github.push(suffix);
      return Response.json({ ...fixture, ...githubOverrides }[suffix]);
    }
    if (url === `${edgeBase}/rest/v1/rpc/lf_router_governed_caller_route_v1`) {
      calls.router.push(JSON.parse(init.body));
      return Response.json(router);
    }
    throw new Error(`unexpected network effect: ${url}`);
  };
  return calls;
}

function call(handler, payload = { action }, token = "valid-fixture-token") {
  return handler(new Request(edgeBase, { method: "POST", headers: { authorization: `Bearer ${token}` },
    body: JSON.stringify(payload) }));
}

test("verified OIDC and GitHub source bind the exact read-only route", async () => {
  const calls = setup();
  const response = await call(edge);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    outcome: "DOCUMENTARY_PROFILE_ROUTE_VERIFIED", target_code: code, target_path: path,
    main_revision: main, profile_source_tree_sha: tree, profile_source_phase: "BASELINE_PREPARATION",
    candidate_source_tree_sha: candidateTree, router_caller_code: createReceipt.caller_code,
    semantic_receipt_sha256: receipt, downstream_execution_allowed: false,
    production_authorized: false, runtime_enabled: false, promotion_authorized: false, write_executed: false,
  });
  assert.equal(calls.github.length, 4);
  assert.deepEqual(calls.router, [{
    p_caller: { method: documentaryMethod, repository: repo, workflow_ref: workflowRef,
      run_id: claims.run_id, workflow_sha: claims.workflow_sha,
      production_authorized: false, runtime_enabled: false, promotion_authorized: false },
    p_target_code: code, p_target_path: path,
  }]);
});

test("a missing caller stays blocked through the OIDC caller", async () => {
  setup({ router: { status: "BLOCKED", blocking_code: "BLOCK_GOVERNED_CALLER_NOT_REGISTERED" } });
  const response = await call(edge);
  assert.equal(response.status, 409);
  assert.deepEqual(await response.json(), {
    outcome: "BLOCKED", code: "BLOCK_GOVERNED_CALLER_NOT_REGISTERED", write_executed: false,
  });
});

test("a different or truncated tree stops before the Router", async () => {
  for (const observed of [listing(profiles, "process_architect", "f".repeat(40)),
    { ...fixture[`/git/trees/${profiles}`], truncated: true }]) {
    const calls = setup({ githubOverrides: { [`/git/trees/${profiles}`]: observed } });
    const response = await call(edge);
    assert.equal(response.status, 409);
    assert.equal((await response.json()).code, "PROFILE_CREATE_PUBLISHED_TREE_MISMATCH");
    assert.deepEqual(calls.router, []);
  }
});

test("only the exact main OIDC caller and the fixed action can reach the runtime", async () => {
  const wrongIssuer = setup();
  assert.notEqual((await call(edge, { action }, "invalid-fixture-token")).status, 200);
  assert.deepEqual(wrongIssuer.runtime, []);
  const wrongRef = setup({ jwt: { ...claims, ref: "refs/heads/other" } });
  assert.notEqual((await call(edge)).status, 200);
  assert.deepEqual(wrongRef.runtime, []);
  const extraField = setup();
  assert.equal((await call(edge, { action, target_code: "PERFIL-OTHER" })).status, 400);
  assert.deepEqual(extraField.runtime, []);
});

test("a changed target or effect claim cannot become a verified route", async () => {
  for (const patch of [{ semantic_request: { positive_target_refs: ["PERFIL-OTHER"] } },
    { semantic_result_effect_authority: true }, { semantic_result_route_authority: true },
    { downstream_execution_allowed: true }, { semantic_request: { positive_target_refs: ["PERFIL-PROCESS-ARCHITECT"] } },
    { router_result: { ...createReceipt.router_result, status: "BLOCKED", blocking_code: "BLOCK_OPERATION_QUALIFICATION_REQUIRED" } },
    { router_result: { ...createReceipt.router_result, router: "OTHER" } },
    { router_result: { ...createReceipt.router_result, asset_type: "SKILL" } }]) {
    setup({ router: { ...createReceipt, ...patch } });
    const response = await call(edge);
    assert.equal(response.status, 409);
    assert.equal((await response.json()).code, "PROFILE_CREATE_ROUTER_BINDING_INVALID");
  }
});

test("the documentary method cannot invoke a mutation action on the runtime", async () => {
  const calls = setup();
  const response = await call(runtime, { action: "initialize_profile_creation_v1",
    caller: { method: documentaryMethod, repository: repo, workflow_ref: workflowRef,
      run_id: claims.run_id, workflow_sha: claims.workflow_sha } }, role);
  assert.equal(response.status, 403);
  assert.equal((await response.json()).code, "GOVERNED_CALLER_WORKFLOW_INVALID");
  assert.deepEqual(calls.github, []);
  assert.deepEqual(calls.router, []);
});

test("published candidate has a distinct phase and never grants a write", async () => {
  const calls = setup({ githubOverrides: { [`/git/trees/${profiles}`]: listing(profiles, "process_architect", candidateTree) } });
  const response = await call(edge);
  assert.equal(response.status, 200);
  const result = await response.json();
  assert.equal(result.profile_source_phase, "PUBLISHED_READBACK");
  assert.equal(result.profile_source_tree_sha, candidateTree);
  assert.equal(result.candidate_source_tree_sha, candidateTree);
  assert.equal(result.write_executed, false);
  assert.equal(result.downstream_execution_allowed, false);
  assert.equal(calls.router[0].p_caller.profile_source_phase, undefined);
});

test("the Creator retains artifact evidence and the Router receives only routing identity and no effects", async () => {
  const calls = setup({ githubOverrides: { [`/git/trees/${profiles}`]: listing(profiles, "process_architect", candidateTree) } });
  const response = await call(edge);
  assert.equal(response.status, 200);
  const observed = calls.router[0];
  assert.equal(observed.p_target_code, code);
  assert.equal(observed.p_target_path, path);
  for (const key of ["profile_source_phase", "profile_source_tree_sha", "candidate_source_tree_sha"]) {
    assert.equal(observed.p_caller[key], undefined);
  }
  for (const key of ["production_authorized", "runtime_enabled", "promotion_authorized"]) {
    assert.equal(observed.p_caller[key], false);
  }
});

test("superseded candidate is not a valid published readback", async () => {
  const calls = setup({ githubOverrides: { [`/git/trees/${profiles}`]: listing(profiles, "process_architect", "79982fbf829bd5bb92b08f0fa14cd095369f1eae") } });
  const response = await call(edge);
  assert.equal(response.status, 409);
  assert.equal((await response.json()).code, "PROFILE_CREATE_PUBLISHED_TREE_MISMATCH");
  assert.deepEqual(calls.router, []);
});

test("previous candidate 4c10360 is not a valid published readback after the step-180 repair", async () => {
  const calls = setup({ githubOverrides: { [`/git/trees/${profiles}`]: listing(profiles, "process_architect", "4c10360078797b9a546b8345ab063d540f6d418a") } });
  const response = await call(edge);
  assert.equal(response.status, 409);
  assert.equal((await response.json()).code, "PROFILE_CREATE_PUBLISHED_TREE_MISMATCH");
  assert.deepEqual(calls.router, []);
});

test("previous candidate 3cc3011 is not a valid published readback after the local-check property repair", async () => {
  const calls = setup({ githubOverrides: { [`/git/trees/${profiles}`]: listing(profiles, "process_architect", "3cc3011d49ef8891c087b818d33f765865568fd0") } });
  const response = await call(edge);
  assert.equal(response.status, 409);
  assert.equal((await response.json()).code, "PROFILE_CREATE_PUBLISHED_TREE_MISMATCH");
  assert.deepEqual(calls.router, []);
});
