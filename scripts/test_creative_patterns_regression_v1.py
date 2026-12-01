"""Frozen baseline parity, independent from production.
Baseline Git blob: 64576ac995fa57196d643b09b51bcd02c2f36717.
The digest is from 60 exact HTML + literal-list comparisons against that blob.
2026-11-30: digest renovado por la piel aprobada SALY (cambio de diseño aprobado por el dueño); LF sin cambios.
2026-11-30 (noche): digest renovado por la biblioteca de ilustraciones GPT por concepto.
"""
import hashlib
import json
import unittest
import creative_patterns_v1 as p

CASES = [
    ('SOLICITAR_ADELANTO_V1',{'Title':'Solicitud','Disponible':'Disponible: S/ 500','Pregunta':'Elegir','Emergencia':'S/ 99 Emergencia','Recomendado':'S/ 299 Recomendado','Maximo':'S/ 500 Máximo','OtroMonto':'Otro monto · 100','Comision':'Comisión  S/ 5','Restante':'Restante  S/ 201','Tarifa':'Tarifa','Tarifario':'Ver','CTA':'Continuar'},{}),
    ('HOME_COMPACTO_V1',{'Saludo':'Hola','Disponible':'Disponible','Monto':'S/ 500','Descuento':'Próximo descuento','Ayuda':'Ayuda','CTA':'Continuar'},{}),
    ('LF_TU_OFERTA_V1',{'Traslado':'Tu deuda de A pasa a B','Titulo':'Oferta','Cuota':'S/ 99','Plazo':'12 meses','Total':'S/ 1000','Carta':'Documento','CTA':'Continuar'},{}),
    ('FLOW_VERIFY_OTP_V1',{'Titulo':'Verificación','Subtitulo':'Confirma','Fila1':'Monto  S/ 299','OtpLabel':'Código','OtpTexto':'Enviado a','OtpDestino':'correo','Reenvio':'No llegó','ReenvioAccion':'Reenviar','CTA':'Validar'},{}),
    ('FLOW_RESULT_V1',{'Titulo':'Resultado','Mensaje':'Hecho','Fila1':'Monto  S/ 299','FilaAccion':'Detalle','CTA':'Continuar'},{}),
    ('FLOW_TIMELINE_V1',{'Titulo':'Seguimiento','Subtitulo':'Estado','Fila1':'Monto  S/ 299','Paso1T':'Inicio','Paso1D':'Listo','Paso2T':'Fin','Paso2D':'En curso','NotaT':'Tiempo','NotaV':'5 min','CTA':'Continuar'},{'steps':['done','active']}),
]
CASES += [
    (CASES[0][0],dict(CASES[0][1],Error='Error',ErrorDetalle='Detalle'),{'field_error':True}),
    (CASES[3][0],dict(CASES[3][1],Error='Error',ErrorDetalle='Detalle'),{'otp_error':True}),
    (CASES[4][0],{k:v for k,v in CASES[4][1].items() if k!='CTA'},{'icon':'field_error'}),
    (CASES[5][0],dict(CASES[5][1],HojaTitulo='Aviso',HojaTexto='Detalle',HojaPregunta='¿Qué hacer?',Hoja1='Paso',HojaAviso='Aviso'),{'steps':['error','pending'],'sheet':True}),
]

class Regression(unittest.TestCase):
    def test_frozen_baseline_60(self):
        hashes = {}
        for idx,(layout,copy,visual) in enumerate(CASES):
            business = 'LF' if layout.startswith('LF_') else 'SALY-001'
            roles = p.THEME_ROLES['LF' if business=='LF' else 'SALY']
            for w,h in [(390,844),(1086,1448)]:
                spec = dict(layout=layout,business=business,copy=copy,visual=visual,width=w,height=h,cta_bg='#008200',cta_fg='#FFFFFF',tokens={v:'#123456' for v in roles.values()})
                for v in p.RECIPES[layout]['variants']:
                    result = p.build(spec,'testlogo',v)
                    hashes[f'{idx}:{w}x{h}:{v}'] = hashlib.sha256(json.dumps(result,ensure_ascii=False,separators=(',',':')).encode()).hexdigest()
        self.assertEqual(len(hashes),60)
        self.assertEqual(hashlib.sha256((json.dumps(hashes,indent=2)+'\n').encode()).hexdigest(),'369b47ebd94e948e300ac51cebd1a718d160e743f438a6cd9233bd68dd6f03db')

    def test_independent_blocks(self):
        self.assertEqual(p.COMPONENTS['code_cells'](4,True).count('<span></span>'),4)
        with self.assertRaisesRegex(ValueError,'RENDER_CODE_CELLS_INVALID'):
            p.b_code_cells(0)
        self.assertIn('margin:0',p.COMPONENTS['status_ring']('check','#123456','#FFFFFF',True))
        timeline = p.COMPONENTS['timeline']([('pending','Paso',None)],{})
        self.assertIn('data-literal="Paso"',timeline)
        with self.assertRaisesRegex(SystemExit,'RENDER_VISUAL_UNSUPPORTED'):
            p.b_timeline([('invalid','Paso',None)],{})

if __name__ == '__main__':
    unittest.main()
