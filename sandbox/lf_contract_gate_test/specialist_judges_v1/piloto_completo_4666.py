"""Recalibración real, RAW de GPT de este chat; no invocación independiente."""
import json,copy
from pathlib import Path
from pilotos_reales import CAT,SOURCE,C,ROWS
from aplicabilidad import preparar_etapas
from seleccion_completa import preparar,preparar_paquete
from catalogo import digest
BASE=Path(__file__).parent
old=json.loads((BASE/'piloto_4666.json').read_text());ctx=copy.deepcopy(old['contexto']);ref=ctx['alcance_ref']
# Anclas de alcance expresas del PR, no inventario previo de criterios.
explicit=[('ALCANCE','Una fila local SALY, módulo MOTOR_ABONOS bajo ADELANTO'),('COLISION','Rechazar colisión incompatible y preservar unicidad'),('PADRE','Validar padre ADELANTO AMBITO'),('DOMINIO','MODULO sin pantalla_id'),('REPLAY','PASE/PG17 sobre cambio exacto y readback')]
ctx['obligaciones']=[{'id':i,'descripcion':d,'fuente_ref':ref,'etapas':['CONSTRUCCION'],'exigible_ahora':True,'aplicabilidad':'APLICA','motivo':'Control expresado en alcance y SQL del PR','activador':'Inserción única autorizada','evidencia_requerida':['FUENTE_PR']} for i,d in explicit]
anchors={'DAT-D01.01':['ALCANCE'],'DAT-I01.01':['COLISION'],'DAT-I01.02':['PADRE'],'DAT-I01.03':['DOMINIO'],'DAT-D01.04':['REPLAY']}
stage=json.dumps({'schema_version':'LF_JUDGE_STAGE_RESULT_V2','request_hash':preparar_etapas(ctx)['request_hash'],'etapas':['CONSTRUCCION'],'motivo':'Evaluar la migración de una fila, no diseñar ni operar el Motor de Abonos.'},ensure_ascii=False)
req=preparar(ctx,stage,CAT,C,SOURCE,anchors)
# Juicio de aplicabilidad del modelo sobre TODAS las filas, sin usar la selección antigua como filtro.
active={
'M01.03':('Reutilización de la jerarquía local y del concepto módulo','Se agrega un concepto a estructura existente','SQL','CATALOGO'),
'M01.04':('Representación MODULO, padre y ausencia de pantalla','Valores concretos de nueva fila','SQL','CATALOGO'),
'M01.08':('Proporcionalidad de una fila sin tablas nuevas','La decisión de implementación debe ser suficiente para registrar el módulo','SQL','ALCANCE'),
'M01.09':('Autoridad del identificador y su ámbito local','La nota no convierte el nodo en definición normativa de los procesos futuros','SQL','ALCANCE'),
'I01.01':('Unicidad del código y rechazo de colisión incompatible','Inserción por clave estable','SQL','CATALOGO','READBACK'),
'I01.02':('Validez del padre local','Se crea una relación padre-hijo','SQL','CATALOGO','READBACK'),
'I01.03':('Dominio y nulabilidad de la fila','MODULO exige ausencia de pantalla_id','SQL','CATALOGO','READBACK'),
'I01.04':('Invariante de niveles para el nuevo vínculo','Módulo bajo ámbito y coherencia con raíz','SQL','CATALOGO','READBACK'),
'I01.05':('Atomicidad de precondición, inserción y readback','La migración es indivisible; compartir evidencia con D01.05','SQL','PRUEBA_FALLO'),
'I01.06':('Protección heredada del vínculo ante cambios del padre','La nueva fila introduce una dependencia aunque no cambie el trigger','CATALOGO','SQL'),
'S01.01':('Límite SALY del cambio y ausencia de acceso a datos LF','Escritura localizada; no recertificar RLS preexistente','SQL','ALCANCE'),
'S01.05':('Separación de ejecución del cambio y autorización','El PR exige Merge Train; no certificar BYPASSRLS global','PR','RECIBO_TRAIN'),
'V01.03':('Registro de identidad sin activar desembolsos','El alcance explícitamente no implementa ni ejecuta el motor','ALCANCE','SQL'),
'V01.05':('Origen, motivo y trazabilidad del cambio conforme a su contrato','PR, referencia funcional y evidencia Train; no exigir columna actor nueva','PR','RECIBO_TRAIN','READBACK'),
'C01.02':('Unicidad y conflicto de alta de un mismo código','PK y ON CONFLICT; distinguir duplicado compatible de incompatible, comprobar autoridad serializada antes de exigir dos sesiones','SQL','CATALOGO','EVIDENCIA_SERIALIZACION_O_CONFLICTO'),
'C01.05':('Reintento de la misma inserción sin duplicar efectos','ON CONFLICT y readback; prueba de reejecución, no carga concurrente arbitraria','SQL','PRUEBA_REINTENTO'),
'A01.01':('Dependencias obligatorias locales del módulo','SQL y FK apuntan a SALY, no a LF','SQL','CATALOGO'),
'A01.06':('Actualización de un dato de SALY sin modificar LF','La fila es específica de instancia, no cambio de definición espejo','SQL','DIFF'),
'D01.01':('Alcance autorizado y consumidores directamente afectados','Solo un nodo y su manifiesto; no inventar inventario de consumidores','DIFF','ALCANCE'),
'D01.02':('Regresión de consumidores existentes del núcleo','Una inserción puede afectar navegación y selectores existentes','CI','CONTRATO_AFECTADO'),
'D01.04':('Replay exacto en motor compatible','PG17 histórico vinculado al SHA y migración','CI','SQL'),
'D01.05':('Rollback ante error de esta inserción','Compartir prueba inducida con I01.05; no confundir con borrado post-commit','SQL','PRUEBA_FALLO'),
'D01.06':('Impacto de la escritura única en despliegue autorizado','No DDL ni carga; limitar análisis al lock y alcance del cambio','SQL','ALCANCE'),
}
# Exclusiones no equivalen a PASS; las exigencias futuras son condicionales.
future={
'M01.07':('INTEGRACION','Evolución al incorporar definiciones físicas de procesos','Cuando se presente diseño de procesos e integración con el módulo'),
'C01.03':('INTEGRACION','Cambios simultáneos de estado o dependencias por consumidores','Cuando se introduzcan escritores o transiciones operativas'),
'C01.04':('INTEGRACION','Orden de bloqueos entre operaciones nuevas','Cuando existan nuevas rutas de escritura competidoras'),
'C01.06':('OPERACION','Aislamiento y esperas de operación real','Cuando existan consumidores operativos y requisitos de aislamiento'),
'P01.01':('INTEGRACION','Consultas de navegación del módulo','Cuando se incorporen nuevas consultas/consumidores'),
'P01.02':('INTEGRACION','Planes de las nuevas consultas','Cuando se incorporen patrones de acceso nuevos'),
'P01.03':('OPERACION','Crecimiento de la jerarquía usada por procesos','Cuando haya volumen previsto y recorrido operativo'),
'P01.05':('INTEGRACION','Transferencias y consultas repetidas de nuevos consumidores','Cuando existan consumidores y trazas de acceso'),
'P01.06':('OPERACION','Presupuesto de operación y mediciones representativas','Cuando se defina carga y requisito operativo'),
}
exclude={
'M01.01':'No crea entidades físicas; el uso del módulo existente se evalúa en M01.03.',
'M01.02':'No cambia atributos, claves ni dependencias funcionales.',
'M01.05':'No cambia el modelo de cardinalidad; el vínculo concreto se revisa en I01.02/I01.04.',
'M01.06':'No introduce definición versionada, estado operativo ni evidencia como entidades nuevas.',
'M01.10':'No hay alternativa arquitectónica material pendiente para una fila autorizada; proporcionalidad en M01.08.',
'S01.02':'No cambia GRANT, REVOKE ni funciones; autoridad de la migración se evalúa en S01.05.',
'S01.03':'No altera ni introduce RLS; no es recertificación del esquema preexistente.',
'S01.04':'No introduce RPC, vista, exportación ni ruta indirecta; trigger heredado de integridad se verifica en I01.06.',
'S01.06':'No incorpora datos personales, secretos ni financieros; es metadato de módulo.',
'V01.01':'No crea versiones; unicidad de identidad se evalúa en I01.01.',
'V01.02':'No modifica historial ni versiones selladas.',
'V01.04':'No añade referencias a versiones o consultas temporales.',
'V01.06':'No modifica ciclo de corrección/retiro; rollback del cambio se evalúa en D01.05.',
'C01.01':'No actualiza filas existentes; conflicto de altas se evalúa en C01.02.',
'P01.04':'No crea índices, derivados ni triggers; costo de la inserción única se trata en D01.06.',
'A01.02':'No modifica definiciones espejo; dato específico SALY autorizado.',
'A01.03':'No introduce motor reusable ni parámetros de producto; identificador de registro es dato SALY.',
'A01.04':'No cambia instalador ni esquema; replay de la migración en D01.04 y dependencia local en A01.01.',
'A01.05':'No transfiere ni restaura datos.',
'D01.03':'No hay transformación de datos existentes; alcance y regresión en D01.01/D01.02.',
}
# Compartir evidencia entre criterios, no sumar dos ejecuciones.
assert len(set(active)|set(future)|set(exclude))==52, (len(active),len(future),len(exclude))
assert not (set(active)&set(future) or set(active)&set(exclude) or set(future)&set(exclude))
decisions=[]
for code in ROWS:
 k=code[4:];
 if k in active:
  facet,reason,*ev=active[k]; f={'id':'ACTUAL','estado':'APLICA','etapa':'CONSTRUCCION','faceta':facet,'motivo':reason,'activador':'Alcance actual del PR #4666','evidencia_requerida':ev}
 elif k in future:
  etapa,facet,trigger=future[k]; f={'id':'FUTURA','estado':'DIFERIDA','etapa':etapa,'faceta':facet,'motivo':'No existe esa modificación o consumidor en este alcance; comprobar si se activa en la etapa posterior','activador':trigger,'evidencia_requerida':['ALCANCE_FUTURO','EVIDENCIA_APLICABLE']}
 else:
  f={'id':'EXCLUIDA','estado':'NO_APLICA','etapa':'CONSTRUCCION','faceta':ROWS[code]['criterio'],'motivo':exclude[k],'activador':'No cambia el objeto o mecanismo descrito','evidencia_requerida':[]}
 decisions.append({'criterio':code,'facetas':[f]})
