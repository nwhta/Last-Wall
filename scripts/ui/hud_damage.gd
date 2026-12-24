# hud_damage.gd — ИЗМЕНЕНО 24.12.2026, 02:50 (Никита: «при высокой угрозе по всей верхней панели — царапины,
#   наляпанная кровь, дырки от пуль»).
# Прозрачный слой ПОВЕРХ верхней панели. Рисует сам себя (_draw) — без картинок:
#   • ЦАРАПИНЫ — следы когтей: 3 параллельные светлые полоски под случайным углом;
#   • КРОВЬ — тёмно-красная клякса: большое пятно + брызги вокруг + 1–2 потёка вниз;
#   • ДЫРКИ ОТ ПУЛЬ — тёмный кружок, светлый ободок «вывернутого металла», 4 короткие трещины.
# level 0…1 решает, СКОЛЬКО всего (game.gd: больше из «угроза» и «доля пройденных волн»).
#   ИЗМЕНЕНО 03:20: даже при 0 — немного следов (панель старая, побитая); к 1 — живого места нет.
#   Раскладка НЕсимметричная: случайные точки по всей ширине, кровь больше справа (rng), дырки — очередью.
# Если позже ChatGPT нарисует настоящие картинки (assets/ui/damage/blood_1.png …) — они рисуются вместо кругов.
# Раскладка случайная, но ПОСТОЯННАЯ (seed): от кадра к кадру пятна не прыгают.
extends Control

var level := 0.0:
	set(v):
		level = clampf(v, 0.0, 1.0)
		_rebuild()

var _blood_tex: Array = []
# ИЗМЕНЕНО 24.12, 04:20 (Никита: «в бою наверху — рандомно кровь и дырки»): раскладка своя в КАЖДОМ бою
#   (seed выбирается случайно при создании), но внутри боя не прыгает.
var seed_value := 0
var avoid_center := false   # для табличек: следы только по краям — надпись в середине всегда читается


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if seed_value == 0:
		seed_value = randi()
	for k in range(1, 5):
		var p := "res://assets/ui/damage/blood_%d.png" % k
		if ResourceLoader.exists(p):
			_blood_tex.append(load(p))
	resized.connect(_rebuild)
	_rebuild.call_deferred()


# ИЗМЕНЕНО 24.12, 06:05 (оптимизация: «ужать»): раньше следы рисовались КАЖДЫЙ кадр сотнями отдельных
#   кружков и линий — ~300 команд отрисовки только на верхнюю панель. Теперь они рисуются ОДИН раз
#   в маленький скрытый экран (SubViewport, режим UPDATE_ONCE), а на панели показывается готовая
#   картинка — 1 команда. Перерисовка — только когда меняется уровень или размер панели.
var _vp: SubViewport
var _painter: Control


func _rebuild() -> void:
	if not is_inside_tree() or size.x < 2.0 or size.y < 2.0:
		return
	if _vp == null:
		_vp = SubViewport.new()
		_vp.transparent_bg = true
		_vp.disable_3d = true
		add_child(_vp)
		_painter = Control.new()
		_painter.draw.connect(func(): _paint(_painter, _painter.size))
		_vp.add_child(_painter)
	_vp.size = Vector2i(int(size.x), int(size.y))
	_painter.size = size
	_painter.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func _draw() -> void:
	if _vp:
		draw_texture(_vp.get_texture(), Vector2.ZERO)


