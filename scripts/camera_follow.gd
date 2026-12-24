# camera_follow.gd
# КАМЕРА 3/4: висит сверху-сзади героя под постоянным углом
# и плавно следует за ним. Камера НЕ вращается — только перемещается.
extends Camera3D

# Смещение камеры относительно героя (в метрах):
#   y = 11 — высота, z = 7 — отъезд «назад» (к игроку).
# Чем больше y по сравнению с z — тем более «сверху» вид.
@export var offset: Vector3 = Vector3(0.0, 11.0, 7.0)
@export var smooth: float = 8.0  # чем больше, тем «жёстче» камера держится за героем

var target: Node3D  # за кем следим — выставляет main.gd


func _ready() -> void:
	# Один раз выставляем угол: камера стоит в точке offset и смотрит в (0,0,0).
	# Так как дальше мы только двигаем камеру, угол сохраняется навсегда.
	look_at_from_position(offset, Vector3.ZERO, Vector3.UP)


func _physics_process(delta: float) -> void:
	if target == null:
		return
	var wanted: Vector3 = target.global_position + offset
	# Плавное следование. 1 - exp(-smooth * delta) — формула, которая
	# работает одинаково на любом FPS (на слабом и сильном телефоне).
	global_position = global_position.lerp(wanted, 1.0 - exp(-smooth * delta))
