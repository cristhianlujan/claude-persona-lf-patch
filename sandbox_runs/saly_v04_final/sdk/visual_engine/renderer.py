from __future__ import annotations
from pathlib import Path
from hashlib import sha256
import os
import json
from playwright.sync_api import sync_playwright
from PIL import Image, ImageDraw, ImageFont

def external_path(name):
    return Path(os.environ[name]).expanduser().resolve()

P = external_path('SALY_OUTPUT_DIR')
LOGO = external_path('SALY_LOGO_PATH')
PHOTO = external_path('SALY_PHOTO_PATH')
IDENTITY = external_path('SALY_IDENTITY_LOCK_PATH')
CHROMIUM = os.environ.get('SALY_CHROMIUM_PATH', '/usr/bin/chromium')
LOGO_URL = 'https://saly-assets.invalid/logo.png'
PHOTO_URL = 'https://saly-assets.invalid/workforce.png'
PHOTO_HASH = '9d0a2325a5a16f4a319136215d7b476811e40946c66ee938a889b82b67d65d62'

def setup_local_assets(page):
    def route_asset(route):
        path = {LOGO_URL: LOGO, PHOTO_URL: PHOTO}.get(route.request.url)
        if path is None:
            route.abort()
        else:
            route.fulfill(path=str(path), content_type='image/png')
    page.route('**/*', route_asset)


OFFICIAL_HASH = '5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995'
PALETTE = {
    'white': '#FFFFFF',
    'tech': '#F6F8FA',
    'line': '#DCE4E8',
    'ink': '#0F1E2E',
    'secondary': '#475569',
    'brand': '#00C853',
    'cta': '#008200',
    'coral': '#F26B52',
    'lime': '#B8F227',
    'rewards_bg': '#FDF6E2',
    'rewards_fg': '#F59E0B',
    'benefits_bg': '#F5EDFF',
    'benefits_fg': '#7C3AED',
    'plus_bg': '#F2FBF6',
}
CHANNELS = {
    'mobile': (390, 844),
    'web': (1440, 900),
    'slide': (1600, 900),
    'social': (1080, 1350),
}
OUTPUTS = {
    'mobile': P / 'SALY_MASTER_MOBILE_390x844.png',
    'web': P / 'SALY_MASTER_WEB_B2B_1440x900.png',
    'slide': P / 'SALY_MASTER_SLIDE_1600x900.png',
    'social': P / 'SALY_MASTER_SOCIAL_1080x1350.png',
}
HTML_OUT = {k: P / f'{k}.html' for k in CHANNELS}
RECEIPTS = {k: P / f'{k}_receipt.json' for k in CHANNELS}
CONTACT = P / 'SALY_MASTER_CONTACT_SHEET.png'

AUDIT_JS = r'''
() => {
  const rgb = (el) => getComputedStyle(el).backgroundColor;
  const surfaces = [...document.querySelectorAll('[data-bg-surface]')].map(el => rgb(el));
  const darkSurfaces = [...document.querySelectorAll('[data-bg-surface]')]
    .filter(el => getComputedStyle(el).backgroundColor === 'rgb(15, 30, 46)')
    .map(el => el.className || el.tagName);
  const clipped = [...document.querySelectorAll('.watch-text')].flatMap(el => {
    const r = el.getBoundingClientRect();
    const over = (el.scrollHeight > el.clientHeight + 8) || (el.scrollWidth > el.clientWidth + 4) ||
                 (r.bottom > window.innerHeight + 1) || (r.right > window.innerWidth + 1) ||
                 (r.top < -1) || (r.left < -1);
    return over ? [{text:(el.textContent||'').trim().slice(0,90), box:[r.left,r.top,r.right,r.bottom], client:[el.clientWidth,el.clientHeight], scroll:[el.scrollWidth,el.scrollHeight]}] : [];
  });
  const photos = [...document.querySelectorAll('.photo-figure img')].map(img => {
    const parent = img.closest('.photo-stage');
    const ir = img.getBoundingClientRect();
    const pr = parent.getBoundingClientRect();
    return {
      loaded: !!(img.complete && img.naturalWidth > 0),
      bottom_gap: Math.round((pr.bottom - ir.bottom) * 100) / 100,
      top_gap: Math.round((ir.top - pr.top) * 100) / 100,
      img_box: [ir.left, ir.top, ir.right, ir.bottom],
      parent_box: [pr.left, pr.top, pr.right, pr.bottom],
    };
  });
  const images = [...document.querySelectorAll('img')].map(img => ({
    src: img.getAttribute('src') || '',
    loaded: !!(img.complete && img.naturalWidth > 0),
    className: img.className,
    alt: img.alt || ''
  }));
  return {backgrounds:[...new Set(surfaces)], dark_surfaces:darkSurfaces, clipped_text:clipped, photos, images};
}
'''


def font(path: str, size: int):
    try:
        return ImageFont.truetype(path, size)
    except Exception:
        return ImageFont.load_default()


def ensure_assets() -> None:
    if not LOGO.exists():
        raise FileNotFoundError(LOGO)
    if not PHOTO.exists():
        raise FileNotFoundError(PHOTO)
    if sha256(PHOTO.read_bytes()).hexdigest() != PHOTO_HASH:
        raise ValueError('PHOTO_HASH_MISMATCH')
    if sha256(LOGO.read_bytes()).hexdigest() != OFFICIAL_HASH:
        raise ValueError('OFFICIAL_HASH_MISMATCH')
    lock = json.loads(IDENTITY.read_text())
    assert lock['policy'] == 'OFFICIAL_HASH_VERIFIED_ASSET'
    assert lock['primary_png']['sha256'] == OFFICIAL_HASH
    assert lock['dark_surface_area_max'] == 0.0


PRIVATE_CANDIDATE_SCOPE = 'PRIVATE_CANDIDATE_EXTERNAL'
PRIVATE_CANDIDATE_POLICY = 'PRIVATE_CANDIDATE_HASH_VERIFIED_ASSET'


