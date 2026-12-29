# effects.gd
# ЭФФЕКТЫ: всё, что делает игру «сочной» — цифры урона, разлёт осколков,
# молнии, снаряды. Это набор СТАТИЧЕСКИХ функций (static func):
# их вызывают без создания объекта: Effects.burst(...).
#
# Почему отдельный файл: эффекты нужны и героям, и врагам, и воротам.
# Один файл = одно место, где их улучшать (потом сюда придёт настоящая анимация).
extends RefCounted

const ShotScript = preload("res://scripts/td/shot.gd")
const FireScript = preload("res://scripts/td/fire.gd")  # ИЗМЕНЕНО: горящая лужа

# ИЗМЕНЕНО: ссылка на звуковой менеджер (sfx.gd). static var — одна на всю игру,
# её выставляет game.gd при старте. Если звука нет (null) — просто молчим.
static var sfx: Node = null


# ИЗМЕНЕНО (новая функция): проиграть звук из любого места: Effects.play_sound("cannon")
const Maps = preload("res://scripts/td/maps.gd")   # ИЗМЕНЕНО 28.12.2026, 19:00: высота пола (floor_y)
# ИЗМЕНЕНО 28.12.2026, 19:00 (мигание эффектов): ПОРЯДОК РИСОВАНИЯ ПРОЗРАЧНОГО. У пятен на земле (кровь, воронки,
#   копоть, грязь) render_priority = 4, у дыма, вспышек, огня было 0 — значит пятно рисовалось ПОСЛЕ дыма и закрашивало его
#   (прозрачное не пишет глубину, поэтому «кто позже, тот сверху»). Дым над пятном пропадал, рядом — был виден.
#   Все эффекты теперь с приоритетом 10 — всегда поверх пятен.
const FX_PRIORITY := 10


static func play_sound(sound_name: String) -> void:
	if is_instance_valid(sfx):
		sfx.play(sound_name)


# Цифра урона, которая вылетает вверх и тает.
# world — узел 3D-мира, куда добавляем эффект; pos — где появиться.
static func damage_number(world: Node3D, pos: Vector3, amount: float, color: Color = Color(1, 0.9, 0.4), size: int = 72) -> void:
	var label := Label3D.new()
	label.text = str(int(round(amount)))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED  # всегда смотрит в камеру
	label.font_size = size
	label.pixel_size = 0.01
	label.outline_size = 14
	label.modulate = color
	label.no_depth_test = true  # видно даже сквозь объекты
	world.add_child(label)
	# Небольшой случайный сдвиг, чтобы цифры не налезали друг на друга
	label.global_position = pos + Vector3(randf_range(-0.4, 0.4), 0.0, 0.0)

	# Tween — «анимация свойства во времени»: двигаем вверх и одновременно прячем
	var tween := label.create_tween()
	tween.set_parallel(true)  # шаги ниже идут ОДНОВРЕМЕННО
	# ИЗМЕНЕНО 25.12, 11:40 («сок»): цифра «выпрыгивает» — появляется в 1.7 раза крупнее и с отскоком сжимается
	label.scale = Vector3.ONE * 1.7
	tween.tween_property(label, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "position:y", label.position.y + 1.5, 0.7)
	tween.tween_property(label, "modulate:a", 0.0, 0.5).set_delay(0.2)
	tween.chain().tween_callback(label.queue_free)  # после — удалить


# ИЗМЕНЕНО (22:26): всплывающий ТЕКСТ (например, зелёное «+1» при починке). Как damage_number,
# но текст любой и всплывает медленнее (1.2 сек), чтобы успеть прочитать.
static func float_text(world: Node3D, pos: Vector3, text: String, color: Color, size: int = 80) -> void:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = size
	label.pixel_size = 0.01
	label.outline_size = 16
	label.modulate = color
	label.no_depth_test = true
	world.add_child(label)
	label.global_position = pos
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y + 1.2, 1.2)
	tween.tween_property(label, "modulate:a", 0.0, 0.6).set_delay(0.6)
	tween.chain().tween_callback(label.queue_free)


