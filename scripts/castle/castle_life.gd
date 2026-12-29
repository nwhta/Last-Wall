# castle_life.gd — ИЗМЕНЕНО (18.12.2026, 22:26, новый файл): ЖИЗНЬ ВО ДВОРЕ ЗАМКА.
#
# Решения Никиты (22:26):
#   1. ДОРОЖКИ по всему двору — не только прямые, ВЬЮТСЯ. Обходят здания, идут вдоль стен,
#      но НЕ заходят на стены.
#   2. Раскладка дорожек У КАЖДОГО ИГРОКА СВОЯ и не меняется: один раз «нарисовали» — так и остаётся.
#      Как: случайные числа берём из генератора с ЗЕРНОМ (seed). Одно и то же зерно → всегда
#      одни и те же «случайные» числа → та же раскладка. Зерно создаётся один раз при первом
#      входе в замок и хранится в профиле (Profile.castle_seed). У другого игрока — другое зерно.
#   3. ЛАРЬКИ (прилавки торговцев): навес, стол с товаром, продавец за столом; с другой стороны
#      подходят покупатели. Стоят случайно вдоль дорожек (тоже по зерну — всегда на тех же местах).
#   4. СТРАЖНИКИ С РУЖЬЯМИ ходят по стенам замка.
#
# Двор: внутри стен X от −13.2 до 13.2, Z от −27.2 до 11.2. Площадки 5×5 м — в castle.gd (PLOTS).
extends Node3D
const OUTPOST_CRATES := preload("res://assets/models/outpost/op_crates.glb")   # ИЗМЕНЕНО 23.12, 23:15
const ModelTexLib = preload("res://scripts/castle/model_tex.gd")                  # ИЗМЕНЕНО 23.12, 23:15

const TexLib = preload("res://scripts/castle/tex_lib.gd")

const COURT_MIN_X := -12.2      # дорожки не ближе ~1 м к стенам — вдоль, но не на стене
const COURT_MAX_X := 12.2
const COURT_MIN_Z := -19.6      # дальше — главная башня (ИЗМЕНЕНО 23:54: донжон стал глубже)
const COURT_MAX_Z := 10.3
const PATH_WIDTH := 1.1
const TILE_STEP := 0.55         # шаг плиток вдоль дорожки
const STALL_COUNT := 7
const GUARD_SPEED := 1.0 * 0.8  # ИЗМЕНЕНО 27.12.2026, 01:50 (План 4, п.8): люди на 20% медленнее

var plots := {}                 # castle.gd передаёт свои площадки (id → центр)
var plot_size := 5.0
var road_half := 1.8            # центральная дорога castle.gd (X от −1.8 до 1.8)
var wall_x: Callable            # ИЗМЕНЕНО (23:58): X боковой стены для Z (стены выгнуты — castle.gd)
var back_z: Callable            # ИЗМЕНЕНО (23:58): Z задней стены для X
var plaza_center := Vector3(0, 0, -5)   # ИЗМЕНЕНО (00:43): площадь-ярмарка (ларьки — по её кругу)
var plaza_r := 6.5
var castle_center := Vector3(0, 0, -6)   # ИЗМЕНЕНО (20:51): замок круглый
var castle_radius := 24.0
var wall_r: Callable                     # ИЗМЕНЕНО (22:24): радиус стены по углу (стена неровная)
var keep_rect := Rect2()                 # где стоит Королевский замок (x, z) — дорожки туда не кладём
const WALK_Y := 3.38            # ИЗМЕНЕНО (00:43): высота настила на стене (стража ходит по нему)

var _rng := RandomNumberGenerator.new()
var _paths: Array = []          # каждая дорожка — массив точек Vector3 (уже сглаженный)
var _stalls: Array = []         # [{pos, facing}] — где стоят ларьки
var _customers: Array = []      # покупатели: {node, home, front, state, timer}
var _sellers: Array = []        # ИЗМЕНЕНО (22:53): продавцы — машут руками, зазывают
var _guards: Array = []         # стражники на стенах: {node, a, b, t, dir, arms}
var _time := 0.0


