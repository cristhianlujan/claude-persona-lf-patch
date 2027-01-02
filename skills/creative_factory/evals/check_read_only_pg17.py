"""Run Factory's published read-only SQL against synthetic, rollback-only PG17 data."""
import argparse
import hashlib
import json
from pathlib import Path
import runpy
import subprocess

ROOT = Path(__file__).resolve().parents[3]
COMMON = ROOT / "sandbox/lf_contract_gate_test/transversal_assets/validation_report/validation_report.py"
ValidationReport = runpy.run_path(str(COMMON))["ValidationReport"]
SOURCES = {
    "20261130013116_lf_saly_creative_factory_router_skill_v1":
        "73d315f22f9ee05c0dbb57b8e6cb9587cd6ddd3cd1eeaaf2b1a5a284c94deb57",
    "20261201013005_lf_saly_creative_factory_order_from_request_v1":
        "a02187e9c0e7fc0abe142b1ca72acb16dec2185f6c8c229910041130addbcd8f",
    "20261217013000_lf_creator_flexible_r06_v1":
        "2fd077f9efcdd20f83b19f33c63ab0f14b62f6d09aae912271363d26087c0262",
    "20261227150000_lf_r09_reference_consumption_v1":
        "c84c2ae12f74cdaa6cddfcb63454fcc54bc609217ec7d0e4cdf3de2e83b51f3e",
}
SKILL = "SALY_CREATIVE_FACTORY"
PROFILE = "PERFIL-UI-ARCHITECT"
# The historical snapshot is only a test case. The second case projects
# the candidate from its pack. Neither one asserts live registry state.
HISTORICAL_REVISION = "gitblob:e5fecbc3df0ad27d7afc20787f1f0a9cddbd06a8"
HISTORICAL_DESCRIPTOR = "af44fb1cb7a4016c717cb94e07da7cee536ade9d27bb2ca1f8e43c1c2b440c2c"
CANDIDATE_DESCRIPTOR = "3c12eda4e6e750e03292e5c26a381863eff1b95c68256b3dd8139d3b48162828"
HANDLER = "a1a5abe0a26050fce39df4c320f3cf6d26e5195cc21154b9148acfe38a59e987"
PARENT = "EXEC-PROFILE-GATE2-" + "A" * 24
REQUEST = "Revisar pedido gráfico 12"
INPUT = {"execution_id": PARENT}

# Only the DDL for the functions under test and Factory's own catalog rows
# are extracted. All parent, authorization and image metadata are synthetic.
FIXTURE = """
CREATE SCHEMA private;
CREATE SCHEMA saly;
CREATE SCHEMA extensions;
CREATE FUNCTION extensions.digest(bytea,text) RETURNS bytea LANGUAGE sql IMMUTABLE STRICT
  AS $$SELECT sha256($1) WHERE $2='sha256'$$;
CREATE TABLE lf_operation_execution(execution_id text PRIMARY KEY,operation_code text,target_type text,
    target_code text,status text,request_sha256 text,manifest jsonb);
CREATE TABLE lf_profile_selector_policy_v1(profile_code text,channels text[]);
CREATE TABLE lf_profile_selection_registry_v1(profile_code text,descriptor_status text);
CREATE TABLE lf_router_business_catalog_v1(business_code text,status text);
CREATE TABLE lf_skill_catalog_v1(skill_code text,description text,required_operation text,handler_fn text,
    effect text,input_required text[],status text,opener_fn text,child_caller text,runtime_slug text);
CREATE TABLE lf_skill_selection_registry_v1(skill_code text,descriptor jsonb,source_kind text,source_ref text,
    source_revision text,descriptor_status text);
CREATE TABLE lf_skill_selector_policy_v1(profile_code text,skill_code text,channels text[],required_operation text,
    allowed_effects text[],selection_mode text,enabled boolean,applicability_contract jsonb,policy_evidence_ref text,
    owner_decision_required boolean);
INSERT INTO lf_profile_selector_policy_v1 VALUES ('PERFIL-UI-ARCHITECT',ARRAY['PRODUCTO']);
INSERT INTO lf_profile_selection_registry_v1 VALUES ('PERFIL-UI-ARCHITECT','CURRENT');
INSERT INTO lf_router_business_catalog_v1 VALUES ('SALY','ENABLED');
CREATE TABLE saly.creative_render_authorizations_v1(order_id bigint PRIMARY KEY,item_id bigint,layout text);
CREATE TABLE saly.creative_renders_v1(id bigint PRIMARY KEY,order_id bigint,width int,height int,
    created_at timestamptz,png_sha256 text);
INSERT INTO saly.creative_render_authorizations_v1 VALUES (12,16,'FLOW_VERIFY_OTP_V1');
INSERT INTO saly.creative_renders_v1 VALUES
  (7,12,390,844,'2026-01-01T00:00:00Z',repeat('d',64)),
  (33,12,390,844,'2026-01-02T00:00:00Z',repeat('e',64)),
  (44,14,390,844,'2026-01-03T00:00:00Z',repeat('f',64));
"""


