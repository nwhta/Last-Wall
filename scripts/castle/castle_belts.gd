# castle_belts.gd — ИЗМЕНЕНО (21.12.2026, 23:45, новый файл): КОНВЕЙЕРЫ МЕЖДУ ЗАВОДАМИ (как в Factorio).
#
# Решение Никиты (23:38): вместо вагонетки на стене — конвейерные ленты от завода к заводу,
# чтобы было видно ПРОИЗВОДСТВЕННУЮ ЦЕПОЧКУ города:
#   Лесопилка  → брёвна   → Королевский замок (склад) и → Рынок
#   Литейная   → слитки   → Королевский замок и → Патронный завод
#   Патронный  → снаряды  → Мастерская стен
#   Рынок      → ящики    → Лаборатория
# Лента появляется, только если ОБА здания построены (замок есть всегда).
#
# Как устроена лента (всё как в Factorio):
#   • путь — ломаная из прямых кусков под прямым углом («буквой Г»): сначала по X, потом по Z
#     (или наоборот) — ленты в Factorio ходят только по клеткам;
#   • сама лента — полоса с текстурой «резина + стрелки-шевроны»; текстура едет вдоль ленты
#     (сдвиг UV каждый кадр) — кажется, что лента движется;
#   • по бокам — железные бортики, снизу — ножки;
#   • по ленте едут ГРУЗЫ (MultiMesh — одна отрисовка на вид груза);
#   • в конце — МАНИПУЛЯТОР (рука-«инсертер»): поворачивается к ленте, «берёт» груз, поворачивается
#     к зданию и «кладёт» — так в Factorio загружают заводы;
#   • скорость ленты зависит от давления пара (castle.steam_factor) — нет пара, ленты еле ползут.
extends Node3D

const TexLib = preload("res://scripts/castle/tex_lib.gd")

const BELT_W := 0.7             # ширина ленты
const BELT_Y := 0.35            # высота ленты над землёй
const SPEED := 0.45             # ИЗМЕНЕНО 03:15: было 1.1 — «слишком быстро»; лента ползёт спокойно
const ITEM_GAP := 1.2           # метров между «местами» для груза (часть мест пустая — см. _has_item)
# Маршруты: [откуда, куда, груз, сначала_по_X]
const ROUTES := [
	["sawmill", "boiler", "log", false], ["foundry", "boiler", "ingot", false],
	["sawmill", "market", "log", true], ["foundry", "ammo", "ingot", true],
	["ammo", "workshop", "shell", false], ["market", "lab", "crate", false],
]

var castle: Node3D
var _belts: Array = []          # {pts, length, items: MultiMeshInstance3D, count, arm, arm_t}
var _belt_mat: StandardMaterial3D
var _robots: Array = []        # ИЗМЕНЕНО (23:38): руки-роботы у зданий {joints, phase, tip, flash}
var _offset := 0.0              # сколько метров «проехала» лента (для текстуры и грузов)
var _time := 0.0


func setup(owner_castle: Node3D) -> void:
	castle = owner_castle
	_belt_mat = _make_belt_material()
	rebuild()


func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_belts.clear()
	_robots.clear()
	# ИЗМЕНЕНО 24.12, 01:40: здания переехали рядами к стенам, ленты-конвейеры и руки-роботы
	#   (наследие «паровой» эпохи) тянулись бы через весь двор и площадь — на военной базе их нет. Выключено.
	return
	for id in castle.PLOTS:                       # ИЗМЕНЕНО (23:38): у каждого построенного здания — рука-робот
		if Profile.building_level(id) > 0:
			_build_robot(id)
	for r in ROUTES:
		if Profile.building_level(r[0]) <= 0:
			continue
		if r[1] != "boiler" and Profile.building_level(r[1]) <= 0:
			continue
		_build_belt(_route_points(r[0], r[1], r[3]), r[2])


# Где лента начинается/кончается: у края площадки здания (или у бока замка)
func _anchor(id: String) -> Vector3:
	if id == "boiler":
		return castle.KEEP_POS
	return castle.PLOTS[id]


