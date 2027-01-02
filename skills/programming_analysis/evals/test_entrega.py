"""Pruebas de la skill con una ficha inventada. No usa archivos de Paulo ni reglas reales.

python3 -I -B evals/test_entrega.py [copia local del repositorio de Paulo]
Con la copia, prueba además su validador sobre sus fichas de Login y Home.
"""
import copy
import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

RAIZ = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(RAIZ / "runtime"))
import completar
import controles
import entregar
import validador_externo

REPO = Path(sys.argv.pop(1)) if len(sys.argv) > 1 and not sys.argv[1].startswith("-") else None

BLOQUEO = "Tras 3 fallos seguidos, bloquear la cuenta durante 10 minutos."
FICHA = {
    "screen_contract.json": {"contract": {
        "visual": {"typography": [{"size_px": 12}]},
        "fields": [{"field_code": "F-CORREO", "order": 1, "label": "Correo", "validations": [{"code": "V-CORREO", "message": "Escribe tu correo."}]}],
        "errors": [{"error_code": "E-BLOQUEO", "http_status": 429, "message": "Vuelve más tarde."},
                   {"error_code": "E-RED", "http_status": 503, "severity": "NETWORK", "message": "Revisa tu conexión."}],
        "context": {"route": "/acceso", "session_parameters": {"idle_timeout_seconds": 600}, "elements": [
            {"code": "EL-LOGO", "role": "BRAND_LOGO"},
            {"code": "EL-AYUDA", "role": "INLINE_LINK", "label_visible": "Ayuda", "interaction": {"kind": "LINK", "target": "/ayuda?tema=1"}}]}}},
    "direct_rules.json": {"linked_rules": [{"code": "R-BLOQUEO"}, {"code": "R-API"}],
                          "valor_config": [{"code": "R-BLOQUEO", "valor_config": {"max_failed_attempts": 3}},
                                           {"code": "R-API", "valor_config": {"method": "POST"}}]},
    "effective_rules.json": {"rules": [{"code": "R-BLOQUEO", "config": {"max_failed_attempts": 3}}, {"code": "R-API", "config": {}}]},
    "policies.json": {"policy_objects": [{"policy_id": 7, "parameters": {"lock_seconds": 600}}]},
}
DECISION = {"ref": "decision:prueba-1", "texto": "La sesión se cierra tras diez minutos sin uso. El acceso se pide por POST."}
TRAZAS = {
    "negocio": "PRUEBA", "modulo": "ACCESO",
    "reglas": [{"codigo_ficha": "R-BLOQUEO", "regla": "P-01", "version": 2, "hash": "aa"}],
    "propias": [{"codigo_ficha": "R-API", "decision": DECISION}],
    "fuera": [{"regla": "P-02", "motivo": "Solo aplica al proceso nocturno"}],
    "valores": [
        {"ruta": "reglas/R-BLOQUEO/max_failed_attempts", "regla": "P-01", "cita": "Tras 3 fallos seguidos"},
        {"ruta": "politicas/7/lock_seconds", "regla": "P-01", "cita": "durante 10 minutos"},
        {"ruta": "pantalla/context/session_parameters/idle_timeout_seconds", "decision": DECISION, "cita": "tras diez minutos sin uso"}],
    "dimensiones": [{"codigo": d["codigo"], "respuesta": "DEFINIDA", "fuente": "pedido de prueba", **({"caso": next(iter(d["casos"]))} if d.get("casos") else {})}
                    for d in controles.DIMENSIONES],
    "paginas": [{"ruta": "/ayuda", "fuente": "Página publicada de prueba"}],
    "cambios": [{"regla": "P-01", "campos": [{"campo": "descripcion", "antes": "5 fallos", "despues": "3 fallos"}]}],
}
NUCLEO = {
    "negocio": "PRUEBA", "modulo": "ACCESO", "leido_en": "2026-12-24T00:00:00Z",
    "ficha_modulo": {"version": 1, "hash": "m1", "hace": ["Abrir la sesión"], "no_hace": ["No define permisos"], "vecinos": [],
                     "vacios": [{"que": "Ingreso por teléfono", "quien_decide": "Dueño"}]},
    "vigentes": [{"regla": "P-01", "version": 2, "hash": "aa", "titulo": "Bloqueo", "descripcion": BLOQUEO, "conflicto": None},
                 {"regla": "P-02", "version": 1, "hash": "bb", "titulo": "Nocturna", "conflicto": None}],
    "pendientes": [{"regla": "P-01", "situacion": "DESACTUALIZADA", "version_en_uso": 1, "version_vigente": 2, "en_pruebas": "DESACTUALIZADA"},
                   {"regla": "P-02", "situacion": "AL_DIA", "version_en_uso": 1, "version_vigente": 1},
                   {"regla": "P-09", "situacion": "SIN_COMPROBAR", "version_en_uso": None, "version_vigente": 1, "en_pruebas": "AL_DIA"}],
}


