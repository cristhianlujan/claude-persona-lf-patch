"""End-to-end check of the V3 skills route through run_private_candidate.py, up to the real renderer.

Technical evidence only: the judge response is a PASS fixture (not a native judgment) and the
generated scene is a flat placeholder (the native image model is outside this repository).
Usage: python run_skills_route_cli_v3.py WORKDIR [--render]   (WORKDIR outside the git checkout)
"""
import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
CLI = HERE / 'run_private_candidate.py'
PROBE = ROOT / 'sandbox_runs/saly_v04_final/social_blueprint_skills_creation_probe_v3.json'
MANIFEST = ROOT / 'sandbox_runs/saly_v04_final/saly_design_tokens_v048.w3c.json'
LOGO = ROOT / 'assets/saly/logo_primary_transparent_asset9.png'
FONTS = Path(os.environ.get('SALY_INTER_DIR', '/usr/share/fonts/opentype/inter'))
WEIGHTS = {'400': 'Regular', '500': 'Medium', '600': 'SemiBold', '700': 'Bold'}


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def main(work_override=None, complete=False, baseline=None):
    work = Path(work_override or sys.argv[1]).resolve()
    render = '--render' in sys.argv[2:]
    work.mkdir(parents=True, exist_ok=False)
    probe = json.loads(PROBE.read_text(encoding='utf-8'))
    if complete:
        sys.path.insert(0,str(ROOT/'supabase/tests'))
        from saly_typography_completion_candidate import repair_p5
        probe=repair_p5(probe)
    assert sha(LOGO) == probe['logo_asset']['sha256'], 'LOGO_HASH'
    (work / 'assets').mkdir()
    (work / 'inventory.json').write_text(json.dumps({'primary_png': {'file': 'logo.png'}, 'photography': {'successor': {'file': 'photo.png'}}}))
    (work / 'brief.json').write_text(json.dumps(probe['brief'], ensure_ascii=False), encoding='utf-8')
    (work / 'logo_asset.json').write_text(json.dumps(probe['logo_asset'], ensure_ascii=False), encoding='utf-8')
    base = [sys.executable, str(CLI), '--assets-dir', str(work / 'assets'), '--output-dir', str(work / 'render'),
            '--inventory', str(work / 'inventory.json'), '--inventory-sha256', sha(work / 'inventory.json'),
            '--manifest', str(MANIFEST), '--manifest-sha256', sha(MANIFEST), '--identity-source', 'file',
            '--creative-brief', str(work / 'brief.json'), '--strategy-only']

    def run(extra):
        r = subprocess.run(base + extra, capture_output=True, text=True, cwd=str(HERE))
        if r.returncode != 0:
            sys.stderr.write(r.stdout[-4000:] + r.stderr[-4000:])
            raise SystemExit('CLI_FAILED rc=%d' % r.returncode)
        return json.loads(r.stdout)

    def bound(name, unbound, request_sha):
        path = work / name
        path.write_text(json.dumps({**unbound, 'request_sha256': request_sha}, ensure_ascii=False), encoding='utf-8')
        return str(path)

    trace = {}
    sp = run([])
    v3 = ['--strategy-response', bound('strategy_response.json', probe['strategy_response_unbound'], sp['sha256']),
          '--art-only', '--skills-route', '--logo-asset', str(work / 'logo_asset.json')]
    one = run(v3)
    assert one['state'] == 'AWAITING_EXPLORATION_RESPONSE' and one['request']['payload']['schema'] == 'SALY_ART_EXPLORATION_REQUEST_V3'
    v3 += ['--exploration-response', bound('exploration_response.json', probe['exploration_response_unbound'], one['request']['sha256'])]
    two = run(v3)
    assert two['state'] == 'AWAITING_SELECTION_RESPONSE' and two['request']['payload']['schema'] == 'SALY_ART_SELECTION_REQUEST_V3'
    v3 += ['--selection-response', bound('selection_response.json', probe['selection_response_unbound'], two['request']['sha256'])]
    packet = run(v3)
    assert 'skill_accounting_contract' in packet['payload']
    v3 += ['--art-response', bound('art_response.json', probe['art_response_unbound'], packet['sha256'])]
    pending = run(v3)
    assert pending['payload']['state'] == 'AWAITING_JUDGE_RESPONSE'
    req = pending['payload']['review_request']
    gen = [l['id'] for l in probe['art_response_unbound']['layers'] if l['kind'] == 'generated']
    row = lambda i: {'id': i, 'applicability': 'APLICA', 'phase': 'BLUEPRINT', 'reason': 'Fixture técnico',
                     'trigger': 'Brief', 'evidence_required': ['Plan'], 'status': 'PASS', 'layer_ids': gen[:1],
                     'source_refs': ['brief'], 'evidence': 'Fixture técnico: no es juicio nativo.', 'action': 'Conservar.'}
    crit = {x['id']: [row('CURRENT')] for x in req['payload']['specialization']['rubric']['criteria']}
    for cid in req['payload']['anti_pattern_ai']['guidance']['mapped_criteria']:
        crit[cid].append(row('ANTI_PATTERN_AI'))
    for facet in req['payload']['advertising_direction']['guidance']['facets']:
        crit[facet['criterion']].append(row(facet['id']))
    review = work / 'review_response_FIXTURE.json'
    review.write_text(json.dumps({'schema': 'SALY_BLUEPRINT_SPECIALIZED_REVIEW_RESPONSE_V2',
                                  'request_sha256': req['sha256'], 'criteria': crit}, ensure_ascii=False), encoding='utf-8')
    v3 += ['--review-response', str(review), '--identity-only']
    bound_art = run(v3)
    assert bound_art['payload']['state'] == 'IDENTITY_BOUND_RESOURCES_PENDING'
    trace.update(blueprint_sha256=bound_art['payload']['blueprint_sha256'],
                 layers=[b['layer'] for b in bound_art['payload']['bindings']], judge='FIXTURE_NOT_NATIVE')
    if render:
        scene = work / 'scene_PLACEHOLDER.png'
        Image.new('RGB', (1080, 640), '#DDE6EE').save(scene)
        res = lambda p, s: {'path': str(p), 'sha256': sha(p), 'status': s}
        logo = work / LOGO.name  # the renderer refuses resources inside a git checkout
        logo.write_bytes(LOGO.read_bytes())
        bindings = {'logo': res(logo, 'APPROVED_EXISTING'),
                    'fonts': {w: res(FONTS / ('Inter-%s.otf' % n), 'LOCAL_CANDIDATE_FONT') for w, n in WEIGHTS.items() if not complete or w!='500'},
                    'generated': {g: res(scene, 'CANDIDATE_REFERENCE_NOT_SCENE') for g in gen}}
        (work / 'resource_bindings.json').write_text(json.dumps(bindings), encoding='utf-8')
        receipt = run(v3 + ['--render-blueprint', '--resource-bindings', str(work / 'resource_bindings.json')])
        png = work / 'render' / 'composition.png'
        with Image.open(png) as im:
            assert im.size == (1080, 1350)
        assert receipt['png_sha256'] == sha(png) and receipt['effect_authority'] is False
        assert not any(l['clipped'] for l in receipt['layers'])
        # Run the common font producer specimen using existing provision and exact P5 receipt.
        sys.path.insert(0,str(ROOT/'supabase/tests'))
        from saly_font_resource_candidate import verify
        font_receipt=verify(bindings,receipt)
        (work/'render'/'font_resource_candidate_receipt.json').write_text(json.dumps(font_receipt,ensure_ascii=False))
        print('SALY_COMMON_FONT_RESOURCE_CANDIDATE_PASS '+json.dumps(font_receipt,ensure_ascii=False),flush=True)
        if complete:
            from saly_typography_completion_candidate import verify_completed
            consumption=verify_completed(bound_art,bindings,receipt,font_receipt,baseline)
            from saly_home_composer_candidate import render_home
            home_render=render_home(bindings,work/'render',consumption['HOME']['candidate_payload_sha256'])
            print('SALY_HOME_FULL_DESKTOP_CANDIDATE_PASS '+json.dumps({k:v for k,v in home_render.items() if k!='audit'},ensure_ascii=False),flush=True)
        else:
            from saly_font_consumer_binding_candidate import verify_consumers
            consumption=verify_consumers(bound_art,bindings,receipt,font_receipt)
        (work/'render'/'font_consumer_binding_receipt.json').write_text(json.dumps(consumption,ensure_ascii=False))
        print(('SALY_TYPOGRAPHY_COMPLETION_CANDIDATE_PASS ' if complete else 'SALY_FONT_CONSUMER_BINDING_CANDIDATE_PASS ')+json.dumps(consumption,ensure_ascii=False),flush=True)
        trace.update(png_sha256=receipt['png_sha256'], scene='PLACEHOLDER_NOT_GENERATED',
                     clipped=[l['id'] for l in receipt['layers'] if l['clipped']])
    print('SALY_SKILLS_V3_CLI_TRACE ' + json.dumps(trace, ensure_ascii=False), flush=True)
    return 0


if __name__ == '__main__':
    code=main()
    if code==0 and '--render' in sys.argv[2:]:
        import shutil
        root=Path(sys.argv[1]).resolve()
        base_receipt=json.loads((root/'render'/'receipt.json').read_text())
        candidate=root.parent/(root.name+'-typography-completion')
        code=main(candidate,complete=True,baseline=base_receipt)
        if code==0:
            for name in ['composition.png','receipt.json','font_consumer_binding_receipt.json']:
                shutil.copyfile(candidate/'render'/name,root/'render'/('typography_completion_'+name))
            for name in ['home_composition_candidate.png','home_composition_candidate.html','home_composition_candidate_receipt.json','home_composer_payload.json']:
                shutil.copyfile(candidate/'render'/name,root/'render'/name)
    raise SystemExit(code)
