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
const Props = preload("res://scripts/td/sheet_props.gd")   # ИЗМЕНЕНО 27.12.2026: предметы из картинок ChatGPT (ЗАДАНИЕ 10)

const MAPS := {
	# ИЗМЕНЕНО 27.12.2026: оттенки земли («ground») почти белые — игрушечные текстуры ChatGPT уже раскрашены, старый серый тон их «гасил»
	# ИЗМЕНЕНО 24.12, 19:20: когда солнце наконец засветило сверху, земля стала «апельсиновой» — тёплое
	#   солнце × охристая текстура. Солнце нейтральнее, земля чуть серее (пыльный пригород, а не пустыня).
	"forest": {"name": "Dark Forest", "ground": Color(0.95, 0.95, 0.92), "sky": Color(0.2, 0.22, 0.24),
		"ambient": Color(0.5, 0.55, 0.62), "sun": Color(0.95, 0.92, 0.86), "fog": Color(0.3, 0.32, 0.34), "fog_density": 0.006,
		"spawn": "wide", "slow": 1.0, "edge_z": -33.0, "ground_tex": "tex_dirt_toy", "ground_tile": 7.0,
		"grass_tex": "tex_grass_toy"},   # ИЗМЕНЕНО 27.12.2026: игрушечная земля и трава (ЗАДАНИЕ 10 ChatGPT)   # ИЗМЕНЕНО 24.12, 22:55: земля от ChatGPT (задание 3)
	"caves": {"name": "Stone Caves", "ground": Color(0.82, 0.78, 0.75), "sky": Color(0.18, 0.18, 0.2),
		"ambient": Color(0.55, 0.58, 0.66), "sun": Color(0.95, 0.85, 0.7), "fog": Color(0.25, 0.26, 0.3), "fog_density": 0.006,
		"spawn": "cave", "slow": 1.0, "edge_z": -33.0, "ground_tex": "tex_gravel", "ground_tile": 5.0,
		"grass_tex": "tex_dirt_toy", "mud_tex": "tex_rock_dark"},   # ИЗМЕНЕНО 27.12.2026: игрушечный гравий, песок и тёмный камень
	"snow": {"name": "Frozen Pass", "ground": Color(0.8, 0.84, 0.9), "sky": Color(0.42, 0.48, 0.58),
		"ambient": Color(0.6, 0.68, 0.85), "sun": Color(0.95, 0.9, 0.85), "fog": Color(0.55, 0.6, 0.7), "fog_density": 0.005,
		"spawn": "wide", "slow": 0.8, "edge_z": -33.0, "ground_tex": "tex_snow_toy", "ground_tile": 7.0,
		"grass_tex": "tex_snow_toy", "mud_tex": "tex_gravel"},   # ИЗМЕНЕНО 27.12.2026: снег (раньше — просто цвет)
	"swamp": {"name": "Misty Swamp", "ground": Color(0.85, 0.9, 0.8), "sky": Color(0.15, 0.19, 0.16),
		"ambient": Color(0.45, 0.6, 0.5), "sun": Color(0.8, 0.85, 0.6), "fog": Color(0.28, 0.36, 0.28), "fog_density": 0.009,
		"spawn": "wide", "slow": 1.0, "edge_z": -33.0, "ground_tex": "tex_swamp_toy", "ground_tile": 7.0,
		"grass_tex": "tex_grass_dry"},   # ИЗМЕНЕНО 27.12.2026: игрушечное болото
}


# Случайная карта, но НЕ та же самая, что была (чтобы после победы было что-то новое)
# ИЗМЕНЕНО 28.12.2026, 16:00 (Никита: «зависоны ужасные — выведи пока из боя все объекты, которые надо прорисовывать»):
#   DECOR = false — на картах боя НЕ строятся украшения: машины и автобусы, бетонные блоки, дома, деревья и ёлки,
#   кусты, камни, бочки, столбы с проводами, лавки/мелкие модели, лужи/ямы/пятна на земле, мелкие детали земли.
#   Остаются: земля, дорога, стена, туман/свет, горы и шахта карьера (оттуда выходят зомби).
#   Код украшений не удалён — вернуть: DECOR = true.
const DECOR := false  # ИЗМЕНЕНО 28.12.2026 19:10: тест 0.8.3 показал — с украшениями бой тормозит; выключены до версии 1.1
# Карьер — это горы и пещеры (из них выходят зомби): его скалы не украшение, их оставляем и без DECOR.
static var _scenery := false

# ИЗМЕНЕНО 28.12.2026, 19:35 (Никита: «без всего скучно — немного домиков, потом деревья, одну-две машины, и всё;
#   много элементов — тормозит, надо сбавлять»). ЛЁГКИЕ УКРАШЕНИЯ (LITE): при DECOR = false ставим не всё, а по
#   нескольку штук только КРУПНОГО — дома, деревья, машины. Мелочь (бочки, блоки, столбы, провода, кусты, камни,
#   пятна) не ставим совсем.
# Как выбираем, какие оставить: код карты по-прежнему «предлагает» все предметы по порядку, а _lite() пропускает
#   только каждый stride-й и не больше limit. Шаг нужен, чтобы оставленные стояли вразброс по всей карте, а не
#   кучкой там, где код начал расставлять (например, все дома в левом углу).
#   [шаг, предел]: дома — каждый 2-й, до 3; деревья — каждое 6-е, до 6; сухие деревья — каждое 5-е, до 5;
#   машины — каждая 3-я, до 2 (3-я, потому что машины чередуются по сторонам дороги: 1-я слева, 4-я справа).
const LITE_DECOR := true
const LITE := {"house": [2, 3], "tree": [6, 6], "dead_tree": [5, 5], "car": [3, 2]}
static var _lite_seen := {}
static var _lite_took := {}

static func _lite(kind: String) -> bool:
	if not LITE_DECOR or not LITE.has(kind):
		return false
	var n: int = _lite_seen.get(kind, 0)
	_lite_seen[kind] = n + 1
	var rule: Array = LITE[kind]
	if n % rule[0] != 0 or _lite_took.get(kind, 0) >= rule[1]:
		return false
	_lite_took[kind] = _lite_took.get(kind, 0) + 1
	return true


static func random_other(current: String) -> String:
	var options: Array = ORDER.filter(func(id): return id != current)
	return options.pick_random()


# Построить карту в мире game (это Node3D главной сцены).
static func build(game: Node3D, map_id: String) -> void:
	var map: Dictionary = MAPS.get(map_id, MAPS["forest"])
	var rng := RandomNumberGenerator.new()
	# ИЗМЕНЕНО 29.12.2026 (Никита: «рандомно каждый бой, но не каждую волну»): было hash(map_id) — каждый бой
	#   на этой карте выглядел одинаково. Теперь сид случайный при входе в бой. Карта строится ОДИН раз за бой
	#   (game.gd → _ready), поэтому все волны этого боя видят одну и ту же расстановку.
	rng.seed = randi()
	Blockers.clear()          # ИЗМЕНЕНО 24.12, 20:00: новый бой — новый список препятствий
	has_road = false          # ИЗМЕНЕНО 28.12.2026, 19:00: дорогу отметит _road, если она есть на этой карте
	_lite_seen.clear()        # ИЗМЕНЕНО 28.12.2026, 19:35: новый бой — счёт лёгких украшений заново
	_lite_took.clear()
	_rock_blocks.clear()
	_rocks.clear()            # ИЗМЕНЕНО 28.12.2026, 23:35: новый бой — список камней-моделей заново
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
	_battle_utils(game, map_id, rng)   # ИЗМЕНЕНО 29.12.2026: сломанные трансформаторы, фонари, столбы — немного, случайно
	_flush_rocks(game)        # ИЗМЕНЕНО 28.12.2026, 23:35: все камни карты — по одному MultiMesh на вид камня и цвет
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
	_bounds_fog(game, map)    # ИЗМЕНЕНО 29.12.2026: границы карты — за ними серый туман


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


