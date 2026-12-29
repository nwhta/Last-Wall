# ИЗМЕНЕНО 27.12.2026: снимок новой раскладки базы — все здания построены, вид сверху
extends SceneTree
var t := 0.0
var done := 0
func _initialize() -> void:
	var p = root.get_node("Profile")
	p.castle_unlocked = true
	for id in p.BUILDINGS:
		p.buildings[id] = int(OS.get_environment("LVL")) if OS.get_environment("LVL") != "" else 2
	change_scene_to_file("res://scenes/hub.tscn")
func _process(d: float) -> bool:
	t += d
	if done == 0 and t > 2.0:
		done = 1
		var p = root.get_node("Profile")
		p.castle_unlocked = true
		for id in p.BUILDINGS:
			p.buildings[id] = int(OS.get_environment("LVL")) if OS.get_environment("LVL") != "" else 2
		if OS.get_environment("TRAMPLE") != "":
			p.farm_trampled_until = Time.get_unix_time_from_system() + 1800.0
		current_scene.show_tab("castle")
	if done == 1 and t > 7.0:
		done = 2
		var c = current_scene._castle
		c._goal_zoom = float(OS.get_environment("Z")) if OS.get_environment("Z") != "" else 1.6
		c._goal_target = (Vector3(float(OS.get_environment("TX")), 0, float(OS.get_environment("TZ"))) if OS.get_environment("TX") != "" else Vector3(-6, 0, -6)) if OS.get_environment("FARM") == "" else Vector3(-36, 0, -4)
	if done == 2 and t > float(OS.get_environment("WAIT") if OS.get_environment("WAIT") != "" else "11"):
		root.get_texture().get_image().save_png("/tmp/wht/layout.png")
		print("res: ", root.get_node("Profile").resources)
		return true
	return false
