"""Candidate governed publication adapter for an authorized Git/gh host.
No model API, credential creation, direct database writes, direct merges or
force push. Native source and Supabase RO resolvers are injected by the host;
this file does not manufacture their results. Historical batches are forbidden.
"""
import base64, fcntl, json, os, re, shutil, subprocess, time, sys, random
from pathlib import Path
from contextlib import contextmanager
from saly_ingreso import (GateError, require, canonical, digest, atomic_write,
    manifest, integrity, source_gate, resolve_predecessor, is_sha, retry_gate)
from batch_contract import compile_batch, verify_input
from compiler import sql_value

REPO='cristhianlujan/claude-persona-lf-patch'
PLAN='sandbox/lf_contract_gate_test/s28_ci_lane_router/emit_ci_execution_plan_v2.py'
PG17='sandbox/lf_contract_gate_test/nucleo_ci/run_pg17.py'
CHECKS='sandbox/lf_contract_gate_test/migration_merge_train/lf_train_required_pre_apply_checks_v1.json'
TRAIN='lf-migration-merge-train.yml'

def sha_git(x):return isinstance(x,str) and bool(re.fullmatch(r'[a-f0-9]{40}',x))

class GitHost:
    def __init__(self,root,config):
        self.root=Path(root).resolve();self.config=config
        # Timeouts/interval come from the host's verified configuration, not a guessed default.
        require(isinstance(config,dict) and all(type(config.get(k)) is int and config[k]>0 for k in ('command_timeout_s','pase_timeout_s','pg17_timeout_s','checks_timeout_s','train_timeout_s','poll_interval_s','retry_backoff_base_s')),'SALY_CONFIG_UNVERIFIED','publication timing config missing')
        require(type(config.get('infra_retry_limit')) is int and 0<=config['infra_retry_limit']<=1 and type(config.get('functional_correction_limit')) is int and 0<=config['functional_correction_limit']<=2,'SALY_CONFIG_UNVERIFIED','retry limits not configured or exceed owner maxima')
    def run(self,args,*,timeout=None,code='SALY_COMMAND_FAILED',ok=True):
        try:p=subprocess.run(args,cwd=self.root,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=timeout or self.config['command_timeout_s'])
        except FileNotFoundError as e:raise GateError('SALY_PUBLISH_TOOL_UNAVAILABLE',str(e)) from e
        except subprocess.TimeoutExpired as e:raise GateError('SALY_COMMAND_TIMEOUT',str(e)) from e
        if ok and p.returncode:raise GateError(code,(p.stderr or p.stdout).decode('utf8','replace').strip())
        return p
    def git(self,*args,**kw):return self.run(['git',*args],**kw)
    def gh(self,*args,**kw):return self.run(['gh',*args],**kw)
    def api(self,path):return json.loads(self.gh('api',f'repos/{REPO}/{path}').stdout)
    def paged(self,path):return json.loads(self.gh('api','--paginate','--slurp',f'repos/{REPO}/{path}').stdout)
    def preflight(self):
        require(self.root.is_dir(),'SALY_GIT_ROOT_UNAVAILABLE',str(self.root))
        require(shutil.which('git') is not None,'SALY_PUBLISH_TOOL_UNAVAILABLE','git missing')
        origin=self.git('remote','get-url','origin',code='SALY_GIT_ROOT_UNAVAILABLE').stdout.decode().strip()
        require(origin.rstrip('/').removesuffix('.git') in ('https://github.com/'+REPO,'git@github.com:'+REPO),'SALY_REPO_MISMATCH',origin)
        self.git('fetch','origin','main',code='SALY_GIT_FETCH_FAILED')
        require(shutil.which('gh') is not None,'SALY_PUBLISH_TOOL_UNAVAILABLE','gh missing')
        self.gh('auth','status',code='SALY_GITHUB_AUTH_UNAVAILABLE')
        require(not self.git('status','--porcelain').stdout.strip(),'SALY_HEAD_STALE','dedicated clone contains uncommitted files')
        return self.main()
    def main(self):return self.git('rev-parse','origin/main').stdout.decode().strip()
    def head(self):return self.git('rev-parse','HEAD').stdout.decode().strip()
    def branch(self):return self.git('branch','--show-current').stdout.decode().strip()
    def merge_base(self):return self.git('merge-base','HEAD','origin/main').stdout.decode().strip()
    def ensure_current(self):
        self.git('fetch','origin','main',code='SALY_GIT_FETCH_FAILED')
        return self.merge_base()==self.main()
    def integrate(self):
        require(not self.git('status','--porcelain').stdout.strip(),'SALY_HEAD_STALE','dirty before integrating main')
        self.git('merge','--no-edit','origin/main',code='SALY_MAIN_INTEGRATION_FAILED')
        require(self.merge_base()==self.main(),'SALY_HEAD_STALE','main not integrated')
    def required_checks(self):
        data=json.loads(self.git('show','origin/main:'+CHECKS).stdout)
        require(isinstance(data.get('required_checks'),list) and data['required_checks'],'SALY_CONFIG_UNVERIFIED','trusted main required checks absent')
        return set(data['required_checks'])
    def plan(self,artifact_paths,state_dir):
        head,base,main=self.head(),self.merge_base(),self.main()
        require(sha_git(head) and base==main,'SALY_HEAD_STALE','exact candidate not based on main')
        require(not self.git('status','--porcelain').stdout.strip(),'SALY_HEAD_STALE','dirty candidate')
        changed=set(self.git('diff','--name-only',base,head).stdout.decode().splitlines())
        require(changed==set(artifact_paths),'SALY_CHANGESET_INVALID',str(sorted(changed^set(artifact_paths))))
        plan=Path(state_dir)/f'plan-{head}.json';plan.parent.mkdir(parents=True,exist_ok=True)
        self.run([sys.executable,PLAN,'--repo-root','.', '--head',head,'--base',base,'--authority-current-revision',main,'--event-name','pull_request','--event-action','synchronize','--ref-name',self.branch(),'--output-json',str(plan)],code='SALY_PASE_LOCAL_FAILED',timeout=self.config['pase_timeout_s'])
        require(plan.is_file(),'SALY_PASE_LOCAL_FAILED','PASE plan missing');d=json.loads(plan.read_bytes())
        require(d.get('head_sha')==head and d.get('base_sha')==base and d.get('coverage_complete') is True and set(d.get('changed_paths',[]))==changed,'SALY_PASE_LOCAL_FAILED','PASE plan exact head, scope, coverage')
        return {'head':head,'main':main,'plan_sha256':digest(plan.read_bytes()),'plan_path':str(plan)}
    def replay(self,logical_names,artifact_paths,state_dir):
        paths=self.git('ls-tree','-r','--name-only','HEAD','supabase/migrations').stdout.decode().splitlines()
        resolved=[]
        for name in logical_names:
            path=resolve_predecessor(name,paths);raw=self.git('show','HEAD:'+path).stdout
            resolved.append({'logical_name':name,'path':path,**manifest(raw,1)})
        if any(p.startswith('supabase/migrations/') for p in artifact_paths):
            result=self.run([sys.executable,PG17,'--base',self.merge_base(),'--head',self.head()],code='SALY_PG17_FAILED',timeout=self.config['pg17_timeout_s'])
            raw=result.stdout+b'\n'+result.stderr;log=Path(state_dir)/f'pg17-{self.head()}.log';atomic_write(log,raw)
            require(b'NUCLEO_CI_NOT_APPLICABLE' not in raw,'SALY_REPLAY_MISSING','nucleus replay did not run')
            return {'predecessors':resolved,'log':str(log),'log_sha256':digest(raw)}
        return {'predecessors':resolved,'pg17':'NOT_APPLICABLE_CODE_ONLY'}
    def remote_branch(self,branch):
        out=self.git('ls-remote','--heads','origin','refs/heads/'+branch,code='SALY_GIT_READBACK_FAILED').stdout.decode().strip()
        if not out:return None
        rows=out.splitlines();require(len(rows)==1 and sha_git(rows[0].split()[0]),'SALY_GIT_READBACK_FAILED',out);return rows[0].split()[0]
    def push(self,branch,head,prior_remote,state):
        require(self.head()==head and self.branch()==branch,'SALY_HEAD_STALE','push head changed')
        seen=self.remote_branch(branch)
        if seen==head:return
        require(seen==prior_remote,'SALY_HEAD_STALE','remote branch moved')
        if seen is not None:require(self.git('merge-base','--is-ancestor',seen,head,ok=False).returncode==0,'SALY_HEAD_STALE','non-fast-forward push prohibited')
        while True:
            try:p=self.git('push','origin','HEAD:refs/heads/'+branch,ok=False);literal=(p.stderr or p.stdout).decode('utf8','replace')
            except GateError as e:
                if e.code!='SALY_COMMAND_TIMEOUT':raise
                p=None;literal=e.detail+'; command timed out'
            if p is not None and p.returncode==0:
                require(self.remote_branch(branch)==head,'SALY_HASH_MISMATCH','remote HEAD after push');return
            state.record_error('SALY_PUSH_FAILED',literal)
            seen=self.remote_branch(branch)
            if seen==head:return # ambiguous response, applied
            require(seen==prior_remote,'SALY_HEAD_STALE','remote changed after failed push')
            # Only known transient transport faults merit the single infrastructure retry.
            require(re.search(r'(could not resolve host|connection reset|timed out|remote end hung up|HTTP 50[0234]|unexpected disconnect|server disconnected)',literal,re.I) is not None,'SALY_PUSH_FAILED',literal)
            state.consume('infra',literal)
            time.sleep(random.SystemRandom().uniform(0,self.config['retry_backoff_base_s']))
    def read_remote_bytes(self,path,ref):
        from urllib.parse import quote
        data=self.api('contents/'+quote(path,safe='/')+'?ref='+quote(ref,safe=''))
        require(data.get('encoding')=='base64' and isinstance(data.get('content'),str),'SALY_HASH_MISMATCH','remote raw content unavailable: '+path)
        raw=base64.b64decode(data['content'].replace('\n',''),validate=True)
        require(len(raw)==data['size'],'SALY_HASH_MISMATCH','remote byte count: '+path);return raw
    def verify_files(self,expected,head):
        result=[]
        for path,data in sorted(expected.items()):
            remote=self.read_remote_bytes(path,head);integrity(remote,1,manifest(data,1));result.append({'path':path,**manifest(remote,1)})
        return result
    def find_pr(self,branch):
        from urllib.parse import quote
        pages=self.paged('pulls?state=all&head='+quote(REPO.split('/')[0]+':'+branch,safe='')+'&per_page=100')
        rows=[r for page in pages for r in page];require(len(rows)<=1,'SALY_DUPLICATE_BLOCKED','multiple PRs for one task branch');return rows[0] if rows else None
    def create_or_resume_pr(self,branch,head,body):
        p=self.find_pr(branch)
        if p is None:
            result=self.gh('pr','create','--repo',REPO,'--base','main','--head',branch,'--title',branch,'--body',body,ok=False)
            p=self.find_pr(branch)
            require(p is not None,'SALY_PR_CREATE_FAILED',(result.stderr or result.stdout).decode('utf8','replace'))
        require(p['head']['sha']==head and p['base']['ref']=='main' and (p['state']=='open' or p.get('merged_at')),'SALY_HEAD_STALE','existing PR not same head/base or closed without merge')
        require(body in (p.get('body') or '').splitlines(),'SALY_DUPLICATE_BLOCKED','existing PR task marker differs')
        return p
    def checks(self,head):
        rows=[r for page in self.paged(f'commits/{head}/check-runs?per_page=100') for r in page.get('check_runs',[])]
        wanted=self.required_checks();out={}
        for r in rows:
            if r.get('name') in wanted and r.get('head_sha')==head:
                prev=out.get(r['name']);
                if prev is None or r['id']>prev['id']:out[r['name']]=r
        # A commit status (rather than a check run) may carry a required context.
        statuses=[r for page in self.paged(f'commits/{head}/statuses?per_page=100') for r in page]
        for r in statuses:
            if r.get('context') in wanted and r['context'] not in out:
                out[r['context']]={'name':r['context'],'id':r['id'],'head_sha':head,'status':'completed' if r['state']!='pending' else 'in_progress','conclusion':r['state'],'details_url':r.get('target_url'),'kind':'commit_status'}
        return wanted,out
    def wait_checks(self,head,state):
        deadline=time.monotonic()+self.config['checks_timeout_s']
        while True:
            wanted,rows=self.checks(head);failed=[r for r in rows.values() if r.get('status')=='completed' and r.get('conclusion') not in ('success','SUCCESS')]
            if failed:
                for r in failed:
                    url=r.get('details_url') or '';m=re.search(r'/actions/runs/(\d+)(?:/job/(\d+))?',url)
                    if m and m.group(2):
                        p=self.gh('api',f'repos/{REPO}/actions/jobs/{m.group(2)}/logs',ok=False)
                        if p.returncode==0:state.log(f"check-{r['id']}.log",p.stdout)
                        else:state.record_error('SALY_CHECK_LOG_UNAVAILABLE',(p.stderr or p.stdout).decode('utf8','replace'))
                    else:state.record_error('SALY_CHECK_LOG_UNAVAILABLE',url or str(r['id']))
                raise GateError('SALY_PASE_REMOTE_FAILED',json.dumps([{'name':r['name'],'id':r['id'],'conclusion':r.get('conclusion'),'url':r.get('details_url')} for r in failed]))
            if set(rows)==wanted and all(r.get('status')=='completed' and r.get('conclusion') in ('success','SUCCESS') for r in rows.values()):
                result=[]
                for name,r in sorted(rows.items()):
                    m=re.search(r'/actions/runs/(\d+)',r.get('details_url') or '')
                    require(m is not None,'SALY_EVIDENCE_MISSING','no Actions run ID: '+name)
                    run_id=int(m.group(1));run=self.api(f'actions/runs/{run_id}')
                    require(run.get('id')==run_id and run.get('head_sha')==head and run.get('status')=='completed' and run.get('conclusion')=='success','SALY_EVIDENCE_MISSING','run identity/head/conclusion drift: '+name)
                    result.append({'name':name,'head':head,'run_id':run_id,'check_id':r['id'],'conclusion':'SUCCESS'})
                return result
            require(time.monotonic()<deadline,'SALY_CHECK_TIMEOUT',json.dumps({k:v.get('status') for k,v in rows.items()}));time.sleep(self.config['poll_interval_s'])
    def train_free(self,pr):
        pages=self.paged('issues?state=open&labels=ready-to-merge&per_page=100');other=[r['number'] for page in pages for r in page if r.get('pull_request') and r['number']!=pr]
        require(not other,'SALY_TRAIN_BUSY',str(other))
        for status in ('queued','in_progress','waiting','pending','requested'):
            pages=self.paged(f'actions/workflows/{TRAIN}/runs?status={status}&per_page=100');active=[r['id'] for page in pages for r in page.get('workflow_runs',[])]
            require(not active,'SALY_TRAIN_BUSY',str(active))
    def label(self,pr,head):
        p=self.api(f'pulls/{pr}');require(p['state']=='open' and not p.get('draft') and p['head']['sha']==head,'SALY_HEAD_STALE','PR state/head before admission')
        require(self.ensure_current(),'SALY_HEAD_STALE','main advanced before admission')
        wanted,checks=self.checks(head);require(set(checks)==wanted and all(r.get('status')=='completed' and r.get('conclusion')=='success' for r in checks.values()),'SALY_PASE_REMOTE_FAILED','required checks changed before label')
        self.train_free(pr)
        # Server workflow concurrency and Train reservation are the canonical serialization.
        # This precheck is not a separate globally atomic lock.
        self.gh('pr','edit',str(pr),'--repo',REPO,'--add-label','ready-to-merge',code='SALY_TRAIN_ADMISSION_FAILED')
    def wait_merge(self,pr,state):
        deadline=time.monotonic()+self.config['train_timeout_s']
        while True:
            p=self.api(f'pulls/{pr}')
            if p.get('merged') is True or p.get('merged_at'):
                require(sha_git(p.get('merge_commit_sha')),'SALY_EVIDENCE_MISSING','merge SHA');return p
            require(p.get('state')=='open','SALY_TRAIN_FAILED','own PR closed without merge')
            labels={x['name'] for x in p.get('labels',[])}
            require('ready-to-merge' in labels,'SALY_TRAIN_FAILED','own admission removed; inspect Train run log')
            require(time.monotonic()<deadline,'SALY_TRAIN_TIMEOUT',str(pr));time.sleep(self.config['poll_interval_s'])


    def own_train_run(self,pr,state,require_success=True):
        from urllib.parse import quote
        p=self.api(f"pulls/{pr}");branch=p['head']['ref'];title=p['title'];created=p['created_at']
        deadline=time.monotonic()+self.config['train_timeout_s']
        while True:
            pages=self.paged(f"actions/workflows/{TRAIN}/runs?branch={quote(branch,safe='')}&per_page=100")
            runs=[r for page in pages for r in page.get('workflow_runs',[]) if r.get('head_branch')==branch and r.get('display_title')==title and r.get('created_at','')>=created and r.get('event')=='pull_request_target']
            # Newest run ONLY within the exact own branch and title; not the global latest.
            if runs:
                r=max(runs,key=lambda x:(x['created_at'],x['id']))
                if r.get('status')=='completed':
                    result={'run_id':r['id'],'pr':pr,'branch':branch,'title':title,'conclusion':r.get('conclusion')}
                    state.event('TRAIN_RUN_OBSERVED',**result)
                    if require_success:require(r.get('conclusion')=='success','SALY_TRAIN_FAILED',json.dumps(result))
                    return result
            require(time.monotonic()<deadline,'SALY_TRAIN_RUN_UNVERIFIED',str(pr));time.sleep(self.config['poll_interval_s'])

