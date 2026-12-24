# red_button.gd — ИЗМЕНЕНО 24.12.2026, 22:30 (новый файл; Никита: «шестерёнка не должна двигаться, и там вообще
#   должна быть не шестерёнка, а красная кнопка — как у пилотов: открывают крышку и жмут красную кнопку»).
#
# КНОПКА НАСТРОЕК «КАК У ПИЛОТОВ»: стальная пластина с 4 винтами, на ней красная грибовидная кнопка,
#   сверху — откидная защитная крышка в жёлто-чёрную полоску (прозрачная, кнопку видно сквозь неё).
# Стоит НЕПОДВИЖНО. При нажатии:
#   1) крышка откидывается вверх (0.12 с) — щелчок;
#   2) кнопка «вдавливается» (темнеет и уменьшается) — и только после этого вызывается действие (pressed);
#   3) через полсекунды крышка сама закрывается.
# Рисуется в _draw (без картинок): пара кругов, прямоугольников и линий.
extends Control

signal pressed

var _open := 0.0          # 0 — крышка закрыта … 1 — откинута
var _push := 0.0          # 0 — кнопка поднята … 1 — вдавлена
var _busy := false
# ИЗМЕНЕНО 24.12, 23:55 (Никита: «запроси у ChatGPT картинки этой кнопки» — задание 4, часть A):
#   если в assets/ui/ лежат 3 кадра от ChatGPT — рисуем ими (закрыта / открыта / вдавлена),
#   если их ещё нет — рисуем кнопку кодом, как сейчас.
var _frames := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(64, 64)
	for f in ["closed", "open", "pressed"]:
		var path := "res://assets/ui/ui_red_button_%s.png" % f
		if ResourceLoader.exists(path):
			_frames[f] = load(path)


func _gui_input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if tap and not _busy:
		accept_event()
		_press()


# Последовательность анимации через Tween: каждое tween_property ждёт предыдущее (по очереди).
func _press() -> void:
	_busy = true
	var tw := create_tween()
	tw.tween_method(func(v): _open = v; queue_redraw(), 0.0, 1.0, 0.12)          # крышка вверх
	tw.tween_method(func(v): _push = v; queue_redraw(), 0.0, 1.0, 0.07)          # кнопку вниз
	tw.tween_callback(func(): pressed.emit())                                     # действие
	tw.tween_method(func(v): _push = v; queue_redraw(), 1.0, 0.0, 0.1)
	tw.tween_interval(0.4)
	tw.tween_method(func(v): _open = v; queue_redraw(), 1.0, 0.0, 0.15)          # крышка закрывается
	tw.tween_callback(func(): _busy = false)


func _draw() -> void:
	if _frames.size() == 3:
		# кадр по состоянию: вдавлена → pressed, крышка открыта больше чем наполовину → open, иначе closed
		var key := "pressed" if _push > 0.5 else ("open" if _open > 0.5 else "closed")
		draw_texture_rect(_frames[key], Rect2(Vector2.ZERO, size), false)
		return
	var s := minf(size.x, size.y)
	var c := size / 2.0
	# пластина: тёмная сталь с фаской и 4 винтами по углам
	var plate := Rect2(c - Vector2(s, s) * 0.46, Vector2(s, s) * 0.92)
	draw_rect(plate, Color(0.16, 0.16, 0.15))
	draw_rect(plate, Color(0.42, 0.4, 0.36), false, 2.0)
	draw_rect(plate.grow(-3), Color(0.08, 0.08, 0.08), false, 1.0)
	for k in 4:
		var sp := plate.position + Vector2(s * 0.1 if k % 2 == 0 else plate.size.x - s * 0.1, s * 0.1 if k < 2 else plate.size.y - s * 0.1)
		draw_circle(sp, s * 0.035, Color(0.5, 0.48, 0.44))
		draw_line(sp - Vector2(s * 0.025, 0), sp + Vector2(s * 0.025, 0), Color(0.15, 0.15, 0.14), 1.0)
	# кнопка: ободок, красный «гриб», блик; вдавленная — темнее и чуть меньше
	var r := s * 0.24 * (1.0 - 0.08 * _push)
	draw_circle(c, s * 0.29, Color(0.1, 0.1, 0.1))
	draw_circle(c + Vector2(0, s * 0.02), r, Color(0.35, 0.03, 0.03))          # тень снизу кнопки
	draw_circle(c, r, Color(0.85, 0.1, 0.08).darkened(0.35 * _push))
	draw_circle(c - Vector2(r, r) * 0.32, r * 0.35, Color(1, 0.6, 0.55, 0.45 * (1.0 - _push)))   # блик
	# крышка: при _open = 0 закрывает кнопку целиком; откидывается вверх — сжимается по высоте к верхней петле
	var hinge_y := plate.position.y + s * 0.06
	var full_h := s * 0.72
	var h := full_h * (1.0 - _open * 1.15)           # «переворачивается» через петлю: высота уходит в минус
	var top := hinge_y
	var rect := Rect2(c.x - s * 0.34, top, s * 0.68, h) if h >= 0.0 else Rect2(c.x - s * 0.34, top + h, s * 0.68, -h)
	draw_rect(rect, Color(0.9, 0.9, 0.85, 0.16))                                # прозрачный пластик
	# жёлто-чёрная окантовка по краю крышки
	var stripes := 6
	for side in [rect.position.y, rect.end.y - s * 0.07]:
		for k in stripes:
			var col := Color(0.95, 0.75, 0.1) if k % 2 == 0 else Color(0.08, 0.08, 0.08)
			draw_rect(Rect2(rect.position.x + rect.size.x * k / stripes, side, rect.size.x / stripes, minf(s * 0.07, rect.size.y)), col)
	draw_rect(rect, Color(0.95, 0.75, 0.1), false, 2.0)
	draw_rect(Rect2(c.x - s * 0.12, hinge_y - s * 0.03, s * 0.24, s * 0.06), Color(0.55, 0.52, 0.46))   # петля
