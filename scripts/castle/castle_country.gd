# castle_country.gd — ИЗМЕНЕНО (21.12.2026, 21:51, новый файл): ЖИЗНЬ ВОКРУГ ЗАМКА.
#
# Решение Никиты (21:51): вокруг замка тоже должна идти работа — люди работают, это видно:
#   1. ЛЕСОРУБЫ (запад): хижина, штабель брёвен, 3 лесоруба машут топорами у деревьев — летят щепки.
#      Время от времени дерево ПАДАЕТ, остаётся пень, потом на его месте растёт новое.
#   2. ФЕРМА (восток): два дома с дымящими трубами, крестьяне с мотыгами работают в поле (наклоняются).
#   3. МЕЛЬНИЦА: каменная башня, крылья медленно крутятся.
#   4. КАМЕНОЛОМНЯ (юго-запад): скала, двое каменотёсов бьют кирками, тачка.
#   5. ПАСТУХ С ОВЦАМИ (за замком): овцы бродят и щиплют траву, пастух ходит рядом.
# Все места заняты заранее (RESERVED) — castle_outside.gd не ставит туда поля и рощи.
extends Node3D

const TexLib = preload("res://scripts/castle/tex_lib.gd")

const Effects = preload("res://scripts/td/effects.gd")

const LUMBER := Vector3(-42, 0, -22)
const FARM := Vector3(40, 0, 8)
const MILL := Vector3(44, 0, -18)
const QUARRY := Vector3(-38, 0, 22)
const PASTURE := Vector3(6, 0, -50)
# Зоны, где castle_outside.gd НЕ ставит поля и деревья: [центр, радиус]
const RESERVED := [[Vector3(-42, 0, -22), 13.0], [Vector3(40, 0, 8), 11.0], [Vector3(44, 0, -18), 5.0],
	[Vector3(-38, 0, 22), 9.0], [Vector3(6, 0, -50), 12.0]]

var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _choppers: Array = []        # {arm, tree, phase}
var _trees: Array = []           # {node, state, timer, pos} — state: "up", "falling", "stump"
var _farmers: Array = []         # {node, body, a, b, t, dir}
var _stonecutters: Array = []    # {arm, phase, rock}
var _sheep: Array = []           # {node, target, timer}
var _shepherd: Node3D
var _sails: Node3D
var _chimneys: Array = []


const SHOW_PEOPLE := false   # ИЗМЕНЕНО 06:30: людей в мире замка нет


func _ready() -> void:
	_rng.seed = 7
	_build_lumber_camp()
	_build_farm()
	_build_mill()
	_build_quarry()
	_build_pasture()


# ---------------------------------------------------------------
# 1. ЛЕСОРУБЫ
# ---------------------------------------------------------------
func _build_lumber_camp() -> void:
	var c := LUMBER
	_cabin(c + Vector3(4, 0, 4), 0.3, Color(0.4, 0.28, 0.17))
	for n in 4:                                                  # штабель брёвен
		var log := _cyl(0.25, 0.25, 3.0, c + Vector3(7.5, 0.25 + (n % 2) * 0.45, 1.0 + n * 0.25), Color(0.45, 0.3, 0.18))
		if n == 0:
			add_child(TexLib.decal("hay", c + Vector3(5.5, 0, 1.0), 3.0, 0.0))   # опилки и щепа у брёвен
		log.rotation.z = PI / 2
	# Деревья, которые рубят (отдельные узлы — могут падать)
	var spots := [Vector3(-4, 0, -3), Vector3(-1, 0, -6), Vector3(-6, 0, 1), Vector3(-7, 0, -6), Vector3(-3, 0, -9), Vector3(-9, 0, -2)]
	for p in spots:
		_trees.append({"node": _tree(c + p), "state": "up", "timer": 0.0, "pos": c + p})
	# Трое лесорубов у первых трёх деревьев — каждый смотрит на «своё» дерево
	for k in 3:
		var tree_pos: Vector3 = _trees[k].pos
		var man := _person(Color(0.45, 0.2, 0.15), Color(0.3, 0.22, 0.14))
		man.position = tree_pos + Vector3(1.1, 0, 0.3)
		var to_tree := tree_pos - man.position
		man.rotation.y = atan2(to_tree.x, to_tree.z)
		var arm: Node3D = man.get_meta("arm")
		_box(Vector3(0.05, 0.55, 0.05), Vector3(0, -0.5, 0.1), Color(0.4, 0.28, 0.16), arm)     # топорище
		_box(Vector3(0.05, 0.12, 0.22), Vector3(0, -0.75, 0.2), Color(0.6, 0.62, 0.65), arm)    # лезвие
		_choppers.append({"arm": arm, "tree": k, "phase": _rng.randf() * TAU, "man": man})