class State:
    def __init__(self,path,key,input_hash,config=None):
        self.limits={'infra':config['infra_retry_limit'] if config else 1,'functional':config['functional_correction_limit'] if config else 2}
        self.path=Path(path).resolve();self.path.parent.mkdir(parents=True,exist_ok=True);self.key=key;self.hash=input_hash
        if self.path.exists():
            self.d=json.loads(self.path.read_bytes());require(self.d['key']==key and self.d['input_sha256']==input_hash,'SALY_DUPLICATE_BLOCKED','task/state mismatch')
        else:self.d={'key':key,'input_sha256':input_hash,'seq':0,'status':'NEW','attempts':{'infra':0,'functional':0},'history':[]};self.save()
    def save(self):atomic_write(self.path,canonical(self.d))
    def event(self,step,**e):
        self.d['seq']+=1;self.d['status']=step;self.d['history'].append({'seq':self.d['seq'],'step':step,**e});self.save()
    def record_error(self,code,literal):self.event('ERROR',code=code,literal=literal)
    def consume(self,kind,literal):
        require(self.d['attempts'][kind]<self.limits[kind],'SALY_PUSH_FAILED' if kind=='infra' else 'SALY_RETRY_EXHAUSTED',literal)
        try:retry_gate(kind,self.d['attempts'][kind])
        except GateError as e:raise GateError(e.code,literal) from e
        self.d['attempts'][kind]+=1;self.event('RETRY',kind=kind,literal=literal)
    def log(self,name,raw):
        require(re.fullmatch(r'[A-Za-z0-9_.-]+',name) is not None,'SALY_SCHEMA_INVALID','log name');p=self.path.parent/name;atomic_write(p,raw);self.event('LOG',path=str(p),sha256=digest(raw),bytes=len(raw))