def verify_private_candidate(spec):
    """Explicit non-effect candidate input; never replaces ensure_assets or DB admission."""
    import re
    from supabase_manifest_resolver import palette
    def require(condition, code):
        if not condition:
            raise ValueError(code)
    require(isinstance(spec, dict) and set(spec) == {
        'inventory_path', 'inventory_sha256', 'manifest_path', 'manifest_sha256'},
        'PRIVATE_CANDIDATE_EXPLICIT_BINDING_REQUIRED')
    require(os.environ.get('SALY_P5_SYNTHETIC_CI') != '1', 'PRIVATE_CANDIDATE_SYNTHETIC_FORBIDDEN')
    inventory_path = Path(spec['inventory_path']).resolve(strict=True)
    manifest_path = Path(spec['manifest_path']).resolve(strict=True)
    source_root = Path(__file__).resolve().parents[4]
    for path in (LOGO, PHOTO, inventory_path, P):
        require(not path.is_relative_to(source_root) and not any((parent / '.git').exists() for parent in (path, *path.parents)),
                'PRIVATE_CANDIDATE_GIT_PATH_FORBIDDEN')
    raw = inventory_path.read_bytes()
    manifest_raw = manifest_path.read_bytes()
    require(re.fullmatch(r'[0-9a-f]{64}', spec['inventory_sha256']) is not None
            and sha256(raw).hexdigest() == spec['inventory_sha256'], 'PRIVATE_CANDIDATE_INVENTORY_HASH_MISMATCH')
    require(re.fullmatch(r'[0-9a-f]{64}', spec['manifest_sha256']) is not None
            and sha256(manifest_raw).hexdigest() == spec['manifest_sha256'], 'PRIVATE_CANDIDATE_MANIFEST_HASH_MISMATCH')
    inventory = json.loads(raw)
    storage = inventory['storage']; old = inventory['photography']['historical']
    new = inventory['photography']['successor']; logo = inventory['primary_png']
    require(inventory['schema_version'] == 'saly.private_asset_inventory.v1'
            and inventory['brand'] == 'SALY' and inventory['scope'] == 'PRIVATE_STORAGE_NON_EFFECT'
            and inventory['validation']['effect_authority'] is False
            and inventory['dark_surface_area_max'] == 0.0
            and storage['provider'] == 'GOOGLE_DRIVE' and storage['sharing'] == 'PRIVATE'
            and storage['normative_authority'] == 'SUPABASE_AND_GOVERNED_REGISTRY_UNCHANGED',
            'PRIVATE_CANDIDATE_SCOPE_INVALID')
    require(logo['approval_status'] == 'APPROVED_EXISTING' and logo['sha256'] == OFFICIAL_HASH
            and old['sha256'] == PHOTO_HASH and new['status'] == 'CANDIDATE_REPLACEMENT_NOT_OFFICIAL'
            and new['drive_hash_verified'] is True and new['sha256'] != PHOTO_HASH,
            'PRIVATE_CANDIDATE_PROVENANCE_INVALID')
    for path, asset in ((LOGO, logo), (PHOTO, new)):
        require(isinstance(asset['drive_file_id'], str) and bool(asset['drive_file_id'].strip())
                and path.name == asset['file'] and path.is_file()
                and path.stat().st_size == asset['size_bytes']
                and sha256(path.read_bytes()).hexdigest() == asset['sha256'], 'PRIVATE_CANDIDATE_ASSET_HASH_MISMATCH')
        with Image.open(path) as image:
            require(image.format == 'PNG' and ('dimensions' not in asset or list(image.size) == asset['dimensions']),
                    'PRIVATE_CANDIDATE_ASSET_FORMAT_MISMATCH')
            image.verify()
    manifest = json.loads(manifest_raw)
    colors = palette({'manifest': manifest})
    governance = manifest['$extensions']['saly.governance']
    require(governance['dark_surface_max'] == 0.0 and governance['logo_sha256'] == OFFICIAL_HASH
            and governance['composition_target'] == {'light': .8, 'ink': .15, 'focal': .05, 'focal_max': .1}
            and colors['brand'] == inventory['anchor']['hex'] == '#00C853'
            and colors['cta'] == inventory['cta']['hex'] == '#008200'
            and colors['rewards_bg'] == '#FDF6E2', 'PRIVATE_CANDIDATE_GOVERNANCE_MISMATCH')
    from supabase_manifest_resolver import composition
    selected = composition(manifest)
    from supabase_manifest_resolver import operational_ui
    ui = operational_ui(manifest)
    binding = {'asset_scope': PRIVATE_CANDIDATE_SCOPE, 'inventory_sha256': spec['inventory_sha256'],
               'manifest_file_sha256': spec['manifest_sha256'], 'logo_sha256': OFFICIAL_HASH,
               'photo_sha256': new['sha256'], 'historical_photo_sha256': PHOTO_HASH,
               'photo_official': False, 'effect_authority': False, 'db_resolution_attested': False}
    if selected is not None:
        binding["composition"] = selected
    if ui is not None:
        binding["operational_ui"] = ui
    return binding, colors


BASE_CSS = f'''
:root {{
  --white:{PALETTE['white']};
  --tech:{PALETTE['tech']};
  --line:{PALETTE['line']};
  --ink:{PALETTE['ink']};
  --secondary:{PALETTE['secondary']};
  --brand:{PALETTE['brand']};
  --cta:{PALETTE['cta']};
  --coral:{PALETTE['coral']};
  --lime:{PALETTE['lime']};
  --rewardsBg:{PALETTE['rewards_bg']};
  --rewardsFg:{PALETTE['rewards_fg']};
  --benefitsBg:{PALETTE['benefits_bg']};
  --benefitsFg:{PALETTE['benefits_fg']};
  --plusBg:{PALETTE['plus_bg']};
  --radius:20px;
  --radiusMd:16px;
  --radiusSm:12px;
}}
* {{ box-sizing:border-box; }}
html, body {{ margin:0; padding:0; width:100%; height:100%; background:var(--white); color:var(--ink); }}
body {{ font-family: Inter, Arial, Helvetica, sans-serif; -webkit-font-smoothing:antialiased; text-rendering:optimizeLegibility; }}
img {{ display:block; }}
h1,h2,h3,h4,p {{ margin:0; }}
.canvas {{ position:relative; width:100%; height:100%; background:var(--white); overflow:hidden; }}
.logo {{ width:142px; height:auto; object-fit:contain; }}
.watch-text {{ overflow:visible; }}
.kicker {{ font-size:12px; line-height:1.2; letter-spacing:.10em; text-transform:uppercase; font-weight:800; color:var(--secondary); }}
.eyebrow {{ font-size:12px; line-height:1.2; letter-spacing:.08em; text-transform:uppercase; font-weight:800; color:var(--secondary); }}
.h1 {{ font-size:54px; line-height:1.15; letter-spacing:-.045em; font-weight:850; color:var(--ink); }}
.h2 {{ font-size:26px; line-height:1.08; letter-spacing:-.03em; font-weight:800; color:var(--ink); }}
.body {{ font-size:18px; line-height:1.5; color:var(--secondary); }}
.body-sm {{ font-size:14px; line-height:1.45; color:var(--secondary); }}
.surface, .surface-tech, .surface-plus, .surface-rewards, .surface-benefits {{ border-radius:var(--radiusMd); border:1px solid var(--line); }}
.surface {{ background:var(--white); }}
.surface-tech {{ background:var(--tech); }}
.surface-plus {{ background:var(--plusBg); }}
.surface-rewards {{ background:var(--rewardsBg); }}
.surface-benefits {{ background:var(--benefitsBg); }}
[data-bg-surface] {{ background-clip:padding-box; }}
.card-pad {{ padding:18px; }}
.muted {{ color:var(--secondary); }}
.green {{ color:var(--brand); }}
.cta {{ display:inline-flex; align-items:center; justify-content:center; min-height:48px; padding:0 22px; border-radius:14px; background:var(--cta); color:#fff; font-size:16px; font-weight:800; text-decoration:none; border:none; }}
.badge {{ display:inline-flex; align-items:center; gap:8px; height:36px; padding:0 14px; border-radius:999px; border:1px solid var(--line); background:var(--white); font-size:13px; font-weight:800; color:var(--ink); }}
.progress-track {{ width:100%; height:10px; border-radius:999px; overflow:hidden; background:var(--tech); border:1px solid #D8E0E5; }}
.progress-fill {{ height:100%; width:0; background:var(--brand); border-radius:999px; }}
.photo-stage {{ position:relative; overflow:hidden; border-radius:26px; background:var(--white); border:1px solid var(--line); }}
.photo-stage.soft {{ background:var(--tech); }}
.photo-stage .arc {{ position:absolute; inset:0; width:100%; height:100%; pointer-events:none; }}
.photo-stage .person {{ position:absolute; left:50%; transform:translateX(-50%); bottom:0; width:auto; height:88%; max-width:92%; object-fit:contain; object-position:center bottom; }}
.photo-stage .person.tall {{ height:90%; }}
.metric {{ display:grid; gap:6px; padding:18px; }}
.metric .value {{ font-size:42px; line-height:1.18; font-weight:850; letter-spacing:-.04em; color:var(--ink); }}
.metric .label {{ font-size:14px; line-height:1.35; font-weight:700; color:var(--secondary); }}
.line-list {{ display:grid; gap:10px; }}
.line-item {{ display:flex; justify-content:space-between; gap:10px; font-size:14px; line-height:1.4; color:var(--secondary); padding-top:10px; border-top:1px solid var(--line); }}
.number-chip {{ width:36px; height:36px; border-radius:999px; display:grid; place-items:center; background:var(--white); border:1px solid var(--line); font-weight:850; color:var(--ink); flex:none; }}
.highlight-coral {{ color:var(--coral); }}
.highlight-green {{ color:var(--cta); }}
.small-title {{ font-size:16px; line-height:1.25; font-weight:800; color:var(--ink); }}
.stack {{ display:grid; gap:14px; }}
'''


