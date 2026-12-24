# steam_vent.gd — ИЗМЕНЕНО (22.12.2026, 04:30, новый файл): ПАРОВОЙ КЛАПАН у подножия стены.
# ИЗМЕНЕНО 22.12, 09:00 (решение Никиты: ЭПОХА — РАННЕЕ ЭЛЕКТРИЧЕСТВО, пара в мире нет):
#   это теперь ЭЛЕКТРИЧЕСКИЙ РАЗРЯДНИК. Латунное сопло = электрод. Вместо струи пара — МОЛНИЯ
#   от электрода к земле у ног врагов (2–3 разряда), россыпь голубых искр, треск (tesla.wav).
#   Мощность электросети (Profile.steam_pressure = ток %) так же усиливает урон и ускоряет перезарядку.
#   Имя файла оставлено, чтобы не переделывать game.gd.
#
# ЗАЧЕМ (решение Никиты 22.12, 03:36): котёл с маслом был непонятен игрокам.
#   Задача та же — пушки на стене не могут стрелять вниз, в «мёртвую зону» у самой стены.
#   Теперь у подножия стены под каждым местом башни торчит латунное СОПЛО. Когда к стене
#   подошли враги — клапан с шипением выпускает струю горячего пара: обжигает и отбрасывает.
#   Пар все понимают сразу: «горячо!». И он связан с замком: чем выше давление пара
#   в котлах замка (Profile.steam_pressure), тем сильнее и чаще бьёт клапан.
#
# ИНТЕРФЕЙС — такой же, как был у oil_crew.gd, поэтому game.gd почти не меняется:
#   world, slot_x, ground_z, climb_in(delay), leave()
#
# ЦИКЛ (как у масла, но всё на земле):
#   1. Каждые 0.25 с ищем наземных врагов у стены на своём участке (|x − x места| ≤ REACH).
#   2. Нашли и клапан «заряжен» → ПОДГОТОВКА 0.35 с: сопло дрожит, тонкие струйки пара (предупреждение)
#   3. ВЫБРОС 0.6 с: густая белая струя вперёд, урон + отбрасывание назад.
#   4. ПЕРЕЗАРЯДКА: стрелка манометра на сопле падает и снова поднимается, пока давление не наберётся.
extends Node3D

const Effects = preload("res://scripts/td/effects.gd")

const REACH := 1.6            # полуширина своего участка стены
const COOLDOWN := 4.0         # с: перезарядка при нулевом давлении пара; при 100% — вдвое быстрее
const STEAM_DAMAGE := 60.0    # урон на 1-й волне, растёт с волной (как HP врагов)
const KNOCK := 1.2            # м: на сколько отбрасывает (умножается на «отбрасываемость» врага)
const JET_LEN := 2.4          # м: длина струи

var world: Node3D             # game.gd
var slot_x := 0.0             # X места башни
var ground_z := 0.0           # Z, где враги стоят у стены

var _cooldown := 0.0
var _scan := 0.0
var _busy := false
var _ready_to_work := false
var _root: Node3D             # всё сопло (стоит на земле у стены)
var _nozzle: Node3D           # раструб (дрожит перед выбросом)
var _needle: Node3D           # стрелка манометра
var _wisp := 0.0              # таймер лёгкого «дыхания» пара в покое


func _ready() -> void:
	_build()


# Пар: 0…1 (давление котлов замка). Если котельной нет — 0, клапан всё равно работает, но медленно.
func _pressure() -> float:
	var profile = get_node_or_null("/root/Profile")
	return profile.steam_pressure() / 100.0 if profile else 0.0


