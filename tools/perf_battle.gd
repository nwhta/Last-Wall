# ИЗМЕНЕНО 29.12.2026 (новый файл): нагрузка боя — время скриптов (физика + кадр) и отрисовки при толпе зомби
extends SceneTree
var t := 0.0
var samples := []
func _initialize() -> void:
	root.get_node("Settings").current_map = OS.get_environment("MAP")
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.get("card_screen"):
		return t > 60.0
	if g.card_screen.visible and g.get("current_offer") and not g.current_offer.is_empty():
		g._on_card_picked(g.current_offer[0])
	if t > 2.0 and t < 2.1:
		Engine.time_scale = 3.0
	var n: int = g.get_tree().get_nodes_in_group("enemies").size()
	if n >= 8 and not paused:
		samples.append([Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	if samples.size() >= 120 or t > 90.0:
		var ph := 0.0; var pr := 0.0; var en := 0.0; var dc := 0.0
		for s in samples: ph += s[0]; pr += s[1]; en += s[2]; dc += s[3]
		var k := maxf(samples.size(), 1)
		print("PERF ", OS.get_environment("TAG"), " physics=%.2fms process=%.2fms enemies=%.0f draws=%.0f n=%d" % [ph / k, pr / k, en / k, dc / k, samples.size()])
		return true
	return false
