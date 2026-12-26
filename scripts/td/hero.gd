# hero.gd
# БАШНЯ НА СТЕНЕ: стоит на месте, сама выбирает цель и стреляет.
# ИЗМЕНЕНО: пока отрабатываем механику, это БАШНИ (модели из Blender), а не герои.
# Потом башни заменим на героев — логика (цель, урон, HP, сигналы) останется та же.
# Типы:
#   CANNON — паровая пушка: снаряд в одну цель, бьёт на ВСЁ поле
#   TESLA  — тесла-башня: молния прыгает по нескольким врагам
#   MORTAR — ИЗМЕНЕНО: мортира-«дробовик»: бьёт БЛИЗКО, веером из нескольких снарядов
#   FLAMER — ИЗМЕНЕНО: огнемёт: струя огня на ПОЛОВИНУ поля, жжёт всех в конусе
#   GATLING — ИЗМЕНЕНО: пулемёт: очень часто, слабые пули, блок стволов крутится
extends Node3D

signal hp_changed(hero)
signal died(hero)
signal regenerated(hero)   # ИЗМЕНЕНО (22:26): +1 HP самопочинки → game.gd показывает «+1» и звук

const Effects = preload("res://scripts/td/effects.gd")
# ИЗМЕНЕНО: модели башен из Blender (скрипт blender_scripts/towers.py)
const CANNON_MODEL = preload("res://assets/models/towers/twr_cannon.glb")
const TESLA_MODEL = preload("res://assets/models/towers/twr_tesla.glb")
# ИЗМЕНЕНО (18.12.2026): «мортира» переименована в ДРОБОВИК и получила новую модель.
# В коде тип по-прежнему называется Kind.MORTAR (чтобы не ломать карты и сохранения), в игре — «Shotgun».
const MORTAR_MODEL = preload("res://assets/models/towers/twr_shotgun.glb")

# ИЗМЕНЕНО (18.12.2026): ДАЛЬНОСТЬ В ДОЛЯХ ПОЛЯ (решение Никиты).
# Поле от стены до леса ≈ 37 м → берём 40 м = 100%.
const FIELD_LENGTH := 40.0
const RANGE_SHARE := {0: 1.0, 2: 0.33, 3: 0.2, 4: 0.5, 5: 0.5, 6: 1.0}
# CANNON 100%, MORTAR(дробовик) 33%, FLAMER 20%, GATLING 50%, ИЗМЕНЕНО (21:10): FLAK 50% (было 30%), GAUSS 100%

# ИЗМЕНЕНО (18.12 вечер): ТОЧНОСТЬ — шанс, что выстрел попадёт туда, куда целились.
# Промах: снаряд летит в точку рядом с целью (дальше, чем ближе). У пушки промах всё равно
# может задеть сплэшем. У дробовика и огнемёта точность почти не важна — они бьют по площади.
# ИЗМЕНЕНО 25.12, 00:05 (Никита: «точность пушки 75%, а попадает очень плохо»): пушка (0) 0.75 → 0.85.
const ACCURACY := {0: 0.85, 1: 1.0, 2: 0.85, 3: 1.0, 4: 0.5, 5: 0.75, 6: 0.95}
# ИЗМЕНЕНО (решение Никиты 20:04): Гатлинг 50% (было 70%); перегретый Гатлинг — до 10% (см. get_accuracy)
const GATLING_HOT_ACCURACY := 0.10
# ИЗМЕНЕНО (решение Никиты 21:12): за сколько секунд НЕПРЕРЫВНОЙ стрельбы Гатлинг раскаляется докрасна
# (точность падает с 50% до 10%). Считаем по времени, а не по пулям — карты скорострельности
# не ускоряют перегрев.
const GATLING_HEAT_TIME := 15.0   # ИЗМЕНЕНО 25.12, 00:15 (Никита: «накаливание всех пушек ещё на 15%»): 13 → 15 с до перегрева
#   # ИЗМЕНЕНО 24.12, 03:15 (Никита: «накаливание на 30% медленнее»): было 10 с
const MAX_ACCURACY := 0.98
# ИЗМЕНЕНО: СПЛЭШ ядра пушки (метры). Карта «Wide Blast» увеличивает, «Explosive Shell» ×1.3.
const BASE_SPLASH := 1.4
const FLAMER_MODEL = preload("res://assets/models/towers/twr_flamer.glb")  # ИЗМЕНЕНО
const GATLING_MODEL = preload("res://assets/models/towers/twr_gatling.glb")  # ИЗМЕНЕНО
const FLAK_MODEL = preload("res://assets/models/towers/twr_flak.glb")    # ИЗМЕНЕНО: зенитка
const GAUSS_MODEL = preload("res://assets/models/towers/twr_gauss.glb")  # ИЗМЕНЕНО: паровая гаусс-пушка

enum Kind { CANNON, TESLA, MORTAR, FLAMER, GATLING, FLAK, GAUSS }   # ИЗМЕНЕНО: + зенитка, + гаусс


# ИЗМЕНЕНО 22.12, 05:50 (решение Никиты): «источник» урона теперь говорит, КАКАЯ башня попала:
# "gun:cannon", "gun:gatling"… Kind.keys() — имена из enum («CANNON»…), to_lower() → «cannon».
# Враг по этой строке красит цифру урона в цвет башни (enemy.gd → SOURCE_COLORS).
func _src() -> String:
	return "gun:" + String(Kind.keys()[kind]).to_lower()

# --- Задаёт game.gd ДО добавления в сцену ---
var kind: Kind = Kind.CANNON
var max_hp: float = 100.0
var hp: float = 100.0
var world: Node3D

# --- Боевые параметры по типу ---
var attack_range: float = 7.0
var cooldown_time: float = 1.0   # секунд между атаками (базовое)
var damage: float = 25.0         # урон (базовый)
var chain_count: int = 2         # только для теслы: сколько врагов бьёт молния
const CHAIN_JUMP := 4.0          # на сколько метров молния прыгает к следующему

# ИЗМЕНЕНО: ПРОКАЧКА КАРТАМИ
var level := 1                   # уровень башни (1…5), +1 за каждую карту
var upgrades: Array[String] = [] # id взятых карт (см. cards.gd)
var damage_mult := 1.0           # множитель урона («Калибр побольше»)
var rate_mult := 1.0             # множитель скорострельности («Скорострельный клапан»)
var global_rate_mult := 1.0      # общий множитель от крепости («Перегрузка котлов») — задаёт game.gd
var armor_mult := 1.0            # получаемый урон («Латунная обшивка» → 0.7) — задаёт game.gd
var _shots := 0                  # счётчик разрядов для «Конденсатора»
var pellets := 8                 # ИЗМЕНЕНО (решение Никиты): дробовик — 8 дробинок за выстрел (было 5)
var accuracy_bonus := 0.0        # ИЗМЕНЕНО: карты точности («Rangefinder», «Gyro Sight»)
var flak_radius := 2.2           # ИЗМЕНЕНО: радиус разрыва зенитного снаряда («Proximity Fuse» +30%)
# ИЗМЕНЕНО (20:04): зенитка — 4 отдельных ствола, у каждого свой нагрев и своя «плёнка»
var _flak_barrels: Array[Node3D] = []
var _flak_muzzles: Array[Node3D] = []
var _flak_heat: Array[float] = []
var _flak_mats: Array[StandardMaterial3D] = []
var _flak_rest: Array[Vector3] = []
var _flak_next := 0
# ИЗМЕНЕНО: НАГРЕВ. 0 = холодный, 1 = раскалён докрасна. Пулемёт греется от длинных очередей,
# гаусс — от каждого выстрела. Показываем красной светящейся «плёнкой» поверх стволов/катушек.
var heat := 0.0
var _heat_mat: StandardMaterial3D
var _heat_parts: Array[MeshInstance3D] = []
var _since_shot := 99.0          # сколько секунд назад был выстрел (для пара при остывании)
var _steam_timer := 0.0
# ИЗМЕНЕНО (решение Никиты 21:18): повреждённая (но не разрушенная) башня сама чинится: +1 HP раз в 10 сек
const REGEN_INTERVAL := 10.0
var _regen_timer := 0.0
var regen_speed := 1.0       # ИЗМЕНЕНО (21.12, 23:25): давление пара в замке ускоряет самопочинку
var flame_cone_deg := 22.0       # ИЗМЕНЕНО: огнемёт — половина угла конуса огня
var range_mult := 1.0            # ИЗМЕНЕНО: множитель дальности («Long Hose»)
var splash_mult := 1.0           # ИЗМЕНЕНО: множитель радиуса сплэша («Wide Blast»)
var _shots_fired := 0            # ИЗМЕНЕНО: счётчик выстрелов (пар у пулемёта — раз в несколько выстрелов)
var _flame: CPUParticles3D       # ИЗМЕНЕНО: струя огня огнемёта
var _napalm_cd := 0.0            # ИЗМЕНЕНО 24.12, 01:20: пауза между лужами напалма
var _napalm_pools: Array = []    # живые лужи этого огнемёта (не больше 6)
var _flame_sound_cd := 0.0

# ИЗМЕНЕНО: ПОВОРОТ КАК У ТАНКА — голова крутится с конечной скоростью и стреляет,
# только когда навелась. turn_speed — градусов в секунду, aim_tolerance — «достаточно точно».
var turn_speed := 70.0           # ИЗМЕНЕНО: −30% (было 100)
var turn_mult := 1.0             # ИЗМЕНЕНО 05:15: карты скорости поворота (+0.4 каждая)
var aim_tolerance := 4.0

# ИЗМЕНЕНО: ГЛАВНАЯ ПУШКА (по центру) управляется пальцем.
# manual_point — точка на земле, куда целится игрок (null = палец не касается → автоматика).
var is_main := false
var manual_point = null
var _barrels: Node3D             # ИЗМЕНЕНО: блок стволов пулемёта (крутится)
var _spin := 0.0                 # скорость вращения стволов
var _spin_bonus := 1.0           # «Spin-Up»: растёт, пока пулемёт стреляет без перерыва
var _target: Node3D              # текущая цель: держим её, пока жива и в радиусе
var _retarget_timer := 0.0       # раз в 0.25 сек пересматриваем, кого бить
var _level_label: Label3D

