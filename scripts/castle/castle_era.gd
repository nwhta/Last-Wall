# castle_era.gd — ИЗМЕНЕНО (21.12.2026, 20:51, новый файл): ПРИМЕТЫ ЭПОХИ МАГИИ И ПАРА.
#
# Решение Никиты (20:47): замок не должен выглядеть «просто Средневековьем». Игрок с первого взгляда
# должен понять, что это альтернативная эпоха. Поэтому:
#   1. РЕЛЬСЫ по настилу стены и ПАРОВАЯ ВАГОНЕТКА: ездит по кругу (кроме ворот) и возит ящики снарядов;
#   2. ДИРИЖАБЛЬ у причальной мачты над Королевским замком: покачивается, винты крутятся;
#   3. МЕХАНИЧЕСКИЕ СТРАЖИ (автоматоны) у ворот: латунь, светящиеся бирюзовые глаза, поворачивают голову;
#   4. ФОНАРИ вокруг площади и вдоль главной улицы: тёплый свет газа и бирюзовые эфирные кристаллы;
#   5. РАСЧЁТЫ у турелей на передней стене: стрелок в очках и механик — турели это машины, ими управляют.
# Всё — простые фигуры (low-poly), материалы со свечением (emission) подхватывает glow окружения.
extends Node3D

const Effects = preload("res://scripts/td/effects.gd")
const TexLib = preload("res://scripts/castle/tex_lib.gd")
const AETHER := Color(0.37, 0.83, 0.78)          # бирюзовый свет эфира
const LAMP := Color(1.0, 0.66, 0.3)              # тёплый газовый свет
const ELECTRIC_LAMP := Color(0.92, 0.95, 1.0)     # ИЗМЕНЕНО 08:50: электрическая лампа — белый, чуть холодный
const BRASS := Color(0.66, 0.53, 0.25)
const IRON := Color(0.18, 0.17, 0.17)

var castle: Node3D                               # castle.gd (центр, радиус, донжон, турели)

var _cart: Node3D
var _cart_t := 0.0
var _cart_dir := 1.0
var _cart_wheels: Array = []
var _airship: Node3D
const AIRSHIP_R := 20.0      # ИЗМЕНЕНО 07:00: летает в круге этого радиуса над замком (случайные точки)
const AIRSHIP_TURN := 0.25   # рад/с — как быстро поворачивает нос
var _goal := Vector3.ZERO
const AIRSHIP_Y := 24.0      # высота полёта — выше любой постройки
const AIRSHIP_SPEED := 1.6   # м/с — медленно и важно
var _fly_a := 0.0
var _airship_shadow_off := false
var _propellers: Array = []
var _automaton_heads: Array = []
var _crew_arms: Array = []
var _time := 0.0
const MAX_LAMP_LIGHTS := 0     # ИЗМЕНЕНО 26.12.2026, 19:20: настоящих ламп больше нет (рывки) — светят круги на земле, castle_outpost.gd.  Раньше: 6   # ИЗМЕНЕНО 06:40: на телефоне не больше 8 точечных огней
var _lamp_lights: Array = []
var _lit := 0.0                    # ИЗМЕНЕНО 07:05: 0 — фонари погашены, 1 — горят
var _flames: Array = []                          # ИЗМЕНЕНО (22:12): материалы огней фонарей — мерцают
var _rail_a := 0.0                               # дуга рельсов: от угла _rail_a до _rail_b (мимо ворот не идёт)
var _rail_b := 0.0


func _ready() -> void:
	var gate_half := asin(3.2 / castle.RADIUS)
	_rail_a = PI / 2 + gate_half
	_rail_b = PI / 2 + TAU - gate_half
	# ИЗМЕНЕНО (решение Никиты 21.12, 23:38): рельсы и вагонетку убрали — вместо них КОНВЕЙЕРЫ между
	# заводами, как в Factorio (castle_belts.gd). Функции оставлены — вдруг вернём.
	#_build_rails()
	#_build_cart()
	# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): дирижабль и механические стражи (эфир, стимпанк) к миру зомби не подходят
	# _build_airship()
	# _build_automatons()
	_build_lamps()
	# _build_turret_crews()   # ИЗМЕНЕНО 22.12, 06:30 (решение Никиты): ЛЮДЕЙ В ЗАМКЕ НЕТ — сильно грузили телефон


