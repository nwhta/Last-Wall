"""sheet.py — ИЗМЕНЕНО 27.12.2026. Класс Sheet: лист видов ChatGPT.

Формат листа: 2048 × 1024 (или выше), 4 клетки по 512 px в ширину: ПЕРЕД | БОК (смотрит влево) | ЗАД | ВЕРХ.
Из каждой клетки берём только нарисованное (по прозрачности) — это «вид».
px_per_m — сколько пикселей в метре (у листов заданий 9–13: 40 px = 1 м).
"""
from __future__ import annotations
from dataclasses import dataclass
from pathlib import Path
from PIL import Image

CELL = 512           # ширина клетки на листе, px
ALPHA_CUT = 100      # пиксель «нарисован», если его непрозрачность больше этого (0…255)


@dataclass
class Sheet:
    """Четыре вида одного предмета и масштаб.

    views — список из 4 картинок Pillow (RGBA), обрезанных по нарисованному: [перед, бок, зад, верх].
    px_per_m — пикселей в метре; из него считаются настоящие размеры модели.
    """
    name: str
    views: list
    px_per_m: float = 40.0

    # ---------- загрузка ----------
    @classmethod
    def from_file(cls, path: str | Path, px_per_m: float = 40.0) -> "Sheet":
        """Открыть лист и вырезать 4 вида. classmethod — «второй конструктор»: Sheet.from_file(путь)."""
        path = Path(path)
        im = Image.open(path).convert("RGBA")
        views = []
        for k in range(4):
            cell = im.crop((k * CELL, 0, k * CELL + CELL, im.height))
            box = cell.getchannel("A").getbbox()
            if box is None:
                raise ValueError(f"{path.name}: клетка {k} пустая")
            views.append(cell.crop(box))
        return cls(path.stem, views, px_per_m)

    @classmethod
    def from_image(cls, name: str, im: Image.Image, px_per_m: float = 40.0) -> "Sheet":
        """То же, но из уже открытой картинки (например, половины листа турели)."""
        views = []
        for k in range(4):
            cell = im.crop((k * CELL, 0, k * CELL + CELL, im.height))
            box = cell.getchannel("A").getbbox()
            if box is None:
                raise ValueError(f"{name}: клетка {k} пустая")
            views.append(cell.crop(box))
        return cls(name, views, px_per_m)

    # ---------- размеры в метрах ----------
    @property
    def front(self): return self.views[0]
    @property
    def side(self): return self.views[1]
    @property
    def back(self): return self.views[2]
    @property
    def top(self): return self.views[3]

    @property
    def size_m(self) -> tuple[float, float, float]:
        """(ширина X, высота Y, глубина Z) в метрах. property — вызывается как поле: sheet.size_m."""
        w = self.front.width / self.px_per_m
        h = max(self.front.height, self.side.height) / self.px_per_m
        d = self.side.width / self.px_per_m
        return w, h, d

    # ---------- увеличенная копия (мелкие персонажи) ----------
    def upscaled(self, height_px: int = 470, walk_strip: str | Path | None = None) -> "Sheet":
        """Новый Sheet, где рост = height_px пикселей (сглаживание LANCZOS), метры те же.

        walk_strip — полоса шагов ChatGPT (4 кадра по 512 px): из неё берём крупный ПЕРЕД —
        кадр, где ноги ближе всего друг к другу (самый «стоячий»).
        """
        _, h_m, _ = self.size_m
        k = height_px / max(self.front.height, self.side.height)
        big = [v.resize((max(1, round(v.width * k)), max(1, round(v.height * k))), Image.LANCZOS) for v in self.views]
        if walk_strip:
            front = _standing_frame(Image.open(walk_strip).convert("RGBA"))
            kk = big[0].height / front.height
            big[0] = front.resize((round(front.width * kk), big[0].height), Image.LANCZOS)
        big = [v.crop((0, 0, min(v.width, CELL - 2), v.height)) for v in big]   # вид не шире клетки
        return Sheet(self.name, big, height_px / h_m)


def _standing_frame(strip: Image.Image) -> Image.Image:
    """Кадр полосы шагов с самыми близкими ногами: меряем ширину нижней четверти фигуры и берём минимум."""
    frames = []
    for f in range(strip.width // CELL):
        c = strip.crop((f * CELL, 0, f * CELL + CELL, strip.height))
        c = c.crop(c.getchannel("A").getbbox())
        low = c.crop((0, int(c.height * 0.78), c.width, c.height)).getchannel("A").getbbox()
        frames.append(((low[2] - low[0]) if low else 10 ** 6, c))
    return min(frames, key=lambda t: t[0])[1]