var _cooldown := 0.0
var _model: Node3D               # вся модель башни
var _head: Node3D                # поворотная голова (есть только у пушки)
var _head_rest: Vector3          # исходная позиция головы (для отдачи)
var _muzzle: Node3D              # точка, откуда вылетает выстрел / молния

# ИЗМЕНЕНО: полоска HP прямо под башней (в 3D-мире, а не в интерфейсе)
const HP_BAR_WIDTH := 1.6
const HP_BAR_HEIGHT := 0.22
var _hp_fill_mesh: QuadMesh
var _hp_fill_material: StandardMaterial3D


func _ready() -> void:
	add_to_group("heroes")
	match kind:
		# ИЗМЕНЕНО: герои стоят на стене и бьют далеко вперёд по полю
		Kind.CANNON:
			# ИЗМЕНЕНО (решение Никиты): старинную пушку надо ЗАРЯЖАТЬ — 1 выстрел в 3 секунды.
			# Чтобы она не стала бесполезной, ядро тяжелее: 60 урона (было 25 раз в 0.67 с).
			# Гоблина 1-й волны (40 HP) убивает с одного попадания, соседей бьёт сплэшем (40% = 24).
			cooldown_time = 3.0
			damage = 60.0
			attack_range = 18.0
		Kind.TESLA:
			cooldown_time = 1.2
			damage = 14.0
			attack_range = 12.0  # молния короче, зато бьёт по нескольким
		# ИЗМЕНЕНО: дальности по решению Никиты (поле ≈ 30 м от стены):
		#   пушка — всё поле (32 м), огнемёт — половина (15 м), мортира — близко (9 м)
		Kind.MORTAR:
			turn_speed = 98.0     # ИЗМЕНЕНО: лёгкий раструб — крутится быстрее (−30%: было 140)
			aim_tolerance = 10.0  # дробовик — веер прощает неточность
			cooldown_time = 1.4
			damage = 15.0        # ИЗМЕНЕНО 24.12, 03:05 (Никита: «дробовику +50% мощности»): 10 → 15 за ОДНУ дробину (8 дробин в веере)
			attack_range = 9.0
		Kind.FLAMER:
			turn_speed = 112.0    # ИЗМЕНЕНО: огнемёт водит струёй быстро (−30%: было 160)
			aim_tolerance = 12.0  # конус огня широкий
			cooldown_time = 0.2  # огонь — частые «тики» урона
			damage = 5.0         # за тик (25 урона/сек по каждому в конусе)
			attack_range = 15.0
		# ИЗМЕНЕНО: пулемёт — 2/3 поля, очень часто, слабые пули
		Kind.GATLING:
			# ИЗМЕНЕНО 25.12, 00:15 (Никита: «пулемёту скорость, и скорость поворота этой крутящейся пушки»):
			#   поворот 84 → 126 °/с (в 1.5 раза быстрее переводит ствол на новую цель),
			#   скорострельность: пауза между пулями 0.12 → 0.09 с (≈ 11 выстрелов/с вместо 8).
			turn_speed = 126.0
			aim_tolerance = 6.0
			cooldown_time = 0.09
			damage = 4.0
			attack_range = 22.0
		# ИЗМЕНЕНО (18.12 вечер): ЗЕНИТКА — только по летающим. Снаряд взрывается в воздухе рядом с целью.
		# ИЗМЕНЕНО (20:04): 4 ствола по очереди, раз в секунду; ТЯЖЁЛЫЙ медленный снаряд (12 м/с), 35 урона
		Kind.FLAK:
			# ИЗМЕНЕНО 25.12, 00:35 (Никита: «зенитка стреляет как пулемёт — мелкие пули, с отдачей стволов,
			#   летят в 2–3 раза быстрее»): очередь из 4 стволов по кругу — выстрел каждые 0.2 с (было раз в секунду),
			#   пуля 8 урона (было 35 за тяжёлый снаряд): в секунду ≈ 40 урона — чуть больше, чем было.
			turn_speed = 110.0
			aim_tolerance = 8.0
			cooldown_time = 0.2
			damage = 8.0
		# ИЗМЕНЕНО (18.12 вечер): ПАРОВАЯ ГАУСС-ПУШКА — снайпер. Медленно, очень больно, бьёт самого
		# крепкого врага на поле (циклопа, голема), летающих не трогает.
		Kind.GAUSS:
			turn_speed = 50.0
			aim_tolerance = 2.0
			cooldown_time = 4.0
			damage = 150.0
	# ИЗМЕНЕНО: дальность = доля поля (перекрывает числа выше)
	if RANGE_SHARE.has(kind):
		attack_range = FIELD_LENGTH * RANGE_SHARE[kind]
	_build_body()
	_build_hp_bar()
	_build_level_label()   # ИЗМЕНЕНО: надпись создаётся, но скрыта — уровень теперь видно в подсказке (долгое нажатие)


# ИЗМЕНЕНО: вместо примитивов — модель из Blender. Нужные части ищем по ИМЕНИ,
# которое задали в скрипте Blender: Head (голова пушки) и Muzzle (точка выстрела).
func _build_body() -> void:
	var models := {Kind.CANNON: CANNON_MODEL, Kind.TESLA: TESLA_MODEL, Kind.MORTAR: MORTAR_MODEL,
		Kind.FLAMER: FLAMER_MODEL, Kind.GATLING: GATLING_MODEL, Kind.FLAK: FLAK_MODEL, Kind.GAUSS: GAUSS_MODEL}
	var scene: PackedScene = models[kind]
	_model = scene.instantiate()
	add_child(_model)
	_head = _model.find_child("Head", true, false)
	_muzzle = _model.find_child("Muzzle", true, false)
	if _head:
		_head_rest = _head.position
	_barrels = _model.find_child("Barrels", true, false)  # ИЗМЕНЕНО: есть только у пулемёта
	_setup_heat()
	if kind == Kind.FLAMER:
		_build_flame()


# ===============================================================
# ИЗМЕНЕНО 24.12, 01:20 (Никита: «огонь огнемёта сделать лучше — такой, который ЛЬЁТ»):
# СТРУЯ ОГНЕМЁТА — теперь три слоя частиц, а не один:
#   1. _flame_core — ЯДРО: узкая ярко-жёлтая струя горящей смеси. Летит быстро и ПАДАЕТ ДУГОЙ
#      (гравитация вниз), как жидкость из шланга — это и даёт ощущение «льётся».
#   2. _flame — ПЛАМЯ вокруг ядра: оранжевые языки, растут по мере полёта, медленнее, шире.
#   3. _flame_smoke — ДЫМ: тёмные клубы в конце струи, поднимаются вверх.
# Все слои — плоские картинки «лицом к камере» (billboard) с мягким круглым пятном и аддитивным
# смешиванием (blend ADD: цвета складываются → в середине струи светится сильнее, как настоящий огонь).
# Это дешевле прежних шариков-сфер и смотрится мягче.
# local_coords = false: вылетевшие частицы живут «в мире» и не крутятся вместе с соплом.
# ===============================================================
var _flame_core: CPUParticles3D
var _flame_smoke: CPUParticles3D
const FLAME_FALL := 7.0          # м/с² — насколько струя «провисает» вниз (жидкость)
static var _soft_tex: Texture2D  # одна мягкая текстура-пятно на все огнемёты

func _build_flame() -> void:
	# --- 2. пламя (главный слой; его emitting включают/выключают остальные функции) ---
	_flame = _flame_layer(150, 0.55, Color(1.0, 0.75, 0.25, 0.9), Color(0.85, 0.12, 0.0, 0.0), 0.5, 2.2, true)
	_flame.spread = flame_cone_deg * 0.7
	_flame.gravity = Vector3(0, -FLAME_FALL * 0.6, 0)   # языки легче ядра — провисают меньше
	if not ResourceLoader.exists("res://assets/textures/fx/fx_flame_sheet.png"):
		_flame.angle_min = -180.0                        # мягкие пятна: каждый язычок повёрнут по-своему
		_flame.angle_max = 180.0
		_flame.angular_velocity_min = -90.0              # и крутится — пламя «играет»
		_flame.angular_velocity_max = 90.0
	_muzzle.add_child(_flame)
	# --- 1. ядро ---
	_flame_core = _flame_layer(140, 0.4, Color(1.0, 0.97, 0.7, 1.0), Color(1.0, 0.5, 0.05, 0.0), 0.55, 1.2, true)
	_flame_core.spread = flame_cone_deg * 0.25           # узкая струя
	_flame_core.gravity = Vector3(0, -FLAME_FALL, 0)
	_muzzle.add_child(_flame_core)
	# --- 3. дым ---
	_flame_smoke = _flame_layer(24, 0.9, Color(0.25, 0.22, 0.2, 0.0), Color(0.12, 0.11, 0.1, 0.0), 0.8, 3.0, false)
	var smoke_ramp := Gradient.new()                     # дым: прозрачный → тёмный → тает
	smoke_ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	smoke_ramp.colors = PackedColorArray([Color(0.2, 0.18, 0.16, 0.0), Color(0.22, 0.2, 0.18, 0.45), Color(0.15, 0.14, 0.13, 0.0)])
	_flame_smoke.color_ramp = smoke_ramp
	_flame_smoke.spread = flame_cone_deg * 0.8
	_flame_smoke.gravity = Vector3(0, 2.5, 0)            # дым поднимается
	_muzzle.add_child(_flame_smoke)
	_update_flame_speed()


