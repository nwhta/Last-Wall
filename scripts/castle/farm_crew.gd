# farm_crew.gd — ИЗМЕНЕНО 27.12.2026, 16:50 (новый файл; рекомендация 1, Никита утвердил):
# РАБОТНИКИ ФЕРМЫ. Каждые 10 минут из теплицы выходит смена из 3 человек, полторы минуты ходит между грядками,
#   наклоняется и «работает» у кочанов, потом уходит обратно в теплицу и исчезает.
#   Зачем: ферма за стеной должна выглядеть ЖИВОЙ — тогда игроку не всё равно, что её могут потоптать.
#   Первая смена выходит через 4 секунды после открытия базы, чтобы её сразу было видно.
#
# Как устроен работник (словарь в _crew):
#   node  — модель (PeopleModels "worker", ящик в руках спрятан)
#   legs  — ноги, качаем при ходьбе
#   goal  — куда идёт сейчас; wait — сколько ещё секунд работает на месте; home — пора возвращаться
extends Node3D

const SHIFT_EVERY := 600.0          # раз в 10 минут
const SHIFT_LEN := 90.0             # смена длится полторы минуты
const CREW := 3
const WALK := 1.0                   # м/с — медленно, по-деревенски
# ИЗМЕНЕНО 27.12.2026, 17:45: ферма теперь из картинок ChatGPT (сплошная «коробка» 9 × 12.6 м с забором).
#   Внутрь коробки человека не поставить — он провалится в картинку. Поэтому работники выходят из ворот
#   (середина переднего края) и работают ВДОЛЬ ЗАБОРА снаружи: полют, носят, чинят.
var half := Vector2(4.5, 6.3)       # половина ширины и глубины фермы (ставит castle по размеру листа)
var rows := 4                       # (для старой фермы из кода — не используется)
var _timer := SHIFT_EVERY - 4.0     # первая смена — почти сразу
var _shift_left := 0.0
var _crew: Array = []


func _process(delta: float) -> void:
	_timer += delta
	if _timer >= SHIFT_EVERY and _crew.is_empty():
		_timer = 0.0
		_start_shift()
	if _shift_left > 0.0:
		_shift_left -= delta
		if _shift_left <= 0.0:
			Profile.crew_find()                  # ИЗМЕНЕНО 27.12.2026: 10 % смен что-то находят (Profile, событие 3)
			for w in _crew:
				w.home = true                    # смена кончилась — все идут к воротам (t = 0)
				w.goal = 0.0
				w.wait = 0.0
	for w in _crew.duplicate():
		_update(w, delta)


# Выпустить смену: работники появляются в двери теплицы и сразу идут к случайной грядке
func _start_shift() -> void:
	_shift_left = SHIFT_LEN
	for i in CREW:
		var p: Dictionary = PeopleModels.make("worker")
		var node: Node3D = p.node
		if p.box:
			p.box.visible = false                # на ферме руки свободны
		node.scale = Vector3.ONE * 0.95
		var t0 := randf_range(-0.4, 0.4)            # появляются у ворот (t ≈ 0)
		node.position = _ring_point(t0)
		add_child(node)
		_crew.append({"node": node, "legs": p.legs, "t": t0, "goal": _row_spot(), "wait": 0.0, "home": false,
			"phase": randf() * TAU})


# ИЗМЕНЕНО 27.12.2026, 17:50: ХОДЬБА ПО КОЛЬЦУ ВОКРУГ ЗАБОРА. Идти напрямик нельзя — путь прошёл бы сквозь ферму.
#   Поэтому место работника — одно число t: сколько метров пройдено по периметру (обходим против часовой,
#   начиная с середины переднего края, где ворота). Цель — тоже t. Шагаем по кольцу в ту сторону, где ближе.
const OUT := 0.9                     # на сколько метров от забора идёт тропинка


func _ring_len() -> float:
	return 4.0 * (half.x + OUT) + 4.0 * (half.y + OUT)


# Точка на кольце по пройденному пути t (0 — ворота посередине переднего края)
func _ring_point(t: float) -> Vector3:
	var a := half.x + OUT
	var b := half.y + OUT
	t = fposmod(t, _ring_len())
	var legs := [a, 2.0 * b, 2.0 * a, 2.0 * b, a]   # перед (половина), правый бок, зад, левый бок, перед (вторая половина)
	var corners := [Vector3(0, 0, -b), Vector3(a, 0, -b), Vector3(a, 0, b), Vector3(-a, 0, b), Vector3(-a, 0, -b), Vector3(0, 0, -b)]
	for i in legs.size():
		if t <= legs[i]:
			return corners[i].lerp(corners[i + 1], t / legs[i])
		t -= legs[i]
	return corners[0]


func _row_spot() -> float:
	return randf() * _ring_len()


# Один кадр жизни работника: идёт по кольцу к цели → работает (наклон, покачивание) → следующее место
func _update(w: Dictionary, delta: float) -> void:
	var node: Node3D = w.node
	w.phase += delta * 6.0
	if w.wait > 0.0:                             # РАБОТАЕТ: наклонился к забору и чуть качается
		w.wait -= delta
		node.rotation.x = lerpf(node.rotation.x, -0.55 + sin(w.phase * 0.7) * 0.12, delta * 6.0)
		for leg in w.legs:
			leg.rotation.x = lerpf(leg.rotation.x, 0.0, delta * 8.0)
		if w.wait <= 0.0:
			w.goal = _row_spot()
		return
	node.rotation.x = lerpf(node.rotation.x, 0.0, delta * 6.0)     # выпрямился
	var L := _ring_len()
	var diff := fposmod(w.goal - w.t + L / 2.0, L) - L / 2.0       # куда ближе: + против часовой, − по часовой
	if absf(diff) < 0.1:                          # ДОШЁЛ
		if w.home:                                # до ворот — смена кончилась: уходит в теплицу
			_crew.erase(w)
			node.queue_free()
			return
		w.wait = randf_range(4.0, 8.0)
		node.rotation.y = _face_fence(w.t)
		return
	var step := signf(diff) * minf(WALK * delta, absf(diff))
	var before := _ring_point(w.t)
	w.t += step
	node.position = _ring_point(w.t)
	var to := node.position - before
	if to.length() > 0.0001:
		node.rotation.y = lerp_angle(node.rotation.y, atan2(-to.x, -to.z), delta * 8.0)   # модель смотрит в −Z
	var swing := sin(w.phase) * 0.5               # ноги шагают в такт
	if w.legs.size() == 2:
		w.legs[0].rotation.x = swing
		w.legs[1].rotation.x = -swing


# Повернуться лицом к ферме (к ближайшей точке забора) — работать «в сторону грядок»
func _face_fence(t: float) -> float:
	var p := _ring_point(t)
	var inward := Vector3(-p.x, 0, -p.z)
	if absf(p.x) > half.x:                       # на боку — смотреть строго вбок
		inward = Vector3(-signf(p.x), 0, 0)
	elif absf(p.z) > half.y:
		inward = Vector3(0, 0, -signf(p.z))
	return atan2(-inward.x, -inward.z)
