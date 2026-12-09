from pathlib import Path
import tempfile, subprocess, sys, json, hashlib, time
HERE=Path(__file__).parent
fixture=json.loads((HERE/'fixture.json').read_text());commit=fixture['binding']['commit_sha']
with tempfile.TemporaryDirectory(prefix='lf-g08-construction-') as td:
 p=Path(td);s=p/'profiles'/'diagnostic_fixture'/'SKILL.md';s.parent.mkdir(parents=True);s.write_text(fixture['files']['SKILL.md']);literal=fixture['files']['SKILL.md'].strip()
 desc=p/'descriptor.json';out=p/'descriptor.sql';badout=p/'bad.sql'
 desc.write_text(json.dumps({'schema_version':'LF_PROFILE_SELECTION_DESCRIPTOR_V1','description':literal,'selection_evidence':[{'value':literal}]}))
 cmd=[sys.executable,str(HERE/'gen_selector_descriptor_resync.py'),'--profile-code','PERFIL-DIAGNOSTIC-FIXTURE','--skill-md',str(s),'--descriptor-json',str(desc),'--source-commit',commit,'--repo','fixture/diagnostic','--tag','DIAGNOSTIC-ONLY']
 start=time.perf_counter_ns();a=subprocess.run(cmd+['--out',str(out)],capture_output=True,text=True);ms=(time.perf_counter_ns()-start)/1e6
 assert a.returncode==0,a.stderr;result=json.loads(a.stdout);sql=out.read_text();assert result['blob_sha']==fixture['entries']['SKILL.md'];guards=['SELECTOR_RESYNC_PRESTATE_DRIFT','SELECTOR_RESYNC_SOURCE_SHA_MISMATCH','SELECTOR_RESYNC_FAILED','SELECTOR_RESYNC_TARGET_NOT_CURRENT'];assert all(g in sql for g in guards)
 desc.write_text(json.dumps({'schema_version':'LF_PROFILE_SELECTION_DESCRIPTOR_V1','description':'Fabricated evidence not in skill','selection_evidence':[{'value':literal}]}));bad=subprocess.run(cmd+['--out',str(badout)],capture_output=True,text=True);assert bad.returncode==3 and not badout.exists()
 (HERE/'generated_descriptor_DIAGNOSTIC_ONLY.sql.txt').write_text(sql)
 evidence={'status':'GENERATED_NOT_APPLIED','source_blob':'02f19cf1cafa7620636bcf1bc9bf302b82f553e6','target_profile':'PERFIL-DIAGNOSTIC-FIXTURE','source_fixture_commit':commit,'skill_blob':result['blob_sha'],'generated_sql_sha256':hashlib.sha256(sql.encode()).hexdigest(),'generated_sql_bytes':len(sql.encode()),'elapsed_ms':round(ms,3),'guards_present':guards,'negative':{'returncode':bad.returncode,'result':json.loads(bad.stdout),'artifact_written':badout.exists()},'db_calls':0,'authority':'NONE','limitation':'literal evidence and emitted guard text only; SQL not executed, not actual descriptor publication, no baseline time'}
 (HERE/'constructive_result.json').write_text(json.dumps(evidence,indent=2));print(json.dumps(evidence,indent=2))
