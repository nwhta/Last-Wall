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
# ИЗМЕНЕНО 28.12.2026, 20:35 (Никита: «на верхний HUD — царапины, вмятины, кровь, удары»): следы когтей (картинки 512×256 —
#   не квадратные, поэтому рисуем их своей функцией _stamp_wide, чтобы не сплющить)
const CLAWS := [preload("res://assets/ui/damage/claw_1.png"), preload("res://assets/ui/damage/claw_2.png"), preload("res://assets/ui/damage/claw_3.png")]


# ПОСТАВИТЬ СЛЕД: картинка tex с центром в c, шириной px точек, повёрнутая на rot радиан. alpha — насколько заметна.
#   draw_set_transform временно сдвигает и поворачивает «лист бумаги», а в конце мы возвращаем его на место.
func _stamp(ci: CanvasItem, tex: Texture2D, c: Vector2, px: float, rot: float, alpha: float = 1.0) -> void:
	ci.draw_set_transform(c, rot, Vector2.ONE)
	ci.draw_texture_rect(tex, Rect2(-px / 2.0, -px / 2.0, px, px), false, Color(1, 1, 1, alpha))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
# Как _stamp, но для НЕквадратной картинки: ширина px, высота — по пропорциям картинки (без растяжения).
#   tint — подкрашивание (когти на картинке светлые, на тёмном металле их чуть приглушаем).
func _stamp_wide(ci: CanvasItem, tex: Texture2D, c: Vector2, px: float, rot: float, tint: Color) -> void:
	var sz := Vector2(px, px * tex.get_height() / float(tex.get_width()))
	ci.draw_set_transform(c, rot, Vector2.ONE)
	ci.draw_texture_rect(tex, Rect2(-sz / 2.0, sz), false, tint)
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
	var k := lerpf(0.7, 1.0, level)   # ИЗМЕНЕНО 28.12.2026, 20:35 (Никита: «следов на HUD не видно»): с самого начала заметно (было 0.3)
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
	# ИЗМЕНЕНО 29.12.2026 (Никита: «ещё царапины — HUD может быть с царапинами, потёртостями»): потёртостей больше
	#   (было 6·k + 2 → стало 10·k + 5) и они заметнее (прозрачность 0.05–0.14 → 0.09–0.24)
	for i in int(round(k * 10.0)) + 5:
		var sc := Vector2(rng.randf() * w, rng.randf_range(0.15, 0.85) * h)
		if _skip(sc):
			continue
		var rad := rng.randf_range(10.0, 26.0)
		var dir := Vector2.from_angle(rng.randf_range(-0.5, 0.5) + (PI / 2.0 if rng.randf() < 0.3 else 0.0))
		for j in rng.randi_range(25, 50):
			var q := sc + Vector2(rng.randf_range(-rad, rad), rng.randf_range(-rad, rad) * 0.5)
			var l := rng.randf_range(2.0, 8.0)
			ci.draw_line(q, q + dir * l, Color(0.85, 0.83, 0.76, rng.randf_range(0.09, 0.24)), 1.0, true)
	if not avoid_center:
		for edge_y in [1.5, h - 1.5]:
			var x := 0.0
			while x < w:
				var seg := rng.randf_range(6.0, 40.0)
				if rng.randf() < 0.45:
					ci.draw_line(Vector2(x, edge_y), Vector2(x + seg, edge_y + rng.randf_range(-0.8, 0.8)), Color(0.8, 0.78, 0.7, rng.randf_range(0.12, 0.3)), rng.randf_range(1.0, 2.2))
				x += seg + rng.randf_range(4.0, 30.0)
	# ИЗМЕНЕНО 24.12, 20:40: ЦАРАПИН больше (14 → 22 при максимуме) + мелкие «волосяные» (тонкие и короткие)
	for i in int(round(k * 20.0)):   # ИЗМЕНЕНО 29.12.2026: «волосяных» царапин 28 → 20 (зато добавились копоть и ржавчина)
		var hp0 := Vector2(rng.randf() * w, rng.randf_range(0.1, 0.9) * h)
		if _skip(hp0):
			continue
		var ha := rng.randf_range(-PI, PI)
		ci.draw_line(hp0, hp0 + Vector2.from_angle(ha) * rng.randf_range(5.0, 22.0), Color(0.86, 0.84, 0.78, 0.22), 0.8, true)
	for i in int(round(k * 20.0)):   # ИЗМЕНЕНО 29.12.2026: картинок-царапин 13 → 20
		var p0 := Vector2(rng.randf() * w, rng.randf_range(0.1, 0.9) * h)
		if _skip(p0):
			continue
		# размер от мелкой чиркнувшей до глубокой борозды во всю панель; под любым углом
		var px := rng.randf_range(60.0, 130.0) if rng.randf() < 0.35 else rng.randf_range(22.0, 60.0)
		if _skip(p0, px * 0.45):                   # крупная царапина не должна краем лечь на иконку
			continue
		_stamp(ci, SCRATCHES[rng.randi_range(0, 3)], p0, px, rng.randf() * TAU, rng.randf_range(0.45, 0.95))
	# 2. КРОВЬ. ИЗМЕНЕНО 28.12.2026, 18:45 (Никита: «кровь разная: полоса, когда рукой провели вниз; выстрелили — вмятина —
	#   капнула кровь; отдельные выстрелы не по порядку и не рядом»). Раньше при наличии картинок крови рисовались только
	#   кляксы blood_*, а мазок ладонью (smear_1) не появлялся никогда. Теперь каждое пятно — один из видов:
	#     • клякса (blood_1 / blood_3 — у третьей потёки вниз);
	#     • МАЗОК ЛАДОНЬЮ ВНИЗ — smear_1 повёрнут так, что следы пальцев идут сверху вниз;
	#     • полоса-протёк — blood_2, тоже вниз;
	#     • брызги (blood_4) под любым углом.
	for i in int(round(k * 6.0)):
		var c := Vector2(rng.randf() * w, rng.randf_range(0.1, 0.7) * h)
		if avoid_center or _skip(c):
			continue                                     # на табличках крови нет — только царапины и дырки
		var r := rng.randf_range(8.0, 16.0)   # ИЗМЕНЕНО 28.12.2026, 20:35: пятна крупнее (было 6–13)
		if _skip(c, r * 1.6):
			continue
		var kind := rng.randf()
		if _blood_tex.size() < 4 or kind < 0.25:
			# ладонью мазнули вниз: на картинке пальцы идут вправо → поворот на +90° (±0.25) ставит их вниз
			_stamp(ci, SMEARS[0], c, r * rng.randf_range(5.0, 7.0), PI / 2.0 + rng.randf_range(-0.25, 0.25), rng.randf_range(0.8, 1.0))
		elif kind < 0.45:
			# протёк-полоса: у blood_2 хвост уходит вправо → поворот на +90° направляет его вниз
			_stamp(ci, _blood_tex[1], c, r * rng.randf_range(4.5, 6.0), PI / 2.0 + rng.randf_range(-0.2, 0.2), rng.randf_range(0.8, 1.0))
		elif kind < 0.75:
			# клякса; у blood_3 потёки — поворачиваем совсем чуть-чуть, кровь течёт вниз
			var t: Texture2D = _blood_tex[0 if rng.randf() < 0.5 else 2]
			_stamp(ci, t, c, r * rng.randf_range(4.0, 5.5), rng.randf_range(-0.15, 0.15), rng.randf_range(0.85, 1.0))
		else:
			_stamp(ci, _blood_tex[3], c, r * rng.randf_range(5.0, 7.0), rng.randf() * TAU, rng.randf_range(0.7, 0.95))
	# 3. ВЫСТРЕЛЫ. ИЗМЕНЕНО 28.12.2026, 18:45: попадания стоят ВРОЗЬ — каждое следующее не ближе 34 px к прошлым
	#   (до 12 попыток найти место). Изредка — пара рядом. Каждое попадание своё:
	#     — пробитие (дырка с рваным ободком) разного калибра;
	#     — рикошет: только вмятина;
	#     — пробитие + вмятина вокруг;
	#     — «история»: пробитие, вокруг вмятина, и из дырки ВНИЗ капнула кровь (smear_2 — потёки).
	var shots: Array[Vector2] = []
	var n_shots := int(round(k * 6.0)) + 2   # ИЗМЕНЕНО 29.12.2026 (Никита: «но чтобы их не было слишком много»): было k·9 + 2
	for g in n_shots:
		var c := Vector2.ZERO
		var found := false
		for attempt in 12:
			c = Vector2(rng.randf() * w, rng.randf_range(0.1, 0.9) * h)
			if _skip(c, 13.0):                     # сама дырка; вмятина вокруг может чуть заходить в стороны
				continue
			var near := false
			for q in shots:
				if q.distance_to(c) < 34.0:
					near = true
					break
			if not near:
				found = true
				break
		if not found:
			continue
		shots.append(c)
		var cal := rng.randf_range(3.4, 6.0) * (0.85 if avoid_center else 1.0)   # ИЗМЕНЕНО 28.12.2026, 20:35: дырки крупнее (было 2.6–4.8)
		var roll := rng.randf()
		if roll < 0.2:
			_dent(ci, c, cal * rng.randf_range(1.6, 2.4), rng)
		elif roll < 0.42:
			_dent(ci, c, cal * 2.6, rng)
			_hole(ci, c, cal, rng)
		elif roll < 0.58 and not avoid_center and not _skip(c + Vector2(0, cal * 5.0), 6.0):   # потёк вниз — только если внизу свободно
			_dent(ci, c, cal * 2.4, rng)
			_hole(ci, c, cal, rng)
			# капля под дыркой: верх потёка — у края дырки, течёт вниз
			var drip := cal * rng.randf_range(4.5, 6.0)
			_stamp(ci, SMEARS[1], c + Vector2(rng.randf_range(-1.5, 1.5), drip * 0.42), drip, rng.randf_range(-0.08, 0.08), rng.randf_range(0.8, 1.0))
		else:
			_hole(ci, c, cal, rng)
		if rng.randf() < 0.12:                           # изредка второе попадание рядом (очередь из двух)
			var c2 := c + Vector2(rng.randf_range(9.0, 16.0) * (1 if rng.randf() < 0.5 else -1), rng.randf_range(-6, 6))
			if not _skip(c2):
				_hole(ci, c2, cal * rng.randf_range(0.85, 1.1), rng)
	# 3б. УДАРЫ КОГТЕЙ — 1–2 следа (на табличках — нет): три глубокие борозды под случайным углом
	if not avoid_center:
		for i in rng.randi_range(1, 2):
			var cc := Vector2(rng.randf() * w, rng.randf_range(0.3, 0.7) * h)
			var cl := rng.randf_range(90.0, 140.0)
			if _skip(cc, cl * 0.45):
				continue
			_stamp_wide(ci, CLAWS[rng.randi_range(0, 2)], cc, cl, rng.randf_range(-0.6, 0.6),
				Color(0.78, 0.78, 0.8, rng.randf_range(0.55, 0.8)))
	# 4. отдельные ВМЯТИНЫ (удары, камни) — немного: 1…4
	for i in rng.randi_range(1, 1 + int(k * 3.0)):
		var c := Vector2(rng.randf() * w, rng.randf_range(0.2, 0.8) * h)
		if not _skip(c, 16.0):
			_dent(ci, c, rng.randf_range(9.0, 17.0), rng)   # ИЗМЕНЕНО 28.12.2026, 20:35: крупнее (было 7–14)
	# 5. РАЗНООБРАЗИЕ (ИЗМЕНЕНО 29.12.2026; Никита: «разнообразить царапины, вмятины, пули, кровь — но не слишком много»):
	#   копоть — тёмное размытое пятно, будто рядом рвануло (1–2); ржавый потёк — рыжая полоска вниз от «заклёпки» (1–3).
	if not avoid_center:
		for i in rng.randi_range(1, 2):
			var sc2 := Vector2(rng.randf() * w, rng.randf_range(0.3, 0.8) * h)
			var sr := rng.randf_range(14.0, 26.0)
			if _skip(sc2, sr):
				continue
			for j in 14:                                # пятно из полупрозрачных кругов — края мягкие
				var o := Vector2(rng.randf_range(-sr, sr), rng.randf_range(-sr, sr) * 0.6)
				ci.draw_circle(sc2 + o, rng.randf_range(sr * 0.25, sr * 0.55), Color(0.05, 0.04, 0.03, rng.randf_range(0.06, 0.13)))
		for i in rng.randi_range(1, 3):
			var rs := Vector2(rng.randf() * w, rng.randf_range(0.12, 0.45) * h)
			var rl := rng.randf_range(12.0, 30.0)
			if _skip(rs, 6.0) or _skip(rs + Vector2(0, rl), 6.0):
				continue
			ci.draw_circle(rs, 2.2, Color(0.35, 0.18, 0.08, 0.8))
			var steps := 8
			for j in steps:                             # потёк сужается и бледнеет книзу
				var a := rs + Vector2(rng.randf_range(-0.6, 0.6), rl * j / steps)
				var b := rs + Vector2(rng.randf_range(-0.6, 0.6), rl * (j + 1) / steps)
				ci.draw_line(a, b, Color(0.48, 0.24, 0.1, 0.5 * (1.0 - float(j) / steps)), lerpf(2.4, 0.8, float(j) / steps), true)


