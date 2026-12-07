export const DOCUMENTARY_CREATOR_METHOD = "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1";
const CODE = "PERFIL-PROCESS-ARCHITECT-LF";
const PATH = "profiles/process_architect";
const TREE = "4dc4f9014895a5a29c61a9d1f44ceb65bc156767";
const CANDIDATE_TREE = "4c10360078797b9a546b8345ab063d540f6d418a";
const CALLER_CODE = "CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1";
const SHA40 = /^[0-9a-f]{40}$/;
const SHA64 = /^[0-9a-f]{64}$/;

type GithubReader = (path: string, label: string) => Promise<any>;
type RouterReader = (caller: Record<string, unknown>, targetCode: string, targetPath: string) => Promise<any>;

function blocked(code: string) {
  return { outcome: "BLOCKED", code, write_executed: false };
}

async function childTree(readGithub: GithubReader, parentSha: string, name: string): Promise<string | null> {
  const listing = await readGithub(`/git/trees/${parentSha}`, "PROFILE_CREATE_GITHUB_TREE");
  if (listing?.sha !== parentSha || listing?.truncated !== false || !Array.isArray(listing?.tree)) {
    return null;
  }
  const entries = listing.tree.filter((entry: any) => entry?.path === name);
  if (entries.length !== 1 || entries[0].type !== "tree" || entries[0].mode !== "040000"
      || typeof entries[0].sha !== "string" || !SHA40.test(entries[0].sha)) {
    return null;
  }
  return entries[0].sha;
}

export async function verifyProcessArchitectPreflight(
  caller: Record<string, unknown>,
  readGithub: GithubReader,
  readRouter: RouterReader,
) {
  if (caller.method !== DOCUMENTARY_CREATOR_METHOD) return blocked("PROFILE_CREATE_DOCUMENTARY_METHOD_REQUIRED");
  const ref = await readGithub("/git/ref/heads/main", "PROFILE_CREATE_GITHUB_MAIN");
  const main = ref?.object?.sha;
  if (ref?.ref !== "refs/heads/main" || ref?.object?.type !== "commit"
      || typeof main !== "string" || !SHA40.test(main)) {
    return blocked("PROFILE_CREATE_MAIN_REVISION_UNRESOLVED");
  }
  const commit = await readGithub(`/git/commits/${main}`, "PROFILE_CREATE_GITHUB_COMMIT");
  const rootSha = commit?.tree?.sha;
  if (commit?.sha !== main || typeof rootSha !== "string" || !SHA40.test(rootSha)) {
    return blocked("PROFILE_CREATE_MAIN_TREE_UNRESOLVED");
  }
  const profiles = await childTree(readGithub, rootSha, "profiles");
  const tree = profiles ? await childTree(readGithub, profiles, "process_architect") : null;
  if (tree !== TREE && tree !== CANDIDATE_TREE) return blocked("PROFILE_CREATE_PUBLISHED_TREE_MISMATCH");
  const phase = tree === TREE ? "BASELINE_PREPARATION" : "PUBLISHED_READBACK";

  const governed = await readRouter({
    ...caller,
    profile_source_tree_sha: tree,
    profile_source_phase: phase,
    candidate_source_tree_sha: CANDIDATE_TREE,
    production_authorized: false,
    runtime_enabled: false,
    promotion_authorized: false,
  }, CODE, PATH);
  if (governed?.status !== "ROUTER_REDERIVED") {
    const code = governed?.blocking_code;
    return blocked(typeof code === "string" && /^BLOCK_[A-Z0-9_]+$/.test(code)
      ? code : "PROFILE_CREATE_ROUTER_REDERIVATION_REQUIRED");
  }
  const result = governed.router_result;
  const targets = governed.semantic_request?.positive_target_refs;
  if (governed.schema_version !== "LF_ROUTER_GOVERNED_CALLER_ROUTE_V1" || governed.router !== "ACT-0001"
      || governed.caller_code !== CALLER_CODE
      || governed.downstream_execution_allowed !== false || governed.semantic_result_effect_authority !== false
      || governed.semantic_result_route_authority !== false
      || !Array.isArray(targets) || targets.length !== 1 || targets[0] !== CODE
      || typeof governed.semantic_receipt_sha256 !== "string" || !SHA64.test(governed.semantic_receipt_sha256)
      || result?.status !== "READY_TO_EXECUTE" || result?.router !== "ACT-0001"
      || result?.asset_type !== "PERFIL" || result?.action_code !== "PROFILE_CREATE"
      || result?.operation_code !== "CREACION_PERFIL_LF" || result?.next_step?.step_id !== "init_execution") {
    return blocked("PROFILE_CREATE_ROUTER_BINDING_INVALID");
  }
  return {
    outcome: "DOCUMENTARY_PROFILE_ROUTE_VERIFIED",
    target_code: CODE,
    target_path: PATH,
    profile_source_tree_sha: tree,
    profile_source_phase: phase,
    candidate_source_tree_sha: CANDIDATE_TREE,
    main_revision: main,
    router_caller_code: CALLER_CODE,
    semantic_receipt_sha256: governed.semantic_receipt_sha256,
    downstream_execution_allowed: false,
    production_authorized: false,
    runtime_enabled: false,
    promotion_authorized: false,
    write_executed: false,
  };
}
