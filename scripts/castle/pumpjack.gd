# pumpjack.gd — ИЗМЕНЕНО 29.12.2026, 20:00 (новый файл; Никита: «нефтяная станция — качалка, факел, цистерны»).
# ИЗМЕНЕНО 29.12.2026, 20:10 (Никита: «прорисовать лучше качалку, а не из кубиков: трубы, механизмы, которые ходят
#   туда-сюда, одну трубу в здание; красные трубы»): круглые детали — цилиндры и кольца, у стойки четыре ноги,
#   голова изогнутая, есть редуктор, мотор с ремённым кожухом, устье скважины с вентилями и красная труба в насосную.
#
# НЕФТЕКАЧКА-«КАЧАЛКА» (станок-качалка). Двигается как настоящая:
#   мотор крутит редуктор → кривошипы с красными противовесами вращаются → два шатуна тянут заднее плечо
#   коромысла вниз-вверх → коромысло качается на стойке → «голова лошади» спереди поднимает и опускает шток
#   на тросах (канатная подвеска) над устьем скважины.
# Перед качалки (голова) смотрит в −Z, как перед здания. Размеры — в метрах модели (здание шириной 5 м).
extends Node3D

const PIVOT_H := 1.35        # высота оси коромысла
const BEAM_LEN := 2.3        # длина коромысла
const CRANK_Z := 0.9         # где ось кривошипа (сзади)
const CRANK_H := 0.55        # высота оси кривошипа
const CRANK_R := 0.3         # радиус кривошипа (палец шатуна)
const SPEED := 1.4           # радиан в секунду
const TAIL := 0.85           # от оси коромысла до крепления шатунов
const WELL_Z := -1.32        # где устье скважины (под головой)
var house_z := 1.55          # до стены насосной (красная труба уходит туда) — задаёт здание

var _beam: Node3D
var _crank: Node3D
var _pitmen: Array = []      # два шатуна (слева и справа)
var _cables: Array = []      # два троса от головы к штоку
var _rod: MeshInstance3D     # полированный шток
var _carrier: MeshInstance3D # траверса (поперечина на тросах)
var _t := 0.0
var steel: StandardMaterial3D
var yellow: StandardMaterial3D
var red: StandardMaterial3D
var dark: StandardMaterial3D


