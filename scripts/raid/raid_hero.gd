# raid_hero.gd — ИЗМЕНЕНО 26.12.2026, 15:08: ГЕРОЙ В ВЫЛАЗКЕ — любой из шести. Здоровье в сердцах, 36 навыков, у каждого героя своё
#   оружие и свой суперудар. Ты водишь его пальцем, он сам выбирает ближайшего видимого зомби и стреляет — и на бегу тоже.
extends Node3D

const Survivors = preload("res://scripts/td/survivors.gd")
const Effects = preload("res://scripts/td/effects.gd")
const Skills = preload("res://scripts/raid/raid_skills.gd")
const Rig = preload("res://scripts/raid/hero_rig.gd")
const RADIUS := 0.4
const SPEED := 5.0 * 0.7    # ИЗМЕНЕНО 27.12.2026, 01:20 (План 4, п.10): герой в вылазке ходит на 30% медленнее
const REACH := 11.0                 # дальше этого не стреляет
const SAFE := 1.0                   # после удара столько секунд нельзя ранить снова — иначе толпа сняла бы все сердца за миг

var raid: Node3D
var id := "sarge"                   # кто пошёл (выбирают во вкладке «Вылазки»)
var skills := {}                    # навык → сколько раз взят
var weapon := "rifle"
var velocity := Vector3.ZERO        # куда и как быстро бежит — по этому плевуны целятся с упреждением
var max_hp := 10                    # СЕРДЦА: один удар = минус одно
var hp := 10
var blue := 0                       # синие сердца «Бронежилета»: теряются первыми, не лечатся
var charge := 0.0                   # заряд суперудара, 0…1
var room_hurt := false              # ранили ли в этой комнате (навык «Перевязка»)
var _level := 1
var _ult_left := 0.0
var _damage := 8.0
var _rig: Node3D
var _cd := 0.5
var _shots := 0
var _safe := 0.0
var _burn := 0.0                    # сколько секунд набрал, стоя в луже
var _dash_t := 0.0                  # «Адреналин»: сколько ещё секунд бежит быстрее
var _drones: Array = []             # [Sprite3D, пауза до выстрела]
var _shield_cd := 0.0               # секунд до нового щита
var _bubble: MeshInstance3D         # сам щит-пузырь
var _mine_cd := 3.0
var _second_used := false
var _kills := 0                     # для «Вампира»
var _regen := 0.0
var _trail := 0.0
var _frost := 4.0
var _decoy := 6.0
var _saws: Array = []
var _saw_hit := {}                  # зомби → когда пила коснётся его снова
var _saw_a := 0.0
var _gren := 0.0


func _ready() -> void:
	_level = maxi(Profile.hero_level(id), 1)
	_damage = Survivors.damage(id, _level)
	max_hp = Survivors.HEARTS
	hp = max_hp
	weapon = Survivors.DATA[id].weapon
	if weapon == "bite":
		weapon = "dog_guns"        # ИЗМЕНЕНО 27.12.2026: Рекс в вылазке стреляет из пушек на спине (укус остался в коде, не используется)
	_rig = Rig.new()
	_rig.setup(id)
	add_child(_rig)
	var ring := MeshInstance3D.new()                         # голубое кольцо под ногами: в толпе сразу видно, где ты
	var torus := TorusMesh.new()
	torus.inner_radius = 0.6
	torus.outer_radius = 0.74
	torus.rings = 24
	ring.mesh = torus
	ring.material_override = Effects._glow_material(Color(0.35, 0.85, 1.0, 0.8))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.scale.y = 0.2
	ring.position.y = 0.05
	add_child(ring)
	_bubble = MeshInstance3D.new()                           # щит: полупрозрачный голубой пузырь (виден, только когда готов)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.2
	_bubble.mesh = ball
	_bubble.material_override = Effects._glow_material(Color(0.35, 0.75, 1.0, 0.07))
	_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bubble.position.y = 1.0
	_bubble.visible = false
	add_child(_bubble)