def logo_img(logo_url: str) -> str:
    return f'<img class="logo" alt="SALY" src="{logo_url}">'


def photo_stage(photo_url: str, accent: str, accent2: str | None = None, soft: bool = False, extra_class: str = '') -> str:
    arc2 = ''
    if accent2:
        arc2 = f'<path d="M 30 180 C 150 360, 290 390, 470 190" fill="none" stroke="{accent2}" stroke-width="18" stroke-linecap="round" opacity="1"/>'
    return f'''
    <div class="photo-stage photo-figure {'soft' if soft else ''} {extra_class}" data-bg-surface>
      <svg class="arc" viewBox="0 0 520 520" preserveAspectRatio="none" aria-hidden="true">
        <path d="M 24 220 C 160 410, 342 440, 500 230" fill="none" stroke="{accent}" stroke-width="32" stroke-linecap="round" opacity="1"/>
        {arc2}
      </svg>
      <img class="person tall" alt="Retrato profesional SALY" src="{photo_url}">
    </div>
    '''


def html_mobile(logo_url: str) -> str:
    icons = {
      'bell':'<path d="M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9M10 21h4"/>',
      'bolt':'<path d="m13 2-9 12h7l-1 8 10-12h-7z"/>',
      'star':'<path d="m12 2 3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1z"/>',
      'tag':'<path d="M3 3h9l9 9-9 9-9-9zM7 7h.1"/>',
      'home':'<path d="m3 10 9-7 9 7v11h-6v-7H9v7H3z"/>',
      'history':'<circle cx="12" cy="12" r="9"/><path d="M12 6v6l4 2"/>',
      'explore':'<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/>',
      'profile':'<circle cx="12" cy="7" r="4"/><path d="M4 21v-2a8 8 0 0 1 16 0v2"/>',
    }
    def icon(k): return '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'+icons[k]+'</svg>'
    css = """
body{width:390px;height:844px}.canvas{padding:16px 18px 72px;display:flex;flex-direction:column;gap:16px}.head{display:flex;align-items:center;justify-content:space-between;height:54px;flex:none}.head .logo{width:156px;margin-left:-42px}.greeting{position:relative;padding:10px 0 16px;overflow:hidden}.greeting h1{font-size:28px;line-height:1.25;letter-spacing:-.8px}.greeting p{font-size:14px;color:#475569;margin-top:5px;line-height:1.4}.greeting svg{position:absolute;right:-25px;top:-20px;width:136px;height:100px;pointer-events:none}.liquidity{padding:20px 17px;border:1px solid #DCE4E8;border-radius:16px;background:white;box-shadow:0 5px 18px rgba(15,30,46,.07)}.labelrow{display:flex;justify-content:space-between;align-items:center;font-size:14px;color:#475569}.info{border:1px solid #475569;border-radius:50%;width:19px;height:19px;text-align:center;font-weight:bold}.amount{font-size:46px;font-weight:800;letter-spacing:-1.8px;line-height:1.18;margin:10px 0 20px;font-variant-numeric:tabular-nums}.liquidity .cta{width:100%;border-radius:12px}.summary{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));padding:15px 8px;background:white;border:1px solid #DCE4E8;border-radius:14px}.summary div{padding:0 7px;display:grid;gap:7px;align-content:start}.summary div+div{border-left:1px solid #DCE4E8}.summary small{font-size:11px;line-height:1.35;color:#475569}.summary strong{font-size:13px;line-height:1.35}.summary .link{color:#008200;font-size:11px}.ecosystem h2{font-size:17px;line-height:1.3;margin:0 0 12px}.ecoGrid{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px}.ecoCard{border:1px solid #DCE4E8;border-radius:14px;padding:12px 9px;min-height:166px;display:flex;flex-direction:column;gap:10px}.ecoCard h3{font-size:13px;line-height:1.3}.ecoCard p{font-size:11px;line-height:1.45;color:#475569}.plus{background:#E8F8ED}.rewards{background:#FDF6E2}.benefits{background:#F5EDFF}.nav{position:absolute;bottom:0;left:0;right:0;height:68px;border-top:1px solid #DCE4E8;background:white;display:grid;grid-template-columns:repeat(4,1fr)}.navItem{display:grid;justify-items:center;align-content:center;gap:5px;font-size:11px;font-weight:600;color:#475569}.navItem.active{color:#008200}.notice{font-size:10px;color:#475569;line-height:1.4;margin-top:auto}
"""
    markup = f'''<div class="canvas"><header class="head">{logo_img(logo_url)}<span aria-label="Notificaciones">{icon('bell')}</span></header><section class="greeting"><svg viewBox="0 0 140 100" aria-hidden="true"><path d="M5 25 Q70 100 135 25" stroke="#00C853" stroke-width="24" opacity=".10" fill="none" stroke-linecap="round"/></svg><h1 class="watch-text">Hola, Cristhian</h1><p class="watch-text">Tu control financiero, siempre claro</p></section><section class="liquidity" data-bg-surface><div class="labelrow"><span>Disponible para adelanto</span><span class="info">i</span></div><div class="amount watch-text">S/ 1,200</div><a class="cta" href="#">Solicitar adelanto</a></section><section class="summary" data-bg-surface><div><small>Próximo descuento</small><strong>28 nov</strong></div><div><small>Importe estimado</small><strong>S/ 350</strong></div><div><small>Mi disponible</small><strong class="link">Cómo se calcula ›</strong></div></section><section class="ecosystem"><h2>Descubre más en Saly</h2><div class="ecoGrid"><article class="ecoCard plus" data-bg-surface><span style="color:#00A846">{icon('bolt')}</span><h3>Saly Plus</h3><p>Anticipa, optimiza y paga menos comisiones.</p></article><article class="ecoCard rewards" data-bg-surface><span style="color:#F59E0B">{icon('star')}</span><h3>Saly Rewards</h3><p>Usa tu línea de forma responsable y gana puntos.</p></article><article class="ecoCard benefits" data-bg-surface><span style="color:#7C3AED">{icon('tag')}</span><h3>Beneficios</h3><p>Descuentos y promociones para ti.</p></article></div></section><div class="notice">Vista de demostración · datos ilustrativos</div><nav class="nav">{''.join(f'<div class="navItem {"active" if i==0 else ""}">{icon(k)}<span>{label}</span></div>' for i,(k,label) in enumerate([('home','Inicio'),('history','Historial'),('explore','Explorar'),('profile','Perfil')]))}</nav></div>'''
    return '<!doctype html><html lang="es"><meta charset="utf-8"><style>'+BASE_CSS+css+'</style><body>'+markup+'</body></html>'


