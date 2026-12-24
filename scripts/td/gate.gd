# gate.gd
# СТЕНА И ВОРОТА БАЗЫ: цель зомби. Разрушены = поражение.   (ИЗМЕНЕНО 23.12: Last Wall)
# ИЗМЕНЕНО: модель из Blender (стена, зубцы, латунные ворота, медные трубы,
# башни с куполами) + крутящиеся шестерни + дым из труб.
extends Node3D

signal hp_changed(hp, max_hp)
signal destroyed

var max_hp: float = 1000.0  # ИЗМЕНЕНО: было 200
var hp: float = 1000.0
var spike_damage: float = 0.0  # ИЗМЕНЕНО: «Шипы на стене» (0 = нет шипов)
var shielded := false          # ИЗМЕНЕНО: «Emergency Shield» — стена неуязвима
var _shield_mesh: MeshInstance3D

var _gears: Array[Node3D] = []
const WALL_HEIGHT := 3.0  # высота стены: на ней стоят герои
# Модель стены из Blender (создаётся скриптом blender_scripts/castle_wall.py)
const WALL_MODEL = preload("res://assets/models/env/env_castle_wall.glb")
var _is_destroyed := false
var _base_x := 0.0  # исходная позиция: тряска всегда возвращает сюда (иначе ворота «уползут»)


func _ready() -> void:
	_base_x = position.x
	_build()


# ИЗМЕНЕНО: вместо примитивов загружаем НАСТОЯЩУЮ МОДЕЛЬ из Blender (.glb).
# Модель строит скрипт blender_scripts/castle_wall.py.
func _build() -> void:
	var model: Node3D = WALL_MODEL.instantiate()  # instantiate — создать копию сцены-модели
	add_child(model)

	# Шестерни в модели — отдельные объекты с именами Gear_*. Находим их по имени,
	# чтобы вращать. find_children(шаблон) ищет по всей глубине модели.
	for node in model.find_children("Gear*", "Node3D", true, false):
		_gears.append(node)

	# Пустышки SmokePoint_* на трубах башен — там запускаем дым (у бетонной стены труб нет — цикл пустой)
	for point in model.find_children("SmokePoint*", "Node3D", true, false):
		_add_smoke(point)

	# ИЗМЕНЕНО 23.12, 02:30 (Last Wall): стена теперь бетонная (blender_scripts/concrete_wall.py).
	# 1) Текстуры от ChatGPT кладём по ИМЕНИ материала из Blender (см. TEXTURES ниже).
	_apply_textures(model)
	# 2) Прожекторы на вышках: в точках FloodPoint_* ставим настоящий свет-конус (SpotLight3D),
	#    направленный вперёд-вниз, на поле, — как на эскизе ночью.
	for point in model.find_children("FloodPoint*", "Node3D", true, false):
		var spot := SpotLight3D.new()
		spot.light_color = Color(1.0, 0.93, 0.78)
		spot.light_energy = 3.0
		spot.spot_range = 30.0
		spot.spot_angle = 28.0
		spot.shadow_enabled = false            # тени от прожекторов дорогие для телефона
		point.add_child(spot)
		spot.rotation_degrees = Vector3(-25, 180, 0)   # смотрит на поле (вперёд стены = -Z) и вниз


# ИЗМЕНЕНО 23.12, 02:30: какая картинка на какой материал. Ключ — имя материала в Blender,
# значение — [файл текстуры, сколько метров занимает одна плитка картинки].
const TEXTURES := {
	"Concrete": ["tex_op_concrete", 3.0],       # ИЗМЕНЕНО 24.12, 00:05: бетон из набора ChatGPT «аванпост»
	"ConcreteDark": ["tex_op_concrete", 3.0],
	"Steel": ["tex_metal_rust", 2.0],
	"Container": ["tex_container", 1.5],
	"Sandbag": ["tex_op_sandbags", 1.0],        # ИЗМЕНЕНО 24.12, 00:05
}


