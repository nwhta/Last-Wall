# castle_outside.gd — ИЗМЕНЕНО (19.12.2026, 00:43, новый файл): МИР ВОКРУГ ЗАМКА.
#
# Решение Никиты (00:43): вокруг замка не должно быть черноты. Делаем:
#   - луг до горизонта (большая зелёная плоскость);
#   - ПОЛЯ лоскутами: пшеница, зелень, вспаханная земля с бороздами;
#   - ЛЕС — рощи лоу-поли ёлок;
#   - ДОРОГИ: от ворот замка вниз и поперечная дорога;
#   - ПОВОЗКИ с лошадьми ездят по дорогам (колёса крутятся, лошадь перебирает ногами),
#     КРЕСТЬЯНЕ ходят по дорогам.
# Много одинаковых объектов (ёлки, борозды, плитки дороги) рисуем через MultiMesh —
# одним вызовом видеокарты на тип, это важно для телефона.
extends Node3D

const TexLib = preload("res://scripts/castle/tex_lib.gd")

const CountryScript = preload("res://scripts/castle/castle_country.gd")   # ИЗМЕНЕНО (21:51)
const Maps = preload("res://scripts/td/maps.gd")   # ИЗМЕНЕНО 23.12, 05:00 (Last Wall): машины, блоки, бочки, дома — из карт боя
var gate_z := 14.0               # где ворота (castle.gd задаёт): от них начинается дорога
var castle_center := Vector3(0, 0, -6)   # ИЗМЕНЕНО (20:51): замок круглый
var castle_radius := 24.0

const CASTLE_ZONE := Rect2(-21.0, -34.0, 42.0, 52.0)   # x, z, ширина, глубина — внутри замок, сюда не ставим
const WORLD := 120.0                                    # мир от −120 до 120 м

var _rng := RandomNumberGenerator.new()
var _roads: Array = []           # каждая дорога — массив точек Vector3
var _travellers: Array = []      # {node, road, t, speed, dir, wheels, legs}
var _time := 0.0


func _ready() -> void:
	_rng.seed = 20261219          # раскладка полей одинаковая при каждом запуске
	_build_ground()
	_build_roads()
	# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): вокруг базы — пустошь после конца света: вместо полей, ёлок, телег и
	# деревенской жизни — сухая земля, брошенные машины, бетонные блоки, бочки, развалины домов.
	# Предметы рисуют те же функции, что поле боя (td/maps.gd) — один стиль во всей игре.
	_build_wasteland()
	_build_grass()   # ИЗМЕНЕНО 24.12, 01:55: высокая трава, кусты, камыш вокруг базы (grass_field.gd)
	# for k in 7:
	# 	_spawn_walker(k)   # ИЗМЕНЕНО 22.12, 06:30 (решение Никиты): ЛЮДЕЙ В ЗАМКЕ НЕТ — сильно грузили телефон
	# add_child(CountryScript.new())   # ИЗМЕНЕНО 23.12, 05:00 (Last Wall): деревенская жизнь (лесорубы, ферма, овцы) убрана
	_build_power_line()   # ИЗМЕНЕНО 22.12, 09:05: электричество и за стенами замка
	# _build_city()       # ИЗМЕНЕНО 24.12, 03:05 (Никита: «город не там — оставь как было»): выключен
	_build_ruins()        # ИЗМЕНЕНО 24.12, 03:05: разрушенные дома у кривой дороги под базой
	_build_court()        #   баскетбольная площадка с зомби
	_build_farmland()     #   поля и ферма вдали, по полям бродят зомби
	_build_highway()      #   шоссе за базой с брошенными, разграбленными машинами
	_build_mountains()    # ИЗМЕНЕНО 24.12, 02:00: горы по горизонту — края карты не видно
	_build_rock_ridge()   # ИЗМЕНЕНО 29.12.2026: гряда камней за базой, перед шоссе
	Maps._flush_rocks(self)   # ИЗМЕНЕНО 29.12.2026: все камни базы — по одному MultiMesh на вид и цвет (как в бою)
	_build_border_fog()       # ИЗМЕНЕНО 29.12.2026: тёмный туман — только за скалами (граница базы)


