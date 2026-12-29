"""Sandbox only: resolve two common approved tokens by exact source reference.
No Figma, Supabase or production writes; no advertising palette exposed to Home.
"""
import hashlib,json,re,sys,importlib.util,copy
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'scripts'))
import saly_p5_official_sources_v1 as official
SRC=ROOT/'scripts/saly_p5_official_sources_v1.py'
HOME=ROOT/'skills/profile_creator/operational_cases/ui_architect/runs/RUN-SALY-HOME-COMPOSITION-INTENT-001-CANDIDATE-20261224.json'
SNAP=ROOT/official.SNAPSHOT_PATH
VIS=ROOT/'skills/visual_direction/runtime/revisar.py'
PINS={VIS:'045782a1b2239871d9ca6afa17203ff65fd67cfb',SRC:'d71606775e02047d9c5a9d2bde905b421b668521',HOME:'8516c2fe5c25f92b18eab965a67d247d06c093d8',SNAP:'58e5da95691833edd6764c89c9b9474cc6811171'}
SHA='babe4d97daca645f69c928e9972ab15ac7f59f29e287494243f100d707555a31'
CODES=['color.brand.primary','color.action.primary.bg']
def checked(path):
    b=path.read_bytes()
    assert hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==PINS[path],str(path)
    return b
def emit(x): print(json.dumps(x,separators=(',',':')),flush=True)
def request(): return {'snapshot_sha256':SHA,'codes':CODES}
def provider(req):
    assert req==request(),'UNBOUND_IDENTITY_REQUEST'
    checked(SRC);checked(SNAP)
    snapshot,sha=official.load();assert sha==SHA
    rows=snapshot['sources']['identity_approved']['value']
    by={r['code']:r for r in rows}
    out={}
    for code in req['codes']:
        value,path=official._resolve(code,rows)
        assert isinstance(value,str) and official.HEX.fullmatch(value)
        out[code]={'hex':value.upper(),'path':path,'versions':[by[c]['version'] for c in path],'status':'APPROVED'}
    return {'snapshot_sha256':sha,'tokens':out}
def rpc():
    emit({'request':request()})
    r=json.loads(sys.stdin.readline())
    assert r['status']=='COMPLETED' and r['skill_run_id'] and r['evidence_ref']
    out=r['output']['resolved']
    assert out['snapshot_sha256']==SHA and set(out['tokens'])==set(CODES)
    assert all(t['status']=='APPROVED' for t in out['tokens'].values())
    return out['tokens']
def direction_gate(deliverable, *, required):
    """Candidate for an admitted visual-direction requirement, not a global V6 change."""
    if not required:
        return []
    checked(VIS)
    spec=importlib.util.spec_from_file_location('visual_direction_ref',VIS)
    m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
    errors=[]
    d=deliverable.get('visual_direction')
    if not isinstance(d,dict):
        return ['VISUAL_DIRECTION_REQUIRED']
    m.revisar_direcciones(d,'Home B2B',lambda c,w,z:errors.append(c))
    return errors
def direction_regression():
    d=json.loads(checked(HOME))['output']['deliverable_created']
    assert not direction_gate(d,required=True)
    missing=copy.deepcopy(d);missing.pop('visual_direction')
    assert direction_gate(missing,required=True)==['VISUAL_DIRECTION_REQUIRED']
    assert direction_gate(missing,required=False)==[]
    repeated=copy.deepcopy(d);repeated['visual_direction']['direcciones']=[repeated['visual_direction']['direcciones'][0]]*3
    assert 'DIRECCIONES_PARECIDAS' in direction_gate(repeated,required=True)
    no_reason=copy.deepcopy(d);no_reason['visual_direction']['motivo']=''
    assert 'ELECCION_SIN_MOTIVO' in direction_gate(no_reason,required=True)
    # The prior Home run explicitly declares no runtime attestation.
    record=json.loads(checked(HOME))
    assert record['attestation']=='NONE'
    assert 'sin probar' in d['layout_grid']['responsive'].lower()
    assert any('teclado' in x and 'sin probar' in x for x in d['risk_controls'])
    return {'checks':5,'legacy_unselected_preserved':True,'scope':'EXPLICIT_SELECTED_REQUIREMENT',
            'qualification':False,'home_runtime_gaps':{'C19':'NO_INTERACTION_ACCESSIBILITY_ATTESTATION','C20':'NO_RESPONSIVE_ATTESTATION'}}

