# heart_row.gd — ИЗМЕНЕНО 26.12.2026, 15:08 (новый файл; Никита: «считать по сердцам, 10 сердец»): РЯД СЕРДЕЦ вместо полоски здоровья.
# Рисует сам себя: полные, пустые и синие (броня). Когда ChatGPT пришлёт картинки assets/ui/hearts/full.png, empty.png, blue.png —
#   будут они. Перерисовка только при изменении: 10 сердец — это 40 команд рисования, каждый кадр они не нужны.
extends Control

const PX := 30.0                     # размер сердца
const PER_ROW := 10
var _hp := -1
var _max := 0
var _blue := 0
var _pop := 0.0                      # 1 → 0: сколько ещё «подпрыгивает» только что потерянное или вернувшееся сердце
var _tex := {}
# ИЗМЕНЕНО 29.12.2026, 16:40 (сердца переехали в общий HUD): fit_width > 0 — всё в ОДИН ряд шириной не больше fit_width.
#   В панели второй ряд налез бы на ресурсы, поэтому при 12 сердцах каждое просто становится меньше.
var fit_width := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["full", "empty", "blue"]:
		var p := "res://assets/ui/hearts/%s.png" % k
		if ResourceLoader.exists(p):
			_tex[k] = load(p)


func show_hearts(hp: int, max_hp: int, blue: int) -> void:
	if hp == _hp and max_hp == _max and blue == _blue:
		return
	_hp = hp
	_max = max_hp
	_blue = blue
	_pop = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	if _pop > 0.0:
		_pop = maxf(_pop - delta * 4.0, 0.0)
		queue_redraw()


func _draw() -> void:
	var n := _max + _blue
	var px := PX
	var per_row := PER_ROW
	if fit_width > 0.0 and n > 0:
		per_row = n                                   # один ряд
		px = minf(PX, fit_width / n)                  # и сердце меньше, если не влезает
	for i in n:
		var kind := "blue" if i >= _max else ("full" if i < _hp else "empty")
		var at := Vector2((i % per_row) * px + px / 2.0, (i / per_row) * px + px / 2.0)
		var size := px * (1.0 + (0.45 * _pop if i == _hp or i == _hp - 1 else 0.0))
		if _tex.has(kind):
			draw_texture_rect(_tex[kind], Rect2(at - Vector2.ONE * size / 2.0, Vector2.ONE * size), false)
			continue
		_heart(at, size * 0.5, Color(0.04, 0.03, 0.05))      # тёмная обводка — то же сердце, чуть больше
		_heart(at, size * 0.41, {"full": Color(0.95, 0.14, 0.2), "empty": Color(0.22, 0.18, 0.22), "blue": Color(0.3, 0.6, 1.0)}[kind])
		if kind != "empty":
			draw_circle(at + Vector2(-size * 0.17, -size * 0.15), size * 0.075, Color(1, 1, 1, 0.75))   # блик


# СЕРДЦЕ по формуле: x = 16·sin³t, y = 13·cos t − 5·cos 2t − 2·cos 3t − cos 4t. Берём 24 точки по кругу и закрашиваем
func _heart(c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for k in 24:
		var t := TAU * (k + 0.5) / 24.0
		pts.append(c + Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))) * r / 16.0)
	draw_colored_polygon(pts, color)
