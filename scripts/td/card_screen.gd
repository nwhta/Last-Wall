# card_screen.gd
# ЭКРАН ВЫБОРА КАРТЫ. Появляется при новом уровне, игра в это время на ПАУЗЕ.
#
# Два режима:
#   1. «Карты» — 3 карты на выбор + кнопка «Перетасовать».
#   2. «Выбор башни» — над каждой подходящей башней кнопка «ВЫБРАТЬ».
#
# Этот экран сам НИЧЕГО не улучшает — он только сообщает игре (game.gd) сигналами,
# что выбрал игрок. Так экран не зависит от логики игры, а игра — от вида экрана.
#
# PROCESS_MODE_ALWAYS — экран работает даже когда игра на паузе (иначе кнопки бы не нажимались).
extends CanvasLayer
const UISkin = preload("res://scripts/ui/skin.gd")   # ИЗМЕНЕНО (21.12, 23:10)
const Effects = preload("res://scripts/td/effects.gd")   # ИЗМЕНЕНО 25.12, 19:30: звуки раздачи карт

signal card_picked(card_id)
signal reroll_pressed
signal tower_picked(tower)
signal pick_cancelled

const Cards = preload("res://scripts/td/cards.gd")

var _root: Control
var _dim: ColorRect
var _cards_box: VBoxContainer   # ИЗМЕНЕНО (22.12, 02:25): снова СТОЛБИКОМ — на телефоне в ряд было слишком мелко
var _title: Label
var _rays: TextureRect          # ИЗМЕНЕНО 25.12, 19:30: золотые лучи крутятся за словами «Уровень N»
var _reroll_button: Button
var _pick_root: Control      # слой режима «выбор башни»
var _pick_hint: Label


func _ready() -> void:
	layer = 10                                # поверх обычного интерфейса
	process_mode = Node.PROCESS_MODE_ALWAYS   # работает на паузе
	_build()
	visible = false
	get_viewport().size_changed.connect(_on_resize)   # ИЗМЕНЕНО 23.12 18:40: подгонять текст карт под новое окно


func _build() -> void:
	_root = Control.new()
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Затемнение фона: игра видна, но приглушена. STOP — клики не проходят «сквозь» в игру.
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.6)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# ИЗМЕНЕНО 25.12, 19:30 (задание 5, часть C): лучи за заголовком. Лежат ПОД картами (добавлены раньше них).
	_rays = TextureRect.new()
	_rays.texture = UISkin.tex("arcade/arc_levelup_rays")
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_rays)
	_rays.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_rays.offset_top = -85
	_rays.modulate.a = 0.6                       # вполсилы — чтобы заголовок читался
	_rays.pivot_offset = Vector2(256, 256)       # крутим вокруг середины картинки 512 × 512

	# --- Режим 1: карты (колонка по центру) ---
	var column := VBoxContainer.new()
	_root.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 20
	column.offset_right = -20
	column.offset_top = 150   # ИЗМЕНЕНО 23.12, 17:45: панель сверху стала ниже — карты поднялись
	column.offset_bottom = -60
	column.add_theme_constant_override("separation", 18)

	_title = _label("", 40, Color(1.0, 0.85, 0.4))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)

	_cards_box = VBoxContainer.new()
	_cards_box.add_theme_constant_override("separation", 16)
	column.add_child(_cards_box)

	_reroll_button = Button.new()
	_reroll_button.custom_minimum_size = Vector2(0, 80)
	_reroll_button.add_theme_font_size_override("font_size", 30)
	_reroll_button.pressed.connect(func(): reroll_pressed.emit())
	UISkin.button(_reroll_button)          # ИЗМЕНЕНО (00:10)
	column.add_child(_reroll_button)

	# --- Режим 2: выбор башни (кнопки ставим поверх башен в show_tower_pick) ---
	_pick_root = Control.new()
	_root.add_child(_pick_root)
	_pick_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pick_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pick_hint = _label("", 36, Color(1.0, 0.85, 0.4))
	_pick_root.add_child(_pick_hint)
	_pick_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_pick_hint.offset_top = 300
	_pick_hint.offset_left = -330
	_pick_hint.offset_right = 330
	_pick_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pick_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# ИЗМЕНЕНО 25.12, 19:30: медленно крутит лучи, пока экран карт открыт (0.35 рад/с ≈ оборот за 18 с).
