"""Prototipo aislado: listado, no selección semántica ni ejecución.
Las observaciones de fuentes deben proceder de adaptadores confiables, no del solicitante.
"""
import hashlib
import json
import re
from collections import Counter


def canon(obj):
    return json.dumps(obj, ensure_ascii=False, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()


def digest(obj):
    return hashlib.sha256(canon(obj)).hexdigest()


def nonempty(v):
    return isinstance(v, str) and bool(v.strip())


def descriptor_valido(d):
    fields = ('proposito', 'especialidad')
    lists = ('activacion', 'exclusion', 'dimensiones', 'evidencia_requerida')
    return (isinstance(d, dict) and d.get('schema_version') == 'LF_JUDGE_DESCRIPTOR_V1'
            and all(nonempty(d.get(k)) for k in fields)
            and all(isinstance(d.get(k), list) and d[k] and all(nonempty(x) for x in d[k])
                    and len(set(d[k])) == len(d[k]) for k in lists))


def catalogo(registros, fuentes):
    """Entradas congeladas del registro y adaptadores; no texto libre ni ranking.
    Una fuente debe acreditar exactitud, vigencia y disponibilidad de contrato.
    Se retorna diagnóstico separado del conjunto elegible. No es una autoridad de ejecución.
    """
    rows = json.loads(canon(registros))
    obs = json.loads(canon(fuentes))
    activos = Counter(r.get('codigo') for r in rows if r.get('estado') == 'VIGENTE')
    identidades = Counter((r.get('codigo'), r.get('version')) for r in rows)
    candidatos, excluidos = [], []
    for r in sorted(rows, key=lambda x: (str(x.get('codigo')), str(x.get('version')), canon(x))):
        code, version = r.get('codigo'), r.get('version')
        d = r.get('descriptor')
        source = obs.get(r.get('fuente_ref', ''))
        reason = None
        if not nonempty(code) or type(version) is not int or version <= 0:
            reason = 'IDENTIDAD_INVALIDA'
        elif identidades[(code, version)] != 1 or activos[code] > 1:
            reason = 'IDENTIDAD_AMBIGUA'
        elif r.get('tipo') != 'ESPECIALIZADO':
            reason = 'NO_ESPECIALIZADO'
        elif r.get('estado') != 'VIGENTE':
            reason = 'NO_VIGENTE'
        elif not descriptor_valido(d) or r.get('descriptor_hash') != digest(d):
            reason = 'DESCRIPTOR_INVALIDO'
        elif not nonempty(r.get('fuente_ref')) or not isinstance(source, dict):
            reason = 'FUENTE_NO_VERIFICADA'
        elif (not nonempty(r.get('fuente_revision'))
              or not re.fullmatch(r'[0-9a-f]{64}', str(r.get('fuente_hash','')))
              or source.get('revision') != r['fuente_revision']
              or source.get('hash') != r['fuente_hash']):
            reason = 'FUENTE_DESACTUALIZADA'
        elif source.get('vigente') is not True or source.get('contrato_disponible') is not True:
            reason = 'CONTRATO_NO_ELEGIBLE'
        if reason:
            excluidos.append({'codigo': code, 'version': version, 'motivo': reason})
        else:
            candidatos.append({k: r[k] for k in ('codigo','version','descriptor','descriptor_hash','fuente_ref','fuente_revision','fuente_hash')})
    result = {'schema_version':'LF_JUDGE_CATALOG_V1', 'modo':'DETERMINISTIC_DISCOVERY_ONLY',
              'seleccion_semantica_realizada':False, 'autoridad_ejecucion':False,
              'candidatos':candidatos, 'excluidos':excluidos}
    result['catalogo_hash'] = digest(result)
    return result