func _ready() -> void:
	steel = _mat(Color(0.42, 0.43, 0.44), 0.55, 0.5)
	yellow = _mat(Color(0.82, 0.62, 0.1), 0.6, 0.2)
	red = _mat(Color(0.65, 0.1, 0.07), 0.55, 0.2)
	dark = _mat(Color(0.16, 0.16, 0.17), 0.7, 0.4)
	# 1) РАМА: две балки вдоль и поперечины
	for sx in [-0.32, 0.32]:
		_box(Vector3(0.12, 0.16, 2.9), Vector3(sx, 0.08, 0.05), dark, self)
	for z in [-0.9, 0.0, 0.9]:
		_box(Vector3(0.76, 0.1, 0.12), Vector3(0, 0.08, z), dark, self)
	# 2) СТОЙКА: четыре трубчатые ноги сходятся к подшипнику коромысла (пирамида), раскосы между ними
	var top := Vector3(0, PIVOT_H - 0.05, 0)
	for c in [Vector3(-0.36, 0.16, -0.38), Vector3(0.36, 0.16, -0.38), Vector3(-0.36, 0.16, 0.38), Vector3(0.36, 0.16, 0.38)]:
		_rod_static(c, top + Vector3(signf(c.x) * 0.08, 0, 0), 0.045, steel)
	_rod_static(Vector3(-0.3, 0.6, -0.3), Vector3(0.3, 0.6, -0.3), 0.025, steel)
	_rod_static(Vector3(-0.3, 0.6, 0.3), Vector3(0.3, 0.6, 0.3), 0.025, steel)
	_cyl_x(Vector3(0, PIVOT_H, 0), 0.09, 0.34, dark, self)                         # подшипник (ось качания)
	# 3) КОРОМЫСЛО (двутавр) + голова лошади: всё это качается вместе
	_beam = Node3D.new()
	_beam.position = Vector3(0, PIVOT_H, 0)
	add_child(_beam)
	_box(Vector3(0.06, 0.26, BEAM_LEN), Vector3(0, 0.1, 0), yellow, _beam)          # стенка двутавра
	_box(Vector3(0.22, 0.04, BEAM_LEN), Vector3(0, 0.23, 0), yellow, _beam)         # верхняя полка
	_box(Vector3(0.22, 0.04, BEAM_LEN), Vector3(0, -0.03, 0), yellow, _beam)        # нижняя полка
	# голова: дуга из 7 пластин радиусом 0.55 вокруг точки на конце коромысла — изогнутая «морда»
	var hc := Vector3(0, 0.0, -BEAM_LEN * 0.5 + 0.1)
	for i in 7:
		var a := lerpf(-0.95, 0.55, i / 6.0)
		var p := hc + Vector3(0, sin(a) * 0.55, -cos(a) * 0.55)
		var plate := _box(Vector3(0.24, 0.2, 0.05), p, yellow, _beam)
		plate.rotation.x = a
	_box(Vector3(0.04, 0.85, 0.5), hc + Vector3(-0.12, -0.05, -0.28), yellow, _beam)  # боковые щёки головы
	_box(Vector3(0.04, 0.85, 0.5), hc + Vector3(0.12, -0.05, -0.28), yellow, _beam)
	_cyl_x(Vector3(0, 0.0, TAIL), 0.07, 0.7, dark, _beam)                            # уравнитель (поперечина сзади)
	# 4) РЕДУКТОР и КРИВОШИПЫ
	_box(Vector3(0.5, CRANK_H - 0.1, 0.5), Vector3(0, (CRANK_H - 0.1) * 0.5 + 0.16, CRANK_Z), dark, self)
	_cyl_x(Vector3(0, CRANK_H, CRANK_Z), 0.26, 0.5, dark, self)                      # корпус редуктора (круглый верх)
	_crank = Node3D.new()
	_crank.position = Vector3(0, CRANK_H, CRANK_Z)
	add_child(_crank)
	_cyl_x(Vector3.ZERO, 0.06, 0.9, steel, _crank)                                   # вал
	for sx in [-0.38, 0.38]:
		_box(Vector3(0.06, CRANK_R * 2.6, 0.14), Vector3(sx, 0, 0), steel, _crank)     # плечо кривошипа
		_cyl_x(Vector3(sx, -CRANK_R * 0.9, 0), 0.24, 0.1, red, _crank)                  # противовес — тяжёлый диск
		_cyl_x(Vector3(sx, CRANK_R, 0), 0.035, 0.12, steel, _crank)                     # палец шатуна
	# 5) ШАТУНЫ — два стержня, двигаем каждый кадр
	for sx in [-0.38, 0.38]:
		_pitmen.append([_cyl_y(0.03, steel), sx])
	# 6) МОТОР с ремённым кожухом (жёлтым) — сзади
	_cyl_z(Vector3(0, 0.42, CRANK_Z + 0.65), 0.16, 0.45, dark, self)                 # мотор
	for i in 5:                                                                     # рёбра охлаждения мотора
		_cyl_z(Vector3(0, 0.42, CRANK_Z + 0.48 + i * 0.08), 0.18, 0.02, steel, self)
	_box(Vector3(0.08, 0.5, 0.75), Vector3(0.3, 0.45, CRANK_Z + 0.35), yellow, self)  # кожух ремня от мотора к редуктору
	# 7) УСТЬЕ СКВАЖИНЫ («ёлка»): труба, крестовина, вентили-штурвалы
	_cyl_y_static(Vector3(0, 0.0, WELL_Z), 0.08, 0.55, red)
	_cyl_x(Vector3(0, 0.32, WELL_Z), 0.05, 0.42, red, self)
	for sx in [-0.21, 0.21]:
		_wheel(Vector3(sx, 0.32, WELL_Z), red)
	_wheel(Vector3(0, 0.58, WELL_Z), red, true)
	# 8) КРАСНАЯ ТРУБА от устья в насосную: вдоль рамы, колено вверх и в стену; вентиль посередине
	var path := [Vector3(0.21, 0.32, WELL_Z), Vector3(0.55, 0.32, WELL_Z), Vector3(0.55, 0.12, WELL_Z + 0.15),
		Vector3(0.55, 0.12, house_z - 0.25), Vector3(0.55, 0.55, house_z - 0.05), Vector3(0.55, 0.55, house_z + 0.05)]
	for i in path.size() - 1:
		_rod_static(path[i], path[i + 1], 0.045, red)
	_wheel(Vector3(0.55, 0.12, 0.2) + Vector3(0, 0.12, 0), red, true)
	_box(Vector3(0.14, 0.14, 0.14), Vector3(0.55, 0.12, 0.2), red, self)             # корпус задвижки
	# 9) ТРОСЫ, ТРАВЕРСА и ШТОК
	for sx in [-0.06, 0.06]:
		_cables.append([_cyl_y(0.012, dark), sx])
	_carrier = _box(Vector3(0.26, 0.05, 0.08), Vector3.ZERO, dark, self)
	_rod = _cyl_y(0.025, steel)
	_t = randf() * TAU


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta * SPEED
	_crank.rotation.x = -_t
	# коромысло: заднее плечо идёт за пальцем кривошипа (шатун почти вертикальный, длина ~0.85 м)
	var pin_y := CRANK_H + sin(_t) * CRANK_R
	_beam.rotation.x = clampf(-asin(clampf((pin_y + 0.8 - PIVOT_H) / TAIL, -0.5, 0.5)), -0.4, 0.4)
	var b := _beam.transform
	for pm in _pitmen:
		# палец кривошипа ходит по кругу вокруг оси вала (в плоскости YZ)
		var pin := Vector3(pm[1], CRANK_H + sin(_t) * CRANK_R, CRANK_Z - cos(_t) * CRANK_R)
		_stretch(pm[0], pin, b * Vector3(pm[1], 0.0, TAIL))
	# канатная подвеска: тросы с нижней точки головы вниз к траверсе, от неё шток в устье
	var nose := b * Vector3(0, -0.5, -BEAM_LEN * 0.5 - 0.42)
	var car := Vector3(0, nose.y - 0.45, WELL_Z)
	for cb in _cables:
		_stretch(cb[0], nose + Vector3(cb[1], 0, 0), car + Vector3(cb[1], 0, 0))
	_carrier.position = car
	_stretch(_rod, car, Vector3(0, 0.55, WELL_Z))


