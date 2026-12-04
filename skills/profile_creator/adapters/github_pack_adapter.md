# GitHub Pack Adapter — LF Profile Creator

## Purpose

Prepare profile pack candidates as small controlled GitHub PRs.

## Required branch pattern

`lf/profile-creator-pack-*` or `lf/profile-pack-*`

## Required PR controls

- Draft PR first.
- CI validators must pass.
- Quality Pack Review required.
- Sandbox Test required before merge recommendation.
- Pre-merge comment required.
- Explicit user approval required for merge.

After the required checks and approval, use the repository Merge Train and its
`ready-to-merge` label. Read the merged source back from the verified revision of
`main` using the [delivery checkpoint](../validators/prepare_profile_creation_delivery.py).
Report the PR, revision and source status. When publication is pending, report
the blocking gate or missing caller. Record official creation and catalog
readback separately using the authorized operation.

## Forbidden actions

- Do not merge directly outside the Train.
- Do not enable runtime.
- Do not change ACT-0045.
- Do not write Supabase without explicit approval.
