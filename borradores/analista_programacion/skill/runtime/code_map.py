"""Mapa de dependencias: qué archivo usa a cuál. Lee texto entregado; no abre el repositorio ni ejecuta código."""
import ast
import posixpath
import re

JS_IMPORT = re.compile(r"""(?:import\s+(?:[^'"]*?\s+from\s+)?|require\(\s*|import\(\s*|export\s+[^'"]*?\s+from\s+)['"]([^'"]+)['"]""")
SQL_USE = re.compile(r"\b(from|join|update|insert\s+into|delete\s+from|perform|call|references)\s+((?:[a-z_]\w*\.)[a-z_]\w*)", re.I)
SQL_MAKE = re.compile(r"\bcreate\s+(?:or\s+replace\s+)?(?:materialized\s+)?(table|view|function|procedure)\s+(?:if\s+not\s+exists\s+)?((?:[a-z_]\w*\.)[a-z_]\w*)", re.I)
RPC = re.compile(r"""\.(rpc|from)\(\s*['"]([\w.]+)['"]""")
FILE_NAME = re.compile(r"[\w./-]+\.(?:py|ts|tsx|js|mjs|jsx|sql|sh)\b")
EXTENSIONS = ("", ".ts", ".tsx", ".js", ".mjs", ".jsx", "/index.ts", "/index.tsx", "/index.js")


def python_imports(path, text):
    try:
        tree = ast.parse(text)
    except SyntaxError:
        return None
    found = []
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            found += [(alias.name, []) for alias in node.names]
        elif isinstance(node, ast.ImportFrom):
            base = node.module or ""
            if node.level:
                folder = path.split("/")[:-node.level]
                base = ".".join(folder + ([base] if base else []))
            found.append((base, [alias.name for alias in node.names]))
    return found


def build(files, revision):
    """files: {ruta: texto}. Devuelve relaciones con su fuente y lo que no se pudo resolver."""
    edges, unresolved, makers = [], [], {}
    for path, text in files.items():
        for _, name in SQL_MAKE.findall(text):
            makers.setdefault(name.lower(), []).append(path)

    def add(user, used, kind):
        edge = {"from": user, "to": used, "type": kind, "source_ref": f"code:{user}@{revision}"}
        if user != used and edge not in edges:
            edges.append(edge)

    by_name = {}
    for path in files:
        by_name.setdefault(posixpath.basename(path), []).append(path)

    for path, text in sorted(files.items()):
        # Un archivo también puede llamar a otro por su nombre, sin importarlo. Un nombre repetido queda sin resolver.
        for name in sorted(set(FILE_NAME.findall(text))):
            named = [name] if name in files else by_name.get(posixpath.basename(name), [])
            if len(named) == 1:
                add(path, named[0], "NAMES_FILE")
            elif named and "/" in name:
                unresolved.append({"object": path, "why": f"Nombre de archivo repetido: {name}"})
        if path.endswith(".py"):
            imports = python_imports(path, text)
            if imports is None:
                unresolved.append({"object": path, "why": "No se pudo leer como Python"})
                continue
            for module, names in imports:
                base = module.replace(".", "/")
                options = [f"{base}/{n}.py" for n in names] + [f"{base}.py", f"{base}/__init__.py"]
                hits = [o for o in options if o in files]
                sibling = posixpath.join(posixpath.dirname(path), f"{base}.py")
                for hit in hits or ([sibling] if sibling in files else []):
                    add(path, hit, "IMPORTS")
        elif path.endswith((".ts", ".tsx", ".js", ".mjs", ".jsx")):
            for target in JS_IMPORT.findall(text):
                if not target.startswith("."):
                    if target.startswith(("@/", "~/")):
                        unresolved.append({"object": path, "why": f"Alias sin resolver: {target}"})
                    continue
                base = posixpath.normpath(posixpath.join(posixpath.dirname(path), target))
                hit = next((base + e for e in EXTENSIONS if base + e in files), None)
                if hit:
                    add(path, hit, "IMPORTS")
                else:
                    unresolved.append({"object": path, "why": f"No se encontró {target}"})
            for _, name in RPC.findall(text):
                add(path, name.lower(), "USES")
            if re.search(r"\.(?:rpc|from)\(\s*[A-Za-z_$`]", text) or re.search(r"import\(\s*[^'\"\s]", text):
                unresolved.append({"object": path, "why": "Nombre armado en tiempo de ejecución"})
        if path.endswith(".sql"):
            for block in re.split(r"(?=\bcreate\s+(?:or\s+replace\s+)?(?:materialized\s+)?(?:view|function|procedure)\b)", text, flags=re.I):
                made = SQL_MAKE.search(block)
                user = made[2].lower() if made and made[1].lower() != "table" else path
                if user != path:
                    add(user, path, "DEFINED_IN")
                for _, name in SQL_USE.findall(block):
                    add(user, name.lower(), "USES")
                if re.search(r"\bexecute\s+(?:format\s*\(|')", block, re.I):
                    unresolved.append({"object": user, "why": "SQL armado en tiempo de ejecución"})
    return {"revision": revision, "edges": edges, "reviewed": ["CODE"], "unresolved": unresolved}


def affected(edges, touched):
    """Camino más corto desde cada objeto tocado hasta quien lo usa, directa o indirectamente."""
    users = {}
    for edge in edges:
        if edge["type"] != "DEFINED_IN":
            users.setdefault(edge["to"], []).append(edge["from"])
    paths, queue = {t: [t] for t in touched}, list(touched)
    while queue:
        current = queue.pop(0)
        for user in sorted(users.get(current, [])):
            if user not in paths:
                paths[user] = paths[current] + [user]
                queue.append(user)
    return {name: path for name, path in paths.items() if name not in touched}
