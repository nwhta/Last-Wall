#!/usr/bin/env python3
# ИЗМЕНЕНО 27.12.2026 (Никита: «реалистичные наработки сложить отдельно и не включать в APK»).
# Ищет файлы в assets/, которые игра НЕ использует.
#   Файл считается используемым, если:
#     1) его имя без расширения встречается в тексте скриптов/сцен/ресурсов/переводов (load("…/tex_concrete.png"), "tex_concrete");
#     2) или он подходит под «шаблон» пути из кода с %s/%d (например "bld2_%s_%d" → bld2_<что угодно>_<число>);
#     3) или от него зависит другой используемый ресурс (зависимости из .import: модели .glb тянут свои картинки).
#   Печатает список и размер. С ключом --move переносит неиспользуемое (вместе с .import) в _realistic/ с той же структурой папок.
import os, re, sys, shutil

ROOT = sys.argv[1]
MOVE = "--move" in sys.argv
TEXT_EXT = (".gd", ".tscn", ".tres", ".godot", ".cfg", ".csv", ".gdshader", ".json")
ASSET_EXT = (".png", ".jpg", ".webp", ".glb", ".gltf", ".wav", ".ogg", ".mp3", ".ttf", ".otf", ".res", ".obj")

texts = []
for d, _, fs in os.walk(ROOT):
    if "/_realistic" in d or "/.godot" in d or "/tools" in d:
        continue
    for f in fs:
        if f.endswith(TEXT_EXT):
            texts.append(open(os.path.join(d, f), encoding="utf-8", errors="ignore").read())
blob = "\n".join(texts)

# шаблоны путей с %s / %d → регулярные выражения
patterns = []
generic_dirs = set()
for m in re.finditer(r'"([^"\n]*%[sd][^"\n]*)"', blob):
    p = m.group(1)
    if "/" not in p and "_" not in p:
        continue
    stem = os.path.basename(p)
    stem = re.sub(r"\.(png|glb|wav|ogg|jpg)$", "", stem)
    rx = re.escape(stem).replace("%s", "[A-Za-z0-9_]+").replace("%d", "[0-9]+").replace(r"\%s", "[A-Za-z0-9_]+").replace(r"\%d", "[0-9]+")
    if "/" in p and p.startswith("res://"):
        generic_dirs.add(os.path.dirname(p.replace("res://", "")))   # папка, из которой грузят «по шаблону»
    if rx.strip("\\[A-Za-z0-9_]+") == "":
        continue                                   # шаблон из одного «%s» подходит ко всему — его пропускаем
    try:
        patterns.append(re.compile("^" + rx + "$"))
    except re.error:
        pass

# ПРИСТАВКИ из склейки строк: "part_" + id, "token_" + герой, "arc_gem_" + редкость …
#   Любой файл, чьё имя начинается с такой приставки, считаем используемым (лучше оставить лишнее, чем сломать игру).
prefixes = set()
for m in re.finditer(r'"([A-Za-z0-9_./]{2,}_)"', blob):
    prefixes.add(os.path.basename(m.group(1)))
for m in re.finditer(r'"([A-Za-z0-9_/]+/)"\s*\+', blob):        # "icons/" + имя — папка целиком
    prefixes.add("DIR:" + m.group(1))

assets = []
for d, _, fs in os.walk(os.path.join(ROOT, "assets")):
    for f in fs:
        if f.endswith(ASSET_EXT):
            assets.append(os.path.join(d, f))

def used(path):
    stem = os.path.splitext(os.path.basename(path))[0]
    if re.search(r"(?<![A-Za-z0-9_])" + re.escape(stem) + r"(?![A-Za-z0-9])", blob):
        return True
    rel = os.path.relpath(path, ROOT)
    if rel in blob:
        return True
    if any(stem.startswith(px) for px in prefixes if not px.startswith("DIR:")):
        return True
    return any(p.match(stem) for p in patterns)

used_set = {a for a in assets if used(a)}
# папки, откуда код грузит файлы «по шаблону» с нашим именем внутри (zombie_skins/%s_%d.png): держим всё содержимое,
#   кроме папок верхнего уровня (assets/textures, assets/ui/icons) — там шаблон слишком общий, хватает проверки имён
for a in assets:
    rel_dir = os.path.dirname(os.path.relpath(a, ROOT))
    if rel_dir in generic_dirs and rel_dir.count("/") >= 2 and rel_dir not in ("assets/ui/icons", "assets/models/sheets"):
        used_set.add(a)
# карта нормалей (look.gd): к любой используемой картинке x.png игра сама ищет x_n.png
for a in assets:
    if a.endswith("_n.png") and (a[:-6] + ".png") in used_set:
        used_set.add(a)
# зависимости: .import используемого ресурса может ссылаться на другие файлы (картинки моделей)
changed = True
while changed:
    changed = False
    for a in list(used_set):
        imp = a + ".import"
        if os.path.exists(imp):
            txt = open(imp, encoding="utf-8", errors="ignore").read()
            for b in assets:
                if b not in used_set and os.path.basename(b) in txt:
                    used_set.add(b); changed = True
# картинки рядом с используемой моделью .glb (внешние текстуры модели)
for a in list(used_set):
    if a.endswith(".glb"):
        stem = os.path.splitext(os.path.basename(a))[0]
        for b in assets:
            if os.path.dirname(b) == os.path.dirname(a) and os.path.basename(b).startswith(stem + "_"):
                used_set.add(b)

unused = sorted(set(assets) - used_set)
total = sum(os.path.getsize(u) for u in unused)
for u in unused:
    print("%8.1f KB  %s" % (os.path.getsize(u) / 1024, os.path.relpath(u, ROOT)))
print("UNUSED: %d files, %.1f MB (of %d assets)" % (len(unused), total / 1e6, len(assets)))
if MOVE:
    for u in unused:
        rel = os.path.relpath(u, ROOT)
        dst = os.path.join(ROOT, "_realistic", rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.move(u, dst)
        if os.path.exists(u + ".import"):
            shutil.move(u + ".import", dst + ".import")
    print("moved to _realistic/")
