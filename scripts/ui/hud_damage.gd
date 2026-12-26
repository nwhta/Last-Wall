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
#
# ИЗМЕНЕНО 26.12.2026, 13:25 (Никита: «на панелях, кроме дырок, — вмятины, царапины, кровь, всё разное… нарисуй кодом»):
#   вместо кружков и линий кладём готовые картинки assets/ui/damage/*.png. Их форму посчитала программа: у вмятины настоящая
#   глубина, поэтому тень и блик лежат правильно. Каждый след своего размера, поворота и яркости — одинаковых не видно.
#   Почему картинки, а не рисование каждый раз: объём кружками не показать, а картинка на телефоне ещё и дешевле.
extends Control

var level := 0.0:
	set(v):
		level = clampf(v, 0.0, 1.0)
		_rebuild()

var _blood_tex: Array = []
# ВИДЫ СЛЕДОВ. const + preload: картинки загружаются один раз на всю игру, сколько бы панелей ни было
const DENTS := [preload("res://assets/ui/damage/dent_1.png"), preload("res://assets/ui/damage/dent_2.png"),
	preload("res://assets/ui/damage/dent_3.png"), preload("res://assets/ui/damage/dent_4.png")]
const SCRATCHES := [preload("res://assets/ui/damage/scratch_1.png"), preload("res://assets/ui/damage/scratch_2.png"),
	preload("res://assets/ui/damage/scratch_3.png"), preload("res://assets/ui/damage/scratch_4.png")]
const HOLES := [preload("res://assets/ui/damage/hole_1.png"), preload("res://assets/ui/damage/hole_2.png"), preload("res://assets/ui/damage/hole_3.png")]
const SMEARS := [preload("res://assets/ui/damage/smear_1.png"), preload("res://assets/ui/damage/smear_2.png")]


# ПОСТАВИТЬ СЛЕД: картинка tex с центром в c, шириной px точек, повёрнутая на rot радиан. alpha — насколько заметна.
#   draw_set_transform временно сдвигает и поворачивает «лист бумаги», а в конце мы возвращаем его на место.
func _stamp(ci: CanvasItem, tex: Texture2D, c: Vector2, px: float, rot: float, alpha: float = 1.0) -> void:
	ci.draw_set_transform(c, rot, Vector2.ONE)
	ci.draw_texture_rect(tex, Rect2(-px / 2.0, -px / 2.0, px, px), false, Color(1, 1, 1, alpha))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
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
	for i in int(round(k * 13.0)):
		var p0 := Vector2(rng.randf() * w, rng.randf_range(0.1, 0.9) * h)
		if _skip(p0):
			continue
		# размер от мелкой чиркнувшей до глубокой борозды во всю панель; под любым углом
		var px := rng.randf_range(60.0, 130.0) if rng.randf() < 0.35 else rng.randf_range(22.0, 60.0)
		_stamp(ci, SCRATCHES[rng.randi_range(0, 3)], p0, px, rng.randf() * TAU, rng.randf_range(0.45, 0.95))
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
		# ладонью мазнули — под любым углом; потёк — почти прямо: кровь течёт вниз
		var hand := rng.randf() < 0.4
		_stamp(ci, SMEARS[0 if hand else 1], c, r * rng.randf_range(4.0, 6.5), rng.randf() * TAU if hand else rng.randf_range(-0.12, 0.12), rng.randf_range(0.75, 1.0))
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


# ВМЯТИНА радиусом r. Поворачиваем лишь чуть-чуть (±0.35 рад): свет на всех панелях падает слева сверху, и у перевёрнутой
#   вмятины тень оказалась бы не с той стороны — она стала бы выглядеть шишкой.
func _dent(ci: CanvasItem, c: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	_stamp(ci, DENTS[rng.randi_range(0, 3)], c, r * 3.2, rng.randf_range(-0.35, 0.35), rng.randf_range(0.6, 0.95))


# ДЫРКА ОТ ПУЛИ калибром r (радиус чёрной середины). На картинке середина занимает лишь часть ширины, поэтому px больше r в 7–10 раз
func _hole(ci: CanvasItem, c: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	var i := rng.randi_range(0, 2)
	_stamp(ci, HOLES[i], c, r * [9.0, 6.5, 10.0][i], rng.randf_range(-0.5, 0.5))


func _skip(p: Vector2) -> bool:
	return avoid_center and p.x > size.x * 0.09 and p.x < size.x * 0.91   # ИЗМЕНЕНО 04:35: только самые края таблички