# ИЗМЕНЕНО 28.12.2026: реалистичная земля (как было до игрушечного стиля): цвет, текстура и плитка по картам.
#   Снег — без текстуры, просто цвет с пятнами (как было).
const REAL_GROUND := {"Dark Forest": [Color(0.7, 0.73, 0.75), "t7_ground_field", 9.0],
	"Stone Caves": [Color(0.6, 0.58, 0.55), "tex_gravel", 3.0],
	"Frozen Pass": [Color(0.74, 0.78, 0.86), "", 0.0],
	"Misty Swamp": [Color(0.42, 0.45, 0.3), "tex_ground_dry", 5.0]}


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
		if not Style.TOY and REAL_GROUND.has(map.name):
			var rg: Array = REAL_GROUND[map.name]
			ground.material_override = _mat(rg[0], 1.0)
			if rg[1] != "":
				ground.material_override = _field(rg[1], rg[2], rg[0])
				return
		elif map.has("ground_tex"):   # ИЗМЕНЕНО 23.12, 02:50 (Last Wall): земля с картинкой, оттенок = цвет карты
			ground.material_override = _field(map.ground_tex, map.ground_tile, map.ground, map.get("grass_tex", "t3_ground_grass_dead"), map.get("mud_tex", "t7_ground_mud"))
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
	_scenery = true          # ИЗМЕНЕНО 28.12.2026: скалы карьера строим всегда (см. _scenery)
	# ИЗМЕНЕНО 23.12, 02:50 (Last Wall): карьер: бочки и бетонные блоки у края
	for k in 6:
		_add_barrel(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(8, 13), 0, rng.randf_range(-28, -4)), rng, false)
	for k in 5:
		_add_barrier(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(6, 12), 0, rng.randf_range(-26, -6)), rng.randf_range(-0.5, 0.5))
	# ИЗМЕНЕНО 27.12.2026, 18:40 (ЗАДАНИЕ 10 ChatGPT): скалы — нарисованные текстуры камня (трипланарно: картинка
	#   ложится на камень со всех сторон сама, без развёртки). Светлый песчаник и тёмный камень.
	# ИЗМЕНЕНО 28.12.2026, 23:35 (задание 21): реалистичные скалы — текстуры камня ChatGPT (светлый гранит, тёмный влажный камень)
	#   вместо гладкого серого цвета. Плитка 4 м: трещина на текстуре ≈ размера настоящей трещины на валуне.
	var rock_mat := _tex("tex_rock_cliff", 3.0, Color(1.0, 0.95, 0.9)) if Style.TOY else _tex("real_rock_light", 4.0)
	var rock_dark := _tex("tex_rock_dark", 3.0, Color(0.95, 0.92, 0.9)) if Style.TOY else _tex("real_rock_dark", 4.0, Color(1.35, 1.3, 1.25))   # тёмная текстура темнее светлой вдвое — подтягиваем
	# Валуны и груды камней по краям поля
	for k in 24:
		var side := -1.0 if k % 2 == 0 else 1.0
		var pos := Vector3(side * rng.randf_range(7.5, 13.5), 0, rng.randf_range(-31, 1))
		for n in rng.randi_range(1, 3):
			_add_rock(game, pos + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8)),
				rng.randf_range(0.4, 1.1), rock_mat if n % 2 == 0 else rock_dark, rng)
	# ИЗМЕНЕНО 27.12.2026, 15:20 (Никита: «на карте с камнями сделать горы, пещеру или туннель, из которых выходят
	#   зомби, скалы на фоне»). Было: один ряд валунов и чёрный диск-«пещера». Стало:
	#   1) ГОРЫ на дальнем краю — 3 яруса огромных глыб (до 9 м), чем дальше, тем выше и темнее;
	#   2) по бокам — СКАЛЫ-стены ущелья (x ±15…21), карта становится каньоном;
	#   3) посередине — вход в ШАХТУ: деревянная рама из брёвен, чёрный проём уходит в гору, рельсы и вагонетка;
	#   4) две ПЕЩЕРЫ в боковых скалах. Входы шахты и пещер — «двери» (Blockers.DOORS): из них выходят зомби.
	# ИЗМЕНЕНО 28.12.2026, 23:35: дальний ярус гор — тот же тёмный камень, но притемнён (воздух между ним и камерой)
	var rock_far := _mat(Color(0.24, 0.22, 0.22)) if Style.TOY else _tex("real_rock_dark", 6.0, Color(0.95, 0.92, 0.9))
	var edge: float = map.edge_z
	for tier in 3:
		var x := -18.0
		while x < 18.0:   # ИЗМЕНЕНО 29.12.2026: было ±24 — дальше края карты всё равно туман
			var near_tunnel := absf(x) < 5.2 and tier <= 1   # ИЗМЕНЕНО 28.12.2026, 23:10: проём шахты не засыпан (было 3.6, только нижний ярус)
			if not near_tunnel:
				var size: float = rng.randf_range(2.0, 3.0) + tier * 1.4
				var h: float = tier * 2.4 + rng.randf_range(0.0, 1.0)
				_add_rock(game, Vector3(x, h, edge - 1.5 - tier * 2.6 + rng.randf_range(-0.8, 0.8)), size,   # ИЗМЕНЕНО 29.12.2026: горы ближе (было −2 − ярус·3.5)
					[rock_mat, rock_dark, rock_far][tier], rng)
			x += rng.randf_range(2.2, 3.4) + tier * 0.8
	# над шахтой гора сплошная — глыбы над проёмом
	for k in 4:
		_add_rock(game, Vector3(rng.randf_range(-3.0, 3.0), 5.4 + k * 0.9, edge - 4.6 - k * 0.6), rng.randf_range(1.8, 2.6), rock_dark, rng)   # ИЗМЕНЕНО 28.12.2026, 23:10: выше и глубже — над рамой, а не в проёме
	# боковые скалы ущелья
	for side in [-1.0, 1.0]:
		var z: float = 2.0
		while z > edge - 2.0:
			var size: float = rng.randf_range(1.8, 2.8)
			# ИЗМЕНЕНО 29.12.2026 (Никита: «камни поближе»): стены ущелья — по краю карты (x ±13.5…16), а не за ним (было 15.5…21)
			_add_rock(game, Vector3(side * rng.randf_range(13.5, 15.5), 0, z), size, rock_mat if int(z) % 2 == 0 else rock_dark, rng)
			_add_rock(game, Vector3(side * rng.randf_range(16.0, 18.0), 1.6, z + rng.randf_range(-1, 1)), size * 1.2, rock_far, rng)
			z -= rng.randf_range(2.4, 3.4)
	# ШАХТА: проём, рама из брёвен, рельсы, вагонетка
	var wood := _mat(Color(0.42, 0.28, 0.16))
	var tunnel_z: float = edge - 1.2
	var hole := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(4.2, 3.6, 4.0)
	hole.mesh = hb
	hole.material_override = _mat(Color(0.015, 0.012, 0.01))
	hole.position = Vector3(0, 1.8, tunnel_z - 2.2)
	game.add_child(hole)
	for sx in [-2.25, 2.25]:                                   # стойки
		_box(game, Vector3(0.4, 3.9, 0.4), Vector3(sx, 1.95, tunnel_z), wood)
	_box(game, Vector3(5.2, 0.45, 0.5), Vector3(0, 3.95, tunnel_z), wood)        # перекладина
	_box(game, Vector3(1.6, 0.5, 0.08), Vector3(0, 4.55, tunnel_z + 0.2), _mat(Color(0.85, 0.7, 0.2)))  # жёлтая табличка
	var rail := _mat(Color(0.35, 0.33, 0.32))
	for rx in [-0.55, 0.55]:
		_box(game, Vector3(0.08, 0.08, 9.0), Vector3(rx, 0.05, tunnel_z + 3.0), rail)
	for k in 9:
		_box(game, Vector3(1.5, 0.06, 0.22), Vector3(0, 0.02, tunnel_z - 0.6 + k * 1.0), wood)
	# ИЗМЕНЕНО 28.12.2026, 23:10 (Никита: «вход в шахту не должен быть засыпан»): вагонетка сошла с рельсов и стоит в стороне,
	#   проход из шахты свободен
	var cart := _box(game, Vector3(1.3, 0.8, 1.7), Vector3(3.6, 0.55, tunnel_z + 4.5), _mat(Color(0.4, 0.3, 0.25)))  # вагонетка
	cart.rotation.y = 0.5
	var ore := _box(game, Vector3(1.1, 0.35, 1.5), Vector3(3.6, 1.05, tunnel_z + 4.5), rock_dark)                  # руда в ней
	ore.rotation.y = 0.5
	Blockers.add_rect(Vector3(3.6, 0, tunnel_z + 4.5), Vector2(1.4, 1.8), 0.5)
	Blockers.DOORS.append(Vector2(-0.9, tunnel_z + 0.8))
	Blockers.DOORS.append(Vector2(0.9, tunnel_z + 0.8))
	# ПЕЩЕРЫ в боковых скалах: скальный выступ (видно на экране), в нём тёмный проём и каменный козырёк
	for side in [-1.0, 1.0]:
		var cz: float = -27.0 + side * 2.0
		for k in 5:                                            # выступ скалы вокруг пещеры
			_add_rock(game, Vector3(side * rng.randf_range(12.2, 14.5), rng.randf_range(0.0, 2.5), cz + rng.randf_range(-3.0, 3.0)),
				rng.randf_range(1.6, 2.4), rock_dark if k % 2 else rock_mat, rng)
		var cave := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(2.0, 2.2, 2.2)
		cave.mesh = cb
		cave.material_override = _mat(Color(0.015, 0.012, 0.01))
		cave.position = Vector3(side * 12.9, 1.1, cz)          # проём утоплен в скалу — видна только «дыра», не углы коробки
		cave.rotation.y = side * 0.35                          # проём смотрит на поле, чуть к стене
		game.add_child(cave)
		for a in 6:
			var ang := PI * a / 5.0
			_add_rock(game, Vector3(side * 11.7, sin(ang) * 2.2, cz + cos(ang) * 1.6), rng.randf_range(0.9, 1.2), rock_dark, rng)
		# тень у входа — тёмное пятно на земле, будто из пещеры тянет темнотой
		_ground_decal(game, "decal_crater", Vector3(side * 11.0, 0.04, cz), 2.6, rng)
		Blockers.add_rect(Vector3(side * 12.8, 0, cz), Vector2(2.6, 4.0), 0.0)
		Blockers.DOORS.append(Vector2(side * 10.4, cz))
	_dark_band(game, map.edge_z - 3.0, Color(0.05, 0.045, 0.04))


