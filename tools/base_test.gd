# Проверка базы: строим два здания подряд и смотрим, что старые не пропали
extends SceneTree
var t := 0.0
var c
var step := 0
func _initialize() -> void:
	change_scene_to_file("res://scenes/hub.tscn")
func _count(node) -> int:
	var n := 0
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree():
			n += 1
	return n
func _process(d: float) -> bool:
	t += d
	if c == null:
		if current_scene == null:
			return t > 20.0
		var found = current_scene.find_children("*", "Node3D", true, false).filter(func(x): return x.has_method("refresh_building"))
		if found.is_empty():
			return t > 20.0
		c = found[0]
		return false
	if step == 0 and t > 3.0:
		step = 1
		print("до: видимых мешей ", _count(c))
		root.get_texture().get_image().save_png("/tmp/wht/base_0.png")
		root.get_node("Profile").buildings["lab"] = root.get_node("Profile").building_level("lab") + 1
		c.refresh_building("lab")
	if step == 1 and t > 6.0:
		step = 2
		print("после 1-го: ", _count(c))
		root.get_node("Profile").buildings["power"] = root.get_node("Profile").building_level("power") + 1
		c.refresh_building("power")
	if step == 2 and t > 9.0:
		step = 3
		print("после 2-го: ", _count(c))
		root.get_texture().get_image().save_png("/tmp/wht/base_1.png")
		return true
	return false
