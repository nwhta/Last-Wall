# squad.gd — ИЗМЕНЕНО 26.12.2026, 00:50 (новый файл): ОТРЯД ГЕРОЕВ В БОЮ.
#
# Что здесь: 1) расставляет героев на стене; 2) рисует справа кнопки суперударов; 3) выполняет суперудары;
#   4) следит за тем, что живёт само по себе: мины Джо, облака Дока, дрон Рокси.
# Почему не в game.gd: там уже 2300 строк. game.gd только создаёт отряд и сообщает ему об убийствах.
extends Node3D

const Survivors = preload("res://scripts/td/survivors.gd")
const SurvivorScript = preload("res://scripts/td/survivor.gd")
const Effects = preload("res://scripts/td/effects.gd")
const RoundButton = preload("res://scripts/ui/round_button.gd")

const SLOT_X: Array[float] = [-4.5, 4.5, 1.5]   # места между турелями (турели стоят на −6, −3, 0, 3, 6)
const SARGE_REACH := 3.6                         # до скольких метров Сарж подбадривает турели
const KILL_CHARGE := 0.015                       # каждый убитый зомби: +1.5 % заряда всем
const MINE_RADIUS := 2.4
const MAX_MINES := 6

var game: Node3D
var units: Array = []                 # герои на стене (survivor.gd)
var _buttons := {}                    # герой → его кнопка
var _mines: Array = []                # {node, pos, damage}
var _clouds: Array = []               # {pos, left, tick, dps, radius}
var _drones: Array = []               # {node, left, cd, damage}
var _time := 0.0


# Поставить отряд. ui — слой интерфейса боя, туда кладём кнопки.
func setup(g: Node3D, ui: CanvasLayer) -> void:
	game = g
	var ids: Array = Profile.active_squad()
	for i in ids.size():
		var u = SurvivorScript.new()
		u.id = ids[i]
		u.level = Profile.hero_level(ids[i])
		u.game = game
		u.squad = self
		game.add_child(u)
		var x := SLOT_X[i]
		# чуть ближе к камере, чем турели: иначе турель закрывала бы героя
		u.position = Vector3(x, game.WALL_TOP, game._arc_z(x, game.ARC_R) + 0.55)
		units.append(u)
		var b := RoundButton.new()
		b.icon_tex = load("res://assets/ui/heroes/ult_%s.png" % u.id)
		b.set_anchors_preset(Control.PRESET_CENTER_RIGHT)        # от середины правого края: на любом экране под большим пальцем
		b.position = Vector2(-112, 20 + i * 108)
		b.pressed.connect(use_ult.bind(u))
		ui.add_child(b)
		_buttons[u] = b


# Прибавка к скорострельности для этой турели: Сарж рядом → +10 % и больше. Зовёт game.gd.
func tower_bonus(tower_x: float) -> float:
	for u in units:
		if u.id == "sarge" and absf(u.position.x - tower_x) <= SARGE_REACH:
			return 1.0 + Survivors.extra("sarge", u.level) / 100.0
	return 1.0


func on_kill() -> void:
	for u in units:
		u.charge = minf(u.charge + KILL_CHARGE, 1.0)


func _physics_process(delta: float) -> void:
	_time += delta
	for u in _buttons:
		_buttons[u].fill = u.charge
	if game.game_over:
		return
	_tick_mines()
	_tick_clouds(delta)
	_tick_drones(delta)


# ===============================================================
# СУПЕРУДАРЫ
# ===============================================================
# Нажали кнопку. Не заряжено или бить некого — ничего не тратим (как и с авиаударом вертолёта).
func use_ult(u) -> bool:
	var enemies := get_tree().get_nodes_in_group("enemies")
	if u.charge < 1.0 or game.game_over or enemies.is_empty():
		return false
	u.charge = 0.0
	var dmg := Survivors.ult_damage(u.id, u.level)
	game._show_message(tr("ULT_NAME_" + u.id), 1.2)
	match u.id:
		"sarge": _barrage(u, dmg)
		"hawk": _pierce(u, dmg, enemies)
		"roxy": _launch_drone(u, dmg)
		"bigjoe": _bombs(dmg, enemies)
		"doc": _cloud(dmg, enemies)
		"rex": _bark(u, dmg, enemies)
	return true