# ---------------------------------------------------------------
# 1. РЕЛЬСЫ И ВАГОНЕТКА
# ---------------------------------------------------------------
# Два латунных рельса по кругу (радиус R ± 0.28) и шпалы. Рельсы — короткие отрезки между точками дуги.
func _build_rails() -> void:
	var y: float = castle.WALL_H + 0.12
	var steps := 160
	for k in steps:
		var a1: float = lerpf(_rail_a, _rail_b, float(k) / steps)
		var a2: float = lerpf(_rail_a, _rail_b, float(k + 1) / steps)
		for off in [-0.28, 0.28]:
			var p1: Vector3 = castle._on_wall(a1, off) + Vector3(0, y, 0)
			var p2: Vector3 = castle._on_wall(a2, off) + Vector3(0, y, 0)
			var rail := _box(Vector3(0.06, 0.06, p1.distance_to(p2) + 0.02), (p1 + p2) / 2.0, BRASS.darkened(0.2))
			rail.look_at(p2 + Vector3(0, 0.0001, 0), Vector3.UP)
		if k % 2 == 0:                               # шпала через одну
			var c: Vector3 = castle._on_wall(a1) + Vector3(0, y - 0.04, 0)
			var tie := _box(Vector3(0.8, 0.05, 0.16), c, Color(0.3, 0.22, 0.15))
			tie.look_at(castle._on_wall(a1 + 0.01) + Vector3(0, y - 0.04, 0), Vector3.UP)   # поперёк рельсов


# Вагонетка: платформа, маленький котёл с трубой (пар), 2 ящика, 4 колеса. Едет туда-обратно по дуге.
func _build_cart() -> void:
	_cart = Node3D.new()
	add_child(_cart)
	_box(Vector3(0.75, 0.12, 1.2), Vector3(0, 0.32, 0), Color(0.32, 0.24, 0.16), _cart)
	var boiler := _cyl(0.22, 0.22, 0.55, Vector3(0, 0.62, -0.3), IRON, _cart)
	boiler.rotation.x = PI / 2
	_cyl(0.06, 0.07, 0.4, Vector3(0, 0.95, -0.45), IRON, _cart)                          # труба
	_cyl(0.24, 0.24, 0.05, Vector3(0, 0.62, -0.02), BRASS, _cart).rotation.x = PI / 2    # латунное кольцо
	for n in 2:
		_box(Vector3(0.32, 0.25, 0.3), Vector3(0, 0.52, 0.15 + n * 0.32), Color(0.45, 0.33, 0.2), _cart)
	for x in [-0.32, 0.32]:
		for z in [-0.4, 0.4]:
			var w := _cyl(0.14, 0.14, 0.06, Vector3(x, 0.18, z), IRON, _cart)
			w.rotation.z = PI / 2
			_cart_wheels.append(w)
	_cart_t = randf()


