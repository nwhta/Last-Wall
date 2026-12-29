"""geometry.py — ИЗМЕНЕНО 27.12.2026. Объём и сетка: всё считает NumPy целыми массивами, без циклов по кубикам.

ИДЕЯ «скульптора» (visual hull): берём брусок из кубиков-вокселей и оставляем только те, что попадают
в силуэт СПЕРЕДИ, СБОКУ и СВЕРХУ одновременно. В NumPy это одна строка: три маски «И» с broadcasting
(массив формы (x,y,1) & (1,y,z) & (x,1,z) сам растягивается до (x,y,z)).
"""
from __future__ import annotations
from dataclasses import dataclass
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from skimage import measure
import trimesh
from .sheet import Sheet, ALPHA_CUT


@dataclass
class Grid:
    """Сетка вокселей: сколько кубиков по осям и сколько кубиков в метре."""
    nx: int
    ny: int
    nz: int
    vpm: float


def make_grid(sheet: Sheet, voxels_long_side: int = 120) -> Grid:
    """~120 кубиков по самой длинной стороне: мелкий предмет не расплывается, крупный не тормозит."""
    w, h, d = sheet.size_m
    vpm = voxels_long_side / max(w, h, d)
    nx, ny, nz = (max(8, int(round(v * vpm))) for v in (w, h, d))
    return Grid(nx, ny, nz, vpm)


def silhouette(img: Image.Image, cols: int, rows: int) -> np.ndarray:
    """Картинка → маска True/False нужного размера (уменьшаем, потом порог по прозрачности)."""
    a = np.asarray(img.getchannel("A").resize((cols, rows), Image.BILINEAR))
    return a > ALPHA_CUT


def _bottom_align(mask: np.ndarray, ny: int) -> np.ndarray:
    """Маски переда и бока бывают разной высоты — ставим их на общую «землю» (низ)."""
    out = np.zeros((ny, mask.shape[1]), bool)
    out[ny - mask.shape[0]:, :] = mask[-ny:, :]
    return out


def carve(sheet: Sheet, grid: Grid) -> np.ndarray:
    """Объём (nx+2, ny+2, nz+2) из 0/1: 1 — кубик остался. Края пустые, чтобы поверхность замкнулась.

    Оси: i — X (0 = левый край ГЛАЗАМИ спереди = мировой +X), j — Y снизу вверх, k — Z от переда к заду.
    """
    ppm = sheet.px_per_m
    f = _bottom_align(silhouette(sheet.front, grid.nx, int(round(sheet.front.height / ppm * grid.vpm))), grid.ny)
    s = _bottom_align(silhouette(sheet.side, grid.nz, int(round(sheet.side.height / ppm * grid.vpm))), grid.ny)
    t = silhouette(sheet.top, grid.nx, grid.nz)[::-1, :].T          # верх: строки картинки → ось Z, (nx, nz)
    f, s = f[::-1], s[::-1]                                          # строки снизу вверх → индекс j
    # ГЛАВНАЯ СТРОКА: broadcasting трёх масок — (nx,ny,1) & (1,ny,nz) & (nx,1,nz)
    inside = f.T[:, :, None] & s[None, :, :] & t[:, None, :]
    vol = np.zeros((grid.nx + 2, grid.ny + 2, grid.nz + 2), np.float32)
    vol[1:-1, 1:-1, 1:-1] = inside
    return vol


def to_mesh(vol: np.ndarray, sheet: Sheet, grid: Grid, blur: float = 1.0) -> trimesh.Trimesh:
    """Кубики → гладкая сетка в метрах.
    1) размытие Гаусса — края мягче, ступеньки не видны;
    2) marching cubes (scikit-image) — поверхность на уровне 0.5;
    3) индексы вокселей → метры (все вершины одной формулой NumPy)."""
    w, h, d = sheet.size_m
    verts, faces, _, _ = measure.marching_cubes(gaussian_filter(vol, blur), 0.5)
    verts = verts - 1.0
    pos = np.column_stack([w / 2 - verts[:, 0] * (w / grid.nx),
                           verts[:, 1] * (h / grid.ny),
                           -d / 2 + verts[:, 2] * (d / grid.nz)])
    return trimesh.Trimesh(pos, faces[:, ::-1], process=True)       # [::-1] — грани смотрят наружу


def smooth_and_simplify(mesh: trimesh.Trimesh, tris: int, iterations: int = 8) -> trimesh.Trimesh:
    """Сглаживание Таубина (не «усыхает», в отличие от простого) и упрощение до tris треугольников."""
    trimesh.smoothing.filter_taubin(mesh, iterations=iterations)
    if len(mesh.faces) > tris:
        import fast_simplification
        v, f = fast_simplification.simplify(mesh.vertices, mesh.faces, target_reduction=1.0 - tris / len(mesh.faces))
        mesh = trimesh.Trimesh(v, f, process=True)
    # ИЗМЕНЕНО 27.12.2026, 00:10: грани должны смотреть НАРУЖУ. fix_normals() у не совсем замкнутой сетки (после
    #   рельефа бывают крошечные дырочки) иногда выворачивал модель наизнанку — видна «пустая коробка».
    #   Проверяем сами: объём со знаком < 0 — значит вывернута → разворачиваем все грани.
    probe = trimesh.Trimesh(mesh.vertices, mesh.faces, process=True)
    if probe.volume < 0:
        mesh.invert()
    return mesh


