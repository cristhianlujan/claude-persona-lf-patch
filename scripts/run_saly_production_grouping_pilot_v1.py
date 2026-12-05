"""Offline, never released. Compare exact historical first render to one new first render.
Only the composition call is replaced in memory; same canonical components and QA.
No new screen design JSON, no previous judge verdict, no extra creative questions.
"""
from copy import deepcopy
import base64
import hashlib
import json
from pathlib import Path
import os
import subprocess
from unittest.mock import patch
from PIL import Image
import io
import saly_creative_production_v42 as production
import saly_creative_art_direction_v43 as art
from saly_creative_contract_v4 import canonical, seal

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/"pilot-output"
SPEC_SHA="0ce02f18e2bbc4730c2a6c61ab86dd0fca846cbac2457cc93cea2f623170e907"
BASE_PNG="034773e0bf8ab765638cebb1e7e4b612e94ed382694754d8e1b0324d9ca707ed"
BASE_RUN=46902742834
BASE_JOB=143536513423
BASE_HEAD="5ed4fed14500b06b6d23b2b9cc09966b4afab8e8"
REPO="cristhianlujan/claude-persona-lf-patch"
# Native GPT's composition choice frozen BEFORE first render. The alternative
# decision-first places available balance inside the task panel. Context-first
# avoids mistaking available balance for the requested amount. Both are genuine
# group structures, not alignment variants. Selected once, no visual feedback.
COMPOSITION={"group_roles":["question","selection","other"],"organization":"CONTEXT_THEN_DECISION",
 "alternative":"QUESTION_THEN_CONTEXT_WITHIN_DECISION",
 "inner_gaps":[22,20],"panel_pad_y":18,"panel_pad_x":8,"panel_radius":22,
 "outer_space_weights":[0.30,0.35,0.35],
 "intent":"Saldo como contexto separado. Una sola unidad de decisión contiene pregunta, opciones y otro monto. Repartir el espacio exterior entre grupos, sin estirar controles ni modificar el selector."}
def sha(raw): return hashlib.sha256(raw).hexdigest()
def pg_jsonb(x):
    # Exact text representation of this readback's JSONB primitive types.
    if isinstance(x,dict):
        return "{"+", ".join(json.dumps(k,ensure_ascii=False)+": "+pg_jsonb(x[k]) for k in sorted(x,key=lambda k:(len(k.encode()),k.encode())))+"}"
    if isinstance(x,list): return "["+", ".join(pg_jsonb(v) for v in x)+"]"
    return json.dumps(x,ensure_ascii=False)
def source_spec():
    # Reuse the existing screen fixture, not a new authored screen specification.
    # Add source-only metadata read from the actual order; recompute DB seal.
    s=deepcopy(next(s for s in json.loads((ROOT/"sandbox/creative_factory/v4/screens.json").read_text()) if s["layout"]=="SOLICITAR_ADELANTO_V1"))
    s.update(order_id=28,item_id=32,spec_sha256=SPEC_SHA,schema_version="SALY_RENDER_SPEC_V3",
             visual={},owner_amendment=False,source_run_id=None,brand=s["cta_bg"],
             tokens_source="saly.v_identity_current",order_structure="ORDER_STRUCTURE_V1_ALL_TEXT_LITERAL",restrictions=None)
    fields=("schema_version","visual","owner_amendment","order_id","item_id","source_run_id","layout","business","width","height","copy","cta_bg","cta_fg","brand","tokens","tokens_source","order_structure","logo_asset_id","logo_sha256","restrictions")
    actual=sha(pg_jsonb({k:s[k] for k in fields}).encode())
    assert actual==SPEC_SHA,("SOURCE_SPEC_RECONSTRUCTION_MISMATCH",actual)
    s["logo_dir"]=str(ROOT/"assets")
    return s

