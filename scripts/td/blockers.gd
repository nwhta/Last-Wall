# blockers.gd — ИЗМЕНЕНО 24.12.2026, 20:00 (новый файл; Никита: «зомби проходят сквозь объекты — так нельзя,
#   у них должна быть физика; и дома тоже, откуда они выходят»).
#
# ПРЕПЯТСТВИЯ НА ПОЛЕ БОЯ — простая «физика» без физического движка.
# Почему не RigidBody/CharacterBody: у нас до 40–60 зомби, а настоящая физика на телефоне дорогая.
# Здесь каждое препятствие — ПРЯМОУГОЛЬНИК на земле (вид сверху): центр, половины сторон и поворот.
#   Машина 1.8 × 4.2 м → half = (0.9, 2.1); дом 5 × 4.5 → half = (2.5, 2.25); бочка — маленький квадрат.
# Зомби каждый кадр делает две вещи (enemy.gd → _blockers_step):
#   1) ОБХОД: смотрит на LOOK метров вперёд — если путь упирается в препятствие, шагает вбок,
#      к ближнему краю препятствия (как человек обходит машину).
#   2) ВЫТАЛКИВАНИЕ: если всё же оказался внутри (толкнули соседи) — выталкиваем наружу
#      по самой короткой стороне. Это гарантия: «сквозь» пройти невозможно.
# Математика: переводим точку зомби в «систему координат прямоугольника» (поворачиваем на −rot
#   вокруг его центра) — там прямоугольник ровный, и проверка — просто |x| < half.x и |z| < half.y.
#
# DOORS — двери домов первого ряда: из них зомби ВЫХОДЯТ на поле (game.gd → _spawn_enemy),
#   поэтому больше никто не появляется внутри дома и не проходит сквозь стену.
extends RefCounted

static var LIST: Array = []      # [{c: Vector2 (x, z), half: Vector2, rot: float}]
static var DOORS: Array = []     # [Vector2 (x, z)] — точка сразу перед дверью, снаружи


static func clear() -> void:
	LIST.clear()
	DOORS.clear()


# Добавить прямоугольник. pos — центр (Vector3, берём x и z), size — полные размеры по X и Z, rot — поворот по Y.
static func add_rect(pos: Vector3, size: Vector2, rot: float) -> void:
	LIST.append({"c": Vector2(pos.x, pos.z), "half": size * 0.5, "rot": rot})


# Точка p (x, z) в «локальных» координатах прямоугольника b: поворот на −rot вокруг центра.
#   Node3D с rotation.y = a переводит локальный (x, z) в мировой (x·cos a + z·sin a, −x·sin a + z·cos a),
#   значит обратно: lx = dx·cos a − dz·sin a, lz = dx·sin a + dz·cos a.
static func _local(b: Dictionary, p: Vector2) -> Vector2:
	var d: Vector2 = p - b.c
	var ca := cos(b.rot)
	var sa := sin(b.rot)
	return Vector2(d.x * ca - d.y * sa, d.x * sa + d.y * ca)


static func _world_dir(b: Dictionary, l: Vector2) -> Vector2:
	var ca := cos(b.rot)
	var sa := sin(b.rot)
	return Vector2(l.x * ca + l.y * sa, -l.x * sa + l.y * ca)


# ВЫТАЛКИВАНИЕ: если точка p с радиусом r внутри какого-то прямоугольника — вернуть, куда её сдвинуть.
static func push_out(p: Vector2, r: float) -> Vector2:
	var shift := Vector2.ZERO
	for b in LIST:
		var l := _local(b, p + shift)
		var hx: float = b.half.x + r
		var hz: float = b.half.y + r
		if absf(l.x) >= hx or absf(l.y) >= hz:
			continue
		var px := hx - absf(l.x)          # насколько глубоко влезли по X
		var pz := hz - absf(l.y)          # и по Z
		var ld := Vector2(signf(l.x) * px, 0.0) if px < pz else Vector2(0.0, signf(l.y) * pz)
		if ld == Vector2.ZERO:
			ld = Vector2(px, 0.0)
		shift += _world_dir(b, ld)
	return shift


# ОБХОД: зомби в точке p (радиус r) идёт вдоль +Z (к стене). Если в пределах look метров впереди
#   препятствие перекрывает путь — вернуть сторону обхода: −1 (влево, −X) или +1 (вправо), иначе 0.
#   Сторону выбираем по тому, с какого края препятствия зомби ближе (меньше шагать вбок).
static func steer(p: Vector2, r: float, look: float, limit_x: float = 9.0) -> float:
	var best_d := 1e9
	var dir := 0.0
	for b in LIST:
		var c: Vector2 = b.c
		if c.y < p.y - 0.5 or c.y - p.y > look + b.half.length():
			continue                               # позади или слишком далеко впереди
		# проверяем несколько точек на пути вперёд: попадает ли хоть одна в «расширенный» прямоугольник
		for k in 4:
			var q := p + Vector2(0, look * (k + 1) / 4.0)
			var l := _local(b, q)
			if absf(l.x) < b.half.x + r and absf(l.y) < b.half.y + r:
				var dist := q.y - p.y
				if dist < best_d:
					best_d = dist
					# куда ближе выйти из-за препятствия: точка зомби относительно центра — по мировому X.
					#   Но если с той стороны край поля (limit_x) — обходим с другой, иначе упрёмся.
					var ext: float = maxf(b.half.x, b.half.y) + r
					dir = -1.0 if p.x < c.x else 1.0
					if dir > 0.0 and c.x + ext > limit_x:
						dir = -1.0
					elif dir < 0.0 and c.x - ext < -limit_x:
						dir = 1.0
				break
	return dir


# Выбрать точку выхода зомби: случайная дверь дома (если есть) или null.
#   limit_x — только двери в пределах поля (дома по краям за полем не годятся: зомби ходят в |x| ≤ 9).
static func random_door(limit_x: float = 8.5) -> Variant:
	var ok: Array = []
	for d in DOORS:
		if absf(d.x) <= limit_x:
			ok.append(d)
	if ok.is_empty():
		return null
	return ok[randi() % ok.size()]