def fragment(sql, start, stop):
    if sql.count(start) != 1:
        raise ValueError("AMBIGUOUS_SQL_FRAGMENT " + start)
    pos = sql.index(start)
    return sql[pos:sql.index(stop, pos) + len(stop)]


def sources():
    parts = []
    for name, pin in SOURCES.items():
        data = (ROOT / "supabase/migrations" / (name + ".sql")).read_bytes()
        if hashlib.sha256(data).hexdigest() != pin:
            raise ValueError("SOURCE_REVISION_CHANGED " + name)
        parts.append(data.decode())
    seed, handler, resolver, selector = parts
    return "\n".join([
        FIXTURE,
        fragment(seed, "INSERT INTO public.lf_skill_catalog_v1", "false\n);"),
        fragment(handler, "UPDATE public.lf_skill_catalog_v1 SET input_required=", ";"),
        fragment(handler, "CREATE OR REPLACE FUNCTION public.lf_skill_h_saly_creative_factory_v1(", "$handler$;"),
        fragment(resolver, "CREATE FUNCTION private.lf_skill_subscription_valid_v1(", "$fn$;"),
        fragment(resolver, "CREATE FUNCTION private.skill_resolve_v1(p_profile_code text,p_channel text,p_ctx jsonb)", "$fn$;"),
        fragment(selector, "CREATE OR REPLACE FUNCTION public.lf_profile_skill_selection_prepare_context_v1(", "$function$;"),
    ])


