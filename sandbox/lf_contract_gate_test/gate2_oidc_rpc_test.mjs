import {stripTypeScriptTypes as strip} from 'node:module'
import {readFileSync as read} from 'node:fs'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
for(let path of ['caller.ts','profile_continuation.ts'])strip(read(new URL('../../supabase/functions/lf-profiles-governance-caller-v1/'+path,import.meta.url),'utf8'),{mode:'transform'})
let a=read(new URL('../../supabase/functions/lf-profiles-governance-caller-v1/profile_continuation.ts',import.meta.url),'utf8')
let fn=Function('const SHA40_RE=/^[a-f0-9]{40}$/;'+strip(a.slice(a.indexOf('export function withVerifiedRpc'),a.indexOf('export async function handleProfileContinuation')).replace('export ',''))+';return withVerifiedRpc')()
let c={repository:'org/repo',serviceRoleKey:'test',supabaseUrl:'https://test.invalid'},id={method:'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',repository:c.repository,workflow_ref:c.repository+'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main',run_id:'123456',workflow_sha:'1'.repeat(40)}
for(let bad of ['','repository','run_id','workflow_ref','workflow_sha','method']){
let body='{"p_handoff":"á"}',h=await fn(c,(_,i)=>new Headers(i.headers),bad?{...id,[bad]:'invalid'}:id)(c.supabaseUrl+'/rest/v1/rpc/lf_profile_execution_begin_from_handoff_v1',{method:'POST',headers:{authorization:'Bearer test'},body})
assert.equal(h.get('x-lf-rpc-sha256'),bad?null:createHash('sha256').update(body).digest('hex'))
assert.equal(h.get('x-lf-oidc-run'),bad?null:id.run_id)}
console.log('6/6')
