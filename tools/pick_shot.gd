# Снимок выбора места для башни (маркеры со стрелкой)
extends SceneTree
var t := 0.0
var done := false
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g and not done and t > 3.0 and g.has_method("_on_card_picked"):
		done = true
		g._on_card_picked("build_gatling")
	if t > 4.3:
		root.get_texture().get_image().save_png("/tmp/wht/pick.png")
		return true
	return false