func build(seed_value: int) -> void:
	_rng.seed = seed_value      # ЗЕРНО: те же числа при каждом входе → та же раскладка
	_make_paths()
	# _draw_paths()    # ИЗМЕНЕНО 24.12, 02:10 (Никита: «в центре не нравится; нужны дорожки, где ездит танк»):
	# _place_stalls()  #   извилистые тропинки и штабеля ящиков по кругу площади убраны — вместо них асфальтовые
	#                  #   дороги (castle.gd _build_roads) и военная площадь (_build_plaza). Данные _paths остаются.
	_spawn_guards()   # ИЗМЕНЕНО 07:45 (Никита): людей во ДВОРЕ нет, а стража НА СТЕНАХ — есть


# ===============================================================
# 1. ДОРОЖКИ
# ===============================================================
# Набор «опорных» линий. Каждую делаем извилистой: между концами ставим промежуточные точки
# и сдвигаем их вбок на случайную величину. Потом сглаживаем (Catmull-Rom) — получается плавный изгиб.
# ИЗМЕНЕНО (решение Никиты 21.12, 20:51): замок круглый, поэтому улицы как в крепости-городе:
#   1) КОЛЬЦЕВАЯ улица вдоль стены (радиус R−4), немного вьётся;
#   2) РАДИАЛЬНЫЕ тропинки от площади к каждому зданию;
#   3) по зерну — петли вокруг зданий и 2–3 случайных переулка от кольца к площади.
func _make_paths() -> void:
	var ring: Array = []
	var phase := _rng.randf() * TAU
	for k in 49:
		var a := TAU * k / 48.0
		var r: float = wall_r.call(a) - 3.4 + sin(phase + a * 5.0) * 0.5   # ИЗМЕНЕНО (22:24): вдоль неровной стены
		ring.append(castle_center + Vector3(cos(a), 0, sin(a)) * r)
	_paths.append(_smooth(ring))
	for id in plots:
		var c: Vector3 = plots[id]
		var dir := (castle_center - c).normalized()                      # к центру
		var start := c + dir * (plot_size / 2 + 0.4)
		var finish := castle_center - dir * (plaza_r + 0.2)
		_add_wiggly(start, finish, 0.5, 4)
		var out_start := c - dir * (plot_size / 2 + 0.4)                 # и наружу — к кольцевой
		var out_ang := atan2(-dir.z, -dir.x)
		_add_wiggly(out_start, castle_center - dir * (wall_r.call(out_ang) - 3.4), 0.3, 3)
		if _rng.randf() < 0.45:
			_add_loop(c)
	for k in _rng.randi_range(2, 3):
		var a := _rng.randf() * TAU
		var from: Vector3 = castle_center + Vector3(cos(a), 0, sin(a)) * (wall_r.call(a) - 3.4)
		var to := castle_center + Vector3(cos(a + 0.4), 0, sin(a + 0.4)) * (plaza_r + 0.3)
		_add_wiggly(from, to, 0.9, 6)


# Извилистая линия от a до b: n промежуточных точек, сдвиг вбок до amp метров
func _add_wiggly(a: Vector3, b: Vector3, amp: float, n: int) -> void:
	var side := (b - a).cross(Vector3.UP).normalized()      # перпендикуляр к направлению
	var pts: Array = [a]
	var phase := _rng.randf() * TAU
	var freq := _rng.randf_range(1.5, 3.0)
	for k in range(1, n):
		var t := float(k) / n
		# синус + немного шума: плавный, но не «идеальный» изгиб
		var shift := sin(phase + t * freq * TAU) * amp + _rng.randf_range(-0.2, 0.2) * amp
		pts.append(_clamp_court(a.lerp(b, t) + side * shift))
	pts.append(b)
	_paths.append(_smooth(pts))


# Петля вокруг площадки: 8 точек на «круге» чуть больше площадки
func _add_loop(c: Vector3) -> void:
	var pts: Array = []
	var r := plot_size / 2 + 0.9
	for k in 9:
		var a := TAU * k / 8.0
		var rr := r + _rng.randf_range(-0.25, 0.35)
		pts.append(_clamp_court(c + Vector3(cos(a) * rr, 0, sin(a) * rr)))
	_paths.append(_smooth(pts))


