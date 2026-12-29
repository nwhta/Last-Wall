extends SceneTree
func _initialize() -> void:
	for f in ["zm_parasite", "zm_skeleton"]:
		var s: Node3D = load("res://assets/models/zombies/%s.glb" % f).instantiate()
		root.add_child(s)
		var sk: Skeleton3D = s.find_child("Skeleton3D", true, false)
		print(f, " skel scale ", sk.global_transform.basis.get_scale(), " bones ", sk.get_bone_count())
		for i in sk.get_bone_count():
			var n := sk.get_bone_name(i)
			if n.contains("Spine") or n.contains("Hips") or n.contains("Arm") or n.contains("UpLeg") or n.contains("Head"):
				var g := sk.global_transform * sk.get_bone_global_rest(i)
				print("  ", n, " pos ", g.origin.snapped(Vector3.ONE*0.01), " z ", g.basis.z.normalized().snapped(Vector3.ONE*0.01), " y ", g.basis.y.normalized().snapped(Vector3.ONE*0.01), " sc ", g.basis.get_scale().snapped(Vector3.ONE*0.01))
	quit()
