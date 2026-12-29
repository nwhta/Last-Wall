"""gen_textures.py — ИЗМЕНЕНО 29.12.2026, 19:50 (новый файл). ВРЕМЕННЫЕ ТЕКСТУРЫ ДЕТАЛЕЙ, пока ChatGPT рисует задание 29.
Никита: «текстура цистерн растянутая». Растянутая — потому что короткую нарисованную цистерну тянули на длинную.
Здесь текстура сразу ДЛИННАЯ: листы обшивки, кольцевые сварные швы, ряды заклёпок, потёки ржавчины, шум краски.
Когда придут t29_tex_*.png от ChatGPT — kitbash возьмёт их вместо этих.
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from pathlib import Path

OUT = Path(__file__).parent / "tex"
OUT.mkdir(exist_ok=True)
rng = np.random.default_rng(7)


def noise(w, h, scale, amp):
    """Мягкий шум: маленькая случайная картинка, растянутая до размера — пятна краски и грязи."""
    small = rng.random((max(2, h // scale), max(2, w // scale)))
    img = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return (np.asarray(img, dtype=np.float32) / 255.0 - 0.5) * amp


def tank(w=1024, h=256, base=(168, 170, 166)):
    a = np.zeros((h, w, 3), np.float32) + np.array(base, np.float32)
    a += (noise(w, h, 64, 40) + noise(w, h, 8, 14))[..., None]
    img = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    for k in range(1, 6):                                  # кольцевые швы — поперёк цистерны
        x = int(w * k / 6)
        d.line([(x, 0), (x, h)], fill=(110, 108, 102), width=3)
        for y in range(6, h, 14):                          # заклёпки вдоль шва
            d.ellipse([x - 7, y - 2, x - 3, y + 2], fill=(205, 205, 198))
            d.ellipse([x + 3, y - 2, x + 7, y + 2], fill=(205, 205, 198))
    for y in (h // 3, 2 * h // 3):                         # продольные швы листов
        d.line([(0, y), (w, y)], fill=(125, 123, 118), width=2)
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    a = np.asarray(img, np.float32)
    for _ in range(40):                                    # потёки ржавчины вниз (вниз — это край v = 1)
        x = rng.integers(0, w); y0 = rng.integers(0, h // 2); ln = rng.integers(20, h // 2)
        a[y0:y0 + ln, x:x + rng.integers(2, 6)] *= np.array([1.05, 0.82, 0.62])
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def grating(w=256, h=256):
    img = Image.new("RGB", (w, h), (60, 60, 58))
    d = ImageDraw.Draw(img)
    for x in range(0, w, 12):
        d.line([(x, 0), (x, h)], fill=(140, 138, 130), width=3)
    for y in range(0, h, 32):
        d.line([(0, y), (w, y)], fill=(120, 118, 110), width=4)
    return img


def paint(color, w=256, h=256):
    a = np.zeros((h, w, 3), np.float32) + np.array(color, np.float32)
    a += (noise(w, h, 32, 30) + noise(w, h, 6, 10))[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


tank().save(OUT / "tank.png")
tank(base=(150, 120, 84)).save(OUT / "tank_rust.png")
grating().save(OUT / "grating.png")
paint((70, 72, 74)).save(OUT / "steel_dark.png")
paint((180, 150, 40)).save(OUT / "yellow.png")
paint((150, 40, 32)).save(OUT / "red.png")
paint((128, 126, 120)).save(OUT / "concrete.png")
print("ok", sorted(p.name for p in OUT.iterdir()))
