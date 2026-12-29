# shop_tab.gd — ИЗМЕНЕНО 26.12.2026, 02:00 (новый файл): ВКЛАДКА «МАГАЗИН» (когда Торговец построен).
#
# Сверху — пять полок (кнопки), ниже — товары выбранной полки. Нажал на товар — купил, вылетает окно с тем,
#   что получил. Крышек мало — цена красная. Что продаётся и почём — в shop.gd.
extends RefCounted

const Shop = preload("res://scripts/ui/shop.gd")
const Cards = preload("res://scripts/ui/heroes_tab.gd")      # карточки те же, что у героев
const UISkin = preload("res://scripts/ui/skin.gd")
const GameMenu = preload("res://scripts/ui/game_menu.gd")
const Effects = preload("res://scripts/td/effects.gd")
const Juice = preload("res://scripts/ui/juice.gd")

static var _tab := "daily"                 # какая полка открыта; static — помнится, пока игра запущена


static func _t(key: String) -> String:
	return TranslationServer.translate(key)


static func build(hub: Node, page: VBoxContainer) -> void:
	# полки
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 2)
	for t in Shop.TABS:
		var b := Button.new()
		b.text = _t(Shop.TAB_NAMES[t])
		b.custom_minimum_size = Vector2(0, 62)
		b.add_theme_font_size_override("font_size", 17)
		UISkin.button(b, "yellow" if t == _tab else "main")
		for state in ["normal", "hover", "pressed"]:              # поля поуже, чтобы пять слов влезли в ряд
			var s: StyleBox = b.get_theme_stylebox(state)
			s.content_margin_left = 12
			s.content_margin_right = 12
		b.pressed.connect(func():
			_tab = t
			hub._fill_locked_page("shop"))
		tabs.add_child(b)
	page.add_child(tabs)
	if _tab == "daily":
		page.add_child(_timer_row())
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 12)
	var list := Shop.items(_tab)
	for i in list.size():
		grid.add_child(_item_card(hub, list[i], i if _tab == "daily" else -1))
	page.add_child(grid)
	if _tab in ["crates", "boost", "tokens"]:                      # пояснение под полкой
		page.add_child(Cards._center(_t("SHOP_NOTE_" + _tab), 19, Color(0.95, 0.92, 0.82)))
		page.get_child(-1).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# «Обновится через 7 ч 12 мин»
static func _timer_row() -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(Cards._sized("shop/timer", Vector2(46, 46)))
	var left := Shop.seconds_left()
	row.add_child(GameMenu._label(_t("SHOP_TIMER") % [left / 3600, left % 3600 / 60], 23, Color(1.0, 0.95, 0.8)))
	return row


# КАРТОЧКА ТОВАРА: картинка, название, сколько дают, цена. daily — номер предложения дня или −1
static func _item_card(hub: Node, it: Dictionary, daily: int) -> Button:
	var sold := daily >= 0 and Shop.daily_bought(daily)
	var b := Cards.card_button(Vector2(204, 280), daily >= 0 and not sold)
	b.add_child(Cards._picture(it.img, Vector2(27, 16), Vector2(150, 142)))
	b.add_child(Cards._line(_t(it.name), 18, Color(1.0, 0.95, 0.85), 162))
	b.add_child(Cards._line(_amount(it), 20, Color(0.6, 0.95, 0.6), 188))
	if sold:
		b.add_child(Cards._line(_t("SOLD"), 24, Color(0.7, 0.75, 0.8), 230))
		b.disabled = true
		return b
	var enough: bool = Profile.resources.metal >= it.price
	# цена: крышка + число, по центру внизу карточки
	var price := HBoxContainer.new()
	price.alignment = BoxContainer.ALIGNMENT_CENTER
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price.add_theme_constant_override("separation", 6)
	b.add_child(price)
	price.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	price.offset_top = -60
	price.offset_bottom = -18
	price.add_child(UISkin.icon(UISkin.RES_ICONS.metal, 34))
	price.add_child(GameMenu._label(str(it.price), 27, Color.WHITE if enough else Color(1.0, 0.4, 0.35)))
	if it.has("sale"):                                             # красная звезда «−30 %» в углу
		var star := Cards._picture("shop/sale", Vector2(132, -6), Vector2(78, 78))
		star.add_child(Cards._text_in("-%d%%" % it.sale, 17, Color.WHITE))
		star.get_child(0).offset_left = 0
		star.get_child(0).offset_right = 0
		b.add_child(star)
	b.pressed.connect(_on_buy.bind(hub, it, daily, b))
	return b