# ТЁМНЫЙ ТУМАН ЗА СКАЛАМИ (ИЗМЕНЕНО 29.12.2026, новая функция; Никита: «скалы — это наша граница; чёрное — только за скалами»).
#   Граница: овал вокруг базы радиусом BORDER_R (там кончается кольцо камней) и линия сразу за грядой перед шоссе.
#   Внутри — прозрачно, за границей туман за 12 м сгущается почти до чёрного. Два слоя (у земли и на 5 м) —
#   и земля, и всё, что выше (дома, машины на шоссе), за границей тонет в темноте. 2 отрисовки на всю базу.
const BORDER_R := 80.0
func _build_border_fog() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform vec4 tint : source_color;
uniform vec2 center;          // центр базы (x, z)
uniform float radius;         // где кончается кольцо камней
uniform float ridge_z;        // за этой линией (меньше z) — тоже темно
uniform float max_a = 0.9;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float out_ring = length(wp.xz - center) - radius;   // насколько за кольцом
	float out_ridge = ridge_z - wp.z;                   // насколько за грядой
	float a = smoothstep(0.0, 12.0, max(out_ring, out_ridge));
	ALBEDO = tint.rgb;
	ALPHA = max_a * a;
}
"""
	var ridge_z: float = HIGHWAY_ZONE.position.y + HIGHWAY_ZONE.size.y + 10.0 - 8.0   # сразу за задним рядом гряды
	for layer in [[0.3, 0.92], [5.0, 0.6]]:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(700, 700)
		mi.mesh = pm
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.render_priority = -2
		mat.set_shader_parameter("tint", Color(0.06, 0.065, 0.075))
		mat.set_shader_parameter("center", Vector2(castle_center.x, castle_center.z))
		mat.set_shader_parameter("radius", BORDER_R)
		mat.set_shader_parameter("ridge_z", ridge_z)
		mat.set_shader_parameter("max_a", layer[1])
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(castle_center.x, layer[0], castle_center.z)
		add_child(mi)


# ГРЯДА ЗА БАЗОЙ (ИЗМЕНЕНО 29.12.2026, новая функция; Никита: «за базой, где шоссе, чуть ближе — где деревьев уже не видно,
#   просто поле — там сделать горы из камней»). Два ряда глыб и утёсов поперёк всей карты, между базой и шоссе:
#   передний ряд ниже, задний — выше и на подъёме. Линия гряды чуть «гуляет» (синус), чтобы не было ровной стены.
func _build_rock_ridge() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	var z0: float = HIGHWAY_ZONE.position.y + HIGHWAY_ZONE.size.y + 10.0    # ≈ на 10 м ближе к базе, чем край шоссе
	var x := -130.0
	while x < 130.0:
		var wave := sin(x * 0.045) * 4.0 + sin(x * 0.11) * 1.5
		Maps._queue_rock(Vector3(x, 0, z0 + wave + rng.randf_range(-1.5, 1.5)), rng.randf_range(2.6, 4.0), _rock_mat(rng), rng)
		Maps._queue_rock(Vector3(x + rng.randf_range(-1.5, 1.5), 1.2, z0 + wave - 5.0 + rng.randf_range(-1.5, 1.5)),
			rng.randf_range(3.6, 5.5), _rock_mat(rng), rng)
		x += rng.randf_range(3.5, 5.0)


# Материал камня: светлый гранит или тёмный камень вперемешку (текстуры задания 21). Три готовых материала на всю базу —
#   больше не нужно (каждый новый материал — ещё одна пачка MultiMesh, то есть ещё одна отрисовка).
var _rock_mats: Array = []
func _rock_mat(rng: RandomNumberGenerator) -> Material:
	if _rock_mats.is_empty():
		# оттенки приглушены: на базе светлый гранит под фонарями выгорал до белого, тёмный камень уходил в чёрный
		_rock_mats = [Maps._tex("real_rock_light", 4.0, Color(0.62, 0.6, 0.57)), Maps._tex("real_rock_dark", 4.0, Color(1.5, 1.45, 1.4)),
			Maps._tex("real_rock_light", 4.0, Color(0.5, 0.48, 0.46))]
	return _rock_mats[rng.randi() % _rock_mats.size()]


# ---------------------------------------------------------------
# ЛУГ
# ---------------------------------------------------------------
func _build_ground() -> void:
	var plane := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1600, 1600)   # ИЗМЕНЕНО 24.12, 02:45: земля до горизонта (было 240 м) — края не видно при любом отдалении
	plane.mesh = mesh
	plane.material_override = Maps._tex("t3_ground_grass_dead", 6.0, Color(0.78, 0.78, 0.72))   # ИЗМЕНЕНО 25.12, 01:10: земля от ChatGPT (задание 3, пожухлая трава) + рельеф
	#   # ИЗМЕНЕНО 24.12, 01:55: земля с пятнами травы (ChatGPT 62)   # ИЗМЕНЕНО 23.12, 23:20: холоднее, без песочного оттенка   # ИЗМЕНЕНО 23.12, 05:00 (Last Wall): сухая земля вместо луга
	plane.position.y = -0.15
	add_child(plane)


# ---------------------------------------------------------------
# ДОРОГИ: ломаные линии, сглаженные; рисуем «пятнами» земли (MultiMesh)
# ---------------------------------------------------------------
func _build_roads() -> void:
	# Главная: от ворот вниз (к камере) и дальше, с изгибами
	_roads.append(_smooth([Vector3(0, 0, gate_z + 1), Vector3(1, 0, 26), Vector3(-4, 0, 38), Vector3(2, 0, 54), Vector3(-3, 0, 80), Vector3(0, 0, 118), Vector3(3, 0, 180), Vector3(0, 0, 300)]))   # ИЗМЕНЕНО 03:05: до края карты (300 м)
	# Поперечная: с запада на восток мимо ворот
	_roads.append(_smooth([Vector3(-300, 0, 30), Vector3(-118, 0, 36), Vector3(-60, 0, 32), Vector3(-30, 0, 28), Vector3(0, 0, 30), Vector3(30, 0, 27), Vector3(70, 0, 34), Vector3(118, 0, 30), Vector3(300, 0, 36)]))
	# Объездная вокруг круглого замка (видна при отдалении)
	# ИЗМЕНЕНО 24.12, 01:55: круглая объездная убрана — база квадратная, вокруг неё ездит танк по своей дороге
	#var ring: Array = []
	#for k in 13:
	#	var a := deg_to_rad(110.0 + 320.0 * k / 12.0)
	#	ring.append(castle_center + Vector3(cos(a), 0, sin(a)) * (castle_radius + 8.0))
	#_roads.append(_smooth(ring))
	# ИЗМЕНЕНО (22:27): дороги — ленты «грязная дорога с колеями» (path_strip_mud_road от ChatGPT),
	# ширина 3 м, картинка повторяется каждые 4.8 м (пропорции картинки 4 × 2.5 м). Лужи — на дорогах.
	var lift := -0.1
	for road in _roads:
		add_child(TexLib.ribbon(road, 3.0, "path_mud_road", 4.8, lift))
		lift += 0.003
		for k in 3:
			var p: Vector3 = road[_rng.randi_range(0, road.size() - 1)]
			add_child(TexLib.decal("puddle_%d" % _rng.randi_range(1, 3), p + Vector3(0, -0.08, 0), _rng.randf_range(1.4, 2.2), _rng.randf() * TAU))


# ---------------------------------------------------------------
# ПОЛЯ: сетка «лоскутов» 14×10 м с промежутками; вид поля — случайный
# ---------------------------------------------------------------
func _build_fields() -> void:
	var furrows: Array = []
	var wheat: Array = []
	var z := -100.0
	while z < 100.0:
		var x := -110.0
		while x < 110.0:
			var w := _rng.randf_range(10.0, 18.0)
			var d := _rng.randf_range(8.0, 13.0)
			var center := Vector3(x + w / 2, 0, z + d / 2)
			if _free(center, maxf(w, d) / 2 + 2.0) and _rng.randf() < 0.7:
				var kind := _rng.randi_range(0, 2)
				var yaw := _rng.randf_range(-0.15, 0.15)
				var color: Color = [Color(0.78, 0.68, 0.3), Color(0.42, 0.58, 0.26), Color(0.45, 0.33, 0.22)][kind]
				var field := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(w, 0.1, d)
				field.mesh = box
				field.material_override = _mat(color.darkened(_rng.randf_range(0.0, 0.12)))
				if kind == 0:
					field.material_override = TexLib.mat("wheat")    # ИЗМЕНЕНО (22:16): пшеница ChatGPT
				elif kind == 2:
					field.material_override = TexLib.mat("plowed")   # пашня ChatGPT
				field.position = center + Vector3(0, -0.1, 0)
				field.rotation.y = yaw
				add_child(field)
				# Борозды (на вспаханном) или колоски (на пшенице) — полосами вдоль поля
				var rows := int(d / 0.9)
				for r in rows:
					var local := Vector3(0, 0, -d / 2 + 0.45 + r * 0.9).rotated(Vector3.UP, yaw)
					var t := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(w * 0.95, 1, 1)), center + local)
					pass   # ИЗМЕНЕНО (22:16): борозды и колосья теперь нарисованы в текстурах ChatGPT
			x += w + _rng.randf_range(1.5, 3.0)
		z += 13.0
	var furrow := BoxMesh.new()
	furrow.size = Vector3(1, 0.12, 0.3)
	_multimesh(furrow, _mat(Color(0.32, 0.23, 0.15)), furrows)
	var stalks := BoxMesh.new()
	stalks.size = Vector3(1, 0.35, 0.4)
	_multimesh(stalks, _mat(Color(0.88, 0.76, 0.35)), wheat)


# ---------------------------------------------------------------
# ЛЕС: рощи ёлок (ствол + два конуса хвои). Центры рощ — случайно, вне замка и дорог.
# ---------------------------------------------------------------
func _build_forest() -> void:
	var trunks: Array = []
	var crowns: Array = []
	var tops: Array = []
	for grove in 14:
		var c := Vector3(_rng.randf_range(-110, 110), 0, _rng.randf_range(-110, 100))
		if not _free(c, 12.0):
			continue
		for k in _rng.randi_range(12, 30):
			var p := c + Vector3(_rng.randf_range(-12, 12), 0, _rng.randf_range(-12, 12))
			if not _free(p, 2.0):
				continue
			var s := _rng.randf_range(0.8, 1.5)
			var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s)
			trunks.append(Transform3D(basis, p + Vector3(0, 0.6 * s, 0)))
			crowns.append(Transform3D(basis, p + Vector3(0, 2.2 * s, 0)))
			tops.append(Transform3D(basis, p + Vector3(0, 3.6 * s, 0)))
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.25
	trunk.height = 1.2
	trunk.radial_segments = 6
	_multimesh(trunk, _mat(Color(0.38, 0.25, 0.14)), trunks)
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = 1.4
	crown.height = 2.6
	crown.radial_segments = 7
	_multimesh(crown, _wind_mat(Color(0.16, 0.36, 0.2)), crowns)   # ИЗМЕНЕНО (22:53): кроны качаются
	var top := CylinderMesh.new()
	top.top_radius = 0.0
	top.bottom_radius = 0.95
	top.height = 1.9
	top.radial_segments = 7
	_multimesh(top, _mat(Color(0.2, 0.42, 0.22)), tops)


# Свободно ли место: не в замке и не на дороге
func _free(p: Vector3, radius: float) -> bool:
	if _in_zone(p, radius):
		return false                          # ИЗМЕНЕНО 24.12, 03:05: руины, площадка, ферма, шоссе — свои предметы
	if Vector2(p.x - castle_center.x, p.z - castle_center.z).length() < castle_radius + 5.0 + radius:
		return false                          # ИЗМЕНЕНО (20:51): вокруг круглого замка — свободная полоса
	for zone in CountryScript.RESERVED:       # ИЗМЕНЕНО (21:51): места лесорубов, фермы, мельницы…
		if Vector2(p.x - zone[0].x, p.z - zone[0].z).length() < zone[1] + radius:
			return false
	for road in _roads:
		for q in road:
			if Vector2(p.x - q.x, p.z - q.z).length() < radius + 2.5:
				return false
	return true


# ---------------------------------------------------------------
# ПОВОЗКИ И КРЕСТЬЯНЕ — едут/идут по дорогам туда-обратно
# ---------------------------------------------------------------
func _spawn_cart(k: int) -> void:
	var root := Node3D.new()
	add_child(root)
	var wood := Color(0.48, 0.32, 0.18)
	# Телега: кузов, борта, груз (мешки/ящики), 2 колеса
	_box(Vector3(1.4, 0.35, 2.2), Vector3(0, 0.75, -1.2), wood, root)
	_box(Vector3(1.4, 0.4, 0.08), Vector3(0, 1.05, -0.12), wood.darkened(0.2), root)
	_box(Vector3(1.4, 0.4, 0.08), Vector3(0, 1.05, -2.28), wood.darkened(0.2), root)
	for n in 3:
		_box(Vector3(0.45, 0.4, 0.45), Vector3(_rng.randf_range(-0.4, 0.4), 1.15, -0.6 - n * 0.55), Color.from_hsv(_rng.randf_range(0.05, 0.12), 0.5, 0.7), root)
	var wheels: Array = []
	for side in [-0.8, 0.8]:
		var w := _cyl(0.45, 0.45, 0.12, Vector3(side, 0.45, -1.2), Color(0.3, 0.2, 0.12), root)
		w.rotation.z = PI / 2
		wheels.append(w)
	_box(Vector3(0.08, 0.08, 1.4), Vector3(-0.35, 0.7, 0.3), wood, root)   # оглобли
	_box(Vector3(0.08, 0.08, 1.4), Vector3(0.35, 0.7, 0.3), wood, root)
	# Лошадь: туловище, шея, голова, 4 ноги (качаются)
	var horse_color: Color = [Color(0.45, 0.3, 0.18), Color(0.25, 0.2, 0.18), Color(0.85, 0.82, 0.75)][k % 3]
	_box(Vector3(0.55, 0.55, 1.3), Vector3(0, 1.15, 1.2), horse_color, root)
	var neck := _box(Vector3(0.3, 0.7, 0.3), Vector3(0, 1.6, 1.8), horse_color, root)
	neck.rotation.x = -0.5
	_box(Vector3(0.28, 0.3, 0.55), Vector3(0, 1.95, 2.05), horse_color, root)
	var legs: Array = []
	for lx in [-0.18, 0.18]:
		for lz in [0.7, 1.7]:
			var pivot := Node3D.new()
			pivot.position = Vector3(lx, 0.9, lz)
			root.add_child(pivot)
			_box(Vector3(0.12, 0.85, 0.12), Vector3(0, -0.42, 0), horse_color.darkened(0.2), pivot)
			legs.append(pivot)
	# Возница
	# _person(...)   # ИЗМЕНЕНО 22.12, 06:30 (решение Никиты): ЛЮДЕЙ В ЗАМКЕ НЕТ — сильно грузили телефон: повозка едет без возницы (лошадь знает дорогу)
	_travellers.append({"node": root, "road": _roads[k % _roads.size()], "t": _rng.randf(), "speed": 1.8 * 0.7, "dir": 1.0 if k % 2 == 0 else -1.0, "wheels": wheels, "legs": legs})


func _spawn_walker(k: int) -> void:
	var root := Node3D.new()
	add_child(root)
	_person(Color.from_hsv(_rng.randf(), 0.35, 0.55), Vector3.ZERO, root)
	if k % 2 == 0:
		_box(Vector3(0.4, 0.35, 0.4), Vector3(0, 1.75, 0), Color(0.6, 0.45, 0.25), root)   # корзина на голове
	# ИЗМЕНЕНО (22:53): пешеходу — ноги на шарнирах (шагают), как у горожан во дворе
	var steps: Array = []
	for side in [-0.09, 0.09]:
		var hip := Node3D.new()
		hip.position = Vector3(side, 0.3, 0)
		root.add_child(hip)
		_box(Vector3(0.11, 0.3, 0.11), Vector3(0, -0.15, 0), Color(0.22, 0.18, 0.15), hip)
		steps.append(hip)
	_travellers.append({"node": root, "road": _roads[k % _roads.size()], "t": _rng.randf(), "speed": 1.1 * 0.8, "dir": 1.0 if k % 3 else -1.0, "wheels": [], "legs": [], "steps": steps})


# Движение по дороге: t от 0 до 1 вдоль всей ломаной; на конце разворачиваемся (dir = −dir).
func _process(delta: float) -> void:
	_time += delta
	_update_wanderers(delta)   # ИЗМЕНЕНО 24.12, 03:05
	for tr in _travellers:
		var road: Array = tr.road
		var length := _road_length(road)
		tr.t += tr.dir * tr.speed * delta / length
		if tr.t > 1.0 or tr.t < 0.0:
			tr.t = clampf(tr.t, 0.0, 1.0)
			tr.dir = -tr.dir
		var p := _road_point(road, tr.t)
		var ahead := _road_point(road, clampf(tr.t + tr.dir * 0.01, 0.0, 1.0))
		var node: Node3D = tr.node
		node.position = p
		if ahead.distance_to(p) > 0.001:
			node.rotation.y = atan2(ahead.x - p.x, ahead.z - p.z)
		for w in tr.wheels:
			w.rotate_object_local(Vector3.UP, tr.speed * delta / 0.45)
		for i in tr.legs.size():
			tr.legs[i].rotation.x = sin(_time * 8.0 + i * PI) * 0.5   # ноги лошади вперёд-назад
		if tr.legs.is_empty():
			node.position.y = absf(sin(_time * 9.0 + tr.t * 50.0)) * 0.06   # шаги пешехода
			for i in tr.get("steps", []).size():
				tr.steps[i].rotation.x = sin(_time * 9.0 + i * PI) * 0.5


var _length_cache := {}


func _road_length(road: Array) -> float:
	var key := road.hash()
	if not _length_cache.has(key):
		var sum := 0.0
		for i in road.size() - 1:
			sum += (road[i] as Vector3).distance_to(road[i + 1])
		_length_cache[key] = sum
	return _length_cache[key]


# Точка на ломаной по доле пути t (0…1)
func _road_point(road: Array, t: float) -> Vector3:
	var target := t * _road_length(road)
	for i in road.size() - 1:
		var seg := (road[i] as Vector3).distance_to(road[i + 1])
		if target <= seg:
			return (road[i] as Vector3).lerp(road[i + 1], target / maxf(seg, 0.001))
		target -= seg
	return road[-1]


# Сглаживание Catmull-Rom (как дорожки во дворе)
func _smooth(pts: Array) -> Array:
	var out: Array = []
	for i in pts.size() - 1:
		var p0: Vector3 = pts[maxi(i - 1, 0)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(i + 2, pts.size() - 1)]
		for s in 8:
			var t := s / 8.0
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	out.append(pts[-1])
	return out


# ---------------------------------------------------------------
# ПОМОЩНИКИ
# ---------------------------------------------------------------
func _multimesh(mesh: Mesh, mat: Material, transforms: Array) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	add_child(node)


func _person(body: Color, pos: Vector3, parent: Node3D) -> void:
	_cyl(0.2, 0.24, 0.65, pos + Vector3(0, 0.55, 0), body, parent)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.17
	sphere.height = 0.34
	head.mesh = sphere
	head.material_override = _mat(Color(0.92, 0.75, 0.6))
	head.position = pos + Vector3(0, 1.03, 0)
	parent.add_child(head)
	_cyl(0.24, 0.24, 0.06, pos + Vector3(0, 1.2, 0), Color(0.7, 0.6, 0.35), parent)        # соломенная шляпа
	_cyl(0.13, 0.15, 0.14, pos + Vector3(0, 1.26, 0), Color(0.7, 0.6, 0.35), parent)


# ИЗМЕНЕНО (решение Никиты 21.12, 22:53): ВЕТЕР В ЛЕСУ. Деревьев сотни (MultiMesh), двигать каждое
# из скрипта дорого. Поэтому качаем их на ВИДЕОКАРТЕ — маленьким шейдером: каждая вершина кроны
# сдвигается вбок по синусу. Чем выше вершина (VERTEX.y), тем сильнее сдвиг — низ кроны почти
# на месте, макушка гуляет. Фаза зависит от положения дерева в мире (MODEL_MATRIX[3] — центр
# этого экземпляра), поэтому по лесу «бежит» волна ветра, а не все деревья качаются одинаково.
const WIND_SHADER := """
shader_type spatial;
uniform vec4 albedo : source_color;
void vertex() {
	vec3 world = MODEL_MATRIX[3].xyz;
	float h = clamp((VERTEX.y + 1.3) / 2.6, 0.0, 1.0);
	float wave = sin(TIME * 1.4 + world.x * 0.25 + world.z * 0.18) + 0.4 * sin(TIME * 3.1 + world.x);
	VERTEX.x += wave * 0.14 * h * h;
	VERTEX.z += wave * 0.06 * h * h;
}
void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = 0.95;
}
"""


func _wind_mat(color: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = WIND_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("albedo", color)
	return m


# ИЗМЕНЕНО 22.12, 09:05 (эпоха раннего электричества — «за замком тоже есть электричество»):
# ЛИНИЯ ЭЛЕКТРОПЕРЕДАЧИ вдоль главной и поперечной дорог: деревянные столбы каждые ~12 м
# (сбоку от дороги, на 2.6 м), перекладина с синими стеклянными изоляторами, два провода с провисом.
# Столбы ставим по точкам дороги, сдвинутым вбок по нормали (перпендикуляр к направлению дороги).
func _build_power_line() -> void:
	var root := Node3D.new()
	add_child(root)
	var wood := Color(0.36, 0.26, 0.17)
	for r in [0, 1]:
		var road: Array = _roads[r]
		var tops: Array = []
		var since := 999.0
		for i in range(1, road.size()):
			var a: Vector3 = road[i - 1]
			var b: Vector3 = road[i]
			since += a.distance_to(b)
			if since < 12.0:
				continue
			since = 0.0
			var dir := (b - a).normalized()
			var side := Vector3(-dir.z, 0, dir.x)                   # перпендикуляр к дороге
			var base := b + side * 2.6
			if Vector2(base.x - castle_center.x, base.z - castle_center.z).length() < castle_radius + 3.0:
				continue                                             # у самого замка не ставим
			var top := base + Vector3(0, 5.0, 0)
			_cyl(0.1, 0.13, 5.0, base + Vector3(0, 2.5, 0), wood, root)
			var bar := _box(Vector3(1.2, 0.1, 0.1), top + Vector3(0, -0.2, 0), wood, root)
			bar.rotation.y = atan2(dir.x, dir.z) + PI / 2
			tops.append([top, side, dir])
		for k in range(1, tops.size()):
			for off in [-0.45, 0.45]:
				var p0: Vector3 = tops[k - 1][0] + tops[k - 1][2].cross(Vector3.UP) * off
				var p1: Vector3 = tops[k][0] + tops[k][2].cross(Vector3.UP) * off
				var prev := p0
				for j in range(1, 9):
					var t := j / 8.0
					var p := p0.lerp(p1, t) - Vector3(0, 0.8 * 4.0 * t * (1.0 - t), 0)
					var seg := _box(Vector3(0.05, 0.05, prev.distance_to(p)), (prev + p) / 2.0, Color(0.1, 0.1, 0.1), root)
					seg.look_at_from_position((prev + p) / 2.0, p, Vector3.UP)
					prev = p


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	return m


func _box(size: Vector3, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	parent.add_child(node)
	return node


func _cyl(top: float, bottom: float, height: float, pos: Vector3, color: Color, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 10
	node.mesh = mesh
	node.material_override = _mat(color)
	node.position = pos
	parent.add_child(node)
	return node



# ---------------------------------------------------------------
# ИЗМЕНЕНО 23.12, 05:00 (Last Wall): ПУСТОШЬ ВОКРУГ БАЗЫ
# Раскидываем «мусор конца света» по кругу вокруг базы, только на свободных местах (_free —
# не внутри базы и не на дороге). Дома — подальше (кольцо 55–100 м), мелочь — ближе.
# Мёртвые деревья вместо ёлок. rng с постоянным зерном — раскладка одна и та же каждый раз.
# ---------------------------------------------------------------
func _build_wasteland() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261223
	var dead := _mat(Color(0.25, 0.21, 0.18))
	var trees: Array = []        # ИЗМЕНЕНО 24.12, 22:45: деревья копим и ставим одним разом (TreeSprites)
	for k in 70:
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(38.0, 100.0)
		var p := castle_center + Vector3(cos(ang) * dist, 0, sin(ang) * dist)
		p.y = 0.0
		if not _free(p, 3.0):
			continue
		var roll := rng.randf()
		if dist > 55.0 and roll < 0.35:
			Maps._add_house(self, p, rng, 0.9)
		elif roll < 0.55:
			Maps._add_car(self, p, rng, false)
		elif roll < 0.7:
			Maps._add_barrier(self, p, rng.randf() * TAU)
		elif roll < 0.85:
			Maps._add_barrel(self, p, rng, rng.randf() < 0.2)
		else:
			# ИЗМЕНЕНО 29.12.2026 (Никита: «там, где деревья, — ограничить, сделай всё камнями»): вместо мёртвого дерева — камень
			Maps._queue_rock(p, rng.randf_range(1.0, 2.0), _rock_mat(rng), rng)
	# ИЗМЕНЕНО 24.12, 22:45 (ChatGPT, задание 3): деревья и кусты-картинки вокруг базы вместо брусковых
	#   «мёртвых деревьев» — ещё ~60 штук кольцом 40–120 м. Ближе к базе — сухие кусты и мёртвые деревья
	#   (здесь воевали), дальше — живые дубы, берёзы, тополя, сосны (природа берёт своё).
	for k in 32:                                  # ИЗМЕНЕНО 25.12, 01:15 (Никита: «меньше деревьев»): 70 → 32
		var ang2 := rng.randf() * TAU
		var dist2 := rng.randf_range(40.0, 120.0)
		var q := castle_center + Vector3(cos(ang2) * dist2, 0, sin(ang2) * dist2)
		q.y = 0.0
		if not _free(q, 3.0):
			continue
		# ИЗМЕНЕНО 29.12.2026: кольцо деревьев → кольцо камней (граница базы). Чем дальше, тем крупнее глыбы.
		Maps._queue_rock(q, lerpf(1.2, 3.6, (dist2 - 40.0) / 80.0) * rng.randf_range(0.8, 1.2), _rock_mat(rng), rng)
	# ИЗМЕНЕНО 25.12, 18:00: на «Низкой» — половина деревьев (каждое второе). Прозрачная листва — самое дорогое для видеокарты.
	#   Только вокруг базы: в бою ствол — препятствие для зомби, там деревья трогать нельзя.
	if Settings.graphics == "low":
		trees = trees.filter(func(t): return trees.find(t) % 2 == 0)
	TreeSprites.scatter(self, trees, rng)


# ---------------------------------------------------------------
# ИЗМЕНЕНО 24.12, 01:55: ТРАВА И ЗАРОСЛИ вокруг базы (ChatGPT 59–61) — одним MultiMesh (см. grass_field.gd).
# Куда НЕЛЬЗЯ: внутрь стены (+2.5 м), на полосу, где ездит танк, на дороги. Дальше 75 м не ставим —
# там камера почти не смотрит, а пучки всё равно бы считались.
# ---------------------------------------------------------------
const GrassField = preload("res://scripts/castle/grass_field.gd")
const TreeSprites = preload("res://scripts/td/tree_sprites.gd")   # ИЗМЕНЕНО 24.12, 22:45

func _grass_ok(p: Vector3) -> bool:
	var r := p - castle_center
	if absf(r.x) < 24.5 and r.z > -26.5 and r.z < 24.5:
		return false                                       # стена базы и полоса у неё
	var outer := absf(r.x) < 31.8 and r.z > -33.8 and r.z < 31.8
	var inner := absf(r.x) < 27.2 and r.z > -29.2 and r.z < 27.2
	if outer and not inner:
		return false                                       # дорога танка
	if Vector2(r.x, r.z).length() > 75.0:
		return false
	for z in [COURT_ZONE, HIGHWAY_ZONE, BASE_FARM_ZONE]:   # ИЗМЕНЕНО 27.12.2026: + поле фермы базы (без травы и кустов)
		if z.has_point(Vector2(p.x, p.z)):
			return false                                   # ИЗМЕНЕНО 24.12, 03:05: на площадке и шоссе травы нет
	for road in _roads:
		for q in road:
			if Vector2(p.x - q.x, p.z - q.z).length() < 2.6:
				return false
	return true


func _build_grass() -> void:
	var area := Rect2(castle_center.x - 75.0, castle_center.z - 75.0, 150.0, 150.0)
	GrassField.build(self, area, 6500, 20261224, _grass_ok, Vector3(0.6, 0.15, 0.25), 1.6)   # 6500 пучков, высота ×1.6 — густо, но это всё равно одна отрисовка



# ===============================================================
# ИЗМЕНЕНО 24.12, 02:00 (Никита: «как будто город: улочка, здания с двух сторон, много-много»):
# ГОРОД ЗА БАЗОЙ. Камера смотрит на базу от ворот, значит «за базой» = дальше по −Z: улица уходит
# вдаль, и перспектива делает её глубокой.
#   • Улица: асфальт шириной 9 м, от z = −46 до −330 (после полосы танка).
#   • Дома: с двух сторон улицы, ВТОРОЙ ряд — за первым. Ширина 8–14 м, глубина 8–12 м, 2–7 этажей.
#   • ВСЕ стены всех домов собраны в ОДИН меш (SurfaceTool), с ОДНИМ материалом: текстура — «ячейка
#     окна» 4×4 разных вариантов (целое окно, разбитое, заколоченное, тёмное). UV считаем в «ячейках»:
#     1 ячейка = 3 м (этаж) × 3 м (пролёт), поэтому окна ровно по этажам на любом доме.
#     Итог: весь город — 2 команды отрисовки (стены + крыши), даже если домов сотня.
#   • На улице — брошенные машины и бетонные блоки (готовые функции поля боя).
# ===============================================================
const CITY_Z0 := -46.0
const CITY_Z1 := -330.0
const CITY_HALF := 4.5        # полуширина улицы
const CELL := 3.0             # одна ячейка фасада: 3 м × 3 м

func _in_city(p: Vector3, radius: float) -> bool:
	return absf(p.x - castle_center.x) < 46.0 + radius and p.z < CITY_Z0 + 4.0 + radius


func _build_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	var cx := castle_center.x
	# улица
	var street := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(CITY_HALF * 2.0, CITY_Z0 - CITY_Z1)
	street.mesh = pm
	street.position = Vector3(cx, -0.1, (CITY_Z0 + CITY_Z1) / 2.0)
	street.material_override = Maps._tex("tex_op_asphalt", 6.0, Color(0.5, 0.49, 0.46))
	add_child(street)
	# дома
	var walls := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var roofs := SurfaceTool.new()
	roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		for row in 2:
			var z := CITY_Z0 - rng.randf_range(0.0, 4.0)
			var x_in := CITY_HALF + 2.5 + row * 17.0       # от оси улицы до ближней стены дома
			while z > CITY_Z1:
				var w := CELL * rng.randi_range(3, 5)        # вдоль улицы
				var d := rng.randf_range(8.0, 12.0)          # вглубь
				var floors := rng.randi_range(2, 5) if row == 0 else rng.randi_range(3, 6)   # ИЗМЕНЕНО 02:45: ниже — не «небоскрёбы»
				var h := floors * CELL
				var x0: float = cx + side * x_in
				var x1: float = cx + side * (x_in + d)
				_city_block(walls, roofs, minf(x0, x1), maxf(x0, x1), z - w, z, h, rng)
				z -= w + rng.randf_range(1.0, 4.0)
	var wall_node := MeshInstance3D.new()
	walls.generate_normals()
	wall_node.mesh = walls.commit()
	wall_node.material_override = _facade_material()
	add_child(wall_node)
	var roof_node := MeshInstance3D.new()
	roofs.generate_normals()
	roof_node.mesh = roofs.commit()
	roof_node.material_override = _mat(Color(0.16, 0.16, 0.17))
	add_child(roof_node)
	# машины и блоки на улице
	var z := CITY_Z0 - 6.0
	while z > CITY_Z1 + 10.0:
		var p := Vector3(cx + rng.randf_range(-CITY_HALF + 1.5, CITY_HALF - 1.5), 0, z)
		if rng.randf() < 0.7:
			Maps._add_car(self, p, rng, false)
		else:
			Maps._add_barrier(self, p, rng.randf() * TAU)
		z -= rng.randf_range(10.0, 22.0)


# Один дом-коробка: 4 стены (UV в ячейках) + плоская крыша. x0<x1, z0<z1.
func _city_block(walls: SurfaceTool, roofs: SurfaceTool, x0: float, x1: float, z0: float, z1: float, h: float, rng: RandomNumberGenerator) -> void:
	var u0 := float(rng.randi_range(0, 3))       # сдвиг по атласу — соседние дома не одинаковые
	var v0 := float(rng.randi_range(0, 3))
	var c := [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
	for i in 4:
		var a: Vector3 = c[i]
		var b: Vector3 = c[(i + 1) % 4]
		var len := a.distance_to(b)
		var u1 := u0 + len / CELL
		var vt := v0 + h / CELL
		# стена a→b снизу вверх; порядок вершин — чтобы лицевая сторона смотрела НАРУЖУ
		_tri(walls, [a, b, b + Vector3(0, h, 0)], [Vector2(u0, vt), Vector2(u1, vt), Vector2(u1, v0)])
		_tri(walls, [a, b + Vector3(0, h, 0), a + Vector3(0, h, 0)], [Vector2(u0, vt), Vector2(u1, v0), Vector2(u0, v0)])
	var top := Vector3(0, h, 0)
	_tri(roofs, [c[0] + top, c[2] + top, c[1] + top], [Vector2.ZERO, Vector2.ONE, Vector2(1, 0)])
	_tri(roofs, [c[0] + top, c[3] + top, c[2] + top], [Vector2.ZERO, Vector2(0, 1), Vector2.ONE])


func _tri(st: SurfaceTool, v: Array, uv: Array) -> void:
	for k in 3:
		st.set_uv(uv[k] / 4.0)        # атлас 4×4 ячейки → делим на 4
		st.add_vertex(v[k])


# Текстура фасада рисуется кодом один раз: 256×256 = 4×4 ячейки по 64 px.
# Ячейка: бетонная стена с шумом + окно (тёмное / разбитое с осколками / заколоченное досками / с решёткой).
static var _facade_mat: StandardMaterial3D
func _facade_material() -> StandardMaterial3D:
	if _facade_mat:
		return _facade_mat
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for cy in 4:
		for cx in 4:
			var base := Color(0.46, 0.43, 0.39).darkened(rng.randf_range(0.0, 0.4))   # ИЗМЕНЕНО 02:45: темнее и теплее — грязный бетон
			for y in 64:
				for x in 64:
					var n := rng.randf_range(-0.04, 0.04)
					var col := Color(base.r + n, base.g + n, base.b + n)
					if y >= 60:
						col = col.darkened(0.25)                     # межэтажная полоса
					img.set_pixel(cx * 64 + x, cy * 64 + y, col)
			var kind := rng.randi_range(0, 4)
			var glass := Color(0.05, 0.06, 0.07)
			for y in range(16, 50):
				for x in range(14, 50):
					var col := glass
					if kind == 1 and rng.randf() < 0.25:
						col = Color(0.35, 0.38, 0.4)                 # разбитое: осколки поблёскивают
					elif kind == 2 and (y % 10) < 4:
						col = Color(0.33, 0.25, 0.16)                # заколочено досками
					elif kind == 3 and (x % 9) < 2:
						col = Color(0.2, 0.2, 0.2)                   # решётка
					elif kind == 4:
						col = Color(0.08, 0.07, 0.05)                # выгорело
					img.set_pixel(cx * 64 + x, cy * 64 + y, col)
			for x in range(12, 52):                                  # подоконник
				img.set_pixel(cx * 64 + x, cy * 64 + 50, Color(0.7, 0.68, 0.64))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.95
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_facade_mat = m
	return m


# ===============================================================
# ИЗМЕНЕНО 24.12, 02:00 (Никита: «окончание карты не должно быть видно — добавь горы»):
# ГОРЫ ПО ГОРИЗОНТУ. Кольцо вокруг базы: подножие на 430 м, гребень на 500 м высотой 45–140 м
# (высота — шум по углу, поэтому силуэт неровный, с пиками и седловинами). Один меш, тёмный камень;
# туман сцены делает их синеватыми и «далёкими» сам.
# ===============================================================
func _build_mountains() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 1.6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 160
	var ring_in: Array = []
	var ring_top: Array = []
	var ring_out: Array = []
	for k in n + 1:
		var a := TAU * k / n
		var dir := Vector3(cos(a), 0, sin(a))
		var hn := noise.get_noise_2d(cos(a) * 3.0, sin(a) * 3.0) * 0.5 + 0.5
		var h := lerpf(45.0, 140.0, hn) + noise.get_noise_2d(cos(a) * 12.0, sin(a) * 12.0) * 18.0
		var r_top := 500.0 + noise.get_noise_2d(cos(a) * 5.0, sin(a) * 5.0) * 40.0
		ring_in.append(castle_center + dir * 420.0 + Vector3(0, -1.0, 0))
		ring_top.append(castle_center + dir * r_top + Vector3(0, h, 0))
		ring_out.append(castle_center + dir * 620.0 + Vector3(0, h * 0.4, 0))
	for k in n:
		for pair in [[ring_in, ring_top], [ring_top, ring_out]]:
			var lo: Array = pair[0]
			var hi: Array = pair[1]
			st.add_vertex(lo[k]); st.add_vertex(hi[k]); st.add_vertex(lo[k + 1])
			st.add_vertex(lo[k + 1]); st.add_vertex(hi[k]); st.add_vertex(hi[k + 1])
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.31, 0.32)
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)



# ===============================================================
# ИЗМЕНЕНО 24.12, 03:05 (Никита: «ниже форпоста у кривой дорожки — пару сломанных зданий: одно
#   разрушено, другое, третье недостроено, четвёртое на другой стороне сгорело; баскетбольное поле,
#   по которому ходят зомби; на фоне — поля, где-то зомби ходят, фермы; хайвей с брошенными
#   разграбленными машинами, как в Walking Dead»).
# Всё строится кодом из простых брусков (_box/_cyl) — потом castle.gd склеивает неподвижное в
# несколько мешей (mesh_merge), поэтому это почти не стоит телефону.
# ===============================================================
const RUINS_ZONES := [Rect2(-24, 38, 18, 36), Rect2(5, 38, 20, 36)]
const COURT_ZONE := Rect2(8, 78, 20, 30)
const FARM_ZONE := Rect2(-110, 30, 60, 60)
# ИЗМЕНЕНО 27.12.2026: поле Фермы базы (castle.PLOTS.farm = (−38, −4), участок 10 × 14 м) + 1 м запаса со всех сторон
const BASE_FARM_ZONE := Rect2(-44.0, -12.0, 12.0, 16.0)
const FIELD_ZONE := Rect2(40, 46, 70, 54)
const HIGHWAY_ZONE := Rect2(-400, -124, 800, 26)
var _wanderers: Array = []        # бродячие зомби: {node, area: Rect2, target: Vector3, speed}

func _in_zone(p: Vector3, radius: float) -> bool:
	var q := Vector2(p.x, p.z)
	for z in RUINS_ZONES + [COURT_ZONE, FARM_ZONE, HIGHWAY_ZONE]:
		if (z as Rect2).grow(radius).has_point(q):
			return true
	return false


func _concrete() -> Material:
	return Maps._tex("tex_concrete", 3.0, Color(0.62, 0.6, 0.56))


# --- 1. РУИНЫ у дороги -----------------------------------------
func _build_ruins() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3305
	_ruin_collapsed(Vector3(-14, 0, 46), rng)     # разрушенный: угол обвалился, куча обломков
	_ruin_shell(Vector3(-15, 0, 64), rng)         # разрушенный: стоят только стены первого этажа, крыша рухнула
	_ruin_unfinished(Vector3(14, 0, 47), rng)     # недострой: каркас — колонны, плиты, арматура
	_ruin_burned(Vector3(15, 0, 64), rng)         # сгоревший: чёрные стены, копоть над окнами, дым


func _windows_row(root: Node3D, w: float, d: float, y: float, dark: Material) -> void:
	for k in 3:
		var x := (-0.33 + 0.33 * k) * w
		_box(Vector3(1.0, 1.1, 0.06), Vector3(x, y, d / 2 + 0.01), Color.BLACK, root).material_override = dark


func _ruin_collapsed(pos: Vector3, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = PI / 2          # фасадом к дороге (+X)
	add_child(root)
	var wall := _concrete()
	var dark := Maps._mat(Color(0.03, 0.03, 0.03))
	var w := 9.0
	var d := 7.0
	# 1-й этаж целиком, 2-й — только половина (правая часть обвалилась)
	_box(Vector3(w, 3.0, d), Vector3(0, 1.5, 0), Color.WHITE, root).material_override = wall
	_box(Vector3(w * 0.55, 3.0, d), Vector3(-w * 0.225, 4.5, 0), Color.WHITE, root).material_override = wall
	_windows_row(root, w, d, 1.7, dark)
	_box(Vector3(1.0, 1.1, 0.06), Vector3(-w * 0.33, 4.7, d / 2 + 0.01), Color.BLACK, root).material_override = dark
	# рваный край: ступенька из брусков
	for k in 4:
		_box(Vector3(0.8, 0.6 + k * 0.5, d), Vector3(0.4 + k * 0.8, 3.0 + (0.6 + k * 0.5) / 2.0 - k * 0.6, 0), Color.WHITE, root).material_override = wall
	# плита перекрытия свисает наискось
	var slab := _box(Vector3(4.0, 0.25, d * 0.9), Vector3(3.0, 2.2, 0), Color.WHITE, root)
	slab.material_override = wall
	slab.rotation.z = -0.55
	_rubble(root, Vector3(w * 0.5 + 1.5, 0, 1.0), 14, rng, wall)


func _ruin_shell(pos: Vector3, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = PI / 2
	add_child(root)
	var wall := Maps._tex("tex_concrete", 3.0, Color(0.55, 0.5, 0.45))
	var w := 8.0
	var d := 7.0
	var h := 2.6
	# 4 стены разной высоты (верх «откушен»), внутри — рухнувшая крыша и обломки
	_box(Vector3(w, h, 0.3), Vector3(0, h / 2, d / 2), Color.WHITE, root).material_override = wall
	_box(Vector3(w * 0.6, h * 0.7, 0.3), Vector3(-w * 0.2, h * 0.35, -d / 2), Color.WHITE, root).material_override = wall
	_box(Vector3(0.3, h, d), Vector3(-w / 2, h / 2, 0), Color.WHITE, root).material_override = wall
	_box(Vector3(0.3, h * 0.5, d * 0.7), Vector3(w / 2, h * 0.25, d * 0.15), Color.WHITE, root).material_override = wall
	var dark := Maps._mat(Color(0.03, 0.03, 0.03))
	for k in 2:
		_box(Vector3(1.2, 1.1, 0.34), Vector3(-2.0 + k * 3.5, 1.4, d / 2), Color.BLACK, root).material_override = dark
	var roof := _box(Vector3(w * 0.9, 0.2, d * 0.6), Vector3(0.5, 1.0, -0.6), Color.WHITE, root)
	roof.material_override = Maps._tex("tex_metal_rust", 2.0, Color(0.6, 0.5, 0.45))
	roof.rotation = Vector3(0.25, 0.1, -0.2)
	_rubble(root, Vector3(0, 0, 0), 10, rng, wall)


func _ruin_unfinished(pos: Vector3, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = -PI / 2
	add_child(root)
	var conc := Maps._tex("tex_concrete", 3.0, Color(0.7, 0.68, 0.64))
	var rebar := Maps._mat(Color(0.35, 0.2, 0.12))
	var floors := 3
	for f in floors:
		var y := f * 3.2
		_box(Vector3(10.0, 0.3, 8.0), Vector3(0, y + 0.15, 0), Color.WHITE, root).material_override = conc   # плита
		var last := f == floors - 1
		for cx in [-4.6, 0.0, 4.6]:
			for cz in [-3.6, 3.6]:
				if last and cx > 0.0:
					# верхний этаж не достроен: вместо колонн — торчащая арматура
					for r in 4:
						var bar := _box(Vector3(0.05, 1.6, 0.05), Vector3(cx + (r % 2) * 0.2 - 0.1, y + 1.1, cz + (r / 2) * 0.2 - 0.1), Color.WHITE, root)
						bar.material_override = rebar
						bar.rotation.z = rng.randf_range(-0.2, 0.2)
				else:
					_box(Vector3(0.45, 3.0, 0.45), Vector3(cx, y + 1.8, cz), Color.WHITE, root).material_override = conc
	# одна стена из блоков начата на 1-м этаже, кран-балка, поддоны с блоками
	_box(Vector3(4.6, 1.6, 0.25), Vector3(-2.3, 1.1, 3.6), Color.WHITE, root).material_override = Maps._tex("tex_concrete", 1.0, Color(0.6, 0.58, 0.55))
	for k in 3:
		_box(Vector3(1.2, 0.5, 1.0), Vector3(6.5 + k * 1.3, 0.25, -2.0), Color(0.62, 0.6, 0.56), root)
	_box(Vector3(0.3, 9.0, 0.3), Vector3(-6.0, 4.5, -3.5), Color(0.75, 0.6, 0.15), root)     # мачта крана
	_box(Vector3(9.0, 0.3, 0.3), Vector3(-2.0, 9.0, -3.5), Color(0.75, 0.6, 0.15), root)     # стрела крана


func _ruin_burned(pos: Vector3, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = -PI / 2
	add_child(root)
	var charred := Maps._tex("tex_concrete", 3.0, Color(0.2, 0.18, 0.16))
	var soot := Maps._mat(Color(0.02, 0.02, 0.02))
	var w := 10.0
	var d := 8.0
	_box(Vector3(w, 6.2, d), Vector3(0, 3.1, 0), Color.WHITE, root).material_override = charred
	for f in 2:
		for k in 3:
			var x := (-0.33 + 0.33 * k) * w
			var y := 1.7 + f * 3.0
			_box(Vector3(1.2, 1.2, 0.06), Vector3(x, y, d / 2 + 0.01), Color.BLACK, root).material_override = soot
			# язык копоти над окном — сажа ползла вверх
			var plume := _box(Vector3(1.0, 1.4, 0.04), Vector3(x, y + 1.2, d / 2 + 0.02), Color.BLACK, root)
			plume.material_override = Maps._mat(Color(0.05, 0.05, 0.05))
			plume.scale = Vector3(0.8, 1.0, 1.0)
	# крыши нет — торчат обугленные балки
	for k in 6:
		var beam := _box(Vector3(0.2, 0.2, d * rng.randf_range(0.5, 1.0)), Vector3(-w / 2 + 0.8 + k * 1.7, 6.3, rng.randf_range(-1.0, 1.0)), Color(0.08, 0.06, 0.05), root)
		beam.rotation.x = rng.randf_range(-0.3, 0.3)
	_rubble(root, Vector3(0, 0, d / 2 + 1.5), 8, rng, charred)
	# тонкий дым всё ещё идёт
	var smoke := CPUParticles3D.new()
	smoke.amount = 10
	smoke.lifetime = 5.0
	smoke.direction = Vector3.UP
	smoke.spread = 12.0
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 1.4
	smoke.gravity = Vector3(0.3, 0.1, 0)
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.6))
	grow.add_point(Vector2(1, 3.5))
	smoke.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.15, 0.15, 0.15, 0.5))
	fade.set_color(1, Color(0.25, 0.25, 0.25, 0.0))
	smoke.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(1.5, 1.5)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	if ResourceLoader.exists("res://assets/textures/fx/fx_smoke.png"):
		m.albedo_texture = load("res://assets/textures/fx/fx_smoke.png")
	q.material = m
	smoke.mesh = q
	smoke.position = Vector3(0, 6.0, 0)
	root.add_child(smoke)


# Куча обломков: бруски разного размера, повёрнутые как попало
func _rubble(root: Node3D, center: Vector3, count: int, rng: RandomNumberGenerator, mat: Material) -> void:
	for k in count:
		var s := Vector3(rng.randf_range(0.4, 1.4), rng.randf_range(0.2, 0.6), rng.randf_range(0.4, 1.2))
		var b := _box(s, center + Vector3(rng.randf_range(-2.0, 2.0), s.y / 2.0, rng.randf_range(-2.0, 2.0)), Color.WHITE, root)
		b.material_override = mat
		b.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0, TAU), rng.randf_range(-0.4, 0.4))


# --- 2. БАСКЕТБОЛЬНАЯ ПЛОЩАДКА с зомби --------------------------
func _build_court() -> void:
	var c := Vector3(COURT_ZONE.position.x + COURT_ZONE.size.x / 2.0, 0, COURT_ZONE.position.y + COURT_ZONE.size.y / 2.0)
	var root := Node3D.new()
	root.position = c
	root.rotation.y = 0.12
	add_child(root)
	var cw := 14.0
	var cl := 26.0
	var floor_node := _box(Vector3(cw, 0.06, cl), Vector3(0, 0.0, 0), Color.WHITE, root)
	floor_node.material_override = Maps._tex("tex_op_asphalt", 4.0, Color(0.42, 0.33, 0.3))   # выцветший красный корт
	var line := Color(0.85, 0.83, 0.78)
	# разметка: контур, центральная линия, центр, штрафные зоны
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.12, 0.02, cl), Vector3(sx * cw / 2, 0.05, 0), line, root)
	for sz in [-1.0, 0.0, 1.0]:
		_box(Vector3(cw, 0.02, 0.12), Vector3(0, 0.05, sz * cl / 2), line, root)
	for sz in [-1.0, 1.0]:
		_box(Vector3(4.0, 0.02, 0.12), Vector3(0, 0.05, sz * (cl / 2 - 5.8)), line, root)
		for sx in [-1.0, 1.0]:
			_box(Vector3(0.12, 0.02, 5.8), Vector3(sx * 2.0, 0.05, sz * (cl / 2 - 2.9)), line, root)
		# кольцо: столб, щит, обруч (кривой — кто-то повис)
		var post := Color(0.25, 0.27, 0.3)
		_box(Vector3(0.18, 3.2, 0.18), Vector3(0, 1.6, sz * (cl / 2 + 0.6)), post, root)
		_box(Vector3(1.8, 1.1, 0.06), Vector3(0, 3.3, sz * (cl / 2 - 0.4)), Color(0.8, 0.8, 0.78), root)
		var hoop := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.2
		t.outer_radius = 0.25
		hoop.mesh = t
		hoop.material_override = Maps._mat(Color(0.8, 0.35, 0.1))
		hoop.position = Vector3(0, 3.0, sz * (cl / 2 - 0.75))
		hoop.rotation.x = 0.3 if sz > 0 else 0.0
		root.add_child(hoop)
	# сетчатый забор вокруг (столбы + проволока), местами повален
	for k in 9:
		var z := -cl / 2 - 1.0 + k * (cl + 2.0) / 8.0
		for sx in [-1.0, 1.0]:
			if k == 3 and sx > 0:
				continue                        # дыра в заборе
			_box(Vector3(0.08, 2.4, 0.08), Vector3(sx * (cw / 2 + 1.0), 1.2, z), Color(0.4, 0.42, 0.44), root)
	_box(Vector3(0.03, 2.2, cl + 2.0), Vector3(-(cw / 2 + 1.0), 1.2, 0), Color(0.45, 0.47, 0.5, 0.35), root).material_override = _fence_mat()
	# зомби на площадке
	for k in 5:
		_spawn_wanderer(Rect2(c.x - 6.0, c.z - 12.0, 12.0, 24.0), k)


static var _fence: StandardMaterial3D
func _fence_mat() -> StandardMaterial3D:
	if _fence == null:
		_fence = StandardMaterial3D.new()
		_fence.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fence.albedo_color = Color(0.5, 0.52, 0.55, 0.3)
		_fence.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _fence


# --- 3. ПОЛЯ И ФЕРМА -------------------------------------------
func _build_farmland() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4410
	# заброшенные поля: прямоугольные «лоскуты» с рядами (полоски темнее/светлее), заросшие
	var crops := [Color(0.42, 0.4, 0.24), Color(0.36, 0.32, 0.2), Color(0.3, 0.34, 0.2), Color(0.45, 0.38, 0.26)]
	var plots := [Rect2(-110, -20, 40, 30), Rect2(-110, 30, 36, 24), Rect2(42, 46, 30, 26), Rect2(76, 46, 32, 24),
		Rect2(42, 76, 32, 22), Rect2(76, 74, 30, 26), Rect2(-60, 96, 40, 30), Rect2(50, -40, 40, 30), Rect2(-160, 60, 40, 40), Rect2(120, 0, 40, 50)]
	for r in plots:
		var rect: Rect2 = r
		var col: Color = crops[rng.randi() % crops.size()]
		var field := _box(Vector3(rect.size.x, 0.05, rect.size.y), Vector3(rect.get_center().x, -0.08, rect.get_center().y), col, self)
		field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rows := int(rect.size.x / 2.0)
		for k in rows:                                   # ряды пашни
			if k % 2 == 0:
				var row := _box(Vector3(0.7, 0.12, rect.size.y - 1.0), Vector3(rect.position.x + 1.0 + k * 2.0, -0.02, rect.get_center().y), col.darkened(0.25), self)
				row.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# ферма: амбар (облезлая красная краска), силос, загон, ржавый трактор
	var farm := Vector3(-82, 0, 62)
	var barn := Node3D.new()
	barn.position = farm
	barn.rotation.y = 0.4
	add_child(barn)
	_box(Vector3(9.0, 5.0, 14.0), Vector3(0, 2.5, 0), Color(0.42, 0.18, 0.14), barn)
	var roof := MeshInstance3D.new()
	var prism := CylinderMesh.new()
	prism.top_radius = 6.2
	prism.bottom_radius = 6.2
	prism.height = 14.6
	prism.radial_segments = 3
	roof.mesh = prism
	roof.material_override = Maps._tex("tex_metal_rust", 3.0, Color(0.5, 0.42, 0.38))
	roof.rotation = Vector3(PI / 2, 0, 0)
	roof.position = Vector3(0, 6.6, 0)
	barn.add_child(roof)
	_box(Vector3(3.0, 3.8, 0.1), Vector3(0, 1.9, 7.02), Color(0.12, 0.08, 0.06), barn)        # ворота амбара (открыты — темно)
	_cyl(3.0, 3.0, 14.0, farm + Vector3(9.0, 7.0, -5.0), Color(0.55, 0.56, 0.55), self)        # силос
	_cyl(0.0, 3.2, 2.0, farm + Vector3(9.0, 15.0, -5.0), Color(0.45, 0.46, 0.45), self)        # купол силоса
	for k in 12:                                                                             # загон
		_box(Vector3(0.15, 1.2, 0.15), farm + Vector3(-12.0 + (k % 6) * 3.0, 0.6, 12.0 + (k / 6) * 10.0), Color(0.4, 0.3, 0.2), self)
	_box(Vector3(2.0, 1.6, 3.2), farm + Vector3(-7.0, 0.8, 9.0), Color(0.6, 0.25, 0.1), self)  # трактор
	_box(Vector3(1.2, 1.0, 1.2), farm + Vector3(-7.0, 2.1, 8.2), Color(0.15, 0.15, 0.15), self)
	# зомби бродят по двум полям (по остальным — никого)
	for k in 4:
		_spawn_wanderer(Rect2(44, 48, 26, 22), k + 10)
	for k in 3:
		_spawn_wanderer(Rect2(-108, 32, 32, 20), k + 20)


# --- 4. ШОССЕ с брошенными машинами -----------------------------
func _build_highway() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5520
	var z0 := HIGHWAY_ZONE.position.y + HIGHWAY_ZONE.size.y / 2.0
	# две проезжие части по 9 м и разделитель из бетонных блоков
	for side in [-1.0, 1.0]:
		var lane := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(800.0, 9.0)
		lane.mesh = pm
		# ИЗМЕНЕНО 25.12, 01:45 (Никита: «хайвей мерцает, моргает»): асфальт был всего на 6 см выше земли (−0.09 над −0.15),
		#   а камера в 110+ м — точности глубины не хватало, земля и асфальт «дрались» за пиксели (z-fighting).
		#   Теперь асфальт на 15 см выше земли, разметка — ещё на 3 см выше асфальта. Плюс асфальт ChatGPT.
		lane.position = Vector3(0, 0.0, z0 + side * 5.5)
		lane.material_override = Maps._tex("t3_asphalt_old", 6.0, Color(0.6, 0.59, 0.57))
		add_child(lane)
		for k in 160:                                    # прерывистая разметка
			_box(Vector3(3.0, 0.02, 0.15), Vector3(-400.0 + k * 5.0, 0.03, z0 + side * 5.5), Color(0.85, 0.83, 0.75), self)
	for k in 200:
		if rng.randf() < 0.85:
			Maps._add_barrier(self, Vector3(-400.0 + k * 4.0, 0, z0), 0.0)
	# ПРОБКА: машины стоят тесно, носом в одну сторону на каждой полосе; часть с открытыми дверями и
	#   багажниками, вещи вывалены рядом (мародёры), некоторые сгорели, пара перевёрнута.
	var x := -380.0
	while x < 380.0:
		for side in [-1.0, 1.0]:
			if rng.randf() < 0.25:
				continue
			var p := Vector3(x + rng.randf_range(-1.5, 1.5), 0, z0 + side * rng.randf_range(3.0, 8.0))
			if Settings.graphics == "low":   # ИЗМЕНЕНО 25.12, 18:00: на «Низкой» шоссе пустое — это десятки моделей вдали
				continue
			var car := _wreck(p, side, rng)
		x += rng.randf_range(5.5, 9.0)
	# ИЗМЕНЕНО 25.12, 01:45 (Никита: «на хайвее нет разбитых машин, открытых багажников, рюкзаков, вещей; нарисовать
	#   зомби, которые стоят или ходят»): зомби больше (3 → 8, в видимой части), а на асфальте — пятна ChatGPT:
	#   разбросанный мусор, стекло, масло, кровавые следы (MultiMesh — по одной отрисовке на вид пятна).
	for k in 8:
		_spawn_wanderer(Rect2(-90.0 + k * 22.0, z0 - 7.0, 14.0, 14.0), k + 30)
	var hrng := RandomNumberGenerator.new()
	hrng.seed = 7711
	for spec in [["decals/debris_paper", 18, 2.0, 3.5], ["decals/glass_shards", 14, 1.0, 1.8], ["decals/oil_stain", 10, 1.6, 2.8],
			["decals/blood_drag", 5, 2.0, 3.0], ["decals/blood_pool", 4, 1.6, 2.4]]:
		_scatter_decals(spec[0], spec[1], spec[2], spec[3], Rect2(-120.0, z0 - 9.5, 240.0, 19.0), hrng)


# ИЗМЕНЕНО 25.12, 01:45: пятна на асфальте хайвея одним MultiMesh на каждую картинку (как в бою, maps.gd → _ground_detail)
func _scatter_decals(file: String, count: int, smin: float, smax: float, area: Rect2, rng: RandomNumberGenerator) -> void:
	var path := "res://assets/textures/%s.png" % file
	if not ResourceLoader.exists(path):
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(path)
	var dim := 0.9 if file.contains("blood") else 0.7
	mat.albedo_color = Color(dim, dim, dim, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.instance_count = count
	for i in count:
		var sz := rng.randf_range(smin, smax)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sz, 1, sz))
		mm.set_instance_transform(i, Transform3D(b, Vector3(rng.randf_range(area.position.x, area.end.x), 0.06, rng.randf_range(area.position.y, area.end.y))))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _wreck(p: Vector3, side: float, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = p
	root.rotation.y = (PI / 2.0 if side > 0 else -PI / 2.0) + rng.randf_range(-0.35, 0.35)
	var crashed := rng.randf() < 0.22                      # ИЗМЕНЕНО 25.12, 01:45: разбитые — развёрнуты поперёк, капот смят
	if crashed:
		root.rotation.y += rng.randf_range(0.6, 1.2) * (1.0 if rng.randf() < 0.5 else -1.0)
		root.rotation.z = rng.randf_range(-0.06, 0.06)
	add_child(root)
	var burned := rng.randf() < 0.18
	var paint := Maps._mat(Color(0.1, 0.09, 0.08) if burned else Maps.CAR_COLORS[rng.randi() % Maps.CAR_COLORS.size()], 0.7)
	var glass := Maps._mat(Color(0.06, 0.08, 0.1), 0.2)
	_box(Vector3(1.8, 0.6, 4.2), Vector3(0, 0.6, 0), Color.WHITE, root).material_override = paint
	_box(Vector3(1.6, 0.55, 2.0), Vector3(0, 1.17, -0.2), Color.WHITE, root).material_override = paint
	_box(Vector3(1.62, 0.4, 1.9), Vector3(0, 1.18, -0.2), Color.WHITE, root).material_override = glass
	for wx in [-0.85, 0.85]:
		for wz in [-1.3, 1.3]:
			if burned and rng.randf() < 0.5:
				continue                                  # колёса сгорели / сняты
			_box(Vector3(0.25, 0.6, 0.6), Vector3(wx, 0.3, wz), Color(0.07, 0.07, 0.07), root)
	# мародёры: открытая дверь, багажник, капот, вещи на асфальте
	if not burned and rng.randf() < 0.6:
		var door := _box(Vector3(0.06, 0.6, 1.0), Vector3(0.9 + 0.35, 0.75, 0.2 + 0.35), Color.WHITE, root)
		door.material_override = paint
		door.rotation.y = 0.9
	if rng.randf() < 0.45:
		var trunk := _box(Vector3(1.6, 0.06, 0.8), Vector3(0, 1.25, -2.2), Color.WHITE, root)
		trunk.material_override = paint
		trunk.rotation.x = -1.0
		for k in rng.randi_range(1, 3):                   # чемоданы, сумки
			_box(Vector3(0.6, 0.3, 0.45), Vector3(rng.randf_range(-1.5, 1.5), 0.15, -3.0 - rng.randf() * 1.2), [Color(0.3, 0.2, 0.15), Color(0.2, 0.22, 0.3), Color(0.45, 0.3, 0.15)][rng.randi() % 3], root).rotation.y = rng.randf() * TAU   # 3 цвета — склеиваются в 3 меша
	if crashed:
		# смятый капот: передняя часть короче и задрана вверх, рядом обломки бампера
		var hood := _box(Vector3(1.7, 0.12, 0.9), Vector3(0, 1.0, 1.95), Color.WHITE, root)
		hood.material_override = paint
		hood.rotation.x = 0.55
		_box(Vector3(1.4, 0.15, 0.25), Vector3(rng.randf_range(-0.5, 0.5), 0.08, 2.9), Color(0.15, 0.15, 0.15), root).rotation.y = rng.randf_range(-0.6, 0.6)
	# ИЗМЕНЕНО 25.12, 01:45: рюкзаки и сумки у машин (мародёры бросили) — маленькие коробки разных цветов
	if rng.randf() < 0.4:
		for k in rng.randi_range(1, 2):
			var bag := _box(Vector3(0.35, 0.45, 0.22), Vector3(rng.randf_range(-1.6, 1.6), 0.22, rng.randf_range(-2.5, 2.5)),
				[Color(0.25, 0.3, 0.2), Color(0.12, 0.15, 0.3), Color(0.45, 0.12, 0.1)][rng.randi() % 3], root)
			bag.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-1.4, 1.4) if rng.randf() < 0.5 else 0.0)
	if rng.randf() < 0.05:
		root.rotation.z = PI
		root.position.y = 1.7
	return root


# --- БРОДЯЧИЕ ЗОМБИ ---------------------------------------------
# Каждый ходит внутри своего прямоугольника: идёт к случайной точке, дошёл — выбирает новую.
# Скелетная анимация — самое дорогое, поэтому на «Низкой» графике их втрое меньше.
const WANDER_MODELS := ["res://assets/models/zombies/zm_parasite.glb", "res://assets/models/zombies/zm_skeleton.glb", "res://assets/models/zombies/zm_survivor.glb"]

func _spawn_wanderer(area: Rect2, k: int) -> void:
	# ИЗМЕНЕНО 25.12, 18:00: на «Низкой» бродячие зомби выключены совсем (было: каждый третий) — см. Settings.extra
	var body: Node3D = load(WANDER_MODELS[k % 3]).instantiate()
	body.rotation.y = PI                            # модели Mixamo смотрят назад
	var root := Node3D.new()
	root.scale = Vector3.ONE * _rng.randf_range(0.8, 0.95)
	root.add_child(body)
	add_child(root)
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# ИЗМЕНЕНО 24.12, 18:55: пятно-тень под бродячим зомби (настоящая тень от скелетной модели — дорого)
	root.add_child(preload("res://scripts/td/blob_shadow.gd").make(Vector2(1.0, 1.0), 0.45))
	var anim := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim:
		var walk := "walk" if anim.has_animation("walk") else anim.get_animation_list()[0]
		var a := anim.get_animation(walk)
		a.loop_mode = Animation.LOOP_LINEAR
		for t in a.get_track_count():                # бёдра на месте — без «рывка назад» в конце шага
			if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with("Hips"):
				var first: Vector3 = a.track_get_key_value(t, 0)
				for key in a.track_get_key_count(t):
					var v: Vector3 = a.track_get_key_value(t, key)
					a.track_set_key_value(t, key, Vector3(first.x, v.y, first.z))
		anim.play(walk)
		anim.speed_scale = _rng.randf_range(0.5, 0.7)
		anim.seek(_rng.randf() * 2.0, true)
	var start := Vector3(area.position.x + _rng.randf() * area.size.x, 0, area.position.y + _rng.randf() * area.size.y)
	root.position = start
	Settings.extra(root)
	_wanderers.append({"node": root, "area": area, "target": start, "speed": _rng.randf_range(0.35, 0.55) * 0.8})


func _update_wanderers(delta: float) -> void:
	for w in _wanderers:
		var node: Node3D = w.node
		if not node.visible:             # ИЗМЕНЕНО 25.12, 18:00: выключен на «Низкой» — не считать
			continue
		var to: Vector3 = w.target - node.position
		to.y = 0.0
		if to.length() < 0.4:
			var a: Rect2 = w.area
			w.target = Vector3(a.position.x + _rng.randf() * a.size.x, 0, a.position.y + _rng.randf() * a.size.y)
			continue
		var dir := to.normalized()
		node.position += dir * w.speed * delta
		node.rotation.y = lerp_angle(node.rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 2.0))
