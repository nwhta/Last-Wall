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
# ИЗМЕНЕНО 29.12.2026 21:55 (Никита: «убери звуки людей на базе»): голоса и гомон людей на площади выключены.
#   true — вернуть. Генератор, машины, птицы, ветер остаются.
const PEOPLE_SOUNDS := false
const SFX := {
	"hammer": ["hammer_1", "hammer_2", "hammer_3"],
	"saw": ["saw_1"],
	"bird": ["bird_1", "bird_2", "bird_3", "bird_4"],
	"crow": ["crow_1", "crow_2"],
	"owl": ["owl_1", "owl_2"],
	"steam": ["steam_1", "steam_2"],
	"zap": ["res://assets/sounds/tesla.wav"],   # ИЗМЕНЕНО 08:40: треск разряда электростанции
	"car": ["car_pass_1", "car_pass_2"],        # ИЗМЕНЕНО 24.12, 21:20: машины по хайвею вдали
}

var castle: Node3D
var _day: AudioStreamPlayer
var _night: AudioStreamPlayer
var _fire: AudioStreamPlayer
var _pool: Array = []          # 4 плеера для событий — несколько звуков могут звучать вместе
# [звуков в серии от…до, пауза внутри серии от…до (с), молчание между сериями от…до (с)]
const SPELLS := {
	# ИЗМЕНЕНО 24.12, 21:20 (Никита: «птицы слишком навязчиво, постоянно — сделать рандомно, от … до 40 секунд»):
	#   теперь птица поёт ОДИН раз, а следующая — через случайные 4…40 с (было: серии по 2–6 подряд).
	"bird": [1, 1, 0.0, 0.0, 4.0, 40.0],
	"car": [1, 1, 0.0, 0.0, 12.0, 45.0],     # ИЗМЕНЕНО 24.12, 21:20: машина проезжает раз в 12–45 с
	"hammer": [3, 8, 3.0, 6.0, 25.0, 90.0],
	"saw": [1, 3, 6.0, 12.0, 40.0, 150.0],
	"crow": [1, 4, 3.0, 9.0, 30.0, 140.0],
	"owl": [1, 3, 5.0, 12.0, 45.0, 180.0],
	"zap": [2, 5, 1.0, 4.0, 10.0, 40.0],     # ИЗМЕНЕНО 08:40: электростанция трещит и днём, и ночью
}
var _state := {}               # вид → {"next": когда следующий звук, "left": сколько осталось в серии}
var _last_hour := -1


# ===============================================================
# ИЗМЕНЕНО 24.12, 21:20 (Никита: «на базе звуки проезжающих машин, ветра; когда приближаю к базе — ветер утихает,
#   слышны люди, машины, генераторы; птиц лучше слышно, когда отдаляю»).
# ДВА ВИДА ЗВУКОВ:
#   1) «Плоские» (AudioStreamPlayer) — ветер, птицы, машины на хайвее. Их громкость мы считаем САМИ
#      от зума камеры: zoom_k = 0 (камера вплотную) … 1 (максимально далеко).
#      Ветер и птицы: чем дальше камера (выше над базой), тем громче. Машины на хайвее — тоже.
#   2) «Объёмные» (AudioStreamPlayer3D) — звук ПРИВЯЗАН к месту: мотор грузовика и танка, винт вертолёта,
#      генератор у электростанции, голоса людей на площади. Godot сам делает их громче, когда камера
#      (она же «уши» — слушатель) подъезжает ближе, и тише, когда отъезжает. Поэтому при приближении
#      ветер стихает (наш расчёт), а мотор/генератор/люди становятся слышнее (расстояние) — само собой.
# Все звуки базы замолкают, когда вкладка базы закрыта (castle невидим).
# ===============================================================
var _life: Array = []          # [{player: AudioStreamPlayer3D, node: Node3D (за кем следить) или null, kind}]
var _gen: AudioStreamPlayer3D
var _crowd: AudioStreamPlayer3D
var _zoom_k := 0.5


func _ready() -> void:
	_day = _loop("wind_loop", -16.0)   # ИЗМЕНЕНО 24.12, 21:20: новый ветер с порывами (make_sfx.py) вместо amb_day
	_night = _loop("amb_night", -40.0)
	_fire = _loop("fire_loop", -60.0)
	for k in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_last_hour = Time.get_time_dict_from_system().hour
	_attach_3d.call_deferred()
	for kind in SPELLS:                                   # в начале все «молчат» случайное время
		_state[kind] = {"next": randf_range(2.0, SPELLS[kind][5] * 0.5), "left": 0}


# Петля: когда звук закончился — сразу играем снова (сигнал finished)
# ИЗМЕНЕНО 26.12.2026, 12:35: настоящие записи вместо синтеза. Имя петли → файл в assets/sounds/real; нет файла — старая петля.
const REAL := {"wind_loop": "t7_wind_loop", "amb_night": "t7_night_loop", "tank_loop": "t7_tank_loop"}

func _stream(name: String) -> AudioStream:
	var path := "res://assets/sounds/real/%s.ogg" % REAL.get(name, "-")
	if ResourceLoader.exists(path):
		return load(path)
	return load(DIR + ("engine_loop" if name == "tank_loop" else name) + ".wav")


func _loop(name: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _stream(name)
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.play)
	p.play()
	return p


