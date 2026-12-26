# lock_badge.gd — ИЗМЕНЕНО 25.12.2026, 23:30 (новый файл): ЗАМОЧЕК на вкладке, которая ещё закрыта.
# Рисуем кодом, а не картинкой: он маленький, а нарисованное кодом чёткое на любом экране.
extends Control

func _init() -> void:
	custom_minimum_size = Vector2(34, 38)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE      # нажатия проходят сквозь замок на кнопку вкладки


# _draw() Godot зовёт сам, один раз, — результат запоминается и каждый кадр заново не считается.
func _draw() -> void:
	var gold := Color(1.0, 0.78, 0.25)
	var dark := Color(0.08, 0.06, 0.05)
	# дужка: сначала толстая тёмная дуга (обводка), поверх — тонкая светлая. PI…TAU = верхняя половина круга
	draw_arc(Vector2(17, 15), 9.0, PI, TAU, 16, dark, 9.0)
	draw_arc(Vector2(17, 15), 9.0, PI, TAU, 16, Color(0.85, 0.87, 0.9), 4.0)
	# корпус: тёмный прямоугольник побольше и золотой поменьше → получается обводка
	draw_rect(Rect2(2, 14, 30, 23), dark)
	draw_rect(Rect2(5, 17, 24, 17), gold)
	draw_rect(Rect2(5, 17, 24, 5), Color(1.0, 0.92, 0.6))   # блик сверху
	# замочная скважина
	draw_circle(Vector2(17, 24), 3.2, dark)
	draw_rect(Rect2(15.6, 25, 2.8, 6), dark)
