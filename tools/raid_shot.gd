# ИЗМЕНЕНО 30.12.2026 (новый файл): снимок вылазки — проверить свет на мебели и героях
extends SceneTree
var t := 0.0
func _initialize() -> void: change_scene_to_file("res://scenes/raid.tscn")
func _process(d: float) -> bool:
	t += d
	if t > 9.0:
		root.get_texture().get_image().save_png("/tmp/wht/raid.png"); return true
	return false
