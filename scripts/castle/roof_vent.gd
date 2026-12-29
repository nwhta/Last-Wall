# roof_vent.gd — ИЗМЕНЕНО 29.12.2026, 20:15 (новый файл; Никита: «на штабе, складе, казарме — вентиляция, крутится,
#   но не громадная и медленно: это не геотермальный источник, обычное несильное кручение»).
# ТУРБО-ДЕФЛЕКТОР на крыше: короткая труба-основание и «шапка» из изогнутых лопаток, которая неспешно крутится от ветра.
# Размер — около 0.6 м в высоту (как настоящий на крыше дома), скорость — пол-оборота в секунду и медленнее.
extends Node3D

var speed := 0.9             # радиан в секунду — спокойно, от ветра
var _cap: Node3D


func _ready() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.63, 0.62)
	m.metallic = 0.6
	m.roughness = 0.45
	var base := MeshInstance3D.new()                 # труба-основание
	var cm := CylinderMesh.new()
	cm.top_radius = 0.14
	cm.bottom_radius = 0.16
	cm.height = 0.25
	cm.radial_segments = 14
	base.mesh = cm
	base.material_override = m
	base.position.y = 0.125
	add_child(base)
	_cap = Node3D.new()                              # вращающаяся шапка
	_cap.position.y = 0.25
	add_child(_cap)
	for i in 12:                                     # 12 изогнутых лопаток по кругу
		var fin := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.02, 0.26, 0.09)
		fin.mesh = bm
		fin.material_override = m
		var a := TAU * i / 12.0
		fin.position = Vector3(cos(a) * 0.17, 0.13, sin(a) * 0.17)
		fin.rotation = Vector3(0, -a + 0.5, 0.18)    # повёрнуты и наклонены — как у настоящего дефлектора
		_cap.add_child(fin)
	var top := MeshInstance3D.new()                  # купол сверху
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.16
	sm.radial_segments = 14
	sm.rings = 4
	top.mesh = sm
	top.material_override = m
	top.position.y = 0.27
	_cap.add_child(top)
	speed *= randf_range(0.8, 1.2)


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_cap.rotation.y += speed * delta