# САРЖ «Шквал»: 5 секунд пуль по случайным зомби по всей дороге
func _barrage(u, dmg: float) -> void:
	for k in 60:
		get_tree().create_timer(k * 0.083, false).timeout.connect(func():
			var pool := get_tree().get_nodes_in_group("enemies")
			if not pool.is_empty() and not game.game_over:
				u.shoot(pool.pick_random(), dmg, Color(1.0, 0.6, 0.2)))


# ХОУК: один выстрел насквозь. Пробуем направление на каждого зомби и берём то, где на линии их больше всего.
# Расстояние от точки до линии: вектор до зомби умножаем «крестом» (cross) на направление — получаем, насколько он в стороне.
func _pierce(u, dmg: float, enemies: Array) -> void:
	var from := Vector2(u.position.x, u.position.z)
	var best_dir := Vector2.UP
	var best: Array = []
	for e in enemies:
		var dir := (Vector2(e.position.x, e.position.z) - from).normalized()
		var hit := enemies.filter(func(o):
			var v := Vector2(o.position.x, o.position.z) - from
			return v.dot(dir) > 0.0 and absf(v.cross(dir)) < 1.3)
		if hit.size() > best.size():
			best = hit
			best_dir = dir
	var far := from + best_dir * 45.0
	Effects.play_sound("gauss")
	Effects.beam(game, u.hand(), Vector3(far.x, 1.0, far.y), Color(0.4, 0.8, 1.0), 0.35)
	game._shake_camera(0.2, 0.3)
	for e in best:
		e.take_damage(dmg, "hero")


# РОКСИ: дрон-турель кружит над дорогой 15 секунд
func _launch_drone(u, dmg: float) -> void:
	var s := _sprite("drone", 1.7)
	s.position = u.hand()
	_drones.append({"node": s, "left": 15.0, "cd": 0.5, "damage": dmg})


func _tick_drones(delta: float) -> void:
	for d in _drones.duplicate():
		d.left -= delta
		var s: Sprite3D = d.node
		# летает «восьмёркой»: по X — медленный синус, по Z — вдвое быстрее; lerp сглаживает взлёт
		var goal := Vector3(sin(_time * 0.9) * 5.0, 5.5 + sin(_time * 3.0) * 0.2, -4.0 + sin(_time * 1.8) * 1.5)
		s.position = s.position.lerp(goal, minf(delta * 2.5, 1.0))
		d.cd -= delta
		if d.cd <= 0.0:
			d.cd = 0.18
			var t := _nearest(s.position, 22.0)
			if t:
				Effects.play_sound("gatling")
				var shot = Effects.tracer(game, s.position, t, d.damage, Color(1.0, 0.65, 0.25), 34.0, 0.05, 0.6)
				shot.source = "hero"
		if d.left <= 0.0:
			Effects.puff(game, s.position, Vector3.UP, Color(0.5, 0.5, 0.5), 5, 0.25, 0.7)
			s.queue_free()
			_drones.erase(d)


# БОЛЬШОЙ ДЖО: бомбы вдоль дороги — начинаются от самого дальнего зомби и идут к стене
func _bombs(dmg: float, enemies: Array) -> void:
	var far := 0.0
	for e in enemies:
		far = minf(far, e.position.z)
	Effects.play_sound("whistle")
	for k in 9:
		var z := lerpf(far, 0.5, k / 8.0)
		get_tree().create_timer(0.5 + k * 0.13, false).timeout.connect(func():
			if not game.game_over:
				blast(Vector3(sin(k * 2.4) * 2.6, 0, z), 3.4, dmg))
	game._shake_camera(0.35, 1.6)


# ДОК: ядовитое облако 8 секунд там, где зомби гуще всего
func _cloud(dps: float, enemies: Array) -> void:
	var best: Vector3 = enemies[0].position
	var most := 0
	for e in enemies:
		var n := enemies.filter(func(o): return o.position.distance_to(e.position) < 4.5).size()
		if n > most:
			most = n
			best = e.position
	Effects.play_sound("hiss")
	_clouds.append({"pos": Vector3(best.x, 0, best.z), "left": 8.0, "tick": 0.0, "dps": dps, "radius": 4.8})