func _paint(ci: CanvasItem, size: Vector2) -> void:
	# ИЗМЕНЕНО 24.12, 03:20 (Никита: «сделать это сразу — где-то дырки, где-то царапины, несимметрично»):
	#   панель побита С САМОГО НАЧАЛА (k = 0.3 — пара дырок и царапин), дальше растёт до 1.
	var k := lerpf(0.3, 1.0, level)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var w := size.x
	var h := size.y
	# 1. царапины
	# ИЗМЕНЕНО 24.12, 05:15 (Никита: «царапины где-то кривые, где-то прямые, где-то под 90°, длинные и короткие»):
	#   каждая царапина — ломаная из шагов по 4 px. Вид выбирается случайно:
	#     прямая (угол не меняется), кривая (угол плавно «гуляет»), с изломом 90° посередине;
	#   длина 12–110 px, когтей 1–3 (параллельно, со сдвигом), толщина у каждой своя.
	for i in int(round(k * 14.0)):
		var p0 := Vector2(rng.randf() * w, rng.randf_range(0.1, 0.9) * h)
		if _skip(p0):
			continue
		var kind := rng.randi_range(0, 2)
		var len := rng.randf_range(12.0, 110.0) if rng.randf() < 0.6 else rng.randf_range(12.0, 35.0)
		var ang := rng.randf_range(-PI, PI)
		var bend := rng.randf_range(-0.12, 0.12)
		var claws := rng.randi_range(1, 3)
		var width := rng.randf_range(1.0, 2.2)
		for cidx in claws:
			var pts := PackedVector2Array()
			var a := ang
			var nrm := Vector2(-sin(ang), cos(ang))
			var p := p0 + nrm * cidx * rng.randf_range(4.0, 7.0)
			var steps := int(len / 4.0)
			for st in steps:
				pts.append(p)
				if kind == 1:
					a += bend + rng.randf_range(-0.05, 0.05)       # кривая
				elif kind == 2 and st == steps / 2:
					a += PI / 2.0 * (1.0 if bend > 0.0 else -1.0)   # излом под прямым углом
				p += Vector2(cos(a), sin(a)) * 4.0
			if pts.size() >= 2:
				ci.draw_polyline(pts, Color(0.82, 0.8, 0.74, 0.45), width, true)
				var shade := PackedVector2Array()
				for q in pts:
					shade.append(q + Vector2(0.8, 1.0))
				ci.draw_polyline(shade, Color(0, 0, 0, 0.35), 1.0, true)
	# 2. кровь
	for i in int(round(k * 6.0)):
		var c := Vector2(rng.randf() * w, rng.randf_range(0.1, 0.7) * h)
		var r := rng.randf_range(6.0, 13.0)
		if avoid_center or _skip(c):
			continue                                     # ИЗМЕНЕНО 04:35: на табличках крови нет — только царапины и дырки
		if not _blood_tex.is_empty():
			var t: Texture2D = _blood_tex[i % _blood_tex.size()]
			ci.draw_texture_rect(t, Rect2(c - Vector2(r, r) * 2.5, Vector2(r, r) * 5.0), false)
			continue
		var red := Color(0.3, 0.02, 0.05, 0.9)   # ИЗМЕНЕНО 03:58 (Никита: «чуть более бордовая»): было (0.42, 0.02, 0.02)
		ci.draw_circle(c, r, red)
		for s in rng.randi_range(5, 9):
			var a := rng.randf() * TAU
			var d := r + rng.randf_range(2.0, 14.0)
			ci.draw_circle(c + Vector2(cos(a), sin(a)) * d, rng.randf_range(1.2, 3.5), red)
		for s in rng.randi_range(1, 2):                  # потёки вниз
			var x := c.x + rng.randf_range(-r * 0.6, r * 0.6)
			var dl := rng.randf_range(8.0, 22.0)
			ci.draw_line(Vector2(x, c.y), Vector2(x, c.y + dl), red, rng.randf_range(2.0, 3.5), true)
			ci.draw_circle(Vector2(x, c.y + dl), 2.4, red)
		ci.draw_circle(c + Vector2(-r * 0.3, -r * 0.3), r * 0.3, Color(0.5, 0.08, 0.12, 0.35))   # блик — «мокрая»
	# 3. дырки от пуль
	# ИЗМЕНЕНО 24.12, 03:58 (Никита: «больше дырок — с этой стороны и с той, и выше текста»):
	#   одиночные дырки по ВСЕЙ панели (слева, справа, над табличками) + две «очереди» цепочкой.
	var holes: Array = []
	for i in int(round(k * 10.0)) + 2:
		holes.append(Vector2(rng.randf() * w, rng.randf_range(0.1, 0.9) * h))
	for b in 2:
		var start := Vector2(rng.randf_range(0.1, 0.85) * w, rng.randf_range(0.15, 0.5) * h)
		var step := Vector2(rng.randf_range(9.0, 15.0), rng.randf_range(-3.0, 6.0))
		for i in int(round(k * 4.0)) + 1:
			holes.append(start + step * i + Vector2(rng.randf_range(-2, 2), rng.randf_range(-2, 2)))
	for c in holes:
		if _skip(c):
			continue
		var hr := 3.6 if avoid_center else 4.2       # ИЗМЕНЕНО 04:35: дырки чуть мельче
		ci.draw_circle(c, hr + 1.8, Color(0.7, 0.68, 0.62, 0.7))   # вывернутый металл
		ci.draw_circle(c, hr, Color(0.02, 0.02, 0.02, 0.95))
		for s in 4:
			var a := rng.randf() * TAU
			ci.draw_line(c + Vector2(cos(a), sin(a)) * 6.0, c + Vector2(cos(a), sin(a)) * rng.randf_range(10.0, 16.0), Color(0.05, 0.05, 0.05, 0.6), 1.2, true)



func _skip(p: Vector2) -> bool:
	return avoid_center and p.x > size.x * 0.09 and p.x < size.x * 0.91   # ИЗМЕНЕНО 04:35: только самые края таблички