# ======================================================================================================
# ИЗМЕНЕНО 27.12.2026, 23:58 (Никита: «не должны быть коробками — разберись, где углубление»): РЕЛЬЕФ ПО КАРТИНКЕ.
# Силуэты дают только внешний контур: окно, дверь, щель между панелями — плоские. Но на картинке ChatGPT
# глубина «нарисована» светом: стекло окна, проём двери, ниша, щель, толстый контур панели — ТЁМНЫЕ;
# выступы и освещённые поверхности — СВЕТЛЫЕ. Поэтому:
#   1) из каждого вида делаем «карту темноты» 0…1 (яркость пикселя → насколько вдавить);
#   2) с каждой стороны (перед, зад, оба бока, верх) находим первую поверхность каждой линии вокселей
#      и выгрызаем внутрь на глубину = темнота × max_depth;
#   3) не глубже 25 % толщины в этом месте — тонкие столбы, ветки и стволы не прогрызаем насквозь.
# Всё — массивами NumPy за раз (argmax ищет первую поверхность сразу для всех линий).
# ======================================================================================================
def darkness(img: Image.Image, cols: int, rows: int) -> np.ndarray:
    """Карта «насколько вдавить» 0…1 размером (rows, cols): тёмные пиксели → 1, светлые → 0."""
    rgb = np.asarray(img.convert("RGB").resize((cols, rows), Image.BOX), np.float32) / 255.0
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)          # яркость, как её видит глаз
    # Не «тёмный вообще», а ТЕМНЕЕ СОСЕДЕЙ: синяя крыша или тёмный металл целиком — это цвет, а не яма.
    #   Окно, проём, щель, ниша темнее того, что вокруг → вычитаем из размытой яркости (фильтр «высоких частот»).
    around = gaussian_filter(lum, max(cols, rows) / 40.0)
    d = np.clip((around - lum) / 0.25, 0.0, 1.0)
    return gaussian_filter(d, 0.6)                                    # чуть мягче: края ниш не «пилой»


def _carve_axis(occ: np.ndarray, depth_vox: np.ndarray, axis: int, from_end: bool) -> None:
    """Выгрызть внутрь от первой поверхности вдоль оси axis (с начала или с конца). occ меняется на месте."""
    a = np.moveaxis(occ, axis, -1)
    if from_end:
        a = a[..., ::-1]
    has = a.any(axis=-1)
    first = a.argmax(axis=-1)                                         # индекс первой занятой ячейки линии
    thick = a.sum(axis=-1)
    r = np.minimum(np.rint(depth_vox), np.floor(thick * 0.25)).astype(int)
    k = np.arange(a.shape[-1])
    cut = has[..., None] & (k >= first[..., None]) & (k < (first + r)[..., None])
    a[cut] = False


def relief(vol: np.ndarray, sheet: Sheet, grid: Grid, max_depth_m: float) -> np.ndarray:
    """Вдавить детали по картинкам всех 4 видов. max_depth_m — самая глубокая ниша, м."""
    occ = vol[1:-1, 1:-1, 1:-1] > 0.5                                 # (nx, ny, nz)
    dv = max_depth_m * grid.vpm                                       # метры → кубики
    ny = grid.ny
    def dmap(img, cols):                                              # карта темноты, низ по земле, строки снизу вверх
        rows = int(round(img.height / sheet.px_per_m * grid.vpm))
        d = np.zeros((ny, cols), np.float32)
        m = darkness(img, cols, rows)
        d[ny - m.shape[0]:, :] = m[-ny:, :]
        return d[::-1]                                                # (ny, cols), строка j = высота
    f = dmap(sheet.front, grid.nx)                                    # перед (из −Z): столбец = i
    b = dmap(sheet.back, grid.nx)[:, ::-1]                            # зад (из +Z): слева на картинке −X → разворот
    sd = dmap(sheet.side, grid.nz)                                    # бок нарисован с −X: столбец = k
    _carve_axis(occ, (f.T * dv), axis=2, from_end=False)              # линии вдоль Z, начиная с переда
    _carve_axis(occ, (b.T * dv), axis=2, from_end=True)
    _carve_axis(occ, (sd * dv), axis=0, from_end=True)                # −X сторона (i растёт к −X → с конца)
    _carve_axis(occ, (sd * dv), axis=0, from_end=False)               # +X — тот же рисунок (зеркально)
    t = darkness(sheet.top, grid.nx, grid.nz)[::-1, :].T              # верх (nx, nz)
    _carve_axis(occ, (t * dv * 0.5), axis=1, from_end=True)           # сверху вниз — вполсилы (крыши не проедаем)
    out = np.zeros_like(vol)
    out[1:-1, 1:-1, 1:-1] = occ
    return out
