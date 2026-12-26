# game_menu.gd — ИЗМЕНЕНО (18.12.2026, 23:49, новый файл): ОБЩИЕ ЭЛЕМЕНТЫ ДЛЯ ЛЮБОГО ЭКРАНА.
#
# Решение Никиты (23:49): на КАЖДОМ экране (хаб и бой):
#   - слева вверху — ПРОФИЛЬ игрока (кружок-аватар + имя + уровень);
#   - справа вверху — ШЕСТЕРЁНКА ⚙ → окно опций: звук, музыка, графика (для разных телефонов), язык;
#   - в бою ещё кнопка СКОРОСТИ ×2 (только ×1 и ×2).
#
# Чтобы не писать это дважды (в hub.gd и game.gd), всё собрано здесь как СТАТИЧЕСКИЕ функции:
#   GameMenu.profile_badge()            → Control с аватаром
#   GameMenu.gear_button(options)       → кнопка ⚙, открывает окно options
#   GameMenu.build_options(parent, in_battle, on_leave) → окно опций (скрыто), возвращает его
#   GameMenu.speed_button()             → кнопка ×1/×2
# static func — функция «класса», её зовут без создания объекта: GameMenu.profile_badge().
extends RefCounted

const UISkin = preload("res://scripts/ui/skin.gd")   # ИЗМЕНЕНО (21.12, 23:10): нарисованный интерфейс

const BRASS := Color(0.82, 0.62, 0.26)
const DARK := Color(0.12, 0.09, 0.07, 0.95)
const TEXT := Color(1.0, 0.88, 0.6)


# ---------------------------------------------------------------
# ПРОФИЛЬ: латунный кружок с первой буквой имени + имя + «Ур. N»
# ---------------------------------------------------------------
# with_bar — ИЗМЕНЕНО (23:55): под профилем маленькая полоска глобального уровня
static func profile_badge(with_bar: bool = false) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var avatar := PanelContainer.new()
	avatar.custom_minimum_size = Vector2(64, 64)
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color(0.2, 0.3, 0.42)            # синий «мундир» внутри
	ring.border_color = BRASS                        # латунный обод
	ring.set_border_width_all(4)
	ring.set_corner_radius_all(32)                   # радиус = половина размера → круг
	avatar.add_theme_stylebox_override("panel", ring)
	row.add_child(avatar)
	var name_text: String = Profile.nickname if Profile.nickname != "" else _t("Commander")
	var letter := _label(name_text.substr(0, 1).to_upper(), 34, TEXT)
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(letter)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -4)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	col.add_child(_label(name_text, 22, Color(0.95, 0.92, 0.85)))
	col.add_child(_label(_t("Lv. %d") % Profile.global_level, 20, TEXT))
	if not with_bar:
		return row
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(200, 14)
	bar.value = float(Profile.global_xp) / Profile.xp_to_next() * 100.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.75, 1.0)
	fill.set_corner_radius_all(7)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.04, 0.03, 0.9)
	back.border_color = BRASS
	back.set_border_width_all(2)
	back.set_corner_radius_all(7)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bar)
	return box


# ===============================================================
# ИЗМЕНЕНО (решение Никиты 21.12, 23:06): ВЕРХНЯЯ ПАНЕЛЬ — картинка top_bar от ChatGPT (720×170).
# На ней нарисованы места (измерены по картинке, в пикселях):
#   круглое гнездо слева (центр 72,77)      → аватар командира в латунном кольце
#   три таблички (y 62…95)                   → slot1: имя и уровень; slot2, slot3 — что дадут экраны
#                                              (в хабе — ресурсы, в бою — волна и карта)
#   гнездо с шестерёнкой справа (638…695)    → невидимая кнопка поверх: нажал на шестерёнку → опции
# Под табличкой slot1 — маленькая полоска глобального уровня.
# Возвращает словарь: root (вставить в CanvasLayer), slot1/2/3 (HBox для содержимого), xp (полоска).
# ===============================================================
const TOP_SLOTS := [Rect2(140, 62, 138, 33), Rect2(320, 62, 132, 33), Rect2(493, 62, 134, 33)]