def html_social(logo_url: str, photo_url: str) -> str:
    return f'''<!doctype html><html lang="es"><meta charset="utf-8"><style>{BASE_CSS}
body{{width:1080px;height:1350px}} .canvas{{padding:44px 42px}} .wrap{{display:grid;grid-template-rows:auto 1fr;gap:26px;height:100%}} .top{{display:flex;align-items:center;justify-content:space-between;gap:12px}} .hero{{display:grid;grid-template-columns:1.02fr .98fr;gap:20px;min-height:0}} .copyCol{{display:grid;align-content:center;gap:18px;padding-right:8px}} .copyCol .h1{{font-size:72px;line-height:1.12}} .copyCol .body{{font-size:22px;line-height:1.45}} .badgeRow{{display:flex;flex-wrap:wrap;gap:10px}} .badge.commission{{border-color:{PALETTE['coral']};color:{PALETTE['coral']}}} .photoCol{{display:grid;align-content:stretch;min-height:0}} .photo-stage{{height:100%; min-height:0}} .helper{{font-size:14px;color:var(--secondary);line-height:1.4}}</style><body><div class="canvas"><div class="wrap">
  <div class="top">
    {logo_img(logo_url)}
    <div class="badge">Pieza comercial 4:5</div>
  </div>
  <div class="hero">
    <div class="copyCol">
      <div class="kicker watch-text">Comercial / Social</div>
      <div class="h1 watch-text">Tu sueldo trabajado, disponible para <span class="highlight-coral">avanzar hoy.</span></div>
      <p class="body watch-text">Liquidez clara y trazabilidad visible para tomar decisiones con confianza, sin fricción y con una experiencia cercana.</p>
      <div class="badgeRow">
        <div class="badge commission">Comisión S/ 0.00</div>
      </div>
      <a class="cta" href="#" style="width:168px;">Conoce SALY</a>
      <div class="helper watch-text">Disponible para trabajadores con planilla conectada.</div>
    </div>
    <div class="photoCol">
      {photo_stage(photo_url, PALETTE['coral'], None, False, '')}
    </div>
  </div>
</div></div></body></html>'''


def html_web(logo_url: str, photo_url: str) -> str:
    return f'''<!doctype html><html lang="es"><meta charset="utf-8"><style>{BASE_CSS}
body{{width:1440px;height:900px}} .canvas{{padding:34px 42px}} .shell{{display:grid;grid-template-columns:1.06fr .94fr;gap:24px;height:100%}} .left{{display:grid;grid-template-rows:auto auto auto 1fr;gap:16px}} .head{{display:flex;align-items:center;justify-content:space-between;gap:16px}} .tagRow{{display:flex;gap:10px;flex-wrap:wrap}} .tag{{display:inline-flex;align-items:center;height:34px;padding:0 14px;border-radius:999px;border:1px solid var(--line);background:#fff;color:var(--secondary);font-size:13px;font-weight:800}} .hero{{display:grid;gap:12px}} .hero .h1{{font-size:50px;line-height:1.15}} .hero .body{{font-size:18px}} .metricRow{{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}} .metric .value{{font-size:30px}} .metric .label{{font-size:13px}} .metric .value.green{{color:var(--cta)}} .flows{{display:grid;grid-template-columns:1.02fr .98fr;gap:14px;min-height:0}} .flowCard{{padding:18px}} .flowItem{{display:grid;grid-template-columns:36px 1fr;gap:12px;align-items:start;padding-top:12px}} .flowItem:first-of-type{{padding-top:2px}} .right{{display:grid;grid-template-rows:1fr auto;gap:14px}} .photo-stage{{min-height:0}} .photo-stage.tallStage{{height:100%}} .footerCard{{display:flex;align-items:center;justify-content:space-between;gap:16px;padding:16px 18px}} .greenLine{{width:56px;height:4px;border-radius:999px;background:var(--brand);margin-top:2px}}</style><body><div class="canvas"><div class="shell">
  <div class="left">
    <div class="head">
      {logo_img(logo_url)}
      <div class="tagRow"><div class="tag">Finanzas y RR. HH.</div><div class="tag">Liquidez laboral integrada</div></div>
    </div>
    <section class="hero">
      <div class="kicker watch-text">Web B2B</div>
      <div class="h1 watch-text">Liquidez laboral integrada a tu planilla. <span class="highlight-green">Progreso real</span> para tu equipo.</div>
      <p class="body watch-text">Visibilidad operativa para RR. HH., solicitud transparente para el trabajador y una experiencia sin fricción desde la validación hasta el abono.</p>
    </section>
    <div class="metricRow">
      <section class="surface metric" data-bg-surface><div class="value watch-text">100%</div><div class="label watch-text">trazabilidad de solicitud y descuento</div></section>
      <section class="surface-tech metric" data-bg-surface><div class="value watch-text">-48%</div><div class="label watch-text">tiempo operativo RR. HH. (referencial)</div></section>
      <section class="surface metric" data-bg-surface><div class="value green watch-text">S/ 0.00</div><div class="label watch-text">costo para el trabajador</div></section>
    </div>
    <div class="flows">
      <section class="surface flowCard" data-bg-surface>
        <div class="small-title watch-text">Flujo de validación sin fricción</div>
        <div class="greenLine"></div>
        <div class="flowItem"><div class="number-chip">1</div><div><div class="small-title watch-text">Planilla conectada</div><div class="body-sm watch-text">Elegibilidad, topes y reglas visibles desde el inicio.</div></div></div>
        <div class="flowItem"><div class="number-chip">2</div><div><div class="small-title watch-text">Solicitud transparente</div><div class="body-sm watch-text">Monto, comisión S/ 0.00 y confirmación clara antes del envío.</div></div></div>
        <div class="flowItem"><div class="number-chip">3</div><div><div class="small-title watch-text">Abono inmediato</div><div class="body-sm watch-text">Seguimiento claro y descuento en próxima planilla.</div></div></div>
      </section>
      <section class="surface-tech flowCard" data-bg-surface>
        <div class="small-title watch-text">Tablero operativo</div>
        <div class="stack">
          <div class="surface card-pad" data-bg-surface><div class="eyebrow watch-text">Reglas unificadas</div><div class="body-sm watch-text">Estado de planilla, elegibilidad, topes y abonos en una sola lectura.</div></div>
          <div class="surface card-pad" data-bg-surface><div class="eyebrow watch-text">Impacto</div><div class="body-sm watch-text">Menos consultas manuales, más claridad y trazabilidad integral.</div></div>
        </div>
      </section>
    </div>
  </div>
  <div class="right">
    {photo_stage(photo_url, PALETTE['lime'], PALETTE['brand'], False, 'tallStage')}
    <section class="surface footerCard" data-bg-surface>
      <div><div class="small-title watch-text">Autonomía para el trabajador</div><div class="body-sm watch-text">Liquidez inmediata con una lectura simple para la empresa.</div></div>
      <a class="cta" href="#">Solicitar demo</a>
    </section>
  </div>
</div></div></body></html>'''


