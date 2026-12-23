"""PG17 only: an invented profile is registered, selected and receives a derived request without editing any function."""
import json
import re
import runpy

DATABASE = "lf_selector_scope_sandbox"  # Name required by the published selector fixture.
NEW = "PERFIL-INVENTADO-DE-PRUEBA-LF"
REPAIRER = "PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF"
SELECTOR = "public.lf_profile_selector_semantic_prepare_v2(text,text,jsonb,jsonb)"
AFTER = "public.lf_router_profile_after_selection_v1(jsonb,jsonb)"

# Real tables reduced to the columns the real functions read. The formalization
# gate of a new profile is not under test: the catalog reads the registered result.
TABLES = """ALTER TABLE public.lf_profile_selector_policy_v1 ADD COLUMN channels text[];
CREATE TABLE public.lf_router_architecture_config_v1(config_key text PRIMARY KEY,value jsonb);
INSERT INTO public.lf_router_architecture_config_v1 VALUES('FALLBACK_PROFILE','{"profile_code":"%s"}');
CREATE TABLE public.lf_activos(codigo_activo text PRIMARY KEY,nombre_canonico text,tipo_activo text DEFAULT 'PERFIL',subtipo_activo text,
 estado_documental text,estado_operativo text DEFAULT 'READ_ONLY',runtime_estado text,version text,metadata jsonb,ruta_esperada text,archived_at timestamptz);
CREATE TABLE public.lf_profile_selection_registry_v1(profile_code text PRIMARY KEY,descriptor jsonb,descriptor_status text,
 source_kind text,source_ref text,source_revision text);
TRUNCATE public.lf_profile_selector_policy_v1;
CREATE FUNCTION public.fixture_register(code text,channels text[],entry text) RETURNS void LANGUAGE sql AS $$
 INSERT INTO public.lf_activos(codigo_activo,nombre_canonico,metadata,ruta_esperada) VALUES(code,code,
  jsonb_build_object('canonical_profile_key',lower(replace(code,'-','_')),'profile_slug',lower(replace(code,'-','_')),
   'repo_path','profiles/'||lower(replace(code,'-','_'))),'profiles/'||lower(replace(code,'-','_')));
 INSERT INTO public.lf_profile_selection_registry_v1 VALUES(code,jsonb_build_object('description','Descriptor de '||code,
  'selection_evidence',jsonb_build_array(jsonb_build_object('kind','ROLE','source_section','Rol'))),'CURRENT','GITHUB_SKILL','fixture','1');
 INSERT INTO public.lf_profile_selector_policy_v1(profile_code,entry_policy,channels) VALUES(code,entry,channels); $$;
SELECT public.fixture_register('%s','{PRODUCTO,PROGRAMACION,OPERACIONES}','DERIVATION_ONLY');
SELECT public.fixture_register('PERFIL-UI-ARCHITECT','{PRODUCTO,PROGRAMACION}','DIRECT');
SELECT public.fixture_register('PERFIL-DATA-ARCHITECT-LF','{PRODUCTO,PROGRAMACION,OPERACIONES}','DIRECT');
SELECT public.fixture_register('PERFIL-SECURITY-ARCHITECT-LF','{PRODUCTO,PROGRAMACION,OPERACIONES}','DIRECT');
SELECT public.fixture_register('PERFIL-PROCESS-ARCHITECT-LF','{OPERACIONES}','DIRECT');
CREATE TABLE private.lf_profile_capability_registry_v1(profile_code text,capability_code text,status text CHECK(status IN('CURRENT','DEPRECATED')),
 source_ref text,updated_at timestamptz DEFAULT now(),PRIMARY KEY(profile_code,capability_code));
SELECT public.fixture_register('PERFIL-QUALITY-PACK','{PRODUCTO,PROGRAMACION,OPERACIONES}','DERIVATION_ONLY');
CREATE FUNCTION public.lf_router_stage1_validate_v2(jsonb) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{"valid":true}'::jsonb $$;
CREATE FUNCTION public.lf_router_resolve_v1(t text,code text,a text,b text,c text) RETURNS jsonb LANGUAGE sql AS $$
 SELECT jsonb_build_object('blocking_code','BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED','semantic_handoff_v2',jsonb_build_object(
  'schema_version','LF_ROUTER_SEMANTIC_REQUEST_V1','candidate_subjects',jsonb_build_array(jsonb_build_object('asset_code',code)))) $$;
CREATE FUNCTION public.lf_profile_result_router_return_classify_v1(jsonb,text,text,text) RETURNS jsonb LANGUAGE sql AS $$ SELECT '{}'::jsonb $$;
""" % (REPAIRER, REPAIRER)

