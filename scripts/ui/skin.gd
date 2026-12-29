# skin.gd — ИЗМЕНЕНО (21.12.2026, 23:10, новый файл): «ШКУРКА» ИНТЕРФЕЙСА ИЗ КАРТИНОК ChatGPT.
#
# Решение Никиты (23:06): заменить простые цветные прямоугольники на нарисованный интерфейс
# (тёмное дерево, латунь, бирюзовые кристаллы) из sketches/ui → assets/ui.
#
# ГЛАВНАЯ ИДЕЯ — StyleBoxTexture с «9-slice» (девять кусков):
#   картинку режем линиями на 3×3 части. Углы (с заклёпками и кристаллами) рисуются как есть,
#   края тянутся только вдоль, середина — во все стороны. Поэтому одна картинка кнопки 360×110
#   годится и для кнопки 200×64, и для 600×140 — углы не плющатся.
#   texture_margin_* — толщина «неприкосновенных» краёв в пикселях картинки.
#   region_rect — какую часть картинки брать (отрезаем прозрачные поля вокруг рисунка).
#
# Всё здесь — static func: зовём UISkin.button(b) (имя UISkin, потому что «Skin» в Godot 4.7 занято встроенным классом) без создания объекта (как GameMenu).
extends RefCounted

const DIR := "res://assets/ui/"
const TEXT := Color(1.0, 0.9, 0.68)            # цвет текста на дереве (тёплый кремовый)

# Видимая часть каждой картинки (без прозрачных полей): x, y, ширина, высота — измерено по альфе
# ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты: «плашки слишком большие»): старые прямоугольники были измерены по СТАРЫМ
# картинкам. У новых картинок от ChatGPT прозрачные поля шире (у panel_big — 48 px по бокам и 60 сверху),
# и это пустое место растягивалось вместе с рамкой: карты и панели выходили больше, а рамка — внутри.
# Перемерил по альфе (непрозрачные пиксели) — теперь берём ровно видимую часть картинки.
const REGION := {
	"button_main": Rect2(27, 8, 306, 94), "button_main_pressed": Rect2(27, 11, 306, 94),
	"button_main_disabled": Rect2(27, 8, 306, 94), "button_green": Rect2(22, 7, 255, 76),
	"button_red": Rect2(22, 7, 255, 76), "button_round": Rect2(10, 9, 107, 109),
	"panel_big": Rect2(48, 60, 544, 680), "panel_small": Rect2(30, 15, 340, 170),
	"button_speed_x1": Rect2(9, 7, 109, 85), "button_speed_x2": Rect2(9, 7, 109, 85),
}
# Толщина краёв для 9-slice: [слева, сверху, справа, снизу]
const MARGINS := {
	# ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты:) толщина краёв — по новым картинкам: углы с болтами и жёлто-чёрная полоса
	"button_main": [42, 24, 42, 24], "button_main_pressed": [42, 24, 42, 24],
	"button_main_disabled": [42, 24, 42, 24], "button_green": [30, 22, 30, 22],
	# ИЗМЕНЕНО 25.12, 19:30: картинки задания 5 («аркадный» интерфейс). Углы — скругления и заклёпки.
	"arcade/arc_btn_blue": [27, 27, 27, 33], "arcade/arc_btn_blue_pressed": [27, 30, 27, 28],
	"arcade/arc_btn_green": [27, 27, 27, 33], "arcade/arc_btn_green_pressed": [27, 30, 27, 28],
	"arcade/arc_btn_red": [27, 27, 27, 33], "arcade/arc_btn_red_pressed": [27, 30, 27, 28],
	"arcade/arc_btn_yellow": [27, 27, 27, 33], "arcade/arc_btn_yellow_pressed": [27, 30, 27, 28],
	"arcade/arc_btn_grey": [27, 27, 27, 33], "arcade/arc_btn_grey_pressed": [27, 30, 27, 28],
	"arcade/arc_panel_dark": [36, 36, 36, 36], "arcade/arc_panel_light": [36, 36, 36, 36],
	"arcade/arc_wide_common": [46, 42, 46, 60], "arcade/arc_wide_rare": [46, 42, 46, 60],
	"arcade/arc_wide_epic": [46, 42, 46, 60], "arcade/arc_wide_legend": [46, 42, 46, 60],
	"button_red": [30, 22, 30, 22], "panel_big": [42, 86, 42, 86], "panel_small": [30, 30, 30, 30],
}