func has(skill: String) -> int:
	return skills.get(skill, 0)


# СИЛА НАВЫКА = число из raid_skills.gd × сколько раз взят. Например val("damage") = 25 × 2 = 50 (процентов)
func val(skill: String) -> float:
	return Skills.LIST[skill].v * has(skill)


func _physics_process(delta: float) -> void:
	if raid.over:
		_rig.tick(delta, 0.0, 0.0)
		return
	_safe -= delta
	_dash_t -= delta
	_burn = maxf(_burn - delta * 0.4, 0.0)
	# 1) ХОДЬБА. Джойстик даёт направление и силу: чуть сдвинул палец — идёт шагом
	var input: Vector2 = raid.move_input()
	var dir := Vector3(input.x, 0, input.y)
	velocity = Vector3.ZERO
	if dir.length() > 0.05:
		velocity = dir * SPEED * hunger_k() * Survivors.DATA[id].speed * (1.0 + val("speed") / 100.0) * (1.0 + val("dash") / 100.0 if _dash_t > 0.0 else 1.0)
		position = raid.room.push_out(position + velocity * delta, RADIUS)
	# 2) СТРЕЛЬБА
	# ИЗМЕНЕНО 26.12.2026, 22:45 (План 3, склад): в новом режиме стреляем ТОЛЬКО пока держишь кнопку (raid.manual_fire).
	#   Цель — ближайший зомби, которого видно в конусе взгляда; никого нет — пуля летит прямо, куда смотрит герой.
	#   Не стреляешь — герой смотрит туда, куда идёт (так он «осматривается»).
	var manual: bool = raid.manual_fire
	var target: Node3D = null
	if not manual:
		target = _nearest(position, reach())
	elif raid.fire_held:
		target = raid.aim_target(position, reach())
	var face := dir
	if target:
		face = target.position - position
	if face.length() > 0.05:
		_rig.rotation.y = lerp_angle(_rig.rotation.y, atan2(-face.x, -face.z), minf(delta * 14.0, 1.0))
	# куда бежит ОТНОСИТЕЛЬНО того, куда смотрит: вперёд (1), боком (0) или пятится (−1) — от этого зависит, как переставлять ноги
	var forward := Vector3(-sin(_rig.rotation.y), 0, -cos(_rig.rotation.y))
	_rig.tick(delta, velocity.length(), forward.dot(dir.normalized()) if dir.length() > 0.05 else 0.0)
	_rig.visible = _safe <= 0.0 or int(_safe * 14.0) % 2 == 0  # неуязвим — мигает, чтобы было видно
	_ult_left -= delta
	_cd -= delta
	if _cd <= 0.0 and target:
		_cd = Skills.WEAPONS[weapon].every / fire_rate()
		_fire((target.position - position).normalized())
	elif manual and _cd <= 0.0 and raid.fire_held:              # держит кнопку, а цели нет — стреляет прямо перед собой
		_cd = Skills.WEAPONS[weapon].every / fire_rate()
		_fire(forward)
	_tick_drones(delta)
	_tick_extras(delta)


# Во сколько раз быстрее обычного стреляет: «Скорострельность», «Ярость» (мало сердец), суперудар Саржа
# ИЗМЕНЕНО 27.12.2026, 16:45: голодный герой (не хватило пайка) бегает и стреляет медленнее — × HUNGRY_K (0.85)
func hunger_k() -> float:
	return Profile.HUNGRY_K if Profile.raid_hungry else 1.0


func fire_rate() -> float:
	var k := (1.0 + val("rate") / 100.0) * hunger_k()
	if has("rage") and hp <= 4:
		k *= 1.0 + val("rage") / 100.0
	return k * (2.5 if _ult_left > 0.0 and id == "sarge" else 1.0)


# Док и Рекс достают недалеко — подпускают ближе, а не бьют впустую
func reach() -> float:
	var w: Dictionary = Skills.WEAPONS[weapon]
	return minf(REACH if weapon != "sniper" else 14.0, w.speed * w.life + 0.6)