# ===============================================================
# 3. СНЕЖНЫЙ ПЕРЕВАЛ: снег, заснеженные ёлки, сугробы, падающий снег. Снег замедляет монстров.
# ===============================================================
	_scenery = false


static func _build_snow(game: Node3D, map: Dictionary, rng: RandomNumberGenerator) -> void:
	# ИЗМЕНЕНО 23.12, 02:50 (Last Wall): трасса: заснеженный асфальт посередине и брошенные машины
	_road(game, 7.0, Color(0.8, 0.84, 0.9))
	for k in 6:
		_add_car(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(4.5, 11.5), 0, rng.randf_range(-30, -6)), rng, true)
	var drift_mat := _mat(Color(0.95, 0.97, 1.0))
	# ИЗМЕНЕНО 28.12.2026, 23:35: камни под снегом — светлый гранит с холодным оттенком
	var rock_mat := _mat(Color(0.5, 0.52, 0.56)) if Style.TOY else _tex("real_rock_light", 3.0, Color(0.8, 0.84, 0.92))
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
	for k in 8:                                            # ИЗМЕНЕНО 27.12.2026, 02:05: кислоты меньше (было 14)
		_ground_decal(game, "decal_acid", Vector3(rng.randf_range(-13, 13), 0.04, rng.randf_range(-31, -4)), rng.randf_range(2.0, 4.0), rng)
	for k in 8:
		_add_barrel(game, Vector3((-1 if k % 2 else 1) * rng.randf_range(8, 13), 0, rng.randf_range(-30, -3)), rng, true)
	# ИЗМЕНЕНО 27.12.2026, 02:05 (План 4, п.4): тёмно-зелёные круглые «пруды» сверху выглядели как дыры в земле.
	#   Теперь лужи — картинки луж (decals/puddle_*) с неровным краем, чуть зеленоватые и блестящие.
	for k in 12:
		var side := -1.0 if k % 2 == 0 else 1.0
		var pos := Vector3(side * rng.randf_range(4.0, 13.0), 0.035 + k * 0.0005, rng.randf_range(-30, 0))
		if not DECOR:              # ИЗМЕНЕНО 28.12.2026: лужи выключены вместе с украшениями
			continue
		_ground_decal(game, "decals/puddle_%d" % (1 + k % 2), pos, rng.randf_range(2.0, 4.0), rng)
		var last: MeshInstance3D = game.get_child(game.get_child_count() - 1)
		last.material_override.albedo_color = Color(0.7, 0.9, 0.7)
		last.material_override.roughness = 0.25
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
		plane.size = Vector2(160, 10)                      # ИЗМЕНЕНО 27.12.2026, 02:05: было 40 м — края тумана торчали «коробкой»
		fog.mesh = plane
		# ИЗМЕНЕНО 27.12.2026, 16:30 (Никита: «туман — квадратами, сделать реалистично»): слой — НАСТОЯЩАЯ картинка
		#   клочьев тумана от ChatGPT (fog_soft_1/2, бесшовная по ширине), повторена 8 раз по полосе (160 м / 8 = 20 м на 10 м — те же 2:1, что у картинки, без растяжения) и медленно
		#   плывёт (TIME в шейдере сдвигает картинку). Края полосы — мягкие (sin по UV.x), так что «коробок» нет.
		var fsh := Shader.new()
		fsh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D fog_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color;
