"""Qué prepara y qué comprueba la skill en cada paso. No interpreta, no recomienda y no llama al paso siguiente."""
import re
import unicodedata

try:
    from .code_map import affected
except ImportError:
    from code_map import affected

# Responsabilidades, no perfiles. Quién cumple cada una llega resuelto en case.specialists.resolved_profile.
DATA, SECURITY = "DATA_ANALYSIS", "SECURITY_ANALYSIS"
BINDING = {"VIGENTE", "PUBLICADA"}
THEMES = ("MONEY", "TIME", "REPEAT", "ACCESS")
READINESS = ("READY", "NEED_MORE_EVIDENCE", "REQUIRES_DECISION", "BLOCKED")  # De mejor a peor.
METHODS = ("CLARIFY", "DEPENDENCY_MAP", "EXAMPLES", "TAILORED_CONSTRAINTS")
SPECIALIST_FOR = {"DATA": DATA, "MONEY": DATA, "ACCESS": SECURITY, "PERSONAL_DATA": SECURITY, "SECRET": SECURITY, "ADMIN": SECURITY,
                  "PUBLIC_ENTRY": SECURITY}
# Lista de comprobación de código e infraestructura. Solo entra lo que el efecto declarado activa.
CODE_CHECKS = {
    "SERVER_VALIDATION": {"DATA", "MONEY", "ACCESS", "PUBLIC_ENTRY", "ADMIN", "FILE_UPLOAD"}, "STRONG_AUTH": {"ACCESS"}, "ROW_ACCESS": {"DATA", "PERSONAL_DATA"},
    "SECRETS_OUT_OF_CLIENT": {"SECRET"}, "PARAMETERIZED_QUERIES": {"DATA"}, "SAFE_OUTPUT_AND_FORMS": {"SCREEN"}, "ADMIN_ROUTES": {"ADMIN"},
    "FILE_LIMITS": {"FILE_UPLOAD"}, "RATE_LIMIT": {"PUBLIC_ENTRY", "ACCESS"}, "ALLOWED_ORIGINS": {"PUBLIC_ENTRY"}, "SAFE_COOKIES_AND_HEADERS": {"ACCESS"},
    "ABUSE_MONITORING": {"ACCESS", "MONEY"}, "NO_PERSONAL_DATA_IN_ANALYTICS": {"PERSONAL_DATA", "ANALYTICS"}, "EXPIRING_LINKS": {"RECOVERY"},
    "DEPENDENCIES": {"DEPENDENCY"}}
HOW = re.compile(r"\b(?:create table|alter table|use(?:State|Effect)|react|endpoint|microservicio|stored procedure)\b", re.I)


def fold(text):
    plain = unicodedata.normalize("NFKD", str(text).casefold())
    return " ".join("".join(c for c in plain if not unicodedata.combining(c)).split())


def sentences(text):
    return [s.strip() for s in re.split(r"(?<=[.!?;])\s+|\n+", text) if re.search(r"\w", s)]


def values(answer, name):
    return answer.get(name, []) if answer else []