# Разлёт осколков (частицы): при смерти врага, попадании снаряда.
static func burst(world: Node3D, pos: Vector3, color: Color, amount: int = 14, size: float = 0.12) -> void:
	var particles := CPUParticles3D.new()  # CPU-частицы — надёжно работают на любых телефонах
	particles.one_shot = true        # один «выстрел» частицами, без повтора
	particles.explosiveness = 1.0    # все частицы вылетают сразу (взрыв)
	particles.amount = amount
	particles.lifetime = 0.7
	particles.direction = Vector3.UP
	particles.spread = 75.0          # разброс направления в градусах
	particles.initial_velocity_min = 3.0
	particles.initial_velocity_max = 6.5
	particles.gravity = Vector3(0, -14, 0)  # осколки падают на землю

	# ИЗМЕНЕНО: круглые частицы вместо квадратных — квадратики выглядели как «пиксели»
	var mesh := SphereMesh.new()
	mesh.radius = size * 0.6
	mesh.height = size * 1.2
	mesh.radial_segments = 6
	mesh.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	particles.mesh = mesh

	world.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	# Удаляем узел, когда частицы догорят
	world.get_tree().create_timer(1.2).timeout.connect(particles.queue_free)


# Молния (тесла-катушка): ломаная линия из тонких «палочек».
static func lightning(world: Node3D, from: Vector3, to: Vector3) -> void:
	var container := Node3D.new()
	world.add_child(container)

	# 1. Строим ломаную: прямая линия + случайные сдвиги в середине
	var points: Array[Vector3] = [from]
	var segments := 6
	for i in range(1, segments):
		var t := float(i) / segments
		var jitter := Vector3(randf_range(-0.35, 0.35), randf_range(-0.25, 0.25), randf_range(-0.35, 0.35))
		points.append(from.lerp(to, t) + jitter)
	points.append(to)

	# 2. Каждый отрезок — тонкий светящийся брусок
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED  # не зависит от освещения = «светится»
	material.albedo_color = Color(0.6, 0.9, 1.0)
	for i in range(points.size() - 1):
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var bolt := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.08, 0.08, length)
		bolt.mesh = box
		bolt.material_override = material
		bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(bolt)
		bolt.global_position = (a + b) / 2.0
		bolt.look_at(b, Vector3.UP)  # поворачиваем брусок вдоль отрезка

	# 3. Молния живёт долю секунды
	world.get_tree().create_timer(0.12).timeout.connect(container.queue_free)


# Снаряд: летит к цели и наносит урон при попадании.
# ИЗМЕНЕНО: возвращает снаряд, чтобы башня могла задать ему свойства карт (взрыв, огонь)
static func shot(world: Node3D, from: Vector3, target: Node3D, damage: float, color: Color, speed: float, radius: float = 0.15) -> Node3D:
	var projectile = ShotScript.new()
	projectile.target = target
	projectile.damage = damage
	projectile.speed = speed
	projectile.color = color
	projectile.radius = radius
	projectile.world = world
	world.add_child(projectile)
	projectile.global_position = from
	return projectile


# ИЗМЕНЕНО (новая функция): взрыв — оранжевая сфера быстро раздувается и тает + осколки
static func explosion(world: Node3D, pos: Vector3, radius: float) -> void:
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	ball.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.6, 0.15, 0.8)
	material.render_priority = FX_PRIORITY
	ball.material_override = material
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ball)
	ball.global_position = pos
	ball.scale = Vector3.ONE * 0.2
	var tween := ball.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ball, "scale", Vector3.ONE * radius, 0.18)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.3)
	tween.chain().tween_callback(ball.queue_free)
	burst(world, pos, Color(1.0, 0.5, 0.1), 16, 0.12)


# ИЗМЕНЕНО (новая функция): горящая лужа («Зажигательная смесь»)
# ИЗМЕНЕНО 24.12, 01:20: возвращает созданную лужу (огнемёт помечает её «липкой» и считает)
static func fire_patch(world: Node3D, pos: Vector3, dps: float, radius: float = 1.3, duration: float = 3.0, sticky: bool = false) -> Node3D:
	var fire = FireScript.new()
	fire.sticky = sticky   # ИЗМЕНЕНО 24.12, 01:30: до add_child — чтобы _ready уже знал, что это напалм
	fire.dps = dps
	fire.radius = radius
	fire.duration = duration
	fire.world = world
	world.add_child(fire)
	fire.global_position = Vector3(pos.x, Maps.floor_y(pos) + 0.05, pos.z)   # ИЗМЕНЕНО 28.12.2026, 19:00: на дороге огонь лежал под асфальтом
	return fire


# ===============================================================
# ИЗМЕНЕНО (18.12.2026, новые эффекты)
# ===============================================================

