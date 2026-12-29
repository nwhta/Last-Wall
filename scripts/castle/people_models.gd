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
# ИЗМЕНЕНО 28.12.2026 (задание 14): люди базы — 3D-игрушки из листов ChatGPT (chars/worker, chars/soldier).
#   Ноги — те же «узлы-суставы» (leg_l, leg_r), поэтому код ходьбы базы качает их без переделки.
const ToyChar = preload("res://scripts/td/toy_char.gd")
const TOY_PEOPLE := {"rifleman": "soldier", "machinegunner": "soldier", "sniper": "soldier", "officer": "soldier", "worker": "worker"}

static func _make_toy(kind: String) -> Dictionary:
	var node := Node3D.new()
	var c: Node3D = ToyChar.make(TOY_PEOPLE[kind], 1.75)
	node.add_child(c)
	var box: Node3D = null
	const SheetB = preload("res://scripts/castle/sheet_building.gd")
	if SheetB.has_model("raid_crate_wood"):                      # ящик в руках грузчика — игрушечный ящик
		box = Node3D.new()
		var crate := SheetB.model("raid_crate_wood")
		crate.scale = Vector3.ONE * (0.55 / maxf(SheetB.model_size("raid_crate_wood").x, 0.01))
		box.add_child(crate)
		box.position = Vector3(0, 0.95, -0.4)
		box.visible = false
		node.add_child(box)
	node.add_child(BlobShadow.make(Vector2(0.9, 0.9), 0.45))
	var arm: Node3D = c.arms[1] if c.arms.size() > 1 else null
	var ember: MeshInstance3D = null
	if kind == "machinegunner" and arm:                       # курильщик: огонёк сигареты в руке (у кисти)
		if _ember_mat == null:
			_ember_mat = StandardMaterial3D.new()
			_ember_mat.albedo_color = Color(1.0, 0.4, 0.1)
			_ember_mat.emission_enabled = true
			_ember_mat.emission = Color(1.0, 0.35, 0.05)
			_ember_mat.emission_energy_multiplier = 3.0
		ember = MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.035
		sp.height = 0.07
		ember.mesh = sp
		ember.material_override = _ember_mat
		var hand_len: float = 0.55 / maxf(c.get_child(0).scale.y, 0.01)   # длина руки в единицах модели (~0.55 м)
		ember.position = Vector3(0, -hand_len, -0.05 / maxf(c.get_child(0).scale.y, 0.01))
		arm.add_child(ember)
	return {"node": node, "legs": c.legs, "box": box, "ember": ember, "arm": arm}


# ИЗМЕНЕНО 28.12.2026: люди-заглушки — кубы с подписью (Style.PLACEHOLDER). legs/arm — пустые «шарниры»:
#   код ходьбы и работы качает их как раньше, просто их не видно. Ящик в руках — маленький коричневый куб.
const CUBE_PEOPLE := {"worker": "Рабочий", "rifleman": "Солдат", "machinegunner": "Пулемётчик", "sniper": "Снайпер",
	"officer": "Офицер", "sarge": "Сарж"}

static func _make_cube(kind: String) -> Dictionary:
	var node := Node3D.new()
	var col := Color(0.75, 0.6, 0.3) if kind == "worker" else Color(0.35, 0.45, 0.3)
	node.add_child(Style.cube(1.75, 0.55, col, CUBE_PEOPLE.get(kind, kind)))
	var legs: Array = []
	for i in 2:
		var leg := Node3D.new()
		node.add_child(leg)
		legs.append(leg)
	var arm := Node3D.new()
	arm.position = Vector3(0.3, 1.4, 0)
	node.add_child(arm)
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.35, 0.4)
	box.mesh = bm
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.5, 0.35, 0.2)
	box.material_override = mm
	box.position = Vector3(0, 1.1, -0.45)
	box.visible = false
	node.add_child(box)
	node.add_child(BlobShadow.make(Vector2(0.9, 0.9), 0.45))
	return {"node": node, "legs": legs, "box": box, "ember": null, "arm": arm}


