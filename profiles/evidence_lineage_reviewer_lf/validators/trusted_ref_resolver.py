#!/usr/bin/env python3
import hashlib
import json
import re
import subprocess
from pathlib import Path
from urllib.parse import urlparse

GITHUB_REF = re.compile(
    r"^github://(?P<repo>[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)@(?P<revision>[0-9a-f]{40})/(?P<path>.+)$"
)
PROFILE_EXECUTION_OPERATION = "EJECUCION_PERFIL_LF"
# Fuentes que el servidor leyó para esta misma ejecución (docs/harness/consumo/correr_un_perfil.md).
SERVER_STEP_SCHEMA = "LF_REVIEWED_EXECUTION_STEP_V1"
SERVER_STEP_REF = re.compile(
    r"^supabase://public\.lf_operation_execution_steps/(EXEC-PROFILE-GATE2-[0-9A-F]{24})#(45|50|60|70)$"
)
SERVER_RULE_SCHEMA = "LF_RULE_SOURCE_V1"
SERVER_RULE_REF = re.compile(
    r"^supabase://(?:lf_ops|saly)\.nucleo_regla_versiones/[A-Za-z0-9][A-Za-z0-9_.-]{0,127}@[0-9]{1,6}$"
)
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")


class ResolutionError(RuntimeError):
    def __init__(self, code, detail=""):
        super().__init__(f"{code}:{detail}" if detail else code)
        self.code = code
        self.detail = detail


def _run_git(root, args, *, text=False):
    proc = subprocess.run(
        ["git", "-C", str(root), *args],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=text,
    )
    if proc.returncode != 0:
        detail = proc.stderr.strip() if text else proc.stderr.decode("utf-8", "replace").strip()
        raise ResolutionError("GIT_READBACK_FAILED", detail[:240])
    return proc.stdout


def repo_root(start=None):
    start = Path(start or __file__).resolve()
    cwd = start if start.is_dir() else start.parent
    proc = subprocess.run(
        ["git", "-C", str(cwd), "rev-parse", "--show-toplevel"],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise ResolutionError("REPOSITORY_ROOT_UNRESOLVED", proc.stderr.strip()[:240])
    return Path(proc.stdout.strip()).resolve()


def _origin_slug(root):
    origin = _run_git(root, ["remote", "get-url", "origin"], text=True).strip()
    if origin.startswith("git@github.com:"):
        slug = origin.split(":", 1)[1]
    else:
        parsed = urlparse(origin)
        if parsed.hostname not in {"github.com", "www.github.com"}:
            raise ResolutionError("UNSUPPORTED_ORIGIN", origin)
        slug = parsed.path.lstrip("/")
    if slug.endswith(".git"):
        slug = slug[:-4]
    if slug.count("/") != 1:
        raise ResolutionError("ORIGIN_REPO_UNRESOLVED", slug)
    return slug


class TrustedRefResolver:
    """Resolve immutable same-repository GitHub refs from Git bytes.

    Candidate flags such as observed/read/current never create evidence. This
    resolver derives bytes, SHA-256 and currentness from the checked-out repo.
    Other providers require a separately authorized resolver and fail closed here.
    """

    def __init__(self, root=None):
        self.root = repo_root(root)
        self.repo = _origin_slug(self.root)
        self.head = _run_git(self.root, ["rev-parse", "HEAD"], text=True).strip()

    def resolve(self, ref):
        if not isinstance(ref, str):
            raise ResolutionError("REF_MISSING")
        match = GITHUB_REF.fullmatch(ref.strip())
        if not match:
            raise ResolutionError("UNSUPPORTED_REF_SCHEME", ref[:160])

        repo = match.group("repo")
        revision = match.group("revision")
        path = match.group("path")
        if repo != self.repo:
            raise ResolutionError("FOREIGN_REPO_NOT_RESOLVABLE_BY_LOCAL_TRUSTED_RESOLVER", repo)
        parts = Path(path).parts
        if path.startswith("/") or ".." in parts or not path or "\x00" in path or ":" in path:
            raise ResolutionError("UNSAFE_REPOSITORY_PATH", path[:160])

        _run_git(self.root, ["cat-file", "-e", f"{revision}^{{commit}}"])
        raw = _run_git(self.root, ["show", f"{revision}:{path}"])
        return {
            "ref": ref,
            "repo": repo,
            "revision": revision,
            "path": path,
            "sha256": hashlib.sha256(raw).hexdigest(),
            "bytes": len(raw),
            "current": revision == self.head,
            "raw": raw,
        }


class ServerEvidenceResolver:
    """Resuelve lo que leyó el servidor: pasos de ejecuciones y reglas publicadas. Lo demás sigue en Git.

    `sources` viene del manifiesto del ejecutor, nunca del resultado que se valida. La huella es la que
    guardó el servidor: `candidate_sha256` del paso o `sha256` de la versión de la regla. Este archivo es
    el mismo en Quality Pack y en Linaje de evidencia.
    """

    def __init__(self, sources, fallback=None):
        self.sources = sources if isinstance(sources, dict) else {}
        self.fallback = fallback

    def _git(self):
        if self.fallback is None:
            self.fallback = TrustedRefResolver()
        return self.fallback

    @property
    def head(self):
        return self._git().head

    def resolve(self, ref):
        key = ref.strip() if isinstance(ref, str) else ""
        step, rule = SERVER_STEP_REF.fullmatch(key), SERVER_RULE_REF.fullmatch(key)
        if not step and not rule:
            return self._git().resolve(ref)
        row = self.sources.get(key)
        if not isinstance(row, dict) or not isinstance(row.get("content"), str):
            raise ResolutionError("SERVER_EVIDENCE_NOT_SUPPLIED", key[:160])
        raw = row["content"].encode("utf-8")
        if hashlib.sha256(raw).hexdigest() != row.get("sha256"):
            raise ResolutionError("SERVER_EVIDENCE_DIGEST_MISMATCH", key[:160])
        try:
            record = json.loads(raw)
        except ValueError:
            raise ResolutionError("SERVER_EVIDENCE_INVALID", key[:160])
        if not isinstance(record, dict):
            raise ResolutionError("SERVER_EVIDENCE_INVALID", key[:160])
        if rule:
            digest = record.get("sha256")
            if (record.get("schema") != SERVER_RULE_SCHEMA or record.get("ref") != key
                    or not isinstance(digest, str) or not SHA256_RE.fullmatch(digest)):
                raise ResolutionError("SERVER_EVIDENCE_INVALID", key[:160])
            # Una versión reemplazada conserva el estado PUBLICADA: solo `current` dice si rige.
            return {"ref": key, "sha256": digest, "current": record.get("current") is True, "raw": raw}
        digest = record.get("candidate_sha256")
        if (record.get("schema") != SERVER_STEP_SCHEMA
                or record.get("execution_id") != step.group(1)
                or str(record.get("step_order")) != step.group(2)
                or record.get("operation_code") != PROFILE_EXECUTION_OPERATION
                or record.get("execution_status") != "COMPLETED"
                or record.get("step_status") != "STEP_PASS_WITH_EVIDENCE"
                or not isinstance(digest, str) or not SHA256_RE.fullmatch(digest.lower())):
            raise ResolutionError("SERVER_EVIDENCE_NOT_CLOSED", key[:160])
        return {"ref": key, "sha256": digest.lower(), "current": True, "raw": raw, "record": record}
