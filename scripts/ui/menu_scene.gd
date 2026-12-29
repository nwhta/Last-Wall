# menu_scene.gd — ИЗМЕНЕНО 24.12.2026, 05:05 (Никита: «главное меню: наверху LAST WALL, под ним бетонная стена,
#   усеянная трупами зомби; перед ней противотанковые ежи и колючка; стена в дырках от пуль, крови и
#   царапинах; у ворот на земле — куча стреляных гильз»).
# Это НАСТОЯЩАЯ 3D-сцена (как бой), но в отдельном маленьком мире: SubViewport с own_world_3d —
#   своё небо, свет и туман, не мешает базе. Камера стоит на поле и смотрит на стену снизу-вверх.
#   • стена — та же модель, что в бою (env_castle_wall.glb);
#   • трупы — зомби Mixamo, анимация смерти поставлена на последний кадр и заморожена;
#   • лужи крови, дырки от пуль, кровь и царапины на стене — Decal (картинка «проецируется» на стену
#     и землю, как наклейка); сами картинки рисуются кодом в Image один раз;
#   • ежи — три скрещённые балки; колючка — витки (тор), растянутые в ряд;
#   • гильзы — один MultiMesh из 260 маленьких латунных цилиндров (1 команда отрисовки).
# Камера медленно «дышит» — сцена не мёртвая картинка.
extends SubViewportContainer

const Maps = preload("res://scripts/td/maps.gd")
const Effects = preload("res://scripts/td/effects.gd")   # ИЗМЕНЕНО 07:05: звук удара по воротам
const ZOMBIES := ["res://assets/models/zombies/zm_parasite.glb", "res://assets/models/zombies/zm_skeleton.glb", "res://assets/models/zombies/zm_survivor.glb"]
var _vp: SubViewport
var _cam: Camera3D
var _world: Node3D
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _front := 1.0           # Z лицевой стороны стены (считается в _build_wall)


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)
	_rng.randomize()
	_build_env()
	_build_ground()
	_build_wall()
	_build_town()       # ИЗМЕНЕНО 24.12, 05:50: за стеной — мирная жизнь
	_build_gate_damage()   # ИЗМЕНЕНО 24.12, 07:00: ворота в дырках, когтях и крови
	_build_defences()
	_build_corpses()
	_build_wall_soldiers()
	_build_casings()
	Look.add_normals(_world)   # ИЗМЕНЕНО 24.12, 19:10: рельеф стене, воротам, земле и домам (look.gd)
	_cam = Camera3D.new()
	_cam.fov = 52.0
	_vp.add_child(_cam)
	_cam.current = true
	_place_camera()


# ИЗМЕНЕНО 24.12, 05:45: hub.gd выключает сцену, когда главное меню не открыто — тогда её 3D-мир не рисуется
func set_active(on: bool) -> void:
	if _vp:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	set_process(on)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	_place_camera()
	_door_hit_check()
	_update_smoker(delta)
	_update_sniper(delta)


func _place_camera() -> void:
	# камера на поле, на высоте человека, смотрит на стену; чуть покачивается
	# ИЗМЕНЕНО 24.12, 07:20 (Никита: «камера должна плавно качаться туда-сюда и немного вверх-вниз, не сильно»):
	#   «дыхание» камеры — сумма двух медленных синусов по каждой оси (период 9–20 с), размах ~25 см,
	#   плюс точка, куда она смотрит, тоже плывёт (чуть меньше) — получается лёгкое покачивание головы.
	#   При ударе по воротам — мягкий «толчок» (_cam_kick), который плавно затухает за ~0.6 с.
	var dx := sin(_t * 0.55) * 0.22 + sin(_t * 0.31 + 1.0) * 0.12
	var dy := sin(_t * 0.43 + 0.5) * 0.1 + sin(_t * 0.7) * 0.05
	_cam_kick = move_toward(_cam_kick, 0.0, get_process_delta_time() * 1.8)
	var kick := sin(_t * 30.0) * 0.035 * _cam_kick * _cam_kick
	_cam.position = Vector3(dx, 2.3 + dy + kick, -14.5)
	_cam.look_at(Vector3(dx * 0.4, 4.4 + dy * 0.5, 4.0))


func _build_env() -> void:
	var env := Environment.new()
	# ИЗМЕНЕНО 24.12, 05:50 (Никита: «LAST WALL — в синем небе; серый фон разделить: наверху синее небо»):
	#   процедурное небо: сверху насыщенно-синее, к горизонту светлее и теплее (закат за стеной).
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.08, 0.24, 0.58)
	sky_mat.sky_horizon_color = Color(0.45, 0.58, 0.75)
	sky_mat.sky_curve = 0.25
	sky_mat.ground_horizon_color = Color(0.4, 0.38, 0.36)
	sky_mat.ground_bottom_color = Color(0.2, 0.18, 0.17)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.42, 0.42)
	env.ambient_light_energy = 0.45   # ИЗМЕНЕНО 24.12, 18:00: 0.6 → 0.45, тени глубже
	env.fog_light_color = Color(0.45, 0.55, 0.7)
	# ИЗМЕНЕНО 24.12, 18:00: общий вид (Look): у стены и трупов дымки нет вовсе, город вдали — в лёгкой (до 60%)
	Look.apply(env, 25.0, 160.0, 0.6, 1.12, 1.12, 1.0)
	# ИЗМЕНЕНО 26.12.2026, 18:40 (Никита: «в главном меню землю и модели улучшить»): модели и земля тонули в темноте. Небо оставили
	#   синим (как решили раньше), а света втрое больше: видны бетон, ворота, форма солдат и земля.
	env.ambient_light_color = Color(0.6, 0.56, 0.58)
	env.ambient_light_energy = 1.3
	env.tonemap_exposure = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.78, 0.6)                # закатный тёплый свет сбоку
	sun.light_energy = 2.4
	sun.rotation_degrees = Vector3(-28, -140, 0)
	sun.shadow_enabled = true
	_world.add_child(sun)
	# ИЗМЕНЕНО 26.12.2026, 19:20: прожекторы (SpotLight3D) убраны. Каждый предмет попадал под 0, 1 или 2 лампы, и видеокарта готовила для него
	#   отдельный шейдер на каждый случай: меню грузилось дольше всего остального. Света хватает от солнца и заливки.


func _build_ground() -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	g.mesh = pm
	g.material_override = Maps._field("t3_ground_dry_dirt", 4.0, Color(0.8, 0.74, 0.68))   # ИЗМЕНЕНО 26.12.2026, 18:40: та же земля, что в бою (трава, глина)
	#   # ИЗМЕНЕНО 25.12, 01:10: земля ChatGPT (задание 3)
	_world.add_child(g)
	# лужи крови на земле
	for k in 9:
		_decal(_blood_tex(k), Vector3(_rng.randf_range(-7, 7), 0, _rng.randf_range(-9, 1)), Vector3(2.4, 1.0, 2.4) * _rng.randf_range(0.6, 1.4), Vector3.ZERO)


