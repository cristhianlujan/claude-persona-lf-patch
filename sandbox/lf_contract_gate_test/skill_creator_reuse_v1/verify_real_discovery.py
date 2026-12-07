"""Actual checked-out repository discovery regression, no DB or runtime claims."""
import json,sys,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/'scripts'))
from lf_skill_discovery_v1 import discover_git
from lf_skill_discovery_batch_v1 import prepare_discovery_batch
rev=subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip()
cap=[{'id':'OCR','need':'Read pixel text with position/region evidence','terms':['tesseract_tsv','read_literal']}]
req={'execution_id':'fixture:parent','child_execution_id':'fixture:child','steps':[{'step_id':'repo_inventory_full','evidence_payload':{'discovery_request':{'capabilities':cap}}}]}
packet=prepare_discovery_batch(req,{'GITHUB_SHA':rev,'GITHUB_WORKFLOW_SHA':rev,'GITHUB_RUN_ID':'12345'},ROOT,discover_git)
hits=packet['git_packet']['hits']
target='sandbox/story_creator_p0_visual/v1.1/scripts/p0_visual_primitives.py'
factory='scripts/saly_creative_production_v42.py'
by={h['path']:h for h in hits}
assert target in by and factory in by,'REAL_OCR_COMPONENT_NOT_FOUND'
for p in (target,factory):
    want=subprocess.check_output(['git','rev-parse',rev+':'+p],cwd=ROOT,text=True).strip()
    assert by[p]['blob_sha']==want
print('SC17_REAL_GIT_DISCOVERY',json.dumps({'revision':rev,'hits':len(hits),'searches':len(packet['git_packet']['searches']),'wire_bytes':len(json.dumps(packet,ensure_ascii=False,separators=(',',':')).encode()),'P0':by[target],'factory':by[factory],'scope':'real git checkout; functional search terms, not complete semantic discovery'},sort_keys=True))
