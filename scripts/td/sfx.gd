# sfx.gd
# ЗВУКОВОЙ МЕНЕДЖЕР: проигрывает короткие звуки (выстрелы, попадания…).
#
# Две проблемы, которые он решает:
#   1. В бою за секунду может быть 30 попаданий. Если на каждое создавать новый плеер —
#      будет каша из звука и нагрузка на телефон. Поэтому есть ПУЛ: 12 плееров по кругу.
#   2. Один и тот же звук 10 раз подряд звучит «машинно». Поэтому каждый раз чуть
#      меняем высоту (pitch) — и на один звук ставим «паузу» (не чаще раза в N мс).
#
# game.gd создаёт этот узел и кладёт ссылку в Effects.sfx — тогда звук можно
# вызвать из любого скрипта: Effects.play_sound("cannon").
extends Node

const POOL_SIZE := 12

# Все звуки: имя → [файл, громкость в дБ, минимальный интервал между повторами (сек)]
const SOUNDS := {
	"cannon":      [preload("res://assets/sounds/cannon.wav"), -4.0, 0.05],
	"tesla":       [preload("res://assets/sounds/tesla.wav"), -6.0, 0.05],
	"hit":         [preload("res://assets/sounds/hit.wav"), -8.0, 0.04],
	"enemy_death": [preload("res://assets/sounds/enemy_death.wav"), -6.0, 0.06],
	"wall_hit":    [preload("res://assets/sounds/wall_hit.wav"), -7.0, 0.12],
	"armor_break": [preload("res://assets/sounds/armor_break.wav"), -6.0, 0.05],   # ИЗМЕНЕНО 29.12.2026: «тынь» — щиток брони разбит
	"tower_hit":   [preload("res://assets/sounds/tower_hit.wav"), -5.0, 0.1],
	"level_up":    [preload("res://assets/sounds/level_up.wav"), -3.0, 0.3],
	"mortar":      [preload("res://assets/sounds/mortar.wav"), -4.0, 0.08],   # ИЗМЕНЕНО
	"flame":       [preload("res://assets/sounds/flame.wav"), -8.0, 0.3],     # ИЗМЕНЕНО
	"gatling":     [preload("res://assets/sounds/gatling.wav"), -11.0, 0.06],   # ИЗМЕНЕНО 24.12, 21:30: новый выстрел с эхом — тише  # ИЗМЕНЕНО: пулемёт (тише — стреляет часто)
	"build":       [preload("res://assets/sounds/build.wav"), -2.0, 0.5],     # ИЗМЕНЕНО: створки + тяжёлый выезд башни (3.4 с)
	"big_hit":     [preload("res://assets/sounds/big_hit.wav"), -3.0, 0.15],  # ИЗМЕНЕНО: дубина циклопа / кулаки голема
	"crumble":     [preload("res://assets/sounds/crumble.wav"), -1.0, 0.5],   # ИЗМЕНЕНО: голем рассыпается
	"flak":        [preload("res://assets/sounds/flak.wav"), -10.0, 0.18],   # ИЗМЕНЕНО 25.12: строчит — тише и не чаще ~5 раз/с      # ИЗМЕНЕНО: зенитка
	"gauss":       [preload("res://assets/sounds/gauss.wav"), -2.0, 0.5],     # ИЗМЕНЕНО: гаусс: заряд + «крак» + пар
	"hiss":        [preload("res://assets/sounds/hiss.wav"), -14.0, 0.4],     # ИЗМЕНЕНО: шипение остывающих стволов
	"whistle":     [preload("res://assets/sounds/whistle.wav"), -10.0, 0.2],  # ИЗМЕНЕНО: свист падающего ядра гарпии
	"coins":       [preload("res://assets/sounds/coins.wav"), -6.0, 0.3],     # ИЗМЕНЕНО (22:20): сбор ресурсов в замке
	"repair":      [preload("res://assets/sounds/repair.wav"), -12.0, 0.3],   # ИЗМЕНЕНО (22:26): молоток ремонтника (+1 HP)
	"war_horn":    [preload("res://assets/sounds/war_horn.wav"), -3.0, 0.0],  # ИЗМЕНЕНО (23:45): горн — начало волны
	# ИЗМЕНЕНО 24.12, 21:30: разрыв артиллерийского снаряда (make_sfx.py). Не чаще 8 раз в секунду.
	# ИЗМЕНЕНО 25.12, 19:30 (задание 5, часть G): звуки интерфейса, Kenney, лицензия CC0 (источники — assets/sounds/ui/arc_sounds_sources.txt)
	"ui_click":    [preload("res://assets/sounds/ui/arc_click.ogg"), -8.0, 0.05],
	"ui_pop":      [preload("res://assets/sounds/ui/arc_pop.ogg"), -8.0, 0.08],
	"xp_collect":  [preload("res://assets/sounds/ui/arc_xp_collect.ogg"), -14.0, 0.12],
	"new_level":   [preload("res://assets/sounds/ui/arc_levelup.ogg"), -11.0, 0.3],
	"card_flip":   [preload("res://assets/sounds/ui/arc_card_flip.ogg"), -6.0, 0.05],
	"card_rare":   [preload("res://assets/sounds/ui/arc_card_rare.ogg"), -6.0, 0.05],
	"combo":       [preload("res://assets/sounds/ui/arc_combo.ogg"), -10.0, 0.1],
	"star":        [preload("res://assets/sounds/ui/arc_star.ogg"), -4.0, 0.1],
	"chest_shake": [preload("res://assets/sounds/ui/arc_chest_shake.ogg"), -4.0, 0.1],
	"chest_open":  [preload("res://assets/sounds/ui/arc_chest_open.ogg"), -3.0, 0.3],
	"ui_coin":     [preload("res://assets/sounds/ui/arc_coin.ogg"), -6.0, 0.2],
	"explosion":   [preload("res://assets/sounds/explosion.wav"), -6.0, 0.12],
}

