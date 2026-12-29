"""raid_sheets.py — ИЗМЕНЕНО 28.12.2026, 22:40 (новый файл; Никита: «по картинкам — модели, не забывай»).

Мебель вылазок в реалистичном стиле была коробом, на стороны которого наклеены виды с листов ChatGPT.
Виды уже вырезаны (фон прозрачный) и лежат в assets/models/sheet/<id>.png: три клетки 512×512 — спереди | сбоку | сверху,
но каждый вид РАСТЯНУТ в квадрат. Настоящие пропорции записаны в sheet_prop.gd (ASPECT).

Этот скрипт возвращает видам настоящие пропорции и собирает лист «перед | бок | зад | верх» (2048×1024) в формате
остальных листов — его потом превращает в 3D-модель tools/build_models.py (правило rsheet_* в modelkit/recipes.py).

Запуск (одна команда):  python3 tools/raid_sheets.py --out /tmp/rsheets
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets/models/sheet"

# a0 = высота / ширина вида спереди, a1 = глубина / высота вида сбоку (из sheet_prop.gd)
ASPECT = {"barrel_acid": (1.614, 0.627), "barrel_fuel": (1.656, 0.593), "crate_metal": (0.418, 1.022),
          "crate_wood": (0.944, 0.882), "lathe": (0.797, 0.461), "press": (1.465, 0.487), "bookshelf": (1.998, 0.186),
          "crate_loot": (0.35, 0.626), "desk": (0.737, 0.297), "locker": (1.037, 0.288), "medcabinet": (1.58, 0.274),
          "safe": (1.436, 0.566), "shelf_metal": (1.299, 0.244), "toolbox": (1.312, 0.375)}


@dataclass
class Prop:
    """Один предмет: id и пропорции. Метод sheet() собирает его лист."""
    id: str
    a0: float
    a1: float

    def sheet(self) -> Image.Image:
        src = Image.open(SRC / f"{self.id}.png").convert("RGBA")
        front, side, top = (src.crop((k * 512, 0, (k + 1) * 512, 512)) for k in range(3))
        w, h = 1.0, self.a0
        d = h * self.a1
        s = min(480 / w, 900 / h, 480 / d)              # пикселей на единицу: влезает в клетку 512 и в высоту 900
        W, H, D = int(w * s), int(h * s), int(d * s)
        views = [front.resize((W, H)), side.resize((D, H)), ImageOps.mirror(front.resize((W, H))), top.resize((W, D))]
        out = Image.new("RGBA", (2048, 1024), (0, 0, 0, 0))
        for k, v in enumerate(views):                    # низ каждого вида — на линии y = 1000, как у листов ChatGPT
            out.paste(v, (k * 512 + (512 - v.width) // 2, 1000 - v.height), v)
        return out


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", type=Path, default=Path("/tmp/rsheets"))
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    for pid, (a0, a1) in ASPECT.items():
        Prop(pid, a0, a1).sheet().save(args.out / f"rsheet_{pid}.png")
    print(f"листов: {len(ASPECT)} → {args.out}")


if __name__ == "__main__":
    main()
