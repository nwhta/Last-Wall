# ИЗМЕНЕНО 30.12.2026 00:50 — НОВЫЙ ФАЙЛ: лёгкие копии моделей для базы (ящик 2400 → 150 треугольников).
# Почему не «просто сжать»: у модели из листа каждый треугольник лежит отдельно (швы текстуры), и упрощатель не может их объединять.
# Как делаем:
#   1) склеиваем точки по месту (про текстуру забываем) и упрощаем форму;
#   2) картинку накладываем заново. Она была наложена ПРОЕКЦИЕЙ с 4 сторон, то есть для каждой стороны
#      UV = A · (x, y, z) + b. Матрицу A и сдвиг b находим по старой модели (метод наименьших квадратов).
# Запуск: python3 tools/lowpoly_models.py
from pathlib import Path
import fast_simplification
import numpy as np
import trimesh

ROOT = Path("assets/models/real")
JOBS = {"rprop_crate_wood": 150, "rprop_crate_metal": 150, "rprop_crate_loot": 160, "rprop_barrel_fuel": 170}


def side(n):
    """Номер стороны, куда смотрит грань: 0/1 — ±X, 2/3 — ±Y, 4/5 — ±Z."""
    ax = np.abs(n).argmax(1)
    return ax * 2 + (n[np.arange(len(n)), ax] < 0)


for name, target in JOBS.items():
    s = trimesh.load(ROOT / f"{name}.glb", process=False)
    m = list(s.geometry.values())[0]
    P, F, UV = m.vertices, m.faces, m.visual.uv
    tri = P[F]
    fn = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    area = np.linalg.norm(fn, axis=1)
    fs = side(fn)
    maps = {}
    for k in range(6):
        sel = np.where((fs == k) & (area > np.median(area) * 0.3))[0]
        if len(sel) < 4:
            continue
        X = np.c_[P[F[sel]].reshape(-1, 3), np.ones(len(sel) * 3)]
        Y = UV[F[sel]].reshape(-1, 2)
        A = np.linalg.lstsq(X, Y, rcond=None)[0]
        for _ in range(4):                       # выбрасываем грани, взявшие картинку с другой стороны, и считаем ещё раз
            err = np.abs(X @ A - Y).max(1)
            good = err <= max(np.quantile(err, 0.8), 1e-4)
            A = np.linalg.lstsq(X[good], Y[good], rcond=None)[0]
        maps[k] = (A, Y.min(0), Y.max(0))
    # щели между досками мешают упрощать: если не вышло, склеиваем точки на всё большем расстоянии и пробуем ещё
    size = np.ptp(P, axis=0).max()
    for step in (1e-4, 0.01, 0.02, 0.035, 0.05, 0.07):
        g = step * size
        _, first, inv = np.unique(np.round(P / g), axis=0, return_index=True, return_inverse=True)
        pts, G = P[first], inv.ravel()[F]
        G = G[(G[:, 0] != G[:, 1]) & (G[:, 1] != G[:, 2]) & (G[:, 0] != G[:, 2])]
        V2, F2 = fast_simplification.simplify(pts.astype(np.float32), G.astype(np.int32), target_count=target, agg=6)
        if len(F2) <= target * 1.4:
            break
    tri2 = V2[F2]
    n2 = np.cross(tri2[:, 1] - tri2[:, 0], tri2[:, 2] - tri2[:, 0])
    ks = side(n2)
    ks = np.array([k if k in maps else (2 if 2 in maps else next(iter(maps))) for k in ks])
    v, uv, nrm = [], [], []
    for t, k, n in zip(tri2, ks, n2 / np.maximum(np.linalg.norm(n2, axis=1, keepdims=True), 1e-9)):
        A, lo, hi = maps[k]
        v.extend(t)
        uv.extend(np.clip(np.c_[t, np.ones(3)] @ A, lo, hi))
        nrm.extend([n] * 3)
    out = trimesh.Trimesh(np.array(v), np.arange(len(v)).reshape(-1, 3), vertex_normals=np.array(nrm), process=False)
    img = m.visual.material.baseColorTexture.convert("RGB")
    img = img.resize((img.width // 4, img.height // 4))      # на базе ящик с ноготь — картинка вчетверо меньше
    mat = trimesh.visual.material.PBRMaterial(baseColorTexture=img, roughnessFactor=0.95, metallicFactor=0.0)
    out.visual = trimesh.visual.TextureVisuals(uv=np.array(uv), material=mat)
    trimesh.Scene(out).export(ROOT / f"{name}_low.glb", include_normals=True)
    print(name, len(F), "→", len(F2), "сторон:", sorted(maps))
