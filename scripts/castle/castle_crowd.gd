# castle_crowd.gd — ИЗМЕНЕНО (21.12.2026, 22:12, новый файл): ГОРОД ЖИВЁТ МЕЖДУ БОЯМИ.
#
# Решение Никиты (22:12): в городе всегда должна быть ДИНАМИКА, иначе кажется, что всё застыло.
# Здесь — то, что движется постоянно (вдобавок к рабочим, покупателям, стражникам, вагонетке, дирижаблю):
#   1. ГОРОЖАНЕ (20 человек) гуляют по дорожкам двора: идут по точкам дорожки, иногда останавливаются,
#      разворачиваются. У некоторых корзины или мешки. ДЕТИ — меньше ростом и бегают быстрее.
#   2. ПТИЦЫ: две стаи кружат над замком, машут крыльями, медленно меняют высоту.
#   3. ГОЛУБИ на площади: клюют брусчатку, иногда вспархивают и садятся в другом месте.
extends Node3D

var life: Node3D                 # castle_life.gd — у него дорожки (_paths) и площадь
var castle: Node3D

var _walkers: Array = []         # {node, path, i, dir, speed, pause, arms}
var _flocks: Array = []          # {birds: [{node, wing_l, wing_r, phase, offset}], center, radius, height, speed, angle}
var _pigeons: Array = []         # {node, target, state, timer}
var _time := 0.0


func _ready() -> void:
	# ИЗМЕНЕНО (22.12, 02:40): число горожан зависит от графики — каждый человечек ~10 отрисовок
	var count: int = 0   # ИЗМЕНЕНО 22.12, 06:30 (решение Никиты): ЛЮДЕЙ В ЗАМКЕ НЕТ — сильно грузили телефон (было 8/14/20 по графике). Птицы и голуби остались.
	for k in count:
		_spawn_walker(k)
	_spawn_flock(Vector3(-4, 0, -10), 14.0, 11.0, 0.25, 7)
	_spawn_flock(Vector3(8, 0, 4), 9.0, 9.0, -0.35, 5)
	for k in 8:
		_spawn_pigeon()


