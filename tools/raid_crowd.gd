# Вылазка: много разных зомби вокруг героя — снимок (проверка зомби-картинок, оттенков, боссов)
extends SceneTree
var t := 0.0
var started := false
var spawned := false
func _process(d: float) -> bool:
	t += d
	if not started and t > 0.3:
		started = true
		change_scene_to_file("res://scenes/raid.tscn")
		return false
	var r = current_scene
	if r and r.get("hero") and not spawned and t > 2.5:
		spawned = true
		var kinds := ["orc", "goblin", "bomber", "toxic", "riot", "cyclops", "spewer", "boss5", "leaper", "screamer"]
		var Z = load("res://scripts/raid/raid_zombie.gd")
		for i in kinds.size():
			var z = Z.new()
			z.setup(kinds[i], r, 1.0)
			var a := TAU * i / kinds.size()
			z.position = r.hero.position + Vector3(cos(a) * 4.5, 0, sin(a) * 4.5)
			r.add_child(z)
	if t > 4.2:
		var img := root.get_texture().get_image()
		img.save_png("/tmp/wht/raid_crowd.png")
		return true
	return false
