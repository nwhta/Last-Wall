# castle_outpost.gd — ИЗМЕНЕНО 23.12.2026, 23:00 (новый файл): ВОЕННЫЙ АВАНПОСТ на базе.
#
# Никита: «аванпост не похож на аванпост: нужны военные вышки, прожекторы, пулемёты, фонари,
# проезжающие танки, мрачная атмосфера — но чтобы телефон тянул».
#
# Что здесь строится (модели — blender_scripts/outpost_props.py):
#   1. ВЫШКИ на стене вместо бетонных блоков: каркас, мешки, пулемёт, прожектор.
#      Прожектор медленно водит головой туда-сюда, из него идёт ЛУЧ.
#   2. ФОНАРИ вдоль главной улицы и вокруг площади.
#   3. ТАНК объезжает площадь по кругу, башня поворачивается.
#   4. ГРУЗОВИК заезжает в ворота, стоит, задним ходом выезжает (ворота открываются).
#
# ГЛАВНЫЙ ТРЮК ДЛЯ ТЕЛЕФОНА: настоящих источников света здесь НЕТ. Настоящий свет (OmniLight/SpotLight)
#   на мобильном рендерере дорогой: каждый пересчитывает освещение всех мешей рядом. Поэтому:
#   • лампа и стекло прожектора — материал, который светится сам (emission) + glow экрана его размывает;
#   • ореол вокруг лампы — плоская картинка-кружок, всегда повёрнутая к камере (billboard), режим ADD;
#   • луч прожектора — полупрозрачный конус с шейдером: яркий у прожектора, тает к концу.
#   Всё это рисуется почти бесплатно, а выглядит как свет. Ночью ореолы и лучи ярче, днём — слабее.
extends Node3D

const MT = preload("res://scripts/castle/model_tex.gd")
const SheetToy = preload("res://scripts/castle/sheet_building.gd")   # ИЗМЕНЕНО 28.12.2026: игрушечные модели машин и вышек
const BlobShadow = preload("res://scripts/td/blob_shadow.gd")
const MeshMerge = preload("res://scripts/castle/mesh_merge.gd")   # ИЗМЕНЕНО 24.12, 05:40: склейка частей людей   # ИЗМЕНЕНО 24.12, 00:25
const TOWER := preload("res://assets/models/outpost/op_watchtower.glb")
const LAMP := preload("res://assets/models/outpost/op_lamp.glb")
const TANK := preload("res://assets/models/outpost/op_tank.glb")
const TRUCK := preload("res://assets/models/outpost/op_truck.glb")
const CRATES := preload("res://assets/models/outpost/op_crates.glb")
const TENT := preload("res://assets/models/outpost/op_tent.glb")

var castle: Node3D                  # castle.gd — читаем castle.night, двери ворот, координаты
var watch_spots: Array = []         # [Vector3] — где стоят вышки (castle.gd кладёт места бывших бетонных башен)

# То, что двигается, храним в массивах — mesh_merge.gd НЕ склеит их с неподвижными (см. его описание).
var _heads: Array = []              # [{node, base_yaw, phase, speed}] — головы прожекторов
var _beams: Array = []              # [ShaderMaterial] — лучи (яркость по ночи)
var _glows: Array = []              # [StandardMaterial3D] — ореолы фонарей
var _tank: Node3D
var _tank_turret: Node3D
var _truck: Node3D
var _truck_wheels: Array = []
var _time := 0.0

# --- ТАНК: патруль снаружи стены (см. раздел 4) ---
const TANK_R := 8.6                 # радиус «круга площади» — по нему стоят фонари и останавливается грузовик
const TANK_SPEED := 3.0 * 0.7       # м/с — патруль  # ИЗМЕНЕНО 27.12.2026, 01:50 (План 4, п.8): машины на 30% медленнее

# --- ГРУЗОВИК: заезд/стоянка/выезд ---
# Состояния: outside (ждёт за воротами) → in (едет внутрь) → park (стоит) → out (задним ходом) → outside
var _truck_state := "outside"
var _truck_t := 0.0                 # таймер текущего состояния
var _truck_z_out := 0.0             # точка за воротами
var _truck_z_park := 0.0            # где останавливается внутри
const TRUCK_X := 1.0                # правая полоса улицы
const TRUCK_SPEED := 6.0 * 0.7   # ИЗМЕНЕНО 27.12.2026, 01:50 (План 4, п.8): ×0.7;            # ИЗМЕНЕНО 03:15: по дороге от края карты быстрее (было 4); у стоянки тормозит сам


func build() -> void:
	_build_towers()
	_build_wall_lights()   # ИЗМЕНЕНО 29.12.2026, 17:35 (Никита: «маленькие фонарики убрать — освещение со стен»): было _build_lamps()
	_build_props()
	_build_supplies()   # ИЗМЕНЕНО 24.12, 01:45: ящики, патроны, бочки по двору
	# ИЗМЕНЕНО 29.12.2026 (Никита: «танк, что ездит, убираем; люди ходят — пока убираем»): танков и людей во дворе нет
	# _build_tank()
	# _build_patrol_tank()   # ИЗМЕНЕНО 24.12, 02:20: второй танк — патруль ВНУТРИ базы по кольцу вокруг плаца
	_build_truck()
	_build_mist()   # ИЗМЕНЕНО 24.12, 03:50: ночная дымка у земли
	_build_horde()  # ИЗМЕНЕНО 24.12, 05:20: силуэты зомби за стеной — угрозу видно глазами
	# ИЗМЕНЕНО 26.12.2026, 13:20 (Никита: «удали людишек, которые ходят по периметру»): часовых на стенах больше нет
	# _build_guards() # ИЗМЕНЕНО 24.12, 04:10: часовые в форме с винтовками патрулируют стены
	_build_heli()   # ИЗМЕНЕНО 24.12, 04:25: вертолёт — пролетает или садится на площадку
	_build_yard_people()   # ИЗМЕНЕНО 29.12.2026, 16:45 (Никита: «на базе люди ходят — моделями»): снова включены   # ИЗМЕНЕНО 24.12, 05:30: солдаты ходят по двору, офицер, грузчики таскают ящики — убрано 29.12.2026


# ---------------------------------------------------------------
# 1. ВЫШКИ С ПРОЖЕКТОРАМИ
# ---------------------------------------------------------------
func _build_towers() -> void:
	var center: Vector3 = castle.CENTER
	for p in watch_spots:
		var tower: Node3D = TOWER.instantiate()
		_toy_later.append([tower, "sheet_watchtower", ["SearchHead"], ""])   # ИЗМЕНЕНО 28.12.2026: игрушечная вышка
		# вышка стоит НА стене (высота стены WALL_H), чуть меньше натуральной — ноги влезают на дорожку стены
		tower.position = p + Vector3(0, castle.WALL_H, 0)
		tower.scale = Vector3.ONE * 0.8
		# «перед» модели (−Z после экспорта из Blender) смотрит НАРУЖУ, от центра базы:
		# поворот вокруг Y на угол atan2(−dx, −dz) разворачивает −Z в направление (dx, dz).
		var out: Vector3 = (p - center).normalized()
		tower.rotation.y = atan2(-out.x, -out.z)
		MT.apply(tower)
		add_child(tower)
		var head := tower.find_child("SearchHead", true, false) as Node3D
		if head == null:
			continue
		# ИЗМЕНЕНО 23.12, 23:35 (замер: 133 части на аванпост): голову прожектора ВЫНИМАЕМ из вышки и вешаем
		#   прямо на аванпост, сохранив её место в мире (global_transform). Тогда вышка целиком неподвижна,
		#   и mesh_merge склеит ВСЕ вышки в несколько мешей по материалам (7 команд вместо 7 × 6).
		var keep := head.global_transform
		head.get_parent().remove_child(head)
		add_child(head)
		head.global_transform = keep
		head.add_child(_make_beam())
		# ИЗМЕНЕНО 26.12.2026, 11:20 (Никита: «база открывается и виснет»): настоящий SpotLight УБРАН. Луч ходит по базе, и
		#   у каждого предмета число ламп над ним всё время менялось. Для видеокарты «1 лампа» и «3 лампы» — РАЗНЫЕ
		#   шейдеры, и она готовила их прямо во время игры (это и есть зависание). Вместо света — светлое пятно на земле,
		#   которое едет за лучом (_move_pools): выглядит так же, а шейдер один на всех.
		var pool := _make_pool(Color(1.0, 0.95, 0.82), 9.0)
		add_child(pool)
		_search_pools.append([head, pool])
		_heads.append({"node": head, "base_yaw": head.rotation.y, "phase": randf() * TAU, "speed": randf_range(0.25, 0.4)})


# Луч прожектора: конус длиной 22 м. CylinderMesh вытянут вдоль Y — кладём его вдоль −Z (вперёд)
# и чуть вниз (на землю перед стеной). Узкий конец — у стекла.
func _make_beam() -> MeshInstance3D:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.25
	cone.bottom_radius = 3.2
	cone.height = 18.0
	cone.radial_segments = 12
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var mat := ShaderMaterial.new()
	mat.shader = _beam_shader()
	cone.material = mat
	_beams.append(mat)
	var beam := MeshInstance3D.new()
	beam.mesh = cone
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# центр конуса — на середине длины; поворот −90° по X кладёт ось Y вперёд (−Z), ещё −14° — наклон вниз
	# ИЗМЕНЕНО 24.12, 01:30 (Никита: «конусы света перепутаны»): было −114° — так ось Y (узкий яркий конец)
	#   уходила ВПЕРЁД, к земле, а широкий — торчал у прожектора: конус стоял задом наперёд.
	#   Поворот вокруг X на θ переводит ось Y в (0, cos θ, sin θ). Узкий конец должен смотреть НАЗАД-ВВЕРХ,
	#   к прожектору: (0, sin 24°, cos 24°) → cos θ = sin 24°, sin θ = cos 24° → θ = 90° − 24° = 66°.
	beam.rotation_degrees = Vector3(90.0 - 24.0, 0, 0)
	beam.position = Vector3(0, -9.0 * sin(deg_to_rad(24.0)), -9.0 * cos(deg_to_rad(24.0)))   # центр — на середине (18/2)
	return beam


static var _beam_sh: Shader = null
func _beam_shader() -> Shader:
	if _beam_sh == null:
		_beam_sh = Shader.new()
		# UV.y у боковины цилиндра: 0 наверху (узкий конец, у прожектора) → 1 внизу (широкий конец).
		# Яркость = (1 − UV.y)²: у стекла ярко, к концу плавно тает в ноль — нет резкой границы.
		# blend_add — свет СКЛАДЫВАЕТСЯ с картинкой (ничего не затемняет); depth_draw_never — луч не
		# закрывает предметы за собой; cull_disabled — видны обе стороны конуса.
		_beam_sh.code = """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.93, 0.75, 1.0);
uniform float strength = 0.25;
void fragment() {
	float fade = pow(1.0 - UV.y, 2.0);
	// края конуса (где смотрим «вскользь») — прозрачнее: луч мягкий, без резкого контура
	float soft = pow(abs(dot(NORMAL, VIEW)), 1.5);
	ALBEDO = tint.rgb;
	ALPHA = fade * soft * strength;
}
"""
	return _beam_sh