# ---------------------------------------------------------------
# 2. ДИРИЖАБЛЬ У МАЧТЫ НАД ДОНЖОНОМ
# ---------------------------------------------------------------
func _build_airship() -> void:
	var keep: Vector3 = castle.KEEP_POS
	# Мачта на крыше донжона: решётчатая (4 стойки + перекладины), фонарь наверху
	var mast_base := keep + Vector3(3.8, 8.4, -1.6)
	for dx in [-0.25, 0.25]:
		for dz in [-0.25, 0.25]:
			_box(Vector3(0.08, 6.0, 0.08), mast_base + Vector3(dx, 3.0, dz), IRON)
	for h in [1.5, 3.0, 4.5]:
		_box(Vector3(0.6, 0.06, 0.6), mast_base + Vector3(0, h, 0), IRON)
	_glow_sphere(0.18, mast_base + Vector3(0, 6.2, 0), LAMP)
	# Дирижабль: вытянутый баллон (сфера, сжатая по бокам), латунные рёбра, гондола, винты
	_airship = Node3D.new()
	# ИЗМЕНЕНО 06:40: дирижабль высоко — его тень огромным пятном ложилась на двор; тень выключена
	_airship.set_meta("no_shadow", true)
	_airship.position = Vector3(castle.CENTER.x, AIRSHIP_Y, castle.CENTER.z)   # ИЗМЕНЕНО 07:00: сразу в небе над замком
	add_child(_airship)
	var envelope := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	envelope.mesh = sphere
	envelope.material_override = _mat(Color(0.55, 0.48, 0.38))     # залатанная парусина
	envelope.scale = Vector3(6.0, 2.2, 2.2)
	_airship.add_child(envelope)
	for x in [-3.6, -1.2, 1.2, 3.6]:                                # латунные рёбра-обручи
		var hoop := MeshInstance3D.new()
		var torus := TorusMesh.new()
		var r := 2.2 * sqrt(maxf(1.0 - pow(x / 6.0, 2.0), 0.05))
		torus.inner_radius = r - 0.06
		torus.outer_radius = r + 0.06
		torus.rings = 20
		hoop.mesh = torus
		hoop.material_override = _mat(BRASS)
		hoop.position = Vector3(x, 0, 0)
		hoop.rotation.z = PI / 2
		_airship.add_child(hoop)
	for side in [-1.0, 1.0]:                                        # хвостовые рули
		var fin := _box(Vector3(1.6, 0.08, 1.2), Vector3(5.4, 0, side * 1.0), Color(0.42, 0.3, 0.2), _airship)
		fin.rotation.x = side * 0.4
	_box(Vector3(3.0, 0.7, 1.0), Vector3(0, -2.7, 0), Color(0.35, 0.24, 0.15), _airship)          # гондола
	for x in [-1.0, 0.0, 1.0]:                                      # окошки гондолы светятся
		_glow_box(Vector3(0.3, 0.25, 0.05), Vector3(x, -2.6, 0.52), LAMP, _airship)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.04, 1.6, 0.04), Vector3(side * 1.2, -1.8, 0), IRON, _airship)          # стропы
	var engine := _cyl(0.25, 0.25, 0.7, Vector3(-1.9, -2.6, 0), IRON, _airship)              # эфирный двигатель
	engine.rotation.z = PI / 2
	_glow_sphere(0.16, Vector3(-2.3, -2.6, 0), AETHER, _airship)
	var prop := Node3D.new()                                         # винт сзади гондолы
	prop.position = Vector3(-2.35, -2.6, 0)
	_airship.add_child(prop)
	for k in 3:
		var blade := _box(Vector3(0.05, 0.9, 0.14), Vector3.ZERO, Color(0.4, 0.3, 0.2), prop)
		blade.rotation.x = TAU * k / 3.0
	_propellers.append(prop)
	_box(Vector3(5.2, 0.04, 0.04), mast_base + Vector3(-2.8, 5.95, 0), IRON)                  # трос к мачте


# ---------------------------------------------------------------
# 3. МЕХАНИЧЕСКИЕ СТРАЖИ У ВОРОТ
# ---------------------------------------------------------------
func _build_automatons() -> void:
	var gate_z: float = castle._front_z(0.0)
	for side in [-1.0, 1.0]:
		var root := Node3D.new()
		root.position = Vector3(side * 3.6, 0, gate_z + 1.6)
		root.scale = Vector3.ONE * 1.25
		add_child(root)
		_cyl(0.32, 0.38, 0.25, Vector3(0, 0.12, 0), Color(0.3, 0.3, 0.32), root)          # постамент
		for lx in [-0.13, 0.13]:
			_cyl(0.08, 0.1, 0.7, Vector3(lx, 0.6, 0), BRASS.darkened(0.15), root)         # ноги
		_box(Vector3(0.5, 0.65, 0.35), Vector3(0, 1.25, 0), BRASS, root)                    # корпус
		_glow_sphere(0.09, Vector3(0, 1.3, 0.19), AETHER, root)                           # эфирное «сердце»
		var head := Node3D.new()
		head.position = Vector3(0, 1.72, 0)
		root.add_child(head)
		_box(Vector3(0.3, 0.28, 0.3), Vector3.ZERO, BRASS.darkened(0.1), head)
		for ex in [-0.07, 0.07]:
			_glow_box(Vector3(0.06, 0.04, 0.02), Vector3(ex, 0.02, 0.16), AETHER, head)    # светящиеся глаза
		_automaton_heads.append([head, randf() * TAU])
		for ax in [-0.33, 0.33]:
			_cyl(0.07, 0.07, 0.6, Vector3(ax, 1.15, 0), BRASS.darkened(0.25), root)        # руки
		_cyl(0.03, 0.03, 2.4, Vector3(0.38, 1.4, 0.12), Color(0.35, 0.25, 0.15), root)    # алебарда
		_box(Vector3(0.05, 0.4, 0.25), Vector3(0.38, 2.5, 0.2), Color(0.7, 0.72, 0.75), root)


