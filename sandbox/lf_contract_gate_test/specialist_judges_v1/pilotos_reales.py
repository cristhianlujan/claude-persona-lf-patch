"""Ensayos de preparación con fuentes PR leídas en este turno.
RAW elaborados por GPT de este chat, no invocación aislada ni medición ciega.
Registro local de catálogo usa estado VIGENTE solo como fixture de contrato, no como autoridad real.
"""
import json,hashlib,copy
from pathlib import Path
from catalogo import catalogo,digest
from aplicabilidad import preparar_etapas,planificar
from selector_v2 import preparar,validar
from proyeccion import indexar,proyectar,DIM
BASE=Path(__file__).parent
SOURCE=(BASE/'fuentes/rubrica_y_piloto_v1_5.md').read_bytes(); H=hashlib.sha256(SOURCE).hexdigest(); ROWS=indexar(SOURCE); assert len(ROWS)==52
REF='local-candidate:rubrica_v1_5:sha256:'+H
C='JUEZ_DATOS'; descriptor={'schema_version':'LF_JUDGE_DESCRIPTOR_V1','proposito':'Evaluar soluciones de datos, integridad, seguridad y ciclo de vida','especialidad':'DATOS','activacion':['DDL','Persistencia','Migración','Concurrencia'],'exclusion':['Diseño visual','Semántica de reglas','Recorrido funcional sin impacto de datos'],'dimensiones':list(DIM.values()),'evidencia_requerida':['Evidencia por obligación activa']}
REG={'codigo':C,'version':1,'tipo':'ESPECIALIZADO','estado':'VIGENTE','descriptor':descriptor,'descriptor_hash':digest(descriptor),'fuente_ref':REF,'fuente_revision':'1.5','fuente_hash':H}
CAT=catalogo([REG],{REF:{'revision':'1.5','hash':H,'vigente':True,'contrato_disponible':True}})
SOURCES={C:SOURCE}
PR={
5064:{'head':'8b0fee9269eb0cf69ed091fbbd468f987e209a70','blob':'e159bbdee96a741218da20324ba39c9a95f5e661','path':'supabase/migrations/20261204160000_lf_gobierno_procesos_espejo_lote1_v1.sql','alcance':'DDL aditivo de seis tablas por instancia, versión, RLS, paridad; sin consumidores ni escritores operativos; no publicado','negocio':'LF_SALY'},
4606:{'head':'0640356079d611cf85c6f24fb63a42f61d98bd39','blob':'a9d7d72083a5bde989f6e8277ea3ffa8cd44e4b3','path':'sandbox/lf_contract_gate_test/nucleo_ci/procesos_saly/base_candidata.sql','alcance':'v3 de candidato existente: numeración automática, TRUNCATE y pruebas concurrentes en laboratorio; sin migración ni consumidores','negocio':'SALY'},
4666:{'head':'b9a5f9bed8fff5ca4575d66a48f29d8d1c9e650b','blob':'875cd36f2d3aefe8a59d7aa962550fbf94742e48','path':'supabase/migrations/20261123175500_lf_saly_motor_abonos_nodo_modulo_v1.sql','alcance':'Una fila MOTOR_ABONOS MODULO bajo ADELANTO; precondición, colisión, inserción idempotente y readback; sin tablas nuevas ni reglas nuevas','negocio':'SALY'}}

def stage_rows(id,required):
    ref=f'github:PR{id}@{PR[id]["head"]}'
    return [{'id':p,'descripcion':desc,'estado':'REQUERIDA' if p in required else ('PERMITIDA' if p=='DISENO' else 'POSTERIOR'),'fuente_ref':ref} for p,desc in [('DISENO','Modelo y decisión arquitectónica'),('CONSTRUCCION','Implementación técnica del cambio'),('INTEGRACION','Consumidores y puertas de ejecución'),('OPERACION','Uso y carga reales')]]

def obligation(cid,phase,reason,ev,active=True,oid=None):
    return {'id':oid or cid,'descripcion':ROWS[cid]['criterio']+' — '+reason,'fuente_ref':REF+'#'+cid,'etapas':[phase],'exigible_ahora':active,'aplicabilidad':'APLICA' if active else 'INCIERTA','motivo':reason,'activador':reason if not active else 'Alcance actual del candidato','evidencia_requerida':ev}