class Incremental(unittest.TestCase):
    def test_delta(self):
        anterior = {"negocio": "X", "modulo": "M", "versiones": [
            {"regla": k, "version": 1, "hash": "old"} for k in ("R-1", "R-2", "R-3", "R-4")],
            "valores_nucleo": [{"clave": "X.P", "hash": "old", "reglas": ["R-4"]}]}
        nucleo = {"negocio": "X", "modulo": "M", "vigentes": [
            {"regla": k, "version": 2 if k == "R-1" else 1, "hash": "old",
             "descripcion": "Véase R-2." if k == "R-1" else ""} for k in ("R-1","R-2","R-3","R-4","R-5")],
            "valores": [{"clave": "X.P", "hash": "new", "reglas": ["R-4"]}]}
        self.assertEqual(entregar.incremental(nucleo, anterior), {"rehacer":["R-1","R-4"],
            "revisar":["R-2"],"igual":["R-3"],"no_citada":["R-5"],"estado":"ACTUALIZAR","valores":"COMPARADOS"})
        nucleo["vigentes"][0]["version"] = 1
        nucleo["valores"][0]["hash"] = "old"
        self.assertEqual(entregar.incremental(nucleo, anterior)["estado"], "AL_DIA")


    def test_anterior_sin_valores(self):
        anterior = {"negocio": "X", "modulo": "M", "versiones": [
            {"regla": "R-1", "version": 1, "hash": "a"}]}
        nucleo = {"negocio": "X", "modulo": "M", "vigentes": anterior["versiones"],
                  "valores": [{"clave": "X.P", "hash": "b", "reglas": ["R-1"]}]}
        delta = entregar.incremental(nucleo, anterior)
        self.assertEqual((delta["igual"], delta["rehacer"], delta["valores"]), (["R-1"], [], "SIN_COMPARAR"))
        anterior["valores_nucleo"] = []
        delta = entregar.incremental(nucleo, anterior)
        self.assertEqual((delta["rehacer"], delta["valores"]), (["R-1"], "COMPARADOS"))

    def test_abreviatura_univoca(self):
        anterior = {"negocio":"X","modulo":"M","versiones":[
            {"regla":"X-M-A1","version":1,"hash":"a"},{"regla":"X-M-A2","version":1,"hash":"b"}]}
        nucleo = {"negocio":"X","modulo":"M","vigentes":[
            {"regla":"X-M-A1","version":2,"hash":"c","descripcion":"Consultar A2."},
            {"regla":"X-M-A2","version":1,"hash":"b"}]}
        self.assertEqual(entregar.incremental(nucleo,anterior)["revisar"],["X-M-A2"])
        nucleo["vigentes"].append({"regla":"X-N-A2","version":1,"hash":"d"})
        self.assertEqual(entregar.incremental(nucleo,anterior)["revisar"],[])

    def test_parameter_value(self):
        t, n = copy.deepcopy(TRAZAS), copy.deepcopy(NUCLEO)
        t["valores"][0] = {"ruta": t["valores"][0]["ruta"], "parametro": "X.P"}
        ruta = t["valores"][0]["ruta"]
        valor = controles.valores(FICHA)[ruta][0]
        n["valores"] = [{"clave": "X.P", "estado": "REAL", "valor": str(valor)}]
        self.assertFalse(any(f["donde"] == ruta for f in controles.valor_con_respaldo(FICHA,t,n)))
        n["valores"][0]["valor"] = str(valor + 1)
        self.assertTrue(any(f["codigo"] == "PARAMETRO_DISTINTO" for f in controles.valor_con_respaldo(FICHA,t,n)))


