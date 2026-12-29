"""builders.py — ИЗМЕНЕНО 27.12.2026. Сборщики моделей: абстрактный класс + наследники.

ПАТТЕРН «ШАБЛОННЫЙ МЕТОД»: в базовом классе ModelBuilder метод build() задаёт ПОРЯДОК шагов —
    загрузить лист → подготовить → вырезать объём → сетка → раскрасить → доделать → сохранить.
Общие шаги написаны один раз здесь. Шаг finish() — абстрактный (@abstractmethod): каждый наследник
ОБЯЗАН написать свой. Создать сам ModelBuilder нельзя (Python не даст — у него нет finish), только наследника.
    PropBuilder      — предмет/здание/турель: одна сетка.
    CharacterBuilder — персонаж: режем на body, leg_l, leg_r, arm_l, arm_r, у каждой части сустав (pivot).
"""
from __future__ import annotations
from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from pathlib import Path
import numpy as np
import trimesh
from .sheet import Sheet
from . import geometry, texture


@dataclass
class Job:
    """Одна задача сборки: какой лист, куда, чем и с какими настройками. Список таких Job строит recipes.py."""
    source: Path
    output: Path
    builder: type                      # класс-сборщик (PropBuilder / CharacterBuilder)
    tris: int = 1500
    options: dict = field(default_factory=dict)

    def run(self) -> str:
        return self.builder(self).build()


class ModelBuilder(ABC):
    def __init__(self, job: Job):
        self.job = job

    # --- шаблонный метод: порядок шагов один для всех ---
    def build(self) -> str:
        sheet = self.prepare(Sheet.from_file(self.job.source))
        detail = self.job.options.get("detail", 0.0)                 # глубина ниш, м (0 — без рельефа)
        grid = geometry.make_grid(sheet, 220 if detail > 0 else 120)  # с рельефом — кубики мельче
        vol = geometry.carve(sheet, grid)
        if detail > 0:
            vol = geometry.relief(vol, sheet, grid, detail)
        mesh = geometry.smooth_and_simplify(geometry.to_mesh(vol, sheet, grid, 0.75 if detail > 0 else 1.0),
                                            self.job.tris, 4 if detail > 0 else 8)
        textured = texture.project_uv(mesh, sheet, texture.build_atlas(sheet))
        result = self.finish(textured, sheet, grid)
        self.job.output.parent.mkdir(parents=True, exist_ok=True)
        result.export(self.job.output, include_normals=True)   # ИЗМЕНЕНО 20:40: нормали в файл — иначе свет плоский
        w, h, d = sheet.size_m
        return f"{self.job.output.name}: {w:.2f}×{h:.2f}×{d:.2f} м, {len(textured.faces)} треуг."

    def prepare(self, sheet: Sheet) -> Sheet:
        """Шаг-«крючок» (hook): по умолчанию лист как есть. Наследник может переопределить."""
        return sheet

    @abstractmethod
    def finish(self, mesh: trimesh.Trimesh, sheet: Sheet, grid: geometry.Grid):
        """Что сохранить: сетку или сцену из частей. Обязателен у каждого наследника."""


class PropBuilder(ModelBuilder):
    """Предмет одной сеткой — как есть."""
    def finish(self, mesh, sheet, grid):
        return mesh


