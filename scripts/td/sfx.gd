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
	"explosion":   [preload("res://assets/sounds/explosion.wav"), -6.0, 0.12],
}

var _players: Array[AudioStreamPlayer] = []
var _next := 0                      # какой плеер из пула использовать следующим
var _last_played := {}              # имя звука → время последнего проигрывания (мс)


func _ready() -> void:
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.bus = "SFX"          # ИЗМЕНЕНО (23:49): через шину эффектов — выключается в ⚙
		add_child(player)
		_players.append(player)


# name — имя звука из SOUNDS; pitch_spread — насколько случайно менять высоту (±)
func play(sound_name: String, pitch_spread: float = 0.08) -> void:
	if not SOUNDS.has(sound_name):
		push_warning("Нет звука: " + sound_name)
		return
	var data: Array = SOUNDS[sound_name]

	# Не чаще, чем раз в data[2] секунд (иначе 20 одинаковых звуков сливаются в шум)
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound_name, -100000)) < int(data[2] * 1000.0):
		return
	_last_played[sound_name] = now

	# Берём следующий плеер по кругу (если он ещё играет — просто перебиваем)
	var player := _players[_next]
	_next = (_next + 1) % POOL_SIZE
	player.stream = data[0]
	player.volume_db = data[1]
	player.pitch_scale = 1.0 + randf_range(-pitch_spread, pitch_spread)
	player.play()