class Controles(unittest.TestCase):
    def setUp(self):
        self.f, self.t, self.n = copy.deepcopy(FICHA), copy.deepcopy(TRAZAS), copy.deepcopy(NUCLEO)

    def codigos(self):
        return sorted({d["codigo"] for d in controles.revisar(self.f, self.t, self.n)})

    def test_ficha_correcta_no_tiene_defectos(self):
        self.assertEqual(self.codigos(), [])

    def test_version_vieja(self):
        self.t["reglas"][0]["version"] = 1
        self.assertEqual(self.codigos(), ["VERSION_DISTINTA"])

    def test_huella_distinta_o_ausente(self):
        for h in ("zz", None):
            self.t["reglas"][0]["hash"] = h
            self.assertEqual(self.codigos(), ["HUELLA_DISTINTA"])

    def test_regla_retirada(self):
        self.n["vigentes"] = self.n["vigentes"][1:]
        self.assertIn("REGLA_NO_VIGENTE", self.codigos())

    def test_regla_quitada_de_la_ficha(self):
        self.f["direct_rules.json"]["linked_rules"].pop(0)
        self.f["effective_rules.json"]["rules"].pop(0)
        self.assertLessEqual({"REGLA_FALTANTE", "REGLA_NO_ESTA_EN_LA_FICHA"}, set(self.codigos()))

    def test_regla_nueva_que_nadie_vio(self):
        self.n["vigentes"].append({"regla": "P-03", "version": 1, "hash": "cc"})
        self.assertEqual(self.codigos(), ["REGLA_FALTANTE"])

    def test_dejar_fuera_exige_motivo(self):
        self.t["fuera"][0]["motivo"] = " "
        self.assertEqual(self.codigos(), ["REGLA_FALTANTE"])

    def test_regla_propia_exige_decision(self):
        self.t["propias"][0]["decision"] = {"ref": "x", "texto": ""}
        self.assertEqual(self.codigos(), ["REGLA_SIN_ORIGEN"])

    def test_codigo_sin_regla_exige_fuente_y_motivo(self):
        self.t["propias"] = []
        self.t["sin_regla"] = [{"codigo_ficha": "R-API", "fuente": "analisis:prueba-7", "motivo": "Analizada, falta publicarla"}]
        self.assertEqual(self.codigos(), [])
        self.t["sin_regla"][0]["fuente"] = ""
        self.assertEqual(self.codigos(), ["REGLA_SIN_ORIGEN"])

    def test_regla_a_medias(self):
        self.t["reglas"][0]["falta"] = "No trae el segundo bloqueo."
        self.assertEqual(self.codigos(), ["REGLA_A_MEDIAS"])

    def test_puente_solo_si_la_ficha_lo_declara(self):
        self.t["reglas"][0].update(falta="No trae el segundo bloqueo.", puente={"cita": "provisional para pruebas", "trasladar": "Traer los tres bloqueos"})
        self.assertEqual(self.codigos(), ["REGLA_A_MEDIAS"])
        self.f["direct_rules.json"]["linked_rules"][0]["descripcion"] = "Valor provisional para pruebas."
        self.assertEqual(self.codigos(), [])
        del self.t["reglas"][0]["puente"]["trasladar"]
        self.assertEqual(self.codigos(), ["REGLA_A_MEDIAS"])

    def test_diferencia_a_proposito_confirmada_por_quien_la_lleno(self):
        self.t["reglas"][0].update(falta="Usa otro valor.", puente={"confirmado": {"quien": "Quien llenó la ficha"}, "trasladar": "Usar el valor publicado"})
        self.assertEqual(self.codigos(), ["REGLA_A_MEDIAS"])
        self.t["reglas"][0]["puente"]["confirmado"]["ref"] = "mensaje:prueba-1"
        self.assertEqual(self.codigos(), [])

    def test_reglas_que_chocan(self):
        self.n["vigentes"][0]["conflicto"] = "MISMO_NIVEL"
        self.assertEqual(self.codigos(), ["REGLAS_QUE_CHOCAN"])

    def test_un_choque_anotado_frena_solo_esa_regla(self):
        self.n["vigentes"][0]["conflicto"] = "MISMO_NIVEL"
        self.t["reglas"][0]["falta"] = "No se sabe cuál de las dos vale."
        self.t["sin_definir"] = [{"codigo": "CHOQUE:P-01", "motivo": "Dos plazos distintos", "define": "Dueño", "frena": ["P-01"]}]
        self.assertEqual(self.codigos(), [])
        grupos = completar.cambios(self.t, self.n)
        self.assertEqual([f["regla"] for f in grupos["en_espera"]], ["P-01"])
        self.assertEqual(grupos["cambia"], [])

    def test_lo_que_falta_puede_esperar_una_definicion(self):
        self.t["reglas"][0].update(falta="Falta el texto del aviso.", pendiente="TEXTO_DEL_AVISO")
        self.assertEqual(self.codigos(), ["REGLA_A_MEDIAS"])
        self.t["sin_definir"] = [{"codigo": "TEXTO_DEL_AVISO", "motivo": "Sin texto aprobado", "define": "Producto"}]
        self.assertEqual(self.codigos(), [])

    def test_una_regla_en_espera_no_es_una_regla_olvidada(self):
        self.t["fuera"] = []
        self.t["sin_definir"] = [{"codigo": "LIMITE_POR_RED", "motivo": "Sin valor", "define": "Seguridad", "frena": ["P-02"]}]
        self.assertEqual(self.codigos(), [])

    def test_valor_cambiado(self):
        self.f["policies.json"]["policy_objects"][0]["parameters"]["lock_seconds"] = 99
        self.assertEqual(self.codigos(), ["CITA_SIN_ESE_VALOR"])

    def test_valor_sin_cita(self):
        self.t["valores"].pop(0)
        self.assertEqual(self.codigos(), ["VALOR_SIN_RESPALDO"])

    def test_cita_inventada(self):
        self.t["valores"][0]["cita"] = "Tras 3 intentos fallidos"
        self.assertEqual(self.codigos(), ["CITA_NO_ENCONTRADA"])

    def test_regla_sin_texto_leido(self):
        del self.n["vigentes"][0]["descripcion"]
        self.assertEqual(self.codigos(), ["FALTA_TEXTO_DE_LA_REGLA"])

    def test_mismo_valor_escrito_distinto_en_dos_archivos(self):
        self.f["effective_rules.json"]["rules"][0]["config"]["max_failed_attempts"] = 4
        self.assertEqual(self.codigos(), ["VALOR_CONTRADICTORIO"])

    def test_config_textual_y_booleana_coincide_o_se_contradice(self):
        direct = self.f["direct_rules.json"]["valor_config"][0]["valor_config"]
        effective = self.f["effective_rules.json"]["rules"][0]["config"]
        direct.update(mode="LOCAL", enabled=False)
        effective.update(mode="LOCAL", enabled=False)
        self.assertEqual(self.codigos(), [])
        effective.update(mode="REMOTE", enabled=True)
        defectos = controles.revisar(self.f, self.t, self.n)
        self.assertEqual(self.codigos(), ["VALOR_CONTRADICTORIO"])
        self.assertEqual({d["donde"] for d in defectos}, {"reglas/R-BLOQUEO/mode", "reglas/R-BLOQUEO/enabled"})
        effective.update(mode="LOCAL", enabled=0)
        self.assertIn("VALOR_CONTRADICTORIO", self.codigos())  # False no es 0

    def test_config_distinta_solo_con_puente_valido(self):
        self.f["direct_rules.json"]["valor_config"][0]["valor_config"]["mode"] = "LOCAL"
        self.f["effective_rules.json"]["rules"][0]["config"]["mode"] = "REMOTE"
        t = self.t["reglas"][0]
        t.update(falta="Configuración provisional", puente={"cita": "R-BLOQUEO", "trasladar": "Unificar modo"})
        self.assertEqual(self.codigos(), [])
        self.f["effective_rules.json"]["rules"][1]["config"]["method"] = "GET"
        self.assertEqual([d["donde"] for d in controles.revisar(self.f, self.t, self.n)], ["reglas/R-API/method"])
        self.f["effective_rules.json"]["rules"][1]["config"].clear()
        del t["puente"]["trasladar"]
        self.assertEqual(self.codigos(), ["REGLA_A_MEDIAS", "VALOR_CONTRADICTORIO"])

    def test_devuelve_todos_los_defectos_juntos(self):
        self.t["reglas"][0]["version"] = 1
        self.t["fuera"] = []
        self.t["valores"].pop(0)
        self.assertEqual(self.codigos(), ["REGLA_FALTANTE", "VALOR_SIN_RESPALDO", "VERSION_DISTINTA"])

    def test_ninguna_dimension_queda_en_silencio(self):
        def dice(codigo, **r):
            t = {**self.t, "dimensiones": [x for x in self.t["dimensiones"] if x["codigo"] != codigo] + ([{"codigo": codigo, **r}] if r else [])}
            return [d["donde"] for d in controles.dimensiones(t)]
        self.t["sin_definir"] = [{"codigo": "PROTOTIPO", "motivo": "No existe", "define": "UI"}]
        self.assertEqual(dice("VISUAL"), ["VISUAL"])
        self.assertEqual(dice("VISUAL", respuesta="NO_APLICA"), ["VISUAL"])
        self.assertEqual(dice("VISUAL", respuesta="NO_APLICA", motivo="Solo cambia el conteo en el servidor"), [])
        self.assertEqual(dice("VISUAL", respuesta="DEFINIDA", fuente="prototipo 1"), ["VISUAL"])
        self.assertEqual(dice("VISUAL", respuesta="FALTA", caso="PANTALLA_NUEVA", pendientes=["OTRO"]), ["VISUAL"])
        self.assertEqual(dice("VISUAL", respuesta="FALTA", caso="PANTALLA_NUEVA", pendientes=["PROTOTIPO"]), [])
        self.assertEqual(dice("REGLAS", respuesta="NO_APLICA", motivo="Es menor"), ["REGLAS"])
        self.assertEqual(dice("INVENTADA", respuesta="DEFINIDA", fuente="x"), ["INVENTADA"])
        self.t["dimensiones"].append(self.t["dimensiones"][0])
        self.assertEqual([d["donde"] for d in controles.dimensiones(self.t)], ["ALCANCE"])

    def test_la_lista_de_dimensiones_se_amplia_sin_tocar_codigo(self):
        nueva = {"codigo": "NUEVA", "nombre": "Nueva", "pregunta": "¿?"}
        with mock.patch.object(controles, "DIMENSIONES", controles.DIMENSIONES + [nueva]):
            self.assertEqual(self.codigos(), ["DIMENSION_SIN_RESPUESTA"])

    def test_unidades(self):
        d = controles.dice_el_valor
        self.assertTrue(d("durante 15 minutos", "lock_seconds", 900))
        self.assertTrue(d("durante 15 minutos", "lock_minutes", 15))
        self.assertTrue(d("en 2 horas", "ttl_ms", 7200000))
        self.assertTrue(d("cinco intentos", "max_failed_attempts", 5))
        self.assertFalse(d("durante 15 minutos", "lock_seconds", 15))
        self.assertFalse(d("versión 1.5 o A15", "max", 15))
        self.assertFalse(d("según la política", "max", 5))