# Не выпускаем точку за пределы двора (к стенам и к главной башне)
func _clamp_court(p: Vector3) -> Vector3:
	# ИЗМЕНЕНО (20:51): граница — круг (радиус стены − 2.2 м)
	var off := Vector3(p.x - castle_center.x, 0, p.z - castle_center.z)
	var limit: float = wall_r.call(atan2(off.z, off.x)) - 2.2
	if off.length() > limit:
		off = off.normalized() * limit
	return castle_center + off


# Сглаживание Catmull-Rom: между каждой парой точек — 6 промежуточных на плавной кривой
func _smooth(pts: Array) -> Array:
	var out: Array = []
	for i in pts.size() - 1:
		var p0: Vector3 = pts[maxi(i - 1, 0)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(i + 2, pts.size() - 1)]
		for s in 6:
			var t := s / 6.0
			# Формула Catmull-Rom: кривая проходит ЧЕРЕЗ p1 и p2, а p0/p3 задают наклон
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	out.append(pts[-1])
	return out


# Рисуем плитками. Все плитки — в ОДНОМ MultiMesh: сотни плиток рисуются за один вызов
# (для телефона это важно — каждый отдельный MeshInstance это лишняя работа видеокарты).
# ИЗМЕНЕНО (решение Никиты 21.12, 22:27): ДОРОЖКИ — ЛЕНТЫ С ТЕКСТУРОЙ ChatGPT (path_strip_dirt):
# утоптанная земля посередине, мягкие травянистые края растворяются в земле двора.
# 1) Линию дорожки «прореживаем» до точки каждые 0.5 м (ровные отрезки);
# 2) режем на куски там, где она заходит на главную улицу, площадь, здания или донжон;
# 3) каждый кусок — лента шириной 1.8 м (TexLib.ribbon), картинка повторяется каждые 4 м.
# Высота ленты у каждой дорожки чуть разная (y), чтобы при пересечении не было мерцания.
func _draw_paths() -> void:
	var lift := 0.03
	for path in _paths:
		var run: Array = []
		for p in _resample(path, 0.5):
			if _on_road_or_plot(p):
				_ribbon_run(run, lift)
				run = []
			else:
				run.append(p)
		_ribbon_run(run, lift)
		lift += 0.002
	_scatter_decals()


func _ribbon_run(run: Array, lift: float) -> void:
	if run.size() < 3:
		return
	add_child(TexLib.ribbon(run, 1.8, "path_dirt", 4.0, lift))


# Точки линии через каждые step метров (по ломаной)
func _resample(path: Array, step: float) -> Array:
	var out: Array = [path[0]]
	var carry := 0.0
	for i in path.size() - 1:
		var a: Vector3 = path[i]
		var b: Vector3 = path[i + 1]
		var seg := a.distance_to(b)
		var d := step - carry
		while d <= seg:
			out.append(a.lerp(b, d / seg))
			d += step
		carry = seg - (d - step)
	return out


# ИЗМЕНЕНО (22:27): ПЯТНА — лужи, грязь, сено (картинки ChatGPT). Раскладка по зерну игрока:
# лужи — на дорожках, грязь и следы — у ворот и ларьков, сено — у ларьков и зданий.
func _scatter_decals() -> void:
	for k in 9:                                                   # лужи на дорожках
		var path: Array = _paths[_rng.randi_range(0, _paths.size() - 1)]
		var p: Vector3 = path[_rng.randi_range(0, path.size() - 1)]
		if not _on_road_or_plot(p):
			add_child(TexLib.decal("puddle_%d" % _rng.randi_range(1, 3), p + Vector3(0, 0.03, 0), _rng.randf_range(1.2, 2.0), _rng.randf() * TAU))
	for s in _stalls:                                             # грязь и сено у ларьков
		var front: Vector3 = s.pos + Vector3(sin(s.facing), 0, cos(s.facing)) * 1.6
		add_child(TexLib.decal("mud_splat", front, 1.3, _rng.randf() * TAU))
		add_child(TexLib.decal("hay", s.pos + Vector3(_rng.randf_range(-1, 1), 0.02, _rng.randf_range(-1, 1)), 1.4, _rng.randf() * TAU))
	for id in plots:                                              # сено у зданий
		var c: Vector3 = plots[id]
		var dir := (castle_center - c).normalized()
		add_child(TexLib.decal("hay", c + dir * (plot_size / 2 + 0.8) + Vector3(0, 0.02, 0), 1.6, _rng.randf() * TAU))
	var gate := castle_center + Vector3(0, 0, wall_r.call(PI / 2) - 3.0)   # у ворот — натоптано
	for k in 3:
		add_child(TexLib.decal("mud_splat", gate + Vector3(_rng.randf_range(-2, 2), 0.04, _rng.randf_range(-2, 1)), 1.8, _rng.randf() * TAU))