func _process(delta: float) -> void:
	if visible:
		_rays.rotation += delta * 0.35


# ===============================================================
# РЕЖИМ 1: показать 3 карты
#   offer — id карт; combos — какие из них с «КОМБО»; rerolls — сколько перетасовок осталось
# ===============================================================
func show_offer(level: int, offer: Array, combos: Array, rerolls: int) -> void:
	visible = true
	_dim.color.a = 0.6
	_pick_root.visible = false
	_cards_box.get_parent().visible = true
	_rays.visible = true
	_title.text = tr("Level %d — choose an upgrade") % level
	for child in _cards_box.get_children():
		child.queue_free()
	for i in offer.size():
		var card_node := _make_card(offer[i], combos.has(offer[i]))
		_cards_box.add_child(card_node)
		_deal(card_node, i, Cards.CARDS[offer[i]].rarity)   # ИЗМЕНЕНО 25.12, 19:30: карты «выпрыгивают» по очереди
	_reroll_button.text = tr("Reroll (%d)") % rerolls
	_reroll_button.disabled = rerolls <= 0


# ===============================================================
# ИЗМЕНЕНО (решение Никиты 22.12, 00:07 — «всё по порядку»): КАРТА = РАМКА ОТ ChatGPT.
# Рамка 300×420: круглое окошко-медальон (центр 150,105, радиус 58) → там иконка башни/здания;
# табличка (45…255, 180…225) → название; тёмное поле ниже → описание.
# Чтобы влез текст, рамку «вытягиваем» вниз через NinePatchRect: верхние 235 px (медальон и
# табличка) и нижние 55 px не тянутся, тянется только тёмное поле. Карту строим в натуральную
# величину 300×CARD_H, а потом уменьшаем scale = 0.7 — так все рисунки остаются чёткими.
# Обёртка (Control) нужна для раскладки: HBox смотрит на её размер, а не на масштаб карты.
# ===============================================================
const CARD_H := 640.0
const CARD_SCALE := 0.7
const FRAMES := {"common": "card_frame_common", "rare": "card_frame_rare", "epic": "card_frame_epic", "build": "card_frame_rare"}
# ИЗМЕНЕНО 23.12 00:50: новые иконки турелей — у каждой башни теперь своя картинка
# (раньше миномёт и тесла брали чужие). cannon → автопушка, gatling → пулемёт, flak → ПВО, gauss → рельсотрон.
const TARGET_ICONS := {"cannon": "tower_autocannon", "mortar": "tower_mortar", "flamer": "tower_flamer",
	"gatling": "tower_machinegun", "flak": "tower_aa", "gauss": "tower_railgun", "tesla": "tower_tesla",
	"castle": "tab_base", "bonus": "icon_repair"}


func _card_icon(card_id: String, card: Dictionary) -> String:
	if card.target == "build":
		for key in TARGET_ICONS:
			if card_id.contains(key):
				return TARGET_ICONS[key]
		if card_id.contains("shotgun"):
			return "tower_shotgun"
		if card_id.contains("cannon") or card_id.contains("artillery"):
			return "tower_autocannon"   # ИЗМЕНЕНО 23.12 00:50
		return "tab_base"
	return TARGET_ICONS.get(card.target, "icon_settings")


