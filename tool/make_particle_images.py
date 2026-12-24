#!/usr/bin/env python3
"""يحوّل صور التأثير المتساقط (design/particles/*.png) إلى WebP صغير 128×128
ويكتبها داخل lib/models/particle_images.dart كـ data URI، عشان تشتغل نفسها
بالتطبيق وصفحة الضيف ومولّد /q بدون أي ملف خارجي.

التشغيل من جذر المشروع:  python3 tool/make_particle_images.py
يحتاج Pillow (pip install pillow).
"""
import base64
import io
import pathlib

from PIL import Image
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / 'design' / 'particles'
OUT = ROOT / 'lib' / 'models' / 'particle_images.dart'
SIZE = 128

# معرّف الصورة ← اسم الملف
IMAGES = {
    'rays': 'rays.png',
    'flare': 'flare.png',
    'cream_star': 'cream-star.png',
}


def encode(path: pathlib.Path) -> str:
    im = Image.open(path).convert('RGBA')
    alpha = np.array(im)[..., 3]
    ys, xs = np.where(alpha > 4)
    cx, cy = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2
    half = max(xs.max() - xs.min(), ys.max() - ys.min()) / 2 + 4
    im = im.crop((int(cx - half), int(cy - half), int(cx + half), int(cy + half)))
    im = im.resize((SIZE, SIZE), Image.LANCZOS)
    buf = io.BytesIO()
    im.save(buf, 'WEBP', quality=82, method=6)
    return 'data:image/webp;base64,' + base64.b64encode(buf.getvalue()).decode()


def main():
    lines = [
        '// ملف مولّد بـ tool/make_particle_images.py من design/particles/ - لا تعدّله يدوياً.',
        '// صور التأثير المتساقط (WebP 128×128) كـ data URI.',
        '// ignore_for_file: lines_longer_than_80_chars',
        'library;',
        '',
        'const kParticleImages = <String, String>{',
    ]
    for key, name in IMAGES.items():
        uri = encode(SRC / name)
        lines.append(f"  '{key}': '{uri}',")
        print(key, len(uri), 'chars')
    lines += ['};', '']
    OUT.write_text('\n'.join(lines), encoding='utf-8')
    print('wrote', OUT.relative_to(ROOT))


if __name__ == '__main__':
    main()
