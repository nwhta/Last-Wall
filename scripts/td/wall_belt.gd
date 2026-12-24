# wall_belt.gd — ИЗМЕНЕНО (22.12.2026, 00:20, новый файл): КОНВЕЙЕР БОЕПРИПАСОВ ВДОЛЬ СТЕНЫ В БОЮ.
#
# Решение Никиты (00:12): вдоль всей стены идёт конвейер, по нему из замка подвозят боеприпасы
# (ящики и снаряды) к башням. Как сделано:
#   • лента висит на кронштейнах на ВНУТРЕННЕЙ стороне стены (её видно камерой из-за стены),
#     чуть ниже верха — по настилу ходят люди, мешать им нельзя;
#   • лента изогнута дугой, как сама стена (точки — через game._arc_z);
#   • по ленте едут ящики со снарядами и латунные снаряды (пачками, с паузами);
#   • у каждого из 5 мест башен — ПОДЪЁМНИК: стойка, по ней ездит площадка вверх-вниз
#     (подаёт снаряды наверх, к башне), а наверху рука-манипулятор поворачивается к башне;
#   • скорость — от давления пара в замке (Profile.steam_pressure): мало пара — всё медленнее.
# Текстура ленты и грузы — общие с конвейерами замка (castle_belts.gd, статические функции).
extends Node3D

const Belts = preload("res://scripts/castle/castle_belts.gd")
const TexLib = preload("res://scripts/castle/tex_lib.gd")

const X_FROM := -9.5
const X_TO := 9.5
const DROP := 0.6               # насколько лента ниже верха стены
const OUT := 0.35               # насколько лента отступает от внутренней грани стены
const WIDTH := 0.55
const GAP := 0.8                # места для грузов на ленте
const SPEED := 1.4
# ИЗМЕНЕНО 22.12, 03:40 (отзыв Никиты: «конвейер в бою идёт наоборот»): направление ленты.
# −1 = в обратную сторону. Стрелки, ящики и снаряды едут вместе, в одну сторону.
const DIRECTION := -1.0

var world: Node3D               # game.gd — у него _arc_z, ARC_R, WALL_TOP, HERO_X
var _pts: Array = []
var _length := 0.0
var _items_crate: MultiMeshInstance3D
var _items_shell: MultiMeshInstance3D
var _count := 0
var _mat: StandardMaterial3D
var _lifts: Array = []          # [площадка, рука, фаза]
var _offset := 0.0
var _time := 0.0
var _factor := 1.0


func setup(game: Node3D) -> void:
	world = game
	_factor = lerpf(0.4, 1.0, Profile.steam_pressure() / 100.0)
	if Profile.building_level("boiler") == 0:
		_factor = 0.6                                         # без котла — ручная подача, но работает
	_mat = Belts._make_belt_material()
	# точки ленты: по дуге стены, на внутренней стороне
	var steps := 40
	for k in steps + 1:
		var x := lerpf(X_FROM, X_TO, float(k) / steps)
		_pts.append(_belt_point(x))
	for i in _pts.size() - 1:
		_length += (_pts[i] as Vector3).distance_to(_pts[i + 1])
	_build_strip()
	_build_items()
	for x in world.HERO_X:
		_build_lift(x)


func _belt_point(x: float) -> Vector3:
	var z: float = world._arc_z(x, world.ARC_R) + world.WALL_HALF_DEPTH + OUT
	return Vector3(x, world.WALL_TOP - DROP, z)


# Лента: полосы-четырёхугольники по ломаной, UV вдоль = метры (текстура «едет» в _process);
# снизу — железный короб, кронштейны к стене через каждые 2 м
func _build_strip() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var u := 0.0
	for i in _pts.size() - 1:
		var a: Vector3 = _pts[i]
		var b: Vector3 = _pts[i + 1]
		var dir := (b - a).normalized()
		var side := dir.cross(Vector3.UP).normalized() * (WIDTH / 2.0)
		var d := a.distance_to(b)
		for v in [[a - side, Vector2(u, 0)], [b - side, Vector2(u + d, 0)], [a + side, Vector2(u, 1)],
				[b - side, Vector2(u + d, 0)], [b + side, Vector2(u + d, 1)], [a + side, Vector2(u, 1)]]:
			st.set_uv(v[1])
			st.add_vertex(v[0])
		u += d
		# короб под лентой
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(WIDTH + 0.12, 0.18, d + 0.02)
		box.mesh = bm
		box.material_override = TexLib.mat("iron")
		box.position = (a + b) / 2.0 + Vector3(0, -0.1, 0)
		box.rotation.y = atan2(dir.x, dir.z)
		add_child(box)
		if i % 4 == 0:                                        # кронштейн: от короба к стене
			var arm := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(0.08, 0.08, OUT + 0.4)
			arm.mesh = am
			arm.material_override = TexLib.mat("brass")
			arm.position = a + Vector3(0, -0.2, -(OUT + 0.4) / 2.0)
			add_child(arm)
	var strip := MeshInstance3D.new()
	strip.mesh = st.commit()
	strip.material_override = _mat
	add_child(strip)


