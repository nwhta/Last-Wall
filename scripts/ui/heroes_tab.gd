# heroes_tab.gd — ИЗМЕНЕНО 26.12.2026, 01:40 (новый файл): ВКЛАДКА «ВЫЖИВШИЕ» (когда Казарма построена).
#
# ИЗМЕНЕНО 26.12, 02:40: отряда на стене больше нет — герои ходят в вылазки. Шесть карточек; нажал — окно героя:
#   кто он, числа сейчас и после улучшения, суперудар, кнопка «Улучшить».
# Функции static, состояния нет: всё берём из Profile и после каждого действия строим страницу заново.
extends RefCounted

const Survivors = preload("res://scripts/td/survivors.gd")
const UISkin = preload("res://scripts/ui/skin.gd")
const GameMenu = preload("res://scripts/ui/game_menu.gd")
const Effects = preload("res://scripts/td/effects.gd")

const GOLD := Color(1.0, 0.85, 0.5)


static func _t(key: String) -> String:
	return TranslationServer.translate(key)


# ПОСТРОИТЬ СТРАНИЦУ. hub — главный экран (hub.gd): у него берём слой для окна и просим обновить крышки наверху.
static func build(hub: Node, page: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for id in Survivors.DATA:
		grid.add_child(_hero_card(hub, id))
	page.add_child(grid)


# КАРТОЧКА ГЕРОЯ: портрет, уровень (или «ещё не здесь»), полоска жетонов
static func _hero_card(hub: Node, id: String) -> Button:
	var d: Dictionary = Survivors.DATA[id]
	var lvl := Profile.hero_level(id)
	var ready := Profile.hero_block(id) == ""              # можно улучшить прямо сейчас → золотая рамка
	var b := card_button(Vector2(204, 262), ready)
	var pic := _picture("heroes/" + id, Vector2(16, 14), Vector2(172, 168))
	if lvl == 0:
		pic.modulate = Color(0.25, 0.27, 0.33)
	b.add_child(pic)
	b.add_child(_line(_t(d.name) + ("  %d" % lvl if lvl > 0 else ""), 20, Survivors.RARITY[d.rarity].color, 180))
	b.add_child(_token_bar(id, Vector2(18, 214), 168))
	b.pressed.connect(open_window.bind(hub, id))
	return b


# ПОЛОСКА ЖЕТОНОВ «7 / 10». Полная — зелёная: хватает на следующий шаг.
static func _token_bar(id: String, pos: Vector2, width: float) -> Control:
	var have: int = Profile.tokens.get(id, 0)
	var need := Profile.hero_tokens_need(id)
	var maxed := Profile.hero_level(id) >= Survivors.MAX_LEVEL
	var bar := ProgressBar.new()
	bar.position = pos
	bar.custom_minimum_size = Vector2(width, 26)
	bar.size = bar.custom_minimum_size
	bar.show_percentage = false
	bar.max_value = need
	bar.value = need if maxed else mini(have, need)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.04, 0.05, 0.08)
	back.set_corner_radius_all(10)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.3, 0.75, 0.3) if have >= need or maxed else Color(0.85, 0.55, 0.15)
	fill.set_corner_radius_all(10)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	var l := GameMenu._label(_t("MAX") if maxed else "%d / %d" % [have, need], 17, Color.WHITE)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(l)
	return bar


