# bld_part.gd — ИЗМЕНЕНО 29.12.2026, 17:30 (новый файл; Никита: «у каждого здания что-то крутится, поднимает, двигается»).
# ДВИЖУЩАЯСЯ ЧАСТЬ ЗДАНИЯ (задание 26: верхняя строка листа ChatGPT — вентилятор, кран, рука-робот, прожектор…).
# Скрипт вешается прямо на узел части. Заодно это защищает часть от склейки (mesh_merge пропускает узлы со скриптом) —
#   иначе её склеило бы со зданием в одну неподвижную сетку.
# Режимы:
#   "spin"  — крутится вокруг своей вертикали (вентилятор, радар, колпак вентиляции);
#   "sway"  — поворачивается туда-обратно на ±amp градусов (прожектор, кран, рука-робот, флюгер);
#   "slide" — ездит вдоль оси X туда-обратно на ±amp метров (тележка кран-балки).
extends Node3D

var mode := "spin"
var speed := 2.0          # spin: радиан в секунду
var amp := 45.0           # sway: градусы; slide: метры (в координатах модели)
var period := 6.0         # sway/slide: секунд на полный цикл
var axis := "x"           # slide: вдоль какой оси ездит — "x" (поперёк здания) или "z" (вглубь). ИЗМЕНЕНО 18:40: балка фермы ездит вглубь
var _t := 0.0
var _rest_rot := 0.0
var _rest_x := 0.0
var _rest_z := 0.0


func _ready() -> void:
	_rest_rot = rotation.y
	_rest_x = position.x
	_rest_z = position.z
	_t = randf() * period          # здания одного вида не двигаются синхронно


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	match mode:
		"spin":
			# ИЗМЕНЕНО 29.12.2026 21:25: axis = "z" — крутится вокруг оси «вперёд» (ветряк рынка), иначе вокруг вертикали
			if axis == "z":
				rotation.z += speed * delta
			else:
				rotation.y += speed * delta
		"sway":
			# синус даёт плавный разворот с замедлением на краях — как у настоящего механизма
			rotation.y = _rest_rot + deg_to_rad(amp) * sin(TAU * _t / period)
		"slide":
			if axis == "z":
				position.z = _rest_z + amp * sin(TAU * _t / period)
			else:
				position.x = _rest_x + amp * sin(TAU * _t / period)