# СПЛЭШ ЯДРА: (1) вспышка-шар, (2) ударная волна — плоское кольцо по земле расходится до радиуса
# сплэша и тает, (3) клубы пыли — мягкие полупрозрачные шары, (4) комья земли.
# Кольцо показывает игроку ТОЧНЫЙ радиус, в котором враги получили урон.
static func splash(world: Node3D, pos: Vector3, radius: float) -> void:
	var ground := Vector3(pos.x, Maps.floor_y(pos) + 0.06, pos.z)   # ИЗМЕНЕНО 28.12.2026, 19:00: над асфальтом, а не под ним
	# 1. Вспышка
	var flash := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	flash.mesh = ball
	var flash_mat := _glow_material(Color(1.0, 0.75, 0.35, 0.85))
	flash.material_override = flash_mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(flash)
	flash.global_position = pos
	flash.scale = Vector3.ONE * 0.15
	var t1 := flash.create_tween().set_parallel(true)
	t1.tween_property(flash, "scale", Vector3.ONE * radius * 0.55, 0.12)
	t1.tween_property(flash_mat, "albedo_color:a", 0.0, 0.22)
	t1.chain().tween_callback(flash.queue_free)
	# 2. Ударная волна: тор, сплющенный по высоте, раздувается до radius
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	torus.rings = 28
	ring.mesh = torus
	var ring_mat := _glow_material(Color(1.0, 0.85, 0.6, 0.9))
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ring)
	ring.global_position = ground
	ring.scale = Vector3(0.2, 0.15, 0.2)
	var t2 := ring.create_tween().set_parallel(true)
	t2.tween_property(ring, "scale", Vector3(radius, 0.15, radius), 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	t2.tween_property(ring_mat, "albedo_color:a", 0.0, 0.4)
	t2.chain().tween_callback(ring.queue_free)
	# 3. Пыль
	puff(world, ground + Vector3(0, 0.2, 0), Vector3.UP, Color(0.62, 0.54, 0.42), 10, radius * 0.45, 1.0)
	# 4. Комья земли
	burst(world, ground, Color(0.36, 0.29, 0.2), 8, 0.12)


# ПАР / ДЫМ: мягкие полупрозрачные шарики, которые вылетают в сторону dir, растут и тают.
# Не «пиксели»: круглые, прозрачные, плавно исчезают (color_ramp меняет альфу от 0.6 до 0).
static func puff(world: Node3D, pos: Vector3, dir: Vector3, color: Color, amount: int = 6, size: float = 0.25, lifetime: float = 0.8) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = amount
	p.lifetime = lifetime
	p.direction = dir
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.8, 0)        # пар лёгкий — поднимается
	p.damping_min = 1.5
	p.damping_max = 2.5                   # быстро тормозит после вылета
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(color.r, color.g, color.b, 0.6))
	fade.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = fade
	# ИЗМЕНЕНО 24.12, 02:10 (Никита: «пар из пушек — картинкой дыма от ChatGPT»): вместо шариков-сфер —
	#   плоская картинка клуба дыма (31_dust_puff → fx_smoke.png), всегда лицом к камере, каждая частица
	#   повёрнута по-своему и медленно крутится. Один общий материал на все клубы (кэш _puff_mat).
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size * 2.8, size * 2.8)
	mesh.material = _puff_material()
	p.mesh = mesh
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(p)
	p.global_position = pos
	p.emitting = true
	world.get_tree().create_timer(lifetime + 0.3).timeout.connect(p.queue_free)


static var _puff_mat: StandardMaterial3D
static func _puff_material() -> StandardMaterial3D:
	if _puff_mat == null:
		_puff_mat = StandardMaterial3D.new()
		_puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_puff_mat.vertex_color_use_as_albedo = true   # цвет и прозрачность — из color_ramp частицы
		_puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_puff_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_puff_mat.render_priority = FX_PRIORITY
		if ResourceLoader.exists("res://assets/textures/fx/fx_smoke.png"):
			_puff_mat.albedo_texture = load("res://assets/textures/fx/fx_smoke.png")
			_puff_mat.albedo_color = Color(2.2, 2.2, 2.2)   # картинка серая — осветляем до белого пара
	return _puff_mat


