# battle_base.gd — ИЗМЕНЕНО 24.12.2026, 03:40 (Никита: «когда отдаляю бой — показывать, что за стеной
#   есть форпост, как наш, 1 в 1»).
# В бою камера смотрит на поле; стена боя — это ПЕРЕДНЯЯ стена нашей базы. Позади неё (к камере, +Z)
# строим ту же базу: бетонные стены по бокам и сзади, вышки по углам, ряды зданий у стен, штаб,
# плац с флагом, асфальт, ящики и танк. Модели — ТЕ ЖЕ, что на экране «База» (bld2_*, op_*),
# и уровни зданий — ИЗ ПРОФИЛЯ: что построено на базе, то стоит и здесь; пусто — бетонная плита.
# Всё неподвижное → в конце склеиваем (MeshMerge) по материалам: несколько десятков команд отрисовки.
extends Node3D

const MeshMerge = preload("res://scripts/castle/mesh_merge.gd")
const MT = preload("res://scripts/castle/model_tex.gd")
const Maps = preload("res://scripts/td/maps.gd")
const BlobShadow = preload("res://scripts/td/blob_shadow.gd")
const BUILDING_MODELS := {"sawmill": "scrapyard", "foundry": "fueldepot", "market": "tradepost", "ammo": "ammo",
	"workshop": "engineering", "lab": "lab", "quarry": "concrete", "power": "generators",
	"radio": "radio", "hospital": "hospital", "armory": "armory", "searchlight": "searchmast", "helipad": "helipad"}
# ряды у стен: слева и справа по 6 (как на базе), от стены боя к задней стене
const LEFT := ["quarry", "workshop", "helipad", "ammo", "foundry", "radio"]
const RIGHT := ["searchlight", "power", "lab", "market", "sawmill", "armory"]

var z0 := 8.5          # задняя грань стены боя (отсюда начинается двор)
var half := 16.0       # полуширина базы
var depth := 38.0      # глубина двора


func build() -> void:
	var conc := Maps._tex("tex_op_concrete", 4.0, Color(0.7, 0.7, 0.68))
	var asphalt := Maps._tex("tex_op_asphalt", 5.0, Color(0.6, 0.58, 0.55))
	var z1 := z0 + depth
	# двор
	_slab(Vector3(half * 2.0, 0.1, depth), Vector3(0, 0.02, z0 + depth / 2.0), Maps._tex("tex_op_gravel", 4.0, Color(0.66, 0.6, 0.52)))
	# стены: две боковые и задняя (высота как у стены боя)
	for sx in [-1.0, 1.0]:
		_slab(Vector3(1.6, 3.4, depth + 1.6), Vector3(sx * (half + 0.8), 1.7, z0 + depth / 2.0), conc)
	_slab(Vector3(half * 2.0 + 3.2, 3.4, 1.6), Vector3(0, 1.7, z1 + 0.8), conc)
	# улицы вдоль рядов + поперечная у задней стены, плац с флагом посередине
	for sx in [-1.0, 1.0]:
		_slab(Vector3(3.0, 0.04, depth - 4.0), Vector3(sx * 8.0, 0.08, z0 + depth / 2.0), asphalt)
	_slab(Vector3(16.0 + 3.0, 0.04, 3.0), Vector3(0, 0.08, z0 + 3.5), asphalt)
	var plaza := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 5.0
	disc.bottom_radius = 5.0
	disc.height = 0.08
	disc.radial_segments = 32
	plaza.mesh = disc
	plaza.material_override = conc
	plaza.position = Vector3(0, 0.1, z0 + depth * 0.45)
	add_child(plaza)
	_slab(Vector3(0.12, 9.0, 0.12), plaza.position + Vector3(0, 4.5, 0), Maps._mat(Color(0.7, 0.7, 0.7)))
	_slab(Vector3(1.6, 1.0, 0.04), plaza.position + Vector3(0.85, 8.4, 0), Maps._mat(Color(0.85, 0.7, 0.15)))
	# здания рядами (как на базе), лицом во двор
	var step := (depth - 6.0) / 5.0
	for k in 6:
		var z := z0 + 4.0 + k * step
		_building(LEFT[k], Vector3(-(half - 3.6), 0, z), Vector3(1, 0, 0))
		_building(RIGHT[k], Vector3(half - 3.6, 0, z), Vector3(-1, 0, 0))
	# штаб у задней стены
	var hq_lvl := clampi(Profile.building_level("boiler"), 1, 3)
	var hq: Node3D = load("res://assets/models/buildings/bld2_hq_%d.glb" % hq_lvl).instantiate()
	hq.scale = Vector3.ONE * 1.8
	hq.position = Vector3(0, 0, z1 - 4.5)
	hq.rotation.y = PI                       # лицом к плацу (−Z)
	MT.apply(hq)
	add_child(hq)
	# вышки по задним углам, госпиталь у задней стены
	for sx in [-1.0, 1.0]:
		var tw: Node3D = load("res://assets/models/outpost/op_watchtower.glb").instantiate()
		tw.position = Vector3(sx * (half + 0.8), 3.4, z1 + 0.8)
		tw.scale = Vector3.ONE * 0.8
		MT.apply(tw)
		add_child(tw)
	_building("hospital", Vector3(-7.5, 0, z1 - 4.0), Vector3(0, 0, -1))
	# танк у плаца, ящики
	var tank: Node3D = load("res://assets/models/outpost/op_tank.glb").instantiate()
	tank.scale = Vector3.ONE * 0.75
	tank.position = Vector3(5.0, 0.1, z0 + depth * 0.45)
	tank.rotation.y = 0.4
	MT.apply(tank)
	add_child(tank)
	for p in [Vector3(-4.5, 0, z0 + 6.0), Vector3(4.0, 0, z0 + 7.0), Vector3(-5.0, 0, z1 - 8.0)]:
		var cr: Node3D = load("res://assets/models/outpost/op_crates.glb").instantiate()
		cr.position = p
		cr.rotation.y = randf() * TAU
		cr.scale = Vector3.ONE * 0.8
		MT.apply(cr)
		add_child(cr)
	MeshMerge.merge_static(self)


func _building(id: String, pos: Vector3, face: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var lvl := Profile.building_level(id)
	if lvl <= 0 or not BUILDING_MODELS.has(id):
		_slab(Vector3(5.0, 0.12, 5.0), Vector3(0, 0.06, 0), Maps._tex("tex_op_concrete", 3.0, Color(0.62, 0.62, 0.6)), root)
		return
	var m: Node3D = load("res://assets/models/buildings/bld2_%s_%d.glb" % [BUILDING_MODELS[id], clampi(lvl, 1, 3)]).instantiate()
	m.rotation.y = atan2(-face.x, -face.z)
	MT.apply(m)
	root.add_child(m)
	root.add_child(BlobShadow.make(Vector2(7.0, 7.0), 0.45))


func _slab(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	n.mesh = b
	n.material_override = mat
	n.position = pos
	(parent if parent else self).add_child(n)
	return n
