"""Replay documental de alcance, NO nuevo juicio, NO readback del PR.
Usa propuesta de pertinencia histórica; el mapeo es candidato, no autoridad oficial.
"""
import json,re,hashlib
from pathlib import Path
from aplicabilidad import preparar_etapas,planificar
from catalogo import digest
BASE=Path(__file__).parent
r=BASE/'fuentes'/'rubrica_y_piloto_v1_5.md'
j=BASE/'fuentes'/'juicio_integral_PR5064_v1_5.md'
v=BASE/'fuentes'/'revision_pertinencia_juicio_PR5064.md'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
rows={}
for l in j.read_text().splitlines():
    if re.match(r'^\| DAT-[A-Z]01\.\d\d \|',l):
        a=[x.strip() for x in l.strip('|').split('|')];rows[a[0]]=a
assert len(rows)==52
future={
'DAT-S01.01':('INTEGRACION','Antes de habilitar roles y puertas por negocio'),
'DAT-S01.06':('INTEGRACION','Antes de cargar datos reales o exponer trazas'),
'DAT-V01.05':('INTEGRACION','Al definir contrato de escritura y auditoría autenticada'),
'DAT-P01.03':('OPERACION','Cuando exista volumen representativo; complejidad estructural sigue en P01.02'),
'DAT-P01.04':('OPERACION','Cuando existan volumen y consumidores definidos'),
'DAT-A01.05':('OPERACION','Antes de certificar portabilidad integral'),
'DAT-A01.06':('OPERACION','Al existir una actualización independiente real'),
'DAT-C01.05':('INTEGRACION','Al incorporar ruta de escritura con reintentos'),
'DAT-P01.05':('INTEGRACION','Al integrar consultas de servicio'),
'DAT-P01.06':('OPERACION','Al definir volumen y presupuesto operacional'),
}
# Las 7 propuestas POSTERIOR + 3 N/A de la etapa histórica se conservan como futuras,
# no se declaran inaplicables para toda la vida del sistema.
assert len(future)==10 and set(future)<=set(rows)
assert all(rows[k][2]=='N/A' for k in ['DAT-C01.05','DAT-P01.05','DAT-P01.06'])
ctx={'negocio':'LF_SALY_PILOTO_DOCUMENTAL','candidato':{'ref':'github:PR5064','head_historico':'8b0fee9269eb0cf69ed091fbbd468f987e209a70','descripcion':'DDL aditivo de 12 tablas espejo, definiciones versionadas y QA. Sin escritores ni consumidores nuevos. No desplegado en el juicio histórico.','rubrica_sha256':sha(r),'juicio_sha256':sha(j)},'alcance_ref':'propuesta-local:revision-pertinencia:'+sha(v),'etapas':[],'obligaciones':[]}
for phase,state,desc in [('DISENO','REQUERIDA','Modelo, dependencias y alternativas materiales'),('CONSTRUCCION','REQUERIDA','DDL, integridad, RLS, versionado, concurrencia, consultas y autonomía actuales'),('INTEGRACION','POSTERIOR','Roles, puertas, contratos, consumidores y trazas futuros'),('OPERACION','POSTERIOR','Carga, recuperación y evolución con condiciones operativas definidas')]:
    ctx['etapas'].append({'id':phase,'estado':state,'descripcion':desc,'fuente_ref':ctx['alcance_ref']})
for k,a in rows.items():
    phase,trigger=future.get(k,('DISENO' if k.startswith('DAT-M') else 'CONSTRUCCION','Etapa actual del candidato'))
    # Evidencia granular propuesta para el replay del plan. No se certifica suficiencia de estos tipos.
    ev=['MODELO_DDL'] if phase=='DISENO' else ['EVIDENCIA_ESPECIFICA_DEL_CRITERIO']
    ctx['obligaciones'].append({'id':k,'descripcion':a[1],'fuente_ref':'rubrica:sha256:'+sha(r)+'#'+k,'etapas':[phase],'exigible_ahora':k not in future,'aplicabilidad':'INCIERTA' if k in future else 'APLICA','motivo':('Diferimiento candidato; '+trigger) if k in future else 'Evaluación estructural y técnica exigible en el alcance histórico','activador':trigger,'evidencia_requerida':ev})
req=preparar_etapas(ctx)
raw=json.dumps({'schema_version':'LF_JUDGE_STAGE_RESULT_V2','request_hash':req['request_hash'],'etapas':['DISENO','CONSTRUCCION'],'motivo':'Selección ilustrativa del mismo LLM a partir del alcance histórico, no invocación separada'},ensure_ascii=False)
p=planificar(ctx,raw)
assert len(p['activas'])==42 and len(p['diferidas'])==10 and not p['inciertas'] and not p['excluidas']
for name,obj in [('contexto_piloto',ctx),('solicitud_etapas',req),('respuesta_etapas',json.loads(raw)),('plan_piloto',p)]: (BASE/(name+'.json')).write_text(json.dumps(obj,ensure_ascii=False,indent=2)+'\n')
print('PILOTO_DOCUMENTAL 52/52 inventariados; 42 activos; 10 diferidos; 0 eliminados; sin nuevo juicio')
print('PLAN_HASH',p['plan_hash'])
