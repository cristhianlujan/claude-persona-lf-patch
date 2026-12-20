/**
 * Server-verified inputs for the Profile update `post_merge_reconcile` step.
 *
 * The caller only names the merged pull request and its merge commit. Every value that reaches the
 * catalog reconciliation (`lf_profile_update_post_merge_reconcile_v1`) is derived here from GitHub:
 * the PR must be merged into main with exactly that merge commit, main must still contain it, and the
 * entrypoint/manifest blob SHAs and the profile pack id are read from the merge commit itself.
 * The module is pure with an injected `gh` reader so it can be tested without network access.
 */
export const RECONCILE_RESOLVER = "GITHUB_PUBLIC_API_MERGED_PR_EXACT_COMMIT_V1";

const SHA40 = /^[0-9a-f]{40}$/;
const ROOT = /^profiles\/[a-z0-9][a-z0-9_-]{1,100}$/;

export type GitHubReader = (path: string) => Promise<any>;
export type Reconcile =
  | { ok: true; args: { merge_sha: string; entrypoint_sha: string; manifest_sha: string | null; profile_pack_id: string; pr_number: number } }
  | { ok: false; code: string };

type Input = { repository: string; targetRootPath: string; evidence: Record<string, unknown>; gh: GitHubReader };

async function safe<T>(read: () => Promise<T>): Promise<T | null> {
  try { return await read(); } catch { return null; }
}

export async function verifyPostMergeReconcile(input: Input): Promise<Reconcile> {
  const { repository, targetRootPath, evidence, gh } = input;
  if (!ROOT.test(targetRootPath)) return { ok: false, code: "RECONCILE_TARGET_ROOT_INVALID" };
  const mergeSha = String(evidence.merge_sha ?? "").trim().toLowerCase();
  const prNumber = Number(evidence.pr_number);
  if (!SHA40.test(mergeSha)) return { ok: false, code: "RECONCILE_MERGE_SHA_INVALID" };
  if (!Number.isInteger(prNumber) || prNumber <= 0) return { ok: false, code: "RECONCILE_PR_NUMBER_INVALID" };

  const pr = await safe(() => gh(`/pulls/${prNumber}`));
  if (!pr) return { ok: false, code: "RECONCILE_PR_NOT_FOUND" };
  if (pr.merged !== true || pr.base?.ref !== "main" || pr.base?.repo?.full_name !== repository) return { ok: false, code: "RECONCILE_PR_NOT_MERGED_INTO_MAIN" };
  if (String(pr.merge_commit_sha ?? "").toLowerCase() !== mergeSha) return { ok: false, code: "RECONCILE_MERGE_SHA_MISMATCH" };

  const compare = await safe(() => gh(`/compare/${mergeSha}...main`));
  if (!compare || !["identical", "ahead"].includes(String(compare.status))) return { ok: false, code: "RECONCILE_MERGE_NOT_ON_MAIN" };

  const entry = await safe(() => gh(`/contents/${targetRootPath}/SKILL.md?ref=${mergeSha}`));
  const entrypointSha = String(entry?.sha ?? "");
  if (!SHA40.test(entrypointSha)) return { ok: false, code: "RECONCILE_PROFILE_BLOBS_MISSING" };

  const manifestFile = await safe(() => gh(`/contents/${targetRootPath}/manifest.json?ref=${mergeSha}`));
  let manifestSha: string | null = null;
  let pack = "";
  if (manifestFile) {
    manifestSha = String(manifestFile.sha ?? "");
    if (!SHA40.test(manifestSha)) return { ok: false, code: "RECONCILE_PROFILE_BLOBS_MISSING" };
    let manifest: any;
    try {
      if (manifestFile.encoding !== "base64") throw new Error("encoding");
      manifest = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(String(manifestFile.content).replace(/\s/g, "")), (c) => c.charCodeAt(0))));
    } catch { return { ok: false, code: "RECONCILE_MANIFEST_UNPARSEABLE" }; }
    pack = typeof manifest?.profile_pack_id === "string" ? manifest.profile_pack_id.trim() : "";
  } else {
    // A pack without manifest.json is accepted only when the profile directory itself is readable and
    // really has no manifest.json (a failed read must never be mistaken for an absent manifest); the
    // pack id is then the one the entrypoint declares.
    const listing = await safe(() => gh(`/contents/${targetRootPath}?ref=${mergeSha}`));
    if (!Array.isArray(listing) || listing.some((f: any) => f?.name === "manifest.json")) return { ok: false, code: "RECONCILE_PROFILE_BLOBS_MISSING" };
    try {
      if (entry.encoding !== "base64") throw new Error("encoding");
      const skill = new TextDecoder().decode(Uint8Array.from(atob(String(entry.content).replace(/\s/g, "")), (c) => c.charCodeAt(0)));
      pack = skill.match(/^Profile Pack ID:\s*([A-Za-z0-9_.-]+)\s*$/m)?.[1] ?? "";
    } catch { return { ok: false, code: "RECONCILE_PROFILE_PACK_ID_MISSING" }; }
  }
  if (!pack) return { ok: false, code: "RECONCILE_PROFILE_PACK_ID_MISSING" };

  return { ok: true, args: { merge_sha: mergeSha, entrypoint_sha: entrypointSha, manifest_sha: manifestSha, profile_pack_id: pack, pr_number: prNumber } };
}