# ---------------------------------------------------------------
# 1. ГОРОЖАНЕ
# ---------------------------------------------------------------
func _spawn_walker(k: int) -> void:
	var paths: Array = life._paths
	if paths.is_empty():
		return
	var kid := k % 5 == 0
	var colors := [Color(0.48, 0.2, 0.18), Color(0.2, 0.28, 0.42), Color(0.5, 0.42, 0.22), Color(0.3, 0.36, 0.26), Color(0.42, 0.36, 0.33)]
	var node := Node3D.new()
	node.scale = Vector3.ONE * (0.85 if kid else 1.3)
	add_child(node)
	var body_color: Color = colors[k % colors.size()]
	_cyl(0.2, 0.25, 0.65, Vector3(0, 0.55, 0), body_color, node)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.17
	sphere.height = 0.34
	head.mesh = sphere
	head.material_override = _mat(Color(0.88, 0.7, 0.56) if k % 3 else Color(0.6, 0.44, 0.32))
	head.position = Vector3(0, 1.03, 0)
	node.add_child(head)
	if k % 2 == 0:
		_cyl(0.19, 0.19, 0.1, Vector3(0, 1.18, 0), Color(0.25, 0.2, 0.16), node)    # шляпа/кепка
	else:
		_cyl(0.2, 0.15, 0.22, Vector3(0, 1.08, -0.05), body_color.darkened(0.3), node)   # платок/капюшон
	# ИЗМЕНЕНО (22:53): у горожан появились ноги на шарнирах — шагают в такт рукам
	var legs: Array = []
	for side in [-0.09, 0.09]:
		var hip := Node3D.new()
		hip.position = Vector3(side, 0.3, 0)
		node.add_child(hip)
		_box(Vector3(0.11, 0.3, 0.11), Vector3(0, -0.15, 0), Color(0.18, 0.16, 0.14), hip)
		legs.append(hip)
	var arms: Array = []
	for side in [-0.25, 0.25]:
		var arm := Node3D.new()
		arm.position = Vector3(side, 0.78, 0)
		node.add_child(arm)
		_box(Vector3(0.08, 0.36, 0.08), Vector3(0, -0.16, 0), body_color, arm)
		arms.append(arm)
	if k % 4 == 1:
		_box(Vector3(0.3, 0.22, 0.25), Vector3(0.3, 0.45, 0.1), Color(0.6, 0.45, 0.25), node)   # корзина
	elif k % 4 == 3:
		_box(Vector3(0.35, 0.45, 0.25), Vector3(0, 0.75, -0.22), Color(0.55, 0.5, 0.38), node)  # мешок за спиной
	var path: Array = paths.pick_random()
	var i := randi_range(0, path.size() - 1)
	node.position = path[i]
	# ИЗМЕНЕНО (решение Никиты 22:53): часть горожан ходит ПАРАМИ. Второй — «спутник»: идёт рядом
	# (на 0.65 м вбок от первого), в том же темпе; когда пара останавливается — поворачиваются друг
	# к другу и «болтают» (жестикулируют). У ребёнка спутник — взрослый (мама/папа).
	var w := {"node": node, "path": path, "i": i, "dir": 1 if randf() < 0.5 else -1,
		"speed": (2.4 if kid else randf_range(1.0, 1.5)) * 0.8, "pause": 0.0, "arms": arms, "legs": legs, "kid": kid, "buddy": null}
	if k % 3 == 0:
		w.buddy = _make_buddy(k)
		w.speed = minf(w.speed, 1.2 * 0.8)          # пара идёт не спеша, ребёнок подстраивается
	_walkers.append(w)


# Спутник — такой же человечек, но без своей логики: позицию и шаги ему задаёт ведущий
func _make_buddy(k: int) -> Dictionary:
	var colors := [Color(0.6, 0.3, 0.35), Color(0.25, 0.4, 0.45), Color(0.45, 0.4, 0.3), Color(0.35, 0.3, 0.45)]
	var node := Node3D.new()
	node.scale = Vector3.ONE * 1.3
	add_child(node)
	var body: Color = colors[k % colors.size()]
	_cyl(0.22, 0.3, 0.7, Vector3(0, 0.55, 0), body, node)          # платье/плащ чуть шире
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.17
	sphere.height = 0.34
	head.mesh = sphere
	head.material_override = _mat(Color(0.9, 0.73, 0.58))
	head.position = Vector3(0, 1.03, 0)
	node.add_child(head)
	_cyl(0.24, 0.24, 0.05, Vector3(0, 1.17, 0), body.darkened(0.4), node)   # шляпка с полями
	var legs: Array = []
	for side in [-0.09, 0.09]:
		var hip := Node3D.new()
		hip.position = Vector3(side, 0.3, 0)
		node.add_child(hip)
		_box(Vector3(0.11, 0.3, 0.11), Vector3(0, -0.15, 0), Color(0.2, 0.17, 0.15), hip)
		legs.append(hip)
	var arms: Array = []
	for side in [-0.27, 0.27]:
		var arm := Node3D.new()
		arm.position = Vector3(side, 0.78, 0)
		node.add_child(arm)
		_box(Vector3(0.08, 0.36, 0.08), Vector3(0, -0.16, 0), body, arm)
		arms.append(arm)
	return {"node": node, "arms": arms, "legs": legs}


