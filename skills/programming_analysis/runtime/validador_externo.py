"""Ejecuta el validador de fichas de Paulo desde una copia local de su repositorio, sin modificarlo.

Exige la versión fijada en contracts/validador_externo.json y una copia sin cambios.
Si no puede ejecutarlo, devuelve un defecto que bloquea: nunca se da por aprobado.
"""
import json
import subprocess
import sys
from pathlib import Path

PIN = Path(__file__).resolve().parents[1] / "contracts" / "validador_externo.json"

PUENTE = r"""
import json, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
from analysis.host import ficha_readiness as f, ficha_request_readiness as r, deferred_items as diferidos
d = Path(sys.argv[2])
contrato, reglas, generales = f.from_fixture(d)
filas = f.gaps(contrato, reglas, error_rule_codes=generales, service_rules=r.fixture_rules_from_folder(d),
               checklist_spec=f.checklist(), pending=f.fixture_pending(d))
datos = {p.name: json.loads(p.read_text("utf-8")) for p in d.glob("*.json")
         if p.name in (*diferidos.SCANNED, diferidos.FILE)}
pin = d / "SOURCE_PIN.json"
identidad = (json.loads(pin.read_text("utf-8")).get("fixture_id") if pin.is_file() else None) or f._screen(contrato)
_, informe = diferidos.apply(datos, identidad)
faltas = diferidos.decisions(informe)
# No se certifican aplazamientos mientras su declaración conjunta sea incoherente.
aplazadas = set() if faltas else (f.fixture_deferred(d) or set())
salida = [{"codigo": x["code"], "severidad": "APLAZADA" if x["code"] in aplazadas else x["severity"]}
          for x in filas]
# La entrega muestra codigo en cada corrección: conservar la causa y el remedio del informe.
salida += [{"codigo": x["code"] + " — " + x["question"], "severidad": "BLOQUEA"} for x in faltas]
print(json.dumps(salida))
"""


def _git(repo, *args):
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True, timeout=60)


def version_fijada():
    return json.loads(PIN.read_text("utf-8"))["version_fijada"]


def ejecutar(repo, ficha):
    """Devuelve (filas, motivo). motivo es None solo si el validador terminó bien."""
    if repo is None or not (Path(repo) / ".git").exists():
        return [], "No hay una copia local del repositorio de Paulo"
    head = _git(repo, "rev-parse", "HEAD")
    if head.returncode or head.stdout.strip() != version_fijada():
        return [], "La copia no está en la versión fijada"
    estado = _git(repo, "status", "--porcelain", "--untracked-files=no")
    if estado.returncode or estado.stdout.strip():
        return [], "La copia tiene cambios locales"
    try:
        r = subprocess.run([sys.executable, "-I", "-B", "-c", PUENTE, str(Path(repo).resolve()), str(Path(ficha).resolve())],
                           capture_output=True, text=True, timeout=120)
    except subprocess.TimeoutExpired:
        return [], "El validador no terminó en 120 segundos"
    if r.returncode:
        return [], "El validador falló: " + (r.stderr.strip().splitlines() or ["sin detalle"])[-1][:200]
    return json.loads(r.stdout), None
