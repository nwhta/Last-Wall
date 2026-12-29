# fire.gd
# ГОРЯЩАЯ ЛУЖА: лежит на земле несколько секунд и раз в 0.5 сек обжигает всех врагов внутри круга.
# Её создают: пушка с картой «Зажигательная смесь» и огнемёт с картой «Напалм».
#
# ИЗМЕНЕНО 24.12, 01:20 (Никита: «огонь сделать лучше, с анимацией горения; липкий напалм»):
#   Было: оранжевый цилиндр-«таблетка» и шарики-сферы.
#   Стало:
#     1. ЛУЖА — плоский квадрат с мягкой круглой текстурой: тёмная липкая смесь по краям,
#        раскалённая середина. Она «дышит» (яркость мерцает) и в конце темнеет и гаснет.
#     2. ЯЗЫКИ ПЛАМЕНИ — плоские картинки лицом к камере (billboard), аддитивные (светятся),
#        поднимаются, растут, крутятся — это и есть «анимация горения».
#     3. ИСКРЫ — маленькие яркие точки, взлетают вверх.
#   sticky = true (напалм): лужа ещё и ЗАМЕДЛЯЕТ вошедших врагов (enemy.sticky_t).
extends Node3D

const Effects = preload("res://scripts/td/effects.gd")

var dps: float = 10.0       # урон в секунду
var radius: float = 1.3
var duration: float = 3.0
var world: Node3D
var sticky := false          # ИЗМЕНЕНО 24.12, 01:20: напалм — липкий

var _tick := 0.0
var _age := 0.0
var _pool_mat: StandardMaterial3D
var _flames: CPUParticles3D
var _sparks: CPUParticles3D
static var _soft: Texture2D       # мягкое пятно — общее для всех луж


func _ready() -> void:
	# 1. Лужа на земле
	var pool := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.4, radius * 2.4)
	pool.mesh = plane
	pool.position.y = 0.02
	_pool_mat = StandardMaterial3D.new()
	_pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pool_mat.render_priority = 6   # ИЗМЕНЕНО 28.12.2026, 19:00: лужа огня поверх пятен на земле
	_pool_mat.albedo_texture = _pool_texture()
	# ИЗМЕНЕНО 24.12, 01:30: нарисованная лужа напалма (если уже есть) вместо градиента
	if sticky and ResourceLoader.exists("res://assets/textures/fx/fx_napalm_pool.png"):
		_pool_mat.albedo_texture = load("res://assets/textures/fx/fx_napalm_pool.png")
	_pool_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	pool.material_override = _pool_mat
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.rotation.y = randf() * TAU      # каждая лужа повёрнута по-своему — не одинаковые
	add_child(pool)

	# 2. Языки пламени
	_flames = _particles(18, 0.7, radius * 0.7, Vector2(1.2, 2.4), 0.5, 1.6, true)
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	fade.colors = PackedColorArray([Color(1.0, 0.95, 0.6, 0.0), Color(1.0, 0.6, 0.15, 0.9), Color(0.7, 0.08, 0.0, 0.0)])
	_flames.color_ramp = fade
	if not ResourceLoader.exists("res://assets/textures/fx/fx_flame_sheet.png"):
		_flames.angle_min = -180.0
		_flames.angle_max = 180.0
		_flames.angular_velocity_min = -120.0
		_flames.angular_velocity_max = 120.0
	add_child(_flames)

	# 3. Искры
	_sparks = _particles(6, 0.9, radius * 0.6, Vector2(2.0, 3.5), 0.12, 0.05, true)
	var sfade := Gradient.new()
	sfade.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	sfade.set_color(1, Color(1.0, 0.3, 0.0, 0.0))
	_sparks.color_ramp = sfade
	add_child(_sparks)


# Частицы: квадратики лицом к камере с мягким пятном. s0 → s1 — размер в начале и в конце жизни.
func _particles(amount: int, life: float, emit_r: float, vel: Vector2, s0: float, s1: float, additive: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = emit_r
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = vel.x
	p.initial_velocity_max = vel.y
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, s0))
	grow.add_point(Vector2(1.0, s1))
	p.scale_amount_curve = grow
	var quad := QuadMesh.new()
	quad.size = Vector2(0.6, 0.6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = 10          # ИЗМЕНЕНО 28.12.2026, 19:00: языки огня и искры — поверх пятен
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_texture()
	# ИЗМЕНЕНО 24.12, 01:30: нарисованный лист кадров огня (если уже есть) — настоящая анимация горения
	if additive and ResourceLoader.exists("res://assets/textures/fx/fx_flame_sheet.png"):
		m.albedo_texture = load("res://assets/textures/fx/fx_flame_sheet.png")
		m.particles_anim_h_frames = 4
		m.particles_anim_v_frames = 4
		p.anim_speed_min = 1.0
		p.anim_speed_max = 1.0
		p.anim_offset_max = 0.3
		p.angle_min = 0.0                      # ИЗМЕНЕНО 02:05: нарисованные языки — вверх, не крутить
		p.angle_max = 0.0
		p.angular_velocity_min = 0.0
		p.angular_velocity_max = 0.0
	quad.material = m
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static func _soft_texture() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		_soft = t
	return _soft


# Текстура лужи: в центре раскалённо-оранжевая, дальше тёмная липкая смесь, край прозрачный
static var _pool_tex: Texture2D
static func _pool_texture() -> Texture2D:
	if _pool_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
		g.colors = PackedColorArray([Color(1.0, 0.6, 0.15, 0.95), Color(0.85, 0.3, 0.05, 0.85), Color(0.18, 0.08, 0.03, 0.7), Color(0.1, 0.05, 0.02, 0.0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		_pool_tex = t
	return _pool_tex


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= duration:
		queue_free()
		return
	# Мерцание: яркость лужи «дышит»; последние 0.7 сек — гаснет (огонь стихает, лужа темнеет)
	var left := clampf((duration - _age) / 0.7, 0.0, 1.0)
	var flicker := 0.85 + 0.15 * sin(_age * 17.0) * sin(_age * 7.3)
	_pool_mat.albedo_color = Color(flicker * lerpf(0.4, 1.0, left), flicker * lerpf(0.3, 1.0, left), lerpf(0.3, 1.0, left), left)
	if left < 1.0:
		_flames.emitting = left > 0.3
		_sparks.emitting = false
	# Раз в 0.5 сек обжигаем всех, кто стоит в огне (и липкий напалм их держит)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy.get("flying"):
				continue
			var flat := Vector2(enemy.global_position.x - global_position.x, enemy.global_position.z - global_position.z)
			if flat.length() <= radius:
				enemy.call("take_damage", dps * 0.5, "fire")
				if sticky:
					enemy.set("sticky_t", 0.6)
