# maps.gd — ИЗМЕНЕНО (18.12.2026, 20:04, новый файл): КАРТЫ (места сражения).
#
# Каждая карта — это ОКРУЖЕНИЕ: цвет земли, что стоит по краям поля, что на дальнем краю
# (откуда выходят монстры), цвет неба и света, и особые правила:
#   forest — Тёмный лес: трава, кусты, ёлки. Монстры выходят из-за деревьев по всей ширине.
#   caves  — Каменные пещеры: каменистая земля, валуны, скалы. Монстры выходят из ПЕЩЕРЫ в центре
#            и расходятся по полю.
#   snow   — Снежный перевал: снег, заснеженные ёлки, падает снег. Снег ЗАМЕДЛЯЕТ наземных монстров (−20%).
#   swamp  — Туманное болото: тёмная топь, лужи, мёртвые деревья, туман над полем.
#
# Режим = 10 волн на одной карте. Прошёл 10 волн → «Карта пройдена!» → следующая (случайная, другая).
#
# Всё рисуется из простых фигур (как раньше лес) — позже заменим моделями по скетчам.
extends RefCounted
const Blockers = preload("res://scripts/td/blockers.gd")   # ИЗМЕНЕНО 24.12, 20:00: препятствия для зомби
const MeshMerge = preload("res://scripts/castle/mesh_merge.gd")
const GrassField = preload("res://scripts/castle/grass_field.gd")   # ИЗМЕНЕНО 24.12, 02:50

const ORDER := ["forest", "caves", "snow", "swamp"]

# name — ключ перевода; ground — цвет земли; sky — цвет фона; ambient — цвет рассеянного света;
# sun — цвет солнца; spawn — "wide" (по всей ширине) или "cave" (из центра); slow — множитель скорости
# наземных врагов; edge_z — где начинается «дальний край» (лес/скалы).
# ИЗМЕНЕНО (решение Никиты 21.12, 20:51): ВЕЧЕРНЕЕ НАСТРОЕНИЕ. Земля приглушённее, тени голубоватые
# (ambient), солнце низкое и тёплое; fog — холодная дымка над полем (цвет и плотность для каждой карты).
# ИЗМЕНЕНО 23.12, 02:50 (Last Wall): карты мира зомби. id прежние (их хранят настройки и сохранения), смысл новый:
#   forest = МЁРТВЫЙ ПРИГОРОД (дорога, брошенные машины, разрушенные дома),
#   caves  = ЗАБРОШЕННЫЙ КАРЬЕР, snow = ЗАМЁРЗШАЯ ТРАССА, swamp = ОТРАВЛЕННОЕ БОЛОТО (лужи кислоты).
# ground_tex — текстура земли от ChatGPT (кладётся трипланарно, плитка ground_tile метров).
# Свет холоднее и серее, чем в фэнтези-версии: пасмурный вечер после конца света.
const MAPS := {
	# ИЗМЕНЕНО 24.12, 19:20: когда солнце наконец засветило сверху, земля стала «апельсиновой» — тёплое
	#   солнце × охристая текстура. Солнце нейтральнее, земля чуть серее (пыльный пригород, а не пустыня).
	"forest": {"name": "Dark Forest", "ground": Color(0.7, 0.73, 0.75), "sky": Color(0.2, 0.22, 0.24),
		"ambient": Color(0.5, 0.55, 0.62), "sun": Color(0.95, 0.92, 0.86), "fog": Color(0.3, 0.32, 0.34), "fog_density": 0.006,
		"spawn": "wide", "slow": 1.0, "edge_z": -33.0, "ground_tex": "t7_ground_field", "ground_tile": 9.0},   # ИЗМЕНЕНО 24.12, 22:55: земля от ChatGPT (задание 3)
	"caves": {"name": "Stone Caves", "ground": Color(0.6, 0.58, 0.55), "sky": Color(0.18, 0.18, 0.2),
		"ambient": Color(0.55, 0.58, 0.66), "sun": Color(0.95, 0.85, 0.7), "fog": Color(0.25, 0.26, 0.3), "fog_density": 0.006,
		"spawn": "cave", "slow": 1.0, "edge_z": -33.0, "ground_tex": "tex_gravel", "ground_tile": 3.0},
	"snow": {"name": "Frozen Pass", "ground": Color(0.74, 0.78, 0.86), "sky": Color(0.42, 0.48, 0.58),
		"ambient": Color(0.6, 0.68, 0.85), "sun": Color(0.95, 0.9, 0.85), "fog": Color(0.55, 0.6, 0.7), "fog_density": 0.005,
		"spawn": "wide", "slow": 0.8, "edge_z": -33.0},
	"swamp": {"name": "Misty Swamp", "ground": Color(0.42, 0.45, 0.3), "sky": Color(0.15, 0.19, 0.16),
		"ambient": Color(0.45, 0.6, 0.5), "sun": Color(0.8, 0.85, 0.6), "fog": Color(0.28, 0.36, 0.28), "fog_density": 0.009,
		"spawn": "wide", "slow": 1.0, "edge_z": -33.0, "ground_tex": "tex_ground_dry", "ground_tile": 5.0},
}


# Случайная карта, но НЕ та же самая, что была (чтобы после победы было что-то новое)
static func random_other(current: String) -> String:
	var options: Array = ORDER.filter(func(id): return id != current)
	return options.pick_random()