func _on_road_or_plot(p: Vector3) -> bool:
	if absf(p.x) < road_half - 0.1:
		return true
	if Vector2(p.x - plaza_center.x, p.z - plaza_center.z).length() < plaza_r + 0.3:
		return true                           # ИЗМЕНЕНО (00:43): на площади своя брусчатка
	if keep_rect.has_point(Vector2(p.x, p.z)):
		return true                           # ИЗМЕНЕНО (20:51): под Королевским замком
	for id in plots:
		var c: Vector3 = plots[id]
		if absf(p.x - c.x) < plot_size / 2 + 0.2 and absf(p.z - c.z) < plot_size / 2 + 0.2:
			return true
	return false


# Случайная точка на какой-нибудь дорожке (по ним ходят рабочие)
func random_path_point() -> Vector3:
	if _paths.is_empty():
		return Vector3.ZERO
	var path: Array = _paths.pick_random()
	return path.pick_random()


# ===============================================================
# 2. ЛАРЬКИ
# ===============================================================
# Место: случайная точка дорожки, ларёк — сбоку (1.6 м), лицом к дорожке.
# Проверяем, что не налезает на площадку, дорогу, стену и другие ларьки; не вышло — пробуем ещё.
# ИЗМЕНЕНО (решение Никиты 00:43): ЛАРЬКИ СТОЯТ ПО КРУГУ ПЛОЩАДИ (ярмарка), лицом к центру.
# 8 мест по кругу; оставлены проходы там, где площадь пересекают дороги (север-юг и запад-восток).
# Какие из 8 мест заняты и какие цвета — по зерну игрока (у каждого своя ярмарка).
func _place_stalls() -> void:
	var r := plaza_r - 1.4
	for deg in [30, 60, 120, 150, 210, 240, 300, 330]:
		if _rng.randf() < 0.15:
			continue                          # иногда место пустое — ярмарка «живая», не идеальная
		var a := deg_to_rad(deg)
		var pos := plaza_center + Vector3(cos(a), 0, sin(a)) * r
		var to_center := (plaza_center - pos).normalized()
		var facing := atan2(to_center.x, to_center.z)   # «перед» ларька (+Z) — к центру площади
		_stalls.append({"pos": pos, "facing": facing})
		_build_stall(pos, facing, _stalls.size() - 1)


func _stall_spot_ok(p: Vector3) -> bool:
	# Ларёк крупнее дорожки: держим подальше от стен (трубы!) и от передней стены (закрывает вид)
	if absf(p.x) > 10.8 or p.z < COURT_MIN_Z + 0.5 or p.z > 7.5:
		return false
	if absf(p.x) < road_half + 1.2:
		return false                          # на центральной дороге — нельзя
	for id in plots:
		var c: Vector3 = plots[id]
		if absf(p.x - c.x) < plot_size / 2 + 1.2 and absf(p.z - c.z) < plot_size / 2 + 1.2:
			return false                      # на площадке здания — нельзя
	for s in _stalls:
		if p.distance_to(s.pos) < 3.5:
			return false                      # слишком близко к другому ларьку
	for path in _paths:
		for q in path:
			if Vector2(p.x - q.x, p.z - q.z).length() < 1.1:
				return false                  # сам ларёк не должен стоять НА дорожке
	return true


