# main.gd
# ГЛАВНАЯ СЦЕНА: «соединяет» части игры между собой
# и (временно) расставляет препятствия, чтобы было видно тени от факела.
extends Node3D

# @onready — переменная получит значение, когда сцена загрузится.
# $Player — короткая запись get_node("Player") (путь от этого узла).
@onready var player: CharacterBody3D = $Player
@onready var joystick: FloatingJoystick = $UI/Joystick  # ИЗМЕНЕНО: новое имя класса (было VirtualJoystick)
@onready var camera: Camera3D = $Camera3D
@onready var props: Node3D = $Props
@onready var fps_label: Label = $UI/FpsLabel
@onready var ground_mesh: MeshInstance3D = $Ground/Mesh  # ИЗМЕНЕНО: нужен, чтобы покрасить землю в клетку


func _ready() -> void:
	# 1. Связываем части: игрок слушает джойстик, камера следит за игроком.
	player.joystick = joystick
	camera.target = player
	# 2. Временные препятствия (потом заменим на модели из models.md).
	_spawn_props(25)
	# 3. ИЗМЕНЕНО: земля в клетку — без рисунка на земле движение не видно,
	#    потому что камера всё время держит героя в центре экрана.
	_make_checker_ground()
	# 4. ИЗМЕНЕНО: крупный шрифт отладки — на телефоне 16px не прочитать.
	fps_label.add_theme_font_size_override("font_size", 30)


func _process(_delta: float) -> void:
	# ИЗМЕНЕНО: кроме FPS выводим отладку —
	#   Joy — что выдаёт джойстик (если 0.00 при касании → палец не доходит до кода);
	#   Pos — координаты героя в мире X и Z (если меняются → герой ходит).
	var joy: Vector2 = joystick.output
	var pos: Vector3 = player.global_position
	fps_label.text = "FPS: %d\nJoy: (%.2f, %.2f)\nPos: (%.1f, %.1f)" % [
		Engine.get_frames_per_second(), joy.x, joy.y, pos.x, pos.z]


# ВРЕМЕННО: расставляем случайные ящики и столбы из примитивов Godot.
# count — сколько штук.
func _spawn_props(count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345  # фиксированный seed → расстановка каждый раз одинаковая

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.45, 0.42, 0.38)

	for i in count:
		# --- Где поставить: случайный угол и расстояние от центра ---
		# Не ближе 4 м к старту, чтобы не застрять внутри ящика.
		var angle: float = rng.randf() * TAU
		var dist: float = rng.randf_range(4.0, 25.0)
		var pos := Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)

		# --- Какой формы: ящик или высокий столб ---
		var size: Vector3
		if rng.randf() < 0.5:
			size = Vector3(rng.randf_range(0.8, 2.0), rng.randf_range(0.8, 1.6), rng.randf_range(0.8, 2.0))
		else:
			size = Vector3(0.5, rng.randf_range(2.5, 4.0), 0.5)

		# --- Собираем препятствие: тело + видимая форма + форма столкновения ---
		var body := StaticBody3D.new()          # неподвижное тело (стена, ящик)
		body.position = pos + Vector3(0.0, size.y / 2.0, 0.0)  # поднимаем, чтобы стоял НА земле
		body.rotation.y = rng.randf() * TAU

		var mesh_instance := MeshInstance3D.new()  # то, что ВИДНО
		var box_mesh := BoxMesh.new()
		box_mesh.size = size
		mesh_instance.mesh = box_mesh
		mesh_instance.material_override = material

		var collision := CollisionShape3D.new()    # то, обо что УДАРЯЮТСЯ
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		collision.shape = box_shape

		body.add_child(mesh_instance)
		body.add_child(collision)
		props.add_child(body)


# ИЗМЕНЕНО (новая функция): красим землю в «шахматную доску» клетками 2×2 м.
# Текстуру рисуем прямо в коде (2×2 пикселя), картинка-файл не нужна.
func _make_checker_ground() -> void:
	var light_cell := Color(0.26, 0.28, 0.23)
	var dark_cell := Color(0.17, 0.19, 0.15)

	# Картинка 2×2: светлый-тёмный / тёмный-светлый = одна «шахматная» плитка
	var img := Image.create_empty(2, 2, false, Image.FORMAT_RGB8)
	img.set_pixel(0, 0, light_cell)
	img.set_pixel(1, 1, light_cell)
	img.set_pixel(1, 0, dark_cell)
	img.set_pixel(0, 1, dark_cell)

	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(img)
	# NEAREST — без сглаживания, иначе 2×2 пикселя размоются в серое пятно
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	# Повторяем плитку 20 раз: земля 80 м → 40 клеток по 2 м
	material.uv1_scale = Vector3(20.0, 20.0, 1.0)
	ground_mesh.material_override = material
