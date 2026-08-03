#!/usr/bin/env python3
"""Generate X/Twitter profile pictures for OurSky.

Twitter crops avatars to a circle and renders them at ~48px in timeline, so every
variant here is composed inside the inscribed circle with margin, and checked at 48px.

Output: Marketing/avatar/*.png at 1000x1000, plus 48px legibility proofs.
"""
import os
import numpy as np
from PIL import Image

SIZE = 1000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "avatar")

# Palette lifted from the app icon + AppStoreScreenshots/compose.py
NIGHT_CORE = np.array([16, 22, 38], dtype=float)   # lifted midnight navy
NIGHT_EDGE = np.array([6, 9, 16], dtype=float)     # near-black rim
SUN_CORE = np.array([255, 249, 224], dtype=float)  # white-hot centre
SUN_MID = np.array([255, 196, 74], dtype=float)    # amber
SUN_EDGE = np.array([243, 154, 32], dtype=float)   # deep amber rim
SUN_GLOW = np.array([255, 156, 44], dtype=float)
MOON_LIT = np.array([233, 242, 255], dtype=float)
MOON_SHADE = np.array([176, 199, 228], dtype=float)
DAY_TOP = np.array([54, 142, 224], dtype=float)    # saturated sky, not washed
DAY_BOT = np.array([126, 196, 242], dtype=float)


def grid(n=SIZE):
    """Normalised coords in [-1, 1], plus the pixel size for anti-aliasing."""
    a = (np.arange(n) + 0.5) / n * 2.0 - 1.0
    x, y = np.meshgrid(a, a)
    return x, y, 2.0 / n


