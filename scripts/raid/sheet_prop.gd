# sheet_prop.gd — ИЗМЕНЕНО 26.12.2026, 20:20, НОВЫЙ ФАЙЛ (Никита: «модели бочек, ящиков, станков и мебели — по листам ChatGPT»).
# Модель ПО ЛИСТУ: короб нужных размеров, на стороны которого наклеены виды с листа ChatGPT (спереди, сбоку, сверху).
#   Картинки заранее вырезаны с листов и сложены в одну текстуру assets/models/sheet/<id>.png (1536 × 1024):
#     верхний ряд — ЗАКРЫТО: спереди | сбоку | сверху;   нижний ряд — ОТКРЫТО (обысканный шкаф): спереди | сбоку | сверху.
#   Серый фон листа вырезан в прозрачность, поэтому у стеллажа видны просветы между полками, а у тележки — колёса.
# Почему так, а не лепить каждую полку: 14 предметов по листам за один заход, модель совпадает с рисунком один в один,
#   и это дёшево для телефона — у каждого предмета одна текстура и 5 граней (дно не видно).
# open(node) — показать «обысканный» вид: просто сдвигаем текстуру на нижний ряд (uv1_offset), модель та же.
extends RefCounted

# высота/ширина вида спереди и глубина/высота вида сбоку — посчитаны по листам, чтобы пропорции были как на рисунке
const ASPECT := {"barrel_acid": [1.614, 0.627], "barrel_fuel": [1.656, 0.593], "crate_metal": [0.418, 1.022], "crate_wood": [0.944, 0.882],
	"lathe": [0.797, 0.461], "press": [1.465, 0.487], "bookshelf": [1.998, 0.186], "crate_loot": [0.35, 0.626], "desk": [0.737, 0.297],
	"locker": [1.037, 0.288], "medcabinet": [1.58, 0.274], "safe": [1.436, 0.566], "shelf_metal": [1.299, 0.244], "toolbox": [1.312, 0.375]}

static var _mats := {}               # одна текстура и материал на вид предмета — общие для всех копий

# ИЗМЕНЕНО 28.12.2026 (задание 14, Никита: «везде модели»): мебель вылазок — настоящие 3D-модели raid_*.glb
#   (tools/modelkit собирает их из листов ChatGPT с рельефом). Короб из картинок ниже — только запасной вариант.
const SheetB = preload("res://scripts/castle/sheet_building.gd")
const TOY := {"crate_wood": "raid_crate_wood", "crate_metal": "raid_crate_metal", "lathe": "raid_machine_lathe",
	"press": "raid_machine_press", "bookshelf": "raid_bookshelf", "crate_loot": "raid_crate_wood", "desk": "raid_desk",
	"locker": "raid_locker", "medcabinet": "raid_medcabinet", "safe": "raid_safe", "shelf_metal": "raid_shelf",
	"toolbox": "raid_toolbox", "barrel_acid": "raid_barrel_toxic", "barrel_fuel": "raid_barrel"}
static var _dark_mat: StandardMaterial3D


# ИЗМЕНЕНО 28.12.2026, 22:40 (Никита: «по картинкам — модели»): в реалистичном стиле — настоящие модели rprop_<id>.glb
#   (tools/raid_sheets.py + build_models.py собирают их из тех же видов, что раньше клеились на короб).
const REAL_DIR := "res://assets/models/real/rprop_%s.glb"

static func real(id: String) -> bool:
	return not Style.TOY and ResourceLoader.exists(REAL_DIR % id)


static func _real_size(id: String) -> Vector3:
	var m: Node3D = load(REAL_DIR % id).instantiate()
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	m.free()
	return box.size


static func toy(id: String) -> String:
	var t: String = TOY.get(id, "")
	return t if t != "" and SheetB.has_model(t) else ""


static func has(id: String) -> bool:
	return real(id) or toy(id) != "" or ResourceLoader.exists("res://assets/models/sheet/%s.png" % id)


# Модель вписываем в size (ширина и высота — по меньшему множителю, пропорции модели не ломаем).
#   Лицо модели смотрит в −Z, а мебель в комнате — в +Z (к игроку): поворачиваем на 180°.
static func toy_node(id: String, size: Vector3) -> Node3D:
	var t := toy(id)
	var real := SheetB.model_size(t)
	var k := minf(size.x / maxf(real.x, 0.01), size.y / maxf(real.y, 0.01))
	var holder := Node3D.new()
	var m := SheetB.model(t)
	m.scale = Vector3.ONE * k
	m.rotation.y = PI
	holder.add_child(m)
	return holder


# ИЗМЕНЕНО 28.12.2026, 22:40: настоящая модель, вписанная в size по меньшему множителю (пропорции не ломаем);
#   лицо модели в −Z, мебель в комнате смотрит в +Z (к игроку) — поворот на 180°, как у toy_node.
static func real_node(id: String, size: Vector3) -> Node3D:
	var rs := _real_size(id)
	var k := minf(size.x / maxf(rs.x, 0.01), size.y / maxf(rs.y, 0.01))
	var holder := Node3D.new()
	var m: Node3D = load(REAL_DIR % id).instantiate()
	m.scale = Vector3.ONE * k
	m.rotation.y = PI
	holder.add_child(m)
	return holder


