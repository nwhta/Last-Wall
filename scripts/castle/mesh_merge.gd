# mesh_merge.gd — ИЗМЕНЕНО (22.12.2026, 02:40, новый файл): СКЛЕЙКА НЕПОДВИЖНЫХ ДЕТАЛЕЙ (ради FPS).
#
# Отзыв Никиты с телефона (02:32): «FPS просаживается». Причина: замок собран из ~2300 отдельных
# кусочков (каждый камень стены, зубец, доска — свой MeshInstance3D). Телефон рисует каждый кусочек
# отдельной командой видеокарте (draw call) — было ~4200 команд на кадр, а телефону комфортно ~300–500.
#
# Решение: всё, что НЕ ДВИЖЕТСЯ, склеиваем в несколько больших мешей — по одному на каждый материал
# (у всех камней стены один материал → одна команда вместо сотен).
# Как узнать, что кусок неподвижный:
#   • это MeshInstance3D прямо внутри узла-владельца, без своих детей;
#   • его НЕ хранит ни один массив/словарь владельца (туда скрипты кладут то, что анимируют:
#     шестерни, трубы с дымом, флаги…). Такие — пропускаем.
# SurfaceTool.append_from(меш, поверхность, матрица) — добавляет чужой меш в новый, сдвинув его
# вершины матрицей (положение/поворот/масштаб куска относительно владельца).
extends RefCounted


# ИЗМЕНЕНО (02:50): склеить ВЕСЬ подграф: сначала собираем «нельзя трогать» со всех скриптов и меток
# (meta) в поддереве, потом склеиваем внутри каждого узла-группы (человечек, ларёк, здание, дерево…).
static func merge_tree(root: Node3D) -> int:
	var skip := {}
	var nodes: Array = [root]
	nodes.append_array(root.find_children("*", "Node3D", true, false))
	for n in nodes:
		if n.get_script() != null:
			_collect_animated(n, skip)
		for m in n.get_meta_list():
			_walk(n.get_meta(m), skip, 0)
	var total := 0
	nodes.reverse()                            # снизу вверх: сначала мелкие группы, потом крупные
	for n in nodes:
		if is_instance_valid(n) and n.is_inside_tree() and not n.is_queued_for_deletion():
			total += merge_static(n, skip)
	return total


# ИЗМЕНЕНО (02:58): склеить ТОЛЬКО прямых детей root (не заходя внутрь узлов со скриптами).
# Для боя: там скрипты (люди на стене, башни) держат части через лямбды твинов — внутрь не лезем.
static func merge_top(root: Node3D) -> int:
	var skip := {}
	var nodes: Array = [root]
	nodes.append_array(root.find_children("*", "Node3D", true, false))
	for n in nodes:
		if n.get_script() != null:
			_collect_animated(n, skip)
		for m in n.get_meta_list():
			_walk(n.get_meta(m), skip, 0)
	return merge_static(root, skip)


static func merge_static(owner: Node3D, skip_in: Dictionary = {}) -> int:
	var skip := skip_in
	if skip.is_empty():
		_collect_animated(owner, skip)
	var groups := {}                          # материал → [[MeshInstance3D, матрица относительно владельца]…]
	var containers: Array = []                # неподвижные «группы» (Node3D без скрипта), их потом удалим
	var to_owner := owner.global_transform.affine_inverse()
	for child in owner.get_children():
		if skip.has(child) or not (child is Node3D):
			continue
		var meshes: Array = []
		if child is MeshInstance3D and child.get_child_count() == 0 and not _is_billboard(child):   # ИЗМЕНЕНО 23.12, 23:30
			meshes.append(child)
		elif child.get_class() == "Node3D" and child.get_script() == null and _static_tree(child, skip, meshes):
			# ИЗМЕНЕНО: целая неподвижная группа (здание-декорация, ларёк без людей, дерево…) — тоже склеиваем
			containers.append(child)
		else:
			continue
		for mi in meshes:
			if mi.mesh == null or not mi.visible:
				continue
			# ИЗМЕНЕНО 23.12, 23:30: меш из НЕСКОЛЬКИХ частей (модели из Blender: у каждой части свой
			#   материал) теперь тоже склеивается — КАЖДАЯ часть (surface) идёт в группу своего материала.
			#   Материал части: сначала «override» на узле, потом общий override, потом материал из меша.
			#   Так 8 одинаковых фонарей или штабелей ящиков рисуются несколькими командами, а не 8×N.
			for surf in mi.mesh.get_surface_count():
				# ИЗМЕНЕНО 26.12.2026, 12:45 — БАГ «земля в бою одного цвета». Порядок материалов должен быть как у самого Godot:
				#   1) material_override (общий, закрывает всё), 2) материал части на узле, 3) материал из меша. Раньше первым шёл
				#   пункт 2: у земли там лежал старый коричневый цвет из main.tscn, и картинка ChatGPT после склейки пропадала.
				var mat: Material = mi.material_override
				if mat == null:
					mat = mi.get_surface_override_material(surf)
				if mat == null:
					mat = mi.mesh.surface_get_material(surf)
				if mat == null:
					continue
				var key := _mat_key(mat)
				if not groups.has(key):
					groups[key] = [mat, []]
				groups[key][1].append([mi, to_owner * mi.global_transform, surf])
	var merged := 0
	for key in groups:
		var mat: Material = groups[key][0]
		var list: Array = groups[key][1]
		var st := SurfaceTool.new()
		for pair in list:
			st.append_from(pair[0].mesh, pair[2], pair[1])   # ИЗМЕНЕНО 23.12, 23:30: нужная часть меша
		var big := MeshInstance3D.new()
		big.mesh = st.commit()
		big.material_override = mat
		big.name = "Merged"
		big.set_meta("merged_big", true)   # ИЗМЕНЕНО 29.12.2026: метка склейки — имя Godot может поменять
		owner.add_child(big)
		for pair in list:
			var mi: Node = pair[0]
			if mi.get_parent() == owner:
				owner.remove_child(mi)
				mi.queue_free()
		merged += list.size()
	for c in containers:                      # группы целиком (их меши уже в склейке)
		owner.remove_child(c)
		c.queue_free()
	return merged


