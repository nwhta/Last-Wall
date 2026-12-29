# ИЗМЕНЕНО 29.12.2026 (новый файл): кнопка «Убрать» — окно башни, двойное нажатие, гнездо пустое
extends SceneTree
var t := 0.0
var step := 0
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.has_method("_remove_tower"):
		return t > 40.0
	if step == 0 and t > 2.0:
		step = 1
		g._replace_slot(1, 0)
	if step == 1 and t > 4.0:
		step = 2
		var tw = g.roster[1].node
		for c in g.get_children():
			if c.has_method("_remove_button"):
				c._show(tw)
	if step == 2 and t > 4.6:
		step = 3
		root.get_texture().get_image().save_png("/tmp/wht/tooltip.png")
		g._remove_tower(g.roster[1].node)
	if step == 3 and t > 5.5:
		print("SLOT1 kind=", g.roster[1].kind, " alive=", g.roster[1].alive, " heroes=", g.get_tree().get_nodes_in_group("heroes").size())
		return true
	return false