func _build_wall() -> void:
	var wall: Node3D = load("res://assets/models/env/env_castle_wall.glb").instantiate()
	wall.position = Vector3(0, 0, 4.5)
	_world.add_child(wall)
	# ИЗМЕНЕНО 24.12, 05:50: где лицевая сторона стены — по габаритам модели (минимальный Z всех её частей)
	_front = 99.0
	for mi in wall.find_children("*", "MeshInstance3D", true, false):
		var a: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		_front = minf(_front, a.position.z)
	var mt = load("res://scripts/td/gate.gd")
	# текстуры стены — те же, что в бою (gate.gd: TEXTURES по именам материалов)
	var gate_like = mt.new()
	gate_like._apply_textures(wall)
	gate_like.free()
	# стена изрешечена: дырки от пуль, кровь, царапины (Decal направлен «в стену», то есть по +Z)
	var face := Vector3(-PI / 2, 0, 0)                     # проекция вдоль +Z — «в стену»
	for k in 70:
		_decal(_hole_tex(), Vector3(_rng.randf_range(-9, 9), _rng.randf_range(0.6, 5.5), _front), Vector3(0.35, 8.0, 0.35) * _rng.randf_range(0.6, 1.3), face)
	for k in 10:
		_decal(_blood_tex(k + 20), Vector3(_rng.randf_range(-8, 8), _rng.randf_range(0.5, 4.0), _front), Vector3(1.8, 8.0, 2.4) * _rng.randf_range(0.6, 1.3), face)
	for k in 14:
		_decal(_scratch_tex(k), Vector3(_rng.randf_range(-8, 8), _rng.randf_range(0.6, 3.2), _front), Vector3(1.6, 8.0, 1.2), face)


# ИЗМЕНЕНО 24.12, 07:00 (Никита: «ворота должны быть усеяны пулями, царапинами, кровью, пятнами»):
#   поверх створок ворот — плоские картинки (видны в любой графике, не только в Decal):
#   ~45 дырок от пуль (больше в середине — туда целились), очереди наискось, ~10 следов когтей
#   внизу (там, где бьёт зомби), 6 кровавых брызг с потёками, ржавые/грязные пятна.
#   Всё несимметрично (случайно при каждом входе).
var _door: Node3D                 # ИЗМЕНЕНО 07:05: створки — отдельный узел, чтобы шатались от ударов
var _door_anim: AnimationPlayer   # анимация зомби, который бьёт в ворота
var _door_hit_name := ""
var _last_hit_t := 0.0
var _cam_kick := 0.0
const DOOR_HIT_AT := 0.42          # в какой доле анимации удара кулаки касаются ворот
# ИЗМЕНЕНО 07:15 (Никита: «ворота выдвинуты на меня и от них тень»): глубину взял из самой модели —
#   настоящие створки (материал Container) стоят на 1.35 м глубже лицевой стороны стены (z = 2.5).
#   Наша створка теперь ровно на их месте (лицом на 1 см впереди, без тени) — не торчит вперёд.
const DOOR_DEPTH := 1.405  # ИЗМЕНЕНО 07:25 (Никита: «утопи глубже»): лицо створки — всего на 0.5 см впереди настоящей

func _build_gate_damage() -> void:
	# ИЗМЕНЕНО 24.12, 07:05 (Никита: «ворота при каждом ударе шатаются — бум-бум; синхронно со звуком»):
	#   стена — один цельный меш, створки в нём не сдвинуть. Поэтому поверх створок кладём СВОИ створки —
	#   тонкая плита тем же материалом (Container из модели стены), и все дырки/кровь на воротах — её дети.
	#   Шатаем эту плиту; качается вместе со всеми следами.
	var wall_mesh := _world.find_child("BaseWall", true, false) as MeshInstance3D
	var door_mat: Material = null
	if wall_mesh:
		for i in wall_mesh.mesh.get_surface_count():
			var m := wall_mesh.get_active_material(i)
			if m and m.resource_name == "Container":
				door_mat = m
	_door = Node3D.new()
	_door.position = Vector3(0, 0, _front + DOOR_DEPTH)
	_world.add_child(_door)
	var plate := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(2.92, 2.64, 0.12)      # чуть меньше проёма — края не заходят на раму
	plate.mesh = pb
	plate.material_override = door_mat if door_mat else Maps._mat(Color(0.3, 0.42, 0.3))
	plate.position = Vector3(0, 1.33, 0)
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_door.add_child(plate)
	var z := -0.065
	var holes := _flat_mat(_hole_tex(), Color(1, 1, 1))
	for k in 45:
		var x := _rng.randfn(0.0, 0.7)
		var y := clampf(_rng.randfn(1.4, 0.55), 0.2, 2.55)
		_quad(holes, Vector3(clampf(x, -1.4, 1.4), y, z), _rng.randf_range(0.12, 0.2), _door)
	for b in 2:                                         # очереди: цепочка дырок наискось
		var p := Vector3(_rng.randf_range(-1.3, 0.2), _rng.randf_range(1.0, 2.5), z)
		var step := Vector3(_rng.randf_range(0.18, 0.28), _rng.randf_range(-0.12, 0.12), 0)
		for i in 7:
			_quad(holes, p + step * i, 0.14, _door)
	for k in 10:                                        # когти внизу
		var sm := _flat_mat(_scratch_tex(k), Color(1, 1, 1))
		var q := _quad(sm, Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(0.4, 1.6), z - 0.005), _rng.randf_range(0.5, 0.9), _door)
		q.rotation.z = _rng.randf_range(-1.2, 1.2)
	for k in 6:
		var bx := _rng.randf_range(-1.2, 1.2)
		var by := _rng.randf_range(0.6, 2.3)
		_blood_quad(Vector3(bx, by, z - 0.01), _rng.randf_range(0.5, 0.9), k + 80, Vector2.ONE, _door)
		_blood_quad(Vector3(bx, by - 0.45, z - 0.01), 0.3, k + 83, Vector2(0.4, 1.6), _door)
	var grime := _flat_mat(_blood_tex(99), Color(0.25, 0.2, 0.15, 0.5))   # грязь/копоть — та же клякса, но бурая и полупрозрачная
	for k in 5:
		_quad(grime, Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(0.2, 0.9), z - 0.006), _rng.randf_range(0.6, 1.2), _door)


