"""ИЗМЕНЕНО 29.12.2026, 19:05 (новый файл; Никита: «должны быть шейдеры, материалы зданий, тени — здания никакие»).
Из цветной текстуры модели делает ещё две карты для материала:
  <имя>_n.png  — КАРТА НОРМАЛЕЙ: светлое на рисунке считаем выпуклым, тёмное (щели, швы, окна) — вдавленным.
                 По наклону этой «высоты» (оператор Собеля) получаем, куда смотрит поверхность в каждом пикселе.
                 Тогда свет солнца «цепляется» за доски, заклёпки и рёбра профнастила — плоская коробка выглядит рельефной.
  <имя>_ao.png — ЗАТЕНЕНИЕ ЩЕЛЕЙ (ambient occlusion): тёмные углубления становятся ещё темнее в тени.
Запуск:  python3 tools/make_normals.py "bld3_*" "wall3_*"
"""
import glob, sys
import numpy as np
from PIL import Image, ImageFilter

STRENGTH = 2.2          # насколько «рельефно»: больше — сильнее выпуклости

for pattern in (sys.argv[1:] or ["bld3_*"]):
    for path in glob.glob(f"assets/models/real/{pattern}_0.png"):
        im = Image.open(path).convert("RGB")
        # высота = яркость, чуть размытая (чтобы шум текстуры не стал «песком»)
        h = np.asarray(im.convert("L").filter(ImageFilter.GaussianBlur(1.2)), dtype=np.float32) / 255.0
        # Собель: разница яркости справа-слева и снизу-сверху = наклон поверхности по x и по y
        gx = np.zeros_like(h); gy = np.zeros_like(h)
        gx[:, 1:-1] = (h[:, 2:] - h[:, :-2]) * 0.5
        gy[1:-1, :] = (h[2:, :] - h[:-2, :]) * 0.5
        nx, ny, nz = -gx * STRENGTH * 8, gy * STRENGTH * 8, np.ones_like(h)   # y вверх — формат OpenGL, как ждёт Godot
        ln = np.sqrt(nx * nx + ny * ny + nz * nz)
        n = np.stack([nx / ln, ny / ln, nz / ln], axis=-1)
        Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(path.replace("_0.png", "_n.png"))
        # AO: где ярко относительно окрестности — 1 (открыто), где темнее окрестности — щель (до 0.45)
        blur = np.asarray(im.convert("L").filter(ImageFilter.GaussianBlur(6)), dtype=np.float32) / 255.0
        ao = np.clip(1.0 - np.maximum(blur - h, 0) * 3.0, 0.45, 1.0)
        Image.fromarray((ao * 255).astype(np.uint8)).save(path.replace("_0.png", "_ao.png"))
        print("ok", path)
