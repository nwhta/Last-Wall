# castle_sound.gd — ИЗМЕНЕНО (22.12.2026, 08:00, новый файл): ЖИВЫЕ ЗВУКИ ЗАМКА.
#
# Решение Никиты: фон не должен быть одной петлёй — звуки случайные и зависят от времени суток.
# Как устроено:
#   1) ФОН-ПЕТЛИ: днём — ветер (amb_day), ночью — тише ветер + сверчки (amb_night). Два плеера играют
#      одновременно, их громкость плавно перетекает: день → ночь (castle.night 0…1).
#      Огонь литейной (fire_loop) гудит всегда, пока литейная построена — она работает и ночью.
#   2) СОБЫТИЯ — ИЗМЕНЕНО 08:30 (Никита: «всё рандомно: птицы то поют, то долго молчат — и так со всеми»).
#      У КАЖДОГО вида звука свой «характер» (SPELLS): он то АКТИВЕН — серия из нескольких звуков
#      с короткими паузами, то МОЛЧИТ долго (случайно от … до … секунд). Так птицы могут спеть пять
#      раз подряд, а потом пропасть на пару минут; кузнец работает «сменами» и отдыхает.
#      Когда звук «можно» (allowed): по времени суток и по построенным зданиям:
#         день:   кузнец (литейная/мастерская), пила (лесопилка), птицы
#         вечер:  вороны, иногда птицы
#         ночь:   совы; люди не работают → ни молотов, ни пилы
#   3) КОЛОКОЛ на площади бьёт в начале каждого часа по времени телефона.
# Звуки сделаны в tools/make_castle_sfx.py (Python), лежат в assets/sounds/castle/.
extends Node

const DIR := "res://assets/sounds/castle/"
const SFX := {
	"hammer": ["hammer_1", "hammer_2", "hammer_3"],
	"saw": ["saw_1"],
	"bird": ["bird_1", "bird_2", "bird_3", "bird_4"],
	"crow": ["crow_1", "crow_2"],
	"owl": ["owl_1", "owl_2"],
	"steam": ["steam_1", "steam_2"],
	"zap": ["res://assets/sounds/tesla.wav"],   # ИЗМЕНЕНО 08:40: треск разряда электростанции
}

var castle: Node3D
var _day: AudioStreamPlayer
var _night: AudioStreamPlayer
var _fire: AudioStreamPlayer
var _pool: Array = []          # 4 плеера для событий — несколько звуков могут звучать вместе
# [звуков в серии от…до, пауза внутри серии от…до (с), молчание между сериями от…до (с)]
const SPELLS := {
	"bird": [2, 6, 2.0, 7.0, 20.0, 120.0],
	"hammer": [3, 8, 3.0, 6.0, 25.0, 90.0],
	"saw": [1, 3, 6.0, 12.0, 40.0, 150.0],
	"crow": [1, 4, 3.0, 9.0, 30.0, 140.0],
	"owl": [1, 3, 5.0, 12.0, 45.0, 180.0],
	"zap": [2, 5, 1.0, 4.0, 10.0, 40.0],     # ИЗМЕНЕНО 08:40: электростанция трещит и днём, и ночью
}
var _state := {}               # вид → {"next": когда следующий звук, "left": сколько осталось в серии}
var _last_hour := -1


func _ready() -> void:
	_day = _loop("amb_day", -16.0)
	_night = _loop("amb_night", -40.0)
	_fire = _loop("fire_loop", -60.0)
	for k in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_last_hour = Time.get_time_dict_from_system().hour
	for kind in SPELLS:                                   # в начале все «молчат» случайное время
		_state[kind] = {"next": randf_range(2.0, SPELLS[kind][5] * 0.5), "left": 0}


# Петля: когда звук закончился — сразу играем снова (сигнал finished)
func _loop(name: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(DIR + name + ".wav")
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.play)
	p.play()
	return p


func _process(delta: float) -> void:
	if castle == null:
		return
	var night: float = castle.night
	# 1) фон: громкость в децибелах. linear_to_db(0) = −∞ (тишина), поэтому ограничиваем снизу 0.001
	_day.volume_db = linear_to_db(maxf(1.0 - night, 0.001)) - 16.0
	_night.volume_db = linear_to_db(maxf(night, 0.001)) - 15.0
	var foundry := Profile.building_level("foundry") > 0
	_fire.volume_db = -26.0 if foundry else -80.0
	# 2) случайные события: у каждого вида свой таймер и свои серии/молчания
	for kind in SPELLS:
		var st: Dictionary = _state[kind]
		st.next -= delta
		if st.next > 0.0:
			continue
		var sp: Array = SPELLS[kind]
		if st.left <= 0:                                  # серия закончилась → начинаем новую
			st.left = randi_range(sp[0], sp[1])
		if _allowed(kind, night):
			_play(kind)
		st.left -= 1
		if st.left > 0:
			st.next = randf_range(sp[2], sp[3])           # короткая пауза внутри серии
		else:
			st.next = randf_range(sp[4], sp[5])           # долгое молчание
	# 3) колокол в начале часа
	var hour: int = Time.get_time_dict_from_system().hour
	if hour != _last_hour:
		_last_hour = hour
		_play_file("bell", -14.0)


# Можно ли этому звуку звучать СЕЙЧАС (время суток + построенные здания).
# Если нельзя — серия «проходит молча» (как будто птица пропела где-то далеко, не слышно).
func _allowed(kind: String, night: float) -> bool:
	var built := func(id): return Profile.building_level(id) > 0
	match kind:
		"bird":
			return night < 0.5                      # днём и иногда в сумерках
		"hammer":
			return night < 0.2 and (built.call("foundry") or built.call("workshop"))
		"saw":
			return night < 0.2 and built.call("sawmill")
		"crow":
			return night >= 0.2 and night < 0.8     # вечер
		"owl":
			return night >= 0.6                     # ночь
		"zap":
			return built.call("power")              # станция работает круглые сутки
	return false


func _play(kind: String) -> void:
	var names: Array = SFX[kind]
	var vol := {"hammer": -18.0, "saw": -22.0, "bird": -16.0, "crow": -15.0, "owl": -14.0, "steam": -22.0, "zap": -26.0}
	_play_file(names.pick_random(), vol.get(kind, -18.0) + randf_range(-3.0, 1.0))


func _play_file(name: String, db: float) -> void:
	for p in _pool:
		if not p.playing:
			p.stream = load(name if name.begins_with("res://") else DIR + name + ".wav")
			p.volume_db = db
			p.pitch_scale = randf_range(0.94, 1.06)   # чуть разная высота — не звучит «копией»
			p.play()
			return
