# sheet_building.gd — ИЗМЕНЕНО 27.12.2026, 17:30 (новый файл; ЗАДАНИЕ 11 ChatGPT — здания в игрушечном стиле).
#
# ЗДАНИЕ ИЗ КАРТИНОК. ChatGPT нарисовал каждое здание с 4 сторон (перед, бок, зад, верх) в одном масштабе: 1 м = 40 px.
#   tools/pack_sheets.py вырезал эти 4 вида в маленький атлас и записал размеры в sheets.json.
#   Здесь из атласа собираем «коробку» из 5 плоскостей:
#     • 4 стены — каждая высотой своей картинки; прозрачное (небо над крышей, просветы антенн) вырезается
#       (alpha scissor), поэтому трубы, флаги и антенны торчат силуэтом, а не квадратом;
#     • крышу (вид сверху) кладём на высоту «тела» здания (body) — там, где кончаются сплошные стены.
#   Всё здание = ОДНА сетка и ОДИН материал → одна команда рисования (на телефоне это важно).
#
# Как «смотрит» модель: перед — в −Z (так же, как старые модели .glb), поэтому castle.gd поворачивает её тем же кодом.
extends RefCounted

const DIMS_PATH := "res://assets/models/sheets/sheets.json"
static var _dims := {}               # читаем sheets.json один раз на всю игру
static var _mats := {}               # материал на каждый лист — общий для повторных построек


# Есть ли нарисованный лист для этого имени (например "bld_farm_2")
static func has_sheet(sheet: String) -> bool:
	if not Style.TOY:          # ИЗМЕНЕНО 28.12.2026: реалистичный стиль — картинок-листов нет
		return false
	_load_dims()
	return _dims.has(sheet)


# Размер здания в метрах: Vector3(ширина, высота, глубина) — нужен для тени и для работников фермы
static func size_of(sheet: String) -> Vector3:
	_load_dims()
	var d: Dictionary = _dims.get(sheet, {})
	if d.is_empty():
		return Vector3(5, 3, 5)
	return Vector3(d.w, d.h[0], d.d)


static func _load_dims() -> void:
	if not _dims.is_empty():
		return
	var f := FileAccess.open(DIMS_PATH, FileAccess.READ)
	if f:
		_dims = JSON.parse_string(f.get_as_text())


# ИЗМЕНЕНО 27.12.2026, 23:20 (Никита: «картинки — чтобы из них были МОДЕЛИ»): если для листа уже есть настоящая
#   3D-модель (assets/models/toy/<лист>.glb, её делает tools/sheet2model.py), ставим МОДЕЛЬ. Плоская «коробка
#   из картинок» ниже осталась только запасным вариантом — на случай, если модели ещё нет.
const MODEL_DIR := "res://assets/models/toy/%s.glb"
static var _tinted := {}

# ИЗМЕНЕНО 28.12.2026: размер модели (ширина X, высота Y, глубина Z) прямо из её сетки — у новых листов
#   задания 14 нет записи в sheets.json. Считаем один раз и запоминаем.
static var _sizes := {}

static func model_size(sheet: String) -> Vector3:
	if _sizes.has(sheet):
		return _sizes[sheet]
	var box := AABB()
	var first := true
	var scene: Node3D = load(MODEL_DIR % sheet).instantiate()
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	scene.free()
	_sizes[sheet] = box.size
	return box.size


static func has_model(sheet: String) -> bool:
	return Style.TOY and ResourceLoader.exists(MODEL_DIR % sheet)   # ИЗМЕНЕНО 28.12.2026: только в игрушечном стиле


static func model(sheet: String, tint: Color = Color.WHITE) -> Node3D:
	var m: Node3D = load(MODEL_DIR % sheet).instantiate()
	m.name = "Model_" + sheet
	if tint != Color.WHITE:                                      # оттенок: копия материала на (лист, цвет) — общая
		var key := "%s_%s" % [sheet, tint.to_html()]
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var inst := mi as MeshInstance3D
			if not _tinted.has(key):
				var mat := inst.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
				mat.albedo_color = tint
				_tinted[key] = mat
			inst.material_override = _tinted[key]
	return m


# Собрать здание. tint — оттенок (например, бурый для потоптанной фермы); WHITE — как нарисовано.
static func make(sheet: String, tint: Color = Color.WHITE) -> Node3D:
	if has_model(sheet):
		return model(sheet, tint)
	_load_dims()
	var d: Dictionary = _dims[sheet]
	var w: float = d.w
	var depth: float = d.d
	var hf: float = d.h[0]
	var hs: float = d.h[1]
	var hb: float = d.h[2]
	var body: float = d.body
	var r: Array = d.rects                    # [перед, бок, зад, верх], каждый [x, y, ш, в] в долях атласа
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := -w / 2.0
	var x1 := w / 2.0
	var z0 := -depth / 2.0
	var z1 := depth / 2.0
	# Каждая стена — 4 угла: [левый-низ, правый-низ, правый-верх, левый-верх] ГЛАЗАМИ того, кто смотрит на эту стену.
	# ПЕРЕД (−Z). Смотрящий стоит в −Z лицом к +Z: слева у него +X.
	_quad(st, [Vector3(x1, 0, z0), Vector3(x0, 0, z0), Vector3(x0, hf, z0), Vector3(x1, hf, z0)], r[0], Vector3(0, 0, -1))
	# ЗАД (+Z): слева −X
	_quad(st, [Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(x1, hb, z1), Vector3(x0, hb, z1)], r[2], Vector3(0, 0, 1))
	# БОКА (±X): картинка бока одна — на правом боку она как нарисована, на левом — зеркально (перед здания у края картинки)
	_quad(st, [Vector3(x1, 0, z1), Vector3(x1, 0, z0), Vector3(x1, hs, z0), Vector3(x1, hs, z1)], r[1], Vector3(1, 0, 0))
	_quad(st, [Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3(x0, hs, z1), Vector3(x0, hs, z0)], r[1], Vector3(-1, 0, 0))
	# КРЫША (вид сверху): низ картинки — перед здания (−Z), правый край — −X (как у переднего вида)
	_quad(st, [Vector3(x1, body, z0), Vector3(x0, body, z0), Vector3(x0, body, z1), Vector3(x1, body, z1)], r[3], Vector3(0, 1, 0))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _material(sheet, tint)
	mi.name = "Sheet_" + sheet
	return mi