# ---------------------------------------------------------------
# 4. ФОНАРИ
# ---------------------------------------------------------------
# По кругу площади — газовые (тёплые), вдоль главной улицы — эфирные (бирюзовые).
# ИЗМЕНЕНО 22.12, 07:05 (решение Никиты): фонарей МАЛО, но они дают ХОРОШИЙ свет. Стоят по радиусу:
# 4 вокруг площади (через 90°) + 2 у ворот на главной улице = 6 штук, у каждого настоящий свет.
# Днём не горят; вечером зажигаются, горят всю ночь, утром гаснут (см. _update_rest).
func _build_lamps() -> void:
	var plaza: Vector3 = castle.PLAZA_CENTER
	var r: float = castle.PLAZA_R + 0.6
	# ИЗМЕНЕНО 29.12.2026, 17:45 (Никита: «маленькие фонарики убрать с базы — пусть освещение идёт со стен»):
	#   фонари-столбики у площади и на улице больше не ставим; остались только фонари на стенах (ниже)
	#   и прожекторы на стене (castle_outpost.gd → _build_wall_lights).
	pass
	# ИЗМЕНЕНО 22.12, 07:45 (Никита: «газовые лампы на входе в замок и на стенах внутри»):
	# настенные фонари на кронштейнах. У ворот — снаружи, по фонарю на каждой надвратной башне
	# (у них настоящий свет); на внутренней стороне стены — через каждые ~35° (только светящееся стекло,
	# без источника света — чтобы не грузить телефон; ночью они видны как тёплые огоньки по кругу).
	for deg in [76.0, 104.0]:
		var a := deg_to_rad(deg)
		var p: Vector3 = castle._on_wall(a, 2.1)                  # наружная сторона башни
		_wall_lamp(p + Vector3(0, 3.2, 0), Vector3(cos(a), 0, sin(a)), true)
	var deg := 125.0
	while deg < 420.0:
		var a := deg_to_rad(deg)
		var p: Vector3 = castle._on_wall(a, -0.85)                # внутренняя сторона стены
		_wall_lamp(p + Vector3(0, 2.4, 0), -Vector3(cos(a), 0, sin(a)), false)
		deg += 35.0


func _lamp(pos: Vector3, color: Color) -> void:
	_cyl(0.06, 0.08, 2.6, pos + Vector3(0, 1.3, 0), IRON)
	_box(Vector3(0.28, 0.06, 0.28), pos + Vector3(0, 2.62, 0), IRON)
	var flame := _glow_box(Vector3(0.2, 0.3, 0.2), pos + Vector3(0, 2.82, 0), color)
	if color == LAMP:
		var m: StandardMaterial3D = flame.material_override.duplicate()   # свой материал — мерцает отдельно
		flame.material_override = m
		_flames.append([m, randf() * TAU])
	_cone(0.2, 0.18, pos + Vector3(0, 3.06, 0), IRON)
	# ИЗМЕНЕНО 06:40: настоящий свет от фонаря (только ночью). Тени выключены — так дёшево.
	if _lamp_lights.size() < MAX_LAMP_LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = color
		light.omni_range = 11.0          # ИЗМЕНЕНО 07:05: фонарей меньше — свет шире
		light.shadow_enabled = false
		light.position = pos + Vector3(0, 2.8, 0)
		add_child(light)
		_lamp_lights.append(light)


