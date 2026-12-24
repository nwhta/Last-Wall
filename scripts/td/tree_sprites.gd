# tree_sprites.gd — ИЗМЕНЕНО 24.12.2026, 22:40 (новый файл; ChatGPT, задание 3, часть A: 8 деревьев и 2 куста).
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
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y     # поворачивается к камере только вокруг вертикали
	m.billboard_keep_scale = true                            # иначе MultiMesh-размер каждой копии теряется
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mats[kind] = m
	return m


# scatter(parent, items): items = [[Vector3 позиция у земли, "вид"], …]. Высота каждого — случайная из KINDS.
static func scatter(parent: Node3D, items: Array, rng: RandomNumberGenerator) -> void:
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
		var quad := QuadMesh.new()
		quad.size = Vector2(k[0], 1.0)              # единичная высота; размер задаёт масштаб копии
		quad.center_offset = Vector3(0, 0.5, 0)      # низ картинки (корни) — в точке позиции
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = quad
		var pts: Array = by_kind[kind]
		mm.instance_count = pts.size()
		for i in pts.size():
			var h := rng.randf_range(k[1], k[2])
			var flip := -1.0 if rng.randf() < 0.5 else 1.0     # зеркально — деревья одного вида не одинаковые
			var b := Basis().scaled(Vector3(h * flip, h, h))
			mm.set_instance_transform(i, Transform3D(b, pts[i] + Vector3(0, -0.15, 0)))
			shadows.append([pts[i], h * k[0] * 0.55])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _material(kind)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # плоская картинка даёт странную тень
		parent.add_child(mmi)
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