# ---------------------------------------------------------------
# 2. ФОНАРИ
# ---------------------------------------------------------------
# СВЕТ СО СТЕН (ИЗМЕНЕНО 29.12.2026, 17:35, новая функция). Фонари-столбики во дворе убраны — теперь двор освещают
#   прожекторы на стене: через каждые ~10 м по кругу стены. На верху стены — ореол лампы, на земле — пятно света,
#   отодвинутое на 5 м внутрь двора (свет падает со стены вниз и вперёд). Это те же картинки, что были у фонарей:
#   ореол и пятно почти ничего не стоят телефону, настоящих источников света (OmniLight) нет.
func _build_wall_lights() -> void:
	var center: Vector3 = castle.CENTER
	var n := 18
	for i in n:
		var ang := TAU * (i + 0.5) / n
		var p: Vector3 = castle._on_wall(ang)
		if absf(p.x) < 4.0 and p.z > center.z:        # у ворот не ставим — там свои огни
			continue
		var inward := Vector3(center.x - p.x, 0, center.z - p.z).normalized()
		add_child(_make_glow(p + inward * 0.6 + Vector3(0, castle.WALL_H + 0.9, 0), 2.4))
		var pool := _make_pool(Color(1.0, 0.86, 0.6), 15.0)
		pool.position = p + inward * 5.0 + Vector3(0, POOL_Y, 0)
		add_child(pool)


func _build_lamps() -> void:
	var plaza: Vector3 = castle.PLAZA_CENTER
	var gate_z: float = castle._front_z(0.0)
	var spots: Array = []
	# вдоль главной улицы от ворот к площади, по обе стороны, каждые ~6 м
	var z := gate_z - 9.0       # ИЗМЕНЕНО 24.12, 05:25 (Никита: «фонарь буквой Г перед воротами убрать»): было −3
	var k := 1
	while z > plaza.z + castle.PLAZA_R + 2.0:
		var side := -1.0 if k % 2 == 0 else 1.0
		spots.append([Vector3(2.4 * side, 0, z), -side])   # кронштейн смотрит к дороге
		z -= 6.0
		k += 1
	# вокруг площади — 4 фонаря по диагоналям (снаружи круга танка)
	for deg in [45, 135, 225, 315]:
		var a := deg_to_rad(deg)
		spots.append([plaza + Vector3(cos(a), 0, sin(a)) * 12.6, 0.0, plaza])   # ИЗМЕНЕНО 24.12, 02:20: за кольцевой дорогой
	for s in spots:
		var lamp: Node3D = LAMP.instantiate()
		lamp.position = s[0]
		if s.size() > 2:
			# фонарь у площади: кронштейн к центру площади
			var to_c: Vector3 = (s[2] - s[0]).normalized()
			lamp.rotation.y = atan2(-to_c.x, -to_c.z)
		else:
			lamp.rotation.y = PI / 2 * s[1]     # улица: кронштейн поперёк к середине дороги
		MT.apply(lamp)
		_no_shadow(lamp)   # тонкий столб — тень почти не видна, а стоит лишней отрисовки
		add_child(lamp)
		# ореол там, где лампа: в модели лампа на 0.85 м «вперёд» (−Z) и на высоте 4.56 м.
		# ИЗМЕНЕНО 23.12, 23:35: ореол — ребёнок аванпоста, не фонаря (позиция пересчитана в мир через
		#   lamp.transform * точка). Тогда сам фонарь неподвижный и склеивается со всеми фонарями.
		add_child(_make_glow(lamp.transform * Vector3(0, 4.5, -0.85), 2.2))
		# ИЗМЕНЕНО 26.12.2026, 11:20: вместо настоящего OmniLight — тёплый круг света на земле. Раньше свет был только у 7 фонарей
		#   (лимит телефона), теперь светят ВСЕ: круг — это просто картинка, она почти бесплатная.
		var pool := _make_pool(Color(1.0, 0.8, 0.5), 13.0)
		pool.position = lamp.transform * Vector3(0, 0, -0.85) + Vector3(0, POOL_Y, 0)
		add_child(pool)


# КРУГ СВЕТА НА ЗЕМЛЕ (ИЗМЕНЕНО 26.12.2026, 11:20, новая функция). Плоский квадрат с мягким кругом, который СКЛАДЫВАЕТСЯ с тем, что под
#   ним (blend_add): земля в круге становится светлее, как под лампой. Яркость ночью ставит _process через _pools.
#   color — цвет света, size — диаметр круга в метрах.
const POOL_Y := 0.16                 # чуть выше асфальта и дорожек, иначе круг «мигает» сквозь них
var _pools: Array = []               # материалы кругов: ночью проявляются, днём прозрачные
var _search_pools: Array = []        # [голова прожектора, его пятно на земле]

func _make_pool(color: Color, size: float) -> MeshInstance3D:
	var mi := _make_glow(Vector3.ZERO, size)     # та же мягкая круглая картинка, что у ореола лампы
	var mat := (mi.mesh as QuadMesh).material as StandardMaterial3D
	_glows.erase(mat)                            # ореол и круг светят по-разному — яркость ставим отдельно
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	mat.albedo_color = Color(color, 0.0)
	_pools.append(mat)
	mi.rotation_degrees.x = -90.0                # положить на землю
	return mi


# ПЯТНА ПРОЖЕКТОРОВ (ИЗМЕНЕНО 26.12.2026, 11:20): каждый кадр ставим пятно туда, где луч упёрся в землю.
#   Луч наклонён вниз на 24°, поэтому дальность = высота прожектора / tan(24° + наклон головы).
func _move_pools() -> void:
	for sp in _search_pools:
		var head: Node3D = sp[0]
		var down := deg_to_rad(24.0) - head.rotation.x
		var far := clampf(head.position.y / tan(maxf(down, 0.1)), 4.0, 30.0)
		var dir := Vector3(-sin(head.rotation.y), 0, -cos(head.rotation.y))
		sp[1].position = Vector3(head.position.x, POOL_Y, head.position.z) + dir * far


# Ореол: квадрат с мягким кругом, всегда лицом к камере (billboard), режим сложения света.
static var _glow_tex: Texture2D = null
func _make_glow(pos: Vector3, size: float) -> MeshInstance3D:
	if _glow_tex == null:
		# Рисуем кружок в коде (GradientTexture2D, радиальный): белый в центре → прозрачный по краю.
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.set_color(1, Color(1, 1, 1, 0))
		grad.add_point(0.25, Color(1, 1, 1, 0.55))
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 64
		tex.height = 64
		_glow_tex = tex
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.no_depth_test = false
	mat.albedo_texture = _glow_tex
	mat.albedo_color = Color(1.0, 0.8, 0.5, 0.6)
	_glows.append(mat)
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ---------------------------------------------------------------
# 3. ЯЩИКИ И ПАЛАТКИ у ворот (там, где раньше были пустыри у стены)
# ---------------------------------------------------------------
func _build_props() -> void:
	var gate_z: float = castle._front_z(0.0)
	var items := [
		[CRATES, Vector3(4.6, 0, gate_z - 3.2), 0.4],
		[CRATES, Vector3(-4.8, 0, gate_z - 3.6), 2.5],
	]
	for it in items:
		var m: Node3D = it[0].instantiate()
		m.position = it[1]
		m.rotation.y = it[2]
		MT.apply(m)
		add_child(m)   # ИЗМЕНЕНО 24.12, 00:25: тень ящикам вернули — после склейки она почти ничего не стоит


# ---------------------------------------------------------------
# ИЗМЕНЕНО 24.12, 01:45 (Никита: «на площади и вокруг — патроны, ящики; где-то больше, где-то меньше»):
#   СКЛАДЫ ПОД ОТКРЫТЫМ НЕБОМ. Каждая точка — кучка: деревянные ящики (модель op_crates),
#   оливковые патронные ящики штабелем, бочки с топливом. Сколько предметов — у каждой точки своё
#   (density 1…3): у штаба и ворот — склад побольше, на углах площади — пара ящиков.
#   Все кучки неподвижные → castle.gd потом склеит их с остальным двором (mesh_merge): почти бесплатно.
#   Точки выбраны в свободных местах: не на кольце танка, не на улицах, не на участках зданий.
# ---------------------------------------------------------------
const SUPPLY_SPOTS := [
	[Vector3(-8.5, 0, -19.5), 3], [Vector3(8.5, 0, -19.5), 2],     # у штаба
	[Vector3(-9.8, 0, 7.0), 2], [Vector3(9.8, 0, 7.0), 3],          # передние углы двора
	[Vector3(-5.6, 0, 9.4), 1], [Vector3(5.8, 0, 9.2), 2],          # у ворот, по бокам улицы (ИЗМЕНЕНО 01:55: подальше от поперечной улицы)
	[Vector3(-4.6, 0, -2.0), 1], [Vector3(4.2, 0, -10.5), 1],       # края плаца — немного
	[Vector3(-19.8, 0, 12.8), 2], [Vector3(19.8, 0, -28.0), 2],     # углы у стен
]

# ГДЕ СТАВИТЬ ЯЩИКИ (ИЗМЕНЕНО 29.12.2026, новая функция; Никита: «ящики — там, где нет зданий и нет участков под стройку»).
#   1) старые точки SUPPLY_SPOTS, кроме тех, что залезают на участок здания, площадку вертолёта или Штаб;
#   2) площадь и кольцо танка убраны — середина двора свободна: обходим её сеткой 4 × 4 м и в случайных свободных
#      клетках ставим ещё кучки. Главную улицу от ворот (|x| < 2.8) не занимаем — по ней ездит грузовик.
#   Возвращает список [точка, плотность кучки 1…3].
func _free_spot(p: Vector3) -> bool:
	var margin: float = castle.PLOT_SIZE / 2.0 + 1.8
	for id in castle.PLOTS:
		var c: Vector3 = castle.PLOTS[id]
		if absf(p.x - c.x) < margin and absf(p.z - c.z) < margin:
			return false
	if absf(p.x - castle.PAD_POS.x) < margin and absf(p.z - castle.PAD_POS.z) < margin:
		return false
	if absf(p.x - castle.KEEP_POS.x) < 10.5 and absf(p.z - castle.KEEP_POS.z) < 6.5:   # Штаб ≈ 16 × 7 м и подход к нему
		return false
	return true