# ---------------------------------------------------------------
# МОДЕЛЬ: труба выходит из стены → латунное колено → раструб, смотрит на поле.
# Сверху маленький манометр. Всё из простых фигур (дёшево для телефона).
# Узлы ставим в МИРОВЫЕ координаты: сам скрипт стоит наверху стены (так его ставит game.gd),
# а сопло — внизу, у подножия, прямо перед стеной.
# ---------------------------------------------------------------
func _build() -> void:
	_root = Node3D.new()
	add_child(_root)
	# ИЗМЕНЕНО 04:40: внизу у подножия сопло НЕ ВИДНО с камеры (его закрывает стена).
	# Поэтому клапан стоит на ВЕРХНЕМ краю стены, между зубцами (как бойница), справа от башни,
	# и смотрит раструбом вниз-вперёд — бьёт паром по тем, кто стоит под стеной.
	var wall_front_z := ground_z + 0.9               # ground_z = фронт стены − длина тела врага (0.9)
	var wall_top: float = world.get("WALL_TOP") if world.get("WALL_TOP") != null else 3.0
	_root.global_position = Vector3(slot_x + 1.1, wall_top - 0.2, wall_front_z + 0.1)
	_root.rotation.x = -0.9                          # наклон раструба вниз (≈50°)
	var brass := _mat(Color(0.85, 0.62, 0.25), 0.6, 0.35)
	var iron := _mat(Color(0.2, 0.2, 0.22), 0.5, 0.5)
	# труба из стены (горизонтально, к полю = −Z)
	_cyl(0.16, 0.16, 0.6, Vector3(0, 0.55, -0.25), Vector3(PI / 2, 0, 0), iron, _root)
	# фланец с болтами у стены
	_cyl(0.26, 0.26, 0.08, Vector3(0, 0.55, 0.02), Vector3(PI / 2, 0, 0), brass, _root)
	# раструб (конус расширяется к полю)
	_nozzle = Node3D.new()
	_nozzle.position = Vector3(0, 0.55, -0.55)
	_root.add_child(_nozzle)
	_cyl(0.32, 0.16, 0.4, Vector3(0, 0, -0.2), Vector3(-PI / 2, 0, 0), brass, _nozzle)
	# манометр сверху трубы: круглый корпус + стрелка
	var gauge := _cyl(0.13, 0.13, 0.06, Vector3(0, 0.82, -0.2), Vector3(PI / 2, 0, 0), brass, _root)
	_cyl(0.11, 0.11, 0.01, Vector3(0, 0.035, 0), Vector3.ZERO, _mat(Color(0.95, 0.92, 0.82), 0.0, 0.8), gauge)
	_needle = Node3D.new()
	_needle.position = Vector3(0, 0.82, -0.24)
	_root.add_child(_needle)
	var n := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(0.015, 0.09, 0.01)
	n.mesh = nm
	n.material_override = _mat(Color(0.8, 0.1, 0.08), 0.0, 0.6)
	n.position = Vector3(0, 0.04, 0)
	_needle.add_child(n)
	_root.scale = Vector3.ZERO   # появится в climb_in (вырастет из стены)


