# Кто добивает зомби: бой 90 с на ×3 без вмешательства, потом статистика по источникам
extends SceneTree
var t := 0.0
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g and g.get("card_screen") and g.card_screen.visible and g.get("current_offer") and not g.current_offer.is_empty():
		g._on_card_picked(g.current_offer[0])
	if g and g.get("card_screen") and g.card_screen.visible and g.card_screen.get("_pick_root") and g.card_screen._pick_root.visible:
		g.card_screen.pick_cancelled.emit()
	if t > 2.0:
		Engine.time_scale = 3.0
	if t > 45.0:
		print("KILLED_BY ", load("res://scripts/td/enemy.gd").KILLED_BY, " wave=", g.wave, " kills=", g._kills)
		return true
	return false
