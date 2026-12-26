# ИЗМЕНЕНО 25.12, 11:35 — НОВЫЙ ФАЙЛ. Этап 1 «сок» (game juice): игра отвечает на каждое действие.
# Здесь собраны маленькие эффекты, которые зовут game.gd и loading.gd:
#   install_buttons(tree) — ВСЕ кнопки игры пружинят при нажатии;
#   fly_orbs(...)         — шарики опыта летят из убитого зомби в полоску опыта;
#   pop_label(...)        — надпись «выпрыгивает» (большая → нормальная) и исчезает: серия «×12», «ВОЛНА ОТБИТА!».
# Все функции static: объект Juice не нужен, вызываем Juice.fly_orbs(...) откуда угодно.
# Когда ChatGPT пришлёт картинки (задание 5, часть C), круги шариков заменим на arc_xp_orb.png.
extends RefCounted

const Effects = preload("res://scripts/td/effects.gd")


# --- ПРУЖИНЯЩИЕ КНОПКИ -------------------------------------------------------------------
# SceneTree присылает сигнал node_added про КАЖДЫЙ новый узел. Ловим кнопки и вешаем на них
# анимацию. Так не нужно трогать сотню мест в коде, где создаются кнопки.
static func install_buttons(tree: SceneTree) -> void:
	if tree.has_meta("juice_buttons"):          # уже подключено — второй раз не надо
		return
	tree.set_meta("juice_buttons", true)
	tree.node_added.connect(_on_node_added)


static func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("juice"):
		n.set_meta("juice", true)
		n.button_down.connect(_squish.bind(n, 0.9, 0.06))     # нажал — сжалась до 90 %
		n.button_up.connect(_bounce.bind(n))                   # отпустил — отскок


# Масштаб считается от pivot_offset. Ставим его в центр кнопки, иначе кнопка
# «сжимается» к левому верхнему углу.
static func _squish(b: Control, k: float, t: float) -> void:
	Effects.play_sound("ui_click")             # ИЗМЕНЕНО 25.12, 19:30: у каждой кнопки игры — мягкий «тук»
	if not is_instance_valid(b) or not b.is_inside_tree():
		return
	b.pivot_offset = b.size * 0.5
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2(k, k), t)


# Отскок: 90 % → 106 % → 100 %. TRANS_BACK делает лёгкий «перелёт» — это и даёт пружину.
static func _bounce(b: Control) -> void:
	if not is_instance_valid(b) or not b.is_inside_tree():
		return
	b.pivot_offset = b.size * 0.5
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2(1.06, 1.06), 0.08)
	tw.tween_property(b, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- ШАРИКИ ОПЫТА -------------------------------------------------------------------------
# from — точка на экране (где умер зомби), target — полоска опыта.
# Каждый шарик сначала «выпрыгивает» в случайную сторону, потом летит по дуге к полоске.
# Дугу даёт кривая Безье из 3 точек: старт → контрольная точка (в стороне) → цель.
# on_arrive вызывается, когда долетел первый шарик (полоска «глотает» опыт).
static func fly_orbs(layer: Node, from: Vector2, target: Control, count: int, on_arrive: Callable = Callable()) -> void:
	if not is_instance_valid(target):
		return
	var to := target.get_global_rect().get_center()
	for i in count:
		var orb := _Orb.new()
		orb.size_px = randf_range(9.0, 14.0) * (1.4 if count > 4 else 1.0)
		layer.add_child(orb)
		var burst := from + Vector2.from_angle(randf() * TAU) * randf_range(30.0, 70.0)
		var ctrl := burst.lerp(to, 0.5) + Vector2(randf_range(-160, 160), randf_range(-220, -80))
		orb.position = from
		var tw := orb.create_tween()
		# 1) выпрыгнул из тела (0.18 с)
		tw.tween_property(orb, "position", burst, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		# 2) пауза-разброс, чтобы шарики летели «ручейком», а не кучей
		tw.tween_interval(0.04 * i)
		# 3) полёт по дуге: tween_method вызывает функцию с t от 0 до 1, а мы считаем точку на кривой
		tw.tween_method(func(t: float): orb.position = _bezier(burst, ctrl, to, t), 0.0, 1.0, 0.55) \
			.set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
		if i == 0 and on_arrive.is_valid():
			tw.tween_callback(on_arrive)
		tw.tween_callback(orb.queue_free)


# Квадратичная кривая Безье: точка на дуге между a и c, «притянутая» к b.
static func _bezier(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


# Сам шарик. ИЗМЕНЕНО 25.12, 19:30: картинка ChatGPT вместо кругов. Большой (с золотым кольцом) — за крепких зомби.
class _Orb extends Sprite2D:
	var size_px := 11.0
	func _ready() -> void:
		z_index = 50
		var big := size_px > 14.0
		texture = load("res://assets/ui/arcade/arc_xp_orb%s.png" % ("_big" if big else ""))
		scale = Vector2.ONE * size_px * 3.2 / texture.get_width()   # size_px — «радиус», картинка со свечением шире


# --- ВЫПРЫГИВАЮЩАЯ НАДПИСЬ ----------------------------------------------------------------
# Надпись появляется в 1.8 раза больше, «падает» до нормального размера с отскоком,
# ИЗМЕНЕНО 25.12, 19:30: plate — картинка-плашка под словами (например, «arc_wave_banner»), plate_size — её размер.
#   Плашка — ребёнок надписи, рисуется позади неё, поэтому прыгает и тает вместе с текстом.
# держится hold секунд и тает. Возвращает Label, чтобы можно было обновлять текст (серия).
static func pop_label(layer: Node, text: String, font_size: int, color: Color, y_frac: float, hold := 0.8, plate := "", plate_size := Vector2.ZERO) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02))
	l.add_theme_constant_override("outline_size", maxi(8, font_size / 6))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(l)
	var vp := l.get_viewport_rect().size
	l.size = Vector2(vp.x, font_size * 1.5)
	l.position = Vector2(0, vp.y * y_frac - l.size.y * 0.5)
	l.pivot_offset = l.size * 0.5
	if plate != "":
		var pic := TextureRect.new()
		pic.texture = load("res://assets/ui/arcade/%s.png" % plate)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.show_behind_parent = true
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_child(pic)
		pic.size = plate_size
		pic.position = (l.size - plate_size) * 0.5
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	punch(l)
	var tw := l.create_tween()
	tw.tween_interval(0.25 + hold)
	tw.tween_property(l, "modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)
	return l


# «Удар»: увеличить и с отскоком вернуть к 1. Используем и для обновления счётчика серии.
static func punch(c: CanvasItem, k := 1.8) -> void:
	c.scale = Vector2(k, k)
	c.create_tween().tween_property(c, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
