# ИЗМЕНЕНО 27.12.2026: перепись сеток в бою — что съедает треугольники (имя сетки → штук, треугольников всего)
extends SceneTree
var t := 0.0
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	if t < 10.0 or current_scene == null:
		return false
	var stat := {}
	for mi in current_scene.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree() or mi.mesh == null: continue
		var tris := 0
		for s in mi.mesh.get_surface_count():
			var a = mi.mesh.surface_get_arrays(s)
			var idx = a[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx else a[Mesh.ARRAY_VERTEX].size()) / 3
		var key := String(mi.get_parent().name) + "/" + String(mi.name)
		key = key.left(40)
		if not stat.has(key): stat[key] = [0, 0, mi.cast_shadow]
		stat[key][0] += 1
		stat[key][1] += tris
	var keys := stat.keys()
	keys.sort_custom(func(a, b): return stat[a][1] > stat[b][1])
	var total := 0
	for k in keys: total += stat[k][1]
	print("TOTAL tris=", total, " meshes=", keys.size())
	for k in keys.slice(0, 22): print("  ", k, " n=", stat[k][0], " tris=", stat[k][1], " shadow=", stat[k][2])
	return true
