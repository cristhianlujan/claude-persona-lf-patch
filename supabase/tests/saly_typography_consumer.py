"""Read-only reference candidate, C07 identity only; no visual qualification."""
import hashlib,json,sys,re,importlib.util
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'scripts'))
import saly_p5_official_sources_v1 as official
from saly_creative_blueprint_handoff_v1 import identity_context
from saly_p5_chat_delivery_v1 import ASSETS, medidas_distribucion, traits
ROOTS={
'sandbox_runs/saly_v04_final/saly_p5_run_v1_convenio_state.json':'af47ec53823248f36ad14a2cba8889ef540458a6',
'scripts/saly_p5_official_sources_v1.py':'d71606775e02047d9c5a9d2bde905b421b668521',
'sandbox_runs/saly_v04_final/saly_p5_official_sources_v1.json':'58e5da95691833edd6764c89c9b9474cc6811171',
'sandbox_runs/saly_v04_final/saly_design_tokens_v049.w3c.json':'4cfda0dc05b4d6c702abc3ddc606e68d35ff8270',
'skills/profile_creator/operational_cases/ui_architect/runs/RUN-SALY-HOME-COMPOSITION-INTENT-001-CANDIDATE-20261224.json':'8516c2fe5c25f92b18eab965a67d247d06c093d8',
'scripts/saly_p5_chat_delivery_v1.py':'ab8ec9d6fcc99d84cb822cbde27edf696705e856',
'scripts/saly_p5_cold_read_v1.py':'b1911ba7721914b573a2a72eee4c58c017b6097d',
'skills/visual_direction/runtime/revisar.py':'045782a1b2239871d9ca6afa17203ff65fd67cfb'}
SHA='babe4d97daca645f69c928e9972ab15ac7f59f29e287494243f100d707555a31'
REQ={'snapshot_sha256':SHA,'scope':'FONT_FAMILY_AND_WEIGHT_STATUS'}
def checked(path):
    b=(ROOT/path).read_bytes()
    assert hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==ROOTS[path],path
    return b
def emit(d): print(json.dumps(d,separators=(',',':')),flush=True)
def provider(req):
    assert req==REQ,'TYPOGRAPHY_SCOPE_OR_PIN_MISMATCH'
    for p in ROOTS: checked(p)
    s,sha=official.load();assert sha==SHA
    value=official.typography(s)
    assert value['family']=='Inter' and value['approved_weights']==[400,600,700] and value['pending_weights']==[500]
    return {'snapshot_sha256':sha,'typography':value}
def rpc():
    emit({'request':REQ})
    r=json.loads(sys.stdin.readline());assert r['status']=='COMPLETED' and r['skill_run_id'] and r['evidence_ref']
    out=r['output']['resolved'];assert out['snapshot_sha256']==SHA
    return out['typography']
def p5(transport):
    s,sha=official.load()
    raw=checked('sandbox_runs/saly_v04_final/saly_design_tokens_v049.w3c.json')
    base=identity_context(raw,hashlib.sha256(raw).hexdigest(),logo_asset=official.logo_locator_record(s),advertising_palette=True)
    expected=official.official_identity(base,s,sha)
    value=transport(); original=official.typography; calls=[]
    def resolve(snapshot):
        assert snapshot==s
        calls.append(1);return value
    official.typography=resolve
    try: got=official.official_identity(base,s,sha)
    finally: official.typography=original
    assert got==expected and len(calls)==1
    assert got['official_sources']['pending_font_weights']==[500]
    historical=json.loads(checked('sandbox_runs/saly_v04_final/saly_p5_run_v1_convenio_state.json'))
    plans=[]
    for attempt in historical['attempts']:
        boxes={}
        for layer in attempt['art_response']['layers']:
            if layer['kind'] in ('generated','logo'): key=layer['id']
            else:
                assert len(layer['copy_keys'])==1
                key=layer['copy_keys'][0]
            assert key not in boxes
            boxes[key]=layer['box']
        m=medidas_distribucion(boxes)
        plans.append({'planned_text_and_cta_box_pct':m['text_area_pct'],
                      'largest_unoccupied_fixed_box_pct':m['largest_free_pct'],
                      'vertical_position_order':traits(boxes)['order']})
    assert len(plans)==2 and plans[0]==plans[1]
    return {'done':True,'family':got['font_family'],'approved_weights':value['approved_weights'],
            'pending_weights':value['pending_weights'],'renderer_pinned_weights':sorted(w for f,w in ASSETS if f==value['family']),
            'scope':'ACTUAL_OFFICIAL_IDENTITY_CALLSITE_FIXTURE','rendered':False,
            'C08_C09_historical_plans':plans,'geometry_scope':'PLANNED_BOXES_NOT_RENDERED_OR_OBSERVED','C10':'NO_NEW_COLD_READ'}
def home(transport):
    path=next(k for k in ROOTS if '/runs/RUN-' in k)
    record=json.loads(checked(path));d=record['output']['deliverable_created'];v=transport()
    assert record['attestation']=='NONE'
    claims=[c for c in d['component_tree'] if c.get('typography','').startswith(v['family']+' ')]
    pending=[c['component_id'] for c in claims if re.search(r'\b500\b',c['typography'])]
    assert len(claims)==10 and pending==['solicitud_siguiente']
    # "accesos" starts with a role instead of the family; preserve its explicit 500 without inferring family.
    unbound=[c['component_id'] for c in d['component_tree'] if c not in claims]
    assert unbound==['accesos'] and '500' in d['component_tree'][8]['typography']
    assert d['spacing_typography']['precision']=='EXPLORATORY_PROPOSAL'
    assert d['layout_grid']['precision']=='EXPLORATORY_PROPOSAL'
    assert 'sin probar' in d['layout_grid']['responsive'].lower()
    assert 'mirada' not in d['visual_direction']
    # Existing finish checker distinguishes missing cold-read from self-declared intentions.
    spec=importlib.util.spec_from_file_location('visual_ref',ROOT/'skills/visual_direction/runtime/revisar.py')
    m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m);errors=[]
    m.revisar_acabado(d['visual_direction'],'Home',lambda c,w,z:errors.append(c))
    assert 'SIN_MIRADA_EN_FRIO' in errors
    return {'done':True,'scope':'HISTORICAL_SPECIFICATION_CANDIDATE','family_claims':len(claims),
            'pending_weight_components':pending+unbound,'unbound_family_components':unbound,
            'explicit_variant_claims':[c['component_id'] for c in claims if c['typography'].startswith('Inter Display')],
            'C07':'NOT_MEASURED','C08':'EXPLORATORY_GRID_NO_RENDER','C09':'DECLARED_GRAPH_NO_OBSERVED_ORDER',
            'C10':'SIN_MIRADA_EN_FRIO','attestation':'NONE','candidate_promoted':False}
if __name__=='__main__':
    mode=sys.argv[1]
    if mode=='provider': emit(provider(json.loads(sys.stdin.read())))
    elif mode=='P5': emit(p5(rpc))
    elif mode=='Home': emit(home(rpc))
    elif mode=='local':
        v=lambda:provider(REQ)['typography']
        emit({'P5':p5(v),'Home':home(v),'local_only':True})
    else: raise ValueError(mode)

# Native admission recovery: 52144588014 job 161241113047 rejected criteria >100 chars
# before claim (NATIVE_STEP_CONFIG_INVALID). Criteria shortened in draft metadata; logic unchanged.
