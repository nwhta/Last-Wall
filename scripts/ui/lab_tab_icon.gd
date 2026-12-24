# ИЗМЕНЕНО 24.12, 21:00 (Никита: «вместо кнопок — нарисованная колба и книжка, с анимацией при наведении»).
# Вкладка лаборатории без кнопки: сама картинка рисуется кодом (_draw), поэтому не нужны PNG.
#   kind = "flask" — научная колба. Наведение: медленно наклоняется на 12°, жидкость бурлит пузырьками.
#                    Фон под ней — синий круг (Никита: «выдели синим»).
#   kind = "book"  — бестиарий. Наведение: обложка не спеша раскрывается, страницы светятся.
# На телефоне нет «наведения», поэтому выбранная вкладка тоже немного «живёт»
# (колба бурлит, книга приоткрыта), а нажатие запускает анимацию до конца.
extends Control
# (без class_name: hub подключает файл через preload — не нужен переимпорт редактора)

signal pressed

var kind := "flask"
var selected := false

var _hover := 0.0        # 0..1 — плавно растёт, пока курсор над иконкой (анимация «не резко»)
var _hover_on := false
var _time := 0.0
var _bubbles: Array = [] # пузырьки колбы: {x, y, r, v}


# Создать иконку нужного вида и размера.
static func make(k: String, sel: bool, size_px := 120.0) -> Control:
	var ic = load("res://scripts/ui/lab_tab_icon.gd").new()
	ic.kind = k
	ic.selected = sel
	ic.custom_minimum_size = Vector2(size_px, size_px)
	ic.mouse_filter = Control.MOUSE_FILTER_STOP
	ic.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return ic


func _ready() -> void:
	mouse_entered.connect(func(): _hover_on = true)
	mouse_exited.connect(func(): _hover_on = false)
	tooltip_text = tr("Research") if kind == "flask" else tr("Bestiary")


# Клик/тап: сообщаем наружу. Сам hub перестраивает окно и создаёт иконки заново.
func _gui_input(e: InputEvent) -> void:
	if (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed) \
			or (e is InputEventScreenTouch and not e.pressed):
		pressed.emit()
		accept_event()


# Каждый кадр: двигаем «наведение» к цели (медленно — ~0.6 с), двигаем пузырьки, перерисовываем.
func _process(delta: float) -> void:
	_time += delta
	var goal := 1.0 if _hover_on else (0.35 if selected else 0.0)
	_hover = move_toward(_hover, goal, delta * 1.6)
	if kind == "flask":
		_update_bubbles(delta)
	queue_redraw()


# Пузырьки рождаются на дне жидкости, всплывают и лопаются у поверхности.
# Чем сильнее «наведение», тем чаще и быстрее они идут — это и есть «бурление».
func _update_bubbles(delta: float) -> void:
	var rate := 2.0 + 22.0 * _hover            # пузырей в секунду
	if randf() < rate * delta:
		_bubbles.append({"x": randf_range(-0.22, 0.22), "y": 0.36, "r": randf_range(0.018, 0.045),
			"v": randf_range(0.18, 0.32) * (0.6 + _hover)})
	for b in _bubbles:
		b.y -= b.v * delta
		b.x += sin(_time * 7.0 + b.r * 90.0) * 0.02 * delta   # чуть виляют
	_bubbles = _bubbles.filter(func(b): return b.y > 0.02)    # у поверхности (y≈0) — лопнули


func _draw() -> void:
	var s: float = min(size.x, size.y)
	var c := size * 0.5
	if kind == "flask":
		_draw_flask(c, s)
	else:
		_draw_book(c, s)


