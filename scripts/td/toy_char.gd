# toy_char.gd — ИЗМЕНЕНО 27.12.2026, 23:59 (новый файл). Никита: «зомби и игрок — МОДЕЛИ, ходят во все стороны, с наклоном».
#
# ИГРУШЕЧНЫЙ 3D-ПЕРСОНАЖ из модели assets/models/chars/<имя>.glb (её режет на части tools/char2model.py):
#   узлы body, leg_l, leg_r, arm_l, arm_r — у каждой ноги/руки своя ось в суставе (бедро / плечо).
# Анимация без скелета — «процедурная» (считаем позу формулами каждый кадр, а не играем записанный ролик):
#   • ШАГ: ноги качаются вперёд-назад по синусу (левая и правая в противофазе), руки — наоборот ногам;
#     фаза растёт от ПРОЙДЕННОГО пути, поэтому ноги не «скользят»: быстрее идёт — быстрее шагает.
#   • ПОДСКОК: тело на каждом шаге чуть поднимается (|sin|) — походка живая, игрушечная.
#   • НАКЛОН: в сторону движения тело наклоняется вперёд (чем быстрее, тем сильнее), на поворотах — вбок.
#   • УДАР: руки резко вперёд-вверх (attack), ВСПЫШКА: белая «плёнка» поверх материала (flash).
#   Поворот к направлению движения делает тот, кто нас использует (зомби / герой): мы смотрим в −Z узла.
extends Node3D

const DIR := "res://assets/models/chars/%s.glb"

var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var body: Node3D
var _phase := 0.0          # фаза шага (радианы)
var _lean := 0.0           # текущий наклон вперёд
var _bank := 0.0           # наклон вбок на поворотах
var _attack := 0.0         # 1 → руки вперёд, плавно спадает
var _flash_mat: StandardMaterial3D
var _meshes: Array[MeshInstance3D] = []
var stride := 1.0          # длина шага в метрах (для крупных — больше)
var arm_swing := 0.6       # насколько машут руки (у героя с оружием — меньше)


static func exists(name: String) -> bool:
	return Style.TOY and ResourceLoader.exists(DIR % name)   # ИЗМЕНЕНО 28.12.2026: только в игрушечном стиле


# Создать персонажа ростом height метров.
static func make(name: String, height: float) -> Node3D:
	var c: Node3D = load("res://scripts/td/toy_char.gd").new()
	c.name = "ToyChar"
	var m: Node3D = load(DIR % name).instantiate()
	c.add_child(m)
	c._collect(m)
	var h := 2.0
	var aabb: AABB = c._aabb(m)
	if aabb.size.y > 0.01:
		h = aabb.size.y
	m.scale = Vector3.ONE * (height / h)
	c.stride = height * 0.55
	return c


func _collect(m: Node3D) -> void:
	for n in m.find_children("*", "Node3D", true, false):
		match String(n.name):
			"leg_l", "leg_r": legs.append(n)
			"arm_l", "arm_r": arms.append(n)
			"body": body = n
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # тень — дешёвое пятно (blob_shadow), а не настоящая
	# узлы у glTF: Node3D-сустав с сеткой внутри — или сама сетка с нужным именем; берём то, что есть
	for mi in _meshes:
		var nm := String(mi.name)
		if nm.begins_with("leg") and not legs.has(mi) and not legs.has(mi.get_parent()):
			legs.append(mi)
		elif nm.begins_with("arm") and not arms.has(mi) and not arms.has(mi.get_parent()):
			arms.append(mi)


func _aabb(m: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var rel: Transform3D = m.global_transform.affine_inverse() * (mi as Node3D).global_transform if m.is_inside_tree() else _rel(m, mi)
		var b: AABB = rel * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur and cur != root:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


# Каждый кадр: moved — сколько метров прошёл за кадр, turn — скорость поворота (рад/с), delta — время кадра.
func tick(moved: float, turn: float, delta: float) -> void:
	var speed := moved / maxf(delta, 0.0001)
	_phase += moved / maxf(stride, 0.1) * PI
	var walk := clampf(speed / 1.5, 0.0, 1.0)          # 0 — стоит, 1 — идёт полным шагом
	var s := sin(_phase)
	for i in legs.size():
		legs[i].rotation.x = s * 0.55 * walk * (1.0 if i == 0 else -1.0)
	var reach := _attack * -1.3                        # удар: руки вперёд (−X поворот поднимает руку к −Z)
	for i in arms.size():
		arms[i].rotation.x = -s * arm_swing * walk * (1.0 if i == 0 else -1.0) + reach
	if body:
		body.position.y = absf(s) * 0.05 * walk * stride
	_lean = lerpf(_lean, -0.18 * walk, minf(delta * 6.0, 1.0))   # наклон вперёд (−X: верх к −Z)
	_bank = lerpf(_bank, clampf(-turn * 0.08, -0.25, 0.25), minf(delta * 5.0, 1.0))
	rotation.x = _lean
	rotation.z = _bank
	_attack = maxf(_attack - delta * 3.0, 0.0)


func attack() -> void:
	_attack = 1.0


# Вспышка от попадания: k = 0..1 (белая плёнка поверх всех частей)
func flash(k: float, color: Color = Color.WHITE) -> void:
	if _flash_mat == null:
		if k <= 0.01:
			return
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		for mi in _meshes:
			mi.material_overlay = _flash_mat
	_flash_mat.albedo_color = Color(color.r, color.g, color.b, clampf(k, 0.0, 0.85))


# Оттенок всей модели (например, зелёный «раздутый») — копия материала с цветом
func tint(c: Color) -> void:
	for mi in _meshes:
		var mat := (mi as MeshInstance3D).get_active_material(0)
		if mat is StandardMaterial3D:
			var m2 := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			m2.albedo_color = c
			mi.material_override = m2