func _supply_spots(rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	for spot in SUPPLY_SPOTS:
		if _free_spot(spot[0]):
			out.append(spot)
	var grid: Array = []
	var z := -16.0
	while z <= 12.0:
		var x := -12.0
		while x <= 12.0:
			var p := Vector3(x, 0, z)
			if absf(x) > 2.8 and _free_spot(p):
				grid.append(p)
			x += 4.0
		z += 4.0
	grid.shuffle()
	for i in mini(6, grid.size()):
		out.append([grid[i], rng.randi_range(1, 3)])
	return out


func _build_supplies() -> void:
	var rng := RandomNumberGenerator.new()
	# ИЗМЕНЕНО 24.12, 04:20 (Никита: «мешки, патроны, ящики — менять при каждом переходе между экранами»):
	#   было rng.seed = 7741 (всегда одинаково). Теперь случайно при каждой загрузке базы:
	#   какие точки заняты (≈ 3 из 4), сколько в кучке, как повёрнута.
	rng.randomize()
	var olive := StandardMaterial3D.new()
	olive.albedo_texture = load("res://assets/textures/tex_op_olive.png")
	olive.albedo_color = Color(0.55, 0.56, 0.45)
	olive.roughness = 0.9
	var stencil := StandardMaterial3D.new()          # жёлтая трафаретная полоска на патронном ящике
	stencil.albedo_color = Color(0.8, 0.68, 0.2)
	var drum := StandardMaterial3D.new()
	drum.albedo_texture = load("res://assets/textures/tex_metal_rust.png") if ResourceLoader.exists("res://assets/textures/tex_metal_rust.png") else null
	drum.albedo_color = Color(0.42, 0.36, 0.3)
	drum.metallic = 0.4
	drum.roughness = 0.7
	for spot in _supply_spots(rng):
		if rng.randf() < 0.25:
			continue
		var base: Vector3 = spot[0] + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8))
		var density: int = clampi(spot[1] + rng.randi_range(-1, 1), 1, 3)
		var yaw := rng.randf_range(0, TAU)
		var root := Node3D.new()
		root.position = base
		root.rotation.y = yaw
		add_child(root)
		# ИЗМЕНЕНО 29.12.2026, 18:55 (Никита: «не надо кубов — везде модели»): кучка собирается из реалистичных
		#   моделей (rprop_* — те же, что в вылазке): деревянные и металлические ящики, ящик с добычей, бочки топлива.
		#   Раньше патронные ящики, бочки и мешки были коробками и цилиндрами из кода.
		var Real = preload("res://scripts/castle/sheet_building.gd")
		var n := density + rng.randi_range(1, 2)
		for k in n:
			var kind: String = ["rprop_crate_wood", "rprop_crate_metal", "rprop_crate_loot"][rng.randi_range(0, 2)]
			var c: Node3D = Real.real(kind + "_low", rng.randf_range(0.6, 0.8))   # ИЗМЕНЕНО 30.12.2026 00:50: лёгкие копии (150 треугольников вместо 2400)
			var layer := 0 if k < (n + 1) / 2 else 1          # нижний ряд, на нём — верхний (короче)
			var idx := k if layer == 0 else k - (n + 1) / 2
			c.position = Vector3(0.9 + idx * 0.78, layer * 0.62, 0.6 + layer * 0.05)
			c.rotation.y = rng.randf_range(-0.15, 0.15)
			root.add_child(c)
		for k in density - 1 + rng.randi_range(0, 1):
			var dr: Node3D = Real.real("rprop_barrel_fuel_low", 0.9, true)
			dr.position = Vector3(-1.0 - (k % 2) * 0.62, 0, 0.6 + (k / 2) * 0.62)
			dr.rotation.y = rng.randf_range(0, TAU)
			root.add_child(dr)
		root.add_child(BlobShadow.make(Vector2(3.6, 2.8), 0.35))


func _supply_box(root: Node3D, pos: Vector3, size: Vector3, body: Material, stripe: Material, yaw: float) -> void:
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	b.mesh = bm
	b.material_override = body
	b.position = pos
	b.rotation.y = yaw
	root.add_child(b)
	var s := MeshInstance3D.new()                    # полоска-маркировка на торце
	var sm := BoxMesh.new()
	sm.size = Vector3(size.x * 0.5, size.y * 0.22, 0.01)
	s.mesh = sm
	s.material_override = stripe
	s.position = Vector3(0, 0.02, size.z / 2.0 + 0.006)
	b.add_child(s)


func _supply_drum(root: Node3D, pos: Vector3, mat: Material) -> void:
	var d := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.28
	cm.bottom_radius = 0.28
	cm.height = 0.85
	cm.radial_segments = 10
	d.mesh = cm
	d.material_override = mat
	d.position = pos + Vector3(0, 0.425, 0)
	root.add_child(d)


# ИЗМЕНЕНО 23.12, 23:25: замер на базе — аванпост добавил ~120 команд отрисовки (draw calls).
# Каждый меш, который отбрасывает тень, рисуется ДВАЖДЫ: в карту теней и на экран. Мелочь (фонари,
# ящики) тенью ничего не добавляет к картинке — выключаем, это самая дешёвая экономия.
static func _no_shadow(model: Node) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------
# 4. ТАНК — патруль СНАРУЖИ стены
# ИЗМЕНЕНО 23.12, 23:10 (Никита: «танк ездит за стеной, а не внутри»): маршрут — прямоугольник со
#   скруглёнными углами в PATROL_OFF м от стены (за откосом холма, на нижней земле: y = −HILL).
#   Маршрут — заранее посчитанная ломаная из точек; танк едет по ней с постоянной скоростью.
# ---------------------------------------------------------------
const PATROL_OFF := 7.5      # м от стены наружу (откос холма — 7 м, дальше ровная земля)
const PATROL_ROUND := 6.0    # радиус скругления углов маршрута
var _path: Array = []        # [Vector3] — точки маршрута по кругу
var _path_len: Array = []    # накопленная длина до каждой точки
var _path_total := 0.0
var _tank_s := 0.0           # сколько метров танк проехал по маршруту (по кругу)


func _build_tank() -> void:
	_tank = TANK.instantiate()
	_toy_later.append([_tank, "sheet_tank", [], "Turret"])                  # ИЗМЕНЕНО 28.12.2026: игрушечный танк
	MT.apply(_tank)
	add_child(_tank)
	_tank_turret = _tank.find_child("Turret", true, false) as Node3D
	_tank.scale = Vector3.ONE * 0.85
	_tank.add_child(BlobShadow.make(Vector2(4.0, 7.0), 0.45))   # ИЗМЕНЕНО 24.12, 00:25: темнее под корпусом
	_build_patrol_path()
	_tank_s = randf() * _path_total
	_place_tank(0.0)


# Скруглённый прямоугольник: 4 угла, у каждого — дуга четверть круга из 6 точек. Центры дуг отступают
# от углов внутрь на PATROL_ROUND, поэтому прямые участки получаются сами (между концами соседних дуг).
func _build_patrol_path() -> void:
	var c: Vector3 = castle.CENTER
	var hx: float = castle.SQ_SIDE + PATROL_OFF - PATROL_ROUND
	var hf: float = castle.SQ_FRONT + PATROL_OFF - PATROL_ROUND
	var hb: float = castle.SQ_BACK + PATROL_OFF - PATROL_ROUND
	# углы по кругу против часовой (если смотреть сверху): перед-право, зад-право, зад-лево, перед-лево
	var corners := [[Vector2(hx, hf), 0.0], [Vector2(hx, -hb), -90.0], [Vector2(-hx, -hb), -180.0], [Vector2(-hx, hf), -270.0]]
	for cr in corners:
		var cc: Vector2 = cr[0]
		for k in 7:
			var a := deg_to_rad(cr[1] + 90.0 - k * 15.0)      # дуга 90° шагами по 15°
			var q := cc + Vector2(cos(a), sin(a)) * PATROL_ROUND
			_path.append(c + Vector3(q.x, -castle.HILL, q.y))
	_path_len = [0.0]
	for i in range(1, _path.size() + 1):
		_path_len.append(_path_len[i - 1] + _path[i - 1].distance_to(_path[i % _path.size()]))
	_path_total = float(_path_len[-1])


# Точка маршрута на расстоянии s: находим отрезок, внутри него — линейная интерполяция.
func _path_point(s: float) -> Vector3:
	s = fposmod(s, _path_total)
	for i in _path.size():
		if s <= _path_len[i + 1]:
			var t: float = (s - _path_len[i]) / maxf(0.001, _path_len[i + 1] - _path_len[i])
			return _path[i].lerp(_path[(i + 1) % _path.size()], t)
	return _path[0]


func _place_tank(delta: float) -> void:
	var p := _path_point(_tank_s)
	var ahead := _path_point(_tank_s + 1.5)        # точка чуть впереди — куда смотреть
	var dir := ahead - p
	_tank.position = p + dir.normalized().cross(Vector3.UP) * _lane(_tank)
	var want := atan2(-dir.x, -dir.z)              # «перед» модели — −Z
	# поворачиваем корпус плавно (lerp_angle), чтобы на углах не было рывка
	_tank.rotation.y = want if delta == 0.0 else lerp_angle(_tank.rotation.y, want, minf(1.0, delta * 4.0))


# ---------------------------------------------------------------
# 5. ГРУЗОВИК
# ИЗМЕНЕНО 24.12, 02:35 (Никита: «машина едет задом наперёд — не комильфо; шлагбаум поднимается;
#   машина через ворота — пореже»):
#   Было: въезжает до площади, стоит, выезжает ЗАДНИМ ходом.
#   Стало: КРУГ ПО БАЗЕ — всё время передом:
#     за воротами → (шлагбаум вверх, створки в стороны) → въезд → направо по поперечной улице →
#     вверх по правой улице → СТОЯНКА у складов (разгрузка 6–10 с) → налево по кольцу вокруг плаца
#     (верхняя половина) → вниз по левой улице → направо по поперечной → к воротам → выезд.
#   Маршрут — ломаная; углы скруглены дугами (_round_path), грузовик смотрит туда, куда едет.
#   Следующий рейс — через 45–90 с (было 10–20 с).
# ---------------------------------------------------------------
var _truck_path: Array = []        # точки маршрута
var _truck_plen: Array = []        # накопленная длина до каждой точки
var _truck_s := 0.0                # сколько метров проехал по маршруту
var _truck_park_s := 0.0           # на каком метре маршрута стоянка
var _truck_parked := false

func _build_truck() -> void:
	_truck = TRUCK.instantiate()
	_toy_later.append([_truck, "sheet_truck", [], ""])                      # ИЗМЕНЕНО 28.12.2026: игрушечный грузовик
	MT.apply(_truck)
	add_child(_truck)
	_truck.add_child(BlobShadow.make(Vector2(3.0, 7.4), 0.45))  # ИЗМЕНЕНО 24.12, 00:25
	for w in _truck.find_children("Wheel_*", "", true, false):
		_truck_wheels.append(w)
	var gate_z: float = castle._front_z(0.0)
	var pc: Vector3 = castle.PLAZA_CENTER
	var r: float = castle.RING_R
	# ИЗМЕНЕНО 24.12, 03:15 (Никита: «любые машины приезжают С КРАЯ карты и уезжают В КРАЙ карты — только там
	#   исчезают»): маршрут начинается и кончается в 300 м от базы, на конце кривой дороги (castle_outside.gd),
	#   там, куда камера не достаёт. Едем по точкам этой дороги: туда — по правой полосе (+0.9 м),
	#   обратно — по другой (−0.9 м).
	var road_pts := [Vector3(0, 0, 300), Vector3(3, 0, 180), Vector3(0, 0, 118), Vector3(-3, 0, 80),
		Vector3(2, 0, 54), Vector3(-4, 0, 38), Vector3(1, 0, 26)]
	var raw: Array = []
	for q in road_pts:
		raw.append(q + Vector3(0.9, 0, 0))
	# ИЗМЕНЕНО 24.12, 03:55: через ворота — строго ПО ЦЕНТРУ и прямо (5 м до и после проёма),
	#   поворот на поперечную улицу — только когда кузов уже прошёл ворота.
	raw.append_array([Vector3(0, 0, gate_z + 6.0), Vector3(0, 0, gate_z - 1.0)])
	raw.append_array([
		Vector3(0, 0, 11.6),
		Vector3(12.6, 0, 12.8),
	])
	# верхняя половина кольца: от угла 0 (справа) через −90° (сзади, у штаба) до −180° (слева)
	# ИЗМЕНЕНО 26.12.2026, 13:20: круглой дороги нет — едем по прямой улице за Штабом
	raw.append_array([Vector3(12.6, 0, pc.z - r), Vector3(-12.6, 0, pc.z - r)])
	raw.append_array([Vector3(-12.6, 0, 12.8), Vector3(0, 0, 12.0),
		Vector3(0, 0, gate_z - 1.0), Vector3(0, 0, gate_z + 6.0)])
	for i in range(road_pts.size() - 1, -1, -1):
		raw.append(road_pts[i] + Vector3(-0.9, 0, 0))
	_truck_path = _round_path(raw, 3.0)
	_truck_plen = [0.0]
	for i in range(1, _truck_path.size()):
		_truck_plen.append(_truck_plen[i - 1] + _truck_path[i - 1].distance_to(_truck_path[i]))
	_truck_park_s = _nearest_s(Vector3(12.6, 0, -1.0))   # временно; настоящую стоянку выбирает _pick_delivery()
	_truck.visible = false
	_truck_state = "outside"
	_truck_t = randf_range(8.0, 20.0)