# Появление (вместо «человечек лезет по лестнице»): сопло выдвигается из стены
func climb_in(delay: float = 0.0) -> void:
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(_root, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# ИЗМЕНЕНО 24.12, 01:15 (Никита: «пар и искры — только когда стреляют»): при появлении больше НЕ дымит
	tw.tween_callback(func(): _ready_to_work = true)


func leave() -> void:
	_ready_to_work = false
	var tw := create_tween()
	tw.tween_property(_root, "scale", Vector3.ZERO, 0.3)
	tw.tween_callback(queue_free)


# ---------------------------------------------------------------
# РАБОТА
# ---------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_idle(delta)
	if _cooldown > 0.0:
		_cooldown -= delta
	if not _ready_to_work or _busy or _cooldown > 0.0:
		return
	_scan -= delta
	if _scan > 0.0:
		return
	_scan = 0.25
	# ИЗМЕНЕНО 24.12, 01:15 (Никита: «пар появляется, даже когда нету пушек — так нельзя»):
	#   разрядник питается от башни над ним. Нет башни (пустое место или разрушена) — молчит,
	#   ни искр, ни молний.
	if not _tower_alive():
		return
	if not _victims().is_empty():
		_blast()


var slot_index := -1   # ИЗМЕНЕНО 24.12, 01:15: номер места на стене (ставит game.gd → _add_crew)

# Есть ли живая башня на моём месте (roster в game.gd: {"alive": bool, ...})
func _tower_alive() -> bool:
	if slot_index < 0 or world == null:
		return true
	var roster: Array = world.get("roster")
	if roster == null or slot_index >= roster.size():
		return false
	return roster[slot_index].alive


func _victims() -> Array:
	var result: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("flying") or not e.get("_at_gate"):
			continue
		if absf(e.global_position.x - slot_x) <= REACH:
			result.append(e)
	return result


func _jet_origin() -> Vector3:
	return _nozzle.to_global(Vector3(0, 0, -0.45))   # конец раструба (с учётом наклона)


# Подготовка (дрожь + струйки) → выброс (густая струя, урон, отбрасывание) → перезарядка
func _blast() -> void:
	_busy = true
	var tw := create_tween()
	# 1) подготовка: электрод мелко дрожит и сыплет голубыми искрами — «сейчас ударит»
	for k in 5:
		tw.tween_property(_nozzle, "rotation:z", 0.08 * (1 if k % 2 == 0 else -1), 0.07)
	tw.parallel().tween_callback(func(): Effects.burst(world, _jet_origin(), Color(0.55, 0.9, 1.0), 4, 0.05))
	tw.tween_property(_nozzle, "rotation:z", 0.0, 0.03)
	# 2) выброс
	tw.tween_callback(_jet)
	tw.tween_property(_nozzle, "position:z", -0.45, 0.06)   # отдача: раструб дёрнулся
	tw.tween_property(_nozzle, "position:z", -0.55, 0.25)
	tw.tween_interval(0.3)
	tw.tween_callback(func():
		_busy = false
		_cooldown = COOLDOWN / (1.0 + _pressure()))   # 100% пара → перезарядка вдвое быстрее


# Струя: много белых облачков вдоль направления (к полю, чуть вверх) — читается как струя пара
func _jet() -> void:
	var from := _jet_origin()
	var to := Vector3(slot_x, 0.3, ground_z - 0.3)
	# ИЗМЕНЕНО 09:00: 3 молнии от электрода к земле (концы чуть разбросаны) + искры в месте удара
	for k in 3:
		Effects.lightning(world, from, to + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.6, 0.6)))
	Effects.burst(world, to, Color(0.55, 0.9, 1.0), 16, 0.08)
	Effects.play_sound("tesla")
	var power := _power() * (1.0 + _pressure() * 0.5)      # давление пара: до +50% урона
	for e in _victims():
		if not is_instance_valid(e):
			continue
		e.take_damage(STEAM_DAMAGE * power, "tesla")   # ИЗМЕНЕНО 09:00: удар током (бирюзовая цифра урона)
		if is_instance_valid(e) and e.has_method("knock_back"):
			e.knock_back(KNOCK)   # knock_back сам умножает на «отбрасываемость» вида (голем — 0)
	_needle.rotation.z = 2.0                                # стрелка упала — давление сброшено


# Сила растёт как HP монстров: ×(рост HP) за волну
func _power() -> float:
	var wave: int = world.get("wave") if world.get("wave") != null else 1
	return pow(world.ENEMY_HP_GROWTH, maxi(wave - 1, 0))


# В покое: стрелка манометра ползёт к «готово», изредка из сопла вырывается тонкая струйка
func _idle(delta: float) -> void:
	if _needle == null:
		return
	var ready_angle := -1.2 if _cooldown <= 0.0 else -1.2 + 3.2 * clampf(_cooldown / COOLDOWN, 0.0, 1.0)
	_needle.rotation.z = lerpf(_needle.rotation.z, ready_angle, delta * 4.0)
	# ИЗМЕНЕНО 04:50 (Никита: «дым идёт всё время, даже когда не стреляет — убрать»):
	# в покое клапан НЕ дымит. Пар — только при выбросе.


# ---------------------------------------------------------------
# Помощники: материалы и цилиндр
# ---------------------------------------------------------------
func _mat(color: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	return m


func _cyl(top: float, bottom: float, height: float, pos: Vector3, rot: Vector3, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = height
	cm.radial_segments = 10
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi
