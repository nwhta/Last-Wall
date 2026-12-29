# ИЗМЕНЕНО 29.12.2026 21:15 — НОВЫЙ ФАЙЛ: чистка модели штаба от ChatGPT перед вставкой в игру.
# Что делает: убирает мешки с песком (Никита: «мешки с песком можешь убрать»).
# Как находит мешки: модель — одна сетка, но каждая деталь в ней — отдельный «остров» треугольников.
#   Склеиваем вершины с одинаковыми координатами и собираем острова (union-find). Мешок — остров на земле,
#   ниже 0.9 м и песочного цвета (средний цвет его текстуры ≈ 152,135,111).
import sys
import numpy as np
import trimesh

src, dst = sys.argv[1], sys.argv[2]
s = trimesh.load(src, process=False)
# ИЗМЕНЕНО 22:30: в детальной версии сеток несколько (здание, оборудование, прожектор) — чистим КАЖДУЮ.
total = 0
for gname in list(s.geometry):
    m = s.geometry[gname]
    if not hasattr(m.visual, "uv") or m.visual.uv is None:
        continue
    if getattr(m.visual.material, "baseColorTexture", None) is None:
        continue
    img = np.array(m.visual.material.baseColorTexture.convert("RGB"))
    H, W = img.shape[:2]
    _, vid = np.unique(np.round(m.vertices, 3), axis=0, return_inverse=True)
    vid = vid.ravel()
    par = list(range(vid.max() + 1))
    
    
    def root(a):                      # найти «главного» острова (со сжатием пути — чтобы было быстро)
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a
    
    
    for t in m.faces:                 # вершины одного треугольника — один остров
        r = root(vid[t[0]])
        for x in vid[t[1:]]:
            rx = root(x)
            if rx != r:
                par[rx] = r
    lab = np.array([root(vid[t[0]]) for t in m.faces])
    keep = np.ones(len(m.faces), bool)
    uv = m.visual.uv
    removed = 0
    for c in np.unique(lab):
        fi = np.where(lab == c)[0]
        v = np.unique(m.faces[fi])
        p = m.vertices[v]
        t = uv[v]
        col = img[((1 - np.clip(t[:, 1] % 1, 0, 1)) * (H - 1)).astype(int), (np.clip(t[:, 0] % 1, 0, 1) * (W - 1)).astype(int)].mean(0)
        sandy = abs(col[0] - 152) < 20 and abs(col[1] - 135) < 20 and abs(col[2] - 111) < 20
        if p[:, 1].min() < 0.05 and p[:, 1].max() < 0.95 and sandy:
            keep[fi] = False
            removed += 1
    out = m.submesh([np.where(keep)[0]], append=True)
    out.visual.material = m.visual.material
    # нормали берём у исходной сетки (submesh их пересчитал бы): ближайшая вершина с тем же местом и той же UV
    used = np.unique(m.faces[keep])
    if len(used) == len(out.vertices):
        out.vertex_normals = m.vertex_normals[used]
    s.geometry[gname] = out
    total += removed
    print(gname, "мешков убрано:", removed, "треугольников осталось:", int(keep.sum()), "размер:", out.extents.round(2))
s.export(dst, include_normals=True)   # ИЗМЕНЕНО 23:20: без этого нормали терялись — штаб освещался плоско
print('итого мешков убрано:', total)