# стержень-цилиндр от a до b (ось цилиндра — его локальная Y)
func _stretch(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var len := a.distance_to(b)
	if len < 0.001:
		return
	var dir := (b - a) / len
	var axis := Vector3.UP.cross(dir)
	var bas := Basis.IDENTITY
	if axis.length() > 0.0001:
		bas = Basis(axis.normalized(), Vector3.UP.angle_to(dir))
	elif dir.y < 0:
		bas = Basis(Vector3.RIGHT, PI)
	# масштаб по длине — в своих осях детали (scaled_local), потом поворот
	mi.transform = Transform3D(bas * Basis.from_scale(Vector3(1, len, 1)), (a + b) * 0.5)


func _rod_static(a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	_stretch(_cyl_y(r, mat), a, b)


func _cyl_y(r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 1.0
	cm.radial_segments = 10
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	add_child(mi)
	return mi


func _cyl_y_static(base: Vector3, r: float, h: float, mat: Material) -> void:
	var mi := _cyl_y(r, mat)
	mi.scale = Vector3(1, h, 1)
	mi.position = base + Vector3(0, h * 0.5, 0)


func _cyl_x(pos: Vector3, r: float, length: float, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = length
	cm.radial_segments = 16
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.rotation.z = PI / 2.0                           # цилиндр по оси X
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl_z(pos: Vector3, r: float, length: float, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := _cyl_x(pos, r, length, mat, parent)
	mi.rotation = Vector3(PI / 2.0, 0, 0)              # цилиндр по оси Z
	return mi


# штурвал вентиля: кольцо (тор) со спицами
func _wheel(pos: Vector3, mat: Material, flat: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.07
	tm.outer_radius = 0.09
	tm.rings = 12
	tm.ring_segments = 6
	mi.mesh = tm
	mi.material_override = mat
	mi.position = pos + (Vector3(0, 0.06, 0) if flat else Vector3(signf(pos.x) * 0.05, 0, 0))
	if not flat:
		mi.rotation.z = PI / 2.0                       # колесо смотрит вбок
	add_child(mi)


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


# металл с текстурой ржавчины (та же картинка, что у других железок базы), оттенок — цвет краски
static func _mat(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if ResourceLoader.exists("res://assets/textures/tex_metal_rust.png"):
		m.albedo_texture = load("res://assets/textures/tex_metal_rust.png")
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 3.0
	m.roughness = rough
	m.metallic = metal
	return m