# Ларёк: стол с товаром, 4 столба, полосатый навес, продавец за столом.
# Покупатель приходит с ДРУГОЙ стороны стола (со стороны дорожки).
func _build_stall(pos: Vector3, facing: float, index: int) -> void:
	# ИЗМЕНЕНО 23.12, 23:15 (Никита: «аванпост не похож на аванпост»): вместо полосатых ларьков ярмарки —
	#   армейский склад у площади: штабеля ящиков, бочки, ящики с патронами (модель op_crates из
	#   outpost_props.py). Поворот случайный — чтобы штабеля не выглядели одинаковыми.
	var root: Node3D = OUTPOST_CRATES.instantiate()
	root.position = pos
	root.rotation.y = facing + _rng.randf_range(-0.6, 0.6)
	root.scale = Vector3.ONE * 0.8
	ModelTexLib.apply(root)
	# ИЗМЕНЕНО 24.12, 00:25: тень ящикам вернули — после склейки штабеля почти ничего не стоят
	add_child(root)


# ИЗМЕНЕНО 23.12, 23:15: старый ларёк ярмарки оставлен для истории (не вызывается)
func _build_stall_old(pos: Vector3, facing: float, index: int) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = facing
	add_child(root)
	var palette := [[Color(0.75, 0.15, 0.12), Color(0.95, 0.9, 0.8)], [Color(0.15, 0.35, 0.6), Color(0.95, 0.9, 0.8)],
		[Color(0.2, 0.5, 0.25), Color(0.95, 0.85, 0.5)], [Color(0.85, 0.55, 0.15), Color(0.4, 0.2, 0.1)]]
	var stripes: Array = palette[_rng.randi_range(0, palette.size() - 1)]
	var wood := Color(0.48, 0.32, 0.18)
	# Стол (лицом +Z — к дорожке)
	_box(Vector3(2.0, 0.1, 0.9), Vector3(0, 0.85, 0.35), wood, root)
	_box(Vector3(2.0, 0.8, 0.08), Vector3(0, 0.42, 0.78), wood.darkened(0.2), root)   # передняя стенка
	# Товар: ящички, кувшины, шестерёнки — случайные цвета
	for k in 5:
		var x := -0.8 + k * 0.4
		if _rng.randf() < 0.5:
			_box(Vector3(0.28, 0.2, 0.28), Vector3(x, 1.0, 0.35), Color.from_hsv(_rng.randf(), 0.5, 0.8), root)
		else:
			_cyl(0.12, 0.14, 0.3, Vector3(x, 1.05, 0.35), Color.from_hsv(_rng.randf(), 0.4, 0.75), root)
	# Столбы и навес из полосок (наклон к дорожке)
	for x in [-1.0, 1.0]:
		for z in [-0.4, 1.0]:
			_cyl(0.05, 0.05, 2.3, Vector3(x, 1.15, z), wood.darkened(0.3), root)
	# ИЗМЕНЕНО (22:27): навес — полосатая ткань ChatGPT (красная / синяя / горчичная, по зерну)
	var awning := _box(Vector3(2.2, 0.05, 1.8), Vector3(0, 2.35, 0.3), Color.WHITE, root)
	awning.rotation.x = -0.18
	var cloth: String = ["cloth_red", "cloth_navy", "cloth_mustard"][_rng.randi_range(0, 2)]
	var m: StandardMaterial3D = TexLib.mat(cloth).duplicate()
	m.uv1_triplanar = false                                      # по UV коробки: полосы вдоль навеса
	m.uv1_scale = Vector3(2, 2, 1)
	awning.material_override = m
	# Продавец за столом (смотрит на дорожку)
	# ИЗМЕНЕНО 22.12, 06:30 (решение Никиты): ЛЮДЕЙ В ЗАМКЕ НЕТ — сильно грузили телефон: продавца и покупателей у ларька больше нет — остался сам ларёк с товаром.