uniform float drift = 0.01;
void fragment() {
	vec4 f = texture(fog_tex, vec2(UV.x * 8.0 + TIME * drift, UV.y));
	ALBEDO = tint.rgb * f.rgb;
	ALPHA = tint.a * f.a * sin(UV.x * 3.14159);
}"""
		var fmat := ShaderMaterial.new()
		fmat.shader = fsh
		fmat.set_shader_parameter("fog_tex", load("res://assets/textures/fx/fog_soft_%d.png" % (1 + n % 2)))
		fmat.set_shader_parameter("tint", Color(0.95, 1.0, 0.95, 0.35 + n * 0.1))
		fmat.set_shader_parameter("drift", 0.006 + n * 0.003 * (1.0 if n % 2 == 0 else -1.0))
		fog.material_override = fmat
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
	if not DECOR:   # ИЗМЕНЕНО 28.12.2026: украшения карты выключены (зависания)
		return
	# ИЗМЕНЕНО 27.12.2026: куст — картинка ChatGPT. Белые «кусты» на снежной карте — это сугробы, их оставляем шарами.
	var white := mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_color.v > 0.85
	if Style.TOY and not white:
		Props.batch(game, "sheet_bush", pos, size * 1.7, 1.0)
		return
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
	if not DECOR and not _scenery:   # ИЗМЕНЕНО 28.12.2026: украшения карты выключены (зависания)
		return
	# ИЗМЕНЕНО 27.12.2026: МЕЛКИЕ камни на земле — картинки ChatGPT (глыба или груда). Крупные камни гор и ущелья
	#   остаются объёмными (с текстурой скалы): из них сложены склоны, картинкой их не заменить.
	if Style.TOY and size <= 1.2 and pos.y < 0.5:
		Props.batch(game, "sheet_rock_big" if rng.randf() < 0.6 else "sheet_rock_pile", pos, size * 1.4, 1.0)
		return
	# ИЗМЕНЕНО 28.12.2026, 23:35 (задание 21, Никита: «по картинкам — модели»): в реалистичном стиле камень — 3D-модель
	#   из листов ChatGPT (валун, груда, утёс, плита). Шар остаётся только запасным вариантом, если моделей нет.
	if not Style.TOY and ResourceLoader.exists(MODEL_DIR % "nat_rock_boulder"):
		_queue_rock(pos, size, mat, rng)
		return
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


# ===== КАМНИ-МОДЕЛИ (ИЗМЕНЕНО 28.12.2026, 23:35, новые функции; задание 21) =====
# Почему не ставим каждую модель отдельно: в карьере ~180 камней = 180 команд рисования, телефон бы просел.
#   Поэтому _queue_rock только ЗАПИСЫВАЕТ камень (какая модель, какой цвет, где, как повёрнут), а _flush_rocks в конце
#   постройки карты делает из каждой пары «модель + материал» ОДИН MultiMeshInstance3D — одна команда на всю пачку.
#   4 вида × 3 цвета = максимум 12 команд вместо 180.
static var _rocks := {}         # "модель|id материала" → [модель, материал, [Transform3D, …]]
static var _rock_blocks := []   # ИЗМЕНЕНО 29.12.2026: препятствия-камни, ждут _flush_rocks
static var _rock_mesh := {}     # модель → [сетка, AABB] — файл модели читаем один раз за игру

# Пропорции моделей: длина (самая длинная сторона снизу) в долях «size» старого шара.
#   Шар был ≈2·size в ширину и 1.5·size в высоту — подбираем длину так, чтобы камень занял то же место.
const ROCK_LEN := {"nat_rock_boulder": 2.1, "nat_rock_pile": 2.4, "nat_rock_flat": 2.4, "nat_rock_cliff": 1.6}


# Какую модель взять: мелкие камни на земле — груда/плита/валун вперемешку (разнообразие),
#   огромные глыбы гор — чаще утёс (высокий, со слоями породы), остальное — в основном валуны.
static func _rock_model(pos: Vector3, size: float, rng: RandomNumberGenerator) -> String:
	if pos.y < 0.5 and size <= 1.2:
		return ["nat_rock_pile", "nat_rock_flat", "nat_rock_boulder"][rng.randi() % 3]
	if size >= 3.4:
		return "nat_rock_cliff" if rng.randf() < 0.55 else "nat_rock_boulder"
	return "nat_rock_boulder" if rng.randf() < 0.75 else "nat_rock_cliff"


# Сетка модели и её коробка (размеры) — из кэша
static func _rock_info(model: String) -> Array:
	if not _rock_mesh.has(model):
		var scene: Node3D = load(MODEL_DIR % model).instantiate()
		var mi := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_rock_mesh[model] = [mi.mesh, mi.get_aabb(), mi.get_active_material(0)]   # + родной материал модели (текстура с листа)
		scene.free()
	return _rock_mesh[model]


# Записать камень в очередь. pos — точка на земле (низ камня), size — «радиус» старого шара.
static func _queue_rock(pos: Vector3, size: float, mat: Material, rng: RandomNumberGenerator) -> void:
	var model := _rock_model(pos, size, rng)
	if not ResourceLoader.exists(MODEL_DIR % model):
		model = "nat_rock_boulder"
	var info := _rock_info(model)
	var box: AABB = info[1]
	var length: float = size * ROCK_LEN[model] * rng.randf_range(0.85, 1.15)
	var k: float = length / maxf(maxf(box.size.x, box.size.z), 0.01)       # во сколько раз увеличить модель
	var yaw := rng.randf() * TAU
	# чуть наклоняем (камень лежит не идеально ровно), утёсы — почти вертикально
	var tilt := 0.06 if model == "nat_rock_cliff" else 0.15
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rng.randf_range(-tilt, tilt))
	b = b.scaled(Vector3(k, k, k))
	# низ модели ставим на землю и утапливаем на 12 % высоты — иначе на неровном краю камень «парит»
	var y: float = pos.y - box.position.y * k - box.size.y * k * 0.12
	var key := "%s|%d" % [model, mat.get_instance_id()]
	if not _rocks.has(key):
		_rocks[key] = [model, mat, []]
	_rocks[key][2].append(Transform3D(b, Vector3(pos.x, y, pos.z)))
	# камень на поле — препятствие: зомби его обходят, а не проходят насквозь. У самой стены (z > −4) не ставим,
	#   чтобы камни не закрыли зомби дорогу к их точке у стены. Камни ущелья и гор (дальше 14 м или в воздухе) — не нужны.
	if pos.y < 0.5 and absf(pos.x) < 14.0 and pos.z < -4.0:
		# ИЗМЕНЕНО 29.12.2026: не сразу, а в _flush_rocks — к тому времени известны двери пещер и шахты (их ставят позже камней)
		_rock_blocks.append([Vector3(pos.x, 0, pos.z), Vector2(box.size.x, box.size.z) * k * 0.75, yaw])


# Материал камня = РОДНАЯ текстура модели (с листа ChatGPT: мох, сколы, свет-тень) × ТЕКСТУРА КАМНЯ (задание 21).
#   Текстура камня наложена «деталью» (detail, режим умножения) по второму набору координат UV2 — трипланарно в мировых
#   координатах: ложится на камень со всех сторон сама, плитка одинаковая на маленьком и огромном камне.
#   Что даёт: мелкие трещины, которых нет на растянутой картинке листа, и ТОН — светлый гранит, тёмный камень, дальний ярус.
#   style — материал, который передала карта (_tex(...)): берём из него картинку, плитку и оттенок.
#   Умножение затемняет (средний цвет текстуры ≈ 0.3–0.55), поэтому основной цвет поднимаем ×1.8 — яркость остаётся прежней.
static func _rock_material(model: String, style: Material) -> Material:
	var base: Material = _rock_info(model)[2]
	var st := style as StandardMaterial3D
	if base == null or st == null or st.albedo_texture == null:
		return style                                   # запасной путь: просто текстура камня
	var m := base.duplicate() as StandardMaterial3D
	m.detail_enabled = true
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_albedo = st.albedo_texture
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.uv2_triplanar = true
	m.uv2_world_triplanar = true
	m.uv2_scale = st.uv1_scale
	m.albedo_color = Color(st.albedo_color.r * 1.8, st.albedo_color.g * 1.8, st.albedo_color.b * 1.8)
	m.roughness = 1.0
	return m


# Превратить очередь в MultiMesh: одна пачка = одна модель + один материал
static func _flush_rocks(game: Node3D) -> void:
	# ИЗМЕНЕНО 29.12.2026 (зомби застревали у пещер): камень ближе 4 м к двери (пещера, шахта, дом) — не препятствие,
	#   иначе выход из пещеры оказывался в «кармане» из камней, и зомби не мог из него выйти.
	for rb in _rock_blocks:
		var free := true
		for d in Blockers.DOORS:
			if (d as Vector2).distance_to(Vector2(rb[0].x, rb[0].z)) < 4.0:
				free = false
				break
		if free:
			Blockers.add_rect(rb[0], rb[1], rb[2])
	_rock_blocks.clear()
	for key in _rocks:
		var entry: Array = _rocks[key]
		var list: Array = entry[2]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _rock_info(entry[0])[0]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _rock_material(entry[0], entry[1])
		game.add_child(mmi)
	_rocks.clear()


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
	if not DECOR and not _lite("tree"):   # ИЗМЕНЕНО 28.12.2026, 19:35: лёгкие украшения — только несколько штук
		return
	if Style.TOY:   # ИЗМЕНЕНО 28.12.2026: игрушечный вид (выключен) / иначе — реалистичный, как было
		# ИЗМЕНЕНО 27.12.2026: ёлка — картинка ChatGPT (раньше ствол + 2–3 конуса = 3–4 команды рисования, теперь 1).
		#   Дальние ряды темнее (shade); на снегу ёлки чуть голубее и светлее — «в инее».
		var sh := shade * (1.08 if snowy else 1.0)
		Props.batch(game, "sheet_tree_pine", pos, size * 3.6, clampf(sh, 0.3, 1.0))   # ИЗМЕНЕНО 27.12.2026, 23:45: склейка
	elif _has_model("nat_tree_pine"):
		# ИЗМЕНЕНО 28.12.2026, 22:55 (задание 20): сосна — 3D-модель из листа ChatGPT (раньше ствол + конусы)
		const MS = preload("res://scripts/td/model_scatter.gd")
		var r := RandomNumberGenerator.new()
		r.seed = hash(pos)
		MS.scatter(game, [[pos, "tree_pine"]], r)
		Blockers.TREES.append(Vector2(pos.x, pos.z))   # из-за деревьев выходят зомби (game.gd)
	else:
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
	if not DECOR and not _lite("dead_tree"):   # ИЗМЕНЕНО 28.12.2026, 19:35: лёгкие украшения — только несколько штук
		return
	if Style.TOY:   # ИЗМЕНЕНО 28.12.2026: игрушечный вид (выключен) / иначе — реалистичный, как было
		Props.batch(game, "sheet_tree_dead", pos, size * 2.4, 0.95)   # ИЗМЕНЕНО 27.12.2026: картинка ChatGPT
	elif _has_model("nat_tree_dead"):
		# ИЗМЕНЕНО 28.12.2026, 22:55 (задание 20): сухое (иногда обгоревшее) дерево — 3D-модель из листа ChatGPT
		const MS = preload("res://scripts/td/model_scatter.gd")
		MS.scatter(game, [[pos, "tree_burnt" if rng.randf() < 0.3 else "tree_dead_oak"]], rng)
		Blockers.TREES.append(Vector2(pos.x, pos.z))
	else:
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
# ИЗМЕНЕНО 27.12.2026, 02:00 (План 4, п.4 — «дырка в карте»). Раньше это был чёрный прямоугольник 60 × 30 м без света.
#   Когда земля стала широкой и с текстурой, его края торчали за полем — сверху это выглядело как чёрная дыра.
#   Теперь — широкая (200 м) полоса, которая ПЛАВНО темнеет вдаль: у края поля прозрачная, дальше — сумрак.
#   Шейдер: UV.y идёт от 0 (дальний край) до 1 (ближний); прозрачность = smoothstep по UV.y.
# ===============================================================
# ГРАНИЦЫ КАРТЫ (ИЗМЕНЕНО 29.12.2026, новая функция; Никита: «ограничить карту со всех 4 сторон: ширина — по стене,
#   длина — по дороге; всё, что за стеной и шире стены, — серый туман: видно, что земля продолжается, но не в фокусе»).
# Как сделано: 3 прозрачных слоя тумана один над другим (у земли, на 2.5 м и на 6 м). Каждый слой — одна большая
#   плоскость; шейдер сам считает, насколько точка далеко ЗА прямоугольником поля: внутри поля — прозрачно, у края
#   туман нарастает на 4 м, дальше — почти сплошной. Нижний слой закрывает землю, верхние — дома и деревья за краем:
#   чем выше предмет, тем сквозь больше слоёв он виден — как в настоящем тумане.
#   Плюс лёгкое «дыхание» (синусы от места и времени) — туман не стоит мёртвой заливкой.
#   Цена: 3 отрисовки на всю карту.
# ===============================================================
const BOUND_X := 15.5          # полуширина поля = край стены (сегменты стены до x ±15)
const BOUND_Z_FAR := -38.0     # дальний край: за последними домами и выходами зомби
const BOUND_Z_BACK := 7.0      # за стеной (z больше) — тоже туман
const FOG_LAYERS := [[0.15, 0.9], [2.5, 0.55], [6.0, 0.45]]   # [высота слоя, плотность]

static func _bounds_fog(game: Node3D, map: Dictionary) -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform vec4 tint : source_color;
uniform vec4 rect;          // xmin, xmax, zmin, zmax — поле боя
uniform float soft = 4.0;   // за сколько метров туман набирает силу
uniform float max_a = 0.8;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;   // место на карте (в метрах)
}
void fragment() {
	float dx = max(max(rect.x - wp.x, wp.x - rect.y), 0.0);   // насколько точка вылезла за край по X
	float dz = max(max(rect.z - wp.z, wp.z - rect.w), 0.0);   // … и по Z
	float a = smoothstep(0.0, soft, length(vec2(dx, dz)));
	float breathe = 0.88 + 0.12 * sin(wp.x * 0.33 + TIME * 0.25) * sin(wp.z * 0.27 - TIME * 0.18);
	ALBEDO = tint.rgb;
	ALPHA = max_a * a * breathe;
}
"""
	var col: Color = (map.fog as Color).darkened(0.35)   # серый, чуть темнее неба карты
	for layer in FOG_LAYERS:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(240, 240)
		mi.mesh = pm
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.render_priority = -2                         # туман — раньше вспышек и крови (у них приоритет 6–10)
		mat.set_shader_parameter("tint", col)
		mat.set_shader_parameter("rect", Vector4(-BOUND_X, BOUND_X, BOUND_Z_FAR, BOUND_Z_BACK))
		mat.set_shader_parameter("max_a", layer[1])
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, layer[0], -15)
		game.add_child(mi)


