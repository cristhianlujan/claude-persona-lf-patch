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
    parser.add_argument('--manifest', type=Path, required=True)
    parser.add_argument('--manifest-sha256', required=True)
    parser.add_argument('--creative-brief', type=Path, help='Optional SOCIAL candidate brief; other channels remain unchanged.')
    parser.add_argument('--strategy-only', action='store_true', help='Stop after SOCIAL strategy request or response; never render.')
    parser.add_argument('--strategy-response', type=Path, help='Native-chat strategy response for the exact brief.')
    parser.add_argument('--art-only', action='store_true', help='Stop after SOCIAL art direction; never render.')
    parser.add_argument('--art-response', type=Path, help='Native-chat art direction for the exact accepted strategy.')
    parser.add_argument('--legacy-art-parameters', action='store_true', help='Explicit regression-only V1 art selector.')
    parser.add_argument('--identity-only', action='store_true', help='Resolve candidate identity roles after accepting full blueprint; never render.')
    args = parser.parse_args()
    if args.identity_only and (not args.art_only or args.art_response is None or args.legacy_art_parameters):
        parser.error('--identity-only requires complete blueprint response')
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
            packet = strategy_packet(social_brief(brief), CHANNELS['social'])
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
                    from saly_creative_blueprint_handoff_v1 import identity_context, request_blueprint, accept_blueprint, bind_identity
                    raw_manifest = args.manifest.read_bytes()
                    strategy = result
                    identity = identity_context(raw_manifest, args.manifest_sha256)
                    packet = request_blueprint(strategy, identity)
                    result = packet if args.art_response is None else accept_blueprint(
                        packet, json.loads(args.art_response.read_text(encoding='utf-8')), strategy, identity)
                    if args.identity_only:
                        result = bind_identity(result, strategy, raw_manifest, args.manifest_sha256)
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
