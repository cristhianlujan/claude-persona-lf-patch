"""Isolated PG17 + actual V2.7 engine integration (fixtures, not live OIDC).
Fixture setup is committed only in ephemeral PG17; each probe is read-only or in a
rolled-back transaction. The job has no production credential.
"""
import json,os,subprocess,sys,hashlib,copy
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/'scripts'))
from lf_skill_v27_gate_v1 import prepare_packet,evaluate_packet,load_sources,PRE,POST
from catalogo import digest
def main():
    def check(ok,code):
        if not ok:raise AssertionError(code)
    def literal(v):
        return "'"+(json.dumps(v,ensure_ascii=False,separators=(',',':')) if not isinstance(v,str) else v).replace("'","''")+"'"
    def j(v):return literal(v)+'::jsonb'
    def sql(s):
        check(os.environ.get('PGHOST')=='127.0.0.1' and os.environ.get('PGDATABASE')=='lf_sc17_sandbox','PG_TARGET')
        return subprocess.check_output(['psql','-XAt','-v','ON_ERROR_STOP=1','-c',s],text=True).strip()
    def read(s):return json.loads(sql(s))
    repo='fixture/lf';parent='SC17-PARENT';child='SC17-CHILD';target='skills/test_skill';revision='a'*40
    files={'SKILL.md':'fixture skill\n','contracts/input.json':'{"type":"object"}','schemas/input.json':'{"type":"object"}'}
    plan=[{'path':target+'/'+k,'sha256':hashlib.sha256(v.encode()).hexdigest()} for k,v in sorted(files.items())]
    ph=sql("select encode(extensions.digest(convert_to(("+j(plan)+")::text,'UTF8'),'sha256'),'hex')")
    scope_manifest={'profile_handoff':{'source_execution_id':parent},'automatic_impact':'BLOQUEADO','runtime_enabled':False,'production_impact':False}
    def insert_execution(id,op,typ,code,path,manifest,created=None):
        vals=[literal(id),literal(op),literal(typ),literal(code),literal(repo),literal(path),"'IN_PROGRESS'",j(manifest),literal(created) if created else 'NULL']
        sql("insert into public.lf_operation_execution values("+','.join(vals)+")")
    def step(name,payload):
        sql("insert into public.lf_operation_execution_steps select "+literal(child)+",step_order,step_id,'STEP_CLEAN_PASS',"+literal('fixture:'+name)+","+j(payload)+" from public.lf_operation_steps where operation_code='CREACION_SKILL_LF' and step_id="+literal(name))
    insert_execution(parent,'EJECUCION_PERFIL_LF','PROFILE','PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF','profiles/repair',{'promotion_allowed':False,'router_profile_handoff':{'business':'LF','channel':'PROGRAMACION'}})
    insert_execution(child,'CREACION_SKILL_LF','SKILL','TEST_SKILL',target,scope_manifest,parent)
    insert_execution('SC17-CARD','CREACION_CARD_LF','CARD','TEST_CARD','cards/test',{},None)
    snap={'execution_id':child,'revision':revision,'semantic_completeness_certified':False,'write_authorized':False,'searches':[{'fixture':True}],'snapshot_sha256':'d'*64}
    assessment={'snapshot_sha256':snap['snapshot_sha256'],'decisions':[{'fixture':'ADAPT'}]}
    cases=[{'id':'P01','expected':'PASS','actual':'PASS'},{'id':'N01','expected':'BLOCKED','actual':'BLOCKED'}]
    rows={
    'repo_inventory_full':{'discovery_snapshot':snap,'discovery_runner_binding':{'source':'EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE','execution_id':child,'parent_execution_id':parent,'snapshot_sha256':snap['snapshot_sha256']}},
    'intake':{'skill_intake_payload':{'objective':'fixture text verification'}},
    'classification':{'classification_payload':{'scope':'LF'}},
    'generic_vs_specific':{'reuse_assessment':assessment,'discovery_assessment_receipt':{'valid':True,'snapshot_sha256':snap['snapshot_sha256'],'assessment_sha256':digest(assessment)}},
    'research_pack':{'research_pack_built':{'sources':[{'ref':'fixture:source','finding':'fixture only'}]}},
    'research_to_rules_matrix':{'rules_matrix_built':[{'source':'fixture','rule':'R01'}]},
    'decision_matrix':{'decision_matrix_built':[{'rule':'R01','decision':'fixture'}]},
    'canonical_design':{'canonical_design_done':{'source_revision':revision,'candidate':{'files':files,'write_plan':plan,'write_plan_hash':ph}},'consumer_justifications':[{'profile':'fixture'}]},
    'contract_read':{'contract_read':{'ref':'fixture:contract'}},
    'compatibility':{'consumer_authority_readback':{'profile':'fixture'}},
    'rubric':{'initial_evaluation':{'result':'PASS','cases':['P01','N01']},'correction_or_clean_evidence':{'initial_clean':True,'receipt':'fixture:initial'}},
    'sandbox':{'exact_candidate_revision':ph,'sandbox_run':{'fixture':True},'functional_case_receipts':cases,'test_matrix':[{'case':'P01'},{'case':'N01'}],'mutation_receipts':{'candidate_revision':ph,'cases':[{'id':'M01','result':'KILLED'}]}},
    'manifest':{'manifest_built':{'code':'TEST_SKILL'},'revision_binding':ph},'rule_trace':{'rule_trace_done':{'fixture':True}}
    }
    for name,payload in rows.items():step(name,payload)
    pre={'execution_binding_verified':True,'write_plan':plan,'write_plan_hash':ph,'blocking_codes':[]}
    post={'contract_judged':True,'blocking_codes':[],'integral_design_judgment':{'fixture':True},'material_evidence_refs':['fixture:readback'],'source_sha':'a'*40,'judge_sha':'b'*40,'contract_sha':'c'*40}
    identity={'repository':repo,'workflow_ref':repo+'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main','workflow_sha':'e'*40,'run_id':'12345'}
    def packet(name,evidence):
        return read("select public.lf_skill_v27_gate_packet_v1("+literal(child)+","+literal(name)+","+j(evidence)+")")
    def trusted(name,evidence):
        return read("select public.lf_creation_factory_trust_validation_v1("+literal(child)+","+literal(name)+","+j(evidence)+")")
    def build(name,evidence,negative=None):
        p=packet(name,evidence);check(p.get('valid'),p)
        prep=prepare_packet(p);r=prep['request'];policy,_=load_sources(p['packet'])
        refs=r['material_refs'];results=[]
        for c in policy['criteria']:
            if c['consumer_step']!=name:continue
            oid=c['id']+'::ACTUAL';hits=[x for x in refs if oid in x['obligaciones']]
            check(set(x['tipo'] for x in hits)==set(c['required_evidence']),'MATERIAL_COVERAGE:'+c['id'])
            results.append({'obligacion_id':oid,'dimension':c['dimension'],'veredicto':'FAIL' if c['id']==negative else 'PASS','motivo':'Synthetic fixture verdict; no real semantic claim','evidencias':[{'ref':x['ref'],'hash':x['hash']} for x in hits],'claims':[]})
        raw={'request_hash':r['request_hash'],'judgment':{'schema_version':'LF_SPECIALIST_JUDGMENT_V1','codigo':r['judge'],'version':r['version'],'descriptor_hash':r['descriptor_hash'],'candidato_hash':r['candidate_hash'],'resultados':results}}
        return evaluate_packet(p,raw,identity)
    env=build(PRE,pre);positive={**pre,'skill_v27_receipt':env}
    def assert_gate(name,ev,valid,code=None):
        r=trusted(name,ev);check(r['valid'] is valid,r)
        if code:check(code in r.get('details',{}).get('hard_fails',[]),r)
        print('PASS SC17_SQL',name,code or 'CLEAN',flush=True)
    assert_gate(PRE,positive,True)
    assert_gate(PRE,pre,False,'SKILL_V27_RECEIPT_REQUIRED')
    assert_gate(PRE,{**pre,'skill_v27_receipt':build(PRE,pre,'SKL-R01.01')},False,'SKILL_V27_JUDGMENT_NOT_CLEAN')
    for key,value in [('packet_sha256','f'*64),('execution_id','OTHER'),('workflow_ref','forged')]:
        x=copy.deepcopy(positive);x['skill_v27_receipt'][key]=value
        assert_gate(PRE,x,False,'SKILL_V27_TRANSPORT_BINDING_INVALID')
    x=copy.deepcopy(positive);x['skill_v27_receipt']['receipt']['required_results'].pop()
    assert_gate(PRE,x,False,'SKILL_V27_CRITERION_COVERAGE_INVALID')
    x=copy.deepcopy(positive);x['skill_v27_receipt']['raw']['judgment']['resultados'][0]['veredicto']='FAIL'
    assert_gate(PRE,x,False,'SKILL_V27_CRITERION_COVERAGE_INVALID')
    # The old SQL PASS without a receipt cannot be used for the current binding.
    # Material is re-read: even a previously valid packet cannot survive source changes.
    q="BEGIN; update public.lf_operation_execution_steps set evidence_payload=evidence_payload||'{\"changed\":true}'::jsonb where execution_id="+literal(child)+" and step_id='research_pack'; select public.lf_creation_factory_trust_validation_v1("+literal(child)+","+literal(PRE)+","+j(positive)+"); ROLLBACK;"
    out=sql(q).splitlines();r=next(json.loads(x) for x in out if x.startswith('{'))
    check(r['valid'] is False and 'SKILL_V27_TRANSPORT_BINDING_INVALID' in r['details']['hard_fails'],r);print('PASS SC17_SQL STALE_LEDGER',flush=True)
    write_probe={"repo":repo,"branch":"fixture","commit_sha":"f"*40,"write_plan_hash":ph,"written_files":[{"path":p["path"],"file_sha":hashlib.sha1(p["path"].encode()).hexdigest(),"content_sha256":p["sha256"]} for p in plan],"partial_write_detected":False,"blocking_codes":[]}
    q="BEGIN; insert into public.lf_operation_execution_steps select "+literal(child)+",step_order,step_id,'STEP_CLEAN_PASS','fixture:old-prewrite',"+j(pre)+" from public.lf_operation_steps where operation_code='CREACION_SKILL_LF' and step_id="+literal(PRE)+"; select public.lf_creation_factory_trust_validation_v1("+literal(child)+",'github_write',"+j(write_probe)+"); ROLLBACK;"
    r=next(json.loads(x) for x in sql(q).splitlines() if x.startswith('{'))
    check(r['valid'] is False and 'SKILL_V27_PREWRITE_RECEIPT_REQUIRED' in r['details']['hard_fails'],r);print('PASS SC17_SQL HISTORICAL_PREWRITE_BYPASS_DENIED',flush=True)
    step(PRE,positive)
    assert_gate('github_write',write_probe,True)
    write_files=[{**p,'content_sha256':p['sha256'],'file_sha':hashlib.sha1(p['path'].encode()).hexdigest()} for p in plan]
    write={'repo':repo,'commit_sha':'f'*40,'write_plan_hash':ph,'written_files':write_files}
    back={'repo':repo,'commit_sha':'f'*40,'write_plan_hash':ph,'readback_files':write_files,'sha_match_status':'PASS'}
    step('github_write',write);step('github_readback',back);step('evidence_log',{'evidence_logged':{'fixture':'exact readback'}})
    post_env=build(POST,post);post_pos={**post,'skill_v27_receipt':post_env}
    assert_gate(POST,post_pos,True)
    assert_gate(POST,post,False,'SKILL_V27_RECEIPT_REQUIRED')
    x=copy.deepcopy(post_pos);x['skill_v27_receipt']['receipt']['candidate_hash']='f'*64;x['skill_v27_receipt']['raw']['judgment']['candidato_hash']='f'*64
    assert_gate(POST,x,False,'SKILL_V27_PRIOR_CANDIDATE_DRIFT')
    q="BEGIN; update public.lf_operation_execution_steps set evidence_payload=jsonb_set(evidence_payload,'{readback_files,0,content_sha256}',to_jsonb(repeat('f',64))) where execution_id="+literal(child)+" and step_id='github_readback'; select public.lf_skill_v27_gate_packet_v1("+literal(child)+","+literal(POST)+","+j(post)+"); ROLLBACK;"
    r=next(json.loads(x) for x in sql(q).splitlines() if x.startswith('{'));check(r['valid'] is False and r['code']=='SKILL_V27_POSTWRITE_CONTENT_DRIFT',r);print('PASS SC17_SQL POSTWRITE_CONTENT_DRIFT',flush=True)
    r=read("select public.lf_creation_factory_trust_validation_v1('SC17-CARD','intake','{\"blocking_codes\":[],\"card_input\":true}'::jsonb)")
    check(r['valid'] is True and r['server_assertions']==['card_structural'],r);print('PASS SC17_SQL CARD_UNCHANGED',flush=True)
    r=sql("select not has_function_privilege('anon','public.lf_skill_v27_gate_packet_v1(text,text,jsonb)','execute') and not has_function_privilege('authenticated','public.lf_skill_v27_gate_validate_v1(text,text,jsonb)','execute') and has_function_privilege('service_role','public.lf_skill_v27_gate_validate_v1(text,text,jsonb)','execute')")
    check(r=='t','ACL');print('PASS SC17_SQL ACL',flush=True)
    print('SC17_V27_GATE_PG17_FIXTURE_PASS',flush=True)

if __name__=='__main__':
    main()
