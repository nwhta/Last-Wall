# ИЗМЕНЕНО 28.12.2026, 19:40: ИКОНКА ТУРЕЛИ из настоящей модели боя (Никита: «иконка дробовика игрушечная»).
#   Ставим турель нужного вида на стену, копируем её модель в отдельный маленький мир (SubViewport с прозрачным фоном),
#   свет как в бою, камера 3/4 сверху — и сохраняем 512×512. Так иконка точно совпадает с турелью, которую игрок видит в бою.
#   Запуск: KIND=2 OUT=tower_shotgun_real tools/turret_icon.gd
extends SceneTree
var t := 0.0
var step := 0
var vp: SubViewport
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null or not g.has_method("_replace_slot"):
		return t > 30.0
	if step == 0 and t > 2.0:
		step = 1
		g._replace_slot(1, int(OS.get_environment("KIND")))
	elif step == 1 and t > 5.0:
		step = 2
		var hs: Array = g.get_tree().get_nodes_in_group("heroes")
		var h: Node3D = null
		for x in hs:
			if int(x.kind) == int(OS.get_environment("KIND")):
				h = x
		var copy: Node3D = h.duplicate(0)
		copy.set_script(null)
		vp = SubViewport.new()
		vp.size = Vector2i(512, 512)
		vp.transparent_bg = true
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		vp.add_child(copy)
		copy.global_transform = Transform3D.IDENTITY
		var box := AABB()
		var first := true
		for mi in copy.find_children("*", "VisualInstance3D", true, false):
			if not mi.visible or mi is Label3D or mi is Sprite3D:
				continue
			var b: AABB = mi.global_transform * mi.get_aabb()
			if b.size.length() > 12.0:
				continue
			box = b if first else box.merge(b)
			first = false
		var c := box.get_center()
		var r := box.size.length() * 0.5
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-45, -35, 0)
		sun.light_energy = 1.4
		vp.add_child(sun)
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-20, 150, 0)
		fill.light_energy = 0.45
		vp.add_child(fill)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_CLEAR_COLOR
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.55, 0.57, 0.6)
		env.environment.ambient_light_energy = 0.6
		vp.add_child(env)
		var cam := Camera3D.new()
		cam.fov = 30
		vp.add_child(cam)
		var dir := Vector3(0.75, 0.62, 1.0).normalized()
		cam.look_at_from_position(c + dir * r / tan(deg_to_rad(15.0)) * 1.05, c, Vector3.UP)
	elif step == 2 and t > 6.0:
		var img := vp.get_texture().get_image()
		img.save_png("/tmp/wht/%s.png" % OS.get_environment("OUT"))
		return true
	return false