# Скругление углов ломаной: у каждого внутреннего угла вместо точки — дуга (квадратичная кривая Безье
# из 6 точек) от «за radius до угла» до «radius после угла».
func _round_path(pts: Array, radius: float) -> Array:
	var out: Array = [pts[0]]
	for i in range(1, pts.size() - 1):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var c: Vector3 = pts[i + 1]
		var r1 := minf(radius, a.distance_to(b) * 0.45)
		var r2 := minf(radius, b.distance_to(c) * 0.45)
		var p0 := b + (a - b).normalized() * r1
		var p2 := b + (c - b).normalized() * r2
		for k in 7:
			var t := k / 6.0
			out.append(p0.lerp(b, t).lerp(b.lerp(p2, t), t))
	out.append(pts[pts.size() - 1])
	return out


# Выбрать, КУДА везти: случайное ПОСТРОЕННОЕ здание из тех, к которым ведут улицы грузовика
#   (правый ряд — на пути «туда», левый — на пути «обратно»). Стоянка — точка улицы напротив здания.
#   Вернуть false, если построенных зданий нет.
func _pick_delivery() -> bool:
	var ids: Array = []
	for id in castle.PLOTS:
		var c: Vector3 = castle.PLOTS[id]
		if Profile.view_level(id) > 0 and absf(c.x) > 14.0 and absf(c.x) < 22.0:   # ИЗМЕНЕНО 27.12.2026: Ферма снаружи стены — грузовик туда не ездит
			ids.append(id)
	if ids.is_empty():
		return false
	var c: Vector3 = castle.PLOTS[ids.pick_random()]
	var stop := Vector3(signf(c.x) * 12.6, 0, c.z)
	# у правой улицы стоянка — на пути туда (s меньше), у левой — на обратном пути: ищем ближайшую точку
	#   только в своей половине маршрута, чтобы не перепутать с другой улицей
	_truck_park_s = _nearest_s(stop)
	return true


# Есть ли кто-то из others перед машиной ближе dist (в конусе ±35° по ходу)?
func _blocked_ahead(car: Node3D, dist: float, others: Array) -> bool:
	var fwd := -car.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	for o in others:
		if o == null or not is_instance_valid(o) or not o.visible:
			continue
		var to: Vector3 = o.global_position - car.global_position
		to.y = 0.0
		if to.length() < dist and to.length() > 0.1 and fwd.angle_to(to.normalized()) < deg_to_rad(35.0):
			return true
	return false


func _nearest_s(p: Vector3) -> float:
	var best := 0
	for i in _truck_path.size():
		if _truck_path[i].distance_to(p) < _truck_path[best].distance_to(p):
			best = i
	return _truck_plen[best]


func _truck_point(s: float) -> Vector3:
	for i in range(1, _truck_path.size()):
		if s <= _truck_plen[i]:
			var t: float = (s - _truck_plen[i - 1]) / maxf(0.001, _truck_plen[i] - _truck_plen[i - 1])
			return _truck_path[i - 1].lerp(_truck_path[i], t)
	return _truck_path[_truck_path.size() - 1]


func _process(delta: float) -> void:
	_time += delta
	if Style.TOY and not _toy_done and _time > 0.05:   # ИЗМЕНЕНО 28.12.2026: переодевание — только в игрушечном стиле
		_process_toy_later()
	var night: float = castle.night
	# прожекторы: голова качается ±50° вокруг «наружу», немного «дышит» по высоте
	for h in _heads:
		var node: Node3D = h.node
		node.rotation.y = h.base_yaw + sin(_time * h.speed + h.phase) * deg_to_rad(75.0)   # шире: луч заходит и вдоль стены
		node.rotation.x = sin(_time * h.speed * 0.7 + h.phase) * deg_to_rad(4.0)
	# днём лучи почти не видны, ночью — хорошо видны
	# ИЗМЕНЕНО 24.12, 05:25: днём прожекторы и фонари ВЫКЛЮЧЕНЫ (было — слабо светились и днём)
	var on := smoothstep(0.15, 0.6, castle.dark)
	# ИЗМЕНЕНО 26.12.2026, 11:20: круги света вместо настоящих ламп (см. _make_pool)
	for m in _pools:
		m.albedo_color.a = 0.5 * on
	_move_pools()
	var beam_k := 0.3 * on
	for m in _beams:
		m.set_shader_parameter("strength", beam_k)
	var glow_a := 0.75 * on
	for m in _glows:
		m.albedo_color.a = glow_a
	_update_tank(delta)
	_update_patrol_tank(delta)
	_update_horde(delta)   # ИЗМЕНЕНО 24.12, 05:20
	_update_guards(delta)  # ИЗМЕНЕНО 24.12, 04:10
	_update_heli(delta)    # ИЗМЕНЕНО 24.12, 04:25
	_update_yard_people(delta)
	_update_truck(delta)


func _update_tank(delta: float) -> void:
	if _tank == null:
		return
	_tank_s += TANK_SPEED * _give_way(_tank, delta) * delta   # ИЗМЕНЕНО 26.12.2026, 13:20: разъезд (раньше — остановка у дороги)
	_place_tank(delta)
	if _tank_turret:
		# башня «осматривается»: медленно водит пушкой влево-вправо
		# ИЗМЕНЕНО 24.12, 02:40 (Никита: «башня крутится слишком быстро и без физики»): цель качается
		#   вдвое медленнее, а саму башню двигает _turn_turret — с разгоном и торможением.
		_turn_turret(_tank_turret, sin(_time * 0.15) * deg_to_rad(70.0), delta)


func _update_truck(delta: float) -> void:
	var gate_z: float = castle._front_z(0.0)
	var total: float = _truck_plen[_truck_plen.size() - 1]
	match _truck_state:
		"outside":
			_truck_t -= delta
			# ИЗМЕНЕНО 24.12, 03:55 (Никита: «машина приезжает к зданиям, только когда нужно что-то привезти —
			#   когда они построены»): нет построенных зданий — рейса нет (проверяем снова через 10 с).
			if _truck_t <= 0.0 and not _pick_delivery():
				_truck_t = 10.0
			elif _truck_t <= 0.0:
				_truck_s = 0.0
				_truck_parked = false
				_truck.visible = true
				_truck_state = "drive"
		"park":
			_truck_t -= delta
			if _truck_t <= 0.0:
				_truck_state = "drive"
				_say("truck_out")                  # завёлся и поехал
		"drive":
			# плавный разгон/торможение у стоянки: ближе 6 м к стоянке — скорость падает до 25%
			var speed := TRUCK_SPEED
			# ИЗМЕНЕНО 24.12, 03:55 (Никита: «машины не должны проезжать насквозь — видеть, что впереди»):
			#   впереди (в 7 м по ходу) патрульный танк — грузовик ЖДЁТ, пока тот проедет.
			speed *= _give_way(_truck, delta)          # ИЗМЕНЕНО 26.12.2026, 13:20: разъезд вместо вечного ожидания
			if not _truck_parked:
				speed *= clampf((_truck_park_s - _truck_s) / 6.0, 0.25, 1.0)
			_truck_s += speed * delta
			_spin_wheels(speed * delta)
			if not _truck_parked and _truck_s >= _truck_park_s:
				_truck_s = _truck_park_s
				_truck_parked = true
				_truck_state = "park"
				_say("truck_stop")                 # ИЗМЕНЕНО 26.12.2026, 12:35: заехал и заглох
				_truck_t = randf_range(6.0, 10.0)
			if _truck_s >= total:
				_truck.visible = false
				_truck_state = "outside"
				_truck_t = randf_range(30.0, 60.0)     # ИЗМЕНЕНО 03:15: путь от края карты длинный (~90 с) — пауза короче
	# позиция и поворот по маршруту
	var p := _truck_point(_truck_s)
	var ahead := _truck_point(minf(_truck_s + 1.2, total))
	var dir := ahead - p
	if dir.length() > 0.01:
		_truck.rotation.y = lerp_angle(_truck.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 6.0))
	_truck.position = p + (dir.normalized().cross(Vector3.UP) * _lane(_truck) if dir.length() > 0.01 else Vector3.ZERO)
	# за воротами дорога спускается с холма
	_truck.position.y = -castle.HILL * clampf((p.z - gate_z) / castle.SLOPE, 0.0, 1.0)
	# ворота и шлагбаум: открыты, пока грузовик в 9 м от ворот (снаружи или внутри) и едет
	var near_gate := _truck.visible and absf(p.z - gate_z) < 9.0 and absf(p.x) < 4.0
	_open_gate(near_gate)


# Колесо радиусом 0.5 м: проехал путь s → повернулось на s / 0.5 радиан (вокруг своей оси X).
func _spin_wheels(dist: float) -> void:
	for w in _truck_wheels:
		w.rotate_x(-dist / 0.5)


# ИЗМЕНЕНО 24.12, 00:40: створки ворот теперь сдвижные — открывает сам castle.gd (set_gate_open)
var _gate_open := false
# Звук базы — только когда база на экране (Effects.play_sound общий на все вкладки)
func _say(sound: String) -> void:
	if castle.is_visible_in_tree():
		preload("res://scripts/td/effects.gd").play_sound(sound)


func _open_gate(open: bool) -> void:
	if open == _gate_open:
		return
	_gate_open = open
	_say("hangar")                               # ИЗМЕНЕНО 26.12.2026, 12:45: ворота и мотор грузовика
	if open:
		_say("truck_in")
	castle.set_gate_open(open)
	castle.set_boom_open(open)   # ИЗМЕНЕНО 24.12, 02:35: и шлагбаум



# ---------------------------------------------------------------
# ИЗМЕНЕНО 24.12, 02:20 (Никита: «дорожки между зданиями, где ездит танк, крутит башню, разведывает»):
# ПАТРУЛЬНЫЙ ТАНК ВНУТРИ БАЗЫ. Ездит по кольцевой дороге вокруг плаца (castle.RING_R).
# Поведение — маленький «автомат состояний»:
#   drive (едет 8–14 с) → scan (стоит 4–6 с и ВОДИТ БАШНЕЙ по сторонам, «разведывает») → drive …
# Башня в scan: смотрит наружу (от центра) и качается ±110° — как будто осматривает подъезды к зданиям.
# ---------------------------------------------------------------
var _ptank: Node3D
var _ptank_turret: Node3D
var _p_angle := 0.0
var _p_state := "drive"
var _p_timer := 0.0
var _p_scan_t := 0.0
const PATROL_SPEED := 2.4 * 0.7    # м/с  # ИЗМЕНЕНО 27.12.2026, 01:50 (План 4, п.8): машины ×0.7