# Настенный фонарь: кованый кронштейн от стены + фонарь-коробочка со стеклом (горит ночью).
# out — куда «смотрит» фонарь (от стены наружу). with_light — добавить настоящий свет (только у ворот).
func _wall_lamp(pos: Vector3, out: Vector3, with_light: bool) -> void:
	var arm := _box(Vector3(0.06, 0.06, 0.5), pos + out * 0.25, IRON)
	arm.rotation.y = atan2(out.x, out.z)
	_box(Vector3(0.06, 0.35, 0.06), pos + out * 0.48 - Vector3(0, 0.15, 0), IRON)
	var flame := _glow_box(Vector3(0.22, 0.3, 0.22), pos + out * 0.5 - Vector3(0, 0.45, 0), LAMP)
	var m: StandardMaterial3D = flame.material_override.duplicate()
	flame.material_override = m
	_flames.append([m, randf() * TAU])
	_cone(0.17, 0.15, pos + out * 0.5 - Vector3(0, 0.22, 0), IRON)
	if with_light and _lamp_lights.size() < MAX_LAMP_LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = LAMP
		light.omni_range = 9.0
		light.shadow_enabled = false
		light.position = pos + out * 0.6 - Vector3(0, 0.5, 0)
		add_child(light)
		_lamp_lights.append(light)


# ---------------------------------------------------------------
# 5. РАСЧЁТЫ У ТУРЕЛЕЙ (передняя стена замка)
# ---------------------------------------------------------------
func _build_turret_crews() -> void:
	for t in castle._front_turrets:
		var turret: Node3D = t[0]
		var to_c: Vector3 = (castle.CENTER - turret.position)
		to_c.y = 0
		to_c = to_c.normalized()
		var side := to_c.cross(Vector3.UP).normalized()
		# Стрелок (очки, кожаный фартук) — позади турели; механик с ключом — сбоку
		var gunner := _crewman(Color(0.4, 0.28, 0.18), true)
		gunner.position = turret.position + to_c * 0.75
		gunner.rotation.y = atan2(-to_c.x, -to_c.z)          # лицом наружу, как турель
		var mech := _crewman(Color(0.3, 0.33, 0.36), false)
		mech.position = turret.position + side * 0.9 + to_c * 0.3
		mech.rotation.y = atan2(-side.x, -side.z)


func _crewman(apron: Color, goggles: bool) -> Node3D:
	var p := Node3D.new()
	p.scale = Vector3.ONE * 1.1
	add_child(p)
	_cyl(0.19, 0.22, 0.6, Vector3(0, 0.52, 0), apron, p)
	var h := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.16
	s.height = 0.32
	h.mesh = s
	h.material_override = _mat(Color(0.85, 0.68, 0.55))
	h.position = Vector3(0, 0.97, 0)
	p.add_child(h)
	_cyl(0.17, 0.17, 0.1, Vector3(0, 1.12, 0), Color(0.22, 0.18, 0.15), p)         # кепка
	if goggles:
		_glow_box(Vector3(0.26, 0.06, 0.05), Vector3(0, 1.02, 0.15), Color(0.9, 0.6, 0.25), p)   # очки-«консервы»
	var arm := Node3D.new()
	arm.position = Vector3(0.24, 0.78, 0)
	p.add_child(arm)
	_box(Vector3(0.08, 0.36, 0.08), Vector3(0, -0.16, 0), apron, arm)
	if not goggles:
		_box(Vector3(0.05, 0.3, 0.05), Vector3(0, -0.42, 0.06), Color(0.55, 0.56, 0.6), arm)   # гаечный ключ
	_crew_arms.append([arm, randf() * TAU, goggles])
	return p


# ---------------------------------------------------------------
# АНИМАЦИЯ
# ---------------------------------------------------------------
func _process(delta: float) -> void:
	_time += delta
	# Вагонетка: t от 0 до 1 по дуге рельсов, на концах — постоять и поехать обратно
	if _cart:
		_update_cart(delta)
	_update_rest(delta)


