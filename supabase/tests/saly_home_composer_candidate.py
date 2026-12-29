"""Complete isolated desktop projection of UI V6; uses existing offline capture, not external Composer.
Candidate colors and spatial choices are explicitly non-authoritative. No app or site is modified.
"""
import json,os,sys
from html import escape
from pathlib import Path
from io import BytesIO
from PIL import Image
from saly_typography_completion_candidate import complete_home,identity
from saly_font_resource_candidate import ROOT,OTF,sha

def render_home(bindings,work,expected_payload_sha):
    payload,rows=complete_home()
    assert sha(json.dumps(payload,sort_keys=True).encode())==expected_payload_sha
    assert payload['layout_grid']['desktop']=='1440×900, cabecera de 72, margen 64'
    assert payload['layout_grid']['precision']=='EXPLORATORY_PROPOSAL'
    assert payload['screen_definition']['implementation_readiness']=='EXPLORATORY_SPEC_ONLY'
    colors=payload['token_map']['candidate_reference'];proposal=payload['token_map']['proposal']
    assert colors['typography']=='Inter'
    assert payload['token_map']['canonical']=={'brand':'#00C853 solo acento','action':'#008200 botón con texto blanco'}
    styles={k:colors[k] for k in ('navy','white','gray','canvas','border')}
    styles.update(brand='#00C853',action='#008200',support=proposal['support_on_navy'])
    assert all(len(v)==7 and v[0]=='#' for v in styles.values())
    used=set();by={(x['component'],x['field']):x for x in rows}
    def field(component,path,tag='span',cls=''):
        key=component,path;r=by[key];assert key not in used;used.add(key)
        style=f'font-weight:{r["weight"]};font-size:{r["size_px"]}px;line-height:{r["line_height_px"]}px'
        return f'<{tag} class="{cls}" data-field="{escape(component+"."+path)}" style="{style}">{escape(r["text"])}</{tag}>'
    def wrap(component,html,tag='div',cls=''):
        return f'<{tag} data-component="{component}" class="{cls}">{html}</{tag}>'
    fonts=identity()[0]['approved_weights'];routes={}
    face=[]
    for w in fonts:
        b=Path(bindings['fonts'][str(w)]['path']).read_bytes();assert sha(b)==OTF[w]
        url=f'https://saly-assets.invalid/home/Inter-{w}.otf';routes[url]=('font/otf',b)
        face.append(f'@font-face{{font-family:SALYInter;src:url("{url}");font-weight:{w};font-style:normal;font-display:block}}')
    logo=Path(bindings['logo']['path']).read_bytes()
    assert sha(logo)==bindings['logo']['sha256']
    routes['https://saly-assets.invalid/home/logo.png']=('image/png',logo)
    header=wrap('header','<img src="https://saly-assets.invalid/home/logo.png" alt="SALY"><nav>'+''.join(field('header',f'nav.{i}',cls='active' if i==0 else '') for i in range(5))+'</nav>'+field('header','perfil',cls='profile'),'header')
    title=wrap('titular',field('titular','texto','h1'))
    main=wrap('solicitud_principal',field('solicitud_principal','aviso',cls='muted')+field('solicitud_principal','titulo','h2')+field('solicitud_principal','detalle',cls='muted'))
    main_btn=wrap('revisar_principal',field('revisar_principal','etiqueta','button','filled'))
    next_row=wrap('solicitud_siguiente',field('solicitud_siguiente','titulo','h3')+field('solicitud_siguiente','detalle',cls='muted'))
    next_btn=wrap('revisar_siguiente',field('revisar_siguiente','etiqueta','button','link'))
    note=wrap('aclaracion',field('aclaracion','texto'))
    company=wrap('empresa',field('empresa','corporacion','h2')+field('empresa','alcance',cls='secondary'))
    shortcuts=wrap('accesos',field('accesos','titulo','h3')+'<ul><li>'+field('accesos','acciones.0')+field('accesos','apoyo_carga_masiva',cls='secondary')+'</li>'+''.join('<li>'+field('accesos',f'acciones.{i}')+'</li>' for i in range(1,4))+'</ul>')
    recent=wrap('recientes',field('recientes','titulo','h3')+'<div class="recent-table" role="table">'+''.join('<div class="recent-row" role="row">'+''.join(field('recientes',f'filas.{i}.{j}',cls='secondary' if j in (2,3) else '') for j in range(4))+'</div>' for i in range(2))+'</div>')
    footer=wrap('muestra',field('muestra','texto'))
    assert used==set(by) and len(used)==33
    css=''.join(face)+':root{'+''.join('--'+k+':'+v+';' for k,v in styles.items())+'}'
    css+="""
*{box-sizing:border-box;margin:0;padding:0}body{font-family:SALYInter,sans-serif;font-synthesis:none;background:var(--canvas);color:var(--navy);width:1440px;height:900px;overflow:hidden}
[data-field]{font-family:SALYInter,sans-serif;font-synthesis:none}button{font-family:inherit;cursor:pointer}header{height:72px;display:flex;align-items:center;gap:44px;padding:0 64px;background:var(--white)}header img{width:112px;height:44px;object-fit:contain}nav{display:flex;gap:34px;align-self:stretch;align-items:center}nav span{display:flex;align-items:center;position:relative;white-space:nowrap;height:100%}nav .active:after{content:'';position:absolute;bottom:0;height:4px;width:100%;background:var(--brand)}.profile{margin-left:auto;white-space:nowrap;color:var(--gray)}
.focus{position:absolute;left:0;top:72px;width:912px;height:524px;background:var(--navy);color:var(--white);border-radius:0 0 40px 0}
[data-component=titular]{position:absolute;left:64px;top:52px;width:760px}
[data-component=solicitud_principal]{position:absolute;left:64px;top:220px;width:580px;display:flex;flex-direction:column;gap:5px}
.muted{color:var(--support)}[data-component=revisar_principal]{position:absolute;right:64px;top:246px}
.filled{border:0;color:var(--white);background:var(--action);padding:0 40px;height:56px;border-radius:14px}
[data-component=solicitud_siguiente]{position:absolute;left:64px;top:338px;right:64px;padding-top:24px;border-top:1px solid var(--support);display:flex;flex-direction:column;gap:5px}
[data-component=revisar_siguiente]{position:absolute;right:64px;top:367px}
.link{height:44px;min-width:112px;background:transparent;text-decoration:underline;border:0;color:var(--white)}
[data-component=aclaracion]{position:absolute;left:64px;bottom:28px;color:var(--support)}
aside{position:absolute;left:976px;top:124px;width:400px}[data-component=empresa]{display:flex;flex-direction:column;gap:6px}
.secondary{color:var(--gray)}[data-component=accesos]{margin-top:64px}
ul{list-style:none;margin-top:16px}li{min-height:52px;display:flex;flex-direction:column;justify-content:center;gap:2px}li:first-child{min-height:65px}
[data-component=recientes]{position:absolute;left:64px;top:652px;width:1312px}.recent-table{margin-top:18px}.recent-row{display:grid;grid-template-columns:180px 1.2fr 1.2fr 180px;align-items:center;height:54px;border-bottom:1px solid var(--border)}
[data-component=muestra]{position:absolute;left:64px;bottom:28px;color:var(--gray)}button:focus-visible{outline:2px solid var(--white);outline-offset:3px}
"""
    html='<!doctype html><html lang="es"><meta charset="utf-8"><style>'+css+'</style>'+header+'<main><section class="focus">'+title+main+main_btn+next_row+next_btn+note+'</section><aside>'+company+shortcuts+'</aside>'+recent+footer+'</main></html>'
    audit_js="""() => {
      const measure=e=>{const s=getComputedStyle(e),r=document.createRange();r.selectNodeContents(e);const b=r.getBoundingClientRect();const c=e.getBoundingClientRect();
        let clipped=b.left<-.5||b.top<-.5||b.right>1440.5||b.bottom>900.5;
        // A font's em box can exceed its line box without ink clipping. Only actual clipping
        // ancestors or horizontal overflow outside the field's layout count as a defect.
        clipped=clipped||b.left<c.left-1||b.right>c.right+1;
        for(let n=e;n;n=n.parentElement){const t=getComputedStyle(n),a=n.getBoundingClientRect();
          if(/^(hidden|clip|auto|scroll)$/.test(t.overflowX)&&(b.left<a.left-1||b.right>a.right+1))clipped=true;
          if(/^(hidden|clip|auto|scroll)$/.test(t.overflowY)&&(b.top<a.top-1||b.bottom>a.bottom+1))clipped=true;
        }
        return {field:e.dataset.field,text:e.textContent,weight:+s.fontWeight,size:parseFloat(s.fontSize),line_height:parseFloat(s.lineHeight),family:s.fontFamily,loaded:document.fonts.check(s.fontWeight+' '+s.fontSize+' SALYInter'),rect:[b.x,b.y,b.right,b.bottom],line_box_overhang_px:[Math.max(0,c.top-b.top),Math.max(0,b.bottom-c.bottom)],clipped};};
      const fields=[...document.querySelectorAll('[data-field]')].map(measure);
      const title=document.querySelector('[data-component=titular]');const old=title.getAttribute('style');title.style.height='20px';title.style.overflow='hidden';
      const negative_clip_control=measure(title.querySelector('[data-field]')).clipped;
      if(old===null)title.removeAttribute('style');else title.setAttribute('style',old);
      return {fields,negative_clip_control,components:[...document.querySelectorAll('[data-component]')].map(e=>e.dataset.component),buttons:[...document.querySelectorAll('button')].map(e=>({kind:e.className,text:e.textContent,h:e.getBoundingClientRect().height})),logo:document.querySelector('header img').naturalWidth>0,overflow:document.documentElement.scrollWidth>1440||document.documentElement.scrollHeight>900};
    }"""
    # Existing browser capture function; required environmental paths are real local candidate files.
    sys.path.insert(0,str(ROOT/'sandbox_runs/saly_v04_final/sdk/visual_engine'))
    paths={'SALY_OUTPUT_DIR':str(work),'SALY_LOGO_PATH':bindings['logo']['path'],'SALY_PHOTO_PATH':next(iter(bindings['generated'].values()))['path'],'SALY_IDENTITY_LOCK_PATH':str(work/'home_composer_payload.json')}
    old={k:os.environ.get(k) for k in paths}
    (work/'home_composer_payload.json').write_text(json.dumps(payload,ensure_ascii=False,indent=2))
    try:
        os.environ.update(paths)
        from renderer import capture_artboard
        png,audit=capture_artboard(html,(1440,900),routes,audit_js)
    finally:
        for k,v in old.items():
            if v is None:os.environ.pop(k,None)
            else:os.environ[k]=v
    assert not audit['overflow'] and audit['logo'] and audit['negative_clip_control']
    assert set(audit['components'])=={x['component'] for x in rows} and len(audit['components'])==11
    assert len(audit['fields'])==33
    expected={x['component']+'.'+x['field']:x for x in rows}
    for a in audit['fields']:
        r=expected[a['field']];assert a['text']==r['text'] and a['weight']==r['weight'] and a['size']==r['size_px'] and a['line_height']==r['line_height_px'],a
        assert a['loaded'] and 'SALYInter' in a['family'] and not a['clipped'],a
        x,y,x2,y2=a['rect'];assert 0<=x<x2<=1440 and 0<=y<y2<=900,a
    for i,a in enumerate(audit['fields']):
        for b in audit['fields'][i+1:]:
            x,y,x2,y2=a['rect'];u,v,u2,v2=b['rect']
            assert max(0,min(x2,u2)-max(x,u))*max(0,min(y2,v2)-max(y,v))<1,(a['field'],b['field'])
    assert audit['buttons']==[{'kind':'filled','text':'Revisar','h':56},{'kind':'link','text':'Revisar','h':44}]
    with Image.open(BytesIO(png)) as image:assert image.size==(1440,900)
    (work/'home_composition_candidate.png').write_bytes(png)
    (work/'home_composition_candidate.html').write_text(html)
    out={'scope':'FULL_DESKTOP_TECHNICAL_CANDIDATE_EXISTING_BROWSER_CAPTURE_NOT_EXTERNAL_COMPOSITOR','payload_sha256':expected_payload_sha,'png_sha256':sha(png),'components':11,'fields':33,'logo_sha256':sha(logo),'font_sha256':{str(w):OTF[w] for w in fonts},'audit':audit,'candidate_colors':styles,'responsive_and_state_transitions':'NOT_EXECUTED','generation_authorized':False,'medium_permission':False,'effect_authority':False,'production_write':False}
    (work/'home_composition_candidate_receipt.json').write_text(json.dumps(out,ensure_ascii=False))
    return out