static func _dark_band(game: Node3D, edge_z: float, color: Color) -> void:
	var dark := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 40)
	dark.mesh = plane
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color;
void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * (1.0 - smoothstep(0.15, 0.85, UV.y));
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("tint", Color(color, 0.85))
	dark.material_override = mat
	dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dark.position = Vector3(0, 0.05, edge_z - 16)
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
			if absf(x) > 4.5:   # ИЗМЕНЕНО 29.12.2026: проезд для дороги в ОБОИХ рядах — дорога теперь идёт дальше, за дома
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
	if not DECOR and not LITE_DECOR:   # ИЗМЕНЕНО 28.12.2026: украшения карты выключены (зависания)
		return
	var want := 22 if DECOR else 6     # ИЗМЕНЕНО 28.12.2026, 19:35: лёгкие украшения — 6 деревьев вместо 22, без кустов
	var items: Array = []
	var tries := 0
	while items.size() < want and tries < 400:   # ИЗМЕНЕНО 25.12, 01:15 (Никита: «меньше деревьев»): 46 → 22
		tries += 1
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var p := Vector3(side * rng.randf_range(11.0, 30.0), 0, rng.randf_range(-55.0, 6.0))
		if Blockers.push_out(Vector2(p.x, p.z), 1.5) != Vector2.ZERO:
			continue
		var near := p.z > -25.0 and absf(p.x) < 18.0
		var pool: Array = ["bush_dry", "bush_green", "tree_dead_oak", "tree_burnt", "tree_half_dead"] if near \
			else ["tree_oak_green", "tree_birch", "tree_poplar", "tree_pine", "tree_dead_pine", "tree_half_dead", "bush_green"]
		if not DECOR:                  # лёгкие: только деревья, и не у самого поля (там бой)
			if near:
				continue
			pool = ["tree_oak_green", "tree_birch", "tree_poplar", "tree_pine", "tree_dead_pine", "tree_half_dead"]
		items.append([p, pool[rng.randi() % pool.size()]])
		if not String(items[-1][1]).begins_with("bush"):
			Blockers.add_rect(p, Vector2(0.6, 0.6), 0.0)   # ИЗМЕНЕНО 25.12: ствол — препятствие
	# пара кустов прямо у обочины поля — живее (низкие, зомби не закрывают)
	for k in (4 if DECOR else 0):                 # ИЗМЕНЕНО 28.12.2026, 19:35: в лёгких украшениях кустов нет   # ИЗМЕНЕНО 25.12: 8 → 4
		var side2 := -1.0 if k % 2 == 0 else 1.0
		var q := Vector3(side2 * rng.randf_range(9.6, 11.0), 0, rng.randf_range(-28.0, -4.0))
		if Blockers.push_out(Vector2(q.x, q.z), 1.0) == Vector2.ZERO:
			items.append([q, "bush_dry" if rng.randf() < 0.5 else "bush_green"])
	TreeSprites.scatter(game, items, rng)
	for it in items:                                   # ИЗМЕНЕНО 28.12.2026, 23:10: из-за деревьев тоже выходят зомби
		if not String(it[1]).begins_with("bush"):
			Blockers.TREES.append(Vector2(it[0].x, it[0].z))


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
	if not DECOR:   # ИЗМЕНЕНО 28.12.2026: украшения карты выключены (зависания)
		return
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
# ИЗМЕНЕНО 27.12.2026: у каждой карты свои «трава» и «грязь» (grass_tex, mud_tex в MAPS) — игрушечные текстуры ChatGPT
static func _field(file: String, tile: float, tint: Color, grass: String = "t3_ground_grass_dead", mud: String = "t7_ground_mud") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/td/field.gdshader")
	m.set_shader_parameter("dirt", load("res://assets/textures/%s.png" % file))
	m.set_shader_parameter("grass", load("res://assets/textures/%s.png" % grass))
	m.set_shader_parameter("mud", load("res://assets/textures/%s.png" % mud))   # ИЗМЕНЕНО 26.12.2026, 12:45: грязь с лужами (ChatGPT)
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
# ИЗМЕНЕНО 28.12.2026, 19:00 (Никита: «эффекты взрыва то видны, то нет»): ПРИЧИНА — асфальт поднят на 9 см, а кольцо
#   ударной волны, огонь, воронки и копоть клались на высоту 5–6 см, т. е. ПОД асфальт: на дороге их не видно, на обочине
#   видно, а на краю — то видно, то нет. Теперь эффекты спрашивают floor_y(): «какая высота пола в этой точке?»
static var has_road := false
const ROAD_HALF := 3.75       # полдороги + бордюр (бордюр 13 см — на нём тоже поднимаем)

