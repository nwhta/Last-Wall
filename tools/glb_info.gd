extends SceneTree
func _initialize() -> void:
	var path := OS.get_environment("GLB")
	var m: Node = load(path).instantiate()
	root.add_child(m)
	for s in m.find_children("*", "Skeleton3D", true, false):
		print("SKEL bones=", s.get_bone_count(), " first=", [s.get_bone_name(0), s.get_bone_name(min(5, s.get_bone_count()-1))])
	for a in m.find_children("*", "AnimationPlayer", true, false):
		print("ANIMS ", a.get_animation_list())
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		print("MESH ", mi.name, " aabb=", mi.get_aabb().size, " surf=", mi.mesh.get_surface_count())
	quit()