class Facts:
    """Vista de los pasos ya aceptados. Los datos derivados se calculan aquí una sola vez."""

    def __init__(self, case, answers):
        self.case, self.a = case, answers
        self.sources = {s["source_ref"]: s for s in case["sources"]}
        self.a2 = answers.get("A2", {})
        self.effects = {e["effect"] for e in values(self.a2, "effects")}
        self.methods = {m["method"]: m["use"] for m in values(self.a2, "methods")}
        self.doubts = {d["id"]: d for d in values(answers.get("A1"), "doubts")}
        self.evidence = {e["id"]: e for e in values(answers.get("A3"), "evidence")}
        self.gaps = {g["id"]: g for g in values(answers.get("A3"), "gaps")}
        self.impacts = {i["id"]: i for i in values(answers.get("A4"), "impacts")}
        self.unknowns = {u["id"]: u for u in values(answers.get("A4"), "unknowns")}
        self.clashes = {c["id"]: c for c in values(answers.get("A4"), "clashes")}
        self.decisions = {d["id"]: d for d in values(answers.get("A5"), "decisions")}
        self.requirements = {r["id"]: r for r in values(answers.get("A6"), "requirements")}
        self.specialists = {f"{s['responsibility']}:{f['id']}": {**f, "responsibility": s["responsibility"]} for s in case["specialists"] for f in s["findings"]}
        self.missing_specialists = [s["responsibility"] for s in values(self.a2, "specialists")
                                    if s["need"] == "REQUIRED" and s["responsibility"] not in {r["responsibility"] for r in case["specialists"]}]

    def binding(self, evidence_id):
        row = self.evidence.get(evidence_id)
        return bool(row) and row["role"] in ("RULE", "DECISION") and self.sources[row["source_ref"]]["state"] in BINDING

    def candidates(self):
        if not self.methods.get("DEPENDENCY_MAP"):
            return {}
        return affected(self.case["map"]["edges"], values(self.a.get("A3"), "touches"))

    def clash_candidates(self):
        """Misma situación con resultados distintos. Lo compara por el contenido que el Analista extrajo de cada regla."""
        rows = [e for e in self.evidence.values() if e["norm"]["subject"] and self.binding(e["id"])]
        found = []
        for i, one in enumerate(rows):
            for two in rows[i + 1:]:
                a, b = one["norm"], two["norm"]
                left, right = (dict(w.split("=", 1) for w in n["when"]) for n in (a, b))
                together = all(left[k] == right[k] for k in left.keys() & right.keys())
                if fold(a["subject"]) == fold(b["subject"]) and fold(a["value"]) != fold(b["value"]) and together:
                    found.append(sorted([one["id"], two["id"]]))
        return found

    def to_resolve(self):
        blocked = [ref for ref, f in self.specialists.items() if f["blocks"] != "NONE" and f["state"] == "OPEN"]
        return sorted([c for c, row in self.clashes.items() if row["real"]] + [d for d, row in self.doubts.items() if row["disposition"] == "ASK_OWNER"] + blocked)

    def criteria(self):
        return sorted([e for e in self.evidence if self.binding(e)] + [i for i, row in self.impacts.items() if row["materiality"] == "HIGH"] + ["REVERSIBLE"])

    def simple(self):
        """Camino corto: solo si el impacto calculado confirma que el cambio es pequeño."""
        return (depth(self)[0] == "L1" and "A4" in self.a and not self.unknowns and not self.to_resolve() and not self.gaps
                and all(i["kind"] == "DIRECT" and i["materiality"] == "LOW" for i in self.impacts.values()))

    def signals(self):
        checks = [f"check:{c['item']}" for c in values(self.a.get("A6"), "code_checks")]
        return sorted([f"effect:{e}" for e in self.effects] + list(self.impacts) + list(self.unknowns) + list(self.gaps) + list(self.specialists) + checks)

    def blocked_signals(self):
        """Lo que sigue abierto. Una decisión estable cierra lo que trata, si no era una evidencia ausente."""
        settled = {ref for d in self.decisions.values() if d["status"] == "STABLE" for ref in d["about"]}
        open_ = {u for u, row in self.unknowns.items() if row["blocks"] != "NONE"} | {g for g, row in self.gaps.items() if row["material"]}
        return open_ | {ref for ref, f in self.specialists.items() if f["blocks"] != "NONE" and f["state"] == "OPEN" and ref not in settled}

    def open_items(self):
        return sorted(self.blocked_signals() | {d for d, row in self.decisions.items() if row["status"] != "STABLE"})

    def readiness(self, requirement):
        """El estado más alto que admite un requisito con lo que ya se sabe."""
        decisions = [self.decisions[d] for d in requirement["decision_ids"]]
        if any(d["status"] == "BLOCKED" for d in decisions) or any(self.unknowns.get(b, {}).get("blocks") == "ALL" for b in self.unknowns):
            return "BLOCKED"
        if any(d["status"] == "REQUIRES_DECISION" for d in decisions):
            return "REQUIRES_DECISION"
        blocked = any(row["closure"] == "BLOCKED" and requirement["id"] in row["requirement_ids"] for row in values(self.a.get("A7"), "fronts"))
        if blocked or requirement["blockers"] or any(d["status"] == "UNRESOLVED" for d in decisions):
            return "NEED_MORE_EVIDENCE"
        return "READY"