static func floor_y(p: Vector3) -> float:
	if has_road and absf(p.x) < ROAD_HALF and p.z > -34.0 and p.z < 2.0:
		return 0.13 if absf(p.x) > 3.35 else ROAD_Y   # бордюр выше асфальта
	return 0.0
# Дорога: длинная полоса асфальта от дальнего края к воротам (ворота в центре стены, x = 0)
const ROAD_LEN := 90.0   # ИЗМЕНЕНО 29.12.2026: длина дороги (от стены и далеко в туман)

static func _road(game: Node3D, width: float, tint: Color) -> void:
	has_road = true
	# ИЗМЕНЕНО 25.12, 00:45 (Никита: «дорожка в бою — это асфальт, ещё один слой, она должна быть немного
	#   поднята над землёй»): полотно толщиной 9 см (было 4) + бетонный бордюр по краям (13 см, шире 25 см).
	#   Боковые грани дороги и бордюра освещаются иначе, чем верх, — видна «ступенька», дорога лежит НА земле.
	# ИЗМЕНЕНО 29.12.2026 (Никита: «дорогу продлить — чтобы шла дальше, в туман; мы её не используем, но видно, что идёт дальше»):
	#   было 36 м (z от +2 до −34), стало ROAD_LEN: уходит далеко за край поля, где её всё сильнее размывает туман границы.
	_box(game, Vector3(width, ROAD_Y, ROAD_LEN), Vector3(0, ROAD_Y / 2.0, 2.0 - ROAD_LEN / 2.0), _tex("tex_asphalt_toy" if Style.TOY else "t7_road_broken", 6.0, tint))   # ИЗМЕНЕНО 27.12.2026: игрушечный асфальт (ЗАДАНИЕ 10)   # ИЗМЕНЕНО 26.12.2026, 19:10: разбитый асфальт ChatGPT (задание 7, часть E)
	var curb := _tex("tex_concrete_toy", 2.0, Color(0.9, 0.9, 0.88)) if Style.TOY else _tex("tex_concrete", 2.0, Color(0.62, 0.61, 0.58))   # ИЗМЕНЕНО 27.12.2026: игрушечный бетон
	for side in [-1.0, 1.0]:
		_box(game, Vector3(0.25, 0.13, ROAD_LEN), Vector3(side * (width / 2.0 + 0.1), 0.065, 2.0 - ROAD_LEN / 2.0), curb)


# Брошенная машина: кузов + кабина + 4 колеса. Ржавые цвета, иногда без колёс (лежит на днище),
# иногда перевёрнута. snowy — белая шапка на крыше.
const CAR_COLORS := [Color(0.45, 0.2, 0.15), Color(0.25, 0.3, 0.35), Color(0.5, 0.48, 0.42), Color(0.2, 0.25, 0.2), Color(0.55, 0.45, 0.25)]


# ИЗМЕНЕНО 28.12.2026, 22:55 (задание 20): модели боя из листов ChatGPT (assets/models/real). _model_node — модель длиной
#   length метров по большей стороне (пропорции не ломаем), _model_size — её настоящий размер на карте.
const MODEL_DIR := "res://assets/models/real/%s.glb"
# ИЗМЕНЕНО 28.12.2026, 23:10 (Никита: «дорога не заставлена ни моделями, ни деревьями, ничем»): полдороги с бордюром и запасом.
#   Центр модели ставим не ближе ROAD_CLEAR_X + половина её ширины.
const ROAD_CLEAR_X := 4.2

static func _has_model(name: String) -> bool:
	return not Style.TOY and ResourceLoader.exists(MODEL_DIR % name)


static func _model_node(name: String, length: float) -> Node3D:
	var m: Node3D = load(MODEL_DIR % name).instantiate()
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	m.scale = Vector3.ONE * (length / maxf(maxf(box.size.x, box.size.z), 0.01))
	m.set_meta("box", box)
	return m


