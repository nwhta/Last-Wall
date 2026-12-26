# ИЗМЕНЕНО 24.12, 08:20 (новый файл): общий «завод людей» для базы и главного меню.
# ИЗМЕНЕНО 26.12.2026, 13:25 (Никита: «модели людей прорисовать лучше»): все модели вылеплены заново — лица, круглые формы,
#   складки, снаряжение. Имена узлов и точки поворота прежние, поэтому ходьба и курение работают без переделки.
#   На человека ~3600 треугольников и ОДНА картинка 512×512 (раньше 5 картинок) — отрисовок столько же, памяти меньше.
# Раньше каждый человек собирался в коде из ~15 цветных брусков (и в базе, и в меню — две копии кода).
# Теперь — настоящие 3D-модели по картинкам от ChatGPT (собраны в Blender скриптом people.py):
#   pp_rifleman / pp_machinegunner / pp_sniper / pp_officer / pp_worker (.glb, 720–970 треугольников).
# В каждой модели части-узлы:
#   Body          — всё неподвижное (туловище, голова, оружие, снаряжение) — ОДИН меш, ОДИН материал (атлас);
#   Leg_L, Leg_R  — ноги, точка поворота в бедре (y=0.94) → для ходьбы просто крутим rotation.x;
#   Box           — ящик в руках грузчика (прячем/показываем);
#   Cig, Ember    — сигарета и тлеющий огонёк у пулемётчика.
# Итого человек = 3 отрисовки (тело + 2 ноги), раньше было ~8.
class_name PeopleModels
extends RefCounted

const SCENES := {
	"rifleman": preload("res://assets/models/people/pp_rifleman.glb"),
	"machinegunner": preload("res://assets/models/people/pp_machinegunner.glb"),
	"sniper": preload("res://assets/models/people/pp_sniper.glb"),
	"officer": preload("res://assets/models/people/pp_officer.glb"),
	"worker": preload("res://assets/models/people/pp_worker.glb"),
	"sarge": preload("res://assets/models/people/pp_sarge.glb"),      # ИЗМЕНЕНО 26.12.2026, 13:25: герой вылазки, пулемёт в руках
}

static var _ember_mat: StandardMaterial3D
const BlobShadow = preload("res://scripts/td/blob_shadow.gd")


# make(kind) — создаёт человека и возвращает словарь:
#   node — корень (ставим/вращаем его); legs — [левая, правая] (качаем rotation.x);
#   box — ящик или null; ember — огонёк сигареты или null.
# Модель смотрит в −Z, как и старые «брусковые» люди, поэтому код ходьбы менять не нужно.
static func make(kind: String) -> Dictionary:
	var node: Node3D = SCENES[kind].instantiate()
	var legs: Array = []
	for n in ["Leg_L", "Leg_R"]:
		var l: Node3D = node.get_node_or_null(n)
		if l:
			legs.append(l)
	var box: Node3D = node.get_node_or_null("Box")
	# ИЗМЕНЕНО 25.12, 03:05: огонёк теперь в руке (Arm_R → Ember), ищем по всему дереву
	var ember: MeshInstance3D = node.find_child("Ember", true, false) as MeshInstance3D
	var arm: Node3D = node.get_node_or_null("Arm_R")
	if ember:
		# огонёк светится сам (эмиссия) — виден и ночью; материал общий для всех курильщиков
		if _ember_mat == null:
			_ember_mat = StandardMaterial3D.new()
			_ember_mat.albedo_color = Color(1.0, 0.4, 0.1)
			_ember_mat.emission_enabled = true
			_ember_mat.emission = Color(1.0, 0.35, 0.05)
			_ember_mat.emission_energy_multiplier = 3.0
		ember.material_override = _ember_mat
	# тени от людей не нужны: каждая тень = ещё одна отрисовка на человека, а на телефоне это дорого
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# ИЗМЕНЕНО 24.12, 18:50 (Никита: «добавь тени»): мягкое пятно-тень под ногами. Настоящая тень от солнца
	#   стоила бы человеку ещё 3 отрисовки (тело + ноги в «карту теней»), пятно — 1 и есть даже на «Низкой».
	#   Без него люди будто парят над землёй.
	node.add_child(BlobShadow.make(Vector2(0.9, 0.9), 0.45))
	return {"node": node, "legs": legs, "box": box, "ember": ember, "arm": arm}


# smoke(parent, pos) — тонкий дымок сигареты: частицы с анимированной картинкой 4×4 (fx_cig_smoke_sheet.png).
#   Каждая частица за свою жизнь проигрывает 16 кадров — дым «вьётся», а не просто растёт кружок.
static func smoke(parent: Node3D, pos: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 12          # ИЗМЕНЕНО 25.12, 03:05 (Никита: «дым от курева должен быть виден»): гуще и крупнее
	p.lifetime = 2.8
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.12
	p.initial_velocity_max = 0.25
	p.gravity = Vector3(0.06, 0.05, 0)
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.15))
	grow.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var path := "res://assets/textures/fx/fx_cig_smoke_sheet.png"
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path)
		m.particles_anim_h_frames = 4      # картинка — сетка 4×4 кадров
		m.particles_anim_v_frames = 4
		m.particles_anim_loop = false
		p.anim_speed_min = 1.0             # 1.0 = все 16 кадров ровно за жизнь частицы
		p.anim_speed_max = 1.0
	q.material = m
	p.mesh = q
	p.position = pos
	parent.add_child(p)
	return p
