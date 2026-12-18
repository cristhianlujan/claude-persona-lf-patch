"""Real PG17 candidate and browser QA with synthetic assets; not canonical Harness."""
import hashlib,json,os,re,sys,tempfile
from pathlib import Path
import psycopg
from psycopg.types.json import Jsonb
from PIL import Image,ImageDraw
ROOT=Path(__file__).resolve().parents[2]
HERE=Path(__file__).resolve().parent
SDK=ROOT/"sandbox_runs/saly_v04_final/sdk/visual_engine/"
MIGRATION=ROOT/"supabase/migrations/20261215020000_lf_saly_creative_p4_manifest_candidate_v1.sql"
CHANNELS={"mobile":("MOBILE","WORKER","MOBILE","APP_SCREEN"),"web":("WEB_B2B","EMPLOYER","DESKTOP","HTML"),"slide":("SLIDE","B2B","DESKTOP","PPTX"),"social":("SOCIAL","WORKER","MOBILE","IMAGE")}

def require(ok,code):
    if not ok:
        raise RuntimeError(code)

def history(cur):
    cur.execute("""SELECT jsonb_build_object(
    'contexts',(SELECT jsonb_agg(to_jsonb(c) ORDER BY id) FROM saly.creative_context_sets c WHERE state='SEALED'),
    'links',(SELECT jsonb_agg(to_jsonb(t) ORDER BY context_set_id,identity_version_id) FROM saly.creative_context_tokens t JOIN saly.creative_context_sets c ON c.id=t.context_set_id WHERE c.state='SEALED'),
    'orders',(SELECT jsonb_agg(to_jsonb(o) ORDER BY id) FROM saly.creative_orders o),
    'activations',(SELECT jsonb_agg(to_jsonb(a) ORDER BY id) FROM visual.standard_activations a))""")
    return cur.fetchone()[0]

def fixtures(tmp):
    logo=tmp/"synthetic-logo.png"
    photo=tmp/"synthetic-photo.png"
    im=Image.new("RGBA",(340,100),(255,255,255,0))
    d=ImageDraw.Draw(im)
    d.rounded_rectangle((50,20,290,80),20,fill="#00C853")
    d.text((130,40),"SYNTHETIC",fill="#0F1E2E")
    im.save(logo)
    im=Image.new("RGBA",(400,600),(255,255,255,0))
    d=ImageDraw.Draw(im)
    d.ellipse((135,35,265,165),fill="#DCE4E8")
    d.rounded_rectangle((95,150,305,599),55,fill="#E8F8ED")
    im.save(photo)
    os.environ.update(SALY_OUTPUT_DIR=str(tmp),SALY_LOGO_PATH=str(logo),SALY_PHOTO_PATH=str(photo),SALY_IDENTITY_LOCK_PATH=str(tmp/"unused-lock.json"),SALY_P5_SYNTHETIC_CI="1")

