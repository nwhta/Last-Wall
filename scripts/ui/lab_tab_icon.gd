# ИЗМЕНЕНО 24.12, 21:00 (Никита: «вместо кнопок — нарисованная колба и книжка, с анимацией при наведении»).
# Вкладка лаборатории без кнопки. ИЗМЕНЕНО 25.12, 19:30: картинки ChatGPT (задание 4, часть G, assets/ui/lab/),
#   а движение — по-прежнему код: наклон колбы, пузырьки, раскрытие книги.
#   kind = "flask" — научная колба. Наведение: медленно наклоняется на 12°, жидкость бурлит пузырьками.
#                    Фон под ней — синий круг (Никита: «выдели синим»).
#   kind = "book"  — бестиарий. Наведение: обложка не спеша раскрывается, страницы светятся.
# На телефоне нет «наведения», поэтому выбранная вкладка тоже немного «живёт»
# (колба бурлит, книга приоткрыта), а нажатие запускает анимацию до конца.
extends Control
# (без class_name: hub подключает файл через preload — не нужен переимпорт редактора)

signal pressed

const DIR := "res://assets/ui/lab/"
# Загружаем один раз при создании файла (preload), а не каждый кадр в _draw
const FLASK_BG := preload(DIR + "flask_bg.png")
const FLASK_GLASS := preload(DIR + "flask_glass.png")
const FLASK_LIQUID := preload(DIR + "flask_liquid.png")
const BUBBLE := preload(DIR + "bubble.png")
const BOOK_GLOW := preload(DIR + "book_glow.png")
const BOOK := [preload(DIR + "book_0.png"), preload(DIR + "book_1.png"), preload(DIR + "book_2.png"), preload(DIR + "book_3.png")]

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
# Слои снизу вверх: синий жетон → жидкость → пузырьки → стекло. Стекло и жидкость нарисованы на холстах одного
# размера, поэтому кладём их в один и тот же квадрат — они совпадают сами. Поворачиваем всё, кроме жетона.
func _draw_flask(c: Vector2, s: float) -> void:
	var dim := 1.0 if selected else 0.7                       # невыбранная вкладка темнее
	draw_texture_rect(FLASK_BG, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(dim, dim, dim).lerp(Color.WHITE, _hover))
	var tilt := deg_to_rad(12.0 + 2.0 * sin(_time * 1.5)) * _ease(_hover)
	var k := s * 0.74                                         # колба меньше жетона — ободок с заклёпками виден
	draw_set_transform(c, tilt, Vector2(k, k))                # дальше координаты от −0.5 до 0.5 (вся картинка)
	var rect := Rect2(-0.5, -0.5, 1.0, 1.0)
	draw_texture_rect(FLASK_LIQUID, rect, false)
	for b in _bubbles:                                        # y: 0.36 — дно, 0 — поверхность
		var y: float = lerpf(0.02, 0.34, b.y / 0.36)
		var r: float = b.r * 1.1
		draw_texture_rect(BUBBLE, Rect2(b.x * (0.5 + b.y) - r, y - r, r * 2.0, r * 2.0), false)
	draw_texture_rect(FLASK_GLASS, rect, false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --- КНИГА -------------------------------------------------------------------------------
# 4 кадра раскрытия. _hover 0…1 растягиваем на 0…3: целая часть — номер кадра, дробная — насколько уже
# проявился следующий. Два кадра накладываем (плавная смена), поэтому 4 картинки выглядят как движение.
# Корешок на всех кадрах в центре картинки; закрытая книга занимает правую половину — сдвигаем её к центру.
func _draw_book(c: Vector2, s: float) -> void:
	var open := _ease(_hover)
	var k := s * 1.25
	draw_texture_rect(BOOK_GLOW, Rect2(c - Vector2(s, s) * 0.6, Vector2(s, s) * 1.2), false, Color(1, 1, 1, 0.25 + 0.75 * open))
	var pos := open * 3.0
	var i := mini(int(pos), 2)
	var shift := Vector2(-k * 0.25 * (1.0 - open), 0)
	var rect := Rect2(c - Vector2(k, k) * 0.5 + shift, Vector2(k, k))
	var dim := 1.0 if selected else 0.8
	var tint := Color(dim, dim, dim).lerp(Color.WHITE, _hover)
	draw_texture_rect(BOOK[i], rect, false, tint)
	tint.a = clampf(pos - i, 0.0, 1.0)
	draw_texture_rect(BOOK[i + 1], rect, false, tint)
	if selected:
		draw_line(Vector2(c.x - s * 0.34, c.y + s * 0.5), Vector2(c.x + s * 0.34, c.y + s * 0.5), Color(1.0, 0.8, 0.35), 4.0)


# Плавное начало и конец движения (smoothstep) — анимация не дёргается.
func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)