def depth(facts):
    """Regla de A2 tal como está en analysis_change_classification_contract_v1.json. El Analista no puede bajarla."""
    s = {k: v["value"] for k, v in facts.a2.get("signals", {}).items()}
    if not s:
        return None, []
    pending = sum(d["changes_result"] for d in facts.doubts.values())
    required = sum(p["need"] == "REQUIRED" for p in facts.a2["specialists"])
    high = {"materiality_level": {"HIGH"}, "scope_bounded": {"FALSE"}, "authority_state": {"INSUFFICIENT"}, "currentness_decision": {"STALE_AFFECTED"},
            "material_contradiction": {"TRUE"}, "known_cross_scope_impact": {"TRUE"}}
    low = {"materiality_level": "LOW", "scope_bounded": "TRUE", "authority_state": "SUFFICIENT", "reversibility_state": "DEMONSTRATED",
           "currentness_decision": "CURRENT", "material_contradiction": "FALSE", "known_cross_scope_impact": "FALSE"}
    why = [k for k, bad in high.items() if s[k] in bad]
    if why:
        return "L3", why
    why = [k for k, good in low.items() if s[k] != good] + ["unresolved_material_signal_count"] * bool(pending) + ["required_specialist_count"] * bool(required)
    return ("L2", why) if why else ("L1", [])


def quote_ok(quote, text):
    return bool(fold(quote)) and fold(quote) in fold(text)


def check_a1(f, x, bad):
    request = f.case["request"]
    for i, row in enumerate(x["statements"]):
        if not quote_ok(row["quote"], request):
            bad("QUOTE_NOT_IN_REQUEST", f"statements[{i}]")
    read = " ".join(fold(r["quote"]) for r in x["statements"])
    for part in sentences(request):
        if fold(part) not in read:
            bad("REQUEST_PART_NOT_READ", part[:80])
    for row in x["desired_outcomes"]:
        if not quote_ok(row["quote"], request):
            bad("OUTCOME_NOT_IN_REQUEST", row["id"])
    for row in x["targets"]:
        if row["origin"] == "SAID" and not quote_ok(row["name"], request):
            bad("TARGET_NOT_SAID", row["name"])
    for row in x["doubts"]:
        results = {fold(r["result"]) for r in row["readings"]}
        if row["changes_result"] and len(results) < 2:
            bad("DOUBT_WITHOUT_TWO_RESULTS", row["id"])
        if row["changes_result"] == (row["disposition"] == "NOT_MATERIAL"):
            bad("QUESTION_DOES_NOT_CHANGE_RESULT" if not row["changes_result"] else "MATERIAL_DOUBT_DISMISSED", row["id"])


def check_a2(f, x, bad):
    f = Facts(f.case, {**f.a, "A2": x})
    needs = {p["responsibility"]: p["need"] for p in x["specialists"]}
    for effect in sorted(f.effects & SPECIALIST_FOR.keys()):
        if needs.get(SPECIALIST_FOR[effect]) != "REQUIRED":
            bad("SPECIALIST_OMITTED", f"{effect}: {SPECIALIST_FOR[effect]}")
    for name in (DATA, SECURITY):
        if needs.get(name) == "REQUIRED" and not any(SPECIALIST_FOR.get(e) == name for e in f.effects):
            bad("SPECIALIST_WITHOUT_EFFECT", name)
    if sorted(m["method"] for m in x["methods"]) != sorted(METHODS):
        bad("METHOD_CHOICE_INCOMPLETE", ", ".join(METHODS))
    if not f.methods.get("CLARIFY") and any(d["changes_result"] for d in f.doubts.values()):
        bad("CLARIFY_NEEDED", "Hay una duda que cambia el resultado")


