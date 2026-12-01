"""Disable the exact local guard and accept only the expected failed assertion.
These mutations exercise local guard primitives, not the live Train/PG17.
"""
import ast, json, os, shutil, subprocess, sys, tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parent
TARGETS=[('validate_pack','required value empty'),('integrity','bytes, SHA-256 or count'),('source_gate','official source identity/version/hash changed'),('resolve_predecessor','SALY_REPLAY_MISSING',1),('changeset_gate','missing/extra/incorrect classification'),('validate_pack','SALY_CASE_INVALID',0),('head_gate','integrate main, no force push, recertify'),('retry_gate','retry budget exhausted'),('train_gate','active Train or pending ready-to-merge'),('evidence_gate','PR/exact-head checks/merge/readback required'),('judge_gate','separate native call not evidenced'),('skill_gate','installation/load not demonstrated'),('checkpoint','same task, different input'),('retry_gate','retry budget exhausted')]
def mutate(src,target):
    f=next(n for n in ast.parse(src).body if isinstance(n,ast.FunctionDef) and n.name==target[0]);hits=[n for n in ast.walk(f) if isinstance(n,ast.Call) and isinstance(n.func,ast.Name) and n.func.id=='require' and any(isinstance(x,ast.Constant) and x.value==target[1] for x in n.args[1:])];hits=sorted(hits,key=lambda n:(n.lineno,n.col_offset));idx=target[2] if len(target)>2 else 0;n=hits[idx].args[0];lines=src.encode().splitlines(keepends=True);start=sum(map(len,lines[:n.lineno-1]))+n.col_offset;end=sum(map(len,lines[:n.end_lineno-1]))+n.end_col_offset;raw=src.encode();return (raw[:start]+b'True'+raw[end:]).decode()

def main():
    source=(ROOT/'saly_ingreso.py').read_text();results=[]
    for i,target in enumerate(TARGETS,1):
        name=f'test_canonical_publication.MutationTarget.test_{i:02}'
        with tempfile.TemporaryDirectory() as d:
            p=Path(d);[shutil.copy2(ROOT/x,p/x) for x in ('saly_ingreso.py','compiler.py','batch_contract.py','publish.py','canonical_regression.py','import_fixture.py','test_canonical_publication.py')];shutil.copytree(ROOT/'canonical_inputs',p/'canonical_inputs')
            (p/'saly_ingreso.py').write_text(mutate(source,target));r=subprocess.run([sys.executable,'-m','unittest',name],cwd=p,capture_output=True,text=True,timeout=30);log=r.stdout+r.stderr
            killed=r.returncode==1 and 'AssertionError: GateError not raised' in log and 'FAILED (failures=1)' in log and 'ERROR:' not in log
            results.append({'requirement':i,'function':target[0],'target':target[1],'test':name,'killed_by_expected_assertion':killed,'returncode':r.returncode,'log':log})
    print(json.dumps({'killed':sum(x['killed_by_expected_assertion'] for x in results),'total':len(results),'scope':'LOCAL_PRIMITIVES_ONLY','results':results},indent=2));return 0 if all(x['killed_by_expected_assertion'] for x in results) else 1
if __name__=='__main__':sys.exit(main())
