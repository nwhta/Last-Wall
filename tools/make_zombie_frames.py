# ИЗМЕНЕНО 27.12.2026 (ЗАДАНИЕ 13 ChatGPT): кадры шага игрушечных зомби с ранами.
# Полоса шагов 2048×512 = 4 кадра по 512. Уменьшаем до 4 × 256 (зомби на экране ~60–120 px — больше не нужно)
# и делаем 3 варианта: v0 — как нарисовано, v1 — дыра в животе / ожог, v2 — укус + бинт / швы.
# Раны (wound_*.png, ЗАДАНИЕ 11) кладём на одно и то же место тела во всех 4 кадрах: середина фигуры по ширине,
# живот — на 55 % высоты фигуры сверху, плечо — на 33 %. Так рана «едет» вместе с телом при шаге.
import sys, os, json
from PIL import Image
SRC, WOUNDS, DST = sys.argv[1], sys.argv[2], sys.argv[3]
KINDS = ["infected", "runner", "brute", "armored", "spitter", "flyer"]
VARIANTS = {1: [("belly", 0.58, 0.25), ("burn", 0.72, 0.13)], 2: [("bite", 0.36, 0.15), ("bandage", 0.64, 0.15), ("stitches", 0.5, 0.12)]}
info = {}
for k in KINDS:
    strip = Image.open(os.path.join(SRC, "walk_zombie_%s.png" % k)).convert("RGBA")
    frames = [strip.crop((i * 512, 0, i * 512 + 512, 512)) for i in range(4)]
    bb = frames[0].getbbox()
    top, bottom = bb[1], bb[3]
    for v in [0, 1, 2]:
        out = Image.new("RGBA", (1024, 256), (0, 0, 0, 0))
        for i, fr in enumerate(frames):
            fr = fr.copy()
            if v > 0 and k != "flyer":            # летуну раны не рисуем — он маленький и машет крыльями
                fb = fr.getbbox()
                cx = (fb[0] + fb[2]) // 2
                fig_h = bottom - top
                for name, y_share, size_share in VARIANTS[v]:
                    w = Image.open(os.path.join(WOUNDS, "wound_%s.png" % name)).convert("RGBA")
                    s = int(fig_h * size_share)
                    w = w.resize((s, s), Image.LANCZOS)
                    # смещение по X, чтобы раны не лежали друг на друге
                    dx = {"belly": 0, "burn": int(s * 0.6), "bite": -int(s * 0.5), "bandage": int(s * 0.5), "stitches": 0}[name]
                    x = cx - s // 2 + dx
                    y = top + int(fig_h * y_share) - s // 2
                    # рана только поверх тела: умножаем её прозрачность на прозрачность фигуры в этом месте
                    body_a = fr.crop((x, y, x + s, y + s)).getchannel("A")
                    wa = w.getchannel("A")
                    from PIL import ImageChops
                    w.putalpha(ImageChops.multiply(wa, body_a))
                    fr.alpha_composite(w, (x, y))
            out.paste(fr.resize((256, 256), Image.LANCZOS), (i * 256, 0))
        out.save(os.path.join(DST, "zt_%s_%d.png" % (k, v)))
    info[k] = {"fig_top": top / 512.0, "fig_bottom": bottom / 512.0}
    print(k, info[k])
json.dump(info, open(os.path.join(DST, "frames.json"), "w"), indent=1)
