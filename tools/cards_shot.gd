# ИЗМЕНЕНО 29.12.2026 (новый файл): экран выбора карт — снимок, сколько карт и как помещаются
extends SceneTree
var t := 0.0
var done := false
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.has_method("_open_cards"):
		return t > 40.0
	if not done and t > 2.0:
		done = true
		g._open_cards()
	if done and t > 4.0:
		print("OFFER ", g.current_offer)
		root.get_texture().get_image().save_png("/tmp/wht/cards.png")
		return true
	return false
