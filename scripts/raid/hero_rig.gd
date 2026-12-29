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


# ИЗМЕНЕНО 27.12.2026, 19:40 (ЗАДАНИЕ 10 ChatGPT, Никита утвердил): РЕКС — «ЖИВАЯ КАРТИНКА» из листа sheet_rex_guns.
#   4 нарисованных вида (перед, бок, зад, верх). Каждый кадр выбираем вид по тому, куда Рекс бежит ОТНОСИТЕЛЬНО КАМЕРЫ:
#   к камере — перед, от камеры — зад, вбок — бок (вправо — зеркально). Картинка всегда повёрнута к камере.
#   Движение: подпрыгивает в такт бегу, сплющивается от отдачи («пружинка»), при падении заваливается на бок.
const PropsSheet = preload("res://scripts/td/sheet_props.gd")
const REX_SHEET := "sheet_rex_guns"
const REX_H := 1.15                  # рост картинки, м (как прежняя модель с камеры)
var _views: Array = []               # [перед, бок, бок-зеркало, зад] — видна одна
var _view_root: Node3D


# ИЗМЕНЕНО 27.12.2026, 20:10 (ЗАДАНИЕ 13): так же — все герои. Лист sheet_hero_<кто> (рост в метрах записан в листе),
#   в вылазке фигуры на 30 % меньше настоящих (как и прежние модели) — отсюда × FIG.
const HERO_SHEETS := {"rex": "sheet_rex_guns", "sarge": "sheet_hero_sarge", "roxy": "sheet_hero_roxy",
	"bigjoe": "sheet_hero_bigjoe", "doc": "sheet_hero_doc", "hawk": "sheet_hero_hawk"}
const FIG := 0.72

# ИЗМЕНЕНО 27.12.2026, 23:59 (Никита: «игрок должен ходить во все стороны, а не 4 картинки; с наклоном»):
#   герой — 3D-игрушка (assets/models/chars/hero_<кто>.glb, toy_char.gd). Узел героя сам поворачивается
#   к направлению бега, модель поворачивается вместе с ним — видно с ЛЮБОЙ стороны, без переключения картинок.
#   Ноги шагают по пройденному пути, руки качаются чуть-чуть (в руках оружие), наклон вперёд при разгоне,
#   вбок на поворотах (берём уже посчитанные _lean_f / _lean_s), отдача — короткий кивок назад.
const ToyChar = preload("res://scripts/td/toy_char.gd")
var _tchar: Node3D = null
var _tchar_root: Node3D = null


const CUBE_HEROES := {"sarge": "Сарж", "roxy": "Рокси", "bigjoe": "Большой Джо", "doc": "Док", "hawk": "Ястреб", "rex": "Рекс"}
var _cube: Node3D = null     # ИЗМЕНЕНО 28.12.2026: герой-заглушка (Style.PLACEHOLDER)


func setup(id: String) -> void:
	_dog = id == "rex"
	if Style.PLACEHOLDER:
		# ИЗМЕНЕНО 28.12.2026: герой вылазки — куб с именем (Рекс — длинный низкий куб). Логика стрельбы та же.
		_cube = Style.cube(0.9 if _dog else 1.3, 0.55, Color(0.25, 0.45, 0.7), CUBE_HEROES.get(id, id))
		if _dog:
			_cube.scale = Vector3(1.0, 1.0, 1.8)
		add_child(_cube)
		return
	if ToyChar.exists("hero_" + id):
		var hgt: float = REX_H if _dog else (PropsSheet.SheetB.size_of(HERO_SHEETS[id]).y if PropsSheet.SheetB.has_sheet(HERO_SHEETS.get(id, "")) else 1.8) * FIG
		_tchar_root = Node3D.new()
		add_child(_tchar_root)
		_tchar = ToyChar.make("hero_" + id, hgt)
		_tchar.arm_swing = 0.15                       # в руках оружие — руками почти не машет
		_tchar_root.add_child(_tchar)
		return
	var sheet: String = HERO_SHEETS.get(id, "")
	if sheet != "" and PropsSheet.SheetB.has_sheet(sheet):
		var height: float = REX_H if _dog else PropsSheet.SheetB.size_of(sheet).y * FIG
		_view_root = Node3D.new()
		add_child(_view_root)
		for v in [[0, false], [1, false], [1, true], [2, false]]:
			var q := PropsSheet.view_quad(sheet, v[0], height, v[1])
			q.visible = false
			_view_root.add_child(q)
			_views.append(q)
		_views[0].visible = true
		return
	var m: Node3D = SCENES[id].instantiate()
	m.scale = Vector3.ONE * SCALE.get(id, 1.3) * 0.7   # ИЗМЕНЕНО 26.12.2026, 20:00: фигуры в вылазке на 30 % меньше (raid.gd, FIG)
	add_child(m)
	_sk = m.find_children("*", "Skeleton3D", true, false)[0]
	if _dog:
		_build_dog_guns()


