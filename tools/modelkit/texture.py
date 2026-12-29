"""texture.py — ИЗМЕНЕНО 27.12.2026. Раскраска модели теми же 4 видами листа.

1) Атлас: 4 вида рядом в одной текстуре; прозрачные места заливаем ближайшим цветом (SciPy).
2) UV: каждая грань берёт цвет с того вида, куда смотрит её нормаль (вверх → верх, вперёд → перед…).
   Всё через маски NumPy сразу для всех граней — раньше был цикл Python по каждой грани (в ~30 раз медленнее).
"""
from __future__ import annotations
from dataclasses import dataclass
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt
import trimesh
from .sheet import Sheet

PAD = 4
FRONT, SIDE, BACK, TOP = range(4)


@dataclass
class Atlas:
    image: Image.Image
    rects: list          # [(x, y, w, h)] каждого вида в атласе, px

    @property
    def size(self): return self.image.size


def build_atlas(sheet: Sheet) -> Atlas:
    views = sheet.views
    aw = sum(v.width for v in views) + PAD * 5
    ah = max(v.height for v in views) + PAD * 2
    canvas = Image.new("RGBA", (aw, ah), (0, 0, 0, 0))
    rects, x = [], PAD
    for v in views:
        canvas.paste(v.resize((v.width + 2, v.height + 2)), (x - 1, PAD - 1))   # кайма на 1 px — без швов
        canvas.paste(v, (x, PAD))
        rects.append((x, PAD, v.width, v.height))
        x += v.width + PAD
    arr = np.asarray(canvas).copy()
    empty = arr[:, :, 3] == 0
    iy, ix = distance_transform_edt(empty, return_distances=False, return_indices=True)
    arr[:, :, :3] = arr[iy, ix, :3]                                   # каждому пустому — цвет ближайшего
    arr[:, :, 3] = 255
    return Atlas(Image.fromarray(arr, "RGBA").convert("RGB"), rects)


def face_views(normals: np.ndarray) -> np.ndarray:
    """Номер вида для каждой грани по её нормали (массив формы (n,))."""
    a = np.abs(normals)
    view = np.full(len(normals), SIDE)                                # по умолчанию — бок
    zdom = a[:, 2] >= a[:, 0]
    view = np.where(zdom & (normals[:, 2] < 0), FRONT, view)
    view = np.where(zdom & (normals[:, 2] >= 0), BACK, view)
    up = (a[:, 1] >= a[:, 0]) & (a[:, 1] >= a[:, 2]) & (normals[:, 1] > 0)
    return np.where(up, TOP, view)


def project_uv(mesh: trimesh.Trimesh, sheet: Sheet, atlas: Atlas) -> trimesh.Trimesh:
    """Новая сетка, где у каждой грани свои 3 вершины (чтобы у соседних граней могли быть разные виды)
    и UV в атласе. Возвращает trimesh с текстурой (PBR-материал glTF)."""
    w, h, d = sheet.size_m
    ppm = sheet.px_per_m
    view = np.repeat(face_views(mesh.face_normals), 3)               # вид для каждой из 3 вершин грани
    p = mesh.vertices[mesh.faces.reshape(-1)]                         # (3n, 3) — вершины граней подряд
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    hv = np.array([v.height / ppm for v in sheet.views])[view]        # высота нарисованного вида, м
    u = np.select([view == FRONT, view == BACK, view == SIDE], [(w / 2 - x) / w, (x + w / 2) / w, (z + d / 2) / d],
                  (w / 2 - x) / w)
    v = np.where(view == TOP, (d / 2 - z) / d, 1 - y / hv)
    u, v = np.clip(u, 0, 1), np.clip(v, 0, 1)
    r = np.array(atlas.rects, float)[view]                            # (3n, 4): x0, y0, w, h
    aw, ah = atlas.size
    uv = np.column_stack([(r[:, 0] + u * r[:, 2]) / aw, 1.0 - (r[:, 1] + v * r[:, 3]) / ah])   # glTF: v снизу вверх
    out = trimesh.Trimesh(p, np.arange(len(p)).reshape(-1, 3), process=False)
    mat = trimesh.visual.material.PBRMaterial(baseColorTexture=atlas.image, metallicFactor=0.0, roughnessFactor=1.0)
    out.visual = trimesh.visual.TextureVisuals(uv=uv, material=mat)
    return out