# Ближайший зомби, которого ВИДНО (не за ящиком)
func _nearest(from: Vector3, far: float) -> Node3D:
	var best: Node3D = null
	var best_d := far
	for z in raid.zombies:
		var d: float = z.position.distance_to(from) - z.body_r * 0.5
		if d < best_d and raid.room.sees(from, z.position):
			best = z
			best_d = d
	return best


# ВЫСТРЕЛ: сначала само оружие, потом добавки навыков (лишний ствол, в стороны, назад, граната)
func _fire(dir: Vector3) -> void:
	_shots += 1
	raid.noise(position, Skills.WEAPONS[weapon].get("loud", 13.0), 0.12 * Skills.WEAPONS[weapon].every)   # ИЗМЕНЕНО 26.12.2026, 22:45: выстрел слышно — зомби идут на звук
	_rig.kick()
	var w: Dictionary = Skills.WEAPONS[weapon]
	if weapon != "acid" or _shots % 5 == 0:                   # струя кислоты — 11 капель в секунду, звук на каждую был бы треском
		Effects.play_sound(w.sound)
	if weapon == "bite":
		_bite(dir)
	elif weapon == "dog_guns":
		# пушки по бокам спины: по очереди левая/правая (_shots чётный/нечётный). Урон на выстрел — треть силы Рекса:
		#   стреляет втрое чаще укуса (0.15 с против 0.48), итог в секунду примерно тот же, но издалека и без ударов по нему
		var gside := Vector3(-dir.z, 0, dir.x) * (0.2 if _shots % 2 == 0 else -0.2)
		var gm := position + Vector3(0, 0.62, 0) + dir * 0.55 + gside
		Effects.muzzle_flash(raid, gm, 0.09)
		_rig.gun_recoil(_shots % 2 == 0)
		for i in 1 + has("multishot"):
			raid.hero_shot(gm + dir * 0.1 * i, dir.rotated(Vector3.UP, randf_range(-w.spread, w.spread)), _roll_damage() * 0.34, weapon)
	else:
		var muzzle := position + Vector3(0, 0.86, 0) + dir * 0.7
		if weapon != "acid":
			Effects.muzzle_flash(raid, position + Vector3(0, 1.22, 0) + dir * 0.95, 0.12 if weapon != "sniper" else 0.2)
		var side := Vector3(-dir.z, 0, dir.x)
		var rows := 1 + has("multishot")
		for i in rows:
			var off := (i - (rows - 1) / 2.0) * 0.32
			raid.hero_shot(muzzle + side * off, dir.rotated(Vector3.UP, randf_range(-w.spread, w.spread)), _roll_damage(), weapon)
	var from := position + Vector3(0, 0.86, 0)
	var extra := weapon if weapon not in ["bite", "dog_guns"] else "rifle"      # у Рекса нет ружья: лишние «пули» — осколки из ошейника
	if has("side"):
		for s in [-1.0, 1.0]:
			raid.hero_shot(from, dir.rotated(Vector3.UP, s * 0.6), _roll_damage() * val("side") / 100.0, extra)
	if has("back"):
		raid.hero_shot(from, -dir, _roll_damage() * val("back") / 100.0, extra)
	if _ult_left > 0.0 and id == "sarge":                     # «Шквал»: ещё и во все стороны
		raid.hero_shot(from, Vector3.FORWARD.rotated(Vector3.UP, _shots * 0.7), _ult_damage(), "rifle")
	# граната — по ВРЕМЕНИ стрельбы, а не по числу пуль: иначе Рокси кидала бы их вчетверо чаще Хоук
	_gren += w.every / fire_rate()
	if has("grenade") and _gren >= (3.0 if has("grenade") == 1 else 1.7):
		_gren = 0.0
		raid.hero_shot(from + dir * 0.7, dir, 8.0 * _power() * (1.0 + val("damage") / 100.0), "grenade")


