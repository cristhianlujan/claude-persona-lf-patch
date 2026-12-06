"""Existing native workflow adapter for the shared V2.7 engine.
No model call, no DB credential, no new judge engine.
The only material input is a server-resolved packet from the same child execution.
"""
import hashlib
import json
import re
import sys
from pathlib import Path

ENGINE=Path(__file__).resolve().parent.parent/'sandbox/lf_contract_gate_test/specialist_judges_v1'
sys.path.insert(0,str(ENGINE))
from catalogo import digest
from skill_creator_consumer import prepare_native,evaluate_native,PRE,POST

POLICY_PATH=ENGINE/'skill_creator_consumer_candidate.json'
RUBRIC_PATH=ENGINE/'fuentes/rubrica_skill_creator_v1.md'

def require(ok,code):
    if not ok:raise ValueError(code)

def load_sources(packet):
    policy=json.loads(POLICY_PATH.read_text(encoding='utf-8'));source=RUBRIC_PATH.read_bytes()
    require(digest(policy)==packet['policy_hash']==packet['scope']['policy_revision'] and hashlib.sha256(source).hexdigest()==packet['rubric_sha256'],'SKILL_V27_SOURCE_DRIFT')
    return policy,source

def project_material(packet,policy):
    scope=packet['scope'];step=scope['step_id'];ledger=packet['ledger'];candidate=scope['candidate'];plan_hash=candidate['write_plan_hash']
    by_type={}
    for c in policy['criteria']:
        if c['consumer_step']==step:
            for typ in c['required_evidence']:by_type.setdefault(typ,[]).append(c['id'])
    result=[]
    def row(name):
        r=ledger.get(name,{})
        require(isinstance(r,dict),'SKILL_V27_LEDGER_INVALID')
        return r.get('payload',{}) if r.get('status')=='STEP_CLEAN_PASS' else {}
    def material(value):
        return isinstance(value,(dict,list)) and bool(value)
    def add(typ,content,*steps):
        if typ not in by_type or not material(content):return
        refs=[ledger[x]['ref'] for x in steps if x in ledger]
        result.append({'ref':'db:'+scope['execution_id']+':'+typ,'tipo':typ,'source_ref':scope['scope_ref']+'|'+','.join(steps)+'|'+','.join(refs),'content':content,'criteria':sorted(by_type[typ])})
    inv=row('repo_inventory_full');snap=inv.get('discovery_snapshot',{});binding=inv.get('discovery_runner_binding',{})
    snapshot_ok=isinstance(snap,dict) and isinstance(binding,dict) and snap.get('execution_id')==scope['execution_id'] and snap.get('revision')==candidate['source_revision'] and snap.get('semantic_completeness_certified') is False and snap.get('write_authorized') is False and snap.get('snapshot_sha256')==binding.get('snapshot_sha256') and binding.get('source')=='EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE' and binding.get('execution_id')==scope['execution_id'] and binding.get('parent_execution_id')==packet['parent_execution_id'] and isinstance(snap.get('searches'),list) and bool(snap['searches'])
    if snapshot_ok:
        add('DISCOVERY_SNAPSHOT',{'snapshot':snap,'runner_binding':binding},'repo_inventory_full')
    reuse=row('generic_vs_specific');assessment=reuse.get('reuse_assessment',{});assessment_receipt=reuse.get('discovery_assessment_receipt',{})
    if snapshot_ok and isinstance(assessment,dict) and isinstance(assessment_receipt,dict) and assessment.get('snapshot_sha256')==snap.get('snapshot_sha256') and assessment_receipt.get('valid') is True and assessment_receipt.get('snapshot_sha256')==snap.get('snapshot_sha256') and assessment_receipt.get('assessment_sha256')==digest(assessment):
        add('REUSE_ASSESSMENT',{'assessment':assessment,'validated':assessment_receipt},'generic_vs_specific','repo_inventory_full')
    intake=row('intake').get('skill_intake_payload');classification=row('classification')
    if material(intake) and material(classification.get('classification_payload')):
        add('SCOPE',{'intake':intake,'classification':classification},'intake','classification')
    research=row('research_pack').get('research_pack_built',{})
    if isinstance(research,dict) and material(research.get('sources')):
        add('RESEARCH_PACK',research,'research_pack')
    add('RESEARCH_RULE_MATRIX',row('research_to_rules_matrix').get('rules_matrix_built'),'research_to_rules_matrix')
    add('DECISION_MATRIX',row('decision_matrix').get('decision_matrix_built'),'decision_matrix')
    design=row('canonical_design');body=design.get('canonical_design_done',{});files=body.get('candidate',{}).get('files',{})
    add('DESIGN',body,'canonical_design')
    comp=row('compatibility')
    if material(design.get('consumer_justifications')) and material(comp.get('consumer_authority_readback')):
        add('CONSUMER_CONTRACT',{'design':design['consumer_justifications'],'compatibility':comp},'canonical_design','compatibility')
    manifest=row('manifest')
    if material(manifest.get('manifest_built')) and manifest.get('revision_binding') is not None:
        add('PACK_MANIFEST',{'manifest':manifest,'write_plan':packet['write_plan']},'manifest','canonical_design')
    for typ,prefix in [('CONTRACT','contracts/'),('SCHEMA','schemas/')]:
        add(typ,{k:v for k,v in files.items() if k.startswith(prefix) and isinstance(v,str) and v.strip()},'canonical_design')
    sandbox=row('sandbox');cases=sandbox.get('functional_case_receipts')
    if sandbox.get('exact_candidate_revision')==plan_hash and isinstance(cases,list) and cases and all(isinstance(x,dict) and 'expected' in x and 'actual' in x for x in cases):
        add('TEST_RECEIPT',{'candidate_revision':plan_hash,'execution':sandbox.get('sandbox_run'),'cases':cases},'sandbox')
        add('EXPECTED_ACTUAL',cases,'sandbox')
        add('TEST_MATRIX',sandbox.get('test_matrix'),'sandbox')
        mutations=sandbox.get('mutation_receipts')
        if isinstance(mutations,dict) and mutations.get('candidate_revision')==plan_hash and material(mutations.get('cases')):
            add('MUTATION_RECEIPT',mutations,'sandbox')
    rubric=row('rubric')
    add('INITIAL_EVALUATION',rubric.get('initial_evaluation'),'rubric')
    add('CORRECTION_OR_CLEAN_EVIDENCE',rubric.get('correction_or_clean_evidence'),'rubric')
    add('EXECUTION_BINDING',packet['execution_binding'])
    add('POLICY_SNAPSHOT',{'binding':packet['policy_binding'],'policy_hash':packet['policy_hash'],'rubric_sha256':packet['rubric_sha256']})
    add('WRITE_PLAN',packet['write_plan'],'pre_write_execution_binding_gate')
    if material(row('github_write')) and material(row('github_readback')):
        add('GITHUB_READBACK',{'write':row('github_write'),'readback':row('github_readback')},'github_write','github_readback')
    if material(manifest) and material(row('evidence_log')):
        add('LIFECYCLE_EVIDENCE',{'manifest':manifest,'evidence_log':row('evidence_log'),'execution':packet['execution_binding']},'manifest','evidence_log')
    return sorted(result,key=lambda m:m['ref'])

