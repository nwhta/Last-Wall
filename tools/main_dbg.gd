extends SceneTree
var t := 0.0
var step := 0
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.has_method("_replace_slot"):
		if t > 0.3 and step == -1: pass
		if t < 1.0 and step == 0 and current_scene == null: change_scene_to_file("res://scenes/main.tscn"); step = 0
		return t > 30.0
	if g.get("card_screen") and g.card_screen.visible and g.get("current_offer") and not g.current_offer.is_empty():
		g._on_card_picked(g.current_offer[0])
	if step == 0 and t > 2.0:
		step = 1
		g._replace_slot(2, 6)
		Engine.time_scale = 3.0
	if step == 1 and fmod(t, 3.0) < d:
		for h in g.get_tree().get_nodes_in_group("heroes"):
			if h.is_main:
				var tg = h._target
				print("t=", int(t), " kind=", h.kind, " tgt=", tg != null, " charge=", snappedf(h._charge_t,0.01), " cd=", snappedf(h._cooldown,0.01), " shots=", h._ammo_shots, " enemies=", g.get_tree().get_nodes_in_group("enemies").size(), " manual=", g.get("_manual_point"))
	return t > 40.0