def check_a3(f, x, bad):
    used = set()
    for row in x["evidence"]:
        source = f.sources.get(row["source_ref"])
        used.add(row["source_ref"])
        if source is None:
            bad("SOURCE_UNKNOWN", row["id"])
            continue
        if not quote_ok(row["quote"], source["text"]):
            bad("QUOTE_NOT_IN_SOURCE", row["id"])
        if row["role"] in ("RULE", "DECISION") and source["state"] not in BINDING:
            bad("NOT_BINDING", f"{row['id']}: {source['state']}")
        if row["role"] in ("RULE", "DECISION") and source["valid_until"] and source["valid_until"] <= f.case["as_of"]:
            bad("RULE_EXPIRED", row["id"])
        if any(w.count("=") != 1 for w in row["norm"]["when"]):
            bad("NORM_CONDITION_FORMAT", row["id"])
    for row in x["left_out"]:
        used.add(row["source_ref"])
        if row["source_ref"] not in f.sources:
            bad("SOURCE_UNKNOWN", row["source_ref"])
    for ref in sorted(f.sources.keys() - used):
        bad("SOURCE_NOT_REVIEWED", ref)
    covered = {ref for row in x["evidence"] + x["gaps"] for ref in row["about"]}
    for row in f.doubts.values():
        if row["disposition"] == "LOOK_UP" and row["id"] not in covered:
            bad("DOUBT_WITHOUT_ANSWER", row["id"])
    known = {n for e in f.case["map"]["edges"] for n in (e["from"], e["to"])}
    for name in x["touches"]:
        if f.methods.get("DEPENDENCY_MAP") and name not in known:
            bad("TOUCHED_OBJECT_NOT_IN_MAP", name)
    unread = {"CODE", "DATABASE"} - set(f.case["map"]["reviewed"])
    if (unread or f.case["map"]["unresolved"]) and x["state"]["implementation"] != "UNKNOWN" and not x["gaps"]:
        bad("PLACES_NOT_REVIEWED_WITHOUT_GAP", ", ".join(sorted(unread)) or "map.unresolved")
    if x["enough"] == "SUFFICIENT" and any(g["material"] for g in x["gaps"]):
        bad("SUFFICIENT_WITH_MATERIAL_GAP", "enough")


def check_a4(f, x, bad):
    f = Facts(f.case, {**f.a, "A4": x})
    candidates = f.candidates()
    named = {i["object"] for i in x["impacts"]} | {d["object"] for d in x["discarded"]}
    for name, path in candidates.items():
        if name not in named:
            bad("AFFECTED_OBJECT_OMITTED", " > ".join(path))
    edges = {(e["to"], e["from"]) for e in f.case["map"]["edges"]}
    for row in x["impacts"]:
        path = row["path"]
        if any(pair not in edges for pair in zip(path, path[1:])) or (path and path[-1] != row["object"]):
            bad("PATH_NOT_IN_MAP", row["id"])
        if (row["kind"] == "INDIRECT") != (len(path) > 2):
            bad("IMPACT_KIND_MISMATCH", row["id"])
        if not path and not row["evidence_ids"]:
            bad("IMPACT_WITHOUT_BASIS", row["id"])
        if set(row["evidence_ids"]) - f.evidence.keys():
            bad("EVIDENCE_UNKNOWN", row["id"])
        if set(row["effects"]) - f.effects:
            bad("EFFECT_NOT_CLASSIFIED", f"{row['id']}: volver a A2")
        if row["basis"] == "OBSERVED" and not any(f.evidence.get(e, {}).get("role") == "READING" for e in row["evidence_ids"]):
            bad("OBSERVED_WITHOUT_READING", row["id"])
    named = [sorted(c["evidence_ids"]) for c in x["clashes"]]
    for pair in f.clash_candidates():
        if pair not in named:
            bad("CLASH_NOT_REVIEWED", " / ".join(pair))
    for name in f.missing_specialists:
        if not any(name == u["owner"] and u["blocks"] != "NONE" for u in x["unknowns"]):
            bad("MISSING_SPECIALIST_HIDDEN", name)
    taken = {r["ref"] for r in x["specialist_findings"]}
    for ref in sorted(f.specialists.keys() ^ taken):
        bad("SPECIALIST_FINDING_LOST" if ref in f.specialists else "SPECIALIST_FINDING_UNKNOWN", ref)