# Построить карту в мире game (это Node3D главной сцены).
static func build(game: Node3D, map_id: String) -> void:
	var map: Dictionary = MAPS.get(map_id, MAPS["forest"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_id)   # одинаковая расстановка при каждом запуске этой карты
	Blockers.clear()          # ИЗМЕНЕНО 24.12, 20:00: новый бой — новый список препятствий
	_setup_light(game, map)
	_paint_ground(game, map, rng)
	match map_id:
		"caves":
			_build_caves(game, map, rng)
		"snow":
			_build_snow(game, map, rng)
		"swamp":
			_build_swamp(game, map, rng)
		_:
			_build_forest(game, map, rng)
	# ИЗМЕНЕНО 24.12, 02:50 (Никита: «как будто везде продолжение земли»): по бокам поля и за стеной —
	#   заросли травы и кустов (тот же MultiMesh, что у базы: одна отрисовка). Полоса, по которой идут
	#   зомби (±10 м), остаётся чистой — иначе трава закрывала бы врагов. На снегу и в пещерах травы нет.
	if map_id != "snow" and map_id != "caves":
		var ok := func(p: Vector3) -> bool:
			# ИЗМЕНЕНО 24.12, 03:45: за стеной теперь наша база (battle_base.gd) — внутри неё травы нет
			if absf(p.x) < 18.5 and p.z > 6.0 and p.z < 50.0:
				return false
			return absf(p.x) > 10.5 or p.z > 12.0
		GrassField.build(game, Rect2(-70.0, -95.0, 140.0, 130.0), 4500, hash(map_id) + 7, ok,
			Vector3(0.6, 0.2, 0.2) if map_id != "swamp" else Vector3(0.2, 0.2, 0.6), 1.5)


# --- Свет и небо: меняем то, что уже есть в main.tscn (WorldEnvironment и Sun) ---
static func _setup_light(game: Node3D, map: Dictionary) -> void:
	var env_node := game.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env_node and env_node.environment:
		var env := env_node.environment.duplicate() as Environment   # копия, чтобы не портить файл сцены
		# ИЗМЕНЕНО 24.12, 02:45 (Никита: «не должно быть видно, где кончается карта — земля бесконечная»):
		#   фон = цвет тумана. Далеко туман полностью закрашивает землю ЭТИМ ЖЕ цветом, поэтому граница
		#   «земля → фон» не видна — кажется, что земля уходит за горизонт.
		env.background_color = map.fog
		env.ambient_light_color = map.ambient
		# ИЗМЕНЕНО 24.12, 18:30 (Никита: «туманка, пластиково»): заливка 0.65 → 0.55 (солнце светило снизу — см. ниже),
		#   теперь тени темнее освещённых мест — появился объём.
		# ИЗМЕНЕНО 26.12.2026, 12:00 (Никита: «землю в бою не прорисовал»): картинка на земле БЫЛА, но из-за слабого света её не видно —
		#   поле казалось чёрным. Заливка 0.55 → 1.0, солнце (ниже) 1.2 → 2.1: видны земля, трава и сами зомби.
		env.ambient_light_energy = 1.0
		env.fog_light_color = map.fog
		env.glow_enabled = true                      # вспышки выстрелов, огонь, эфир «светятся»
		env.glow_intensity = 0.8
		env.glow_hdr_threshold = 0.9
		# ИЗМЕНЕНО 24.12, 18:00: общий вид (Look): туман только ДАЛЬШЕ 40 м (поле боя чистое), к 150 м —
		#   полностью цвет фона (край земли не виден); AgX + контраст + насыщенность. map.fog_density больше не нужен.
		# ИЗМЕНЕНО 26.12.2026, 12:15: яркость кадра (последнее число) 1.0 → 1.5 — на телефоне днём поле было почти чёрным
		Look.apply(env, 45.0, 160.0, 1.0, 1.1, 1.05, 1.5)
		env_node.environment = env
	var sun := game.get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.light_color = map.sun
		sun.light_energy = 2.1    # ИЗМЕНЕНО 24.12, 18:30 (солнце теперь светит сверху — сильнее не нужно)
		# ИЗМЕНЕНО 24.12, 18:20 — ГЛАВНЫЙ БАГ «мутной» картинки боя: солнце из main.tscn светило СНИЗУ ВВЕРХ
		#   (направление y = +0.67). Земля, стены и зомби не получали солнечного света вообще — только слабую
		#   заливку, поэтому всё было тёмным и плоским, а теней почти не было.
		#   Теперь задаём направление явно: Basis.looking_at(dir) поворачивает свет так, что его −Z («куда светит»)
		#   смотрит вдоль dir. dir: вниз (y −0.75), чуть влево (x −0.35) и к камере (z +0.55) —
		#   ИЗМЕНЕНО 18:30: свет СБОКУ-СПЕРЕДИ (x −0.6, z −0.3): фасады домов, обращённые к камере, освещены,
		#   а тени падают влево и чуть вверх — длинные, хорошо видны сверху.
		var dir := Vector3(-0.6, -0.72, -0.3).normalized()
		sun.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), sun.global_position)


# --- Земля: основной цвет + пятна чуть светлее/темнее, чтобы не было «одной краски» ---
static func _paint_ground(game: Node3D, map: Dictionary, rng: RandomNumberGenerator) -> void:
	var ground := game.get_node_or_null("Ground") as MeshInstance3D
	if ground:
		# ИЗМЕНЕНО 24.12, 02:45: земля 1200 × 1200 м (было 140) — края нет ни при каком повороте/отдалении камеры.
		#   Это всё равно 2 треугольника, телефону без разницы; текстура трипланарная — тайлится сама.
		var big := PlaneMesh.new()
		big.size = Vector2(1200, 1200)
		ground.mesh = big
		ground.material_override = _mat(map.ground, 1.0)
		if map.has("ground_tex"):   # ИЗМЕНЕНО 23.12, 02:50 (Last Wall): земля с картинкой, оттенок = цвет карты
			ground.material_override = _field(map.ground_tex, map.ground_tile, map.ground)
			return                  # пятна-диски не нужны: у текстуры свои пятна и трещины
	for k in 40:
		var r := rng.randf_range(1.2, 3.5)
		var patch := _disc(r, 0.02, _mat(map.ground.darkened(rng.randf_range(-0.15, 0.2)), 1.0))
		patch.position = Vector3(rng.randf_range(-14, 14), 0.01, rng.randf_range(-34, 2))
		game.add_child(patch)


# ===============================================================
# 1. ТЁМНЫЙ ЛЕС (как было)
# ===============================================================
static func _build_forest(game: Node3D, map: Dictionary, rng: RandomNumberGenerator) -> void:
	_build_suburb(game, map, rng)   # ИЗМЕНЕНО 23.12, 02:50 (Last Wall): «лес» теперь пригород
	return
	var bush_mat := _mat(Color(0.17, 0.3, 0.12))
	for k in 26:
		var side := -1.0 if k % 2 == 0 else 1.0
		_add_bush(game, Vector3(side * rng.randf_range(7.5, 13.0), 0, rng.randf_range(-32, 1)), rng.randf_range(0.5, 0.9), bush_mat, rng)
	_pine_rows(game, map.edge_z, rng, Color(0.08, 0.2, 0.1), false)
	_dark_band(game, map.edge_z, Color(0.03, 0.04, 0.03))


