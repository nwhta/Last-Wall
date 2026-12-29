"""kitbash.py — ИЗМЕНЕНО 29.12.2026, 19:30 (новый файл; Никита: «цистерны должны быть объёмными, а не картинкой;
здание — это само здание + цистерны + инфраструктура, каждая часть — своя модель»).

ЗДАНИЕ ИЗ ДЕТАЛЕЙ. Раньше вся развёртка «вырезалась» одним куском (visual hull): цистерна, стоящая перед стеной,
сливалась со стеной в один бугор, а круглое становилось угловатым. Теперь здание собирается из ПРИМИТИВОВ,
и у каждого — своя картинка, вырезанная из того же листа ChatGPT:
    box    — коробка (корпус цеха, крыло, плита фундамента): 5 граней, каждая со своего вида
             (перед — с вида ПЕРЕД, бока — с вида БОК, зад — с вида ЗАД, крыша — с вида ВЕРХ);
    cyl    — цилиндр по оси x / y / z (цистерна, труба, бак, изолятор): НАСТОЯЩИЙ круглый, 24 грани;
    sphere — шар (медный шар катушки, купол).
Движущаяся часть (верхняя строка листа) по-прежнему вырезается из своих видов — у неё одна деталь.

КООРДИНАТЫ задаются в ПИКСЕЛЯХ ЛИСТА — так их удобно снимать прямо с картинки:
    x, y — по виду ПЕРЕД (слева на картинке — это +X здания, y растёт вниз);
    z    — по виду БОК (слева на картинке — перед здания, то есть −Z).
Масштаб: ширина здания на виде ПЕРЕД (px) = width_m метров.
Описания зданий — в tools/modelkit/kitbash_specs.py.

Запуск:  python3 tools/kitbash.py power         (или all)
"""
from __future__ import annotations
import math, sys
from pathlib import Path
import numpy as np
import trimesh
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from modelkit.kitbash_specs import SPECS          # noqa: E402
from modelkit.sheet import Sheet                  # noqa: E402
from modelkit.builders import TwoPartBuilder, Job  # noqa: E402

CELL = 512
ROW = 512            # нижняя строка листа — здание; верхняя — движущаяся часть


