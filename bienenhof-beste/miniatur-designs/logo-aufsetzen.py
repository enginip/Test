"""Setzt das runde Bienenhof-Beste-Siegel unten rechts auf jedes Bild.
Aufruf: python3 logo-aufsetzen.py bild1.jpg bild2.jpg ...  -> *-mit-logo.png
"""
import sys
from pathlib import Path
from PIL import Image, ImageFilter

logo = Image.open(Path(__file__).with_name("logo-siegel-rund.png")).convert("RGBA")
for f in sys.argv[1:]:
    im = Image.open(f).convert("RGBA")
    w, h = im.size
    size = int(min(w, h) * 0.24)
    lg = logo.resize((size, size), Image.LANCZOS)
    m = int(min(w, h) * 0.04)
    x, y = w - size - m, h - size - m
    shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow.putalpha(lg.getchannel("A").point(lambda a: int(a * 0.45)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(size // 30))
    im.alpha_composite(shadow, (x + size // 60, y + size // 40))
    im.alpha_composite(lg, (x, y))
    out = Path(f).with_name(Path(f).stem + "-mit-logo.png")
    im.convert("RGB").save(out)
    print("gespeichert:", out)
