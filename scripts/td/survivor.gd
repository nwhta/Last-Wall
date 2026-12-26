# survivor.gd — ИЗМЕНЕНО 26.12.2026, 00:40 (новый файл): ОДИН ГЕРОЙ НА СТЕНЕ.
#
# Герой — плоская картинка (Sprite3D), которая всегда повёрнута к камере. Камера боя смотрит на стену сзади,
#   поэтому на картинке герой со спины — вырезано из листов ChatGPT. Когда появятся 3D-модели, поменяется
#   только _ready(): вся логика ниже останется.
#
# Что делает каждый кадр: ждёт перезарядку (_cd) → ищет цель → действует. У каждого героя своё действие (_act).
# Рекс — особенный: только он достаёт зомби, которые УЖЕ у стены (туда не стреляют ни турели, ни другие герои).
extends Node3D

const Survivors = preload("res://scripts/td/survivors.gd")
const Effects = preload("res://scripts/td/effects.gd")
const BlobShadow = preload("res://scripts/td/blob_shadow.gd")

var id := "sarge"
var level := 1
var game: Node3D                     # game.gd — поле боя
var squad: Node3D                    # squad.gd — общие вещи отряда (мины, облака)
var charge := 0.0                    # заряд суперудара, 0…1

var _sprite: Sprite3D
var _cd := 1.0                       # секунд до следующего действия
var _time := randf() * TAU           # своя фаза дыхания — герои не качаются в такт
var _busy := false                   # Рекс в прыжке — новый прыжок не начинать
var _height := 2.4


func _ready() -> void:
	add_to_group("survivors")        # не "heroes": так называется группа ТУРЕЛЕЙ, их бомбят летуны
	_height = Survivors.DATA[id].height
	_sprite = Sprite3D.new()
	_sprite.texture = load("res://assets/textures/heroes/back_%s.png" % id)
	_sprite.pixel_size = _height / _sprite.texture.get_height()      # картинка любой высоты → рост в метрах
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD               # пиксель либо есть, либо нет: дешевле прозрачности
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.modulate = Color(0.82, 0.82, 0.86)                       # чуть темнее, под мрачный свет боя
	_sprite.offset = Vector2(0, _sprite.texture.get_height() * 0.5)  # точка опоры — ступни, а не середина
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sprite)
	add_child(BlobShadow.make(Vector2(1.5, 1.1), 0.5))


func _physics_process(delta: float) -> void:
	if game.game_over:
		return
	_time += delta
	if not _busy:
		_sprite.scale.y = 1.0 + sin(_time * 2.4) * 0.012             # дышит
	if game.wave_active:                                              # между волнами заряд не копится
		charge = minf(charge + delta / Survivors.DATA[id].charge, 1.0)
	if id == "roxy" and game.gate.hp < game.gate.max_hp:             # Рокси понемногу чинит стену всё время
		game.gate.heal(Survivors.extra(id, level) * delta)
	_cd -= delta
	if _cd > 0.0 or _busy:
		return
	var target := _find_target()
	if target == null:
		_cd = 0.2                                                     # никого нет — проверить снова через 0.2 с, а не каждый кадр
		return
	_cd = Survivors.DATA[id].every
	_act(target)


# КОГО БИТЬ. Хоук — самого крепкого (больше всего HP); Рекс — ближайшего к стене; остальные — того, кто прошёл дальше всех.
# Мину и склянку в летуна не бросишь, Рекс до него не допрыгнет.
func _find_target() -> Node3D:
	var best: Node3D = null
	var best_score := -1.0
	var reach: float = Survivors.DATA[id].range
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.flying and id in ["bigjoe", "doc", "rex"]:
			continue
		# У САМОЙ СТЕНЫ бьёт только Рекс: остальным, как и турелям, стрелять себе под ноги неудобно. Проверено ботом:
		#   когда к стене доставали все, один герой снимал 75 % урона по ней, и бой терял смысл.
		#   (Взрывы, облако и суперудары по площади тех, кто у стены, задевают.)
		if id != "rex" and not e.flying and e._at_gate:
			continue
		if flat_dist(e.global_position) > reach:
			continue
		var score: float = e.hp if id == "hawk" else e.progress
		if score > best_score:
			best = e
			best_score = score
	return best


func flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


# Точка, откуда вылетает пуля или склянка: у плеча
func hand() -> Vector3:
	return global_position + Vector3(0.25, _height * 0.62, -0.35)


# ДЕЙСТВИЕ ГЕРОЯ — своё у каждого
func _act(target: Node3D) -> void:
	var dmg := Survivors.damage(id, level)
	match id:
		"sarge":                                     # очередь из 5 пуль
			for k in 5:
				get_tree().create_timer(k * 0.09, false).timeout.connect(func(): shoot(target, dmg, Color(1.0, 0.85, 0.4)))
		"roxy":                                      # пистолет
			shoot(target, dmg, Color(1.0, 0.7, 0.35))
		"hawk":                                      # выстрел насквозь воздух: луч, часто крит ×2
			var crit := randf() < Survivors.extra(id, level) / 100.0
			_kick(0.1)
			Effects.play_sound("gauss")
			Effects.muzzle_flash(game, hand(), 0.2)
			Effects.beam(game, hand(), target.global_position + Vector3(0, 1.0, 0), Color(0.5, 0.85, 1.0), 0.07)
			if crit:
				Effects.float_text(game, target.global_position + Vector3(0, 3.0, 0), tr("CRIT!"), Color(1.0, 0.85, 0.3))
			target.take_damage(dmg * (2.0 if crit else 1.0), "hero")
		"bigjoe":                                    # мина на дорогу — перед зомби, чтобы он сам на неё наступил
			_kick(0.08)
			var p := target.global_position + Vector3(0, 0, target.speed * target.slow_mult * 1.6)
			p.z = minf(p.z, game._enemy_stop_z(p.x))
			squad.throw_mine(hand(), p, dmg)
		"doc":                                       # склянка: урон и замедление по площади
			_kick(0.08)
			squad.throw_flask(hand(), target.global_position, dmg, Survivors.extra(id, level))
		"rex":
			_bite(target, dmg)


# Одна пуля в цель. Цель могла погибнуть, пока шла очередь, — тогда берём новую.
func shoot(target, dmg: float, color: Color) -> void:
	if game.game_over:
		return
	if not is_instance_valid(target) or not target.is_in_group("enemies"):
		target = _find_target()
		if target == null:
			return
	_kick(0.05)
	Effects.play_sound("gatling")
	Effects.muzzle_flash(game, hand(), 0.13)
	var shot = Effects.tracer(game, hand(), target, dmg, color, 34.0, 0.05, 0.7)
	shot.source = "hero"


# Отдача: картинка на миг приседает и сдвигается назад — видно, что стреляет именно этот герой
func _kick(m: float) -> void:
	_sprite.position.z = m
	_sprite.scale = Vector3(1.03, 0.97, 1.0)
	var tw := _sprite.create_tween().set_parallel(true)
	tw.tween_property(_sprite, "position:z", 0.0, 0.12)
	tw.tween_property(_sprite, "scale", Vector3.ONE, 0.12)


# РЕКС: прыгает со стены на зомби, кусает (урон + зомби на миг замирает) и возвращается.
# Прыжок — парабола: по прямой едем равномерно (lerp), а высоту добавляет sin: 0 → 1 → 0.
func _bite(target: Node3D, dmg: float) -> void:
	_busy = true
	var home := position
	var goal := target.global_position + Vector3(0.0, 0.0, 0.7)
	var hop := func(k: float, from: Vector3, to: Vector3): position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 1.6, 0)
	var tw := create_tween()
	tw.tween_method(hop.bind(home, goal), 0.0, 1.0, 0.35)
	tw.tween_callback(func():
		if is_instance_valid(target) and target.is_in_group("enemies"):
			Effects.play_sound("big_hit")
			target.stun(Survivors.extra(id, level))
			target.take_damage(dmg, "hero"))
	tw.tween_interval(0.25)
	tw.tween_method(hop.bind(goal, home), 0.0, 1.0, 0.4)
	tw.tween_callback(func(): _busy = false)