def main():
    require(os.environ.get("P5_DISPOSABLE_DB")=="1","P5_DISPOSABLE_DB_REQUIRED")
    with tempfile.TemporaryDirectory(prefix="saly-p5-") as tmp:
        fixtures(Path(tmp))
        sys.path.insert(0,str(SDK))
        from playwright.sync_api import sync_playwright
        with sync_playwright() as pw:
            os.environ.setdefault("SALY_CHROMIUM_PATH",pw.chromium.executable_path)
        from supabase_manifest_resolver import resolve,receipt_binding,operational_ui
        sys.path.insert(0,str(ROOT/'scripts'))
        from saly_creative_blueprint_handoff_v1 import resolve_identity
        from renderer import render_resolved,OUTPUTS,HTML_OUT
        from qa_checks import run_qa,run_operational_browser_checks
        with psycopg.connect(os.environ["P5_PG17_DSN"],autocommit=True) as conn, conn.cursor() as cur:
            cur.execute("SELECT current_setting('server_version_num')::int,current_database(),to_regnamespace('saly'),to_regnamespace('visual'),to_regnamespace('extensions')")
            version,db,*schemas=cur.fetchone()
            require(170000<=version<180000 and db=="p5_ci" and all(x is None for x in schemas),"P5_PG17_NOT_FRESH")
            cur.execute("BEGIN")
            rows=[]
            try:
                for f in ("p5_catalog_tables.sql","p5_catalog_guards.sql","test_saly_p5_candidate_rollback.sql"):
                    cur.execute((HERE/f).read_text())
                before=history(cur)
                match=re.search(r"v_manifest\s*:=\s*'([\s\S]*?)'::jsonb;",MIGRATION.read_text())
                require(match is not None,"P5_MANIFEST_SOURCE_MISSING")
                manifest=json.loads(match[1].replace("''","'"))
                cur.execute("SELECT id FROM saly.proyecto WHERE codigo='SALY-001'")
                pid=cur.fetchone()[0]
                cur.execute("INSERT INTO visual.standards(brand_code,standard_code,kind) VALUES ('SALY','SALY_P4_MASTER_V046','BRAND') RETURNING id")
                sid=cur.fetchone()[0]
                cur.execute("INSERT INTO visual.standard_versions(standard_id,brand_code,kind,version,manifest_json,state) VALUES (%s,'SALY','BRAND','0.4.6',%s,'CANDIDATE') RETURNING id",(sid,Jsonb(manifest)))
                vid=cur.fetchone()[0]
                cur.execute("SELECT manifest_sha256,encode(extensions.digest(manifest_json::text,'sha256'),'hex'),state FROM visual.standard_versions WHERE id=%s",(vid,))
                digest,expected,state=cur.fetchone()
                require(digest==expected and state=="CANDIDATE","P5_GENERATED_HASH_MISMATCH")
                cur.execute("INSERT INTO saly.creative_context_sets(project_id,code,version_label,mode,state,provenance) VALUES (%s,'SALY_P4_CANDIDATE_CTX','0.4.6','EXPLORE','DRAFT',%s) RETURNING id",(pid,json.dumps({"standard_version_id":vid,"manifest_sha256":digest,"scope":"PUBLIC_SOURCE_SANDBOX_NON_EFFECT"})))
                ctx=cur.fetchone()[0]
                cur.execute("""INSERT INTO saly.creative_context_tokens(context_set_id,identity_version_id,role,value_sha256)
                SELECT %s,version_id,'OFFICIAL',encode(extensions.digest(value_json::text,'sha256'),'hex') FROM saly.v_identity_current
                WHERE project_code='SALY-001' AND channel_code='GLOBAL' AND audience_code='ALL'
                AND ((element_code='color.brand.primary' AND value_json->>'value'='#00C853') OR (element_code='color.action.primary.bg' AND value_json->>'value'='#008200'))""",(ctx,))
                require(cur.rowcount==2,"P5_ANCHOR_COUNT_MISMATCH")
                # Execute the exact successor declaration from the migration, using the isolated parent fixture.
                successor_block=MIGRATION.read_text().split("-- BEGIN SALY COMPOSITION SUCCESSOR",1)[1].split("-- END SALY COMPOSITION SUCCESSOR",1)[0]
                cur.execute("""DO $successor$
                DECLARE p bigint; st bigint; sv bigint; ctx bigint; v_manifest jsonb; v_sha text;
                  v_successor jsonb; v_composition jsonb; v_successor_id bigint; v_successor_sha text; v_successor_ctx bigint;
                BEGIN
                  SELECT id INTO STRICT p FROM saly.proyecto WHERE codigo='SALY-001';
                  SELECT v.standard_id,v.id,v.manifest_json,v.manifest_sha256 INTO STRICT st,sv,v_manifest,v_sha FROM visual.standard_versions v JOIN visual.standards s ON s.id=v.standard_id WHERE s.brand_code='SALY' AND s.standard_code='SALY_P4_MASTER_V046' AND v.version='0.4.6';
                  SELECT id INTO STRICT ctx FROM saly.creative_context_sets WHERE project_id=p AND code='SALY_P4_CANDIDATE_CTX' AND version_label='0.4.6';
                """+successor_block+" END $successor$;")
                cur.execute("""SELECT v.id,v.manifest_json,v.manifest_sha256,v.parent_version_id,c.id,c.provenance::jsonb FROM visual.standard_versions v JOIN saly.creative_context_sets c ON c.project_id=%s AND c.code='SALY_P4_CANDIDATE_CTX' AND c.version_label=v.version WHERE v.standard_id=%s AND v.version='0.4.7' AND v.state='CANDIDATE' AND c.state='DRAFT'""",(pid,sid))
                new_vid,new_manifest,new_digest,parent_id,new_ctx,new_provenance=cur.fetchone()
                require(parent_id==vid and new_digest!=digest and new_provenance["manifest_sha256"]==new_digest and new_provenance["standard_version_id"]==new_vid,"SALY_SUCCESSOR_BINDING_DRIFT")
                require(new_manifest==json.loads((SDK.parent.parent/"saly_design_tokens_v047.w3c.json").read_text()),"SALY_SUCCESSOR_SOURCE_DRIFT")
                require({k:v for k,v in new_manifest["$extensions"].items() if k!="saly.composition"}==manifest["$extensions"] and all(new_manifest[k]==v for k,v in manifest.items() if k!="$extensions"),"SALY_PARENT_TOKEN_DRIFT")
                cur.execute("SELECT manifest_sha256,manifest_json,state FROM visual.standard_versions WHERE id=%s",(vid,))
                require(cur.fetchone()==(digest,manifest,"CANDIDATE"),"SALY_PARENT_MUTATED")
                # Execute the exact successor migration body in the disposable transaction.
                migration_paths = list((ROOT / "supabase/migrations").glob("*_lf_saly_creative_p4_advertising_direction_candidate_v1.sql"))
                require(len(migration_paths) == 1, "SALY_ADVERTISING_MIGRATION_SOURCE_AMBIGUOUS")
                migration_path = migration_paths[0]
                migration_source = migration_path.read_text(encoding="utf-8")
                require(migration_source.startswith("BEGIN;") and migration_source.rstrip().endswith("COMMIT;"),
                        "SALY_ADVERTISING_MIGRATION_ENVELOPE")
                cur.execute(migration_source[len("BEGIN;"):migration_source.rfind("COMMIT;")])
                def successor(version):
                    cur.execute("""SELECT v.id,v.manifest_json,v.manifest_sha256,v.parent_version_id,c.id,c.provenance::jsonb
                      FROM visual.standard_versions v JOIN saly.creative_context_sets c ON c.project_id=%s
                      AND c.code='SALY_P4_CANDIDATE_CTX' AND c.version_label=v.version
                      WHERE v.standard_id=%s AND v.version=%s AND v.state='CANDIDATE' AND c.state='DRAFT'""",
                      (pid,sid,version))
                    row = cur.fetchone()
                    require(row is not None, "SALY_ADVERTISING_SUCCESSOR_MISSING:"+version)
                    return row
                ui_vid,ui_manifest,ui_digest,ui_parent,ui_ctx,ui_provenance=successor("0.4.8")
                art_vid,art_manifest,art_digest,art_parent,art_ctx,art_provenance=successor("0.4.9")
                require(ui_manifest==json.loads((SDK.parent.parent/"saly_design_tokens_v048.w3c.json").read_text())
                        and ui_parent==new_vid and ui_provenance["manifest_sha256"]==ui_digest,
                        "SALY_UI_SOURCE_OR_PARENT_DRIFT")
                require(art_manifest==json.loads((SDK.parent.parent/"saly_design_tokens_v049.w3c.json").read_text())
                        and art_parent==ui_vid and art_provenance["manifest_sha256"]==art_digest,
                        "SALY_ADVERTISING_SOURCE_OR_PARENT_DRIFT")
                ui_contract=operational_ui(ui_manifest)
                require(ui_contract is not None,"SALY_UI_CONTRACT_REQUIRED")
                for bid,bcid,bhash,bversion in ((new_vid,new_ctx,new_digest,"0.4.7"),
                        (ui_vid,ui_ctx,ui_digest,"0.4.8"),(art_vid,art_ctx,art_digest,"0.4.9")):
                    identity=resolve_identity(conn,version_id=bid,context_id=bcid,expected_sha=bhash)
                    require(identity["source"]=="SUPABASE_RESOLVER" and identity["manifest_revision"]==bversion
                            and identity["colors"]["cta"]=="#008200","SALY_BLUEPRINT_DB_IDENTITY_DRIFT")
                require(len(set(identity["colors"].values()))==17 and "coral" not in identity["colors"]
                        and identity["art_direction"]["direction"]["state"]=="CANDIDATE",
                        "SALY_ADVERTISING_DB_DIRECTION_DRIFT")
                try:
                    resolve(conn,mode="CANDIDATE",channel="MOBILE",audience="ALL",device="ARTBOARD",target="PNG",
                            version_id=art_vid,context_id=art_ctx)
                except ValueError as exc:
                    require(str(exc)=="SALY_ADVERTISING_CHANNEL_MISMATCH","SALY_ADVERTISING_CHANNEL_WRONG_ERROR")
                else:
                    raise RuntimeError("SALY_ADVERTISING_CHANNEL_LEAK")
                print("SALY_BLUEPRINT_DB_IDENTITY PASS: candidate v0.4.7, v0.4.8 and v0.4.9 resolved from PG17")
                import copy
                ui_negatives=[]
                for key,value in (("effect_authority",True),("navigation","REAL"),("parent","0.4.6"),("min_width_css_px",375),("font_weight_max",850)):
                    invalid=copy.deepcopy(ui_manifest)
                    invalid["$extensions"]["saly.operational_ui"][key]=value
                    try:
                        operational_ui(invalid)
                    except ValueError as exc:
                        require(str(exc)=="SALY_UI_CONTRACT_INVALID","SALY_UI_NEGATIVE_ERROR_DRIFT")
                        ui_negatives.append(key)
                    else:
                        raise RuntimeError("SALY_UI_NEGATIVE_ACCEPTED:"+key)
                invalid=copy.deepcopy(ui_manifest)
                del invalid["$extensions"]["saly.composition"]
                try:
                    operational_ui(invalid)
                except ValueError as exc:
                    require(str(exc)=="SALY_UI_PARENT_REQUIRED","SALY_UI_PARENT_NEGATIVE_DRIFT")
                    ui_negatives.append("missing_parent")
                else:
                    raise RuntimeError("SALY_UI_PARENT_NEGATIVE_ACCEPTED")
                cur.execute("SAVEPOINT sealed_negative")
                try:
                    cur.execute("UPDATE saly.creative_context_sets SET sealed_at=now() WHERE state='SEALED'")
                except psycopg.Error as exc:
                    require("CREATIVE_CONTEXT_SET_IMMUTABLE" in str(exc),"P5_WRONG_GUARD_ERROR")
                    cur.execute("ROLLBACK TO SAVEPOINT sealed_negative")
                else:
                    raise RuntimeError("P5_SEALED_MUTATION_ACCEPTED")
                cur.execute("RELEASE SAVEPOINT sealed_negative")
                parent_rows=[]; ui_rows=[]; ui_checks=[]
                for revision,vid,ctx,digest,receipt_rows in (("0.4.6",vid,ctx,digest,parent_rows),("0.4.7",new_vid,new_ctx,new_digest,rows),(ui_contract["version"],ui_vid,ui_ctx,ui_digest,ui_rows)):
                    for name,(channel,audience,device,target) in CHANNELS.items():
                        args=dict(channel=channel,audience=audience,device=device,target=target)
                        try:
                            resolve(conn,mode="ACTIVE",**args)
                        except ValueError as exc:
                            require(str(exc)=="MANIFEST_MISSING_OR_AMBIGUOUS","P5_ACTIVE_WRONG_ERROR")
                        else:
                            raise RuntimeError("P5_ACTIVE_FALLBACK_FORBIDDEN")
                        resolution=resolve(conn,mode="CANDIDATE",version_id=vid,context_id=ctx,**args)
                        require(resolution["manifest_sha256"]==digest,"P5_RESOLUTION_DIGEST_DRIFT")
                        render=render_resolved(name,resolution,synthetic=True)
                        qa=run_qa(resolution=resolution,channel=name,synthetic=True)
                        require(qa["passed"]==1 and len(qa["channels"])==1 and qa["channels"][0]["status"]=="PASS","P5_REAL_QA_FAILED:"+name)
                        require(qa["channels"][0]["png_sha256"]==render["png_sha256"],"P5_OUTPUT_DIGEST_DRIFT")
                        if revision==ui_contract["version"]:
                            browser_checks=run_operational_browser_checks(name,resolution["manifest"])
                            require(browser_checks["passed"],"SALY_UI_BROWSER_CHECK_FAILED:"+name+":"+json.dumps(browser_checks,ensure_ascii=False))
                            ui_checks.append({"channel":channel,"viewports":len(browser_checks["viewport_checks"]),"keyboard":len(browser_checks["keyboard_checks"])})
                        b=receipt_binding(resolution)
                        cur.execute("""INSERT INTO visual.generation_receipts(brand_code,request_ref,mode,state,version_refs,dependency_digest,input_source_refs,input_digest,engine_ref,output_refs,output_digest,qa_status)
                        VALUES(%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,'PASS') RETURNING id""",
                        (b["brand_code"],"P5-CI-"+revision+"-"+channel,b["mode"],b["state"],Jsonb(b["version_refs"]),digest,Jsonb([{"scope":"SYNTHETIC_CI","channel":channel}]),hashlib.sha256(HTML_OUT[name].read_bytes()).hexdigest(),"P5_RESOLVER_RENDERER_QA_SYNTHETIC",Jsonb([{"name":OUTPUTS[name].name,"scope":"SYNTHETIC_CI"}]),render["png_sha256"]))
                        receipt_rows.append({"channel":channel,"receipt_id":cur.fetchone()[0],"sha256":render["png_sha256"],"status":"PASS","asset_scope":"SYNTHETIC_CI"})
                    cur.execute("SELECT count(*),count(DISTINCT request_ref) FROM visual.generation_receipts WHERE mode='EXPLORE' AND state='CANDIDATE' AND qa_status='PASS' AND dependency_digest=%s",(digest,))
                    require(cur.fetchone()==(4,4),"P5_RECEIPT_READBACK_MISMATCH")
                require(len(parent_rows)==len(rows)==4,"SALY_COMPOSITION_RECEIPTS_MISSING")
                require(parent_rows[0]["channel"]==rows[0]["channel"]=="MOBILE" and parent_rows[0]["sha256"]==rows[0]["sha256"],"SALY_MOBILE_BASELINE_DRIFT")
                require(all(a["channel"]==b["channel"] and a["sha256"]!=b["sha256"] for a,b in zip(parent_rows[1:],rows[1:])),"SALY_COMPOSITION_NOT_RENDERED")
                require(len(ui_rows)==4 and len(ui_checks)==4 and sum(x["viewports"] for x in ui_checks)==10 and sum(x["keyboard"] for x in ui_checks)==8 and len(ui_negatives)==6,"SALY_UI_RECEIPT_OR_BROWSER_COUNT_DRIFT")
                require(ui_rows[0]["sha256"]!=rows[0]["sha256"],"SALY_UI_MOBILE_NOT_RENDERED")
                require(history(cur)==before,"P5_HISTORICAL_MUTATION")
                cur.execute("SELECT count(*) FROM visual.standard_activations")
                require(cur.fetchone()[0]==0,"P5_ACTIVATION_FORBIDDEN")
            finally:
                cur.execute("ROLLBACK")
            cur.execute("SELECT to_regnamespace('saly'),to_regnamespace('visual'),to_regnamespace('extensions')")
            require(all(x is None for x in cur.fetchone()),"P5_ROLLBACK_RESIDUAL")
        # Emit only after every functional assertion, rollback and residual readback.
        # The existing Harness reader supplies the outer CI receipt envelope.
        payload={"status":"PASS","pg17":version,"sealed":6,"links":272,"orders":27,"receipts":rows,
                 "parent_version":"0.4.6","composition_version":"0.4.7","parent_receipts":parent_rows,
                 "operational_version":ui_contract["version"],"operational_receipts":ui_rows,"operational_browser_checks":ui_checks,"operational_negative_tests":ui_negatives,"browser_zoom_attested":False,
                 "rollback":"PASS","residual_rows":0,"harness":"NOT_ACCREDITED","asset_scope":"SYNTHETIC_CI",
                 "fixture_only":True,"effect_authority":False}
        if os.environ.get("GITHUB_ACTIONS")=="true":
            event=json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
            head=event.get("pull_request",{}).get("head",{}).get("sha")
            run_id=int(os.environ["GITHUB_RUN_ID"])
            run_attempt=int(os.environ["GITHUB_RUN_ATTEMPT"])
            require(isinstance(head,str) and re.fullmatch(r"[0-9a-f]{40}",head)
                    and run_id>0 and run_attempt>0,"P5_CI_RECEIPT_IDENTITY_INVALID")
            payload.update(head_sha=head,run_id=run_id,run_attempt=run_attempt)
        encoded=json.dumps(payload,sort_keys=True,ensure_ascii=False,separators=(",",":"))
        output=os.environ.get("P5_CI_RECEIPT_PATH")
        if output:
            require(os.environ.get("GITHUB_ACTIONS")=="true" and "head_sha" in payload,"P5_CI_ARTIFACT_IDENTITY_REQUIRED")
            Path(output).write_text(encoded+"\n",encoding="utf-8")
        print("LF_HARNESS_RECORDER_RECEIPT="+encoded,flush=True)

if __name__=="__main__":
    main()