@contextmanager
def task_lock(path):
    p=Path(path);p.parent.mkdir(parents=True,exist_ok=True)
    with open(p,'a') as f:
        try:fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError as e:raise GateError('SALY_DUPLICATE_BLOCKED','another local process owns publication') from e
        try:yield
        finally:fcntl.flock(f,fcntl.LOCK_UN)

def readback_query(packs):
    pairs=','.join('('+sql_value(a['codigo'])+','+str(a.get('version_anterior',0)+1)+')' for a in packs)
    require(bool(pairs),'SALY_SCHEMA_INVALID','empty readback request')
    return f"""WITH wanted(regla,version) AS (VALUES {pairs}) SELECT jsonb_agg(jsonb_build_object('regla',w.regla,'version',w.version,'estado',v.estado,'hash_version',v.hash,'hash_paquete',saly.nucleo_hash_paquete_v1(v.regla,v.version),'ficha',v.ficha,'pruebas',(SELECT jsonb_agg(jsonb_build_object('casuistica',t.casuistica,'entrada',t.entrada,'esperado',t.esperado) ORDER BY t.n) FROM saly.nucleo_regla_pruebas t WHERE t.regla=w.regla AND t.version=w.version),'aplicaciones',(SELECT jsonb_agg(jsonb_build_object('nodo',a.nodo,'modo',a.modo) ORDER BY a.nodo) FROM saly.nucleo_aplicaciones a WHERE a.regla=w.regla)) ORDER BY w.regla,w.version) AS rows FROM wanted w LEFT JOIN saly.nucleo_regla_versiones v ON v.regla=w.regla AND v.version=w.version"""