class Contenido(unittest.TestCase):
    """Controles 5 y 6."""
    def setUp(self):
        self.f = copy.deepcopy(FICHA)
        self.c = self.f["screen_contract.json"]["contract"]

    def vacios(self):
        return controles.buscar_vacios(self.f, [], {"/ayuda"})

    def test_ficha_correcta(self):
        self.assertEqual(self.vacios(), [])

    def test_faltan_validaciones_o_textos(self):
        self.c["fields"][0]["validations"][0]["message"] = " "
        self.assertEqual(self.vacios(), ["VALIDACION_SIN_MENSAJE:V-CORREO"])
        self.c["fields"][0].update(validations=[], label=None)
        self.c["context"]["elements"][1]["label_visible"] = None
        del self.c["errors"][0]["message"]
        self.assertEqual(self.vacios(), ["CAMPO_SIN_VALIDACION:F-CORREO", "CAMPO_SIN_TEXTO:F-CORREO", "ELEMENTO_SIN_TEXTO:EL-AYUDA", "ERROR_SIN_MENSAJE:E-BLOQUEO"])

    def test_falta_el_aviso_de_red(self):
        self.c["errors"].pop()
        self.c["context"]["error_presentation"] = {"client_network_error": "E-RED sin código de referencia"}
        self.assertEqual(self.vacios(), ["SIN_AVISO_DE_RED"])
        self.c["errors"].append({"error_code": "E-RED", "message": "Revisa tu conexión."})
        self.assertEqual(self.vacios(), [])

    def test_sin_servicio_no_pide_aviso_de_red(self):
        self.c["errors"].pop()
        self.f["direct_rules.json"]["valor_config"].pop()
        self.assertEqual(self.vacios(), ["PANTALLA_SIN_SERVICIO"])

    def test_enlace_a_ninguna_pagina(self):
        self.c["context"]["elements"][1]["interaction"]["target"] = "/no-existe#a"
        self.c["errors"][0]["secondary_action"] = {"kind": "LINK", "target": "/otra"}
        self.assertEqual(self.vacios(), ["ENLACE_SIN_PAGINA:/no-existe", "ENLACE_SIN_PAGINA:/otra"])
        self.c["errors"][0].pop("secondary_action")
        self.c["context"]["elements"][1]["interaction"] = {"kind": "BUTTON", "target": None}
        self.assertEqual(self.vacios(), ["ENLACE_SIN_PAGINA:EL-AYUDA"])

    def test_no_aplica_exige_motivo_y_no_cubre_el_control_4(self):
        def defectos(codigo, motivo):
            t = {"no_aplica": [{"codigo": codigo, "motivo": motivo}]}
            return [d["codigo"] for d in controles.vacios_declarados([codigo], t)]
        self.assertEqual(defectos("CAMPO_SIN_VALIDACION:F-CORREO", "Lista cerrada: no se escribe"), [])
        self.assertEqual(defectos("CAMPO_SIN_VALIDACION:F-CORREO", ""), ["VACIO_SIN_DECLARAR"])
        self.assertEqual(defectos("PANTALLA_SIN_RUTA", "No hace falta"), ["VACIO_SIN_DECLARAR"])

    def test_pantalla_sin_ruta_ni_servicio(self):
        del self.c["context"]["route"]
        self.f["direct_rules.json"]["valor_config"].pop()
        self.assertEqual(self.vacios(), ["PANTALLA_SIN_RUTA", "PANTALLA_SIN_SERVICIO"])