def contextual_home(readback):
    """Consume the shared PG17 producer readback at the existing Home test adapter.
    No provider call/authority here: upstream R09 reads exact persisted JSONB
    and the existing policy selector supplies the candidate scope.
    """
    # The shared PG17 producer and policy selector already checked the exact
    # R09 row, parent, input, output, context and version set in the same transaction.
    # This fixture is not a trusted admission/receipt verifier or operational API.
    r=readback['receipt']; output=r['output']
    policy=json.loads(readback['policy_text']); ctx=json.loads(readback['input_text'])['request']
    assert r['skill_code']=='SOURCE_RESOLUTION_REF' and output['source_contract']==policy['source_contract']
    assert output['source_contract']['source_ref']==ctx['source_ref']
    scope=readback['projection']; rows={x['element_code']:x for x in output['resolved']}
    selected={x['code']:x for x in scope['selected']}
    src=[{'code':c,'value':rows[c]['value_json']['value']} for c in selected]
    values={c:official._resolve(c,src)[0] for c in selected}
    # The existing V6 boundary is the actual deterministic design projection;
    # the historical candidate is untouched and not promoted or rendered.
    record=json.loads(checked(HOME)); assert record['attestation']=='NONE'
    candidate=copy.deepcopy(record['output']); d=candidate['deliverable_created']
    for role,c in {'brand':CODES[0],'action':CODES[1]}.items():
        assert d['token_map']['canonical'][role][:7].upper()==values[c].upper()
    d['token_map']['contextual_candidate_values']=values
    candidate['governance_envelope']['context']['identity_readback']={
        'source_ref':ctx['source_ref'],'provider':policy['resolver'],'source_contract':output['source_contract'],
        'receipt_ref':r['evidence_ref'],'policy_sha256':readback['policy_sha256'],
        'manifest_sha256':readback['manifest_sha256'],'context':ctx}
    boundary_path=ROOT/'profiles/ui_architect/validators/validate_composer_payload_boundary.py'
    PINS[boundary_path]='51683d3a7ba3d4aca86d6667d8951e32205461c3'
    checked(boundary_path)
    spec=importlib.util.spec_from_file_location('ui_v6_boundary',boundary_path)
    boundary=importlib.util.module_from_spec(spec);spec.loader.exec_module(boundary)
    candidate['composer_payload']=boundary.build_composer_payload(d)
    assert not boundary.validate(candidate)
    assert candidate['composer_payload']['token_map']['contextual_candidate_values']==values
    assert 'identity_readback' not in json.dumps(candidate['composer_payload'])
    families=sorted({rows[c]['family'] for c in selected})
    return {'receipt_ref':r['evidence_ref'],'visible':len(rows),'selected':len(selected),'families':families,
            'same_official_provider':policy['resolver']=='saly.resolve_identity',
            'effect_authority':False,'generation_authorized':False,'attestation':'NONE','scope':'V6_DESIGN_PROJECTION_FIXTURE_ONLY'}

if __name__=='__main__':
    checked(SRC)
    if sys.argv[1]!='Home-contextual': checked(SNAP)
    if sys.argv[1]=='Home-contextual':
        emit(contextual_home(json.loads(sys.stdin.read())))
    elif sys.argv[1]=='direction-regression':
        emit(direction_regression())
    elif sys.argv[1]=='provider':
        emit(provider(json.loads(sys.stdin.read())))
    elif sys.argv[1]=='P5':
        snapshot,sha=official.load();assert sha==SHA
        expected=official.palette(snapshot)
        result=rpc()
        original=official._resolve; consumed=[]
        def resolve(code,rows):
            if code in result:
                consumed.append(code);t=result[code];return t['hex'],t['path']
            return original(code,rows)
        official._resolve=resolve
        got=official.palette(snapshot)
        assert got==expected and set(consumed)==set(CODES)
        emit({'done':True,'consumed_codes':consumed,'palette_roles':len(got),'specialization_preserved':True})
    elif sys.argv[1]=='Home':
        home=json.loads(checked(HOME))['output']['deliverable_created']['token_map']
        tokens=rpc()
        # Candidate adapter consumes only the two reference-bound canonical claims.
        # Existing Home candidate/proposal fields are not approved or rewritten.
        roles={'brand':CODES[0],'action':CODES[1]}
        for role,code in roles.items():
            assert re.match(r'^#[0-9A-Fa-f]{6}(?: |$)',home['canonical'][role])
            assert home['canonical'][role][:7].upper()==tokens[code]['hex'],role
        emit({'done':True,'consumed_codes':list(roles.values()),'canonical_roles':list(roles),'candidate_promoted':False,'scope':'TWO_CANONICAL_TOKEN_CLAIMS_ONLY'})
    else: raise ValueError('unknown lane')
