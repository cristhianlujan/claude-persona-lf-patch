# LF_SKILL_OPEN_SUCCESSOR_EXECUTION

Generic governed pre-write successor opening under existing Profile Creator. Source requirement: https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5530. Existing replay: scripts/lf_profile_creator_replay.py (PR #5494). This package does not grant execution authority. Runtime source, registration and qualification are separately governed; verify exact published revision before use.

Read SKILL.md first. Run `python3 validators/validate_pack.py` and `python3 evals/evaluate.py` from this package or from the repository root using the corresponding path. These verify only package structure and deterministic input cases. The database and Edge tests are separate required functional receipts.
