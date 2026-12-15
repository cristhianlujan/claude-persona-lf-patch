"""Adversarial checks of the raster judge, not visual certification."""
from pathlib import Path
import copy, hashlib, io, json, os, sys, tempfile, unittest, zipfile
from unittest.mock import patch
from PIL import Image, ImageDraw, PngImagePlugin, ImageChops
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'scripts'))
from saly_blind_judge import evaluate, inspect_raster
from saly_blind_anchor_preflight import cross_bind, digest, verified_archive_payload

class BlindTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.dir=Path(self.tmp.name)
        self.rubric=json.loads((ROOT/'sandbox_runs/saly_v04_final/blind_rubric_v1.json').read_text())
        self.spec=self.rubric['channels']['MOBILE'];self.png=self.dir/self.spec['file']
        self.text=' '.join(self.spec['critical_phrases'])
        Image.new('RGB',tuple(self.spec['dimensions']),'white').save(self.png)
    def tearDown(self):self.tmp.cleanup()
    def check(self):return inspect_raster(self.png,self.spec,self.rubric,read_text=lambda _:self.text)
    def test_positive_is_bounded(self):
        x=self.check();self.assertTrue(all(v=='PASS' for v in x['checks'].values()));self.assertEqual(x['all_elements_authorized'],'UNVERIFIED')
    def test_dark_surface_alarm(self):
        im=Image.open(self.png);ImageDraw.Draw(im).rectangle((0,0,50,50),fill='#0F1E2E');im.save(self.png)
        self.assertEqual(self.check()['checks']['dark_square_alarm'],'FAIL')
    def test_focal_over_cap(self):
        Image.new('RGB',tuple(self.spec['dimensions']),'#00C853').save(self.png)
        self.assertEqual(self.check()['checks']['focal_exact_pixel_alarm'],'FAIL')
    def test_unapproved_color_alarm(self):
        Image.new('RGB',tuple(self.spec['dimensions']),'#FF0000').save(self.png)
        self.assertEqual(self.check()['checks']['unknown_solid_color_alarm'],'FAIL')
    def test_missing_text(self):
        self.text='';self.assertEqual(self.check()['checks']['critical_copy_readback'],'FAIL')
    def test_bad_dimensions(self):
        Image.new('RGB',(8,8),'white').save(self.png)
        with self.assertRaisesRegex(ValueError,'BLIND_DIMENSIONS'):self.check()
    def test_pack_excludes_construction_metadata(self):
        p=self.dir/'rubric.json';p.write_text(json.dumps(self.rubric))
        (self.dir/'producer_verdict.json').write_text('{}')
        with self.assertRaisesRegex(ValueError,'BLIND_PACK_CONTENTS'):evaluate(self.dir,p,read_text=lambda _:self.text)
    def test_rubric_drift(self):
        trusted=self.dir/'trusted.json';trusted.write_text(json.dumps(self.rubric));pack=self.dir/'pack';pack.mkdir()
        for spec in self.rubric['channels'].values():Image.new('RGB',tuple(spec['dimensions']),'white').save(pack/spec['file'])
        (pack/'rubric.json').write_text('{}')
        with self.assertRaisesRegex(ValueError,'BLIND_RUBRIC_DRIFT'):evaluate(pack,trusted,read_text=lambda _:self.text)
    def test_archive_exact_and_tampered(self):
        b=io.BytesIO()
        with zipfile.ZipFile(b,'w') as z:z.writestr('receipt.json','{"fixture":true}')
        raw=b.getvalue();a={'digest':'sha256:'+hashlib.sha256(raw).hexdigest()}
        self.assertEqual(verified_archive_payload(a,raw),{'fixture':True})
        with self.assertRaisesRegex(ValueError,'BLIND_ARTIFACT_ARCHIVE_HASH'):verified_archive_payload(a,raw+b'x')
    def test_producer_export_is_blind_and_parseable(self):
        from run_saly_p5_candidate_rollback import export_blind_evidence, CHANNELS
        files={};rows=[]
        for name,(channel,_,_,_) in CHANNELS.items():
            spec=self.rubric['channels'][channel];p=self.dir/spec['file']
            metadata=PngImagePlugin.PngInfo();metadata.add_text('construction','must not leak')
            Image.new('RGB',tuple(spec['dimensions']),'white').save(p,pnginfo=metadata)
            files[name]=p;rows.append({'channel':channel,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
        pack=self.dir/'blind';receipt=self.dir/'separate'/'receipt.json'
        payload={'asset_scope':'SYNTHETIC_CI','rollback':'PASS','residual_rows':0,'receipts':rows}
        with patch.dict(os.environ,{'P5_BLIND_PACK_DIR':str(pack),'P5_BLIND_PRODUCER_RECEIPT':str(receipt)}):
            export_blind_evidence(files,payload)
        self.assertEqual({p.name for p in pack.iterdir()},{p.name for p in files.values()}|{'rubric.json'})
        self.assertEqual(json.loads(receipt.read_text()),payload)
        self.assertEqual(receipt.read_bytes()[-1:],bytes([10]))
        for name,(channel,_,_,_) in CHANNELS.items():
            src=files[name]; out=pack/src.name; binding=payload['blind_raster_bindings'][channel]
            self.assertEqual(binding['source_sha256'],hashlib.sha256(src.read_bytes()).hexdigest())
            self.assertEqual(binding['blind_sha256'],hashlib.sha256(out.read_bytes()).hexdigest())
            self.assertNotEqual(binding['source_sha256'],binding['blind_sha256'])
            self.assertNotIn(b'must not leak',out.read_bytes())
            with Image.open(src) as x, Image.open(out) as y:
                self.assertIsNone(ImageChops.difference(x.convert('RGB'),y.convert('RGB')).getbbox())
            self.assertTrue(binding['pixel_equivalent'])
    def test_crossed_candidate_rejected(self):
        names=['MOBILE','WEB_B2B','SLIDE','SOCIAL'];p={'status':'PASS','rollback':'PASS','residual_rows':0,'asset_scope':'SYNTHETIC_CI','receipts':[{'channel':n,'sha256':'a'*64,'status':'PASS','asset_scope':'SYNTHETIC_CI'} for n in names]}
        p['blind_raster_bindings']={n:{'source_sha256':'a'*64,'blind_sha256':'a'*64,'pixel_equivalent':True} for n in names}
        j={'schema_version':'LF_HARNESS_BLIND_ASSURANCE_V1','status':'PASS','scope':'SYNTHETIC_RASTER_TECHNICAL_ONLY','independence_attested':False,'semantic_verdict':'UNVERIFIED','ledger_anchored':False,'rubric_sha256':'b'*64,'channels':{n:{'sha256':'a'*64,'checks':{'test':'PASS'}} for n in names}}
        j['receipt_sha256']=digest(j);cross_bind(p,j,'b'*64)
        bad=copy.deepcopy(j);bad['channels']['MOBILE']['sha256']='c'*64;bad.pop('receipt_sha256');bad['receipt_sha256']=digest(bad)
        with self.assertRaisesRegex(ValueError,'BLIND_PNG_HASH_CROSS_BIND'):cross_bind(p,bad,'b'*64)
        bad=copy.deepcopy(j);bad['independence_attested']=True
        with self.assertRaisesRegex(ValueError,'BLIND_JUDGE_SCOPE'):cross_bind(p,bad,'b'*64)

if __name__=='__main__':unittest.main()