# Один слой струи. additive = true — светящийся огонь; false — обычная прозрачность (дым).
func _flame_layer(amount: int, lifetime: float, c0: Color, c1: Color, s0: float, s1: float, additive: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3(0, 0, -1)                      # вперёд сопла (у Godot «вперёд» = -Z)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var grow := Curve.new()                              # частица растёт по мере полёта
	grow.add_point(Vector2(0.0, s0))
	grow.add_point(Vector2(1.0, s1))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, c0)
	fade.set_color(1, c1)
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES   # всегда лицом к камере
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_texture()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# ИЗМЕНЕНО 24.12, 01:30 (Никита: «огонь правдоподобнее»): если есть нарисованный ЛИСТ КАДРОВ
	#   (flipbook 4×4 от ChatGPT: res://assets/textures/fx/fx_flame_sheet.png / fx_smoke_sheet.png) —
	#   каждая частица проигрывает настоящую анимацию языка пламени / клуба дыма. Нет файла — мягкое пятно.
	_apply_flipbook(p, m, additive)
	quad.material = m
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


# Лист кадров 4×4: материал режет картинку на 16 кадров (particles_anim_h/v_frames),
#   частица листает их за свою жизнь (anim_speed 1 = все 16 кадров ровно за lifetime),
#   и каждая начинает с случайного кадра (anim_offset) — чтобы язычки не были одинаковыми.
static func _apply_flipbook(p: CPUParticles3D, m: StandardMaterial3D, fire: bool) -> void:
	# ИЗМЕНЕНО 24.12, 02:05: берём то, что ChatGPT УЖЕ нарисовал (папка chatgpt/outpost):
	#   32_fire_4x4.png → fx_flame_sheet.png — 16 кадров языка пламени (4×4), прозрачный фон;
	#   31_dust_puff.png → fx_smoke.png — один клуб дыма.
	if not fire:
		if ResourceLoader.exists("res://assets/textures/fx/fx_smoke.png"):
			m.albedo_texture = load("res://assets/textures/fx/fx_smoke.png")
		return
	var path := "res://assets/textures/fx/fx_flame_sheet.png"
	if not ResourceLoader.exists(path):
		return
	m.albedo_texture = load(path)
	m.particles_anim_h_frames = 4
	m.particles_anim_v_frames = 4
	m.particles_anim_loop = false
	p.anim_speed_min = 1.0
	p.anim_speed_max = 1.0
	p.anim_offset_min = 0.0
	p.anim_offset_max = 0.3
	# языки нарисованы «вверх» — не крутим их вверх ногами (было: случайный поворот ±180°)
	p.angle_min = -15.0
	p.angle_max = 15.0
	p.angular_velocity_min = 0.0
	p.angular_velocity_max = 0.0


# Мягкое круглое пятно: белый центр → прозрачный край (GradientTexture2D, режим RADIAL)
static func _soft_texture() -> Texture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		_soft_tex = t
	return _soft_tex


# Скорость частиц подбираем так, чтобы струя долетала ровно до края дальности
func _update_flame_speed() -> void:
	if _flame == null:
		return
	var reach := attack_range * range_mult          # метров должна пролететь струя
	# ИЗМЕНЕНО 24.12, 01:20: скорость для всех трёх слоёв — каждый долетает до края за своё время жизни
	for layer in [_flame, _flame_core, _flame_smoke]:
		if layer == null:
			continue
		var k := 0.75 if layer == _flame_smoke else 1.0   # дым отстаёт
		layer.initial_velocity_min = reach / layer.lifetime * 0.85 * k
		layer.initial_velocity_max = reach / layer.lifetime * k

func _physics_process(delta: float) -> void:
	# ИЗМЕНЕНО 24.12, 01:20: ядро и дым струи включаются вместе с пламенем (_flame.emitting)
	if _flame_core:
		_flame_core.emitting = _flame.emitting
		_flame_smoke.emitting = _flame.emitting
	_napalm_cd -= delta
	_cooldown -= delta
	_flame_sound_cd -= delta
	_retarget_timer -= delta

	# ИЗМЕНЕНО: стволы пулемёта крутятся и плавно замедляются (как настоящий механизм)
	# ИЗМЕНЕНО (решение Никиты): после очереди стволы ещё ~2.5 сек крутятся по инерции и плавно
	# останавливаются (замедление 5.5 рад/с² вместо 20 — с 14 рад/с до нуля за 2.5 с).
	if _barrels:
		_spin = move_toward(_spin, 0.0, 5.5 * delta)
		_barrels.rotate_object_local(Vector3(0, 0, 1), _spin * delta)
	_update_heat(delta)
	_regenerate(delta)

	# ИЗМЕНЕНО: РУЧНОЕ УПРАВЛЕНИЕ главной пушкой — палец на поле важнее автоматики
	if is_main and manual_point != null:
		if _aim_at_point(manual_point, delta) and _cooldown <= 0.0:
			_cooldown = cooldown_time / (rate_mult * global_rate_mult)
			_dmg_point = manual_point   # ИЗМЕНЕНО 06:00
			_fire_cannon_at_point(manual_point)
		return

	# ИЗМЕНЕНО: 1. Цель. Держим текущую, пока она жива и в радиусе; раз в 0.25 сек пересматриваем.
	if not _target_ok(_target) or _retarget_timer <= 0.0:
		_target = _find_target()
		_retarget_timer = 0.25
	if _target == null:
		if _flame:
			_flame.emitting = false  # огнемёт гаснет, когда некого жечь
		_spin_bonus = 1.0            # «Spin-Up» сбрасывается, когда пулемёт замолчал
		return  # никого в радиусе — ждём

	if _charge_t >= 0.0:             # рельсотрон заряжается: ведёт цель стволом и копит ток (см. _charge_step)
		_aim(_target, delta)
		_charge_step(delta)
		return

	# ИЗМЕНЕНО: 2. Наводимся с конечной скоростью. Пока не навелись — не стреляем.
	if not _aim(_target, delta):
		if _flame:
			_flame.emitting = false
		return

	# 3. Перезарядка (короче, если взяты карты скорострельности)
	if _cooldown > 0.0:
		return
	var target := _target
	_dmg_point = target.global_position   # ИЗМЕНЕНО 06:00: от расстояния до цели зависит урон (см. get_damage)
	_cooldown = cooldown_time / (rate_mult * global_rate_mult * _spin_bonus)
	match kind:
		Kind.CANNON:
			_fire_cannon(target)
		Kind.TESLA:
			_fire_tesla(target)
		Kind.MORTAR:
			_fire_mortar(target)
		Kind.FLAMER:
			_fire_flamer(target)
		Kind.GATLING:
			_fire_gatling(target)
		Kind.FLAK:
			_fire_flak(target)
		Kind.GAUSS:
			_charge_t = 0.0              # ИЗМЕНЕНО 26.12.2026, 15:00: сначала зарядка, выстрел — в _charge_step
			Effects.play_sound("rail_charge")


# Выбор цели: среди врагов в радиусе берём того, кто ПРОШЁЛ ДАЛЬШЕ ВСЕХ
# (ближе всех к воротам). Это классическое правило Tower Defense «первый».
func _find_target() -> Node3D:
	var best: Node3D = null
	var best_progress := -1.0
	var pool: Array = get_tree().get_nodes_in_group("enemies")
	if kind == Kind.FLAK:
		pool += get_tree().get_nodes_in_group("enemies_leaving")   # ИЗМЕНЕНО: зенитка добивает улетающих гарпий
	for enemy in pool:
		var e := enemy as Node3D
		var walked: float = e.get("progress")  # ИЗМЕНЕНО: get() — враг теперь Node3D, а не PathFollow3D
		if kind == Kind.GAUSS:
			walked = e.get("hp")   # ИЗМЕНЕНО: снайпер выбирает САМОГО КРЕПКОГО (у кого больше HP)
		if not can_hit(e):
			continue   # ИЗМЕНЕНО: летающих видит только пулемёт
		if _flat_dist(e.global_position) <= get_range() and walked > best_progress:
			best = e
			best_progress = walked
	return best


# ИЗМЕНЕНО (новая функция): полоска HP под башней.
# Две плоские «карточки» (QuadMesh): тёмный фон + цветная заливка.
# billboard — карточка всегда повёрнута к камере, как наклейка на стекле.
func _build_hp_bar() -> void:
	return   # ИЗМЕНЕНО 03:40: у башен нет HP → полоску под башней не рисуем
	var bar_root := Node3D.new()
	# Ставим полоску ближе к камере и чуть ниже башни: на экране она окажется ПОД башней.
	bar_root.position = Vector3(0, 0.15, 1.3)
	add_child(bar_root)

	# Фон
	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(HP_BAR_WIDTH + 0.08, HP_BAR_HEIGHT + 0.08)
	var bg := MeshInstance3D.new()
	bg.mesh = bg_mesh
	bg.material_override = _bar_material(Color(0.08, 0.08, 0.08), 0)
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar_root.add_child(bg)

	# Заливка: её ширину будем менять при уроне
	_hp_fill_mesh = QuadMesh.new()
	_hp_fill_mesh.size = Vector2(HP_BAR_WIDTH, HP_BAR_HEIGHT)
	_hp_fill_material = _bar_material(Color(0.3, 0.9, 0.35), 1)
	var fill := MeshInstance3D.new()
	fill.mesh = _hp_fill_mesh
	fill.material_override = _hp_fill_material
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar_root.add_child(fill)
	_update_hp_bar()


# Материал для полоски: не зависит от света, всегда смотрит в камеру,
# рисуется поверх стены (no_depth_test). render_priority — кто рисуется сверху.
func _bar_material(color: Color, priority: int) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA  # нужно, чтобы работал render_priority
	material.no_depth_test = true
	material.render_priority = priority
	material.albedo_color = color
	return material


# Обновить полоску: ширина = доля HP, цвет: зелёный → жёлтый → красный.
# ИЗМЕНЕНО: полоска HP башни тоже убывает ПЛАВНО: твин двигает _shown_ratio к настоящему значению,
# а _draw_hp_bar рисует то, что сейчас «показано».
var _shown_ratio := 1.0
var _hp_tween: Tween