static func _model_size(m: Node3D) -> Vector3:
	var box: AABB = m.get_meta("box", AABB())
	return box.size * m.scale.x


static func _add_car(game: Node3D, pos: Vector3, rng: RandomNumberGenerator, snowy: bool) -> void:
	if not DECOR and not _lite("car"):   # ИЗМЕНЕНО 28.12.2026, 19:35: лёгкие украшения — только несколько штук
		return
	if Style.TOY:   # ИЗМЕНЕНО 28.12.2026: игрушечный вид (выключен) / иначе — реалистичный, как было
		# ИЗМЕНЕНО 27.12.2026: разбитая машина (иногда автобус) — коробка из картинок ChatGPT. Машина пухлая,
		#   «игрушечная»: картинку не сжимаем по ширине, поэтому препятствие берём по настоящему размеру коробки.
		var bus := rng.randf() < 0.15 and absf(pos.x) > 7.0         # автобус длинный — только сбоку от дороги
		var rot := rng.randf_range(-0.6, 0.6) + (PI if rng.randf() < 0.5 else 0.0)
		var tint := Color(0.92, 0.95, 1.0) if snowy else Color.WHITE
		var b := Props.box(game, "sheet_bus_wreck" if bus else "sheet_car_wreck", pos, rot, 5.6 if bus else 3.1, tint)   # длина, м: машина пухлая — короче, чтобы не казалась огромной
		var root: Node3D = b.node
		var segs := [[-b.d / 2.0, b.d / 2.0, b.body]]
		Blockers.add_rect(pos, Vector2(b.w * 0.9, b.d * 0.95), rot, {"kind": "car", "node": root, "segs": segs, "max": 2})
		_keep_apart(game, root)
	elif _has_model("veh_car_wreck"):
		# ИЗМЕНЕНО 28.12.2026, 22:55 (задание 20): брошенная машина или фургон — 3D-модель из листа ChatGPT (вместо коробок)
		var van := rng.randf() < 0.35
		var car := _model_node("veh_van_wreck" if van else "veh_car_wreck", 5.2 if van else 4.5)
		if absf(pos.x) < ROAD_CLEAR_X + 2.0:           # ИЗМЕНЕНО 28.12.2026, 23:10: на дороге машин нет — сдвигаем на обочину
			pos.x = (ROAD_CLEAR_X + 2.0) * (1.0 if pos.x >= 0.0 else -1.0)
		car.position = pos
		car.rotation.y = rng.randf_range(-0.6, 0.6) + (PI if rng.randf() < 0.5 else 0.0)
		game.add_child(car)
		Blockers.add_rect(pos, Vector2(2.0, 4.6 if not van else 5.2), car.rotation.y)
	else:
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
	if not DECOR:   # ИЗМЕНЕНО 28.12.2026: украшения карты выключены (зависания)
		return
	if Style.TOY:   # ИЗМЕНЕНО 28.12.2026: игрушечный вид (выключен) / иначе — реалистичный, как было
		# ИЗМЕНЕНО 27.12.2026: бетонный блок с полосами — коробка из картинки ChatGPT. Длинная сторона — «перед» листа,
		#   она и так лежит вдоль X, как у старого блока (2 × 0.7 м). Задаём толщину 0.9 м — длина выйдет ~1.8 м.
		var bb := Props.box(game, "sheet_barrier", pos, rot_y, 0.9)
		Blockers.add_rect(pos, Vector2(bb.w, bb.d), rot_y, {"kind": "block", "node": bb.node, "segs": [[-0.4, 0.4, bb.body]], "max": 2})
	else:
		var mat := _tex("tex_concrete", 2.0, Color(0.8, 0.8, 0.8))
		var base := _box(game, Vector3(2.0, 0.35, 0.7), pos + Vector3(0, 0.18, 0), mat, rot_y)
		Blockers.add_rect(pos, Vector2(2.0, 0.7), rot_y, {"kind": "block", "node": base, "segs": [[-0.4, 0.4, 0.9]], "max": 2})
		_box(game, Vector3(2.0, 0.55, 0.3), pos + Vector3(0, 0.62, 0), mat, rot_y)


# Бочка: ржавая или жёлтая «токсичная» (toxic — с зелёной светящейся крышкой)
static func _add_barrel(game: Node3D, pos: Vector3, rng: RandomNumberGenerator, toxic: bool) -> void:
	if not DECOR:   # ИЗМЕНЕНО 28.12.2026: украшения карты выключены (зависания)
		return
	if Style.TOY:   # ИЗМЕНЕНО 28.12.2026: игрушечный вид (выключен) / иначе — реалистичный, как было
		# ИЗМЕНЕНО 27.12.2026: бочка — картинка ChatGPT (красная или токсичная со слизью)
		var spr := Props.sprite(game, "sheet_barrel_toxic" if toxic else "sheet_barrel_red", pos, 1.05, 1.0, rng.randf() < 0.5)
		Blockers.add_rect(pos, Vector2(0.7, 0.7), 0.0, {"kind": "barrel", "node": spr, "segs": [[-0.4, 0.4, 0.9]], "max": 1})
		_keep_apart(game, spr)
	else:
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
	if not DECOR:   # ИЗМЕНЕНО 28.12.2026: украшения карты выключены (зависания)
		return null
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
	if not DECOR:   # ИЗМЕНЕНО 28.12.2026: украшения карты выключены (зависания)
		return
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
# ЭЛЕКТРИКА НА ПОЛЕ (ИЗМЕНЕНО 29.12.2026, новые функции; Никита: «утилиты в бой: сломанные трансформаторы — одна-две штуки
#   по рандому, фонарики по краям дороги и не по краям, тоже сломанные, электростолбы — не сильно много»).
#   Украшения боя выключены (DECOR = false, от них тормозило), поэтому ставим СВОЙ маленький набор, мимо выключателя:
#   1–2 трансформаторные будки, 2–4 фонаря (часть накренилась — «сломаны»), 2–3 одиноких столба без проводов.
#   Места — случайные (rng карты, свой на каждый бой), но: не на дороге, не внутри домов/машин и не у дверей, откуда выходят зомби.
static func _battle_utils(game: Node3D, map_id: String, rng: RandomNumberGenerator) -> void:
	if Style.TOY or OS.get_environment("NO_UTILS") != "":
		return
	# ИЗМЕНЕНО 29.12.2026 (Никита: «как добавил утилиты — начало тормозить»). Замер: скрипты те же (5.8 мс), а команд
	#   отрисовки 342 вместо 256 — каждый столб/фонарь/будка = несколько деталей, и каждая рисуется ДВАЖДЫ (сама + тень).
	#   Что сделано: (1) всё кладём в ОДИН узел utils и в конце склеиваем детали с одинаковым материалом в общие сетки
	#   (mesh_merge — та же склейка, что на базе); (2) теней у них нет — от тонкого столба её почти не видно;
	#   (3) чуть меньше штук: 1 будка, 2–3 фонаря, 2 столба.
	var utils := Node3D.new()
	utils.name = "BattleUtils"
	game.add_child(utils)
	var host := utils
	for k in 1:
		var p := _free_util_spot(rng, 1.8, false)
		if p != Vector3.INF:
			_util_prop(host, "pr_substation", p, rng.randf() * TAU, Vector2(2.2, 1.8), 0.0)
	for k in rng.randi_range(2, 3):
		var by_road := has_road and rng.randf() < 0.7
		var p := _free_util_spot(rng, 0.5, by_road)
		if p == Vector3.INF:
			continue
		var tilt := rng.randf_range(0.18, 0.4) * (1.0 if rng.randf() < 0.5 else -1.0) if rng.randf() < 0.5 else 0.0
		_util_prop(host, "pr_street_lamp", p, PI if p.x > 0.0 else 0.0, Vector2(0.5, 0.5), tilt)
	for k in 2:
		var p := _free_util_spot(rng, 0.5, false)
		if p == Vector3.INF:
			continue
		var pole: Node3D = (POLE_TRANSFORMER if rng.randf() < 0.3 else POLE_WOOD).instantiate()
		pole.position = p
		pole.scale = Vector3.ONE * 0.8
		pole.rotation.y = rng.randf() * TAU
		pole.rotation.z = rng.randf_range(-0.06, 0.06) + (0.3 if rng.randf() < 0.25 else 0.0)   # иногда накренился
		host.add_child(pole)
		Blockers.add_rect(p, Vector2(0.4, 0.4), 0.0)
	for mi in utils.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MeshMerge.merge_tree(utils)


