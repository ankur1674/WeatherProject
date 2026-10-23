"""Paint one continuous 10-frame sky panorama (dawn -> day -> golden hour -> night)
and slice it into ten 1320x2868 App Store backgrounds."""
import numpy as np
from PIL import Image, ImageFilter
import os, sys

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
N = 10
FW, FH = 1320, 2868
S = 2                      # work at 1/2 res for soft fields
W, H = FW * N // S, FH // S
rng = np.random.default_rng(7)

def lerp(a, b, t): return a + (b - a) * t
def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t)
def hexc(h): h = h.lstrip('#'); return np.array([int(h[i:i+2], 16) for i in (0, 2, 4)], np.float32) / 255

# key frames along the panorama (x in frame units 0..10): top, mid, horizon colours
keys = [
    (0.0, '#22357a', '#6c7fc4', '#ffb08a'),   # dawn
    (1.2, '#1d63c9', '#58a6f0', '#bfe2ff'),   # morning
    (3.0, '#1667d6', '#4fa3f2', '#a9dcff'),   # bright day
    (5.0, '#1a6ad0', '#5aa7ee', '#c4e4ff'),   # afternoon
    (6.3, '#2f5cb4', '#7fa5e4', '#ffd29a'),   # late afternoon
    (7.2, '#34489e', '#b08ac4', '#ffb070'),   # golden hour
    (8.2, '#1c2466', '#55479a', '#e98aa0'),   # blue hour / dusk
    (9.2, '#0d1340', '#1d2561', '#3b3f86'),   # night
    (10.0, '#0a0f36', '#161d55', '#2c3277'),
]
xs = np.array([k[0] for k in keys])
def colat(fx, idx):
    cols = np.stack([hexc(k[idx]) for k in keys])
    return np.stack([np.interp(fx, xs, cols[:, c]) for c in range(3)], -1)

fx = np.linspace(0, N, W, dtype=np.float32)
top, mid, hor = colat(fx, 1), colat(fx, 2), colat(fx, 3)
y = np.linspace(0, 1, H, dtype=np.float32)[:, None, None]
# vertical gradient: top -> mid (0..0.55) -> horizon (0.55..0.86) -> slightly deeper ground haze
t1 = smooth(0.0, 0.58, y); t2 = smooth(0.50, 0.88, y)
img = lerp(lerp(top[None], mid[None], t1), hor[None], t2)
# below the horizon a soft atmospheric band that dims a touch


# ---- sun path: an arc across the panorama, like the app's sun arc ----
X = np.arange(W, dtype=np.float32)[None, :] / (W / N)   # frame units
Y = np.arange(H, dtype=np.float32)[:, None] / H
def sun_xy(f):
    # rises near f=0.55, peaks ~3.6, sets ~7.6
    p = (f - 0.55) / (7.6 - 0.55)
    return f, 0.86 - 0.62 * np.sin(np.clip(p, 0, 1) * np.pi)

SUNS = [(0.70, 0.80, 1.0), (7.45, 0.78, 1.0)]   # (frame x, y, strength): sunrise + sunset only
glow = np.zeros((H, W), np.float32)
warm = np.zeros((H, W), np.float32)
for sx, sy, k in SUNS:
    d2 = ((X - sx) * (FW / FH)) ** 2 + (Y - sy) ** 2
    glow += (np.exp(-d2 / 0.004) * 0.55 + np.exp(-d2 / 0.03) * 0.25) * k
    warm += np.exp(-d2 / 0.09) * 0.55 * k
# daytime: soft light falling from above
glow += (np.exp(-(Y / 0.35) ** 2) * 0.10 * smooth(1.0, 2.2, X) * (1 - smooth(5.6, 6.8, X)))
sun_col = hexc('#fff1c9'); warm_col = hexc('#ffad66')
img = img + glow[..., None] * sun_col * 0.9
img = lerp(img, warm_col[None, None], np.clip(warm, 0, 0.6)[..., None])