# Удар топором: рука поднимается и падает (синус), в момент удара — щепки. Дерево «устаёт» и падает.
func _update_lumber(delta: float) -> void:
	for ch in _choppers:
		var tree: Dictionary = _trees[ch.tree]
		var swing := sin(_time * 4.0 + ch.phase)
		ch.arm.rotation.x = -1.4 + swing * 1.1                       # замах/удар
		var prev := sin((_time - delta) * 4.0 + ch.phase)
		if tree.state == "up" and prev > -0.95 and swing <= -0.95:     # момент удара (низ синуса)
			Effects.puff(self, tree.pos + Vector3(0.4, 0.8, 0.2), Vector3(0.5, 1, 0), Color(0.85, 0.7, 0.45), 3, 0.08, 0.6)
			tree.timer += 1.0
			if tree.timer >= 8.0:                                     # 8 ударов — дерево падает
				_fell(tree)
	for tree in _trees:
		if tree.state == "stump":
			tree.timer -= delta
			if tree.timer <= 0.0:                                     # выросло новое дерево
				tree.node.queue_free()
				tree.node = _tree(tree.pos)
				tree.node.scale = Vector3.ONE * 0.05
				tree.node.create_tween().tween_property(tree.node, "scale", Vector3.ONE, 4.0)
				tree.state = "up"
				tree.timer = 0.0


# Дерево падает: поворот вокруг основания на 90° с ускорением, пыль; через 3 сек ствол исчезает,
# остаётся пень; через 12 сек вырастет новое.
func _fell(tree: Dictionary) -> void:
	tree.state = "falling"
	var node: Node3D = tree.node
	var tw := node.create_tween()
	tw.tween_property(node, "rotation:z", PI / 2 * 0.97, 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		Effects.puff(self, tree.pos + Vector3(-2.5, 0.3, 0), Vector3.UP, Color(0.6, 0.55, 0.45), 6, 0.3, 1.2))
	tw.tween_interval(3.0)
	tw.tween_property(node, "scale", Vector3(1, 0.01, 1), 0.6)
	tw.tween_callback(func():
		node.queue_free()
		tree.node = _cyl(0.28, 0.32, 0.35, tree.pos + Vector3(0, 0.17, 0), Color(0.42, 0.3, 0.18))   # пень
		tree.state = "stump"
		tree.timer = 12.0)


# ---------------------------------------------------------------
# 2. ФЕРМА
# ---------------------------------------------------------------
func _build_farm() -> void:
	var c := FARM
	_cabin(c + Vector3(-4, 0, -5), 0.0, Color(0.55, 0.5, 0.42))
	_cabin(c + Vector3(3, 0, -6), 0.4, Color(0.5, 0.44, 0.36))
	for k in 3:                                                   # ИЗМЕНЕНО (22:27): сено у домов фермы
		add_child(TexLib.decal("hay", c + Vector3(-6 + k * 4.5, 0, -2.5), 2.0, k * 1.3))
	# Поле фермы — грядки-борозды
	for r in 8:
		_box(Vector3(10, 0.12, 0.45), c + Vector3(0, -0.04, 0 + r * 0.9), Color(0.3, 0.22, 0.14))
		if r % 2 == 0:
			for k in 10:
				_box(Vector3(0.3, 0.35, 0.3), c + Vector3(-4.5 + k, 0.15, r * 0.9), Color(0.35, 0.5, 0.22))   # капуста
	# Крестьяне с мотыгами ходят вдоль борозд и наклоняются
	for k in 3:
		var man := _person(Color(0.55, 0.48, 0.3), Color(0.7, 0.6, 0.35))
		var arm: Node3D = man.get_meta("arm")
		_box(Vector3(0.04, 0.9, 0.04), Vector3(0, -0.5, 0.15), Color(0.4, 0.28, 0.16), arm)        # мотыга
		var row := c + Vector3(0, 0, 0.45 + k * 2.7)
		_farmers.append({"node": man, "arm": arm, "a": row + Vector3(-4.5, 0, 0), "b": row + Vector3(4.5, 0, 0), "t": _rng.randf(), "dir": 1.0})


