# hero_rig.gd — ИЗМЕНЕНО 26.12.2026, 15:08 (новый файл; Никита: «герои — чтобы колени двигались, руки двигались, кисти»):
#   МОДЕЛЬ ГЕРОЯ СО СКЕЛЕТОМ и её движения.
#
# Как это работает. Модель (assets/models/people/hero_<кто>.glb) — одна «кожа», натянутая на кости (Skeleton3D). Поворачиваем кость —
#   кожа вокруг неё гнётся. Готовых анимаций нет: углы каждой кости считаем здесь по формулам. Зачем формулы, а не запись:
#   шаг сам подстраивается под скорость, герой может бежать боком и пятиться, а отдача накладывается поверх бега.
# Все кости в покое стоят без поворота, поэтому поворот вокруг X на положительный угол = «вперёд» для ноги (герой смотрит в −Z).
extends Node3D

const SCENES := {"sarge": preload("res://assets/models/people/hero_sarge.glb"), "hawk": preload("res://assets/models/people/hero_hawk.glb"),
	"roxy": preload("res://assets/models/people/hero_roxy.glb"), "bigjoe": preload("res://assets/models/people/hero_bigjoe.glb"),
	"doc": preload("res://assets/models/people/hero_doc.glb"), "rex": preload("res://assets/models/people/hero_rex.glb")}
const SCALE := {"bigjoe": 1.42, "roxy": 1.25, "hawk": 1.28, "rex": 1.45}      # обычный человек 1.3: сверху, с высокой камеры, иначе мелко

var _sk: Skeleton3D
var _dog := false
var _phase := 0.0                    # где мы внутри шага: полный круг (TAU) = два шага
var _amt := 0.0                      # насколько размашисто: 0 — стоит, 1 — бежит во всю силу
var _kick := 0.0                     # отдача (у Рекса — бросок пасти): 1 → 0
var _t := 0.0
var _down := 0.0                     # падение: 0 → 1
var _falling := false


func setup(id: String) -> void:
	_dog = id == "rex"
	var m: Node3D = SCENES[id].instantiate()
	m.scale = Vector3.ONE * SCALE.get(id, 1.3)
	add_child(m)
	_sk = m.find_children("*", "Skeleton3D", true, false)[0]


# Повернуть кость: x — вперёд-назад, y — вокруг себя, z — вбок (радианы)
func _rot(bone: String, x: float, y: float = 0.0, z: float = 0.0) -> void:
	var i := _sk.find_bone(bone)
	if i >= 0:
		_sk.set_bone_pose_rotation(i, Quaternion.from_euler(Vector3(x, y, z)))


# Сдвинуть кость от её места в покое
func _move(bone: String, by: Vector3) -> void:
	var i := _sk.find_bone(bone)
	if i >= 0:
		_sk.set_bone_pose_position(i, _sk.get_bone_rest(i).origin + by)


func kick() -> void:
	_kick = 1.0


func fall() -> void:
	_falling = true


# КАЖДЫЙ КАДР. speed — м/с; forward — 1 бежит лицом вперёд, −1 пятится, 0 боком
func tick(delta: float, speed: float, forward: float) -> void:
	_t += delta
	_kick = maxf(_kick - delta * (7.0 if not _dog else 4.0), 0.0)
	_amt = lerpf(_amt, clampf(speed / 5.0, 0.0, 1.15), minf(delta * 10.0, 1.0))
	# фаза растёт от пройденного пути, поэтому ноги не «скользят»; пятится — шаги идут в обратную сторону
	_phase += delta * speed * (2.05 if not _dog else 2.3) * (-1.0 if forward < -0.35 else 1.0)
	if _falling:
		_down = minf(_down + delta * 1.9, 1.0)
	if _dog:
		_tick_dog(forward)
	else:
		_tick_man(forward)


