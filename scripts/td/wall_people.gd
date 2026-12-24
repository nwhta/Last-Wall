# wall_people.gd — ИЗМЕНЕНО (18.12.2026, 22:26, новый файл): ЛЮДИ НА СТЕНЕ В БОЮ.
#
# Решения Никиты (22:26):
#   0. ИЗМЕНЕНО (23:40): СТЕНА тоже чинится (+1 HP / 10 сек, gate.gd) — цифр нет, вместо этого
#      3 ремонтника с гаечными ключами поднимаются на стену и стучат в разных местах.
#   1. РЕМОНТНИКИ. Башня повреждена (но не разрушена) → по лесенке изнутри замка поднимается
#      ремонтник, встаёт рядом и стучит молотком. Над башней крутится зелёная шестерёнка —
#      знак «чинится». Каждые 10 сек башня получает +1 HP: зелёное «+1» и звук починки
#      (это делает game.gd по сигналу hero.regenerated).
#      Башня починена (или разрушена) → ремонтник бежит к ближайшей лесенке, спускается
#      и уходит за край экрана.
#   2. СТРАЖНИКИ С РУЖЬЯМИ ходят по стене. Спокойно — медленно патрулируют, ружьё на плече.
#      Во время АТАКИ (враги бьют в стену) — бегают туда-сюда, машут руками, волнуются.
#
# Стена — дуга: для любого X её Z считает game.gd (_arc_z). Люди ходят по ВНУТРЕННЕЙ половине
# стены (ближе к замку), чтобы не закрывать башни и котлы.
extends Node3D

const Effects = preload("res://scripts/td/effects.gd")

const GUARDS := 4
const WALK_SPEED := 0.9
const PANIC_SPEED := 3.2
const WALL_MIN_X := -7.3
const WALL_MAX_X := 7.3
const INNER_SHIFT := 0.75          # насколько ближе к замку от середины стены
const LADDERS: Array[float] = [-4.5, 4.5]   # где лесенки (X) на внутренней стороне стены
const CLIMB_HEIGHT := 3.0          # высота стены: столько спускаться по лесенке
const CHECK_TIME := 0.5
const WALL_FIXERS := 3             # ИЗМЕНЕНО (23:40): ремонтников стены
const ICON_HEIGHT := 4.6           # ИЗМЕНЕНО (23:40): значок выше — не мешает видеть башню
const ICON_SCALE := 0.6            # ИЗМЕНЕНО (23:40): и меньше

var world: Node3D                  # game.gd

var _guards: Array = []            # [{node, arms, rifle, target_x, wait}]
var _repairers := {}               # номер места → {node, arm, icon, leaving}
var _check := 0.0
var _gunners := {}                 # ИЗМЕНЕНО (21.12): номер места → стрелок у башни
var _panic := false


func _ready() -> void:
	for k in GUARDS:
		_spawn_guard(lerpf(WALL_MIN_X, WALL_MAX_X, (k + 0.5) / GUARDS))


# Z стены для X (внутренняя половина). Y = верх стены.
func _wall_point(x: float) -> Vector3:
	return Vector3(x, world.WALL_TOP, world._arc_z(x, world.ARC_R) + INNER_SHIFT)


func _physics_process(delta: float) -> void:
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_TIME
		_panic = _is_attack()
		_update_repairers()
	_move_guards(delta)
	for i in _repairers:
		var r: Dictionary = _repairers[i]
		if is_instance_valid(r.icon):
			r.icon.rotate_object_local(Vector3.FORWARD, delta * 3.0)   # шестерёнка-значок крутится в своей плоскости


# Атака = хоть один наземный враг бьёт в стену
func _is_attack() -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("_at_gate") and not e.get("flying"):
			return true
	return false