# ИЗМЕНЕНО (решение Никиты 21.12, 23:50): лента — ПРЯМАЯ (можно и наискосок) от края одного здания
# к краю другого. Площадки стоят зеркально (лево/право), поэтому и ленты получаются СИММЕТРИЧНЫМИ.
# Где лента выходит из квадрата площадки: идём от центра по направлению dir, пока не упрёмся в
# край квадрата. Край по X наступит через h/|dir.x| метров, по Z — через h/|dir.z|; берём ближний.
func _route_points(from_id: String, to_id: String, _x_first: bool) -> Array:
	var a := _anchor(from_id)
	var b := _anchor(to_id)
	var h: float = castle.PLOT_SIZE / 2.0 + 0.4
	if to_id == "boiler":
		# к замку: к его ФАСАДУ, сбоку от дверей (трубы выходят из боков — ленты их не пересекают)
		b = castle.KEEP_POS + Vector3(signf(a.x) * 5.2, 0, 4.0)
		var d0 := (b - a).normalized()
		return [a + d0 * _clip(d0, h), b]
	var dir := (b - a).normalized()
	return [a + dir * _clip(dir, h), b - dir * _clip(dir, h)]


func _clip(dir: Vector3, h: float) -> float:
	return minf(h / maxf(absf(dir.x), 0.001), h / maxf(absf(dir.z), 0.001))


func _build_belt(pts: Array, item: String) -> void:
	var length := 0.0
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg := a.distance_to(b)
		if seg < 0.05:
			continue
		_belt_piece(a, b, length)
		length += seg
	if length < 0.5:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _item_mesh(item)
	var count := maxi(1, int(length / ITEM_GAP))
	mm.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = _item_mat(item)
	add_child(node)
	# ИЗМЕНЕНО (решение Никиты 23:38, «руки роботические у зданий»): манипулятор в КАЖДОМ конце:
	# в начале — берёт груз у здания и кладёт на ленту, в конце — снимает с ленты и подаёт в здание
	var arm_end := _inserter(pts[-1], pts[-2])
	var arm_start := _inserter(pts[0], pts[1])
	_belts.append({"pts": pts, "length": length, "items": node, "count": count, "arms": [arm_end, arm_start]})


# Один прямой кусок ленты a→b: полоса (с UV вдоль: u = метры от начала ленты), бортики, ножки.
# u непрерывна по всей ленте (start_u) — стрелки на стыке кусков не «прыгают».
func _belt_piece(a: Vector3, b: Vector3, start_u: float) -> void:
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP).normalized() * (BELT_W / 2.0)
	var len := a.distance_to(b)
	var y := Vector3(0, BELT_Y, 0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var l0 := a - side + y
	var r0 := a + side + y
	var l1 := b - side + y
	var r1 := b + side + y
	var u0 := start_u
	var u1 := start_u + len
	# по часовой, если смотреть сверху (как в TexLib.ribbon) — иначе грань смотрит вниз
	for v in [[l0, Vector2(u0, 0)], [l1, Vector2(u1, 0)], [r0, Vector2(u0, 1)],
			[l1, Vector2(u1, 0)], [r1, Vector2(u1, 1)], [r0, Vector2(u0, 1)]]:
		st.set_uv(v[1])
		st.add_vertex(v[0])
	var strip := MeshInstance3D.new()
	strip.mesh = st.commit()
	strip.material_override = _belt_mat
	add_child(strip)
	# бортики (железо) и ножки
	for s in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.14, len + 0.08)
		rail.mesh = bm
		rail.material_override = TexLib.mat("iron")
		rail.position = (a + b) / 2.0 + side * s * 1.1 + Vector3(0, BELT_Y + 0.02, 0)
		rail.rotation.y = atan2(dir.x, dir.z)
		add_child(rail)
	var n := int(len / 1.6) + 1
	for k in n + 1:
		var p := a.lerp(b, float(k) / maxf(n, 1))
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(BELT_W + 0.2, BELT_Y - 0.02, 0.12)
		leg.mesh = lm
		leg.material_override = TexLib.mat("iron")
		leg.position = p + Vector3(0, (BELT_Y - 0.02) / 2.0, 0)
		leg.rotation.y = atan2(dir.x, dir.z)
		add_child(leg)


# ТЕКСТУРА ЛЕНТЫ рисуется кодом (Image): тёмная резина + жёлтые шевроны «>» — как в Factorio.
# 64×64 пикселя = 1 метр ленты (u) × ширина (v). Шеврон смотрит по ходу движения (к +u).
static func _make_belt_material() -> StandardMaterial3D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var c := Color(0.13, 0.12, 0.11)
			if y < 5 or y > 58:
				c = Color(0.25, 0.22, 0.18)                       # кромки ленты
			elif (x / 4) % 2 == 0 and (y < 9 or y > 54):
				c = Color(0.08, 0.07, 0.06)                       # «зубчики» по краям
			# шеврон: x = 20 + |y − 32| × 0.6 — линия «>» толщиной 7 px, их два на метр
			for base in [8, 40]:
				var cx: float = base + absi(y - 32) * 0.6
				if x >= cx and x < cx + 7 and y >= 10 and y <= 54:
					c = Color(0.85, 0.65, 0.18)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 0.8
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