# ИЗМЕНЕНО 28.12.2026 (задание 15): в реалистичном стиле у картинки может быть реалистичная пара <имя>_real.png —
#   тогда берём её (иконки событий, еды, патронов…). Так весь остальной код зовёт картинку по прежнему имени.
static func tex(name: String) -> Texture2D:
	return load(DIR + real_name(name) + ".png")


static func real_name(name: String) -> String:
	if not Style.TOY and ResourceLoader.exists(DIR + name + "_real.png"):
		return name + "_real"
	return name


# Стиль-картинка. pad — отступ содержимого от краёв (чтобы текст не налезал на рамку).
static func box(name: String, pad: Vector4 = Vector4(24, 16, 24, 16), modulate: Color = Color.WHITE) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = tex(name)
	if REGION.has(name):
		s.region_rect = REGION[name]
	var m: Array = MARGINS.get(name, [0, 0, 0, 0])
	s.texture_margin_left = m[0]
	s.texture_margin_top = m[1]
	s.texture_margin_right = m[2]
	s.texture_margin_bottom = m[3]
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	s.modulate_color = modulate
	return s


# КНОПКА. ИЗМЕНЕНО 25.12, 19:30 (задание 5): «пухлые» аркадные кнопки. Цвет — это сигнал игроку:
#   "main" — синяя (обычное действие), "green" — подтвердить, "red" — опасно/выход, "yellow" — награда.
#   Не хватает ресурсов (disabled) — серая.
# Нажатая кнопка — своя картинка: верх на 8 px ниже и почти без «подошвы», поэтому кажется, что она утонула.
#   Текст опускаем вместе с ней: у нажатой больше поле сверху и меньше снизу.
const BUTTONS := {"main": "blue", "green": "green", "red": "red", "yellow": "yellow"}

static func button(b: Button, kind: String = "main") -> void:
	if not Style.TOY:
		_button_real(b, kind)
		return
	var base: String = "arcade/arc_btn_" + BUTTONS.get(kind, "blue")
	var up := Vector4(26, 10, 26, 20)
	var down := Vector4(26, 15, 26, 15)
	b.add_theme_stylebox_override("normal", box(base, up))
	b.add_theme_stylebox_override("hover", box(base, up, Color(1.08, 1.08, 1.08)))
	b.add_theme_stylebox_override("pressed", box(base + "_pressed", down))
	b.add_theme_stylebox_override("disabled", box("arcade/arc_btn_grey", up, Color(0.8, 0.8, 0.8)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())   # рамку фокуса не рисуем — на телефоне не нужна
	# белый текст с тёмной обводкой читается на любом из цветов
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(0.92, 0.92, 0.92))
	b.add_theme_color_override("font_disabled_color", Color(0.75, 0.75, 0.78))
	b.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.12))
	b.add_theme_constant_override("outline_size", 8)


# ИЗМЕНЕНО 28.12.2026, 18:40 (Никита: «иконки остались игрушечные, интерфейс — единый»): в реалистичном стиле
#   кнопки — стальные плашки (button_main с жёлто-чёрной полосой, button_green / button_red с цветным кантом),
#   а не пухлые аркадные. Цвет по-прежнему сигнал: зелёная — подтвердить, красная — опасно, «награда» —
#   основная плашка с тёплым оттенком. Нажатая — та же плашка темнее и текст ниже на 3 px (кнопка «утонула»).
const REAL_BUTTONS := {"main": "button_main", "green": "button_green", "red": "button_red", "yellow": "button_main"}

static func _button_real(b: Button, kind: String) -> void:
	var base: String = REAL_BUTTONS.get(kind, "button_main")
	var tint := Color(1.15, 1.0, 0.7) if kind == "yellow" else Color.WHITE
	var up := Vector4(30, 10, 30, 12)
	var down := Vector4(30, 13, 30, 9)
	b.add_theme_stylebox_override("normal", box(base, up, tint))
	b.add_theme_stylebox_override("hover", box(base, up, tint * Color(1.1, 1.1, 1.1)))
	var pressed_name := "button_main_pressed" if base == "button_main" else base
	b.add_theme_stylebox_override("pressed", box(pressed_name, down, tint * Color(0.78, 0.78, 0.78)))
	b.add_theme_stylebox_override("disabled", box("button_main_disabled", up, Color(0.7, 0.7, 0.7)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var txt := Color(1.0, 0.9, 0.62) if kind == "yellow" else (Color(0.75, 1.0, 0.7) if kind == "green" else (Color(1.0, 0.78, 0.72) if kind == "red" else Color(0.95, 0.95, 0.92)))
	b.add_theme_color_override("font_color", txt)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", txt * Color(0.85, 0.85, 0.85))
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.6, 0.62))
	b.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.04))
	b.add_theme_constant_override("outline_size", 7)