func _update_farm(delta: float) -> void:
	for f in _farmers:
		var node: Node3D = f.node
		f.t += f.dir * 0.12 * delta
		if f.t > 1.0 or f.t < 0.0:
			f.t = clampf(f.t, 0.0, 1.0)
			f.dir = -f.dir
		node.position = f.a.lerp(f.b, f.t)
		node.rotation.y = PI / 2 if f.dir > 0 else -PI / 2
		var dig := sin(_time * 3.0 + f.t * 30.0)
		node.rotation.x = 0.25 + dig * 0.12                            # наклон к земле
		f.arm.rotation.x = -0.6 + dig * 0.8                             # взмах мотыгой
	for ch in _chimneys:
		if randf() < delta * 1.2:
			Effects.puff(self, ch, Vector3.UP, Color(0.75, 0.75, 0.78), 1, 0.25, 1.4)


# ---------------------------------------------------------------
# 3. МЕЛЬНИЦА
# ---------------------------------------------------------------
func _build_mill() -> void:
	var c := MILL
	_cyl(1.6, 2.0, 6.0, c + Vector3(0, 3.0, 0), Color(0.5, 0.48, 0.45), 10)
	_cone(2.1, 2.0, c + Vector3(0, 7.0, 0), Color(0.3, 0.22, 0.15))
	_box(Vector3(0.9, 1.6, 0.1), c + Vector3(0, 0.8, 1.95), Color(0.35, 0.24, 0.14))          # дверь
	_sails = Node3D.new()
	_sails.position = c + Vector3(0, 5.5, 2.2)
	add_child(_sails)
	for k in 4:
		var arm := Node3D.new()
		arm.rotation.z = TAU * k / 4.0
		_sails.add_child(arm)
		_box(Vector3(0.12, 4.2, 0.08), Vector3(0, 2.1, 0), Color(0.4, 0.3, 0.2), arm)
		_box(Vector3(0.9, 3.2, 0.03), Vector3(0.5, 2.4, 0.05), Color(0.82, 0.76, 0.62), arm)    # парусина


# ---------------------------------------------------------------
# 4. КАМЕНОЛОМНЯ
# ---------------------------------------------------------------
func _build_quarry() -> void:
	var c := QUARRY
	for k in 5:                                                   # скала из глыб
		var rock := _box(Vector3(_rng.randf_range(2, 4), _rng.randf_range(1.5, 3.5), _rng.randf_range(2, 3.5)),
			c + Vector3(_rng.randf_range(-3, 3), 1.0, _rng.randf_range(-4, -1)), Color(0.48, 0.47, 0.46))
		rock.rotation = Vector3(_rng.randf_range(-0.2, 0.2), _rng.randf() * TAU, _rng.randf_range(-0.2, 0.2))
	for k in 4:                                                   # готовые блоки
		_box(Vector3(0.8, 0.6, 0.8), c + Vector3(3.5 + (k % 2) * 0.9, 0.3 + (k / 2) * 0.6, 1.5), Color(0.58, 0.57, 0.55))
	_box(Vector3(0.7, 0.4, 1.2), c + Vector3(-2.5, 0.45, 2.5), Color(0.4, 0.3, 0.2))           # тачка
	add_child(TexLib.decal("mud_splat", c + Vector3(-1.5, 0, 2.0), 3.0, 0.4))   # ИЗМЕНЕНО (22:27): грязь у каменоломни
	for side in [-1.0, 1.0]:
		var man := _person(Color(0.35, 0.33, 0.3), Color(0.25, 0.22, 0.2))
		man.position = c + Vector3(side * 1.6, 0, 0.6)
		man.rotation.y = PI
		var arm: Node3D = man.get_meta("arm")
		_box(Vector3(0.04, 0.6, 0.04), Vector3(0, -0.5, 0.1), Color(0.4, 0.28, 0.16), arm)
		_box(Vector3(0.4, 0.06, 0.06), Vector3(0, -0.8, 0.15), Color(0.55, 0.56, 0.6), arm)    # кирка
		_stonecutters.append({"arm": arm, "phase": _rng.randf() * TAU, "rock": man.position + Vector3(0, 0.5, -1.0)})