# ИЗМЕНЕНО 27.12.2026, 15:30: «СЕДЛО» РЕКСА — ремни и два пулемётика по бокам спины (стволы смотрят вперёд, к −Z).
#   Сделано кодом из простых форм: короб ствольной коробки, ствол-цилиндр, ремень поперёк спины.
#   При выстреле ствол коротко отъезжает назад (gun_recoil).
var _guns: Array = []                 # [левый ствол, правый ствол]
func _build_dog_guns() -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.22, 0.24, 0.26)
	metal.metallic = 0.6
	metal.roughness = 0.4
	var strap := StandardMaterial3D.new()
	strap.albedo_color = Color(0.45, 0.3, 0.16)
	var belt := MeshInstance3D.new()                    # ремень поперёк спины
	var bm := BoxMesh.new()
	bm.size = Vector3(0.36, 0.05, 0.14)
	belt.mesh = bm
	belt.material_override = strap
	belt.position = Vector3(0, 0.52, 0.02)
	add_child(belt)
	for side in [-1.0, 1.0]:
		var body := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.13, 0.13, 0.34)          # крупно, «игрушечно» — видно с высокой камеры
		body.mesh = b
		body.material_override = metal
		body.position = Vector3(side * 0.19, 0.6, -0.02)
		add_child(body)
		var barrel := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.04
		c.bottom_radius = 0.045
		c.height = 0.4
		barrel.mesh = c
		barrel.material_override = metal
		barrel.rotation.x = PI / 2.0
		barrel.position = Vector3(0, 0.0, -0.25)
		body.add_child(barrel)
		_guns.append(barrel)


func gun_recoil(left: bool) -> void:
	if _cube or _tchar or not _views.is_empty():
		_kick = maxf(_kick, 0.35)                     # ИЗМЕНЕНО 27.12.2026: Рекс-картинка коротко «приседает» от выстрела
		return
	if _guns.size() < 2:
		return
	var g: Node3D = _guns[0 if left else 1]
	g.position.z = -0.17
	g.create_tween().tween_property(g, "position:z", -0.25, 0.1)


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


# ИЗМЕНЕНО 26.12.2026, 21:00 (С8): две новые анимации.
#   searching(true) — герой роется в шкафу: присел, наклонился, руки шарят перед собой. Плавно входит и выходит (_search 0..1).
#   hurt() — получил удар: дёрнулся назад и пригнулся, за 0.4 с возвращается.
var _search := 0.0
var _search_on := false
var _hurt := 0.0
# ИЗМЕНЕНО 26.12.2026, 22:20 (Никита: «должна чувствоваться физика»). Тело реагирует на движение, а не просто качает ногами:
#   _lean_f — наклон от разгона/торможения (разгон — корпус вперёд, резкий стоп — откидывает назад),
#   _lean_s — крен в поворот (как у бегуна на вираже) и запаздывание груди/рук при резком развороте.
var _prev_speed := 0.0
var _prev_yaw := 0.0
var _lean_f := 0.0
var _lean_s := 0.0

func searching(on: bool) -> void:
	_search_on = on