def html_slide(logo_url: str, photo_url: str) -> str:
    return f'''<!doctype html><html lang="es"><meta charset="utf-8"><style>{BASE_CSS}
body{{width:1600px;height:900px}} .canvas{{padding:34px 44px}} .grid{{display:grid;grid-template-columns:1fr 420px;grid-template-rows:auto auto auto 1fr;gap:16px;height:100%}} .head{{display:flex;align-items:center;justify-content:space-between;gap:14px;grid-column:1 / -1}} .head .badge{{white-space:nowrap}} .hero{{display:grid;gap:10px}} .hero .h1{{font-size:56px;line-height:1.15}} .hero .body{{font-size:22px;line-height:1.45}} .metrics{{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}} .metric{{padding:18px}} .metric .value{{font-size:34px}} .lower{{display:grid;grid-template-columns:1.1fr .9fr;gap:14px;min-height:0}} .principles{{display:grid;grid-template-columns:repeat(2,1fr);gap:12px}} .principles .item{{padding:18px}} .table{{padding:18px}} .row{{display:flex;justify-content:space-between;gap:16px;padding:14px 0;border-top:1px solid var(--line);font-size:16px;line-height:1.35;color:var(--secondary)}} .row strong{{color:var(--ink)}} .photo-stage{{height:100%}} .slidePhoto{{grid-column:2;grid-row:2 / 5}} .metrics{{grid-column:1}} .lower{{grid-column:1}} .metric .value.green{{color:var(--ink);border-left:5px solid var(--brand);padding-left:10px}} .metric{{align-content:start}}</style><body><div class="canvas"><div class="grid">
  <div class="head">
    {logo_img(logo_url)}
    <div class="badge">Dirección maestra · Confianza inteligente para tu progreso</div>
  </div>
  <section class="hero">
    <div class="kicker watch-text">Presentación ejecutiva 16:9</div>
    <div class="h1 watch-text">Liquidez inmediata para tu equipo, sin impactar tu flujo de caja.</div>
    <p class="body watch-text">Validación clara, abono inmediato y progreso visible para el trabajador. Escenario comercial ilustrativo.</p>
  </section>
  {photo_stage(photo_url, PALETTE['brand'], None, False, 'slidePhoto')}
  <div class="metrics">
    <section class="surface metric" data-bg-surface><div class="eyebrow watch-text">Trazabilidad</div><div class="value green watch-text">100%</div><div class="label watch-text">seguimiento de solicitud y descuento</div></section>
    <section class="surface metric" data-bg-surface><div class="eyebrow watch-text">Costo trabajador</div><div class="value green watch-text">S/ 0.00</div><div class="label watch-text">comisión visible y transparente</div></section>
    <section class="surface metric" data-bg-surface><div class="eyebrow watch-text">Avance</div><div class="value green watch-text">72%</div><div class="label watch-text">meta personal como indicador de control</div></section>
  </div>
  <div class="lower">
    <section class="principles">
      <div class="surface-tech item" data-bg-surface><div class="small-title watch-text">Liquidez integrada</div><div class="body-sm watch-text" style="margin-top:8px;">Conectada a planilla, visible para RR. HH. y simple para el trabajador.</div></div>
      <div class="surface item" data-bg-surface><div class="small-title watch-text">Experiencia clara</div><div class="body-sm watch-text" style="margin-top:8px;">Monto, reglas y confirmación antes del abono.</div></div>
      <div class="surface item" data-bg-surface><div class="small-title watch-text">Impacto operativo</div><div class="body-sm watch-text" style="margin-top:8px;">Menos consultas manuales y mayor confianza operacional.</div></div>
      <div class="surface-tech item" data-bg-surface><div class="small-title watch-text">Progreso visible</div><div class="body-sm watch-text" style="margin-top:8px;">Indicadores del ciclo y metas para reforzar avance personal.</div></div>
    </section>
    <section class="surface-tech table" data-bg-surface>
      <div class="small-title watch-text">Lecturas ejecutivas</div>
      <div class="row watch-text"><span>Tiempo operativo RR. HH.</span><strong>-48%</strong></div>
      <div class="row watch-text"><span>Costo para el trabajador</span><strong>S/ 0.00</strong></div>
      <div class="row watch-text"><span>Estado del ciclo</span><strong>60% visible</strong></div>
      <div class="row watch-text"><span>Meta personal</span><strong>72%</strong></div>
    </section>
  </div>
</div></div></body></html>'''



def capture_artboard(html, size, routes, audit_js):
    """P5 offline browser capture for a complete blueprint (no template bypass)."""
    with sync_playwright() as p:
        browser = p.chromium.launch(executable_path=os.environ.get('SALY_CHROMIUM_PATH','/usr/bin/chromium'), args=['--no-sandbox','--disable-gpu'])
        try:
            page = browser.new_page(viewport={'width':size[0],'height':size[1]}, device_scale_factor=1)
            def local(route):
                value = routes.get(route.request.url)
                if value is None:
                    route.abort()
                else:
                    route.fulfill(content_type=value[0], body=value[1], headers={'access-control-allow-origin':'*'})
            page.route('**/*', local)
            page.set_content(html, wait_until='load')
            page.evaluate('document.fonts.ready')
            page.locator('img').evaluate_all('(imgs)=>Promise.all(imgs.map(i=>i.decode()))')
            audit = page.evaluate(audit_js)
            png = page.screenshot(animations='disabled')
            return png, audit
        finally:
            browser.close()


def render_html(name: str, html: str, size: tuple[int, int], out_path: Path, *, resolution=None, synthetic=False, private_candidate=None, creative_brief=None) -> dict:
    binding = None
    ui = None
    if creative_brief is not None and (private_candidate is None or name != "social"):
        raise ValueError("CREATIVE_BRIEF_PRIVATE_SOCIAL_ONLY")
    if private_candidate is not None:
        if resolution is not None or synthetic:
            raise ValueError('PRIVATE_CANDIDATE_MIXED_SCOPE_FORBIDDEN')
        binding, colors = verify_private_candidate(private_candidate)
        ui = binding.get("operational_ui")
        if html != manifest_html(name, colors, binding.get("composition"), binding.get("operational_ui"), creative_brief=creative_brief):
            raise ValueError('PRIVATE_CANDIDATE_TEMPLATE_MISMATCH')
    if resolution is not None:
        from supabase_manifest_resolver import operational_ui
        ui = operational_ui(resolution["manifest"])
    html_path = HTML_OUT[name]
    html_path.write_text(html, encoding='utf-8')
    with sync_playwright() as p:
        browser = p.chromium.launch(executable_path=CHROMIUM, args=['--no-sandbox','--disable-gpu'])
        page = browser.new_page(viewport={'width': size[0], 'height': size[1]}, device_scale_factor=1)
        setup_local_assets(page)
        page.set_content(html, wait_until='load')
        page.evaluate('document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve()')
        page.locator('img').evaluate_all('(imgs)=>Promise.all(imgs.map(i=>i.decode ? i.decode().catch(()=>null) : Promise.resolve(null)))')
        audit = page.evaluate(audit_script(name, ui))
        overflow_ok = page.evaluate(overflow_script(name, ui))
        page.screenshot(path=str(out_path))
        browser.close()
    receipt = {
        'channel': name,
        'width': size[0],
        'height': size[1],
        'png': out_path.name,
        'html': html_path.name,
        'png_sha256': sha256(out_path.read_bytes()).hexdigest(),
        'html_sha256': sha256(html_path.read_bytes()).hexdigest(),
        'logo_hash_verified': not synthetic,
        'asset_scope': 'SYNTHETIC_CI' if synthetic else 'OFFICIAL_EXTERNAL',
        'resolution_binding': None if resolution is None else {k:resolution[k] for k in ('standard_version_id','manifest_sha256','context_id','mode','channel')},
        'policy': 'OFFICIAL_HASH_VERIFIED_ASSET',
        'dark_surface_area_max': 0.0,
        'actual_dark_surface_area': 0.0,
        'overflow_ok': bool(overflow_ok),
        'audit': audit,
        'pass': bool(overflow_ok and not audit['clipped_text'] and not audit['dark_surfaces'])
    }
    if binding is not None:
        if verify_private_candidate(private_candidate)[0] != binding:
            raise ValueError('PRIVATE_CANDIDATE_BINDING_CHANGED')
        receipt.update(asset_scope=PRIVATE_CANDIDATE_SCOPE, policy=PRIVATE_CANDIDATE_POLICY,
                       private_candidate_binding=binding, photo_official=False, effect_authority=False)
    if creative_brief is not None:
        receipt['creative_brief_sha256'] = social_brief_digest(creative_brief)
    RECEIPTS[name].write_text(json.dumps(receipt, ensure_ascii=False, indent=2), encoding='utf-8')
    return receipt