# Идём к следующей точке дорожки. Дошли до конца — разворот (или переход на другую дорожку).
func _update_walkers(delta: float) -> void:
	for w in _walkers:
		var node: Node3D = w.node
		if w.pause > 0.0:
			w.pause -= delta                                   # стоит, «болтает» — чуть покачивается
			node.rotation.y += sin(_time * 1.5) * delta * 0.3
			_swing(w, 0.0)
			if w.buddy != null:
				_buddy_talk(w)
			continue
		var path: Array = w.path
		var target: Vector3 = path[w.i]
		var to := target - node.position
		to.y = 0
		if to.length() < 0.15:
			w.i += w.dir
			if w.i < 0 or w.i >= path.size():
				if randf() < 0.4:                              # иногда сворачивает на другую дорожку
					w.path = life._paths.pick_random()
					w.i = 0
					w.dir = 1
					node.position = w.path[0]
				else:
					w.dir = -w.dir
					w.i = clampi(w.i, 0, path.size() - 1)
				w.pause = randf_range(0.5, 3.0)
			elif randf() < 0.01:
				w.pause = randf_range(1.0, 4.0)                # остановился посреди улицы
			continue
		var step: float = w.speed * delta
		node.position += to.normalized() * minf(step, to.length())
		node.position.y = absf(sin(_time * (14.0 if w.kid else 9.0) + node.position.x)) * 0.05
		node.rotation.y = lerp_angle(node.rotation.y, atan2(to.x, to.z), 8.0 * delta)
		_swing(w, 0.45)                                         # ИЗМЕНЕНО (22:53): руки и ноги в такт
		if w.buddy != null:
			_buddy_follow(w)


# ИЗМЕНЕНО (22:53): шаг. Нога и рука одной стороны — в противофазе (как у живых людей)
func _swing(w: Dictionary, amount: float) -> void:
	var f := _time * (14.0 if w.kid else 9.0)
	for k in w.arms.size():
		w.arms[k].rotation.x = sin(f + k * PI) * amount
	for k in w.legs.size():
		w.legs[k].rotation.x = -sin(f + k * PI) * amount * 1.1


# Спутник идёт РЯДОМ: точка «справа» от ведущего. Направление «вправо» = поворот вектора «вперёд»
# на −90° вокруг оси Y. Шагает в той же фазе — пара идёт в ногу.
func _buddy_follow(w: Dictionary) -> void:
	var lead: Node3D = w.node
	var b: Node3D = w.buddy.node
	var fwd := Vector3(sin(lead.rotation.y), 0, cos(lead.rotation.y))
	var right := fwd.rotated(Vector3.UP, -PI / 2)
	b.position = lead.position + right * 0.65
	b.rotation.y = lead.rotation.y
	var f := _time * 9.0 + 0.4
	for k in 2:
		w.buddy.arms[k].rotation.x = sin(f + k * PI) * 0.4
		w.buddy.legs[k].rotation.x = -sin(f + k * PI) * 0.5


# Остановились — повернулись друг к другу, спутник жестикулирует (разговор)
func _buddy_talk(w: Dictionary) -> void:
	var lead: Node3D = w.node
	var b: Node3D = w.buddy.node
	var to := lead.position - b.position
	b.rotation.y = lerp_angle(b.rotation.y, atan2(to.x, to.z), 0.1)
	lead.rotation.y = lerp_angle(lead.rotation.y, atan2(-to.x, -to.z), 0.1)
	for k in 2:
		w.buddy.legs[k].rotation.x = 0.0
	w.buddy.arms[0].rotation.x = -0.6 + sin(_time * 5.0) * 0.4      # «объясняет» рукой
	w.buddy.arms[1].rotation.x = 0.0


