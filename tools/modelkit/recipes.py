"""recipes.py — ИЗМЕНЕНО 27.12.2026. СПИСОК правил сборки: что из inbox ChatGPT во что превращать.

Правило = кортеж (шаблон имени, сборщик, треугольников, папка, опции). Идём по списку СВЕРХУ ВНИЗ,
первое подходящее правило выигрывает — поэтому частные правила выше общих (как в файрволе).
Чтобы добавить новый вид предметов — дописать одну строку в RECIPES, код трогать не нужно.
"""
from __future__ import annotations
from fnmatch import fnmatch
from pathlib import Path
from .builders import Job, PropBuilder, CharacterBuilder, TwoPartBuilder, BarrelsBuilder

TOY = "assets/models/toy"
CHARS = "assets/models/chars"
REAL = "assets/models/real"      # ИЗМЕНЕНО 28.12.2026: реалистичные модели (задание 15) — в APK входят всегда

# (шаблон, сборщик, треугольники, папка, опции; "{x}" в "out" — часть имени после префикса)
# detail — глубина самых глубоких ниш в метрах (рельеф по картинке, geometry.relief): окна и двери домов ~0.3 м,
#   щели панелей турелей ~0.08 м. Деревья, кусты, камни — без рельефа (их форма — сам силуэт).
RECIPES = [
    # --- задание 15: реалистичный стиль ---
    ("real_trader",       CharacterBuilder, 2400, REAL, {"height_m": 1.8, "detail": 0.03}),
    ("real_trader_truck", PropBuilder, 3000, REAL, {"detail": 0.10}),
    ("real_gunworks",     PropBuilder, 5000, REAL, {"detail": 0.18}),
    ("real_farm_shed",    PropBuilder, 3500, REAL, {"detail": 0.12}),
    # --- ИЗМЕНЕНО 28.12.2026, 22:55: задание 20 — деревья, кусты, машины, дома для боя (вместо плоских картинок и коробок) ---
    #   Деревья и кусты — без рельефа (форма — сам силуэт), дома — глубокие окна и двери, машины — средний рельеф.
    # --- ИЗМЕНЕНО 28.12.2026, 23:30: задание 21 — камни карьера. Без рельефа: форма камня — это его силуэт с 4 видов,
    #   а трещины и сколы даёт текстура с листа. Утёс высокий — ему треугольников больше.
    # --- ИЗМЕНЕНО 29.12.2026: задание 22Б — Тесла в виде пушки (горизонтальная катушка-ствол). Одна сетка — в игре
    #   её целиком вешаем на поворотный узел Head (hero.gd → _real_tesla), так что делить на основание/голову не нужно.
    # --- ИЗМЕНЕНО 29.12.2026: задание 23 — турели из трёх частей. body: верхняя строка — голова (крутится),
    #   нижняя — основание (стоит); barrel: ствол отдельно (перед + бок) — в игре откатывается при выстреле.
    ("t23_*_body",   TwoPartBuilder, 4400, REAL, {"out": "twr2_{x}", "detail": 0.05, "width_m": 2.4}),
    ("t23_*_barrel", BarrelsBuilder, 900, REAL, {"out": "twr2_{x}_barrel", "length_m": 1.2}),
    ("t22b_sheet_turret_tesla", PropBuilder, 3200, REAL, {"out": "twr_tesla_real", "detail": 0.05}),
    # ИЗМЕНЕНО 29.12.2026 (Никита: «вертолёт красивее, проработанней — модель по развёртке»): задание 25.
    #   Верхняя строка листа — несущий винт (крутится в игре), нижняя — фюзеляж с хвостом и хвостовым винтом.
    ("t25_sheet_heli", TwoPartBuilder, 5200, REAL, {"out": "heli_real", "detail": 0.05, "width_m": 12.0}),
    # ИЗМЕНЕНО 29.12.2026 (Никита: «здания как коробки — нужна прорисовка, движущиеся части, эффекты»): задание 26.
    #   Верхняя строка листа — ДВИЖУЩАЯСЯ часть (вентилятор, рука-робот, кран, прожектор…), нижняя — здание без неё.
    ("t26_*", TwoPartBuilder, 6000, REAL, {"out": "bld3_{x}", "detail": 0.04, "width_m": 5.0}),
    ("t28_farm", TwoPartBuilder, 6000, REAL, {"out": "bld3_farm", "detail": 0.04, "width_m": 5.0}),   # ИЗМЕНЕНО 29.12.2026: компактная ферма с теплицами (задание 28)
    # ИЗМЕНЕНО 29.12.2026 (Никита: «стены, ворота, башни, гнёзда пушек — тоже модели по развёрткам»): задание 27.
    ("t27_wall_segment", PropBuilder, 3000, REAL, {"out": "wall3_segment", "detail": 0.04, "width_m": 4.0}),
    ("t27_wall_corner",  PropBuilder, 3000, REAL, {"out": "wall3_corner",  "detail": 0.04, "width_m": 2.5}),
    ("t27_gate",         TwoPartBuilder, 4400, REAL, {"out": "wall3_gate",   "detail": 0.04, "width_m": 6.0}),
    ("t27_tower",        TwoPartBuilder, 4400, REAL, {"out": "wall3_tower",  "detail": 0.04, "width_m": 3.5}),
    ("t27_nest",         TwoPartBuilder, 3200, REAL, {"out": "wall3_nest",   "detail": 0.04, "width_m": 2.6}),
    ("t27_ammo_belt",    TwoPartBuilder, 3000, REAL, {"out": "wall3_belt",   "detail": 0.04, "width_m": 4.0}),
    ("t21_sheet_cliff",    PropBuilder, 2600, REAL, {"out": "nat_rock_cliff", "detail": 0.0}),
    ("t21_sheet_rock_*",   PropBuilder, 1400, REAL, {"out": "nat_rock_{x}", "detail": 0.0}),   # rock_flat → nat_rock_flat
    ("t21_sheet_boulder",  PropBuilder, 1400, REAL, {"out": "nat_rock_boulder", "detail": 0.0}),
    ("t20_sheet_tree_*",   PropBuilder, 2400, REAL, {"out": "nat_tree_{x}", "detail": 0.0}),
    ("t20_sheet_bush_*",   PropBuilder, 1200, REAL, {"out": "nat_bush_{x}", "detail": 0.0}),
    ("t20_sheet_house_*",  PropBuilder, 3000, REAL, {"out": "bld_house_{x}", "detail": 0.30}),
    ("t20_sheet_*_wreck",  PropBuilder, 2000, REAL, {"out": "veh_{x}", "detail": 0.12}),
    # --- ИЗМЕНЕНО 28.12.2026, 22:40 (Никита: «по картинкам — модели, не забывай»): МЕБЕЛЬ ВЫЛАЗОК в реалистичном стиле
    #   была коробом с наклеенными видами. Листы rsheet_* собирает из тех же видов tools/raid_sheets.py — теперь настоящие модели.
    ("rsheet_*",          PropBuilder, 1600, REAL, {"out": "rprop_{x}", "detail": 0.06}),
    # --- ИЗМЕНЕНО 28.12.2026, 22:20: задание 19 — люди базы и вещи в их руках ---
    ("t19_sheet_worker",   CharacterBuilder, 2600, REAL, {"out": "man_worker", "height_m": 1.78, "detail": 0.03}),
    ("t19_sheet_soldier",  CharacterBuilder, 2600, REAL, {"out": "man_soldier", "height_m": 1.8, "detail": 0.03}),
    ("t19_sheet_officer",  CharacterBuilder, 2600, REAL, {"out": "man_officer", "height_m": 1.8, "detail": 0.03}),
    ("t19_sheet_mechanic", CharacterBuilder, 2600, REAL, {"out": "man_mechanic", "height_m": 1.7, "detail": 0.03}),
    ("t19_sheet_crate",    PropBuilder, 500, REAL, {"out": "gear_crate", "detail": 0.03}),
    ("t19_sheet_rifle",    PropBuilder, 600, REAL, {"out": "gear_assault_rifle", "detail": 0.02}),
    ("t19_sheet_wrench",   PropBuilder, 300, REAL, {"out": "gear_wrench", "detail": 0.01}),
    # --- ИЗМЕНЕНО 28.12.2026, 21:35: задание 18 — люди главного экрана и их снаряжение (реалистичный стиль) ---
    #   Человек режется на части (тело, ноги, руки — у каждой свой сустав), чтобы игра двигала руками без скелета.
    ("t18_sheet_machinegunner", CharacterBuilder, 3000, REAL, {"out": "man_machinegunner", "height_m": 1.82, "detail": 0.03}),
    ("t18_sheet_sniper",        CharacterBuilder, 3000, REAL, {"out": "man_sniper", "height_m": 1.78, "detail": 0.03}),
    ("t18_sheet_machinegun",    PropBuilder, 900, REAL, {"out": "gear_machinegun", "detail": 0.02}),
    ("t18_sheet_rifle_scope",   PropBuilder, 800, REAL, {"out": "gear_rifle", "detail": 0.02}),
    ("t18_sheet_binoculars",    PropBuilder, 600, REAL, {"out": "gear_binoculars", "detail": 0.02}),
    # --- ИЗМЕНЕНО 28.12.2026, 19:20: задание 16 — поле фермы по уровням и гнездо вылазки ---
    #   Поле плоское: модель — низкая плита с забором по краю, грядки видны сверху (вид ВЕРХ). detail вырезает
    #   тёмные борозды между грядками, чтобы ряды были не нарисованы, а чуть вдавлены.
    ("real_farm_field_*", PropBuilder, 3000, REAL, {"detail": 0.12}),
    ("t16_sheet_nest",    PropBuilder, 2500, REAL, {"out": "real_nest", "detail": 0.10}),
    ("t16_sheet_*",       None, 0, REAL, {}),               # остальные t16 — раскраска зомби (bake_zombies.py), не модели
    # --- задание 14: турели и танк из двух частей, блок стволов, люди базы ---
    ("turret2_*",         TwoPartBuilder, 4000, TOY, {"out": "turret2_{x}", "detail": 0.06, "width_m": 2.4}),
    ("turret_gatling_barrels", BarrelsBuilder, 700, TOY, {"length_m": 1.1}),
    ("sheet_tank",        TwoPartBuilder, 4000, TOY, {"detail": 0.10, "width_m": 3.4}),
    ("sheet_heli_rotor",  None, 0, TOY, {}),                    # винт — плоский, игра крутит картинку (не модель)
    ("sheet_worker",      CharacterBuilder, 1600, CHARS, {"out": "worker", "height_m": 1.8, "detail": 0.03}),
    ("sheet_soldier",     CharacterBuilder, 1600, CHARS, {"out": "soldier", "height_m": 1.8, "detail": 0.03}),
    # --- персонажи (крупные листы задания 14 — первыми: они лучше старых) ---
    ("char_hero_rex",     CharacterBuilder, 1800, CHARS, {"out": "hero_rex", "arms": False, "detail": 0.03, "height_m": 1.0}),
    ("char_hero_*",       CharacterBuilder, 2000, CHARS, {"out": "hero_{x}", "detail": 0.04, "height_m": 1.8}),
    ("char_zombie_*",     CharacterBuilder, 2000, CHARS, {"out": "zombie_{x}", "detail": 0.04, "height_m": 2.0}),
    ("char_boss_*",       CharacterBuilder, 2400, CHARS, {"out": "boss_{x}", "detail": 0.05, "height_m": 2.6}),
    # --- персонажи из старых мелких листов (если крупного ещё нет) ---
    ("sheet_rex_guns",    CharacterBuilder, 1600, CHARS, {"out": "hero_rex", "arms": False}),
    ("sheet_hero_*",      CharacterBuilder, 1600, CHARS, {"out": "hero_{x}"}),
    ("sheet_zombie_*",    CharacterBuilder, 1600, CHARS, {"out": "zombie_{x}", "walk": "walk_zombie_{x}"}),
    # --- здания базы ---
    ("bld_*",             PropBuilder, 5000, TOY, {"detail": 0.18}),
    # --- предметы карт ---
    ("sheet_house_*",     PropBuilder, 2500, TOY, {"detail": 0.30}),
    ("sheet_tree_*",      PropBuilder, 300,  TOY, {}),
    ("sheet_bush",        PropBuilder, 160,  TOY, {}),
    ("sheet_rock_big",    PropBuilder, 160,  TOY, {}),
    ("sheet_rock_pile",   PropBuilder, 200,  TOY, {}),
    ("sheet_barrel_*",    PropBuilder, 300,  TOY, {"detail": 0.03}),
    ("sheet_car*",        PropBuilder, 2000, TOY, {"detail": 0.12}),
    ("sheet_bus*",        PropBuilder, 2200, TOY, {"detail": 0.15}),
    ("sheet_barrier",     PropBuilder, 500,  TOY, {"detail": 0.05}),
    ("sheet_sandbags",    PropBuilder, 600,  TOY, {"detail": 0.05}),
    ("sheet_pole",        PropBuilder, 300,  TOY, {}),
    ("sheet_streetlamp",  PropBuilder, 400,  TOY, {}),
    ("sheet_turret_*",    PropBuilder, 2500, TOY, {"detail": 0.08}),
    ("sheet_wall_segment", PropBuilder, 2000, TOY, {"detail": 0.12}),
    ("sheet_wall_gate",   PropBuilder, 2500, TOY, {"detail": 0.15}),
    ("sheet_*",           PropBuilder, 2000, TOY, {"detail": 0.15}),   # всё остальное с префиксом sheet_
    ("raid_*",            PropBuilder, 1000, TOY, {"detail": 0.06}),   # мебель вылазок (задание 14)
]