func _update_quarry(delta: float) -> void:
	for s in _stonecutters:
		var swing := sin(_time * 3.2 + s.phase)
		s.arm.rotation.x = -1.6 + swing * 1.2
		if sin((_time - delta) * 3.2 + s.phase) > -0.95 and swing <= -0.95:
			Effects.puff(self, s.rock, Vector3(0, 1, 0.3), Color(0.7, 0.7, 0.68), 2, 0.07, 0.5)   # каменная крошка


# ---------------------------------------------------------------
# 5. ПАСТБИЩЕ
# ---------------------------------------------------------------
func _build_pasture() -> void:
	var c := PASTURE
	for k in 9:
		var sheep := Node3D.new()
		sheep.position = c + Vector3(_rng.randf_range(-8, 8), 0, _rng.randf_range(-6, 6))
		add_child(sheep)
		_box(Vector3(0.55, 0.45, 0.85), Vector3(0, 0.5, 0), Color(0.88, 0.86, 0.8), sheep)     # шерсть
		_box(Vector3(0.25, 0.25, 0.3), Vector3(0, 0.6, 0.5), Color(0.2, 0.18, 0.17), sheep)    # голова
		for lx in [-0.18, 0.18]:
			for lz in [-0.28, 0.28]:
				_box(Vector3(0.08, 0.3, 0.08), Vector3(lx, 0.15, lz), Color(0.2, 0.18, 0.17), sheep)
		_sheep.append({"node": sheep, "target": sheep.position, "timer": _rng.randf_range(0, 4)})
	_shepherd = _person(Color(0.4, 0.35, 0.25), Color(0.5, 0.42, 0.28))
	_shepherd.position = c
	_cyl(0.03, 0.03, 1.7, Vector3(0.3, 0.85, 0.1), Color(0.4, 0.28, 0.16), 6, _shepherd)        # посох


func _update_pasture(delta: float) -> void:
	for s in _sheep:
		var node: Node3D = s.node
		s.timer -= delta
		if s.timer <= 0.0:
			s.target = PASTURE + Vector3(randf_range(-8, 8), 0, randf_range(-6, 6))
			s.timer = randf_range(3.0, 7.0)                          # идёт, потом щиплет траву
		var to: Vector3 = s.target - node.position
		if to.length() > 0.1:
			node.position += to.normalized() * minf(0.5 * delta, to.length())
			node.rotation.y = atan2(to.x, to.z)
		else:
			node.rotation.x = 0.15 + sin(_time * 2.0 + node.position.x) * 0.05   # опустила голову — ест
	var center := Vector3.ZERO
	for s in _sheep:
		center += s.node.position
	center /= maxf(_sheep.size(), 1)
	var to_flock := center + Vector3(2, 0, 2) - _shepherd.position
	if to_flock.length() > 1.0:
		_shepherd.position += to_flock.normalized() * 0.6 * delta
		_shepherd.rotation.y = atan2(to_flock.x, to_flock.z)


func _process(delta: float) -> void:
	_time += delta
	_update_lumber(delta)
	_update_farm(delta)
	_update_quarry(delta)
	_update_pasture(delta)
	_sails.rotate_object_local(Vector3.BACK, delta * 0.5)