# ИЗМЕНЕНО 28.12.2026, 20:40 (Никита: «пороховые газы — у одних через ствол, у других сбоку; через ствол красивее»).
# ПОРОХОВЫЕ ГАЗЫ ИЗ СТВОЛА: клуб серого дыма вылетает ВПЕРЁД по стволу, расширяется и тает, часть поднимается вверх.
#   strength 0…1 — насколько мощный выстрел: пушка 1, дробовик 0.8, зенитка 0.35. Порох даёт СЕРЫЙ дым (не белый пар).
#   Два слоя: быстрый узкий «выхлоп» прямо из дула и медленное облако чуть дальше — так видно, что газ вылетел из ствола.
static func muzzle_gas(world: Node3D, muzzle: Vector3, forward: Vector3, strength: float = 1.0, color: Color = Color(0.72, 0.7, 0.68)) -> void:
	var f := forward.normalized()
	puff(world, muzzle, f + Vector3.UP * 0.1, color, roundi(4 + 6 * strength), 0.12 + 0.14 * strength, 0.45 + 0.3 * strength)
	puff(world, muzzle + f * (0.4 + 0.5 * strength), f * 0.4 + Vector3.UP * 0.6, color.darkened(0.1), roundi(2 + 4 * strength), 0.2 + 0.2 * strength, 0.9 + 0.5 * strength)


# ПОРОХОВЫЕ ГАЗЫ СБОКУ (газоотвод): два маленьких клуба влево и вправо от точки p (у пулемёта).
static func side_gas(world: Node3D, p: Vector3, side: Vector3, strength: float = 0.4) -> void:
	for s in [-1.0, 1.0]:
		puff(world, p + side * s * 0.25, side * s + Vector3.UP * 0.25, Color(0.74, 0.72, 0.7), roundi(2 + 3 * strength), 0.08 + 0.1 * strength, 0.5)


# ВСПЫШКА У СТВОЛА: яркий шарик на долю секунды
static func muzzle_flash(world: Node3D, pos: Vector3, size: float = 0.25, color: Color = Color(1.0, 0.8, 0.35)) -> void:
	var flash := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = size
	ball.height = size * 2.0
	ball.radial_segments = 8
	ball.rings = 4
	flash.mesh = ball
	var mat := _glow_material(Color(color.r, color.g, color.b, 0.95))
	flash.material_override = mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(flash)
	flash.global_position = pos
	var t := flash.create_tween().set_parallel(true)
	t.tween_property(flash, "scale", Vector3.ONE * 1.6, 0.07)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.08)
	t.chain().tween_callback(flash.queue_free)


# Светящийся прозрачный материал (не зависит от освещения)
static func _glow_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mat.render_priority = FX_PRIORITY
	return mat


# ИЗМЕНЕНО (новая функция): пуля-ТРАССЕР (пулемёт, дробовик). Как shot(), но tracer = true
# нужно поставить ДО add_child — иначе _ready() успеет построить обычный шар.
static func tracer(world: Node3D, from: Vector3, target: Node3D, damage: float, color: Color, speed: float, width: float = 0.06, length: float = 0.6) -> Node3D:
	var projectile = ShotScript.new()
	projectile.tracer = true
	projectile.tracer_length = length
	projectile.target = target
	projectile.damage = damage
	projectile.speed = speed
	projectile.color = color
	projectile.radius = width
	projectile.world = world
	projectile.arc_factor = 0.03
	world.add_child(projectile)
	projectile.global_position = from
	return projectile


# ИЗМЕНЕНО (новая функция): ЛУЧ — след болта гаусс-пушки. Длинный тонкий светящийся брусок от a до b
# (look_at поворачивает его вдоль линии), плюс белая «сердцевина» потоньше. Сужается и тает за 0.35 с.
static func beam(world: Node3D, a: Vector3, b: Vector3, color: Color, width: float = 0.1) -> void:
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var root := Node3D.new()
	world.add_child(root)
	root.global_position = (a + b) / 2.0
	root.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.98 else Vector3.RIGHT)
	for layer in [[width, color, 0.7], [width * 0.35, Color(1, 1, 1), 1.0]]:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(layer[0], layer[0], length)
		mesh.mesh = box
		var mat := _glow_material(Color(layer[1].r, layer[1].g, layer[1].b, layer[2]))
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mesh)
		var t := mesh.create_tween().set_parallel(true)
		t.tween_property(mat, "albedo_color:a", 0.0, 0.35)
		t.tween_property(mesh, "scale", Vector3(0.2, 0.2, 1.0), 0.35)
	world.get_tree().create_timer(0.4).timeout.connect(root.queue_free)


