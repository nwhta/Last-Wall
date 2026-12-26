# music.gd — ИЗМЕНЕНО 26.12.2026, 15:08 (новый файл; Никита: «спокойная мелодия на главном экране, музыка при старте боя»).
#
# МУЗЫКА ИГРЫ. Autoload «Music»: живёт всё время, поэтому мелодия не обрывается при смене сцены, а плавно перетекает.
#   Music.mood("menu") — главный экран;  "battle" — бой;  "raid" — вылазка;  "boss" — босс;  "" — тишина.
# Файлы — assets/sounds/music/ (заказ ChatGPT, задание 7, часть C). Файла ещё нет — просто тишина, ошибок не будет.
extends Node

const TRACKS := {"menu": "t7_music_menu", "start": "t7_music_start", "battle": "t7_music_battle", "raid": "t7_music_raid", "boss": "t7_music_boss"}
const VOLUME := -13.0                # тихо: музыка — фон, выстрелы и зомби важнее
const FADE := 1.6                    # секунд на плавную смену

var _now := ""                       # что играет сейчас
var _player: AudioStreamPlayer


# Музыка идёт через шину Music (её выключает переключатель в настройках) и не останавливается на паузе.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# Сменить настроение. Прежняя мелодия тает, новая нарастает. То же самое ещё раз — ничего не делаем (не начинать сначала).
func mood(name: String) -> void:
	if name == _now:
		return
	_now = name
	if _player:
		var old := _player
		var tw := old.create_tween()
		tw.tween_property(old, "volume_db", -50.0, FADE)
		tw.tween_callback(old.queue_free)
		_player = null
	if name == "battle" and _load("start"):          # бой начинается с короткого вступления, за ним — основная тема
		_play(_load("start"), false)
		_player.finished.connect(func():
			if _now == "battle" and _load("battle"):
				_play(_load("battle"), true))
	elif name != "" and _load(name):
		_play(_load(name), true)


func _load(name: String) -> AudioStream:
	for ext in ["ogg", "mp3", "wav"]:
		var path := "res://assets/sounds/music/%s.%s" % [TRACKS[name], ext]
		if ResourceLoader.exists(path):
			return load(path)
	return null


# loop — играть по кругу: доиграла — начать снова.
func _play(stream: AudioStream, loop: bool) -> void:
	if _player and is_instance_valid(_player):
		_player.queue_free()
	_player = AudioStreamPlayer.new()
	_player.stream = stream
	_player.bus = "Music"
	_player.volume_db = -40.0
	add_child(_player)
	_player.play()
	_player.create_tween().tween_property(_player, "volume_db", VOLUME, FADE * 0.6)
	if loop:
		_player.finished.connect(_player.play)
