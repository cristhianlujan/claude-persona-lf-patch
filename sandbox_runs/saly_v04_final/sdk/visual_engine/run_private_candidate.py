"""Run existing SALY templates and strict QA with a pinned private successor inventory.
Local non-effect candidate only; no DB calls, production activation or official-photo claim.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--assets-dir', type=Path, required=True)
    parser.add_argument('--output-dir', type=Path, required=True)
    parser.add_argument('--inventory', type=Path, required=True)
    parser.add_argument('--inventory-sha256', required=True)
    parser.add_argument('--manifest', type=Path)
    parser.add_argument('--manifest-sha256')
    parser.add_argument('--creative-brief', type=Path, help='Optional SOCIAL candidate brief; other channels remain unchanged.')
    parser.add_argument('--strategy-only', action='store_true', help='Stop after SOCIAL strategy request or response; never render.')
    parser.add_argument('--strategy-response', type=Path, help='Native-chat strategy response for the exact brief.')
    parser.add_argument('--art-only', action='store_true', help='Stop after SOCIAL art direction; never render.')
    parser.add_argument('--art-response', type=Path, help='Native-chat art direction for the exact accepted strategy.')
    parser.add_argument('--legacy-art-parameters', action='store_true', help='Explicit regression-only V1 art selector.')
    parser.add_argument('--baseline-blueprint', action='store_true', help='Explicit V1 regression control; default SOCIAL art uses enriched candidate V2.')
    parser.add_argument('--review-blueprint', action='store_true', help='Request preventive native judge explicitly (default on enriched handoff); no final-image judgment.')
    parser.add_argument('--review-response', type=Path, help='Judge response bound to the exact preventive review request.')
    parser.add_argument('--review-history', type=Path, help='Exact prior attempts returned by the preventive review cycle; retain across corrections.')
    parser.add_argument('--identity-only', action='store_true', help='Resolve candidate identity roles after accepting full blueprint; never render.')
    parser.add_argument('--identity-source', choices=('supabase', 'file'), help='Blueprint default: Supabase. File is explicit offline regression.')
    parser.add_argument('--standard-version-id', type=int)
    parser.add_argument('--context-id', type=int)
    parser.add_argument('--standard-manifest-sha256')
    parser.add_argument('--render-blueprint', action='store_true', help='Materialize a complete identity-bound candidate blueprint; no semantic QA.')
    parser.add_argument('--resource-bindings', type=Path, help='Explicit local logo, font and generated-image registry with hashes.')
    parser.add_argument('--skills-route', action='store_true', help='Opt-in V3: staged exploration and selection with skill accounting before the blueprint.')
    parser.add_argument('--exploration-response', type=Path, help='V3 native exploration response bound to the exact exploration request.')
    parser.add_argument('--selection-response', type=Path, help='V3 native selection response bound to the exact selection request.')
    parser.add_argument('--logo-asset', type=Path, help='V3 approved logo registry row; the blueprint transmits its locator and hash.')
    args = parser.parse_args()
    if args.render_blueprint and (not args.identity_only or args.resource_bindings is None):
        parser.error('--render-blueprint requires --identity-only and --resource-bindings')
    if args.resource_bindings is not None and not args.render_blueprint:
        parser.error('--resource-bindings requires --render-blueprint')
    full_blueprint = args.art_only and not args.legacy_art_parameters
    if args.baseline_blueprint and not full_blueprint:
        parser.error('--baseline-blueprint requires full blueprint path')
    review_requested = args.review_blueprint or args.review_response is not None or args.review_history is not None
    if review_requested and (not full_blueprint or args.baseline_blueprint or args.art_response is None):
        parser.error('Preventive review requires an enriched full blueprint and --art-response')
    # Current V2 candidate handoff always prepares/consumes its preventive review.
    # Explicit V1 regression and historical parameter path retain their behavior.
    review_enabled = full_blueprint and not args.baseline_blueprint and args.art_response is not None
    db_identity = full_blueprint and args.identity_source != 'file'
    if db_identity:
        if args.manifest is not None or args.manifest_sha256 is not None:
            parser.error('Supabase blueprint does not consume a manifest file; select --identity-source file explicitly for offline regression')
        if not (args.standard_version_id and args.context_id and args.standard_manifest_sha256):
            parser.error('Supabase blueprint requires --standard-version-id --context-id --standard-manifest-sha256')
    else:
        if args.identity_source == 'supabase' or any(x is not None for x in (args.standard_version_id, args.context_id, args.standard_manifest_sha256)):
            parser.error('Supabase identity arguments require the full blueprint path')
        if args.manifest is None or args.manifest_sha256 is None:
            parser.error('Offline/replay path requires --manifest and --manifest-sha256')
    if args.identity_only and (not args.art_only or args.art_response is None or args.legacy_art_parameters):
        parser.error('--identity-only requires complete blueprint response')
    if args.skills_route and (not full_blueprint or args.baseline_blueprint or args.logo_asset is None):
        parser.error('--skills-route requires the enriched full blueprint path and --logo-asset')
    if not args.skills_route and any(x is not None for x in (args.exploration_response, args.selection_response, args.logo_asset)):
        parser.error('--exploration-response, --selection-response and --logo-asset require --skills-route')
    if args.selection_response is not None and args.exploration_response is None:
        parser.error('--selection-response requires --exploration-response')
    if args.skills_route and args.art_response is not None and args.selection_response is None:
        parser.error('--skills-route --art-response requires --exploration-response and --selection-response')
    if args.legacy_art_parameters and not args.art_only:
        parser.error('--legacy-art-parameters requires --art-only')
    if args.art_only and (not args.strategy_only or args.strategy_response is None):
        parser.error('--art-only requires --strategy-only and --strategy-response')
    if args.art_response is not None and not args.art_only:
        parser.error('--art-response requires --art-only')
    if args.strategy_only and args.creative_brief is None:
        parser.error('--strategy-only requires --creative-brief')
    if args.strategy_response is not None and not args.strategy_only:
        parser.error('--strategy-response requires --strategy-only')
    raw = args.inventory.read_bytes()
    if hashlib.sha256(raw).hexdigest() != args.inventory_sha256:
        raise ValueError('PRIVATE_CANDIDATE_INVENTORY_HASH_MISMATCH')
    inv = json.loads(raw)
    assets = args.assets_dir.resolve(strict=True)
    def asset_path(name):
        if not isinstance(name, str) or Path(name).name != name:
            raise ValueError('PRIVATE_CANDIDATE_ASSET_NAME_INVALID')
        return str(assets / name)
    os.environ.update(SALY_OUTPUT_DIR=str(args.output_dir.resolve()),
                      SALY_LOGO_PATH=asset_path(inv['primary_png']['file']),
                      SALY_PHOTO_PATH=asset_path(inv['photography']['successor']['file']),
                      SALY_IDENTITY_LOCK_PATH=str(assets / 'identity_lock.v1.json'))
    from renderer import render_private_candidate
    from qa_checks import run_qa
    spec = {'inventory_path': args.inventory, 'inventory_sha256': args.inventory_sha256,
            'manifest_path': args.manifest, 'manifest_sha256': args.manifest_sha256}
    if args.creative_brief is not None:
        from renderer import P, OUTPUTS, CHANNELS, verify_private_candidate, manifest_html, render_html
        brief = json.loads(args.creative_brief.read_text(encoding='utf-8'))
        if args.strategy_only:
            import sys
            sys.path.insert(0, str(Path(__file__).resolve().parents[4] / 'scripts'))
            from saly_visual_director_v44 import strategy_packet, accept_strategy
            from renderer import social_brief
            # Resolve the candidate before strategy so the exact same direction
            # accompanies strategy, art direction, identity binding and rendering.
            identity = None
            from saly_creative_blueprint_handoff_v1 import identity_context, resolve_identity
            if db_identity:
                import psycopg
                dsn = os.environ.get('SALY_READONLY_DSN')
                if not dsn:
                    raise ValueError('SALY_READONLY_DSN_REQUIRED')
                with psycopg.connect(dsn) as conn:
                    conn.read_only = True
                    identity = resolve_identity(conn, version_id=args.standard_version_id,
                                                context_id=args.context_id, expected_sha=args.standard_manifest_sha256)
            elif 'saly.advertising' in json.loads(args.manifest.read_bytes())['$extensions']:
                identity = identity_context(args.manifest.read_bytes(), args.manifest_sha256)
            packet = strategy_packet(social_brief(brief), CHANNELS['social'],
                                     art_direction=identity.get('art_direction') if identity else None)
            result = packet if args.strategy_response is None else accept_strategy(
                packet, json.loads(args.strategy_response.read_text(encoding='utf-8')))
            if args.art_only:
                if args.legacy_art_parameters:
                    from saly_visual_director_v44 import social_art_packet, accept_social_art
                    from renderer import social_direction_capabilities, social_direction
                    caps = social_direction_capabilities()
                    packet = social_art_packet(result, CHANNELS['social'], caps)
                    result = packet if args.art_response is None else accept_social_art(
                        packet, json.loads(args.art_response.read_text(encoding='utf-8')),
                        CHANNELS['social'], caps, social_direction)
                else:
                    from saly_creative_blueprint_handoff_v1 import identity_context, resolve_identity, request_blueprint, accept_blueprint, bind_identity_snapshot
                    strategy = result
                    if identity is None:
                        identity = identity_context(args.manifest.read_bytes(), args.manifest_sha256)
                    decision = None
                    if args.skills_route:
                        from saly_creative_blueprint_handoff_v1 import skills_concept_route, verified_logo_locator
                        logo_asset = json.loads(args.logo_asset.read_text(encoding='utf-8'))
                        if db_identity:
                            identity = {**identity, 'logo_locator': verified_logo_locator(logo_asset, identity['logo_sha256'])}
                        else:
                            identity = identity_context(args.manifest.read_bytes(), args.manifest_sha256, logo_asset=logo_asset)
                        load = lambda path: None if path is None else json.loads(path.read_text(encoding='utf-8'))
                        stage = skills_concept_route(strategy, identity, load(args.exploration_response), load(args.selection_response))
                        if stage['state'] != 'CONCEPT_SELECTED':
                            print(json.dumps(stage, ensure_ascii=False, indent=2))
                            return 0
                        decision = stage['decision']
                    packet = request_blueprint(strategy, identity, enriched=not args.baseline_blueprint, anti_ai=not args.baseline_blueprint, advertising=not args.baseline_blueprint, flexible_cta=not args.baseline_blueprint, concept_decision=decision)
                    result = packet if args.art_response is None else accept_blueprint(
                        packet, json.loads(args.art_response.read_text(encoding='utf-8')), strategy, identity)
                    cycle = None
                    if review_enabled:
                        from saly_creative_blueprint_handoff_v1 import review_blueprint_cycle, bind_reviewed_identity
                        history = [] if args.review_history is None else json.loads(args.review_history.read_text(encoding='utf-8'))
                        review_response = None if args.review_response is None else json.loads(args.review_response.read_text(encoding='utf-8'))
                        # Current candidate requires the specialized anti-AI facets; stale histories fail binding rather than reset.
                        specialized = True
                        cycle = review_blueprint_cycle(result, strategy, identity, history, review_response, specialized=specialized)
                        state = cycle['payload']['state']
                        if state != 'BLUEPRINT_REVIEW_PASS' or not args.identity_only:
                            output = {'blueprint': result, 'preventive_review_cycle': cycle} if state == 'BLUEPRINT_REVIEW_PASS' else cycle
                            print(json.dumps(output, ensure_ascii=False, indent=2))
                            return 0 if state in ('AWAITING_JUDGE_RESPONSE', 'BLUEPRINT_REVIEW_PASS') else 2
                    if args.identity_only:
                        result = bind_reviewed_identity(result, strategy, identity, cycle) if cycle is not None else bind_identity_snapshot(result, strategy, identity)
                        if args.render_blueprint:
                            from blueprint_render import materialize
                            from renderer import capture_artboard
                            result = materialize(result, json.loads(args.resource_bindings.read_text(encoding='utf-8')),
                                                 args.output_dir, capture_artboard)
            print(json.dumps(result, ensure_ascii=False, indent=2))
            return 0
        binding, colors = verify_private_candidate(spec)
        P.mkdir(parents=True, exist_ok=True)
        html = manifest_html('social', colors, binding.get('composition'), binding.get('operational_ui'), creative_brief=brief)
        render_html('social', html, CHANNELS['social'], OUTPUTS['social'], private_candidate=spec, creative_brief=brief)
        result = run_qa(private_candidate=spec, channel='social', creative_brief=brief)
        return 0 if result['passed'] == 1 else 2
    render_private_candidate(spec)
    result = run_qa(private_candidate=spec)
    return 0 if result['passed'] == 4 else 2


if __name__ == '__main__':
    raise SystemExit(main())