func hurt() -> void:
	_hurt = 1.0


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
	_search = move_toward(_search, 1.0 if _search_on and speed < 0.5 else 0.0, delta * 4.0)
	# ускорение и скорость поворота → плавные наклоны (lerp — пружинит, а не дёргается)
	var acc := (speed - _prev_speed) / maxf(delta, 0.001)
	var yaw_rate := wrapf(global_rotation.y - _prev_yaw, -PI, PI) / maxf(delta, 0.001)
	_prev_speed = speed
	_prev_yaw = global_rotation.y
	_lean_f = lerpf(_lean_f, clampf(acc * 0.05, -0.32, 0.3), minf(delta * 7.0, 1.0))
	_lean_s = lerpf(_lean_s, clampf(yaw_rate * 0.045, -0.28, 0.28) * minf(speed / 3.0, 1.0), minf(delta * 6.0, 1.0))
	_hurt = maxf(_hurt - delta * 2.5, 0.0)
	if _cube:
		# куб шагает (подскок по фазе шага), наклоняется при разгоне и повороте, дёргается от отдачи, падает
		_cube.position.y = absf(sin(_phase)) * 0.1 * minf(_amt, 1.0)
		_cube.rotation.x = -_lean_f + _kick * 0.2 + _hurt * 0.2 - _down * 1.4
		_cube.rotation.z = -_lean_s
		return
	if _tchar:
		_tick_char(delta, speed)
	elif not _views.is_empty():
		_tick_views()
	elif _dog:
		_tick_dog(forward)
	else:
		_tick_man(forward)


# ИЗМЕНЕНО 27.12.2026, 23:59: кадр 3D-героя. moved = speed × delta — тот же путь, что прошёл узел.
func _tick_char(delta: float, speed: float) -> void:
	_tchar.tick(speed * delta, 0.0, delta)
	# наклоны считает tick() выше (_lean_f — разгон/торможение, _lean_s — поворот); добавляем отдачу, боль и падение
	_tchar_root.rotation.x = -_lean_f * 0.8 + _kick * 0.25 + _hurt * 0.15 - _down * 1.4
	_tchar_root.rotation.z = -_lean_s
	_tchar_root.position.y = -_down * 0.1


# Рекс-картинка: какой вид показать и как «пружинить»
func _tick_views() -> void:
	# куда смотрит Рекс в мире: узел героя поворачивает нас (rotation.y), перед модели — −Z
	var a := global_rotation.y
	var f := Vector3(-sin(a), 0, -cos(a))
	var pick := 0                                      # камера смотрит вдоль −Z, значит «к камере» — это +Z
	if f.z > 0.5:
		pick = 0                                       # бежит к камере — видим морду
	elif f.z < -0.5:
		pick = 3                                       # от камеры — видим хвост
	else:
		pick = 1 if f.x < 0.0 else 2                   # бок нарисован «смотрит влево»; вправо — зеркально
	for i in _views.size():
		_views[i].visible = i == pick
	# пружинка: прыжок в такт шагу, сплющивание от отдачи, завал при падении
	var hop := absf(sin(_phase)) * 0.09 * _amt
	var squash := 1.0 - 0.12 * _kick - 0.1 * _hurt
	_view_root.position.y = hop - _down * 0.3
	_view_root.scale = Vector3(1.0 + (1.0 - squash) * 0.6, squash * (1.0 - _down * 0.45), 1.0)
	_view_root.global_rotation = Vector3(0, 0, 0)       # не крутимся вместе с героем — картинка сама смотрит в камеру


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
	# ПЕРЕНОС ВЕСА: бёдра уходят вбок, на опорную ногу, и проседают в момент, когда нога ставится (удар о землю).
	#   cos(2·фаза) даёт два «приседания» за шаг — по одному на каждую ногу.
	var bob := absf(sin(_phase)) * 0.05 * _amt
	var impact := maxf(-cos(_phase * 2.0), 0.0) * 0.025 * _amt
	var shift := sin(_phase) * 0.035 * _amt
	_move("hips", Vector3(shift, bob - impact - 0.035 * _amt - 0.03 - _down * 0.62 + breath * 0.004, _down * 0.15))
	_rot("hips", 0.0, sin(_phase) * 0.1 * _amt, cos(_phase) * 0.045 * _amt - _lean_s * 0.5)
	# корпус: разгон — вперёд, торможение — назад; на вираже — в сторону поворота
	_rot("spine", -0.1 * _amt * run - _lean_f * 0.9 - _down * 0.4, -sin(_phase) * 0.08 * _amt, -_lean_s * 0.35)
	# грудь держит оружие ровно на цель: доворачиваем её против бёдер; при резком повороте чуть отстаёт (инерция)
	_rot("chest", 0.05 * _kick - 0.05 * _amt * run - _lean_f * 0.4 + breath * 0.012 - _down * 0.5, -sin(_phase) * 0.05 * _amt - _lean_s * 0.5)
	_rot("head", 0.06 * _amt * run - breath * 0.01 - _down * 0.4, sin(_phase) * 0.04 * _amt)
	# руки: локти ходят в такт бегу, при выстреле всё уходит назад, а кисти подбрасывает
	var sway := sin(_phase * 2.0) * 0.035 * _amt
	_move("gun", Vector3(0, sway * 0.25 + 0.02 * _kick, 0.08 * _kick))   # отдача: ствол уходит назад и вверх
	_rot("gun", 0.05 * _kick + sway * 0.4 - _down * 0.9)
	for s in ["L", "R"]:
		_rot("arm_" + s, -0.12 * _kick + sway + _lean_f * 0.3 - _down * 0.4)   # отдача сильнее толкает руки назад; на разгоне руки отстают
		_rot("fore_" + s, 0.06 * _kick - sway * 0.6)
		_rot("hand_" + s, 0.22 * _kick + sway * 0.8)
	if _search > 0.01 or _hurt > 0.01:
		_pose_extra(sway)


