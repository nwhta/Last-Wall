# threat_gauge.gd — ИЗМЕНЕНО 24.12.2026, 04:55 (Никита: «угрозу показывать кругляшком возле портрета,
#   который заполняется оранжевой жидкостью; только на экране базы»).
# Круглая «колба»: тёмное дно, оранжевая жидкость до уровня угрозы, поверхность жидкости колышется
#   (две синусоиды бегут навстречу), стеклянный блик и латунный ободок. Посередине — «64%».
# Рисуется сам (_draw) каждый кадр — это 1 маленький элемент, на скорость не влияет.
# Нажатие — сигнал pressed (hub.gd открывает окошко: волны, скорость роста, «Вылазка»).
extends Control

signal pressed

var value := 0.0          # 0…100 — куда стремится уровень
var _shown := -1.0        # ИЗМЕНЕНО 05:45: что показано сейчас — плавно догоняет value (жидкость «уходит»)
var _t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(66, 66) if Style.TOY else Vector2(78, 78)   # ИЗМЕНЕНО 28.12.2026: манометр чуть крупнее — видна шкала
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _process(delta: float) -> void:
	_t += delta
	if _shown < 0.0:
		_shown = value
	_shown = move_toward(_shown, value, 25.0 * delta)
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
		pressed.emit()
		accept_event()


# ИЗМЕНЕНО 28.12.2026, 22:20 (задание 17): в реалистичном стиле — стальной манометр icon_threat_badge (шкала зелёный→красный
#   нарисована на картинке), а стрелку и проценты рисует код. Угол стрелки: шкала идёт дугой по верху циферблата —
#   от 200° (слева) через 270° (верх) до 340° (справа); в экранных координатах ось Y смотрит вниз, поэтому 270° — это верх.
#   Стрелка чуть дрожит (как у настоящего манометра под давлением), сильнее — когда угроза высокая.
const BADGE := preload("res://assets/ui/icons/icon_threat_badge.png")

func _draw_badge() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0
	draw_texture_rect(BADGE, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false)
	var k := clampf(_shown / 100.0, 0.0, 1.0)
	var shake := sin(_t * 23.0) * 0.015 * (0.3 + k)
	var ang := deg_to_rad(lerpf(200.0, 340.0, k)) + shake
	var tip := c + Vector2.from_angle(ang) * r * 0.58
	draw_line(c, tip, Color(0.85, 0.12, 0.08), maxf(2.0, r * 0.07), true)
	draw_circle(c, r * 0.1, Color(0.12, 0.12, 0.13))
	draw_circle(c, r * 0.05, Color(0.6, 0.6, 0.62))
	var font := get_theme_default_font()
	var txt := "%d%%" % roundi(_shown)
	var fs := maxi(12, roundi(r * 0.34))
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(font, Vector2(c.x - tw / 2.0, c.y + r * 0.55), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color.BLACK)
	draw_string(font, Vector2(c.x - tw / 2.0, c.y + r * 0.55), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.9, 0.7))


func _draw() -> void:
	if not Style.TOY:
		_draw_badge()
		return
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 4.0
	draw_circle(c, r + 3.0, Color(0.42, 0.33, 0.18))            # латунный ободок
	draw_circle(c, r, Color(0.06, 0.05, 0.05))                  # пустая колба
	# жидкость: многоугольник — снизу по дуге круга, сверху волнистая линия на высоте level
	var level := c.y + r - 2.0 * r * clampf(_shown / 100.0, 0.0, 1.0)
	# ИЗМЕНЕНО 24.12, 21:40 (найдено при проверке: «Invalid polygon data, triangulation failed» каждый кадр):
	#   у краёв круга верх жидкости совпадал с низом — точки-дубли, многоугольник нулевой толщины.
	#   Теперь берём только те столбцы, где слой жидкости толще 0.5 px; верх идёт слева направо, низ — обратно.
	var pts := PackedVector2Array()
	var bottom := PackedVector2Array()
	var n := 28
	for i in n + 1:
		var x := c.x - r * 0.98 + 1.96 * r * i / n
		# ИЗМЕНЕНО 05:45 (Никита: «жидкость бурлит»): поверхность неспокойная — три волны + «всплески»
		var y := level + sin(_t * 4.0 + i * 0.6) * 2.0 + sin(_t * 2.7 - i * 0.9) * 1.5 + sin(_t * 9.0 + i * 1.7) * 0.8
		var dx := x - c.x
		var half_chord := sqrt(maxf(r * r - dx * dx, 0.0))
		y = maxf(y, c.y - half_chord)                               # не выше круга
		var yb := c.y + half_chord
		if yb - y > 0.5:
			pts.append(Vector2(x, y))
			bottom.append(Vector2(x, yb))
	for i in range(bottom.size() - 1, -1, -1):                      # низ — по дуге, справа налево
		pts.append(bottom[i])
	var hot := _shown / 100.0
	var liquid := Color(1.0, 0.55, 0.1).lerp(Color(0.85, 0.12, 0.05), clampf((hot - 0.5) * 2.0, 0.0, 1.0))
	if value > 0.5 and pts.size() >= 4:
		draw_colored_polygon(pts, liquid)
	# пузырьки
	for k in 9:
		var speed := 10.0 + (k % 3) * 6.0
		var bx := c.x + sin(k * 2.3 + _t * 0.7) * r * 0.6
		var by := c.y + r - fmod(_t * speed + k * 11.0, 2.0 * r * hot + 0.01)
		if by > level + 2.0:
			draw_circle(Vector2(bx, by), 1.2 + (k % 3) * 0.6, Color(1.0, 0.9, 0.55, 0.55))
	# стеклянный блик
	draw_arc(c, r - 3.0, deg_to_rad(200), deg_to_rad(250), 10, Color(1, 1, 1, 0.35), 3.0, true)
	draw_arc(c, r, 0, TAU, 40, Color(0.15, 0.12, 0.08), 2.0, true)
	# процент
	var font := get_theme_default_font()
	var txt := "%d%%" % roundi(_shown)
	var fs := 17
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(font, Vector2(c.x - tw / 2.0, c.y + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(c.x - tw / 2.0, c.y + fs * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.95, 0.85))