def make_ctx(id):
    p=PR[id];ctx={'negocio':p['negocio'],'candidato':{'ref':f'github:PR{id}',**p},'alcance_ref':f'github:PR{id}@{p["head"]}','etapas':stage_rows(id,['DISENO','CONSTRUCCION'] if id==5064 else ['CONSTRUCCION']),'obligaciones':[]}
    bind={}
    if id==5064:
        original=json.loads((BASE/'contexto_piloto_v2.json').read_text())
        for o in original['obligaciones']:
            cid=o['id']; active=o['exigible_ahora']; reason=o['motivo'] if not active else 'Evaluar únicamente el modelo/DDL y los controles introducidos por el PR; no exigir consumidores futuros.'
            ctx['obligaciones'].append(obligation(cid,o['etapas'][0],reason,['MODELO_DDL'] if o['etapas'][0]=='DISENO' else ['EVIDENCIA_CRITERIO'],active))
        # No diferir un criterio entero si tiene faceta actual. Reusar la evidencia de controles existentes.
        mixed={
            'DAT-S01.01':('Denegación y aislamiento de los accesos hoy existentes; no exigir matriz de operadores futuros.',['ACL_RLS']),
            'DAT-V01.05':('Existencia y conservación estructural de actor, origen, motivo; no exigir autenticación futura.',['MODELO_DDL']),
            'DAT-P01.03':('Complejidad de las consultas de sellado existentes; no exigir volumen productivo desconocido.',['PLAN_CONSULTA']),
            'DAT-P01.04':('Costo estructural de índices y triggers actuales; no exigir benchmark de escritores futuros.',['PLAN_CONSULTA']),
            'DAT-A01.06':('Diseño de autonomía actual y dependencia del instalador; no exigir actualización operativa futura.',['DEPENDENCIAS_INSTALACION'])}
        for cid,(reason,ev) in mixed.items():ctx['obligaciones'].append(obligation(cid,'CONSTRUCCION',reason,ev,True,cid+'::ACTUAL'))
    else:
        items={4606:{'DAT-V01.01':'Numeración automática de versiones','DAT-V01.02':'Protección de historia frente a TRUNCATE','DAT-C01.02':'Altas concurrentes de versiones','DAT-C01.03':'Sellado frente a edición concurrente','DAT-C01.04':'Orden de bloqueos en estas operaciones','DAT-C01.06':'Progreso y resolución de conflictos en laboratorio','DAT-D01.02':'Regresión de los controles modificados','DAT-D01.04':'Replay exacto del candidato en PG17 aislado'},4666:{'DAT-M01.03':'Reusar jerarquía de nodos existente, sin crear otra','DAT-I01.01':'Colisión y unicidad de código del nodo','DAT-I01.02':'Referencia válida a ADELANTO','DAT-I01.04':'Nivel y padre conformes al alcance','DAT-I01.05':'Atomicidad e idempotencia de la inserción','DAT-D01.01':'Diff acotado a una fila','DAT-D01.02':'Regresión del núcleo','DAT-D01.03':'Preservación de nodos y reglas existentes','DAT-D01.04':'Replay exacto de la inserción en PG17','DAT-D01.05':'Rollback del cambio ante fallo','DAT-C01.05':'Reejecución idempotente de la inserción'}}[id]
        for cid,reason in items.items():ctx['obligaciones'].append(obligation(cid,'CONSTRUCCION',reason,['EVIDENCIA_CRITERIO']))
    for o in ctx['obligaciones']:
        cid=o['id'].split('::')[0];bind[o['id']]={'juez':C,'criterio_id':cid,'faceta':o['descripcion'],'fuente_ref':o['fuente_ref']}
    return ctx,bind

def run(id):
    ctx,bindings=make_ctx(id);rq=preparar_etapas(ctx)
    # Decisión de selección contextual GPT, separada del juicio, sin invocación independiente.
    stages=['DISENO','CONSTRUCCION'] if id==5064 else ['CONSTRUCCION']
    reason={5064:'Se construye modelo nuevo y su DDL; no hay integración ni operación habilitada.',4606:'Cambio de controles y QA de candidato existente; no rediseñar ni desplegar.',4666:'Inserción acotada de un nodo sobre esquema existente; no evaluar motor ni arquitectura completa.'}[id]
    raw_stage=json.dumps({'schema_version':'LF_JUDGE_STAGE_RESULT_V2','request_hash':rq['request_hash'],'etapas':stages,'motivo':reason},ensure_ascii=False)
    plan=planificar(ctx,raw_stage);req=preparar(ctx,raw_stage,CAT)
    coverage=[]
    for o in plan['activas']:
        cid=bindings[o['id']]['criterio_id'];coverage.append({'obligacion_id':o['id'],'dimension':ROWS[cid]['dimension'],'senal':'DDL' if id==5064 else ('Concurrencia' if id==4606 else 'Migración'),'motivo':'Pertenece al alcance de datos y a la dimensión de su criterio fuente.'})
    raw_sel=json.dumps({'schema_version':'LF_JUDGE_SELECTION_RESULT_V2','request_hash':req['request_hash'],'asignaciones':[{'codigo':C,'version':REG['version'],'descriptor_hash':REG['descriptor_hash'],'cobertura':coverage}],'sin_cobertura':[]},ensure_ascii=False)
    sel=validar(req,raw_sel,ctx,raw_stage,CAT);active={o['id'] for o in plan['activas']};b={k:v for k,v in bindings.items() if k in active};proj=proyectar(req,raw_sel,ctx,raw_stage,CAT,SOURCES,b)
    assert len(proj[0]['criterios'])==len(active)
    assert {x['obligacion_id'] for x in proj[0]['criterios']}==active
    return {'modo':'PILOTO_LOCAL_CON_CATALOGO_FIXTURE_SIN_AUTORIDAD','contexto':ctx,'stage_request':rq,'raw_etapas':raw_stage,'plan':plan,'selection_request':req,'raw_selection':raw_sel,'selection':sel,'bindings':b,'proyeccion':proj,'fuera_inventario_acotado':sorted(set(ROWS)-{x['criterio_id'] for x in bindings.values()})}

if __name__=='__main__':
    for id in PR:
        r=run(id);(BASE/f'piloto_{id}.json').write_text(json.dumps(r,ensure_ascii=False,indent=2)+'\n')
        p=r['plan'];print(id,'etapas',p['etapas'],'activas',len(p['activas']),'diferidas',len(p['diferidas']),'fuera inventario acotado',len(r['fuera_inventario_acotado']),'jueces',len(r['proyeccion']),'hash',p['plan_hash'])
