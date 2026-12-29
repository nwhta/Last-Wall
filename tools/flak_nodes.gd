extends SceneTree
func _initialize() -> void:
	var m: Node3D = load("res://assets/models/towers/twr_flak.glb").instantiate()
	root.add_child(m)
	for k in 4:
		var b = m.find_child("Barrel_%d" % k, true, false)
		print("B", k, " ", b.position if b else null)
	quit()
