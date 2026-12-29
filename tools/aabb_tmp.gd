extends SceneTree
func _initialize() -> void:
	for p in ["res://assets/models/towers/twr_tesla.glb", "res://assets/models/towers/twr_cannon.glb"]:
		var m: Node3D = load(p).instantiate()
		root.add_child(m)
		var box := AABB(); var first := true
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			box = b if first else box.merge(b); first = false
		var mz = m.find_child("Muzzle", true, false)
		print(p, " box=", box, " muzzle=", mz.global_position if mz else null)
	quit()