# ИЗМЕНЕНО 24.12, 02:40: ПОВОРОТ БАШНИ «ПО ФИЗИКЕ». У настоящей башни — тяжёлый мотор:
#   она НЕ может мгновенно набрать скорость и мгновенно встать. Храним угловую скорость каждой башни
#   (_turret_vel). Каждый кадр:
#     1. разница до цели (wrapf — коротким путём);
#     2. какую скорость «хотим»: пропорционально разнице, но не больше TURRET_MAX (18°/с);
#        у самой цели хотим ~0 — поэтому башня тормозит заранее, без перелёта;
#     3. текущая скорость меняется к желаемой не быстрее TURRET_ACC (25°/с²) — это и есть разгон/торможение.
const TURRET_MAX := deg_to_rad(18.0)
const TURRET_ACC := deg_to_rad(25.0)
var _turret_vel := {}

func _turn_turret(t: Node3D, want: float, delta: float) -> void:
	if t == null:
		return
	var diff := wrapf(want - t.rotation.y, -PI, PI)
	var goal_v := clampf(diff * 1.2, -TURRET_MAX, TURRET_MAX)
	var v: float = _turret_vel.get(t.get_instance_id(), 0.0)
	v = move_toward(v, goal_v, TURRET_ACC * delta)
	_turret_vel[t.get_instance_id()] = v
	t.rotation.y += v * delta


func _build_patrol_tank() -> void:
	_ptank = TANK.instantiate()
	_toy_later.append([_ptank, "sheet_tank", [], "Turret"])
	MT.apply(_ptank)
	add_child(_ptank)
	_ptank.scale = Vector3.ONE * 0.75
	_ptank.add_child(BlobShadow.make(Vector2(4.0, 7.0), 0.45))
	_ptank_turret = _ptank.find_child("Turret", true, false) as Node3D
	_p_angle = randf() * 60.0
	_p_timer = randf_range(4.0, 9.0)
	_place_patrol()


# Точка на кольце: центр плаца + (cos a, 0, sin a)·R. Едет против часовой → касательная (−sin a, 0, cos a).
func _place_patrol() -> void:
	# ИЗМЕНЕНО 26.12.2026, 13:20: маршрут — квадрат улиц вокруг Штаба со скруглёнными углами (раньше круг).
	#   _p_angle теперь — метры пути; после полного круга начинаем сначала.
	if _p_path.is_empty():
		var c: Vector3 = castle.PLAZA_CENTER
		var r: float = castle.RING_R
		var raw := [c + Vector3(r, 0, 0), c + Vector3(r, 0, r), c + Vector3(-r, 0, r), c + Vector3(-r, 0, -r), c + Vector3(r, 0, -r), c + Vector3(r, 0, 0)]
		_p_path = _round_path(raw, 3.5)
		_p_len = [0.0]
		for i in range(1, _p_path.size()):
			_p_len.append(_p_len[i - 1] + _p_path[i - 1].distance_to(_p_path[i]))
	var p := _p_point(_p_angle)
	var dir := (_p_point(_p_angle + 1.2) - p).normalized()
	_ptank.position = p + dir.cross(Vector3.UP) * _lane(_ptank)
	_ptank.rotation.y = lerp_angle(_ptank.rotation.y, atan2(-dir.x, -dir.z), 0.15)

var _p_path: Array = []
var _p_len: Array = []

# Точка маршрута патрульного танка на s-м метре (маршрут замкнут).
func _p_point(s: float) -> Vector3:
	s = fposmod(s, _p_len[-1])
	for i in range(1, _p_path.size()):
		if s <= _p_len[i]:
			return _p_path[i - 1].lerp(_p_path[i], (s - _p_len[i - 1]) / maxf(_p_len[i] - _p_len[i - 1], 0.001))
	return _p_path[0]


# ===============================================================
# РАЗЪЕЗД МАШИН (ИЗМЕНЕНО 26.12.2026, 13:20, новые функции; Никита: «машина с машиной, танк с танком не расходятся»).
#   Почему застревали: грузовик ждал танк, а танк ждал грузовик — оба «вежливые», и стояли вечно.
#   Теперь два правила, как на настоящей дороге:
#     1) ВСТРЕЧНЫЙ → никто не стоит, каждый берёт ВПРАВО (_lanes плавно растёт до 1.7 м) и проезжает мимо;
#     2) ПОПУТНЫЙ или СБОКУ → уступает тот, кто стоит в списке _cars ПОЗЖЕ. Старший едет всегда, поэтому вечного
#        ожидания не бывает. На всякий случай уступивший ждёт не дольше 4 с, потом объезжает справа.
#   Возвращает множитель скорости: 0 — стоим, 0.6 — едем осторожно, 1 — свободно.
# ===============================================================
var _lanes := {}                     # машина → на сколько метров она сейчас правее своего маршрута
var _waits := {}                     # машина → сколько секунд уступает

func _lane(car: Node3D) -> float:
	return _lanes.get(car, 0.0)

func _give_way(car: Node3D, delta: float) -> float:
	var cars: Array = [_ptank, _tank, _truck]        # старшинство: патруль, внешний танк, грузовик
	var fwd := -car.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var want := 0.0
	var speed := 1.0
	for o in cars:
		if o == car or o == null or not o.visible:
			continue
		var to: Vector3 = o.global_position - car.global_position
		to.y = 0.0
		var d := to.length()
		if d > 14.0 or d < 0.1:
			continue
		var facing := fwd.dot((-o.global_transform.basis.z as Vector3).normalized())
		if facing < -0.4 and fwd.dot(to / d) > -0.3:
			want = 1.7                                   # встречный (или ещё рядом) — держимся правее
			speed = minf(speed, 0.6)
		elif d < 8.0 and fwd.dot(to / d) > 0.75 and cars.find(o) < cars.find(car):
			if _waits.get(car, 0.0) < 4.0:
				speed = 0.0
			else:
				want = 1.7
				speed = 0.6
	_waits[car] = _waits.get(car, 0.0) + delta if speed == 0.0 else (_waits.get(car, 0.0) if want > 0.0 else 0.0)
	_lanes[car] = move_toward(_lane(car), want, delta * 1.5)
	return speed


func _update_patrol_tank(delta: float) -> void:
	if _ptank == null:
		return
	_p_timer -= delta
	match _p_state:
		"drive":
			_p_angle += PATROL_SPEED * _give_way(_ptank, delta) * delta   # ИЗМЕНЕНО 26.12.2026, 13:20: в метрах, с разъездом
			_place_patrol()
			# башня по ходу движения смотрит вперёд (плавно возвращается к 0)
			_turn_turret(_ptank_turret, 0.0, delta)   # ИЗМЕНЕНО 02:40: с инерцией
			if _p_timer <= 0.0:
				_p_state = "scan"
				_p_timer = randf_range(7.0, 10.0)      # ИЗМЕНЕНО 02:40: осмотр дольше — башня медленнее
				_p_scan_t = 0.0
		"scan":
			_p_scan_t += delta
			# «наружу» относительно корпуса: корпус смотрит по касательной, наружу — поворот на −90°
			var out_yaw := -PI / 2.0
			var want := out_yaw + sin(_p_scan_t * 0.45) * deg_to_rad(110.0)   # ИЗМЕНЕНО 02:40: вдвое медленнее
			_turn_turret(_ptank_turret, want, delta)
			if _p_timer <= 0.0:
				_p_state = "drive"
				_p_timer = randf_range(8.0, 14.0)



# ---------------------------------------------------------------
# ИЗМЕНЕНО 24.12, 03:50 (Никита: «ночью добавь туман»): НОЧНАЯ ДЫМКА У ЗЕМЛИ.
# Одна большая плоскость 220 × 220 м на высоте 0.7 м с шейдером: два слоя «шума» медленно плывут
#   в разные стороны (TIME), там, где оба светлее, — клочья тумана. Прозрачность умножается на «ночь».
# Почему так дёшево: это ОДНА отрисовка, один слой прозрачности по экрану. Нижние части зданий,
#   танков, ящиков «тонут» в дымке, верх торчит — выглядит как туман, стелющийся по земле.
# Днём плоскость выключена совсем (visible = false) — не рисуется вообще. На «Низкой» графике — тоже.
# ---------------------------------------------------------------
var _mist: MeshInstance3D
var _mist_mat: ShaderMaterial

