# ИЗМЕНЕНО 28.12.2026: баланс патронов — типичный набор турелей (пушка, дробовик, пулемёт, зенитка), бой ×3,
#   сколько патронов уходит на волну при запасе 1000
extends SceneTree
var H
var t := 0.0
var step := 0
var last_wave := 0
var spent_at := {}
func _initialize() -> void:
	H = load("res://scripts/td/hero.gd")
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.has_method("_replace_slot"):
		return t > 30.0
	if step == 0 and t > 2.0:
		step = 1
		root.get_node("Profile").resources.stone = 1000
		g._replace_slot(0, int(OS.get_environment("S0") if OS.get_environment("S0") != "" else "0"))
		g._replace_slot(1, int(OS.get_environment("S1") if OS.get_environment("S1") != "" else "3"))
		g._replace_slot(2, int(OS.get_environment("S2") if OS.get_environment("S2") != "" else "4"))
		g._replace_slot(3, int(OS.get_environment("S3") if OS.get_environment("S3") != "" else "5"))
		Engine.time_scale = 3.0
	if step == 1 and g.wave != last_wave:
		spent_at[g.wave] = H.AMMO_SPENT
		last_wave = g.wave
	if step == 1 and t > float(OS.get_environment("W") if OS.get_environment("W") != "" else "120"):
		print("WAVES ", spent_at, " total=", H.AMMO_SPENT, " wave=", g.wave, " wall_hp=", g.get("wall_hp") if "wall_hp" in g else "?")
		return true
	return false