def smoothstep(edge0, edge1, v):
    t = np.clip((v - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def disc(x, y, cx, cy, r, px):
    """Anti-aliased filled circle mask."""
    d = np.hypot(x - cx, y - cy)
    aa = px * 1.2
    return smoothstep(r + aa, r - aa, d), d


def over(base, color, alpha):
    """Alpha-composite a colour (RGB array or 3-vector) onto base."""
    a = alpha[..., None]
    if color.ndim == 1:
        color = np.broadcast_to(color, base.shape)
    return base * (1 - a) + color * a


def radial_mix(d, r, stops):
    """Blend colour stops by normalised distance from a circle's centre."""
    t = np.clip(d / max(r, 1e-6), 0.0, 1.0)
    out = np.zeros(d.shape + (3,), dtype=float)
    for i in range(len(stops) - 1):
        (p0, c0), (p1, c1) = stops[i], stops[i + 1]
        seg = np.clip((t - p0) / (p1 - p0), 0.0, 1.0)
        band = ((t >= p0) & (t <= p1))[..., None]
        out = np.where(band, c0 + (c1 - c0) * seg[..., None], out)
    out = np.where((t >= stops[-1][0])[..., None], stops[-1][1], out)
    return out


def starfield(x, y, seed, count, keep_out):
    """Faint stars, kept clear of the main subjects."""
    rng = np.random.default_rng(seed)
    layer = np.zeros(x.shape, dtype=float)
    placed = 0
    while placed < count:
        sx, sy = rng.uniform(-0.95, 0.95, 2)
        if np.hypot(sx, sy) > 0.92:
            continue
        if any(np.hypot(sx - cx, sy - cy) < rr for cx, cy, rr in keep_out):
            continue
        rad = rng.uniform(0.004, 0.010)
        bright = rng.uniform(0.25, 0.85)
        d = np.hypot(x - sx, y - sy)
        layer += bright * np.exp(-(d / rad) ** 2)
        placed += 1
    return np.clip(layer, 0, 1)


def night_background(x, y, warm_at=None):
    """Deep navy radial, optionally with a warm bloom where the sun sits."""
    r = np.hypot(x, y)
    t = smoothstep(0.0, 1.25, r)[..., None]
    bg = NIGHT_CORE + (NIGHT_EDGE - NIGHT_CORE) * t
    if warm_at is not None:
        cx, cy, strength, spread = warm_at
        d = np.hypot(x - cx, y - cy)
        bloom = strength * np.exp(-(d / spread) ** 2.4)
        bg = bg + SUN_GLOW * bloom[..., None] * 0.42
    return bg


def draw_sun(base, x, y, cx, cy, r, px, glow=1.0):
    mask, d = disc(x, y, cx, cy, r, px)
    halo = np.exp(-(np.maximum(d - r, 0) / (r * 0.34)) ** 1.8)
    base = base + SUN_GLOW * (halo * 0.30 * glow)[..., None]
    body = radial_mix(d, r, [(0.0, SUN_CORE), (0.35, SUN_MID), (1.0, SUN_EDGE)])
    return over(base, body, mask)


def draw_crescent(base, x, y, cx, cy, r, px, bite=0.62, angle=-0.62):
    """Crescent = disc minus an offset disc, matching the app icon's lean."""
    full, d = disc(x, y, cx, cy, r, px)
    ox = cx + np.cos(angle) * r * bite
    oy = cy + np.sin(angle) * r * bite
    cut, _ = disc(x, y, ox, oy, r * 0.98, px)
    mask = np.clip(full - cut, 0.0, 1.0)
    shade = smoothstep(-r, r, (x - cx) + (y - cy) * 0.4)[..., None]
    body = MOON_LIT + (MOON_SHADE - MOON_LIT) * shade
    glow = np.exp(-(np.maximum(d - r, 0) / (r * 0.7)) ** 1.6)
    base = base + MOON_LIT * (glow * 0.10)[..., None]
    return over(base, body, mask)


def finish(rgb, name):
    """Clip, save at 1000px, and emit a 48px proof of timeline legibility."""
    img = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")
    img.save(os.path.join(OUT, f"{name}.png"))
    img.resize((400, 400), Image.LANCZOS).save(os.path.join(OUT, f"{name}_400.png"))
    img.resize((48, 48), Image.LANCZOS).resize((192, 192), Image.NEAREST).save(
        os.path.join(OUT, f"{name}_proof48.png")
    )
    return img


# --------------------------------------------------------------------------
# A — Sun & Moon, recomposed for the circular crop (closest to the app icon)
# --------------------------------------------------------------------------
def variant_a():
    x, y, px = grid()
    sun_c = (-0.18, 0.19, 0.34)
    moon_c = (0.33, -0.31, 0.22)
    bg = night_background(x, y, warm_at=(sun_c[0], sun_c[1], 0.16, 0.46))
    stars = starfield(x, y, 7, 26, [(sun_c[0], sun_c[1], 0.52), (moon_c[0], moon_c[1], 0.34)])
    bg = bg + np.array([226, 235, 255]) * (stars * 0.5)[..., None]
    bg = draw_crescent(bg, x, y, moon_c[0], moon_c[1], moon_c[2], px)
    bg = draw_sun(bg, x, y, sun_c[0], sun_c[1], sun_c[2], px)
    return finish(bg, "A_sun_moon")


# --------------------------------------------------------------------------
# B — Two Skies: day/night split, one sky each. Boldest at 48px.
# --------------------------------------------------------------------------
def variant_b():
    x, y, px = grid()
    r = np.hypot(x, y)

    # Day side (upper-left) / night side (lower-right), soft diagonal seam.
    seam = smoothstep(-0.10, 0.10, x + y)
    vert = smoothstep(-1.0, 1.0, y)[..., None]
    day = DAY_TOP + (DAY_BOT - DAY_TOP) * vert
    night = night_background(x, y)
    bg = day * (1 - seam)[..., None] + night * seam[..., None]

    # Sun sits well inside the day half (x+y < 0), moon well inside the night half.
    sun_c = (-0.33, -0.22, 0.30)
    moon_c = (0.30, 0.28, 0.25)
    stars = starfield(x, y, 21, 16, [(moon_c[0], moon_c[1], 0.40), (sun_c[0], sun_c[1], 0.42)])
    bg = bg + np.array([226, 235, 255]) * (stars * seam * 0.75)[..., None]

    bg = draw_sun(bg, x, y, sun_c[0], sun_c[1], sun_c[2], px, glow=0.45)
    bg = draw_crescent(bg, x, y, moon_c[0], moon_c[1], moon_c[2], px, bite=0.60, angle=-0.55)

    # Keep the seam from touching the crop edge
    bg = bg * smoothstep(1.02, 0.94, r)[..., None] + NIGHT_EDGE * smoothstep(0.94, 1.02, r)[..., None]
    return finish(bg, "B_two_skies")


# --------------------------------------------------------------------------
# C — Tight mark: oversized sun + crescent, maximum small-size legibility
# --------------------------------------------------------------------------
def variant_c():
    x, y, px = grid()
    sun_c = (-0.24, 0.14, 0.40)
    moon_c = (0.33, -0.30, 0.25)
    bg = night_background(x, y, warm_at=(sun_c[0], sun_c[1], 0.18, 0.50))
    stars = starfield(x, y, 33, 14, [(sun_c[0], sun_c[1], 0.58), (moon_c[0], moon_c[1], 0.40)])
    bg = bg + np.array([226, 235, 255]) * (stars * 0.45)[..., None]
    bg = draw_crescent(bg, x, y, moon_c[0], moon_c[1], moon_c[2], px, bite=0.58, angle=-0.5)
    bg = draw_sun(bg, x, y, sun_c[0], sun_c[1], sun_c[2], px, glow=0.9)
    return finish(bg, "C_tight_mark")


def contact_sheet(images, names):
    """Side-by-side circle crops at true display size for comparison."""
    pad, disc_px, label = 28, 260, 0
    sheet = Image.new("RGB", (pad + (disc_px + pad) * len(images), disc_px + pad * 2), (18, 18, 20))
    mask = Image.new("L", (disc_px * 4, disc_px * 4), 0)
    from PIL import ImageDraw
    ImageDraw.Draw(mask).ellipse([0, 0, disc_px * 4 - 1, disc_px * 4 - 1], fill=255)
    mask = mask.resize((disc_px, disc_px), Image.LANCZOS)
    for i, im in enumerate(images):
        thumb = im.resize((disc_px, disc_px), Image.LANCZOS)
        sheet.paste(thumb, (pad + i * (disc_px + pad), pad), mask)
    sheet.save(os.path.join(OUT, "_contact_sheet.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    a, b, c = variant_a(), variant_b(), variant_c()
    contact_sheet([a, b, c], ["A", "B", "C"])
    print("wrote", OUT)