static func _item_mesh(item: String) -> Mesh:
	match item:
		"log":
			var c := CylinderMesh.new()
			c.top_radius = 0.16
			c.bottom_radius = 0.16
			c.height = 0.6
			c.radial_segments = 7
			return c
		"ingot":
			var b := BoxMesh.new()
			b.size = Vector3(0.32, 0.14, 0.5)
			return b
		"shell":
			var s := CylinderMesh.new()
			s.top_radius = 0.06
			s.bottom_radius = 0.11
			s.height = 0.4
			s.radial_segments = 8
			return s
		_:
			var box := BoxMesh.new()
			box.size = Vector3(0.42, 0.34, 0.42)
			return box


static func _item_mat(item: String) -> Material:
	match item:
		"log":
			return TexLib.mat("planks", Color(0.75, 0.55, 0.38))
		"ingot":
			return TexLib.mat("iron", Color(1.4, 1.4, 1.5))
		"shell":
			return TexLib.mat("brass")
		_:
			return TexLib.mat("planks", Color(0.9, 0.75, 0.55))


# МАНИПУЛЯТОР в конце ленты: стойка + рука на шарнире + «клешня». Крутится лента→здание→лента.
func _inserter(end: Vector3, before: Vector3) -> Node3D:
	var dir := (end - before).normalized()
	var root := Node3D.new()
	root.position = end + dir * 0.55
	root.rotation.y = atan2(dir.x, dir.z)
	add_child(root)
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.14
	bm.bottom_radius = 0.2
	bm.height = 0.5
	base.mesh = bm
	base.material_override = TexLib.mat("iron")
	base.position = Vector3(0, 0.25, 0)
	root.add_child(base)
	var pivot := Node3D.new()                         # шарнир руки (крутится вокруг Y)
	pivot.position = Vector3(0, 0.55, 0)
	root.add_child(pivot)
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.1, 0.1, 0.7)
	arm.mesh = am
	arm.material_override = TexLib.mat("brass")
	arm.position = Vector3(0, 0, 0.35)
	pivot.add_child(arm)
	var claw := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.22, 0.12, 0.12)
	claw.mesh = cm
	claw.material_override = TexLib.mat("iron")
	claw.position = Vector3(0, -0.06, 0.7)
	pivot.add_child(claw)
	return pivot


func _process(delta: float) -> void:
	_time += delta
	var f: float = castle.steam_factor if castle else 1.0
	var step := SPEED * f * delta
	_offset += step
	# лента «едет»: сдвигаем текстуру вдоль u (1 единица u = 1 метр). Минус — стрелки идут вперёд.
	_belt_mat.uv1_offset.x = -fmod(_offset, 1.0)
	for belt in _belts:
		var mm: MultiMesh = belt.items.multimesh
		for k in belt.count:
			var d: float = fmod(_offset + k * ITEM_GAP, belt.length)
			var p := _point_at(belt.pts, d)
			var ahead := _point_at(belt.pts, minf(d + 0.05, belt.length))
			var yaw := atan2(ahead.x - p.x, ahead.z - p.z)
			var basis := Basis(Vector3.UP, yaw)
			# брёвна лежат поперёк ленты (повернуть на 90° вокруг оси «вперёд»)
			if (mm.mesh is CylinderMesh) and (mm.mesh as CylinderMesh).height > 0.5:
				basis = basis * Basis(Vector3.FORWARD, PI / 2)
			# ИЗМЕНЕНО (23:50): грузы идут НЕ сплошным потоком, а «иногда» — пачками с пустыми промежутками.
			# Пустое место = груз масштаба 0 (невидим).
			if not _has_item(k):
				basis = basis.scaled(Vector3.ZERO)
			mm.set_instance_transform(k, Transform3D(basis, p + Vector3(0, BELT_Y + 0.16, 0)))
		# манипулятор: качается между лентой (угол π, назад) и зданием (0, вперёд), с паузами
		for j in belt.arms.size():
			var swing := clampf(sin(_time * 2.2 * f + j * 1.7) * 1.6, -1.0, 1.0)
			belt.arms[j].rotation.y = lerpf(PI, 0.0, (swing + 1.0) / 2.0)
	_update_robots(delta, f)


func _point_at(pts: Array, d: float) -> Vector3:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg := a.distance_to(b)
		if d <= seg:
			return a.lerp(b, d / maxf(seg, 0.001))
		d -= seg
	return pts[-1]