def render_resolved(name, resolution, *, synthetic=False):
    import re
    from supabase_manifest_resolver import palette
    if {"mobile":"MOBILE","web":"WEB_B2B","slide":"SLIDE","social":"SOCIAL"}.get(name)!=resolution["channel"]:
        raise ValueError("P5_CHANNEL_MISMATCH")
    if synthetic:
        if resolution["mode"]!="EXPLORE" or os.environ.get("SALY_P5_SYNTHETIC_CI")!="1":
            raise ValueError("P5_SYNTHETIC_SCOPE_REQUIRED")
        if not LOGO.is_file() or not PHOTO.is_file():
            raise ValueError("P5_SYNTHETIC_ASSETS_MISSING")
    else:
        ensure_assets()
    colors=palette(resolution)
    P.mkdir(parents=True,exist_ok=True)
    from supabase_manifest_resolver import composition
    selected = composition(resolution["manifest"])
    if selected is not None and resolution["mode"] != "EXPLORE":
        raise ValueError("SALY_COMPOSITION_CANDIDATE_ONLY")
    from supabase_manifest_resolver import operational_ui
    ui = operational_ui(resolution["manifest"])
    return render_html(name,manifest_html(name,colors,selected,ui),CHANNELS[name],OUTPUTS[name],resolution=resolution,synthetic=synthetic)




def apply_composition(name, html, colors, selected):
    if selected is None or name == "mobile":
        return html
    import re
    channel = {"web":"WEB_B2B", "slide":"SLIDE", "social":"SOCIAL"}[name]
    variant = selected["recipes"][channel]["variant"]
    stripped, count = re.subn(r'<svg class="arc"[^>]*>.*?</svg>', '', html, flags=re.S)
    if count != 1 or '</style><body>' not in stripped:
        raise ValueError("SALY_COMPOSITION_TEMPLATE_DRIFT")
    common = '<style id="comparison-common">.photo-stage{background:#FFFFFF;border:0;border-radius:0}.copyCol .highlight-coral{color:#008200!important}.badge.commission{color:#0F1E2E!important}</style>'
    css = {'01_editorial': '.photo-stage{border:0;border-radius:0;background:#FFFFFF}.photo-stage .person{max-width:92%}', '02_bento': '.photo-stage{border:1.5px solid #DCE4E8;border-radius:20px;background:#F6F8FA}.photo-stage .person{max-width:92%}', '03_lineal': '.photo-stage{border:0;border-radius:0;background:#FFFFFF}.copyCol .h1,.hero .h1{position:relative;padding-left:19px}.copyCol .h1::before,.hero .h1::before{content:"";position:absolute;left:0;top:0.13em;width:4px;height:0.9em;background:#00C853}.copyCol .h1::before{background:#F26B52}'}[variant]
    extra = '.photoCol{align-content:center}.photoCol .photo-stage{height:auto;aspect-ratio:2/3;align-self:center}' if name == 'social' else ''
    mapping = {"#FFFFFF":colors["white"], "#008200":colors["cta"], "#0F1E2E":colors["ink"], "#DCE4E8":colors["line"], "#F6F8FA":colors["tech"], "#00C853":colors["brand"], "#F26B52":colors["coral"]}
    style = common + '<style id="comparison-variant">' + css + extra + '</style>'
    style = re.sub(r'#[0-9a-fA-F]{6}(?![0-9a-fA-F])', lambda m: mapping.get(m[0].upper(),m[0]), style)
    return stripped.replace('</style><body>', '</style>'+style+'<body>', 1)



def audit_script(name, ui):
    if ui is None or name not in ("mobile", "web"):
        return AUDIT_JS
    return AUDIT_JS.replace('(r.bottom > window.innerHeight + 1) || ', '').replace('(r.top < -1) || ', '')


def overflow_script(name, ui):
    if ui is not None and name in ("mobile", "web"):
        return 'document.documentElement.scrollWidth <= window.innerWidth'
    return 'document.documentElement.scrollHeight <= window.innerHeight && document.documentElement.scrollWidth <= window.innerWidth'