# ---------------------------------------------------------------
# 2. ПТИЦЫ
# ---------------------------------------------------------------
func _spawn_flock(center: Vector3, radius: float, height: float, speed: float, count: int) -> void:
	var birds: Array = []
	for k in count:
		var bird := Node3D.new()
		bird.scale = Vector3.ONE * 0.55            # маленькие — не закрывают вид при приближении
		add_child(bird)
		_box(Vector3(0.12, 0.1, 0.4), Vector3.ZERO, Color(0.12, 0.11, 0.12), bird)
		var wings: Array = []
		for side in [-1.0, 1.0]:
			var pivot := Node3D.new()
			bird.add_child(pivot)
			_box(Vector3(0.6, 0.03, 0.22), Vector3(side * 0.3, 0, 0), Color(0.15, 0.14, 0.15), pivot)
			wings.append([pivot, side])
		birds.append({"node": bird, "wings": wings, "phase": randf() * TAU,
			"offset": Vector3(randf_range(-2.5, 2.5), randf_range(-1.0, 1.0), randf_range(-2.5, 2.5))})
	_flocks.append({"birds": birds, "center": center, "radius": radius, "height": height, "speed": speed, "angle": randf() * TAU})


# Стая летит по кругу; каждая птица — со своим смещением и своей фазой взмахов (не синхронно)
func _update_flocks(delta: float) -> void:
	for f in _flocks:
		f.angle += f.speed * delta
		var center: Vector3 = f.center + Vector3(cos(f.angle), 0, sin(f.angle)) * f.radius
		center.y = f.height + sin(_time * 0.3) * 2.0
		var heading := Vector3(-sin(f.angle), 0, cos(f.angle)) * signf(f.speed)
		for b in f.birds:
			var node: Node3D = b.node
			node.position = center + b.offset.rotated(Vector3.UP, f.angle)
			node.rotation.y = atan2(heading.x, heading.z)
			var flap := sin(_time * 12.0 + b.phase) * 0.6
			for w in b.wings:
				w[0].rotation.z = flap * w[1]


# ---------------------------------------------------------------
# 3. ГОЛУБИ НА ПЛОЩАДИ
# ---------------------------------------------------------------
func _spawn_pigeon() -> void:
	var p := Node3D.new()
	add_child(p)
	_box(Vector3(0.14, 0.14, 0.26), Vector3(0, 0.12, 0), Color(0.45, 0.46, 0.5), p)
	_box(Vector3(0.09, 0.09, 0.09), Vector3(0, 0.22, 0.13), Color(0.35, 0.38, 0.42), p)
	p.position = _plaza_spot()
	_pigeons.append({"node": p, "target": p.position, "state": "peck", "timer": randf_range(1, 4)})


func _plaza_spot() -> Vector3:
	var a := randf() * TAU
	var r := randf_range(2.0, life.plaza_r - 1.8)
	return life.plaza_center + Vector3(cos(a), 0, sin(a)) * r


# Клюёт (кивает), иногда перебегает; изредка вспархивает — летит дугой в другое место площади
func _update_pigeons(delta: float) -> void:
	for p in _pigeons:
		var node: Node3D = p.node
		p.timer -= delta
		match p.state:
			"peck":
				node.rotation.x = absf(sin(_time * 8.0 + node.position.x * 3.0)) * 0.5
				if p.timer <= 0.0:
					p.target = _plaza_spot()
					p.state = "fly" if randf() < 0.3 else "walk"
					p.timer = 0.0
			"walk", "fly":
				node.rotation.x = 0.0
				var to: Vector3 = p.target - node.position
				to.y = 0
				var spd := 4.0 if p.state == "fly" else 0.8
				if to.length() < 0.1:
					node.position.y = 0.0
					p.state = "peck"
					p.timer = randf_range(2.0, 6.0)
				else:
					node.position += to.normalized() * minf(spd * delta, to.length())
					node.position.y = minf(to.length(), 1.5) if p.state == "fly" else 0.0
					node.rotation.y = atan2(to.x, to.z)


func _process(delta: float) -> void:
	_time += delta
	_update_walkers(delta)
	_update_flocks(delta)
	_update_pigeons(delta)


# ---------------------------------------------------------------
func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	return m


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	parent.add_child(node)
	return node


func _cyl(top: float, bottom: float, height: float, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 8
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	parent.add_child(node)
	return node