class Entrega(unittest.TestCase):
    def armar(self, nucleo=NUCLEO, repo=None, trazas=TRAZAS, juez="CUMPLE", completa=True, filas=None, extra=None):
        """Sin `filas` el validador no corre. `juez` responde las cinco preguntas sobre la ficha ya completada."""
        with tempfile.TemporaryDirectory() as d:
            for nombre, datos in {**FICHA, **(extra or {})}.items():
                (Path(d) / nombre).write_text(json.dumps(datos), "utf-8")
            simulado = mock.patch.object(validador_externo, "ejecutar", return_value=(filas, None)) if filas is not None else mock.MagicMock()
            with simulado:
                e = entregar.armar(Path(d), trazas, nucleo, repo or Path(d), None, completa)
                if juez and "juez" in e:
                    respuestas = [{"pregunta": n, "resultado": juez, "evidencia": "Comparado con P-01"} for n in range(1, 6)]
                    e = entregar.armar(Path(d), trazas, nucleo, repo or Path(d), {"huella": e["juez"]["huella"], "respuestas": respuestas})
                self.archivos = {p.name: json.loads(p.read_text("utf-8")) for p in Path(d).glob("*.json")}
                return e

    def test_sin_validador_no_se_aprueba(self):
        e = self.armar()
        self.assertEqual(e["estado"], "CON_CORRECCIONES")
        self.assertFalse(e["validador_externo"]["ejecutado"])

    def test_aplazamiento_valido_o_incoherente_desde_el_puente(self):
        host = mock.MagicMock()
        f, diferidos = host.ficha_readiness, host.deferred_items
        f.from_fixture.return_value = ({}, {}, set())
        f._screen.return_value = "PRUEBA"
        codigo = "FICHA_INCOMPLETA:PRUEBA:OPCIONAL:interaccion"
        f.gaps.return_value = [{"code": codigo, "severity": "AVISA"}]
        f.fixture_deferred.return_value = {codigo}
        diferidos.SCANNED, diferidos.FILE = (), "decision_asof.json"
        informe = {"problems": []}
        diferidos.apply.return_value = ({}, informe)
        modulos = {"analysis": mock.MagicMock(), "analysis.host": host}
        faltas = [{"code": "DECISION:DEPENDENCIA", "question": "Quitar la referencia rota"},
                  {"code": "DECISION:MARCA", "question": "Corregir el aplazamiento inválido"}]
        for problemas in ([], faltas):
            with self.subTest(problemas=problemas), tempfile.TemporaryDirectory() as d:
                diferidos.decisions.return_value = problemas
                salida = io.StringIO()
                with mock.patch.dict(sys.modules, modulos), mock.patch.object(sys, "argv", ["puente", d, d]), \
                        mock.patch.object(sys, "path", sys.path[:]), contextlib.redirect_stdout(salida):
                    exec(validador_externo.PUENTE, {})
                diferidos.decisions.assert_called_with(informe)
                filas = json.loads(salida.getvalue())
                e = self.armar(filas=filas)
                if not problemas:
                    self.assertEqual(filas, [{"codigo": codigo, "severidad": "APLAZADA"}])
                    self.assertEqual(e["estado"], "FICHA_LISTA")
                else:
                    self.assertEqual(e["estado"], "CON_CORRECCIONES")
                    self.assertEqual(len(e["validador_externo"]["bloquean"]), 2)
                    self.assertFalse(e["validador_externo"]["aplazadas"])
                    for falta in problemas:
                        self.assertTrue(any(falta["question"] in c for c in e["correcciones"]))

    def test_una_correccion_no_es_una_pregunta(self):
        p = {"pregunta": "¿A qué correo escribe el usuario?", "recomendacion": "Uno propio", "buscado_en": ["decisiones"]}
        self.assertEqual(self.armar(filas=[])["estado"], "FICHA_LISTA")
        e = self.armar(trazas={**TRAZAS, "preguntas": [p]}, filas=[])
        self.assertEqual((e["estado"], e["correcciones"], e["preguntas"]), ("CON_PREGUNTAS", [], [p]))
        sin_buscar = self.armar(trazas={**TRAZAS, "preguntas": [{**p, "buscado_en": []}]}, filas=[])
        self.assertEqual(sin_buscar["estado"], "ENTRADA_INVALIDA")

    def test_con_puentes_solo_sirve_para_pruebas(self):
        t = copy.deepcopy(TRAZAS)
        t["reglas"][0].update(falta="Falta el segundo bloqueo.", puente={"cita": "R-BLOQUEO", "trasladar": "Traer los tres"})
        e = self.armar(trazas=t, filas=[])
        self.assertEqual((e["estado"], e["correcciones"], len(e["puentes"])), ("LISTA_PARA_PRUEBAS", [], 1))

    def test_una_parte_sin_definir_no_queda_lista(self):
        base = "FICHA_INCOMPLETA:ACCESO"
        filas = [{"codigo": f"{base}:estados_visibles:EMPTY", "severidad": "AVISA"}, {"codigo": f"{base}:estados_visibles:LOCKED", "severidad": "AVISA"},
                 {"codigo": f"{base}:TABLA:rol_no_clasificado", "severidad": "AVISA"}]
        e = self.armar(filas=filas)
        self.assertEqual((e["estado"], [d["codigo"] for d in e["controles"]]), ("CON_CORRECCIONES", ["VACIO_SIN_DECLARAR"] * 2))
        self.assertEqual(e["validador_externo"]["sin_revisar"], [f"{base}:TABLA:rol_no_clasificado"])
        vacio = {"codigo": f"{base}:estados_visibles", "motivo": "No hay diseño", "define": "Diseño"}
        self.assertEqual(self.armar(trazas={**TRAZAS, "sin_definir": [vacio]}, filas=filas)["estado"], "CON_VACIOS")
        self.assertEqual(self.armar(trazas={**TRAZAS, "sin_definir": [{**vacio, "define": ""}]}, filas=filas)["estado"], "CON_CORRECCIONES")
        e = self.armar(trazas={**TRAZAS, "sin_definir": [vacio, {**vacio, "codigo": "PANTALLA_SIN_RUTA"}]}, filas=filas)
        self.assertEqual([d["codigo"] for d in e["controles"]], ["VACIO_YA_RESUELTO"])

    def test_un_pendiente_que_ningun_programa_ve_no_figura_resuelto(self):
        vacio = {"codigo": "TEXTO_DEL_CORREO", "motivo": "No hay texto aprobado", "define": "Producto"}
        e = self.armar(trazas={**TRAZAS, "sin_definir": [vacio]}, filas=[])
        self.assertEqual((e["estado"], e["controles"]), ("CON_VACIOS", []))

    def test_una_devolucion_frena_solo_esa_parte(self):
        vuelta = {"codigo": "DEVUELTA:R-BLOQUEO", "motivo": "No se entiende cuándo se reinicia", "define": "Analista", "frena": ["P-01"]}
        e = self.armar(trazas={**TRAZAS, "sin_definir": [vuelta]}, filas=[])
        self.assertEqual((e["estado"], e["cambios"]["en_espera"][0]["por"], e["cambios"]["cambia"]), ("CON_VACIOS", ["DEVUELTA:R-BLOQUEO"], []))
        mal = self.armar(trazas={**TRAZAS, "sin_definir": [{**vuelta, "frena": ["P-99"]}]}, filas=[])
        self.assertEqual(mal["estado"], "ENTRADA_INVALIDA")

    def test_cambios(self):
        n = copy.deepcopy(NUCLEO)
        for regla in ("P-03", "P-04", "P-05"):
            n["vigentes"].append({"regla": regla, "version": 1, "hash": regla, "conflicto": None})
        n["pendientes"] += [{"regla": "P-03", "situacion": "SIN_COMPROBAR", "en_pruebas": "AL_DIA"}, {"regla": "P-04", "situacion": "AL_DIA"},
                            {"regla": "P-08", "situacion": "POR_RETIRAR", "version_en_uso": 1}]
        c = completar.cambios(TRAZAS, n)
        self.assertEqual({k: [f["regla"] for f in v] for k, v in c.items()},
                         {"cambia": ["P-01"], "sigue_igual": ["P-03", "P-04"], "sin_comprobar": ["P-05"], "por_retirar": ["P-08"], "en_espera": []})
        self.assertEqual([f["falta"] for f in c["sigue_igual"]], ["PONER_EN_USO", None])

    def test_agregados(self):
        pin = {"SOURCE_PIN.json": {"files": [{"file": "direct_rules.json", "sha256": "viejo"}]}}
        e = self.armar(filas=[], extra=pin)
        a = self.archivos
        self.assertEqual(a["screen_contract.json"]["contract"]["metadata"]["modulo"]["no_hace"], ["No define permisos"])
        filas = a["direct_rules.json"]["linked_rules"]
        self.assertEqual([(r["regla"], r["version"], r["nivel"]) for r in filas[0]["reglas_publicadas"]], [("P-01", 2, "PROPIA")])
        self.assertNotIn("reglas_publicadas", filas[1])
        self.assertEqual(len(a["cambios_y_pendientes.json"]["dimensiones"]), len(controles.DIMENSIONES))
        self.assertEqual(a["cambios_y_pendientes.json"]["vacios_del_modulo"][0]["quien_decide"], "Dueño")
        self.assertEqual(a["SOURCE_PIN.json"]["files"][0]["sha256"], e["ficha_sha256"]["direct_rules.json"])
        self.assertEqual([d["codigo"] for d in self.armar(filas=[], completa=False)["controles"]], ["AGREGADOS_ATRASADOS"] * 3)

    def test_modulo_sin_ficha_queda_como_pendiente(self):
        self.armar({**NUCLEO, "ficha_modulo": None}, filas=[])
        self.assertEqual([p["codigo"] for p in self.archivos["cambios_y_pendientes.json"]["pendientes"]], ["MODULO_SIN_FICHA"])
        n = {k: v for k, v in NUCLEO.items() if k != "ficha_modulo"}
        self.assertEqual(self.armar(n, filas=[])["estado"], "ENTRADA_INVALIDA")

    def test_juez(self):
        self.assertEqual(self.armar(juez=None, filas=[])["estado"], "FALTA_REVISION")
        e = self.armar(juez="NO_CUMPLE", filas=[])
        self.assertEqual((e["estado"], len(e["correcciones"])), ("CON_CORRECCIONES", 5))
        buenas = [{"pregunta": n, "resultado": "CUMPLE", "evidencia": "x"} for n in range(1, 6)]
        for respuestas in (buenas[:4], buenas[:4] + [{**buenas[4], "evidencia": " "}], buenas + [buenas[0]]):
            self.assertIsNotNone(entregar.revision({"huella": "h", "respuestas": respuestas}, "h")[1])
        self.assertEqual(entregar.revision({"huella": "h", "respuestas": buenas}, "h"), (buenas, None))
        self.assertIsNotNone(entregar.revision({"huella": "otra", "respuestas": buenas}, "h")[1])

    def test_juez_exige_cinco_respuestas_completas_y_tipadas(self):
        buenas = [{"pregunta": n, "resultado": "CUMPLE", "evidencia": "Comparado con P-01"} for n in range(1, 6)]
        def revisar(filas):
            return entregar.revision({"huella": "h", "respuestas": filas}, "h")
        self.assertIsNone(revisar(buenas[::-1])[1])
        for dato in [True, 1, {}, {"texto": "P-01"}, ["P-01"], None, " "]:
            with self.subTest(evidencia=dato):
                self.assertIsNotNone(revisar([{**buenas[0], "evidencia": dato}, *buenas[1:]])[1])
        for pregunta in [1.0, True, "1", None, 6]:
            with self.subTest(pregunta=pregunta):
                self.assertIsNotNone(revisar([{**buenas[0], "pregunta": pregunta}, *buenas[1:]])[1])
        for sobra in [None, {}, {"pregunta": 1, "resultado": "NO_CUMPLE"}, buenas[0]]:
            with self.subTest(sobra=sobra):
                self.assertIsNotNone(revisar([*buenas, sobra])[1])
        for juez in [[], ["x"], {"huella": "h", "respuestas": None}, {"huella": "h", "respuestas": {}}]:
            with self.subTest(juez=juez):
                self.assertIsNotNone(entregar.revision(juez, "h")[1])

    def test_juez_no_se_hereda_al_cambiar_la_entrega(self):
        with tempfile.TemporaryDirectory() as d, mock.patch.object(validador_externo, "ejecutar", return_value=([], None)):
            for nombre, datos in FICHA.items():
                (Path(d) / nombre).write_text(json.dumps(datos), "utf-8")
            inicial = entregar.armar(d, TRAZAS, NUCLEO, d, completa=True)
            juez = {"huella": inicial["juez"]["huella"], "respuestas": [
                {"pregunta": n, "resultado": "CUMPLE", "evidencia": "Comparado con P-01"} for n in range(1, 6)]}
            self.assertEqual(entregar.armar(d, TRAZAS, NUCLEO, d, juez)["estado"], "FICHA_LISTA")
            nueva = copy.deepcopy(NUCLEO)
            nueva["pendientes"][0]["en_pruebas"] = "AL_DIA"
            revisada = entregar.armar(d, TRAZAS, nueva, d, juez, completa=True)
            self.assertTrue(inicial["cambios"]["cambia"])
            self.assertEqual(revisada["cambios"]["sigue_igual"][0]["falta"], "PONER_EN_USO")
            self.assertNotEqual(inicial["juez"]["huella"], revisada["juez"]["huella"])
            self.assertEqual(revisada["estado"], "FALTA_REVISION")
            self.assertEqual(revisada["juez"]["respuestas"], [])

    def test_la_huella_vincula_el_comparativo_incremental(self):
        h = entregar.huella(FICHA, TRAZAS, NUCLEO, delta={"estado": "AL_DIA"})
        self.assertNotEqual(h, entregar.huella(FICHA, TRAZAS, NUCLEO, delta={"estado": "ACTUALIZAR"}))

    def test_la_huella_cambia_con_la_regla_y_no_con_la_hora(self):
        base = entregar.huella(FICHA, TRAZAS, NUCLEO)
        self.assertEqual(entregar.huella(FICHA, TRAZAS, {**NUCLEO, "leido_en": "2026-12-25"}), base)
        n = copy.deepcopy(NUCLEO)
        n["vigentes"][0]["version"] = 3
        self.assertNotEqual(entregar.huella(FICHA, TRAZAS, n), base)

    def test_el_juez_tiene_cinco_preguntas(self):
        texto = (RAIZ / "judges/mini_judge.md").read_text("utf-8").split("## ")[0]
        self.assertEqual([int(x[0]) for x in texto.splitlines() if x[:1].isdigit()], list(entregar.PREGUNTAS_DEL_JUEZ))

    def test_no_mezcla_negocios_ni_acepta_un_nucleo_vacio(self):
        self.assertEqual(self.armar({**NUCLEO, "negocio": "OTRO"})["estado"], "ENTRADA_INVALIDA")
        self.assertEqual(self.armar({**NUCLEO, "vigentes": []})["estado"], "ENTRADA_INVALIDA")