func _update_hp_bar() -> void:
	return   # ИЗМЕНЕНО 03:40: полоски HP у башен нет
	var ratio := clampf(hp / max_hp, 0.0, 1.0)
	if _hp_tween and _hp_tween.is_valid():
		_hp_tween.kill()
	_hp_tween = create_tween()
	_hp_tween.tween_method(_draw_hp_bar, _shown_ratio, ratio, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _draw_hp_bar(ratio: float) -> void:
	_shown_ratio = ratio
	var width := HP_BAR_WIDTH * ratio
	_hp_fill_mesh.size.x = maxf(width, 0.001)
	# Сдвигаем заливку влево, чтобы она «убывала» справа налево, а не к центру
	_hp_fill_mesh.center_offset = Vector3(-(HP_BAR_WIDTH - width) / 2.0, 0, 0.01)
	if ratio > 0.6:
		_hp_fill_material.albedo_color = Color(0.3, 0.9, 0.35)
	elif ratio > 0.3:
		_hp_fill_material.albedo_color = Color(1.0, 0.8, 0.2)
	else:
		_hp_fill_material.albedo_color = Color(1.0, 0.25, 0.2)


# ИЗМЕНЕНО (новая функция): надпись уровня над полоской HP («Lv. 2»)
func _build_level_label() -> void:
	_level_label = Label3D.new()
	_level_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_level_label.no_depth_test = true
	_level_label.render_priority = 2
	_level_label.font_size = 48
	_level_label.pixel_size = 0.008
	_level_label.outline_size = 10
	_level_label.modulate = Color(1.0, 0.85, 0.4)
	_level_label.position = Vector3(0, 0.55, 1.3)  # чуть выше полоски HP
	add_child(_level_label)
	_level_label.text = tr("Lv. %d") % level
	_level_label.visible = false


# ===============================================================
# ИЗМЕНЕНО (новый раздел): ПРИМЕНИТЬ КАРТУ к этой башне
# ===============================================================
# ИЗМЕНЕНО: animate=false — без «подпрыгивания» (когда новая башня получает уже взятые улучшения своего типа)
func apply_card(card_id: String, animate: bool = true) -> void:
	upgrades.append(card_id)
	level += 1
	_level_label.text = tr("Lv. %d") % level
	match card_id:
		# ИЗМЕНЕНО: прибавляем, а не умножаем — как написано на карте («+40%» каждый раз от базы).
		# 1 карта: ×1.4, 2 карты: ×1.8, 3 карты: ×2.2. Умножение дало бы ×1.4, ×1.96, ×2.74 — лавина.
		"caliber":
			damage_mult += 0.4
		"valve":
			rate_mult += 0.3
		"coil":
			chain_count += 1
		# ИЗМЕНЕНО: карты мортиры и огнемёта
		"heavy_shot", "hot_fuel":
			damage_mult += 0.3
		"spread":
			pellets += 2
		"wide_nozzle":
			flame_cone_deg += 12.0
			if _flame:
				_flame.spread = flame_cone_deg * 0.7
		"long_hose":
			range_mult += 0.3
			_update_flame_speed()
		# ИЗМЕНЕНО (18.12.2026): новые карты
		"wide_blast":
			splash_mult += 0.35
		# ИЗМЕНЕНО (18.12 вечер): точность, зенитка, гаусс
		"rangefinder", "gyro_sight":
			accuracy_bonus += 0.12
		"flak_fuse":
			flak_radius *= 1.3
		"flak_autoloader", "gauss_cooling":
			rate_mult += 0.3
		"flak_heavy":
			damage_mult += 0.3
		# ИЗМЕНЕНО 05:15: карты поворота — прибавляем, как и остальные (+40% от базы за карту)
		"turn_cannon", "turn_mortar", "turn_flamer", "turn_gatling", "turn_flak", "turn_gauss":
			turn_mult += 0.4
		"flak_elevation":
			range_mult += 0.25
		"gauss_overcharge":
			damage_mult += 0.4
		"pump_action":
			rate_mult += 0.3
		"long_barrels", "barrel_ext":
			range_mult += 0.25
		"fuel_pump":
			range_mult += 0.2
			_update_flame_speed()
		# ИЗМЕНЕНО: карты пулемёта
		"belt_feed":
			rate_mult += 0.3
		"heavy_rounds":
			damage_mult += 0.3
		# Остальные карты (explosive, incendiary, capacitor, paralysis, conductive)
		# — это «переключатели»: проверяем upgrades.has(...) прямо при выстреле.
	if not animate:
		return
	# «Сочно»: башня подпрыгивает и разлетаются латунные искры
	var tween := create_tween()
	tween.tween_property(_model, "scale", Vector3(1.25, 1.25, 1.25), 0.12)
	tween.tween_property(_model, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK)
	Effects.burst(world, global_position + Vector3(0, 1.5, 0), Color(1.0, 0.85, 0.3), 18, 0.1)


# ИЗМЕНЕНО (новая функция): цель ещё годится? (жива, не умирает, в радиусе)
# ВАЖНО: параметр БЕЗ типа. Если враг уже удалён (queue_free), типизированный параметр «t: Node3D»
# не примет такую ссылку и будет ошибка — поэтому сначала is_instance_valid, потом всё остальное.
func _target_ok(t) -> bool:
	if not is_instance_valid(t):
		return false
	return (t.is_in_group("enemies") or t.is_in_group("enemies_leaving")) and can_hit(t) and _flat_dist(t.global_position) <= get_range()


# ИЗМЕНЕНО (новая функция): может ли эта башня бить врага. Летающих (гарпий) — ТОЛЬКО пулемёт:
# ядро пушки летит по дуге в землю, дробь и огонь — низко. Пулемётные трассеры — прямо в воздух.
func can_hit(enemy) -> bool:
	var flying: bool = enemy.get("flying")
	# «МЁРТВАЯ ЗОНА»: башни стоят на стене и не наклоняют стволы вниз.
	# ИЗМЕНЕНО (решение Никиты 23:40, уточнение): у стены — НИ ОДНА башня не стреляет,
	# ни под собой, ни в стороне. Там работает только масло.
	if not flying and enemy.get("_at_gate"):
		return false
	if kind == Kind.FLAK:
		return flying          # ИЗМЕНЕНО: зенитка — ТОЛЬКО по воздуху
	return not flying          # ИЗМЕНЕНО (20:04): все остальные, И Гатлинг тоже, — только по земле


# ИЗМЕНЕНО (новые функции): ТОЧНОСТЬ
# ИЗМЕНЕНО (решение Никиты 22:15): ТОЧНОСТЬ ЗАВИСИТ ОТ РАССТОЯНИЯ — у пушки и Гатлинга.
# Каждый метр до цели −1% точности (DISTANCE_PENALTY). Враг в 20 м → −20%.
# distance = -1 — расстояние неизвестно (подсказка башни): показываем точность без поправки.
const DISTANCE_PENALTY := 0.01
const DISTANCE_KINDS := [Kind.CANNON, Kind.GATLING]
const MIN_ACCURACY := 0.05                       # хоть 5% шанса попасть остаётся всегда


# ИЗМЕНЕНО 25.12, 00:05 — ПОЧЕМУ ПУШКА «МАЗАЛА»: в подсказке писалось 75 %, но к этому ещё вычиталось
#   по 1 % за каждый метр до цели. Зомби обычно в 20–35 м от пушки → на деле было 40–55 %.
#   Теперь у пушки штраф за расстояние в 4 раза меньше (0.25 % за метр): в 30 м — 85 − 7.5 ≈ 77 %.
#   Снаряд теперь быстрый (31 м/с), а быстрый снаряд меньше «уводит» ветром и движением цели — это честно.
const CANNON_DISTANCE_PENALTY := 0.0025

func get_accuracy(distance: float = -1.0) -> float:
	var acc := minf(ACCURACY.get(kind, 1.0) + accuracy_bonus, MAX_ACCURACY)
	if distance >= 0.0 and DISTANCE_KINDS.has(kind):
		acc -= (CANNON_DISTANCE_PENALTY if kind == Kind.CANNON else DISTANCE_PENALTY) * distance   # дальше цель — больше разброс
	# ИЗМЕНЕНО (20:04): ПЕРЕГРЕВ ГАТЛИНГА — раскалённые стволы «гуляют», пули летят куда попало.
	# lerp: при heat = 0 точность обычная, при heat = 1 — 10%. Между ними — плавно.
	if kind == Kind.GATLING:
		# ИЗМЕНЕНО (решение Никиты 21:25): стреляет быстрее → бьёт менее точно.
		# Точность делится на ускорение (карты «Ленточная подача» и «Раскрутка»): ×1.3 скорости → ÷1.3 точности.
		acc /= rate_mult * _spin_bonus
		acc = lerpf(acc, GATLING_HOT_ACCURACY, heat)
	return maxf(acc, MIN_ACCURACY)


# Бросок: попали или промахнулись. ИЗМЕНЕНО: target — чтобы учесть расстояние до цели
func _hits(target: Node3D = null) -> bool:
	var distance := -1.0
	if is_instance_valid(target):
		distance = global_position.distance_to(target.global_position)
	return randf() < get_accuracy(distance)


# Точка промаха: случайно в стороне от цели на расстоянии от min_r до max_r (по земле)
func _miss_point(center: Vector3, min_r: float, max_r: float) -> Vector3:
	var angle := randf() * TAU
	return center + Vector3(cos(angle), 0, sin(angle)) * randf_range(min_r, max_r)


# ИЗМЕНЕНО (новые функции): дальность и сплэш — их читает и подсказка (круг радиуса)
func get_range() -> float:
	return attack_range * range_mult


# ИЗМЕНЕНО (решение Никиты 21:10): УРОН ОДНОГО ВЫСТРЕЛА.
# У башен, которые бьют НЕ на всё поле (Гатлинг, зенитка, дробовик, огнемёт), карты дальности
# «размазывают» урон: +25% дальности → урон делится на 1.25 (т.е. −20%). Дальше достаёт — бьёт слабее.
# У пушки и гаусса (100% поля) карт дальности нет — для них ничего не меняется.
# ИЗМЕНЕНО 22.12, 06:00 (решение Никиты): ДАЛЬНОСТЬ НЕ РЕЖЕТ УРОН ВЕЗДЕ.
# Было: взял карту дальности ×1.25 → урон ÷1.25 по ВСЕМ целям, даже вблизи.
# Стало: в своей ОБЫЧНОЙ зоне (attack_range — дальность без карт) — полный урон, всегда.
# Карты дальности добавляют ДАЛЬНЮЮ зону (от обычной до новой границы). Там урон слабее:
# на самом краю — FAR_EDGE_DAMAGE (50%), и растёт, пока враг подходит, до 100% на границе обычной зоны.
#   доля = (новая_граница − расстояние) / (новая_граница − обычная)   → 0 на краю, 1 на обычной границе
#   урон × lerp(0.5, 1.0, доля)
const FAR_EDGE_DAMAGE := 0.5
var _dmg_point = null          # куда стреляем сейчас (задаётся перед выстрелом)

func get_damage() -> float:
	var dmg := damage * damage_mult
	if range_mult > 1.0 and _dmg_point != null:
		var base_r := attack_range
		var far_r := attack_range * range_mult
		var d := _flat_dist(_dmg_point)
		if d > base_r:
			var share := clampf((far_r - d) / (far_r - base_r), 0.0, 1.0)
			dmg *= lerpf(FAR_EDGE_DAMAGE, 1.0, share)
	return dmg


func get_splash_radius() -> float:
	if kind != Kind.CANNON:
		return 0.0
	return BASE_SPLASH * splash_mult * (1.3 if upgrades.has("explosive") else 1.0)


# Расстояние ПО ЗЕМЛЕ (без высоты): башня стоит на стене (y = 3), а радиус рисуем на земле.
func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


# ИЗМЕНЕНО (вместо мгновенного look_at): ПОВОРОТ ГОЛОВЫ С КОНЕЧНОЙ СКОРОСТЬЮ.
# Возвращает true, когда голова смотрит на цель достаточно точно (можно стрелять).
#   1. Нужный угол поворота вокруг вертикали: atan2(-x, -z) — «вперёд» у Godot это -Z.
#   2. Разница с текущим углом, приведённая к -180…+180° (wrapf), — чтобы крутиться КОРОТКИМ путём.
#   3. За кадр поворачиваемся не больше чем на turn_speed × delta.
# У тесла-башни головы нет — молния бьёт во все стороны, наводиться не нужно.
func _aim(target: Node3D, delta: float) -> bool:
	return _aim_at_point(target.global_position, delta)


# ИЗМЕНЕНО: то же наведение, но на ТОЧКУ (нужно для ручного управления пальцем)
func _aim_at_point(point: Vector3, delta: float) -> bool:
	if _head == null:
		return true
	var to_target := point - _head.global_position
	var desired := atan2(-to_target.x, -to_target.z)
	var diff := wrapf(desired - _head.rotation.y, -PI, PI)
	var max_step := deg_to_rad(turn_speed * turn_mult) * delta   # ИЗМЕНЕНО 05:15: × карты поворота
	_head.rotation.y += clampf(diff, -max_step, max_step)
	var yaw_ok := absf(rad_to_deg(diff)) <= aim_tolerance
	if kind == Kind.FLAK:
		return _aim_flak_pitch(to_target, max_step) and yaw_ok
	return yaw_ok


# ===============================================================
# ИЗМЕНЕНО 22.12, 05:15 (решение Никиты): ЗЕНИТКА ПОДНИМАЕТ И ОПУСКАЕТ СТВОЛЫ — только от 30° до 90°.
#   Угол места (elevation) = насколько цель выше горизонта, если смотреть из головы зенитки:
#       atan2(высота, расстояние по земле).
#   Стволы физически ходят только в этих пределах: ниже 30° — упираются в щит, выше 90° — это уже
#   «через себя», так не бывает. Если цель позади — голова ПОВОРАЧИВАЕТСЯ (ось Y, 360°),
#   а стволы не перекидываются. Если цель ниже 30° (далеко и низко) — зенитка ждёт, не стреляет.
#   В модели (towers.py) стволы сделаны под 55°, поэтому поворот ствола = нужный угол − 55°.
#   Знак: + вокруг X поднимает ствол к вертикали (проверено по оси ствола (0, sin55, −cos55)).
# ===============================================================
const FLAK_MIN_ELEV := 12.0   # ИЗМЕНЕНО 24.12, 01:15: было 30° — на краю радиуса (20 м) гарпия видна под ~18°, и ПВО молчало, пока она не подлетит на 13 м
const FLAK_MAX_ELEV := 90.0
const FLAK_MODEL_ELEV := 55.0
var _flak_elev := FLAK_MODEL_ELEV   # текущий угол стволов, градусы
var _flak_rest_rot: Array = []      # исходные повороты стволов (из модели)

func _aim_flak_pitch(to_target: Vector3, max_step: float) -> bool:
	var ground := Vector2(to_target.x, to_target.z).length()
	var want := rad_to_deg(atan2(to_target.y, ground))
	var reachable := want >= FLAK_MIN_ELEV                      # выше 90 не бывает: atan2 с ground ≥ 0
	var goal := clampf(want, FLAK_MIN_ELEV, FLAK_MAX_ELEV)
	var step_deg := rad_to_deg(max_step)
	_flak_elev += clampf(goal - _flak_elev, -step_deg, step_deg)
	_set_flak_pitch(_flak_elev)
	return reachable and absf(goal - _flak_elev) <= aim_tolerance


func _set_flak_pitch(elev: float) -> void:
	if _flak_rest_rot.size() != _flak_barrels.size():
		_flak_rest_rot.clear()
		for b in _flak_barrels:
			_flak_rest_rot.append(b.rotation)
	var add := deg_to_rad(elev - FLAK_MODEL_ELEV)
	for k in _flak_barrels.size():
		_flak_barrels[k].rotation = _flak_rest_rot[k] + Vector3(add, 0, 0)


# ИЗМЕНЕНО 24.12, 00:45 (Никита: «скорость ядра пушки +30%»): было 10 м/с, стало 13 м/с.
#   Скорость — горизонтальная; время полёта = расстояние / скорость (shot.gd), поэтому ядро долетает
#   на ~23% быстрее (1 / 1.3) и реже промахивается по бегущим зомби. Действует и на выстрел пальцем.
# ИЗМЕНЕНО 24.12, 20:30 (Никита: «снаряд вместо ядра, в 2 раза быстрее»): 15.6 → 31.2 м/с; дуга ниже
#   (CANNON_ARC 0.1 вместо 0.22 — быстрый снаряд летит почти прямо, а не «навесом», как чугунное ядро).
const CANNON_ARC := 0.1
const CANNON_SHELL_SPEED := 31.2   # было   # ИЗМЕНЕНО 24.12, 00:55 (Никита: «ещё +20%»): 13 × 1.2 = 15.6 м/с (от исходных 10 — в 1.56 раза)

func _fire_cannon(target: Node3D) -> void:
	Effects.play_sound("cannon")  # ИЗМЕНЕНО: звук выстрела
	# ИЗМЕНЕНО: снаряд знает о картах башни (взрыв, огонь) и о том, что он «от пушки»
	var radius := 0.22 * sqrt(damage_mult)  # «Калибр побольше» → ядро заметно крупнее
	# ИЗМЕНЕНО: тяжёлое чугунное ядро — тёмное, медленное (10 м/с), летит по дуге
	# ИЗМЕНЕНО: ТОЧНОСТЬ. Промах → ядро падает в 1.5–3 м от цели (сплэш может всё равно задеть)
	var hit := _hits(target)
	var shot = Effects.shot(world, _muzzle.global_position, target if hit else null, get_damage(), Color(0.18, 0.18, 0.2), CANNON_SHELL_SPEED, radius)
	if not hit:
		var ground := target.global_position
		ground.y = 0.0
		# ИЗМЕНЕНО 25.12, 00:05: промах ближе (1.0–2.2 м вместо 1.5–3 м) — край взрыва (сплэш 1.4 м) часто
		#   всё равно задевает цель: «почти попал» ощущается честнее, чем снаряд в трёх метрах.
		shot.target_point = _miss_point(ground, 1.0, 2.2)
		shot.miss = true
	shot.shell = true                 # ИЗМЕНЕНО 24.12, 20:30: снаряд, а не ядро
	shot.arc_factor = CANNON_ARC
	shot.source = _src()  # ИЗМЕНЕНО 05:50: «gun:<башня>» — урон от пушечной башни + какой именно (цвет цифры урона)
	shot.explosive = upgrades.has("explosive")
	shot.incendiary = upgrades.has("incendiary")
	shot.fragments = upgrades.has("fragments")   # ИЗМЕНЕНО (21:23): осколки вместо рикошета
	_set_splash(shot)
	_cannon_kick()


# ИЗМЕНЕНО (новая функция): сплэш ядра — радиус и доля урона соседям
func _set_splash(shot) -> void:
	shot.splash_radius = get_splash_radius()
	shot.splash_mult = 0.8 if upgrades.has("explosive") else 0.4


# ИЗМЕНЕНО (новая функция): ОТДАЧА + ПАР пушки.
#   1. Голова отъезжает НАЗАД вдоль ствола (+Z в осях головы, вперёд у Godot — это -Z) на 0.3 м
#      и одновременно «клюёт» стволом вверх (поворот вокруг X) — как настоящий откат.
#   2. Возвращается медленнее (0.35 с), с лёгким дотягиванием — тяжёлый механизм.
#   3. Вспышка у дула + небольшое облачко пара вперёд и маленький выдох пара сзади (клапан).
func _cannon_kick() -> void:
	var back := _head.transform.basis.z * 0.3
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_head, "position", _head_rest + back, 0.05)
	tween.tween_property(_head, "rotation:x", 0.18, 0.05)
	tween.chain().set_parallel(true)
	tween.tween_property(_head, "position", _head_rest, 0.35).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_head, "rotation:x", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
	var forward := -_head.global_transform.basis.z
	Effects.muzzle_flash(world, _muzzle.global_position, 0.22)
	Effects.puff(world, _muzzle.global_position, forward + Vector3.UP * 0.3, Color(0.92, 0.92, 0.95), 6, 0.18, 0.7)
	Effects.puff(world, _head.global_position + Vector3.UP * 0.5 - forward * 0.4, Vector3.UP, Color(0.95, 0.95, 0.98), 3, 0.12, 0.6)