# Кнопка-картинка без текста (шестерёнка, ×1/×2): одна картинка на все состояния, нажатие темнее
static func image_button(b: Button, name: String) -> void:
	var empty := Vector4.ZERO
	b.add_theme_stylebox_override("normal", box(name, empty))
	b.add_theme_stylebox_override("hover", box(name, empty, Color(1.12, 1.1, 1.05)))
	b.add_theme_stylebox_override("pressed", box(name, empty, Color(0.75, 0.72, 0.7)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("disabled", box(name, empty, Color(0.5, 0.5, 0.5)))


# ИЗМЕНЕНО 25.12, 19:30 (задание 5): окно — «аркадная» панель: тёмно-синяя, толстая обводка, 4 винта.
# Одна функция на ВСЕ окна игры (настройки, здания, итоги, подсказки) — поэтому они поменялись сразу все.
# big оставлен, чтобы не править десятки вызовов: у новой панели углы тонкие, она годится для любого размера.
# Нижняя панель боя с полосками (game.gd) берёт прежнюю стальную рамку сама: box("panel_big").
static func panel(_big: bool = true, pad: Vector4 = Vector4(44, 40, 44, 40)) -> StyleBoxTexture:
	# ИЗМЕНЕНО 28.12.2026, 18:40: реалистичный стиль — все окна в одной стальной рамке с заклёпками (panel_small:
	#   углы 30 px, годится и для маленьких табличек, и для больших окон — середина просто тянется ровным металлом)
	return box("arcade/arc_panel_dark" if Style.TOY else "panel_small", pad)


# ===============================================================
# ПОЛОСКА В РАМКЕ (HP стены, XP боя).
# Картинка рамки bar_frame (512×64): слева круглое гнездо для иконки (x 4…87), дальше «трубка»
# с ПРОЗРАЧНЫМ окошком (x 87…470, y 24…42) — сквозь него видна заливка. Справа колпачок.
# Как собираем (слои снизу вверх):
#   1) ProgressBar — ровно в окошке трубки: тёмная подложка + заливка-картинка (зелёная/бирюзовая);
#   2) NinePatchRect с рамкой — поверх; края 88 и 42 px не тянутся, трубка тянется по длине;
#   3) иконка в гнезде (башенка с сердцем / кристалл).
# Возвращаем {holder: что вставить в интерфейс, bar: сама полоска для value}.
# ===============================================================
# ИЗМЕНЕНО 25.12, 02:10 (Никита: «опыт и HP намного тоньше, иконки намного меньше»): k — масштаб полоски.
#   k = 1 — как было (высота 64 px); k = 0.6 — тонкая (38 px). Всё (рамка, окошко, заливка, иконка) лежит
#   внутри «content», который мы просто уменьшаем (Control.scale), а его ширину растягиваем на 1/k —
#   так полоска остаётся во всю ширину, но становится тоньше. icon_k — иконка ещё мельче.
static func framed_bar(fill: String, icon: String, k: float = 1.0, icon_k: float = 1.0) -> Dictionary:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 64 * k)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var content := Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.scale = Vector2(k, k)
	holder.add_child(content)
	holder.resized.connect(func(): content.size = holder.size / k)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.value = 100.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.offset_left = 86
	bar.offset_right = -40
	bar.offset_top = 23
	bar.offset_bottom = -21
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.04, 0.03)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", bar_fill(fill))
	content.add_child(bar)
	var frame := NinePatchRect.new()
	frame.texture = tex("bar_frame")
	frame.region_rect = Rect2(0, 0, 512, 64)
	frame.patch_margin_left = 88
	frame.patch_margin_right = 42
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(frame)
	var ic := TextureRect.new()
	ic.texture = tex(icon)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size = Vector2(58, 54) * icon_k
	ic.position = Vector2(16, 5) + (Vector2(58, 54) - ic.size) / 2.0   # меньше — но в центре гнезда
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(ic)
	return {"holder": holder, "bar": bar}


