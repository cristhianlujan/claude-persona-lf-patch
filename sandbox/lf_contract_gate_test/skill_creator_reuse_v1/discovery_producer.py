"""Compatibility import for candidate tests; producer is in scripts."""
import sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[3]/"scripts"))
from lf_skill_discovery_v1 import canonical_sha, discover_git