func _flat_mat(tex: Texture2D, tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _quad(mat: Material, pos: Vector3, size: float, parent: Node3D = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	m.mesh = q
	m.material_override = mat
	m.position = pos
	m.rotation.y = PI
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else _world).add_child(m)
	return m


func _build_defences() -> void:
	var steel := Maps._tex("tex_metal_rust", 1.5, Color(0.55, 0.45, 0.4))
	# противотанковые ежи: 3 балки, каждая наклонена по-своему — «звёздочка» на земле
	for k in 6:
		var root := Node3D.new()
		# ИЗМЕНЕНО 06:35: ежи — по бокам (|x| > 3.5), середина открыта: видно ворота, сетку и трупы
		var side := -1.0 if k < 3 else 1.0
		root.position = Vector3(side * (2.6 + (k % 3) * 2.2) + _rng.randf_range(-0.3, 0.3), 0.75, -7.0 + _rng.randf_range(-1.0, 1.0))
		root.rotation.y = _rng.randf() * TAU
		_world.add_child(root)
		for b in 3:
			var beam := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.16, 2.2, 0.16)
			beam.mesh = bm
			beam.material_override = steel
			var basis := Basis()
			match b:
				0: basis = Basis(Vector3(0, 0, 1), deg_to_rad(55))
				1: basis = Basis(Vector3(1, 0, 0), deg_to_rad(55))
				2: basis = Basis(Vector3(0, 1, 0), deg_to_rad(45)) * Basis(Vector3(0, 0, 1), deg_to_rad(-55))
			beam.basis = basis
			root.add_child(beam)
	# колючая проволока: витки (тор) в ряд вдоль стены, на колышках
	var wire := StandardMaterial3D.new()
	wire.albedo_color = Color(0.35, 0.34, 0.33)
	wire.metallic = 0.7
	wire.roughness = 0.5
	for k in 22:
		var coil := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.42
		t.outer_radius = 0.46
		t.rings = 16
		t.ring_segments = 4
		coil.mesh = t
		coil.material_override = wire
		coil.position = Vector3(-10.5 + k * 1.0, 0.45, -3.2 + sin(k * 0.7) * 0.15)
		coil.rotation = Vector3(0, 0, PI / 2) + Vector3(_rng.randf_range(-0.2, 0.2), 0, 0)
		_world.add_child(coil)
	# ИЗМЕНЕНО 24.12, 05:50 (Никита: «на кольцах нет колючек»): шипы — 4 коротких «иголки» крестом через
	#   каждые 20° по каждому витку. Все шипы — ОДИН MultiMesh (≈ 1600 штук = 1 команда отрисовки).
	var barb := BoxMesh.new()
	barb.size = Vector3(0.025, 0.025, 0.17)
	barb.material = wire
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = barb
	var xf: Array = []
	for k in 22:
		var cx := -10.5 + k * 1.0
		var cz := -3.2 + sin(k * 0.7) * 0.15
		for a in 18:
			var ang := TAU * a / 18.0
			var p := Vector3(cx, 0.45 + cos(ang) * 0.44, cz + sin(ang) * 0.44)
			for d in 2:
				var b := Basis(Vector3(1, 0, 0), ang) * Basis(Vector3(0, 1, 0), PI / 4 + d * PI / 2)
				xf.append(Transform3D(b, p))
	# ИЗМЕНЕНО 24.12, 06:15 (Никита: «между колючками — сетка, а на сетке ещё колючки»):
	#   сетка-рабица (картинка ChatGPT 28_chain_link с прозрачностью) высотой 1.6 м по линии колец,
	#   на столбиках; поверху — ещё 2 нити колючки (шипы ниже добавляются и на них).
	var mesh_mat := StandardMaterial3D.new()
	mesh_mat.albedo_texture = load("res://assets/textures/tex_chain_link.png")
	mesh_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mesh_mat.alpha_scissor_threshold = 0.4
	mesh_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_mat.uv1_scale = Vector3(14.0, 1.0, 1.0)
	mesh_mat.metallic = 0.6
	# ИЗМЕНЕНО 24.12, 06:30 (Никита: «сетка потрёпанная: где-то дырки, где-то кровь; на ней висит труп справа,
	#   кожа, кровь»): сетка теперь из 11 пролётов по 2 м, и у каждого своя судьба:
	#     целый; с ДЫРОЙ (пролёт собран из двух кусков с проёмом посередине, края дыры загнуты);
	#     ПРОВИСШИЙ (наклонён к полю); один пролёт ВЫРВАН и лежит на земле.
	#   Кровь на сетке — плоские картинки-брызги прямо перед ней (видны в любой графике), ниже — потёки.
	mesh_mat.uv1_scale = Vector3(2.0, 1.0, 1.0)            # один пролёт = 2 м = 2 повтора картинки
	var fates := ["ok", "hole", "ok", "sag", "hole", "ok", "down", "ok", "hole", "sag", "ok"]
	for k in fates.size():
		var cx := -10.0 + k * 2.0
		match fates[k]:
			"ok":
				_fence_piece(mesh_mat, Vector3(cx, 0.8, -3.0), Vector2(2.0, 1.6), 0.0)
			"sag":
				_fence_piece(mesh_mat, Vector3(cx, 0.75, -3.15), Vector2(2.0, 1.55), 0.28)
			"hole":
				# дыра: верх цел, низ — два узких куска по краям, в середине проём ~1 м высотой
				_fence_piece(mesh_mat, Vector3(cx, 1.3, -3.0), Vector2(2.0, 0.6), 0.0)
				_fence_piece(mesh_mat, Vector3(cx - 0.75, 0.5, -3.0), Vector2(0.5, 1.0), 0.0)
				_fence_piece(mesh_mat, Vector3(cx + 0.8, 0.5, -3.05), Vector2(0.4, 1.0), 0.2)
				var flap := _fence_piece(mesh_mat, Vector3(cx + 0.1, 0.75, -3.25), Vector2(0.6, 0.5), 0.9)   # отогнутый край дыры
				flap.rotation.z = 0.3
			"down":
				var lying := _fence_piece(mesh_mat, Vector3(cx + 0.3, 0.04, -3.9), Vector2(2.0, 1.6), PI / 2 - 0.05)
				lying.rotation.y = PI + 0.15
	# кровь на сетке и потёки
	for k in 8:
		var bx := _rng.randf_range(-2.6, 2.6)     # ИЗМЕНЕНО 06:45: экран узкий (портрет) — кровь там, где её видно
		var by := _rng.randf_range(0.4, 1.4)
		_blood_quad(Vector3(bx, by, -3.04), _rng.randf_range(0.4, 0.8), k)
		if _rng.randf() < 0.6:
			_blood_quad(Vector3(bx, by - 0.35, -3.04), 0.25, k + 3, Vector2(0.35, 1.3))   # потёк вниз
	for k in 12:
		_box(Vector3(0.07, 1.8, 0.07), Vector3(-11.0 + k * 2.0, 0.9, -3.0), wire)
	for k in 22:
		for a in 6:                                # шипы по верху сетки
			xf.append(Transform3D(Basis(Vector3(0, 1, 0), a * PI / 3.0) * Basis(Vector3(1, 0, 0), PI / 2), Vector3(-10.5 + k * 1.0 + a * 0.16, 1.62, -3.0)))
			xf.append(Transform3D(Basis(Vector3(0, 1, 0), a * PI / 3.0 + 0.5) * Basis(Vector3(1, 0, 0), PI / 2), Vector3(-10.5 + k * 1.0 + a * 0.16, 1.4, -3.0)))
	# натянутая между кольцами нить: 2 прямых провода вдоль ряда + 2 поверх сетки
	for y in [0.2, 0.75, 1.4, 1.62]:
		var strand := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(22.0, 0.015, 0.015)
		strand.mesh = sm
		strand.material_override = wire
		strand.position = Vector3(0, y, -3.2 if y < 1.0 else -3.0)
		_world.add_child(strand)
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	_world.add_child(mmi)


# ИЗМЕНЕНО 24.12, 06:45: экран телефона узкий — у сетки камера видит только x ≈ −2.5…2.5 м, поэтому всё главное
#   (трупы, кровь) стоит в этой полосе; ежи — по краям кадра.
# ИЗМЕНЕНО 24.12, 05:50 (Никита: «2 трупа висят на колючке, 2 лежат несимметрично на земле, один долбится в дверь»;
#   «трупы висят в воздухе» — исправлено: после позы смерти тело опускаем на землю по самой низкой кости).
func _build_corpses() -> void:
	# лежат на земле — несимметрично: один у ежа слева, один ближе к центру-справа
	_corpse(0, Vector3(-1.6, 0, -7.0), 0.7, "death", 0.0)
	_corpse(1, Vector3(1.4, 0, -1.4), 2.4, "dying", 0.0)
	# висят на колючке: поза «умирающего» на последнем кадре, тело перегнуто через провод
	# ИЗМЕНЕНО 24.12, 06:30: на колючке слева — один; на СЕТКЕ справа — висит перегнувшись через верх
	_corpse(2, Vector3(1.9, 0.0, -4.2), PI * 0.3, "dying", 0.0)   # ИЗМЕНЕНО 06:50: у колючки слева — лежит на земле
	_hang_on_fence(0, Vector3(-1.6, 0, -3.0), 1.62)   # ИЗМЕНЕНО 06:55: висит на сетке животом (поза собрана по костям)
	# (камера смотрит на +Z, поэтому на экране «право» — это −X мира)
	# солнце светит из-за стены — повешенный в тени; подсвечиваем его тёплым светом со стороны поля
	# ИЗМЕНЕНО 26.12.2026, 19:20: настоящая лампа (OmniLight3D) убрана — см. _build_env
	# под ним по сетке — кровь, на проволоке — клочья кожи и одежды
	for k in 3:
		_blood_quad(Vector3(-1.6 + _rng.randf_range(-0.5, 0.5), 1.1 - k * 0.3, -3.04), 0.55, k + 7, Vector2(0.6, 1.0 + k * 0.4))
	_decal(_blood_tex(9), Vector3(-1.6, 0, -3.6), Vector3(2.2, 1.0, 1.8), Vector3.ZERO)
	var skin := Maps._mat(Color(0.55, 0.42, 0.36))
	var flesh := Maps._mat(Color(0.26, 0.04, 0.06))
	var rag := Maps._mat(Color(0.25, 0.27, 0.22))
	for k in 7:
		var x := -1.6 + _rng.randf_range(-0.9, 0.9) if k < 4 else _rng.randf_range(-2.5, 2.5)
		var piece := _box(Vector3(_rng.randf_range(0.035, 0.07), _rng.randf_range(0.08, 0.22), 0.012), Vector3(x, _rng.randf_range(0.9, 1.55), -3.06), [skin, flesh, rag][k % 3])
		piece.rotation.z = _rng.randf_range(-0.5, 0.5)
	# долбится в ворота — живой, анимация атаки по кругу
	var z := _zombie(1, Vector3(0.4, 0, _front + DOOR_DEPTH - 0.6), 0.0)   # ИЗМЕНЕНО 07:15: вплотную к створкам
	z.get_child(0).rotation.y = 0.0          # этот — лицом К СТЕНЕ (спиной к нам), бьёт в ворота
	var anim := z.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim:
		var name := "attack" if anim.has_animation("attack") else ("bite" if anim.has_animation("bite") else "")
		if name != "":
			var a := anim.get_animation(name)
			a.loop_mode = Animation.LOOP_LINEAR
			_strip_hips(a)
			anim.play(name)
			_door_anim = anim
			_door_hit_name = name


