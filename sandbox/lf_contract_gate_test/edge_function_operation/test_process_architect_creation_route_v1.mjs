import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFile } from "node:fs/promises";
import { createRequire } from "node:module";
import { basename, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../../../", import.meta.url));
const deps = process.env.LF_PGLITE_TEST_ROOT;
const require = createRequire(deps ? resolve(deps, "package.json") : import.meta.url);
const { PGlite } = require("@electric-sql/pglite");
const { pgcrypto } = require("@electric-sql/pglite/contrib/pgcrypto");
const db = new PGlite({ extensions: { pgcrypto } });
const migrationPath = process.argv[2];

const repository = "cristhianlujan/claude-persona-lf-patch";
const workflow = repository + "/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main";
const target = "PERFIL-PROCESS-ARCHITECT";
const path = "profiles/process_architect";
const update = { method: "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_UPDATE_V1", repository, workflow_ref: workflow,
  run_id: "1", workflow_sha: "a".repeat(40) };
const create = { ...update, method: "GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1",
  profile_source_tree_sha: "4dc4f9014895a5a29c61a9d1f44ceb65bc156767",
  production_authorized: false, runtime_enabled: false, promotion_authorized: false };
const gitFile = (name) => execFileSync("git", ["show", "HEAD:" + name], { cwd: root, encoding: "utf8" });
const migration = (file) => gitFile("supabase/migrations/" + file);
function definition(source, name, endMarker) {
  const start = source.indexOf("CREATE OR REPLACE FUNCTION public." + name + "(");
  const end = source.indexOf("\n" + endMarker, start);
  assert.ok(start >= 0 && end > start, name);
  return source.slice(start, end + endMarker.length + 1);
}

// Replay the canonical caller and both semantic-resume functions. The isolated
// resolver fixture represents the probe and identity-presence boundary.
const resolverFixture = `
  CREATE SCHEMA extensions;
  CREATE EXTENSION pgcrypto WITH SCHEMA extensions;
  CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE ROLE supabase_read_only_user;
  CREATE TABLE public.lf_activos(codigo_activo text PRIMARY KEY,tipo_activo text,archived_at timestamptz);
  CREATE TABLE public.lf_operation_execution(
    execution_id text PRIMARY KEY, operation_code text, target_type text, status text,
    target_repo text, target_code text, target_path text, manifest jsonb);
  CREATE TABLE public.lf_router_action_registry(
    asset_type text,action_code text,operation_code text,status text,write_allowed boolean,
    requires_missing_target boolean,requires_existing_target boolean);
  INSERT INTO public.lf_activos VALUES ('PERFIL-UI-ARCHITECT','PERFIL',NULL);
  INSERT INTO public.lf_router_action_registry VALUES
    ('PERFIL','PROFILE_CREATE','CREACION_PERFIL_LF','ACTIVE',true,true,false),
    ('PERFIL','PROFILE_UPDATE','ACTUALIZACION_PERFIL_LF','ACTIVE',true,false,true);
  CREATE FUNCTION public.lf_router_resolve_v1(text,text,text,text,text) RETURNS jsonb
  LANGUAGE plpgsql AS $fixture$
  DECLARE
    is_create boolean := $1 LIKE 'Crear perfil %';
    action text := CASE WHEN is_create THEN 'PROFILE_CREATE' ELSE 'PROFILE_UPDATE' END;
    present boolean := EXISTS(SELECT 1 FROM public.lf_activos WHERE codigo_activo = $2 AND archived_at IS NULL);
  BEGIN
    IF current_setting('lf.router_semantic_resume_target',true) IS DISTINCT FROM $2 THEN
      RETURN jsonb_build_object('router','ACT-0001','blocking_code','BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED',
        'candidate_action_code',action,'candidate_asset_type','PERFIL');
    END IF;
    IF is_create IS NOT DISTINCT FROM present THEN
      RETURN jsonb_build_object('router','ACT-0001','status','BLOCKED','blocking_code','FIXTURE_ASSET_PRESENCE_INVALID');
    END IF;
    RETURN jsonb_build_object('router','ACT-0001','status','READY_TO_EXECUTE','action_code',action,
      'operation_code',CASE WHEN is_create THEN 'CREACION_PERFIL_LF' ELSE 'ACTUALIZACION_PERFIL_LF' END,
      'required_policy_count',0,'resolved_policy_count',0,'next_step',jsonb_build_object('step_id','init_execution'));
  END
  $fixture$;
`;

async function route(caller, code = target, targetPath = path) {
  const { rows } = await db.query(
    "SELECT public.lf_router_governed_caller_route_v1($1::jsonb,$2,$3) AS result",
    [JSON.stringify(caller), code, targetPath],
  );
  assert.equal(rows[0].result.downstream_execution_allowed, false);
  return rows[0].result;
}

async function applyWithTrainFixture(sql) {
  const migrationCode = basename(migrationPath, ".sql");
  const migrationRepoPath = "supabase/migrations/" + migrationCode + ".sql";
  const executionId = "EXEC-DB-TRAIN-PR99-" + migrationCode.slice(0, 14) + "-R1234567890";
  const origin = {
    schema_version: "LF_ROUTER_DOWNSTREAM_AUTHORITY_RECEIPT_V1",
    producer_ref: "public.lf_router_operation_catalog_match_v1", router: "ACT-0001",
    operation_code: "ACTUALIZACION_DB_LF", action_code: "UPDATE", execution_id: executionId,
    target_repo: repository, target_code: migrationCode, target_type: "MIGRATION",
    target_path: migrationRepoPath, route_eligibility_only: true, fingerprint_sha256: "a".repeat(64),
  };
  const manifest = { producer: "lf-migration-merge-train", pr: 99, train_run_id: "1234567890",
    router_authority_receipt: { ...origin, target_code: "another_migration" } };
  await assert.rejects(db.exec(sql), /PROCESS_ARCHITECT_DOCUMENTARY_TRAIN_RECEIPT_REQUIRED/);
  await db.exec("ROLLBACK");
  await db.query(
    `INSERT INTO public.lf_operation_execution VALUES
       ($1,'ACTUALIZACION_DB_LF','MIGRATION','IN_PROGRESS',$2,$3,$4,$5::jsonb)`,
    [executionId, repository, migrationCode, migrationRepoPath, JSON.stringify(manifest)],
  );
  await assert.rejects(db.exec(sql), /PROCESS_ARCHITECT_DOCUMENTARY_TRAIN_RECEIPT_REQUIRED/);
  await db.exec("ROLLBACK");
  assert.equal((await route(create)).blocking_code, "BLOCK_GOVERNED_CALLER_NOT_REGISTERED");
  await db.query("UPDATE public.lf_operation_execution SET manifest = $1::jsonb WHERE execution_id = $2",
    [JSON.stringify({ ...manifest, router_authority_receipt: origin }), executionId]);
  await db.exec(sql);
  const { rows } = await db.query("SELECT caller_code, action_code, status FROM public.lf_router_governed_callers ORDER BY caller_code");
  assert.deepEqual(rows, [
    { caller_code: "CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1", action_code: "PROFILE_CREATE", status: "ACTIVE" },
    { caller_code: "CALLER-GHA-PROFILE-UPDATE-V1", action_code: "PROFILE_UPDATE", status: "ACTIVE" },
  ]);
}

try {
  await db.exec(resolverFixture);
  await db.exec(definition(migration("20261021010500_lf_router_rw104_c2_semantic_v2_implementation_v1.sql"),
    "lf_router_semantic_resume_validate_v1", "$f$;"));
  await db.exec(definition(migration("20261021112500_lf_router_rw105_c2_semantic_resume_bridge_v1.sql"),
    "lf_router_semantic_resume_route_v1", "$fn$;"));
  await db.exec(migration("20261023163624_lf_router_governed_callers_v1.sql"));

  assert.equal((await route(create)).blocking_code, "BLOCK_GOVERNED_CALLER_NOT_REGISTERED");
  // This authority exists only in the disposable database.
  await db.query(
    `INSERT INTO public.lf_router_governed_callers
      (caller_code,caller_method,repository,workflow_ref,asset_type,action_code,operation_code,literal_template)
      VALUES ('CALLER-GHA-PROCESS-ARCHITECT-CREATE-V1',$1,$2,$3,'PERFIL','PROFILE_CREATE','CREACION_PERFIL_LF','Crear perfil {target}')`,
    [create.method, repository, workflow],
  );
  assert.equal((await route(create)).blocking_code, "BLOCK_GOVERNED_CALLER_TARGET_NOT_ALLOWED");
  const originalUpdate = await route(update, "PERFIL-UI-ARCHITECT", "profiles/ui_architect/SKILL.md");

  const patch = gitFile("skills/profile_creator/contracts/profile_creation_governed_route_candidate_v1.sql");
  if (migrationPath) {
    await db.exec("DELETE FROM public.lf_router_governed_callers WHERE action_code = 'PROFILE_CREATE'");
    await applyWithTrainFixture(await readFile(resolve(migrationPath), "utf8"));
  } else {
    await db.exec(patch);
  }

  const result = await route(create);
  assert.equal(result.status, "ROUTER_REDERIVED");
  assert.equal(result.router_result.status, "READY_TO_EXECUTE");
  assert.equal(result.router_result.operation_code, "CREACION_PERFIL_LF");
  assert.equal(result.router_result.next_step.step_id, "init_execution");
  assert.equal(result.semantic_result_effect_authority, false);
  assert.match(result.semantic_receipt_sha256, /^[0-9a-f]{64}$/);
  assert.equal((await route(create)).semantic_receipt_sha256, result.semantic_receipt_sha256);
  assert.deepEqual(await route(update, "PERFIL-UI-ARCHITECT", "profiles/ui_architect/SKILL.md"), originalUpdate);
  assert.equal((await route(update)).blocking_code, "BLOCK_GOVERNED_CALLER_TARGET_NOT_ALLOWED");
  assert.equal((await route(create, "PERFIL-OTHER")).blocking_code, "BLOCK_PROFILE_CREATION_DOCUMENTARY_SCOPE");
  assert.equal((await route(create, target, path + "/SKILL.md")).blocking_code, "BLOCK_PROFILE_CREATION_DOCUMENTARY_SCOPE");
  for (const [field, value] of Object.entries({
    profile_source_tree_sha: "0".repeat(40), production_authorized: true, runtime_enabled: true, promotion_authorized: true,
  })) {
    assert.equal((await route({ ...create, [field]: value })).blocking_code,
      "BLOCK_PROFILE_CREATION_DOCUMENTARY_SCOPE", field);
  }
  assert.equal((await route({ ...create, workflow_ref: workflow.replace("/main", "/other") })).blocking_code,
    "BLOCK_GOVERNED_CALLER_NOT_REGISTERED");

  const { rows: assets } = await db.query("SELECT codigo_activo FROM public.lf_activos");
  assert.deepEqual(assets, [{ codigo_activo: "PERFIL-UI-ARCHITECT" }]);
  await db.query("INSERT INTO public.lf_activos VALUES ($1,'PERFIL',NULL)", [target]);
  assert.equal((await route(create)).blocking_code, "BLOCK_TARGET_ALREADY_EXISTS");
  await db.query("UPDATE public.lf_activos SET archived_at = now() WHERE codigo_activo = $1", [target]);
  assert.equal((await route(create)).blocking_code, "BLOCK_TARGET_ALREADY_EXISTS");
  await db.query("DELETE FROM public.lf_activos WHERE codigo_activo = $1", [target]);
  await db.exec("UPDATE public.lf_router_action_registry SET requires_missing_target = false WHERE action_code = 'PROFILE_CREATE'");
  assert.equal((await route(create)).blocking_code, "BLOCK_PROFILE_CREATION_ACTION_DRIFT");
  await db.exec("UPDATE public.lf_router_governed_callers SET status = 'DISABLED' WHERE action_code = 'PROFILE_CREATE'");
  assert.equal((await route(create)).blocking_code, "BLOCK_GOVERNED_CALLER_NOT_REGISTERED");
  await assert.rejects(db.exec(patch), /PROFILE_CREATION_ROUTE_BASELINE_DRIFT/);
  console.log("PASS Process Architect router admission rehearsal");
} finally {
  await db.close();
}