# A savepoint presents each image history. SELECTs run under PostgreSQL's
# transaction_read_only guard. No forwarding or execution of next_action.
PROBE = r"""
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
const {PGlite}=await import(pathToFileURL(process.argv[1]).href);
const db=new PGlite();
const {ddl,historical,skill,profile,request,input,git,descriptor}=JSON.parse(readFileSync(0,'utf8'));
const first=async (sql,args=[]) => (await db.query(sql,args)).rows[0];
const o={read_only:[]};
try {
  await db.exec("BEGIN; SET LOCAL TIME ZONE 'UTC';"+ddl);
  const registry=await first(`UPDATE lf_skill_selection_registry_v1
    SET source_revision=$1, descriptor=jsonb_set(descriptor,'{description}',to_jsonb($2::text))
    WHERE skill_code=$3 RETURNING source_ref,encode(sha256(convert_to(descriptor::text,'UTF8')),'hex') AS pin`,
    [historical,'Genera la imagen (PNG) de un pedido gráfico SALY o LF autorizado, por el canal directo de render, en menos de 2 minutos y sin PR; cada negocio con su propia identidad.',skill]);
  o.historical_descriptor=registry.pin;
  const handoff={profile_code:profile,channel:'PRODUCTO',business:'SALY',
    operation_code:'EJECUCION_PERFIL_LF',literal_request:request,effect_authority:false};
  await db.query(`INSERT INTO lf_operation_execution VALUES
    ($1,'EJECUCION_PERFIL_LF','PERFIL',$2,'IN_PROGRESS',encode(sha256(convert_to($3,'UTF8')),'hex'),$4::jsonb)`,
    [input.execution_id,profile,request,{router_profile_handoff:handoff}]);
  const select=async rev=>(await first(`SELECT public.lf_profile_skill_selection_prepare_context_v1(
     $1,'PRODUCTO',$2::jsonb,$3::jsonb) result`,[profile,
       {selected_skill_codes:[skill],descriptor_revisions:{[skill]:rev},review_mode:'CURRENT_CONTEXT_REVIEW',
        reason:request,evidence_refs:[registry.source_ref]},
       {profile_code:profile,channel:'PRODUCTO',step:40,input,request_text:request}])).result;
  const readOnly=async ()=>{
    await db.exec('SET LOCAL transaction_read_only=on');
    o.read_only.push((await first('SHOW transaction_read_only')).transaction_read_only);
  };
  const choice=row=>({status:row.status,codes:row.selected_skill_codes,
    evidence:row.skills?.[0]?.selection_evidence,effect:row.skills?.[0]?.effect});
  await db.exec('SAVEPOINT history');
  await readOnly();
  o.historical=choice(await select(historical));
  o.git_against_history=await select(git);
  await db.exec('ROLLBACK TO history');
  o.candidate_descriptor=(await first(`UPDATE lf_skill_selection_registry_v1
    SET source_revision=$1, descriptor=$2::jsonb WHERE skill_code=$3
    RETURNING encode(sha256(convert_to(descriptor::text,'UTF8')),'hex') pin`,[git,descriptor,skill])).pin;
  await db.exec('SAVEPOINT selection');
  await readOnly();
  o.server=Number((await first('SHOW server_version_num')).server_version_num);
  o.handler=await first(`SELECT encode(sha256(convert_to(prosrc,'UTF8')),'hex') pin,provolatile
      FROM pg_proc WHERE oid='public.lf_skill_h_saly_creative_factory_v1(jsonb)'::regprocedure`);
  o.stale=await select('gitblob:'+'0'.repeat(40));
  o.history_against_git=await select(historical);
  const selected=await select(git);
  o.candidate=choice(selected);
  const invoke=async (extra={})=> (await first(`SELECT public.lf_skill_h_saly_creative_factory_v1($1::jsonb)
      - 'next_action' AS result`,
    [{...input,...extra}])).result;
  o.unselected=await invoke();
  await db.exec('ROLLBACK TO selection');
  // Model only the parent readback, using the exact selector output.
  await db.query(`UPDATE lf_operation_execution SET manifest=manifest||$1::jsonb`,
    [{skill_selection_readback:{selected_skill_codes:selected.selected_skill_codes??[],
      source:'OFFICIAL_SKILL_POLICY_CURRENT_RUN'}}]);
  await db.exec('SAVEPOINT images; DELETE FROM saly.creative_renders_v1 WHERE order_id=12');
  await readOnly();
  o.empty=await invoke();
  await db.exec('ROLLBACK TO images; DELETE FROM saly.creative_renders_v1 WHERE id=33');
  await readOnly();
  o.snapshot=await invoke();
  o.same_order=await invoke({order_id:12});
  o.other_order=await invoke({order_id:13});
  o.foreign_hash=await invoke({png_sha256:'d'.repeat(64)});
  o.unknown=await invoke({execution_id:'ABSENT'});
  await db.exec('ROLLBACK TO images');
  await readOnly();
  o.later=await invoke();
  await db.exec('ROLLBACK');
  o.rollback=(await first(`SELECT to_regclass('public.lf_operation_execution') IS NULL
     AND to_regclass('saly.creative_renders_v1') IS NULL
     AND to_regprocedure('public.lf_skill_h_saly_creative_factory_v1(jsonb)') IS NULL AS ok`)).ok;
  console.log(JSON.stringify(o));
} finally {await db.close()}
"""


def descriptor_from_readme(readme):
    intro, *entries = readme.split("\n## ")
    sections = dict(part.split("\n", 1) for part in entries)
    evidence = []
    for kind, title, count in [("PURPOSE", "Entrada", 1), ("ACTIVATION", "Pasos (en orden, sin saltar)", 1),
                               ("BOUNDARY", "Prohibido", 2)]:
        body = sections[title].strip()
        value = ". ".join(body.split(". ")[:count])
        evidence.append(dict(kind=kind, value=value if value.endswith(".") else value + ".", source_section=title))
    return dict(schema_version="LF_SKILL_SELECTION_DESCRIPTOR_V1",
                description=intro.strip().split("\n")[-1], selection_evidence=evidence)


def git_revision(data):
    return "gitblob:" + hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()


def run(dist):
    package = json.loads((dist.parent / "package.json").read_text())
    if (package["name"], package["version"]) != ("@electric-sql/pglite", "0.3.16"):
        raise ValueError("PGLITE_VERSION_MISMATCH")
    pack = ROOT / "skills/creative_factory"
    git = git_revision((pack / "SKILL.md").read_bytes())
    readme = (pack / "README.md").read_bytes()
    payload = dict(ddl=sources(), historical=HISTORICAL_REVISION, git=git, skill=SKILL,
                   descriptor=descriptor_from_readme(readme.decode()), profile=PROFILE, request=REQUEST, input=INPUT)
    process = subprocess.run(["node", "--input-type=module", "-e", PROBE, str(dist / "index.js")],
                             input=json.dumps(payload), text=True, capture_output=True, timeout=90)
    if process.returncode:
        raise RuntimeError(process.stderr[-1200:])
    return {**json.loads(process.stdout), "git_revision": git, "readme_revision": git_revision(readme)}