# ===============================================================
# ИЗМЕНЕНО (решение Никиты 21.12, 23:38): РОБОТИЧЕСКИЕ РУКИ У ЗДАНИЙ.
# У каждого построенного здания, в углу площадки, — паровая рука-манипулятор из 3 звеньев:
#   основание (крутится вокруг Y) → плечо (наклон) → локоть (наклон) → «голова» с бирюзовой лампой.
# Каждое звено — узел-шарнир, следующий прикреплён к концу предыдущего (как кости скелета).
# Движение — сумма синусов разной частоты: рука «работает» (тянется, поворачивается, опускается),
# а лампа на конце иногда вспыхивает — сварка. Скорость — от давления пара.
# ===============================================================
func _build_robot(id: String) -> void:
	var c: Vector3 = castle.PLOTS[id]
	var h: float = castle.PLOT_SIZE / 2.0 - 0.4
	var to_center: Vector3 = (castle.CENTER - c).normalized()
	var side := Vector3(-to_center.z, 0, to_center.x)          # вбок вдоль фасада
	var root := Node3D.new()
	root.position = c + to_center * h + side * (h - 0.2)       # передний угол площадки
	add_child(root)
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.22
	bm.bottom_radius = 0.3
	bm.height = 0.3
	base.mesh = bm
	base.material_override = TexLib.mat("iron")
	base.position = Vector3(0, 0.15, 0)
	root.add_child(base)
	var turn := Node3D.new()                                    # поворот всей руки
	turn.position = Vector3(0, 0.3, 0)
	root.add_child(turn)
	var shoulder := Node3D.new()                                # плечо
	turn.add_child(shoulder)
	_link(shoulder, 0.9)
	var elbow := Node3D.new()                                   # локоть — на конце плеча
	elbow.position = Vector3(0, 0.9, 0)
	shoulder.add_child(elbow)
	_link(elbow, 0.75)
	var head := Node3D.new()
	head.position = Vector3(0, 0.75, 0)
	elbow.add_child(head)
	var tip := MeshInstance3D.new()
	var tm := SphereMesh.new()
	tm.radius = 0.09
	tm.height = 0.18
	tip.mesh = tm
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.5, 1.0, 0.9)
	tip.material_override = glow
	tip.position = Vector3(0, 0.1, 0)
	head.add_child(tip)
	_robots.append({"turn": turn, "shoulder": shoulder, "elbow": elbow, "phase": randf() * TAU,
		"tip": tip, "glow": glow, "facing": atan2(-to_center.x, -to_center.z)})


# Звено руки: латунная балка длиной len вверх от шарнира + железная «шайба» в шарнире
func _link(joint: Node3D, len: float) -> void:
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.14, len, 0.14)
	beam.mesh = bm
	beam.material_override = TexLib.mat("brass")
	beam.position = Vector3(0, len / 2.0, 0)
	joint.add_child(beam)
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.12
	hm.bottom_radius = 0.12
	hm.height = 0.2
	hub.mesh = hm
	hub.material_override = TexLib.mat("iron")
	hub.rotation.z = PI / 2                                     # ось шайбы — поперёк (как ось шарнира)
	joint.add_child(hub)


func _update_robots(delta: float, f: float) -> void:
	for r in _robots:
		var t: float = _time * f * 0.5 + r.phase   # ИЗМЕНЕНО 03:15: руки-роботы вдвое медленнее
		# основание: смотрит в сторону здания и «осматривается» ±70°
		r.turn.rotation.y = r.facing + sin(t * 0.7) * 1.2
		# плечо наклоняется вперёд, локоть сгибается — рука тянется к «детали» и возвращается
		r.shoulder.rotation.x = 0.5 + sin(t * 1.1) * 0.45
		r.elbow.rotation.x = 0.9 + sin(t * 1.1 + 1.2) * 0.6
		# сварка: когда рука опущена (sin близко к максимуму) — лампа мигает ярко-белым
		var welding: bool = sin(t * 1.1) > 0.75
		var flicker := 0.5 + 0.5 * sin(_time * 47.0)
		r.glow.albedo_color = Color(1.0, 1.0, 0.95).lerp(Color(0.5, 1.0, 0.9), 1.0 - flicker) if welding else Color(0.35, 0.8, 0.75)
		r.tip.scale = Vector3.ONE * (1.6 if welding and flicker > 0.6 else 1.0)



# Есть ли груз на месте k: узор из 7 мест — 3 груза, 4 пусто (пачка, потом пауза), как живая поставка
func _has_item(k: int) -> bool:
	return [true, true, false, true, false, false, false][k % 7]



# ИЗМЕНЕНО (22.12, 02:40): после перестройки — склеить неподвижные куски (FPS на телефоне)
func merge_after_rebuild() -> void:
	preload("res://scripts/castle/mesh_merge.gd").merge_tree(self)