# НАСТОЯЩИЕ ЗАПИСИ (ИЗМЕНЕНО 26.12.2026, 15:08; Никита: «звуки синтезированные — отстой, нужны реалистичные»). Заказ — chatgpt_tasks_7.txt.
#   имя звука в игре → файлы в assets/sounds/real/ (без расширения). Несколько файлов — каждый раз случайный, чтобы не звучало
#   одинаково. Файла ещё нет — играет старый звук из SOUNDS. Поэтому записи можно просто класть в папку по одной.
const REAL := {
	"cannon": ["t7_cannon_1", "t7_cannon_2"], "gatling": ["t7_mg_1", "t7_mg_2", "t7_mg_3", "t7_mg_4"],
	"mortar": ["t7_shotgun_1", "t7_shotgun_2"], "flak": ["t7_flak_1", "t7_flak_2"], "tesla": ["t7_tesla"],   # ИЗМЕНЕНО 26.12.2026, 19:20: у зенитки свои выстрелы (было — винтовка)
	"gauss": ["t7_rail_shot"], "rail_charge": ["t7_rail_charge"], "rail_vent": ["t7_rail_vent"], "flame": ["t7_flame_loop"], "flame_start": ["t7_flame_start"], "flame_end": ["t7_flame_end"],
	"explosion": ["t7_explosion_1", "t7_explosion_2", "t7_explosion_3"], "barrel": ["t7_barrel_boom"],
	"hit": ["t7_flesh_1", "t7_flesh_2", "t7_flesh_3", "t7_flesh_4"], "enemy_death": ["t7_zdeath_1", "t7_zdeath_2", "t7_zdeath_3", "t7_zdeath_4"],
	"gore": ["t7_gore_1", "t7_gore_2"], "groan": ["t7_groan_1", "t7_groan_2", "t7_groan_3", "t7_groan_4", "t7_groan_5"],
	"wall_hit": ["t7_gate_hit_1", "t7_gate_hit_2", "t7_gate_hit_3"], "tower_hit": ["t7_wall_hit_1", "t7_wall_hit_2"],
	"whistle": ["t7_acid_throw"], "acid": ["t7_acid_splash"], "hiss": ["t7_rail_vent"], "sizzle": ["t7_acid_sizzle"], "spikes": ["t7_spikes"],
	"build": ["t7_build"], "door": ["t7_door_open"], "war_horn": ["t7_siren"], "boss_roar": ["t7_boss_roar"],
	"new_level": ["t7_levelup_1", "t7_levelup_2"], "chest_open": ["t7_reward"],
	"rifle": ["t7_rifle_1", "t7_rifle_2", "t7_rifle_3"], "minigun": ["t7_minigun_loop"], "rocket": ["t7_rocket"],
	"bark": ["t9_bark_1", "t9_bark_2"],
	"farm_lost": ["t10_farm_lost"],
	"click_empty": ["t12_click_empty"],   # ИЗМЕНЕНО 27.12.2026: щелчок без патронов (ЗАДАНИЕ 12; пока файла нет — звук перезарядки)   # ИЗМЕНЕНО 27.12.2026: грустное «ва-ва-ва-ваа» — зомби потоптали ферму (временный, сделан кодом)   # ИЗМЕНЕНО 27.12.2026: лай Рекса (задание 9, часть I)
	"reload": ["t7_reload"], "bite": ["t7_zattack_1", "t7_zattack_2"], "run_scream": ["t7_zattack_1", "t7_zattack_2"], "boss_step": ["t7_boss_step"],
	"gate_break": ["t7_gate_break"], "victory": ["t7_victory"], "defeat": ["t7_defeat"], "truck_in": ["t7_truck_arrive"],
	"truck_stop": ["t7_truck_inside"], "truck_out": ["t7_truck_leave"], "hangar": ["t7_hangar_gate"], "ricochet": ["t7_ricochet_1", "t7_ricochet_2"],
	# ИЗМЕНЕНО 26.12.2026, 19:20 (задание 8, часть E): звуки вылазки
	"search": ["t8_search"], "safe": ["t8_safe"], "locker": ["t8_locker"], "drawer": ["t8_drawer"], "pickup": ["t8_pickup"],
	"gate_heavy": ["t8_gate_heavy"], "applause": ["arc_victory"], "throw": ["t8_throw"], "heal": ["t8_heal"], "mortar_shot": ["t8_mortar_shot"], "mortar_land": ["t8_mortar_land"],
}
# Новые имена, пока записи нет: какой старый звук сыграть вместо них. Нет и здесь — тишина.
# ИЗМЕНЕНО 27.12.2026 (Никита): run_scream — рык вместо тонкого визга; стоны, удары и сирена тише и реже.
const STAND_IN := {"bark": "boss_roar",   # ИЗМЕНЕНО 27.12.2026: лай Рекса — пока нет файла, звучит рык
	"click_empty": "reload", "barrel": "explosion", "acid": "hiss", "spikes": "tower_hit", "door": "build", "boss_roar": "crumble",
	"rifle": "gatling", "minigun": "gatling", "rocket": "cannon", "gore": "enemy_death", "ricochet": "tower_hit"}