# ИЗМЕНЕНО (новая функция): выстрел главной пушки В ТОЧКУ, куда показал игрок.
# Ядро падает в эту точку и бьёт всех вокруг (радиус 1.2 м) — даже если там никого не было.
func _fire_cannon_at_point(point: Vector3) -> void:
	Effects.play_sound("cannon")
	var radius := 0.22 * sqrt(damage_mult)
	var shot = Effects.shot(world, _muzzle.global_position, null, get_damage(), Color(0.18, 0.18, 0.2), CANNON_SHELL_SPEED, radius)
	shot.target_point = point
	shot.shell = true                 # ИЗМЕНЕНО 24.12, 20:30
	shot.arc_factor = CANNON_ARC
	shot.source = _src()
	shot.explosive = upgrades.has("explosive")
	shot.incendiary = upgrades.has("incendiary")
	_set_splash(shot)
	_cannon_kick()


# ИЗМЕНЕНО (новая функция): ПУЛЕМЁТ. Одна пуля за раз, но очень часто; стволы раскручиваются.
func _fire_gatling(target: Node3D) -> void:
	Effects.play_sound("gatling")
	# ИЗМЕНЕНО: 14 рад/с (≈2 оборота в секунду) — на 60 FPS глаз ещё видит вращение
	# (на 30 рад/с шесть стволов «стробили» и казались неподвижными)
	_spin = 14.0
	_shots_fired += 1
	if upgrades.has("spin_up"):
		_spin_bonus = minf(_spin_bonus + 0.05, 2.0)  # чем дольше строчит, тем быстрее (до ×2)
	var muzzle := _muzzle.global_position + Vector3(randf_range(-0.08, 0.08), randf_range(-0.05, 0.05), 0)
	# ИЗМЕНЕНО: пуля — светящийся трассер (жёлтая чёрточка 0.7 м), летит быстро и почти прямо
	# ИЗМЕНЕНО: ТОЧНОСТЬ. Промах — трассер пролетает мимо (в 0.8–1.6 м от цели) и никого не ранит
	var hit := _hits(target)
	var shot = Effects.tracer(world, muzzle, target if hit else null, get_damage(), Color(1.0, 0.85, 0.4), 30.0, 0.05, 0.7)
	if not hit:
		shot.target_point = _miss_point(target.global_position + Vector3(0, 0.5, 0), 0.8, 1.6)
		shot.miss = true
	# ИЗМЕНЕНО (21:12): нагрев теперь считается по ВРЕМЕНИ стрельбы (см. _update_heat), а не за пулю
	_since_shot = 0.0
	shot.source = _src()
	shot.piercing = upgrades.has("piercing")
	shot.incendiary_bullet = upgrades.has("incendiary_belt") and _shots_fired % 5 == 0
	Effects.muzzle_flash(world, _muzzle.global_position, 0.12)
	# Пар: каждый 6-й выстрел — маленький клуб из-под стволов (паровой привод работает)
	if _shots_fired % 6 == 0:
		var forward := -_head.global_transform.basis.z
		Effects.puff(world, _muzzle.global_position - forward * 0.3, Vector3.UP + forward * 0.3, Color(0.93, 0.93, 0.96), 3, 0.12, 0.6)


