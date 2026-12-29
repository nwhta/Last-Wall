# ИЗМЕНЕНО 29.12.2026 21:20 (новый файл): снимок экрана базы — проверить, как стоят здания в игре
extends SceneTree
var t := 0.0
var done := false
var again := false
func _initialize() -> void:
	change_scene_to_file("res://scenes/hub.tscn")
func _process(d: float) -> bool:
	t += d
	if not done and t > 3.0 and current_scene and current_scene.has_method("show_tab"):
		done = true
		print("SHOT: tab ", current_scene.name)
		root.get_node("Profile").castle_unlocked = true
		current_scene.show_tab(OS.get_environment("TAB") if OS.get_environment("TAB") != "" else "base")
	if done and not again and t > float(OS.get_environment("WAIT") if OS.get_environment("WAIT") != "" else "8") - 4.0:
		again = true                                   # занавес загрузки мог вернуть прежнюю вкладку — открываем ещё раз
		current_scene.show_tab(OS.get_environment("TAB") if OS.get_environment("TAB") != "" else "castle")
		print("SHOT: tab now ", current_scene._current_tab, " castle ", current_scene._castle != null)
	if t > float(OS.get_environment("WAIT") if OS.get_environment("WAIT") != "" else "8"):
		root.get_texture().get_image().save_png("/tmp/wht/hub.png")
		return true
	return false