# Громкость НОВЫХ записей (дБ) и пауза между повторами (с). Записи выровнены по громкости, поэтому числа — это просто «важность»:
#   пушка и взрывы громкие, пулемёт (стреляет часто) и попадания тише, стоны — фон.
const REAL_MIX := {
	"cannon": [-4.0, 0.05], "gatling": [-13.0, 0.06], "mortar": [-6.0, 0.08], "flak": [-14.0, 0.12], "tesla": [-9.0, 0.08], "gauss": [-3.0, 0.3],
	"rail_charge": [-8.0, 0.3], "rail_vent": [-11.0, 0.3], "flame": [-9.0, 0.0], "flame_start": [-7.0, 0.3], "flame_end": [-9.0, 0.3],
	"explosion": [-6.0, 0.12], "barrel": [-4.0, 0.12], "hit": [-15.0, 0.06], "enemy_death": [-13.0, 0.15], "gore": [-10.0, 0.12],
	"groan": [-19.0, 2.0], "bite": [-16.0, 0.4], "run_scream": [-18.0, 4.0], "wall_hit": [-12.0, 0.25], "tower_hit": [-13.0, 0.2],
	"whistle": [-10.0, 0.3], "acid": [-10.0, 0.12], "sizzle": [-16.0, 0.8], "hiss": [-19.0, 0.6], "spikes": [-6.0, 0.5], "build": [-7.0, 0.5],
	"door": [-8.0, 0.5], "war_horn": [-13.0, 6.0], "boss_roar": [-5.0, 1.0], "boss_step": [-12.0, 0.3], "new_level": [-10.0, 0.3],
	"chest_open": [-8.0, 0.3], "rifle": [-13.0, 0.06], "reload": [-9.0, 0.3], "ricochet": [-13.0, 0.12], "gate_break": [-4.0, 1.0],
	"search": [-10.0, 1.5], "safe": [-7.0, 0.5], "locker": [-8.0, 0.3], "drawer": [-8.0, 0.3], "pickup": [-11.0, 0.08],
	"farm_lost": [-6.0, 2.0], "click_empty": [-12.0, 1.0], "gate_heavy": [-6.0, 1.0], "applause": [-12.0, 2.0], "throw": [-10.0, 0.2], "heal": [-6.0, 1.0], "mortar_shot": [-6.0, 0.3], "mortar_land": [-9.0, 0.3],
	"victory": [-6.0, 1.0], "defeat": [-6.0, 1.0], "truck_in": [-14.0, 2.0], "truck_stop": [-14.0, 2.0], "truck_out": [-14.0, 2.0], "hangar": [-14.0, 2.0],
}
var _real := {}                     # имя → [загруженные записи]