# Заливка полоски: картинка bar_fill_* (видимая часть x 88…468, y 14…33); концы по 10 px не тянутся.
# modulate — чтобы перекрасить (например, жёлтая при половине HP).
static func bar_fill(name: String, modulate: Color = Color.WHITE) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = tex(name)
	s.region_rect = Rect2(88, 14, 380, 20)
	s.texture_margin_left = 10
	s.texture_margin_right = 10
	s.modulate_color = modulate
	return s


# Маленькая полоска опыта профиля: рамка с тёмным жёлобом (profile_xp_bar_frame, фон)
# + бирюзовая заливка (profile_xp_bar_fill, видимая часть x 32…224, y 8…20).
# ИЗМЕНЕНО 29.12.2026 (Никита: «бар главного — зелёный, не надо: сделай синим, это глобальный уровень, не уровень боя»):
#   blue = true — синяя заливка (уровень игрока). Зелёные полоски остаются за боем (опыт боя, HP).
static func mini_bar(width: float, height: float = 22.0, blue: bool = false) -> Dictionary:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(width, height)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := NinePatchRect.new()
	frame.texture = tex("profile_xp_bar_frame")
	frame.patch_margin_left = 32
	frame.patch_margin_right = 32
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(frame)
	var k := height / 28.0                                # во сколько раз рамка меньше картинки по высоте
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.offset_left = 30
	bar.offset_right = -30
	bar.offset_top = 8 * k
	bar.offset_bottom = -8 * k
	bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	var fill := StyleBoxTexture.new()
	fill.texture = tex("profile_xp_bar_fill_blue" if blue else "profile_xp_bar_fill")
	fill.region_rect = Rect2(32, 8, 192, 12)
	fill.texture_margin_left = 6
	fill.texture_margin_right = 6
	bar.add_theme_stylebox_override("fill", fill)
	holder.add_child(bar)
	return {"holder": holder, "bar": bar}


# Переключатель (звук/музыка): вместо стандартных значков — латунные тумблеры toggle_on/off.
# Значки CheckButton рисуются в натуральную величину — поэтому заранее уменьшенные копии (*_sm).
static func toggle(cb: CheckButton, big: bool = false) -> void:   # ИЗМЕНЕНО 27.12.2026: big — крупные тумблеры 160×80 (настройки)
	cb.add_theme_icon_override("checked", tex("toggle_on" if big else "toggle_on_sm"))
	cb.add_theme_icon_override("unchecked", tex("toggle_off" if big else "toggle_off_sm"))
	cb.add_theme_color_override("font_color", TEXT)
	cb.add_theme_color_override("font_hover_color", TEXT)
	cb.add_theme_color_override("font_pressed_color", TEXT)
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		cb.add_theme_stylebox_override(state, StyleBoxEmpty.new())


# Аватар в латунном кольце. Кольцо profile_frame: внутренняя дыра радиусом ~79 из 128 —
# аватар (круг ~99 из 128) рисуем ПОД кольцом, чуть меньше, кольцо закрывает его край.
static func avatar(size: float) -> Control:
	var root := Control.new()
	root.custom_minimum_size = Vector2(size, size)
	root.size = Vector2(size, size)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := TextureRect.new()
	face.texture = tex("avatar_commander")
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_SCALE
	face.position = Vector2(size * 0.08, size * 0.08)
	face.size = Vector2(size * 0.84, size * 0.84)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(face)
	var ring := TextureRect.new()
	ring.texture = tex("profile_frame")
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_SCALE
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ring)
	return root



