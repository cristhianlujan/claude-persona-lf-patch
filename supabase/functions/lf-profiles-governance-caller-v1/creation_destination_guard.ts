/** Candidate fragment for trustedSkillContext in the EXISTING profile continuation Edge.
 * Only attests absence at a specific GitHub tree; grants NO route/effect authority.
 * Caller must be derived by the existing authenticated OIDC boundary, never from model input.
 * Scope: newly proposed top-level package roots only; existing candidate trees are not admitted here.
 * No new endpoint, invocation or writer. Do not enable until DB gates and consumer are ready.
 */
type Payload = Record<string, unknown>;
type GithubGet = (path: string) => Promise<{ok: boolean; data: unknown}>;
type Caller = {method: string; repository: string; workflow_ref: string; run_id: string; workflow_sha: string};
type Result = {ok: true; context: Payload} | {ok: false; code: string};
const SHA40 = /^[a-f0-9]{40}$/;
const ROOT = /^[a-z0-9][a-z0-9_-]*$/;
const PROFILE_CODE = /^PERFIL-[A-Z0-9-]+-LF$/;
type CreationSkill = 'PROFILE_CREATE_APPLY' | 'SKILL_CREATE_APPLY';
const CODE = /^[A-Z][A-Z0-9_-]{3,159}$/;
const METHOD = 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1';
const WORKFLOW = '/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main';
const CONTENTS_MAX = 1000; // GitHub Contents API directory response limit, not a business setting.
const REJECT = (code: string): Result => ({ok:false,code});
function object(v: unknown): v is Payload { return !!v && typeof v === 'object' && !Array.isArray(v); }

export async function attestCreationDestination(
  skill: CreationSkill, repository: string, get: GithubGet, targetCode: unknown, targetPath: unknown,
  caller: Caller | undefined,
): Promise<Result> {
  if (skill !== 'PROFILE_CREATE_APPLY' && skill !== 'SKILL_CREATE_APPLY') return REJECT('CREATION_SKILL_UNSUPPORTED');
  const parent = skill === 'PROFILE_CREATE_APPLY' ? 'profiles' : 'skills';
  const codePattern = skill === 'PROFILE_CREATE_APPLY' ? PROFILE_CODE : CODE;
  // Caller identity is injected by the existing transport. This guard checks shape/binding,
  // NOT signature authenticity. That remains at the authenticated OIDC entry point.
  if (!caller || caller.repository !== repository || caller.method !== METHOD ||
      caller.workflow_ref !== repository + WORKFLOW || !/^[1-9][0-9]*$/.test(caller.run_id) ||
      !SHA40.test(caller.workflow_sha)) return REJECT('CREATION_CALLER_UNBOUND');
  if (typeof targetCode !== 'string' || !codePattern.test(targetCode) ||
      typeof targetPath !== 'string' || !targetPath.startsWith(parent + '/') || !ROOT.test(targetPath.slice(parent.length+1)))
    return REJECT('CREATION_TARGET_INVALID');
  const repo = `/repos/${repository}`;
  try {
    const ref = await get(`${repo}/git/ref/heads/main`);
    const obj = object(ref.data) && object(ref.data.object) ? ref.data.object : null;
    const main = obj?.sha;
    if (!ref.ok || typeof main !== 'string' || !SHA40.test(main))
      return REJECT('CREATION_MAIN_UNRESOLVED');
    // Never infer absence from a failed GET of the desired path. Prove it by a successful
    // listing of the existing parent directory at immutable main SHA. Reject capped listing.
    const listed = await get(`${repo}/contents/${parent}?ref=${main}`);
    if (!listed.ok || !Array.isArray(listed.data) || listed.data.length >= CONTENTS_MAX)
      return REJECT('CREATION_INVENTORY_INCOMPLETE');
    const seen = new Set<string>();
    for (const e of listed.data) {
      if (!object(e) || typeof e.name !== 'string' || !e.name || /[\/\\\x00-\x1f]/.test(e.name) ||
          e.name === '.' || e.name === '..' || e.path !== `${parent}/${e.name}` ||
          typeof e.sha !== 'string' || !SHA40.test(e.sha) ||
          !['file','dir','symlink','submodule'].includes(String(e.type)))
        return REJECT('CREATION_INVENTORY_INVALID');
      const folded = e.name.toLowerCase();
      if (seen.has(folded)) return REJECT('CREATION_INVENTORY_AMBIGUOUS');
      seen.add(folded);
    }
    if (seen.has(targetPath.slice(parent.length+1).toLowerCase()))
      return REJECT('CREATION_DESTINATION_EXISTS');
    // Detect observed main movement across the read. Pre-write MUST revalidate this binding
    // in the existing pre_write_execution_binding_gate; this is not a reservation or lock.
    const end = await get(`${repo}/git/ref/heads/main`);
    const endSha = object(end.data) && object(end.data.object) ? end.data.object.sha : null;
    if (!end.ok || endSha !== main) return REJECT('CREATION_MAIN_DRIFT');
    return {ok:true,context:{main_sha:main,caller:{...caller},github_destination:{
      target_code:targetCode,root_path:targetPath,parent_path:parent,main_sha:main,
      absence_verified:true,method:'EXACT_REVISION_PARENT_DIRECTORY_INVENTORY',
      inventory_count:listed.data.length,
    }}};
  } catch { return REJECT('CREATION_GITHUB_READ_FAILED'); }
}
