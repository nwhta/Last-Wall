# torch_light.gd
# ЖИВОЙ ОГОНЬ: свет факела не горит ровно, а слегка «дышит» и мерцает.
# Висит на узле OmniLight3D (свет во все стороны = КРУГ света).
extends OmniLight3D

@export var base_energy: float = 2.0       # основная яркость
@export var flicker_strength: float = 0.25 # сила мерцания (0.25 = ±25%)
@export var flicker_speed: float = 6.0     # скорость мерцания

# FastNoiseLite — генератор «плавного шума». В отличие от randf(),
# соседние значения похожи друг на друга → мерцание мягкое, а не «стробоскоп».
var _noise := FastNoiseLite.new()
var _time: float = 0.0


func _ready() -> void:
	_noise.seed = randi()   # у каждого факела своё мерцание
	_noise.frequency = 0.5


# _process() — вызывается каждый КАДР (для визуальных эффектов).
func _process(delta: float) -> void:
	_time += delta * flicker_speed
	# get_noise_1d возвращает число от -1 до 1
	var n: float = _noise.get_noise_1d(_time)
	light_energy = base_energy * (1.0 + n * flicker_strength)