# ОБЫСК и РАНА поверх обычной позы. Знаки: у бедра «+» — вперёд, у спины/груди «−» — наклон вперёд (как при беге).
func _pose_extra(_sway: float) -> void:
	var k := _search
	var h := sin(_hurt * PI) if _hurt > 0.0 else 0.0     # 0 → 1 → 0: резкий рывок и возврат
	var dig := sin(_t * 9.0)                              # руки по очереди шарят по полкам
	for s in ["L", "R"]:
		if k > 0.01:                                      # ноги трогаем только при обыске: рана на бегу не должна ломать шаг
			_rot("thigh_" + s, 0.75 * k + 0.2 * h)
			_rot("shin_" + s, -1.25 * k - 0.35 * h)
			_rot("foot_" + s, 0.45 * k)
		var side := 1.0 if s == "L" else -1.0
		_rot("arm_" + s, 0.55 * k + 0.25 * k * dig * side - 0.5 * h)
		_rot("fore_" + s, -0.35 * k + 0.2 * k * dig * side + 0.4 * h)
		_rot("hand_" + s, 0.3 * k * dig * side)
	if k > 0.01:
		_move("hips", Vector3(0, -0.32 * k - 0.06 * h, 0.05 * k + 0.08 * h))
	_rot("spine", -0.38 * k + 0.32 * h)
	_rot("chest", -0.22 * k + 0.25 * h, 0.12 * k * dig)
	_rot("head", -0.4 * k + 0.35 * h, 0.2 * k * sin(_t * 2.3))
	_rot("gun", -0.7 * k - 0.4 * h)                       # оружие опущено, пока роется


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
	if _search > 0.01:                                   # Рекс «ищет»: нос к полу, принюхивается, хвост виляет быстрее
		_rot("neck", -0.7 * _search + sin(_t * 11.0) * 0.08 * _search)
		_rot("head", -0.3 * _search)
		_rot("tail1", 0.35, sin(_t * 14.0) * 0.5)
	if _hurt > 0.01:                                     # ранен: отскок назад, голова вверх
		var hd := sin(_hurt * PI)
		_move("hips", Vector3(0, -0.06 * hd, 0.08 * hd))
		_rot("neck", 0.35 * hd)