# ИЗМЕНЕНО (отзыв Никиты с телефона, 22.12, 02:22): «апгрейды очень маленькие, ничего не понятно».
# Теперь карта — ШИРОКАЯ доска на всю ширину экрана (деревянная панель ChatGPT, 9-slice):
#   слева большой медальон с иконкой башни (140 px), справа название (32), для кого · редкость (22),
#   описание (26). Редкость видна по цвету надписи и оттенку доски: синяя — редкая, фиолетовая — эпическая,
#   золотистая — постройка башни. Шрифты крупные — читается на телефоне.
const RARITY_TINT := {"common": Color(1, 1, 1), "rare": Color(0.8, 0.9, 1.15), "epic": Color(1.1, 0.85, 1.2), "build": Color(1.15, 1.05, 0.8)}
# ИЗМЕНЕНО 25.12, 19:30 (задание 5, часть B): рамка карты — по редкости: серая, синяя, фиолетовая, золотая (новая башня).
#   ChatGPT нарисовал карты ВЫСОКИМИ (400×560). Три таких в ряд на телефоне — мелкий текст, от него мы уже
#   уходили. Поэтому из верха, середины и низа той же рамки собрана ШИРОКАЯ карта (arc_wide_*), а раскладка прежняя.
const WIDE := {"common": "common", "rare": "rare", "epic": "epic", "build": "legend"}
const GLOW := {"rare": "rare", "epic": "epic", "build": "legend"}      # у обычной карты ореола нет


