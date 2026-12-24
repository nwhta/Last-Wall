# oil_crew.gd — ИЗМЕНЕНО (18.12.2026, 22:16, новый файл): КОТЁЛ С КИПЯЩИМ МАСЛОМ И ЧЕЛОВЕЧЕК.
#
# ЗАЧЕМ (решение Никиты 22:16–22:17):
#   Пушки стоят НА стене и не могут наклонить стволы вниз — по врагам, которые уже бьют
#   в стену, они не стреляют («мёртвая зона», см. hero.gd → can_hit).
#   Поэтому у КАЖДОЙ башни стоит человек с котлом кипящего масла. Когда внизу под его
#   участком стены есть враги — он наклоняет котёл и выливает масло им на головы.
#
# КАК ПОЯВЛЯЕТСЯ:
#   ИЗМЕНЕНО (решение Никиты 22:26): котлы стоят на ВСЕХ 5 местах стены с начала боя —
#   человечки поднимаются по лестнице один за другим. Есть башня на месте или нет — котёл работает.
#
# ЦИКЛ:
#   1. Каждые 0.25 сек смотрим: есть ли НАЗЕМНЫЕ враги у стены (_at_gate) на моём участке
#      (|x врага − x башни| ≤ REACH, т.е. полстены до соседних мест).
#   2. Есть, и котёл нагрет → наклоняем котёл (0.4 сек), льётся струя (0.5 сек),
#      всплеск: урон всем врагам на участке + они горят 3 сек. Звук шипения.
#   3. Котёл ставим обратно и он снова греется COOLDOWN сек (под котлом огонь, пар идёт сильнее).
#
# БАЛАНС: урон масла растёт вместе с HP монстров (+30% за волну) — иначе к 8-й волне
#   масло стало бы бесполезным (см. _oil_power).
extends Node3D

const Effects = preload("res://scripts/td/effects.gd")

const REACH := 1.6            # полуширина «своего» участка стены (места через 3 м → участки сходятся)
const COOLDOWN := 4.0         # сек: котёл снова нагревается (ИЗМЕНЕНО 22.12, 01:50: было 6 — орки умирали слишком долго)
const OIL_DAMAGE := 60.0      # урон на 1-й волне (ИЗМЕНЕНО 01:50: было 30; орк — 120 HP → теперь 1–2 ковша); растёт с волной
const BURN_SECONDS := 3.0
const BURN_DPS := 10.0        # ИЗМЕНЕНО (01:50): было 6
const SIDE_OFFSET := 1.2      # котёл стоит справа от башни
const CLIMB_TIME := 1.4

var world: Node3D             # game.gd: враги, эффекты
var slot_x := 0.0             # X башни
var ground_z := 0.0           # Z, где враги стоят у стены (сюда падает масло)

var _cooldown := 0.0
var _scan := 0.0
var _busy := false            # сейчас льёт — не начинать заново
var _ready_to_work := false   # пока поднимается по лестнице — не работает
var _pot: Node3D              # котёл (наклоняется)
var _man: Node3D              # человечек
var _arms: Array = []         # руки (поднимает, когда толкает котёл)
var _fire: MeshInstance3D     # огонь под котлом
var _bubble_timer := 0.0


func _ready() -> void:
	_build_pot()
	_build_man()


