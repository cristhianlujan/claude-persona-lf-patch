#!/usr/bin/env python3
"""Prepara el siguiente paso del ciclo Núcleo. Nunca envía ni escribe."""
import argparse
import json
import re
from pathlib import Path

# Consulta de solo lectura, ejecutar por conector sustituyendo esquema y módulo.
CONSULTA = """select jsonb_build_object('negocio','{schema}','modulo','{modulo}','reglas',coalesce(jsonb_agg(to_jsonb(q) order by q.regla),'[]'))
from (select r.codigo regla,r.familia,r.estado regla_estado,v.version,v.estado,v.hash hash_anterior,
 encode(sha256(convert_to(v.hash||'|'||coalesce((select string_agg(t.n||':'||coalesce(t.casuistica,'')||':'||t.entrada::text||':'||t.esperado::text,'|' order by t.n) from {schema}.nucleo_regla_pruebas t where t.regla=v.regla and t.version=v.version),''),'UTF8')),'hex') expected_hash,
 exists(select 1 from {schema}.nucleo_regla_versiones a where a.regla=r.codigo and a.publicada_desde is not null) publicada,
 v.autoridad,j.veredicto,j.hash_evaluado,j.perfil_aprobador,j.perfil_ejecucion
 from {schema}.nucleo_reglas r
 join lateral (select * from {schema}.nucleo_regla_versiones v0 where v0.regla=r.codigo order by version desc limit 1) v on true
 left join lateral (select * from {schema}.nucleo_juicios j0 where j0.regla=r.codigo and j0.version=v.version order by id desc limit 1) j on true
 where exists(select 1 from {schema}.nucleo_aplicaciones a where a.regla=r.codigo and a.nodo='{modulo}') or exists(select 1 from {schema}.nucleo_reglas_efectivas_v1('{modulo}',now()) e where e.regla=r.codigo)) q;"""


def pin(r):
    return (type(r.get("version")) is int and r["version"]>0
            and all(re.fullmatch(r"[0-9a-f]{64}",str(r.get(k,""))) for k in ("expected_hash","hash_anterior")))


def preparar(negocio, r):
    code = r["regla"]
    def resultado(paso, falta=None, filas=None):
        out = {"regla":code,"siguiente":paso}
        if falta:
            out["falta"] = falta
        if filas:
            out["issue"] = {"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","negocio":negocio,"reglas":filas}
        return out
    if r.get("estado") == "NUEVA" and r.get("version") == 0 and r.get("expected_hash") is None:
        if r.get("revision_previa") != "LISTA" or not r.get("propuesta"):
            return resultado("REVISION_PREVIA","Preparar ficha y revisar cobertura de la regla nueva")
        return resultado("PROPONER",filas=[{"op":"proponer","regla":code,"expected_version":0,
            "expected_hash":None,"payload":{**r["propuesta"],"tipo":"NUEVA","codigo":code}}])
    if not pin(r):
        return resultado("RELEER", "Ejecutar la consulta del estado para versión y ambas huellas")
    def fila(op,payload):
        return {"op":op,"regla":code,"expected_version":r["version"],"expected_hash":r["expected_hash"],"payload":payload}
    estado = r["estado"]
    propuesta = r.get("propuesta")
    if estado=="PUBLICADA" and not propuesta:
        return resultado("AL_DIA")
    if estado=="CANDIDATA":
        vigente = r.get("hash_evaluado")==r["expected_hash"]
        veredicto = r.get("veredicto") if vigente else None
        if veredicto=="PASS":
            if negocio=="saly" and not (r.get("perfil_aprobador") and r.get("perfil_ejecucion")):
                return resultado("APROBACION_PERFIL","Correr el perfil de la familia y registrar juicio con aprobación")
            return resultado("AUTORIZAR_PROMOCION","Exige OK explícito del dueño antes de enviar", [fila("promover",{})])
        if veredicto not in ("DEVOLVER","BLOCK"):
            if not r.get("juicio_payload"):
                return resultado("REVISAR_Y_JUZGAR","Correr perfil de la familia y obtener payload del juez existente")
            return resultado("JUZGAR",filas=[fila("juzgar",r["juicio_payload"])])
        if not propuesta:
            return resultado("CORREGIR", "Preparar ficha corregida y revisión previa")
        if r.get("publicada"):
            if not r.get("motivo_descarte") or not r.get("autoridad"):
                return resultado("CORREGIR","Recuperar autoridad y motivo de descarte del juicio")
            tipo = "CAMBIO"
            filas = [fila("descartar",{"autoridad":r["autoridad"],"motivo":r["motivo_descarte"]})]
        else:
            tipo, filas = "REVISION", []
    elif estado in ("PUBLICADA","DESCARTADA"):
        if not propuesta or not r.get("publicada"):
            return resultado("CORREGIR","Recuperar ficha propuesta y versión publicada previa")
        tipo, filas = "CAMBIO", []
    else:
        return resultado("REVISAR_ESTADO","Consultar estado y guía de Núcleo; no preparar efecto")
    if r.get("revision_previa")!="LISTA":
        return resultado("REVISION_PREVIA","Ejecutar lf_revision_previa_reglas.py sobre la propuesta")
    payload = {**propuesta,"tipo":tipo,"codigo":code,"version_anterior":r["version"],"hash_anterior":r["hash_anterior"]}
    return resultado("PROPONER",filas=filas+[fila("proponer",payload)])


def ejecutar(datos):
    negocio=datos["negocio"]
    if negocio not in ("saly","lf_ops"):
        raise ValueError("Negocio sin soporte")
    return {"negocio":negocio,"modulo":datos["modulo"],
            "reglas":[preparar(negocio,r) for r in datos["reglas"]]}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("entrada", nargs="?", type=Path)
    p.add_argument("--consulta", nargs=2, metavar=("NEGOCIO","MODULO"))
    a=p.parse_args()
    if a.consulta:
        schema, modulo=a.consulta
        if schema not in ("saly","lf_ops") or not re.fullmatch(r"[A-Z0-9_]+",modulo):
            p.error("Negocio o módulo inválido")
        print(CONSULTA.format(schema=schema,modulo=modulo))
    elif a.entrada:
        print(json.dumps(ejecutar(json.loads(a.entrada.read_text())),ensure_ascii=False,indent=2))
    else:
        p.error("Indicar entrada o --consulta")