# ИЗМЕНЕНО (21.12.2026, 23:55): ИКОНКИ ChatGPT (assets/ui/icons, 128×128, рисунок по центру)
static func icon(name: String, size_px: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex("icons/" + name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size_px, size_px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# Иконка на кнопке (слева от текста или над ним), не больше max_w пикселей
static func button_icon(b: Button, name: String, max_w: int, on_top: bool = false) -> void:
	b.icon = tex("icons/" + name)
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", max_w)
	if on_top:
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP


# ИЗМЕНЕНО 23.12 00:50: иконки Last Wall от ChatGPT. Внутренние имена ресурсов пока старые
# (gold/wood/stone/metal), меняется только картинка: монеты → крышки, дерево → металлолом,
# камень → бетон, металл → топливо. Переименуем сами ресурсы, когда будем переделывать экономику.
const TOY_RES_ICONS := {"gold": "res_caps", "wood": "res_food", "stone": "res_ammo", "metal": "res_fuel", "steam": "res_power", "power": "res_power"}
# ИЗМЕНЕНО 28.12.2026: реалистичный стиль — реалистичная канистра топлива; еды и патронов в реалистичном виде пока нет
#   (нужен заказ ChatGPT) — остаются нынешние иконки.
const REAL_RES_ICONS := {"gold": "res_caps", "wood": "res_food_real", "stone": "res_ammo_real", "metal": "res_fuel_real", "steam": "res_power", "power": "res_power"}
static var RES_ICONS: Dictionary = TOY_RES_ICONS if Style.TOY else REAL_RES_ICONS   # ИЗМЕНЕНО 27.12.2026: еда, патроны, топливо (иконки ChatGPT, игрушечный стиль)
# ИЗМЕНЕНО 23.12 00:50: здания по concept.md — донжон → штаб, лесопилка → склад металлолома,
# литейная → мастерская, мастерская стен → стройдвор, рынок → торговый пост,
# каменоломня → бетонный завод, электростанция → генераторы.
# ИЗМЕНЕНО 24.12, 01:30: иконки зданий — вырезаны из концептов ChatGPT 36–49 (крупный вид 3-го уровня, фон убран)
# ИЗМЕНЕНО 25.12, 23:30: ровно 8 зданий — у каждого своя аркадная иконка bld3_* (задание 6, часть C)
const TOY_BUILDING_ICONS := {"boiler": "icon_bld_hq", "power": "icon_bld_power", "lab": "icon_bld_lab", "workshop": "icon_bld_workshop",
	"armory": "icon_bld_barracks", "sawmill": "icon_bld_storage", "radio": "icon_bld_radio", "market": "icon_bld_market",
	"farm": "icon_bld_farm", "gunworks": "icon_bld_ammo"}
# ИЗМЕНЕНО 28.12.2026: реалистичные иконки зданий (как было); у Фермы и Оружейного цеха реалистичных нет — нынешние
# ИЗМЕНЕНО 28.12.2026, 18:40 (Никита: «иконки остались игрушечные»): bld3_* — яркие мультяшные домики. Берём
#   реалистичные bld2_* (военные корпуса в мешках с песком). Ферма и Оружейный цех — реалистичные из задания 15.
const REAL_BUILDING_ICONS := {"boiler": "bld2_hq", "power": "bld2_generators", "lab": "bld2_lab", "workshop": "bld2_engineering",
	"armory": "bld2_armory", "sawmill": "bld2_scrapyard", "radio": "bld2_radio", "market": "bld2_tradepost",
	"farm": "bld3_farm", "gunworks": "bld3_ammo"}
static var BUILDING_ICONS: Dictionary = TOY_BUILDING_ICONS if Style.TOY else REAL_BUILDING_ICONS   # ИЗМЕНЕНО 27.12.2026: новые иконки зданий (ЗАДАНИЕ 11 ChatGPT, игрушечный стиль)   # ИЗМЕНЕНО 27.12.2026: временные иконки новых зданий до ЗАДАНИЯ 11
# ИЗМЕНЕНО 23.12 00:50: вкладка «замок» → база (контейнер с флагом), «казна» → склад (дверь контейнера)
# ИЗМЕНЕНО 26.12.2026, 15:08 (Никита: «вкладки унифицировать, взять самую сочную»): образец — «Вылазки». Четыре серые иконки заменены на
#   цветные аркадные, поэтому все пять теперь в одном стиле.
# ИЗМЕНЕНО 28.12.2026, 18:40: реалистичные иконки вкладок (tab_*: ящик крышек, каска, автомат, бункер); «Вылазки» —
#   пока реалистичная вышка-радар bld2_searchmast, настоящую иконку закажем у ChatGPT (задание 17).
const REAL_TAB_ICONS := {"shop": "tab_shop", "heroes": "tab_heroes", "battle": "tab_battle", "castle": "tab_base", "raids": "tab_raids"}   # ИЗМЕНЕНО 28.12.2026, 22:20: своя реалистичная иконка (задание 17)
const TOY_TAB_ICONS_OLD := {"shop": "bld3_trader", "heroes": "bld3_barracks", "battle": "tower_machinegun", "castle": "bld3_hq", "raids": "poi_factory"}   # ИЗМЕНЕНО 25.12, 23:30: склад → вылазки
static var TAB_ICONS: Dictionary = TOY_TAB_ICONS_OLD if Style.TOY else REAL_TAB_ICONS