# Покупатели: away (ждёт) → walk_in (идёт к столу) → buy (стоит) → walk_out (уходит) → away
func _update_customers(delta: float) -> void:
	for c in _customers:
		var node: Node3D = c.node
		c.timer -= delta
		match c.state:
			"away":
				if c.timer <= 0.0:
					c.home = Vector3(randf_range(-2.5, 2.5), 0, 3.6)
					node.position = c.home
					node.visible = true
					c.state = "walk_in"
			"walk_in":
				if _walk(node, c.front, delta):
					node.rotation.y = PI          # лицом к продавцу
					c.state = "buy"
					c.timer = randf_range(2.0, 4.0)
			"buy":
				node.position.y = absf(sin(_time * 3.0)) * 0.03   # переминается
				_limbs(node, 2.0, 0.08)                            # ИЗМЕНЕНО (22:53): стоит, чуть шевелится
				var arms: Array = node.get_meta("arms")
				arms[1].rotation.x = -0.9 + sin(_time * 4.0) * 0.25   # тянет руку к прилавку (платит)
				if c.timer <= 0.0:
					c.state = "walk_out"
			"walk_out":
				if _walk(node, c.home, delta):
					node.visible = false
					c.state = "away"
					c.timer = randf_range(1.0, 5.0)


# Шаг к цели. true — дошли.
func _walk(node: Node3D, target: Vector3, delta: float) -> bool:
	var to := target - node.position
	to.y = 0.0
	if to.length() < 0.08:
		return true
	node.position += to.normalized() * minf(1.3 * delta, to.length())
	node.position.y = absf(sin(_time * 10.0)) * 0.06
	node.rotation.y = atan2(to.x, to.z)
	_limbs(node, 10.0, 0.5)                   # ИЗМЕНЕНО (22:53): идёт — шагает
	return false


# ===============================================================
# 3. СТРАЖНИКИ НА СТЕНАХ ЗАМКА
# ===============================================================
# Каждый ходит туда-обратно по своему отрезку стены (сверху, Y = 3.5), ружьё на плече.
# ИЗМЕНЕНО (20:51): стена круглая — каждый стражник ходит туда-обратно по своей ДУГЕ (углы в градусах),
# стоит на настиле (середина толщины стены, высота WALK_Y) и смотрит по ходу движения.
func _spawn_guards() -> void:
	var arcs := [[105, 165], [195, 250], [290, 345], [15, 75], [140, 220]]
	for r in arcs:
		var g := _person(Color(0.26, 0.29, 0.38), Color(0.45, 0.14, 0.12))
		var rifle := Node3D.new()
		rifle.position = Vector3(0.22, 0.95, 0.05)
		rifle.rotation.x = 0.5
		g.add_child(rifle)
		_box(Vector3(0.05, 0.75, 0.05), Vector3(0, 0.15, 0), Color(0.2, 0.2, 0.22), rifle)
		_box(Vector3(0.08, 0.25, 0.1), Vector3(0, -0.3, 0), Color(0.45, 0.3, 0.16), rifle)
		g.scale = Vector3.ONE * 1.3
		add_child(g)
		_guards.append({"node": g, "a": deg_to_rad(r[0]), "b": deg_to_rad(r[1]), "t": _rng.randf(), "dir": 1.0 if _rng.randf() < 0.5 else -1.0, "pause": 0.0})


func _update_guards(delta: float) -> void:
	for g in _guards:
		var node: Node3D = g.node
		if g.pause > 0.0:
			g.pause -= delta
			_limbs(node, 2.0, 0.0)
			# ИЗМЕНЕНО (22:53): на остановке стражник поворачивается НАРУЖУ и смотрит за стену
			var out := node.position - castle_center
			node.rotation.y = lerp_angle(node.rotation.y, atan2(out.x, out.z), 3.0 * delta)
			continue
		if randf() < 0.002:
			g.pause = randf_range(2.0, 4.0)        # ИЗМЕНЕНО (22:53): иногда останавливается посреди обхода
		var arc_len: float = absf(g.b - g.a) * castle_radius
		g.t += g.dir * GUARD_SPEED * delta / arc_len
		if g.t >= 1.0 or g.t <= 0.0:
			g.t = clampf(g.t, 0.0, 1.0)
			g.dir = -g.dir
			g.pause = randf_range(1.0, 2.5)
		var ang: float = lerpf(g.a, g.b, g.t)
		var p: Vector3 = castle_center + Vector3(cos(ang), 0, sin(ang)) * wall_r.call(ang)
		node.position = p + Vector3(0, WALK_Y + absf(sin(_time * 7.0)) * 0.05, 0)
		# касательная — разность двух близких точек стены (стена неровная, формула круга не годится)
		var ahead: Vector3 = castle_center + Vector3(cos(ang + 0.01), 0, sin(ang + 0.01)) * wall_r.call(ang + 0.01)
		var tangent: Vector3 = (ahead - p).normalized() * g.dir
		node.rotation.y = atan2(tangent.x, tangent.z)
		_limbs(node, 7.0, 0.45)                 # ИЗМЕНЕНО (22:53): шагает