# ---------------------------------------------------------------
# МОДЕЛИ (простые фигуры, как рабочие в замке)
# ---------------------------------------------------------------
# Котёл: треножник + чугунный котёл + огонь снизу. Стоит у переднего края стены.
func _build_pot() -> void:
	var stand := Node3D.new()
	stand.position = Vector3(SIDE_OFFSET, 0, -0.55)
	add_child(stand)
	for k in 3:   # три ножки треножника
		var a := TAU * k / 3.0
		var leg := _cyl(0.035, 0.035, 0.75, Vector3(cos(a) * 0.3, 0.35, sin(a) * 0.3), Color(0.3, 0.25, 0.2), stand)
		leg.rotation = Vector3(sin(a) * 0.25, 0, -cos(a) * 0.25)
	_fire = _cyl(0.0, 0.2, 0.35, Vector3(0, 0.2, 0), Color(1.0, 0.55, 0.1), stand)
	_fire.material_override = _glow(Color(1.0, 0.5, 0.1))
	# ИЗМЕНЕНО (22.12, 01:30): по концепту ChatGPT — каменная жаровня под котлом с раскалённым
	# ободом углей, латунный пояс и бирюзовый эфирный кристалл в «фонаре» сбоку
	_cyl(0.3, 0.36, 0.22, Vector3(0, 0.11, 0), Color(0.33, 0.31, 0.3), stand)                 # жаровня
	_cyl(0.37, 0.37, 0.04, Vector3(0, 0.14, 0), Color(0.82, 0.62, 0.26), stand)               # латунный пояс
	var embers := _cyl(0.29, 0.29, 0.03, Vector3(0, 0.23, 0), Color(1.0, 0.4, 0.1), stand)
	embers.material_override = _glow(Color(1.0, 0.35, 0.08))                                   # угли
	_cyl(0.06, 0.06, 0.24, Vector3(0.4, 0.2, 0.0), Color(0.82, 0.62, 0.26), stand)            # фонарь
	var crystal := _cyl(0.04, 0.04, 0.2, Vector3(0.4, 0.2, 0.0), Color(0.3, 1.0, 0.85), stand)
	crystal.material_override = _glow(Color(0.3, 1.0, 0.85))
	crystal.scale = Vector3(1.3, 1, 1.3)
	# Котёл — отдельный узел с центром поворота у переднего края: так он «переливается через стену»
	_pot = Node3D.new()
	_pot.position = Vector3(0, 0.62, -0.3)
	stand.add_child(_pot)
	_cyl(0.38, 0.28, 0.45, Vector3(0, 0.0, 0.3), Color(0.16, 0.15, 0.15), _pot)       # чугунный котёл
	_cyl(0.4, 0.4, 0.05, Vector3(0, 0.23, 0.3), Color(0.82, 0.62, 0.26), _pot)        # латунный обод
	var oil := _cyl(0.34, 0.34, 0.03, Vector3(0, 0.22, 0.3), Color(0.95, 0.65, 0.15), _pot)
	oil.material_override = _glow(Color(0.95, 0.6, 0.12))                              # раскалённое масло


# Человечек: комбинезон, голова, кепка с латунными очками, руки. Стоит за котлом.
func _build_man() -> void:
	_man = Node3D.new()
	_man.position = Vector3(SIDE_OFFSET, 0, 0.35)
	_man.scale = Vector3.ONE * 1.1
	add_child(_man)
	_cyl(0.2, 0.24, 0.65, Vector3(0, 0.55, 0), Color(0.35, 0.28, 0.22), _man)           # тело
	_sphere(0.17, Vector3(0, 1.03, 0), Color(0.92, 0.75, 0.6), _man)                    # голова
	_cyl(0.19, 0.19, 0.12, Vector3(0, 1.17, 0), Color(0.22, 0.2, 0.18), _man)           # кепка
	_box(Vector3(0.26, 0.06, 0.06), Vector3(0, 1.2, -0.16), Color(0.85, 0.65, 0.28), _man)   # очки на кепке
	for side in [-0.09, 0.09]:
		_cyl(0.065, 0.065, 0.3, Vector3(side, 0.15, 0), Color(0.18, 0.16, 0.14), _man)  # ноги
	for side in [-0.26, 0.26]:
		var arm := Node3D.new()
		arm.position = Vector3(side, 0.8, 0)   # плечо — точка поворота руки
		_man.add_child(arm)
		_box(Vector3(0.09, 0.4, 0.09), Vector3(0, -0.18, 0), Color(0.35, 0.28, 0.22), arm)
		_arms.append(arm)


# ---------------------------------------------------------------
# ПОЯВЛЕНИЕ: поднимается по лестнице изнутри замка (снизу-сзади) к котлу
# ---------------------------------------------------------------
func climb_in(delay: float = 0.0) -> void:
	var stand_pos := _man.position
	_man.position = stand_pos + Vector3(0, -1.3, 1.2)
	_man.visible = false
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func(): _man.visible = true)
	# 4 «ступеньки»: каждый шаг немного вверх и вперёд
	for n in 4:
		var p := stand_pos + Vector3(0, -1.3 + 1.3 * (n + 1) / 4.0, 1.2 - 1.2 * (n + 1) / 4.0)
		tw.tween_property(_man, "position", p, CLIMB_TIME / 4.0).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): _ready_to_work = true)


# Башню разрушили: человечек убегает вниз по лестнице и исчезает
func leave() -> void:
	_ready_to_work = false
	var tw := create_tween()
	tw.tween_property(_man, "position", _man.position + Vector3(0, -1.4, 1.4), 0.8)
	tw.tween_callback(queue_free)


