# obstacles.gd — ИЗМЕНЕНО 24.12.2026, 04:30 (новый файл): СЛУЧАЙНЫЕ ПРЕПЯТСТВИЯ НА ПОЛЕ БОЯ.
#
# Никита: «рандомные препятствия в бою: широкие, лёгкие (можно перепрыгнуть) и такие, которые
#   перепрыгнуть нельзя — их обходят».
# Каждый бой на полосе, по которой идут зомби, ставим 4–6 предметов:
#   НИЗКИЕ (low = true)  — бетонный блок-«джерси», мешки с песком, покрышки: обычные зомби ПЕРЕПРЫГИВАЮТ,
#                           громилы, бронированные и ползуны — ОБХОДЯТ (не умеют прыгать);
#   ВЫСОКИЕ (low = false) — разбитая машина, морской контейнер, бетонные кубы: все ОБХОДЯТ.
# Препятствие = прямоугольник на земле: центр, половины размеров (half.x поперёк, half.y вдоль) и поворот.
# Зомби проверяют их в enemy.gd (_obstacle_steer / _obstacle_push) — список лежит здесь, в LIST.
extends RefCounted

const Maps = preload("res://scripts/td/maps.gd")
const MT = preload("res://scripts/castle/model_tex.gd")
const BlobShadow = preload("res://scripts/td/blob_shadow.gd")

static var LIST: Array = []      # [{pos: Vector3, half: Vector2, rot: float, low: bool}]

const KINDS := [
	# имя, вес (как часто), низкое?
	["jersey", 3, true], ["sandbags", 3, true], ["tires", 2, true],
	["car", 3, false], ["container", 1, false], ["cubes", 2, false],
]


static func build(game: Node3D, rng: RandomNumberGenerator) -> void:
	LIST.clear()
	var count := rng.randi_range(4, 6)
	var tries := 0
	while LIST.size() < count and tries < 60:
		tries += 1
		var pos := Vector3(rng.randf_range(-6.5, 6.5), 0, rng.randf_range(-25.0, -9.0))
		var ok := true
		for o in LIST:
			if (o.pos as Vector3).distance_to(pos) < 6.0:   # между препятствиями — проход
				ok = false
				break
		if not ok:
			continue
		var kind := _pick(rng)
		var rot := rng.randf_range(-0.5, 0.5)
		var half := Vector2.ONE
		match kind:
			"jersey":
				half = Vector2(2.0, 0.4)
				for k in 2:                              # два блока подряд поперёк дороги
					Maps._add_barrier(game, pos + Vector3(cos(rot) * (k * 2.0 - 1.0), 0, -sin(rot) * (k * 2.0 - 1.0)), rot)
			"sandbags":
				half = Vector2(1.6, 0.45)
				_sandbags(game, pos, rot)
			"tires":
				half = Vector2(1.1, 0.8)
				_tires(game, pos, rng)
			"car":
				half = Vector2(1.1, 2.3)                 # машина стоит вдоль дороги (длина — по Z)
				Maps._add_car(game, pos, rng, false)
				rot = 0.0                                # _add_car поворачивает сам почти вдоль дороги
			"container":
				half = Vector2(3.1, 1.25)                # лежит поперёк дороги — большой крюк для обхода
				_container(game, pos, rot)
			"cubes":
				half = Vector2(1.6, 0.9)
				_cubes(game, pos, rot)
		var blob := BlobShadow.make(Vector2(half.x * 2.6, half.y * 2.6), 0.45)
		blob.position = pos + Vector3(0, 0.02, 0)
		blob.rotation.y = rot
		game.add_child(blob)
		LIST.append({"pos": pos, "half": half, "rot": rot, "low": kind in ["jersey", "sandbags", "tires"]})


static func _pick(rng: RandomNumberGenerator) -> String:
	var total := 0
	for k in KINDS:
		total += k[1]
	var r := rng.randi_range(1, total)
	for k in KINDS:
		r -= k[1]
		if r <= 0:
			return k[0]
	return "jersey"


# --- Внешний вид (простые коробки с текстурами аванпоста) ---
static func _sandbags(game: Node3D, pos: Vector3, rot: float) -> void:
	var mat := MT._material("Sandbag")
	for row in 2:
		for k in 5:
			var x := -1.3 + k * 0.62 + (0.3 if row == 1 else 0.0)
			if row == 1 and k == 4:
				continue
			var off := Vector3(cos(rot) * x, 0.16 + row * 0.28, -sin(rot) * x)
			Maps._box(game, Vector3(0.6, 0.3, 0.42), pos + off, mat, rot)


static func _tires(game: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var rubber := Maps._mat(Color(0.12, 0.12, 0.12), 0.9)
	for k in 5:
		var t := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.22
		torus.outer_radius = 0.42
		t.mesh = torus
		t.material_override = rubber
		t.position = pos + Vector3(rng.randf_range(-0.8, 0.8), 0.1 + (k / 3) * 0.2, rng.randf_range(-0.5, 0.5))
		game.add_child(t)


static func _container(game: Node3D, pos: Vector3, rot: float) -> void:
	Maps._box(game, Vector3(6.0, 2.5, 2.4), pos + Vector3(0, 1.25, 0), MT._material("Container"), rot)
	Maps._box(game, Vector3(6.05, 0.12, 2.45), pos + Vector3(0, 2.5, 0), MT._material("OliveDark"), rot)


static func _cubes(game: Node3D, pos: Vector3, rot: float) -> void:
	var mat := MT._material("Concrete")
	for k in 2:
		var x := -0.8 + k * 1.6
		Maps._box(game, Vector3(1.3, 1.3, 1.3), pos + Vector3(cos(rot) * x, 0.65, -sin(rot) * x), mat, rot + k * 0.3)


# --- Геометрия: точка в «своих» координатах препятствия ---
# Поворот на −rot переводит мировую точку в систему, где препятствие стоит ровно (оси x и z).
static func to_local(o: Dictionary, p: Vector3) -> Vector2:
	var d := Vector2(p.x - o.pos.x, p.z - o.pos.z)
	return d.rotated(o.rot)          # rot — поворот вокруг Y; для XZ это вращение на +rot (ось Y «вниз» в 2D)


static func to_world_dir(o: Dictionary, v: Vector2) -> Vector2:
	return v.rotated(-o.rot)