def verify_readback(packs,rows):
    require(isinstance(rows,list) and len(rows)==len(packs),'SALY_EVIDENCE_MISSING','readback count')
    wanted={a['codigo']:a for a in packs};require(len(wanted)==len(packs),'SALY_DUPLICATE_BLOCKED','duplicate expected codes');seen=set()
    for r in rows:
        require(isinstance(r,dict),'SALY_EVIDENCE_MISSING','invalid readback row');code=r.get('regla');require(code in wanted and code not in seen,'SALY_EVIDENCE_MISSING','unexpected or repeated readback code');seen.add(code);a=wanted[code]
        require(r.get('version')==a.get('version_anterior',0)+1 and r.get('estado')=='CANDIDATA' and is_sha(r.get('hash_version')) and is_sha(r.get('hash_paquete')),'SALY_EVIDENCE_MISSING','version/state/hash: '+code)
        require(r.get('ficha')=={k:v for k,v in a.items() if k!='pruebas'} and r.get('pruebas')==a['pruebas'] and {'nodo':a['alcance'],'modo':a['modo']} in (r.get('aplicaciones') or []),'SALY_HASH_MISMATCH','exact candidate readback: '+code)
    return {'count':len(rows),'vectors':sum(len(r['pruebas']) for r in rows),'sha256':digest(canonical(sorted(rows,key=lambda r:r['regla'])))}

