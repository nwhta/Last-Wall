# ИЗМЕНЕНО 29.12.2026 (новый файл): снимок боя с отдалением ZOOM и сдвигом PANZ (проверка тумана по краям)
extends SceneTree
var t := 0.0
var placed := false
var aimed := false
func _initialize() -> void:
	root.get_node("Settings").current_map = OS.get_environment("MAP")
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	if t > 1.5 and not placed and OS.get_environment("KIND") != "" and current_scene and current_scene.has_method("_replace_slot"):
		placed = true
		current_scene._replace_slot(int(OS.get_environment("SLOT")), int(OS.get_environment("KIND")))
	if t > 3.0 and not aimed:
		aimed = true
		var g = current_scene
		g._cam_goal_zoom = float(OS.get_environment("ZOOM"))
		g._cam_goal_target.z = float(OS.get_environment("PANZ"))
		g._cam_goal_target.x = float(OS.get_environment("PANX") if OS.get_environment("PANX") != "" else "0")
	if t > 7.0:
		root.get_texture().get_image().save_png("/tmp/wht/zoom_%s.png" % OS.get_environment("TAG"))
		return true
	return false
