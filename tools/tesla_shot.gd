# ИЗМЕНЕНО 29.12.2026 (новый файл): Тесла крупно — проверка разрядов на катушке
extends SceneTree
var t := 0.0
var n := 0
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.has_method("_replace_slot"):
		return t > 30.0
	if n == 0 and t > 2.0:
		n = 1
		g._replace_slot(1, 1)
	if n == 1 and t > 6.0:
		n = 2
		for h in g.get_tree().get_nodes_in_group("heroes"):
			if h.kind == 1:
				g.camera.near = 0.3
				g.camera.look_at_from_position(h._muzzle.global_position + Vector3(1.5, 5.0, -2.5), h._muzzle.global_position + Vector3(0, -0.6, 0.3), Vector3.UP)
				g.set_process(false)
	if n >= 2 and n < 6 and t > 6.0 + n * 0.17:
		root.get_texture().get_image().save_png("/tmp/wht/tesla_%d.png" % n)
		n += 1
	return n >= 6