func _zombie(k: int, pos: Vector3, yaw: float) -> Node3D:
	var body: Node3D = load(ZOMBIES[k % 3]).instantiate()
	body.rotation.y = PI                    # модели Mixamo смотрят назад (как в enemy.gd)
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	root.add_child(body)
	_world.add_child(root)
	return root


# lift > 0 — тело поднято (висит на проволоке), tilt — дополнительный наклон (перегнуто через провод)
func _corpse(k: int, pos: Vector3, yaw: float, anim_name: String, lift: float, tilt: Vector3 = Vector3.ZERO) -> void:
	var root := _zombie(k, pos, yaw)
	root.rotation += tilt
	var anim := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim:
		var name := anim_name if anim.has_animation(anim_name) else ("death" if anim.has_animation("death") else "")
		if name != "":
			anim.play(name)
			anim.seek(anim.get_animation(name).length - 0.01, true)
			anim.pause()
	# ИЗМЕНЕНО 06:40: позу «умирающего» видеокарта не учитывает в габаритах — повешенного труп
	#   отсекало как «невидимого». Запас габаритов 3 м — его рисуют всегда, когда он в кадре.
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).extra_cull_margin = 3.0
	# на землю: самая низкая кость скелета → на высоту lift (+ чуть над землёй)
	var skel := root.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel:
		skel.force_update_all_bone_transforms() if skel.has_method("force_update_all_bone_transforms") else null
		var low := 99.0
		for b in skel.get_bone_count():
			low = minf(low, (skel.global_transform * skel.get_bone_global_pose(b)).origin.y)
		root.position.y += (lift + 0.06) - low
	if lift <= 0.0:
		_decal(_blood_tex(k + 40), Vector3(pos.x, 0, pos.z), Vector3(2.0, 1.0, 2.0), Vector3.ZERO)


func _strip_hips(a: Animation) -> void:
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with("Hips"):
			var first: Vector3 = a.track_get_key_value(t, 0)
			for key in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, key)
				a.track_set_key_value(t, key, Vector3(first.x, v.y, first.z))


# ИЗМЕНЕНО 24.12, 05:50: ЗА СТЕНОЙ — МИРНАЯ ЖИЗНЬ (несимметрично): жилой дом с горящими окнами слева,
#   водонапорная башня справа, низкий дом с трубой и дымом, антенна-мачта, деревья, бельевая верёвка.
func _build_town() -> void:
	var conc := Maps._tex("tex_concrete", 3.0, Color(0.7, 0.66, 0.6))
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color(1.0, 0.82, 0.5)
	lit.emission_enabled = true
	lit.emission = Color(1.0, 0.75, 0.4)
	lit.emission_energy_multiplier = 1.5
	var darkw := Maps._mat(Color(0.08, 0.09, 0.1))
	# жилой дом (5 этажей) слева-сзади
	_house(Vector3(-7.5, 0, 16.0), Vector3(8.0, 15.0, 6.0), conc, lit, darkw, 0.35)
	# низкий дом справа ближе, с трубой и дымом
	_house(Vector3(5.5, 0, 12.0), Vector3(7.0, 7.0, 5.0), Maps._tex("tex_concrete", 3.0, Color(0.62, 0.55, 0.5)), lit, darkw, 0.5)
	# ИЗМЕНЕНО 24.12, 07:25 (Никита): на углу левого (на экране) дома — гнездо из мешков с пулемётом,
	#   за ним курит пулемётчик; наверху правого высокого дома — снайпер смотрит в бинокль.
	#   (камера смотрит на +Z, поэтому «лево» на экране — это +X мира)
	_roof_mg_nest(Vector3(2.9, 7.3, 12.0 - 1.6))      # правый (на экране) угол левого дома — в кадре
	_roof_sniper(Vector3(-6.0, 15.3, 16.0 - 2.4))     # у правого края кадра, правее логотипа
	var chim := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.6, 2.2, 0.6)
	chim.mesh = cm
	chim.material_override = Maps._mat(Color(0.35, 0.25, 0.2))
	chim.position = Vector3(7.5, 8.0, 12.0)
	_world.add_child(chim)
	var smoke := CPUParticles3D.new()
	smoke.amount = 14
	smoke.lifetime = 4.0
	smoke.direction = Vector3.UP
	smoke.spread = 10.0
	smoke.initial_velocity_min = 0.6
	smoke.initial_velocity_max = 1.0
	smoke.gravity = Vector3(0.4, 0.15, 0)
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 2.6))
	smoke.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.85, 0.85, 0.85, 0.55))
	fade.set_color(1, Color(0.9, 0.9, 0.9, 0.0))
	smoke.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(1.2, 1.2)
	var qm := StandardMaterial3D.new()
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.vertex_color_use_as_albedo = true
	if ResourceLoader.exists("res://assets/textures/fx/fx_smoke.png"):
		qm.albedo_texture = load("res://assets/textures/fx/fx_smoke.png")
	q.material = qm
	smoke.mesh = q
	smoke.position = Vector3(7.5, 9.2, 12.0)
	_world.add_child(smoke)
	# водонапорная башня справа-сзади
	for lx in [-1.0, 1.0]:
		for lz in [-1.0, 1.0]:
			_box(Vector3(0.18, 12.0, 0.18), Vector3(11.5 + lx * 1.3, 6.0, 22.0 + lz * 1.3), Maps._mat(Color(0.4, 0.38, 0.36)))
	var tank := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 2.4
	tm.bottom_radius = 2.4
	tm.height = 3.2
	tank.mesh = tm
	tank.material_override = Maps._mat(Color(0.55, 0.6, 0.62))
	tank.position = Vector3(11.5, 13.6, 22.0)
	_world.add_child(tank)
	# антенна-мачта и деревья
	# ИЗМЕНЕНО 24.12, 06:15 (Никита: «что за красная черта — не надо»): красная мачта убрана
	var green := Maps._mat(Color(0.25, 0.4, 0.22))
	for p in [Vector3(-12.0, 0, 11.0), Vector3(1.8, 0, 10.0), Vector3(-3.5, 0, 12.5), Vector3(14.0, 0, 13.0)]:
		_box(Vector3(0.25, 2.2, 0.25), p + Vector3(0, 1.1, 0), Maps._mat(Color(0.3, 0.22, 0.15)))
		var crown := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.6
		sm.height = 2.8
		crown.mesh = sm
		crown.material_override = green
		crown.position = p + Vector3(0, 3.4, 0)
		_world.add_child(crown)
	# бельевая верёвка между жилым домом и деревом — бельё (разноцветные прямоугольники)
	for k in 5:
		_box(Vector3(0.5, 0.6, 0.02), Vector3(-2.8 + k * 0.6, 3.0, 12.4), Maps._mat([Color(0.8, 0.8, 0.75), Color(0.3, 0.45, 0.7), Color(0.75, 0.3, 0.25)][k % 3]))


