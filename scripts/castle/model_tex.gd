# model_tex.gd — ИЗМЕНЕНО 23.12, 04:10 (Last Wall, новый файл)
# Накладывает текстуры ChatGPT на модели из Blender ПО ИМЕНИ МАТЕРИАЛА.
# Модели собраны из простых коробок без UV-развёртки, поэтому картинка кладётся «трипланарно»:
# Godot проецирует её сверху, спереди и сбоку по мировым координатам — плитки одного размера везде.
# Используют: castle.gd (здания базы). Похожий код есть в td/gate.gd (стена в бою).
extends RefCounted

# имя материала в Blender → [картинка, метров на одну плитку, оттенок]
const TEXTURES := {
	# ИЗМЕНЕНО 23.12, 05:00: контейнеры серые, как на эскизах — ржавый металл (зелёная картинка выглядела ярко)
	# ИЗМЕНЕНО 23.12, 00:05: текстуры из набора ChatGPT «аванпост» (chatgpt/outpost/21–27, уменьшены до 512 для телефона)
	# ИЗМЕНЕНО 26.12.2026, 21:40 (Б2, Никита: «здания слишком ровные»): стены ChatGPT (задание 7, часть E) —
	#   гофра с вмятинами и заплатами, шлакоблок с выбоинами, кривые доски, брезент. Здания сразу выглядят «собранными из чего было».
	"Container": ["t7_wall_sheet", 2.2, Color(0.85, 0.85, 0.85)],        # гофрированное железо: вмятины, потёки, заплаты
	"Concrete": ["t7_wall_block", 2.4, Color(0.9, 0.9, 0.88)],           # шлакоблок, выбоины от пуль
	"Wood": ["t7_wall_planks", 1.8, Color(0.95, 0.9, 0.85)],             # доски вкривь и вкось
	"Canvas": ["t7_wall_tarp", 2.0, Color(0.9, 0.9, 0.8)],               # брезент
	"WhiteCanvas": ["t7_wall_tarp", 2.0, Color(1.1, 1.1, 1.05)],
	"Gunmetal": ["t7_roof_patched", 2.0, Color(0.75, 0.75, 0.78)],       # крыши и навесы — разные листы железа
	"Steel": ["tex_metal_rust", 2.0, Color(0.9, 0.9, 0.9)],
	"Sandbag": ["tex_op_sandbags", 1.0, Color(1, 1, 1)],                # мешки с песком
	"Olive": ["tex_op_olive", 2.0, Color(0.62, 0.62, 0.5)],   # ИЗМЕНЕНО 24.12, 01:20: приглушили — зелёный был кислотным             # армейская краска, царапины
	"OliveDark": ["tex_op_olive", 2.0, Color(0.42, 0.42, 0.36)],
}
static var _cache := {}   # один материал на вид — меньше разных материалов, быстрее на телефоне


static func apply(model: Node) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		for surface in mesh_node.mesh.get_surface_count():
			var old := mesh_node.mesh.surface_get_material(surface) as StandardMaterial3D
			if old == null or not TEXTURES.has(old.resource_name):
				continue
			mesh_node.set_surface_override_material(surface, _material(old.resource_name))


static func _material(name: String) -> StandardMaterial3D:
	if _cache.has(name):
		return _cache[name]
	var info: Array = TEXTURES[name]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/%s.png" % info[0])
	m.albedo_color = info[2]
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / float(info[1])
	m.roughness = 0.9
	_cache[name] = m
	return m