class Kit:
    """Собирает одну модель: копит вершины, треугольники и UV, картинки деталей складывает в общий атлас."""

    def __init__(self, spec: dict, sheet_path: Path):
        self.inbox = sheet_path.parent
        self.other = {}
        full = Image.open(sheet_path).convert("RGBA")
        self.full = full
        self.cells = {name: full.crop((i * CELL, ROW, (i + 1) * CELL, ROW + CELL))
                      for i, name in enumerate(["front", "side", "back", "top"])}
        x0, x1 = spec["cell"]
        self.cx = (x0 + x1) / 2.0                       # середина здания на виде ПЕРЕД (px)
        self.cz = spec.get("cz", self.cx)               # середина на виде БОК (если бок нарисован со сдвигом)
        self.base = spec.get("base_y", 503)             # линия земли (px)
        self.ppm = (x1 - x0) / spec["width_m"]          # пикселей в метре
        self.top_cy = spec.get("top_center", 291)       # середина вида ВЕРХ по вертикали
        self.v, self.f, self.uv = [], [], []
        self.crops = []                                 # [картинка, список индексов uv, которые к ней относятся]

    # --- пиксели листа → метры модели ---
    def X(self, px): return (self.cx - px) / self.ppm
    def Y(self, py): return (self.base - py) / self.ppm
    def Z(self, pz): return (pz - self.cz) / self.ppm

    def crop(self, view: str, box, mirror=False) -> int:
        """Кусок вида → в атлас. Возвращает номер куска; UV деталей пока в долях куска (0..1)."""
        if view.startswith("@"):                        # готовая текстура детали (tools/tex/<имя>.png) — целиком
            img = Image.open(Path(__file__).parent / "tex" / (view[1:] + ".png")).convert("RGBA")
            self.crops.append([img, []])
            return len(self.crops) - 1
        if ":" in view:                                 # кусок ДРУГОГО листа: "t26_ammo.png:front"
            sheet_name, v = view.split(":")
            if sheet_name not in self.other:
                full = Image.open(self.inbox / sheet_name).convert("RGBA")
                self.other[sheet_name] = {n: full.crop((i * CELL, ROW, (i + 1) * CELL, ROW + CELL))
                                          for i, n in enumerate(["front", "side", "back", "top"])}
            src = self.other[sheet_name][v]
        else:
            src = self.cells[view]
        x0, y0, x1, y1 = [int(round(v)) for v in box]
        # RGBA: прозрачные места листа остаются прозрачными — мачты, перила, антенны вырезаются по контуру (alpha scissor в шейдере)
        img = src.crop((min(x0, x1), min(y0, y1), max(x0, x1) + 1, max(y0, y1) + 1)).convert("RGBA")
        if mirror:
            img = img.transpose(Image.FLIP_LEFT_RIGHT)
        self.crops.append([img, []])
        return len(self.crops) - 1

    def quad(self, pts, uvs, ci, out=None):
        """Четырёхугольник (2 треугольника) со своими вершинами — так грани остаются плоскими (резкие рёбра).
        out — куда грань должна смотреть наружу: если порядок вершин даёт нормаль внутрь, переворачиваем
        (иначе свет считался бы с обратной стороны и грань была бы тёмной)."""
        pts = [np.asarray(q, dtype=float) for q in pts]
        uvs = list(uvs)
        if out is not None:
            n = np.cross(pts[1] - pts[0], pts[2] - pts[0])
            if np.dot(n, out) < 0:
                pts = pts[::-1]
                uvs = uvs[::-1]
        base = len(self.v)
        self.v.extend(pts)
        for u in uvs:
            self.crops[ci][1].append(len(self.uv))
            self.uv.append(list(u))
        self.f.extend([[base, base + 1, base + 2], [base, base + 2, base + 3]])

    # ---------- ГРАНЬ С ОКНАМИ ----------
    def face(self, view, box, O, U, V, out, holes=(), depth=0.0):
        """Грань = кусок вида box (x0, y0, x1, y1) натянут на прямоугольник O + U·s + V·t (s, t от 0 до 1).
        holes — окна (прямоугольники в пикселях того же вида): в грани на их месте дыра, а само окно
        стоит ВГЛУБИ на depth метров, по краям — откосы. Так окна «вдавлены», видна выемка.
        Как режем грань с дырами: берём все x- и y-границы окон, получаем сетку; клетки внутри окон пропускаем."""
        x0, y0, x1, y1 = box
        ci = self.crop(view, box)
        O, U, V, out = (np.asarray(a, dtype=float) for a in (O, U, V, out))
        w, h = float(x1 - x0), float(y1 - y0)
        P = lambda px, py, d=0.0: O + U * ((px - x0) / w) + V * ((py - y0) / h) - out * d
        T = lambda px, py: ((px - x0) / w, (py - y0) / h)
        hs = [hb for hb in holes if hb[0] >= x0 and hb[2] <= x1 and hb[1] >= y0 and hb[3] <= y1]
        xs = sorted({x0, x1, *[c for hb in hs for c in (hb[0], hb[2])]})
        ys = sorted({y0, y1, *[c for hb in hs for c in (hb[1], hb[3])]})
        for a, b in zip(xs, xs[1:]):
            for c, d in zip(ys, ys[1:]):
                mx, my = (a + b) / 2, (c + d) / 2
                if any(hb[0] < mx < hb[2] and hb[1] < my < hb[3] for hb in hs):
                    continue
                self.quad([P(a, c), P(b, c), P(b, d), P(a, d)], [T(a, c), T(b, c), T(b, d), T(a, d)], ci, out)
        for (a, c, b, d) in hs:
            # само окно — вглубине
            self.quad([P(a, c, depth), P(b, c, depth), P(b, d, depth), P(a, d, depth)],
                      [T(a, c), T(b, c), T(b, d), T(a, d)], ci, out)
            # 4 откоса: полоска рамки окна, «загнутая» внутрь
            e = 3.0                                    # ширина полоски картинки для откоса, px
            sides = [((a, c), (b, c), (a, c - 0), (b, c + e), V), ((a, d), (b, d), (a, d - e), (b, d), -V),
                     ((a, c), (a, d), (a, c), (a + e, d), U), ((b, c), (b, d), (b - e, c), (b, d), -U)]
            for (pa, pb, ta, tb, inward) in sides:
                q = [P(*pa), P(*pb), P(*pb, depth), P(*pa, depth)]
                uv = [T(ta[0], ta[1]), T(tb[0], ta[1]), T(tb[0], tb[1]), T(ta[0], tb[1])]
                self.quad(q, uv, ci, inward / (np.linalg.norm(inward) + 1e-9))

    # ---------- КОРОБКА ----------
    def box(self, p: dict):
        (fx0, fx1), (fy0, fy1), (sz0, sz1) = p["x"], p["y"], p["z"]
        X0, X1 = self.X(fx1), self.X(fx0)               # X0 < X1 (левый пиксель — это +X)
        Y0, Y1 = self.Y(fy1), self.Y(fy0)
        Z0, Z1 = self.Z(sz0), self.Z(sz1)
        win = p.get("win", {})
        d = p.get("win_d", 10) / self.ppm               # глубина окон, по умолчанию 10 px ≈ 12 см
        back_x = lambda x: CELL - 2 - x                 # вид ЗАД зеркальный
        faces = p.get("faces", "fbsSt")                  # какие грани нужны: f перед, b зад, s/S бока, t крыша
        src = p.get("src", {})                          # картинка грани из другого места: {"f": (вид, (x0,y0,x1,y1)), …}
        if src:
            return self._box_src(p, X0, X1, Y0, Y1, Z0, Z1, faces, src, win, d)
        if "f" in faces:   # перед (−Z): слева на картинке +X
            self.face("front", (fx0, fy0, fx1, fy1), [X1, Y1, Z0], [X0 - X1, 0, 0], [0, Y0 - Y1, 0], [0, 0, -1],
                      win.get("front", ()), d)
        if "b" in faces:   # зад (+Z)
            bh = [(back_x(h[2]), h[1], back_x(h[0]), h[3]) for h in win.get("back", ())]
            self.face("back", (back_x(fx1), fy0, back_x(fx0), fy1), [X0, Y1, Z1], [X1 - X0, 0, 0], [0, Y0 - Y1, 0],
                      [0, 0, 1], bh, d)
        if "s" in faces:   # бок −X: вид БОК (перед здания слева)
            self.face("side", (sz0, fy0, sz1, fy1), [X0, Y1, Z0], [0, 0, Z1 - Z0], [0, Y0 - Y1, 0], [-1, 0, 0],
                      win.get("side", ()), d)
        if "S" in faces:   # бок +X: тот же вид (второй бок на листе не нарисован)
            self.face("side", (sz0, fy0, sz1, fy1), [X1, Y1, Z0], [0, 0, Z1 - Z0], [0, Y0 - Y1, 0], [1, 0, 0],
                      win.get("side", ()), d)
        if "t" in faces:   # крыша: вид ВЕРХ (перед — внизу картинки, слева +X)
            ty0, ty1 = self.top_cy - (sz1 - self.cz), self.top_cy - (sz0 - self.cz)
            self.face("top", (fx0, ty0, fx1, ty1), [X1, Y1, Z1], [X0 - X1, 0, 0], [0, 0, Z0 - Z1], [0, 1, 0])

    def _box_src(self, p, X0, X1, Y0, Y1, Z0, Z1, faces, src, win, d):
        """Коробка, у которой картинки граней взяты не «со своего места» листа, а откуда указано
        (из другого вида, другого листа или готовой текстуры). Окна win — в пикселях этой картинки."""
        default = src.get("*")
        geo = {"f": ([X1, Y1, Z0], [X0 - X1, 0, 0], [0, Y0 - Y1, 0], [0, 0, -1]),
               "b": ([X0, Y1, Z1], [X1 - X0, 0, 0], [0, Y0 - Y1, 0], [0, 0, 1]),
               "s": ([X0, Y1, Z0], [0, 0, Z1 - Z0], [0, Y0 - Y1, 0], [-1, 0, 0]),
               "S": ([X1, Y1, Z0], [0, 0, Z1 - Z0], [0, Y0 - Y1, 0], [1, 0, 0]),
               "t": ([X1, Y1, Z1], [X0 - X1, 0, 0], [0, 0, Z0 - Z1], [0, 1, 0])}
        for k in faces:
            view, rect = src.get(k, default)
            if view.startswith("@"):
                img = Image.open(Path(__file__).parent / "tex" / (view[1:] + ".png"))
                rect = (0, 0, img.width - 1, img.height - 1)
            self.face(view, rect, *geo[k], win.get(k, ()), d)

    # ---------- ЦИЛИНДР ----------
    def cyl(self, p: dict, seg: int = 24):
        axis = p["axis"]
        r = p["r"] / self.ppm
        if axis == "y":
            c0 = np.array([self.X(p["cx"]), self.Y(p["y"][1]), self.Z(p["cz"])])
            length = (p["y"][1] - p["y"][0]) / self.ppm
        elif axis == "z":
            c0 = np.array([self.X(p["cx"]), self.Y(p["cy"]), self.Z(p["z"][0])])
            length = (p["z"][1] - p["z"][0]) / self.ppm
        else:
            c0 = np.array([self.X(p["x"][1]), self.Y(p["cy"]), self.Z(p["cz"])])
            length = (p["x"][1] - p["x"][0]) / self.ppm
        ax = {"x": np.array([1.0, 0, 0]), "y": np.array([0, 1.0, 0]), "z": np.array([0, 0, 1.0])}[axis]
        e1 = {"x": np.array([0, 1.0, 0]), "y": np.array([1.0, 0, 0]), "z": np.array([0, 1.0, 0])}[axis]
        e2 = np.cross(ax, e1)
        side = self.crop(*p["tex"])
        # боковина: картинка (вид, где цилиндр — прямоугольник) обёрнута вокруг. Видимая половина — как на листе,
        #   задняя — зеркально (u идёт 0 → 1 → 0), шва не видно.
        for k in range(seg):
            a0, a1 = 2 * math.pi * k / seg, 2 * math.pi * (k + 1) / seg
            d0, d1 = math.cos(a0) * e1 + math.sin(a0) * e2, math.cos(a1) * e1 + math.sin(a1) * e2
            u0, u1 = abs(((k / seg) * 2) % 2 - 1), abs((((k + 1) / seg) * 2) % 2 - 1)
            p00, p01 = c0 + d0 * r, c0 + d1 * r
            p10, p11 = p00 + ax * length, p01 + ax * length
            mid = (d0 + d1) * 0.5
            if axis == "y":
                self.quad([p00, p01, p11, p10], [(u0, 1), (u1, 1), (u1, 0), (u0, 0)], side, mid)
            else:
                self.quad([p00, p01, p11, p10], [(0, u0), (0, u1), (1, u1), (1, u0)], side, mid)
        # торцы: круг с картинки (вид, где цилиндр — круг), или цвет боковины
        cap = self.crop(*p["cap"]) if "cap" in p else side
        for end in (0.0, length):
            cen = c0 + ax * end
            for k in range(seg):
                a0, a1 = 2 * math.pi * k / seg, 2 * math.pi * (k + 1) / seg
                q0 = cen + (math.cos(a0) * e1 + math.sin(a0) * e2) * r
                q1 = cen + (math.cos(a1) * e1 + math.sin(a1) * e2) * r
                uv0 = (0.5 + 0.5 * math.cos(a0), 0.5 + 0.5 * math.sin(a0))
                uv1 = (0.5 + 0.5 * math.cos(a1), 0.5 + 0.5 * math.sin(a1))
                pts = [cen, q0, q1, cen] if end > 0 else [cen, q1, q0, cen]
                uvs = [(0.5, 0.5), uv0, uv1, (0.5, 0.5)] if end > 0 else [(0.5, 0.5), uv1, uv0, (0.5, 0.5)]
                self.quad(pts, uvs, cap, ax if end > 0 else -ax)

    # ---------- ЛЕСТНИЦА ----------
    def ladder(self, p: dict):
        """Лестница: две стойки и ступеньки — тонкие цилиндры. Стоит в плоскости XY на глубине z (px вида БОК),
        от y_низ до y_верх, ширина w (px). Ступенька — каждые 0.3 м, наверху поручни выше на 0.4 м."""
        (yb, yt), w = p["y"], p["w"]
        rail = {"t": "cyl", "axis": "y", "r": 1.6, "tex": ("@steel_dark", None)}
        step = 0.3 * self.ppm
        if p.get("along") == "z":
            # ИЗМЕНЕНО 20:25 (Никита: «на цистерне лестницу делают СБОКУ»): лестница вдоль бока — ступеньки по оси z
            cx, cz = p["cx"], p["cz"]
            for sz in (-w / 2, w / 2):
                self.cyl(dict(rail, cx=cx, cz=cz + sz, y=(yt - 0.4 * self.ppm, yb)), seg=6)
            y = yb - step
            while y > yt:
                self.cyl({"t": "cyl", "axis": "z", "z": (cz - w / 2, cz + w / 2), "cy": y, "cx": cx, "r": 1.2,
                          "tex": ("@steel_dark", None)}, seg=6)
                y -= step
            return
        cx, z = p["cx"], p["z"]
        for sx in (-w / 2, w / 2):
            self.cyl(dict(rail, cx=cx + sx, cz=z, y=(yt - 0.4 * self.ppm, yb)), seg=6)
        y = yb - step
        while y > yt:
            self.cyl({"t": "cyl", "axis": "x", "x": (cx - w / 2, cx + w / 2), "cy": y, "cz": z, "r": 1.2,
                      "tex": ("@steel_dark", None)}, seg=6)
            y -= step

    # ---------- СТЕРЖЕНЬ МЕЖДУ ДВУМЯ ТОЧКАМИ ----------
    def rod(self, p: dict, seg: int = 6):
        """Труба/поручень из точки a в точку b (обе — (x, y, z) в пикселях листа), радиус r px.
        ИЗМЕНЕНО 20:30: нужен для наклонных поручней лестницы."""
        a = np.array([self.X(p["a"][0]), self.Y(p["a"][1]), self.Z(p["a"][2])])
        b = np.array([self.X(p["b"][0]), self.Y(p["b"][1]), self.Z(p["b"][2])])
        r = p.get("r", 1.4) / self.ppm
        ax = b - a
        ln = np.linalg.norm(ax)
        ax = ax / ln
        e1 = np.cross(ax, [0, 1, 0]) if abs(ax[1]) < 0.9 else np.cross(ax, [1, 0, 0])
        e1 /= np.linalg.norm(e1)
        e2 = np.cross(ax, e1)
        c = self.crop(*p.get("tex", ("@yellow", None)))
        for k in range(seg):
            a0, a1 = 2 * math.pi * k / seg, 2 * math.pi * (k + 1) / seg
            d0, d1 = math.cos(a0) * e1 + math.sin(a0) * e2, math.cos(a1) * e1 + math.sin(a1) * e2
            self.quad([a + d0 * r, a + d1 * r, b + d1 * r, b + d0 * r], [(0, 0), (1, 0), (1, 1), (0, 1)], c, (d0 + d1) / 2)

    # ---------- ЛЕСТНИЦА-МАРШ ----------
    def stairs(self, p: dict):
        """Марш ступеней: от (z0, y_низ) до (z1, y_верх), ширина — x. Каждая ступенька — коробка до самой земли,
        так марш выглядит сплошным, как сваренный из листа (ИЗМЕНЕНО 20:20: приставная лестница штаба)."""
        (x0, x1), (z0, z1), (yb, yt), n = p["x"], p["z"], p["y"], p.get("n", 8)
        tex = p.get("tex", ("@steel_dark", None))
        for i in range(n):
            za, zb = z0 + (z1 - z0) * i / n, z0 + (z1 - z0) * (i + 1) / n
            ytop = yb - (yb - yt) * (i + 1) / n
            self.box({"x": (x0, x1), "y": (ytop, yb), "z": (min(za, zb), max(za, zb)), "src": {"*": tex}})

    # ---------- ПЕРИЛА ----------
    def railing(self, p: dict):
        """Перила вдоль z (или вдоль x, если along = "x"): стойки через ~0.6 м и две трубы — на 0.9 и 0.45 м."""
        H = p.get("h", 1.0)                             # множитель высоты: здание растянуто — перила должны остаться ~1 м
        if p.get("along") == "x":
            cz, (x0, x1), y = p["cz"], p["x"], p["y"]
            post = {"t": "cyl", "axis": "y", "r": 1.4, "tex": ("@yellow", None)}
            n = max(2, int((x1 - x0) / (0.6 * self.ppm)) + 1)
            for i in range(n):
                self.cyl(dict(post, cx=x0 + (x1 - x0) * i / (n - 1), cz=cz, y=(y - 0.9 * H * self.ppm, y)), seg=6)
            for h in (0.9 * H, 0.45 * H, 0.08 * H):   # поручень, «коленная» перекладина и «бортик для ног» (как в норме 1000 мм)
                self.cyl({"t": "cyl", "axis": "x", "x": (x0, x1), "cz": cz, "cy": y - h * self.ppm, "r": 1.4,
                          "tex": ("@yellow", None)}, seg=6)
            return
        cx, (z0, z1), y = p["cx"], p["z"], p["y"]
        post = {"t": "cyl", "axis": "y", "r": 1.4, "tex": ("@yellow", None)}
        n = max(2, int((z1 - z0) / (0.6 * self.ppm)) + 1)
        for i in range(n):
            z = z0 + (z1 - z0) * i / (n - 1)
            self.cyl(dict(post, cx=cx, cz=z, y=(y - 0.9 * H * self.ppm, y)), seg=6)
        for h in (0.9 * H, 0.45 * H, 0.08 * H):
            self.cyl({"t": "cyl", "axis": "z", "z": (z0, z1), "cx": cx, "cy": y - h * self.ppm, "r": 1.4,
                      "tex": ("@yellow", None)}, seg=6)

    # ---------- ШАР ----------
    def sphere(self, p: dict, seg: int = 16):
        cen = np.array([self.X(p["cx"]), self.Y(p["cy"]), self.Z(p["cz"])])
        r = p["r"] / self.ppm
        ry = p.get("ry", p["r"]) / self.ppm          # сплюснутый шар (купол ниже, чем шире)
        c = self.crop(*p["tex"])
        rings = seg // 2
        half = p.get("half", False)                  # купол: только верхняя половина
        for i in range(rings // 2 if half else rings):
            t0, t1 = math.pi * i / rings, math.pi * (i + 1) / rings
            for k in range(seg):
                a0, a1 = 2 * math.pi * k / seg, 2 * math.pi * (k + 1) / seg
                def P(t, a):
                    return cen + np.array([r * math.sin(t) * math.cos(a), ry * math.cos(t), r * math.sin(t) * math.sin(a)])
                def U(t, a):   # проекция с вида ПЕРЕД: x и y шара → картинка (у купола картинка — только верх)
                    v = 0.5 - 0.5 * math.cos(t)
                    return (0.5 - 0.5 * math.sin(t) * math.cos(a), v * 2.0 if half else v)
                self.quad([P(t0, a0), P(t1, a0), P(t1, a1), P(t0, a1)], [U(t0, a0), U(t1, a0), U(t1, a1), U(t0, a1)], c,
                          P((t0 + t1) / 2, (a0 + a1) / 2) - cen)

    # ---------- АТЛАС И СЕТКА ----------
    def mesh(self) -> trimesh.Trimesh:
        """Складываем куски картинок в атлас полками (shelf packing) и переводим UV деталей в UV атласа."""
        W = 2048
        x = y = shelf = 0
        places = []
        for img, _ in self.crops:
            w, h = img.size
            if x + w + 2 > W:
                x, y, shelf = 0, y + shelf + 2, 0
            places.append((x, y))
            x += w + 2
            shelf = max(shelf, h)
        H = 1
        while H < y + shelf + 2:
            H *= 2
        atlas = Image.new("RGBA", (W, H), (90, 88, 84, 0))
        uv = np.array(self.uv, dtype=np.float64)
        for (img, idx), (px, py) in zip(self.crops, places):
            atlas.paste(img, (px, py), img if p_solid(img) is False else None)
            w, h = img.size
            for i in idx:
                u, v = uv[i]
                # полпикселя отступа внутрь — чтобы на краях не подхватывался соседний кусок
                uv[i] = [(px + 0.5 + u * (w - 1)) / W, 1.0 - (py + 0.5 + v * (h - 1)) / H]
        m = trimesh.Trimesh(vertices=np.array(self.v), faces=np.array(self.f), process=False)
        # ИЗМЕНЕНО 20:40: НОРМАЛИ В ФАЙЛ. Без них Godot считал свет неправильно — грань освещалась одинаково,
        #   куда бы ни смотрела (здание выглядело плоским, а без текстуры — сплошь тёмным или сплошь светлым).
        #   У каждой грани свои вершины, поэтому нормаль вершины = нормаль её грани: рёбра остаются резкими.
        vn = np.zeros((len(self.v), 3))
        vn[m.faces.reshape(-1)] = np.repeat(m.face_normals, 3, axis=0)
        m.vertex_normals = vn
        m.visual = trimesh.visual.TextureVisuals(uv=uv, image=atlas)
        return m


def p_solid(img) -> bool:
    """Кусок без прозрачности вставляем как есть, с прозрачностью — с маской (иначе края станут чёрными)."""
    return img.getextrema()[3][0] >= 250


def build(name: str, inbox: Path, out_dir: Path) -> str:
    spec = SPECS[name]
    kit = Kit(spec, inbox / spec["sheet"])
    for p in spec["parts"]:
        getattr(kit, p["t"])(p)
    base = kit.mesh()
    scene = trimesh.Scene()
    scene.add_geometry(base, node_name="base", geom_name="base")
    if not spec.get("head", True):                   # движущуюся часть строит игра (качалка нефтекачки)
        out = out_dir / f"{spec['out']}.glb"
        scene.export(out, include_normals=True)
        return f"{out.name}: деталей {len(spec['parts'])}, треугольников {len(base.faces)} (без головы)"
    # движущаяся часть — как раньше: вырезается из своих видов в верхней строке листа, тем же масштабом
    head_img = kit.full.crop((0, 0, kit.full.width, ROW))
    sheet = Sheet.from_image("head", head_img)
    sheet.px_per_m = kit.ppm
    job = Job(source=inbox / spec["sheet"], output=out_dir / f"{spec['out']}.glb", builder=TwoPartBuilder, tris=1600,
              options={"detail": 0.04})
    head = TwoPartBuilder(job)._one(sheet, 1600)
    scene.add_geometry(head, node_name="head", geom_name="head")
    out = out_dir / f"{spec['out']}.glb"
    scene.export(out, include_normals=True)
    return f"{out.name}: деталей {len(spec['parts'])}, треугольников {len(base.faces)}"


if __name__ == "__main__":
    inbox = Path(sys.argv[2]) if len(sys.argv) > 2 else Path("/tmp/inb26")
    names = list(SPECS) if sys.argv[1] == "all" else [sys.argv[1]]
    for n in names:
        print("ok", build(n, inbox, Path("assets/models/real")))