GROUP_JS=r"""
(p) => {
  const c=document.querySelector('.content'), z=document.querySelector('.z'), cta=document.querySelector('#cta');
  if(!c||!z||!cta)throw Error('PILOT_STRUCTURE');
  const direct=[...c.children];
  const title=direct.find(e=>e.classList.contains('title'));
  const balance=direct.find(e=>e.classList.contains('card')&&e.querySelector('.hero-a'));
  const q=direct.find(e=>e.classList.contains('q'));
  const selection=direct.find(e=>e.querySelector('.opt[data-recommended="true"]'));
  const field=direct.find(e=>e.classList.contains('field'));
  if(direct.length!==7||[title,balance,q,selection,field].some(e=>!e)||new Set([title,balance,q,selection,field]).size!==5)
      throw Error('PILOT_ORIGINAL_FIXED_SEQUENCE');
  const logo=document.querySelector('#logo'), header=direct.find(e=>e.classList.contains('hdr')), status=direct.find(e=>e.classList.contains('status'));
  if(!logo||!header||!status)throw Error('PILOT_PROTECTED_MISSING');
  const rect=e=>{let r=e.getBoundingClientRect();return [r.x,r.y,r.width,r.height]};
  const protectedBefore=[logo,header,status,cta].map(e=>({html:e.outerHTML,box:rect(e)}));
  const cards=[...selection.querySelectorAll('.opt')];
  if(cards.length!==3)throw Error('PILOT_SELECTOR_CARDINALITY');
  const cardBefore=cards.map(e=>({html:e.outerHTML,box:rect(e)}));
  const copyBefore=[...c.querySelectorAll('[data-literal]')].map(e=>e.dataset.literal).sort();
  const group=document.createElement('section');
  group.dataset.pilotGroup='decision';
  group.setAttribute('role','group');
  q.id='pilot-amount-question'; group.setAttribute('aria-labelledby',q.id);
  group.style.cssText='display:flex;flex-direction:column;gap:0;position:relative;'+
    'margin-inline:-'+p.panel_pad_x+'px;padding:'+p.panel_pad_y+'px '+p.panel_pad_x+'px;'+
    'border-radius:'+p.panel_radius+'px;background:'+p.surface+';outline:1px solid '+p.border;
  c.insertBefore(group,q);
  group.append(q,selection,field);
  q.style.marginTop='0px';
  selection.style.marginTop=p.inner_gaps[0]+'px';
  field.style.marginTop=p.inner_gaps[1]+'px';
  balance.style.marginTop='0px';group.style.marginTop='0px';
  const zoom=parseFloat(getComputedStyle(z).zoom)||1;
  const free=(cta.getBoundingClientRect().top-title.getBoundingClientRect().bottom-
      balance.getBoundingClientRect().height-group.getBoundingClientRect().height)/zoom;
  if(free<0)throw Error('PILOT_NO_SPACE');
  balance.style.marginTop=(free*p.outer_space_weights[0])+'px';
  group.style.marginTop=(free*p.outer_space_weights[1])+'px';
  const near=(a,b)=>Math.abs(a-b)<0.6;
  const protectedAfter=[logo,header,status,cta].map(e=>({html:e.outerHTML,box:rect(e)}));
  if(protectedAfter.some((v,i)=>v.html!==protectedBefore[i].html||v.box.some((x,k)=>!near(x,protectedBefore[i].box[k]))))
      throw Error('PILOT_PROTECTED_CHANGED');
  const cardAfter=cards.map(e=>({html:e.outerHTML,box:rect(e)}));
  if(cardAfter.some((v,i)=>v.html!==cardBefore[i].html||!near(v.box[2],cardBefore[i].box[2])||!near(v.box[3],cardBefore[i].box[3])))
      throw Error('PILOT_SELECTOR_CHANGED');
  const copyAfter=[...c.querySelectorAll('[data-literal]')].map(e=>e.dataset.literal).sort();
  if(JSON.stringify(copyAfter)!==JSON.stringify(copyBefore))throw Error('PILOT_LITERAL_CHANGED');
  if(group.getBoundingClientRect().bottom>=cta.getBoundingClientRect().top)throw Error('PILOT_CTA_OVERLAP');
  const clearance=(a,b)=>(b.getBoundingClientRect().top-a.getBoundingClientRect().bottom)/zoom;
  return {tree:[...c.children].map(e=>e===group?{group:[...e.children].map(x=>x===q?'question':x===selection?'selection':'other')}:e.className),
      inner_gaps:[clearance(q,selection),clearance(selection,field)],
      outer_gaps:[clearance(title,balance),clearance(balance,group),clearance(group,cta)],
      protected_boxes:protectedAfter.map(v=>v.box),selector_before:cardBefore.map(v=>v.box),selector_after:cardAfter.map(v=>v.box)};
}
"""
class GroupPage:
    def __init__(self,page,plan):
        self.page=page; self.plan=plan; self.calls=0;self.measurement=None
    def __getattr__(self,name):return getattr(self.page,name)
    def evaluate(self,expression,*args,**kwargs):
        if "ART_COMPOSITION_CARDINALITY" in expression:
            self.calls+=1
            assert self.calls==1,"PILOT_COMPOSITION_CALL_COUNT"
            # Verify old fixed sequence/gap gate first, then replace organization.
            self.page.evaluate(expression,*args,**kwargs)
            self.measurement=self.page.evaluate(GROUP_JS,self.plan)
            return None
        return self.page.evaluate(expression,*args,**kwargs)
def emit(name,raw):
    print("PILOT_PNG",name,sha(raw),len(raw))
    s=base64.b64encode(raw).decode()
    for i in range(0,len(s),8000):print("PILOT_CHUNK",name,i,s[i:i+8000])
