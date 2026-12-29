# Просмотр моделей из assets/models/toy: env MODELS="a,b,c", ставит в ряд, камера 3/4, снимок
extends SceneTree
var t := 0.0
func _initialize() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.6, 0.75)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.55
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.shadow_enabled = true
	w.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.55, 0.7, 0.4)
	ground.material_override = gm
	w.add_child(ground)
	var names := OS.get_environment("MODELS").split(",")
	var x := 0.0
	var size := float(OS.get_environment("SIZE")) if OS.get_environment("SIZE") != "" else 4.0
	var yaw := float(OS.get_environment("YAW")) if OS.get_environment("YAW") != "" else 0.6
	for n in names:
		var m: Node3D = load(("res://assets/models/%s.glb" % n) if n.contains("/") else ("res://assets/models/toy/%s.glb" % n)).instantiate()
		var aabb := AABB()
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			aabb = (mi as MeshInstance3D).get_aabb()
		var k := size / maxf(aabb.size.x, maxf(aabb.size.z, aabb.size.y))
		m.scale = Vector3.ONE * k
		m.rotation.y = yaw
		m.position = Vector3(x, 0, 0)
		w.add_child(m)
		x += size * 1.4
	var cam := Camera3D.new()
	var cx := (x - size * 1.4) / 2.0
	cam.position = Vector3(cx, size * 1.6, size * 2.6 + x * 0.25)
	w.add_child(cam)
	cam.look_at(Vector3(cx, size * 0.35, 0))
func _process(d: float) -> bool:
	t += d
	if t > 1.0:
		root.get_texture().get_image().save_png("/tmp/wht/models.png")
		return true
	return false
