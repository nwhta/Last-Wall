# grass_field.gd — ИЗМЕНЕНО 24.12.2026, 01:50 (новый файл): ВЫСОКАЯ ТРАВА, КУСТЫ, СОРНЯКИ (ChatGPT 59–61).
#
# Никита: «траву надо сделать, высокую траву, какие-нибудь заросли».
# Как сделать тысячи пучков и не убить телефон:
#   1. MultiMesh — ОДИН меш (пучок), нарисованный много раз за ОДНУ команду видеокарте.
#      Каждому экземпляру мы даём только своё положение/поворот/размер (Transform3D) — и всё.
#   2. Все 9 картинок (3 травы, 3 куста, 3 сорняка) — в одном АТЛАСЕ 3×3 (veg_atlas.png).
#      Какую клетку брать, шейдер узнаёт из INSTANCE_CUSTOM (у каждого экземпляра своя «метка»).
#      Значит, вся растительность — 1 материал и 1 отрисовка.
#   3. Пучок — две плоскости крест-накрест (X), чтобы с любой стороны был виден.
#   4. Прозрачность — alpha scissor (пиксель либо есть, либо нет): это дешевле полупрозрачности
#      и не требует сортировки. Тени от травы выключены.
#   5. Ветер — в шейдере: верх пучка покачивается (VERTEX.x += sin(...)), низ стоит.
#
# Использование:
#   GrassField.build(родитель, Rect2(x, z, ширина, глубина), количество, зерно, func(p: Vector3) -> bool)
#   последний аргумент — «можно ли сюда ставить» (дороги, стены, здания — нельзя).
extends RefCounted

const ATLAS := preload("res://assets/textures/veg_atlas.png")
const BlobShadow = preload("res://scripts/td/blob_shadow.gd")   # ИЗМЕНЕНО 24.12, 04:05
# куда падают тени на земле (по горизонтали) — примерно «от солнца» базы и боя (солнце с юго-востока)
const SHADOW_DIR := Vector3(-0.55, 0, -0.83)
static var _mat: ShaderMaterial = null
static var _mesh: ArrayMesh = null


static func _material() -> ShaderMaterial:
	if _mat:
		return _mat
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, shadows_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform float wind = 0.08;
varying vec2 cell;
varying float shade;
void vertex() {
	// INSTANCE_CUSTOM: r — столбец атласа (0..2), g — строка (0..2), b — оттенок (0.75..1.1), a — фаза ветра
	cell = INSTANCE_CUSTOM.rg;
	shade = INSTANCE_CUSTOM.b;
	float top = 1.0 - UV.y;                                   // 0 у земли, 1 наверху
	VERTEX.x += sin(TIME * 1.6 + INSTANCE_CUSTOM.a * 6.28) * wind * top * top;
}
void fragment() {
	vec2 uv = (UV + cell) / 3.0;                              // клетка 3×3 атласа
	vec4 c = texture(atlas, uv);
	if (c.a < 0.45) { discard; }                              // «alpha scissor» — дырки в картинке
	ALBEDO = c.rgb * shade;
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.25);                                   // чуть светится на просвет
}
"""
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("atlas", ATLAS)
	return _mat


# Пучок: две вертикальные плоскости 1×1 крест-накрест, низ на земле (y = 0), UV: (0,0) вверху.
static func _clump_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in [0.0, PI / 2]:
		var dx := Vector3(cos(a), 0, sin(a)) * 0.5
		var v := [-dx, dx, dx + Vector3.UP, -dx + Vector3.UP]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)                         # нормаль вверх — пучок освещается как земля, без тёмной «изнанки»
			st.set_uv(uv[idx])
			st.add_vertex(v[idx])
	_mesh = st.commit()
	return _mesh


# kinds — веса типов: x — трава, y — кусты, z — сорняки/камыш.
static func build(parent: Node3D, area: Rect2, count: int, seed_value: int, allowed: Callable,
		kinds: Vector3 = Vector3(0.6, 0.15, 0.25), height: float = 1.0) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var xforms: Array = []
	var customs: Array = []
	var tries := 0
	# Пучки ставим КУЧКАМИ (как растёт в жизни): выбираем центр кучки, вокруг него 3–8 пучков.
	while xforms.size() < count and tries < count * 6:
		tries += 1
		var c := Vector3(rng.randf_range(area.position.x, area.end.x), 0, rng.randf_range(area.position.y, area.end.y))
		var row := 0 if rng.randf() < kinds.x else (1 if rng.randf() < kinds.y / maxf(0.001, kinds.y + kinds.z) else 2)
		for k in rng.randi_range(3, 8):
			var p := c + Vector3(rng.randf_range(-1.6, 1.6), 0, rng.randf_range(-1.6, 1.6))
			if not allowed.call(p):
				continue
			var s := rng.randf_range(0.8, 1.5) * height * (1.25 if row == 1 else 1.0)
			var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.2), s)), p)
			xforms.append(t)
			customs.append(Color(rng.randi_range(0, 2), row, rng.randf_range(0.7, 1.05), rng.randf()))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _clump_mesh()
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_custom_data(i, customs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	# ИЗМЕНЕНО 24.12, 04:05 (Никита: «тени от деревьев/зданий, но чтобы не влияло на телефон»):
	#   ТЕНИ КУСТОВ И ВЫСОКОЙ ТРАВЫ — второй MultiMesh из плоских тёмных пятен (BlobShadow), каждое
	#   сдвинуто в сторону «от солнца» и вытянуто. Настоящая тень от 6500 пучков была бы очень дорогой
	#   (каждый пучок рисовался бы второй раз в карту теней) — а так это ещё ОДНА отрисовка на всё.
	var blobs: Array = []
	for i in xforms.size():
		var c: Color = customs[i]
		var t: Transform3D = xforms[i]
		var sz: float = t.basis.get_scale().x
		if c.g == 1 or sz > 1.9:                       # кусты и самые высокие пучки
			var pos: Vector3 = t.origin + SHADOW_DIR * sz * 0.55 + Vector3(0, 0.04, 0)
			var b := Basis(Vector3.UP, atan2(SHADOW_DIR.x, SHADOW_DIR.z)).scaled(Vector3(sz * 0.9, 1.0, sz * 1.5))
			blobs.append(Transform3D(b, pos))
	if not blobs.is_empty():
		var quad := PlaneMesh.new()
		quad.size = Vector2.ONE
		var sm := MultiMesh.new()
		sm.transform_format = MultiMesh.TRANSFORM_3D
		sm.mesh = quad
		sm.instance_count = blobs.size()
		for i in blobs.size():
			sm.set_instance_transform(i, blobs[i])
		var smi := MultiMeshInstance3D.new()
		smi.multimesh = sm
		smi.material_override = BlobShadow.make(Vector2.ONE, 0.42).material_override
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(smi)
	return mmi