# РАЗДАТЬ КАРТУ: появляется с задержкой 0.12 с после предыдущей, из маленькой в полный размер с отскоком.
#   У редких — звук «дзынь» и полоса блика, которая пробегает по карте.
func _deal(card_node: Control, i: int, rarity: String) -> void:
	card_node.modulate.a = 0.0
	card_node.scale = Vector2(0.7, 0.7)
	var tw := card_node.create_tween()
	tw.tween_interval(0.12 * i)
	tw.tween_callback(func():
		card_node.pivot_offset = card_node.size * 0.5       # размер известен только теперь, после раскладки
		card_node.modulate.a = 1.0
		Effects.play_sound("card_rare" if GLOW.has(rarity) else "card_flip"))
	tw.tween_property(card_node, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if GLOW.has(rarity):
		tw.tween_callback(_shine.bind(card_node))


# БЛИК: белая диагональная полоса проезжает слева направо. Лежит в «окошке» с clip_contents —
#   всё, что за краем карты, обрезается.
func _shine(card_node: Control) -> void:
	if not is_instance_valid(card_node):
		return
	var window := Control.new()
	window.clip_contents = true
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_node.add_child(window)
	var streak := TextureRect.new()
	streak.texture = UISkin.tex("arcade/arc_card_shine")
	streak.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	streak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	streak.modulate.a = 0.55
	window.add_child(streak)
	streak.size = Vector2(170, card_node.size.y * 1.4)
	streak.position = Vector2(-200, -card_node.size.y * 0.2)
	var tw := streak.create_tween()
	tw.tween_property(streak, "position:x", card_node.size.x + 60.0, 0.6)
	tw.tween_callback(window.queue_free)


# ОРЕОЛ редкой карты: мягкое цветное свечение ПОЗАДИ неё (show_behind_parent), на 26 px шире с каждой стороны.
func _glow(card_node: Control, rarity: String) -> void:
	var layer := Control.new()                        # карта — контейнер и растягивает детей; слой берёт это на себя
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.show_behind_parent = true
	card_node.add_child(layer)
	var halo := NinePatchRect.new()
	halo.texture = UISkin.tex("arcade/arc_rarity_glow_" + GLOW[rarity])
	halo.region_rect = Rect2(12, 12, 232, 328)
	halo.patch_margin_left = 50
	halo.patch_margin_right = 50
	halo.patch_margin_top = 50
	halo.patch_margin_bottom = 50
	halo.show_behind_parent = true
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(halo)
	halo.set_anchors_preset(Control.PRESET_FULL_RECT)
	halo.offset_left = -52
	halo.offset_right = 52
	halo.offset_top = -46
	halo.offset_bottom = 46


func _make_card(card_id: String, combo: bool) -> Control:
	var card: Dictionary = Cards.CARDS[card_id]
	var rarity_color: Color = Cards.RARITY_COLORS[card.rarity]
	# ИЗМЕНЕНО 22.12, 03:10 (отзыв: «текст вылезает за рамку карты»).
	# Было: Button фиксированной высоты, а текст внутри — сам по себе → длинный текст вылезал.
	# Стало: PanelContainer — контейнер, который САМ растёт по содержимому
	# (высота карты = высота текста + поля рамки). Текст физически не может вылезти.
	var button := PanelContainer.new()
	button.custom_minimum_size = Vector2(0, 0)   # ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты: высота — только по тексту, без лишнего)
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	# поля (content margin) 40/42 — чтобы текст не налезал на латунные камни сверху и снизу рамки
	# ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты: «плашка должна быть по тексту полностью»):
	# рамка — panel_small (тонкий стальной обод ~12 px вместо толстой балки panel_big).
	# Поля 26/22 — чуть больше обода: медальон и текст стоят ВНУТРИ рамки, ничего не вылезает.
	button.add_theme_stylebox_override("panel", UISkin.box("arcade/arc_wide_" + WIDE.get(card.rarity, "common"), Vector4(34, 30, 34, 38)))   # ИЗМЕНЕНО 25.12, 19:30
	if GLOW.has(card.rarity):
		_glow(button, card.rarity)
	# нажатие: PanelContainer не кнопка, поэтому ловим касание сами.
	# Палец опустил → карта темнеет (видно, что нажал); поднял над картой → выбор.
	button.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				button.modulate = Color(0.8, 0.8, 0.8)
			else:
				button.modulate = Color.WHITE
				if Rect2(Vector2.ZERO, button.size).has_point(ev.position):
					card_picked.emit(card_id))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 18)
	button.add_child(row)
	# медальон: тёмный круг с латунным ободом + иконка
	var medal := Panel.new()
	medal.custom_minimum_size = Vector2(150, 150)
	medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	medal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ms := StyleBoxFlat.new()
	ms.bg_color = Color(0.09, 0.07, 0.06)
	ms.border_color = rarity_color              # ИЗМЕНЕНО 25.12, 19:30: обод — цвета редкости, как рамка
	ms.set_border_width_all(5)
	ms.set_corner_radius_all(75)
	medal.add_theme_stylebox_override("panel", ms)
	row.add_child(medal)
	var ic := UISkin.icon(_card_icon(card_id, card), 124)
	ic.position = Vector2(13, 13)
	ic.size = Vector2(124, 124)
	medal.add_child(ic)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 4)
	row.add_child(col)
	var title := _label(tr(card.name), 30, Color(1.0, 0.9, 0.62))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title)
	var meta := HBoxContainer.new()
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.add_theme_constant_override("separation", 10)
	col.add_child(meta)
	if card.rarity in ["rare", "epic"]:         # ИЗМЕНЕНО 25.12, 19:30: камешек редкости перед словом
		meta.add_child(UISkin.icon("../arcade/arc_gem_" + card.rarity, 30))
	meta.add_child(_label(tr(Cards.RARITY_NAMES[card.rarity]), 22, rarity_color))
	meta.add_child(_label("· " + tr(Cards.TARGET_NAMES[card.target]), 22, Color(0.82, 0.8, 0.74)))
	if combo:                                   # значок КОМБО — в правом верхнем углу карты, не в строке
		var badge := _badge(tr("COMBO"), Color(0.25, 0.6, 1.0))
		# ИЗМЕНЕНО: PanelContainer растягивает каждого ребёнка на всю карту, поэтому значок
		# кладём в обычный Control-«слой» поверх карты и ставим в правый верхний угол слоя.
		var layer := Control.new()
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(layer)
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -100
		badge.offset_top = -34
		badge.offset_right = 0
		layer.add_child(badge)
	var desc := _label(tr(card.desc), 26, Color(0.97, 0.93, 0.84))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(desc)
	# ИЗМЕНЕНО 03:15: Label с переносом строк не знает свою высоту, пока не знает ширину.
	# Даём ему ширину сразу (ширина экрана − поля колонки − поля рамки − медальон − отступ),
	# тогда он сразу считает «сколько строк» → карта сразу нужной высоты.
	# ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты:) считаем по-настоящему: экран − поля колонки (2×20) − поля рамки
	# (26 + 26) − медальон 150 − промежуток 18 − запас 6 (чтобы буква не касалась обода).
	# ИЗМЕНЕНО 23.12 18:40: ширину считает одна функция _text_width(), а подписи запоминаем в группе —
	#   если окно на ПК растянули/сузили, пока карты открыты, ширина пересчитается (см. _on_resize).
	title.add_to_group("card_text")
	desc.add_to_group("card_text")
	title.custom_minimum_size.x = _text_width()
	desc.custom_minimum_size.x = _text_width()
	return button