# Свободное место: radius — насколько предмет «толстый». by_road — у края дороги (для фонарей). Нет места — Vector3.INF.
static func _free_util_spot(rng: RandomNumberGenerator, radius: float, by_road: bool) -> Vector3:
	for attempt in 14:
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var x: float = side * (ROAD_HALF + 0.8) if by_road else side * rng.randf_range(ROAD_CLEAR_X + 1.5, BOUND_X - 1.5)
		var p := Vector3(x, 0, rng.randf_range(-31.0, -6.0))
		if Blockers.push_out(Vector2(p.x, p.z), radius + 0.6) != Vector2.ZERO:
			continue                                     # там уже дом, машина или камень
		var near_door := false
		for d in Blockers.DOORS:
			if (d as Vector2).distance_to(Vector2(p.x, p.z)) < 3.5:
				near_door = true
				break
		if not near_door:
			return p
	return Vector3.INF


static func _util_prop(game: Node3D, model: String, pos: Vector3, rot_y: float, block: Vector2, tilt: float) -> void:
	var node: Node3D = load("res://assets/models/props/%s.glb" % model).instantiate()
	node.position = pos
	node.rotation = Vector3(0, rot_y, tilt)
	game.add_child(node)
	Blockers.add_rect(pos, block, rot_y)


static func _add_prop(game: Node3D, model: String, pos: Vector3, rot_y: float, block: Vector2) -> void:
	if not DECOR:   # ИЗМЕНЕНО 28.12.2026: украшения карты выключены (зависания)
		return
	var node: Node3D = load("res://assets/models/props/%s.glb" % model).instantiate()
	node.position = pos
	node.rotation.y = rot_y
	game.add_child(node)
	Blockers.add_rect(pos, block, rot_y)


# Плоская картинка на земле (кровь, кислота): квадрат с прозрачностью, повёрнут случайно
static func _ground_decal(game: Node3D, file: String, pos: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	if not DECOR:   # ИЗМЕНЕНО 28.12.2026: украшения карты выключены (зависания)
		return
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
# ИЗМЕНЕНО 27.12.2026: старые «дома из картинок стен/окон/дверей» (HOUSE_WALLS…, _house_pic) убраны —
#   дома теперь целиком из листов ChatGPT (sheet_house_small / sheet_house_two), см. _add_house.


# Разрушенный дом: стены, двускатная крыша (иногда провалена), окна и дверь — картинки.
# доски поперёк окон. shade — дальние дома темнее (глубина).
# ИЗМЕНЕНО 28.12.2026: дом — реалистичный (стены, окна, крыша из текстур) или игрушечный (лист ChatGPT), по Style.TOY
static func _add_house(game: Node3D, pos: Vector3, rng: RandomNumberGenerator, shade: float, front: bool = false) -> void:
	if not DECOR and not _lite("house"):   # ИЗМЕНЕНО 28.12.2026, 19:35: лёгкие украшения — только несколько штук
		return
	if Style.TOY:
		_add_house_toy(game, pos, rng, shade, front)
	else:
		_add_house_real(game, pos, rng, shade, front)


static func _add_house_toy(game: Node3D, pos: Vector3, rng: RandomNumberGenerator, shade: float, front: bool = false) -> void:
	# ИЗМЕНЕНО 27.12.2026: дом — коробка из картинок ChatGPT (одноэтажный или двухэтажный). Перед листа (с дверью)
	#   смотрит к полю (+Z), поэтому поворот на 180°. Размер: глубина 5 м, ширина — как на рисунке (без растяжения).
	var two := rng.randf() < 0.35
	var rot := PI + rng.randf_range(-0.15, 0.15)
	var hb := Props.box(game, "sheet_house_two" if two else "sheet_house_small", pos, rot, rng.randf_range(4.6, 5.4),
		Color(shade, shade, shade))
	Blockers.add_rect(pos, Vector2(hb.w, hb.d), rot)
	if front:
		var door: Vector3 = (hb.node as Node3D).transform * Vector3(0, 0, -hb.d / 2.0 - 0.7)   # перед коробки — в −Z
		Blockers.DOORS.append(Vector2(door.x, door.z))


# ===== ИЗМЕНЕНО 28.12.2026: РЕАЛИСТИЧНЫЕ ДОМА (как было до игрушечного стиля, из сборки 0.6.8) =====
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


static func _add_house_real(game: Node3D, pos: Vector3, rng: RandomNumberGenerator, shade: float, front: bool = false) -> void:
	if _has_model("bld_house_small"):
		# ИЗМЕНЕНО 28.12.2026, 22:55 (задание 20): дом пригорода — 3D-модель из листа ChatGPT (одноэтажный или двухэтажный).
		#   Лицо модели — в −Z, а дома дальнего края смотрят на поле (+Z) → поворот на 180°. Препятствие и дверь — как раньше.
		var two := rng.randf() < 0.45
		var house := _model_node("bld_house_two" if two else "bld_house_small", rng.randf_range(7.0, 8.5))
		if absf(pos.x) < ROAD_CLEAR_X + 3.5:           # ИЗМЕНЕНО 28.12.2026, 23:10: дорога свободна — дом не заходит на неё
			pos.x = (ROAD_CLEAR_X + 3.5) * (1.0 if pos.x >= 0.0 else -1.0)
		house.position = pos
		house.rotation.y = PI + rng.randf_range(-0.12, 0.12)
		game.add_child(house)
		var sz := _model_size(house)
		Blockers.add_rect(pos, Vector2(sz.x, sz.z), house.rotation.y)
		Blockers.HOUSES.append({"c": Vector2(pos.x, pos.z), "half": Vector2(sz.x, sz.z) * 0.5, "rot": house.rotation.y})
		if front:
			var door := house.transform * Vector3(0, 0, -(sz.z / 2.0 + 0.7) / maxf(house.scale.x, 0.01))
			Blockers.DOORS.append(Vector2(door.x, door.z))
		return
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
		# ИЗМЕНЕНО 28.12.2026, 20:30 (Никита: «крыша иногда сжата — не на всё здание»). ОШИБКА БЫЛА ЗДЕСЬ:
		#   крыша — цилиндр, повёрнутый на бок (rotation.z = 90°). У него СВОЯ ось Y — это длина крыши вдоль дома,
		#   а масштаб (scale) считается в своих осях, ДО поворота. Поэтому scale.y = 0.55 укорачивал крышу по длине
		#   до 55 % — по бокам торчали голые стены. Высота треугольника после поворота смотрит вверх по своей оси X —
		#   её и сплющиваем: scale.x = 0.55. Длина остаётся во весь дом.
		roof.scale = Vector3(0.55, 1, 1)            # крыша просела (ниже), но по длине — на весь дом
		roof.position.y = h + 0.1
		roof.rotation.x = 0.25
