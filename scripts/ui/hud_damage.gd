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
	# ИЗМЕНЕНО 24.12, 20:40 (Никита: «добавить царапин, потёртости»): сначала ПОТЁРТОСТИ — места, где краска
	#   стёрта до металла: облачко из десятков коротких светлых штрихов в одну сторону (как от наждака),
	#   очень прозрачных. Плюс у верхнего и нижнего края — износ кромки (рваная светлая полоска).
	for i in int(round(k * 6.0)) + 2:
		var sc := Vector2(rng.randf() * w, rng.randf_range(0.15, 0.85) * h)
		if _skip(sc):
			continue
		var rad := rng.randf_range(10.0, 26.0)
		var dir := Vector2.from_angle(rng.randf_range(-0.5, 0.5) + (PI / 2.0 if rng.randf() < 0.3 else 0.0))
		for j in rng.randi_range(25, 50):
			var q := sc + Vector2(rng.randf_range(-rad, rad), rng.randf_range(-rad, rad) * 0.5)
			var l := rng.randf_range(2.0, 8.0)
			ci.draw_line(q, q + dir * l, Color(0.85, 0.83, 0.76, rng.randf_range(0.05, 0.14)), 1.0, true)
	if not avoid_center:
		for edge_y in [1.5, h - 1.5]:
			var x := 0.0
			while x < w:
				var seg := rng.randf_range(6.0, 40.0)
				if rng.randf() < 0.45:
					ci.draw_line(Vector2(x, edge_y), Vector2(x + seg, edge_y + rng.randf_range(-0.8, 0.8)), Color(0.8, 0.78, 0.7, rng.randf_range(0.12, 0.3)), rng.randf_range(1.0, 2.2))
				x += seg + rng.randf_range(4.0, 30.0)
	# ИЗМЕНЕНО 24.12, 20:40: ЦАРАПИН больше (14 → 22 при максимуме) + мелкие «волосяные» (тонкие и короткие)
	for i in int(round(k * 16.0)):
		var hp0 := Vector2(rng.randf() * w, rng.randf_range(0.1, 0.9) * h)
		if _skip(hp0):
			continue
		var ha := rng.randf_range(-PI, PI)
		ci.draw_line(hp0, hp0 + Vector2.from_angle(ha) * rng.randf_range(5.0, 22.0), Color(0.86, 0.84, 0.78, 0.22), 0.8, true)
	for i in int(round(k * 22.0)):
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
	# 3. ИЗМЕНЕНО 24.12, 20:40 (Никита: «пули не вместе, а по 2–3 максимум, рандомно; кое-где от них вмятины,
	#   они все одинаковые; вмятины в случайных местах, но не много; царапины, потёртости»).
	#   Было: две длинные «очереди» одинаковых дырок. Стало: ГРУППЫ по 1–3 попадания в случайных местах
	#   (внутри группы дырки рядом, в 6–16 px), и каждое попадание своё:
	#     — пробитие (дырка с рваным ободком) разного калибра;
	#     — рикошет/непробитие: только ВМЯТИНА — металл вдавлен, без дырки;
	#     — пробитие + вмятина вокруг (металл вогнут вокруг дырки).
	var groups := int(round(k * 6.0)) + 1
	for g in groups:
		var gc := Vector2(rng.randf() * w, rng.randf_range(0.15, 0.85) * h)
		var n := rng.randi_range(1, 3)
		for i in n:
			var c := gc + Vector2(rng.randf_range(-16, 16), rng.randf_range(-7, 7)) * (0.0 if i == 0 else 1.0)
			if _skip(c):
				continue
			var roll := rng.randf()
			var cal := rng.randf_range(2.6, 4.8) * (0.85 if avoid_center else 1.0)
			if roll < 0.25:
				_dent(ci, c, cal * rng.randf_range(1.6, 2.4), rng)
			elif roll < 0.55:
				_dent(ci, c, cal * 2.6, rng)
				_hole(ci, c, cal, rng)
			else:
				_hole(ci, c, cal, rng)
	# 4. отдельные ВМЯТИНЫ (удары, камни) — немного: 1…4
	for i in rng.randi_range(1, 1 + int(k * 3.0)):
		var c := Vector2(rng.randf() * w, rng.randf_range(0.2, 0.8) * h)
		if not _skip(c):
			_dent(ci, c, rng.randf_range(7.0, 14.0), rng)


