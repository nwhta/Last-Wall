# manometer.gd — ИЗМЕНЕНО (21.12.2026, 23:30, новый файл): МАНОМЕТР ДАВЛЕНИЯ ПАРА.
#
# Решение Никиты (23:25): пар — это давление 0…100%, показываем его стрелочным прибором, как на котле.
# Рисуем кодом (_draw), пока ChatGPT не нарисовал картинку прибора:
#   латунный обод → тёмный циферблат → цветная шкала (красная 0–30%, жёлтая 30–60%, зелёная 60–100%)
#   → риски → стрелка → латунная заклёпка в центре.
# Шкала — дуга 240° (от левого-нижнего края через верх к правому-нижнему), как у настоящих манометров.
#
# Чтобы прибор «жил»: стрелка не прыгает, а плавно ДОЕЗЖАЕТ до значения, и чуть-чуть дрожит —
# пар в трубах никогда не стоит на месте. Чем ниже давление, тем сильнее дрожь (котёл «кашляет»).
extends Control

const START := deg_to_rad(150.0)       # угол 0% (в Godot угол 0 = вправо, по часовой — вниз)
const SWEEP := deg_to_rad(240.0)       # вся шкала

var value := 0.0                        # куда должна прийти стрелка (0…100)
var _shown := 0.0                       # где стрелка сейчас
var _time := 0.0


func _init(size_px: float = 30.0) -> void:
	custom_minimum_size = Vector2(size_px, size_px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_time += delta
	_shown = lerpf(_shown, value, 1.0 - exp(-4.0 * delta))
	queue_redraw()                       # перерисовать каждый кадр — стрелка движется


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0
	draw_circle(c, r, Color(0.55, 0.4, 0.16))                    # латунный обод (тёмный край)
	draw_circle(c, r * 0.9, Color(0.86, 0.66, 0.3))               # латунь
	draw_circle(c, r * 0.76, Color(0.1, 0.08, 0.06))              # циферблат
	# цветная шкала — три дуги
	for zone in [[0.0, 0.3, Color(0.85, 0.2, 0.15)], [0.3, 0.6, Color(0.95, 0.75, 0.2)], [0.6, 1.0, Color(0.35, 0.85, 0.45)]]:
		draw_arc(c, r * 0.6, START + SWEEP * zone[0], START + SWEEP * zone[1], 12, zone[2], maxf(r * 0.16, 1.5), true)
	for k in 6:                                                   # риски каждые 20%
		var a := START + SWEEP * k / 5.0
		var dir := Vector2(cos(a), sin(a))
		draw_line(c + dir * r * 0.44, c + dir * r * 0.54, Color(0.9, 0.85, 0.7), maxf(r * 0.06, 1.0), true)
	# стрелка: дрожь = маленький синус; при низком давлении — сильнее
	var shake := sin(_time * 23.0) * 0.6 + sin(_time * 37.0) * 0.4
	var p := clampf(_shown + shake * lerpf(2.5, 0.6, _shown / 100.0), 0.0, 100.0)
	var na := START + SWEEP * p / 100.0
	var tip := c + Vector2(cos(na), sin(na)) * r * 0.62
	draw_line(c, tip, Color(0.95, 0.25, 0.15), maxf(r * 0.09, 1.2), true)
	draw_circle(c, r * 0.14, Color(0.86, 0.66, 0.3))              # заклёпка