func _build_items() -> void:
	_count = int(_length / GAP)
	for kind in ["crate", "shell"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Belts._item_mesh(kind)
		mm.instance_count = _count
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = TexLib.mat("brass") if kind == "shell" else TexLib.mat("planks", Color(0.75, 0.6, 0.42))
		node.scale = Vector3.ONE                              # (размер грузов задан в _item_mesh)
		add_child(node)
		if kind == "crate":
			_items_crate = node
		else:
			_items_shell = node


# ПОДЪЁМНИК у места башни: железная стойка от ленты до верха стены, по ней ездит латунная
# площадка с ящиком; наверху — рука, поворачивается от ленты к башне и обратно.
func _build_lift(x: float) -> void:
	var base := _belt_point(x) + Vector3(0, 0, 0.42)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.12, DROP + 0.9, 0.12)
	post.mesh = pm
	post.material_override = TexLib.mat("iron")
	post.position = base + Vector3(0, (DROP + 0.9) / 2.0 - 0.15, 0)
	add_child(post)
	var platform := Node3D.new()
	platform.position = base
	add_child(platform)
	var plate := MeshInstance3D.new()
	var plm := BoxMesh.new()
	plm.size = Vector3(0.4, 0.05, 0.3)
	plate.mesh = plm
	plate.material_override = TexLib.mat("brass")
	plate.position = Vector3(0, 0, -0.2)
	platform.add_child(plate)
	var crate := MeshInstance3D.new()
	crate.mesh = Belts._item_mesh("crate")
	crate.material_override = TexLib.mat("planks", Color(0.75, 0.6, 0.42))
	crate.scale = Vector3.ONE * 0.6
	crate.position = Vector3(0, 0.13, -0.2)
	platform.add_child(crate)
	var pivot := Node3D.new()
	pivot.position = base + Vector3(0, DROP + 0.75, 0)
	add_child(pivot)
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.08, 0.08, 0.55)
	arm.mesh = am
	arm.material_override = TexLib.mat("brass")
	arm.position = Vector3(0, 0, -0.27)
	pivot.add_child(arm)
	_lifts.append([platform, pivot, randf() * TAU, base])


func _process(delta: float) -> void:
	_time += delta
	_offset += SPEED * _factor * delta * DIRECTION
	_mat.uv1_offset.x = -fposmod(_offset, 1.0)   # fposmod — остаток всегда ≥ 0 (fmod от минуса дал бы минус)
	# грузы: место k на расстоянии (offset + k·GAP) по кругу ленты; узор — ящик, снаряд, пусто…
	for k in _count:
		var d := fposmod(_offset + k * GAP, _length)
		var p := _point_at(d)
		var ahead := _point_at(clampf(d + 0.05 * DIRECTION, 0.0, _length))   # «вперёд» = куда едет лента
		var basis := Basis(Vector3.UP, atan2(ahead.x - p.x, ahead.z - p.z))
		var pattern := k % 6
		var crate_b := basis.scaled(Vector3.ONE * 0.75) if pattern in [0, 3] else basis.scaled(Vector3.ZERO)
		var shell_b := basis if pattern in [1, 4] else basis.scaled(Vector3.ZERO)
		_items_crate.multimesh.set_instance_transform(k, Transform3D(crate_b, p + Vector3(0, 0.14, 0)))
		_items_shell.multimesh.set_instance_transform(k, Transform3D(shell_b, p + Vector3(0, 0.2, 0)))
	# подъёмники: площадка вверх-вниз (плавно, с паузами наверху и внизу), рука качается к башне
	for l in _lifts:
		var t: float = _time * 0.9 * _factor + l[2]
		var h := clampf(sin(t) * 1.3, -1.0, 1.0)              # «полочки» вверху и внизу — пауза
		l[0].position = l[3] + Vector3(0, lerpf(0.0, DROP + 0.55, (h + 1.0) / 2.0), 0)
		l[1].rotation.y = lerpf(0.0, PI, (clampf(cos(t) * 1.3, -1.0, 1.0) + 1.0) / 2.0)


func _point_at(d: float) -> Vector3:
	for i in _pts.size() - 1:
		var a: Vector3 = _pts[i]
		var b: Vector3 = _pts[i + 1]
		var seg := a.distance_to(b)
		if d <= seg:
			return a.lerp(b, d / maxf(seg, 0.001))
		d -= seg
	return _pts[-1]