# УКУС РЕКСА: бросок вперёд на полметра и урон всем, кто ближе 2.3 м в секторе ±70° перед пастью. «Ещё ствол» добавляет по 35 % силы
func _bite(dir: Vector3) -> void:
	position = raid.room.push_out(position + dir * 0.35, RADIUS)
	var d := _roll_damage() * (1.0 + 0.35 * has("multishot"))
	for z in raid.zombies.duplicate():
		var to: Vector3 = z.position - position
		to.y = 0.0
		if to.length() < 2.3 + z.body_r * 0.5 and to.normalized().dot(dir) > 0.34:
			raid._hit_zombie(z, {"dmg": d, "kind": "bite", "vel": dir * 5.0})


func _power() -> float:
	return Survivors.power(_level)


# Урон одной пули: «Калибр» и «Слабое место» (двойной урон с шансом)
func _roll_damage() -> float:
	var d := _damage * (1.0 + val("damage") / 100.0)
	return d * 2.0 if randf() < val("crit") / 100.0 else d


func _ult_damage() -> float:
	return Survivors.ult_damage(id, _level) * (1.0 + val("damage") / 200.0)


# СУПЕРУДАР — у каждого свой (кнопка справа внизу)
func use_ult() -> void:
	if charge < 1.0 or raid.over:
		return
	charge = 0.0
	Effects.play_sound("new_level")
	raid.say(tr("ULT_NAME_" + id))
	match id:
		"sarge": _ult_left = 4.0                              # шквал: см. fire_rate() и _fire()
		"roxy": _ult_left = 10.0                              # ещё три дрона: см. _tick_drones()
		"hawk":                                               # 16 пуль веером, каждая сквозь всех
			for k in 16:
				raid.hero_shot(position + Vector3(0, 0.86, 0), Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 16.0), _ult_damage(), "sniper")
				raid._bullets[-1].pierce = 99
		"bigjoe":                                             # 8 бомб: сначала самые крепкие зомби
			var list: Array = raid.zombies.duplicate()
			list.sort_custom(func(a, b): return a.hp > b.hp)
			for k in 8:
				var p: Vector3 = list[k % list.size()].position if not list.is_empty() else position + Vector3(randf_range(-4, 4), 0, randf_range(-5, 0))
				raid.bomb(p + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6)), 0.35 + k * 0.16, _ult_damage())
		"doc": _ult_left = 8.0                                # облако: см. _tick_extras()
		"rex":                                                # все замирают на 2.5 с (боссы — на 1 с) и получают немного урона
			raid._shake_camera(0.4, 0.3)
			Effects.play_sound("bark")                        # ИЗМЕНЕНО 27.12.2026: настоящий «ГАВ» (пока файла нет — заменитель)
			# ИЗМЕНЕНО 27.12.2026, 15:50 (рекомендация, Никита: «да»): «ЗАЛП» — после лая обе пушки дают веер:
			#   24 пули по кругу за 0.6 с, каждая — полная сила выстрела Рекса. Ощущается как фишка собаки-пулемётчика.
			for k in 24:
				get_tree().create_timer(0.15 + k * 0.025).timeout.connect(func():
					if is_instance_valid(self):
						var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 12.0)
						raid.hero_shot(position + Vector3(0, 0.62, 0) + d * 0.5, d, _roll_damage() * 0.6, "dog_guns"))
			for z in raid.zombies.duplicate():
				z.take_damage(_ult_damage(), "hero")
				if is_instance_valid(z) and not z._dead:
					z.stun(2.5 if not z.is_boss else 1.0)


func on_kill() -> void:
	charge = minf(charge + 0.04, 1.0)                         # полный заряд — 25 убитых
	_kills += 1
	if has("vampire") and _kills % int(Skills.LIST.vampire.v / float(has("vampire"))) == 0:
		heal(1)


