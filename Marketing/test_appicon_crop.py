#!/usr/bin/env python3
"""Check how the shipped app icon survives Twitter's circular crop.

D1 = icon as-is, circle-cropped.  D2 = icon zoomed so the mark fills more of the circle.
Compares both against generated variant A at true timeline size.
"""
import os
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ICON = os.path.join(HERE, "..", "LDWeather", "Assets.xcassets", "AppIcon.appiconset", "1024.png")
OUT = os.path.join(HERE, "avatar")


def circle_mask(size):
    m = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(m).ellipse([0, 0, size * 4 - 1, size * 4 - 1], fill=255)
    return m.resize((size, size), Image.LANCZOS)


def zoom(img, factor):
    """Scale up about the centre and crop back to original size."""
    w, h = img.size
    big = img.resize((int(w * factor), int(h * factor)), Image.LANCZOS)
    bw, bh = big.size
    left, top = (bw - w) // 2, (bh - h) // 2
    return big.crop((left, top, left + w, top + h))


def save_set(img, name):
    img = img.convert("RGB").resize((1000, 1000), Image.LANCZOS)
    img.save(os.path.join(OUT, f"{name}.png"))
    img.resize((400, 400), Image.LANCZOS).save(os.path.join(OUT, f"{name}_400.png"))
    img.resize((48, 48), Image.LANCZOS).resize((192, 192), Image.NEAREST).save(
        os.path.join(OUT, f"{name}_proof48.png"))
    return img


if __name__ == "__main__":
    icon = Image.open(ICON).convert("RGB")
    d1 = save_set(icon, "D1_appicon_asis")
    # 1.20 keeps the crescent's outer edge at ~0.91 of the crop radius — fills the
    # circle without clipping. 1.32 pushes the moon past the edge.
    d2 = save_set(zoom(icon, 1.20), "D2_appicon_zoomed")
    a = Image.open(os.path.join(OUT, "A_sun_moon.png")).convert("RGB")

    # Contact sheet: circle-cropped, at real display scale (400px) and timeline scale (48px)
    disc, small, pad = 300, 48, 30
    items = [("D1 as-is", d1), ("D2 zoomed", d2), ("A generated", a)]
    sheet = Image.new("RGB", (pad + (disc + pad) * len(items), disc + small + pad * 3), (18, 18, 20))
    mb, ms = circle_mask(disc), circle_mask(small)
    for i, (_, im) in enumerate(items):
        x = pad + i * (disc + pad)
        sheet.paste(im.resize((disc, disc), Image.LANCZOS), (x, pad), mb)
        sheet.paste(im.resize((small, small), Image.LANCZOS), (x + disc // 2 - small // 2, pad * 2 + disc), ms)
    sheet.save(os.path.join(OUT, "_appicon_comparison.png"))
    print("wrote comparison")
