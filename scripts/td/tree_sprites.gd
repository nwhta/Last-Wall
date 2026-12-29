# tree_sprites.gd — ИЗМЕНЕНО 24.12.2026, 22:40 (новый файл; ChatGPT, задание 3, часть A: 8 деревьев и 2 куста).
#
# ИЗМЕНЕНО 25.12, 01:15 (Никита: «деревья — это просто картинки, а должны быть ОБЪЕКТЫ; и их меньше»).
#   Было: одна плоская картинка, всегда повёрнутая к камере (билборд) — при повороте видно, что «плоско».
#   Стало: дерево — настоящий 3D-объект:
#     • КРОНА = «крест» из ТРЁХ вертикальных плоскостей с картинкой дерева, повёрнутых на 0°, 60° и 120°
#       (вид сверху — звёздочка *). Они НЕ поворачиваются к камере: с любой стороны видна объёмная крона,
#       ветки одной плоскости заходят за ветки другой. Так делают деревья во многих играх (Minecraft-цветы,
#       старые Battlefield, мобильные стратегии).
#     • СТВОЛ = настоящий цилиндр (6 граней) коры у основания — дерево «стоит», а не висит картинкой;
#     • ТЕНЬ — настоящая от солнца (крона с вырезанными по картинке листьями даёт «кружевную» тень);
#     • у каждого дерева свой случайный поворот вокруг вертикали — одинаковые не повторяются.
#   Всё по-прежнему MultiMesh: один вид дерева = одна отрисовка (+1 в тени).
#   Ниже старое описание билбордов оставлено для истории.
#
# ДЕРЕВЬЯ-КАРТИНКИ («спрайты» / «билборды»). Каждое дерево — один плоский прямоугольник с картинкой дерева,
#   который ВСЕГДА повёрнут к камере (вокруг вертикальной оси — поэтому ствол стоит ровно, не заваливается).
# Почему так, а не 3D-модели: настоящее дерево с тысячами листьев на телефоне дорого, а камера смотрит
#   сверху-сбоку и издалека — картинку от модели не отличить. Так делают почти все мобильные игры.
# Как дёшево: все деревья ОДНОГО вида — один MultiMeshInstance3D (одна команда отрисовки на вид),
#   у каждой копии свой размер и позиция. Плюс один MultiMesh пятен-теней под всеми деревьями.
# Прозрачность — «alpha scissor» (пиксель или полностью виден, или полностью прозрачен): такие картинки
#   не нужно сортировать по глубине, они дешёвые и правильно закрывают друг друга.
extends RefCounted

const BlobShadow = preload("res://scripts/td/blob_shadow.gd")

# вид → [ширина/высота картинки, высота в метрах от…до]
const KINDS := {
	"tree_oak_green": [1.026, 6.5, 9.0],
	"tree_birch": [0.668, 7.0, 9.5],
	"tree_poplar": [0.287, 9.0, 12.0],
	"tree_pine": [0.615, 9.0, 12.5],
	"tree_dead_oak": [1.008, 6.0, 8.5],
	"tree_dead_pine": [0.613, 7.5, 10.0],
	"tree_burnt": [0.488, 4.5, 6.5],
	"tree_half_dead": [0.992, 6.5, 8.5],
	"bush_green": [2.04, 1.3, 2.0],
	"bush_dry": [2.197, 1.1, 1.7],
}

static var _mats := {}