class CharacterBuilder(ModelBuilder):
    """Персонаж с подвижными ногами и руками.

    options: walk — полоса шагов (крупный перед), arms — резать ли руки (у собаки нет), height_px — рост на
    увеличенном листе.
    """
    HIP = 0.46          # бедро — доля роста
    SHOULDER = 0.80     # плечо — доля роста
    PARTS = ["body", "leg_l", "leg_r", "arm_l", "arm_r"]

    def prepare(self, sheet: Sheet) -> Sheet:
        # мелкие листы (рост < 300 px) увеличиваем; крупные (задание 14) — оставляем как есть, но задаём масштаб:
        #   у новых листов нет «40 px = 1 м», поэтому px_per_m = рост в пикселях / рост в метрах (height_m из правила)
        if max(sheet.front.height, sheet.side.height) < 300:
            return sheet.upscaled(self.job.options.get("height_px", 470), self.job.options.get("walk"))
        sheet.px_per_m = max(sheet.front.height, sheet.side.height) / self.job.options.get("height_m", 1.9)
        return sheet

    def finish(self, mesh, sheet, grid):
        w, h, _ = sheet.size_m
        part = self._label_faces(mesh, sheet, grid, h, w)
        scene = trimesh.Scene()
        for name in self.PARTS:
            idx = np.flatnonzero(part == name)
            if idx.size == 0:
                continue
            sub = mesh.submesh([idx], append=True)
            pivot = self._pivot(name, sub.vertices, h)
            sub.vertices = sub.vertices - pivot              # сустав — в начало координат части
            t = np.eye(4)
            t[:3, 3] = pivot                                 # а сам узел — в точку сустава
            scene.add_geometry(sub, node_name=name, geom_name=name, transform=t)
        return scene

    def _label_faces(self, mesh, sheet, grid, h, w) -> np.ndarray:
        """Каждой грани — имя части (массив строк). Всё масками NumPy."""
        centers = mesh.vertices[mesh.faces].mean(axis=1)
        cx, cy = centers[:, 0], centers[:, 1]
        part = np.full(len(centers), "body", dtype=object)
        legs = cy < self.HIP * h
        part[legs & (cx >= 0)] = "leg_l"
        part[legs & (cx < 0)] = "leg_r"
        if self.job.options.get("arms", True):
            half = self._torso_half_width(sheet, grid, w)
            arms = ~legs & (np.abs(cx) > half * 0.95) & (cy < self.SHOULDER * h)
            part[arms & (cx >= 0)] = "arm_l"
            part[arms & (cx < 0)] = "arm_r"
        return part

    @staticmethod
    def _torso_half_width(sheet, grid, w) -> float:
        """Полуширина туловища: сплошной кусок силуэта спереди на уровне живота (60 % роста) вокруг центра."""
        f = geometry.silhouette(sheet.front, grid.nx, grid.ny)
        row = f[int(grid.ny * 0.40)]                         # строка картинки сверху: 40 % = 60 % от земли
        c = grid.nx // 2
        gaps = np.flatnonzero(~row)
        left = gaps[gaps < c].max() + 1 if (gaps < c).any() else 0
        right = gaps[gaps > c].min() - 1 if (gaps > c).any() else grid.nx - 1
        half = (right - left + 1) / grid.nx * w / 2
        return half if half <= 0.40 * w else 0.27 * w       # руки прижаты (силуэт сплошной) → доля ширины

    def _pivot(self, name, verts, h) -> np.ndarray:
        if name == "body":
            return np.zeros(3)
        if name.startswith("leg"):
            return np.array([verts[:, 0].mean(), self.HIP * h, verts[:, 2].mean()])
        return np.array([verts[:, 0].mean(), verts[:, 1].max() - 0.04 * h, verts[:, 2].mean()])



