# player.gd
# ГЕРОЙ: двигается по земле туда, куда показывает джойстик,
# и плавно поворачивается лицом по направлению движения.
#
# CharacterBody3D — тип тела, которое двигаем МЫ сами (через код),
# а Godot только следит, чтобы оно не проходило сквозь стены.
extends CharacterBody3D

@export var speed: float = 5.0        # скорость, метров в секунду
@export var turn_speed: float = 12.0  # как быстро герой поворачивается

# Ссылку на джойстик выставляет main.gd (главная сцена «соединяет» части).
# Так игрок не зависит от того, где в сцене лежит джойстик.
var joystick: FloatingJoystick  # ИЗМЕНЕНО: новое имя класса (было VirtualJoystick)


# _physics_process() — вызывается с ФИКСИРОВАННОЙ частотой (60 раз/сек).
# Всё, что связано с движением и столкновениями, пишем здесь.
# delta — сколько секунд прошло с прошлого вызова (~0.016).
func _physics_process(delta: float) -> void:
	# --- 1. Читаем ввод ---
	var input_dir: Vector2 = Vector2.ZERO
	if joystick:
		input_dir = joystick.output
	# Для теста на ПК: если джойстик не трогают — читаем стрелки клавиатуры.
	if input_dir == Vector2.ZERO:
		input_dir = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")

	# --- 2. Переводим 2D экран → 3D мир ---
	# Камера смотрит сверху и не вращается, поэтому:
	#   экран X (влево/вправо)  → мир X
	#   экран Y (вверх/вниз)    → мир Z  (вверх по экрану = -Z = «вдаль»)
	# Y мира (высота) = 0: по земле не прыгаем.
	var direction := Vector3(input_dir.x, 0.0, input_dir.y)

	# --- 3. Скорость и движение ---
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y = 0.0
	move_and_slide()  # Godot двигает тело и «скользит» вдоль препятствий

	# --- 4. Поворот лицом к движению ---
	# В Godot «вперёд» у объекта — это -Z.
	# atan2(-x, -z) даёт угол поворота вокруг оси Y, при котором -Z смотрит в direction.
	if direction.length() > 0.01:
		var target_angle: float = atan2(-direction.x, -direction.z)
		# lerp_angle — плавно подтягиваем текущий угол к нужному (без резкого рывка).
		rotation.y = lerp_angle(rotation.y, target_angle, turn_speed * delta)