func _build_mist() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec4 tint : source_color = vec4(0.17, 0.19, 0.23, 1.0);   // ИЗМЕНЕНО 03:58: тёмно-сизый, не белый
uniform float strength = 0.0;
void fragment() {
	vec2 w = UV * 22.0;                          // ИЗМЕНЕНО 03:58: плоскость стала 1400 м — клочья того же размера
	float a = texture(noise_tex, w + vec2(TIME * 0.006, TIME * 0.003)).r;
	float b = texture(noise_tex, w * 1.6 - vec2(TIME * 0.004, -TIME * 0.005)).r;
	// ИЗМЕНЕНО 24.12, 03:58 (Никита: «туман должен быть сплошной и окутывать всё, и за картой тоже»):
	//   основа — СПЛОШНАЯ пелена (0.6 везде), шум только добавляет к ней плотные клубы (до 1.0).
	float m = 0.6 + 0.4 * smoothstep(0.2, 0.9, a * 0.6 + b * 0.4);
	ALBEDO = tint.rgb;
	ALPHA = m * strength;
}
"""
	_mist_mat = ShaderMaterial.new()
	_mist_mat.shader = sh
	_mist_mat.set_shader_parameter("noise_tex", tex)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1400, 1400)   # ИЗМЕНЕНО 03:58: было 220 м — край пелены был виден; теперь до горизонта
	_mist = MeshInstance3D.new()
	_mist.mesh = plane
	_mist.material_override = _mist_mat
	_mist.position = castle.CENTER + Vector3(0, 0.7, 0)
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist.visible = false
	add_child(_mist)


# castle.gd зовёт каждый кадр с night (0 день … 1 ночь)
func set_mist(night: float) -> void:
	if _mist == null:
		return
	var on := night > 0.35 and Settings.graphics != "low"
	_mist.visible = on
	if on:
		# ИЗМЕНЕНО 24.12, 05:20: при высокой угрозе туман гуще (до ×1.5 при 100 %)
		var thick := 1.0 + Profile.threat / 200.0
		_mist_mat.set_shader_parameter("strength", clampf((night - 0.35) / 0.4, 0.0, 1.0) * 0.5 * thick)



# ---------------------------------------------------------------
# ИЗМЕНЕНО 24.12, 05:20 (Никита: «угрозу видно и на базе»): ОРДА ЗА СТЕНОЙ.
#   Сколько силуэтов — от угрозы: 0 % → никого, каждые 13 % → +1 зомби (до 7).
#   Они бродят ДАЛЕКО за танковым патрулём (16–26 м от стены), медленно, туда-сюда вдоль стены.
#   Тёмные (почти чёрные) — это «силуэты в тумане», детали не нужны; поэтому и тень им не нужна.
#   На «Низкой» графике — максимум 3 (скелетная анимация — самое дорогое для телефона).
# ---------------------------------------------------------------
const HORDE_MODELS := ["res://assets/models/zombies/zm_parasite.glb", "res://assets/models/zombies/zm_skeleton.glb", "res://assets/models/zombies/zm_survivor.glb"]
var _horde: Array = []          # [{node, angle, dist, dir, speed}]

func _build_horde() -> void:
	var count := mini(int(Profile.threat / 13.0), 7)
	if Settings.graphics == "low":
		count = mini(count, 3)
	var dark := StandardMaterial3D.new()          # один общий тёмный материал на всех — дёшево
	dark.albedo_color = Color(0.07, 0.08, 0.07)
	dark.roughness = 1.0
	for i in count:
		var body: Node3D = load(HORDE_MODELS[i % HORDE_MODELS.size()]).instantiate()
		body.rotation.y = PI      # модели Mixamo смотрят назад — разворачиваем, как в enemy.gd
		var root := Node3D.new()
		root.scale = Vector3.ONE * randf_range(0.85, 1.0)
		root.add_child(body)
		castle.add_child(root)
		for mi in body.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = dark
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var anim := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim:
			var walk := "walk" if anim.has_animation("walk") else anim.get_animation_list()[0]
			anim.get_animation(walk).loop_mode = Animation.LOOP_LINEAR
			_strip_hips(anim.get_animation(walk))
			anim.play(walk)
			anim.speed_scale = randf_range(0.55, 0.75)
			anim.seek(randf() * 2.0, true)
		# угол вокруг базы: только БОКА и ЗАД (100°…260°). Спереди они слишком близко к камере
		#   и выглядели бы великанами; а сзади — маленькие силуэты в тумане, как и задумано.
		_horde.append({"node": root, "angle": deg_to_rad(randf_range(110.0, 250.0)),
			"dist": randf_range(16.0, 26.0), "dir": 1.0 if randf() < 0.5 else -1.0,
			"speed": randf_range(0.25, 0.45), "turn": randf_range(6.0, 14.0)})


# Mixamo «шагает» бёдрами вперёд — у силуэта это дало бы рывок назад в конце цикла. Прибиваем бёдра.
func _strip_hips(a: Animation) -> void:
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with("Hips"):
			var first: Vector3 = a.track_get_key_value(t, 0)
			for k in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, k)
				a.track_set_key_value(t, k, Vector3(first.x, v.y, first.z))


# Каждый кадр: зомби идёт по дуге вокруг базы; через несколько секунд разворачивается обратно.
func _update_horde(delta: float) -> void:
	for z in _horde:
		z.turn -= delta
		if z.turn <= 0.0:
			z.dir = -z.dir
			z.turn = randf_range(6.0, 14.0)
		var r: float = castle.SQ_SIDE + z.dist
		z.angle += z.dir * z.speed * delta / r          # скорость по дуге (м/с) → угол
		# дошёл до края разрешённой дуги — разворачивается
		if z.angle < deg_to_rad(100.0) or z.angle > deg_to_rad(260.0):
			z.angle = clampf(z.angle, deg_to_rad(100.0), deg_to_rad(260.0))
			z.dir = -z.dir
		var pos: Vector3 = castle.CENTER + Vector3(sin(z.angle), 0.0, cos(z.angle)) * r
		var node: Node3D = z.node
		node.position = pos
		# смотрит туда, куда идёт (касательная к кругу)
		var tangent: Vector3 = Vector3(cos(z.angle), 0.0, -sin(z.angle)) * z.dir
		node.rotation.y = atan2(tangent.x, tangent.z)



# ---------------------------------------------------------------
# ИЗМЕНЕНО 24.12, 04:10 (Никита: «людей сделать в военной форме, с винтовками — ходят по стенам, патрулируют»):
# ЧАСОВЫЕ. Каждый ходит по своему участку стены — от одной вышки до соседней — туда и обратно:
#   идёт (ноги и руки качаются), у конца участка останавливается на 2–4 с и «смотрит» наружу, разворачивается.
# ИЗМЕНЕНО 24.12, 08:20: фигура теперь — 3D-модель (PeopleModels), раньше была из брусков.
# Участки: соседние вышки по кругу стены (castle.watch_spots), спереди — от угловой вышки до надвратной башни.
# ---------------------------------------------------------------
var _guards: Array = []   # {node, a, b, t, dir, wait, legs, arms}

func _build_guards() -> void:
	var c: Vector3 = castle.CENTER
	var spots: Array = watch_spots.duplicate()
	spots.sort_custom(func(p, q): return atan2(p.z - c.z, p.x - c.x) < atan2(q.z - c.z, q.x - c.x))
	var segs: Array = []
	for i in spots.size():
		var a: Vector3 = spots[i]
		var b: Vector3 = spots[(i + 1) % spots.size()]
		if a.z > c.z + 10.0 and b.z > c.z + 10.0:
			# передняя стена — в середине ворота: два участка «угол → надвратная башня»
			var gz: float = castle._front_z(0.0)
			segs.append([a, Vector3(signf(a.x) * 8.0, 0, gz)])
			segs.append([b, Vector3(signf(b.x) * 8.0, 0, gz)])
		else:
			segs.append([a, b])
	for seg in segs:
		_make_guard(seg[0], seg[1])


# ИЗМЕНЕНО 24.12, 08:20: часовой — готовая модель стрелка (pp_rifleman.glb) вместо 15 брусков.
#   Каждый 3-й — пулемётчик для разнообразия. Ноги качаются так же, как раньше (узлы Leg_L/Leg_R).
func _make_guard(a: Vector3, b: Vector3) -> void:
	var kind := "machinegunner" if _guards.size() % 3 == 2 else "rifleman"
	var p: Dictionary = PeopleModels.make(kind)
	var root: Node3D = p.node
	add_child(root)
	root.scale = Vector3.ONE * 1.05
	_guards.append({"node": root, "a": a + Vector3(0, castle.WALL_H, 0), "b": b + Vector3(0, castle.WALL_H, 0),
		"t": randf(), "dir": 1.0 if randf() < 0.5 else -1.0, "wait": 0.0, "legs": p.legs, "arms": [],
		"speed": randf_range(0.9, 1.2) * 0.8, "phase": randf() * TAU})


func _update_guards(delta: float) -> void:
	for g in _guards:
		var node: Node3D = g.node
		var a: Vector3 = g.a
		var b: Vector3 = g.b
		var len := maxf(a.distance_to(b), 0.1)
		if g.wait > 0.0:
			g.wait -= delta
			# стоит и смотрит НАРУЖУ стены (от центра базы), ноги ровно
			var out: Vector3 = node.position - castle.CENTER
			node.rotation.y = lerp_angle(node.rotation.y, atan2(out.x, out.z) + PI, minf(1.0, delta * 2.0))
			for l in g.legs:
				l.rotation.x = lerpf(l.rotation.x, 0.0, minf(1.0, delta * 6.0))
			continue
		g.t += g.dir * g.speed * delta / len
		if g.t >= 1.0 or g.t <= 0.0:
			g.t = clampf(g.t, 0.0, 1.0)
			g.dir = -g.dir
			g.wait = randf_range(2.0, 4.0)
		node.position = a.lerp(b, g.t)
		var dir: Vector3 = (b - a) * g.dir
		node.rotation.y = lerp_angle(node.rotation.y, atan2(dir.x, dir.z) + PI, minf(1.0, delta * 5.0))
		g.phase += delta * 7.0 * g.speed
		var swing := sin(g.phase) * 0.5
		g.legs[0].rotation.x = swing
		g.legs[1].rotation.x = -swing
		node.position.y += absf(sin(g.phase)) * 0.04



# ---------------------------------------------------------------
# ИЗМЕНЕНО 24.12, 04:25 (Никита: «при вертолётной площадке иногда вертолёт пролетает мимо, либо садится
#   на время, потом взлетает — чтобы база была живая»).
# Только если площадка ПОСТРОЕНА. Раз в 40–90 с — рейс. Половина рейсов — ПРОЛЁТ над базой,
#   половина — ПОСАДКА. Как и все машины: появляется и исчезает только у КРАЯ карты (в 320 м).
# Посадка — маленький «автомат»: approach (летит к площадке на высоте 28 м, замедляясь) →
#   descend (снижается, винт громче/быстрее) → landed (стоит 15–25 с, винт крутится медленно) →
#   climb (раскрутка, подъём) → leave (улетает в другую сторону, разгоняясь, нос чуть вниз).
# ---------------------------------------------------------------
const HELI := preload("res://assets/models/real/gpt_heli.glb")   # ИЗМЕНЕНО 29.12.2026 23:30: вертолёт от ChatGPT (лопасти — те же узлы Rotor и TailRotor)
const HELI_K := 0.5          # длина 13.5 м → 6.8 м: помещается на площадку
const HELI_YAW := PI         # стоит вдоль площадки: сзади будка диспетчера, хвост поперёк её бы задел
const PAD_TOP := 0.671       # высота площадки ChatGPT над землёй (из его README)
# ИЗМЕНЕНО 28.12.2026: список «переодеть в игрушку» — [узел, лист, какие сетки оставить, имя узла для головы].
#   Переодеваем через кадр (_process_toy_later), когда модели уже стоят в сцене и MT.apply их покрасил.
var _toy_later: Array = []
var _toy_done := false

func _process_toy_later() -> void:
	_toy_done = true
	for it in _toy_later:
		var n: Node3D = it[0]
		if not is_instance_valid(n):
			continue
		var head_to: Node3D = n.find_child(it[3], true, false) as Node3D if it[3] != "" else null
		SheetToy.reskin(n, it[1], it[2], head_to)
	if is_instance_valid(_heli) and _heli_rotor:
		_heli_rotor.add_child(SheetToy.rotor_disc(11.0))
var _heli: Node3D
var _heli_rotor: Node3D
var _heli_tail: Node3D
var _heli_state := "away"
var _heli_t := 0.0
var _heli_from := Vector3.ZERO
var _heli_to := Vector3.ZERO
var _heli_pad := Vector3.ZERO
var _heli_spin := 0.0          # скорость винта, рад/с

func _build_heli() -> void:
	_heli = HELI.instantiate()
	_toy_later.append([_heli, "sheet_helicopter", [], ""])
	add_child(_heli)                                  # ИЗМЕНЕНО 23:30: MT.apply убран — он подменял материалы ChatGPT
	_heli.scale = Vector3.ONE * HELI_K
	_heli_rotor = _heli.find_child("Rotor", true, false) as Node3D
	_heli_tail = _heli.find_child("TailRotor", true, false) as Node3D
	_heli.visible = false
	_heli_t = randf_range(15.0, 40.0)
	# ИЗМЕНЕНО 25.12, 23:30: площадка теперь при Радиовышке (castle.PAD_POS)
	# ИЗМЕНЕНО 23:30: центр круга «H» сдвинут от центра площадки к лестнице (на базе — к +X)
	_heli_pad = castle.PAD_POS + Vector3(0.53 * 1.15, PAD_TOP, 0)
	# ИЗМЕНЕНО 27.12.2026, 14:40 (Никита: «иногда вертолёт просто стоит, иногда прилетает, взлетает, что-то привозит
	#   и разгружает»). Заходишь на базу — в 40% случаев он уже СТОИТ на площадке с выключенным винтом.
	if Profile.view_level("radio") > 0 and randf() < 0.4:
		_heli.position = _heli_pad
		_heli.rotation.y = HELI_YAW                       # ИЗМЕНЕНО 23:55: ровно вдоль площадки, а не как попало
		_heli.visible = true
		_heli_spin = 0.0
		_heli_state = "parked"
		_heli_t = randf_range(25.0, 70.0)


func _heli_edge(side: float) -> Vector3:
	return castle.CENTER + Vector3(side * 320.0, 30.0, randf_range(-120.0, 60.0))


func _heli_face(dir: Vector3, delta: float, pitch: float) -> void:
	if dir.length() > 0.01:
		_heli.rotation.y = lerp_angle(_heli.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 1.5))
	_heli.rotation.x = lerpf(_heli.rotation.x, pitch, minf(1.0, delta * 1.5))


func _update_heli(delta: float) -> void:
	if _heli == null:
		return
	if _heli_rotor:
		_heli_rotor.rotate_y(_heli_spin * delta)
	if _heli_tail:
		_heli_tail.rotate_x(_heli_spin * 1.6 * delta)
	_heli_t -= delta
	match _heli_state:
		"away":
			if _heli_t > 0.0:
				return
			if Profile.view_level("radio") <= 0:
				_heli_t = 20.0
				return
			var side := 1.0 if randf() < 0.5 else -1.0
			_heli_from = _heli_edge(side)
			_heli.position = _heli_from
			_heli.visible = true
			_heli_spin = 30.0
			if randf() < 0.5:
				_heli_to = _heli_edge(-side)              # пролёт насквозь, над базой
				_heli_to.z = castle.CENTER.z + randf_range(-20.0, 20.0)
				_heli_state = "flyby"
			else:
				_heli_state = "approach"
		"flyby":
			var dir := (_heli_to - _heli.position)
			_heli.position = _heli.position.move_toward(_heli_to, 26.0 * delta)
			_heli_face(dir, delta, -0.12)
			if _heli.position.distance_to(_heli_to) < 1.0:
				_heli_gone()
		"approach":
			var hover := _heli_pad + Vector3(0, 28.0, 0)
			var dist := _heli.position.distance_to(hover)
			var spd := clampf(dist * 0.35, 4.0, 26.0)     # замедляется, подлетая
			var dir2 := hover - _heli.position
			_heli.position = _heli.position.move_toward(hover, spd * delta)
			_heli_face(Vector3(dir2.x, 0, dir2.z), delta, -0.1 if dist > 30.0 else 0.06)
			if dist < 0.5:
				_heli_state = "descend"
		"descend":
			_heli.position = _heli.position.move_toward(_heli_pad, maxf(1.2, (_heli.position.y - _heli_pad.y) * 0.4) * delta)
			_heli.rotation.y = lerp_angle(_heli.rotation.y, HELI_YAW, minf(1.0, delta * 0.8))   # ИЗМЕНЕНО 23:55: пока садится — плавно доворачивается
			_heli_face(Vector3.ZERO, delta, 0.0)
			if _heli.position.distance_to(_heli_pad) < 0.05:
				_heli_state = "landed"
				_heli_t = randf_range(15.0, 25.0)
				if randf() < 0.6:                          # 60% посадок — с грузом: разгрузка ящиков
					_heli_t = 30.0
					_start_unload()
		"parked":                                     # стоит, винт не крутится; время вышло — заводится и улетает
			if _heli_t <= 0.0:
				_heli_spin = move_toward(_heli_spin, 30.0, 6.0 * delta)   # медленная раскрутка с нуля
				if _heli_spin >= 29.0:
					_heli_state = "climb"
		"landed":
			_tick_unload(delta)
			_heli_spin = move_toward(_heli_spin, 8.0, 6.0 * delta)        # двигатель на малых оборотах
			if _heli_t <= 0.0:
				_heli_spin = move_toward(_heli_spin, 30.0, 12.0 * delta)
				if _heli_spin >= 29.0:
					_heli_state = "climb"
		"climb":
			var top := _heli_pad + Vector3(0, 30.0, 0)
			_heli.position = _heli.position.move_toward(top, 4.0 * delta)
			if _heli.position.distance_to(top) < 0.5:
				_heli_to = _heli_edge(-signf(_heli.position.x - castle.CENTER.x + 0.01))
				_heli_state = "leave"
		"leave":
			var dir3 := _heli_to - _heli.position
			_heli.position = _heli.position.move_toward(_heli_to, 24.0 * delta)
			_heli_face(dir3, delta, -0.15)
			if _heli.position.distance_to(_heli_to) < 1.0:
				_heli_gone()


func _heli_gone() -> void:
	_heli.visible = false
	_heli_state = "away"
	_heli_t = randf_range(40.0, 90.0)

	# ящики, которые привезли, через 40 с «уносят» (тают) — чтобы площадка не заваливалась
	for c in _cargo:
		if is_instance_valid(c):
			var tw: Tween = c.create_tween()
			tw.tween_interval(40.0)
			tw.tween_property(c, "scale", Vector3.ZERO, 0.6)
			tw.tween_callback(c.queue_free)
	_cargo.clear()


# РАЗГРУЗКА (ИЗМЕНЕНО 27.12.2026, 14:40): пока вертолёт стоит с работающим винтом, из его бока «выезжают» 3–4 ящика
#   один за другим и встают штабелем рядом с площадкой; к штабелю подходит грузчик с ящиком в руках.
#   _unload_left — сколько ящиков ещё выгрузить; _unload_t — таймер до следующего.
var _cargo: Array = []
var _unload_left := 0
var _unload_t := 0.0
var _unloader: Dictionary = {}

# ИЗМЕНЕНО 27.12.2026, 18:20: ЗОЛОТОЙ ЯЩИК С ВЕРТОЛЁТА (событие 4). Стоит у штабеля, светится и покачивается.
#   Нажал (castle._tap) → Profile.collect_crate() даёт топливо, ящик подпрыгивает и исчезает.
#   Картинка — sheet_bonus_crate (ЗАДАНИЕ 13 ChatGPT); пока её нет — золотой куб со светом.
const Effects = preload("res://scripts/td/effects.gd")   # звук «сундук открылся»
var bonus_crate: Node3D = null

func _spawn_bonus_crate(at: Vector3) -> void:
	if bonus_crate:
		return
	var root := Node3D.new()
	root.position = at + Vector3(0, 0.35, 0)
	add_child(root)
	const SheetB = preload("res://scripts/castle/sheet_building.gd")
	if SheetB.has_sheet("sheet_bonus_crate"):
		const Props = preload("res://scripts/td/sheet_props.gd")
		Props.sprite(root, "sheet_bonus_crate", Vector3(0, -0.35, 0), 1.3)
	else:
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 0.8, 0.9)
		box.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.78, 0.2)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.7, 0.15)
		m.emission_energy_multiplier = 0.8
		box.material_override = m
		box.position.y = 0.05
		root.add_child(box)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.8, 0.3)
	glow.omni_range = 3.0
	glow.light_energy = 1.4
	glow.position.y = 1.0
	root.add_child(glow)
	var tw := root.create_tween().set_loops()
	tw.tween_property(root, "position:y", at.y + 0.55, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(root, "position:y", at.y + 0.35, 0.6).set_trans(Tween.TRANS_SINE)
	bonus_crate = root


# Забрать ящик (зовёт castle._tap): подпрыгнул, исчез, топливо — в запас
func collect_bonus_crate() -> void:
	if bonus_crate == null:
		return
	Profile.collect_crate()
	Effects.play_sound("chest_open")
	var c := bonus_crate
	bonus_crate = null
	var tw := c.create_tween()
	tw.tween_property(c, "position:y", c.position.y + 2.0, 0.35).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(c, "scale", Vector3.ONE * 0.01, 0.35).set_delay(0.15)
	tw.tween_callback(c.queue_free)


func _start_unload() -> void:
	_unload_left = randi_range(3, 4)
	_unload_t = 2.5
	if _unloader.is_empty():                       # грузчик — та же модель, что у рабочих двора
		_unloader = _make_person("worker")
		_unloader.node.visible = false
	var side := _heli.global_transform.basis.x.normalized()
	_unloader.node.position = _heli_pad + side * 6.0 - Vector3(0, PAD_TOP, 0)
	_unloader.node.visible = true
	_unloader.box.visible = false


func _tick_unload(delta: float) -> void:
	if _unload_left <= 0:
		if not _unloader.is_empty() and _unloader.node.visible and _heli_t < 3.0:
			_unloader.node.visible = false
		return
	_unload_t -= delta
	var side := _heli.global_transform.basis.x.normalized()
	var stack := _heli_pad + side * 3.6 - Vector3(0, PAD_TOP, 0)
	# грузчик ходит между бортом вертолёта и штабелем
	if not _unloader.is_empty():
		var n: Node3D = _unloader.node
		var goal: Vector3 = (_heli_pad + side * 1.6 - Vector3(0, PAD_TOP, 0)) if not _unloader.box.visible else stack + side * 0.8
		var to := goal - n.position
		to.y = 0
		if to.length() > 0.2:
			n.position += to.normalized() * minf(1.4 * 0.8 * delta, to.length())
			n.rotation.y = atan2(to.x, to.z)
			for li in _unloader.legs.size():              # ноги качаются в противофазе: левая вперёд — правая назад
				_unloader.legs[li].rotation.x = sin(Time.get_ticks_msec() * 0.01) * 0.5 * (1.0 if li == 0 else -1.0)
		else:
			_unloader.box.visible = not _unloader.box.visible   # дошёл: у борта взял, у штабеля положил
	if _unload_t > 0.0:
		return
	_unload_t = randf_range(2.5, 4.0)
	_unload_left -= 1
	if _unload_left == 0 and Profile.heli_crate_ready():   # ИЗМЕНЕНО 27.12.2026: каждая 5-я разгрузка — золотой ящик
		_spawn_bonus_crate(stack + side * 2.4)
	var crate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.7, 0.9)
	crate.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/textures/gpt_wood_planks.png")
	mat.albedo_color = Color(1.0, 0.92, 0.75)
	crate.material_override = mat
	add_child(crate)
	var k := _cargo.size()
	var final := stack + Vector3((k % 2) * 1.0 - 0.5, 0.35 + (k / 2) * 0.7, 0)
	crate.position = _heli_pad + side * 1.2 + Vector3(0, 0.6, 0)   # из грузового люка
	crate.rotation.y = randf_range(-0.2, 0.2)
	var tw := crate.create_tween()
	tw.tween_property(crate, "position", final, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cargo.append(crate)



# ---------------------------------------------------------------
# ИЗМЕНЕНО 24.12, 05:30 (Никита: «солдаты, шагающие по полю, офицеры; рабочие, которые что-то грузят у ящиков»):
# ЛЮДИ ВО ДВОРЕ. Та же фигура, что у часовых (_make_person), три роли:
#   • ПАТРУЛЬ — 3 солдата с винтовками ходят по улицам вдоль рядов зданий (маршрут из точек по кругу);
#   • ОФИЦЕР — фуражка вместо каски, без винтовки, руки за спиной; прохаживается перед штабом, останавливается;
#   • ГРУЗЧИКИ — 4 человека в куртках без бронежилета: идут от кучи ящиков к зданию С ЯЩИКОМ в руках,
#     у здания «ставят» (наклон, ящик исчезает), идут обратно пустыми, у кучи «берут» новый.
# ИЗМЕНЕНО 24.12, 08:20: люди — 3D-модели (PeopleModels), 3 отрисовки на человека; анимация — качание ног в коде.
# ---------------------------------------------------------------
var _people: Array = []   # {node, legs, arms, box, route: [Vector3], i, wait, speed, phase, role}

# ИЗМЕНЕНО 24.12, 08:20: люди двора — готовые модели (PeopleModels): солдат = стрелок, офицер, рабочий с ящиком.
#   Руки у моделей неподвижные (вылеплены в позе), поэтому "arms" пустой — качаются только ноги.
func _make_person(role: String) -> Dictionary:
	# ИЗМЕНЕНО 28.12.2026, 22:30 (задание 19): + бегун (тот же солдат), командир строя, механик
	var kind: String = {"soldier": "rifleman", "jogger": "rifleman", "drill": "rifleman", "officer": "officer",
		"commander": "officer", "worker": "worker", "mechanic": "mechanic"}[role]
	var p: Dictionary = PeopleModels.make(kind)
	add_child(p.node)
	return {"node": p.node, "legs": p.legs, "arms": p.get("arms", []), "box": p.box, "role": role}


func _build_yard_people() -> void:
	var pc: Vector3 = castle.PLAZA_CENTER
	# патруль: маршрут по прямоугольнику улиц (боковые улицы и поперечные), каждый со своего места
	var loop := [Vector3(-12.0, 0, 11.6), Vector3(-12.0, 0, pc.z - castle.RING_R - 0.8), Vector3(12.0, 0, pc.z - castle.RING_R - 0.8), Vector3(12.0, 0, 11.6)]
	for k in 2:                                            # ИЗМЕНЕНО 28.12.2026, 22:30: патруль 3 → 2 (ещё двое теперь бегают)
		var p := _make_person("soldier")
		p.route = loop
		p.i = k * 2 + 1
		p.node.position = loop[k * 2]
		_add_person(p, 1.1)
	# ИЗМЕНЕНО 28.12.2026, 22:30 (Никита: «солдаты бегают»): ПРОБЕЖКА — двое бегут тем же кругом, но вдвое быстрее
	#   и навстречу патрулю (маршрут задом наперёд), руки работают сильнее, шаг чаще.
	var back_loop := loop.duplicate()
	back_loop.reverse()
	for k in 2:
		var j := _make_person("jogger")
		j.route = back_loop
		j.i = (k * 2 + 1) % back_loop.size()
		j.node.position = back_loop[k * 2] + Vector3(0.6 * k, 0, 0)
		_add_person(j, 2.6)
	_build_drill()
	# механик у Генераторов: стоит у стены здания и работает ключом
	var m := _make_person("mechanic")
	m.node.position = castle.PLOTS["power"] + Vector3(-3.4, 0, 0.6)
	m.node.rotation.y = -PI * 0.5                           # лицом к зданию (+X)
	m.route = [m.node.position]
	m.i = 0
	m["work"] = true
	_add_person(m, 0.0)
	# офицер перед штабом
	var o := _make_person("officer")
	o.route = [Vector3(-3.0, 0, castle.KEEP_POS.z + 6.0), Vector3(3.0, 0, castle.KEEP_POS.z + 6.0)]
	o.i = 1
	o.node.position = o.route[0]
	_add_person(o, 0.7)
	# грузчики: от точки склада к ближайшему зданию (у боковой улицы) и обратно
	var pairs := [[Vector3(-8.5, 0, -19.5), Vector3(-14.2, 0, -22.0)], [Vector3(8.5, 0, -19.5), Vector3(14.2, 0, -22.0)],
		[Vector3(9.8, 0, 7.0), Vector3(14.2, 0, 5.0)], [Vector3(-9.8, 0, 7.0), Vector3(-14.2, 0, 5.0)]]   # ИЗМЕНЕНО 25.12, 23:30: к новым местам зданий
	for pr in pairs:
		var w := _make_person("worker")
		w.route = [pr[0] + Vector3(randf_range(-0.6, 0.6), 0, 0.9), pr[1]]
		w.i = 1
		w.node.position = w.route[0]
		_add_person(w, 0.9)


# ИЗМЕНЕНО 28.12.2026, 22:30 (Никита: «по центру ряды солдат учатся, офицер даёт команды»). СТРОЕВАЯ ПОДГОТОВКА.
#   4 солдата в 2 ряда стоят лицом к командиру. Цикл (DRILL_STEPS): шагом на месте → поворот кругом → шагом на месте →
#   поворот обратно → стоят «смирно». Перед каждой сменой командир поднимает руку — «команда!».
#   Солдаты строя — в _drill (не в _people): у них нет маршрута, их двигает _update_drill.
const DRILL_CENTER := Vector3(-3.5, 0, -1.0)
const DRILL_STEPS := [["march", 4.0], ["turn", 1.0], ["march", 4.0], ["turn", 1.0], ["stand", 3.0]]
var _drill: Array = []
var _drill_cmd: Dictionary = {}
var _drill_step := 0
var _drill_t := 0.0
var _drill_face := 0.0          # куда смотрит строй (радианы): 0 — на командира

func _build_drill() -> void:
	for r in 2:
		for c in 2:
			var d := _make_person("drill")
			d.node.position = DRILL_CENTER + Vector3((c - 0.5) * 1.3, 0, r * 1.4)
			d.node.rotation.y = 0.0                     # модель смотрит в −Z — на командира
			Settings.extra(d.node)
			_drill.append(d)
	_drill_cmd = _make_person("commander")
	_drill_cmd.node.position = DRILL_CENTER + Vector3(0, 0, -3.2)
	_drill_cmd.node.rotation.y = PI                     # лицом к строю (+Z)
	Settings.extra(_drill_cmd.node)
	_drill_t = DRILL_STEPS[0][1]


func _update_drill(delta: float) -> void:
	if _drill.is_empty() or not _drill_cmd.node.visible:
		return
	_drill_t -= delta
	var step: String = DRILL_STEPS[_drill_step][0]
	if _drill_t <= 0.0:
		_drill_step = (_drill_step + 1) % DRILL_STEPS.size()
		_drill_t = DRILL_STEPS[_drill_step][1]
		step = DRILL_STEPS[_drill_step][0]
		if step == "turn":
			_drill_face = PI - _drill_face if _drill_face < 0.1 else 0.0
	# командир: за 0.8 с до смены — правая рука вверх («Кру-гом!»), потом опускает
	var cmd_arm: Node3D = _drill_cmd.arms[1] if _drill_cmd.arms.size() > 1 else null
	if cmd_arm:
		var up := 2.6 if _drill_t < 0.8 else 0.0
		cmd_arm.rotation.x = lerpf(cmd_arm.rotation.x, up, minf(1.0, delta * 8.0))
	var t := Time.get_ticks_msec() * 0.001
	for d in _drill:
		d.node.rotation.y = lerp_angle(d.node.rotation.y, _drill_face, minf(1.0, delta * 6.0))
		var swing := sin(t * 6.0) * 0.55 if step == "march" else 0.0
		if d.legs.size() == 2:
			d.legs[0].rotation.x = lerpf(d.legs[0].rotation.x, swing, minf(1.0, delta * 10.0))
			d.legs[1].rotation.x = lerpf(d.legs[1].rotation.x, -swing, minf(1.0, delta * 10.0))
		if d.arms.size() == 2:
			d.arms[0].rotation.x = lerpf(d.arms[0].rotation.x, -swing * 0.6, minf(1.0, delta * 10.0))
			d.arms[1].rotation.x = lerpf(d.arms[1].rotation.x, swing * 0.6, minf(1.0, delta * 10.0))


func _add_person(p: Dictionary, speed: float) -> void:
	p["wait"] = randf_range(0.0, 2.0)
	p["speed"] = speed * randf_range(0.9, 1.1)
	p["phase"] = randf() * TAU
	Settings.extra(p.node)   # ИЗМЕНЕНО 25.12, 18:00: люди во дворе — «лишняя жизнь», на «Низкой» выключены
	_people.append(p)


func _update_yard_people(delta: float) -> void:
	_update_drill(delta)   # ИЗМЕНЕНО 28.12.2026, 22:30: строй и командир
	for p in _people:
		var node: Node3D = p.node
		if not node.visible:             # ИЗМЕНЕНО 25.12, 18:00: выключен на «Низкой» — не считать
			continue
		if p.get("work", false):
			# ИЗМЕНЕНО 28.12.2026, 22:30: МЕХАНИК крутит ключом — правая рука вперёд и короткими рывками вверх-вниз,
			#   иногда наклоняется к узлу. Двигается только рука, сам он стоит на месте.
			var tt: float = Time.get_ticks_msec() * 0.001 + float(p.phase)
			if p.arms.size() == 2:
				p.arms[1].rotation.x = 1.1 + absf(sin(tt * 3.0)) * 0.45
				p.arms[0].rotation.x = 0.5
			node.rotation.x = 0.18 + sin(tt * 0.4) * 0.08
			continue
		if p.wait > 0.0:
			p.wait -= delta
			for l in p.legs:
				l.rotation.x = lerpf(l.rotation.x, 0.0, minf(1.0, delta * 6.0))
			# грузчик «наклоняется» к ящику, пока стоит
			if p.role == "worker":
				node.rotation.x = lerpf(node.rotation.x, 0.35 if p.wait > 0.4 else 0.0, minf(1.0, delta * 5.0))
			continue
		node.rotation.x = lerpf(node.rotation.x, 0.0, minf(1.0, delta * 5.0))
		var target: Vector3 = p.route[p.i]
		var to := target - node.position
		to.y = 0.0
		if to.length() < 0.15:
			# дошёл до точки маршрута
			if p.role == "worker":
				p.box.visible = p.i == 0          # у склада (точка 0) взял ящик, у здания (точка 1) поставил
				p.wait = randf_range(1.2, 2.2)
			elif p.role == "officer":
				p.wait = randf_range(3.0, 6.0)
			p.i = (p.i + 1) % p.route.size()
			continue
		var dir := to.normalized()
		node.position += dir * p.speed * delta
		node.rotation.y = lerp_angle(node.rotation.y, atan2(dir.x, dir.z) + PI, minf(1.0, delta * 6.0))
		var run: bool = p.role == "jogger"
		p.phase += delta * (4.5 if run else 7.0) * p.speed
		var swing := sin(p.phase) * (0.75 if run else 0.5)
		p.legs[0].rotation.x = swing
		p.legs[1].rotation.x = -swing
		# ИЗМЕНЕНО 28.12.2026, 22:30: у настоящих моделей машут и руки — навстречу ногам (левая нога вперёд — правая рука вперёд).
		#   С ящиком руки держат ящик (позу ставит PeopleModels), поэтому их не трогаем.
		if p.arms.size() == 2 and not (p.box and p.box.visible):
			p.arms[0].rotation.x = -swing * (1.1 if run else 0.6)
			p.arms[1].rotation.x = swing * (1.1 if run else 0.6)



