extends SceneTree
func _initialize() -> void:
	for n in ["cannon","flak","flamer","gatling","gauss","shotgun"]:
		var m: Node = load("res://assets/models/towers/twr_%s.glb" % n).instantiate()
		var names := []
		for c in m.find_children("*", "Node3D", true, false):
			names.append("%s(%s)" % [c.name, c.get_parent().name])
		print(n, ": ", " ".join(names))
	quit()