# Вернуть n сердец (не больше десяти). Возвращает, сколько вышло на самом деле
func heal(n: int) -> int:
	var was := hp
	hp = mini(hp + n, max_hp)
	if hp > was:
		Effects.float_text(raid, position + Vector3(0, 1.95, 0), "+%d" % (hp - was), Color(1.0, 0.35, 0.4))
		Effects.burst(raid, position + Vector3(0, 1.05, 0), Color(1.0, 0.3, 0.35), 8, 0.09)
	return hp - was


# РАНИЛИ. Любой удар = минус одно сердце, каким бы сильным он ни был (n нужен только, чтобы вызовы не менялись).
#   Порядок защиты: неуязвимость → щит → «Стальная пластина» (шанс) → синие сердца → красные → «Второе дыхание».
#   burn = true — стоит в луже: сердце уходит не сразу, а за каждые полторы секунды в ней.
# ИЗМЕНЕНО 26.12.2026, 21:00: роется в шкафу (raid._tick_search включает, когда стоит у мебели)
func set_searching(on: bool) -> void:
	_rig.searching(on)


func hurt(_n: float, burn: bool = false) -> void:
	if raid.over or _safe > 0.0:
		return
	if burn:
		_burn += 0.5
		if _burn < 1.5:
			raid.on_hero_hurt(true)
			return
		_burn = 0.0
	_safe = SAFE
	if _bubble.visible:
		_bubble.visible = false
		_shield_cd = _shield_time()
		Effects.play_sound("ricochet")
		Effects.burst(raid, position + Vector3(0, 0.75, 0), Color(0.4, 0.8, 1.0), 12, 0.1)
		return
	if randf() < val("armor") / 100.0:
		Effects.play_sound("ricochet")
		Effects.burst(raid, position + Vector3(0, 0.90, 0), Color(0.9, 0.9, 1.0), 8, 0.08)
		return
	room_hurt = true
	_rig.hurt()                                             # ИЗМЕНЕНО 26.12.2026, 21:00: дёрнулся от удара
	if blue > 0:
		blue -= 1
	else:
		hp -= 1
	if has("dash"):
		_dash_t = 1.5
	Effects.play_sound("tower_hit")
	raid.on_hero_hurt()
	if hp > 0:
		return
	if has("second") and not _second_used:
		_second_used = true
		hp = int(Skills.LIST.second.v)
		_safe = 2.5
		raid.say(tr("SK_SECOND"))
		return
	_rig.visible = true
	_rig.fall()
	raid.finish(false)


func _shield_time() -> float:
	return Skills.LIST.shield.v / float(maxi(has("shield"), 1))


# ВСЁ, ЧТО ДЕЙСТВУЕТ САМО: щит, мины, лечение по времени, огненный след, мороз, приманка, пилы, облако Дока
func _tick_extras(delta: float) -> void:
	var fight: bool = not raid.zombies.is_empty()
	if has("shield") and not _bubble.visible:
		_shield_cd -= delta
		if _shield_cd <= 0.0:
			_bubble.visible = true
	if has("mine"):
		_mine_cd -= delta
		if _mine_cd <= 0.0 and velocity != Vector3.ZERO and fight:
			_mine_cd = Skills.LIST.mine.v / float(has("mine"))
			raid.drop_mine(position, 40.0 * _power())
	if has("regen") and fight:                                # считаем только время боя — стоять в пустой комнате бесполезно
		_regen += delta
		if _regen >= Skills.LIST.regen.v / float(has("regen")):
			_regen = 0.0
			heal(1)
	if has("trail") and fight and velocity != Vector3.ZERO:
		_trail -= delta
		if _trail <= 0.0:
			_trail = 0.35
			raid.fire_spot(position, val("trail") * _power())
	if has("frost") and fight:
		_frost -= delta
		if _frost <= 0.0:
			_frost = 8.0
			raid.frost_wave(position, 4.5, minf(val("frost"), 75.0) / 100.0)
	if has("decoy") and fight:
		_decoy -= delta
		if _decoy <= 0.0:
			_decoy = Skills.LIST.decoy.v
			raid.put_decoy(position)
	if has("saw"):
		_tick_saws(delta)
	if _ult_left > 0.0 and id == "doc":                       # облако: раз в полсекунды яд, урон и холод всем в 4 м
		_cloud -= delta
		if _cloud <= 0.0:
			_cloud = 0.5
			raid.slime_mist(position, 4.0)
			for z in raid.zombies.duplicate():
				if z.position.distance_to(position) < 4.0 + z.body_r:
					z.chill(0.4, 1.0)
					z.take_damage(_ult_damage() * 0.5, "acid")
