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
    args = parser.parse_args()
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
    render_private_candidate(spec)
    result = run_qa(private_candidate=spec)
    return 0 if result['passed'] == 4 else 2


if __name__ == '__main__':
    raise SystemExit(main())
