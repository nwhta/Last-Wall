# tex_lib.gd — ИЗМЕНЕНО (21.12.2026, 22:16, новый файл): ТЕКСТУРЫ ОТ CHATGPT — общий помощник.
#
# Все текстуры ChatGPT бесшовные, 1024×1024, и в заметках сказано, сколько метров покрывает одна
# картинка (тайл). Материал делаем «triplanar по мировым координатам»: текстура проецируется сверху,
# сбоку и спереди по координатам мира, поэтому:
#   - не нужны UV-развёртки у наших простых фигур;
#   - на повёрнутых и кривых деталях камни/доски одного размера, без растяжек;
#   - соседние детали стыкуются без шва (у них общие мировые координаты).
# uv1_scale = 1 / размер тайла в метрах: тайл 4 м → 0.25 (одна картинка на 4 метра).
extends RefCounted

const TEX := {
	"courtyard": preload("res://assets/textures/gpt_courtyard_ground.png"),   # 4 м
	"dirt_path": preload("res://assets/textures/gpt_dirt_path.png"),          # 2 м
	"mud_road": preload("res://assets/textures/gpt_mud_road.png"),            # 4 м
	"meadow": preload("res://assets/textures/gpt_grass_meadow.png"),          # 4 м
	"wheat": preload("res://assets/textures/gpt_field_wheat.png"),            # 4 м
	"plowed": preload("res://assets/textures/gpt_field_plowed.png"),          # 4 м
	"planks": preload("res://assets/textures/gpt_wood_planks.png"),           # 2 м
	"slate": preload("res://assets/textures/gpt_roof_slate.png"),             # 2 м
	"copper": preload("res://assets/textures/gpt_roof_copper.png"),           # 2 м
	"brass": preload("res://assets/textures/gpt_brass_plate.png"),            # 1 м (ИЗМЕНЕНО 22:27)
	"iron": preload("res://assets/textures/gpt_iron_black.png"),              # 1 м
	"cloth_red": preload("res://assets/textures/gpt_cloth_stripes_red.png"),  # 1 м
	"cloth_navy": preload("res://assets/textures/gpt_cloth_stripes_navy.png"),
	"cloth_mustard": preload("res://assets/textures/gpt_cloth_stripes_mustard.png"),
}
# ИЗМЕНЕНО (22:27): ПОЛОСЫ-ДОРОЖКИ и ПЯТНА (с прозрачными краями) — кладутся НЕ triplanar, а по UV:
# полоса «тянется» вдоль линии дорожки (см. ribbon), пятно — квадрат на земле (см. decal).
const ALPHA_TEX := {
	"path_dirt": preload("res://assets/textures/gpt_path_strip_dirt.png"),          # 4 м вдоль × 1.5 м поперёк
	"path_flagstone": preload("res://assets/textures/gpt_path_strip_flagstone.png"),# 4 × 1.5 м
	"path_mud_road": preload("res://assets/textures/gpt_path_strip_mud_road.png"),  # 4 × 2.5 м
	"crossing": preload("res://assets/textures/gpt_path_crossing.png"),             # 3 × 3 м
	"puddle_1": preload("res://assets/textures/gpt_decal_puddle_1.png"),
	"puddle_2": preload("res://assets/textures/gpt_decal_puddle_2.png"),
	"puddle_3": preload("res://assets/textures/gpt_decal_puddle_3.png"),
	"mud_splat": preload("res://assets/textures/gpt_decal_mud_splat.png"),
	"hay": preload("res://assets/textures/gpt_decal_hay.png"),
	# ИЗМЕНЕНО (21.12, 23:58): пятна для БОЯ
	"crack": preload("res://assets/textures/gpt_decal_crack_wall.png"),
	"crater": preload("res://assets/textures/gpt_decal_crater.png"),
	"blood_orc": preload("res://assets/textures/gpt_decal_blood_orc.png"),
	"soot": preload("res://assets/textures/gpt_decal_soot_wall.png"),
	"moss": preload("res://assets/textures/gpt_decal_moss_wall.png"),
	"plot_marker": preload("res://assets/ui/build_plot_marker.png"),   # ИЗМЕНЕНО (22.12, 01:55): рамка «место для стройки»
}
# порядок наложения: дорожки ниже, перекрёстки над ними, пятна сверху всего
const PRIORITY := {"path_dirt": 1, "path_mud_road": 1, "path_flagstone": 2, "crossing": 3}
const TILE_M := {"courtyard": 4.0, "dirt_path": 2.0, "mud_road": 4.0, "meadow": 4.0, "wheat": 4.0,
	"plowed": 4.0, "planks": 2.0, "slate": 2.0, "copper": 2.0, "brass": 1.0, "iron": 1.0,
	"cloth_red": 1.0, "cloth_navy": 1.0, "cloth_mustard": 1.0}

