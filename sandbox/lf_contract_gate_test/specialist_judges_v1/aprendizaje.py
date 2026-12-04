"""Local candidate: prepare selective learning, never invoke official EKB writer.
Semantic classifications and verified evidence must come from governed adapters.
"""
from catalogo import digest, nonempty
from selector_v2 import require
from persistencia import verificar_record
import re

ROLES = {'PUNTUAL','MEJORA','RIESGO','ERROR_CONFIRMADO','FALSO_POSITIVO_CONFIRMADO'}
FIELDS = ('codigo','categoria','titulo','descripcion','causa_raiz','prevencion','validacion','severidad','lifecycle_phase','consumer_role','root_cause_family','detectability','source_context','source_ref','evidencia')

def plan_aprendizaje(record, clasificaciones, ekb_snapshot):
    r=verificar_record(record)
    # Snapshot and classification attestations are NOT authenticated here.
    require(isinstance(ekb_snapshot,dict),'EKB_SNAPSHOT')
    rows={(x['juez'],x['obligacion_id']):x for x in r['consolidado']['resultados'] if x['veredicto']!='PASS'}
    require(isinstance(clasificaciones,list),'EKB_CLASIFICACIONES')
    seen=set(); result=[]; occurrences=set()
    for c in clasificaciones:
        key=(c.get('juez'),c.get('obligacion_id'))
        require(key in rows and key not in seen,'EKB_HALLAZGO_NO_VINCULADO');seen.add(key)
        x=rows[key];kind=c.get('tipo');reason=c.get('motivo');important=c.get('relevante')
        require(kind in ROLES and nonempty(reason) and type(important) is bool,'EKB_CLASIFICACION_INVALIDA')
        item={'juez':key[0],'obligacion_id':key[1],'tipo':kind,'motivo':reason,'relevante':important,'decision':'SOLO_JUICIO','ejecutar':False}
        if kind=='RIESGO': item['decision']='VERIFICAR_HALLAZGO'
        if kind in ('ERROR_CONFIRMADO','FALSO_POSITIVO_CONFIRMADO') and important:
            # No missing-evidence or risk-only status can become confirmed by mere label.
            require(x['veredicto'] in ('FAIL','REVIEW') and bool(x['evidencias']),'EKB_ERROR_NO_SUSTENTADO')
            p=c.get('payload');require(isinstance(p,dict) and all(k in p for k in FIELDS),'EKB_PAYLOAD_INCOMPLETO')
            require(all(nonempty(p[k]) for k in FIELDS if k!='consumer_role') and isinstance(p['consumer_role'],list) and bool(p['consumer_role']) and all(nonempty(v) for v in p['consumer_role']),'EKB_PAYLOAD_INCOMPLETO')
            require(re.fullmatch(r'[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+',p['codigo']) is not None,'EKB_CODIGO_INVALIDO')
            require(p['severidad'].lower() in ('low','medium','high','critical') and p['root_cause_family'] in ('R1_NO_SABE','R2_NO_VE','R3_NO_PRIORIZA','R4_NO_CUESTIONA','R5_EROSION_PROCESO','UNCLASSIFIED_WITH_REASON') and p['detectability'] in ('LOUD_EARLY','LOUD_LATE','SILENT','PROCESS_DEPENDENT'),'EKB_ENUM_INVALIDO')
            require(p['source_ref'] in {e['ref'] for e in x['evidencias']},'EKB_EVIDENCIA_NO_VINCULADA')
            match=c.get('coincidencia');require(match in ('NUEVO','RECURRENCIA','INCIERTO'),'EKB_COINCIDENCIA_INVALIDA')
            if match=='INCIERTO': item['decision']='VERIFICAR_DUPLICIDAD'
            else:
                require((p['codigo'] in ekb_snapshot)==(match=='RECURRENCIA'),'EKB_COINCIDENCIA_CATALOGO')
                require(nonempty(c.get('fundamento_coincidencia')),'EKB_COINCIDENCIA_SIN_FUNDAMENTO')
                # Same candidate + pattern + evidence occurrence key, not a per-run count.
                occurrence=digest([r['consolidado']['negocio'],r['consolidado']['candidato_hash'],p['codigo'],sorted(e['hash'] for e in x['evidencias'])])
                item.update(decision='CANDIDATO_'+match, payload=p,fingerprint=occurrence,estado='PENDIENTE_AUTENTICACION_Y_RUTA_GOBERNADA')
                if occurrence in occurrences: item['decision']='DUPLICADO_EN_PLAN';item.pop('payload')
                occurrences.add(occurrence)
        result.append(item)
    require(seen==set(rows),'EKB_CLASIFICACION_INCOMPLETA')
    out={'schema_version':'LF_JUDGE_LEARNING_CANDIDATE_V2_3','record_hash':r['record_hash'],'run_id':r['run_id'],'snapshot_hash':digest(ekb_snapshot),'hallazgos':sorted(result,key=lambda i:(i['juez'],i['obligacion_id'])),'autoridad_ejecucion':False,'cierre_aprendizaje':'PENDIENTE_RUTA_GOBERNADA' if any(i['decision'].startswith('CANDIDATO_') or i['decision']=='VERIFICAR_DUPLICIDAD' for i in result) else ('VERIFICACION_PENDIENTE' if any(i['decision']=='VERIFICAR_HALLAZGO' for i in result) else 'SIN_CANDIDATOS_EKB')}
    out['plan_hash']=digest(out);return out