# ИЗМЕНЕНО 28.12.2026, 21:40 (задание 18): НАСТОЯЩИЕ МОДЕЛИ ЛЮДЕЙ из листов ChatGPT (tools/modelkit CharacterBuilder).
#   У модели узлы body, leg_l, leg_r, arm_l, arm_r — у рук ось в плече, у ног в бедре: игра поворачивает их и так
#   ставит позу (руки на пулемёт, бинокль у глаз) или шаг — без скелета, это дёшево для телефона.
#   Модель уже в метрах (рост 1.8 м). Есть модель — она важнее куба-заглушки: этот человек готов, тест кубом ему не нужен.
const REAL_PEOPLE := {"machinegunner": "man_machinegunner", "sniper": "man_sniper",
	# ИЗМЕНЕНО 28.12.2026, 22:30 (задание 19): люди базы
	"worker": "man_worker", "rifleman": "man_soldier", "sarge": "man_soldier", "officer": "man_officer", "mechanic": "man_mechanic"}
const REAL_DIR := "res://assets/models/real/%s.glb"

static func has_real(kind: String) -> bool:
	return not Style.TOY and REAL_PEOPLE.has(kind) and ResourceLoader.exists(REAL_DIR % REAL_PEOPLE[kind])


static func _make_real(kind: String) -> Dictionary:
	var node := Node3D.new()
	var m: Node3D = load(REAL_DIR % REAL_PEOPLE[kind]).instantiate()
	node.add_child(m)
	var parts := {}
	for n in m.find_children("*", "Node3D", true, false):
		if String(n.name) in ["body", "leg_l", "leg_r", "arm_l", "arm_r"] and not parts.has(String(n.name)):
			parts[String(n.name)] = n
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(BlobShadow.make(Vector2(0.9, 0.9), 0.45))
	var legs: Array = []
	for n in ["leg_l", "leg_r"]:
		if parts.has(n):
			legs.append(parts[n])
	# ЯЩИК В РУКАХ (рабочие, грузчик у вертолёта): код базы просто включает/выключает box.visible.
	#   Мы ловим это включение (сигнал visibility_changed) и сами ставим позу: ящик виден — руки вперёд под ним,
	#   спрятан — руки опускаются. Так весь старый код «взял ящик / поставил ящик» работает без переделок.
	var box := Node3D.new()
	box.name = "Box"
	var crate := gear("gear_crate", 0.55)
	crate.position = Vector3(0, 1.0, -0.42)
	box.add_child(crate)
	box.visible = false
	node.add_child(box)
	var al: Node3D = parts.get("arm_l")
	var ar: Node3D = parts.get("arm_r")
	box.visibility_changed.connect(func():
		for a in [al, ar]:
			if a:
				a.rotation = Vector3(1.2, 0, (0.35 if a == ar else -0.35)) if box.visible else Vector3.ZERO)
	# снаряжение по роли: солдатам — винтовка за спиной наискось, механику — гаечный ключ в правой руке
	if kind in ["rifleman", "sarge"]:
		var rifle := gear("gear_assault_rifle", 0.9)
		rifle.position = Vector3(0, 1.2, 0.16)
		rifle.rotation = Vector3(0, PI * 0.5, 0)
		rifle.rotate(Vector3(0, 0, 1), 0.85)
		node.add_child(rifle)
	elif kind == "mechanic" and ar:
		var wr := gear("gear_wrench", 0.4)
		wr.position = Vector3(0, -0.6, -0.05)                 # в кисти: рука от плеча вниз ~0.6 м
		ar.add_child(wr)
	return {"node": node, "legs": legs, "box": box, "ember": null, "arm": ar,
		"arm_l": al, "arm_r": ar, "arms": [al, ar] if al and ar else [], "body": parts.get("body"), "real": true}


# Снаряжение из листов (пулемёт, винтовка, бинокль): модель длиной length метров вдоль своей длинной стороны
static func gear(name: String, length: float) -> Node3D:
	var m: Node3D = load(REAL_DIR % name).instantiate()
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.scale = Vector3.ONE * (length / maxf(maxf(box.size.x, box.size.z), 0.01))
	return m


static func make(kind: String) -> Dictionary:
	if has_real(kind):
		return _make_real(kind)
	if Style.PLACEHOLDER:
		return _make_cube(kind)
	if TOY_PEOPLE.has(kind) and ToyChar.exists(TOY_PEOPLE[kind]):
		return _make_toy(kind)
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