# Объёмный звук-петля, привязанный к узлу parent (едет вместе с ним).
#   unit_size — на каком расстоянии звук звучит «как есть» (дальше — тише по закону 1/расстояние);
#   max_distance — дальше этого совсем не слышно.
func _loop3d(name: String, parent: Node3D, db: float, unit: float, pitch: float = 1.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _stream(name)
	p.volume_db = db
	p.unit_size = unit
	p.max_distance = 160.0
	p.pitch_scale = pitch
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	parent.add_child(p)
	p.finished.connect(p.play)
	p.play()
	return p


# Привязать объёмные звуки к машинам и зданиям — после того как база построена (call_deferred).
func _attach_3d() -> void:
	var op = castle.get("_outpost")
	if op:
		for spec in [["_truck", "engine_loop", -4.0, 9.0, 1.0], ["_tank", "tank_loop", -8.0, 9.0, 1.0],
				["_ptank", "tank_loop", -10.0, 9.0, 1.05], ["_heli", "heli_loop", 0.0, 16.0, 1.0]]:
			var n = op.get(spec[0])
			if n is Node3D:
				_life.append({"player": _loop3d(spec[1], n, spec[2], spec[3], spec[4]), "node": n})
	# голоса и лязг на площади (днём), генератор — у электростанции (если построена)
	var plaza := Node3D.new()
	castle.add_child(plaza)
	plaza.position = castle.PLAZA_CENTER + Vector3(0, 1.5, 0)
	if PEOPLE_SOUNDS:                                 # ИЗМЕНЕНО 21:55: без этого флага плеер голосов не создаётся вовсе
		_crowd = _loop3d("crowd_bits", plaza, -6.0, 12.0)
	var gen_spot := Node3D.new()
	castle.add_child(gen_spot)
	gen_spot.position = castle.PLOTS["power"] + Vector3(0, 1.0, 0)
	_gen = _loop3d("generator_loop", gen_spot, -8.0, 7.0)


func _process(delta: float) -> void:
	if castle == null:
		return
	# база закрыта (другая вкладка) — вся база молчит
	var on := castle.is_visible_in_tree()
	for p in [_day, _night, _fire]:
		p.stream_paused = not on
	for l in _life:
		l.player.stream_paused = not on or not (is_instance_valid(l.node) and l.node.is_visible_in_tree())
	if _crowd:
		_crowd.stream_paused = not on
	if _gen:                                             # ИЗМЕНЕНО 21:55: генератор проверяем отдельно (раньше — внутри if _crowd)
		_gen.stream_paused = not on or Profile.view_level("power") <= 0
	if not on:
		return
	# 0..1: насколько камера отъехала (ZOOM_MIN … ZOOM_MAX)
	_zoom_k = clampf(inverse_lerp(castle.ZOOM_MIN, castle.ZOOM_MAX, castle._cam_zoom), 0.0, 1.0)
	var night: float = castle.night
	# 1) фон: громкость в децибелах. linear_to_db(0) = −∞ (тишина), поэтому ограничиваем снизу 0.001
	# ИЗМЕНЕНО 24.12, 21:20: ветер — громче, когда камера далеко (−30 дБ вплотную … −12 дБ издалека)
	_day.volume_db = linear_to_db(maxf(1.0 - night * 0.6, 0.001)) + lerpf(-30.0, -12.0, _zoom_k)
	_night.volume_db = linear_to_db(maxf(night, 0.001)) - 15.0
	if _crowd:
		_crowd.volume_db = linear_to_db(maxf(1.0 - night, 0.001)) - 6.0   # ночью люди спят
	var foundry := Profile.view_level("power") > 0     # ИЗМЕНЕНО 25.12, 23:30: топливный склад теперь в Генераторах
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
	var built := func(id): return Profile.view_level(id) > 0
	match kind:
		"bird":
			return night < 0.5                      # днём и иногда в сумерках
		"hammer":
			return night < 0.2 and (built.call("power") or built.call("workshop"))
		"saw":
			return night < 0.2 and built.call("sawmill")
		"crow":
			return night >= 0.2 and night < 0.8     # вечер
		"owl":
			return night >= 0.6                     # ночь
		"zap":
			return built.call("power")              # станция работает круглые сутки
		"car":
			return true                             # хайвей шумит и днём, и ночью
	return false


func _play(kind: String) -> void:
	var names: Array = SFX[kind]
	var vol := {"hammer": -18.0, "saw": -22.0, "bird": -16.0, "crow": -15.0, "owl": -14.0, "steam": -22.0, "zap": -26.0, "car": -20.0}
	var db: float = vol.get(kind, -18.0) + randf_range(-3.0, 1.0)
	# ИЗМЕНЕНО 24.12, 21:20: птицы, вороны, совы и машины на хайвее — громче, когда камера далеко
	#   (птицы «над» базой и за стеной, хайвей далеко), а кузнец, пила, электростанция — когда близко.
	if kind in ["bird", "crow", "owl", "car"]:
		db += lerpf(-12.0, 2.0, _zoom_k)
	else:
		db += lerpf(4.0, -8.0, _zoom_k)
	_play_file(names.pick_random(), db)


func _play_file(name: String, db: float) -> void:
	for p in _pool:
		if not p.playing:
			p.stream = load(name if name.begins_with("res://") else DIR + name + ".wav")
			p.volume_db = db
			p.pitch_scale = randf_range(0.94, 1.06)   # чуть разная высота — не звучит «копией»
			p.play()
			return
