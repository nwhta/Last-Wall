# ИЗМЕНЕНО 28.12.2026: замер нагрузки на базе (вызовы рисования) — после того, как люди стали моделями
extends SceneTree
var t := 0.0
func _initialize() -> void:
	change_scene_to_file("res://scenes/hub.tscn")
func _process(d: float) -> bool:
	t += d
	if t > 6.0:
		print("HUB draw=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		return true
	return false