# Later published edits of the admission function: channel call, derivation transport and enabled businesses.
AFTER_PATCHES = (
    ("""public.lf_profile_selector_semantic_prepare_v1(
    p_stage1->>'texto_original'
  )""", """public.lf_profile_selector_semantic_prepare_v2(p_stage1->>'texto_original', v_channel, CASE
          WHEN nullif(btrim(coalesce(p_stage1#>>'{alcance,source_execution_id}','')),'') IS NOT NULL
          THEN jsonb_build_object('source_execution_id',p_stage1#>>'{alcance,source_execution_id}')
          ELSE NULL::jsonb
        END, p_stage1)"""),
    ("OR p_stage1->>'negocio_codigo'<>'LF'", """OR NOT (p_stage1->>'negocio_codigo'='LF'
             OR (p_stage1->>'negocio_codigo'='SALY' AND v_channel IN ('PRODUCTO','OPERACIONES')))"""),
)
LITERAL = "Analiza el cambio de programación de prueba"


def replacements(text, signature):
    """Exact old/new pairs a published migration applies to one function."""
    start = text.index("d:=pg_get_functiondef('" + signature + "'")
    end = text.index("EXECUTE d;", start)
    return re.findall(r"d:=replace\(d,(\$old_\w+\$)(.*?)\1,(\$new_\w+\$)(.*?)\3\);", text[start:end], re.S)


