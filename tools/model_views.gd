# ИЗМЕНЕНО 29.12.2026, 19:45 (новый файл; Никита: «показывай мне здание со всех 4 сторон, будем делать вместе»).
# СНИМОК ЗДАНИЯ С 4 СТОРОН: ставит одно здание (как на базе — с движущейся частью и материалом) на серую землю
#   под солнцем и фотографирует спереди, справа, сзади и слева камерой под 35° сверху. Склеивает 2×2 в один PNG.
#   Запуск: MODEL=power T=120 RES=800x800 /tmp/gd6.sh -s res://tools/model_views.gd  →  /tmp/wht/views_<MODEL>.png
extends SceneTree
var t := 0.0
var shots: Array = []
var step := 0
var cam: Camera3D
var pivot := Vector3.ZERO
var dist := 9.0
var height := 3.0
var sun: DirectionalLight3D

func _initialize() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.32, 0.34, 0.37)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.57, 0.62)
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	w.add_child(env)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	w.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.44, 0.42)
	ground.material_override = gm
	w.add_child(ground)
	var C = load("res://scripts/castle/castle.gd").new()
	var name := OS.get_environment("MODEL")
	var m: Node3D
	# ИЗМЕНЕНО 29.12.2026 21:10: GLB=res://… — показать чужую готовую модель (например, от ChatGPT) как есть
	if OS.get_environment("GLB") != "":
		m = (load(OS.get_environment("GLB")) as PackedScene).instantiate()
	else:
		m = C._make_bld3(name, float(OS.get_environment("SIZE")) if OS.get_environment("SIZE") != "" else 5.0)
	w.add_child(m)
	# CLAY=1 — показать только форму: все детали одним серым матовым материалом, без текстур
	if OS.get_environment("CLAY") != "":
		# тот же шейдер зданий, только картинка — ровный серый цвет: форма, тени и рельеф видны так же, как в игре
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.62, 0.62, 0.6))
		var clay := ShaderMaterial.new()
		clay.shader = load("res://scripts/castle/building.gdshader")
		clay.set_shader_parameter("albedo_tex", ImageTexture.create_from_image(img))
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = clay
		e.ambient_light_energy = 0.6
		sun.shadow_enabled = OS.get_environment("NOSHADOW") == ""
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam = Camera3D.new()
	cam.fov = 38
	w.add_child(cam)

	# размер здания → расстояние камеры
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	pivot = box.get_center()
	# HUMAN=1 — для масштаба: человек на земле перед входом и (если есть) на балконе второго этажа
	if OS.get_environment("HUMAN") != "":
		var Real = load("res://scripts/castle/sheet_building.gd")
		var base := m.find_child("base", true, false) as MeshInstance3D
		if base == null:                                  # чужая модель: берём первую сетку
			base = m.find_children("*", "MeshInstance3D", true, false)[0]
		var faces: PackedVector3Array = base.mesh.get_faces()
		var xf: Transform3D = base.global_transform
		for i in faces.size():
			faces[i] = xf * faces[i]
		var man1: Node3D = Real.real("man_soldier", 1.8, true)
		man1.position = Vector3(box.get_center().x + 1.2, 0, box.position.z - 0.6)
		w.add_child(man1)
		# балкон: точка чуть позади перил, по центру фасада — самая высокая поверхность ниже 4 м
		var bz := box.position.z + float(OS.get_environment("BALCONY_Z") if OS.get_environment("BALCONY_Z") != "" else "0.6")
		var by := -1.0
		for k in range(0, faces.size(), 3):
			var a2 := Vector2(faces[k].x, faces[k].z)
			var b2 := Vector2(faces[k + 1].x, faces[k + 1].z)
			var c2 := Vector2(faces[k + 2].x, faces[k + 2].z)
			var q := Vector2(box.get_center().x - 1.0, bz)
			var d1 := (b2 - a2).cross(q - a2)
			var d2 := (c2 - b2).cross(q - b2)
			var d3 := (a2 - c2).cross(q - c2)
			if (d1 >= 0 and d2 >= 0 and d3 >= 0) or (d1 <= 0 and d2 <= 0 and d3 <= 0):
				var y := maxf(faces[k].y, maxf(faces[k + 1].y, faces[k + 2].y))
				if y > 1.0 and y < 4.0 and y > by:
					by = y                                # самый высокий пол ниже 4 м в точке у перил — пол балкона (под ним козырёк)
		if by > 0.5:
			var man2: Node3D = Real.real("man_officer", 1.8, true)
			man2.position = Vector3(box.get_center().x - 1.0, by, bz)
			w.add_child(man2)
	dist = maxf(box.size.length() * 1.35, 5.0)


func _process(d: float) -> bool:
	t += d
	if step < 4 and t > 1.0 + step * 0.6:
		# перед здания смотрит в −Z: 0 — спереди, 1 — справа (+X), 2 — сзади, 3 — слева (−X)
		var side: Vector3 = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][step]
		if step == 3 and OS.get_environment("TOPVIEW") != "":
			# ИЗМЕНЕНО 21:10: TOPVIEW=1 — четвёртый снимок строго СВЕРХУ (перед здания внизу картинки)
			cam.look_at_from_position(pivot + Vector3(0, dist * 1.1, 0), pivot, Vector3(0, 0, 1))
		else:
			cam.look_at_from_position(pivot + side * dist + Vector3(0, dist * 0.55, 0), pivot, Vector3.UP)
		# солнце — сбоку-сверху от камеры (свет на ту сторону, что видим, и тени видны)
		sun.look_at_from_position(pivot + side * 8.0 + Vector3(0, 12.0, 0) + side.cross(Vector3.UP) * 6.0, pivot, Vector3.UP)
	if step < 4 and t > 1.3 + step * 0.6:
		shots.append(root.get_texture().get_image())
		step += 1
	if step == 4:
		var s: Vector2i = shots[0].get_size()
		var out: Image = Image.create(s.x * 2, s.y * 2, false, shots[0].get_format())
		for i in 4:
			out.blit_rect(shots[i], Rect2i(Vector2i.ZERO, s), Vector2i((i % 2) * s.x, (i / 2) * s.y))
		out.save_png("/tmp/wht/views_%s%s.png" % [OS.get_environment("MODEL"), "_clay" if OS.get_environment("CLAY") != "" else ""])
		return true
	return false
