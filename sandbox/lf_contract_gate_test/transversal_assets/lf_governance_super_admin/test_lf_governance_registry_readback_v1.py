from __future__ import annotations

import argparse
import json
import re
import runpy
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CONTRACT = ROOT / "lf_governance_super_admin_contract_v1.json"
READBACK = ROOT / "LF_GOVERNANCE_registry_readback_v1.sql"


def contrastar_lectura(rows, contract):
    """Contraste administrativo puntual. El origen se verifica fuera del archivo."""
    cls = runpy.run_path(str(ROOT.parent / "validation_report/validation_report.py"))["ValidationReport"]
    report = cls(name="lf_governance_registry_readback")
    unique = isinstance(rows, list) and len(rows) == 1 and isinstance(rows[0], dict)
    row = rows[0] if unique else {}
    fields = ("activas", "compatibles", "capacidades", "operaciones", "total",
              "entrantes", "salientes", "asociadas", "dependencias")
    report.check("lectura", unique and set(row) == set(fields) | {"observado_en", "relaciones_sha256"},
                 "LECTURA_AGREGADA_INVALIDA")
    try:
        timestamp = datetime.fromisoformat(row.get("observado_en", "").replace("Z", "+00:00"))
        dated = timestamp.tzinfo is not None
    except (AttributeError, TypeError, ValueError):
        dated = False
    report.check("lectura", dated, "CORTE_SIN_FECHA")
    counts = {k: v for k in fields if type(v := row.get(k)) is int and v >= 0}
    report.check("lectura", len(counts) == len(fields), "CONTEO_INVALIDO")
    report.check("contrato", contract.get("supabase_registered") is False
                 and contract.get("binding_materialized") is False
                 and contract.get("super_admin") == "LF_GOVERNANCE"
                 and contract.get("applicability_authority") == "CHANGESET_GOVERNANCE_LF_V1",
                 "CONTRATO_HISTORICO_DIVERGENTE")
    report.check("identidad", counts.get("activas") == 1 and counts.get("compatibles") == 1,
                 "RAIZ_NO_UNIVOCA_O_INCOMPATIBLE")
    for k in ("capacidades", "operaciones"):
        report.check("clasificacion", counts.get(k) == 0, "COLISION_" + k.upper())
    report.check("relaciones", len(counts) == len(fields)
                 and counts["entrantes"] + counts["salientes"] == counts["total"]
                 and counts["asociadas"] + counts["dependencias"] <= counts["total"],
                 "RELACIONES_INCONSISTENTES")
    digest = row.get("relaciones_sha256")
    report.check("relaciones", isinstance(digest, str) and re.fullmatch("[0-9a-f]{64}", digest),
                 "HUELLA_RELACIONES_INVALIDA")
    return report.result()


def test_contraste_administrativo():
    contract = json.loads(CONTRACT.read_text(encoding="utf-8"))
    sample = dict(observado_en="2026-01-01T00:00:00Z", activas=1, compatibles=1,
                  capacidades=0, operaciones=0, total=3, entrantes=2, salientes=1,
                  asociadas=1, dependencias=1, relaciones_sha256="a" * 64)
    assert contrastar_lectura([sample], contract)["verdict"] == "PASS"
    for rows in ([], [sample, sample], [dict(sample, activas=True)],
                 [dict(sample, compatibles=0)], [dict(sample, extra="private")],
                 [dict(sample, relaciones_sha256="")], [dict(sample, observado_en="")]):
        assert contrastar_lectura(rows, contract)["verdict"] == "FAIL"
    drift = dict(sample, activas=2, capacidades=1, operaciones=1, total=0)
    failures = contrastar_lectura([drift], contract)["failures"]
    assert {f["code"] for f in failures} == {
        "RAIZ_NO_UNIVOCA_O_INCOMPATIBLE", "COLISION_CAPACIDADES",
        "COLISION_OPERACIONES", "RELACIONES_INCONSISTENTES"}
    assert contrastar_lectura([sample], dict(contract, supabase_registered=True))["verdict"] == "FAIL"
    sql = READBACK.read_text(encoding="utf-8")
    assert sql.count(";") == 1 and sql.rstrip().endswith(";")
    assert not re.search(r"\b(insert|delete|update|merge|do|call|create|alter|drop|copy)\b", sql, re.I)
    for source in ("lf_activos", "lf_activo_relaciones", "lf_capability_registry", "lf_operation_registry"):
        assert "public." + source in sql


def main(readback=None) -> int:
    contract = json.loads(CONTRACT.read_text(encoding="utf-8"))
    test_contraste_administrativo()
    if readback is not None:
        try:
            rows = json.loads(readback.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            rows = []
        report = contrastar_lectura(rows, contract)
        print(json.dumps(report, sort_keys=True))
        return int(report["verdict"] != "PASS")
    print("PASS_LF_GOVERNANCE_REGISTRY_READBACK_V1 source_only=true readback=NOT_RUN")
    return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--readback", type=Path)
    raise SystemExit(main(parser.parse_args().readback))
