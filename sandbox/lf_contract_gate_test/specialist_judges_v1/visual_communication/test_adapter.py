import copy,json,unittest,tempfile
from unittest.mock import patch
from pathlib import Path
import adapter as a
lens=['communication_semantics','communication_semantics','perceptual_balance','perceptual_balance','text_density','visual_language','perceptual_balance','communication_semantics','production_instructions','visual_language']
rows=[{'id':f'VIS-D{i:02}.{j:02}','lens':l} for i,l in enumerate(lens,1) for j in range(1,4)]
class Check(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory(); self.addCleanup(tmp.cleanup)
        fixture=Path(tmp.name)/"rubric.json"
        fixture.write_text(json.dumps(dict(code="JUEZ_COMUNICACION_VISUAL_V1",version=1,status="CANDIDATO",effect_authority=False,criteria=rows)))
        ctx=patch.object(a,"RUBRIC_PATH",fixture);ctx.start();self.addCleanup(ctx.stop)
        self.p=a.specialize({'layers':[{'id':'scene'}],'lenses':list(dict.fromkeys(lens)),'instruction':'Legacy guidance. Por cada lente, devuelve PASS.','criterion_fields':['status']},{'artistic_vision':{'territories':[{'name':'A','approach':'Story A','rationale':'not for judge'},{'name':'B','approach':'Story B'}],'selected':'A'}})
        self.r={'criteria':{x['id']:[dict(id='NOW',applicability='APLICA',phase='BLUEPRINT',reason='Relevant',trigger='Brief',evidence_required=['Plan'],status='PASS',layer_ids=['scene'],source_refs=['brief'],evidence='Fixture evidence',action='Preserve')] for x in rows}}
    def f(self,k): return self.r['criteria'][k][0]
    def project(self): return a.project(self.p,self.r)
    def test_pass_and_specialization(self):
        self.assertEqual({v['status'] for v in self.project().values()},{'PASS'})
        self.assertEqual(len(self.p['specialization']['rubric']['criteria']),30)
        self.assertNotIn('Por cada lente, devuelve',self.p['instruction'])
        self.assertEqual(self.p['exploration']['territories'][0],{'name':'A','approach':'Story A'})
    def test_material_defect(self):
        self.f('VIS-D06.01').update(status='ADJUST',evidence='UI signals',action='Editorial relationship')
        self.assertEqual(self.project()['visual_language']['status'],'ADJUST')
        self.assertIn('VIS-D06.01',self.project()['visual_language']['action'])
    def test_no_layer_but_source(self):
        self.f('VIS-D10.02').update(status='ADJUST',layer_ids=[],source_refs=['exploration'])
        self.assertEqual(self.project()['visual_language']['status'],'ADJUST')
    def test_uncertainty(self):
        self.f('VIS-D05.03').update(applicability='INCIERTA',status='NOT_ASSESSABLE')
        self.assertEqual(self.project()['text_density']['status'],'NOT_ASSESSABLE')
    def test_omission(self):
        del self.r['criteria']['VIS-D10.03']
        with self.assertRaisesRegex(ValueError,'VISUAL_CRITERION_COVERAGE'): self.project()
    def test_invalid_reference(self):
        self.f('VIS-D06.01')['source_refs']=['invented']
        with self.assertRaisesRegex(ValueError,'VISUAL_SOURCE_REF'): self.project()
    def test_missing_material_reference(self):
        self.f('VIS-D06.01').update(status='ADJUST',layer_ids=[],source_refs=[])
        with self.assertRaisesRegex(ValueError,'VISUAL_ACTIVE_EVIDENCE_REF'): self.project()
    def test_current_duty_hidden(self):
        self.f('VIS-D06.01').update(applicability='NO_APLICA',status=None,evidence_required=[],layer_ids=[],source_refs=[],evidence='',action='')
        with self.assertRaisesRegex(ValueError,'VISUAL_CURRENT_DUTY_HIDDEN'): self.project()
    def test_legitimate_exclusion(self):
        self.f('VIS-D07.02').update(applicability='NO_APLICA',status=None,evidence_required=[],layer_ids=[],source_refs=[],evidence='',action='')
        self.assertEqual(self.project()['perceptual_balance']['status'],'PASS')
    def test_deferred_facet(self):
        f=copy.deepcopy(self.f('VIS-D08.01')); f.update(id='FUTURE',applicability='DIFERIDA',phase='RENDERED',status=None,evidence_required=['PNG'],layer_ids=[],source_refs=[],evidence='',action='')
        self.r['criteria']['VIS-D08.01'].append(f)
        self.assertEqual(self.project()['communication_semantics']['status'],'PASS')
    def test_false_pass_on_future(self):
        self.f('VIS-D08.01').update(applicability='DIFERIDA',phase='RENDERED')
        with self.assertRaisesRegex(ValueError,'VISUAL_INACTIVE_VERDICT'): self.project()
    def test_wrong_phase(self):
        self.f('VIS-D06.01').update(applicability='DIFERIDA',phase='RENDERED')
        with self.assertRaisesRegex(ValueError,'VISUAL_PHASE'): self.project()
    def test_uncertain_false_pass(self):
        self.f('VIS-D05.03').update(applicability='INCIERTA',status='PASS')
        with self.assertRaisesRegex(ValueError,'VISUAL_ACTIVE_VERDICT'): self.project()
    def test_contradictory_exclusion(self):
        f=copy.deepcopy(self.f('VIS-D07.02')); f.update(id='N/A',applicability='NO_APLICA',status=None,evidence_required=[],layer_ids=[],source_refs=[],evidence='',action='')
        self.r['criteria']['VIS-D07.02'].append(f)
        with self.assertRaisesRegex(ValueError,'VISUAL_EXCLUSION_CONTRADICTORY'): self.project()
if __name__=='__main__': unittest.main(verbosity=2)