# ===============================================================
# СТРАЖНИКИ
# ===============================================================
func _spawn_guard(x: float) -> void:
	var man := _make_person(Color(0.3, 0.33, 0.45), Color(0.55, 0.15, 0.12))   # синий мундир, красное кепи
	add_child(man.node)
	man.node.position = _wall_point(x)
	# Ружьё: длинный ствол + приклад, на плече (наклонено назад)
	var rifle := Node3D.new()
	rifle.position = Vector3(0.22, 0.95, 0.05)
	rifle.rotation.x = 0.5
	man.node.add_child(rifle)
	_part(BoxMesh.new(), Vector3(0.05, 0.75, 0.05), Vector3(0, 0.15, 0), Color(0.2, 0.2, 0.22), rifle)    # ствол
	_part(BoxMesh.new(), Vector3(0.08, 0.25, 0.1), Vector3(0, -0.3, 0), Color(0.45, 0.3, 0.16), rifle)    # приклад
	_guards.append({"node": man.node, "arms": man.arms, "rifle": rifle, "target_x": randf_range(WALL_MIN_X, WALL_MAX_X), "wait": randf() * 2.0})


func _move_guards(delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	for g in _guards:
		var node: Node3D = g.node
		var speed := PANIC_SPEED if _panic else WALK_SPEED
		if g.wait > 0.0 and not _panic:
			g.wait -= delta                                        # спокойно постоять
			continue
		var x := move_toward(node.position.x, g.target_x, speed * delta)
		var p := _wall_point(x)
		node.position = Vector3(p.x, p.y + absf(sin(t * (12.0 if _panic else 6.0))) * (0.12 if _panic else 0.04), p.z)
		node.rotation.y = PI / 2 if g.target_x > node.position.x else -PI / 2   # лицом туда, куда идёт
		# Паника: руки вверх-вниз (машет), ружьё дёргается. Спокойно — руки опущены.
		for k in g.arms.size():
			var arm: Node3D = g.arms[k]
			arm.rotation.x = (sin(t * 14.0 + k * PI) * 1.2 - 1.6) if _panic else sin(t * 6.0 + k * PI) * 0.3
		if absf(x - g.target_x) < 0.05:
			# Дошёл — новая точка. В панике — сразу и недалеко (мечется), спокойно — постоять 1–3 сек
			if _panic:
				g.target_x = clampf(x + randf_range(-3.0, 3.0), WALL_MIN_X, WALL_MAX_X)
			else:
				g.target_x = randf_range(WALL_MIN_X, WALL_MAX_X)
				g.wait = randf_range(1.0, 3.0)


# ===============================================================
# РЕМОНТНИКИ
# ===============================================================
func _update_repairers() -> void:
	for i in world.roster.size():
		var data: Dictionary = world.roster[i]
		var tower = data.node
		var needs: bool = data.alive and is_instance_valid(tower) and tower.hp > 0.0 and tower.hp < tower.max_hp
		_want_repairer(i, needs, world.HERO_X[i] - 1.0, world._slot_position(i) + Vector3(0, ICON_HEIGHT, 0))
	# ИЗМЕНЕНО (23:40): стена повреждена → 3 ремонтника с ключами чинят её в разных местах (без значка)
	var gate = world.gate
	var wall_needs: bool = is_instance_valid(gate) and gate.hp > 0.0 and gate.hp < gate.max_hp
	for k in WALL_FIXERS:
		_want_repairer("wall_%d" % k, wall_needs, randf_range(-6.5, 6.5), null)
	# ИЗМЕНЕНО (решение Никиты 21.12, 20:47): у каждой башни — СТРЕЛОК (расчёт). Башня стоит →
	# стрелок поднимается по лесенке и встаёт за ней; башню разрушили → уходит. Видно, что башни —
	# машины, которыми управляют люди, а не «сами стреляют».
	for i in world.roster.size():
		var data: Dictionary = world.roster[i]
		var has_tower: bool = data.alive and is_instance_valid(data.node)
		var g = _gunners.get(i)
		if has_tower and g == null:
			_send_gunner(i)
		elif not has_tower and g != null and is_instance_valid(g):
			_gunners.erase(i)
			_walk_off(g)


# key — номер места башни (int) или "wall_k"; work_x — где встать; icon_pos — где значок (null = без значка)
func _want_repairer(key, needs: bool, work_x: float, icon_pos) -> void:
	var r = _repairers.get(key)
	if needs and r == null:
		_send_repairer(key, work_x, icon_pos)
	elif not needs and r != null and not r.leaving:
		_dismiss_repairer(key)


# Ремонтник поднимается по ближайшей лесенке и идёт к месту работы
func _send_repairer(key, work_x: float, icon_pos) -> void:
	var man := _make_person(Color(0.55, 0.42, 0.2), Color(0.85, 0.65, 0.28))   # рыжая роба, латунная каска
	add_child(man.node)
	# Большой гаечный ключ в правой руке: ручка + «рогатка» на конце
	var tool_arm: Node3D = man.arms[1]
	_part(BoxMesh.new(), Vector3(0.05, 0.36, 0.05), Vector3(0, -0.45, 0.08), Color(0.5, 0.5, 0.55), tool_arm)
	_part(BoxMesh.new(), Vector3(0.06, 0.12, 0.06), Vector3(-0.05, -0.68, 0.08), Color(0.5, 0.5, 0.55), tool_arm)
	_part(BoxMesh.new(), Vector3(0.06, 0.12, 0.06), Vector3(0.05, -0.68, 0.08), Color(0.5, 0.5, 0.55), tool_arm)
	var work := _wall_point(work_x)
	var ladder_x := _nearest_ladder(work_x)
	var foot := _wall_point(ladder_x) + Vector3(0, -CLIMB_HEIGHT, 1.0)   # низ лесенки, внутри замка
	man.node.position = foot
	var icon: Node3D = null
	if icon_pos != null:
		# Значок «чинится»: зелёная шестерёнка высоко над башней — не закрывает саму башню
		icon = _make_gear_icon()
		icon.position = icon_pos
		icon.scale = Vector3.ONE * 0.01
		add_child(icon)
		icon.look_at(world.camera.global_position, Vector3.UP)
		icon.create_tween().tween_property(icon, "scale", Vector3.ONE * ICON_SCALE, 0.3).set_trans(Tween.TRANS_BACK)
	var r := {"node": man.node, "arm": tool_arm, "icon": icon, "leaving": false, "tween": null}
	_repairers[key] = r
	# Путь: подняться по лесенке → пройти по стене к месту → стучать ключом
	var tw: Tween = man.node.create_tween()
	tw.tween_interval(randf() * 0.8)               # стенные ремонтники приходят не все разом
	tw.tween_property(man.node, "position", _wall_point(ladder_x) + Vector3(0, 0, 0.3), 1.2)
	tw.tween_property(man.node, "position", work, absf(work.x - ladder_x) / 2.5 + 0.1)
	tw.tween_callback(_start_hammering.bind(r))
	r.tween = tw


func _start_hammering(r: Dictionary) -> void:
	if r.leaving:
		return
	r.node.rotation.y = PI   # лицом к стене/башне
	var tw: Tween = r.arm.create_tween().set_loops()
	tw.tween_property(r.arm, "rotation:x", -2.2, 0.18)                 # замах
	tw.tween_property(r.arm, "rotation:x", -0.6, 0.12)                 # удар
	tw.tween_callback(func():
		if is_instance_valid(r.node):
			Effects.burst(world, r.node.global_position + Vector3(0.6, 0.7, 0), Color(1.0, 0.85, 0.4), 3, 0.05))
	r["hammer"] = tw


# Починено/разрушено: бегом к лесенке, вниз, и за край экрана (к камере, +Z)
func _dismiss_repairer(i) -> void:
	var r: Dictionary = _repairers[i]
	r.leaving = true
	if r.has("hammer") and r.hammer:
		r.hammer.kill()
	if r.tween and r.tween.is_valid():
		r.tween.kill()
	var icon = r.icon
	if is_instance_valid(icon):
		var it: Tween = icon.create_tween()
		it.tween_property(icon, "scale", Vector3.ONE * 0.01, 0.25)
		it.tween_callback(icon.queue_free)
	var node: Node3D = r.node
	if not is_instance_valid(node):
		_repairers.erase(i)
		return
	r.arm.rotation.x = 0.0
	var ladder_x := _nearest_ladder(node.position.x)
	var top := _wall_point(ladder_x) + Vector3(0, 0, 0.3)
	var bottom := top + Vector3(0, -CLIMB_HEIGHT, 0.7)
	node.rotation.y = PI / 2 if ladder_x > node.position.x else -PI / 2
	var tw := node.create_tween()
	tw.tween_property(node, "position", top, absf(top.x - node.position.x) / 3.5 + 0.1)   # бегом
	tw.tween_callback(func(): node.rotation.y = 0.0)
	tw.tween_property(node, "position", bottom, 1.0)                                       # вниз по лесенке
	tw.tween_property(node, "position", bottom + Vector3(0, 0, 9.0), 2.5)                   # за экран
	tw.tween_callback(node.queue_free)
	tw.tween_callback(func(): _repairers.erase(i))


func _nearest_ladder(x: float) -> float:
	return LADDERS[0] if absf(x - LADDERS[0]) < absf(x - LADDERS[1]) else LADDERS[1]


# ===============================================================
# ФИГУРКИ
# ===============================================================
# Человечек: тело, голова, головной убор, ноги, 2 руки на шарнирах (плечо — точка поворота)
func _make_person(body_color: Color, hat_color: Color) -> Dictionary:
	var node := Node3D.new()
	node.scale = Vector3.ONE * 1.05
	_part(CylinderMesh.new(), Vector3(0.2, 0.62, 0.24), Vector3(0, 0.55, 0), body_color, node)
	var head := SphereMesh.new()
	head.radius = 0.16
	head.height = 0.32
	_part(head, Vector3.ZERO, Vector3(0, 1.0, 0), Color(0.92, 0.75, 0.6), node)
	_part(CylinderMesh.new(), Vector3(0.17, 0.14, 0.17), Vector3(0, 1.16, 0), hat_color, node)
	for side in [-0.09, 0.09]:
		_part(CylinderMesh.new(), Vector3(0.06, 0.3, 0.06), Vector3(side, 0.15, 0), Color(0.18, 0.16, 0.14), node)
	var arms: Array = []
	for side in [-0.25, 0.25]:
		var arm := Node3D.new()
		arm.position = Vector3(side, 0.8, 0)
		node.add_child(arm)
		_part(BoxMesh.new(), Vector3(0.08, 0.38, 0.08), Vector3(0, -0.17, 0), body_color, arm)
		arms.append(arm)
	return {"node": node, "arms": arms}


# ИЗМЕНЕНО (23:40): ПРОРИСОВАННАЯ шестерёнка-значок — чтобы сразу было понятно, что это шестерёнка:
#   обод-кольцо (TorusMesh) + 10 трапециевидных зубцов снаружи + ступица в центре + 4 спицы.
#   Два оттенка зелёного (светлый обод, тёмная ступица) и тёмный «контур» сзади — читается на любом фоне.
#   Строим в плоскости XY (лицом к −Z/+Z), look_at потом разворачивает её к камере.
func _make_gear_icon() -> Node3D:
	var icon := Node3D.new()
	# render_priority — порядок рисования поверх всего: подложка → обод → ступица → дырка
	var outline := _icon_mat(Color(0.02, 0.12, 0.03), 0.0, 1)
	var light := _icon_mat(Color(0.35, 1.0, 0.4), 1.4, 2)
	var dark := _icon_mat(Color(0.1, 0.45, 0.15), 0.6, 3)
	var hole_mat := _icon_mat(Color(0.02, 0.12, 0.03), 0.0, 4)
	# Тёмная подложка — чуть больше шестерёнки, позади: даёт контур
	var back := _icon_disk(0.62, outline)
	back.position.z = 0.04
	icon.add_child(back)
	# Обод: тор, повёрнутый «лицом» к камере
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.3
	torus.outer_radius = 0.46
	torus.rings = 20
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = light
	ring.rotation.x = PI / 2
	icon.add_child(ring)
	# Зубцы: снаружи обода, шире у основания (CylinderMesh с 4 гранями = усечённая пирамидка)
	for k in 10:
		var a := TAU * k / 10.0
		var tooth := MeshInstance3D.new()
		var trap := CylinderMesh.new()
		trap.top_radius = 0.07
		trap.bottom_radius = 0.11
		trap.height = 0.16
		trap.radial_segments = 4
		tooth.mesh = trap
		tooth.material_override = light
		tooth.position = Vector3(cos(a), sin(a), 0) * 0.52
		tooth.rotation.z = a - PI / 2          # «вершиной» наружу
		icon.add_child(tooth)
	# Спицы и ступица
	for k in 4:
		var spoke := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.07, 0.62, 0.06)
		spoke.mesh = box
		spoke.material_override = dark
		spoke.rotation.z = TAU * k / 8.0
		icon.add_child(spoke)
	# ИЗМЕНЕНО (23:53): внутренняя обводка обода (паз) — тёмное тонкое кольцо по внутреннему краю
	var groove := MeshInstance3D.new()
	var groove_torus := TorusMesh.new()
	groove_torus.inner_radius = 0.27
	groove_torus.outer_radius = 0.31
	groove_torus.rings = 24
	groove_torus.ring_segments = 4
	groove.mesh = groove_torus
	groove.material_override = dark
	groove.rotation.x = PI / 2
	icon.add_child(groove)
	var hub := _icon_disk(0.13, dark)
	icon.add_child(hub)
	var hole := _icon_disk(0.06, hole_mat)          # дырка под ось
	hole.position.z = -0.04
	icon.add_child(hole)
	var key := MeshInstance3D.new()                 # шпоночный паз — квадратная выемка у дырки оси
	var key_box := BoxMesh.new()
	key_box.size = Vector3(0.04, 0.05, 0.06)
	key.mesh = key_box
	key.material_override = hole_mat
	key.position = Vector3(0, 0.075, -0.04)
	icon.add_child(key)
	return icon


