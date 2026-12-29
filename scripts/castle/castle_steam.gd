# castle_steam.gd — ИЗМЕНЕНО (21.12.2026, 23:35, новый файл): ПАРОВАЯ СЕТЬ ГОРОДА.
#
# Решение Никиты (23:25): пар — «электричество» стимпанк-города, давление 0…100% (Profile.steam_pressure()).
# Котлы — в Королевском замке. От него идут ТРУБЫ:
#   1) ДВЕ МАГИСТРАЛИ — от боков замка вдоль внутреннего подножия стены, налево и направо, до ворот.
#      Трубы НЕ на стене (Никита просил убрать трубы со стен): они идут по земле на низких опорах
#      и ныряют в основание каждой башни — там «автоматика» стены.
#   2) ОТВОДЫ — от магистрали к каждому ПОСТРОЕННОМУ зданию (с красным вентилем на развилке).
#   3) Два МАНОМЕТРА на трубах у замка — стрелка показывает давление.
# ЖИЗНЬ СЕТИ:
#   • по трубам бегут светящиеся «импульсы» пара — чем выше давление, тем быстрее и ярче;
#   • вентили иногда стравливают пар (облачко) — при высоком давлении чаще;
#   • шестерни, пилы и краны во всём замке крутятся медленнее, если давления мало (castle.steam_factor);
#   • котёл не построен (0%) — трубы холодные: тёмные, без импульсов и пара.
# Сеть перестраивается, когда здание построено/улучшено (castle.refresh_building → rebuild()).
extends Node3D

const TexLib = preload("res://scripts/castle/tex_lib.gd")
const Effects = preload("res://scripts/td/effects.gd")

const PIPE_Y := 0.55            # высота оси трубы над землёй
const PIPE_R := 0.17
const ARC_IN := 1.4             # магистраль — на 1.4 м внутрь от середины стены (подножие стены)
const LEFT_ARC := [240.0, 100.0]     # от замка (сзади-слева) через левый бок к воротам, градусы
const RIGHT_ARC := [300.0, 440.0]    # от замка (сзади-справа) через правый бок к воротам (440 = 80°)
const PULSE_GAP := 5.0          # метров между импульсами

var castle: Node3D
var _lines: Array = []          # ломаные труб (для импульсов): [{pts, length}]
var _pulses: MultiMeshInstance3D
var _pulse_mat: StandardMaterial3D
var _pipe_mat: StandardMaterial3D
var _valves: Array = []         # [точка, таймер] — откуда стравливается пар
var _needles: Array = []        # стрелки манометров на трубах
var _time := 0.0
var _pressure := 0.0


func setup(owner_castle: Node3D) -> void:
	castle = owner_castle
	rebuild()


# Снести всё и построить заново (здание построено — появился новый отвод)
func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_lines.clear()
	_valves.clear()
	_needles.clear()
	_pressure = Profile.steam_pressure()
	_pipe_mat = TexLib.mat("brass").duplicate()
	if _pressure <= 0.0:
		_pipe_mat.albedo_color = Color(0.45, 0.42, 0.4)          # холодные трубы — тусклые
	var segs: Array = []            # [a, b] — все прямые куски трубы
	var supports: Array = []        # точки опор
	# ИЗМЕНЕНО 22.12, 06:30 (решение Никиты): трубы ПОД ЗЕМЛЁЙ. По двору больше не идут магистрали
	# и отводы — они перегораживали дорожки. Видно только, где труба ВЫХОДИТ из земли у здания:
	# чугунный люк на земле → труба вверх → колено → в стену здания, на колене вентиль.
	# Так понятно, что пар идёт по подземным трубам от котлов донжона к каждому зданию.
	var keep: Vector3 = castle.KEEP_POS
	for side in [-1.0, 1.0]:
		var exit_pt := keep + Vector3(side * 6.9, 0, 1.5)          # бок донжона (котлы)
		_riser(exit_pt, Vector3(-side, 0, 0), segs)
		_gauge(exit_pt + Vector3(side * 0.6, PIPE_Y + 0.35, 0.6), side)
	for id in castle.PLOTS:
		if Profile.view_level(id) <= 0 or id == "farm":   # ИЗМЕНЕНО 27.12.2026: к Ферме за стеной трубы не тянем
			continue
		var c: Vector3 = castle.PLOTS[id]
		var to_keep := Vector3(keep.x - c.x, 0, keep.z - c.z).normalized()   # сторона здания, глядящая на донжон
		var edge: Vector3 = c + to_keep * (castle.PLOT_SIZE / 2.0 + 0.45)
		_riser(edge, -to_keep, segs)
	_build_meshes(segs, supports)
	# ИЗМЕНЕНО 22.12, 03:15 (решение Никиты): светящиеся «импульсы пара» по трубам убраны совсем —
	# было непонятно, что это. Трубы теперь просто трубы; давление видно по манометру и вентилям.
	# _build_pulses()


