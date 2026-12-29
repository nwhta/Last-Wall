# ИЗМЕНЕНО 28.12.2026: проверка, откуда выходят зомби (карта из MAP), снимок через W секунд
extends SceneTree
var t := 0.0
func _initialize() -> void:
	root.get_node("Settings").current_map = OS.get_environment("MAP")
	change_scene_to_file("res://scenes/main.tscn")
	Engine.time_scale = 2.0
func _process(d: float) -> bool:
	t += d
	if t > float(OS.get_environment("W")):
		root.get_texture().get_image().save_png("/tmp/wht/spawn_%s.png" % OS.get_environment("MAP"))
		print("ENEMIES ", current_scene.get_tree().get_nodes_in_group("enemies").size())
		return true
	return false