# ИЗМЕНЕНО 22.12, 08:10 (отзыв Никиты: «числа (15 дерева, 99 золота) вылезают; панель — на всю ширину
# верха телефона; полоску уровня не видно, сколько осталось»).
# Было: одна нарисованная картинка 720×170 с «запечёнными» маленькими ячейками — в них не влезало.
# Стало: панель СОБРАНА КОДОМ и растянута на всю ширину (края рамки уходят за экран — «замощено»):
#   [аватар] [«Ур. 3» + полоска опыта с надписью «45 / 100»] [slot2] [slot3] [⚙]
# slot2/slot3 растягиваются на свободное место (EXPAND_FILL), поэтому ресурсам всегда хватает ширины.
# Каждый ресурс кладётся в свою «плашку» (res_pill) фиксированной ширины — числа не наезжают на иконки.
const TOP_BAR_H := 108.0   # ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты:) высота верхней панели — одна на всю игру
# ИЗМЕНЕНО 25.12, 23:30: on_face — что делать при нажатии на портрет (хаб открывает профиль с рекордами). Не передали — портрет не нажимается.
static func top_bar(on_gear: Callable, on_face: Callable = Callable()) -> Dictionary:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	# ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты: «верхняя плашка слишком большая, урезать там, где нет данных»):
	# было 150 px — внутри оставалось много пустого металла. Стало 108: аватар 64, шестерёнка 56,
	# поля сверху/снизу 12 и 10. Все числа и полоска опыта остаются того же размера.
	root.offset_bottom = TOP_BAR_H
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Panel.new()
	bg.add_theme_stylebox_override("panel", UISkin.box("panel_small", Vector4.ZERO))
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.offset_left = -14          # рамка чуть за краями экрана — панель «на всю ширину»
	bg.offset_right = 14
	bg.offset_top = -14
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -14
	row.offset_top = 12
	row.offset_bottom = -10
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	# ИЗМЕНЕНО 24.12, 04:50 (Никита: «опыт побольше и ПОД персонажем; угрозу — кругляшком возле портрета»):
	#   левый край панели — колонка: портрет, а ПОД ним широкая полоска опыта (150 × 24, с числами).
	#   Полоска чуть «наезжает» на низ портрета (−10 px) — так компактнее, панель не растёт.
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -10)
	col.custom_minimum_size = Vector2(150, 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var face := UISkin.avatar(76)
	face.custom_minimum_size = Vector2(76, 76)
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(face)
	if on_face.is_valid():
		var tap := Button.new()                       # прозрачная кнопка поверх портрета
		tap.set_anchors_preset(Control.PRESET_FULL_RECT)
		for state in ["normal", "hover", "pressed", "focus"]:
			tap.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		tap.pressed.connect(func(): Effects_click(face); on_face.call())
		face.add_child(tap)
	var xp := UISkin.mini_bar(150, 24)
	col.add_child(xp.holder)
	xp.bar.value = float(Profile.global_xp) / Profile.xp_to_next() * 100.0
	var xp_text := _label("%d / %d" % [Profile.global_xp, Profile.xp_to_next()], 14, Color.WHITE)
	xp_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	xp.holder.add_child(xp_text)
	# надпись уровня скрыта (будут звания) — Label оставлен, его обновляет hub.gd
	var who := _label(_t("Lv. %d") % Profile.global_level, 26, UISkin.TEXT)
	who.visible = false
	col.add_child(who)
	# место рядом с портретом — под кругляш угрозы (hub.gd кладёт туда ThreatGauge; в бою пусто)
	var lvl := HBoxContainer.new()
	lvl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lvl.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(lvl)
	var slots: Array = [lvl]
	for k in 2:
		var slot := HBoxContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.alignment = BoxContainer.ALIGNMENT_CENTER
		slot.add_theme_constant_override("separation", 6)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(slot)
		slots.append(slot)
	# ИЗМЕНЕНО 24.12, 04:15 (Никита: «настройки — не металлический кругляш, а шестерёнка, которая вылезает из угла»):
	#   большая шестерёнка (иконка icon_settings, 120 px) в правом верхнем углу, на треть «за краем» экрана,
	#   медленно вращается (бесконечный tween). Нажатие — как раньше, открывает настройки.
	#   В ряду панели оставляем пустое место той же ширины, чтобы ресурсы не залезли под шестерёнку.
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(64, 0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	# ИЗМЕНЕНО 24.12, 22:30 (Никита: «шестерёнка не должна двигаться; вместо неё — красная кнопка, как у пилотов,
	#   под откидной крышкой»): red_button.gd. Стоит неподвижно в правом верхнем углу панели, целиком на экране;
	#   нажатие — крышка откидывается, кнопка вдавливается — и открываются настройки (как раньше).
	var red = preload("res://scripts/ui/red_button.gd").new()
	red.size = Vector2(66, 66)
	red.anchor_left = 1.0
	red.anchor_right = 1.0
	red.position = Vector2(-72, 10)
	red.pressed.connect(on_gear)
	root.add_child(red)
	return {"root": root, "slot1": slots[0], "slot2": slots[1], "slot3": slots[2], "xp": xp.bar, "who": who, "xp_text": xp_text}


# ИЗМЕНЕНО 08:10: «плашка» ресурса: тёмная скруглённая подложка, иконка и число. У числа своя
# ширина (min_w) — сколько бы ни было («99», «1.2k»), оно не наезжает на соседей.
static func res_pill(icon_name: String, min_w: float = 56.0) -> Dictionary:
	var pill := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0, 0, 0, 0.35)
	st.set_corner_radius_all(14)
	st.content_margin_left = 4
	st.content_margin_right = 5
	pill.add_theme_stylebox_override("panel", st)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# ИЗМЕНЕНО 24.12, 04:15 (Никита: «слишком большие выпуклости под ресурсы — подогнать под иконку и текст»):
	#   плашка больше НЕ растягивается на всю высоту панели — только по содержимому (иконка + число), по центру.
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	st.content_margin_top = 2
	st.content_margin_bottom = 2
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(h)
	h.add_child(UISkin.icon(icon_name, 26))
	var l := _label("0", 18, Color(1.0, 0.92, 0.75))
	l.custom_minimum_size = Vector2(minf(min_w, 44.0), 0)   # ИЗМЕНЕНО 26.12, 02:30: 34 → 44, «2.0k» обрезалось, а в магазине важно видеть крышки     # ИЗМЕНЕНО 04:15: под текст, без лишнего места
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	h.add_child(l)
	return {"pill": pill, "label": l, "box": h}


# Отклик на нажатие невидимой кнопки: короткая вспышка-«нажатие» (кнопку не видно — пусть мигнёт панель)
static func Effects_click(node: Control) -> void:
	var flash := ColorRect.new()
	flash.color = Color(1.0, 0.9, 0.6, 0.35)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(flash)
	var tw := flash.create_tween()
	tw.tween_property(flash, "modulate:a", 0.0, 0.25)
	tw.tween_callback(flash.queue_free)


# Перевод в static-функции: tr() есть только у объектов (Node), а здесь объекта нет —
# поэтому зовём «переводчика» напрямую.
static func _t(text: String) -> String:
	return TranslationServer.translate(text)


# ---------------------------------------------------------------
# КНОПКА ⚙
# ---------------------------------------------------------------
static func gear_button(options: Control) -> Button:
	var b := Button.new()
	b.text = "⚙"
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.add_theme_font_size_override("font_size", 34)
	b.custom_minimum_size = Vector2(68, 68)
	UISkin.image_button(b, "button_round")               # ИЗМЕНЕНО (23:10): латунная шестерёнка-кнопка
	b.add_theme_color_override("font_color", UISkin.TEXT)
	b.pressed.connect(func(): options.visible = true)
	return b


# ---------------------------------------------------------------
# КНОПКА СКОРОСТИ ×1 / ×2
# Engine.time_scale — «скорость времени» всей игры: 2.0 = всё (движение, таймеры, твины) вдвое быстрее.
# ---------------------------------------------------------------
static func speed_button() -> Button:
	var b := Button.new()
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	# ИЗМЕНЕНО (23:10): кнопка — картинка ▶ (×1) или ▶▶ (×2) от ChatGPT, без текста
	b.custom_minimum_size = Vector2(82, 64)
	UISkin.image_button(b, "button_speed_x2" if Engine.time_scale > 1.5 else "button_speed_x1")
	b.pressed.connect(func():
		Engine.time_scale = 1.0 if Engine.time_scale > 1.5 else 2.0
		UISkin.image_button(b, "button_speed_x2" if Engine.time_scale > 1.5 else "button_speed_x1"))
	return b


# ---------------------------------------------------------------
# ОКНО ОПЦИЙ (затемнение + латунная панель). in_battle — добавить «В замок» (выйти из боя).
# on_leave — что делать по нижней кнопке: в бою — уйти в хаб, в хабе — выйти из игры.
# ---------------------------------------------------------------
static func build_options(parent: Node, in_battle: bool, on_leave: Callable) -> Control:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.7)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.visible = false
	shade.process_mode = Node.PROCESS_MODE_ALWAYS     # работает и на паузе
	parent.add_child(shade)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UISkin.panel(true, Vector4(56, 54, 56, 54)))   # ИЗМЕНЕНО (23:10): дерево + латунь
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(560, 0)
	panel.offset_left = -280
	panel.offset_right = 280
	panel.offset_top = -380
	shade.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	var title := _label(_t("Options"), 40, TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	# Звук и музыка — переключатели (CheckButton = «тумблер»)
	var snd := _toggle(_t("Sound"), Settings.sound_on, func(on): Settings.set_sound(on))
	UISkin.button_icon(snd, "icon_sound", 44)          # ИЗМЕНЕНО (23:55): иконки ChatGPT у строк
	box.add_child(snd)
	var mus := _toggle(_t("Music"), Settings.music_on, func(on): Settings.set_music(on))
	UISkin.button_icon(mus, "icon_music", 44)
	box.add_child(mus)
	# Графика: Низкая / Средняя / Высокая
	box.add_child(_icon_row("icon_graphics", _t("Graphics")))
	var gfx := OptionButton.new()
	for g in Settings.GRAPHICS:
		gfx.add_item(_t(Settings.GRAPHICS_NAMES[g]))
	gfx.selected = Settings.GRAPHICS.find(Settings.graphics)
	gfx.item_selected.connect(func(i): Settings.set_graphics(Settings.GRAPHICS[i]))
	_big(gfx)
	box.add_child(gfx)
	# Язык
	box.add_child(_icon_row("icon_language", _t("Language")))
	var lang := OptionButton.new()
	lang.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for code in Settings.LANGUAGES:
		lang.add_item(Settings.LANGUAGE_NAMES[code])
	lang.selected = Settings.LANGUAGES.find(Settings.language)
	lang.item_selected.connect(func(i):
		Settings.set_language(Settings.LANGUAGES[i])
		if not in_battle:
			Curtain.go("res://scenes/hub.tscn"))   # ИЗМЕНЕНО 25.12, 18:00: через занавес   # в хабе — перестроить тексты сразу
	_big(lang)
	box.add_child(lang)
	var back := Button.new()
	back.text = _t("Back")
	_big(back)
	back.pressed.connect(func(): shade.visible = false)
	box.add_child(back)
	var leave := Button.new()
	# ИЗМЕНЕНО 23.12 18:45 (просьба Никиты): в бою кнопка называется «Главный экран» — сразу понятно, что она
	#   ведёт на экран с вкладками (бой, база, улучшения). Раньше было «На базу», и её не замечали.
	leave.text = _t("Main screen") if in_battle else _t("Exit")
	_big(leave)
	UISkin.button(leave, "red")                            # ИЗМЕНЕНО (23:10): красная — выход
	leave.pressed.connect(on_leave)
	box.add_child(leave)
	return shade


# ИЗМЕНЕНО 26.12, 02:00: ПУСТОЕ ОКНО поверх всего: затемнение + панель по центру. Общее для профиля, героев и магазина —
#   все окна выглядят одинаково. Возвращает shade (удалил его — закрыл окно) и box (сюда класть содержимое).
#   Затемнение ловит нажатия, поэтому сквозь окно ничего не нажмётся; нажал мимо панели — окно закрылось.
static func window(parent: Node) -> Dictionary:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.7)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and not ev.pressed:
			shade.queue_free())
	parent.add_child(shade)
	var center := CenterContainer.new()                # держит окно посередине, какого бы размера оно ни вышло
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UISkin.panel(true, Vector4(44, 44, 44, 44)))
	panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return {"shade": shade, "box": box}