class TwoPartBuilder(ModelBuilder):
    """ИЗМЕНЕНО 28.12.2026: турель или танк из ДВУХ частей — лист в две строки (задание 14):
    верхняя половина — вращающаяся ГОЛОВА (башня), нижняя — неподвижное ОСНОВАНИЕ (корпус).
    Каждую половину собираем как обычный предмет (тем же шаблонным методом — переиспользуем код!),
    потом кладём в одну сцену: узел "base" стоит на земле, узел "head" — на верху основания, его ось
    вращения — в центре низа головы (игра крутит именно этот узел за целью).
    """
    SPLIT_Y = 512

    def build(self) -> str:                                       # переопределяем шаблон: две сборки вместо одной
        from PIL import Image
        full = Image.open(self.job.source).convert("RGBA")
        h = full.height
        rows = {"head": full.crop((0, 0, full.width, self.SPLIT_Y)), "base": full.crop((0, self.SPLIT_Y, full.width, h))}
        size = self.job.options.get("width_m", 2.4)
        parts = {}
        for name, img in rows.items():
            sheet = Sheet.from_image(name, img)
            # один масштаб для обеих частей: ширина основания спереди = width_m метров
            sheet.px_per_m = Sheet.from_image("b", rows["base"]).front.width / size
            parts[name] = (sheet, self._one(sheet, self.job.tris // 2))
        base_h = parts["base"][0].size_m[1]
        scene = trimesh.Scene()
        scene.add_geometry(parts["base"][1], node_name="base", geom_name="base")
        t = np.eye(4); t[1, 3] = base_h * 0.92                    # голова чуть «садится» в основание — без щели
        scene.add_geometry(parts["head"][1], node_name="head", geom_name="head", transform=t)
        self.job.output.parent.mkdir(parents=True, exist_ok=True)
        scene.export(self.job.output, include_normals=True)
        return f"{self.job.output.name}: основание {base_h:.2f} м + голова {parts['head'][0].size_m[1]:.2f} м"

    def _one(self, sheet: Sheet, tris: int):
        detail = self.job.options.get("detail", 0.0)
        grid = geometry.make_grid(sheet, 200)
        vol = geometry.carve(sheet, grid)
        if detail > 0:
            vol = geometry.relief(vol, sheet, grid, detail)
        mesh = geometry.smooth_and_simplify(geometry.to_mesh(vol, sheet, grid, 0.75), tris, 4)
        return texture.project_uv(mesh, sheet, texture.build_atlas(sheet))

    def finish(self, mesh, sheet, grid):                          # не используется (build переопределён), но обязателен
        return mesh


class BarrelsBuilder(ModelBuilder):
    """ИЗМЕНЕНО 28.12.2026: блок стволов пулемёта (turret_gatling_barrels.png, 1024 × 512: слева ПЕРЕД, справа БОК).
    Из двух видов достраиваем недостающие: зад = перед, верх = бок, повёрнутый на 90° (ствол лежит вдоль Z).
    Длина блока = length_m, ось — по Z, дуло смотрит в −Z (вперёд), центр — на оси вращения."""
    def prepare(self, sheet):
        return sheet

    def build(self) -> str:
        from PIL import Image
        im = Image.open(self.job.source).convert("RGBA")
        half = im.width // 2
        def crop(c): return c.crop(c.getchannel("A").getbbox())
        front = crop(im.crop((0, 0, half, im.height)))
        side = crop(im.crop((half, 0, im.width, im.height)))
        side = side.resize((round(side.width * front.height / side.height), front.height), Image.LANCZOS)  # один масштаб
        top = side.rotate(90, expand=True)                        # перед (слева на боку) → вниз картинки верха
        top = top.resize((front.width, top.height), Image.LANCZOS)
        sheet = Sheet("barrels", [front, side, front.transpose(Image.FLIP_LEFT_RIGHT), top],
                      side.width / self.job.options.get("length_m", 1.2))
        grid = geometry.make_grid(sheet, 160)
        mesh = geometry.smooth_and_simplify(geometry.to_mesh(geometry.carve(sheet, grid), sheet, grid, 0.8), self.job.tris, 4)
        out = texture.project_uv(mesh, sheet, texture.build_atlas(sheet))
        out.apply_translation([0, -sheet.size_m[1] / 2, 0])      # ось вращения — в центре блока
        self.job.output.parent.mkdir(parents=True, exist_ok=True)
        out.export(self.job.output)
        return f"{self.job.output.name}: длина {sheet.size_m[2]:.2f} м"

    def finish(self, mesh, sheet, grid):
        return mesh