# ===============================================================
# 2. КАМЕННЫЕ ПЕЩЕРЫ: валуны по краям, стена скал на дальнем краю, тёмный вход в пещеру в центре
# ===============================================================
static func _build_caves(game: Node3D, map: Dictionary, rng: RandomNumberGenerator) -> void:
	# ИЗМЕНЕНО 23.12, 02:50 (Last Wall): карьер: бочки и бетонные блоки у края
	for k in 6:
		_add_barrel(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(8, 13), 0, rng.randf_range(-28, -4)), rng, false)
	for k in 5:
		_add_barrier(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(6, 12), 0, rng.randf_range(-26, -6)), rng.randf_range(-0.5, 0.5))
	var rock_mat := _mat(Color(0.45, 0.42, 0.4))
	var rock_dark := _mat(Color(0.3, 0.28, 0.27))
	# Валуны и груды камней по краям поля
	for k in 24:
		var side := -1.0 if k % 2 == 0 else 1.0
		var pos := Vector3(side * rng.randf_range(7.5, 13.5), 0, rng.randf_range(-31, 1))
		for n in rng.randi_range(1, 3):
			_add_rock(game, pos + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8)),
				rng.randf_range(0.4, 1.1), rock_mat if n % 2 == 0 else rock_dark, rng)
	# Скалы: ряд огромных валунов вдоль дальнего края, кроме прохода в центре (там пещера)
	var x := -17.0
	while x < 17.0:
		if absf(x) > 2.6:
			for layer in 2:
				_add_rock(game, Vector3(x + rng.randf_range(-0.5, 0.5), layer * 2.2, map.edge_z - 1.0 - layer * 1.5 + rng.randf_range(-0.6, 0.6)),
					rng.randf_range(1.6, 2.4), rock_dark if layer == 1 else rock_mat, rng)
		x += rng.randf_range(2.0, 2.8)
	# Пещера: каменная арка вокруг чёрного проёма
	var cave_z: float = map.edge_z - 1.5
	for a in 9:
		var angle := PI * a / 8.0
		_add_rock(game, Vector3(cos(angle) * 2.8, sin(angle) * 3.0, cave_z), rng.randf_range(1.0, 1.4), rock_dark, rng)
	var hole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.4
	cyl.bottom_radius = 2.4
	cyl.height = 0.4
	cyl.radial_segments = 20
	hole.mesh = cyl
	hole.material_override = _mat(Color(0.01, 0.01, 0.01), 1.0, true)
	hole.rotation.x = PI / 2          # диск «стоит» вертикально — получается чёрный круглый вход
	hole.position = Vector3(0, 1.2, cave_z - 0.4)
	hole.scale = Vector3(1, 1, 1.3)
	game.add_child(hole)
	_dark_band(game, map.edge_z - 3.0, Color(0.05, 0.045, 0.04))


# ===============================================================
# 3. СНЕЖНЫЙ ПЕРЕВАЛ: снег, заснеженные ёлки, сугробы, падающий снег. Снег замедляет монстров.
# ===============================================================
static func _build_snow(game: Node3D, map: Dictionary, rng: RandomNumberGenerator) -> void:
	# ИЗМЕНЕНО 23.12, 02:50 (Last Wall): трасса: заснеженный асфальт посередине и брошенные машины
	_road(game, 7.0, Color(0.8, 0.84, 0.9))
	for k in 6:
		_add_car(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(4.5, 11.5), 0, rng.randf_range(-30, -6)), rng, true)
	var drift_mat := _mat(Color(0.95, 0.97, 1.0))
	var rock_mat := _mat(Color(0.5, 0.52, 0.56))
	for k in 22:
		var side := -1.0 if k % 2 == 0 else 1.0
		var pos := Vector3(side * rng.randf_range(7.5, 13.5), 0, rng.randf_range(-31, 1))
		if k % 3 == 0:
			_add_rock(game, pos, rng.randf_range(0.5, 0.9), rock_mat, rng)
			_add_bush(game, pos + Vector3(0, 0.4, 0), 0.5, drift_mat, rng)   # снежная шапка на камне
		else:
			_add_bush(game, pos, rng.randf_range(0.6, 1.0), drift_mat, rng)   # сугроб
	_pine_rows(game, map.edge_z, rng, Color(0.12, 0.25, 0.18), true)
	_dark_band(game, map.edge_z, Color(0.7, 0.75, 0.82))
	# Падающий снег: частицы над полем падают медленно, с лёгким ветром
	var snow := CPUParticles3D.new()
	snow.amount = 220
	snow.lifetime = 7.0
	snow.preprocess = 7.0                         # снег уже идёт, когда игра началась
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(16, 0.5, 20)
	snow.direction = Vector3(0.3, -1, 0)
	snow.spread = 15.0
	snow.gravity = Vector3(0.2, -1.2, 0)
	snow.initial_velocity_min = 0.5
	snow.initial_velocity_max = 1.2
	var flake := SphereMesh.new()
	flake.radius = 0.06
	flake.height = 0.12
	flake.radial_segments = 4
	flake.rings = 2
	flake.material = _mat(Color(1, 1, 1), 1.0, true)
	snow.mesh = flake
	snow.position = Vector3(0, 9, -14)
	game.add_child(snow)


# ===============================================================
# 4. ТУМАННОЕ БОЛОТО: лужи тёмной воды, мёртвые деревья, полосы тумана над полем
# ===============================================================
static func _build_swamp(game: Node3D, map: Dictionary, rng: RandomNumberGenerator) -> void:
	# ИЗМЕНЕНО 23.12, 02:50 (Last Wall): лужи кислоты (decal_acid от ChatGPT) и бочки с отходами
	for k in 14:
		_ground_decal(game, "decal_acid", Vector3(rng.randf_range(-13, 13), 0.04, rng.randf_range(-31, -4)), rng.randf_range(2.0, 4.0), rng)
	for k in 8:
		_add_barrel(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(8, 13), 0, rng.randf_range(-30, -3)), rng, true)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.1, 0.18, 0.16, 0.85)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.metallic = 0.6
	water.roughness = 0.1
	for k in 14:
		var pool := _disc(rng.randf_range(1.0, 2.6), 0.03, water)
		var side := -1.0 if k % 2 == 0 else 1.0
		pool.position = Vector3(side * rng.randf_range(4.0, 13.0), 0.03, rng.randf_range(-30, 0))
		pool.scale.x = rng.randf_range(1.0, 1.8)
		game.add_child(pool)
	var bark := _mat(Color(0.2, 0.17, 0.13))
	for k in 16:
		var side := -1.0 if k % 2 == 0 else 1.0
		_add_dead_tree(game, Vector3(side * rng.randf_range(8.0, 14.0), 0, rng.randf_range(-31, 0)), rng.randf_range(0.8, 1.4), bark, rng)
	var x := -16.0
	while x < 16.0:
		_add_dead_tree(game, Vector3(x, 0, map.edge_z - rng.randf_range(0, 4)), rng.randf_range(1.3, 2.0), bark, rng)
		x += rng.randf_range(1.5, 2.5)
	_dark_band(game, map.edge_z, Color(0.06, 0.08, 0.06))
	# Туман: несколько полупрозрачных слоёв над землёй, гуще к дальнему краю
	for n in 4:
		var fog := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(40, 10)
		fog.mesh = plane
		fog.material_override = _mat(Color(0.75, 0.82, 0.75, 0.12 + n * 0.05), 1.0, true)
		fog.position = Vector3(0, 0.6 + n * 0.3, map.edge_z + 6 - n * 3)
		fog.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		game.add_child(fog)


