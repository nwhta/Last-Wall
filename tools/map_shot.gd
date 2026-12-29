# Снимок карты боя: tools/map_shot.gd, карта из переменной окружения MAP
extends SceneTree
var t := 0.0
func _initialize() -> void:
	root.get_node("Settings").current_map = OS.get_environment("MAP")
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	if t > 6.0:
		root.get_texture().get_image().save_png("/tmp/wht/map_%s.png" % OS.get_environment("MAP"))
		print("MAP ", OS.get_environment("MAP"), " draw=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " objs=", Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), " nodes=", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		return true
	return false
