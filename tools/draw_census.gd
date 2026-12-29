# ИЗМЕНЕНО 27.12.2026: кто даёт команды рисования — считаем видимые GeometryInstance3D по типу и по имени
extends SceneTree
var t := 0.0
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	if t < 12.0 or current_scene == null:
		return false
	var by := {}
	var n := 0
	for gi in current_scene.find_children("*", "GeometryInstance3D", true, false):
		if not gi.is_visible_in_tree(): continue
		if gi is MeshInstance3D and gi.mesh == null: continue
		n += 1
		var surf := 1
		if gi is MeshInstance3D: surf = gi.mesh.get_surface_count()
		var nm := (String(gi.get_parent().get_parent().name).left(14) + ">" + String(gi.get_parent().name).rstrip("0123456789_@") + "/" + String(gi.name).rstrip("0123456789_@")).left(40) + " " + (str(gi.global_position.snapped(Vector3(10,10,10))) if gi.get_parent() == current_scene else "")
		var key := gi.get_class() + ":" + nm
		if not by.has(key): by[key] = [0, 0, 0]
		by[key][0] += 1
		by[key][1] += surf
		by[key][2] += 1 if gi.cast_shadow != 0 else 0
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a][1] > by[b][1])
	print("VISIBLE geom=", n)
	for k in keys.slice(0, 25): print("  ", k, " n=", by[k][0], " surf=", by[k][1], " shadow=", by[k][2])
	return true