# Группа неподвижна, если ни она, ни её потомки не нужны скриптам, и внутри только меши и пустые узлы
# (никаких надписей, частиц, света, звука, мультимешей). Меши группы собираем в meshes.
static func _static_tree(node: Node, skip: Dictionary, meshes: Array) -> bool:
	for ch in node.get_children():
		if skip.has(ch):
			return false
		if ch is MeshInstance3D:
			# ИЗМЕНЕНО 23.12, 04:40: меш из нескольких частей (модель из Blender, у каждой части свой
			# материал/текстура) склейка не умеет — раньше такая группа УДАЛЯЛАСЬ целиком, а её меш
			# в склейку не попадал, и здание пропадало. Теперь такую группу просто не трогаем.
			# ИЗМЕНЕНО 23.12, 23:30: многочастные меши теперь склеиваются по частям (см. merge_static) —
			#   отказываемся только от пустых мешей и от «billboard» (ореолы: после склейки они бы
			#   поворачивались к камере все вместе вокруг одной точки).
			if ch.mesh == null or _is_billboard(ch):
				return false
			if ch.get_child_count() > 0 and not _static_tree(ch, skip, meshes):
				return false
			meshes.append(ch)
		elif ch.get_class() == "Node3D" and ch.get_script() == null:
			if not _static_tree(ch, skip, meshes):
				return false
		else:
			return false
	return true


static func _is_billboard(mi: MeshInstance3D) -> bool:
	for surf in mi.mesh.get_surface_count():
		var m = mi.get_surface_override_material(surf)
		if m == null:
			m = mi.material_override if mi.material_override else mi.mesh.surface_get_material(surf)
		if m is BaseMaterial3D and (m as BaseMaterial3D).billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			return true
	return false


# Все узлы, которые скрипт владельца хранит в своих переменных (массивы, словари, одиночные ссылки) —
# это то, что он двигает/меняет. Их не склеиваем.
static func _collect_animated(owner: Object, out: Dictionary) -> void:
	for prop in owner.get_property_list():
		if not (prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		_walk(owner.get(prop.name), out, 0)


static func _walk(value, out: Dictionary, depth: int) -> void:
	if depth > 8:
		return
	if value is Node:
		out[value] = true
	elif value is Array:
		for v in value:
			_walk(v, out, depth + 1)
	elif value is Dictionary:
		for k in value:
			_walk(value[k], out, depth + 1)



# Ключ материала ПО СВОЙСТВАМ: в коде много раз создаётся «одинаковый» материал (тот же цвет) —
# это разные объекты, но склеивать их можно вместе. Ключ = цвет + текстура + прозрачность + …
static func _mat_key(mat: Material) -> String:
	if mat is StandardMaterial3D:
		var m: StandardMaterial3D = mat
		return "%s|%s|%d|%s|%s|%d|%s|%s|%.2f|%.2f|%s|%d|%d" % [m.albedo_color.to_html(), str(m.albedo_texture.get_rid()) if m.albedo_texture else "-",
			m.transparency, m.uv1_triplanar, str(m.uv1_scale), int(m.emission_enabled), m.emission.to_html(),
			str(m.emission_energy_multiplier), m.roughness, m.metallic, m.vertex_color_use_as_albedo, m.shading_mode, m.cull_mode]
	return str(mat.get_instance_id())