# ===============================================================
# ПОМОЩНИКИ — простые фигуры
# ===============================================================
static func _mat(color: Color, roughness: float = 1.0, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func _disc(radius: float, height: float, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = height
	cyl.radial_segments = 12
	node.mesh = cyl
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


# Куст / сугроб = 3 сплющенных шара
static func _add_bush(game: Node3D, pos: Vector3, size: float, mat: Material, rng: RandomNumberGenerator) -> void:
	for k in 3:
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		var r := size * rng.randf_range(0.6, 1.0)
		sphere.radius = r
		sphere.height = r * 1.5
		sphere.radial_segments = 8
		sphere.rings = 4
		ball.mesh = sphere
		ball.material_override = mat
		ball.position = pos + Vector3(rng.randf_range(-0.4, 0.4) * size, r * 0.6, rng.randf_range(-0.4, 0.4) * size)
		game.add_child(ball)


# Камень = икосфера-«шар» с малым числом граней, сплюснутая и повёрнутая случайно
static func _add_rock(game: Node3D, pos: Vector3, size: float, mat: Material, rng: RandomNumberGenerator) -> void:
	var rock := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = size
	sphere.height = size * 2.0
	sphere.radial_segments = 6      # мало граней → «колотый» камень, а не гладкий шар
	sphere.rings = 3
	rock.mesh = sphere
	rock.material_override = mat
	rock.position = pos + Vector3(0, size * 0.5, 0)
	rock.scale = Vector3(rng.randf_range(0.8, 1.3), rng.randf_range(0.6, 0.9), rng.randf_range(0.8, 1.3))
	rock.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
	game.add_child(rock)


# Ряды ёлок вдоль дальнего края. snowy — белые шапки на ёлках.
static func _pine_rows(game: Node3D, edge_z: float, rng: RandomNumberGenerator, needles: Color, snowy: bool) -> void:
	for row in 4:
		var z_row := edge_z - row * 2.6
		var shade := 0.85 - row * 0.2
		var x := -16.0 + rng.randf_range(0, 1.5)
		while x < 16.0:
			_add_tree(game, Vector3(x, 0, z_row + rng.randf_range(-1.0, 1.0)), rng.randf_range(1.1, 1.6), shade, needles, snowy)
			x += rng.randf_range(1.6, 2.4)


# Ёлка = ствол + 2 конуса (+ снежная шапка)
static func _add_tree(game: Node3D, pos: Vector3, size: float, shade: float, needles: Color, snowy: bool) -> void:
	var trunk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.15 * size
	cyl.bottom_radius = 0.2 * size
	cyl.height = 1.0 * size
	cyl.radial_segments = 6
	trunk.mesh = cyl
	trunk.material_override = _mat(Color(0.22, 0.15, 0.1) * shade)
	trunk.position = pos + Vector3(0, 0.5 * size, 0)
	game.add_child(trunk)
	var needle_mat := _mat(needles * shade)
	for k in 2:
		var cone := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = (1.1 - k * 0.3) * size
		c.height = (1.8 - k * 0.3) * size
		c.radial_segments = 7
		cone.mesh = c
		cone.material_override = needle_mat
		cone.position = pos + Vector3(0, (1.6 + k * 1.0) * size, 0)
		game.add_child(cone)
	if snowy:
		var cap := MeshInstance3D.new()
		var c2 := CylinderMesh.new()
		c2.top_radius = 0.0
		c2.bottom_radius = 0.55 * size
		c2.height = 0.8 * size
		c2.radial_segments = 7
		cap.mesh = c2
		cap.material_override = _mat(Color(0.95, 0.97, 1.0))
		cap.position = pos + Vector3(0, 3.0 * size, 0)
		game.add_child(cap)


# Мёртвое дерево: кривой ствол + 3 голые ветки под углом
static func _add_dead_tree(game: Node3D, pos: Vector3, size: float, mat: Material, rng: RandomNumberGenerator) -> void:
	var trunk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08 * size
	cyl.bottom_radius = 0.22 * size
	cyl.height = 3.0 * size
	cyl.radial_segments = 6
	trunk.mesh = cyl
	trunk.material_override = mat
	trunk.position = pos + Vector3(0, 1.5 * size, 0)
	trunk.rotation.z = rng.randf_range(-0.15, 0.15)
	game.add_child(trunk)
	for k in 3:
		var branch := MeshInstance3D.new()
		var b := CylinderMesh.new()
		b.top_radius = 0.02 * size
		b.bottom_radius = 0.07 * size
		b.height = 1.2 * size
		b.radial_segments = 5
		branch.mesh = b
		branch.material_override = mat
		var angle := rng.randf() * TAU
		branch.position = pos + Vector3(cos(angle) * 0.35 * size, (1.6 + k * 0.5) * size, sin(angle) * 0.35 * size)
		branch.rotation = Vector3(sin(angle) * 0.9, 0, -cos(angle) * 0.9)
		game.add_child(branch)


# Тёмная полоса за краем поля — «туда, откуда всё приходит»
static func _dark_band(game: Node3D, edge_z: float, color: Color) -> void:
	var dark := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 30)
	dark.mesh = plane
	dark.material_override = _mat(color, 1.0, true)
	dark.position = Vector3(0, 0.03, edge_z - 20)
	game.add_child(dark)



# ===============================================================
# ИЗМЕНЕНО 23.12, 02:50 (Last Wall): МЁРТВЫЙ ПРИГОРОД
# По центру поля — асфальтовая дорога к воротам базы. По бокам — брошенные машины, бетонные блоки,
# бочки, столбы с оборванными проводами. На дальнем краю — ряд разрушенных домов (оттуда идут зомби),
# между домами просветы, за ними — тёмная полоса (туда уходит туман).
# ===============================================================
static func _build_suburb(game: Node3D, map: Dictionary, rng: RandomNumberGenerator) -> void:
	_road(game, 7.0, Color(0.85, 0.85, 0.85))
	# машины: на обочинах и одна-две прямо на дороге (зомби их обходят — физика толпы не нужна, они низкие)
	for k in 8:
		var side := -1.0 if k % 2 == 0 else 1.0
		_add_car(game, Vector3(side * rng.randf_range(4.8, 12.0), 0, rng.randf_range(-29, -5)), rng, false)
	# ИЗМЕНЕНО 26.12.2026, 15:08: зомби теперь лазают (enemy.gd → _climb_look), поэтому одну машину, блок и две бочки ставим прямо на их пути
	_add_car(game, Vector3(rng.randf_range(1.6, 3.2) * (1.0 if rng.randf() < 0.5 else -1.0), 0, rng.randf_range(-21, -14)), rng, false)
	_add_barrier(game, Vector3(rng.randf_range(-4.5, 4.5), 0, rng.randf_range(-11.5, -9.5)), rng.randf_range(-0.3, 0.3))
	for k in 2:
		_add_barrel(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(1.0, 5.0), 0, rng.randf_range(-26, -8)), rng, false)
	for k in 6:
		_add_barrier(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(6.0, 12.5), 0, rng.randf_range(-27, -3)), rng.randf_range(-0.6, 0.6))
	for k in 10:
		_add_barrel(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(7.0, 13.5), 0, rng.randf_range(-30, -2)), rng, false)
	# столбы вдоль дороги, некоторые накренились
	# ИЗМЕНЕНО 24.12, 23:20 (ChatGPT, задание 3, часть B): столбы — 3D-модели (деревянные; каждый 4-й — бетонный
	#   с трансформатором), между соседними на одной стороне — провисшие провода (некоторые оборваны).
	for side in [-1.0, 1.0]:
		var line: Array = []
		for k in 5:
			line.append(_add_pole(game, Vector3(side * 4.2, 0, -6.0 - k * 6.0), rng, k == 2))
		_add_wires(game, line, rng)
	# трансформаторная будка у домов и два сломанных фонаря у стены
	_add_prop(game, "pr_substation", Vector3(-10.5, 0, -24.0), 0.25, Vector2(2.2, 1.8))
	_add_prop(game, "pr_substation", Vector3(11.0, 0, -12.0), -0.4, Vector2(2.2, 1.8))
	_add_prop(game, "pr_street_lamp", Vector3(-5.6, 0, -2.5), PI, Vector2(0.5, 0.5))
	_add_prop(game, "pr_street_lamp", Vector3(5.6, 0, -2.0), 0.0, Vector2(0.5, 0.5))
	# пятна крови на асфальте
	for k in 6:
		_ground_decal(game, "decal_blood_dark", Vector3(rng.randf_range(-3, 3), 0.05 + ROAD_Y, rng.randf_range(-28, -4)), rng.randf_range(1.2, 2.2), rng)
	# дома на дальнем краю, в 2 ряда
	for row in 2:
		var x := -17.0 + rng.randf_range(0, 1.0)
		while x < 17.0:
			if absf(x) > 4.5 or row == 1:   # в первом ряду — проезд для дороги
				_add_house(game, Vector3(x, 0, map.edge_z - 2.0 - row * 7.0), rng, 0.85 - row * 0.25, row == 0)
			x += rng.randf_range(6.0, 8.0)
	_suburb_trees(game, rng)    # ИЗМЕНЕНО 24.12, 22:45: деревья и кусты от ChatGPT (tree_sprites.gd)
	_ground_detail(game, rng)   # ИЗМЕНЕНО 24.12, 20:50: земля «прорисована»: грязь, лужи, сено, копоть, трещины
	# ИЗМЕНЕНО 24.12, 19:25: чёрную полосу за домами убрал — земля теперь бесконечная, край прятать не нужно,
	#   а с чистым ближним туманом полоса стала видна как чёрная дыра за домами.


