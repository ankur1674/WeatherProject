#!/usr/bin/env python3
"""Compose luxury App Store marketing frames around raw simulator screenshots.

Output: 1320x2868 PNG (6.9" App Store size), one per shot spec.
"""
import math
import random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1320, 2868
RAW = "raw"
OUT = "final"

IVORY = (245, 239, 228)
CHAMPAGNE = (232, 200, 122)
SAGE = (124, 185, 138)
ROSE = (255, 153, 191)
GOLD = (255, 219, 140)
SKY = (115, 199, 255)
MINT = (102, 242, 204)

NY = "/System/Library/Fonts/NewYork.ttf"
SF = "/System/Library/Fonts/SFNS.ttf"


def font(path, size, weight=400):
    f = ImageFont.truetype(path, size)
    try:
        axes = f.get_variation_axes()
        vals = []
        for ax in axes:
            name = ax["name"]
            if name == b"Weight":
                vals.append(weight)
            else:
                vals.append(ax["default"])
        f.set_variation_by_axes(vals)
    except Exception:
        pass
    return f


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def background(accent):
    """Deep night gradient with a soft aurora glow and faint stars."""
    img = Image.new("RGB", (W, H))
    top = (10, 14, 24)       # midnight indigo
    mid = (13, 19, 17)       # deep green-charcoal (app chrome)
    bot = (7, 10, 9)
    px = img.load()
    for y in range(H):
        t = y / H
        if t < 0.45:
            c = lerp(top, mid, t / 0.45)
        else:
            c = lerp(mid, bot, (t - 0.45) / 0.55)
        for x in range(0, W, 4):
            for k in range(4):
                if x + k < W:
                    px[x + k, y] = c

    # aurora glows: accent upper area, rose lower-right, drawn small then upscaled
    glow = Image.new("RGB", (66, 143), (0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([-30, 4, 44, 46], fill=tuple(int(c * 0.16) for c in accent))
    gd.ellipse([36, 96, 96, 140], fill=tuple(int(c * 0.10) for c in ROSE))
    gd.ellipse([10, 60, 60, 100], fill=(8, 10, 16))
    glow = glow.resize((W, H), Image.BICUBIC).filter(ImageFilter.GaussianBlur(60))
    img = Image.blend(img, Image.blend(img, glow, 0.9), 0.55)

    # faint stars in upper half
    rng = random.Random(7)
    d = ImageDraw.Draw(img, "RGBA")
    for _ in range(140):
        x = rng.uniform(0, W)
        y = rng.uniform(0, H * 0.55) ** 1.1
        r = rng.uniform(0.8, 2.2)
        a = int(rng.uniform(20, 90) * (1 - y / (H * 0.62)))
        if a > 0:
            d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 250, 240, a))
    return img


def meeting_thread(draw, cx, y, width=340, amp=7.0, color=GOLD):
    """The app's signature sine 'meeting thread' as a divider, fading at ends."""
    steps = 240
    for i in range(steps):
        t = i / (steps - 1)
        x = cx - width / 2 + t * width
        yy = y + math.sin(t * math.pi * 3) * amp
        fade = math.sin(t * math.pi)  # 0 at ends, 1 mid
        a = int(30 + 190 * fade)
        r = 2.2 if fade > 0.25 else 1.6
        draw.ellipse([x - r, yy - r, x + r, yy + r], fill=color + (a,))
    # tiny endpoints dots
    draw.ellipse([cx - width / 2 - 6, y - 3, cx - width / 2, y + 3], fill=color + (60,))


def rounded_screenshot(path, target_w, corner):
    shot = Image.open(path).convert("RGB")
    scale = target_w / shot.width
    shot = shot.resize((target_w, int(shot.height * scale)), Image.LANCZOS)
    mask = Image.new("L", shot.size, 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle([0, 0, shot.width - 1, shot.height - 1], radius=corner, fill=255)
    return shot, mask


def compose(shot_file, eyebrow, line1, line2, accent, out_file):
    img = background(accent)
    d = ImageDraw.Draw(img, "RGBA")

    # ---- Typography ----
    eb_font = font(SF, 44, weight=640)
    # letterspaced eyebrow
    eb_text = " ".join(eyebrow)  # crude tracking via spaces between chars
    ebw = d.textlength(eb_text, font=eb_font)
    d.text(((W - ebw) / 2, 150), eb_text, font=eb_font, fill=accent + (235,))

    hl_font = font(NY, 128, weight=580)
    y = 236
    for line in (line1, line2):
        if not line:
            continue
        lw = d.textlength(line, font=hl_font)
        d.text(((W - lw) / 2, y), line, font=hl_font, fill=IVORY + (255,))
        y += 150

    meeting_thread(d, W / 2, y + 60, color=GOLD)

    # ---- Device ----
    dev_w = 1064
    bezel = 30
    corner_screen = 148
    shot, mask = rounded_screenshot(shot_file, dev_w, corner_screen)
    dev_h = shot.height + bezel * 2
    dx = (W - dev_w - bezel * 2) // 2
    dy = y + 150

    # soft glow behind device
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.rounded_rectangle([dx - 26, dy - 26, dx + dev_w + bezel * 2 + 26, dy + dev_h + 26],
                         radius=corner_screen + bezel + 26,
                         fill=accent + (70,))
    glow = glow.filter(ImageFilter.GaussianBlur(70))
    img.paste(glow, (0, 0), glow)
    d = ImageDraw.Draw(img, "RGBA")

    # titanium edge: two strokes
    body = [dx, dy, dx + dev_w + bezel * 2, dy + dev_h]
    rad = corner_screen + bezel
    d.rounded_rectangle([body[0] - 4, body[1] - 4, body[2] + 4, body[3] + 4], radius=rad + 4,
                        fill=None, outline=(190, 186, 178, 140), width=4)
    d.rounded_rectangle(body, radius=rad, fill=(16, 16, 18, 255),
                        outline=(70, 70, 74, 255), width=2)
    # screen
    img.paste(shot, (dx + bezel, dy + bezel), mask)

    # subtle top edge highlight on bezel
    d.rounded_rectangle([body[0] + 8, body[1] + 8, body[2] - 8, body[3] + 200], radius=rad - 8,
                        outline=(255, 255, 255, 18), width=2)

    img = img.convert("RGB")
    img.save(out_file, "PNG")
    print("saved", out_file)


if __name__ == "__main__":
    import sys, os, json
    specs = json.load(open(sys.argv[1]))
    os.makedirs(OUT, exist_ok=True)
    for s in specs:
        compose(os.path.join(RAW, s["shot"]), s["eyebrow"], s["line1"], s.get("line2", ""),
                tuple(s["accent"]), os.path.join(OUT, s["out"]))
