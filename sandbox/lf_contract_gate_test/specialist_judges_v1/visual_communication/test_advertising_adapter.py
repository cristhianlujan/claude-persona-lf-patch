import copy, json, tempfile, unittest
from pathlib import Path
from unittest.mock import patch
import adapter as a

LENSES = ['communication_semantics','communication_semantics','perceptual_balance','perceptual_balance','text_density','visual_language','perceptual_balance','communication_semantics','production_instructions','visual_language']
ROWS = [{'id':f'VIS-D{i:02}.{j:02}','lens':lens} for i,lens in enumerate(LENSES,1) for j in range(1,4)]
ANTI = {'sha256':'fixture-anti','guidance':{'schema':'LF_VISUAL_ANTI_PATTERN_AI_GUIDANCE_V1','effect_authority':False,'mapped_criteria':['VIS-D06.02','VIS-D10.01','VIS-D09.01'],'judge_instruction':'Contextual patterns.'}}
AD = {'sha256':'fixture-ad','guidance':{'schema':'LF_ADVERTISING_ART_DIRECTION_GUIDANCE_V1','effect_authority':False,'facets':[{'id':k,'criterion':v} for k,v in a.ADVERTISING_FACETS.items()],'judge_instruction':'Contextual art direction.'}}

class TestAdvertising(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory(); self.addCleanup(tmp.cleanup)
        path=Path(tmp.name)/'rubric.json'
        path.write_text(json.dumps(dict(code='JUEZ_COMUNICACION_VISUAL_V1',version=1,status='CANDIDATO',effect_authority=False,criteria=ROWS)))
        ctx=patch.object(a,'RUBRIC_PATH',path);ctx.start();self.addCleanup(ctx.stop)
        self.base={'layers':[{'id':'scene'}],'lenses':list(dict.fromkeys(LENSES)),'instruction':'Base.'}
        self.art={'artistic_vision':{'territories':[{'name':'A','approach':'Scene A'}],'selected':'A'}}
        self.packet=a.specialize(self.base,self.art,anti_ai=ANTI,advertising=AD)
        self.response={'criteria':{x['id']:[dict(id='NOW',applicability='APLICA',phase='BLUEPRINT',reason='Relevant',trigger='Brief',evidence_required=['Plan'],status='PASS',layer_ids=['scene'],source_refs=['brief'],evidence='Fixture evidence',action='Preserve')] for x in ROWS}}
        for cid in ANTI['guidance']['mapped_criteria']:
            f=copy.deepcopy(self.response['criteria'][cid][0]);f['id']='ANTI_PATTERN_AI';self.response['criteria'][cid].append(f)
        for fid,cid in a.ADVERTISING_FACETS.items():
            f=copy.deepcopy(self.response['criteria'][cid][0]);f['id']=fid;self.response['criteria'][cid].append(f)
    def facet(self,fid):return next(f for f in self.response['criteria'][a.ADVERTISING_FACETS[fid]] if f['id']==fid)
    def project(self):return a.project(self.packet,self.response)
    def test_all_pass(self):
        self.assertEqual({x['status'] for x in self.project().values()},{'PASS'})
        self.assertEqual(len(self.packet['specialization']['rubric']['criteria']),30)
    def test_every_facet_required(self):
        for fid,cid in a.ADVERTISING_FACETS.items():
            with self.subTest(facet=fid):
                row=self.response['criteria'][cid]; f=self.facet(fid); row.remove(f)
                try:
                    with self.assertRaisesRegex(ValueError,'VISUAL_ADVERTISING_FACET_REQUIRED:'+fid):self.project()
                finally:row.append(f)
    def test_defect_veto(self):
        self.facet('ADVERTISING_CTA')['status']='ADJUST'
        self.assertEqual(self.project()['communication_semantics']['status'],'ADJUST')
    def test_uncertainty(self):
        self.facet('SELECTIVE_FOCUS').update(status='NOT_ASSESSABLE',applicability='INCIERTA')
        self.assertEqual(self.project()['text_density']['status'],'NOT_ASSESSABLE')
    def test_reference_required(self):
        self.facet('SPATIAL_DEPTH').update(status='NOT_ASSESSABLE',applicability='INCIERTA',layer_ids=[],source_refs=[])
        with self.assertRaisesRegex(ValueError,'VISUAL_ADVERTISING_SOURCE_REQUIRED'):self.project()
    def test_defer_not_allowed_as_substitute(self):
        self.facet('VISUAL_INTEGRATION').update(status=None,applicability='DIFERIDA',phase='RENDERED',layer_ids=[],source_refs=[],evidence='',action='')
        with self.assertRaisesRegex(ValueError,'VISUAL_ADVERTISING_FACET_REQUIRED'):self.project()
    def test_anti_ai_still_required(self):
        row=self.response['criteria']['VIS-D06.02'];row[:]=[f for f in row if f['id']!='ANTI_PATTERN_AI']
        with self.assertRaisesRegex(ValueError,'VISUAL_ANTI_AI_FACET_REQUIRED'):self.project()
    def test_guide_requires_anti_ai(self):
        with self.assertRaisesRegex(ValueError,'ADVERTISING_GUIDANCE_INVALID'):a.specialize(self.base,self.art,advertising=AD)
    def test_guide_mapping_rejected(self):
        guide=copy.deepcopy(AD);guide['guidance']['facets'][0]['criterion']='VIS-D01.02'
        with self.assertRaisesRegex(ValueError,'ADVERTISING_GUIDANCE_INVALID'):a.specialize(self.base,self.art,anti_ai=ANTI,advertising=guide)
    def test_prior_anti_ai_compatible(self):
        packet=a.specialize(self.base,self.art,anti_ai=ANTI)
        for fid,cid in a.ADVERTISING_FACETS.items():self.response['criteria'][cid].remove(self.facet(fid))
        self.assertNotIn('advertising_direction',packet)
        self.assertEqual({x['status'] for x in a.project(packet,self.response).values()},{'PASS'})

if __name__=='__main__':unittest.main(verbosity=2)