static func _material(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/trees/%s.png" % kind)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.45
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE   # ИЗМЕНЕНО 25.12: с MSAA края листьев гладкие
	m.cull_mode = BaseMaterial3D.CULL_DISABLED                # видна с обеих сторон плоскости
	m.roughness = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mats[kind] = m
	return m


# Меш «креста»: 3 вертикальные плоскости высотой 1 и шириной aspect, низ — в нуле, повернуты на 0/60/120°.
#   Нормали смотрим ВВЕРХ-наружу (а не строго вбок) — иначе одна из плоскостей, повёрнутая боком к солнцу,
#   была бы чёрной; так все три освещены почти одинаково, как пушистая крона.
static var _cross_cache := {}

static func _cross_mesh(aspect: float) -> ArrayMesh:
	var key := snappedf(aspect, 0.001)
	if _cross_cache.has(key):
		return _cross_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := PI / 3.0 * k
		var dir := Vector3(cos(a), 0, sin(a)) * aspect * 0.5
		var n := Vector3(-sin(a), 0.9, cos(a)).normalized()
		var p0 := -dir
		var p1 := dir
		var verts := [[p0, Vector2(0, 1)], [p1, Vector2(1, 1)], [p1 + Vector3.UP, Vector2(1, 0)], [p0 + Vector3.UP, Vector2(0, 0)]]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_uv(verts[idx][1])
			st.add_vertex(verts[idx][0])
	var mesh := st.commit()
	_cross_cache[key] = mesh
	return mesh


static var _bark: StandardMaterial3D

# scatter(parent, items): items = [[Vector3 позиция у земли, "вид"], …]. Высота каждого — случайная из KINDS.
static func scatter(parent: Node3D, items: Array, rng: RandomNumberGenerator) -> void:
	# ИЗМЕНЕНО 28.12.2026, 22:55 (задание 20): есть настоящие модели деревьев — ставим их (model_scatter.gd), картинки не нужны
	const ModelScatter = preload("res://scripts/td/model_scatter.gd")
	if ModelScatter.available():
		ModelScatter.scatter(parent, items, rng)
		return
	var by_kind := {}
	for it in items:
		if not KINDS.has(it[1]):
			continue
		if not by_kind.has(it[1]):
			by_kind[it[1]] = []
		by_kind[it[1]].append(it[0])
	var shadows: Array = []
	for kind in by_kind:
		var k: Array = KINDS[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _cross_mesh(k[0])                  # ИЗМЕНЕНО 25.12, 01:15: объёмный «крест», не билборд
		var pts: Array = by_kind[kind]
		mm.instance_count = pts.size()
		for i in pts.size():
			var h := rng.randf_range(k[1], k[2])
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(h, h, h))   # случайный поворот вокруг вертикали
			mm.set_instance_transform(i, Transform3D(b, pts[i] + Vector3(0, -0.15, 0)))
			shadows.append([pts[i], h * k[0] * 0.55, h, kind])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _material(kind)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON    # ИЗМЕНЕНО 25.12: настоящая «кружевная» тень кроны
		parent.add_child(mmi)
	# ИЗМЕНЕНО 25.12, 01:15: СТВОЛЫ — цилиндры коры у основания всех деревьев (не у кустов), одним MultiMesh
	var trunks: Array = []
	for sh in shadows:
		if not String(sh[3]).begins_with("bush"):
			trunks.append(sh)
	if not trunks.is_empty():
		if _bark == null:
			_bark = StandardMaterial3D.new()
			_bark.albedo_color = Color(0.24, 0.2, 0.16)
			_bark.roughness = 1.0
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.6
		cyl.bottom_radius = 1.0
		cyl.height = 1.0
		cyl.radial_segments = 6
		cyl.rings = 1
		var mt := MultiMesh.new()
		mt.transform_format = MultiMesh.TRANSFORM_3D
		mt.mesh = cyl
		mt.instance_count = trunks.size()
		for i in trunks.size():
			var hh: float = trunks[i][2]
			var r := hh * 0.025 if trunks[i][3] != "tree_poplar" else hh * 0.018
			var th := hh * 0.28                              # ствол до низа кроны ~ четверть высоты
			mt.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(r, th, r)), trunks[i][0] + Vector3(0, th * 0.5 - 0.1, 0)))
		var tmi := MultiMeshInstance3D.new()
		tmi.multimesh = mt
		tmi.material_override = _bark
		parent.add_child(tmi)
	# пятна-тени под всеми деревьями — одним MultiMesh
	if not shadows.is_empty():
		var blob := BlobShadow.make(Vector2.ONE, 0.42)
		var mm2 := MultiMesh.new()
		mm2.transform_format = MultiMesh.TRANSFORM_3D
		mm2.mesh = blob.mesh
		mm2.instance_count = shadows.size()
		for i in shadows.size():
			var d: float = shadows[i][1]
			mm2.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(d, 1, d * 0.8)), shadows[i][0] + Vector3(0, 0.04, 0)))
		var smi := MultiMeshInstance3D.new()
		smi.multimesh = mm2
		smi.material_override = blob.material_override
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(smi)
		blob.free()
