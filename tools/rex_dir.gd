# Рекс бежит в заданную сторону (env DIR="x,y") — снимок крупно
extends SceneTree
var t := 0.0
var started := false
func _process(d: float) -> bool:
	t += d
	if not started and t > 0.3:
		started = true
		root.get_node("Profile").raid_hero = OS.get_environment("HERO") if OS.get_environment("HERO") != "" else "rex"
		change_scene_to_file("res://scenes/raid.tscn")
		return false
	var r = current_scene
	var parts := OS.get_environment("DIR").split(",")
	var dir := Vector2(float(parts[0]), float(parts[1]))
	if r and r.get("hero"):
		r._joy.output = dir if t < 5.0 else dir * 0.25
	if t > 5.3:
		var img := root.get_texture().get_image()
		var p: Vector2 = r.camera.unproject_position(r.hero.position)
		img.get_region(Rect2i(int(p.x) - 160, int(p.y) - 200, 320, 300)).save_png("/tmp/wht/rex.png")
		print("hero=", r.hero.id)
		return true
	return false