# Native host interface deliberately cannot be replaced by a caller-declared PASS.
# A runtime integration must provide actual resolver calls to the authorized sources.
def live_preflight(batch,host,source_resolver,catalog_resolver,router_resolver,skill_resolver,parameter_resolver=None):
    require(isinstance(batch,dict) and isinstance(batch.get('fuente'),dict) and isinstance(batch['fuente'].get('documento_id'),str) and batch['fuente']['documento_id'].strip(),'SALY_SCHEMA_INVALID','source identity before native calls')
    require(not batch.get('historical_only'),'SALY_HISTORICAL_PUBLICATION_FORBIDDEN','historical regression input')
    require(all(callable(f) for f in (source_resolver,catalog_resolver,router_resolver,skill_resolver)),'SALY_NATIVE_RESOLVER_UNAVAILABLE','source/catalog/Router/skill native resolvers not installed')
    identity,raw=source_resolver(batch['fuente']['documento_id']);require(isinstance(identity,dict) and isinstance(raw,bytes),'SALY_SOURCE_STALE','source resolver returned invalid types');source_gate(batch['fuente'],identity);require(digest(raw)==batch['fuente']['sha256'],'SALY_SOURCE_STALE','source bytes')
    catalog=catalog_resolver();require(isinstance(catalog,list) and catalog,'SALY_CASE_INVALID','catalog unavailable')
    if batch.get('parametros_existentes'):
        require(callable(parameter_resolver),'SALY_NATIVE_RESOLVER_UNAVAILABLE','existing parameter resolver missing')
        require(parameter_resolver(sorted(batch['parametros_existentes']))==batch['parametros_existentes'],'SALY_SOURCE_STALE','existing parameter snapshot drift')
    route=router_resolver();require(isinstance(route,dict) and route.get('route')=='MIGRATION_VIA_MERGE_TRAIN','SALY_ROUTE_BLOCKED','canonical route not verified')
    from saly_ingreso import skill_gate
    skills=skill_resolver();require(isinstance(skills,list) and skills,'SALY_SKILL_NOT_LOADED','no loaded skills')
    for s in skills:
        require(isinstance(s,dict),'SALY_SKILL_NOT_LOADED','invalid skill receipt');skill_gate(s)
    return compile_batch(batch,catalog,identity,raw)