def _rule_for(stem: str):
    return next((r for r in RECIPES if fnmatch(stem, r[0])), None)


def find_jobs(inbox: Path, project: Path, only: str = "*") -> list[Job]:
    """Пройти по inbox, каждому листу найти правило, собрать список задач Job.

    Если старый мелкий лист и новый крупный дают ОДИН и тот же выход (hero_sarge), берём правило выше по списку.
    """
    chosen: dict[Path, tuple[int, Job]] = {}
    for src in sorted(inbox.glob("*.png")):
        rule = _rule_for(src.stem)
        if rule is None:
            continue
        pattern, builder, tris, folder, opts = rule
        if builder is None:                                        # правило «не собирать»
            continue
        x = src.stem[len(pattern.split("*")[0]):] if "*" in pattern else ""
        out_name = opts.get("out", src.stem).format(x=x)
        if not fnmatch(out_name, only) and not fnmatch(src.stem, only):
            continue
        options = {k: v.format(x=x) if isinstance(v, str) else v for k, v in opts.items() if k != "out"}
        if "walk" in options:
            walk = inbox / f"{options['walk']}.png"
            options["walk"] = walk if walk.exists() else None
        out = project / folder / f"{out_name}.glb"
        rank = RECIPES.index(rule)
        if out not in chosen or rank < chosen[out][0]:
            chosen[out] = (rank, Job(src, out, builder, tris, options))
    return [job for _, job in chosen.values()]