func _update_cart(delta: float) -> void:
	var arc_len: float = (_rail_b - _rail_a) * castle.RADIUS
	_cart_t += _cart_dir * 1.6 * delta / arc_len
	if _cart_t > 1.0 or _cart_t < 0.0:
		_cart_t = clampf(_cart_t, 0.0, 1.0)
		_cart_dir = -_cart_dir
	var ang: float = lerpf(_rail_a, _rail_b, _cart_t)
	_cart.position = castle._on_wall(ang) + Vector3(0, castle.WALL_H + 0.1, 0)
	var tangent: Vector3 = (castle._on_wall(ang + 0.01) - castle._on_wall(ang)).normalized() * _cart_dir   # по стене
	_cart.rotation.y = atan2(tangent.x, tangent.z)
	for w in _cart_wheels:
		w.rotate_object_local(Vector3.UP, 1.6 * delta / 0.14)
	if int(_time * 3.0) != int((_time - delta) * 3.0):
		Effects.puff(castle, _cart.global_position + Vector3(0, 1.1, 0), Vector3.UP, Color(0.85, 0.85, 0.88), 1, 0.2, 1.0)


func _update_rest(delta: float) -> void:
	# Дирижабль: медленно покачивается у мачты, винт крутится
	# ИЗМЕНЕНО 22.12, 07:00 (Никита: «дирижабль ходит по всему замку РАНДОМНО»).
	# Выбираем случайную точку над замком (в круге AIRSHIP_R вокруг центра) и летим к ней.
	# Нос поворачивается к цели ПЛАВНО (не больше AIRSHIP_TURN рад/с) — дирижабль разворачивается дугой,
	# как настоящий, а не «телепортирует» нос. Долетел (ближе 3 м) — новая случайная точка.
	# Нос модели смотрит в −X: направление «вперёд» = (−cos θ, 0, sin θ), где θ = rotation.y.
	# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): дирижабль не строится — его полёт считаем, только если он есть
	if _airship != null:
		_update_airship(delta)
	# Газовые фонари мерцают: яркость = база + два синуса разной частоты (живое пламя, не мигалка)
	# ИЗМЕНЕНО 06:40: ночью фонари ярче (×2.5), днём — тусклее (горят, но солнце их «перебивает»)
	# ИЗМЕНЕНО 07:05: фонарь ВКЛЮЧАЕТСЯ вечером (когда ночь > 0.15 — уже сумерки) и гаснет утром.
	# Плавно разгорается/гаснет (lit идёт 0 → 1 за ~2 с), а не щёлкает.
	var want_on := 1.0 if castle.night > 0.15 else 0.0
	_lit = move_toward(_lit, want_on, get_process_delta_time() * 0.5)
	# ИЗМЕНЕНО 22.12, 08:50 (вопрос Никиты: «есть электричество — зачем газовые лампы?»):
	# фонари ЭЛЕКТРИФИЦИРУЮТСЯ, когда построена электростанция:
	#   нет станции  → газ: тёплый жёлтый свет, живое пламя (мерцает мягко);
	#   есть станция → лампа накаливания: холодноватый белый свет; яркость = мощность сети (ток %),
	#                  а если тока мало (< 60%) — лампы ПОДМИГИВАЮТ (нехватка тока видна прямо в городе).
	# ИЗМЕНЕНО 09:00 (решение Никиты: эпоха РАННЕГО ЭЛЕКТРИЧЕСТВА): фонари ВСЕГДА электрические.
	# Без своей станции город берёт немного тока «из старой сети» — лампы светят вполсилы, ровно.
	var electric := Profile.view_level("power") > 0
	var power := Profile.steam_pressure() / 100.0
	var color := ELECTRIC_LAMP
	var strength := 0.5
	if electric:
		strength = lerpf(0.35, 1.0, power)
	for f in _flames:
		var flicker := 1.0 + sin(_time * 7.0 + f[1]) * 0.12 + sin(_time * 13.0 + f[1] * 2.0) * 0.07
		flicker = 1.0                                                     # лампа, не пламя — не колышется
		if electric:
			if power < 0.6 and sin(_time * 23.0 + f[1] * 5.0) > 0.93:
				flicker = 0.15                                            # подмигнула — тока не хватает
		f[0].emission = color
		f[0].emission_energy_multiplier = 4.0 * flicker * strength * _lit
		f[0].albedo_color = Color(0.25, 0.22, 0.18).lerp(color, _lit)      # днём — тёмное стекло
	for l in _lamp_lights:
		l.light_color = color
		l.light_energy = 2.2 * strength * _lit
		l.visible = _lit > 0.01
	# Автоматоны поворачивают головы, как часовые
	for h in _automaton_heads:
		h[0].rotation.y = sin(_time * 0.6 + h[1]) * 0.9
	# Расчёты: стрелок иногда поправляет прицел, механик стучит ключом
	for a in _crew_arms:
		a[0].rotation.x = (sin(_time * 1.3 + a[1]) * 0.3 - 0.6) if a[2] else (sin(_time * 6.0 + a[1]) * 0.7 - 0.9)