# Плоскость из 2 треугольников. c — 4 угла (лев-низ, прав-низ, прав-верх, лев-верх), rect — кусок атласа, n — нормаль
static func _quad(st: SurfaceTool, c: Array, rect: Array, n: Vector3) -> void:
	var u0: float = rect[0]
	var v0: float = rect[1]
	var u1: float = rect[0] + rect[2]
	var v1: float = rect[1] + rect[3]
	var uv := [Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0)]   # у картинки верх — v0
	for i in [0, 2, 1, 0, 3, 2]:               # порядок обхода — лицевая сторона смотрит по нормали
		st.set_normal(n)
		st.set_uv(uv[i])
		st.add_vertex(c[i])


static func _material(sheet: String, tint: Color) -> StandardMaterial3D:
	var key := "%s_%s" % [sheet, tint.to_html()]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/models/sheets/%s.png" % sheet)
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR   # прозрачное вырезаем: силуэт, а не квадрат
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED                    # видно и изнутри (если камера заглянет сбоку)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 1.0
	m.metallic_specular = 0.1                                    # картинка уже раскрашена — блики не нужны
	_mats[key] = m
	return m



# ИЗМЕНЕНО 28.12.2026 (задание 14, Никита: «танк, вертолёт, грузовик, вышки — тоже модели»): ПЕРЕОДЕТЬ старую модель.
#   У старых машин внутри есть «узлы поведения»: башня танка (Turret) крутится, винт вертолёта (Rotor) вертится,
#   прожектор вышки (SearchHead) светит и поворачивается. Код базы двигает именно эти узлы — ломать их нельзя.
#   Поэтому: 1) меряем старую модель (рамка AABB); 2) у старых сеток убираем геометрию (узлы остаются и двигаются);
#   3) ставим игрушечную модель того же размера (по длине) на то же место.
#   keep — имена узлов, чьи сетки оставить (например, прожектор). head_to — куда пересадить голову двухчастной
#   модели (башню танка — на старый узел Turret, чтобы она крутилась, как раньше).
static func reskin(node: Node3D, sheet: String, keep: Array = [], head_to: Node3D = null) -> Node3D:
	if not has_model(sheet):
		return null
	var box := AABB()
	var first := true
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		if m3.mesh == null:
			continue
		var rel: Transform3D = _rel(node, m3)
		var b: AABB = rel * m3.get_aabb()
		box = b if first else box.merge(b)
		first = false
		var kept := false
		for k in keep:
			if String(m3.name).begins_with(k) or (m3.get_parent() and String(m3.get_parent().name).begins_with(k)):
				kept = true
		if not kept:
			m3.mesh = null
	var toy := model(sheet)
	var real := model_size(sheet)
	var turn := box.size.x > box.size.z * 1.3 and real.z > real.x   # старая длинная по X, а игрушка по Z — повернуть
	var rx: float = real.z if turn else real.x
	var rz: float = real.x if turn else real.z
	# ВПИСАТЬ в старую рамку: берём меньший множитель по трём осям — у ChatGPT пропорции «игрушечные»
	#   (танк короткий и высокий), и если тянуть по длине, игрушка выйдет великаном и залезет на соседей.
	var k := minf(minf(box.size.x / maxf(rx, 0.01), box.size.z / maxf(rz, 0.01)), box.size.y / maxf(real.y, 0.01) * 1.2)
	toy.scale = Vector3.ONE * k
	toy.position = Vector3(box.get_center().x, box.position.y, box.get_center().z)
	if turn:
		toy.rotation.y = PI / 2.0
	node.add_child(toy)
	if head_to:
		var head := toy.find_child("head", true, false) as Node3D
		if head:
			head.reparent(head_to, true)
	return toy


static func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur and cur != root:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


# Винт вертолёта: плоский круг с картинкой ChatGPT (вид сверху), диаметр d. Вешается на старый узел Rotor — он и крутится.
static func rotor_disc(d: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(d, d)
	q.orientation = PlaneMesh.FACE_Y
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/models/toy/heli_rotor.png")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi



# ИЗМЕНЕНО 28.12.2026 (задание 15): РЕАЛИСТИЧНЫЕ модели из листов ChatGPT (assets/models/real/<имя>.glb,
#   собирает tools/build_models.py). Работают в реалистичном стиле. size — нужный размер:
#   by_height = false → самая длинная сторона основания (X или Z) = size метров; true → высота = size.
const REAL_DIR := "res://assets/models/real/%s.glb"

static func has_real(name: String) -> bool:
	return ResourceLoader.exists(REAL_DIR % name)


static func real(name: String, size: float, by_height: bool = false) -> Node3D:
	var m: Node3D = load(REAL_DIR % name).instantiate()
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = _rel(m, mi) * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	var cur: float = box.size.y if by_height else maxf(box.size.x, box.size.z)
	m.scale = Vector3.ONE * (size / maxf(cur, 0.01))
	return m