# ---- clouds: anisotropic fbm, lit warm near the sun, fewer at night ----
def noise(sh, scale_x, scale_y):
    gh, gw = max(2, int(H / scale_y)), max(2, int(W / scale_x))
    g = rng.random((gh, gw)).astype(np.float32)
    im = Image.fromarray((g * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)
    return np.asarray(im, np.float32) / 255
fbm = sum(noise(None, 260 / 2 ** o, 70 / 2 ** o) * (0.5 ** o) for o in range(5))
fbm /= sum(0.5 ** o for o in range(5))
cloudiness = np.interp(fx, [0, 1.5, 3, 5, 7, 8.5, 10], [0.55, 0.62, 0.66, 0.62, 0.58, 0.50, 0.40])[None, :]
band = smooth(0.02, 0.22, Y) * (1 - smooth(0.70, 0.92, Y)) * 0.85 + 0.15
dens = smooth(cloudiness, cloudiness + 0.16, fbm) * band
dens = np.asarray(Image.fromarray((dens * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5)), np.float32) / 255
# cloud colour: bright white by day, rose/peach at golden, cool lilac at night
c_day = hexc('#ffffff'); c_gold = hexc('#ffd0b0'); c_dusk = hexc('#c99ad0'); c_night = hexc('#4a548f'); c_dawn = hexc('#ffc6c0')
cfx = fx
cw = np.stack([np.interp(cfx, [0, 1.2, 6.0, 7.2, 8.2, 9.2, 10],
               [c_dawn[c], c_day[c], c_day[c], c_gold[c], c_dusk[c], c_night[c], c_night[c]]) for c in range(3)], -1)[None]
shade = 0.86 + 0.14 * (1 - smooth(0.0, 1.0, fbm))
alpha = np.interp(fx, [0, 1, 8, 9.3, 10], [0.40, 0.48, 0.42, 0.26, 0.22])[None, :]
a = (dens * alpha)[..., None]
img = img * (1 - a) + cw * shade[..., None] * a
# silver lining near the sun
img = img + (glow * dens * 1.2)[..., None] * sun_col * 0.5

img = np.clip(img, 0, 1)
base = Image.fromarray((img * 255).astype(np.uint8))

# ---- full-res slices with sun disc, stars, moon, meeting thread, grain ----
from PIL import ImageDraw
for i in range(N):
    sl = base.crop((i * FW // S, 0, (i + 1) * FW // S, H)).resize((FW, FH), Image.BICUBIC)
    arr = np.asarray(sl, np.float32) / 255
    yy, xx = np.mgrid[0:FH, 0:FW].astype(np.float32)
    fxx = i + xx / FW
    for sxg, syg, k in SUNS:
        if i <= sxg < i + 1:
            cx, cy = (sxg - i) * FW, syg * FH
            d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
            disc = 1 - smooth(70, 76, d)
            arr = lerp(arr, hexc('#fff3d6')[None, None], disc[..., None])
    # stars at dusk/night
    starmask = smooth(7.8, 9.2, fxx) * (1 - smooth(0.55, 0.85, yy / FH))
    if starmask.max() > 0.01:
        n = 1400
        sxs = rng.integers(0, FW, n); sys_ = rng.integers(0, int(FH * 0.85), n)
        mag = rng.random(n) ** 3
        st = np.zeros((FH, FW), np.float32)
        st[sys_, sxs] = 0.35 + 0.65 * mag
        sti = Image.fromarray((st * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.1))
        st = np.asarray(sti, np.float32) / 255 * 3.2
        big = mag > 0.85
        for x0, y0 in zip(sxs[big], sys_[big]):
            pass
        arr = arr + (np.clip(st, 0, 1) * starmask)[..., None] * hexc('#fdf6ff')
    # moon in the last frame
    if i == N - 1:
        cx, cy, r = 980, 640, 64
        d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
        d2 = np.sqrt((xx - cx + 34) ** 2 + (yy - cy + 18) ** 2)
        crescent = (1 - smooth(r - 2, r + 1, d)) * smooth(r - 6, r + 2, d2)
        halo = np.exp(-(d / 240) ** 2) * 0.22
        arr = arr + halo[..., None] * hexc('#c8d4ff')
        arr = lerp(arr, hexc('#eef2ff')[None, None], crescent[..., None])
    # film grain (fine, monochrome)
    grain = rng.normal(0, 0.011, (FH, FW)).astype(np.float32)
    arr = np.clip(arr + grain[..., None], 0, 1)
    out = Image.fromarray((arr * 255).astype(np.uint8))
    out.save(os.path.join(OUT, f'bg{i+1:02d}.jpg'), quality=90, subsampling=0)
    print('frame', i + 1)

# contact sheet for review
sheet = Image.new('RGB', (FW * N // 6, FH // 6))
for i in range(N):
    sheet.paste(Image.open(os.path.join(OUT, f'bg{i+1:02d}.jpg')).resize((FW // 6, FH // 6)), (i * FW // 6, 0))
sheet.save(os.path.join(OUT, '_pano.jpg'), quality=85)
