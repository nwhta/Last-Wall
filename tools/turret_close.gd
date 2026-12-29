# ИЗМЕНЕНО 27.12.2026: крупный план турелей (пулемёт, тесла, гаусс, зенитка) — игрушечные стволы на месте, крутятся, греются
extends SceneTree
var t := 0.0
var step := 0
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.has_method("_replace_slot"):
		return t > 30.0
	if step == 0 and t > 2.0:
		step = 1
		g._replace_slot(0, 4)
		g._replace_slot(1, 1)
		g._replace_slot(2, 6)
		g._replace_slot(3, 5)
	if step == 1 and t > 14.0:
		var cam: Camera3D = root.get_viewport().get_camera_3d()
		var hs: Array = g.get_tree().get_nodes_in_group("heroes")
		var c := Vector3.ZERO
		for h in hs: c += h.global_position
		c /= max(hs.size(), 1)
		cam.global_position = c + Vector3(0, 7, 9)
		cam.look_at(c + Vector3(0, 1.5, 0))
		step = 2
		t = 13.0
	if step == 2 and t > 13.4:
		root.get_texture().get_image().save_png("/tmp/wht/turret_close.png")
		return true
	return false