def verify(data, report):
    def obj(value):
        return value if isinstance(value, dict) else {}

    check = report.check
    check("isolation", type(data.get("server")) is int and 170000 <= data["server"] < 180000, "PG17_REQUIRED")
    check("isolation", data.get("read_only") == ["on"] * 5, "READ_ONLY_REQUIRED")
    check("isolation", data.get("rollback") is True, "ROLLBACK_REQUIRED")
    check("source", data.get("handler") == {"pin": HANDLER, "provolatile": "s"}, "HANDLER_DRIFT")
    check("source", data.get("historical_descriptor") == HISTORICAL_DESCRIPTOR, "HISTORICAL_DESCRIPTOR_DRIFT")
    check("source", data.get("candidate_descriptor") == CANDIDATE_DESCRIPTOR, "README_DESCRIPTOR_DRIFT")
    check("source", data.get("git_revision") == "gitblob:4d3b837cfd99e70ad969eadebe8cb661907829c6",
          "SKILL_CANDIDATE_REVISION_DRIFT")
    for key, revision in (("historical", HISTORICAL_REVISION), ("candidate", data.get("git_revision"))):
        choice = obj(data.get(key))
        check("selection", choice.get("status") == "READY" and choice.get("codes") == [SKILL]
              and choice.get("effect") == "READ_ONLY", "SELECTION_NOT_READY", key)
        selection = obj(choice.get("evidence"))
        check("selection", bool(revision) and selection.get("descriptor_revision") == revision,
              "REVISION_NOT_BOUND", key)
        check("selection", selection.get("source_ref") ==
              "github://cristhianlujan/claude-persona-lf-patch/skills/creative_factory/SKILL.md",
              "SOURCE_NOT_BOUND", key)
    blocked = {"stale": "SKILL_SELECTION_SOURCE_STALE",
               "unselected": "SALY_CREATIVE_SKILL_NOT_SELECTED_BY_PARENT",
               "other_order": "SALY_CREATIVE_ORDER_ID_MISMATCH_REQUEST",
               "foreign_hash": "SALY_CREATIVE_CALLER_AUTHORITY_FORBIDDEN",
               "unknown": "SALY_CREATIVE_PARENT_RUN_NOT_ACTIVE_OR_WRONG_PROFILE"}
    for cross in ("git_against_history", "history_against_git"):
        blocked[cross] = "SKILL_SELECTION_SOURCE_STALE"
    for key, code in blocked.items():
        result = obj(data.get(key))
        check("adversarial", result.get("status") == "BLOCKED" and result.get("blocking_code") == code, code, key)
    for key in ("empty", "snapshot", "later"):
        value = obj(data.get(key))
        for field, expected in {"schema_version": "SALY_CREATIVE_FACTORY_SKILL_RESULT_V1",
                "status": "READY", "effect": "READ_ONLY", "execution_id": PARENT, "order_id": 12, "item_id": 16,
                "layout": "FLOW_VERIFY_OTP_V1", "evidence_rule": "EDGE_COMPUTED_FROM_BYTES"}.items():
            check("handler", value.get(field) == expected, "RESULT_MISMATCH", [key, field])
    check("handler", data.get("same_order") == data.get("snapshot") and "snapshot" in data, "ORDER_DRIFT")
    check("snapshot", obj(data.get("empty")).get("last_render", False) is None, "ABSENT_RENDER_REPLACED")
    for key, render_id, day, byte in [("snapshot", 7, 1, "d"), ("later", 33, 2, "e")]:
        render = obj(data.get(key)).get("last_render")
        expected = dict(render_id=render_id, png_sha256=byte * 64, width=390, height=844,
                        created_at=f"2026-01-0{day}T00:00:00+00:00")
        check("snapshot", render == expected, "RENDER_IDENTITY_MISMATCH", key)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dist", type=Path, help="Local @electric-sql/pglite 0.3.16 dist")
    report = ValidationReport(["runtime", "isolation", "source", "selection", "adversarial", "handler", "snapshot"],
                              name="creative-factory-read-only")
    evidence = {}
    dist = parser.parse_args().dist.resolve()
    report.run_domain("runtime", lambda _: evidence.update(run(dist)))
    verify(evidence, report)
    print(json.dumps({"validation_report": report.result(), "fixture": "synthetic_history_and_git_candidate", "evidence": evidence}))
    report.raise_if_failed()