# ИЗМЕНЕНО 23.12 18:40: НОВАЯ функция — свободная ширина под текст карты.
# экран − поля колонки (2×20) − поля рамки (34+34) − медальон 150 − промежуток 18 − запас 6.
func _text_width() -> float:
	return maxf(120.0, get_viewport().get_visible_rect().size.x - 40.0 - 68.0 - 150.0 - 18.0 - 6.0)


# ИЗМЕНЕНО 23.12 18:40: НОВАЯ функция — окно поменяло размер.
# Раньше ширина текста запоминалась один раз, при открытии карт. Растянул окно уже ПОСЛЕ —
# и текст оставался старой ширины: вылезал за рамку или обрезался. Теперь подгоняем заново.
func _on_resize() -> void:
	for label in get_tree().get_nodes_in_group("card_text"):
		(label as Control).custom_minimum_size.x = _text_width()


# Значок «КОМБО»: цветная плашка с текстом
func _badge(text: String, color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	style.content_margin_left = 10
	style.content_margin_right = 10
	panel.add_theme_stylebox_override("panel", style)
	panel.add_child(_label(text, 20, Color.WHITE))
	return panel


# ===============================================================
# РЕЖИМ 2: выбрать башню. Кнопка «ВЫБРАТЬ» ставится прямо над башней на экране.
# camera.unproject_position — переводит точку 3D-мира в точку на экране.
# ===============================================================
# ИЗМЕНЕНО: spots — список пар [позиция в мире, что вернуть сигналом] (башня или номер места).
# Так кнопку можно поставить и над разрушенным местом, где башни уже нет.
func show_tower_pick(card_id: String, spots: Array, camera: Camera3D) -> void:
	visible = true   # ИЗМЕНЕНО: тестер-панель открывает выбор места сразу, минуя экран карт
	_cards_box.get_parent().visible = false
	_rays.visible = false
	_pick_root.visible = true
	_dim.color.a = 0.25  # башни должны быть хорошо видны
	for child in _pick_root.get_children():
		if child != _pick_hint:
			child.queue_free()
	var card: Dictionary = Cards.CARDS[card_id]
	# ИЗМЕНЕНО: tr() прямо у текстов — так их находит tools/extract_strings.py для перевода
	var hint := tr("“%s”\nTap the slot to build on") if card.target == "build" else tr("“%s”\nTap the tower to upgrade")
	_pick_hint.text = hint % tr(card.name)

	for spot in spots:
		var screen_pos := camera.unproject_position(spot[0] + Vector3(0, 3.2, 0))
		var button := Button.new()
		button.text = tr("SELECT")
		button.add_theme_font_size_override("font_size", 24)
		UISkin.button(button, "green")       # ИЗМЕНЕНО (21.12, 23:10): нарисованная кнопка
		button.size = Vector2(130, 60)
		button.position = screen_pos - button.size / 2.0
		var payload = spot[1]
		button.pressed.connect(func(): tower_picked.emit(payload))
		_pick_root.add_child(button)

	var cancel := Button.new()
	cancel.text = tr("Back to cards")
	cancel.add_theme_font_size_override("font_size", 28)
	UISkin.button(cancel)                    # ИЗМЕНЕНО (23:10)
	_pick_root.add_child(cancel)
	cancel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	cancel.offset_top = 450
	cancel.offset_bottom = 530
	cancel.offset_left = -170
	cancel.offset_right = 170
	cancel.pressed.connect(func(): pick_cancelled.emit())


func close() -> void:
	visible = false


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	return label