# ===============================================================
# ОКНО ГЕРОЯ
# ===============================================================
static func open_window(hub: Node, id: String) -> void:
	var d: Dictionary = Survivors.DATA[id]
	var lvl := Profile.hero_level(id)
	var w := GameMenu.window(hub._ui)
	var box: VBoxContainer = w.box
	# шапка: портрет слева, имя, редкость и роль справа
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	box.add_child(head)
	head.add_child(_sized("heroes/" + id, Vector2(170, 200)))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(info)
	info.add_child(GameMenu._label(_t(d.name) + ("   " + _t("Lv. %d") % lvl if lvl > 0 else ""), 30, GOLD))
	info.add_child(GameMenu._label(_t(Survivors.RARITY[d.rarity].name), 20, Survivors.RARITY[d.rarity].color))
	info.add_child(_wrap(_t(d.text), 20))
	# числа: сейчас → после улучшения (на максимуме стрелки нет)
	var show_next := lvl > 0 and lvl < Survivors.MAX_LEVEL
	var now := maxi(lvl, 1)
	if d.get("ready", false):            # ИЗМЕНЕНО 26.12, 02:40: у остальных числа ещё от версии «на стене» — не показываем
		_stat(box, _t("STAT_DAMAGE"), Survivors.damage(id, now), Survivors.damage(id, now + 1), show_next)
		_stat(box, _t("STAT_HEARTS"), Survivors.HEARTS, Survivors.HEARTS, false)
		_stat(box, _t("STAT_ULT"), Survivors.ult_damage(id, now), Survivors.ult_damage(id, now + 1), show_next)
	# суперудар: значок, имя, что делает
	var ult := HBoxContainer.new()
	ult.add_theme_constant_override("separation", 14)
	box.add_child(ult)
	ult.add_child(_sized("heroes/ult_" + id, Vector2(84, 84)))
	var ut := VBoxContainer.new()
	ut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ult.add_child(ut)
	ut.add_child(GameMenu._label(_t("ULT_NAME_" + id), 23, Color(0.55, 0.85, 1.0)))
	ut.add_child(_wrap(_t(d.ult_text), 19))
	# жетоны и главная кнопка
	var tokens := HBoxContainer.new()
	tokens.alignment = BoxContainer.ALIGNMENT_CENTER
	tokens.add_theme_constant_override("separation", 12)
	box.add_child(tokens)
	tokens.add_child(_sized("heroes/token_" + id, Vector2(56, 56)))
	var bar := _token_bar(id, Vector2.ZERO, 300)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tokens.add_child(bar)
	var block := Profile.hero_block(id)
	if block in ["Max level", "HERO_SOON"]:
		box.add_child(_center(_t(block), 24, Color(0.6, 0.95, 0.6)))
	else:
		if block != "":                                    # почему кнопка серая — одной строкой над ней
			var why := _t(block)
			if block == "NEED_BARRACKS":
				why = why % (Profile.building_level("armory") + 1)
			box.add_child(_center(why, 21, Color(1.0, 0.75, 0.4)))
		var up := Button.new()
		up.text = _t("CALL_HERO") if lvl == 0 else _t("Upgrade") + "  (%d %s)" % [Profile.hero_price(id), _t("Coins")]
		GameMenu._big(up)
		UISkin.button(up, "green")
		up.disabled = block != ""
		up.pressed.connect(func():
			if Profile.upgrade_hero(id):
				Effects.play_sound("new_level")
				_reopen(hub, w, id))
		box.add_child(up)
	var close := Button.new()
	close.text = _t("Close")
	GameMenu._big(close)
	close.pressed.connect(w.shade.queue_free)
	box.add_child(close)


# После действия: старое окно убрать, страницу и крышки наверху обновить, окно открыть заново с новыми числами
static func _reopen(hub: Node, w: Dictionary, id: String) -> void:
	w.shade.queue_free()
	hub._refresh_top()
	hub._fill_locked_page("heroes")
	open_window(hub, id)


# Строка «Урон   4 → 4.5»
static func _stat(box: Control, label: String, now: float, next: float, show_next: bool) -> void:
	var row := HBoxContainer.new()
	var l := GameMenu._label(label, 21, Color(0.92, 0.9, 0.85))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(GameMenu._label(_num(now), 22, Color.WHITE))
	if show_next:
		row.add_child(GameMenu._label("  >  " + _num(next), 22, Color(0.5, 0.95, 0.5)))
	box.add_child(row)


# 4.0 → «4», 4.48 → «4.5»
static func _num(v: float) -> String:
	return str(roundi(v)) if absf(v - roundf(v)) < 0.05 else "%.1f" % v


# ===============================================================
# КИРПИЧИКИ (ими пользуется и магазин — карточки там и тут одинаковые)
# ===============================================================
# Карточка-кнопка: синяя рамка, special — золотая
static func card_button(px: Vector2, special: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = px
	b.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var s := StyleBoxTexture.new()
		s.texture = UISkin.tex("shop/tile_special" if special else "shop/tile")
		s.set_texture_margin_all(30)
		s.modulate_color = Color(0.85, 0.85, 0.9) if state == "pressed" else (Color(0.6, 0.6, 0.65) if state == "disabled" else Color.WHITE)
		b.add_theme_stylebox_override(state, s)
	return b


static func _picture(tex: String, pos: Vector2, px: Vector2) -> TextureRect:
	var p := _sized(tex, px)
	p.position = pos
	p.size = px
	return p


static func _sized(tex: String, px: Vector2) -> TextureRect:
	var p := TextureRect.new()
	p.texture = UISkin.tex(tex)
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p.custom_minimum_size = px
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


# Подпись во всю ширину карточки на высоте y
static func _line(text: String, size: int, color: Color, y: float) -> Label:
	var l := GameMenu._label(text, size, color)
	l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	l.position.y = y
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	return l


# Текст по центру карточки, с переносом
static func _text_in(text: String, size: int, color: Color) -> Label:
	var l := GameMenu._label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 14
	l.offset_right = -14
	return l


static func _wrap(text: String, size: int) -> Label:
	var l := GameMenu._label(text, size, Color(0.88, 0.87, 0.82))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 320
	return l


static func _center(text: String, size: int, color: Color) -> Label:
	var l := GameMenu._label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