var _cloud := 0.0


# ПИЛЫ: кружат на 1.7 м. Коснулась зомби — урон, и ту же пилу он почувствует снова не раньше, чем через 0.45 с.
#   Второй уровень навыка — вдвое больше урона (val уже умножен на число взятых).
func _tick_saws(delta: float) -> void:
	while _saws.size() < 2:
		var n := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.36
		disc.bottom_radius = 0.36
		disc.height = 0.07
		disc.radial_segments = 9                              # мало граней — край выходит зубчатым
		n.mesh = disc
		n.material_override = Effects._glow_material(Color(0.8, 0.85, 0.95))
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		_saws.append(n)
	_clock += delta
	_saw_a += delta * 3.4
	for i in 2:
		var at := Vector3(cos(_saw_a + PI * i), 0, sin(_saw_a + PI * i)) * 1.7
		_saws[i].position = at + Vector3(0, 0.68, 0)
		_saws[i].rotation.y += delta * 20.0
		for z in raid.zombies.duplicate():
			if z.position.distance_to(position + at) < 0.4 + z.body_r and _saw_hit.get(z, 0.0) < _time():
				_saw_hit[z] = _time() + 0.45
				z.take_damage(_damage_norm() * val("saw") / 100.0, "hero")
	if _saw_hit.size() > 60:
		_saw_hit.clear()


# Часы вылазки: идут только вместе с игрой. По настоящим часам пила «перезаряжалась» бы и на паузе
var _clock := 0.0
func _time() -> float:
	return _clock


# «Твой урон» для дронов и пил: у Хоук пуля 32, а у Рокси 3.6 — с настоящим числом навык был бы у одной пушкой, у другой пустышкой.
#   Поэтому берём средний урон 8 × уровень × «Калибр», одинаково для всех.
func _damage_norm() -> float:
	return 8.0 * _power() * (1.0 + val("damage") / 100.0)


# ДРОНЫ летают рядом и стреляют сами. У Рокси один есть всегда, навык добавляет ещё, её суперудар — плюс три на 10 секунд
func _drone_count() -> int:
	return has("drone") + (1 if id == "roxy" else 0) + (3 if id == "roxy" and _ult_left > 0.0 else 0)


func _tick_drones(delta: float) -> void:
	while _drones.size() > _drone_count():
		_drones.pop_back()[0].queue_free()
	while _drones.size() < _drone_count():
		var d := Sprite3D.new()
		d.texture = load("res://assets/textures/heroes/drone.png")
		d.pixel_size = 0.9 / d.texture.get_width()
		d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		d.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		var a := PI * 0.1 + _drones.size() * TAU / 5.0
		d.position = Vector3(cos(a) * 1.1, 2.3, sin(a) * 0.9)
		add_child(d)
		_drones.append([d, 0.0])
	for dr in _drones:
		var node: Sprite3D = dr[0]
		node.position.y = 2.3 + sin(Time.get_ticks_msec() * 0.004 + node.position.x) * 0.12
		dr[1] -= delta
		if dr[1] > 0.0:
			continue
		var t := _nearest(position, REACH)
		if t:
			dr[1] = 0.5
			var from := node.global_position
			from.y = 1.15
			raid.hero_shot(from, Vector3(t.position.x - from.x, 0, t.position.z - from.z).normalized(), _damage_norm() * Skills.LIST.drone.v / 100.0, "rifle")