@unittest.skipIf(REPO is None, "sin copia del repositorio de Paulo")
class Validador(unittest.TestCase):
    def test_sus_fichas(self):
        esperado = {"sbx_saly_login": {"AVISA": 1, "APLAZADA": 1}, "sbx_saly_home": {"AVISA": 17}}
        for ficha, cuenta in esperado.items():
            filas, motivo = validador_externo.ejecutar(REPO, REPO / "analysis/fixtures" / ficha)
            self.assertIsNone(motivo)
            vistas = [f["severidad"] for f in filas]
            self.assertEqual({s: vistas.count(s) for s in set(vistas)}, cuenta)

    def test_boton_sin_accion_bloquea(self):
        origen = REPO / "analysis/fixtures/sbx_saly_login"
        with tempfile.TemporaryDirectory() as d:
            for p in origen.glob("*.json"):
                datos = json.loads(p.read_text("utf-8"))
                if p.name == "screen_contract.json":
                    next(e for e in datos["contract"]["context"]["elements"] if e.get("interaction")).pop("interaction")
                (Path(d) / p.name).write_text(json.dumps(datos), "utf-8")
            filas, motivo = validador_externo.ejecutar(REPO, d)
        self.assertIsNone(motivo)
        self.assertIn("BLOQUEA", [f["severidad"] for f in filas])


if __name__ == "__main__":
    unittest.main()