raw=json.dumps({'schema_version':'LF_JUDGE_FULL_RUBRIC_RESULT_CANDIDATE_V2_5','request_hash':req['request_hash'],'decisiones':decisions},ensure_ascii=False)
args=(req,raw,ctx,stage,CAT,C,SOURCE,anchors)
first=preparar_paquete(*args)
assign=first['selection_request']; j=req['juez'];
raw_assign=json.dumps({'schema_version':'LF_JUDGE_SELECTION_RESULT_V2','request_hash':assign['request_hash'],'asignaciones':[{'codigo':C,'version':j['version'],'descriptor_hash':j['descriptor_hash'],'cobertura':[{'obligacion_id':o['id'],'dimension':ROWS[o['id'].split('::')[0]]['dimension'],'senal':'Migración','motivo':'Faceta actual de la migración local SALY; especialidad de datos'} for o in assign['obligaciones']]}],'sin_cobertura':[]},ensure_ascii=False)
result=preparar_paquete(*args,raw_assign)
if __name__=='__main__':
 oldids={o['id'] for o in old['plan']['activas']}; newids={o['id'].split('::')[0] for o in result['plan']['activas']};
 out={'modo':'CURRENT_CONTEXT_REVIEW; catálogo candidato, no RUN oficial; selección semántica del mismo GPT, no independiente','ctx_base':ctx,'anclas':anchors,'raw_etapas':stage,'request':req,'raw_criterios':raw,'raw_asignacion':raw_assign,'resultado':result,'comparacion':{'anteriores':sorted(oldids),'actuales':sorted(newids),'agregados':sorted(newids-oldids),'retirados':sorted(oldids-newids)}}
 (BASE/'piloto_4666_v2_5.json').write_text(json.dumps(out,ensure_ascii=False,indent=2));print({k:len(result['plan'][k]) for k in ['activas','diferidas','excluidas','inciertas']});print(out['comparacion'])
