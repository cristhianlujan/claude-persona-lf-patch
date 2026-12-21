"""C2a: replay the exact migration and the published abandonment/claim in disposable PG17."""
import json
import subprocess
import uuid

TARGETS_SQL = """VALUES
        (1, 'EXEC-SKILL-A7D85021C204E8EE', 'CREACION_PERFIL_LF', 'DISPATCH_UNCLAIMED', 'NATIVE_OWNER_UNDECLARED', 'destination_validate'),
        (2, 'EXEC-PROFILE-GATE2-9D0A0A53F13D0EF73A73FA88', 'EJECUCION_PERFIL_LF', 'DISPATCH_UNCLAIMED', 'GPT_NATIVE', 'execute_profile'),
        (3, 'EXEC-PROFILE-GATE2-C888D17A2A12EC0951179A3B', 'EJECUCION_PERFIL_LF', 'DISPATCH_UNCLAIMED', 'GPT_NATIVE', 'execute_profile'),
        (4, 'EXEC-PROFILE-GATE2-38C48E48D38ED1F696DC3B19', 'EJECUCION_PERFIL_LF', 'DISPATCH_UNCLAIMED', 'GPT_NATIVE', 'execute_profile'),
        (5, 'EXEC-PROFILE-GATE2-C2B8AA1239AD26775BB0E95E', 'EJECUCION_PERFIL_LF', 'DISPATCH_UNCLAIMED', 'GPT_NATIVE', 'execute_profile'),
        (6, 'EXEC-PROFILE-GATE2-1CDD512386B7D1323983F344', 'EJECUCION_PERFIL_LF', 'DISPATCH_UNCLAIMED', 'GPT_NATIVE', 'context_admission'),
        (7, 'EXEC-BOOTSTRAP-EJECUCION_P5_SALY-R50053594017', 'VULNERABILITY_COVERAGE_REPAIR_LF', 'DISPATCH_UNCLAIMED', 'NATIVE_OWNER_UNDECLARED', 'router_source_check'),
        (8, 'EXEC-SALY-P5-50054276163-8c43b40c1ec9', 'EJECUCION_P5_SALY', 'ADMISSION_EVIDENCE_MISSING', 'GPT_NATIVE', 'init')
"""
ORPHAN = "EXEC-BOOTSTRAP-HARNESS_SANDBOX_AUDIT_LF-R49200595075"
CODE = "FRESHNESS_INVALIDATION_DISPATCH_EXECUTION_NOT_IN_PROGRESS"