# ===============================================================
# ИЗМЕНЕНО (18.12 вечер): ЗЕНИТКА
# Снаряд летит не В гарпию, а в точку ВСТРЕЧИ: гарпия летит к стене со скоростью speed, а снаряду
# лететь t = расстояние / 26 м/с секунд → за это время гарпия сдвинется на speed·t вперёд (+Z).
# Это называется «стрельба с упреждением». В точке встречи — разрыв: урон всем летающим в радиусе.
# ===============================================================
func _fire_flak(target: Node3D) -> void:
	Effects.play_sound("flak")
	# ИЗМЕНЕНО (20:04): стволы стреляют ПО ОЧЕРЕДИ: 0 → 1 → 2 → 3 → 0 …
	var k := _flak_next
	_flak_next = (_flak_next + 1) % maxi(_flak_barrels.size(), 1)
	var muzzle: Vector3 = _flak_muzzles[k].global_position if not _flak_muzzles.is_empty() else _muzzle.global_position
	const SHELL_SPEED := 32.0   # ИЗМЕНЕНО 25.12, 00:35: 12 → 32 м/с (×2.7) — быстрые мелкие пули-трассеры
	var flight := muzzle.distance_to(target.global_position) / SHELL_SPEED
	var meet: Vector3 = target.global_position + Vector3(0, 0.4, target.get("speed") * flight)
	if target.get("_at_gate"):
		meet = target.global_position + Vector3(0, 0.4, 0)   # висит у стены — упреждение не нужно
	if not _hits(target):
		meet = _miss_point(meet, 1.2, 2.5)                     # промах: разрыв в стороне (ближе — пули быстрые)
	# ИЗМЕНЕНО 25.12, 00:35: пуля-трассер (светящаяся чёрточка), а не тёмный шар; маленький разрыв в воздухе
	var shot = Effects.shot(world, muzzle, null, get_damage(), Color(1.0, 0.8, 0.35), SHELL_SPEED, 0.06)
	shot.tracer = true
	shot.tracer_length = 0.9
	shot.target_point = meet
	shot.arc_factor = 0.01
	shot.flak_radius = flak_radius * 0.6
	shot.source = _src()
	Effects.muzzle_flash(world, muzzle, 0.18)
	if _flak_barrels.is_empty():
		return
	# Откат ЭТОГО ствола назад вдоль своей оси (от дула к казённику) и возврат
	var barrel := _flak_barrels[k]
	var back: Vector3 = (barrel.global_position - muzzle).normalized() * 0.25
	back = barrel.get_parent().global_transform.basis.inverse() * back   # в локальные оси головы
	var tween := create_tween()
	tween.tween_property(barrel, "position", _flak_rest[k] + back, 0.03)
	tween.tween_property(barrel, "position", _flak_rest[k], 0.15).set_trans(Tween.TRANS_SINE)   # ИЗМЕНЕНО 25.12: быстрая отдача — частая стрельба
	_flak_heat[k] = minf(_flak_heat[k] + 0.055, 1.0)   # ИЗМЕНЕНО 25.12, 00:35: выстрелов в 5 раз больше → нагрев за выстрел в 5 раз меньше
	#   # ИЗМЕНЕНО 25.12, 00:15: ещё на 15 % медленнее (0.315 → 0.274)
	#  # ИЗМЕНЕНО 24.12, 03:15: греется на 30% медленнее (было +0.45 за выстрел)
	_since_shot = 0.0
	# Пар после выстрела — из ВСЕХ горячих стволов (по решению Никиты)
	for j in _flak_barrels.size():
		if _flak_heat[j] > 0.15:
			Effects.puff(world, _flak_muzzles[j].global_position, Vector3.UP, Color(0.93, 0.93, 0.96), 2, 0.12, 0.7)


# ===============================================================
# ИЗМЕНЕНО (18.12 вечер): ПАРОВАЯ ГАУСС-ПУШКА
# Выстрел мгновенный: катушки разгоняют стальной болт паром и магнитом — летит быстрее, чем видно.
# Рисуем ЛУЧ (след болта) от дула до цели. После выстрела катушки раскалены (heat = 1) и остывают
# ~3 сек, шипя паром из клапанов по бокам. С картой «Piercing Slug» болт прошивает всех врагов на линии.
# ===============================================================
# ЗАРЯДКА РЕЛЬСОТРОНА (ИЗМЕНЕНО 26.12.2026, 15:00, новые функции; Никита: «каждое кольцо намагничивается, заливается синим, потом
#   выстрел, отдача и пар»).
#   На стволе RINGS колец. За CHARGE секунд они вспыхивают по очереди от казённика к дулу: сначала тусклый синий, потом
#   почти белый. Загорелось последнее — выстрел. Перезарядка отсчитывается с НАЧАЛА зарядки, поэтому пушка стреляет так же часто.
const RINGS := 5
const CHARGE := 1.1
var _charge_t := -1.0                # сколько секунд заряжаемся; −1 — не заряжаемся
var _rings: Array = []               # материалы колец

func _make_rings() -> void:
	for k in RINGS:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.2
		torus.outer_radius = 0.29
		torus.rings = 16
		torus.ring_segments = 6
		ring.mesh = torus
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.16, 0.18, 0.22)
		m.metallic = 0.5
		m.roughness = 0.4
		m.emission_enabled = true
		m.emission = Color(0.15, 0.5, 1.0)
		m.emission_energy_multiplier = 0.0
		ring.material_override = m
		ring.rotation_degrees.x = 90.0            # тор лежит — ставим его «поперёк» ствола
		ring.position = Vector3(0, 0.32, -0.5 - k * 0.17)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_head.add_child(ring)
		_rings.append(m)