static var _cache := {}


# Материал с текстурой name; tint — оттенок (белый = как нарисовано); vertex — брать ли цвет вершин
# (для MultiMesh, где у каждой плитки свой оттенок).
static func mat(name: String, tint: Color = Color.WHITE, vertex: bool = false) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [name, tint.to_html(), vertex]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = TEX[name]
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	var s: float = 1.0 / TILE_M[name]
	m.uv1_scale = Vector3(s, s, s)
	m.roughness = 0.95
	m.vertex_color_use_as_albedo = vertex
	_cache[key] = m
	return m



# Материал для картинки с прозрачностью (полосы, пятна). Прозрачность «смешиванием» (ALPHA):
# мягкие края плавно растворяются в земле. render_priority — кто рисуется поверх кого.
static func alpha_mat(name: String) -> StandardMaterial3D:
	var key := "alpha|" + name
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = ALPHA_TEX[name]
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.95
	m.render_priority = PRIORITY.get(name, 4)
	m.texture_repeat = true
	_cache[key] = m
	return m


# ЛЕНТА-ДОРОЖКА вдоль линии points (Vector3 на земле). Для каждой точки берём «боковое» направление
# (перпендикуляр к линии) и ставим две вершины: слева и справа на width/2. Между соседними парами —
# два треугольника. UV: u = пройденные метры / tile_len (картинка повторяется вдоль), v = 0 слева, 1 справа.
static func ribbon(points: Array, width: float, name: String, tile_len: float, y: float = 0.03) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var dist := 0.0
	var lefts: Array = []
	var rights: Array = []
	var us: Array = []
	for i in points.size():
		var prev: Vector3 = points[maxi(i - 1, 0)]
		var next: Vector3 = points[mini(i + 1, points.size() - 1)]
		var dir := (next - prev)
		dir.y = 0
		var side := dir.cross(Vector3.UP).normalized() * (width / 2.0)
		var p: Vector3 = points[i]
		if i > 0:
			dist += p.distance_to(points[i - 1])
		lefts.append(p - side + Vector3(0, y, 0))
		rights.append(p + side + Vector3(0, y, 0))
		us.append(dist / tile_len)
	for i in points.size() - 1:
		# Порядок вершин — ПО ЧАСОВОЙ, если смотреть сверху: так Godot считает грань «лицевой»
		# (иначе треугольник смотрит вниз — его не видно или он освещён как изнанка, тёмный)
		var quad := [[lefts[i], Vector2(us[i], 0)], [lefts[i + 1], Vector2(us[i + 1], 0)], [rights[i], Vector2(us[i], 1)],
			[lefts[i + 1], Vector2(us[i + 1], 0)], [rights[i + 1], Vector2(us[i + 1], 1)], [rights[i], Vector2(us[i], 1)]]
		for v in quad:
			st.set_uv(v[1])
			st.add_vertex(v[0])
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = alpha_mat(name)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


# ПЯТНО на земле: плоский квадрат size×size с картинкой (лужа, грязь, сено), повёрнутый на yaw
static func decal(name: String, pos: Vector3, size: float, yaw: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	node.mesh = plane
	node.material_override = alpha_mat(name)
	node.position = pos + Vector3(0, 0.05, 0)
	node.rotation.y = yaw
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
