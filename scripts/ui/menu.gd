# menu.gd — ИЗМЕНЕНО (новый файл): ГЛАВНОЕ МЕНЮ.
#   Start Game → запускает бой (scenes/main.tscn)
#   Options    → окно настроек: выпадающий список языка (Русский / English) + «Назад»
#   Exit       → закрывает игру
#
# Весь интерфейс строится кодом (как и в бою) — меньше ручной работы в редакторе.
# Тексты кнопок — это КЛЮЧИ перевода ("Start Game"…). У Control в Godot 4 включён auto_translate:
# кнопка сама показывает перевод ключа и САМА обновляется, когда меняется язык. Поэтому при смене
# языка в настройках меню переводится мгновенно, без перезапуска.
extends Control

const GAME_SCENE := "res://scenes/main.tscn"

var _main_box: VBoxContainer
var _options_box: VBoxContainer
var _gears: Array[Node2D] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_title()
	_main_box = _build_main_buttons()
	_options_box = _build_options()
	_options_box.visible = false


# Фон: тёмная «кованая» заливка + три латунные шестерёнки, которые медленно крутятся.
func _build_background() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.075, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	for g in [[Vector2(110, 230), 150.0, 14], [Vector2(640, 1080), 200.0, 18], [Vector2(620, 330), 80.0, 10]]:
		var gear := _make_gear(g[1], g[2])
		gear.position = g[0]
		add_child(gear)
		_gears.append(gear)


# Шестерёнка = многоугольник: по кругу чередуем «зуб» (внешний радиус) и «впадину» (внутренний).
func _make_gear(radius: float, teeth: int) -> Polygon2D:
	var points := PackedVector2Array()
	var steps := teeth * 4
	for k in steps:
		var angle := TAU * k / steps
		var r := radius if (k % 4) < 2 else radius * 0.82   # 2 точки зуба, 2 точки впадины
		points.append(Vector2(cos(angle), sin(angle)) * r)
	var gear := Polygon2D.new()
	gear.polygon = points
	gear.color = Color(0.55, 0.4, 0.18, 0.25)
	var hole := Polygon2D.new()                 # дырка в центре — тёмный круг
	var hp := PackedVector2Array()
	for k in 24:
		hp.append(Vector2(cos(TAU * k / 24), sin(TAU * k / 24)) * radius * 0.3)
	hole.polygon = hp
	hole.color = Color(0.1, 0.075, 0.06)
	gear.add_child(hole)
	return gear


func _process(delta: float) -> void:
	for k in _gears.size():
		_gears[k].rotation += delta * (0.25 if k % 2 == 0 else -0.35)   # соседние — в разные стороны


# ИЗМЕНЕНО 23.12 00:50: заголовок — картинка-логотип logo_lastwall.png вместо текста.
# Ставим её полосой во всю ширину сверху: слева/справа по 40 px, высота 260 (пропорции держит сама).
func _build_title() -> void:
	var title := TextureRect.new()
	title.texture = load("res://assets/ui/logo_lastwall.png")
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_left = 40
	title.offset_right = -40
	title.offset_top = 170
	title.offset_bottom = 170 + 260
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)


func _column() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(440, 0)
	box.offset_left = -220
	box.offset_right = 220
	box.offset_top = -40
	box.add_theme_constant_override("separation", 24)
	add_child(box)
	return box


func _build_main_buttons() -> VBoxContainer:
	var box := _column()
	_brass_button(box, "Start Game", _on_start)
	_brass_button(box, "Options", _on_options)
	_brass_button(box, "Exit", _on_exit)
	return box


func _build_options() -> VBoxContainer:
	var box := _column()
	var label := Label.new()
	label.text = "Language"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 36)
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	box.add_child(label)
	# OptionButton — выпадающий список. Нажал → открывается список → выбрал пункт.
	var picker := OptionButton.new()
	picker.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # «Русский»/«English» всегда так
	picker.custom_minimum_size = Vector2(0, 90)
	picker.add_theme_font_size_override("font_size", 36)
	for code in Settings.LANGUAGES:
		picker.add_item(Settings.LANGUAGE_NAMES[code])
	picker.selected = Settings.LANGUAGES.find(Settings.language)
	picker.item_selected.connect(_on_language_selected)
	picker.get_popup().add_theme_font_size_override("font_size", 36)
	_style_button(picker)
	box.add_child(picker)
	_brass_button(box, "Back", _on_back)
	return box


func _brass_button(parent: Control, key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = key            # ключ перевода; auto_translate покажет «Начать игру» и т.д.
	b.custom_minimum_size = Vector2(0, 100)
	b.add_theme_font_size_override("font_size", 40)
	_style_button(b)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


# Латунная кнопка: тёмная плашка, латунная рамка; при наведении/нажатии рамка светлеет.
func _style_button(b: Button) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.16, 0.12, 0.09) if state != "pressed" else Color(0.28, 0.2, 0.1)
		style.border_color = Color(0.82, 0.62, 0.26) if state == "normal" else Color(1.0, 0.82, 0.45)
		style.set_border_width_all(4)
		style.set_corner_radius_all(14)
		style.shadow_color = Color(0, 0, 0, 0.5)
		style.shadow_size = 6
		b.add_theme_stylebox_override(state, style)
	b.add_theme_color_override("font_color", Color(1.0, 0.9, 0.7))


func _on_start() -> void:
	Curtain.go(GAME_SCENE)   # ИЗМЕНЕНО 25.12, 18:00: через занавес


func _on_options() -> void:
	_main_box.visible = false
	_options_box.visible = true


func _on_back() -> void:
	_options_box.visible = false
	_main_box.visible = true


func _on_language_selected(index: int) -> void:
	Settings.set_language(Settings.LANGUAGES[index])


# Выход: на ПК закрывает окно, на Android закрывает приложение.
func _on_exit() -> void:
	get_tree().quit()
