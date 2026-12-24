# hud_icon.gd — ИЗМЕНЕНО (18.12.2026, 23:48, новый файл): НАРИСОВАННЫЕ ИКОНКИ ДЛЯ ПОЛОСОК.
# Пока ChatGPT не нарисовал настоящие иконки — рисуем простые фигуры кодом (функция _draw).
#   "wall" — каменная башенка с зубцами и латунной дверью (рядом с полоской HP стены)
#   "xp"   — синий кристалл опыта (рядом с полоской опыта)
# Когда появятся картинки из ChatGPT — заменим на TextureRect с PNG (sketches/ui/icons/…).
extends Control

var kind := "wall"


func _init(icon_kind: String = "wall", size_px: float = 48.0) -> void:
	kind = icon_kind
	custom_minimum_size = Vector2(size_px, size_px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# _draw вызывается Godot, когда надо нарисовать элемент. Координаты — от левого верхнего угла,
# s — размер; все точки считаем в долях от s, чтобы иконка рисовалась в любом размере.
func _draw() -> void:
	var s := minf(size.x, size.y)
	var outline := Color(0.08, 0.06, 0.04)
	match kind:
		"wall":
			var stone := Color(0.62, 0.58, 0.52)
			# корпус башни
			var body := Rect2(s * 0.18, s * 0.32, s * 0.64, s * 0.6)
			draw_rect(body.grow(s * 0.04), outline)
			draw_rect(body, stone)
			# три зубца сверху
			for k in 3:
				var merlon := Rect2(s * (0.18 + k * 0.24), s * 0.14, s * 0.16, s * 0.2)
				draw_rect(merlon.grow(s * 0.04), outline)
				draw_rect(merlon, stone)
			# швы между камнями
			for y in [0.5, 0.68]:
				draw_line(Vector2(s * 0.2, s * y), Vector2(s * 0.8, s * y), stone.darkened(0.3), maxf(1.0, s * 0.03))
			# латунная арка-дверь
			draw_rect(Rect2(s * 0.4, s * 0.62, s * 0.2, s * 0.3), Color(0.82, 0.62, 0.26))
			draw_circle(Vector2(s * 0.5, s * 0.62), s * 0.1, Color(0.82, 0.62, 0.26))
		"xp":
			# кристалл-ромб: тёмный контур, синее тело, светлая грань
			var top := Vector2(s * 0.5, s * 0.08)
			var right := Vector2(s * 0.86, s * 0.42)
			var bottom := Vector2(s * 0.5, s * 0.94)
			var left := Vector2(s * 0.14, s * 0.42)
			draw_colored_polygon(PackedVector2Array([top, right, bottom, left]), outline)
			var k := s * 0.07
			var inner := PackedVector2Array([top + Vector2(0, k), right - Vector2(k, 0), bottom - Vector2(0, k), left + Vector2(k, 0)])
			draw_colored_polygon(inner, Color(0.3, 0.65, 1.0))
			draw_colored_polygon(PackedVector2Array([inner[0], inner[3], Vector2(s * 0.5, s * 0.42)]), Color(0.7, 0.9, 1.0))