func _tick_clouds(delta: float) -> void:
	for c in _clouds.duplicate():
		c.left -= delta
		c.tick -= delta
		if c.tick <= 0.0:                        # раз в полсекунды: и клубы, и урон — каждый кадр было бы дорого
			c.tick = 0.5
			for k in 3:
				var off: Vector3 = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * c.radius * 0.6
				Effects.puff(game, c.pos + off + Vector3(0, 0.5, 0), Vector3.UP, Color(0.45, 0.95, 0.2), 4, 0.9, 1.5)
			for e in get_tree().get_nodes_in_group("enemies"):
				if not e.flying and _flat(e.position, c.pos) < c.radius:
					e.sticky_t = maxf(e.sticky_t, 0.8)      # замедление, как в липком напалме
					e.take_damage(c.dps * 0.5, "hero")
		if c.left <= 0.0:
			_clouds.erase(c)


# РЕКС: лай — все зомби замирают
func _bark(u, dmg: float, enemies: Array) -> void:
	Effects.play_sound("big_hit")
	Effects.splash(game, u.position, 3.0)
	for e in enemies:
		e.stun(2.5 + 0.1 * (u.level - 1))
		e.take_damage(dmg, "hero")


# ===============================================================
# МИНЫ, СКЛЯНКИ, ВЗРЫВ
# ===============================================================
func throw_mine(from: Vector3, to: Vector3, dmg: float) -> void:
	var s := _sprite("mine", 0.8)
	_lob(s, from, Vector3(to.x, 0.15, to.z), 0.6, func():
		if _mines.size() >= MAX_MINES:           # старая мина уступает место новой — на дороге не больше шести
			_mines.pop_front().node.queue_free()
		_mines.append({"node": s, "pos": s.position, "damage": dmg}))


# Мина ждёт, пока кто-то наступит (ближе 1 м)
func _tick_mines() -> void:
	if _mines.is_empty():
		return
	var enemies := get_tree().get_nodes_in_group("enemies")
	for m in _mines.duplicate():
		for e in enemies:
			if not e.flying and _flat(e.position, m.pos) < 1.0:
				m.node.queue_free()
				_mines.erase(m)
				blast(m.pos, MINE_RADIUS, m.damage)
				break


func throw_flask(from: Vector3, to: Vector3, dmg: float, slow: float) -> void:
	var s := _sprite("flask", 0.7)
	_lob(s, from, Vector3(to.x, 0.1, to.z), 0.55, func():
		Effects.play_sound("hit")
		Effects.acid_splash(game, s.position)
		for e in get_tree().get_nodes_in_group("enemies"):
			if not e.flying and _flat(e.position, s.position) < 2.3:
				e.sticky_t = maxf(e.sticky_t, slow)
				e.take_damage(dmg, "hero")
		s.queue_free())


# Бросок по дуге: по прямой — lerp, высота — парабола 4·h·k·(1−k); в конце зовём done
func _lob(s: Sprite3D, from: Vector3, to: Vector3, time: float, done: Callable) -> void:
	var tw := s.create_tween()
	tw.tween_method(func(k: float): s.position = from.lerp(to, k) + Vector3(0, 4.0 * 2.5 * k * (1.0 - k), 0), 0.0, 1.0, time)
	tw.tween_callback(done)


func blast(pos: Vector3, radius: float, dmg: float) -> void:
	Effects.play_sound("explosion")
	Effects.splash(game, pos + Vector3(0, 0.3, 0), radius)
	game._battle_decal("crater", pos, 1.8)
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.flying and _flat(e.position, pos) < radius:
			e.take_damage(dmg, "hero")


# ===============================================================
# МЕЛОЧИ
# ===============================================================
# Картинка в мире, лицом к камере, шириной width метров
func _sprite(tex_name: String, width: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = load("res://assets/textures/heroes/%s.png" % tex_name)
	s.pixel_size = width / s.texture.get_width()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(s)
	return s


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _nearest(from: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	var best_d := reach
	for e in get_tree().get_nodes_in_group("enemies"):
		var d := _flat(e.position, from)
		if d < best_d:
			best = e
			best_d = d
	return best