# ВМЯТИНА: металл вдавлен. Свет на панели «сверху-слева», поэтому у вогнутой ямки ВЕРХНИЙ-ЛЕВЫЙ край
#   в тени (тёмный полумесяц), а НИЖНИЙ-ПРАВЫЙ — освещён (светлый). Рисуем стопкой полупрозрачных кругов
#   со сдвигом — получается мягкий объём без картинки. Сама ямка чуть темнее панели.
func _dent(ci: CanvasItem, c: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	var sq := Vector2(1.0, rng.randf_range(0.7, 1.0))          # чуть сплюснута — ямки разные
	var rot := rng.randf_range(-0.4, 0.4)
	for i in 4:
		var t := float(i) / 3.0
		ci.draw_set_transform(c, rot, sq)
		ci.draw_circle(Vector2(r * 0.18, r * 0.18) * (1.0 - t), r * (1.0 - t * 0.35), Color(0.85, 0.82, 0.75, 0.11))   # блик снизу-справа
		ci.draw_circle(Vector2(-r * 0.2, -r * 0.2) * (1.0 - t), r * (0.85 - t * 0.3), Color(0, 0, 0, 0.2))           # тень сверху-слева
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	ci.draw_arc(c, r * 0.95, PI * 0.15, PI * 0.85, 10, Color(0.9, 0.88, 0.8, 0.25), 1.0, true)   # светлая кромка снизу


# ДЫРКА ОТ ПУЛИ: каждая чуть разная — калибр, форма ободка (неровный многоугольник «лепестками»
#   вывернутого металла), число и длина трещин 2–5, иногда след копоти/ржавчины вокруг.
func _hole(ci: CanvasItem, c: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	if rng.randf() < 0.4:
		ci.draw_circle(c, r * 2.4, Color(0.12, 0.08, 0.05, 0.18))   # копоть/ржавчина вокруг
	# ИЗМЕНЕНО 21:35: ободок и дырку рисуем кругами (многоугольники с «лепестками» иногда не триангулировались)
	ci.draw_circle(c, r + 1.8, Color(0.72, 0.7, 0.64, 0.7))          # вывернутый светлый металл
	for i in rng.randi_range(4, 7):                                  # неровные «лепестки» по краю
		var a := rng.randf() * TAU
		ci.draw_circle(c + Vector2(cos(a), sin(a)) * (r + 1.2), rng.randf_range(1.0, 2.0), Color(0.75, 0.73, 0.67, 0.7))
	ci.draw_circle(c, r, Color(0.02, 0.02, 0.02, 0.96))
	ci.draw_circle(c + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6)), r * 0.85, Color(0, 0, 0, 1))
	for s in rng.randi_range(2, 5):
		var a := rng.randf() * TAU
		var r0 := r + 1.5
		var l := rng.randf_range(4.0, 12.0)
		var mid := c + Vector2(cos(a), sin(a)) * (r0 + l * 0.5) + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
		ci.draw_polyline(PackedVector2Array([c + Vector2(cos(a), sin(a)) * r0, mid, c + Vector2(cos(a), sin(a)) * (r0 + l)]), Color(0.05, 0.05, 0.05, 0.55), 1.0, true)



func _skip(p: Vector2) -> bool:
	return avoid_center and p.x > size.x * 0.09 and p.x < size.x * 0.91   # ИЗМЕНЕНО 04:35: только самые края таблички
