import copy,json,re,sys
from pathlib import Path
from saly_ingreso import canonical,digest,require,extract_sql,atomic_write,manifest
from compiler import import_metadata,historical_guards,normalize_pack,reduced_projection,read_generated_metadata
from batch_contract import compile_batch,HISTORICAL_CATALOG
from import_fixture import verify_bundle

def run(fixtures,out):
    out=Path(out);reports=[]
    for n,module,decs in [(4993,'ONBOARDING',['D-42']),(4994,'MOTOR_ABONOS',['D-43']),(4995,'TESORERIA',['D-42','D-43'])]:
        path=Path(fixtures)/f"pr{n}{'_canonical' if n==4995 else ''}.json";raw=path.read_bytes();data=json.loads(raw)
        if n==4995:
            require(digest(raw)=='4f0495cd6e0770a10cc5d9b0f40bdcb96d0e22eb86379ae6b60abda16cff5da6','SALY_HASH_MISMATCH','compact fixture')
            packs=copy.deepcopy(data['packs']);baseline_hash=data['baseline_sha'];pre=data['prelude'];cs=data['changeset'];src_v=None
        else:
            data=verify_bundle(raw);files={x['path']:x['content'] for x in data['files']};sql=next(v for k,v in files.items() if k.endswith('.sql'));src_v=json.loads(next(v for k,v in files.items() if '/nucleo_ci/' in k));cs=json.loads(next(v for k,v in files.items() if '/changesets/' in k));packs=[p['paquete'] for p in extract_sql(sql)];baseline_hash=digest(canonical(packs));pre=re.split(r'DO \$\w+\$\s*DECLARE packs jsonb',sql,maxsplit=1)[0]
            if n==4993:require([x['paquete'] for x in src_v['packs']]==packs,'SALY_DRYRUN_DIFFERENCE','ONB independent vectors')
            else:require(reduced_projection(packs)==[normalize_pack(x) for x in src_v['rules']],'SALY_DRYRUN_DIFFERENCE','MAB projection')
        rows=import_metadata(pre);g,post=historical_guards(n,packs)
        auth=[{'codigo':r['values']['codigo'],'tipo':r['values']['tipo'],'estado':'CERRADA' if r['values']['tipo']=='DECISION_DUENO' else 'SIN_PROBAR','decisiones':decs} for r in rows if r['table']=='nucleo_autoridades']
        mig=next(f['path'] for f in data['files'] if f['path'].endswith('.sql'));name=Path(mig).stem
        b={'schema_version':'1.0','producto':'SALY','modulo':module,'perfil':'PRODUCTO','fuente':{'documento_id':f'GITHUB_PR_{n}_HISTORICAL_ONLY','version':data['head'],'sha256':digest(raw)},'decisiones':decs,'autoridades':auth,'packs':[{'codigo':a['codigo'],'paquete':normalize_pack(a)} for a in packs],'metadata':rows,'preconditions':g,'postconditions':post,'parametros_existentes':{},'predecesoras':['lf_saly_motor_abonos_nodo_modulo_v1'] if n==4994 else [],'solution_ref':cs['solution_ref'],'migration_logical_name':name[15:],'migration_version':name[:14],'historical_only':True}
        # Persist structured input as an actual independent compiler input.
        dst=out/f'pr{n}'/'canonical_input.json';atomic_write(dst,canonical(b));loaded=json.loads(dst.read_bytes());outputs,tag=compile_batch(loaded,HISTORICAL_CATALOG)
        sql=next(v for k,v in outputs.items() if k.endswith('.sql')).decode();regenerated=[p['paquete'] for p in json.loads(sql.split('$'+tag+'$')[1])];vectors=json.loads(next(v for k,v in outputs.items() if '/nucleo_ci/' in k));require(digest(canonical(regenerated))==digest(canonical([x['paquete'] for x in vectors['packs']]))==baseline_hash,'SALY_DRYRUN_DIFFERENCE','canonical pack mismatch')
        require(read_generated_metadata(sql)==rows,'SALY_DRYRUN_DIFFERENCE','generated INSERT rows differ')
        require(vectors['metadata']==rows and vectors['preconditions']==g and vectors['postconditions']==post,'SALY_DRYRUN_DIFFERENCE','typed metadata/guard mismatch')
        if n==4994:require(vectors['rules']==[normalize_pack(x) for x in src_v['rules']],'SALY_DRYRUN_DIFFERENCE','reduced projection mismatch')
        # Parse generated typed INSERT values by a separate readback of the structured vector artifact.
        # SQL execution equivalence remains unproven until real PG17 replay.
        require(json.loads(next(v for k,v in outputs.items() if '/changesets/' in k))==cs,'SALY_CHANGESET_INVALID','changeset differs')
        artifacts=[]
        for p,v in outputs.items():atomic_write(out/f'pr{n}'/p,v);artifacts.append({'path':p,**manifest(v,1)})
        again,_=compile_batch(loaded,HISTORICAL_CATALOG);require(again==outputs,'SALY_DRYRUN_DIFFERENCE','non deterministic')
        reports.append({'pr':n,'head':data['head'],'packages':len(packs),'vectors':sum(len(a['pruebas']) for a in packs),'revisions':sum(a['tipo']=='REVISION' for a in packs),'metadata_rows':len(rows),'metadata_sql_readback_rows':len(read_generated_metadata(sql)),'typed_preconditions':len(g),'typed_postconditions':len(post),'legacy_motor_projection':len(vectors.get('rules',[])),'null_hashes_normalized':sum(x.get('tipo')=='NUEVA' and 'hash_anterior' in x and x['hash_anterior'] is None for x in (src_v['rules'] if n==4994 else [])),'canonical_hash':baseline_hash,'source_sha256':digest(raw),'semantic_diffs':0,'remote_writes':0,'artifacts':artifacts,'reproducible':True,'pg17':'NOT_RUN','pase':'NOT_RUN'})
    return {'reports':reports,'totals':{k:sum(r[k] for r in reports) for k in ('packages','vectors','revisions','metadata_rows','metadata_sql_readback_rows','typed_preconditions','typed_postconditions','legacy_motor_projection','semantic_diffs','remote_writes')},'status':'LOCAL_COMPILER_REGRESSION_ONLY'}
if __name__=='__main__':
    import argparse
    parser=argparse.ArgumentParser();parser.add_argument('--fixtures',type=Path,default=Path(__file__).resolve().parent/'fixtures');parser.add_argument('--out',type=Path,required=True);args=parser.parse_args();print(json.dumps(run(args.fixtures,args.out),ensure_ascii=False,indent=2))
