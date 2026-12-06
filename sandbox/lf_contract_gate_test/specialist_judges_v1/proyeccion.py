"""V2.1 candidato local: proyección exacta de la rúbrica, no ejecutor ni autorización.
El manifiesto de obligaciones/facetas procede de la preparación gobernada, nunca del RAW.
"""
import hashlib,re,copy
from catalogo import digest,nonempty
from selector_v2 import paquetes_jueces, require

DIM={'M':'Modelado','I':'Integridad','S':'Seguridad','V':'Versionado','C':'Concurrencia','P':'Rendimiento','A':'Portabilidad','D':'Impacto y migración'}

SKILL_DIM={'I':'Investigación','R':'Reutilización','D':'Diseño','C':'Contratos','F':'Funcionalidad','P':'Pruebas','A':'Autocorrección','T':'Trazabilidad'}
RUBRIC_READERS={'JUEZ_DATOS':(r'^\| DAT-[MISVCPAD]01\.\d{2} \|',DIM),
                'JUDGE_CONTRATO_SKILL_LF':(r'^\| SKL-[IRDCFPAT]01\.\d{2} \|',SKILL_DIM)}

def indexar(texto,codigo='JUEZ_DATOS'):
    require(isinstance(texto,bytes),'RUBRICA_BYTES')
    require(codigo in RUBRIC_READERS,'RUBRICA_ESPECIALIDAD_NO_IMPLEMENTADA')
    regex,dimensions=RUBRIC_READERS[codigo]
    result={}
    for line in texto.decode('utf-8').splitlines():
        if codigo=='JUDGE_CONTRATO_SKILL_LF' and line.startswith('| SKL-'):
            require(bool(re.match(regex,line)),'RUBRICA_FILA')
        if re.match(regex,line):
            cells=[c.strip() for c in line.strip('|').split('|')]
            require(len(cells)==5 and all(nonempty(c) for c in cells),'RUBRICA_FILA')
            code,name,pattern,evidence,examples=cells
            require(code not in result,'RUBRICA_DUPLICADA')
            result[code]={'id':code,'dimension':dimensions[code[4]],'criterio':name,'patron':pattern,'comprobacion':evidence,'ejemplos':examples,'fila_sha256':hashlib.sha256(line.encode()).hexdigest()}
    require(bool(result),'RUBRICA_VACIA')
    return result

def proyectar(req,raw,ctx,raw_etapas,catalogo,fuentes,bindings):
    """Fuentes: codigo -> bytes exactos, bindings: obligación -> fuente/juez/criterio/faceta.
    Rechaza una asignación a una especialidad o dimensión incorrecta aunque sea declarada.
    Una obligación sin cobertura no se inventa ni se considera aprobada.
    """
    pk=paquetes_jueces(req,raw,ctx,raw_etapas,catalogo)
    active={o['id'] for o in req['obligaciones']}
    require(set(bindings)==active,'BINDING_COBERTURA')
    out=[]
    for p in pk:
        code=p['codigo']; src=fuentes.get(code)
        require(isinstance(src,bytes) and hashlib.sha256(src).hexdigest()==p['fuente_hash'],'RUBRICA_FUENTE_HASH')
        rows=indexar(src,code); projected=[]
        for o in p['obligaciones']:
            a=o['asignacion']; c=o['criterio']; b=bindings[c['id']]
            require(isinstance(b,dict) and set(b)=={'juez','criterio_id','faceta','fuente_ref'} and all(nonempty(v) for v in b.values()),'BINDING_CONTRATO')
            require(b['juez']==code,'BINDING_JUEZ_INCOMPATIBLE')
            r=rows.get(b['criterio_id']); require(r is not None,'BINDING_CRITERIO_INEXISTENTE')
            require(r['dimension']==a['dimension'],'BINDING_DIMENSION_INCOMPATIBLE')
            require(c['fuente_ref']==b['fuente_ref'] and b['fuente_ref'].endswith('#'+b['criterio_id']) and b['criterio_id']==c['id'].split('::')[0] and ('sha256:'+p['fuente_hash']+'#') in b['fuente_ref'],'BINDING_FUENTE_INCOMPATIBLE')
            require(b['faceta']==c['descripcion'],'BINDING_FACETA_INCOMPATIBLE')
            projected.append({'obligacion_id':c['id'],'faceta':b['faceta'],'criterio_fuente':copy.deepcopy(r),'evidencia_requerida':copy.deepcopy(c['evidencia_requerida'])})
        out.append({'schema_version':'LF_JUDGE_RUBRIC_PROJECTION_CANDIDATE_V2_1','scope_hash':p['scope_hash'],'source_hash':p['fuente_hash'],'binding_hash':digest(bindings),'codigo':code,'etapas':p['etapas'],'criterios':projected,'instruccion':'Juzgar únicamente la faceta activa y evidencia indicada. El patrón completo contextualiza, no habilita evaluar etapas diferidas. Emitir juicio estructurado; no ejecutar ni rediseñar. Una mejora opcional no bloquea.','autoridad_ejecucion':False})
        out[-1]['projection_hash']=digest(out[-1])
    return out
