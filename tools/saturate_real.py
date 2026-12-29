"""ИЗМЕНЕНО 29.12.2026, 17:40 (новый файл; Никита: «добавь красок, а то все ржавое, все одно и то же»).
Делает текстуры моделей сочнее: насыщенность ×1.5, контраст ×1.08. Ржавчина остаётся ржавчиной, но цвета
каждого здания (зелёный контейнер, белая лаборатория, синие тенты рынка) становятся различимы с высоты камеры.
Запуск после tools/build_models.py:  python3 tools/saturate_real.py "bld3_*"
"""
import glob, sys
from PIL import Image, ImageEnhance

pattern = sys.argv[1] if len(sys.argv) > 1 else "bld3_*"
for path in glob.glob(f"assets/models/real/{pattern}_0.png"):
    im = Image.open(path)
    alpha = im.getchannel("A") if im.mode == "RGBA" else None
    rgb = ImageEnhance.Color(im.convert("RGB")).enhance(1.5)     # насыщенность
    rgb = ImageEnhance.Contrast(rgb).enhance(1.08)               # чуть контраста — детали читаются
    if alpha:
        rgb.putalpha(alpha)
    rgb.save(path)
    print("ok", path)