# ИЗМЕНЕНО 25.12, 23:30: ОКНО ПРОФИЛЯ — уровень, опыт и рекорды. Раньше рекорды лежали на вкладке «Склад»; вкладки больше нет,
# а рекорды — это про игрока, поэтому теперь они здесь: нажми на портрет вверху слева.
# Окно строится заново при каждом открытии — числа всегда свежие. Возвращает затемнение; кнопка «Закрыть» его удаляет.
static func build_profile(parent: Node) -> Control:
	var w := window(parent)
	var shade: Control = w.shade
	var box: VBoxContainer = w.box
	var face := UISkin.avatar(130)
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(face)
	var who: String = Profile.nickname if Profile.nickname != "" else _t("Commander")
	var title := _label("%s   %s" % [who, _t("Lv. %d") % Profile.global_level], 34, TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var s: Dictionary = Profile.stats
	for line in [[_t("Runs played"), s.runs], [_t("Maps cleared"), s.maps_cleared],
			[_t("Best run (waves)"), s.best_wave], [_t("Waves held in total"), s.total_waves]]:
		var row := HBoxContainer.new()
		var name_l := _label(line[0], 26, Color(0.95, 0.92, 0.85))
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL    # название тянется, число прижато вправо
		row.add_child(name_l)
		row.add_child(_label(str(line[1]), 30, TEXT))
		box.add_child(row)
	var close := Button.new()
	close.text = _t("Close")
	_big(close)
	close.pressed.connect(shade.queue_free)
	box.add_child(close)
	return shade


static func _toggle(text: String, value: bool, on_change: Callable) -> CheckButton:
	var t := CheckButton.new()
	t.text = text
	t.button_pressed = value
	t.add_theme_font_size_override("font_size", 30)
	t.custom_minimum_size = Vector2(0, 64)
	UISkin.toggle(t)                                       # ИЗМЕНЕНО (23:10): латунные тумблеры
	t.toggled.connect(on_change)
	return t


static func _big(b: Button) -> void:
	b.custom_minimum_size = Vector2(0, 72)
	b.add_theme_font_size_override("font_size", 30)
	if b is OptionButton:
		b.get_popup().add_theme_font_size_override("font_size", 30)
	style_button(b)


static func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# Латунная кнопка: тёмная середина, латунная рамка; нажатая — светлее
# ИЗМЕНЕНО (23:10): теперь кнопки — картинки (UISkin.button). Цвет base выбирает вид:
# красноватый → красная кнопка, зеленоватый → зелёная, иначе — деревянная.
static func style_button(b: Button, base: Color = Color(0.16, 0.12, 0.09)) -> void:
	UISkin.button(b, kind_for(base))
	if b is OptionButton:
		b.get_popup().add_theme_stylebox_override("panel", UISkin.panel(false, Vector4(20, 16, 20, 16)))



# По цвету старой кнопки — какую картинку взять
static func kind_for(base: Color) -> String:
	if base.r > base.g * 1.8 and base.r > 0.25:
		return "red"
	if base.g > base.r * 1.2 and base.g > 0.2:
		return "green"
	return "main"



# ИЗМЕНЕНО (23:55): строка «иконка + подпись» (Графика, Язык)
static func _icon_row(icon_name: String, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(UISkin.icon(icon_name, 44))
	row.add_child(_label(text, 28, Color(0.95, 0.92, 0.85)))
	return row
