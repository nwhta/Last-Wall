# bld_fx.gd — ИЗМЕНЕНО 29.12.2026, 17:30 (новый файл; Никита: «на электростанции молния прыгает между этими…»).
# ЭФФЕКТЫ ЗДАНИЙ, которые не нарисованы на листе, а делает игра:
#   "arc"    — молния между двумя точками a и b (катушки электростанции): короткие вспышки из ломаной;
#   "blink"  — огоньки в точках points мигают по очереди (огни площадки) или все вместе (огонёк радиовышки);
#   "sparks" — искры сварки: время от времени вылетает горсть ярких точек и гаснет.
# Всё рисуется маленькими коробочками без теней и без света (OmniLight на телефоне дорогой).
extends Node3D

var kind := "arc"
var a := Vector3.ZERO           # arc: начало и конец (в координатах этого узла)
var b := Vector3.ZERO
var points: Array = []          # blink: где огоньки
var color := Color(0.6, 0.85, 1.0)
var chase := false              # blink: бегущий огонёк по кругу (true) или все вместе (false)
var size := 0.12                # размер огонька / толщина молнии

var _parts: Array = []          # MeshInstance3D: отрезки молнии, огоньки или искры
var _vel: Array = []            # sparks: скорости искр
var _t := 0.0
var _next := 0.0
var _show := 0.0
var _mat: StandardMaterial3D

const ARC_SEGS := 9
const SPARKS := 10


func _ready() -> void:
	_setup.call_deferred()        # свойства (points, a, b…) задают сразу после add_child — ждём конца кадра


func _setup() -> void:
	# светящийся материал: не освещается (UNSHADED), поэтому виден и в тени, и ночью
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = color
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if kind == "flame":
		_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD   # огонь светится: складываем цвет с фоном
		_mat.albedo_color.a = 0.85
	var n: int = {"arc": ARC_SEGS, "blink": points.size(), "sparks": SPARKS, "flame": 6}[kind]
	for i in n:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * size
		mi.mesh = bm
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = kind == "blink" or kind == "flame"
		if kind == "blink":
			mi.position = points[i]
		add_child(mi)
		_parts.append(mi)
		_vel.append(Vector3.ZERO)
	_next = randf_range(0.3, 1.5)


func _process(delta: float) -> void:
	if _mat == null or not is_visible_in_tree():
		return
	_t += delta
	match kind:
		"arc": _arc(delta)
		"blink": _blink()
		"sparks": _sparks(delta)
		"flame": _flame()


# МОЛНИЯ. Разряд длится 0.07 с; за серию — 2–4 разряда подряд (каждый раз новая ломаная), потом пауза 0.6–2.5 с.
func _arc(delta: float) -> void:
	if _show > 0.0:
		_show -= delta
		if _show <= 0.0:
			for mi in _parts:
				mi.visible = false
	_next -= delta
	if _next > 0.0:
		return
	_next = randf_range(0.05, 0.12) if randf() < 0.7 else randf_range(0.6, 2.5)
	_show = 0.07
	var prev := a
	for k in ARC_SEGS:
		var t := float(k + 1) / ARC_SEGS
		var jit := 0.35 * sin(PI * t)                 # посередине молния «гуляет» сильнее, у шаров — точно в них
		var p := a.lerp(b, t) + (Vector3(randf_range(-jit, jit), randf_range(-jit, jit), randf_range(-jit, jit)) if k < ARC_SEGS - 1 else Vector3.ZERO)
		var mi: MeshInstance3D = _parts[k]
		var mid := (prev + p) * 0.5
		var length := prev.distance_to(p)
		mi.position = mid
		mi.scale = Vector3.ONE
		if length > 0.001:                            # коробочка повёрнута от prev к p…
			mi.look_at(global_transform * p, Vector3.UP if absf((p - prev).normalized().y) < 0.95 else Vector3.RIGHT)
		mi.scale = Vector3(1.0, 1.0, length / size)   # …и вытянута вдоль своей оси Z на длину отрезка
		mi.visible = true
		prev = p


# ОГОНЬКИ. chase — горит один (и соседний вполсилы), бег по кругу 1 круг за 1.6 с; иначе — все мигают раз в 1.2 с.
func _blink() -> void:
	var n := _parts.size()
	for i in n:
		var on: bool
		if chase:
			on = i == int(_t * n / 1.6) % n
		else:
			on = fmod(_t, 1.2) < 0.25
		(_parts[i] as MeshInstance3D).visible = on


# ОГОНЬ ФАКЕЛА (ИЗМЕНЕНО 20:00). 6 «языков» друг над другом: снизу крупные и жёлтые, вверху мелкие;
#   каждый кадр чуть меняют размер и смещаются — пламя «дышит» и колышется.
func _flame() -> void:
	for i in _parts.size():
		var k := float(i) / _parts.size()
		var mi: MeshInstance3D = _parts[i]
		var s := (1.2 - k) * randf_range(0.7, 1.2)
		mi.scale = Vector3(s, s * 1.8, s) * 0.7
		mi.rotation = Vector3(randf() * 0.6, randf() * TAU, randf() * 0.6)
		mi.position = Vector3(randf_range(-0.4, 0.4) * size * k, k * size * 2.6, randf_range(-0.4, 0.4) * size * k)


# ИСКРЫ. Раз в 0.5–2 с — вспышка: искры разлетаются с силой тяжести и гаснут за 0.5 с.
func _sparks(delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_next = randf_range(0.5, 2.0)
		_show = 0.5
		for i in SPARKS:
			_parts[i].position = Vector3.ZERO
			_vel[i] = Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 2.5), randf_range(-1.5, 1.5))
			_parts[i].visible = true
	if _show > 0.0:
		_show -= delta
		_mat.albedo_color.a = clampf(_show / 0.5, 0.0, 1.0)
		for i in SPARKS:
			_vel[i].y -= 6.0 * delta
			_parts[i].position += _vel[i] * delta
		if _show <= 0.0:
			for mi in _parts:
				mi.visible = false