# Размер по пропорциям листа: ширина w, высота — как на рисунке (не выше max_h), глубина — по виду сбоку.
static func size_for(id: String, w: float, max_h: float = 2.2) -> Vector3:
	if real(id) or toy(id) != "":                         # у модели пропорции настоящие — из её сетки
		var real := _real_size(id) if real(id) else SheetB.model_size(toy(id))
		var hh: float = minf(w * real.y / maxf(real.x, 0.01), max_h)
		return Vector3(hh * real.x / maxf(real.y, 0.01), hh, clampf(hh * real.z / maxf(real.y, 0.01), 0.35, 0.95))
	var a: Array = ASPECT.get(id, [1.0, 1.0])
	var h: float = minf(w * a[0], max_h)
	return Vector3(w, h, clampf(h * a[1], 0.35, 0.95))


static func material(id: String) -> StandardMaterial3D:
	if _mats.has(id):
		return _mats[id]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/models/sheet/%s.png" % id)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED            # сквозь просветы видна задняя сторона
	m.roughness = 0.9
	_mats[id] = m
	return m


# КОРОБ: size — ширина, высота, глубина. Низ стоит на полу (y = 0), лицо смотрит в +Z (в комнату).
static func box(id: String, size: Vector3) -> Node3D:
	if real(id):
		return real_node(id, size)   # ИЗМЕНЕНО 28.12.2026, 22:40: настоящая модель вместо короба с картинками
	if toy(id) != "":
		return toy_node(id, size)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := size.x / 2.0
	var hz := size.z / 2.0
	var h := size.y
	# грань: 4 угла (по часовой, если смотреть снаружи) и клетка текстуры (столбец 0..2 верхнего ряда)
	_quad(st, [Vector3(-hx, h, hz), Vector3(hx, h, hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)], 0, false)     # спереди
	_quad(st, [Vector3(hx, h, -hz), Vector3(-hx, h, -hz), Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz)], 0, true)  # сзади (тот же вид)
	_quad(st, [Vector3(hx, h, hz), Vector3(hx, h, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz)], 1, false)     # справа
	_quad(st, [Vector3(-hx, h, -hz), Vector3(-hx, h, hz), Vector3(-hx, 0, hz), Vector3(-hx, 0, -hz)], 1, true)  # слева
	_quad(st, [Vector3(-hx, h, -hz), Vector3(hx, h, -hz), Vector3(hx, h, hz), Vector3(-hx, h, hz)], 2, false)    # сверху
	st.generate_normals()
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.material_override = material(id).duplicate()        # своя копия: у каждого шкафа «открыто» включается отдельно
	return n


# БОЧКА: цилиндр. Бок — два вида с листа (спереди и с другой стороны) по половине окружности, крышка — вид сверху.
static func barrel(id: String, r: float, h: float) -> Node3D:
	if toy(id) != "":
		return toy_node(id, Vector3(r * 2.4, h, r * 2.4))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 16
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var cell := 0 if i < seg / 2 else 1               # половина окружности — вид спереди, вторая — вид сбоку
		var u0 := float(i % (seg / 2)) / (seg / 2)
		var u1 := float(i % (seg / 2) + 1) / (seg / 2)
		var p := [Vector3(sin(a0) * r, h, cos(a0) * r), Vector3(sin(a1) * r, h, cos(a1) * r), Vector3(sin(a1) * r, 0, cos(a1) * r), Vector3(sin(a0) * r, 0, cos(a0) * r)]
		var uv := [_uv(cell, u0, 0.0), _uv(cell, u1, 0.0), _uv(cell, u1, 1.0), _uv(cell, u0, 1.0)]
		_tri(st, p, uv)
	for i in seg:                                         # крышка: веер треугольников, текстура — круг из вида сверху
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		st.set_uv(_uv(2, 0.5, 0.5))
		st.add_vertex(Vector3(0, h, 0))
		st.set_uv(_uv(2, 0.5 + sin(a1) * 0.5, 0.5 - cos(a1) * 0.5))
		st.add_vertex(Vector3(sin(a1) * r, h, cos(a1) * r))
		st.set_uv(_uv(2, 0.5 + sin(a0) * 0.5, 0.5 - cos(a0) * 0.5))
		st.add_vertex(Vector3(sin(a0) * r, h, cos(a0) * r))
	st.generate_normals()
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.material_override = material(id)
	return n


# ОБЫСКАН: сдвигаем текстуру на нижний ряд листа — там рисунок открытого шкафа (дверцы распахнуты, полки пустые)
static func open(n: Node3D) -> void:
	if not n is MeshInstance3D:
		# 3D-модель: «обыскано» — лёгкая тёмная плёнка (как будто дверцы приоткрыты и внутри пусто)
		if _dark_mat == null:
			_dark_mat = StandardMaterial3D.new()
			_dark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_dark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_dark_mat.albedo_color = Color(0, 0, 0, 0.35)
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = _dark_mat
		return
	var m := n.material_override as StandardMaterial3D
	if m:
		m.uv1_offset = Vector3(0, 0.5, 0)


# Точка в клетке текстуры: cell — столбец (0 спереди, 1 сбоку, 2 сверху), u/v — 0..1 внутри клетки, верхний ряд
static func _uv(cell: int, u: float, v: float) -> Vector2:
	return Vector2((cell + u) / 3.0, v * 0.5)


static func _quad(st: SurfaceTool, p: Array, cell: int, mirror: bool) -> void:
	var us := [1.0, 0.0] if mirror else [0.0, 1.0]
	_tri(st, p, [_uv(cell, us[0], 0.0), _uv(cell, us[1], 0.0), _uv(cell, us[1], 1.0), _uv(cell, us[0], 1.0)])


# два треугольника из четырёх углов
static func _tri(st: SurfaceTool, p: Array, uv: Array) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[k])
		st.add_vertex(p[k])