# --- КОЛБА -------------------------------------------------------------------------------
# Координаты внутри функции — доли размера s, центр (0,0). draw_set_transform поворачивает
# весь рисунок вокруг центра — так получается наклон на 12°.
func _draw_flask(c: Vector2, s: float) -> void:
	# синий фон (у выбранной вкладки ярче)
	var bg_a := 0.95 if selected else 0.55
	draw_circle(c, s * 0.48, Color(0.08, 0.2, 0.45, bg_a))
	draw_arc(c, s * 0.48, 0, TAU, 48, Color(0.35, 0.6, 1.0, 0.5 + 0.5 * _hover), 3.0, true)
	# наклон 12° (плавно), плюс лёгкое покачивание ±2°, пока курсор держится на колбе
	var tilt := deg_to_rad(12.0 + 2.0 * sin(_time * 1.5)) * _ease(_hover)
	draw_set_transform(c, tilt, Vector2(s, s))
	# стекло: горлышко + конус (колба Эрленмейера)
	var glass := PackedVector2Array([Vector2(-0.07, -0.34), Vector2(0.07, -0.34), Vector2(0.07, -0.1),
		Vector2(0.27, 0.3), Vector2(0.24, 0.36), Vector2(-0.24, 0.36), Vector2(-0.27, 0.3), Vector2(-0.07, -0.1)])
	draw_colored_polygon(glass, Color(0.75, 0.9, 1.0, 0.18))
	# жидкость: нижняя часть конуса. Поверхность чуть колышется при бурлении.
	var wob := sin(_time * 9.0) * 0.012 * _hover
	var liquid := PackedVector2Array([Vector2(-0.16, 0.08 + wob), Vector2(0.16, 0.08 - wob),
		Vector2(0.27, 0.3), Vector2(0.24, 0.36), Vector2(-0.24, 0.36), Vector2(-0.27, 0.3)])
	var lc := Color(0.25, 1.0, 0.55).lerp(Color(0.5, 1.0, 0.7), _hover * 0.5)
	draw_colored_polygon(liquid, lc)
	# пузырьки (координаты y: 0.36 — дно, 0.08 — поверхность)
	for b in _bubbles:
		var y: float = lerp(0.08, 0.36, b.y / 0.36)
		draw_circle(Vector2(b.x * (0.4 + b.y), y), b.r, Color(0.85, 1.0, 0.9, 0.85))
	# контур стекла и блик
	var outline := glass.duplicate()
	outline.append(glass[0])
	draw_polyline(outline, Color(0.85, 0.95, 1.0), 0.025, true)
	draw_line(Vector2(-0.1, -0.37), Vector2(0.1, -0.37), Color(0.85, 0.95, 1.0), 0.04, true)
	draw_line(Vector2(-0.17, 0.12), Vector2(-0.21, 0.27), Color(1, 1, 1, 0.55), 0.02, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --- КНИГА -------------------------------------------------------------------------------
# Плоский рисунок, но раскрытие похоже на 3D: обложка — прямоугольник, ширина которого
# умножается на cos(угла). На 90° она «ребром», дальше переворачивается налево — видна изнанка.
func _draw_book(c: Vector2, s: float) -> void:
	var open := _ease(_hover)                         # 0 закрыта, 1 раскрыта
	var bw := s * 0.34                                 # ширина одной половины книги
	var bh := s * 0.62
	var top := c.y - bh * 0.5
	# свечение раскрытых страниц
	if open > 0.05:
		for i in 4:
			draw_circle(c, s * (0.22 + 0.07 * i), Color(1.0, 0.8, 0.35, 0.09 * open))
	# правая половина: стопка страниц
	draw_rect(Rect2(c.x, top + 3, bw, bh - 6), Color(0.93, 0.88, 0.74))
	for i in 5:
		var ly := top + bh * (0.25 + 0.12 * i)
		draw_line(Vector2(c.x + bw * 0.15, ly), Vector2(c.x + bw * 0.85, ly), Color(0.5, 0.4, 0.3, 0.6 * open), 2.0)
	# левая половина страниц появляется, когда обложка ушла влево
	# обложка
	var ang := open * PI * 0.92
	var cw := bw * cos(ang)                            # >0 справа, <0 — уже слева
	var cover := Rect2(c.x + min(0.0, cw), top, abs(cw), bh)
	var outside := cw >= 0.0
	draw_rect(cover, Color(0.42, 0.12, 0.08) if outside else Color(0.3, 0.08, 0.05))
	draw_rect(cover, Color(0.75, 0.55, 0.25), false, 3.0)
	if outside and cw > bw * 0.4:
		# тиснение на закрытой обложке: череп-кружок и рамка
		var mc := Vector2(c.x + cw * 0.5, c.y)
		draw_circle(mc, bw * 0.2, Color(0.85, 0.7, 0.35))
		draw_circle(mc + Vector2(-bw * 0.07, -bw * 0.03), bw * 0.05, Color(0.42, 0.12, 0.08))
		draw_circle(mc + Vector2(bw * 0.07, -bw * 0.03), bw * 0.05, Color(0.42, 0.12, 0.08))
	# левые страницы рисуем ПОВЕРХ раскрытой обложки (иначе изнанка обложки их закрывает);
	# ширина растёт вместе с обложкой
	if not outside:
		var pw: float = abs(cw) - 5.0
		draw_rect(Rect2(c.x - pw, top + 3, pw, bh - 6), Color(0.93, 0.88, 0.74))
		draw_circle(Vector2(c.x - pw * 0.5, c.y - bh * 0.12), pw * 0.24, Color(0.55, 0.15, 0.1, 0.7 * open))  # «фото» монстра
		for i in 3:
			var ly := top + bh * (0.6 + 0.1 * i)
			draw_line(Vector2(c.x - pw * 0.85, ly), Vector2(c.x - pw * 0.15, ly), Color(0.5, 0.4, 0.3, 0.6), 2.0)
	# корешок
	draw_rect(Rect2(c.x - 4, top - 2, 8, bh + 4), Color(0.3, 0.08, 0.05))
	if selected:
		draw_line(Vector2(c.x - bw, top + bh + 10), Vector2(c.x + bw, top + bh + 10), Color(1.0, 0.8, 0.35), 4.0)


# Плавное начало и конец движения (smoothstep) — анимация не дёргается.
func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)
