# Снимок Рекса в вылазке с пушками
extends SceneTree
var t := 0.0
func _initialize() -> void:
	root.get_node("Profile").raid_hero = "rex"
	change_scene_to_file("res://scenes/raid.tscn")
func _process(d: float) -> bool:
	t += d
	var r = current_scene
	if r and r.get("hero"):
		r._joy.output = Vector2(0.3, -0.6) if t < 3.0 else Vector2.ZERO
	if t > 6.0:
		var img := root.get_texture().get_image()
		var p: Vector2 = r.camera.unproject_position(r.hero.position)
		img.get_region(Rect2i(int(p.x) - 160, int(p.y) - 200, 320, 300)).save_png("/tmp/wht/rex.png")
		print("shots alive: ", r._bullets.size(), " kills=", r.kills)
		return true
	return false
