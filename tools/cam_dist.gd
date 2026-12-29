# ИЗМЕНЕНО 28.12.2026: где камера боя и как далеко до стены/дальнего края поля — для порогов экономии анимации
extends SceneTree
var t := 0.0
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	if t > 6.0:
		var cam: Camera3D = root.get_viewport().get_camera_3d()
		print("CAM ", cam.global_position, " fov ", cam.fov, " to wall ", cam.global_position.distance_to(Vector3(0, 0, -2)), " to far ", cam.global_position.distance_to(Vector3(0, 0, -32)), " mid ", cam.global_position.distance_to(Vector3(0, 0, -16)))
		return true
	return false