def check_a5(f, x, bad):
    handled = [ref for d in x["decisions"] for ref in d["about"]]
    for ref in f.to_resolve():
        if ref not in handled:
            bad("QUESTION_NOT_HANDLED", ref)
    for row in x["decisions"]:
        rid, options = row["id"], {o["id"]: o for o in row["options"]}
        rules = [e for e in row["evidence_ids"] if f.binding(e)]
        clash = {e for c in row["about"] if c in f.clashes for e in f.clashes[c]["evidence_ids"]}
        if set(row["evidence_ids"]) - f.evidence.keys():
            bad("EVIDENCE_UNKNOWN", rid)
        expected = {"ALREADY_DECIDED": {"STABLE"}, "TECHNICAL": {"STABLE"}, "NEEDS_EVIDENCE": {"UNRESOLVED", "BLOCKED"}, "OWNER_CHOICE": {"REQUIRES_DECISION"}}
        if row["status"] not in expected[row["type"]]:
            bad("STATUS_DOES_NOT_MATCH_TYPE", rid)
        if row["type"] == "ALREADY_DECIDED" and not rules:
            bad("DECIDED_WITHOUT_AUTHORITY", rid)
        if row["type"] == "ALREADY_DECIDED" and clash and not any(f.evidence[e]["role"] == "DECISION" for e in rules):
            bad("CLASH_CLOSED_WITHOUT_DECISION", rid)
        if row["type"] == "TECHNICAL" and set(row["about"]) & set(f.to_resolve()):
            bad("OWNER_CHOICE_TREATED_AS_TECHNICAL", rid)
        if row["type"] != "OWNER_CHOICE":
            continue
        if row["selected"]:
            bad("ANALYST_CHOSE_FOR_OWNER", rid)
        if len(options) < 2:
            bad("OPTIONS_MISSING", rid)
            continue
        tables = {}
        for oid, option in options.items():
            tables[oid] = {r["criterion"]: r["outcome"] for r in option["results"]}
            for name in f.criteria():
                if name not in tables[oid]:
                    bad("CRITERION_NOT_COMPARED", f"{rid}/{oid}: {name}")
        if len({tuple(sorted(t.items())) for t in tables.values()}) < 2:
            bad("OPTIONS_NOT_DIFFERENT", rid)
        pick = tables.get(row["recommended"])
        if pick is None:
            bad("RECOMMENDATION_UNKNOWN", rid)
            continue
        if any(v == "FAILS" and f.binding(k) and k not in clash for k, v in pick.items()):
            bad("RECOMMENDED_BREAKS_RULE", rid)
        if any(v == "UNKNOWN" for v in pick.values()):
            bad("RECOMMENDED_NOT_PROVEN", rid)
        for oid, table in tables.items():
            better = all(table.get(k) == "MEETS" or table.get(k) == v for k, v in pick.items()) and table != pick
            if better:
                bad("BETTER_OPTION_IGNORED", f"{rid}/{oid}")


def check_a6(f, x, bad):
    rows, outcomes = x["requirements"], {o["id"] for o in f.a["A1"]["desired_outcomes"]}
    pools = {"decision_ids": f.decisions, "impact_ids": f.impacts, "evidence_ids": f.evidence, "outcome_ids": outcomes}
    for row in rows:
        rid = row["id"]
        for key, pool in pools.items():
            for ref in row[key]:
                if ref not in pool:
                    bad("REFERENCE_UNKNOWN", f"{rid}: {ref}")
        if not row["evidence_ids"] and not row["decision_ids"] and not row["blockers"]:
            bad("REQUIREMENT_WITHOUT_AUTHORITY", rid)
        stable = any(f.decisions[d]["status"] == "STABLE" for d in row["decision_ids"] if d in f.decisions)
        if f.a["A3"]["state"]["authority"] == "NEW" and not stable and not any(f.binding(e) for e in row["evidence_ids"]) and not row["blockers"]:
            bad("PROPOSAL_WITHOUT_APPROVAL", rid)
        if "UNKNOWN" in (row["side_effect"], row["states"], row["errors"], row["permission"]) and not row["blockers"]:
            bad("UNKNOWN_WITHOUT_BLOCKER", rid)
        if any(f.decisions[d]["status"] != "STABLE" for d in row["decision_ids"] if d in f.decisions) and not row["blockers"]:
            bad("OPEN_DECISION_HIDDEN", rid)
        if HOW.search(row["outcome"]):
            bad("HOW_INSTEAD_OF_WHAT", rid)
        if f.methods.get("EXAMPLES"):
            cases = {e["kind"]: e for e in row["examples"]}
            for kind in ("NORMAL", "LIMIT", "REJECT"):
                if kind not in cases:
                    bad("EXAMPLE_MISSING", f"{rid}: {kind}")
            if len({(fold(c["given"]), fold(c["when"])) for c in cases.values()}) < len(row["examples"]):
                bad("EXAMPLES_REPEATED", rid)
            if {"NORMAL", "REJECT"} <= cases.keys() and fold(cases["NORMAL"]["then"]) == fold(cases["REJECT"]["then"]):
                bad("EXAMPLES_DO_NOT_DISCRIMINATE", rid)
        for c in row["constraints"]:
            if c["theme"] not in f.effects:
                bad("CONSTRAINT_WITHOUT_EFFECT", f"{rid}: {c['theme']}")
    if f.methods.get("TAILORED_CONSTRAINTS"):
        have = {c["theme"] for row in rows for c in row["constraints"]}
        for theme in THEMES:
            if theme in f.effects and theme not in have:
                bad("CONSTRAINT_MISSING", theme)
    covered = {ref for row in rows for ref in row["impact_ids"]} | {p["impact_id"] for p in x["preserve"]}
    for iid, row in f.impacts.items():
        if row["materiality"] != "LOW" and iid not in covered:
            bad("IMPACT_WITHOUT_REQUIREMENT", iid)
    cited = {ref for row in rows for ref in row["evidence_ids"]}
    for eid in f.evidence:
        if f.binding(eid) and eid not in cited:
            bad("RULE_WITHOUT_REQUIREMENT", eid)
    wanted = {name for name, effects in CODE_CHECKS.items() if effects & f.effects}
    given = {c["item"] for c in x["code_checks"]}
    for item in sorted(wanted ^ given):
        bad("CODE_CHECK_OMITTED" if item in wanted else "CODE_CHECK_NOT_RELATED", item)
    for c in x["code_checks"]:
        if c["applies"] != bool(c["requirement_ids"]) or set(c["requirement_ids"]) - {r["id"] for r in rows}:
            bad("CODE_CHECK_NOT_LINKED", c["item"])