def prepare_branch(host,branch,expected,state):
    """Prepare exactly the expected files in a dedicated clone. Reuse only the same task branch."""
    head=host.remote_branch(branch)
    if head:
        host.git('fetch','origin',f'refs/heads/{branch}',code='SALY_GIT_FETCH_FAILED')
        local=host.git('show-ref','--verify','--quiet','refs/heads/'+branch,ok=False)
        if local.returncode==0:host.git('checkout',branch)
        else:host.git('checkout','-b',branch,head)
        require(host.git('merge-base','--is-ancestor',head,host.head(),ok=False).returncode==0,'SALY_HEAD_STALE','local branch diverges from remote')
    else:
        local=host.git('show-ref','--verify','--quiet','refs/heads/'+branch,ok=False)
        if local.returncode==0:host.git('checkout',branch)
        else:host.git('checkout','-b',branch,'origin/main')
    if not host.ensure_current():
        state.consume('functional','integrate main before certification');host.integrate()
    for path,raw in expected.items():
        p=(host.root/path).resolve();require(host.root in p.parents,'SALY_SCHEMA_INVALID','path escapes repository')
        if p.exists() and p.read_bytes()!=raw:
            # Existing file may be the merged historical migration or a conflicting source; never overwrite.
            raise GateError('SALY_ARTIFACT_COLLISION',path)
        if not p.exists():atomic_write(p,raw)
    for p in expected:host.git('add','--',p)
    if host.git('diff','--cached','--quiet',ok=False).returncode==1:
        host.git('commit','-m',branch+' '+state.hash[:12])
    require(not host.git('status','--porcelain').stdout.strip(),'SALY_HEAD_STALE','untracked or dirty after commit')
    for path,raw in expected.items():integrity(host.git('show','HEAD:'+path).stdout,1,manifest(raw,1))
    return head