/** Read-only continuity assessment. Neither a qualification nor permission to activate. */
export async function profileContinuity(input: {
  profile: string; root: string; repo: string; merged: string;
  binding: any; gh: GitHubReader; rpc: (name: string, args: Record<string, unknown>) => Promise<any>;
}) {
  const {profile, root, repo, merged, binding, gh, rpc} = input;
  const base = {profile, merged, effect_authority: false, qualification_granted: false};
  const failures: string[] = [];
  const modes = ["GPT_NATIVE", "CLAUDE_NATIVE"];
  const [source, ...admissions] = await Promise.all([
    safe(() => rpc("lf_profile_execution_source_eligibility_v1", {p_profile_code: profile})),
    ...modes.map(mode => safe(() => rpc("lf_profile_execution_executor_admission_v1",
      {p_profile_code: profile, p_executor_mode: mode})))
  ]);
  if (source?.eligible !== true) failures.push(source?.reason || "REREAD_SOURCE_ELIGIBILITY");
  admissions.forEach((a, i) => {
    if (a?.admitted !== true) failures.push(modes[i] + ":" + (a?.code || "REREAD_ADMISSION"));
  });
  if (!ROOT.test(root) || !SHA40.test(merged) || !binding || binding.profile_code !== profile ||
      binding.repo !== repo || binding.repo_path !== root || !SHA40.test(binding.commit_sha) ||
      !Array.isArray(binding.readback_files) || !binding.readback_files.length) {
    return {...base, failures: [...failures, "RECOVER_QUALIFIED_SOURCE"], next_action: "VERIFY_SOURCE_BINDING"};
  }
  const prior = new Map<string, string>();
  for (const f of binding.readback_files) {
    if (typeof f?.path !== "string" || !f.path.startsWith(root + "/") || prior.has(f.path) ||
        f.path.split("/").some((p: string) => !p || p === "." || p === "..") ||
        f.commit_sha !== binding.commit_sha || !SHA40.test(f.file_sha)) {
      failures.push("REREAD_QUALIFIED_INVENTORY");
    } else prior.set(f.path, f.file_sha);
  }
  if (!prior.has(root + "/SKILL.md")) failures.push("CHECK_QUALIFIED_ENTRYPOINT");
  const read = async (revision: string) => {
    // Resolve only the requested subtree. Unrelated main commits must not invalidate it.
    const folders = await gh("/contents/profiles?ref=" + revision);
    if (!Array.isArray(folders)) return null;
    const match = folders.filter(f => f?.path === root && f.type === "dir");
    return match.length === 1 && SHA40.test(match[0].sha) ? match[0].sha : null;
  };
  const [original, current, main] = await Promise.all([binding.commit_sha, merged, "main"].map(r => safe(() => read(r))));
  if (!original || !current || !main) failures.push("REFETCH_PROFILE_SUBTREES");
  if (current && main && current !== main) failures.push("REBIND_CHANGED_MAIN_PROFILE");
  const delta: string[] = [];
  const inventory = async (tree: string) => {
    const data = await gh("/git/trees/" + tree + "?recursive=1");
    if (data?.sha !== tree || data.truncated !== false || !Array.isArray(data.tree)) return null;
    const files = new Map<string, string>();
    for (const item of data.tree) {
      if (item?.type === "tree") continue;
      if (item?.type !== "blob" || !["100644","100755"].includes(item.mode) ||
          typeof item.path !== "string" || item.path.split("/").some((p: string) => !p || p === "." || p === "..") ||
          !SHA40.test(item.sha) || files.has(root + "/" + item.path)) return null;
      files.set(root + "/" + item.path, item.mode + ":" + item.sha);
    }
    return files.has(root + "/SKILL.md") ? files : null;
  };
  // Identical immutable tree IDs need a single inventory read. Never cache errors across operations.
  const previousRead = original ? safe(() => inventory(original)) : null;
  const currentRead = original === current ? previousRead : current ? safe(() => inventory(current)) : null;
  const [oldFiles, newFiles] = await Promise.all([previousRead, currentRead]);
  if (!oldFiles || !newFiles) failures.push("FETCH_COMPLETE_PROFILE_INVENTORIES");
  else {
    if (oldFiles.size !== prior.size || [...prior].some(([p, sha]) => oldFiles.get(p)?.slice(7) !== sha))
      failures.push("RECONCILE_QUALIFIED_INVENTORY");
    for (const path of new Set([...oldFiles.keys(), ...newFiles.keys()]))
      if (oldFiles.get(path) !== newFiles.get(path)) delta.push(path);
  }
  const incomplete = failures.some(f => /^(REFETCH_|REBIND_|FETCH_|RECONCILE_|CHECK_|REREAD_)/.test(f));
  const next_action = incomplete ? "REFRESH_EVIDENCE" : delta.length ? "REQUALIFY_CHANGED_SCOPE" :
    failures.length ? "RECONCILE_ADMISSION" : "PRESERVE_VERIFIED_BINDING";
  return {...base, qualified_commit: binding.commit_sha, qualified_tree: original, merged_tree: current,
    main_tree: main, changed_paths: delta.sort(), failures, next_action,
    unchanged_files: incomplete || !oldFiles || !newFiles ? [] :
      [...oldFiles.keys()].filter(path => oldFiles.get(path) === newFiles.get(path)).sort()};
}

/** Report the outstanding action from step 115 without repeating reads or changing admission. */
export function continuityNextGate(receipt: any): string | undefined {
  const action = receipt?.profile_continuity?.next_action;
  if (receipt?.reconciliation_source !== RECONCILE_RESOLVER || receipt.catalog_reconciled !== true ||
      typeof action !== "string" || !action || action === "PRESERVE_VERIFIED_BINDING") return;
  return action;
}