def check_a7(f, x, bad):
    seen = [s for row in x["fronts"] for s in row["signals"]]
    for signal in sorted(set(f.signals()) - set(seen)):
        bad("TOPIC_OMITTED", signal)
    for signal in sorted({s for s in seen if seen.count(s) > 1 or s not in f.signals()}):
        bad("TOPIC_REPEATED" if seen.count(signal) > 1 else "TOPIC_UNKNOWN", signal)
    for row in x["fronts"]:
        open_ = set(row["signals"]) & f.blocked_signals()
        if open_ and row["closure"] != "BLOCKED":
            bad("BLOCK_HIDDEN", f"{row['id']}: {', '.join(sorted(open_))}")
        if row["closure"] == "BLOCKED" and not row["blockers"]:
            bad("BLOCK_WITHOUT_REASON", row["id"])
        if row["status"] == "NOT_APPLICABLE" and not row["evidence_ids"]:
            bad("NOT_APPLICABLE_WITHOUT_EVIDENCE", row["id"])
        if row["status"] == "REQUIRED" and row["closure"] == "CLOSED" and not row["requirement_ids"]:
            bad("CLOSED_WITHOUT_REQUIREMENT", row["id"])
        if set(row["requirement_ids"]) - f.requirements.keys() or set(row["evidence_ids"]) - f.evidence.keys():
            bad("REFERENCE_UNKNOWN", row["id"])
    if {r["front_id"] for r in x["if_it_failed"]} - {r["id"] for r in x["fronts"]}:
        bad("REFERENCE_UNKNOWN", "if_it_failed")


def check_a8(f, x, bad):
    rows = {q["ref"]: q for q in x["questions"]}
    for ref in sorted(set(f.open_items()) ^ rows.keys()):
        bad("OPEN_QUESTION_OMITTED" if ref in f.open_items() else "OPEN_QUESTION_UNKNOWN", ref)
    changing = [q for q in rows.values() if q["changes_decision"]]
    for q in rows.values():
        if q["changes_decision"] != (len({fold(a) for a in q["answers_lead_to"]}) > 1):
            bad("ANSWERS_DO_NOT_MATCH", q["ref"])
        if q["changes_decision"] and q["source_available"] != "NONE" and q["return_to"] == "NONE":
            bad("RETURN_STEP_MISSING", q["ref"])
    if any(q["source_available"] != "NONE" for q in changing):
        expected = {"CONTINUE"}
    elif changing:
        owner = {d for d, row in f.decisions.items() if row["status"] == "REQUIRES_DECISION"}
        expected = {"REQUIRES_DECISION"} if any(q["ref"] in owner for q in changing) else {"BLOCKED"}
    else:
        expected = {"STOP"}
    if x["decision"] not in expected:
        bad("STOP_RULE_MISMATCH", f"Corresponde {'/'.join(expected)}")