def qualify(root, cmd, query, migration, owner_dispatch):
    # Use the same full native clone and actual #6058 predecessor. D07 parity
    # compares independent clones so generated identities and budgets cannot leak.
    pos = cmd.index("-d") + 1
    baseline_cmd = cmd.copy()
    baseline_cmd[pos] = "c2a_before_" + uuid.uuid4().hex
    admin = cmd.copy()
    admin[pos] = "template1"
    subprocess.run(admin, input="CREATE DATABASE " + baseline_cmd[pos] + " TEMPLATE " + cmd[pos] + ";",
                   text=True, check=True, timeout=60)

    def baseline_query(sql, **kwargs):
        args = baseline_cmd.copy()
        for k, v in kwargs.items():
            args.extend(["-v", k + "=" + str(v)])
        return subprocess.run(args, input=sql, text=True, stdout=subprocess.PIPE,
                              check=True, timeout=60).stdout

    def ordinary(q):
        # Rollback-only exercise; compare the actual public claim JSON before/after.
        raw = q("""BEGIN;
          INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
          VALUES('c2a-ordinary','ACTUALIZACION_DB_LF','MIGRATION','fixture','IN_PROGRESS');
          INSERT INTO private.lf_harness_dispatch_v1
            (dispatch_id,execution_id,operation_code,cursor_step,lane,classification) OVERRIDING SYSTEM VALUE
          VALUES(990001,'c2a-ordinary','ACTUALIZACION_DB_LF',NULL,'fixture:c2a','RESUME_SAME_EXECUTION');
          SELECT jsonb_build_object(
            'invalid',public.lf_harness_dispatch_claim_v1('fixture:c2a','!'),
            'empty',public.lf_harness_dispatch_claim_v1('fixture:empty','fixture-owner'));
          SELECT public.lf_harness_dispatch_claim_v1('fixture:c2a','fixture-owner');
          SELECT to_jsonb(d)-'created_at'-'claimed_at' FROM private.lf_harness_dispatch_v1 d WHERE dispatch_id=990001;
          ROLLBACK;""").strip().splitlines()
        report=[json.loads(line) for line in raw if line.startswith("{")]
        assert len(report)==3 and report[0]["invalid"]["code"]=="DISPATCH_OWNER_INVALID",report
        assert report[0]["empty"]["outcome"]=="EMPTY" and report[1]["outcome"]=="CLAIMED",report
        assert report[2]["status"]=="CLAIMED" and report[2]["claimed_by"]=="fixture-owner",report
        # Optional plan material can contain timestamps generated at observation time.
        report[1]["recovery_plan_present"]=report[1].pop("recovery_plan",None) is not None
        return report

    before_ordinary=ordinary(baseline_query)
    before=owner_dispatch(root,baseline_query)

    # Reproduce #8865 failure against the published predecessor, then rollback
    # and install the exact candidate; the real historical row is never used in PG17.
    fixture_terminal="""INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,completed_at)
        VALUES('c2a-terminal','ACTUALIZACION_DB_LF','MIGRATION','fixture','COMPLETED',now());
      INSERT INTO private.lf_harness_dispatch_v1(dispatch_id,execution_id,operation_code,lane,classification)
      OVERRIDING SYSTEM VALUE VALUES(990002,'c2a-terminal','ACTUALIZACION_DB_LF','fixture:c2a','RESUME_SAME_EXECUTION');"""
    old=query("BEGIN;"+fixture_terminal+"""
        SELECT public.lf_harness_dispatch_claim_v1('fixture:c2a','fixture-owner'); ROLLBACK;""").strip().splitlines()
    old=json.loads(next(v for v in old if v.startswith("{")))
    assert old["outcome"]=="CLAIMED" and old["continuation"]["decision"]=="NOT_CONTINUABLE",old

    # Reuse the real published writer for ABANDONED (no ad hoc status update).
    source,= (root/"supabase/migrations").glob("*_lf_generic_rule_engine_and_abandon_v1.sql")
    text=source.read_text()
    i=text.index("CREATE OR REPLACE FUNCTION public.lf_execution_mark_abandoned_v1")
    j=text.index("END $ab$;",i)+len("END $ab$;")
    query(text[i:j])
    guard,=(root/"supabase/migrations").glob("*_lf_abandon_guard_and_apply_v1.sql")
    text=guard.read_text()
    i=text.index("CREATE OR REPLACE FUNCTION public.lf_operation_policy_snapshot_guard_v1")
    j=text.index("END $g$;",i)+len("END $g$;")
    query(text[i:j]+"""
      CREATE TRIGGER c2a_abandon_guard BEFORE UPDATE OF status,manifest
      ON public.lf_operation_execution FOR EACH ROW EXECUTE FUNCTION public.lf_operation_policy_snapshot_guard_v1();""")

    query("""INSERT INTO public.lf_operation_registry(operation_code,version,status,source_repo,source_paths,applies_to_asset_type,lifecycle_state_code)
      SELECT DISTINCT t.operation_code,'v1','ACTIVE','fixture/repo','[]'::jsonb,'OTHER','OP_ACTIVE'
      FROM ("""+TARGETS_SQL+""") t(id,eid,operation_code,cause,lane,step)
      WHERE NOT EXISTS(SELECT 1 FROM public.lf_operation_registry r WHERE r.operation_code=t.operation_code);
      INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,started_at,updated_at,manifest)
       SELECT t.eid,t.operation_code,'OTHER','fixture','IN_PROGRESS',now()-interval '2 days',now()-interval '2 days',
         '{"operation_policy_snapshots":{}}'::jsonb FROM ("""+TARGETS_SQL+""") t(id,eid,operation_code,cause,lane,step);
      INSERT INTO public.lf_operation_execution_steps(execution_id,step_order,step_id,status,observed_at)
       SELECT t.eid,0,'fixture-observed','STEP_ACCEPTED',now()-interval '2 days'
       FROM ("""+TARGETS_SQL+""") t(id,eid,operation_code,cause,lane,step) WHERE t.id<>7;
      INSERT INTO private.lf_harness_execution_escalation_v1
       (escalation_id,execution_id,cause_code,policy_code,operation_code,sweep_class,lane,cursor_step,observed,limit_value,condition)
       OVERRIDING SYSTEM VALUE SELECT id,eid,cause,'HARNESS_DEFAULT',operation_code,'RESUME_SAME_EXECUTION',lane,step,
         interval '25 hours',interval '2 hours','{"fixture":true}'::jsonb FROM ("""+TARGETS_SQL+""") t(id,eid,operation_code,cause,lane,step);
      INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status,completed_at)
       VALUES(:'orphan','VULNERABILITY_COVERAGE_REPAIR_LF','OTHER','fixture','COMPLETED',now());
      INSERT INTO private.lf_harness_dispatch_v1(dispatch_id,execution_id,operation_code,cursor_step,lane,classification)
       OVERRIDING SYSTEM VALUE VALUES(8865,:'orphan','VULNERABILITY_COVERAGE_REPAIR_LF','router_source_check','NATIVE_OWNER_UNDECLARED','RESUME_SAME_EXECUTION');
      INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,status)
       VALUES('c2a-deprecated-control','ACTUALIZACION_DB_LF','MIGRATION','fixture','IN_PROGRESS');
      INSERT INTO private.lf_harness_execution_deprecation_v1
       (execution_id,cohort,reason_code,reason_text,operation_code,status_at_deprecation,last_activity_at)
       VALUES('c2a-deprecated-control','fixture','LEGACY_NOT_RERUN','fixture','ACTUALIZACION_DB_LF','IN_PROGRESS',now());
      INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_type,target_code,target_repo,target_path,status,manifest)
       VALUES('EXEC-DB-TRAIN-PR1-'||left(:'code',14)||'-R1','ACTUALIZACION_DB_LF',
        'MIGRATION',:'code','cristhianlujan/claude-persona-lf-patch','supabase/migrations/'||:'code'||'.sql','IN_PROGRESS',
        '{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"1","fixture_only":true}');""",orphan=ORPHAN,code=migration.stem)

    def preserved():
        return json.loads(query("""SELECT jsonb_build_object(
        'orphan',(SELECT to_jsonb(e) FROM public.lf_operation_execution e WHERE execution_id=:'orphan'),
        'deprecated',(SELECT to_jsonb(d) FROM private.lf_harness_execution_deprecation_v1 d WHERE execution_id='c2a-deprecated-control'),
        'deprecated_execution',(SELECT to_jsonb(e) FROM public.lf_operation_execution e WHERE execution_id='c2a-deprecated-control'),
        'steps',(SELECT jsonb_agg(to_jsonb(s) ORDER BY s.execution_id,s.step_id) FROM public.lf_operation_execution_steps s
          JOIN private.lf_harness_execution_escalation_v1 x ON x.execution_id=s.execution_id WHERE x.escalation_id BETWEEN 1 AND 8),
        'pins',(SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.seq),'[]'::jsonb) FROM private.lf_execution_pins_v1 p
          JOIN private.lf_harness_execution_escalation_v1 x ON x.execution_id=p.execution_id WHERE x.escalation_id BETWEEN 1 AND 8));""",
          orphan=ORPHAN))

    migrations=root/"supabase/migrations"
    schedule,=migrations.glob("*_lf_harness_lifecycle_dispatch_schedule_v1.sql")
    deadline,=migrations.glob("*_lf_harness_deadline_cause_control_v1.sql")
    ddl=schedule.read_text()
    query(ddl[ddl.index("CREATE TABLE private.lf_harness_dispatch_config_v1"):ddl.index("CREATE FUNCTION private.lf_harness_dispatch_tick_v1")])
    ddl=deadline.read_text()
    query(ddl[ddl.index("ALTER TABLE private.lf_harness_dispatch_ticks_v1 ADD COLUMN escalated"):])
    original=preserved()
    # Negative: a newly live lease means the exact retirement may no longer apply.
    query("""UPDATE public.lf_operation_execution SET lease_owner='fixture-live',lease_expires_at=now()+interval '1 hour'
          WHERE execution_id='EXEC-BOOTSTRAP-EJECUCION_P5_SALY-R50053594017';""")
    denied=subprocess.run(cmd,input=migration.read_text(),capture_output=True,text=True,timeout=60)
    assert denied.returncode and "C2A_RECONCILIATION_SUBJECT_CHANGED" in denied.stderr,denied.stderr
    assert query("SELECT status FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=8865;").strip()=="QUEUED"
    assert query("""SELECT count(*) FROM private.lf_harness_execution_escalation_v1 x JOIN public.lf_operation_execution e USING(execution_id)
      WHERE x.escalation_id BETWEEN 1 AND 8 AND e.status='IN_PROGRESS' AND x.resolved_at IS NULL;""").strip()=="8"
    query("""UPDATE public.lf_operation_execution SET lease_owner=NULL,lease_expires_at=NULL
          WHERE execution_id='EXEC-BOOTSTRAP-EJECUCION_P5_SALY-R50053594017';""")
    query(migration.read_text())
    assert preserved()==original,"C2A unrelated execution/history changed"
    assert query("""SELECT count(*) FROM private.lf_harness_execution_escalation_v1 x JOIN public.lf_operation_execution e USING(execution_id)
      WHERE x.escalation_id BETWEEN 1 AND 7 AND e.status='ABANDONED' AND x.resolved_at IS NOT NULL
        AND x.resolution_evidence#>>'{receipt,abandoned}'='true'
        AND x.resolution_evidence#>>'{receipt,execution_id}'=x.execution_id;""").strip()=="7"
    assert query("""SELECT status||':'||(claimed_by IS NULL)::text FROM private.lf_harness_dispatch_v1 WHERE dispatch_id=8865;""").strip()=="SUPERSEDED:true"

    assert query("""SELECT count(*) FROM private.lf_harness_execution_escalation_v1 x
      JOIN public.lf_operation_execution e USING(execution_id)
      WHERE escalation_id=8 AND resolved_at IS NULL AND e.status='IN_PROGRESS';""").strip()=="1"
    # Exercise the actual release statement twice, isolated from judge and enqueue.
    tick=migration.read_text().split("CREATE OR REPLACE FUNCTION private.lf_harness_dispatch_tick_v1()")[1]
    release=tick[tick.index(" UPDATE private.lf_harness_dispatch_v1"):tick.index(" GET DIAGNOSTICS rel")]
    sweep="""DO $$DECLARE c private.lf_harness_dispatch_config_v1; BEGIN
      SELECT * INTO c FROM private.lf_harness_dispatch_config_v1 WHERE config_id=1;
    """+release+""" END $$;"""
    assert query("BEGIN;"+fixture_terminal.replace("990002","8999")+"""
      INSERT INTO private.lf_harness_dispatch_v1(dispatch_id,execution_id,operation_code,lane,classification)
      OVERRIDING SYSTEM VALUE SELECT 990003,execution_id,operation_code,'fixture:c2a','RESUME_SAME_EXECUTION'
      FROM private.lf_harness_execution_escalation_v1 WHERE escalation_id=8;
      """+sweep+sweep+"""
      SELECT string_agg(status,',' ORDER BY dispatch_id) FROM private.lf_harness_dispatch_v1
      WHERE dispatch_id IN (8999,990003); ROLLBACK;""").strip()=="SUPERSEDED,QUEUED"

    after_ordinary=ordinary(query)
    assert before_ordinary==after_ordinary,(before_ordinary,after_ordinary)
    # The stale row must close with a code/action and no claim; next call is EMPTY.
    result=query("BEGIN;"+fixture_terminal+"""
      SELECT public.lf_harness_dispatch_claim_v1('fixture:c2a','fixture-owner');
      SELECT to_jsonb(d) FROM private.lf_harness_dispatch_v1 d WHERE dispatch_id=990002;
      SELECT public.lf_harness_dispatch_claim_v1('fixture:c2a','fixture-owner'); ROLLBACK;""")
    result=[json.loads(v) for v in result.splitlines() if v.startswith("{")]
    assert result[0]["code"]==CODE and result[0]["outcome"]=="BLOCKED" and result[0]["action"],result
    assert result[1]["status"]=="SUPERSEDED" and result[1]["claimed_by"] is None and result[1]["closed_at"],result
    assert result[2]["outcome"]=="EMPTY",result

    print("C2A_DISPATCH_PG17 before_bug=CLAIMED after=BLOCKED/SUPERSEDED ordinary_exact_parity=1 orphan=8865 retired=7/7 sweep=8999 live_lease_negative=1 unrelated_preserved=1 fixture_only=true",flush=True)
    return before
