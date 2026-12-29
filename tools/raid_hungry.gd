extends SceneTree
var t := 0.0
func _initialize() -> void:
	root.get_node("Profile").raid_hungry = true
	change_scene_to_file("res://scenes/raid.tscn")
func _process(d: float) -> bool:
	t += d
	if current_scene and current_scene.get("hero"):
		current_scene._joy.output = Vector2(sin(t), -0.5)
	if t > 12.0:
		print("raid ok zombies=", current_scene.zombies.size(), " kills=", current_scene.kills)
		return true
	return false
