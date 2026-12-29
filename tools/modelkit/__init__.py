"""modelkit — ИЗМЕНЕНО 27.12.2026 (новый пакет). Делает 3D-модели (.glb) из листов видов ChatGPT.

Никита: «работай умно — функции, классы, листы; математику пусть делают готовые библиотеки (NumPy и т. д.)».

Из чего состоит пакет (каждый файл — одна забота):
    sheet.py     — класс Sheet: «лист из 4 видов» (перед | бок | зад | верх), загрузка и увеличение.
    geometry.py  — функции объёма: вырезать по силуэтам → сетка треугольников → сгладить → упростить.
    texture.py   — функции раскраски: атлас из 4 видов + UV каждой грани по её нормали.
    builders.py  — абстрактный класс ModelBuilder (порядок шагов) и два наследника:
                   PropBuilder (предмет одной сеткой) и CharacterBuilder (тело, ноги, руки на суставах).
    recipes.py   — СПИСОК правил: какой файл из inbox чем собирать и со сколькими треугольниками.

Библиотеки (все бесплатные, можно в коммерческой игре):
    NumPy (BSD) — массивы и вся математика сразу над миллионами чисел, без медленных циклов Python;
    Pillow (HPND) — картинки; SciPy (BSD) — размытие и «ближайший цвет»; scikit-image (BSD) — marching cubes;
    trimesh (MIT) — сетка, сглаживание, выгрузка .glb; fast-simplification (MIT) — упрощение сетки.

Запуск всего одной командой: python3 tools/build_models.py   (см. там --help)
"""
from .sheet import Sheet
from .builders import ModelBuilder, PropBuilder, CharacterBuilder
from .recipes import RECIPES, find_jobs