# ---------------------------------------------------------------
# РАБОТА
# ---------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_bubbles(delta)
	if _cooldown > 0.0:
		_cooldown -= delta
	if not _ready_to_work or _busy or _cooldown > 0.0:
		return
	_scan -= delta
	if _scan > 0.0:
		return
	_scan = 0.25
	if not _victims().is_empty():
		_pour()


# Враги на моём участке, которые стоят у стены (именно их пушки не достают)
func _victims() -> Array:
	var result: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("flying") or not e.get("_at_gate"):
			continue
		if absf(e.global_position.x - global_position.x) <= REACH:
			result.append(e)
	return result


# Вылить масло: наклон → струя → всплеск и урон → котёл на место
func _pour() -> void:
	_busy = true
	var tw := create_tween()
	for arm in _arms:   # руки вперёд — толкает котёл
		tw.parallel().tween_property(arm, "rotation:x", -1.2, 0.3)
	tw.tween_property(_pot, "rotation:x", -1.4, 0.4).set_trans(Tween.TRANS_SINE)   # котёл наклоняется к полю
	tw.tween_callback(_stream)
	tw.tween_interval(0.5)                     # масло летит вниз
	tw.tween_callback(_splash)
	tw.tween_interval(0.3)
	tw.tween_property(_pot, "rotation:x", 0.0, 0.5).set_trans(Tween.TRANS_SINE)
	for arm in _arms:
		tw.parallel().tween_property(arm, "rotation:x", 0.0, 0.4)
	tw.tween_callback(func():
		_busy = false
		_cooldown = COOLDOWN)


# Струя: оранжевые светящиеся капли от края котла до земли
func _stream() -> void:
	var top := _pot.global_position + Vector3(0, 0.0, -0.5)
	var bottom := Vector3(top.x, 0.2, ground_z)
	for n in 10:
		var drop := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = randf_range(0.08, 0.14)
		mesh.height = mesh.radius * 2.5          # вытянутая капля
		drop.mesh = mesh
		drop.material_override = _glow(Color(1.0, 0.6, 0.12))
		world.add_child(drop)
		drop.global_position = top
		var tw := drop.create_tween()
		tw.tween_interval(n * 0.035)              # капли одна за другой → струя
		tw.tween_property(drop, "global_position", bottom + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3)), 0.45) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)   # падение с ускорением
		tw.tween_callback(drop.queue_free)
	Effects.play_sound("flame")


# Всплеск: урон всем на участке, поджог, пар и брызги
func _splash() -> void:
	var pos := Vector3(global_position.x + SIDE_OFFSET * 0.5, 0.3, ground_z)
	Effects.burst(world, pos, Color(1.0, 0.6, 0.15), 22, 0.12)
	for k in 6:
		var a := TAU * k / 6.0
		Effects.puff(world, pos, Vector3(cos(a), 0.8, sin(a)), Color(0.95, 0.95, 0.97), 2, 0.35, 1.2)
	Effects.play_sound("hiss")
	var oil_power := _oil_power()
	for e in _victims():
		if is_instance_valid(e):
			e.take_damage(OIL_DAMAGE * oil_power, "fire")
			if is_instance_valid(e) and e.has_method("ignite"):
				e.ignite(BURN_SECONDS, BURN_DPS * oil_power)


# Сила масла растёт как HP монстров: ×1.3 за волну (берём номер волны и рост у game.gd)
func _oil_power() -> float:
	var wave: int = world.get("wave") if world.get("wave") != null else 1
	return pow(world.ENEMY_HP_GROWTH, maxi(wave - 1, 0))


# Пока котёл греется — огонь под ним больше, масло бурлит (пар). Готов — огонь маленький.
func _bubbles(delta: float) -> void:
	_bubble_timer -= delta
	var heating := _cooldown > 0.0
	_fire.scale = Vector3.ONE * ((1.3 if heating else 0.8) + sin(Time.get_ticks_msec() * 0.02) * 0.15)
	if _bubble_timer <= 0.0:
		_bubble_timer = 0.35 if heating else 0.9
		Effects.puff(world, _pot.global_position + Vector3(0, 0.3, 0), Vector3.UP, Color(0.9, 0.9, 0.92), 1, 0.18, 0.9)


# ---------------------------------------------------------------
# ПОМОЩНИКИ ДЛЯ ФИГУР
# ---------------------------------------------------------------
func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.8
	return m


func _glow(color: Color) -> StandardMaterial3D:
	var m := _mat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.5
	return m


func _cyl(top: float, bottom: float, height: float, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 10
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	parent.add_child(node)
	return node


func _sphere(radius: float, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	parent.add_child(node)
	return node


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	parent.add_child(node)
	return node