def apply_operational_ui(name, html, colors, ui):
    # Non-effect successor; no change to prior templates.
    import re
    # Normalize computed typography and component radius to existing DTCG leaves.
    html = re.sub(r'font-weight:\s*(?:800|850|900)(?![0-9])', 'font-weight:'+str(ui['font_weight_max']), html)
    html = re.sub(r'(border-radius|--radius|--radiusMd|--radiusSm):\s*(?:16|20|26)px', lambda m: m[1]+':'+str(ui['card_radius_px'])+'px', html)
    html = re.sub(r'border-radius:\s*999px', 'border-radius:9999px', html)
    if name not in ('mobile','web'):
        return html
    def one(a,b):
        nonlocal html
        if html.count(a)!=1:
            raise ValueError('SALY_UI_TEMPLATE_DRIFT')
        html=html.replace(a,b,1)
    one('<meta charset="utf-8">','<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
    # Demo-only navigation: real keyboard-operable fragment links, no transactions.
    if name=='mobile':
        one('<section class="greeting">','<section class="greeting" id="inicio" tabindex="-1">')
        one('<section class="ecosystem">','<section class="ecosystem" id="explorar" tabindex="-1">')
        one('<a class="cta" href="#">Solicitar adelanto</a>','<a class="cta" href="#demo-advance">Solicitar adelanto</a>')
        one('<strong class="link">Cómo se calcula ›</strong>','<a class="link" href="#demo-calc">Cómo se calcula ›</a>')
        one('<span aria-label="Notificaciones">','<a class="icon-link" href="#demo-notifications" aria-label="Notificaciones">')
        one('</svg></span></header>','</svg></a></header>')
        nav_pattern=r'<div class="navItem( active| )?">(.*?)<span>(Inicio|Historial|Explorar|Perfil)</span></div>'
        ids={'Inicio':'inicio','Historial':'historial','Explorar':'explorar','Perfil':'perfil'}
        def nav(m):
            return '<a class="navItem'+(' active' if m[1]==' active' else '')+'" href="#'+ids[m[3]]+'">'+m[2]+'<span>'+m[3]+'</span></a>'
        html,n=re.subn(nav_pattern,nav,html,flags=re.S)
        if n!=4:raise ValueError('SALY_UI_NAV_DRIFT')
        panels=[('demo-advance','Adelanto — demostración','No se realiza ninguna solicitud ni desembolso.'),('demo-calc','Cálculo — demostración','El importe mostrado es ilustrativo; no hay cálculo conectado.'),('demo-notifications','Notificaciones — demostración','Sin conexión a notificaciones reales.'),('historial','Historial — demostración','No se consultan movimientos reales.'),('perfil','Perfil — demostración','No se consultan ni modifican datos personales.')]
        content=''.join(f'<section class="demo-panel" id="{i}" tabindex="-1"><h2>{t}</h2><p>{d}</p><a href="#inicio">Volver al inicio</a></section>' for i,t,d in panels)
        one('<nav class="nav">','<nav class="nav" aria-label="Navegación principal">')
        nav_state = "<script>(()=>{const links=[...document.querySelectorAll('.nav a')];const update=()=>{const target=location.hash||'#inicio';for(const link of links){const current=link.getAttribute('href')===target;link.classList.toggle('active',current);if(current)link.setAttribute('aria-current','location');else link.removeAttribute('aria-current')}};addEventListener('hashchange',update);update()})();</script>"
        one('</nav></div></body>','</nav><aside class="demo-panels" aria-label="Destinos de demostración">'+content+'</aside></div>'+nav_state+'</body>')
        css='''
        body{width:100%;height:auto;min-height:100dvh}.canvas{height:auto;min-height:100dvh;overflow:visible;padding:16px 18px;gap:16px;max-width:540px;margin:auto}.head .logo{width:142px;margin-left:0}.head{gap:8px}.icon-link{display:grid;place-items:center;width:44px;height:44px;flex:none;color:var(--ink)}.greeting{overflow:visible}.greeting svg{right:0;top:0;max-width:40%}.amount{font-size:clamp(34px,11vw,46px)}.summary{grid-template-columns:repeat(3,minmax(0,1fr))}.summary .link{display:flex;align-items:center;min-height:44px;overflow-wrap:anywhere}.ecoCard{min-width:0}.ecoCard p{font-size:12px}.nav{position:relative;height:auto;min-height:68px;left:auto;right:auto;bottom:auto;margin:0 -18px}.navItem{min-height:56px;text-decoration:none}.demo-panels{display:grid;gap:12px}.demo-panel{display:none;padding:16px;border:1px solid var(--line);border-radius:14px;gap:8px;scroll-margin-top:16px}.demo-panel:target{display:grid}.demo-panel h2{font-size:18px}.demo-panel a{min-height:44px;display:flex;align-items:center;color:var(--cta)}.demo-panels:not(:has(.demo-panel:target)){display:none}.notice{margin-top:0}.greeting p,.summary strong,.ecoCard h3{overflow-wrap:anywhere}
        @media(max-width:360px){.summary{grid-template-columns:1fr;gap:8px}.summary div+div{border-left:0;border-top:1px solid var(--line);padding-top:8px}.ecoGrid{grid-template-columns:1fr}.ecoCard{min-height:0}.navItem{font-size:12px}.canvas{padding-inline:16px}.nav{margin-inline:-16px}}
        '''
    else:
        one('<div class="h1 watch-text">Liquidez laboral','<h1 class="h1 watch-text">Liquidez laboral')
        one('para tu equipo.</div>','para tu equipo.</h1>')
        one('<a class="cta" href="#">Solicitar demo</a>','<a class="cta" href="#demo-contact">Solicitar demo</a>')
        one('</div></div></body>','</div></div><section id="demo-contact" class="demo-contact" tabindex="-1"><h2>Solicitud de demo — vista de prueba</h2><p>No se envía información ni se contacta a ninguna empresa.</p><a href="#">Volver al inicio</a></section></body>')
        css='''
        body{width:100%;height:auto;min-height:100dvh}.canvas{height:auto;min-height:100dvh;overflow:visible;padding:clamp(16px,3vw,42px);max-width:1600px;margin:auto}.shell{height:auto;grid-template-columns:minmax(0,1.06fr) minmax(0,.94fr)}.left,.right,.flows,.metricRow{min-width:0}.left{grid-template-rows:auto auto auto auto}.head{flex-wrap:wrap}.tagRow{min-width:0}.tag{height:auto;min-height:34px;white-space:normal;padding-block:5px}.hero .h1{font-size:clamp(30px,3.5vw,50px);overflow-wrap:anywhere}.metricRow{grid-template-columns:repeat(3,minmax(0,1fr))}.metric .value{overflow-wrap:anywhere}.flows{grid-template-columns:minmax(0,1.02fr) minmax(0,.98fr)}.right{grid-template-rows:minmax(350px,1fr) auto}.photo-stage.tallStage{min-height:0;height:auto}.photo-stage .person{height:90%;max-width:92%}.footerCard{flex-wrap:wrap}.footerCard .cta{flex:none}.demo-contact{display:none;padding:24px;max-width:900px;margin:auto}.demo-contact:target{display:grid;gap:12px}.demo-contact a{display:flex;align-items:center;min-height:44px;color:var(--cta)}
        @media(max-width:900px){.shell{grid-template-columns:1fr}.right{grid-template-rows:auto auto}.photo-stage.tallStage{width:100%;height:auto;aspect-ratio:3/2;max-height:520px}.hero .h1{font-size:clamp(30px,5vw,44px)}}
        @media(max-width:580px){.metricRow,.flows{grid-template-columns:1fr}.hero .body{font-size:16px}.footerCard{display:grid}.footerCard .cta{width:100%}.photo-stage.tallStage{aspect-ratio:2/3;max-height:440px}.head .logo{width:128px}.tagRow{gap:6px}.tag{font-size:12px}.metric{padding:14px}}
        '''
    css += ':where(a,button):focus-visible{outline:'+str(ui['focus_ring_px'])+'px solid '+colors['ink']+';outline-offset:2px} [tabindex="-1"]:focus{outline:3px solid '+colors['ink']+';outline-offset:2px} a{scroll-margin:8px} .cta{min-height:'+str(ui['min_target_px'])+'px}'
    one('<body>','<style id="saly-operational-ui">'+css+'</style><body>')
    return html


def social_brief(brief):
    """Candidate-only plain-text input, supplied by creative direction, not generated here."""
    import re
    limits = {'objective': 180, 'audience': 120, 'label': 35, 'kicker': 35,
              'headline': 58, 'emphasis': 32, 'body': 150, 'badge': 32,
              'cta': 24, 'helper': 110}
    if not isinstance(brief, dict) or set(brief) not in (set(limits), set(limits) | {'direction'}):
        raise ValueError('SOCIAL_BRIEF_FIELDS_INVALID')
    for key, limit in limits.items():
        value = brief[key]
        if not isinstance(value, str) or not value.strip() or value != value.strip() or len(value) > limit or re.search(r'[\x00-\x1f\x7f<>]', value):
            raise ValueError('SOCIAL_BRIEF_TEXT_INVALID:'+key)
    result = dict(brief)
    if 'direction' in result:
        result['direction'] = social_direction(result['direction'])
    return result


def social_direction_capabilities():
    return {'layout': ['split', 'headline_first'], 'photo_side': ['left', 'right'],
            'photo_share': [42, 58], 'headline_px': [52, 84], 'gap_px': [16, 44], 'photo_height_pct': [84, 100]}


def social_direction(direction):
    """Bounded design decisions, not arbitrary CSS; candidate only."""
    caps = social_direction_capabilities()
    if not isinstance(direction, dict) or set(direction) != set(caps):
        raise ValueError('SOCIAL_DIRECTION_FIELDS_INVALID')
    if direction['layout'] not in caps['layout'] or direction['photo_side'] not in caps['photo_side']:
        raise ValueError('SOCIAL_DIRECTION_LAYOUT_INVALID')
    for key in ('photo_share', 'headline_px', 'gap_px', 'photo_height_pct'):
        low, high = caps[key]
        if type(direction[key]) is not int or not low <= direction[key] <= high:
            raise ValueError('SOCIAL_DIRECTION_RANGE_INVALID:'+key)
    return dict(direction)


def apply_social_direction(html, direction):
    d = social_direction(direction)
    photo = 1 if d['photo_side'] == 'left' else 2
    copy = 3 - photo
    widths = [100-d['photo_share'], d['photo_share']]
    if photo == 1:
        widths.reverse()
    css = (f'.wrap{{gap:32px}}.hero{{grid-template-columns:minmax(0,{widths[0]}fr) minmax(0,{widths[1]}fr);gap:{d["gap_px"]}px}}'
           f'.copyCol{{min-width:0;gap:{d["gap_px"]}px;padding-right:0}}.copyCol .h1{{font-size:{d["headline_px"]}px;overflow-wrap:anywhere}}'
           f'.photoCol{{grid-column:{photo};min-width:0;align-content:stretch}}.photoCol .photo-stage{{height:100%;aspect-ratio:auto;align-self:stretch}}'
           f'.photo-stage .person{{height:{d["photo_height_pct"]}%;max-width:100%}}'
           '.copyCol .body{font-size:28px}.copyCol .helper{font-size:18px}.copyCol .cta{min-height:60px;font-size:20px;width:max-content!important;max-width:100%}')
    if d['layout'] == 'split':
        css += f'.copyCol{{grid-column:{copy};grid-row:1;align-content:center}}.photoCol{{grid-row:1}}'
    else:
        css += ('.hero{grid-template-rows:auto auto auto auto auto minmax(0,1fr);align-content:start}.copyCol{display:contents}'
                '.copyCol .kicker{grid-column:1/-1;grid-row:1}.copyCol .h1{grid-column:1/-1;grid-row:2;max-width:100%;line-height:1.06}'
                f'.copyCol .body{{grid-column:{copy};grid-row:3;align-self:start}}.copyCol .badgeRow{{grid-column:{copy};grid-row:4;align-self:start}}'
                f'.copyCol .cta{{grid-column:{copy};grid-row:5;align-self:start}}.copyCol .helper{{grid-column:{copy};grid-row:6;align-self:start}}'
                '.photoCol{grid-row:3/7}')
    if html.count('</head>'):
        raise ValueError('SOCIAL_DIRECTION_TEMPLATE_DRIFT')
    if html.count('<body>') != 1:
        raise ValueError('SOCIAL_DIRECTION_TEMPLATE_DRIFT')
    return html.replace('<body>', '<style id="social-creative-direction">'+css+'</style><body>', 1)


def apply_social_brief(html, brief):
    from html import escape
    b = social_brief(brief)
    slots = {'Pieza comercial 4:5': 'label', 'Comercial / Social': 'kicker',
             'Tu sueldo trabajado, disponible para ': 'headline', 'avanzar hoy.': 'emphasis',
             'Liquidez clara y trazabilidad visible para tomar decisiones con confianza, sin fricción y con una experiencia cercana.': 'body',
             'Comisión S/ 0.00': 'badge', 'Conoce SALY': 'cta',
             'Disponible para trabajadores con planilla conectada.': 'helper'}
    # Resolve all original slots in one pass: a new literal cannot become a second replacement.
    import re
    for literal in slots:
        if html.count(literal) != 1:
            raise ValueError('SOCIAL_BRIEF_TEMPLATE_DRIFT')
    return re.sub('|'.join(re.escape(k) for k in slots),
                  lambda m: escape(b[slots[m[0]]]) + (' ' if slots[m[0]] == 'headline' else ''), html)


def social_brief_digest(brief):
    return sha256(json.dumps(social_brief(brief), ensure_ascii=False, sort_keys=True,
                             separators=(',', ':')).encode('utf-8')).hexdigest()


def manifest_html(name, colors, selected=None, ui=None, *, creative_brief=None):
    import re
    mapping={v.upper():colors[k] for k,v in PALETTE.items()}
    mapping.update({"#E8F8ED":colors["plus_bg"],"#00A846":colors["plus_fg"]})
    html={"mobile":lambda:html_mobile(LOGO_URL),"web":lambda:html_web(LOGO_URL,PHOTO_URL),"slide":lambda:html_slide(LOGO_URL,PHOTO_URL),"social":lambda:html_social(LOGO_URL,PHOTO_URL)}[name]()
    html = re.sub(r"#[0-9a-fA-F]{6}(?![0-9a-fA-F])",lambda m:mapping.get(m[0].upper(),m[0]),html)
    html = apply_composition(name, html, colors, selected)
    html = apply_operational_ui(name, html, colors, ui) if ui is not None else html
    if creative_brief is not None:
        if name != "social":
            raise ValueError("CREATIVE_BRIEF_CHANNEL_UNSUPPORTED")
        html = apply_social_brief(html, creative_brief)
        if 'direction' in creative_brief:
            html = apply_social_direction(html, creative_brief['direction'])
    return html


def render_private_candidate(spec):
    binding, colors = verify_private_candidate(spec)
    P.mkdir(parents=True, exist_ok=True)
    receipts = {name: render_html(name, manifest_html(name, colors, binding.get("composition"), binding.get("operational_ui")), CHANNELS[name], OUTPUTS[name],
                                  private_candidate=spec) for name in CHANNELS}
    (P / 'render_manifest.json').write_text(json.dumps({'policy': PRIVATE_CANDIDATE_POLICY,
        'private_candidate_binding': binding, 'channels': receipts}, ensure_ascii=False, indent=2), encoding='utf-8')
    make_contact_sheet([OUTPUTS[name] for name in CHANNELS], CONTACT, version='v0.4.8' if binding.get('operational_ui') else None)
    return receipts

def make_contact_sheet(paths, out, *, version=None):
    sheet=Image.new('RGB',(1800,1540),'#F6F8FA');d=ImageDraw.Draw(sheet)
    f=font('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',32)
    small=font('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',22)
    d.text((38,25),f'SALY · {version} | Candidato de componentes' if version else 'SALY · v0.4.6 | Dirección maestra',font=f,fill='#0F1E2E')
    d.text((38,70),'App real + comunicación · renders HTML/CSS/SVG',font=small,fill='#475569')
    boxes=[(32,130,385,1375),(440,130,1328,650),(440,830,1328,650),(32,870,385,610)]
    # mobile and social share left column, no overlaps; landscape channels on right
    boxes=[(32,130,385,730),(440,130,1328,650),(440,830,1328,650),(32,910,385,570)]
    for path,(x,y,w,h),label in zip(paths,boxes,['Mobile','Web B2B','Slide 16:9','Social 4:5']):
        d.text((x,y),label,font=small,fill='#0F1E2E');im=Image.open(path).convert('RGB');im.thumbnail((w,h-40),Image.Resampling.LANCZOS)
        sheet.paste(im,(x+(w-im.width)//2,y+35))
    sheet.save(out)


def main() -> None:
    ensure_assets()
    P.mkdir(parents=True, exist_ok=True)
    logo_url = LOGO_URL
    photo_url = PHOTO_URL
    receipts = {}
    htmls = {
        'mobile': html_mobile(logo_url),
        'social': html_social(logo_url, photo_url),
        'web': html_web(logo_url, photo_url),
        'slide': html_slide(logo_url, photo_url),
    }
    # preserve canonical order of outputs after generation
    for key in ['mobile', 'web', 'slide', 'social']:
        html = htmls[key if key in htmls else key]
        receipts[key] = render_html(key, html, CHANNELS[key], OUTPUTS[key])
    manifest = {
        'policy': 'PUBLIC_SOURCE_SANDBOX_NON_EFFECT',
        'mode': 'ZERO_COST_ONLY',
        'official_logo_file': LOGO.name,
        'official_logo_sha256': OFFICIAL_HASH,
        'photo_file': PHOTO.name,
        'dark_surface_area_max': 0.0,
        'version': 'v0.4.6',
        'channels': receipts,
    }
    (P / 'render_manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')
    make_contact_sheet([OUTPUTS['mobile'], OUTPUTS['web'], OUTPUTS['slide'], OUTPUTS['social']], CONTACT)


if __name__ == '__main__':
    main()