def prepare_packet(reply):
    require(isinstance(reply,dict) and reply.get('valid') is True and isinstance(reply.get('packet'),dict) and re.fullmatch(r'[0-9a-f]{64}',str(reply.get('packet_sha256',''))),'SKILL_V27_DB_PACKET_INVALID')
    p=reply['packet']
    require(p.get('schema_version')=='LF_SKILL_V27_DB_PACKET_CANDIDATE_V1' and p.get('policy_binding',{}).get('status')=='ACTIVE_ENFORCEMENT' and 'skill_v27_receipt' in p.get('policy_binding',{}).get('required_evidence_keys',[]),'SKILL_V27_DB_BINDING_INVALID')
    policy,source=load_sources(p);materials=project_material(p,policy)
    prepared=prepare_native(p['scope'],policy,source,materials)
    return {'request':prepared['request'],'material':materials,'packet_sha256':reply['packet_sha256']}

def evaluate_packet(reply,raw,identity):
    prepared=prepare_packet(reply);p=reply['packet'];scope=p['scope']
    require(isinstance(identity,dict) and identity.get('repository')==p['repository'] and identity.get('workflow_ref')==p['workflow_ref'] and re.fullmatch(r'[a-f0-9]{40}',str(identity.get('workflow_sha',''))) and re.fullmatch(r'[1-9][0-9]{4,19}',str(identity.get('run_id',''))),'SKILL_V27_RUNNER_IDENTITY_INVALID')
    policy,source=load_sources(p)
    evaluated=evaluate_native(scope,policy,source,prepared['material'],raw)
    return {'schema_version':'LF_SKILL_V27_OIDC_RECEIPT_CANDIDATE_V1','source':'EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE','execution_id':scope['execution_id'],'parent_execution_id':p['parent_execution_id'],'step_id':scope['step_id'],'repository':identity['repository'],'workflow_ref':identity['workflow_ref'],'workflow_sha':identity['workflow_sha'],'run_id':identity['run_id'],'packet_sha256':reply['packet_sha256'],'rubric_sha256':p['rubric_sha256'],'receipt':evaluated['receipt'],'raw':raw}
