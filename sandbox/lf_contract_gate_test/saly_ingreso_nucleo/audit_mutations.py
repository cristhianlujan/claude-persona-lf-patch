"""Mutations of six newly enforced guards. No native execution claimed."""
import json,shutil,subprocess,sys,tempfile
from pathlib import Path
from mutation_suite import mutate
ROOT=Path(__file__).resolve().parent
CASES=[('judge_handoff.py','validate_readback','candidate ficha/vector content differs from official readback','test_exact_candidate_content'),('judge_handoff.py','registration_payload','receipt execution/producer/context drift','test_run_mismatch'),('judge_handoff.py','registration_payload','official candidate changed after judge','test_source_changed_after_call'),('judge_handoff.py','registration_payload','material evaluation failure cannot be normalized to pass','test_material_eval_invalid'),('judge_handoff.py','registration_payload','Fase 1/3 certification does not grant promotion','test_authority_overreach'),('saly_ingreso.py','eval_ast','relative parameter shape','test_eval_relative_shape')]
results=[]
for file,fn,guard,test in CASES:
    with tempfile.TemporaryDirectory() as d:
        p=Path(d)
        for f in ROOT.glob('*.py'):shutil.copy2(f,p/f.name)
        shutil.copytree(ROOT/'canonical_inputs',p/'canonical_inputs')
        (p/file).write_text(mutate((ROOT/file).read_text(),(fn,guard)))
        r=subprocess.run([sys.executable,'-m','unittest','test_audit_prevention.Prevention.'+test],cwd=p,capture_output=True,text=True,timeout=30)
        log=r.stdout+r.stderr;killed=r.returncode==1 and 'AssertionError: GateError not raised' in log and 'FAILED (failures=1)' in log and 'ERROR:' not in log
        results.append(dict(file=file,function=fn,guard=guard,test=test,killed_by_expected_assertion=killed,returncode=r.returncode,log=log))
print(json.dumps({'scope':'LOCAL_GUARDS_ONLY','total':len(results),'killed':sum(r['killed_by_expected_assertion'] for r in results),'results':results},indent=2));sys.exit(0 if all(r['killed_by_expected_assertion'] for r in results) else 1)