func _tick_man(forward: float) -> void:
	var breath := sin(_t * 2.2)
	var run := signf(forward) * minf(absf(forward), 1.0)
	for s in ["L", "R"]:
		var p := _phase + (0.0 if s == "L" else PI)
		var up := maxf(cos(p), 0.0)                          # нога идёт вперёд — в это время колено согнуто, иначе носок задел бы землю
		var thigh := sin(p) * 0.78 * _amt + 0.12 * _amt
		var knee := -(0.1 + 0.25 * _amt + up * 1.25 * _amt)
		# бежит боком — часть размаха уходит вбок, ноги слегка расходятся
		var side := (1.0 - absf(run)) * _amt * sin(p) * 0.3
		if _falling:                                         # колени подкашиваются
			thigh = lerpf(thigh, 0.9, _down)
			knee = lerpf(knee, -1.7, _down)
		_rot("thigh_" + s, thigh + 0.05, 0.0, side)
		_rot("shin_" + s, knee)
		_rot("foot_" + s, clampf(-(thigh + knee) * 0.55 - 0.15 * _amt * sin(p), -0.6, 0.7))    # ступня старается стоять ровно
	var bob := absf(sin(_phase)) * 0.05 * _amt
	_move("hips", Vector3(0, bob - 0.035 * _amt - 0.03 - _down * 0.62, _down * 0.15))
	_rot("hips", 0.0, sin(_phase) * 0.1 * _amt, cos(_phase) * 0.03 * _amt)
	_rot("spine", -0.1 * _amt * run - _down * 0.4, -sin(_phase) * 0.08 * _amt)
	# грудь держит оружие ровно на цель: доворачиваем её против бёдер
	_rot("chest", 0.05 * _kick - 0.05 * _amt * run + breath * 0.012 - _down * 0.5, -sin(_phase) * 0.05 * _amt)
	_rot("head", 0.06 * _amt * run - breath * 0.01 - _down * 0.4, sin(_phase) * 0.04 * _amt)
	# руки: локти ходят в такт бегу, при выстреле всё уходит назад, а кисти подбрасывает
	var sway := sin(_phase * 2.0) * 0.035 * _amt
	_move("gun", Vector3(0, sway * 0.25, 0.055 * _kick))
	_rot("gun", 0.05 * _kick + sway * 0.4 - _down * 0.9)
	for s in ["L", "R"]:
		_rot("arm_" + s, -0.07 * _kick + sway - _down * 0.4)
		_rot("fore_" + s, 0.06 * _kick - sway * 0.6)
		_rot("hand_" + s, 0.22 * _kick + sway * 0.8)


# РЕКС: рысью. Ноги ходят парами по диагонали (левая передняя с правой задней), хвост виляет, при укусе шея бросается вперёд
func _tick_dog(_forward: float) -> void:
	var bite := sin(_kick * PI)                              # 0 → 1 → 0 за время броска
	for s in ["L", "R"]:
		var p := _phase + (0.0 if s == "L" else PI)
		var up := maxf(cos(p), 0.0)
		_rot("fu_" + s, sin(p) * 0.72 * _amt + _down * 0.9)
		_rot("fl_" + s, -up * 1.15 * _amt - 0.05 - _down * 1.3)
		_rot("fp_" + s, up * 0.6 * _amt)
		var q := p + PI
		var up2 := maxf(cos(q), 0.0)
		_rot("hu_" + s, sin(q) * 0.66 * _amt - _down * 0.8)
		_rot("hl_" + s, -up2 * 0.95 * _amt + _down * 1.0)
		_rot("hp_" + s, up2 * 0.7 * _amt)
	_move("hips", Vector3(0, absf(sin(_phase)) * 0.045 * _amt - _down * 0.38, 0))
	_rot("hips", 0.05 * sin(_phase * 2.0) * _amt)
	_rot("spine", -0.05 * sin(_phase * 2.0) * _amt, 0.0, _down * 0.9)
	_rot("chest", 0.04 * sin(_phase * 2.0) * _amt)
	_rot("neck", -0.12 * _amt - 0.55 * bite + sin(_t * 2.0) * 0.02 - _down * 0.5)
	_rot("head", 0.1 * _amt + 0.4 * bite)
	_rot("jaw", -0.12 - 0.1 * absf(sin(_t * 5.0)) - 0.65 * bite)
	_rot("tail1", 0.25 * _amt, sin(_t * 9.0) * 0.35)
	_rot("tail2", 0.15 * _amt, sin(_t * 9.0 - 0.8) * 0.45)
