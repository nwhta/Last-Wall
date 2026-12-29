# ИЗМЕНЕНО 27.12.2026 (ЗАДАНИЕ 11 ChatGPT): упаковщик листов зданий.
# Лист 2048×1024 = 4 клетки по 512: ПЕРЕД, БОК, ЗАД, ВЕРХ. Масштаб 1 м = 40 px, земля на y = 850.
# Вырезаем из каждой клетки только нарисованное (по прозрачности) и кладём 4 куска в один маленький атлас.
# Зачем: лист 2048×1024 почти пустой — в памяти телефона он занимал бы ~2 МБ, атлас — в 6–10 раз меньше.
# Рядом пишем sheets.json: где в атласе каждый кусок, ширина/глубина/высота в метрах и высота «крыши» (body).
import json, sys, glob, os
from PIL import Image
SRC, DST = sys.argv[1], sys.argv[2]
PX, GROUND, PAD = 40.0, 850, 6
out = {}
old = json.load(open(os.path.join(DST, 'sheets.json'))) if os.path.exists(os.path.join(DST, 'sheets.json')) else {}
for f in sorted(glob.glob(os.path.join(SRC, 'bld_*.png')) + glob.glob(os.path.join(SRC, 'sheet_*.png'))):   # ИЗМЕНЕНО 27.12.2026: + листы предметов карт (ЗАДАНИЕ 10)
    name = os.path.basename(f)[:-4]
    im = Image.open(f).convert('RGBA')
    parts = []
    for k in range(4):
        cell = im.crop((k * 512, 0, k * 512 + 512, 1024))
        bb = cell.getchannel('A').getbbox()
        parts.append((cell.crop(bb), bb))
    # «КРЫША» (body): идём от земли вверх по ПЕРЕДНЕЙ клетке, пока строка закрашена ≥ 80 % ширины.
    #   Выше — уже трубы, антенны, флаги. Верхнюю картинку кладём на эту высоту, а торчащее остаётся силуэтом стен.
    front, fbb = parts[0]
    a = front.getchannel('A').load()
    w, h = front.size
    body = 0
    for row in range(h - 5, -1, -1):           # 4 нижние строки пропускаем: там скруглённое основание
        filled = sum(1 for x in range(w) if a[x, row] > 128)
        if filled < 0.7 * w:
            break
        body = h - row
    W = sum(p[0].width for p in parts) + PAD * 5
    H = max(p[0].height for p in parts) + PAD * 2
    atlas = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    x = PAD
    rects = []
    for img, bb in parts:
        # край куска дублируем на PAD пикселей наружу — без этого на дальних уровнях мип-карт по краю видна тёмная кайма
        big = img.resize((img.width + 2, img.height + 2))
        atlas.paste(big, (x - 1, PAD - 1))
        atlas.paste(img, (x, PAD))
        rects.append([x / W, PAD / H, img.width / W, img.height / H])
        x += img.width + PAD
    atlas.save(os.path.join(DST, name + '.png'))
    out[name] = {
        "w": parts[0][0].width / PX, "d": parts[1][0].width / PX,
        "h": [(parts[k][1][3] - parts[k][1][1]) / PX for k in range(3)],   # высота переда, бока, зада (по самой картинке: у предметов земля не всегда на y = 850)
        "body": (body if body >= 40 else 0.65 * h) / PX,   # не нашлось (основание уже 70 %) — берём 65 % высоты
        "rects": rects,                                            # перед, бок, зад, верх — доли атласа (x, y, ш, в)
    }
    print(name, W, H, round(out[name]["w"], 2), round(out[name]["d"], 2), [round(v, 2) for v in out[name]["h"]], round(out[name]["body"], 2))
out.update({k: v for k, v in old.items() if k not in out})
json.dump(out, open(os.path.join(DST, 'sheets.json'), 'w'), indent=1)
