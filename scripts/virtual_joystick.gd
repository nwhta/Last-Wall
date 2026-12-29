# virtual_joystick.gd
# ПЛАВАЮЩИЙ ДЖОЙСТИК: игрок касается экрана В ЛЮБОМ МЕСТЕ —
# там появляется центр джойстика. Тянет палец — получаем направление.
#
# Результат работы — переменная `output` (Vector2):
#   x: -1 (влево) … +1 (вправо)
#   y: -1 (вверх) … +1 (вниз)   ← в экранных координатах Y растёт ВНИЗ
# Длина output = сила наклона (0 … 1): чуть сдвинул палец — герой идёт медленно.
extends Control
# ИЗМЕНЕНО: было class_name VirtualJoystick. В Godot 4.7 появился ВСТРОЕННЫЙ класс
# с таким же именем, и два класса с одним именем существовать не могут
# (ошибка «Class "VirtualJoystick" hides a native class» → скрипт не загружался).
class_name FloatingJoystick

# @export — переменная видна в Инспекторе Godot, её можно менять без кода.
@export var max_distance: float = 120.0  # на сколько пикселей можно оттянуть палец
@export var dead_zone: float = 0.15      # «мёртвая зона»: мелкое дрожание пальца игнорируем
@export var knob_radius: float = 40.0    # размер «ручки» джойстика

var output: Vector2 = Vector2.ZERO       # ← это читает игрок
# ИЗМЕНЕНО 26.12.2026, 23:10 (План 3): касания, начатые внутри этих прямоугольников (кнопка «Огонь»), джойстик не забирает
var blocked: Array = []                  # Array[Rect2] в пикселях экрана

var _touch_index: int = -1               # какой палец управляет (-1 = никакой)
var _base_pos: Vector2 = Vector2.ZERO    # где палец коснулся (центр джойстика)
var _knob_pos: Vector2 = Vector2.ZERO    # где палец сейчас


# _input() — Godot вызывает эту функцию для КАЖДОГО события ввода
# (касание, движение пальца, клавиша...).
func _input(event: InputEvent) -> void:
	# --- 1. Касание или отпускание пальца ---
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1 and not blocked.any(func(r): return r.has_point(event.position)):
			# Первый палец коснулся → запоминаем его и ставим центр джойстика
			_touch_index = event.index
			_base_pos = event.position
			_knob_pos = event.position
			queue_redraw()  # попросить Godot перерисовать (вызовет _draw)
		elif not event.pressed and event.index == _touch_index:
			# НАШ палец отпустили → джойстик исчезает, герой стоит
			_touch_index = -1
			output = Vector2.ZERO
			queue_redraw()

	# --- 2. Палец двигается ---
	# Проверяем index: если на экране 2 пальца, слушаем только «наш».
	elif event is InputEventScreenDrag and event.index == _touch_index:
		var offset: Vector2 = event.position - _base_pos  # вектор: центр → палец
		offset = offset.limit_length(max_distance)          # не дальше края круга
		_knob_pos = _base_pos + offset

		var strength: float = offset.length() / max_distance  # 0 … 1
		if strength < dead_zone:
			output = Vector2.ZERO
		else:
			output = offset / max_distance  # нормируем: длина от 0 до 1
		queue_redraw()


# _draw() — рисуем джойстик простыми кругами (иконки ui_joystick_* подставим позже).
func _draw() -> void:
	if _touch_index == -1:
		return  # палец не касается — ничего не рисуем
	draw_circle(_base_pos, max_distance, Color(1, 1, 1, 0.08))                       # основание
	draw_arc(_base_pos, max_distance, 0.0, TAU, 48, Color(1, 1, 1, 0.3), 3.0, true)  # обводка
	draw_circle(_knob_pos, knob_radius, Color(1, 0.75, 0.45, 0.55))                  # ручка (тёплый цвет)