# ИЗМЕНЕНО 24.12, 22:45 (ChatGPT, задание 3, часть A): деревья и кусты по краям поля боя и за домами.
#   На поле (|x| < 10) деревьев нет — не закрывают зомби; не ставим внутрь домов (Blockers.push_out).
#   Ближе к стене — сухие кусты и мёртвые/горелые деревья, дальше и за домами — живые.
const TreeSprites = preload("res://scripts/td/tree_sprites.gd")

static func _suburb_trees(game: Node3D, rng: RandomNumberGenerator) -> void:
	var items: Array = []
	var tries := 0
	while items.size() < 22 and tries < 400:   # ИЗМЕНЕНО 25.12, 01:15 (Никита: «меньше деревьев»): 46 → 22
		tries += 1
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var p := Vector3(side * rng.randf_range(11.0, 30.0), 0, rng.randf_range(-55.0, 6.0))
		if Blockers.push_out(Vector2(p.x, p.z), 1.5) != Vector2.ZERO:
			continue
		var near := p.z > -25.0 and absf(p.x) < 18.0
		var pool: Array = ["bush_dry", "bush_green", "tree_dead_oak", "tree_burnt", "tree_half_dead"] if near \
			else ["tree_oak_green", "tree_birch", "tree_poplar", "tree_pine", "tree_dead_pine", "tree_half_dead", "bush_green"]
		items.append([p, pool[rng.randi() % pool.size()]])
		if not String(items[-1][1]).begins_with("bush"):
			Blockers.add_rect(p, Vector2(0.6, 0.6), 0.0)   # ИЗМЕНЕНО 25.12: ствол — препятствие
	# пара кустов прямо у обочины поля — живее (низкие, зомби не закрывают)
	for k in 4:                                   # ИЗМЕНЕНО 25.12: 8 → 4
		var side2 := -1.0 if k % 2 == 0 else 1.0
		var q := Vector3(side2 * rng.randf_range(9.6, 11.0), 0, rng.randf_range(-28.0, -4.0))
		if Blockers.push_out(Vector2(q.x, q.z), 1.0) == Vector2.ZERO:
			items.append([q, "bush_dry" if rng.randf() < 0.5 else "bush_green"])
	TreeSprites.scatter(game, items, rng)


# ИЗМЕНЕНО 24.12, 20:50 (Никита: «землю прорисовать, не сильно»). Пятна на земле: грязь, лужи, клочья сена,
#   копоть, воронки — на обочинах; трещины и пара луж — на самой дороге. Не много и полупрозрачно,
#   чтобы земля перестала быть «одной краской», но не стала пёстрой.
# Как дёшево: для КАЖДОЙ картинки один MultiMeshInstance3D — все её копии (5–12 штук) рисуются
#   ОДНОЙ командой. Каждая копия — плоский квадрат со своим поворотом и размером (Transform3D).
#   Высота у разных картинок чуть разная (0.02…0.05 м), чтобы пятна не мерцали друг сквозь друга.
# ИЗМЕНЕНО 24.12, 22:55 (ChatGPT, задание 3, часть C): новые пятна — decals/*.png. Путь теперь полный (без .png).
const DETAIL := [
	["decals/mud_1", 7, 1.8, 3.4, "side", 0.85, 0.021],
	["decals/mud_2", 6, 1.6, 3.0, "side", 0.85, 0.022],
	["decals/dry_grass_patch", 6, 1.4, 2.6, "side", 0.75, 0.023],
	["decals/moss_patch", 4, 1.2, 2.2, "side", 0.8, 0.024],
	["decals/rubble", 3, 1.4, 2.4, "side", 0.8, 0.025],
	["decals/debris_paper", 3, 1.2, 2.0, "side", 0.75, 0.026],
	["decals/crater_small", 3, 2.0, 3.2, "side", 0.95, 0.027],
	["decals/puddle_1", 3, 1.6, 2.8, "side", 0.85, 0.028],
	["decals/puddle_oil", 2, 1.4, 2.2, "road", 0.85, 0.029],
	["decals/puddle_2", 2, 1.2, 2.0, "road", 0.85, 0.030],
	["decals/pothole_1", 3, 1.2, 1.8, "road", 0.95, 0.031],
	["decals/pothole_2", 2, 1.0, 1.6, "road", 0.95, 0.032],
	["decals/asphalt_crack", 6, 1.6, 2.6, "road", 0.8, 0.033],
	["decals/oil_stain", 3, 1.2, 2.0, "road", 0.8, 0.034],
	["decals/manhole", 1, 1.1, 1.1, "road", 1.0, 0.035],
	["decals/glass_shards", 2, 0.9, 1.4, "road", 0.7, 0.036],
	["decals/mud_tracks", 3, 2.5, 3.5, "side", 0.75, 0.037],
	["decals/blood_pool", 2, 1.4, 2.0, "road", 0.9, 0.038],
	["decals/blood_drag", 3, 1.6, 2.6, "road", 0.9, 0.039],
	["decals/blood_footprints", 2, 1.4, 2.0, "road", 0.9, 0.040],
	["decals/blood_splatter_1", 3, 0.9, 1.6, "road", 0.9, 0.041],
	["decals/blood_splatter_2", 3, 0.9, 1.6, "side", 0.9, 0.042],
]