# ИЗМЕНЕНО 06:30: выход трубы из-под земли. at — точка на земле, into — направление «в здание».
# Координаты кусков — на PIPE_Y ниже, потому что _build_meshes поднимает все куски на PIPE_Y.
func _riser(at: Vector3, into: Vector3, segs: Array) -> void:
	var base := at + Vector3(0, -PIPE_Y - 0.1, 0)                  # чуть под землёй
	var top := at + Vector3(0, 0.75, 0)                            # высота колена ≈ 1.3 м
	var inside := top + into * 0.55                                # заходит в стену здания
	_add_line([base, top, inside], segs, [])
	_valve(top)
	# чугунный люк рядом: круглая крышка с ободом (видно, откуда идёт подземная труба)
	var lid := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.46
	cm.height = 0.06
	cm.radial_segments = 14
	lid.mesh = cm
	lid.material_override = TexLib.mat("iron")
	lid.position = at - into * 0.75 + Vector3(0, 0.03, 0)
	add_child(lid)


# Ломаную режем на прямые куски; опоры — примерно каждые 2.5 м
func _add_line(pts: Array, segs: Array, supports: Array) -> void:
	var length := 0.0
	var since := 0.0
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		segs.append([a, b])
		var d := a.distance_to(b)
		length += d
		since += d
		if since >= 2.5:
			since = 0.0
			supports.append(b)
	_lines.append({"pts": pts, "length": length})


# Все куски трубы — ОДИН MultiMesh (одна отрисовка вместо сотен): цилиндр высотой 1 м,
# у каждого экземпляра своя матрица: повёрнут вдоль куска и растянут по Y на его длину.
func _build_meshes(segs: Array, supports: Array) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = PIPE_R
	tube.bottom_radius = PIPE_R
	tube.height = 1.0
	tube.radial_segments = 8
	var xs: Array = []
	for s in segs:
		var a: Vector3 = s[0] + Vector3(0, PIPE_Y, 0)
		var b: Vector3 = s[1] + Vector3(0, PIPE_Y, 0)
		xs.append(_along(a, b, b.distance_to(a) + 0.04))          # +4 см — куски заходят друг в друга
	_multimesh(tube, _pipe_mat, xs)
	# Опоры: чёрная железная стойка + хомут
	var post := BoxMesh.new()
	post.size = Vector3(0.1, PIPE_Y, 0.1)
	var ps: Array = []
	for p in supports:
		ps.append(Transform3D(Basis(), p + Vector3(0, PIPE_Y / 2.0, 0)))
	_multimesh(post, TexLib.mat("iron"), ps)
	var clamp_mesh := TorusMesh.new()
	clamp_mesh.inner_radius = PIPE_R
	clamp_mesh.outer_radius = PIPE_R + 0.05
	var cs: Array = []
	for line in _lines:
		var pts: Array = line.pts
		for i in range(1, pts.size() - 1, 3):                      # фланцы-кольца по трубе
			var a: Vector3 = pts[i] + Vector3(0, PIPE_Y, 0)
			var b: Vector3 = pts[i + 1] + Vector3(0, PIPE_Y, 0)
			cs.append(_along(a, a + (b - a).normalized() * 0.01, 1.0))
	_multimesh(clamp_mesh, TexLib.mat("copper"), cs)


# Матрица: Y-ось цилиндра вдоль отрезка a→b, длина len, середина — в середине отрезка
func _along(a: Vector3, b: Vector3, len: float) -> Transform3D:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	var basis := Basis(x, y * len, z)
	return Transform3D(basis, (a + b) / 2.0)


# ИМПУЛЬСЫ ПАРА: светящиеся шарики, которые едут по каждой трубе от замка к концу.
# Тоже MultiMesh — каждый кадр только меняем их позиции.
func _build_pulses() -> void:
	var count := 0
	for line in _lines:
		count += maxi(1, int(line.length / PULSE_GAP))
	var ball := SphereMesh.new()
	ball.radius = PIPE_R * 1.45
	ball.height = PIPE_R * 2.9
	ball.radial_segments = 8
	ball.rings = 4
	_pulse_mat = StandardMaterial3D.new()
	_pulse_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pulse_mat.albedo_color = Color(0.55, 1.0, 0.9)               # бирюзовое свечение «эфирного» пара
	_pulse_mat.emission_enabled = true
	_pulse_mat.emission = Color(0.4, 1.0, 0.85)
	_pulse_mat.emission_energy_multiplier = 2.5
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ball
	mm.instance_count = count
	_pulses = MultiMeshInstance3D.new()
	_pulses.multimesh = mm
	_pulses.material_override = _pulse_mat
	_pulses.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pulses.visible = _pressure > 0.0
	add_child(_pulses)


