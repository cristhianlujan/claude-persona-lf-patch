"""Synthetic sandbox consumer transport; no network, no real admission or effect authority."""
import hashlib
import importlib.util
import json
import sys
from pathlib import Path

ROOT=Path(__file__).resolve().parents[2]
P5=ROOT/'scripts/saly_p5_chat_delivery_v1.py'
UI=ROOT/'skills/visual_direction/runtime/revisar.py'
PINS={P5:'ab8ec9d6fcc99d84cb822cbde27edf696705e856',UI:'045782a1b2239871d9ca6afa17203ff65fd67cfb'}
def load(path):
    b=path.read_bytes()
    assert hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()==PINS[path]
    spec=importlib.util.spec_from_file_location(path.stem,path)
    m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m);return m
def emit(x):
    print(json.dumps(x,separators=(',',':')),flush=True)
def rpc(a,b):
    emit({'request':{'foreground':list(a),'background':list(b)}})
    r=json.loads(sys.stdin.readline())
    assert r['status']=='COMPLETED' and r['skill_run_id'] and r['evidence_ref']
    return r['output']['ratio']
class Pixel:
    # Minimal single-pixel input, not an image/brand compliance test.
    def __init__(self,color,mode='RGB'):self.color=color;self.mode=mode;self.size=(1,1)
    def crop(self,box):assert box==(0,0,1,1);return self
    def convert(self,mode):assert mode==self.mode;return self
    def getdata(self):return [self.color]
def rgb(s):return tuple(int(s[i:i+2],16) for i in (1,3,5))
if sys.argv[1]=='provider':
    p=json.loads(sys.stdin.read())
    assert set(p)=={'foreground','background'}
    assert all(isinstance(v,list) and len(v)==3 and all(type(i)is int and 0<=i<=255 for i in v) for v in p.values())
    emit({'ratio':load(P5).contraste_rgb(p['foreground'],p['background'])})
elif sys.argv[1]=='P5':
    m=load(P5);m.contraste_rgb=rpc
    out=[]
    for bg in [(255,255,255),(0,0,0)]:
        result=m.medir_contraste_logo(Pixel(bg),Pixel((0,0,0)),Pixel((0,0,0,255),'RGBA'),(0,0,1,1),{'#000000':{'minimo':4.5}})
        out.append(result['#000000'])
    assert [r['cumple'] for r in out]==[True,False]
    emit({'done':out})
elif sys.argv[1]=='Home':
    m=load(UI);m.contraste=lambda a,b:rpc(rgb(a),rgb(b))
    failures=[]
    out=m.revisar_acabado({'contrastes':[{'uso':'synthetic button','texto':'#FFFFFF','fondo':'#000000','px':16},{'uso':'synthetic adverse','texto':'#FFFFFF','fondo':'#FFFFFF','px':16}]},'Home B2B',lambda c,w,d:failures.append(c))
    assert [r['valor'] for r in out]==[21,1] and failures.count('CONTRASTE_BAJO')==1
    emit({'done':out,'contrast_failures':[x for x in failures if x.startswith('CONTRASTE')]})
else:raise ValueError('unknown consumer')