static func _ground_detail(game: Node3D, rng: RandomNumberGenerator) -> void:
	for d in DETAIL:
		var file: String = d[0]
		if not ResourceLoader.exists("res://assets/textures/%s.png" % file):
			continue
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://assets/textures/%s.png" % file)
		# ИЗМЕНЕНО 24.12, 23:30: картинки ChatGPT светлее нашей земли (белёсые пятна) — приглушаем цвет на 30 %,
		#   кровь — только на 10 % (она и так тёмная).
		var dim := 0.9 if file.contains("blood") else 0.68
		mat.albedo_color = Color(dim, dim * 0.97, dim * 0.93, d[5])
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.roughness = 0.35 if file.contains("puddle") else 1.0   # лужи блестят
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = plane
		mm.instance_count = d[1]
		for i in d[1]:
			var x: float
			var lift := 0.0
			if d[4] == "road":
				x = rng.randf_range(-3.0, 3.0)
				lift = ROAD_Y             # ИЗМЕНЕНО 25.12, 00:45: пятна на дороге — поверх поднятого асфальта
			else:
				x = (-1.0 if rng.randf() < 0.5 else 1.0) * rng.randf_range(4.5, 16.0)
			var z := rng.randf_range(-32.0, -2.0)
			var sz := rng.randf_range(d[2], d[3])
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sz, 1.0, sz * rng.randf_range(0.8, 1.2)))
			mm.set_instance_transform(i, Transform3D(basis, Vector3(x, d[6] + lift, z)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		game.add_child(mmi)


# Материал с картинкой. Трипланарно в мировых координатах: картинка «ложится» на любую форму
# без UV, tile — сколько метров занимает одна копия картинки, tint — оттенок (умножается на картинку).
static func _tex(file: String, tile: float, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/%s.png" % file)
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / tile
	m.roughness = 1.0
	return m


# ЗЕМЛЯ ПОЛЯ (ИЗМЕНЕНО 26.12.2026, 12:30, новая функция; Никита: «земля в бою не прорисована»).
#   Почему раньше казалась одним цветом: картинка земли очень ровная, и с высоты камеры мелкие камешки сливаются.
#   Глазу нужны КРУПНЫЕ пятна. Поэтому смешиваем три картинки по «маске» (ground_mask.png — три чёрно-белых узора в одном файле):
#     красный  — где сухая трава, зелёный — где светлее и темнее (пятна в 10–20 м), синий — где сырая глина.
#   Почему быстрее: старый способ (трипланарный) читал картинку с трёх сторон, а земля плоская — хватает одного взгляда сверху.
#   file, tile, tint — главная картинка, сколько метров она занимает и её оттенок.
static func _field(file: String, tile: float, tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/td/field.gdshader")
	m.set_shader_parameter("dirt", load("res://assets/textures/%s.png" % file))
	m.set_shader_parameter("grass", load("res://assets/textures/t3_ground_grass_dead.png"))
	m.set_shader_parameter("mud", load("res://assets/textures/t7_ground_mud.png"))   # ИЗМЕНЕНО 26.12.2026, 12:45: грязь с лужами (ChatGPT)
	m.set_shader_parameter("mask", load("res://assets/textures/ground_mask.png"))
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("tint", tint)
	return m


static func _box(game: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_y: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	node.mesh = b
	node.material_override = mat
	node.position = pos
	node.rotation.y = rot_y
	game.add_child(node)
	return node


const ROAD_Y := 0.09          # ИЗМЕНЕНО 25.12, 00:45: высота поднятого асфальта (enemy.gd поднимает на неё зомби)
# Дорога: длинная полоса асфальта от дальнего края к воротам (ворота в центре стены, x = 0)
static func _road(game: Node3D, width: float, tint: Color) -> void:
	# ИЗМЕНЕНО 25.12, 00:45 (Никита: «дорожка в бою — это асфальт, ещё один слой, она должна быть немного
	#   поднята над землёй»): полотно толщиной 9 см (было 4) + бетонный бордюр по краям (13 см, шире 25 см).
	#   Боковые грани дороги и бордюра освещаются иначе, чем верх, — видна «ступенька», дорога лежит НА земле.
	_box(game, Vector3(width, ROAD_Y, 36.0), Vector3(0, ROAD_Y / 2.0, -16.0), _tex("t3_asphalt_old", 6.0, tint))
	var curb := _tex("tex_concrete", 2.0, Color(0.62, 0.61, 0.58))
	for side in [-1.0, 1.0]:
		_box(game, Vector3(0.25, 0.13, 36.0), Vector3(side * (width / 2.0 + 0.1), 0.065, -16.0), curb)


# Брошенная машина: кузов + кабина + 4 колеса. Ржавые цвета, иногда без колёс (лежит на днище),
# иногда перевёрнута. snowy — белая шапка на крыше.
const CAR_COLORS := [Color(0.45, 0.2, 0.15), Color(0.25, 0.3, 0.35), Color(0.5, 0.48, 0.42), Color(0.2, 0.25, 0.2), Color(0.55, 0.45, 0.25)]


static func _add_car(game: Node3D, pos: Vector3, rng: RandomNumberGenerator, snowy: bool) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rng.randf_range(-0.6, 0.6) + (PI if rng.randf() < 0.5 else 0.0)
	game.add_child(root)
	var paint := _mat(CAR_COLORS[rng.randi() % CAR_COLORS.size()], 0.7)
	var rust := _tex("tex_metal_rust", 1.5, Color(0.8, 0.7, 0.6))
	var glass := _mat(Color(0.08, 0.1, 0.12), 0.2)
	var flipped := rng.randf() < 0.2
	var lift := 0.35 if rng.randf() < 0.7 else 0.15
	_box(root, Vector3(1.8, 0.6, 4.2), Vector3(0, lift + 0.3, 0), paint)
	_box(root, Vector3(1.6, 0.55, 2.0), Vector3(0, lift + 0.87, -0.2), paint)
	_box(root, Vector3(1.62, 0.4, 1.9), Vector3(0, lift + 0.88, -0.2), glass)       # окна (тёмные, «выбитые»)
	_box(root, Vector3(1.85, 0.2, 0.6), Vector3(0, lift + 0.5, 1.9), rust)          # ржавый капот
	if lift > 0.2:
		for wx in [-0.85, 0.85]:
			for wz in [-1.3, 1.3]:
				var w := MeshInstance3D.new()
				var c := CylinderMesh.new()
				c.top_radius = 0.35
				c.bottom_radius = 0.35
				c.height = 0.25
				c.radial_segments = 10
				w.mesh = c
				w.material_override = _mat(Color(0.08, 0.08, 0.08))
				w.position = Vector3(wx, 0.35, wz)
				w.rotation.z = PI / 2
				root.add_child(w)
	if snowy:
		_box(root, Vector3(1.5, 0.15, 1.8), Vector3(0, lift + 1.2, -0.2), _mat(Color(0.95, 0.97, 1.0)))
	if flipped:
		root.rotation.z = PI
		root.position.y = 1.5 + lift
	# ИЗМЕНЕНО 26.12.2026, 15:08: по машине можно пройти: багажник и капот ниже, крыша выше; перевёрнутая — ровное днище. Детали машины склеиваем
	#   в один предмет, чтобы она могла качаться под зомби, а рисовалась по-прежнему за несколько команд.
	var segs := [[-2.2, 2.2, 1.5]] if flipped else [[-2.2, -1.2, lift + 0.6], [-1.2, 0.8, lift + 1.15], [0.8, 2.2, lift + 0.62]]
	Blockers.add_rect(pos, Vector2(1.9, 4.3), root.rotation.y, {"kind": "car", "node": root, "segs": segs, "max": 2})
	_keep_apart(game, root)


# Не склеивать предмет с землёй и домами: он будет двигаться (mesh_merge.gd пропускает всё, что лежит в метаданных)
static func _keep_apart(game: Node3D, n: Node3D) -> void:
	if n.get_child_count() > 0:
		MeshMerge.merge_static(n)
	var list: Array = game.get_meta("moving", [])
	list.append(n)
	game.set_meta("moving", list)


# Бетонный блок-отбойник (трапеция из двух брусков)
static func _add_barrier(game: Node3D, pos: Vector3, rot_y: float) -> void:
	var mat := _tex("tex_concrete", 2.0, Color(0.8, 0.8, 0.8))
	var base := _box(game, Vector3(2.0, 0.35, 0.7), pos + Vector3(0, 0.18, 0), mat, rot_y)
	Blockers.add_rect(pos, Vector2(2.0, 0.7), rot_y, {"kind": "block", "node": base, "segs": [[-0.4, 0.4, 0.9]], "max": 2})
	_box(game, Vector3(2.0, 0.55, 0.3), pos + Vector3(0, 0.62, 0), mat, rot_y)


# Бочка: ржавая или жёлтая «токсичная» (toxic — с зелёной светящейся крышкой)
static func _add_barrel(game: Node3D, pos: Vector3, rng: RandomNumberGenerator, toxic: bool) -> void:
	var b := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.32
	c.bottom_radius = 0.32
	c.height = 0.9
	c.radial_segments = 10
	b.mesh = c
	var col := Color(0.75, 0.6, 0.15) if (toxic or rng.randf() < 0.3) else Color(0.4, 0.22, 0.14)
	b.material_override = _mat(col, 0.7)
	b.position = pos + Vector3(0, 0.45, 0)
	var lying := rng.randf() < 0.3         # опрокинутая бочка
	if lying:
		b.rotation.z = PI / 2
		b.position.y = 0.32
	game.add_child(b)
	Blockers.add_rect(pos, Vector2(0.7, 0.7), 0.0, {"kind": "barrel", "node": b, "segs": [[-0.4, 0.4, 0.64 if lying else 0.9]], "max": 1})
	_keep_apart(game, b)
	if toxic:
		var lid := _mat(Color(0.49, 1.0, 0.23))
		lid.emission_enabled = true
		lid.emission = Color(0.49, 1.0, 0.23)
		lid.emission_energy_multiplier = 1.5
		_box(b, Vector3(0.45, 0.04, 0.45), Vector3(0, 0.46, 0), lid)


# ИЗМЕНЕНО 24.12, 23:20: СТОЛБ — модель (pr_pole_wood или pr_pole_transformer, ChatGPT задание 3).
#   Иногда накренён (поворот вокруг Z — вбок, поперёк дороги). Масштаб 0.8: модель 9 м → 7.2 м, по росту домов.
#   Возвращает сам столб — по его узлам Wire_L / Wire_R (точки на изоляторах) потом вешаем провода.
const POLE_WOOD := preload("res://assets/models/props/pr_pole_wood.glb")
const POLE_TRANSFORMER := preload("res://assets/models/props/pr_pole_transformer.glb")

static func _add_pole(game: Node3D, pos: Vector3, rng: RandomNumberGenerator, transformer: bool = false) -> Node3D:
	var root: Node3D = (POLE_TRANSFORMER if transformer else POLE_WOOD).instantiate()
	root.position = pos
	root.scale = Vector3.ONE * 0.8
	root.rotation.y = PI if pos.x > 0.0 else 0.0                 # трансформатор смотрит к дороге
	root.rotation.z = rng.randf_range(-0.06, 0.06) + (0.25 if rng.randf() < 0.15 else 0.0)
	game.add_child(root)
	Blockers.add_rect(pos, Vector2(0.4, 0.4), 0.0)   # ИЗМЕНЕНО 24.12, 20:00: в столб не врезаются
	return root


# ИЗМЕНЕНО 24.12, 23:20: ПРОВОДА между соседними столбами. Провод — провисшая кривая (парабола: в середине
#   ниже концов на sag метров), собранная из 10 коротких отрезков-«трубочек» (тонкие четырёхгранные бруски).
#   ВСЕ провода одной линии — в ОДНОМ меше (SurfaceTool) → одна команда отрисовки.
#   Иногда провод оборван: от столба идёт половина и свисает вниз.
static func _add_wires(game: Node3D, poles: Array, rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in poles.size() - 1:
		for side in ["Wire_L", "Wire_R"]:
			var a_node: Node3D = poles[i].get_node_or_null(side)
			var b_node: Node3D = poles[i + 1].get_node_or_null(side)
			if a_node == null or b_node == null:
				continue
			var a: Vector3 = a_node.global_transform.origin if a_node.is_inside_tree() else poles[i].transform * a_node.position
			var b: Vector3 = b_node.global_transform.origin if b_node.is_inside_tree() else poles[i + 1].transform * b_node.position
			var broken := rng.randf() < 0.18
			var pts: Array = []
			var n := 10
			for k in n + 1:
				var t := float(k) / n
				var p := a.lerp(b, t)
				p.y -= 4.0 * 0.9 * t * (1.0 - t)                    # провисание 0.9 м посередине
				pts.append(p)
			if broken:
				pts = pts.slice(0, 5)
				var end: Vector3 = pts[-1]
				pts.append(end + Vector3(0.1, -1.5, 0.2))          # обрывок свисает
				pts.append(end + Vector3(0.15, -3.0, 0.1))
			for k in pts.size() - 1:
				_wire_segment(st, pts[k], pts[k + 1], 0.025)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat(Color(0.06, 0.06, 0.06), 0.6)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON   # тонкая тень провода на земле — красиво
	game.add_child(mi)


# Один отрезок провода: четырёхгранная трубка от a до b толщиной w.
static func _wire_segment(st: SurfaceTool, a: Vector3, b: Vector3, w: float) -> void:
	var d := (b - a).normalized()
	var up := Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT
	var u := d.cross(up).normalized() * w
	var v := d.cross(u).normalized() * w
	var ring := [u, v, -u, -v]
	for k in 4:
		var c0: Vector3 = ring[k]
		var c1: Vector3 = ring[(k + 1) % 4]
		var nrm := (c0 + c1).normalized()
		for q in [[a + c0, b + c0, b + c1], [a + c0, b + c1, a + c1]]:
			for vtx in q:
				st.set_normal(nrm)
				st.add_vertex(vtx)


# ИЗМЕНЕНО 24.12, 23:20: поставить модель реквизита (будка, фонарь) и сделать её препятствием для зомби.
static func _add_prop(game: Node3D, model: String, pos: Vector3, rot_y: float, block: Vector2) -> void:
	var node: Node3D = load("res://assets/models/props/%s.glb" % model).instantiate()
	node.position = pos
	node.rotation.y = rot_y
	game.add_child(node)
	Blockers.add_rect(pos, block, rot_y)


# Плоская картинка на земле (кровь, кислота): квадрат с прозрачностью, повёрнут случайно
static func _ground_decal(game: Node3D, file: String, pos: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	node.mesh = plane
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/%s.png" % file)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.6
	if file == "decal_acid":               # кислота слегка светится
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.6
	node.material_override = m
	node.position = pos
	node.rotation.y = rng.randf() * TAU
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(node)


# ИЗМЕНЕНО 25.12, 19:30 (ChatGPT, задание 4, часть D): РАЗНЫЕ ДОМА, как конструктор: 6 видов стен × 4 крыши ×
#   5 видов окон × 4 двери (assets/textures/houses/). Какие — решает зерно карты, расстановка каждый раз одна и та же.
const HOUSE_WALLS := ["wall_brick_red", "wall_plaster", "wall_wood", "wall_brick_grey", "wall_panel", "wall_burnt"]
const HOUSE_ROOFS := ["roof_tiles_red", "roof_slate_grey", "roof_metal_rust"]
const HOUSE_WINDOWS := ["window_broken", "window_boarded", "window_intact", "window_bars"]
const HOUSE_DOORS := ["door_wood", "door_metal", "door_broken"]

# Картинка окна/двери на стене: плоский прямоугольник, прозрачные края вырезаны (alpha scissor — не нужно
#   сортировать, дёшево). Лежит в 3 см от стены: вплотную они бы «дрались» за пиксели и мерцали.
#   h — высота в метрах, ширина — по пропорциям картинки. center — середина прямоугольника.
static func _house_pic(root: Node3D, file: String, center: Vector3, h: float, shade: float) -> void:
	var tex: Texture2D = load("res://assets/textures/houses/%s.png" % file)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = Color.WHITE * shade
	m.albedo_color.a = 1.0
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.roughness = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(h * tex.get_width() / tex.get_height(), h)
	var node := MeshInstance3D.new()
	node.mesh = q
	node.material_override = m
	node.position = center
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)


# Разрушенный дом: стены, двускатная крыша (иногда провалена), окна и дверь — картинки.
# доски поперёк окон. shade — дальние дома темнее (глубина).
static func _add_house(game: Node3D, pos: Vector3, rng: RandomNumberGenerator, shade: float, front: bool = false) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rng.randf_range(-0.15, 0.15)
	game.add_child(root)
	var w := rng.randf_range(4.5, 6.0)
	var d := rng.randf_range(4.0, 5.0)
	var h := rng.randf_range(2.8, 3.6) * (2.0 if rng.randf() < 0.3 else 1.0)   # иногда двухэтажный
	# ИЗМЕНЕНО 24.12, 20:00: дом — препятствие (зомби не проходят сквозь стены); у домов первого ряда
	#   запоминаем точку перед дверью (дверь в центре стены, обращённой к полю, +Z): оттуда зомби выходят.
	Blockers.add_rect(pos, Vector2(w, d), root.rotation.y)
	if front:
		var door := root.transform * Vector3(0, 0, d / 2 + 0.7)     # локальная точка → мировая
		Blockers.DOORS.append(Vector2(door.x, door.z))
	var burnt := rng.randf() < 0.2                               # ИЗМЕНЕНО 25.12, 19:30: сгоревший дом — чёрные стены и окна
	var wall_file: String = "wall_burnt" if burnt else HOUSE_WALLS[rng.randi() % 5]
	var wall := _tex("houses/" + wall_file, 3.0, Color.WHITE * shade)
	_box(root, Vector3(w, h, d), Vector3(0, h / 2, 0), wall)
	# окна на стороне к полю (+Z) и дверь
	var floors := roundi(h / 3.0)   # ИЗМЕНЕНО 25.12, 20:30: было int() — дом 5.8 м считался одноэтажным, верх стоял без окон
	for f in maxi(floors, 1):
		for k in 2:
			var wx := (-0.25 + 0.5 * k) * w
			var win: String = "window_burnt" if burnt else HOUSE_WINDOWS[rng.randi() % HOUSE_WINDOWS.size()]
			_house_pic(root, win, Vector3(wx, 1.65 + f * 3.0, d / 2 + 0.03), 1.4, shade)
	_house_pic(root, HOUSE_DOORS[rng.randi() % HOUSE_DOORS.size()], Vector3(0, 1.1, d / 2 + 0.04), 2.2, shade)
	# крыша: призма (цилиндр с 3 гранями, лёг на бок). Провалена — половина крыши, вторая лежит рядом.
	var roof := MeshInstance3D.new()
	var prism := CylinderMesh.new()
	prism.top_radius = d * 0.62
	prism.bottom_radius = d * 0.62
	prism.height = w + 0.4
	prism.radial_segments = 3
	roof.mesh = prism
	roof.material_override = _tex("houses/" + ("roof_tar" if burnt else HOUSE_ROOFS[rng.randi() % HOUSE_ROOFS.size()]), 2.5, Color.WHITE * shade)
	roof.rotation = Vector3(0, 0, PI / 2)
	roof.position = Vector3(0, h + d * 0.3, 0)
	root.add_child(roof)
	if rng.randf() < 0.4:
		roof.scale = Vector3(1, 0.55, 1)            # крыша просела
		roof.position.y = h + 0.1
		roof.rotation.x = 0.25