func _icon_disk(radius: float, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.06
	cyl.radial_segments = 20
	node.mesh = cyl
	node.material_override = mat
	node.rotation.x = PI / 2
	return node


func _icon_mat(color: Color, glow: float, priority: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA   # в прозрачном проходе render_priority соблюдается
	mat.render_priority = priority
	mat.albedo_color = color
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	mat.no_depth_test = true          # видно поверх башни
	return mat


func _part(mesh: PrimitiveMesh, size: Vector3, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	if mesh is CylinderMesh:
		mesh.top_radius = size.x
		mesh.bottom_radius = size.z
		mesh.height = size.y
		mesh.radial_segments = 8
	elif mesh is BoxMesh:
		mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node


# ИЗМЕНЕНО (21.12): СТРЕЛОК — кожаный фартук, кепка, светящиеся очки-«консервы». Поднимается по ближайшей
# лесенке и встаёт позади башни (ближе к замку), руки на рычагах — слегка покачиваются.
func _send_gunner(i: int) -> void:
	var man := _make_person(Color(0.4, 0.27, 0.17), Color(0.2, 0.17, 0.15))
	add_child(man.node)
	var goggles := _part(BoxMesh.new(), Vector3(0.26, 0.06, 0.05), Vector3(0, 1.02, 0.15), Color(0.95, 0.65, 0.25), man.node)
	var gm := goggles.material_override as StandardMaterial3D
	gm.emission_enabled = true
	gm.emission = Color(0.95, 0.6, 0.2)
	gm.emission_energy_multiplier = 1.5
	var slot_x: float = world.HERO_X[i]
	var post := _wall_point(slot_x + 0.2) + Vector3(0, 0, 0.15)
	var ladder_x := _nearest_ladder(slot_x)
	man.node.position = _wall_point(ladder_x) + Vector3(0, -CLIMB_HEIGHT, 1.0)
	_gunners[i] = man.node
	var tw: Tween = man.node.create_tween()
	tw.tween_interval(randf() * 0.6)
	tw.tween_property(man.node, "position", _wall_point(ladder_x) + Vector3(0, 0, 0.3), 1.0)
	tw.tween_property(man.node, "position", post, absf(post.x - ladder_x) / 2.8 + 0.1)
	tw.tween_callback(func():
		man.node.rotation.y = PI                       # лицом к полю (как башня)
		for arm in man.arms:
			var sway: Tween = arm.create_tween().set_loops()
			sway.tween_property(arm, "rotation:x", -1.1, 0.8 + randf() * 0.4)
			sway.tween_property(arm, "rotation:x", -0.7, 0.8 + randf() * 0.4))


# Уйти: к лесенке, вниз и за экран
func _walk_off(node: Node3D) -> void:
	var ladder_x := _nearest_ladder(node.position.x)
	var top := _wall_point(ladder_x) + Vector3(0, 0, 0.3)
	var bottom := top + Vector3(0, -CLIMB_HEIGHT, 0.7)
	var tw := node.create_tween()
	tw.tween_property(node, "position", top, absf(top.x - node.position.x) / 3.5 + 0.1)
	tw.tween_property(node, "position", bottom, 1.0)
	tw.tween_property(node, "position", bottom + Vector3(0, 0, 9.0), 2.5)
	tw.tween_callback(node.queue_free)