func _charge_step(delta: float) -> void:
	if _rings.is_empty():
		_make_rings()
	_charge_t += delta * rate_mult               # быстрее стреляет — быстрее и заряжается
	for k in RINGS:
		var lit := clampf(_charge_t / CHARGE * RINGS - k, 0.0, 1.0)      # 0 — кольцо ещё пустое, 1 — намагничено
		var hum := 1.0 + 0.25 * sin(_charge_t * 60.0 + k)                 # ток «дрожит»
		_rings[k].emission_energy_multiplier = lit * 4.0 * hum
		_rings[k].emission = Color(0.1, 0.4, 1.0).lerp(Color(0.6, 0.85, 1.0), clampf(_charge_t / CHARGE, 0.0, 1.0) * lit)
	if _charge_t < CHARGE:
		return
	_charge_t = -1.0
	if _target_ok(_target):
		_dmg_point = _target.global_position
		_fire_gauss(_target)
	for m in _rings:                             # кольца гаснут не сразу — остывают
		create_tween().tween_property(m, "emission_energy_multiplier", 0.0, 0.6)
	get_tree().create_timer(0.18, false).timeout.connect(func(): Effects.play_sound("rail_vent"))


func _fire_gauss(target: Node3D) -> void:
	Effects.play_sound("gauss")
	var from := _muzzle.global_position
	var aim := target.global_position + Vector3(0, 0.8, 0)
	var hit := _hits(target)
	if not hit:
		aim = _miss_point(aim, 1.0, 2.0)
	var dir := (aim - from).normalized()
	var end := from + dir * get_range() * 1.05 if upgrades.has("gauss_pierce") or not hit else aim
	var dmg: float = get_damage()
	var victims: Array = []
	if hit:
		victims.append(target)
	if upgrades.has("gauss_pierce"):
		# Все наземные враги, которые ближе 0.8 м к линии выстрела
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy == target or not can_hit(enemy):
				continue
			var p: Vector3 = enemy.global_position + Vector3(0, 0.8, 0)
			var along := (p - from).dot(dir)
			if along > 0.0 and (from + dir * along).distance_to(p) < 0.8 and along < get_range() * 1.05:
				victims.append(enemy)
	for v in victims:
		var big: bool = v.get("kind") in ["cyclops", "golem"]
		v.call("take_damage", dmg * (1.6 if big and upgrades.has("gauss_hunter") else 1.0), _src())
	Effects.beam(world, from, end, Color(0.7, 0.9, 1.0), 0.12)
	Effects.muzzle_flash(world, from, 0.35, Color(0.8, 0.95, 1.0))
	heat = minf(heat + 0.61, 1.0)   # ИЗМЕНЕНО 25.12, 00:15: на 15 % меньше нагрев за выстрел (0.7 → 0.61)
	#   # ИЗМЕНЕНО 24.12, 03:15: катушки греются на 30% меньше за выстрел (было сразу 1.0)
	_since_shot = 0.0
	# Клапаны по бокам: сильный выброс пара в обе стороны
	var side := _head.global_transform.basis.x
	for s in [-1.0, 1.0]:
		Effects.puff(world, _head.global_position + Vector3(0, 0.4, 0) + side * s * 0.35, side * s + Vector3.UP * 0.3, Color(0.95, 0.95, 0.98), 8, 0.22, 1.1)
	var back := _head.transform.basis.z * 0.55    # ИЗМЕНЕНО 26.12.2026, 15:00: отдача сильнее (0.35 → 0.55)
	var tween := create_tween()
	tween.tween_property(_head, "position", _head_rest + back, 0.04)
	tween.tween_property(_head, "position", _head_rest, 0.6).set_trans(Tween.TRANS_SINE)


# ===============================================================
# ИЗМЕНЕНО (18.12 вечер): НАГРЕВ — красная светящаяся плёнка на стволах (Гатлинг) и катушках (гаусс).
# material_overlay рисуется ПОВЕРХ обычного материала: альфа плёнки = нагрев.
# ===============================================================
func _setup_heat() -> void:
	if kind == Kind.FLAK:
		_setup_flak_barrels()
		return
	var part_name := "Barrels" if kind == Kind.GATLING else ("Coils" if kind == Kind.GAUSS else "")
	if part_name == "":
		return
	var part := _model.find_child(part_name, true, false)
	if part == null:
		return
	_heat_mat = StandardMaterial3D.new()
	_heat_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_heat_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_heat_mat.albedo_color = Color(1.0, 0.3, 0.05, 0.0)
	for node in [part] + part.find_children("*", "MeshInstance3D", true, false):
		if node is MeshInstance3D:
			node.material_overlay = _heat_mat
			_heat_parts.append(node)


# ИЗМЕНЕНО (20:04): у зенитки 4 ствола — каждому свой материал-«плёнка» и свой нагрев
func _setup_flak_barrels() -> void:
	for k in 4:
		var barrel := _model.find_child("Barrel_%d" % k, true, false) as Node3D
		var muzzle := _model.find_child("Muzzle_%d" % k, true, false) as Node3D
		if barrel == null or muzzle == null:
			continue
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.3, 0.05, 0.0)
		for node in [barrel] + barrel.find_children("*", "MeshInstance3D", true, false):
			if node is MeshInstance3D:
				node.material_overlay = mat
		_flak_barrels.append(barrel)
		_flak_muzzles.append(muzzle)
		_flak_rest.append(barrel.position)
		_flak_heat.append(0.0)
		_flak_vis.append(0.0)
		_flak_mats.append(mat)


# ИЗМЕНЕНО 24.12, 03:15 (Никита: «анимация, что оружие постепенно накаливается»):
#   1) свечение не прыгает, а плавно догоняет настоящий нагрев (не быстрее HEAT_GLOW_SPEED в секунду);
#   2) цвет идёт как у настоящего металла: тусклый тёмно-красный → красный → оранжевый → жёлто-белый.
#      Значения цвета больше 1 — «ярче белого»: их подхватывает glow экрана, и раскалённый ствол светится.
const HEAT_GLOW_SPEED := 0.9
var _heat_vis := 0.0
var _flak_vis: Array[float] = []

static func heat_color(h: float) -> Color:
	var c: Color
	if h < 0.4:
		c = Color(0.45, 0.04, 0.02).lerp(Color(1.0, 0.15, 0.03), h / 0.4)        # тёмно-красный → красный
	elif h < 0.75:
		c = Color(1.0, 0.15, 0.03).lerp(Color(1.3, 0.55, 0.08), (h - 0.4) / 0.35)  # красный → оранжевый
	else:
		c = Color(1.3, 0.55, 0.08).lerp(Color(1.6, 1.25, 0.6), (h - 0.75) / 0.25)  # оранжевый → жёлто-белый
	c.a = clampf(h * 1.1, 0.0, 0.9)
	return c


func _update_heat(delta: float) -> void:
	_since_shot += delta
	# Зенитка: каждый ствол остывает сам (0.3 в секунду ≈ 3 сек от «докрасна» до холодного)
	for j in _flak_heat.size():
		_flak_heat[j] = maxf(_flak_heat[j] - 0.25 * delta, 0.0)   # ИЗМЕНЕНО 24.12, 04:40: остывает на ~17% медленнее (было 0.3)
		# ИЗМЕНЕНО 24.12, 03:15: свечение ДОГОНЯЕТ нагрев плавно (_heat_vis), а не прыгает с выстрелом
		_flak_vis[j] = move_toward(_flak_vis[j], _flak_heat[j], HEAT_GLOW_SPEED * delta)
		_flak_mats[j].albedo_color = heat_color(_flak_vis[j])
	if _heat_mat == null:
		return
	# Остывание: Гатлинг остывает медленно (греется очередями), гаусс — за ~3 сек
	var cool := 0.125 if kind == Kind.GATLING else 0.275   # ИЗМЕНЕНО 24.12, 04:40 (Никита: «остывание на 15–20% медленнее»): было 0.15 / 0.33 (−17%)
	if _since_shot > 0.3:
		heat = maxf(heat - cool * delta, 0.0)
	elif kind == Kind.GATLING:
		heat = minf(heat + delta / GATLING_HEAT_TIME, 1.0)   # стреляет → греется: 0 → 1 за 10 сек
	# Цвет: тёмно-красный → оранжевый при сильном нагреве; прозрачность = нагрев
	_heat_vis = move_toward(_heat_vis, heat, HEAT_GLOW_SPEED * delta)   # ИЗМЕНЕНО 24.12, 03:15: плавное накаливание
	_heat_mat.albedo_color = heat_color(_heat_vis)
	# Пар при остывании: горячий металл «шипит», пока остывает
	_steam_timer -= delta
	if heat > 0.35 and _since_shot > 0.3 and _steam_timer <= 0.0:
		_steam_timer = 0.35
		var pos: Vector3 = _heat_parts[0].global_position
		Effects.puff(world, pos + Vector3(0, 0.2, 0), Vector3.UP, Color(0.95, 0.95, 0.98), 2, 0.12, 0.8)
		if randf() < 0.3:
			Effects.play_sound("hiss")


# ИЗМЕНЕНО (новая функция): МОРТИРА-«ДРОБОВИК». Веер снарядов: первый — в главную цель,
# остальные — в ближайших к ней врагов (если врагов мало, по нескольку в одного).
# ИЗМЕНЕНО 22.12, 06:10 (решение Никиты): НАСТОЯЩИЙ КОНУС ДРОБИ.
# Было: каждая дробина «самонаводилась» на своего врага где угодно в радиусе.
# Стало: каждая дробина летит ПО ПРЯМОЙ в своём направлении внутри конуса SHOTGUN_CONE_DEG
# (случайный угол от центра — направления на цель). Попадает в ПЕРВОГО врага на своей линии.
# Поэтому: враги толпой рядом — дробь задевает многих; одиночного далеко — часть дроби мимо.
# Как найти «первого на линии» (луч по земле, без высоты):
#   for каждого врага: t = насколько он впереди вдоль луча (скалярное произведение),
#   perp = насколько он сбоку от луча; если 0 < t ≤ дальности и perp < радиуса тела — он на линии.
#   Из всех таких берём с наименьшим t (ближайшего).
const SHOTGUN_CONE_DEG := 30.0

