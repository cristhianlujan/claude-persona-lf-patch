import json, hashlib, subprocess, tempfile, time, statistics, sys
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch
from capability_selector_v1 import select_capabilities
HERE=Path(__file__).parent
MAX_FILES=5; MAX_CHARS=12000
for name in ('snapshot_helpers.py','snapshot_source.py','snapshot_selection.py'):
    exec(compile((HERE/name).read_text(),name,'exec'),globals())

def sha(s): return hashlib.sha256(s.encode()).hexdigest()
def plain(o): return json.dumps(o,ensure_ascii=False,sort_keys=True,separators=(',',':'))
def run(repo,*args): return subprocess.check_output(['git','-C',str(repo),*args]).decode().strip()
# Local test fixture, never the frozen Process Architect candidate. Mapping is a
# diagnostic adapter from 3 actual step contracts, NOT a registered catalog entry.
selection=select_capabilities([{'type':'evidence_need','value':'SOURCE_SNAPSHOT'}],[{'capability_code':'TARGETED_EVIDENCE_ACQUISITION','signal_type':'evidence_need','accepted_values':['SOURCE_SNAPSHOT'],'rank':1}],{'fallback_capabilities':[]})
assert selection['selected_capabilities']==['TARGETED_EVIDENCE_ACQUISITION'] and selection['fallback_state']=='CLEAR'
contradict=select_capabilities([{'type':'evidence_need','value':'SOURCE_SNAPSHOT'},{'type':'evidence_need','value':'WRITE'}],[{'capability_code':'TARGETED_EVIDENCE_ACQUISITION','signal_type':'evidence_need','accepted_values':['SOURCE_SNAPSHOT'],'rank':1}],{'fallback_capabilities':[]})
assert contradict['fallback_state']=='CONTRADICTORY' and not contradict['selected_capabilities']
core=['SKILL.md','README.md','contracts/main_contract.md','schemas/output.schema.json','judges/score_rubric.md','judges/mini_judge.md','evals/eval_matrix.json','handoffs/to_quality_pack.handoff.json','examples/good_output.json','examples/bad_output.json','manifest.json']
files={p:'Isolated diagnostic fixture only. '+p+'\n' for p in core}
files['contracts/main_contract.md']='Diagnostic obligations: require exact sealed manifest and schema; reject modified core, missing required files and stale execution identity. No write authority; no promotion.\n'
files['manifest.json']=plain({'profile_pack_id':'G08_DIAGNOSTIC_ONLY','operation':'CREACION_PERFIL_LF','document_status':'CANDIDATO','operational_status':'READ_ONLY','runtime':'NO_HABILITADO','automatic_impact':'BLOQUEADO','required_files':core})
files['schemas/output.schema.json']=plain({'type':'object','additionalProperties':False,'required':['status'],'properties':{'status':{'type':'string'}}})
# deliberately independent expectations; no claim of actual Creator runs
files['evals/eval_matrix.json']=plain({'cases':[{'id':'valid_core','expected':'EVIDENCE_PREPARED'},{'id':'tampered_core','expected':'REJECT'},{'id':'stale_execution','expected':'REJECT'},{'id':'missing_required_file','expected':'REJECT'}]})
pages=[['contracts/main_contract.md','evals/eval_matrix.json'],['schemas/output.schema.json','contracts/main_contract.md'],['evals/eval_matrix.json','schemas/output.schema.json']]
with tempfile.TemporaryDirectory(prefix='lf-g08-fixture-') as td:
    repo=Path(td);run(repo,'init','-q');run(repo,'config','user.email','diagnostic@example.invalid');run(repo,'config','user.name','LF diagnostic fixture')
    target='profiles/diagnostic_fixture'; path=repo/target
    for p,s in files.items():
        x=path/p;x.parent.mkdir(parents=True,exist_ok=True);x.write_text(s)
    run(repo,'add','.');run(repo,'commit','-qm','isolated diagnostic fixture')
    commit=run(repo,'rev-parse','HEAD');tree=run(repo,'rev-parse',commit+':'+target);root=run(repo,'rev-parse',commit+'^{tree}');profiles=run(repo,'rev-parse',commit+':profiles')
    entries={p:git_blob_sha(s) for p,s in files.items()}
    binding={'repository':'fixture/diagnostic','commit_sha':commit,'candidate_tree':tree,'target_path':target}
    # independently verify exact Git source inventory before using source class.
    actual={row.split('\t')[1]:row.split('\t')[0].split()[2] for row in run(repo,'ls-tree','-r',tree).splitlines()};assert actual==entries
    orig=subprocess.run
    def one(reuse):
        cmds=[]
        def counted(*a,**kw):
            cmds.append(a[0][3:]);return orig(*a,**kw)
        start=time.perf_counter_ns();out=[]
        with patch.object(subprocess,'run',side_effect=counted):
            if reuse:
                source=GitSourceFiles(repo,entries,binding)
                for page in pages:
                    res=snapshot_selection(SimpleNamespace(paths=page,anchors=None,snapshot_receipt={'binding':binding}),{'files':source},entries)
                    out.append(res['selected'])
                stats=source.stats()
            else:
                for page in pages:
                    selected=[]
                    for p in page:
                        raw=git(repo,'cat-file','blob',entries[p]).decode();assert git_blob_sha(raw)==entries[p]
                        selected.append({'path':p,'blob_sha':entries[p],'content':raw})
                    out.append(selected)
                stats={'unique_blobs_read':sum(map(len,pages)),'decoded_cache_hits':0}
        return {'ms':(time.perf_counter_ns()-start)/1e6,'git_commands':len(cmds),'commands':cmds,'blob_reads':stats['unique_blobs_read'],'cache_hits':stats['decoded_cache_hits'],'source_bytes_returned':sum(len(x['content'].encode()) for page in out for x in page),'selected':out}
    base=[one(False) for _ in range(12)];opt=[one(True) for _ in range(12)]
    assert all(a['selected']==b['selected'] for a,b in zip(base,opt))
    # Snapshot retains exact bytes even if worktree changes; unknown path / page limit fail.
    (path/'contracts/main_contract.md').write_text('worktree changed; not authoritative')
    source=GitSourceFiles(repo,entries,binding);assert source['contracts/main_contract.md']==files['contracts/main_contract.md']
    neg={}
    for key,page in [('unknown_path',['nonexistent.md']),('oversize_page',core[:6]),('duplicate_path',[core[0],core[0]])]:
        try:snapshot_selection(SimpleNamespace(paths=page,anchors=None,snapshot_receipt={'binding':binding}),{'files':source},entries);neg[key]='UNEXPECTED_ACCEPT'
        except ValueError as e:neg[key]=str(e)
    assert all(v!='UNEXPECTED_ACCEPT' for v in neg.values())
    def compact(xs):
        x=xs[0];return {**{k:x[k] for k in ('git_commands','blob_reads','cache_hits','source_bytes_returned')},'median_ms':round(statistics.median(z['ms'] for z in xs),3),'runs':len(xs),'commands':x['commands']}
    report={'scope':'LOCAL_FIXTURE_ONLY','discovery':selection,'contradictory':contradict,'source_snapshot':{'baseline_direct_exact_reads':compact(base),'reuse_existing_snapshot':compact(opt),'equal_selected_pages':True,'worktree_change_preserved_frozen_bytes':True,'negatives':neg,'context_selected_bytes':base[0]['source_bytes_returned'],'full_inventory_bytes':sum(len(v.encode()) for v in files.values()),'context_token_count':None},'fixture_commit':commit,'fixture_tree':tree,'authority':'NONE; local-only; no recorder or binder invocation'}
    (HERE/'snapshot_result.json').write_text(json.dumps(report,indent=2))
    # Node fixture derived from actual temporary Git objects. Not production receipts.
    (HERE/'fixture.json').write_text(json.dumps({'files':files,'entries':entries,'binding':binding,'root':root,'profiles_tree':profiles,'target_path':target},indent=2))
    print(json.dumps(report,indent=2))