func _house(pos: Vector3, size: Vector3, wall: Material, lit: Material, darkw: Material, lit_share: float) -> void:
	_box(size, pos + Vector3(0, size.y / 2.0, 0), wall)
	_box(Vector3(size.x + 0.3, 0.3, size.z + 0.3), pos + Vector3(0, size.y + 0.15, 0), Maps._mat(Color(0.3, 0.28, 0.27)))
	# ИЗМЕНЕНО 24.12, 06:15 (Никита: «балкончики на домах; на крышах военные с турелями, кривые ящики, мешки»):
	#   балконы — плита + перила на части окон (через этаж, вразнобой); на крыше — гнездо из мешков,
	#   турель (станина + ствол), солдат, 2–3 ящика, поставленные кое-как (повёрнуты, один на другом).
	var floors := int(size.y / 3.0)
	var rail := Maps._mat(Color(0.25, 0.25, 0.26))
	var slab := Maps._mat(Color(0.5, 0.48, 0.45))
	for f in range(1, floors):
		for c in int(size.x / 2.0):
			if _rng.randf() < 0.35:
				var bx := pos.x - size.x / 2.0 + 1.0 + c * 2.0
				var bz := pos.z - size.z / 2.0 - 0.45
				var by := pos.y + f * 3.0 + 0.1
				_box(Vector3(1.5, 0.12, 0.9), Vector3(bx, by, bz), slab)
				_box(Vector3(1.5, 0.7, 0.05), Vector3(bx, by + 0.4, bz - 0.43), rail)
	if true:
		return   # ИЗМЕНЕНО 07:25: крыши оформляются отдельно (_roof_mg_nest, _roof_sniper) — по просьбе Никиты
	var top := pos + Vector3(_rng.randf_range(-size.x * 0.25, size.x * 0.25), size.y + 0.3, -size.z * 0.25)
	var sand := Maps._tex("tex_op_sandbags", 1.0, Color(0.8, 0.75, 0.62))
	for k in 9:                                       # мешки полукругом, лицом к стене (−Z)
		var a := PI + (k - 4) * 0.33
		var bag := _box(Vector3(0.6, 0.28, 0.34), top + Vector3(sin(a) * 1.4, 0.14 + (0.28 if k % 2 == 0 else 0.0), cos(a) * 1.4), sand)
		bag.rotation.y = a
	var gun_mat := Maps._mat(Color(0.12, 0.13, 0.12))
	_box(Vector3(0.12, 0.9, 0.12), top + Vector3(0, 0.45, 0), gun_mat)                       # станина турели
	var barrel := _box(Vector3(0.1, 0.1, 1.5), top + Vector3(0, 0.95, -0.6), gun_mat)          # ствол на поле
	barrel.rotation.x = 0.12
	_box(Vector3(0.35, 0.3, 0.5), top + Vector3(0, 0.95, 0.05), gun_mat)                      # короб
	var soldier := Node3D.new()                                                                # солдат за турелью
	soldier.position = top + Vector3(0.35, 0, 0.6)
	_world.add_child(soldier)
	var olive := Maps._mat(Color(0.3, 0.33, 0.22))
	_part(soldier, Vector3(0.3, 0.8, 0.18), Vector3(0, 0.4, 0), olive)
	_part(soldier, Vector3(0.42, 0.55, 0.26), Vector3(0, 1.1, 0), Maps._mat(Color(0.2, 0.22, 0.16)))
	_part(soldier, Vector3(0.2, 0.22, 0.2), Vector3(0, 1.5, 0), Maps._mat(Color(0.62, 0.48, 0.38)))
	_part(soldier, Vector3(0.27, 0.13, 0.29), Vector3(0, 1.63, 0), olive)
	var crate_mat := Maps._mat(Color(0.36, 0.38, 0.25))
	for k in _rng.randi_range(2, 3):                    # ящики кое-как
		var cr := _box(Vector3(0.7, 0.45, 0.5), top + Vector3(-1.6 + k * 0.4, 0.22 + (0.45 if k == 2 else 0.0), 1.0 + k * 0.2), crate_mat)
		cr.rotation = Vector3(0, _rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.08, 0.08))
	var cols := int(size.x / 2.0)
	for f in floors:
		for c in cols:
			var w := lit if _rng.randf() < lit_share else darkw
			_box(Vector3(0.9, 1.1, 0.05), pos + Vector3(-size.x / 2.0 + 1.0 + c * 2.0, 1.6 + f * 3.0, -size.z / 2.0 - 0.02), w)


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	n.mesh = b
	n.material_override = mat
	n.position = pos
	_world.add_child(n)
	return n


# ИЗМЕНЕНО 24.12, 05:50 (Никита: «должны быть военные»): два солдата на стене — один целится вниз, другой смотрит вдаль
func _build_wall_soldiers() -> void:
	for p in [[Vector3(-4.2, 0, _front + 0.9), 0.25], [Vector3(5.6, 0, _front + 0.9), -0.15]]:
		var root := Node3D.new()
		root.position = p[0] + Vector3(0, 5.2, 0)
		root.rotation.y = p[1]
		_world.add_child(root)
		var olive := Maps._mat(Color(0.3, 0.33, 0.22))
		var vest := Maps._mat(Color(0.2, 0.22, 0.16))
		for sx in [-0.1, 0.1]:
			_part(root, Vector3(0.14, 0.82, 0.16), Vector3(sx, 0.41, 0), olive)
		_part(root, Vector3(0.45, 0.6, 0.28), Vector3(0, 1.13, 0), vest)
		_part(root, Vector3(0.2, 0.22, 0.2), Vector3(0, 1.53, 0), Maps._mat(Color(0.62, 0.48, 0.38)))
		_part(root, Vector3(0.27, 0.13, 0.29), Vector3(0, 1.66, 0), olive)
		var rifle := _part(root, Vector3(0.06, 0.08, 1.0), Vector3(0.1, 1.3, -0.45), Maps._mat(Color(0.08, 0.08, 0.08)))
		rifle.rotation.x = 0.35                    # ствол вниз — целится в поле


