# ИЗМЕНЕНО 29.12.2026 (новый файл): у Теслы на стене есть разряды — сколько отрезков горит в разные кадры
extends SceneTree
var t := 0.0
var n := 0
var seen := []
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.has_method("_replace_slot"):
		return t > 30.0
	if n == 0 and t > 2.0:
		n = 1
		g._replace_slot(1, 1)
	if n == 1 and t > 2.5:
		for h in g.get_tree().get_nodes_in_group("heroes"):
			if h.kind == 1:
				var lit := 0
				for mi in h._crackle:
					if mi.visible: lit += 1
				seen.append(lit)
				if seen.size() == 1:
					var hr = h._model.find_child("HeadReal", true, false)
					print("TESLA pos=", h.global_position, " scale=", h.scale, " muzzle=", h._muzzle.global_position, " headreal=", hr != null, " vis=", h.is_visible_in_tree())
					if hr:
						for mi in hr.find_children("*", "MeshInstance3D", true, false): print("  mesh ", mi.name, " vis=", mi.is_visible_in_tree(), " gpos=", mi.global_position, " gscale=", mi.global_transform.basis.get_scale(), " aabb=", mi.get_aabb())
	if seen.size() >= 60:
		print("LIT per frame: ", seen)
		return true
	return t > 40.0
