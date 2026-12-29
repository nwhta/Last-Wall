# ИЗМЕНЕНО 29.12.2026 (новый файл): зомби с 4 щитками — снимок до и после разбитого щитка
extends SceneTree
var t := 0.0
var step := 0
var e = null
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.has_method("_spawn_enemy"):
		return t > 40.0
	if step == 0 and t > 2.0:
		step = 1
		for h in g.get_tree().get_nodes_in_group("heroes"): h.set_physics_process(false)   # не стрелять
		g._spawn_enemy("orc")
		var list = g.get_tree().get_nodes_in_group("enemies")
		e = list[list.size() - 1]
		e.global_position = Vector3(0, 0, -14)
		e.set_armor(4)
		e.speed = 0.0
	if step == 1 and t > 3.0:
		step = 2
		g.set_process(false)
		g.camera.near = 0.3
		g.camera.look_at_from_position(e.global_position + Vector3(0, 3.6, 6.0), e.global_position + Vector3(0, 3.4, 0), Vector3.UP)
	if step == 2 and t > 3.6:
		step = 3
		root.get_texture().get_image().save_png("/tmp/wht/armor_a.png")
		e.take_damage(e.max_hp * 0.3, "gun:cannon")
		print("plates left=", e.armor_plates, " hp=", int(e.hp), "/", int(e.max_hp), " escale=", e.scale)
		for sp in e._plate_sprites: print("  sp ", sp.global_position, " vis=", sp.is_visible_in_tree(), " tex=", sp.texture != null)
	if step == 3 and t > 3.75:
		step = 4
		root.get_texture().get_image().save_png("/tmp/wht/armor_b.png")
	if step == 4 and t > 4.6:
		root.get_texture().get_image().save_png("/tmp/wht/armor_c.png")
		return true
	return false
