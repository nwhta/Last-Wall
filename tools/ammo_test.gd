# Патроны: 3 патрона на всё, ставим пулемёт и теслу — пулемёт должен замолчать и показать «НЕТ ПАТРОНОВ»
extends SceneTree
var H
var t := 0.0
var step := 0
func _initialize() -> void:
	H = load("res://scripts/td/hero.gd")
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.has_method("_replace_slot"):
		return t > 30.0
	if g.get("card_screen") and g.card_screen.visible and g.get("current_offer") and not g.current_offer.is_empty():
		g._on_card_picked(g.current_offer[0])   # ИЗМЕНЕНО 29.12.2026: выбираем карту, иначе игра стоит на паузе
	if step == 0 and t > 2.0:
		step = 1
		root.get_node("Profile").resources.stone = 3
		g._replace_slot(0, 4)
		g._replace_slot(1, 1)
		g._replace_slot(2, 6)
		g._replace_slot(3, 5)
		Engine.time_scale = 3.0
	if step == 1 and t > float(OS.get_environment("W") if OS.get_environment("W") != "" else "45"):
		print("AMMO spent=", H.AMMO_SPENT, " left=", root.get_node("Profile").resources.stone)
		for h in g.get_tree().get_nodes_in_group("heroes"):
			print("  tower kind=", h.kind, " main=", h.is_main, " shots=", h._ammo_shots, " no_ammo=", h._no_ammo != null and h._no_ammo.visible)
		root.get_texture().get_image().save_png("/tmp/wht/ammo.png")
		return true
	return false
