"""Font producer proof only. Reuses existing P5 renderer, resource pins, V3 OTF provision and browser.
No font resource approval or Home production compositor admission is claimed.
"""
import hashlib,json,os,sys
from pathlib import Path
from io import BytesIO
from html import escape
from PIL import ImageFont
from playwright.sync_api import sync_playwright
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'scripts'))
import saly_p5_chat_delivery_v1 as chat
import saly_p5_official_sources_v1 as official
# Verified previous existing CI V3 receipt, artifact 18001785536 sha256
# 435c8a00c573cbfd05c4a8300fe366c4dfa1f266957c8d8cf247dcd36206c2cc.
# These are candidate resource pins for that producer, not new approved identity values.
OTF={400:'d4f2b9e148059a15f014cb0f0b8fea8cd11bfa447dd483bedf1b0adc0e2ba799',
     500:'6c222ed2c3660524dd0c14fb745e00fee65c5361ab28f60fba6730bf4e648763',
     600:'0a4d30778fa2dc239368d90fd854b88b27e7ede737450da72686a90eca66f02c',
     700:'9fc6261e817d0b1b2bf1953d8799bb1c837d11aeebbf83ae352e7b4d6de6425d'}
STYLE={400:'Regular',500:'Medium',600:'SemiBold',700:'Bold'}
def sha(b):return hashlib.sha256(b).hexdigest()
def browser_probe(resources,samples=None):
 """Actual browser font readback for separate P5 and Home samples; no site writes."""
 css=[];markup=[];routes={}
 for lane in ('P5','HOME'):
  for weight,raw in resources.items():
   if samples is not None and (lane,weight) not in samples:continue
   sample='SALY · Acción y gestión 0123' if samples is None else samples[(lane,weight)]
   url='https://saly-assets.invalid/font-probe/'+lane+'/'+str(weight)
   routes[url]=raw;alias='SALYProbe'+lane
   css.append(f"@font-face{{font-family:{alias};src:url('{url}');font-weight:{weight};font-style:normal;font-display:block}}")
   markup.append(f'<p id="{lane}-{weight}" style="font-family:{alias};font-weight:{weight};font-synthesis:none;font-size:24px">{escape(sample)}</p>')
  markup.append(f'<p id="{lane}-missing" style="font-family:SALYAbsent{lane},serif;font-weight:600;font-synthesis:none;font-size:24px">SALY</p>')
 html='<style>'+''.join(css)+'</style>'+''.join(markup)
 with sync_playwright() as p:
  browser=p.chromium.launch(executable_path=os.environ.get('SALY_CHROMIUM_PATH','/usr/bin/chromium'),args=['--no-sandbox','--disable-gpu'])
  try:
   page=browser.new_page()
   def local(route):
    raw=routes.get(route.request.url)
    if raw is None:route.abort()
    else:route.fulfill(content_type='font/otf' if raw[:4]==b'OTTO' else 'font/ttf',body=raw,headers={'access-control-allow-origin':'*'})
   page.route('**/*',local)
   page.set_content(html,wait_until='load');page.evaluate('document.fonts.ready')
   session=page.context.new_cdp_session(page)
   session.send('DOM.enable');session.send('CSS.enable');doc=session.send('DOM.getDocument')['root']['nodeId']
   result=[]
   for lane in ('P5','HOME'):
    for w in [*resources,'missing']:
     if w!='missing' and samples is not None and (lane,w) not in samples:continue
     selector=f'#{lane}-{w}';nid=session.send('DOM.querySelector',{'nodeId':doc,'selector':selector})['nodeId']
     faces=session.send('CSS.getPlatformFontsForNode',{'nodeId':nid})['fonts']
     if w=='missing':
      assert faces and all(not f['isCustomFont'] for f in faces),faces
      continue
     assert faces and all(f['isCustomFont'] and 'Inter' in f['familyName'] and f['glyphCount']>0 for f in faces),faces
     result.append({'lane':lane,'weight':w,'sha256':sha(resources[w]),'font_faces':faces,'fallback':False})
   return result
  finally:browser.close()

def verify(bindings,receipt):
 snapshot,_=official.load();identity=official.typography(snapshot)
 assert identity['family']=='Inter' and identity['approved_weights']==[400,600,700] and identity['pending_weights']==[500]
 resources={}
 for w in identity['approved_weights']:
  spec=bindings['fonts'][str(w)];raw=Path(spec['path']).read_bytes()
  assert sha(raw)==spec['sha256']==OTF[w],(w,sha(raw))
  assert receipt['resources']['font:'+str(w)]=={'sha256':OTF[w],'status':'LOCAL_CANDIDATE_FONT'}
  family,style=ImageFont.truetype(BytesIO(raw),20).getname()
  assert family=='Inter' and style.replace(' ','')==STYLE[w],(w,family,style)
  resources[w]=raw
 assert receipt['effect_authority'] is False and receipt['semantic_qa']=='NOT_RUN'
 assert all(x['font_ready'] for x in receipt['layers'])
 # 500 bytes may exist but the token is pending. Treat variant Inter Display separately.
 assert 500 not in resources
 result=browser_probe(resources)
 assert len(result)==6
 return {'resource_producer':'EXISTING_V3_CI_OTF','pins_match':True,'approved_weights':identity['approved_weights'],'pending_weights':identity['pending_weights'],'samples':result,'missing_face_fallback_detected':2,'p5_v3_real_render_receipt':receipt['png_sha256'],'home_scope':'BROWSER_SPECIMEN_NOT_HOME_COMPOSITOR','chat_renderer_600':'NO_EXISTING_PIN','inter_display':'NO_RESOURCE_ATTESTATION','effect_authority':False,'production_write':False}
if __name__=='__main__':
 # Local chat renderer: exact preexisting TTF pins, real Pillow and browser.
 folder=Path('/usr/share/fonts/truetype/artifacts/inter')
 files={400:folder/'Inter_400Regular.ttf',700:folder/'Inter_700Bold.ttf'}
 data={}
 for w,p in files.items():
  face,digest=chat.font('Inter',{'peso':w,'px':24},files);assert digest==chat.ASSETS[('Inter',w)]
  name,style=face.getname();assert name=='Inter' and style.replace(' ','')==STYLE[w]
  data[w]=p.read_bytes()
 assert ('Inter',600) not in chat.ASSETS
 assert ('Inter',500) not in chat.ASSETS
 try:chat.font('Inter',{'peso':600,'px':24},{600:files[700]})
 except ValueError:pass
 else:raise AssertionError('wrong weight admitted')
 print(json.dumps({'local_chat_pins':sorted(data),'samples':[] if '--local-pillow' in sys.argv else browser_probe(data),'weight_600_rejected':True},ensure_ascii=False))