func _fire_mortar(target: Node3D) -> void:
	Effects.play_sound("mortar")
	var from := _muzzle.global_position
	var aim := Vector2(target.global_position.x - from.x, target.global_position.z - from.z).normalized()
	var reach := get_range()
	var enemies: Array = get_tree().get_nodes_in_group("enemies").filter(func(e): return can_hit(e))
	for i in pellets:
		var dir := aim.rotated(deg_to_rad(randf_range(-SHOTGUN_CONE_DEG, SHOTGUN_CONE_DEG) * 0.5))
		var victim: Node3D = null
		var best_t := reach
		for e in enemies:
			var rel := Vector2(e.global_position.x - from.x, e.global_position.z - from.z)
			var t := rel.dot(dir)                         # вперёд вдоль луча
			if t <= 0.0 or t > best_t:
				continue
			var perp := absf(rel.cross(dir))              # вбок от луча
			if perp < float(e.BODY_R.get(e.kind, 0.6)):
				victim = e
				best_t = t
		var spread_offset := Vector3(randf_range(-0.12, 0.12), randf_range(-0.06, 0.06), randf_range(-0.12, 0.12))
		if victim:
			_dmg_point = victim.global_position           # урон зависит от расстояния (дальняя зона)
		var shot = Effects.tracer(world, from + spread_offset, victim, get_damage(), Color(1.0, 0.6, 0.2), 22.0, 0.07, 0.45)
		if victim == null:
			# мимо всех: дробина долетает до края дальности и падает в траву
			shot.target_point = Vector3(from.x + dir.x * reach, 0.2, from.z + dir.y * reach)
			shot.miss = true
		shot.source = _src()
		shot.knockback = upgrades.has("knockback")
		shot.shrapnel = upgrades.has("shrapnel")
	# ИЗМЕНЕНО: вспышка + клуб порохового дыма из стволов (мягкий, круглый — не «пиксели»)
	var forward := -_head.global_transform.basis.z
	Effects.muzzle_flash(world, _muzzle.global_position, 0.3, Color(1.0, 0.7, 0.3))
	Effects.puff(world, _muzzle.global_position, forward + Vector3.UP * 0.2, Color(0.85, 0.85, 0.85), 7, 0.16, 0.7)
	Effects.eject_shell(world, _head.global_position + Vector3.UP * 0.4, _head.global_transform.basis.x)   # ИЗМЕНЕНО 25.12, 19:30: красная гильза вбок
	var back := _head.transform.basis.z * 0.2
	var tween := create_tween()
	tween.tween_property(_head, "position", _head_rest + back, 0.05)
	tween.tween_property(_head, "position", _head_rest, 0.25)


# ИЗМЕНЕНО (новая функция): ОГНЕМЁТ. Каждые 0.2 сек жжёт ВСЕХ врагов в конусе перед соплом.
# Конус: враг ближе дальности И угол между «куда смотрит сопло» и «где враг» меньше flame_cone_deg.
func _fire_flamer(_target: Node3D) -> void:
	_flame.emitting = true
	if _flame_sound_cd <= 0.0:
		Effects.play_sound("flame")
		_flame_sound_cd = 0.4
	var forward := -_head.global_transform.basis.z   # куда смотрит сопло
	forward.y = 0.0
	forward = forward.normalized()
	var reach := attack_range * range_mult
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not can_hit(enemy):
			continue   # ИЗМЕНЕНО: огонь не достаёт летающих
		var to_enemy: Vector3 = enemy.global_position - global_position
		to_enemy.y = 0.0
		if to_enemy.length() > reach:
			continue
		var angle := rad_to_deg(forward.angle_to(to_enemy.normalized()))
		if angle <= flame_cone_deg:
			enemy.call("take_damage", get_damage(), _src())
			if upgrades.has("napalm"):
				enemy.call("ignite", 3.0, get_damage() * 1.5)  # горит ещё 3 сек после
	# ИЗМЕНЕНО 24.12, 01:20 (Никита: «липкий напалм — только с картой»): с картой «Напалм» струя
	#   оставляет на земле ГОРЯЩИЕ ЛИПКИЕ ЛУЖИ. Раз в 0.35 с — новая лужа там, куда падает струя
	#   (40–100% дальности, в пределах конуса). Лужа горит 4 с, обжигает и замедляет вошедших.
	#   Не больше 6 луж от одного огнемёта одновременно — чтобы не нагружать телефон.
	if upgrades.has("napalm") and _napalm_cd <= 0.0:
		_napalm_cd = 0.35
		_napalm_pools = _napalm_pools.filter(func(n): return is_instance_valid(n))
		if _napalm_pools.size() < 6:
			var ang := deg_to_rad(randf_range(-flame_cone_deg, flame_cone_deg) * 0.6)
			var spot := global_position + forward.rotated(Vector3.UP, ang) * reach * randf_range(0.4, 1.0)
			var pool = Effects.fire_patch(world, spot, get_damage() * 2.5, randf_range(0.8, 1.1), 4.0, true)
			if pool:
				_napalm_pools.append(pool)


func _fire_tesla(first: Node3D) -> void:
	# 1. Собираем цепочку: первая цель → ближайший к ней враг → … (до chain_count)
	var chain: Array[Node3D] = [first]
	while chain.size() < chain_count:
		var last := chain[chain.size() - 1]
		var next: Node3D = null
		var best_dist := CHAIN_JUMP
		for enemy in get_tree().get_nodes_in_group("enemies"):
			var e := enemy as Node3D
			if e in chain:
				continue
			var d := last.global_position.distance_to(e.global_position)
			if d < best_dist:
				best_dist = d
				next = e
		if next == null:
			break  # рядом больше никого — молния гаснет
		chain.append(next)

	Effects.play_sound("tesla")  # ИЗМЕНЕНО: звук разряда

	# ИЗМЕНЕНО: «Конденсатор» — каждый 4-й разряд вдвое сильнее (и молния рисуется дважды — толще)
	_shots += 1
	var big := upgrades.has("capacitor") and _shots % 4 == 0
	var hit := get_damage() * (2.0 if big else 1.0)
	if big:
		_flash_orb()

	# 2. Сначала рисуем молнии (пока враги живы и на месте), потом наносим урон
	var from := _muzzle.global_position
	for e in chain:
		var to := e.global_position + Vector3(0, 0.4, 0)
		Effects.lightning(world, from, to)
		if big:
			Effects.lightning(world, from, to)  # вторая молния рядом = «толстый» разряд
		from = to
	for e in chain:
		if not is_instance_valid(e):
			continue
		e.call("take_damage", hit, "tesla")  # call — вызов метода по имени
		# ИЗМЕНЕНО: эффекты карт на врага
		if is_instance_valid(e) and upgrades.has("paralysis") and randf() < 0.2:
			e.call("stun", 0.7)
		if is_instance_valid(e) and upgrades.has("conductive"):
			e.call("shock", 3.0)


# ИЗМЕНЕНО (новая функция): вспышка шара теслы при «большом» разряде конденсатора
func _flash_orb() -> void:
	var orb: Node3D = _model.find_child("Orb", true, false)
	if orb == null:
		return
	var tween := create_tween()
	tween.tween_property(orb, "scale", Vector3.ONE * 1.8, 0.06)
	tween.tween_property(orb, "scale", Vector3.ONE, 0.25)


# Вызывают плевки врагов.
# ИЗМЕНЕНО (новая функция): медленный самоконтроль-ремонт. Таймер копит время; каждые 10 сек,
# если башня повреждена, +1 HP (не выше максимума), обновляем полоску и сообщаем игре.
func _regenerate(delta: float) -> void:
	if hp <= 0.0 or hp >= max_hp:
		_regen_timer = 0.0
		return
	_regen_timer += delta * regen_speed
	if _regen_timer >= REGEN_INTERVAL:
		_regen_timer -= REGEN_INTERVAL
		hp = minf(hp + 1.0, max_hp)
		_update_hp_bar()
		hp_changed.emit(self)
		regenerated.emit(self)


func take_damage(amount: float) -> void:
	# ИЗМЕНЕНО 22.12, 03:40 (решение Никиты): у башен БОЛЬШЕ НЕТ своей жизни.
	# Всё, что попадает в башню (бомбы гарпий, камни катапульт, плевки), бьёт по СТЕНЕ.
	# Башня только вздрагивает — видно, что попали. «Латунная обшивка» по-прежнему уменьшает урон.
	amount *= armor_mult
	var gate = world.get("gate") if world else null
	if gate:
		gate.take_damage(amount)
	var tween := create_tween()
	tween.tween_property(_model, "scale", Vector3(1.15, 0.85, 1.15), 0.06)
	tween.tween_property(_model, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK)
	Effects.play_sound("tower_hit")


# Старая версия (башня теряла свой HP и могла сломаться) — оставлена для истории, не вызывается
func _old_take_damage(amount: float) -> void:
	if hp <= 0.0:
		return
	amount *= armor_mult  # ИЗМЕНЕНО: «Латунная обшивка» уменьшает урон
	hp = maxf(hp - amount, 0.0)
	Effects.damage_number(world, global_position + Vector3(0, 2.2, 0), amount, Color(1, 0.3, 0.3))
	# ИЗМЕНЕНО: реакция на попадание — башню «встряхивает» (сжалась и вернулась)
	var tween := create_tween()
	tween.tween_property(_model, "scale", Vector3(1.15, 0.85, 1.15), 0.06)
	tween.tween_property(_model, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK)
	_update_hp_bar()  # ИЗМЕНЕНО: полоска под башней
	Effects.play_sound("tower_hit")  # ИЗМЕНЕНО: металлический «дзынь» по башне
	hp_changed.emit(self)
	if hp <= 0.0:
		remove_from_group("heroes")
		Effects.burst(world, global_position + Vector3(0, 1, 0), Color(0.85, 0.65, 0.25), 20)  # разлёт латуни
		died.emit(self)
		queue_free()
