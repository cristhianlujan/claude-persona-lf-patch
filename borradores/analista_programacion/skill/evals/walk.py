"""Recorre un caso como lo haría el Analista: una llamada por paso y otra por grupo."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "runtime"))
from step import execute  # noqa: E402


def walk(fixture, stop=None, log=None):
    """Se detiene en el primer rechazo o antes de `stop`. Devuelve la última respuesta."""
    case, last = fixture["case"], None
    while True:
        probe = last or execute({"call": "RECEIPT", "case": case, "log": log})
        if probe["status"] == "ANALYSIS_READY" or not probe["next_allowed"]:
            return probe
        call, _, where = probe["next_allowed"][0].partition(" ")
        if where == stop:
            return probe
        request = {"case": case, "log": probe["log"], "where": where, "decision": fixture["decisions"].get(where)}
        if call == "PREPARE":
            request.update(call="DECIDE", answer=fixture["answers"].get(where))
        else:
            request.update(call=call)
        last = execute(request)
        if last["status"] not in ("STEP_ACCEPTED", "GROUP_CLOSED"):
            return last