def main():
    OUT.mkdir(exist_ok=True)
    spec=source_spec()
    # Source is historical first candidate, not accepted/later corrected render.
    run=json.loads(art.gh(f"repos/{REPO}/actions/runs/{BASE_RUN}"))
    jobs=json.loads(art.gh(f"repos/{REPO}/actions/runs/{BASE_RUN}/jobs?per_page=100"))["jobs"]
    assert run["head_sha"]==BASE_HEAD and run["conclusion"]=="success" and any(j["id"]==BASE_JOB and j["conclusion"]=="success" for j in jobs)
    candidate,png,receipt=art.read_candidate_log(art.candidate_log(REPO,BASE_RUN,BASE_JOB))
    assert candidate["order_id"]==28 and candidate["attempt"]==1 and candidate["spec_sha256"]==SPEC_SHA and sha(png)==BASE_PNG
    assert receipt["engine"]=="DETERMINISTIC_RECIPE" and receipt["logo_sha256"]==spec["logo_sha256"] and receipt["final_ocr"]=="PASS"
    assert Image.open(io.BytesIO(png)).size==(1206,2622)
    (OUT/"actual_first.png").write_bytes(png)
    emit("ACTUAL",png)
    original={k:deepcopy(v) for k,v in receipt["art_direction"].items() if k!="changes"}
    assert art.digest(original)==candidate["direction_sha256"]
    c,baseplan=art.directed(spec,original)
    assert c["spec_sha256"]==candidate["contract_sha256"] and art.digest(baseplan)==receipt["component_plan_sha256"],"PILOT_BASELINE_PLAN_DRIFT"
    # Preserve original style decisions and component selection. Only group
    # and outer distribution change; no previous judge is supplied.
    direction=deepcopy(original)
    direction["intent"]=COMPOSITION["intent"]
    assert direction["attempt"]==1 and direction["previous"] is None
    c,plan=art.directed(spec,direction)
    assert plan["component_catalog"]==baseplan["component_catalog"] and plan["selection_pattern"]==baseplan["selection_pattern"]
    composition={**COMPOSITION,"surface":spec["tokens"]["color.surface.white"],"border":spec["tokens"]["color.stroke.gray.200"]}
    plan["pilot_composition"]=deepcopy(composition)
    c=seal({**{k:v for k,v in c.items() if k!="spec_sha256"},"component_plan_sha256":art.digest(plan)})
    calls=[]
    original_render=production.render_candidate
    def render(page,s,p,variant,logo):
        assert p["pilot_composition"]==composition
        proxy=GroupPage(page,p["pilot_composition"])
        result=original_render(proxy,s,p,variant,logo)
        assert proxy.calls==1 and proxy.measurement is not None
        calls.append(proxy.measurement)
        return result
    try:
        with patch.object(production,"render_candidate",render):
            production.run_production(spec,c,OUT/"pilot_first.png",OUT/"pilot_receipt.json",directed_plan=plan)
    except Exception as exc:
        (OUT/"comparison.json").write_text(json.dumps({"state":"FIRST_PILOT_RENDER_FAILED","error":str(exc),"spec_sha256":SPEC_SHA,"actual_sha256":BASE_PNG,"composition":composition},ensure_ascii=False))
        raise
    new=(OUT/"pilot_first.png").read_bytes()
    new_receipt=json.loads((OUT/"pilot_receipt.json").read_text())
    assert len(calls)==1 and sha(new)==new_receipt["sha256"] and sha(new)!=BASE_PNG
    assert new_receipt["logo_sha256"]==receipt["logo_sha256"] and new_receipt["final_ocr"]=="PASS" and new_receipt["literals_checked"]==receipt["literals_checked"]==len(spec["copy"])
    assert new_receipt["component_plan"]["selection_pattern"]==receipt["component_plan"]["selection_pattern"]
    assert new_receipt["component_plan"]["component_catalog"]==receipt["component_plan"]["component_catalog"]
    assert Image.open(io.BytesIO(new)).size==(1206,2622)
    info={"state":"FIRST_RENDERS_READY_FOR_VISUAL_JUDGE_NOT_APPROVED","order_id":28,"spec_sha256":SPEC_SHA,"source_run":BASE_RUN,"source_job":BASE_JOB,
        "actual_sha256":BASE_PNG,"pilot_sha256":sha(new),"pilot_attempt":1,"composition_sha256":art.digest(composition),
        "composition":composition,"measurement":calls[0],"actual_qa":receipt["design_qa"],"pilot_qa":new_receipt["design_qa"],
        "protected_components_unchanged":True,"same_copy_ocr":True}
    (OUT/"comparison.json").write_text(json.dumps(info,ensure_ascii=False,indent=2))
    emit("PILOT",new)
    print("PILOT_COMPARISON",json.dumps(info,ensure_ascii=False))
if __name__=="__main__":main()