func _process(delta: float) -> void:
	_time += delta
	var p := _pressure / 100.0
	if castle:
		castle.steam_factor = lerpf(0.1, 0.5, p)   # ИЗМЕНЕНО 03:15: «всё слишком быстро» — механизмы вдвое медленнее                   # механизмы замка: мало пара — медленно
	if _pressure <= 0.0:
		return
	if _pulses == null:      # ИЗМЕНЕНО: импульсов больше нет — сразу к вентилям
		_update_valves(delta, p)
		return
	# 1) импульсы: смещение по трубе = время × скорость (2…7 м/с), повтор каждые PULSE_GAP метров
	var speed := lerpf(2.0, 7.0, p)
	var shift := fmod(_time * speed, PULSE_GAP)
	var k := 0
	for line in _lines:
		var n := maxi(1, int(line.length / PULSE_GAP))
		for j in n:
			var d := shift + j * PULSE_GAP
			if d > line.length:
				d -= line.length
			_pulses.multimesh.set_instance_transform(k, Transform3D(Basis(), _point_at(line.pts, d) + Vector3(0, PIPE_Y, 0)))
			k += 1
	_pulse_mat.emission_energy_multiplier = lerpf(0.8, 3.0, p) * (0.85 + 0.15 * sin(_time * 6.0))
	_update_valves(delta, p)

func _point_at(pts: Array, d: float) -> Vector3:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg := a.distance_to(b)
		if d <= seg:
			return a.lerp(b, d / maxf(seg, 0.001))
		d -= seg
	return pts[-1]


# Красный вентиль-колесо на трубе (здесь же стравливается пар)
func _valve(at: Vector3) -> void:
	var root := Node3D.new()
	root.position = at + Vector3(0, PIPE_Y, 0)
	add_child(root)
	var stem := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.04
	sm.bottom_radius = 0.04
	sm.height = 0.35
	stem.mesh = sm
	stem.material_override = TexLib.mat("iron")
	stem.position = Vector3(0, 0.2, 0)
	root.add_child(stem)
	var wheel := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.13
	tm.outer_radius = 0.19
	wheel.mesh = tm
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.6, 0.1, 0.08)
	red.roughness = 0.5
	wheel.material_override = red
	wheel.position = Vector3(0, 0.38, 0)
	root.add_child(wheel)
	_valves.append([at, randf_range(0.5, 4.0)])


# Манометр на стойке: латунный корпус, белый циферблат, красная стрелка (крутится в _process)
func _gauge(at: Vector3, side: float) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = side * 0.5                                    # смотрит к камере и чуть вбок
	add_child(root)
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.32
	cm.bottom_radius = 0.32
	cm.height = 0.12
	body.mesh = cm
	body.material_override = TexLib.mat("brass")
	body.rotation.x = PI / 2                                        # «лицом» вперёд (+Z)
	root.add_child(body)
	var face := MeshInstance3D.new()
	var fm := CylinderMesh.new()
	fm.top_radius = 0.26
	fm.bottom_radius = 0.26
	fm.height = 0.02
	face.mesh = fm
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.92, 0.88, 0.78)
	face.material_override = white
	face.rotation.x = PI / 2
	face.position = Vector3(0, 0, 0.065)
	root.add_child(face)
	var needle := Node3D.new()
	needle.position = Vector3(0, 0, 0.08)
	root.add_child(needle)
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.22, 0.01)
	bar.mesh = bm
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.85, 0.12, 0.08)
	bar.material_override = red
	bar.position = Vector3(0, 0.1, 0)
	needle.add_child(bar)
	_needles.append(needle)
	var post := MeshInstance3D.new()                                # стойка от трубы к прибору
	var pm := CylinderMesh.new()
	pm.top_radius = 0.035
	pm.bottom_radius = 0.035
	pm.height = 0.45
	post.mesh = pm
	post.material_override = TexLib.mat("iron")
	post.position = Vector3(0, -0.4, -0.05)
	root.add_child(post)


func _multimesh(mesh: Mesh, mat: Material, transforms: Array) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	add_child(node)



# ИЗМЕНЕНО (22.12, 02:40): после перестройки — склеить неподвижные куски (FPS на телефоне)
func merge_after_rebuild() -> void:
	preload("res://scripts/castle/mesh_merge.gd").merge_tree(self)


# ИЗМЕНЕНО: вентили вынесены в свою функцию (вызываются и без импульсов)
func _update_valves(delta: float, p: float) -> void:
	# 2) вентили стравливают пар: при 100% — раз в ~2 с, при малом давлении — раз в ~7 с
	for v in _valves:
		v[1] -= delta
		if v[1] <= 0.0:
			v[1] = lerpf(7.0, 1.8, p) * randf_range(0.7, 1.3)
			Effects.puff(castle, v[0] + Vector3(0, PIPE_Y + 0.5, 0), Vector3.UP, Color(0.92, 0.94, 0.97), 2, 0.25, 1.4)
	# 3) стрелки манометров: давление + дрожь
	for needle in _needles:
		needle.rotation.z = -lerpf(-2.1, 2.1, p) + sin(_time * 21.0) * 0.04 + sin(_time * 33.0) * 0.03


# Точка на ломаной на расстоянии d от начала
