# Снимок экрана победы (HP стены из переменной HP, доля 0..1)
extends SceneTree
var t := 0.0
var done := false
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g and not done and t > 3.0 and g.has_method("_end_run"):
		done = true
		g.gate.hp = g.gate.max_hp * float(OS.get_environment("HP"))
		root.get_node("Profile").buildings["farm"] = 1
		root.get_node("Profile").farm_trampled_until = 0.0
		g._end_run(3, false)
	if t > float(OS.get_environment("W")):
		root.get_texture().get_image().save_png("/tmp/wht/lose_%s.png" % OS.get_environment("HP"))
		return true
	return false
