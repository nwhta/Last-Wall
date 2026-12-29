# ИЗМЕНЕНО 29.12.2026 20:55 — НОВЫЙ ФАЙЛ: «раскраска» готовой модели для ChatGPT.
#
# Идея. Модель здания собрана из деталей по координатам ЛИСТА (пиксели 4 видов: перед, бок, зад, верх).
# Значит, если нарисовать готовую модель обратно в тот же лист, каждая стена, окно и дверь окажутся
# ровно на тех пикселях, откуда kitbash берёт для них картинку. ChatGPT раскрашивает этот серый лист,
# не сдвигая линий. Мы кладём раскрашенный лист на место старого, и текстура совпадает с моделью:
# никаких нарисованных мешков, лестниц и навесов, потому что на раскраске их нет.
#
# Как рисуем (без 3D-движка, «алгоритм художника»):
#   1) собираем модель тем же Kit, что и kitbash (те же детали, те же размеры);
#   2) для каждого вида переводим вершины в пиксели листа (обратная формула к Kit.X / Kit.Y / Kit.Z);
#   3) сортируем грани от дальних к ближним и заливаем по очереди: ближние закрывают дальние;
#   4) цвет грани — серый, светлее, если грань смотрит на свет; контур — тёмная линия.
# Детали с готовыми текстурами (@yellow, @steel_dark… — перила, мачта, стол) не рисуем:
# их картинка берётся не из листа, раскрашивать их не нужно.
#
# Запуск: python3 tools/make_template.py hq  →  /tmp/tpl/t26_hq_template.png (+ копия с подписями)
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).parent))
sys.path.insert(0, str(Path(__file__).parent / "modelkit"))
import kitbash                                   # noqa: E402
from kitbash_specs import SPECS                  # noqa: E402

CELL, ROW = kitbash.CELL, kitbash.ROW
LIGHT = np.array([0.45, 0.75, -0.5])
LIGHT /= np.linalg.norm(LIGHT)


def collect(name: str, inbox: Path):
    """Собирает модель и запоминает, какие четырёхугольники взяли картинку из ЛИСТА (их и раскрашиваем)."""
    spec = SPECS[name]
    kit = kitbash.Kit(spec, inbox / spec["sheet"])
    from_sheet = []                              # для каждого куска: True — из листа, False — готовая текстура @
    orig_crop = kit.crop

    def crop(view, box, mirror=False):           # обёртка: запоминаем источник и вызываем настоящий crop
        from_sheet.append(not view.startswith("@"))
        return orig_crop(view, box, mirror)

    kit.crop = crop
    for p in spec["parts"]:
        getattr(kit, p["t"])(p)
    # у Kit каждая грань — 4 вершины подряд (quad), а индекс куска виден по uv
    uv_owner = {}
    for ci, (_, idx) in enumerate(kit.crops):
        for i in idx:
            uv_owner[i] = ci
    quads = []
    V = np.array(kit.v)
    for q in range(0, len(V), 4):
        ci = uv_owner.get(q)
        if ci is None or not from_sheet[ci]:
            continue
        quads.append(V[q:q + 4])
    return kit, quads


def project(kit, view: str, P):
    """Точка модели (метры) → пиксель вида на листе и «глубина» (меньше = ближе к зрителю)."""
    X, Y, Z = P[..., 0], P[..., 1], P[..., 2]
    if view == "front":                          # смотрим с −Z, слева на картинке +X
        return np.stack([kit.cx - X * kit.ppm, kit.base - Y * kit.ppm], -1), Z
    if view == "back":                           # вид зад — зеркальный
        return np.stack([CELL - 2 - (kit.cx - X * kit.ppm), kit.base - Y * kit.ppm], -1), -Z
    if view == "side":                           # смотрим с −X, перед здания слева
        return np.stack([kit.cz + Z * kit.ppm, kit.base - Y * kit.ppm], -1), X
    # top: перед — внизу картинки
    return np.stack([kit.cx - X * kit.ppm, kit.top_cy - Z * kit.ppm], -1), -Y


def real_edges(quads):
    """Для каждого четырёхугольника: какие из 4 рёбер «настоящие».
    Ребро служебное, если его делит соседний кусок той же плоскости (та же нормаль) — это просто разрез стены."""
    def norm(q):
        n = np.cross(q[1] - q[0], q[2] - q[0])
        ln = np.linalg.norm(n)
        return n / ln if ln > 1e-12 else n
    key = lambda a, b: tuple(sorted([tuple(np.round(a, 3)), tuple(np.round(b, 3))]))
    owners = {}
    for q in quads:
        n = tuple(np.round(norm(q), 2))
        for k in range(4):
            owners.setdefault(key(q[k], q[(k + 1) % 4]), []).append(n)
    res = {}
    for q in quads:
        n = tuple(np.round(norm(q), 2))
        res[id(q)] = [owners[key(q[k], q[(k + 1) % 4])].count(n) < 2 for k in range(4)]
    return res


def render_view(kit, quads, view: str) -> Image.Image:
    img = Image.new("RGB", (CELL, CELL), (255, 255, 255))
    d = ImageDraw.Draw(img)
    q_edges = real_edges(quads)
    items = []
    for q in quads:
        n = np.cross(q[1] - q[0], q[2] - q[0])
        if np.linalg.norm(n) < 1e-12:
            continue
        n /= np.linalg.norm(n)
        px, depth = project(kit, view, q)
        x, y = px[:, 0], px[:, 1]
        area = 0.5 * abs(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1)))   # площадь многоугольника (формула шнурка)
        if area < 0.5:                           # грань видна «ребром» — в этом виде её нет
            continue
        items.append((depth.mean(), px, n, q_edges[id(q)]))
    items.sort(key=lambda t: -t[0])              # от дальних к ближним
    for _, px, n, edges in items:
        shade = int(150 + 90 * abs(float(np.dot(n, LIGHT))))
        d.polygon([tuple(p) for p in px], fill=(shade, shade, shade))
        # контур — только настоящие рёбра (край стены, окна, двери), а не служебные линии,
        #   которыми kitbash режет стену вокруг окон
        for k in range(4):
            if edges[k]:
                d.line([tuple(px[k]), tuple(px[(k + 1) % 4])], fill=(30, 30, 30), width=2)
    return img


def main(name: str, inbox: Path, out: Path):
    out.mkdir(parents=True, exist_ok=True)
    spec = SPECS[name]
    kit, quads = collect(name, inbox)
    sheet = Image.new("RGB", (4 * CELL, 2 * CELL), (255, 255, 255))
    labels = Image.new("RGB", sheet.size, (255, 255, 255))
    for i, view in enumerate(["front", "side", "back", "top"]):
        v = render_view(kit, quads, view)
        sheet.paste(v, (i * CELL, ROW))
    labels.paste(sheet)
    d = ImageDraw.Draw(labels)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 34)
    except OSError:
        font = ImageFont.load_default()
    for i, t in enumerate(["FRONT", "RIGHT SIDE", "BACK", "TOP (roof)"]):
        d.text((i * CELL + 16, ROW - 50), t, fill=(200, 0, 0), font=font)
    stem = Path(spec["sheet"]).stem
    sheet.save(out / f"{stem}_template.png")
    labels.save(out / f"{stem}_template_labels.png")
    print("ok", out / f"{stem}_template.png", "граней:", len(quads))


if __name__ == "__main__":
    main(sys.argv[1], Path(sys.argv[2]) if len(sys.argv) > 2 else Path("/tmp/inb26"), Path("/tmp/tpl"))