def execute_batch(batch,host,state_path,*,source_resolver=None,catalog_resolver=None,router_resolver=None,skill_resolver=None,parameter_resolver=None,supabase_readonly=None,dry_run=False):
    """Governed sequence. Unavailable native integrations stop before any Git mutation.
    No command here executes SQL: Supabase callback receives a generated SELECT only.
    The host must bind native source and receipt resolvers; callback stubs do not certify live use.
    """
    if dry_run:
        require(batch.get('historical_only') is True,'SALY_SOURCE_STALE','use canonical read-only source resolver for nonhistorical dry-run')
        from batch_contract import HISTORICAL_CATALOG
        result,_=compile_batch(batch,HISTORICAL_CATALOG)
        return {'status':'DRY_RUN','remote_writes':0,'files':[{ 'path':p,**manifest(raw,1)} for p,raw in result.items()]}
    require(not batch.get('historical_only'),'SALY_HISTORICAL_PUBLICATION_FORBIDDEN','historical regression input')
    require(callable(supabase_readonly),'SALY_NATIVE_RESOLVER_UNAVAILABLE','Supabase RO native resolver missing')
    expected,_=live_preflight(batch,host,source_resolver,catalog_resolver,router_resolver,skill_resolver,parameter_resolver)
    from compiler import normalize_pack
    packs=[normalize_pack(x['paquete']) for x in batch['packs']]
    branch=batch['solution_ref'];input_hash=digest(canonical({**batch,'packs':[{'codigo':a['codigo'],'paquete':a} for a in packs]}));state_path=Path(state_path).resolve()
    require(host.root not in state_path.parents,'SALY_SCHEMA_INVALID','state must be outside committed repository')
    with task_lock(state_path.parent/'saly-ingreso-publication.lock'):
        state=State(state_path,branch,input_hash,host.config)
        try:
            host.preflight();state.event('HOST_VERIFIED',main=host.main())
            p=host.find_pr(branch);marker='SALY_TASK_SHA256='+input_hash
            if p:
                require(marker in (p.get('body') or '').splitlines(),'SALY_DUPLICATE_BLOCKED','task marker mismatch')
            if p and (p.get('merged_at') or p.get('merged')):
                state.event('RESUME_MERGED',pr=p['number'],merge_sha=p['merge_commit_sha'])
            elif p and any(x['name']=='ready-to-merge' for x in p.get('labels',[])):
                # Never alter a branch already admitted. Wait by own PR identity.
                p=host.wait_merge(p['number'],state)
            else:
                previous=prepare_branch(host,branch,expected,state)
                while True:
                    plan=host.plan(expected,state_path.parent);replay=host.replay(batch['predecesoras'],expected,state_path.parent);state.event('LOCAL_CERTIFIED',plan=plan,replay=replay)
                    if host.ensure_current():break
                    state.consume('functional','main moved before push');host.integrate()
                # Fresh source and Router confirmation immediately before effects.
                latest,_=live_preflight(batch,host,source_resolver,catalog_resolver,router_resolver,skill_resolver,parameter_resolver)
                require(latest==expected,'SALY_SOURCE_STALE','recompiled artifacts differ')
                head=host.head();host.push(branch,head,previous,state);remote=host.verify_files(expected,head);state.event('REMOTE_VERIFIED',head=head,files=remote)
                p=host.create_or_resume_pr(branch,head,marker);state.event('PR_OPEN',pr=p['number'],head=head)
                # Functional correction policy: only stale-base integration is deterministic and authorized.
                # Unknown failed PASE logs are retained and fail closed, not patched by heuristic.
                while True:
                    try:checks=host.wait_checks(head,state)
                    except GateError as e:
                        state.record_error(e.code,e.detail)
                        if e.code!='SALY_PASE_REMOTE_FAILED' or host.ensure_current():raise
                        state.consume('functional',e.detail);host.integrate()
                    else:
                        if host.ensure_current():break
                        state.consume('functional','main moved after PASE');host.integrate()
                    plan=host.plan(expected,state_path.parent);replay=host.replay(batch['predecesoras'],expected,state_path.parent);state.event('LOCAL_RECERTIFIED',plan=plan,replay=replay)
                    new=host.head();host.push(branch,new,head,state);head=new;state.event('REMOTE_RECERTIFIED',head=head,files=host.verify_files(expected,head))
                state.event('PASE_REMOTE_CERTIFIED',head=head,checks=checks)
                latest,_=live_preflight(batch,host,source_resolver,catalog_resolver,router_resolver,skill_resolver,parameter_resolver)
                require(latest==expected,'SALY_SOURCE_STALE','source changed before admission')
                host.label(p['number'],head);state.event('TRAIN_ADMITTED',pr=p['number'],head=head);p=host.wait_merge(p['number'],state)
            # Train can change HEAD and the migration version. Resolve the own PR final HEAD and its final files.
            pr=p['number'];final_head=p['head']['sha'];merge=p['merge_commit_sha'];checks=host.wait_checks(final_head,state);train_run=host.own_train_run(pr,state)
            require(p.get('merged_at') or p.get('merged') is True,'SALY_EVIDENCE_MISSING','own PR not merged')
            actual_paths=[f['filename'] for page in host.paged(f'pulls/{pr}/files?per_page=100') for f in page]
            sql_old=next(x for x in expected if x.endswith('.sql'));sql_actual=resolve_predecessor(batch['migration_logical_name'],actual_paths)
            expected_final={sql_actual if k==sql_old else k:v for k,v in expected.items()}
            require(set(actual_paths)==set(expected_final),'SALY_CHANGESET_INVALID','final Train diff differs')
            remote=host.verify_files(expected_final,merge)
            state.event('MERGE_VERIFIED',pr=pr,head=final_head,merge_sha=merge,checks=checks,train_run=train_run,files=remote)
            name=Path(sql_actual).stem;ledger_query=f"SELECT version,name FROM supabase_migrations.schema_migrations WHERE version={sql_value(name[:14])} AND name={sql_value(name[15:])}"
            ledger=supabase_readonly(ledger_query);require(ledger==[{'version':name[:14],'name':name[15:]}],'SALY_EVIDENCE_MISSING','migration ledger readback mismatch')
            state.event('MIGRATION_READBACK_VERIFIED',version=name[:14],name=name[15:])
            query=readback_query(packs);rows=supabase_readonly(query);rb=verify_readback(packs,rows)
            state.event('DB_READBACK_VERIFIED',query_sha256=digest(query.encode()),**rb)
            # No VIGENTE, no direct writes. EKB closure and installation need their native integration separately.
            return {'status':'CANDIDATES_READBACK_VERIFIED_PENDING_EKB_CLOSE','pr':pr,'head':final_head,'merge_sha':merge,'checks':checks,'train_run':train_run,'readback':rb,'history':state.d['history']}
        except GateError as e:
            state.record_error(e.code,e.detail);raise
        except Exception as e:
            state.record_error('SALY_UNEXPECTED_FAILURE',type(e).__name__+': '+str(e));raise GateError('SALY_UNEXPECTED_FAILURE',type(e).__name__+': '+str(e)) from e
        finally:state.save()