# ---------------------------------------------------------------
# ПОМОЩНИКИ
# ---------------------------------------------------------------
func _circle(ang: float, r: float) -> Vector3:
	return castle.CENTER + Vector3(cos(ang), 0, sin(ang)) * r


func _mat(color: Color) -> StandardMaterial3D:
	# ИЗМЕНЕНО (22:27): латунь и чёрное железо — текстуры ChatGPT (заклёпки, патина, ржавчина)
	if color == BRASS:
		return TexLib.mat("brass")
	if color == IRON:
		return TexLib.mat("iron")
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.8
	return m


# Светящийся материал: цвет + emission с силой 2.5 — glow окружения даёт ореол
func _glow_mat(color: Color) -> StandardMaterial3D:
	var m := _mat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 2.5
	return m


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	(parent if parent else self).add_child(node)
	return node


func _glow_box(size: Vector3, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var node := _box(size, pos, color, parent)
	node.material_override = _glow_mat(color)
	return node


func _glow_sphere(radius: float, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	node.mesh = mesh
	node.material_override = _glow_mat(color)
	node.position = pos
	(parent if parent else self).add_child(node)
	return node


func _cyl(top: float, bottom: float, height: float, pos: Vector3, color: Color, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = maxf(height, 0.001)
	mesh.radial_segments = 10
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	(parent if parent else self).add_child(node)
	return node


func _cone(radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	return _cyl(0.0, radius, height, pos, color)


# ИЗМЕНЕНО 23.12, 05:00: полёт дирижабля вынесен в отдельную функцию (сейчас не вызывается — дирижабля нет)
func _update_airship(delta: float) -> void:
	if _goal == Vector3.ZERO or Vector2(_goal.x - _airship.position.x, _goal.z - _airship.position.z).length() < 3.0:
		var c: Vector3 = castle.CENTER
		var a := randf() * TAU
		var r := sqrt(randf()) * AIRSHIP_R                       # sqrt — точки равномерно по кругу
		_goal = Vector3(c.x + cos(a) * r, AIRSHIP_Y, c.z + sin(a) * r)
	var to := _goal - _airship.position
	var want := atan2(to.z, -to.x)                               # угол, при котором нос смотрит на цель
	var diff := wrapf(want - _airship.rotation.y, -PI, PI)
	_airship.rotation.y += clampf(diff, -AIRSHIP_TURN * delta, AIRSHIP_TURN * delta)
	var fwd := Vector3(-cos(_airship.rotation.y), 0, sin(_airship.rotation.y))
	var slow := clampf(1.0 - absf(diff) / PI, 0.3, 1.0)          # на крутом развороте летит медленнее
	_airship.position += fwd * AIRSHIP_SPEED * slow * delta
	_airship.position.y = AIRSHIP_Y + sin(_time * 0.7) * 0.25
	_airship.rotation.z = sin(_time * 0.5) * 0.04             # лёгкая качка на ветру
	if not _airship_shadow_off:
		_airship_shadow_off = true
		for mi in _airship.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for p in _propellers:
		p.rotate_object_local(Vector3.RIGHT, delta * 9.0)