func _process(delta: float) -> void:
	_time += delta
	_update_customers(delta)
	_update_guards(delta)
	_update_sellers()


# ИЗМЕНЕНО (22:53): продавец «зазывает»: то поднимает руку и машет, то показывает на товар,
# поворачивается то влево, то вправо. У каждого свой ритм (фаза от id узла).
func _update_sellers() -> void:
	for s in _sellers:
		var ph := float(s.get_instance_id() % 100) * 0.37
		var arms: Array = s.get_meta("arms")
		var wave := sin(_time * 0.7 + ph)
		if wave > 0.4:
			arms[0].rotation.z = -2.4 + sin(_time * 9.0 + ph) * 0.35     # рука вверх и машет
		else:
			arms[0].rotation.z = 0.0
		arms[1].rotation.x = -0.7 + sin(_time * 1.3 + ph) * 0.3              # показывает на прилавок
		s.rotation.y = sin(_time * 0.5 + ph) * 0.5                            # оглядывается


# ===============================================================
# ФИГУРКИ
# ===============================================================
func _person(body: Color, hat: Color = Color(0.3, 0.2, 0.12)) -> Node3D:
	var p := Node3D.new()
	p.scale = Vector3.ONE * 1.35
	_cyl(0.2, 0.24, 0.65, Vector3(0, 0.55, 0), body, p)
	var head := SphereMesh.new()
	head.radius = 0.17
	head.height = 0.34
	head.radial_segments = 10      # ИЗМЕНЕНО 30.12.2026 00:20: по умолчанию 64×32 = 4224 треугольника на одну голову
	head.rings = 6
	var h := MeshInstance3D.new()
	h.mesh = head
	h.material_override = _mat(Color(0.92, 0.75, 0.6))
	h.position = Vector3(0, 1.03, 0)
	p.add_child(h)
	_cyl(0.18, 0.18, 0.14, Vector3(0, 1.18, 0), hat, p)
	# ИЗМЕНЕНО (решение Никиты 21.12, 22:53): ноги и руки на ШАРНИРАХ (pivot = пустой узел в бедре/плече).
	# Деталь висит ВНИЗ от шарнира, поэтому поворот шарнира по X = шаг ногой / взмах рукой.
	# Шарниры запоминаем в meta узла — их качает _limbs() при ходьбе.
	var legs: Array = []
	for side in [-0.09, 0.09]:
		var hip := Node3D.new()
		hip.position = Vector3(side, 0.3, 0)
		p.add_child(hip)
		_cyl(0.065, 0.065, 0.3, Vector3(0, -0.15, 0), Color(0.18, 0.16, 0.14), hip)
		legs.append(hip)
	var arms: Array = []
	for side in [-0.24, 0.24]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(side, 0.8, 0)
		p.add_child(shoulder)
		_box(Vector3(0.08, 0.34, 0.08), Vector3(0, -0.15, 0), body, shoulder)
		arms.append(shoulder)
	p.set_meta("legs", legs)
	p.set_meta("arms", arms)
	return p


# ИЗМЕНЕНО (22:53): шаг — ноги и руки качаются В ПРОТИВОФАЗЕ (левая нога вперёд — правая рука вперёд),
# как у живого человека. amount = 0 — стоит ровно.
func _limbs(node: Node3D, speed: float, amount: float) -> void:
	var swing := sin(_time * speed + node.get_instance_id() % 7)
	var legs: Array = node.get_meta("legs", [])
	var arms: Array = node.get_meta("arms", [])
	for k in legs.size():
		legs[k].rotation.x = swing * amount * (1.0 if k == 0 else -1.0)
	for k in arms.size():
		arms[k].rotation.x = -swing * amount * 0.8 * (1.0 if k == 0 else -1.0)


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	parent.add_child(node)
	return node


func _cyl(top: float, bottom: float, height: float, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 8
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	parent.add_child(node)
	return node