def check_a9(f, x, bad):
    listed = [r for s in x["scopes"] for r in s["requirement_ids"]]
    for ref in sorted(f.requirements.keys() ^ set(listed)):
        bad("REQUIREMENT_LOST" if ref in f.requirements else "REFERENCE_UNKNOWN", ref)
    if len(listed) != len(set(listed)):
        bad("REQUIREMENT_IN_TWO_SCOPES", "scopes")
    rows, order = {s["id"]: s for s in x["scopes"]}, READINESS
    worst = {sid: max([order.index(f.readiness(f.requirements[r])) for r in s["requirement_ids"] if r in f.requirements] or [0]) for sid, s in rows.items()}
    for _ in rows:
        worst = {sid: max([worst[sid]] + [worst.get(d, 3) for d in s["depends_on"]]) for sid, s in rows.items()}
    for sid, s in rows.items():
        if s["readiness"] != order[worst[sid]]:
            bad("READINESS_MISMATCH", f"{sid}: corresponde {order[worst[sid]]}")
    asked, owed = {q["decision_id"] for q in x["owner_questions"]}, {d for d, row in f.decisions.items() if row["status"] == "REQUIRES_DECISION"}
    for ref in sorted(asked ^ owed):
        bad("OWNER_QUESTION_MISMATCH", ref)


CHECKS = {"A1": check_a1, "A2": check_a2, "A3": check_a3, "A4": check_a4, "A5": check_a5, "A6": check_a6, "A7": check_a7, "A8": check_a8, "A9": check_a9}


def method_signals(f):
    return {"CLARIFY": bool(f.doubts), "DEPENDENCY_MAP": bool(f.case["map"]["edges"]), "EXAMPLES": True, "TAILORED_CONSTRAINTS": bool(set(THEMES) & f.effects)}


def prepare(f, step):
    """La hoja de trabajo del paso: hechos ordenados y lo que debe responderse. Nunca trae una conclusión."""
    case = f.case
    if step == "A1":
        return {"request_parts": sentences(case["request"]), "missing": [k for k, v in {"CODE_MAP": case["map"]["edges"], "SOURCES": case["sources"]}.items() if not v]}
    if step == "A2":
        return {"material_doubts": [d for d, row in f.doubts.items() if row["changes_result"]], "method_signals": method_signals(f)}
    if step == "A3":
        return {"must_answer": [d for d, row in f.doubts.items() if row["disposition"] == "LOOK_UP"], "not_reviewed": sorted({"CODE", "DATABASE"} - set(case["map"]["reviewed"])),
                "map_unresolved": case["map"]["unresolved"],
                "sources": [{"source_ref": s["source_ref"], "state": s["state"], "binding": s["state"] in BINDING and not (s["valid_until"] and s["valid_until"] <= case["as_of"]),
                             "enforceable_from": s["enforceable_from"]} for s in case["sources"]]}
    if step == "A4":
        return {"affected": [{"object": n, "kind": "INDIRECT" if len(p) > 2 else "DIRECT", "path": p} for n, p in f.candidates().items()],
                "clash_candidates": f.clash_candidates(), "specialist_findings": sorted(f.specialists), "missing_specialists": f.missing_specialists}
    if step == "A5":
        return {"to_resolve": f.to_resolve(), "criteria": f.criteria()}
    if step == "A6":
        return {"impacts_to_cover": [i for i, row in f.impacts.items() if row["materiality"] != "LOW"], "rules_to_cover": [e for e in f.evidence if f.binding(e)],
                "constraint_themes": [t for t in THEMES if t in f.effects], "code_checks": sorted(n for n, e in CODE_CHECKS.items() if e & f.effects)}
    if step == "A7":
        return {"topics": f.signals(), "blocked": sorted(f.blocked_signals())}
    if step == "A8":
        return {"open_items": f.open_items()}
    return {"readiness": {r: f.readiness(row) for r, row in f.requirements.items()}, "owner_decisions": [d for d, row in f.decisions.items() if row["status"] == "REQUIRES_DECISION"]}