var _players: Array[AudioStreamPlayer] = []
var _next := 0                      # какой плеер из пула использовать следующим
var _last_played := {}              # имя звука → время последнего проигрывания (мс)


func _ready() -> void:
	for id in REAL:
		for f in REAL[id]:
			for ext in ["ogg", "wav", "mp3"]:
				var path := "res://assets/sounds/real/%s.%s" % [f, ext]
				if ResourceLoader.exists(path):
					_real.get_or_add(id, []).append(load(path))
					break
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"          # ИЗМЕНЕНО (23:49): через шину эффектов — выключается в ⚙
		add_child(player)
		_players.append(player)


# name — имя звука из SOUNDS; pitch_spread — насколько случайно менять высоту (±)
func play(sound_name: String, pitch_spread: float = 0.08) -> void:
	var wanted := sound_name
	if not SOUNDS.has(sound_name) and not _real.has(sound_name):
		sound_name = STAND_IN.get(sound_name, "")
		if sound_name == "":
			return                                    # записи ещё нет — просто тишина
	# громкость и «не чаще чем»: свои, а у новых звуков — как у похожего старого
	var data: Array = SOUNDS.get(sound_name, SOUNDS["hit"])
	if _real.has(sound_name):
		if sound_name == "flame":                     # струя огня звучит непрерывно, а не «очередями» (см. _hold_flame)
			_hold_flame()
			return
		var mix: Array = REAL_MIX.get(sound_name, [-10.0, 0.1])
		data = [null, mix[0], mix[1]]

	# Не чаще, чем раз в data[2] секунд (иначе 20 одинаковых звуков сливаются в шум)
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound_name, -100000)) < int(data[2] * 1000.0):
		return
	_last_played[sound_name] = now

	# Берём следующий плеер по кругу (если он ещё играет — просто перебиваем)
	var player := _players[_next]
	_next = (_next + 1) % POOL_SIZE
	player.stream = (_real[sound_name] as Array).pick_random() if _real.has(sound_name) else data[0]
	player.volume_db = data[1]
	player.pitch_scale = 1.0 + randf_range(-pitch_spread, pitch_spread)
	player.play()


# НЕПРЕРЫВНЫЙ ОГНЕМЁТ (ИЗМЕНЕНО 26.12.2026, 12:35, новые функции). Огнемёт зовёт play("flame") несколько раз в секунду. Если каждый раз
#   начинать запись сначала, получится «тр-тр-тр». Поэтому здесь один плеер с петлёй: пока зовут — рычит, не звали 0.5 с — струя
#   срывается. В начале — запал и «вуф», в конце — догорающие капли.
var _flame: AudioStreamPlayer
var _flame_last := 0

func _hold_flame() -> void:
	_flame_last = Time.get_ticks_msec()
	if _flame == null:
		_flame = AudioStreamPlayer.new()
		_flame.bus = "SFX"
		_flame.stream = _real["flame"][0]
		_flame.volume_db = REAL_MIX["flame"][0]
		_flame.finished.connect(func():
			if Time.get_ticks_msec() - _flame_last < 500:
				_flame.play())
		add_child(_flame)
	if not _flame.playing:
		play("flame_start")
		_flame.play()


func _process(_delta: float) -> void:
	if _flame and _flame.playing and Time.get_ticks_msec() - _flame_last > 500:
		_flame.stop()
		play("flame_end")
