#!/usr/bin/env python3
"""Arma docs/harness/INDEX.md: tareas primero, versiones después.

Cada guía declara sus tareas en una línea propia:
  <!-- indice: {"tarea":"…","seccion":"ancla","envio":"…","piezas":[],"tipos":[],"codigos":[]} -->
Las versiones llegan de docx_index.sql (o del INDEX.md actual si solo cambió una guía).
"""
from __future__ import annotations

import argparse
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
BASE = ROOT / "docs/harness"
MARK = re.compile(r"^<!-- indice: (\{.*\}) -->$", re.M)
INI, FIN = "<!-- tareas:inicio -->", "<!-- tareas:fin -->"
SIN = "Sin vínculo"


def anclas(texto: str) -> set[str]:
    texto = re.sub(r"^```.*?^```", "", texto, flags=re.S | re.M)
    vistas: dict[str, int] = {}
    salida = set()
    for titulo in re.findall(r"^#{1,6} (.+?)\s*$", texto, re.M):
        titulo = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", titulo)
        slug = re.sub(r"[^\w\- ]", "", titulo.strip().lower()).replace(" ", "-")
        n = vistas.get(slug, 0)
        vistas[slug] = n + 1
        salida.add(f"{slug}-{n}" if n else slug)
    return salida


def leer(base: pathlib.Path) -> tuple[list[dict], list[str], list[str]]:
    filas, fallas, sin_tarea = [], [], []
    for ruta in sorted((base / "consumo").glob("*.md")):
        texto = ruta.read_text(encoding="utf-8")
        marcas = MARK.findall(texto)
        if not marcas and not ruta.name.startswith("_"):
            sin_tarea.append(ruta.name)
        conocidas = anclas(texto)
        for crudo in marcas:
            try:
                fila = json.loads(crudo)
                tarea, seccion = fila["tarea"], fila["seccion"]
            except (ValueError, KeyError) as error:
                fallas.append(f"{ruta.name}: línea de índice inválida ({error})")
                continue
            if seccion not in conocidas:
                fallas.append(f"{ruta.name}: «{tarea}» apunta a #{seccion}, que no existe")
            filas.append({**fila, "enlace": f"consumo/{ruta.name}#{seccion}", "guia": ruta.name})
    return filas, fallas, sin_tarea


def armar(filas: list[dict], versiones: str) -> str:
    limpio = re.sub(re.escape(INI) + r".*?" + re.escape(FIN) + r"\n\n", "", versiones, flags=re.S)
    piezas = {p: f for f in filas for p in f.get("piezas", [])}
    tipos = {t: f for f in filas for t in f.get("tipos", [])}
    lineas = []
    for linea in limpio.rstrip("\n").split("\n"):
        celdas = linea.split(" | ")
        if linea.startswith("| ") and len(celdas) == 6 and celdas[4] != "Guía":
            fila = piezas.get(celdas[0][2:]) or tipos.get(celdas[1])
            # Una guía declarada en la base prevalece; la que puso este programa se recalcula.
            if celdas[4] == SIN or celdas[4].startswith("["):
                celdas[4] = f"[{fila['guia']}]({fila['enlace']})" if fila else SIN
            linea = " | ".join(celdas)
        lineas.append(linea)
    tareas = [INI, "## Qué quieres hacer", "", "Abre solo la sección enlazada. No hace falta leer la guía completa.", "",
              "| Qué quiero hacer | Guía | Entrada a usar |", "|---|---|---|"]
    tareas += [f"| {f['tarea']} | [{f['guia']}]({f['enlace']}) | {f.get('envio', '—')} |" for f in filas]
    tareas += ["", "## Qué hacer con un código", "", "| Código | Sección |", "|---|---|"]
    tareas += [f"| `{c}` | [{f['guia']}]({f['enlace']}) |"
               for c, f in sorted((c, f) for f in filas for c in f.get("codigos", []))] if any(
                   f.get("codigos") for f in filas) else []
    tareas += [FIN, "", ""]
    cuerpo = "\n".join(lineas) + "\n"
    corte = cuerpo.index("\n## ") + 1
    return cuerpo[:corte] + "\n".join(tareas) + cuerpo[corte:]


def main() -> int:
    args = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    args.add_argument("--versiones", type=pathlib.Path, default=BASE / "INDEX.md", help="salida de docx_index.sql")
    args.add_argument("--out", type=pathlib.Path, default=BASE / "INDEX.md")
    opciones = args.parse_args()
    filas, fallas, sin_tarea = leer(BASE)
    if fallas:
        print("\n".join(fallas), file=sys.stderr)
        return 1
    opciones.out.write_text(armar(filas, opciones.versiones.read_text(encoding="utf-8")), encoding="utf-8")
    print(f"{len(filas)} tareas. Guías sin tarea declarada: {', '.join(sin_tarea) or 'ninguna'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