# Сколько дают: «+50», «5 жетонов», «есть: 2»
static func _amount(it: Dictionary) -> String:
	if it.has("res"):
		return "+%d" % it.res.values()[0]
	if it.has("token"):
		return _t("TOKENS_N") % it.token[1]
	if it.has("boost"):
		return _t("OWNED_N") % Profile.boosters[it.boost]
	return _t("TOKENS_N") % Shop.CRATES[it.crate].tokens


# НАЖАЛИ НА ТОВАР
static func _on_buy(hub: Node, it: Dictionary, daily: int, card: Control) -> void:
	var got: Array = Shop.buy(it, daily)
	if got.is_empty():                                             # не хватило крышек: карточка «мотает головой»
		var x := card.position.x
		var tw := card.create_tween()
		for dx in [8.0, -8.0, 5.0, -5.0, 0.0]:
			tw.tween_property(card, "position:x", x + dx, 0.05)
		hub._float_ui(_t("NEED_CAPS"), Vector2(360, 560), Color(1.0, 0.5, 0.4))
		return
	hub._refresh_top()
	hub._fill_locked_page("shop")
	_show_loot(hub, it, got)


# ЧТО ПОЛУЧИЛИ. Ящик сначала трясётся и открывается, потом награды выпрыгивают по одной; у остального — сразу.
static func _show_loot(hub: Node, it: Dictionary, got: Array) -> void:
	var w := GameMenu.window(hub._ui)
	var box: VBoxContainer = w.box
	box.add_child(Cards._center(_t(it.name), 30, Cards.GOLD))
	var pic := Cards._sized(it.img, Vector2(220, 220))
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pic.pivot_offset = Vector2(110, 210)                           # качается вокруг низа, как стоящий ящик
	box.add_child(pic)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	for g in got:
		var cell := VBoxContainer.new()
		cell.add_child(Cards._sized(g[0], Vector2(82, 82)))
		cell.add_child(Cards._center(g[1], 24, Color(0.6, 0.95, 0.6)))
		cell.modulate.a = 0.0                                      # место занято сразу, видно станет в анимации
		row.add_child(cell)
	var ok := Button.new()
	ok.text = _t("Close")
	GameMenu._big(ok)
	UISkin.button(ok, "green")
	ok.pressed.connect(w.shade.queue_free)
	box.add_child(ok)
	var tw := pic.create_tween()
	if it.has("crate"):
		tw.tween_callback(func(): Effects.play_sound("chest_shake"))
		for a in [0.07, -0.07, 0.06, -0.06, 0.05, -0.05, 0.0]:
			tw.tween_property(pic, "rotation", a, 0.07)
		tw.tween_callback(func():
			Effects.play_sound("chest_open")
			if it.crate == "common":                               # открытый ящик нарисован только у обычного
				pic.texture = UISkin.tex("arcade/arc_chest_2")
			Juice.punch(pic, 1.2))
		tw.tween_interval(0.2)
	else:
		tw.tween_callback(func(): Effects.play_sound("ui_coin"))
	for cell in row.get_children():
		tw.tween_callback(func():
			cell.modulate.a = 1.0
			Effects.play_sound("ui_pop")
			Juice.punch(cell, 1.4))
		tw.tween_interval(0.16)