def qualify(root, query, migration):
    here = root / "sandbox/lf_contract_gate_test"
    common = runpy.run_path(str(here / "transversal_assets/validation_report/validation_report.py"))
    report = common["ValidationReport"](name="profile-selector-admission-pg17")
    source = lambda suffix: next(iter(migration.parent.glob("*" + suffix)))
    original = here / "programming_agent_four_stage/selector_experimental/original/functions"
    digest = lambda sig: query(f"SELECT md5(pg_get_functiondef('{sig}'::regprocedure));").splitlines()[-1]

    # Published chain of the selector: fixture preimage, scoped currentness, global admission.
    scoped = source("_lf_profile_selector_scoped_currentness_v1.sql")
    setup = (root / "supabase/tests/lf_profile_selector_scoped_currentness_pg17.sql").read_text().split("DO $tests$")[0]
    query("CREATE SCHEMA private;\n" + setup.replace(r"\i :migration", scoped.read_text()), migration_code=scoped.stem)
    query(TABLES)
    for name in ("lf_profile_execution_source_eligibility_v1", "lf_profile_selector_catalog_v1",
                 "lf_profile_selector_semantic_finalize_v1", "lf_profile_selector_semantic_validate_v1"):
        query((original / (name + ".sql")).read_text() + ";")
    published = source("_lf_router_one_path_stage6_stage7_v1.sql").read_text()
    start = published.rindex("CREATE OR REPLACE FUNCTION public.lf_router_profile_after_selection_v1(")
    quote = re.search(r"\bAS (\$\w*\$)", published[start:], re.I)
    end = published.index(quote[1], start + quote.end()) + len(quote[1])
    body = published[start:end]
    metadata = source("_lf_router_handoff_remove_profile_starter_metadata_v1.sql").read_text()
    for old, new in [re.findall(r"\$old\$(.*?)\$old\$,\s*\$new\$(.*?)\$new\$", metadata, re.S)[-1], *AFTER_PATCHES]:
        if body.count(old) != 1:
            raise RuntimeError("SELECTOR_FIXTURE_ANCHOR:" + old[:60])
        body = body.replace(old, new)
    query("SET check_function_bodies=off; " + body + ";")
    global_patch = source("_lf_profile_selector_global_cognitive_admission_v1.sql").read_text()
    for signature in (SELECTOR, "public.lf_profile_selector_semantic_finalize_v1(jsonb,jsonb)",
                      "public.lf_profile_selector_semantic_validate_v1(jsonb,jsonb)", AFTER):
        text = json.loads(query(f"SELECT to_jsonb(pg_get_functiondef('{signature}'::regprocedure));").splitlines()[-1])
        for _, old, _, new in replacements(global_patch, signature):
            if text.count(old) != 1:
                raise RuntimeError("SELECTOR_FIXTURE_ANCHOR:" + signature)
            text = text.replace(old, new)
        query("SET check_function_bodies=off; " + text + ";")
    live = {SELECTOR: "a4e6092ec85075f9fb6efcb3e832412c",
            "public.lf_profile_selector_catalog_v1()": "4745b6b2ceacb82f41c33bf8f6188978",
            "public.lf_profile_selector_semantic_finalize_v1(jsonb,jsonb)": "ffae05f926c5fc4deb42aa05a15b7ce1",
            AFTER: "12e39a1aea048de9ea308c024473a8ec",
            "public.lf_profile_selector_semantic_validate_v1(jsonb,jsonb)": "1df9300aa40fd45320b4e4adbd551893"}
    report.check("live_bodies", all(digest(s) == h for s, h in live.items()), "SELECTOR_ADMISSION_CASE",
                 {"action": "Rebuild the published bodies before judging the candidate."})

    def stage(channel="PROGRAMACION", business="LF", source_id=None):
        scope = {"source_execution_id": source_id} if source_id else {}
        return {"schema_version": "LF_ROUTER_STAGE1_V2", "negocio_codigo": business, "canal_candidato": channel,
                "texto_original": LITERAL, "alcance": scope, "negocios_afectados": []}

    def route(code, **kw):
        """Real request, real sealing, real validation and real admission for one semantic winner."""
        s = stage(**kw)
        derivation = json.dumps({"source_execution_id": kw["source_id"]}) if kw.get("source_id") else None
        request = json.loads(query("SELECT public.lf_profile_selector_semantic_prepare_v2(:'t',:'c',nullif(:'d','')::jsonb,:'s'::jsonb);",
                                   t=LITERAL, c=s["canal_candidato"], d=derivation or "", s=json.dumps(s)).splitlines()[-1])
        codes = [p["profile_code"] for p in request["candidate_profiles"]]
        evidence = [{"profile_code": c, "kind": "ROLE", "source_section": "Rol"} for c in codes]
        draft = {"decision": "SELECTED", "selected_profile_code": code, "ambiguous_profile_codes": [], "reason": "Prueba",
                 "evidence_refs": evidence, "material_ambiguities": [], "recommended_channel": s["canal_candidato"], "channel_reason": "Prueba",
                 "candidate_evaluations": [{"profile_code": c, "fit": "MATCH" if c == code else "NO_MATCH", "reason": "Prueba"} for c in codes]}
        sealed = json.loads(query("SELECT public.lf_profile_selector_semantic_finalize_v1(:'r'::jsonb,:'d'::jsonb);",
                                  r=json.dumps(request), d=json.dumps(draft)).splitlines()[-1])
        result = sealed.get("result") or sealed.get("selection_result") or sealed
        out = json.loads(query(f"SELECT {AFTER.split('(')[0]}(:'s'::jsonb,:'r'::jsonb);", s=json.dumps(s), r=json.dumps(result)).splitlines()[-1])
        return request, out

    bodies = """SELECT md5(string_agg(pg_get_functiondef(p.oid),'' ORDER BY p.oid)) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
     WHERE n.nspname='public' AND p.prokind='f';"""
    others = """SELECT md5((SELECT string_agg(a::text,'' ORDER BY codigo_activo) FROM public.lf_activos a WHERE codigo_activo<>'%s')
     ||(SELECT string_agg(p::text,'' ORDER BY profile_code) FROM public.lf_profile_selector_policy_v1 p WHERE profile_code<>'%s')
     ||(SELECT string_agg(a::text,'') FROM public.lf_profile_write_authority_v1 a));""" % (NEW, NEW)
    register = f"SELECT public.fixture_register('{NEW}','{{PROGRAMACION}}','DIRECT');"

    # Before: the same registration is selected and then rejected by the fixed name.
    query(register)
    blocked = route(NEW)[1]
    query(f"DELETE FROM public.lf_activos WHERE codigo_activo='{NEW}'; DELETE FROM public.lf_profile_selection_registry_v1 WHERE profile_code='{NEW}'; "
          f"DELETE FROM public.lf_profile_selector_policy_v1 WHERE profile_code='{NEW}';")
    query(migration.read_text())
    functions, rows = query(bodies), query(others)
    query(register)
    request, admitted = route(NEW)
    repairer = route(REPAIRER)[1]
    quality = route("PERFIL-QUALITY-PACK")[1]
    other_channel = route(NEW, channel="PRODUCTO")[1]
    query("""INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,request_sha256,target_code,manifest)
     VALUES('EXEC-ORIGEN','EJECUCION_PERFIL_LF','COMPLETED',encode(extensions.digest(convert_to(:'t','UTF8'),'sha256'),'hex'),'PERFIL-UI-ARCHITECT','{}');""", t=LITERAL)
    derived_request, derived = route(NEW, source_id="EXEC-ORIGEN")
    legacy = json.loads(query("SELECT public.lf_profile_selector_semantic_prepare_v2('x','PROGRAMACION',NULL,'{\"negocio_codigo\":\"SALY\"}');").splitlines()[-1])
    query("UPDATE public.lf_profile_selection_registry_v1 SET descriptor_status='STALE_SOURCE_CHANGED' WHERE profile_code='%s';" % NEW)
    stale = query("DO $$ BEGIN PERFORM public.lf_profile_selector_semantic_prepare_v2('x','PROGRAMACION',NULL,NULL); RAISE NOTICE 'NO'; "
                  "EXCEPTION WHEN raise_exception THEN CREATE TEMP TABLE hit AS SELECT SQLERRM e; END $$; SELECT e FROM hit;")
    query("UPDATE public.lf_profile_selection_registry_v1 SET descriptor_status='CURRENT' WHERE profile_code='%s';" % NEW)
    query("UPDATE public.lf_profile_write_authority_v1 SET status='RETIRED' WHERE profile_code='%s';" % REPAIRER)
    retired = route(REPAIRER)[1]
    query("UPDATE public.lf_profile_write_authority_v1 SET status='ACTIVE' WHERE profile_code='%s';" % REPAIRER)
    # A successor of the default profile is a data change, not a code change.
    query("UPDATE public.lf_router_architecture_config_v1 SET value='{\"profile_code\":\"PERFIL-QUALITY-PACK\"}'; "
          "INSERT INTO public.lf_profile_write_authority_v1 VALUES('PERFIL-QUALITY-PACK','EJECUCION_PERFIL_LF','ACTIVE');")
    successor, former = route("PERFIL-QUALITY-PACK")[1], route(REPAIRER)[1]
    query("UPDATE public.lf_router_architecture_config_v1 SET value='{\"profile_code\":\"%s\"}'; "
          "DELETE FROM public.lf_profile_write_authority_v1 WHERE profile_code='PERFIL-QUALITY-PACK';" % REPAIRER)

    # A delivery names a responsibility; replacing who answers for it is data too. The query is the documented one.
    guide = (root / "docs/harness/consumo/selector_perfiles.md").read_text()
    owner = lambda: query(re.search(r"```sql\n(.*?)```", guide, re.S)[1].replace(":responsabilidad", "'DATA_ANALYSIS'"))
    owned = [owner()]
    query(f"UPDATE private.lf_profile_capability_registry_v1 SET status='DEPRECATED' WHERE capability_code='DATA_ANALYSIS'; "
          f"INSERT INTO private.lf_profile_capability_registry_v1 VALUES('{NEW}','DATA_ANALYSIS','CURRENT','fixture');")
    owned.append(owner())
    query(f"UPDATE public.lf_profile_selection_registry_v1 SET descriptor_status='STALE_SOURCE_CHANGED' WHERE profile_code='{NEW}';")
    owned.append(owner())

    reject = "BLOCK_PROFILE_SELECTION_ADMISSION_RECONCILIATION_REQUIRED"
    codes = lambda r: {p["profile_code"] for p in r["candidate_profiles"]}
    for name, ok, seen, action in (
        ("before_blocked", blocked.get("blocking_code") == reject, blocked, "The case must fail with the published body."),
        ("new_profile_admitted", admitted.get("status") == "READY_FOR_GATE2" and admitted.get("perfil_candidato") == NEW, admitted,
         "Admit a DIRECT profile of the channel from its own data."),
        ("new_profile_receives", derived.get("status") == "READY_FOR_GATE2" and NEW in codes(derived_request)
         and derived_request["derivation"] == {"source_execution_id": "EXEC-ORIGEN"}, derived, "Offer it when another profile returns to the Router."),
        ("no_edits", functions == query(bodies) and rows == query(others), {}, "Do not edit functions, profiles or authorities."),
        ("repairer_kept", repairer.get("status") == "READY_FOR_GATE2", repairer, "Keep the configured default profile in the channel."),
        ("derivation_only_kept", quality.get("blocking_code") == reject, quality, "A DERIVATION_ONLY profile still needs a real source."),
        ("channel_kept", other_channel.get("blocking_code") == reject, other_channel, "Admit only in the declared channels."),
        ("same_rule_without_lf_scope", codes(legacy) == {NEW, REPAIRER, "PERFIL-UI-ARCHITECT", "PERFIL-DATA-ARCHITECT-LF", "PERFIL-SECURITY-ARCHITECT-LF"}, legacy, "Use one rule for every business."),
        ("stale_blocks", "LF_PROFILE_SELECTOR_CATALOG_NOT_READY" in stale and NEW in stale, stale, "Never hide a stale relevant profile."),
        ("authority_kept", retired.get("blocking_code") == reject, retired, "The default profile needs its active authority."),
        ("default_is_data", successor.get("status") == "READY_FOR_GATE2" and former.get("blocking_code") == reject, [successor, former],
         "Replace the default profile by changing its configuration."),
        ("responsibility_is_data", owned == ["PERFIL-DATA-ARCHITECT-LF", NEW, ""], owned, "Resolve the current owner; never a stale one."),
        ("no_effect", admitted.get("downstream_execution_allowed") is False and request["effect_authority"] is False, admitted, "Selection grants no effect."),
    ):
        report.check(name, ok, "SELECTOR_ADMISSION_CASE", {"action": action, "observed": json.dumps(seen)[:1500] if not ok else ""})
    report.raise_if_failed()
    print("PROFILE_SELECTOR_ADMISSION_PG17_PASS 14/14 fixture_only=true", flush=True)