# Трипланарная текстура: Godot сам «проецирует» картинку с трёх сторон (сверху, спереди, сбоку)
# по мировым координатам, поэтому модели не нужна UV-развёртка, а плитки одного размера по всей стене.
# Цвет материала из Blender сохраняем как оттенок (albedo_color умножается на картинку) — тёмный
# бетон остаётся темнее светлого.
func _apply_textures(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		for surface in mesh_node.mesh.get_surface_count():
			var old := mesh_node.mesh.surface_get_material(surface) as StandardMaterial3D
			if old == null or not TEXTURES.has(old.resource_name):
				continue
			var info: Array = TEXTURES[old.resource_name]
			var mat := old.duplicate() as StandardMaterial3D
			mat.albedo_texture = load("res://assets/textures/%s.png" % info[0])
			# оттенки: бетон чуть холоднее и темнее (на солнце картинка светлая и уходила в розовый)
			mat.albedo_color = {"Concrete": Color(0.74, 0.76, 0.78), "ConcreteDark": Color(0.6, 0.62, 0.64)}.get(old.resource_name, Color(0.9, 0.9, 0.9))
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			mat.uv1_scale = Vector3.ONE / float(info[1])
			mat.metallic = 0.0                  # металл без отражений неба на телефоне смотрится чище
			mesh_node.set_surface_override_material(surface, mat)


# Дым из трубы: постоянные частицы, которые поднимаются, растут и тают.
func _add_smoke(point: Node3D) -> void:
	var smoke := CPUParticles3D.new()
	smoke.amount = 12
	smoke.lifetime = 2.5
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 1.3
	smoke.gravity = Vector3(0.3, 0.2, 0)  # лёгкий «ветер» вбок и подъём вверх
	# Размер клуба растёт со временем: кривая от 0.4 до 1.6
	var size_curve := Curve.new()
	size_curve.add_point(Vector2(0.0, 0.4))
	size_curve.add_point(Vector2(1.0, 1.6))
	smoke.scale_amount_curve = size_curve
	# Цвет: серый → прозрачный (дым растворяется)
	var fade := Gradient.new()
	fade.set_color(0, Color(0.6, 0.6, 0.6, 0.7))
	fade.set_color(1, Color(0.4, 0.4, 0.4, 0.0))
	smoke.color_ramp = fade

	var puff := SphereMesh.new()
	puff.radius = 0.25
	puff.height = 0.5
	puff.radial_segments = 8  # мало граней — дыму детали не нужны, телефону легче
	puff.rings = 4
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true  # цвет берётся из color_ramp частиц
	puff.material = material
	smoke.mesh = puff
	point.add_child(smoke)


# ИЗМЕНЕНО (решение Никиты 23:40): стена чинится сама, как башни: +1 HP каждые 10 сек.
# Цифр не показываем — вместо этого за стеной работают ремонтники с ключами (wall_people.gd).
const REGEN_INTERVAL := 10.0
var _regen_timer := 0.0
var regen_speed := 1.0       # ИЗМЕНЕНО (21.12, 23:25): давление пара ускоряет ремонт стены


func _process(delta: float) -> void:
	if not _is_destroyed and hp < max_hp:
		_regen_timer += delta * regen_speed
		if _regen_timer >= REGEN_INTERVAL:
			_regen_timer = 0.0
			heal(1.0)
	else:
		_regen_timer = 0.0
	# Шестерни крутятся вокруг своей оси (в Godot это локальная ось Z — «лицом к врагам»).
	# Маленькие — в обратную сторону и быстрее: как настоящие сцепленные шестерни
	# (скорость обратно пропорциональна размеру: 0.95 / 0.5 ≈ 1.9 раза).
	for gear in _gears:
		var small := gear.name.contains("Small")
		var speed := -0.8 * 1.9 if small else 0.8
		gear.rotate_object_local(Vector3(0, 0, 1), delta * speed)


# ИЗМЕНЕНО (новая функция): щит — полупрозрачная голубая «стена света» перед стеной
func set_shield(on: bool) -> void:
	shielded = on
	if _shield_mesh == null:
		_shield_mesh = MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(18.0, 4.5, 0.3)
		_shield_mesh.mesh = box
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(0.4, 0.8, 1.0, 0.3)
		_shield_mesh.material_override = material
		_shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shield_mesh.position = Vector3(0, 2.2, -1.6)  # чуть впереди стены, со стороны врагов
		add_child(_shield_mesh)
	_shield_mesh.visible = on


# ИЗМЕНЕНО (новая функция): починка («Ремонтная бригада»)
func heal(amount: float) -> void:
	if _is_destroyed:
		return
	hp = minf(hp + amount, max_hp)
	hp_changed.emit(hp, max_hp)


# ИЗМЕНЕНО: shake=false — урон без тряски (например, постоянная «Перегрузка котлов»)
func take_damage(amount: float, shake: bool = true) -> void:
	if _is_destroyed or shielded:
		return
	hp = maxf(hp - amount, 0.0)
	hp_changed.emit(hp, max_hp)
	if hp <= 0.0:
		_is_destroyed = true
		destroyed.emit()
		return
	if not shake:
		return
	# Лёгкая тряска ворот при ударе
	var tween := create_tween()
	tween.tween_property(self, "position:x", _base_x + 0.08, 0.04)
	tween.tween_property(self, "position:x", _base_x, 0.06)