# ===============================================================
# ИЗМЕНЕНО (21:20–21:24): ЯДРО ГАРПИИ — видно, как оно ПАДАЕТ.
# from — где гарпия разжала когти; land — точка падения; tower — башня, в которую целились;
# gate — стена (если промах — урон и вмятина на стене).
# Падение как настоящее: по горизонтали — равномерно (ядро летит «по ходу» гарпии),
# по вертикали — с ускорением (TRANS_QUAD + EASE_IN = как свободное падение g·t²/2).
# Время падения t = √(2h / g), g = 9.8. За ядром тянется дымок, ядро кувыркается, свистит.
# ===============================================================
const BOMB_HIT_RADIUS := 0.9


static func drop_bomb(world: Node3D, from: Vector3, land: Vector3, tower, damage: float, gate, wall_top: float) -> void:
	var ball := acid_sac(0.8)            # ИЗМЕНЕНО 25.12, 19:30: кислотный пузырь вместо чугунного ядра
	# ИЗМЕНЕНО (решение Никиты 23:40): без эффектов при падении — ни фитиля, ни дымного следа.
	# Просто чугунное ядро падает с ускорением; взрыв — только при ударе.
	world.add_child(ball)
	ball.global_position = from
	play_sound("whistle")
	var height := maxf(from.y - land.y, 0.5)
	var fall_time := sqrt(2.0 * height / 9.8)
	var tween := ball.create_tween().set_parallel(true)
	tween.tween_property(ball, "global_position:x", land.x, fall_time)
	tween.tween_property(ball, "global_position:z", land.z, fall_time)
	tween.tween_property(ball, "global_position:y", land.y, fall_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(func():
		burst(world, land + Vector3(0, 0.3, 0), Color(0.75, 0.95, 0.1), 12, 0.1)
		acid_splash(world, land + Vector3(0, 0.14, 0))
		_bomb_landed(world, land, tower, damage, gate, wall_top)
		ball.queue_free())


# ИЗМЕНЕНО 25.12, 19:30: КИСЛОТНЫЙ ПУЗЫРЬ — картинка, которая всегда повёрнута к камере (billboard).
#   size — высота в метрах. pixel_size = метров на один пиксель картинки.
# КИСЛОТНЫЙ ПЛЕВОК (ИЗМЕНЕНО 29.12.2026, новые функции; см. shot.gd → acid). Вытянутая струя слизи летит дугой к цели;
#   в 30 % случаев — мимо (шлёпается рядом). Возвращает снаряд — чтобы задать источник урона, если нужно.
static func acid_spit(world: Node3D, from: Vector3, target: Node3D, damage: float) -> Node3D:
	var s = ShotScript.new()
	s.acid = true
	s.tracer = true
	s.tracer_length = 1.3
	s.radius = 0.13
	s.color = Color(0.55, 0.95, 0.15)
	s.speed = 8.0
	s.arc_factor = 0.18
	s.damage = damage
	s.world = world
	if randf() < 0.3:                                    # мимо: в точку рядом с целью
		s.target = null
		s.miss = true
		s.target_point = target.global_position + Vector3(randf_range(-1.5, 1.5), 0.1, randf_range(-1.0, 1.0))
	else:
		s.target = target
	world.add_child(s)
	s.global_position = from
	return s


# Одна капля: маленький зелёный шарик падает вниз и тает за 0.4 с. Материал общий на все капли.
static var _drop_mat: StandardMaterial3D
static var _drop_mesh: SphereMesh
static func acid_drop(world: Node3D, pos: Vector3, color: Color) -> void:
	if _drop_mat == null:
		_drop_mat = StandardMaterial3D.new()
		_drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_drop_mat.albedo_color = Color(color, 0.7)
		_drop_mat.render_priority = 6
		_drop_mesh = SphereMesh.new()
		_drop_mesh.radius = 0.05
		_drop_mesh.height = 0.1
		_drop_mesh.radial_segments = 6
		_drop_mesh.rings = 3
	var d := MeshInstance3D.new()
	d.mesh = _drop_mesh
	d.material_override = _drop_mat
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(d)
	d.global_position = pos + Vector3(randf_range(-0.06, 0.06), -0.05, randf_range(-0.06, 0.06))
	d.scale = Vector3(1, 1.6, 1)                          # вытянутая капля
	var tw := d.create_tween()
	tw.set_parallel(true)
	tw.tween_property(d, "global_position:y", pos.y - 1.2, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(d, "scale", Vector3(0.3, 0.5, 0.3), 0.4)
	tw.chain().tween_callback(d.queue_free)


static func acid_sac(size: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = load("res://assets/textures/fx/harpy_drop.png")
	s.pixel_size = size / s.texture.get_height()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD      # пиксель либо есть, либо нет — не нужно сортировать, дешевле
	s.shaded = false                                   # слизь светится сама
	return s


# ПЯТНО КИСЛОТЫ там, где лопнул пузырь: лежит плашмя (axis = Y), растекается за 0.15 с, через 4 с тает.
static func acid_splash(world: Node3D, pos: Vector3) -> void:
	play_sound("acid")                                # ИЗМЕНЕНО 26.12.2026, 12:35: комок шлёпнулся
	play_sound("sizzle")                              #   и зашипел
	var s := Sprite3D.new()
	s.texture = load("res://assets/textures/fx/acid_splash.png")
	s.pixel_size = 1.7 / s.texture.get_width()
	s.axis = Vector3.AXIS_Y
	s.shaded = false
	s.render_priority = 6                             # ИЗМЕНЕНО 28.12.2026, 19:00: поверх пятен (4), под дымом (10)
	world.add_child(s)
	s.global_position = Vector3(pos.x, maxf(pos.y, Maps.floor_y(pos) + 0.07), pos.z)   # ИЗМЕНЕНО 28.12.2026, 19:00: не под асфальтом
	s.rotation.y = randf() * TAU
	s.scale = Vector3.ONE * 0.3
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector3.ONE, 0.15).set_ease(Tween.EASE_OUT)
	tw.tween_interval(4.0)
	tw.tween_property(s, "modulate:a", 0.0, 1.5)
	tw.tween_callback(s.queue_free)


# ИЗМЕНЕНО 25.12, 19:30 (задание 4, часть E): ГИЛЬЗА вылетает из дробовика вбок, крутится и падает (0.7 с).
#   side — в какую сторону. Высота — та же парабола, что у снарядов: 4·h·t·(1−t).
static func eject_shell(world: Node3D, from: Vector3, side: Vector3) -> void:
	var s := Sprite3D.new()
	s.texture = load("res://assets/textures/fx/shotgun_shell.png")
	s.pixel_size = 0.4 / s.texture.get_height()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	world.add_child(s)
	s.global_position = from
	var to := from + side * randf_range(0.9, 1.4) + Vector3(0, -0.9, 0)
	var tw := s.create_tween()
	tw.tween_method(func(t: float): s.global_position = from.lerp(to, t) + Vector3.UP * 4.0 * 0.6 * t * (1.0 - t), 0.0, 1.0, 0.7)
	tw.tween_callback(s.queue_free)


# ИЗМЕНЕНО (23:40): ВАЛУН КАТАПУЛЬТЫ летит ДУГОЙ (парабола) и падает как ядро гарпии:
# в башню — урон башне, мимо — урон стене и вмятина.
# Парабола: по горизонтали — равномерно, по высоте y(t) = прямая от from до land + 4·h·t·(1−t)
# (добавка 4·h·t·(1−t) равна 0 в начале и в конце и h — в середине полёта: это «горб» дуги).
# ИЗМЕНЕНО 23.12, 01:50 (Last Wall): + color. Серый — камень/бетон; зелёный — сгусток кислоты:
# тогда шар светится (emission) и при попадании брызжет зелёным, а не пылью.
static func lob_boulder(world: Node3D, from: Vector3, land: Vector3, tower, damage: float, gate, wall_top: float,
		radius: float = 0.32, arc_height: float = 7.0, flight: float = 1.8, color: Color = Color(0.45, 0.42, 0.38)) -> void:
	var rock := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 1.75
	sphere.radial_segments = 7
	sphere.rings = 4
	rock.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	var acid := color.g > color.r + 0.2          # зелёный цвет = кислота
	if acid:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.5
	rock.material_override = mat
	world.add_child(rock)
	rock.global_position = from
	var tween := rock.create_tween()
	tween.tween_method(func(t: float):
		if is_instance_valid(rock):
			var p := from.lerp(land, t)
			p.y += 4.0 * arc_height * t * (1.0 - t)
			rock.global_position = p
			rock.rotation = Vector3(t * 6.0, t * 2.0, 0)
		, 0.0, 1.0, flight)
	tween.tween_callback(func():
		if acid:
			burst(world, land + Vector3(0, 0.3, 0), color, 14, 0.12)   # брызги кислоты
		_bomb_landed(world, land, tower, damage, gate, wall_top)
		if radius > 0.5:                    # огромный камень требушета — сильнее взрыв и тряска
			explosion(world, land, 2.0)
			play_sound("big_hit")
			if world.has_method("_shake_camera"):
				world._shake_camera(0.3, 0.5)
		rock.queue_free())


# Куда упало ядро: в башню (если ближе BOMB_HIT_RADIUS к её центру) — урон башне;
# иначе — урон стене и ВМЯТИНА на стене в этом месте (остаётся до конца забега).
static func _bomb_landed(world: Node3D, land: Vector3, tower, damage: float, gate, wall_top: float) -> void:
	explosion(world, land, 0.9)
	var hit_tower: bool = is_instance_valid(tower) and tower.is_in_group("heroes") \
		and Vector2(land.x - tower.global_position.x, land.z - tower.global_position.z).length() < BOMB_HIT_RADIUS
	if hit_tower:
		tower.take_damage(damage)
		return
	play_sound("wall_hit")
	if is_instance_valid(gate):
		gate.take_damage(damage)
	_wall_dent(world, Vector3(land.x, wall_top + 0.12, land.z))   # +0.12 — поверх латунных створок люков


# Вмятина: тёмный приплюснутый «кратер» + светлый ободок выбитого камня + ТРЕЩИНЫ лучами + обломки.
# ИЗМЕНЕНО (решение Никиты 21:27): вмятины ЗАДЕЛЫВАЮТСЯ сами — через DENT_LIFE сек кратер
# за 6 сек плавно «затягивается» (сжимается до нуля) и исчезает.
const DENT_LIFE := 25.0


static func _wall_dent(world: Node3D, pos: Vector3) -> void:
	return   # ИЗМЕНЕНО 22.12, 04:50 (Никита: «птички не должны оставлять вмятин на стене»): вмятин больше нет — ни от бомб, ни от камней
	var root := Node3D.new()
	world.add_child(root)
	root.position = pos
	root.rotation.y = randf() * TAU
	var r := randf_range(0.45, 0.6)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.62, 0.58, 0.52)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.05, 0.05)
	_dent_part(root, CylinderMesh.new(), r * 1.25, r * 1.25, 0.03, Vector3(0, 0.02, 0), stone)   # ободок
	_dent_part(root, CylinderMesh.new(), r, r * 0.6, 0.04, Vector3(0, 0.035, 0), dark)           # кратер (просел)
	# Трещины: 5 тонких тёмных полосок лучами от края кратера
	for k in 5:
		var crack := MeshInstance3D.new()
		var box := BoxMesh.new()
		var length := randf_range(0.4, 0.9)
		box.size = Vector3(0.04, 0.02, length)
		crack.mesh = box
		crack.material_override = dark
		var a := TAU * k / 5.0 + randf_range(-0.3, 0.3)
		crack.position = Vector3(sin(a), 0, cos(a)) * (r * 1.1 + length / 2.0) + Vector3(0, 0.04, 0)
		crack.rotation.y = a
		root.add_child(crack)
	for k in 3:
		var chunk := MeshInstance3D.new()
		var cube := BoxMesh.new()
		var s := randf_range(0.08, 0.16)
		cube.size = Vector3(s, s, s)
		chunk.mesh = cube
		chunk.material_override = stone
		var a := randf() * TAU
		chunk.position = Vector3(cos(a) * r * 1.6, 0.06, sin(a) * r * 1.6)
		chunk.rotation = Vector3(randf(), randf(), randf())
		root.add_child(chunk)
	# Самопочинка стены: подождать, сжаться в ноль, удалиться
	var tween := root.create_tween()
	tween.tween_interval(DENT_LIFE)
	tween.tween_property(root, "scale", Vector3(0.01, 1.0, 0.01), 6.0).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(root.queue_free)


static func _dent_part(root: Node3D, mesh: CylinderMesh, top: float, bottom: float, height: float, pos: Vector3, mat: Material) -> void:
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 9
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	root.add_child(node)
