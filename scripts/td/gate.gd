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
signal bumped                         # по стене ударили (не чаще 5 раз в секунду)
var _bump_ms := 0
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
	if TOY_WALL:
		_build_toy_wall(model)        # ИЗМЕНЕНО 27.12.2026: набросок игрушечной стены из кусков ChatGPT
	# 2) ИЗМЕНЕНО 26.12.2026, 19:20: прожекторов-ламп на вышках больше нет. Зомби, входя в луч и выходя из него, требовал другой шейдер — отсюда
	#    рывки посреди боя. Днём этот свет и так почти не был виден.


# ИЗМЕНЕНО 23.12, 02:30: какая картинка на какой материал. Ключ — имя материала в Blender,
# значение — [файл текстуры, сколько метров занимает одна плитка картинки].
const TEXTURES := {
	# ИЗМЕНЕНО 27.12.2026: игрушечный бетон (ЗАДАНИЕ 10 ChatGPT). Стена — дуга, прямые куски листа sheet_wall_segment
	#   на неё не ложатся, поэтому пока меняем только «краску», а форму оставляем.
	"Concrete": ["tex_concrete_toy" if Style.TOY else "tex_op_concrete", 3.0],     # ИЗМЕНЕНО 28.12.2026: реалистичный — бетон «аванпост»
	"ConcreteDark": ["tex_concrete_toy" if Style.TOY else "tex_op_concrete", 3.0],
	"Steel": ["tex_metal_rust", 2.0],
	"Container": ["tex_container", 1.5],
	"Sandbag": ["tex_op_sandbags", 1.0],        # ИЗМЕНЕНО 24.12, 00:05
}


# Трипланарная текстура: Godot сам «проецирует» картинку с трёх сторон (сверху, спереди, сбоку)
# по мировым координатам, поэтому модели не нужна UV-развёртка, а плитки одного размера по всей стене.
# Цвет материала из Blender сохраняем как оттенок (albedo_color умножается на картинку) — тёмный
# бетон остаётся темнее светлого.
# ===============================================================
# ИЗМЕНЕНО 27.12.2026, 22:40 (Никита: «давай стену в игровом формате; не подойдёт — вернём»).
# НАБРОСОК ИГРУШЕЧНОЙ СТЕНЫ. Вернуть старую — поставить TOY_WALL := false.
#   Стена — дуга радиусом 65 м: на нашем экране (±15 м) она прогибается меньше чем на 2 м, почти прямая.
#   Поэтому кладём прямые куски по 6 м (sheet_wall_segment) ВДОЛЬ дуги, каждый чуть повёрнут по касательной.
#   Толщина нашей стены 3.4 м, а нарисованный кусок — 1.3 м. Значит, кусков два ряда: наружный (к полю) и внутренний
#   (к камере), а между ними — настил из игрушечного бетона на высоте 3 м, на нём стоят люки и турели.
#   В середине внутреннего ряда — ворота (sheet_wall_gate). Старая модель остаётся (в ней точки дыма, шестерни),
#   но её сетки не рисуем.
# ===============================================================
const TOY_WALL := Style.TOY   # ИЗМЕНЕНО 28.12.2026: игрушечная стена — только в игрушечном стиле
const SEG_XS := [-12.0, -6.0, 0.0, 6.0, 12.0]
const ARC_R := 65.0                    # как в game.gd
const HALF_DEPTH := 1.7

func _build_toy_wall(model: Node3D) -> void:
	const SheetB = preload("res://scripts/castle/sheet_building.gd")
	if not SheetB.has_sheet("sheet_wall_segment"):
		return
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visible = false
	var row_off: float = HALF_DEPTH - SheetB.size_of("sheet_wall_segment").z / 2.0   # центр ряда от середины стены
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_texture = load("res://assets/textures/tex_concrete_toy.png")
	deck_mat.uv1_triplanar = true
	deck_mat.uv1_world_triplanar = true
	deck_mat.uv1_scale = Vector3.ONE / 3.0
	deck_mat.albedo_color = Color(0.92, 0.9, 0.86)
	for x in SEG_XS:
		# точка на дуге (в координатах ворот: центр окружности — (0, 0, ARC_R)) и поворот по касательной
		var z: float = ARC_R - sqrt(ARC_R * ARC_R - x * x)
		var rot: float = -atan2(x, sqrt(ARC_R * ARC_R - x * x))  # наклон касательной (минус: поворот в Godot против часовой)
		var holder := Node3D.new()
		holder.position = Vector3(x, 0, z)
		holder.rotation.y = rot
		add_child(holder)
		var outer := SheetB.make("sheet_wall_segment")            # наружный ряд: «перед» листа (мешки, проволока) — к полю
		outer.position = Vector3(0, 0, -row_off)
		holder.add_child(outer)
		var inner := SheetB.make("sheet_wall_gate" if x == 0.0 else "sheet_wall_segment")
		inner.position = Vector3(0, 0, row_off)
		inner.rotation.y = PI                                     # внутренний ряд «лицом» к нам: видно ворота и мешки
		holder.add_child(inner)
		var deck := MeshInstance3D.new()                           # настил сверху: на нём люки и турели
		var bm := BoxMesh.new()
		bm.size = Vector3(6.05, 0.5, HALF_DEPTH * 2.0 - 0.3)
		deck.mesh = bm
		deck.material_override = deck_mat
		deck.position = Vector3(0, 2.75, 0)
		holder.add_child(deck)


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


# ИЗМЕНЕНО 29.12.2026 (Никита: «Мастерская чинит по 1 HP за 10 секунд — это на 1-м уровне»). Было: стена чинилась
#   сама всегда. Стало: чинит МАСТЕРСКАЯ — regen_hp HP каждые 10 с (= уровень Мастерской; 0 — Мастерской нет, не чинится).
var regen_hp := 0.0

func _process(delta: float) -> void:
	if not _is_destroyed and hp < max_hp and regen_hp > 0.0:
		_regen_timer += delta * regen_speed
		if _regen_timer >= REGEN_INTERVAL:
			_regen_timer = 0.0
			heal(regen_hp)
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
	# ИЗМЕНЕНО 26.12.2026, 13:25 (Никита: «при ударе ворота колышутся, и сквозь них видны текстуры»): стена и ворота — ОДНА цельная модель.
	#   Мы сдвигали её всю вбок, и у краёв открывалась щель. Теперь стена стоит на месте, а силу удара показывают пыль,
	#   бетонная крошка и лёгкая дрожь камеры (сигнал bumped ловит game.gd).
	if Time.get_ticks_msec() - _bump_ms > 180:
		_bump_ms = Time.get_ticks_msec()
		bumped.emit()