func _part(root: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	n.mesh = b
	n.material_override = mat
	n.position = pos
	root.add_child(n)
	return n


func _build_casings() -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.022
	c.bottom_radius = 0.022
	c.height = 0.09
	c.radial_segments = 6
	c.rings = 1
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.78, 0.6, 0.25)
	brass.metallic = 0.85
	brass.roughness = 0.35
	c.material = brass
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = c
	mm.instance_count = 260
	for i in mm.instance_count:
		# больше всего — у ворот (x около 0, у самой стены), дальше реже: случайное по Гауссу
		var x := _rng.randfn(0.0, 3.2)
		var z := 1.6 - absf(_rng.randfn(0.0, 1.4))
		var b := Basis(Vector3(0, 1, 0), _rng.randf() * TAU) * Basis(Vector3(1, 0, 0), PI / 2)   # лежит на боку
		mm.set_instance_transform(i, Transform3D(b, Vector3(x, 0.022, z)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	_world.add_child(node)


# --- Decal: «наклейка», которая проецируется на всё, что внутри её коробки ---
func _decal(tex: Texture2D, pos: Vector3, size: Vector3, rot: Vector3) -> void:
	var d := Decal.new()
	d.texture_albedo = tex
	d.size = size
	d.position = pos
	d.rotation = rot
	d.rotation.y += _rng.randf_range(-PI, PI) if rot == Vector3.ZERO else 0.0
	_world.add_child(d)


# --- Картинки рисуются кодом (Image), один раз, в кэш ---
static var _cache := {}

func _blood_tex(k: int) -> Texture2D:
	var key := "blood%d" % (k % 5)
	if _cache.has(key):
		return _cache[key]
	if ResourceLoader.exists("res://assets/ui/damage/blood_%d.png" % (k % 4 + 1)):
		_cache[key] = load("res://assets/ui/damage/blood_%d.png" % (k % 4 + 1))
		return _cache[key]
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r := RandomNumberGenerator.new()
	r.seed = 77 + k % 5
	var col := Color(0.3, 0.02, 0.05, 0.92)
	_disc(img, Vector2(64, 64), r.randf_range(18, 28), col)
	for i in r.randi_range(10, 18):
		var a := r.randf() * TAU
		var d := r.randf_range(22, 56)
		_disc(img, Vector2(64, 64) + Vector2(cos(a), sin(a)) * d, r.randf_range(2, 7), col)
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


func _hole_tex() -> Texture2D:
	if _cache.has("hole"):
		return _cache["hole"]
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_disc(img, Vector2(32, 32), 14, Color(0.6, 0.58, 0.52, 0.8))     # отбитый бетон вокруг
	_disc(img, Vector2(32, 32), 8, Color(0.03, 0.03, 0.03, 1.0))      # сама дырка
	var t := ImageTexture.create_from_image(img)
	_cache["hole"] = t
	return t


func _scratch_tex(k: int) -> Texture2D:
	var key := "scr%d" % (k % 4)
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(128, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r := RandomNumberGenerator.new()
	r.seed = 300 + k % 4
	for line in 3:                                   # три когтя
		var p := Vector2(10, 20 + line * 14)
		var ang := r.randf_range(-0.4, 0.4)
		for s in 100:
			ang += r.randf_range(-0.06, 0.06)
			p += Vector2(cos(ang), sin(ang))
			if p.x < 1 or p.x > 126 or p.y < 1 or p.y > 94:
				break
			img.set_pixelv(p, Color(0.85, 0.83, 0.78, 0.8))
			img.set_pixelv(p + Vector2(0, 1), Color(0.1, 0.1, 0.1, 0.6))
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t


static func _disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	for y in range(int(c.y - r), int(c.y + r) + 1):
		for x in range(int(c.x - r), int(c.x + r) + 1):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and Vector2(x, y).distance_to(c) <= r:
				img.set_pixel(x, y, col)



# ИЗМЕНЕНО 24.12, 06:30: кусок сетки-рабицы (вертикальный, tilt — наклон к полю, рад)
func _fence_piece(mat: Material, pos: Vector3, sz: Vector2, tilt: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = sz
	m.mesh = q
	var mm: StandardMaterial3D = mat.duplicate()
	mm.uv1_scale = Vector3(sz.x, sz.y / 1.6, 1.0)      # ячейки сетки одного размера на любом куске
	m.material_override = mm
	m.position = pos
	m.rotation = Vector3(-tilt, PI, 0)
	_world.add_child(m)
	return m


# Брызги крови плоской картинкой (не Decal — видно в любой графике). stretch — растянуть (потёк).
func _blood_quad(pos: Vector3, size: float, k: int, stretch: Vector2 = Vector2.ONE, parent: Node3D = null) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size * stretch.x, size * stretch.y)
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _blood_tex(k)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.3                                  # мокрая — чуть блестит
	mat.albedo_color = Color(0.55, 0.5, 0.52)            # ИЗМЕНЕНО 06:35: темнее, бордовая, не алая
	m.material_override = mat
	m.position = pos
	m.rotation = Vector3(0, PI, _rng.randf_range(-0.4, 0.4) if stretch == Vector2.ONE else 0.0)
	(parent if parent else _world).add_child(m)



# ===============================================================
# ИЗМЕНЕНО 24.12, 06:55 (Никита: «он не висит по физике: шёл — ноги к земле, его убили, он повис на сетке
#   животом; мышцы обмякли — руки свисают по ту сторону, голова упала вниз, насколько могла»).
# Готовой анимации такой позы нет — собираем её САМИ, поворачивая кости скелета:
#   для каждой кости говорим, КУДА в мире она должна смотреть (направление от кости к её «ребёнку»):
#     таз → позвоночник: через сетку, к стене (+Z) и чуть вниз — живот лежит на верхней проволоке;
#     позвоночник дальше всё круче вниз, шея и голова — почти отвесно вниз (свесилась);
#     руки и предплечья — отвесно вниз по ту сторону сетки (обмякли);
#     бёдра и голени — вниз по нашу сторону сетки, чуть назад (ноги висят к земле).
#   Как повернуть кость: берём, куда она смотрит сейчас (в пространстве скелета), находим кратчайший
#   поворот к нужному направлению (Quaternion(a, b)), применяем к её «мировому» повороту и переводим
#   обратно в «локальный» (относительно родителя). Кости обрабатываем от таза к пальцам — родитель первым.
#   Потом ставим тело так, чтобы живот (кость Spine) оказался ровно на верхней проволоке.
# ===============================================================
func _hang_on_fence(k: int, at: Vector3, top_y: float) -> void:
	var root := _zombie(k, Vector3.ZERO, 0.0)
	var anim := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim:
		anim.stop()                                   # никакой анимации — только наша поза
	var sk := root.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).extra_cull_margin = 3.0
	sk.reset_bone_poses()
	var P := "mixamorig_"
	var plan := [
		["Hips", "Spine", Vector3(0, -0.35, 1)],
		["Spine", "Spine1", Vector3(0, -0.7, 1)],
		["Spine1", "Spine2", Vector3(0, -1.3, 1)],
		["Spine2", "Neck", Vector3(0, -2.5, 1)],
		["Neck", "Head", Vector3(0, -1, 0.15)],
		["Head", "HeadTop_End", Vector3(0, -1, -0.1)],
		["LeftShoulder", "LeftArm", Vector3(0.6, -1, 0.2)],
		["RightShoulder", "RightArm", Vector3(-0.6, -1, 0.2)],
		["LeftArm", "LeftForeArm", Vector3(0.12, -1, 0.05)],
		["RightArm", "RightForeArm", Vector3(-0.15, -1, 0.1)],
		["LeftForeArm", "LeftHand", Vector3(0.05, -1, -0.1)],
		["RightForeArm", "RightHand", Vector3(0, -1, 0.05)],
		["LeftUpLeg", "LeftLeg", Vector3(0.05, -1, -0.2)],
		["RightUpLeg", "RightLeg", Vector3(-0.08, -1, -0.12)],
		["LeftLeg", "LeftFoot", Vector3(0, -1, -0.05)],
		["RightLeg", "RightFoot", Vector3(0, -1, 0.1)],
		["LeftFoot", "LeftToeBase", Vector3(0, -0.6, -1)],
		["RightFoot", "RightToeBase", Vector3(0, -0.5, -1)],
	]
	for step in plan:
		_point_bone(sk, P + step[0], P + step[1], (step[2] as Vector3).normalized())
	# ставим: кость Spine1 (середина живота) — на верхнюю проволоку
	var belly := sk.find_bone(P + "Spine1")
	var w: Vector3 = sk.global_transform * _gpose(sk, belly).origin
	root.position += Vector3(at.x, top_y + 0.12, at.z) - w
	# кровь под ним по обе стороны сетки
	_decal(_blood_tex(k + 60), Vector3(at.x, 0, at.z - 0.7), Vector3(1.8, 1.0, 1.4), Vector3.ZERO)
	_decal(_blood_tex(k + 61), Vector3(at.x, 0, at.z + 0.7), Vector3(1.6, 1.0, 1.2), Vector3.ZERO)


# Поза кости в пространстве скелета = поза родителя × своя (накапливаем от корня)
func _gpose(sk: Skeleton3D, b: int) -> Transform3D:
	if b < 0:
		return Transform3D.IDENTITY
	return _gpose(sk, sk.get_bone_parent(b)) * sk.get_bone_pose(b)


func _point_bone(sk: Skeleton3D, bone: String, child: String, world_dir: Vector3) -> void:
	var b := sk.find_bone(bone)
	var c := sk.find_bone(child)
	if b < 0 or c < 0:
		return
	var parent_g := _gpose(sk, sk.get_bone_parent(b))
	var g := parent_g * sk.get_bone_pose(b)
	var cur := (g.basis * sk.get_bone_pose(c).origin).normalized()            # куда кость смотрит сейчас
	var want := (sk.global_transform.basis.inverse() * world_dir).normalized()  # куда должна (в осях скелета)
	if cur.length() < 0.001 or cur.dot(want) > 0.9999:
		return
	var turn := Basis(Quaternion(cur, want))
	var new_global := turn * g.basis.orthonormalized()
	var local := parent_g.basis.orthonormalized().inverse() * new_global
	sk.set_bone_pose_rotation(b, local.get_rotation_quaternion())



# Удар зомби по воротам: каждый круг анимации удара, когда она проходит момент DOOR_HIT_AT
#   (кулаки касаются створок), — звук удара и толчок створок: они резко подаются назад (вглубь, +Z)
#   и чуть наклоняются, потом пружинят обратно с затухающим покачиванием. Звук и толчок — в один кадр.
func _door_hit_check() -> void:
	if _door_anim == null or _door == null or not _door_anim.is_playing():
		return
	var length := _door_anim.get_animation(_door_hit_name).length
	var t := fmod(_door_anim.current_animation_position, length) / length
	if _last_hit_t < DOOR_HIT_AT and t >= DOOR_HIT_AT:
		Effects.play_sound("wall_hit")
		# ИЗМЕНЕНО 24.12, 07:20 (Никита: «при ударе ворота будто вылезают из стены»): створка больше не
		#   наклоняется и не выходит вперёд — только чуть вдавливается ВНУТРЬ (4 см) и дрожит, затухая.
		#   Так её края всегда остаются за столбами, и она не обгоняет настоящую створку.
		# ИЗМЕНЕНО 24.12, 07:25: удар — створка не уходит ни вперёд, ни заметно назад, а ДРОЖИТ на месте:
		#   4 быстрых сдвига по 1 см влево-вправо, затухая, и лёгкое (1 см) вдавливание внутрь.
		var base := Vector3(0, 0, _front + DOOR_DEPTH)
		var tw := _door.create_tween()
		var amp := 0.012
		for i in 4:
			tw.tween_property(_door, "position", base + Vector3(amp * (1.0 if i % 2 == 0 else -1.0), 0, 0.01), 0.04)
			amp *= 0.6
		tw.tween_property(_door, "position", base, 0.08)
		_cam_kick = 1.0       # и камера мягко вздрагивает
	_last_hit_t = t



# Гнездо на углу крыши: мешки буквой «Г» по краю, пулемёт на сошках стволом к полю (−Z), за ним — пулемётчик,
#   курит: в руке у лица сигарета (белая палочка + тлеющий огонёк), от неё вьётся тонкий дымок.
func _roof_mg_nest(at: Vector3) -> void:
	var sand := Maps._tex("tex_op_sandbags", 1.0, Color(0.8, 0.75, 0.62))
	for k in 6:                                   # вдоль переднего края
		_box(Vector3(0.6, 0.28, 0.34), at + Vector3(-1.4 + k * 0.58, 0.14 + (0.28 if k % 2 == 0 else 0.0), -0.2), sand)
		_box(Vector3(0.6, 0.28, 0.34), at + Vector3(-1.1 + k * 0.58, 0.42 + (0.0 if k % 2 == 0 else 0.0), -0.2), sand)
	for k in 3:                                   # вдоль бокового края
		_box(Vector3(0.34, 0.28, 0.6), at + Vector3(1.5, 0.14 + k % 2 * 0.28, 0.3 + k * 0.58), sand)
	var gun := Maps._mat(Color(0.1, 0.11, 0.1))
	var barrel := _box(Vector3(0.08, 0.08, 1.2), at + Vector3(0, 0.72, -0.6), gun)
	barrel.rotation.x = 0.06
	var gun_body := _box(Vector3(0.22, 0.2, 0.5), at + Vector3(0, 0.7, 0.05), gun)
	var gun_belt := _box(Vector3(0.18, 0.15, 0.12), at + Vector3(0.18, 0.72, 0.0), Maps._mat(Color(0.25, 0.3, 0.2)))   # лента
	# ИЗМЕНЕНО 25.12, 03:05 (Никита: «человек двигает руками, от него идёт дым от курева — чтобы всё живое»):
	#   у модели пулемётчика правая рука — отдельный узел Arm_R с сигаретой. Каждые 5–8 с он затягивается:
	#   поднимает руку ко рту → огонёк разгорается → опускает руку → выдыхает облачко дыма изо рта.
	#   Тонкий дымок всё время идёт от самого огонька (частицы в мировых координатах — тянутся за рукой шлейфом).
	var p: Dictionary = PeopleModels.make("machinegunner")
	var man: Node3D = p.node
	man.position = at + Vector3(-0.4, 0, 0.7)
	man.rotation.y = 0.25
	_world.add_child(man)
	if p.get("real", false):
		# ИЗМЕНЕНО 28.12.2026, 21:40 (задание 18): настоящий пулемётчик — стоит за пулемётом на мешках, руки на нём.
		#   Код-пулемёт из брусков прячем, вместо него — модель пулемёта на сошках из листа ChatGPT.
		barrel.visible = false
		gun_body.visible = false
		gun_belt.visible = false
		_mg_pose(p, at)
		return
	_smoker = p
	if p.ember:
		PeopleModels.smoke(p.ember, Vector3.ZERO)
	if p.arm and p.ember:      # ИЗМЕНЕНО 28.12.2026: у куба-заглушки огонька нет — руку не поднимаем
		# угол подъёма руки: на сколько повернуть вокруг оси X (через плечо), чтобы огонёк оказался у рта.
		#   Поворот вокруг X — это поворот точки (y, z) на угол θ: считаем углы «до» и «после» через atan2.
		var arm: Node3D = p.arm
		var v: Vector3 = p.ember.position if p.ember.get_parent() == arm else arm.to_local(p.ember.global_position)
		var mouth := Vector3(0, 1.57, -0.16) - arm.position          # рот — перед лицом (вперёд = −Z)
		# ИЗМЕНЕНО 03:20: только подъём вокруг X поднимал кисть сбоку от головы (как «привет»). Теперь поворот
		#   «по кратчайшей дуге» (Quaternion(откуда, куда)): плечо разворачивается так, что огонёк смотрит прямо на рот.
		_smoke_q = Quaternion(v.normalized(), mouth.normalized())
	# облачко выдоха — отдельные частицы «одним залпом» у рта
	var puff := PeopleModels.smoke(man, Vector3(0, 1.57, -0.22))
	puff.one_shot = true
	puff.explosiveness = 0.9
	puff.amount = 10
	puff.initial_velocity_min = 0.25
	puff.initial_velocity_max = 0.5
	puff.direction = Vector3(0, 0.4, -1)
	puff.emitting = false
	_exhale = puff


var _smoker: Dictionary = {}
var _smoke_raise := 0.0
var _smoke_q := Quaternion.IDENTITY   # поворот руки «огонёк → ко рту»
var _exhale: CPUParticles3D
var _smoke_t := 2.0          # время до следующей затяжки
var _smoke_phase := -1.0     # −1 — рука внизу, 0…1 — идёт затяжка

# ИЗМЕНЕНО 25.12, 03:05: затяжка. Фаза 0…1: 0–0.2 рука вверх, 0.2–0.55 держит у рта (огонёк ярче),
#   0.55–0.75 рука вниз, на 0.78 — выдох облачком. Плавность — smoothstep (медленно в начале и в конце).
func _update_smoker(delta: float) -> void:
	if _smoker.is_empty() or _smoker.arm == null:
		return
	var man: Node3D = _smoker.node
	man.rotation.y = 0.25 + sin(_t * 0.4) * 0.12          # переминается, поглядывает по сторонам
	if _smoke_phase < 0.0:
		_smoke_t -= delta
		if _smoke_t <= 0.0:
			_smoke_phase = 0.0
		return
	_smoke_phase += delta / 4.0                            # одна затяжка — 4 с
	var ph := _smoke_phase
	var up := 0.0
	if ph < 0.2:
		up = smoothstep(0.0, 0.2, ph)
	elif ph < 0.55:
		up = 1.0
	elif ph < 0.75:
		up = 1.0 - smoothstep(0.55, 0.75, ph)
	# slerp — плавный переход между «рука внизу» (нет поворота) и «у рта» (_smoke_q) на долю up
	_smoker.arm.quaternion = Quaternion.IDENTITY.slerp(_smoke_q, up)
	if _smoker.ember:
		var mat := _smoker.ember.material_override as StandardMaterial3D
		if mat:
			mat.emission_energy_multiplier = 3.0 + (6.0 if ph > 0.2 and ph < 0.55 else 0.0)   # разгорается при затяжке
	if ph >= 0.78 and _exhale and not _exhale.emitting and ph < 0.8:
		_exhale.restart()
		_exhale.emitting = true
	if ph >= 1.0:
		_smoke_phase = -1.0
		_smoke_t = randf_range(5.0, 8.0)


# Снайпер на краю крыши: стоит, винтовка с оптикой за спиной наискось, обеими руками держит бинокль у глаз,
#   медленно поворачивается, осматривая поле (поворот — в _process через _sniper).
var _sniper: Node3D
var _sniper_goal := PI + 0.3
var _sniper_wait := 2.0

# ИЗМЕНЕНО 25.12, 03:10 (Никита: «снайпер двигается по сторонам, смотрит в бинокль в разные стороны горизонта,
#   влево-вправо»): выбирает случайное направление (±55° от центра), плавно поворачивается туда (lerp_angle),
#   замирает на 2–5 с («смотрит»), чуть наклоняется вперёд, пока смотрит, — и выбирает новое направление.
func _update_sniper(delta: float) -> void:
	if _sniper == null:
		return
	_sniper.rotation.y = lerp_angle(_sniper.rotation.y, _sniper_goal, minf(1.0, delta * 1.2))
	var settled := absf(angle_difference(_sniper.rotation.y, _sniper_goal)) < 0.03
	_sniper.rotation.x = lerpf(_sniper.rotation.x, 0.08 if settled else 0.0, minf(1.0, delta * 2.0))
	if settled:
		_sniper_wait -= delta
		if _sniper_wait <= 0.0:
			_sniper_goal = PI + 0.3 + randf_range(-0.95, 0.95)
			_sniper_wait = randf_range(2.0, 5.0)


func _roof_sniper(at: Vector3) -> void:
	# ИЗМЕНЕНО 24.12, 08:20: снайпер — 3D-модель (капюшон-«леший», бинокль у глаз, винтовка за спиной — всё в модели)
	var man := _figure(at, PI + 0.3, "sniper")
	man.scale = Vector3.ONE * 1.25     # стоит далеко на крыше — чуть крупнее, иначе его почти не видно
	_sniper = man
	if PeopleModels.has_real("sniper"):
		_sniper_pose(man)


# ИЗМЕНЕНО 28.12.2026, 21:40 (задание 18): ПОЗЫ настоящих людей на главном экране.
# Как поднять руку: рука висит вниз из плеча. Поворот вокруг оси X на угол θ переводит «вниз» (0, −1, 0)
#   в (0, −cos θ, −sin θ): при θ = 90° рука смотрит прямо вперёд (−Z — перед модели), при θ ≈ 115° — вперёд и чуть вверх.
#   Поворот вокруг Z сводит руки к середине груди (ладони встречаются на бинокле или на пулемёте).
func _arm_pose(p: Dictionary, raise: float, inward: float) -> void:
	if p.get("arm_l"):
		p.arm_l.rotation = Vector3(raise, 0, -inward)
	if p.get("arm_r"):
		p.arm_r.rotation = Vector3(raise, 0, inward)


var _mg_man: Dictionary = {}

func _mg_pose(p: Dictionary, at: Vector3) -> void:
	_mg_man = p
	var gun := PeopleModels.gear("gear_machinegun", 1.25)
	gun.position = at + Vector3(0, 0.6, -0.3)            # на мешках, сошками вперёд
	gun.rotation.y = 0.06                                 # модель уже длиной вдоль −Z (дулом вперёд) — к полю
	_world.add_child(gun)
	p.node.position = at + Vector3(0.05, 0, 0.55)         # вплотную за пулемётом: руки должны дотянуться
	p.node.rotation.y = 0.0
	_arm_pose(p, 0.75, 0.22)                              # руки вперёд-вниз, на приклад и рукоять


func _sniper_pose(man: Node3D) -> void:
	var p: Dictionary = {}
	for n in man.find_children("*", "Node3D", true, false):
		if String(n.name) in ["arm_l", "arm_r"]:
			p[String(n.name)] = n
	_arm_pose(p, 2.05, 0.45)                              # обе руки к лицу
	var bino := PeopleModels.gear("gear_binoculars", 0.2)
	bino.position = Vector3(0, 1.6, -0.24)                # у глаз
	bino.rotation.y = PI
	man.add_child(bino)
	var rifle := PeopleModels.gear("gear_rifle", 1.1)     # винтовка за спиной наискось
	rifle.position = Vector3(0, 1.2, 0.17)                # спина — это +Z (лицо модели смотрит в −Z)
	rifle.rotation = Vector3(0, PI * 0.5, 0)              # длиной поперёк спины (вдоль X)…
	rifle.rotate(Vector3(0, 0, 1), 0.8)                   # …и наискось: от правого плеча к левому бедру
	man.add_child(rifle)


# ИЗМЕНЕНО 24.12, 08:20: фигура — готовая модель человека (PeopleModels) вместо брусков; смотрит в −Z после поворота yaw.
#   kind: "rifleman" / "machinegunner" / "sniper" / "officer" / "worker".
func _figure(at: Vector3, yaw: float, kind: String) -> Node3D:
	var man: Node3D = PeopleModels.make(kind).node
	man.position = at
	man.rotation.y = yaw
	_world.add_child(man)
	return man
