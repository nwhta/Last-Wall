# model_scatter.gd — ИЗМЕНЕНО 28.12.2026, 22:55 (новый файл; задание 20, Никита: «по картинкам — модели»).
#
# ДЕРЕВЬЯ И КУСТЫ — НАСТОЯЩИЕ 3D-МОДЕЛИ (nat_*.glb, их собирает tools/build_models.py из листов ChatGPT).
#   Раньше дерево было «крестом» из трёх плоских картинок (tree_sprites.gd). Теперь — объёмная модель.
# Почему не дорого: все деревья ОДНОГО вида — один MultiMeshInstance3D. Видеокарта получает модель ОДИН раз и список
#   мест (у каждой копии свой поворот и рост) — и рисует их все ОДНОЙ командой. 30 дубов = 1 вызов рисования (+1 в тени).
#
# items — тот же список, что у TreeSprites.scatter: [позиция, вид] (виды tree_oak_green, tree_pine, bush_dry, …).
#   Каждый старый вид переводим в одну из 6 моделей (KIND_MODEL) и даём ему рост из KINDS.
extends RefCounted

const DIR := "res://assets/models/real/%s.glb"
const KIND_MODEL := {"tree_oak_green": "nat_tree_oak", "tree_birch": "nat_tree_oak", "tree_poplar": "nat_tree_pine",
	"tree_pine": "nat_tree_pine", "tree_dead_oak": "nat_tree_dead", "tree_dead_pine": "nat_tree_dead",
	"tree_burnt": "nat_tree_burnt", "tree_half_dead": "nat_tree_oak", "bush_green": "nat_bush_green", "bush_dry": "nat_bush_dry"}
# рост в метрах (от… до)
const HEIGHT := {"nat_tree_oak": [6.5, 9.0], "nat_tree_pine": [9.0, 12.0], "nat_tree_dead": [6.0, 8.5],
	"nat_tree_burnt": [4.5, 6.5], "nat_bush_green": [1.3, 1.9], "nat_bush_dry": [1.1, 1.6]}
static var _cache := {}          # модель → [сетка, её высота, её низ] — читаем файл модели один раз на всю игру


static func available() -> bool:
	return not Style.TOY and ResourceLoader.exists(DIR % "nat_tree_oak")


# Сетка модели, её высота и уровень низа (чтобы поставить ровно на землю)
static func _mesh(model: String) -> Array:
	if _cache.has(model):
		return _cache[model]
	var scene: Node3D = load(DIR % model).instantiate()
	var mi := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var box: AABB = mi.get_aabb()
	var out := [mi.mesh, box.size.y, box.position.y]
	scene.free()
	_cache[model] = out
	return out


static func scatter(parent: Node3D, items: Array, rng: RandomNumberGenerator) -> void:
	var by_model := {}
	for it in items:
		var model: String = KIND_MODEL.get(it[1], "")
		if model == "" or not ResourceLoader.exists(DIR % model):
			continue
		if not by_model.has(model):
			by_model[model] = []
		by_model[model].append(it[0])
	for model in by_model:
		var info := _mesh(model)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = info[0]
		var pts: Array = by_model[model]
		mm.instance_count = pts.size()
		var hr: Array = HEIGHT[model]
		for i in pts.size():
			var k: float = rng.randf_range(hr[0], hr[1]) / maxf(info[1], 0.01)     # во сколько раз увеличить модель
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(k, k, k))   # свой поворот у каждой копии
			mm.set_instance_transform(i, Transform3D(b, pts[i] - Vector3(0, info[2] * k, 0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if model.begins_with("nat_bush") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mmi)
