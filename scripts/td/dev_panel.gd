# dev_panel.gd
# ИЗМЕНЕНО (новый файл): ТЕСТЕР-ПАНЕЛЬ. Кнопка «DEV» в правом верхнем углу.
# Наведи мышку или нажми — сверху выезжает меню со всем, что нужно для теста:
# уровень, опыт, любая карта, волны, враги, лечение стены, режим бога, скорость игры.
#
# Как это устроено:
#   - CanvasLayer поверх всего (layer 20), работает даже на паузе (PROCESS_MODE_ALWAYS);
#   - панель живёт ВЫШЕ экрана (y < 0) и «выезжает» вниз анимацией (Tween);
#   - сама панель ничего не знает о правилах игры — она только вызывает функции game.dev_*.
#     Так вся логика остаётся в game.gd, а панель легко удалить перед релизом.
extends CanvasLayer

const Cards = preload("res://scripts/td/cards.gd")

var game: Node   # game.gd (ставит game.gd при создании)

const PANEL_W := 470.0
const PANEL_H := 980.0
var _panel: PanelContainer
var _open := false
var _god_button: Button
var _speed_button: Button
var _speeds := [1.0, 2.0, 4.0, 0.5]
var _speed_index := 0


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _build() -> void:
	# --- Кнопка-шестерёнка справа сверху ---
	var toggle := Button.new()
	toggle.text = "⚙ DEV"
	toggle.add_theme_font_size_override("font_size", 22)
	toggle.position = Vector2(720 - 120, 14)
	toggle.size = Vector2(106, 52)
	toggle.pressed.connect(_set_open.bind(true, true))     # нажал — открыть/закрыть
	toggle.mouse_entered.connect(_set_open.bind(true))      # навёл мышку (на ПК) — открыть
	add_child(toggle)

	# --- Сама панель ---
	_panel = PanelContainer.new()
	_panel.size = Vector2(PANEL_W, PANEL_H)
	_panel.position = Vector2(720 - PANEL_W - 10, -PANEL_H)   # спрятана над экраном
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.07, 0.06, 0.95)
	style.border_color = Color(0.95, 0.45, 0.2)
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.mouse_exited.connect(_on_panel_mouse_exited)    # увёл мышку с панели — закрыть
	add_child(_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)

	list.add_child(_title("TESTER PANEL"))
	var grid := _grid(list)
	_button(grid, "Level up", func(): game.dev_level_up())
	_button(grid, "+10 XP", func(): game.dev_add_xp(10))
	_button(grid, "Start wave", func(): game.dev_start_wave())
	_button(grid, "Spawn 5", func(): game.dev_spawn(5))
	_button(grid, "Spawn 20", func(): game.dev_spawn(20))
	# ИЗМЕНЕНО: вызвать конкретного врага
	_button(grid, "+ Cyclops", func(): game.dev_spawn(1, "cyclops"))
	_button(grid, "+ Golem", func(): game.dev_spawn(1, "golem"))
	_button(grid, "+ 3 Harpies", func(): game.dev_spawn(3, "harpy"))
	# ИЗМЕНЕНО (20:04): карты
	_button(grid, "Jump to wave 10", func(): game.wave = game.MAP_WAVES - 1)
	_button(grid, "Next map", func(): game._on_next_map())
	# ИЗМЕНЕНО (20:44): профиль и замок
	_button(grid, "Global level +1", func(): Profile.dev_add_level())
	_button(grid, "+500 resources", func(): Profile.dev_add_resources(500))
	_button(grid, "Win map now", func(): game._on_map_complete())
	_button(grid, "Reset profile", func(): Profile.reset())
	_button(grid, "Kill all", func(): game.dev_kill_all())
	_button(grid, "Heal wall", func(): game.dev_heal_wall())
	_god_button = _button(grid, "God: OFF", _on_god)
	_speed_button = _button(grid, "Speed x1", _on_speed)
	_button(grid, "Close", func(): _set_open(false))

	# --- Все карты: по категориям (нажал → карта применяется как будто её выбрали) ---
	var groups := {}
	for id in Cards.CARDS:
		var target: String = Cards.CARDS[id].target
		if target == "tesla" or Cards.DISABLED_CARDS.has(id):
			continue   # тесла и выключенные бонусы пока убраны из игры
		if not groups.has(target):
			groups[target] = []
		groups[target].append(id)
	for target in groups:
		list.add_child(_title(Cards.TARGET_NAMES.get(target, target)))
		var g := _grid(list)
		for id in groups[target]:
			_button(g, Cards.CARDS[id].name, _give.bind(id), 17)


func _title(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.3))
	return label


func _grid(parent: Control) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	return grid


func _button(parent: Control, text: String, action: Callable, font: int = 20) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 56)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.add_theme_font_size_override("font_size", font)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


# Выдвинуть/спрятать панель. toggle = true — переключить (для кнопки).
func _set_open(open: bool, toggle: bool = false) -> void:
	if toggle:
		open = not _open
	if open == _open:
		return
	_open = open
	var y := 70.0 if open else -PANEL_H
	_panel.create_tween().tween_property(_panel, "position:y", y, 0.25).set_trans(Tween.TRANS_QUAD)


# Мышь ушла с панели (на ПК). Проверяем, что она правда снаружи — mouse_exited
# срабатывает и когда мышь переходит на кнопку ВНУТРИ панели.
func _on_panel_mouse_exited() -> void:
	if not _panel.get_global_rect().has_point(_panel.get_global_mouse_position()):
		_set_open(false)


func _give(card_id: String) -> void:
	_set_open(false)          # закрываем, чтобы был виден выбор места/башни
	game.dev_give_card(card_id)


func _on_god() -> void:
	var on: bool = game.dev_toggle_god()
	_god_button.text = "God: ON" if on else "God: OFF"


func _on_speed() -> void:
	_speed_index = (_speed_index + 1) % _speeds.size()
	var value: float = _speeds[_speed_index]
	game.dev_set_time_scale(value)
	_speed_button.text = "Speed x%s" % str(value)
