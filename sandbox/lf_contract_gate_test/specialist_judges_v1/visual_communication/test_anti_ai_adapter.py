import copy
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import adapter as a

MAPPING = ['communication_semantics','communication_semantics','perceptual_balance','perceptual_balance','text_density','visual_language','perceptual_balance','communication_semantics','production_instructions','visual_language']
ROWS = [{'id':f'VIS-D{i:02}.{j:02}','lens':lens} for i,lens in enumerate(MAPPING,1) for j in range(1,4)]
TARGETS = ['VIS-D06.02','VIS-D10.01','VIS-D09.01']
GUIDE = {'sha256':'fixture','guidance':{'schema':'LF_VISUAL_ANTI_PATTERN_AI_GUIDANCE_V1','effect_authority':False,'mapped_criteria':TARGETS,'judge_instruction':'Evaluate context, not automatic prohibition.'}}

class AntiPattern(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory(); self.addCleanup(tmp.cleanup)
        path=Path(tmp.name)/'rubric.json'
        path.write_text(json.dumps(dict(code='JUEZ_COMUNICACION_VISUAL_V1',version=1,status='CANDIDATO',effect_authority=False,criteria=ROWS)))
        ctx=patch.object(a,'RUBRIC_PATH',path);ctx.start();self.addCleanup(ctx.stop)
        self.base={'layers':[{'id':'scene'}],'lenses':list(dict.fromkeys(MAPPING)),'instruction':'Base.'}
        self.art={'artistic_vision':{'territories':[{'name':'A','approach':'Scene A'}],'selected':'A'}}
        self.packet=a.specialize(self.base,self.art,anti_ai=GUIDE)
        self.response={'criteria':{x['id']:[dict(id='NOW',applicability='APLICA',phase='BLUEPRINT',reason='Relevant',trigger='Brief',evidence_required=['Plan'],status='PASS',layer_ids=['scene'],source_refs=['brief'],evidence='Fixture evidence',action='Preserve')] for x in ROWS}}
        for cid in TARGETS:
            f=copy.deepcopy(self.response['criteria'][cid][0]);f['id']='ANTI_PATTERN_AI';self.response['criteria'][cid].append(f)
    def facet(self,cid='VIS-D10.01'): return self.response['criteria'][cid][-1]
    def project(self): return a.project(self.packet,self.response)
    def test_contextual_pass(self):
        self.assertEqual({x['status'] for x in self.project().values()},{'PASS'})
        self.assertEqual(self.packet['anti_pattern_ai'],GUIDE)
        self.assertEqual(len(self.packet['specialization']['rubric']['criteria']),30)
    def test_visual_defect_veto(self):
        self.facet().update(status='ADJUST',evidence='Generic unrelated structure',action='Reinterpret composition')
        self.assertEqual(self.project()['visual_language']['status'],'ADJUST')
        self.assertIn('ANTI_PATTERN_AI',self.project()['visual_language']['action'])
    def test_instruction_defect_veto(self):
        self.facet('VIS-D09.01').update(status='ADJUST')
        self.assertEqual(self.project()['production_instructions']['status'],'ADJUST')
    def test_missing_facet(self):
        self.response['criteria']['VIS-D10.01'].pop()
        with self.assertRaisesRegex(ValueError,'VISUAL_ANTI_AI_FACET_REQUIRED'):self.project()
    def test_missing_evidence_reference(self):
        self.facet().update(status='NOT_ASSESSABLE',applicability='INCIERTA',source_refs=[],layer_ids=[])
        with self.assertRaisesRegex(ValueError,'VISUAL_ANTI_AI_SOURCE_REQUIRED'):self.project()
    def test_uncertainty_blocks_pass(self):
        self.facet().update(status='NOT_ASSESSABLE',applicability='INCIERTA')
        self.assertEqual(self.project()['visual_language']['status'],'NOT_ASSESSABLE')
    def test_cannot_exclude_facet(self):
        self.facet().update(applicability='NO_APLICA',status=None,evidence_required=[],layer_ids=[],source_refs=[],evidence='',action='')
        with self.assertRaisesRegex(ValueError,'VISUAL_ANTI_AI_FACET_REQUIRED'):self.project()
    def test_duplicate_facet(self):
        self.response['criteria']['VIS-D10.01'].append(copy.deepcopy(self.facet()))
        with self.assertRaisesRegex(ValueError,'VISUAL_FACET_ID_REASON'):self.project()
    def test_legacy_without_overlay(self):
        p=a.specialize(self.base,self.art)
        for cid in TARGETS:self.response['criteria'][cid].pop()
        self.assertNotIn('anti_pattern_ai',p)
        self.assertEqual({x['status'] for x in a.project(p,self.response).values()},{'PASS'})
    def test_wrong_guide_mapping(self):
        g=copy.deepcopy(GUIDE);g['guidance']['mapped_criteria'].pop()
        with self.assertRaisesRegex(ValueError,'ANTI_AI_GUIDANCE_INVALID'):a.specialize(self.base,self.art,anti_ai=g)

if __name__=='__main__':unittest.main(verbosity=2)