# ВМЯТИНА радиусом r. Поворачиваем лишь чуть-чуть (±0.35 рад): свет на всех панелях падает слева сверху, и у перевёрнутой
#   вмятины тень оказалась бы не с той стороны — она стала бы выглядеть шишкой.
func _dent(ci: CanvasItem, c: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	_stamp(ci, DENTS[rng.randi_range(0, 3)], c, r * 3.2, rng.randf_range(-0.35, 0.35), rng.randf_range(0.6, 0.95))


# ДЫРКА ОТ ПУЛИ калибром r (радиус чёрной середины). На картинке середина занимает лишь часть ширины, поэтому px больше r в 7–10 раз
func _hole(ci: CanvasItem, c: Vector2, r: float, rng: RandomNumberGenerator) -> void:
	var i := rng.randi_range(0, 2)
	_stamp(ci, HOLES[i], c, r * [9.0, 6.5, 10.0][i], rng.randf_range(-0.5, 0.5))


func _skip(p: Vector2, rad: float = 14.0) -> bool:
	if avoid_center and p.x > size.x * 0.09 and p.x < size.x * 0.91:   # ИЗМЕНЕНО 04:35: только самые края таблички
		return true
	# ИЗМЕНЕНО 29.12.2026 (Никита: «эффекты не должны налезать ни на какие иконки, кнопки — только свободные места на HUD»):
	#   след радиусом rad не должен задевать ни один «запретный» прямоугольник (портрет, полоска уровня, табличка волны,
	#   ресурсы, кругляш угрозы, красная кнопка) — см. set_avoid.
	for r in _avoid_rects:
		if (r as Rect2).grow(rad).has_point(p):
			return true
	return false


# ЗАПРЕТНЫЕ МЕСТА (ИЗМЕНЕНО 29.12.2026, новые функции): элементы HUD, на которые следы не ложатся.
#   Их место на экране известно только после раскладки — поэтому пересчитываем через пару кадров и при каждом изменении.
var avoid_nodes: Array = []
var _avoid_rects: Array = []

func set_avoid(nodes: Array) -> void:
	avoid_nodes = nodes
	for n in nodes:
		if n is Control:
			(n as Control).item_rect_changed.connect(_refresh_avoid)
	_refresh_avoid.call_deferred()


func _refresh_avoid() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	var old := _avoid_rects.duplicate()
	_avoid_rects.clear()
	var me := get_global_rect()
	var list: Array = []
	for n in avoid_nodes:
		if not is_instance_valid(n):
			continue
		if n is BoxContainer:                      # ряд (ресурсы, табличка волны): берём каждую иконку, а не весь ряд
			for c in (n as Node).get_children():
				if c is Control:
					list.append(c)
		else:
			list.append(n)
	for n in list:
		if n is Control and (n as Control).is_visible_in_tree():
			var r := (n as Control).get_global_rect()
			if r.size.x > 4.0 and r.intersects(me):
				_avoid_rects.append(Rect2(r.position - me.position, r.size))
	if _avoid_rects == old:                        # ничего не сдвинулось — перерисовывать незачем
		return
	_rebuild()
