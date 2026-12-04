import copy,json,unittest
from piloto_completo_4666 import req,raw,ctx,stage,CAT,C,SOURCE,anchors,raw_assign,result
from seleccion_completa import preparar,validar,preparar_paquete
from selector_v2 import Rechazo
from aplicabilidad import preparar_etapas
from selector import Rechazo as RechazoEtapa

class CoberturaCompleta(unittest.TestCase):
    def validar(self, change=lambda d:None, **kwargs):
        d=json.loads(raw);change(d)
        return validar(kwargs.get('req',req),json.dumps(d),kwargs.get('ctx',ctx),kwargs.get('stage',stage),kwargs.get('catalogo',CAT),C,kwargs.get('source',SOURCE),kwargs.get('anchors',anchors))
    def row(self,d,code):return next(x for x in d['decisiones'] if x['criterio']==code)
    def test_01_total(self):
        r=self.validar();self.assertEqual(r['receipt']['criterios_totales'],52); self.assertEqual([len(r['plan'][k]) for k in ('activas','diferidas','excluidas','inciertas')],[23,9,20,0]);self.assertEqual(len(result['proyeccion'][0]['criterios']),23)
    def test_02_missing(self):
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_CRITERIO_OMITIDO$'):self.validar(lambda d:d['decisiones'].pop())
    def test_03_duplicate(self):
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_CRITERIO_INVALIDO_O_DUPLICADO$'):self.validar(lambda d:d['decisiones'].append(d['decisiones'][0]))
    def test_04_invented(self):
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_CRITERIO_INVALIDO_O_DUPLICADO$'):self.validar(lambda d:d['decisiones'][0].update(criterio='DAT-Z99.99'))
    def test_05_anchor_excluded(self):
        def change(d):self.row(d,'DAT-I01.03')['facetas'][0].update(estado='NO_APLICA',evidencia_requerida=[])
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_DEBER_ACTUAL_OCULTO$'):self.validar(change)
    def test_06_anchor_deferred(self):
        def change(d):self.row(d,'DAT-I01.03')['facetas'][0].update(estado='DIFERIDA',etapa='INTEGRACION')
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_DEBER_ACTUAL_OCULTO$'):self.validar(change)
    def test_07_defer_current(self):
        def change(d):self.row(d,'DAT-I01.05')['facetas'][0].update(estado='DIFERIDA')
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_DIFERIMIENTO_INVALIDO$'):self.validar(change)
    def test_08_activate_future(self):
        def change(d):self.row(d,'DAT-P01.03')['facetas'][0].update(estado='APLICA')
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_ETAPA_INVALIDA$'):self.validar(change)
    def test_09_missing_evidence_type(self):
        def change(d):self.row(d,'DAT-I01.05')['facetas'][0].update(evidencia_requerida=[])
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_EVIDENCIA$'):self.validar(change)
    def test_10_unknown_blocks(self):
        def change(d):self.row(d,'DAT-I01.03')['facetas'][0].update(estado='INCIERTA')
        d=json.loads(raw);change(d);r=preparar_paquete(req,json.dumps(d),ctx,stage,CAT,C,SOURCE,anchors);self.assertEqual(r['plan']['estado'],'BLOQUEADO');self.assertNotIn('selection_request',r)
    def test_11_mixed_current_future(self):
        def change(d):self.row(d,'DAT-V01.05')['facetas'].append({'id':'FUTURA','estado':'DIFERIDA','etapa':'OPERACION','faceta':'Auditoría de nuevo escritor operativo','motivo':'No existe en alcance','activador':'Alta de escritor','evidencia_requerida':['TRAZA']})
        r=self.validar(change);self.assertEqual(r['receipt']['facetas_totales'],53);self.assertEqual(len(r['plan']['activas']),23);self.assertEqual(len(r['plan']['diferidas']),10)
    def test_12_contradictory_exclusion(self):
        def change(d):self.row(d,'DAT-V01.05')['facetas'].append({'id':'NADA','estado':'NO_APLICA','etapa':'CONSTRUCCION','faceta':'Auditoría no aplicable','motivo':'No aplica','activador':'No aplica','evidencia_requerida':[]})
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_EXCLUSION_CONTRADICTORIA$'):self.validar(change)
    def test_13_source_hash(self):
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_FUENTE_HASH$'):self.validar(source=SOURCE+b' ')
    def test_14_scope_change(self):
        other=copy.deepcopy(ctx);other['candidato']['alcance']+=' cambiado';s=json.loads(stage);s['request_hash']=preparar_etapas(other)['request_hash'];
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_CONTEXTO_OBSOLETO$'):self.validar(ctx=other,stage=json.dumps(s))
    def test_15_anchors_missing(self):
        a=copy.deepcopy(anchors);del a['DAT-I01.03']
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_ANCLAS_OMITIDAS$'):self.validar(anchors=a)
    def test_16_downstream_binding(self):
        d=json.loads(raw);self.row(d,'DAT-M01.03')['facetas'][0]['motivo']+=' cambiado'
        with self.assertRaisesRegex(Rechazo,'^RESULTADO_IDENTIDAD$'):preparar_paquete(req,json.dumps(d),ctx,stage,CAT,C,SOURCE,anchors,raw_assign)
    def test_17_duplicate_facet(self):
        def change(d):r=self.row(d,'DAT-I01.03');r['facetas'].append(copy.deepcopy(r['facetas'][0]))
        with self.assertRaisesRegex(Rechazo,'^COMPLETA_FACETA_DUPLICADA$'):self.validar(change)
    def test_18_prior_stages(self):
        s=json.loads(stage);s['etapas']=['DISENO']
        with self.assertRaisesRegex(RechazoEtapa,'^ETAPA_REQUERIDA_OMITIDA$'):preparar(ctx,json.dumps(s),CAT,C,SOURCE,anchors)
if __name__=='__main__':unittest.main()
