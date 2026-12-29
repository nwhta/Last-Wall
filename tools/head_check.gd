# ИЗМЕНЕНО 29.12.2026 (новый файл): у каждой турели есть поворотная голова (Head) и сколько видимых сеток на ней
extends SceneTree
func _initialize() -> void:
	for n in ["cannon","flak","flamer","gatling","gauss","shotgun","tesla"]:
		var m: Node = load("res://assets/models/towers/twr_%s.glb" % n).instantiate()
		root.add_child(m)
		var h = m.find_child("Head", true, false)
		var all := m.find_children("*", "MeshInstance3D", true, false).size()
		var under := h.find_children("*", "MeshInstance3D", true, false).size() if h else 0
		print(n, " head=", h != null, " meshes_under_head=", under, "/", all, " muzzle=", m.find_child("Muzzle", true, false) != null)
	quit()