# ---------------------------------------------------------------
# ФИГУРЫ
# ---------------------------------------------------------------
# Дом: бревенчатый сруб, двускатная крыша (два наклонных бруса), дверь, окно светится, труба (дым)
func _cabin(pos: Vector3, yaw: float, wall: Color) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)
	_box(Vector3(4.0, 2.4, 3.2), Vector3(0, 1.2, 0), wall, root)
	for side in [-1.0, 1.0]:
		var roof := _box(Vector3(4.4, 0.15, 2.1), Vector3(0, 2.95, side * 0.82), Color(0.28, 0.2, 0.14), root)
		roof.material_override = TexLib.mat("slate")   # ИЗМЕНЕНО (22:16): черепица ChatGPT
		roof.rotation.x = side * 0.6
	_box(Vector3(0.8, 1.5, 0.1), Vector3(-0.8, 0.75, 1.62), Color(0.3, 0.2, 0.12), root)
	var win := _box(Vector3(0.6, 0.5, 0.08), Vector3(0.9, 1.4, 1.62), Color(1.0, 0.7, 0.35), root)
	var m := win.material_override as StandardMaterial3D
	m.emission_enabled = true
	m.emission = Color(1.0, 0.65, 0.3)
	m.emission_energy_multiplier = 2.0
	_box(Vector3(0.5, 1.5, 0.5), Vector3(1.3, 3.4, -0.6), Color(0.35, 0.33, 0.32), root)
	_chimneys.append(root.to_global(Vector3(1.3, 4.3, -0.6)))


func _tree(pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var s := _rng.randf_range(0.9, 1.3)
	root.set_meta("s", s)
	_cyl(0.2 * s, 0.28 * s, 1.4 * s, Vector3(0, 0.7 * s, 0), Color(0.38, 0.25, 0.14), 6, root)
	_cyl(0.0, 1.5 * s, 2.8 * s, Vector3(0, 2.6 * s, 0), Color(0.15, 0.33, 0.19), 7, root)
	_cyl(0.0, 1.0 * s, 2.0 * s, Vector3(0, 4.0 * s, 0), Color(0.19, 0.39, 0.21), 7, root)
	return root


# Человечек с одной рукой на шарнире (meta "arm") — для работы инструментом
func _person(body: Color, hat: Color) -> Node3D:
	var p := Node3D.new()
	p.scale = Vector3.ONE * 1.3
	add_child(p)
	# ИЗМЕНЕНО 22.12, 06:30 (решение Никиты): людей нет. Возвращаем ПУСТОЙ узел: код лесоруба,
	# пастуха и т.д. продолжает его двигать (ошибок нет), но рисовать нечего — телефону легче.
	# Мельница, стадо, телеги — работают как раньше.
	if not SHOW_PEOPLE:
		var stub_arm := Node3D.new()   # пустая «рука»: код вешает на неё топор/мотыгу — но всё скрыто
		p.add_child(stub_arm)
		p.set_meta("arm", stub_arm)
		p.visible = false              # скрыт весь человек вместе с инструментом
		return p
	_cyl(0.2, 0.24, 0.65, Vector3(0, 0.55, 0), body, 8, p)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.17
	sphere.height = 0.34
	head.mesh = sphere
	head.material_override = _mat(Color(0.85, 0.68, 0.55))
	head.position = Vector3(0, 1.03, 0)
	p.add_child(head)
	_cyl(0.19, 0.19, 0.1, Vector3(0, 1.18, 0), hat, 8, p)
	var arm := Node3D.new()
	arm.position = Vector3(0.25, 0.8, 0)
	p.add_child(arm)
	_box(Vector3(0.08, 0.38, 0.08), Vector3(0, -0.17, 0), body, arm)
	p.set_meta("arm", arm)
	return p


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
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


func _cyl(top: float, bottom: float, height: float, pos: Vector3, color: Color, segments: int = 10, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	(parent if parent else self).add_child(node)
	return node


func _cone(radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	return _cyl(0.0, radius, height, pos, color, 10)
