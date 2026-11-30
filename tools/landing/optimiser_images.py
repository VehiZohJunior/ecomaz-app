"""Convertit tools/landing/captures/*.png en landing/images/*.webp (légères)."""
import os
from PIL import Image
ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(os.path.dirname(os.path.dirname(ICI)), 'landing', 'images')
os.makedirs(SORTIE, exist_ok=True)
for f in sorted(os.listdir(os.path.join(ICI, 'captures'))):
    if not f.endswith('.png'): continue
    im = Image.open(os.path.join(ICI, 'captures', f)).convert('RGB')
    im = im.resize((560, round(im.height * 560 / im.width)), Image.LANCZOS)
    dest = os.path.join(SORTIE, f[:-4] + '.webp')
    im.save(dest, 'WEBP', quality=78, method=6)
    print(f'{f[:-4]}.webp {os.path.getsize(dest) // 1024} Ko')
