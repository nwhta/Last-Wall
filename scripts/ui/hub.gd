# hub.gd — ИЗМЕНЕНО (18.12.2026, 20:44, новый файл): ГЛАВНЫЙ ЭКРАН (вместо старого меню).
#
# Внизу 5 вкладок:  Магазин · Герои · БОЙ (по центру) · Замок · Рейтинг
# Вверху: глобальный уровень + полоска опыта, ресурсы, шестерёнка ⚙ (настройки: язык, выход).
#
# Вкладки:
#   Бой     — карта следующего забега и большая кнопка «В БОЙ!»
#   Замок   — закрыт до глобального уровня 3 (замок + подсказка). Открыт — 3D-замок (castle.gd),
#             нажатие на площадку → окно постройки/улучшения здания.
#   Рейтинг — твои рекорды (забеги, лучшая волна, пройденные карты).
#   Магазин, Герои — пока заглушки «Скоро».
#
# Как переключаются вкладки: у каждой вкладки свой Control в _pages; show_tab() прячет все, кроме нужной.
# Замок — 3D-узел; когда открыта вкладка «Замок», прячем 2D-фон, и под интерфейсом виден 3D-двор.
extends Node

const CastleScript = preload("res://scripts/castle/castle.gd")
const Effects = preload("res://scripts/td/effects.gd")
const Maps = preload("res://scripts/td/maps.gd")
const UISkin = preload("res://scripts/ui/skin.gd")             # ИЗМЕНЕНО (21.12, 23:10): картинки интерфейса
const GameMenu = preload("res://scripts/ui/game_menu.gd")
const Manometer = preload("res://scripts/ui/manometer.gd")   # ИЗМЕНЕНО (21.12, 23:30): давление пара   # ИЗМЕНЕНО (23:49): профиль и окно ⚙ — общие с боем
const GAME_SCENE := "res://scenes/main.tscn"
# ИЗМЕНЕНО (решение Никиты 23:54): вкладка «Рейтинг» → «Сокровищница» (сокровищница замка)
# ИЗМЕНЕНО 25.12, 23:30 (План 1): вкладки «Склад» больше нет — запасы открываются в здании «Склад». На её месте «Вылазки».
const TABS := ["shop", "heroes", "battle", "castle", "raids"]
const TAB_NAMES := {"shop": "Shop", "heroes": "Heroes", "battle": "Battle", "castle": "Castle", "raids": "Raids"}
# Каждую вкладку открывает СВОЁ здание. Не построено — вкладка под замком.
const TAB_BUILDING := {"shop": "market", "heroes": "armory", "raids": "radio"}
const HeroesTab = preload("res://scripts/ui/heroes_tab.gd")   # ИЗМЕНЕНО 26.12, 02:00: герои и магазин
const ShopTab = preload("res://scripts/ui/shop_tab.gd")
const LockBadge = preload("res://scripts/ui/lock_badge.gd")
var _tab_locks := {}                      # вкладка → замочек на её кнопке
const RES_COLORS := {"gold": Color(1.0, 0.82, 0.25), "wood": Color(0.6, 0.4, 0.2), "stone": Color(0.7, 0.7, 0.68), "metal": Color(0.65, 0.68, 0.75), "steam": Color(0.85, 0.92, 1.0)}
const RES_NAMES := {"gold": "Coins", "wood": "Wood", "stone": "Stone", "metal": "Metal", "steam": "Steam"}   # ИЗМЕНЕНО 08:20: + камень
const KEEP_STEAM_ID := "boiler"          # ИЗМЕНЕНО (23:30): котлы — в Королевском замке

var _ui: CanvasLayer
var _top: Dictionary = {}               # ИЗМЕНЕНО 27.12.2026: верхняя панель (GameMenu.top_bar) — для refresh_res
var _background: Control
var _pages := {}
var _tab_buttons := {}
var _current_tab := ""
var _castle: Node3D
var _level_label: Label
var _xp_text: Label   # ИЗМЕНЕНО 08:10: «45 / 100» на полоске опыта
var _xp_bar: ProgressBar
var _xp_label: Label
var _res_labels := {}
var _tab_bg: TextureRect              # ИЗМЕНЕНО 25.12, 23:30: нарисованный фон вкладок «Вылазки» и «Магазин»
var _gauge: Control                      # ИЗМЕНЕНО (23:30): манометр давления пара в верхней панели
var _pressure_label: Label
var _options: Control
var _build_panel: PanelContainer
var _build_id := ""
var _gears: Array[Node2D] = []
var _collect_all_button: Button          # ИЗМЕНЕНО (22:14): «Собрать всё» на странице замка
var _trader_button: Button               # ИЗМЕНЕНО 27.12.2026: торговец приехал
var _trader_panel: Control = null
var _banner_busy := 0.0                  # сколько ещё секунд показывается плашка события
var _stored_label: Label                 # ИЗМЕНЕНО: строка «На складе» в окне здания (обновляется живьём)
var _collect_button: Button              # ИЗМЕНЕНО: кнопка «Собрать» в окне здания
var _tick_timer := 0.0                   # ИЗМЕНЕНО: раз в секунду досчитываем производство


func _ready() -> void:
	# Звуки: в бою их создаёт game.gd; здесь — свой звуковой менеджер для хаба и замка
	var sfx = preload("res://scripts/td/sfx.gd").new()
	add_child(sfx)
	Effects.sfx = sfx
	Music.mood("menu")                   # ИЗМЕНЕНО 26.12.2026, 15:08: спокойная мелодия на главном экране
	_ui = CanvasLayer.new()
	add_child(_ui)
	_build_background()
	_build_pages()
	_build_top_bar()
	_build_bottom_nav()
	_build_options()
	_build_build_panel()
	Engine.time_scale = 1.0              # ИЗМЕНЕНО (23:49): в хабе всегда обычная скорость
	Settings.apply_graphics(self)        # ИЗМЕНЕНО (23:49): графика по настройке (тени, разрешение)
	_refresh_top()
	_refresh_storage()   # ИЗМЕНЕНО
	# Куда открываемся: замок только что открылся → анимация; замок открыт → во двор; иначе — бой
	if Profile.castle_reveal_pending:
		show_tab("castle")
		if Curtain.busy:                 # ИЗМЕНЕНО 25.12, 18:00: заставку начинаем, когда экран загрузки открылся
			await Curtain.opened
		_play_castle_reveal()
	else:
		# ИЗМЕНЕНО 24.12, 05:10 (Никита: главное меню — LAST WALL и стена с трупами): открываемся на нём
		show_tab("battle")
		# ИЗМЕНЕНО 27.12.2026 (Никита: «на титульном экране подсвечен "Бой", а мы не в бою»): гасим подсветку всех вкладок
		for t in _tab_buttons:
			_skin_tab(_tab_buttons[t], false)
	# ИЗМЕНЕНО 25.12, 23:30: старое сохранение перевели на 8 зданий → один раз показать, что вернулось
	if not Profile.refund.is_empty():
		_show_refund.call_deferred()


# ИЗМЕНЕНО 25.12, 23:30: надпись «Базу перестроили, вернули …» — висит 5 секунд, потом тает. refund очищаем, чтобы не повторялась.
func _show_refund() -> void:
	var parts: Array = []
	for res in Profile.refund:
		parts.append("+%d %s" % [Profile.refund[res], tr(RES_NAMES[res])])
	Profile.refund = {}
	if Curtain.busy:                     # экран загрузки ещё закрыт — дождаться, иначе надпись никто не увидит
		await Curtain.opened
	var note := PanelContainer.new()
	note.add_theme_stylebox_override("panel", _brass_style(Color(0.12, 0.09, 0.07, 0.95), 3, 24))
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := _label(tr("REFUND") % ", ".join(parts), 24, Color(0.6, 0.95, 0.6))   # с переносом строк: список бывает длинным
	text.custom_minimum_size.x = 540     # ширину задаём сразу: без неё Godot считает высоту как для столбика в 1 букву
	note.add_child(text)
	_ui.add_child(note)
	await get_tree().process_frame       # через кадр размер окна посчитан — ставим его по центру
	note.reset_size()
	note.position = Vector2((get_viewport().get_visible_rect().size.x - note.size.x) / 2.0, 560)
	var tw := note.create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(note, "modulate:a", 0.0, 1.0)
	tw.tween_callback(note.queue_free)


# ===============================================================
# ФОН (для всех вкладок, кроме открытого замка): тёмный металл + шестерёнки
# ===============================================================
const MenuScene = preload("res://scripts/ui/menu_scene.gd")       # ИЗМЕНЕНО 24.12, 05:10
const ThreatGauge = preload("res://scripts/ui/threat_gauge.gd")   # ИЗМЕНЕНО 24.12, 05:10
const HudDamage = preload("res://scripts/ui/hud_damage.gd")       # ИЗМЕНЕНО 24.12, 05:10
var _menu_scene: Control
var _threat_gauge: Control
var _threat_popup: Control
var _top_root: Control


func _build_background() -> void:
	_background = Control.new()
	_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_background)
	# ИЗМЕНЕНО 24.12, 05:10: 3D-сцена главного меню (стена, трупы, ежи, гильзы) — под логотипом
	_menu_scene = MenuScene.new()
	_menu_scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(_menu_scene)
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.075, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.add_child(bg)
	# ИЗМЕНЕНО 25.12, 23:30: фон «Вылазок» — стол с картой и лампой (задание 6, часть D), виден только на этой вкладке
	_tab_bg = TextureRect.new()
	_tab_bg.texture = UISkin.tex("raid_bg")
	_tab_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tab_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_tab_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tab_bg.modulate = Color(0.85, 0.85, 0.85)            # чуть притемнить — чтобы читался текст
	_tab_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab_bg.visible = false
	_background.add_child(_tab_bg)
	for g in [[Vector2(110, 330), 150.0, 14], [Vector2(640, 980), 200.0, 18], [Vector2(620, 430), 80.0, 10]]:
		var gear := _make_gear(g[1], g[2])
		gear.position = g[0]
		_background.add_child(gear)
		_gears.append(gear)


func _make_gear(radius: float, teeth: int) -> Polygon2D:
	var points := PackedVector2Array()
	for k in teeth * 4:
		var angle := TAU * k / (teeth * 4)
		points.append(Vector2(cos(angle), sin(angle)) * (radius if (k % 4) < 2 else radius * 0.82))
	var gear := Polygon2D.new()
	gear.polygon = points
	gear.color = Color(0.55, 0.4, 0.18, 0.2)
	return gear


func _process(delta: float) -> void:
	for k in _gears.size():
		_gears[k].rotation += delta * (0.25 if k % 2 == 0 else -0.35)
	# ИЗМЕНЕНО (22:14): раз в секунду — досчитать склады и обновить надписи.
	# Не каждый кадр: это лишняя работа, а ресурс за секунду прибавляется на доли единицы.
	_tick_timer += delta
	if _tick_timer >= 1.0:
		_tick_timer = 0.0
		Profile.tick()
		_refresh_storage()
		_refresh_threat()   # ИЗМЕНЕНО 24.12, 05:10
		_refresh_events()   # ИЗМЕНЕНО 27.12.2026: плашки событий и кнопка торговца
	_banner_busy -= delta


# ===============================================================
# ИЗМЕНЕНО 27.12.2026, 18:30: СОБЫТИЯ БАЗЫ НА ЭКРАНЕ.
#   _refresh_events (раз в секунду): если плашка свободна — берём первое событие из Profile.events и показываем;
#   кнопка «Торговец» видна, пока он на базе, и пишет, сколько минут осталось.
# ===============================================================
func _refresh_events() -> void:
	if _castle:
		_castle.refresh_trader()          # фургон торговца на базе (появляется/уезжает)
	if _trader_button:
		_trader_button.visible = not Profile.trader_offer.is_empty() and _current_tab == "castle"
		if _trader_button.visible:
			var left := maxi(0, ceili((Profile.trader_leave - Time.get_unix_time_from_system()) / 60.0))
			_trader_button.text = tr("TRADER_BUTTON") % left
	if _banner_busy <= 0.0 and not Profile.events.is_empty():
		var ev: Dictionary = Profile.events.pop_front()
		_show_banner(ev.icon, ev.text)


# Плашка события: выезжает сверху под панелью ресурсов, 3 секунды, уезжает. Иконка — картинка ChatGPT,
#   а если её ещё нет — иконка подходящего ресурса.
func _show_banner(icon: String, text: String) -> void:
	_banner_busy = 3.6
	var plate: Control = PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.18, 0.12, 0.06, 0.94)
	st.set_border_width_all(4)
	st.border_color = Color(1.0, 0.8, 0.35)
	st.set_corner_radius_all(16)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	plate.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var path := "res://assets/ui/icons/%s.png" % icon
	row.add_child(UISkin.icon(icon if ResourceLoader.exists(path) else UISkin.RES_ICONS.wood, 56))
	var l := _label(text, 22, Color(1.0, 0.92, 0.75), false)
	l.custom_minimum_size = Vector2(440, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	plate.add_child(row)
	# ИЗМЕНЕНО 27.12.2026: рамка-баннер от ChatGPT (icon_event_frame, 512 × 160). Ставим её фоном в размере 560 × 175 —
	#   это то же соотношение сторон (×1.09 по обеим осям), то есть картинка НЕ растягивается.
	var frame_path := "res://assets/ui/icons/%s.png" % UISkin.real_name("icons/icon_event_frame").get_file()   # ИЗМЕНЕНО 28.12.2026: реалистичная плашка (задание 15)
	if ResourceLoader.exists(frame_path):
		var framed := Control.new()
		framed.size = Vector2(560, 175)
		var bg := TextureRect.new()
		bg.texture = load(frame_path)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bg.size = framed.size
		framed.add_child(bg)
		plate.remove_child(row)
		row.position = Vector2(46, 30)
		row.size = Vector2(468, 115)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(370, 0)
		framed.add_child(row)
		plate.queue_free()
		plate = framed
	_ui.add_child(plate)
	var vw := get_viewport().get_visible_rect().size.x
	plate.position = Vector2((vw - 560) / 2.0, -120)
	var tw := plate.create_tween()
	tw.tween_property(plate, "position:y", 160.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.6)
	tw.tween_property(plate, "position:y", -140.0, 0.3)
	tw.tween_callback(plate.queue_free)
	Effects.play_sound("ui_pop")


# Окно торговца: что он отдаёт, что просит, кнопки «Обменять» и «Позже»
func _open_trader() -> void:
	if _trader_panel:
		_trader_panel.queue_free()
	var o: Dictionary = Profile.trader_offer
	if o.is_empty():
		return
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(dim)
	_trader_panel = dim
	var box := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.2, 0.14, 0.08)
	st.set_border_width_all(5)
	st.border_color = Color(1.0, 0.78, 0.3)
	st.set_corner_radius_all(22)
	st.content_margin_left = 28
	st.content_margin_right = 28
	st.content_margin_top = 22
	st.content_margin_bottom = 22
	box.add_theme_stylebox_override("panel", st)
	var center := CenterContainer.new()            # окно ровно по центру экрана при любом размере
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	center.add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	box.add_child(col)
	var path := "res://assets/ui/icons/icon_trader.png"
	if ResourceLoader.exists(path):
		var face := UISkin.icon("icon_trader", 110)
		face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(face)
	col.add_child(_label(tr("TRADER_TITLE"), 30, Color(1.0, 0.85, 0.45)))
	col.add_child(_trade_row(tr("TRADER_GIVE"), o.give))
	col.add_child(_trade_row(tr("TRADER_TAKE"), o.take))
	var buy := Button.new()
	buy.text = tr("TRADER_BUY")
	buy.custom_minimum_size = Vector2(300, 70)
	buy.add_theme_font_size_override("font_size", 28)
	buy.disabled = not Profile.trader_can_buy()
	_style_button(buy, Color(0.2, 0.32, 0.12))
	buy.pressed.connect(func():
		if Profile.trader_buy():
			Effects.play_sound("coins")
			GameMenu.refresh_res(_top)
			Profile.events.append({"icon": "icon_trader", "text": tr("TRADER_DONE")})
		dim.queue_free()
		_trader_panel = null)
	col.add_child(buy)
	var later := Button.new()
	later.text = tr("TRADER_LATER")
	later.custom_minimum_size = Vector2(300, 56)
	later.add_theme_font_size_override("font_size", 24)
	_style_button(later)
	later.pressed.connect(func():
		dim.queue_free()
		_trader_panel = null)
	col.add_child(later)


# Строка обмена: «Отдаёшь:» + иконки и числа ресурсов (деталь — иконкой детали)
func _trade_row(title: String, what: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.add_child(_label(title, 24, Color(0.9, 0.85, 0.75), false))
	for res in what:
		row.add_child(UISkin.icon("part_chip" if res == "part" else UISkin.RES_ICONS[res], 48))
		row.add_child(_label(("1 " + tr("PART_ANY")) if res == "part" else str(what[res]), 26, Color.WHITE, false))
	return row


# ИЗМЕНЕНО (22:14): обновить всё, что показывает склады: таблички над зданиями,
# кнопку «Собрать всё», строку «На складе» в открытом окне здания.
func _refresh_storage() -> void:
	if _castle:
		_castle.refresh_labels()
	if _collect_all_button:
		var total := Profile.total_stored()
		_collect_all_button.text = tr("Collect all (%d)") % total
		_collect_all_button.disabled = total == 0
		_collect_all_button.visible = total > 0   # ИЗМЕНЕНО 23.12, 23:15: собирать нечего — кнопку не показываем, не закрывает базу
	if _build_panel.visible and _stored_label and _build_id != "":
		_stored_label.text = _stored_text(_build_id)
		_collect_button.disabled = Profile.stored(_build_id).values().reduce(func(a, b): return a + b, 0) == 0


# «На складе: 37 / 240 Пар» (+ «ПОЛОН!», если склад заполнен — здание стоит)
func _stored_text(id: String) -> String:
	var parts: Array = []
	var have := Profile.stored(id)
	for res in Profile.BUILDINGS[id].produce:
		parts.append("%d / %d %s" % [have.get(res, 0), Profile.storage_cap(id, res), tr(RES_NAMES[res])])
	var text := tr("Stored: %s") % ", ".join(parts)
	if Profile.is_storage_full(id):
		text += "  " + tr("FULL!")
	return text


func _on_collect_pressed() -> void:
	var got := Profile.collect(_build_id)
	_after_collect(got)
	if _build_id == "sawmill":
		_on_plot_selected(_build_id)         # ИЗМЕНЕНО 25.12, 23:30: на Складе видны запасы — перерисовать окно с новыми числами


func _on_collect_all_pressed() -> void:
	var got := Profile.collect_all()
	_after_collect(got)


# После сбора: звон монет, обновить ресурсы наверху, «+N» улетает вверх
func _after_collect(got: Dictionary) -> void:
	var sum := 0
	var parts: Array = []
	for res in got:
		if got[res] > 0:
			sum += got[res]
			parts.append("+%d %s" % [got[res], tr(RES_NAMES[res])])
	if sum == 0:
		return
	Effects.play_sound("ui_coin")   # ИЗМЕНЕНО 25.12, 19:30
	_refresh_top()
	_refresh_storage()
	var pop := _label("  ".join(parts), 34, Color(0.6, 1.0, 0.6), false)
	pop.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pop.position.y -= 120
	_ui.add_child(pop)
	var tw := pop.create_tween()
	tw.tween_property(pop, "position:y", pop.position.y - 120, 1.2)
	tw.parallel().tween_property(pop, "modulate:a", 0.0, 1.2).set_delay(0.5)
	tw.tween_callback(pop.queue_free)


# ===============================================================
# ВЕРХ: уровень, опыт, ресурсы, шестерёнка
# ===============================================================
# ИЗМЕНЕНО (решение Никиты 21.12, 23:06): верх — нарисованная панель (GameMenu.top_bar):
# аватар в гнезде, slot1 — имя и уровень, под ним полоска опыта; slot2 — монеты и дерево,
# slot3 — металл и МАНОМЕТР давления пара (ИЗМЕНЕНО 23:30); шестерёнка справа открывает опции.
func _build_top_bar() -> void:
	var top := GameMenu.top_bar(func(): _options.visible = true, func(): GameMenu.build_profile(_ui))   # ИЗМЕНЕНО 25.12, 23:30: портрет → профиль и рекорды
	_ui.add_child(top.root)
	_top_root = top.root
	# ИЗМЕНЕНО 24.12, 05:10: верхняя панель такая же «побитая», как в бою (следы — по угрозе)
	# ИЗМЕНЕНО 24.12, 05:45 (Никита: «царапины вылезают за панель»): следы — внутри «рамки», которая
	#   обрезает всё, что за её краем (clip_contents), и рамка чуть меньше панели.
	# ИЗМЕНЕНО 29.12.2026, 16:40: побитость панели — общая функция (та же в бою и в вылазке)
	var dmg = GameMenu.hud_wear(top)
	# ИЗМЕНЕНО 24.12, 05:10: кругляш угрозы у портрета; нажал — окошко с подробностями и «Вылазкой»
	_threat_gauge = ThreatGauge.new()
	top.slot1.add_child(_threat_gauge)
	_threat_gauge.value = Profile.threat
	# ИЗМЕНЕНО 24.12, 05:45 (Никита: «нажал на жидкость — она уменьшается: это и есть вылазка,
	#   тратятся крышки и топливо»; окно с текстом убрано — расчёты идут «за кадром»).
	_threat_gauge.pressed.connect(_on_gauge_pressed)
	_xp_bar = top.xp
	_level_label = top.who
	_xp_label = null
	_xp_text = top.xp_text
	# ИЗМЕНЕНО 27.12.2026, 03:30: плашки ресурсов теперь строит сама верхняя панель (одинаково на базе и в бою)
	_top = top
	_res_labels = top.res_labels
	_pressure_label = top.power_label
	_gauge = top.power_label


func _refresh_top() -> void:
	_level_label.text = tr("Lv. %d") % Profile.global_level   # ИЗМЕНЕНО (02:25): только уровень, крупно
	_xp_bar.value = float(Profile.global_xp) / Profile.xp_to_next() * 100.0
	if _xp_text:
		_xp_text.text = "%d / %d" % [Profile.global_xp, Profile.xp_to_next()]   # ИЗМЕНЕНО 08:10: видно, сколько осталось
	GameMenu.refresh_res(_top)   # ИЗМЕНЕНО 27.12.2026: числа и ток — общей функцией панели


# ===============================================================
# НИЗ: 5 вкладок. «Бой» по центру — крупнее.
# ===============================================================
# ИЗМЕНЕНО (решение Никиты 21.12, 23:06): низ — нарисованная полка bottom_nav (720×150) и 5 вкладок-
# картинок tab_normal / tab_selected (по 144 px = 720 / 5, ровно по гнёздам полки).
# Выбранная вкладка — приподнятая, с бирюзовым свечением (картинка tab_selected).
func _build_bottom_nav() -> void:
	if not Style.TOY:
		_build_bottom_nav_real()
		return
	var nav := Control.new()
	nav.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	# ИЗМЕНЕНО 27.12.2026, 16:20 (игрушечный стиль, ЗАДАНИЕ 9G): «main меню» — панель main_menu_bar от ChatGPT
	#   (1440×260 → 720×130, ровно ×0.5) с 5 утопленными ячейками; пропорции не меняем (KEEP_ASPECT_COVERED).
	nav.offset_top = -130
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(nav)
	var shelf := TextureRect.new()
	shelf.texture = UISkin.tex("toy/main_menu_bar")
	shelf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shelf.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	shelf.set_anchors_preset(Control.PRESET_FULL_RECT)
	shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_child(shelf)
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.offset_left = 14                                   # кнопки ровно в ячейках панели (у краёв — болты)
	bar.offset_right = -14
	bar.offset_top = 10
	bar.offset_bottom = -12
	bar.add_theme_constant_override("separation", 8)
	nav.add_child(bar)
	for tab in TABS:
		var b := Button.new()
		b.text = TAB_NAMES[tab]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# ИЗМЕНЕНО (02:25): крупнее для телефона
		b.add_theme_font_size_override("font_size", 20 if tab == "battle" else 17)   # ИЗМЕНЕНО 27.12.2026: ячейки ниже — текст мельче
		UISkin.button_icon(b, TOY_TAB_ICONS[tab], 66 if tab == "battle" else 58, true)   # ИЗМЕНЕНО 27.12.2026: игрушечные иконки ChatGPT
		b.clip_text = true
		b.add_theme_color_override("font_color", UISkin.TEXT)
		b.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02))
		b.add_theme_constant_override("outline_size", 6)
		# ИЗМЕНЕНО 24.12, 05:10 (Никита: «нажимаю внизу "Бой" — идёт в бой»): вкладка «Бой» сразу запускает бой
		if tab == "battle":
			b.pressed.connect(func(): Curtain.go(GAME_SCENE))   # ИЗМЕНЕНО 25.12, 18:00: через занавес — недостроенный бой не видно
		else:
			b.pressed.connect(show_tab.bind(tab))
		bar.add_child(b)
		_tab_buttons[tab] = b
		# ИЗМЕНЕНО 25.12, 23:30: замочек в углу кнопки — видно, пока здание этой вкладки не построено
		if TAB_BUILDING.has(tab):
			var lock := LockBadge.new()
			lock.position = Vector2(84, 6)
			b.add_child(lock)
			_tab_locks[tab] = lock
	_refresh_locks()


# ИЗМЕНЕНО 28.12.2026 (Никита: «вернём реалистичный — всё как было»): НИЖНЕЕ МЕНЮ КАК В 0.6.5 — нарисованная полка
#   bottom_nav (720 × 150) и 5 вкладок-картинок tab_normal / tab_selected с реалистичными иконками (UISkin.TAB_ICONS).
func _build_bottom_nav_real() -> void:
	var nav := Control.new()
	nav.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	nav.offset_top = -150
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(nav)
	var shelf := TextureRect.new()
	shelf.texture = UISkin.tex("bottom_nav")
	shelf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shelf.stretch_mode = TextureRect.STRETCH_SCALE
	shelf.set_anchors_preset(Control.PRESET_FULL_RECT)
	shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_child(shelf)
	# ИЗМЕНЕНО 28.12.2026, 18:45 (Никита: «царапины, вмятины, кровь — на всех панелях»): полка нижнего меню тоже побита.
	#   Следы — над полкой, но под вкладками: надписи и иконки всегда читаются.
	var nav_dmg = HudDamage.new()
	nav_dmg.clip_contents = true
	nav.add_child(nav_dmg)
	nav_dmg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	nav_dmg.offset_top = 8
	nav_dmg.level = Profile.threat / 100.0
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.add_theme_constant_override("separation", 0)
	nav.add_child(bar)
	for tab in TABS:
		var b := Button.new()
		b.text = TAB_NAMES[tab]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 24 if tab == "battle" else 21)
		UISkin.button_icon(b, UISkin.TAB_ICONS[tab], 60 if tab == "battle" else 56, true)
		b.clip_text = true
		b.add_theme_color_override("font_color", UISkin.TEXT)
		b.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.02))
		b.add_theme_constant_override("outline_size", 6)
		if tab == "battle":
			b.pressed.connect(func(): Curtain.go(GAME_SCENE))
		else:
			b.pressed.connect(show_tab.bind(tab))
		bar.add_child(b)
		_tab_buttons[tab] = b
		if TAB_BUILDING.has(tab):
			var lock := LockBadge.new()
			lock.position = Vector2(92, 26)
			b.add_child(lock)
			_tab_locks[tab] = lock
	_refresh_locks()


# ИЗМЕНЕНО 25.12, 23:30: открыта ли вкладка (построено ли её здание)
# ИЗМЕНЕНО 26.12.2026, 13:40 (Никита: «сейчас ничего не должно быть закрыто»): ДЛЯ ИСПЫТАНИЙ открыты ВСЕ вкладки и нет замков.
#   ВЕРНУТЬ false перед выпуском!
const TEST_OPEN := true

func _tab_open(tab: String) -> bool:
	if TEST_OPEN:
		return true
	return not TAB_BUILDING.has(tab) or Profile.building_level(TAB_BUILDING[tab]) > 0


# ИЗМЕНЕНО 25.12, 23:30: показать или спрятать замочки. Зовём при запуске и после каждой стройки.
func _refresh_locks() -> void:
	for tab in _tab_locks:
		_tab_locks[tab].visible = not _tab_open(tab)


# ИЗМЕНЕНО 27.12.2026, 16:20: иконки вкладок — игрушечные (ЗАДАНИЕ 9G)
const TOY_TAB_ICONS := {"shop": "../toy/tab_shop", "heroes": "../toy/tab_survivors", "battle": "../toy/tab_battle",
	"castle": "../toy/tab_base", "raids": "../toy/tab_raids"}

# Вид вкладки (ИЗМЕНЕНО 27.12.2026): ячейки нарисованы на самой панели, поэтому обычная вкладка — прозрачная;
#   выбранная — светится: голубая подложка, толстая жёлтая обводка, скруглённые углы, иконка чуть выше.
func _skin_tab(b: Button, selected: bool) -> void:
	if not Style.TOY:          # ИЗМЕНЕНО 28.12.2026: реалистичная вкладка-картинка (как в 0.6.5)
		var name := "tab_selected" if selected else "tab_normal"
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			var t := StyleBoxTexture.new()
			t.texture = UISkin.tex(name)
			t.content_margin_top = 16 if selected else 34
			t.content_margin_bottom = 14 if selected else 28
			t.modulate_color = Color(1.1, 1.08, 1.0) if state == "hover" else Color.WHITE
			b.add_theme_stylebox_override(state, t)
		return
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.35, 0.7, 1.0, 0.35) if selected else Color(1, 1, 1, 0.08 if state == "hover" else 0.0)
		s.set_corner_radius_all(18)
		if selected:
			s.set_border_width_all(4)
			s.border_color = Color(1.0, 0.85, 0.25)
		s.content_margin_top = 4 if selected else 10
		s.content_margin_bottom = 6
		b.add_theme_stylebox_override(state, s)


func show_tab(tab: String) -> void:
	_current_tab = tab
	_build_panel.visible = false
	for t in _pages:
		_pages[t].visible = (t == tab)
	# ИЗМЕНЕНО (23:10): выбранная вкладка — картинка tab_selected (приподнята, бирюзовое свечение)
	for t in _tab_buttons:
		_skin_tab(_tab_buttons[t], t == tab)
	var castle_open := tab == "castle" and Profile.castle_unlocked
	if castle_open and _castle == null:
		_castle = CastleScript.new()
		_castle.async_build = Curtain.busy   # ИЗМЕНЕНО 29.12.2026: за занавесом загрузки — строить по шагам (см. castle.gd)
		add_child(_castle)
		_castle.plot_selected.connect(_on_plot_selected)
		_castle.trader_tapped.connect(_open_trader)   # ИЗМЕНЕНО 27.12.2026: нажатие на фургон торговца
		# ИЗМЕНЕНО 25.12, 18:00: настройка графики — и для базы. Раньше её применяли в _ready(), когда базы ещё
		#   НЕТ, поэтому база всегда рисовала самые дорогие тени, даже на «Низкой».
		Settings.apply_graphics(_castle)
	if _castle:
		_castle.visible = castle_open
		# ИЗМЕНЕНО 25.12, 18:00: ушли с базы — «заморозить» её ЦЕЛИКОМ. set_process ниже останавливает только сам
		#   castle.gd, а его дети (зомби за стеной, люди, танк, птицы) продолжали ходить и тратить процессор
		#   на невидимой базе. PROCESS_MODE_DISABLED останавливает узел вместе со всеми детьми, их звуками и анимациями.
		_castle.process_mode = Node.PROCESS_MODE_INHERIT if castle_open else Node.PROCESS_MODE_DISABLED
		_castle.set_process(castle_open)
		_castle.set_process_unhandled_input(castle_open)
		_castle.camera.current = castle_open
	_background.visible = not castle_open and tab != "battle"
	_menu_scene.visible = tab == "battle"            # ИЗМЕНЕНО 24.12, 05:10: стена — только в главном меню
	_menu_scene.set_active(tab == "battle")         # ИЗМЕНЕНО 24.12, 05:45: невидимое меню не рисует свой 3D-мир
	if _top_root:
		_top_root.visible = tab != "battle"           # ИЗМЕНЕНО 24.12, 05:45 (Никита): в главном меню верхней панели нет
	if _threat_gauge:
		_threat_gauge.visible = castle_open           # кругляш угрозы — только на экране базы
	if _threat_popup:
		_threat_popup.visible = false
	# ИЗМЕНЕНО 26.12.2026, 15:08 (Никита: «все вкладки к одному виду, возьми самую сочную»): у «Выживших» тоже нарисованный фон (были шестерёнки)
	_tab_bg.visible = tab in ["raids", "shop", "heroes"]
	for g in _gears:
		g.visible = not _tab_bg.visible          # шестерёнки лежали поверх нарисованного фона
	if _tab_bg.visible:                        # два нарисованных фона, показывает их один узел
		_tab_bg.texture = UISkin.tex("shop/bg" if tab == "shop" else "raid_bg")
	if TAB_BUILDING.has(tab):
		_fill_locked_page(tab)              # ИЗМЕНЕНО 25.12, 23:30: пока открыта другая вкладка, здание могли построить


# ИЗМЕНЕНО 25.12, 18:00 (План 1: «вкладка База зависает при первом открытии»): ПОДГОТОВИТЬ БАЗУ ЗАРАНЕЕ.
# Зовёт занавес (curtain.gd), пока экран загрузки закрыт: открываем вкладку базы, строим и рисуем её
# по кусочкам за занавесом и возвращаемся на прежнюю вкладку. Потом нажатие на «Базу» только ПОКАЗЫВАЕТ готовое.
func warm_up() -> void:
	if not Profile.castle_unlocked or _castle != null:
		return
	var back := _current_tab
	Curtain._begin("постройка базы")             # ИЗМЕНЕНО 26.12.2026, 11:40: имя этапа — видно, если застрянет
	await get_tree().process_frame               # дать экрану загрузки нарисоваться до тяжёлого кадра
	Curtain.hide_3d()                            # пока база не достроена — не рисовать её
	show_tab("castle")
	if not _castle.is_built:                     # ИЗМЕНЕНО 29.12.2026: база строится по шагам — ждём, пока достроится
		await _castle.built
		Settings.apply_graphics(_castle)         # настройку графики — ещё раз, на всё достроенное
	for i in 3:                                  # склейка деталей (_merge_static) идёт через кадр после постройки
		await get_tree().process_frame
	_castle.sync_now()                           # игра на паузе — время суток и фонари выставить вручную
	Curtain._begin("отрисовка базы")
	await Curtain.warm(_castle, 0.8, 1.0)          # ИЗМЕНЕНО 29.12.2026: 65–80 % — постройка по шагам
	show_tab(back)


# ===============================================================
# СТРАНИЦЫ ВКЛАДОК
# ===============================================================
func _build_pages() -> void:
	for tab in TABS:
		var page := VBoxContainer.new()
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		page.offset_top = GameMenu.TOP_BAR_H + 22   # ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты:) под новую, более низкую панель
		page.offset_bottom = -130 if Style.TOY else -150   # ИЗМЕНЕНО 28.12.2026: реалистичное нижнее меню — 150
		page.offset_left = 40
		page.offset_right = -40
		page.alignment = BoxContainer.ALIGNMENT_CENTER
		page.add_theme_constant_override("separation", 26)
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE   # пустые места не мешают нажимать на 3D-замок
		_ui.add_child(page)
		_pages[tab] = page
	# --- Бой ---
	var battle: VBoxContainer = _pages.battle
	# ИЗМЕНЕНО 23.12 00:50: вместо текста «LAST WALL» — логотип от ChatGPT (буквы на бетоне).
	# TextureRect сам держит пропорции картинки (1024×400), по ширине — сколько даст колонка.
	var title := TextureRect.new()
	title.texture = UISkin.tex("logo_lastwall")
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title.custom_minimum_size = Vector2(0, 250)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle.add_child(title)
	# ИЗМЕНЕНО 24.12, 05:10 (Никита): кнопка «В БОЙ!», «Следующая карта» и панель угрозы с этой страницы убраны —
	#   бой запускает нижняя вкладка «Бой», угроза — кругляш у портрета на экране базы.
	#   Логотип — выше (страница прижата к верху), под ним видна 3D-стена (menu_scene.gd).
	battle.alignment = BoxContainer.ALIGNMENT_BEGIN
	if not Profile.castle_unlocked:
		battle.add_child(_label(tr("Reach global level %d to unlock the Castle") % Profile.CASTLE_LEVEL, 24, Color(0.95, 0.6, 0.3)))
	# --- Замок (закрытый) ---
	var castle_page: VBoxContainer = _pages.castle
	if not Profile.castle_unlocked:
		castle_page.add_child(_label(tr("Castle is locked"), 40, Color(1.0, 0.85, 0.5)))
		castle_page.add_child(_label(tr("Reach global level %d to unlock the Castle") % Profile.CASTLE_LEVEL, 26, Color(0.85, 0.8, 0.72)))
		castle_page.add_child(_label(tr("There you will build factories, a market, a lab — and make your towers stronger between runs."), 22, Color(0.7, 0.68, 0.62)))
	else:
		# ИЗМЕНЕНО 23.12, 23:15 (обзор аванпоста): подсказка мельче и сама исчезает через 4 с —
		#   большая плашка закрывала пол-экрана базы. Твин: ждём 4 с → за 1 с прозрачность до 0 → прячем.
		var hint := _hint_label(tr("Tap a plot to build or upgrade"))
		castle_page.add_child(hint)
		var fade := hint.create_tween()
		fade.tween_interval(4.0)
		fade.tween_property(hint, "modulate:a", 0.0, 1.0)
		fade.tween_callback(func(): hint.visible = false)
		castle_page.alignment = BoxContainer.ALIGNMENT_BEGIN
		# ИЗМЕНЕНО (22:14): кнопка «Собрать всё» — забрать ресурсы со всех складов одним нажатием
		_collect_all_button = Button.new()
		_collect_all_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_collect_all_button.custom_minimum_size = Vector2(320, 64)
		_collect_all_button.add_theme_font_size_override("font_size", 26)
		_style_button(_collect_all_button, Color(0.2, 0.3, 0.12))
		_collect_all_button.pressed.connect(_on_collect_all_pressed)
		UISkin.button_icon(_collect_all_button, "icon_collect", 44)   # ИЗМЕНЕНО (23:55)
		castle_page.add_child(_collect_all_button)
		# ИЗМЕНЕНО 27.12.2026, 18:30: кнопка «Торговец» (событие 2) — видна, только пока торговец на базе
		_trader_button = Button.new()
		_trader_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_trader_button.custom_minimum_size = Vector2(320, 64)
		_trader_button.add_theme_font_size_override("font_size", 26)
		_style_button(_trader_button, Color(0.45, 0.25, 0.08))
		_trader_button.pressed.connect(_open_trader)
		_trader_button.visible = false
		castle_page.add_child(_trader_button)
	# ИЗМЕНЕНО 25.12, 23:30: Магазин, Выжившие и Вылазки собирает _fill_locked_page — у всех трёх вид одинаковый
	for tab in TAB_BUILDING:
		_fill_locked_page(tab)


# ИЗМЕНЕНО 25.12, 23:30 (Никита: «всё унифицировано»): СТРАНИЦА ВКЛАДКИ, КОТОРУЮ ОТКРЫВАЕТ ЗДАНИЕ. Одна функция на три вкладки.
#   Здание не построено → его иконка, «Построй …» и кнопка «На базу» — она сразу открывает окно этого здания.
#   Построено → «Скоро» и о чём будет вкладка (сами экраны — следующий шаг плана).
#   Собираем заново при каждом открытии вкладки: так страница не отстаёт от стройки.
const TAB_ABOUT := {"shop": "SHOP_ABOUT",
	"heroes": "Heroes will stand on the wall instead of towers and level up between runs.",
	"raids": "RAIDS_ABOUT"}

# ИЗМЕНЕНО 25.12, 23:30: ЧТО ПОКАЗЫВАЮТ КАРТОЧКИ. Картинка → подпись (подписи — ключи перевода: Sarge → Сарж).
const HEROES := {"sarge": "Sarge", "hawk": "Hawk", "roxy": "Roxy", "bigjoe": "Big Joe", "doc": "Doc", "rex": "Rex"}
const GOODS := {"boost_xp": "Double XP", "boost_reroll": "Reroll", "boost_second": "Second chance",
	"pack_scrap_big": "Wood", "pack_concrete_big": "Stone", "pack_fuel_big": "Metal"}

# ИЗМЕНЕНО 25.12, 23:30: СЕТКА КАРТОЧЕК 3 × 2 — одна функция для «Выживших» и «Магазина» (картинки ChatGPT, задание 6, части F и G).
#   items — словарь «имя картинки → подпись»; folder — папка в assets/ui; badge — приставка второй, маленькой
#   картинки в углу (у героев это суперудар: "ult_" + имя), пустая строка — без неё.
#   open = false (здания ещё нет) → картинки тёмные, как силуэты: видно, что получишь, но пока не твоё.
func _cards_grid(items: Dictionary, folder: String, badge: String, open: bool) -> Control:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxTexture.new()              # синяя рамка карточки: углы (28 px) не тянутся, тянется середина
	frame.texture = UISkin.tex("shop/tile")
	frame.set_texture_margin_all(28)
	frame.set_content_margin_all(14)
	var tint := Color.WHITE if open else Color(0.22, 0.24, 0.3)
	for id in items:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", frame)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(cell)
		var pic := TextureRect.new()
		pic.texture = UISkin.tex(folder + "/" + id)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(174, 186)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.self_modulate = tint                     # self_: красит только саму картинку, а не значок в углу
		cell.add_child(pic)
		if badge != "":
			var mark := TextureRect.new()
			mark.texture = UISkin.tex(folder + "/" + badge + id)
			mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			mark.position = Vector2(118, 124)
			mark.size = Vector2(62, 62)
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mark.modulate = tint
			pic.add_child(mark)
		var name_l := _label(tr(items[id]), 17, Color(1.0, 0.85, 0.5), false)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.clip_text = true                      # длинная подпись не раздвигает карточку — все шесть одной ширины
		cell.add_child(name_l)
		grid.add_child(card)
	return grid


func _fill_locked_page(tab: String) -> void:
	var page: VBoxContainer = _pages[tab]
	for child in page.get_children():
		page.remove_child(child)                 # сразу, а не в конце кадра — иначе кадр видны обе версии
		child.queue_free()
	var id: String = TAB_BUILDING[tab]
	page.add_child(_label(tr(TAB_NAMES[tab]), 48, Color(1.0, 0.85, 0.5)))
	page.add_theme_constant_override("separation", 14)
	# ИЗМЕНЕНО 26.12, 02:30: открытые «Выжившие» и «Магазин» прижаты к верху: полки разной высоты, и по центру кнопки прыгали бы под пальцем
	page.alignment = BoxContainer.ALIGNMENT_BEGIN if _tab_open(tab) else BoxContainer.ALIGNMENT_CENTER   # ИЗМЕНЕНО 26.12.2026, 15:08: и у «Вылазок» — заголовок на одной высоте у всех
	# ИЗМЕНЕНО 26.12, 02:00: здание построено → настоящая вкладка (heroes_tab.gd, shop_tab.gd). Витрина ниже — пока закрыто.
	if _tab_open(tab) and tab == "heroes":
		HeroesTab.build(self, page)
		return
	if _tab_open(tab) and tab == "raids":
		_build_raids(page)
		return
	if _tab_open(tab) and tab == "shop":
		ShopTab.build(self, page)
		return
	if tab == "heroes":
		page.add_child(_cards_grid(HEROES, "heroes", "ult_", _tab_open(tab)))
	if tab == "shop":
		page.add_child(_cards_grid(GOODS, "shop", "", _tab_open(tab)))
	if tab == "raids":                           # места, куда поедем, — метки ChatGPT (задание 6, часть D)
		var pins := HBoxContainer.new()
		pins.alignment = BoxContainer.ALIGNMENT_CENTER
		pins.add_theme_constant_override("separation", 14)
		pins.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for poi in ["factory", "hospital", "military", "airport"]:
			var pin := UISkin.icon("poi_" + poi, 130)
			pin.modulate = Color.WHITE if _tab_open(tab) else Color(0.45, 0.45, 0.5)
			pins.add_child(pin)
		page.add_child(pins)
	if _tab_open(tab):
		page.add_child(_label(tr("Coming soon"), 30, Color(0.6, 0.95, 0.6)))
	else:
		if tab == "raids":                       # на других вкладках место заняли карточки — иначе кнопка не влезает
			var pic := UISkin.icon(UISkin.BUILDING_ICONS[id], 130)
			pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			page.add_child(pic)
		page.add_child(_label(tr("NEED_BUILDING") % tr(Profile.BUILDINGS[id].name), 30, Color(1.0, 0.75, 0.4)))
	page.add_child(_label(tr(TAB_ABOUT[tab]), 24, Color(0.88, 0.85, 0.78)))
	if not _tab_open(tab) and Profile.castle_unlocked:
		var go := Button.new()
		go.text = "To the castle"
		go.custom_minimum_size = Vector2(320, 76)
		go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		go.add_theme_font_size_override("font_size", 28)
		_style_button(go, Color(0.2, 0.3, 0.12))
		go.pressed.connect(func():
			show_tab("castle")
			_on_plot_selected(id))
		page.add_child(go)


# КТО ИДЁТ В ВЫЛАЗКУ (ИЗМЕНЕНО 26.12.2026, 15:08; Никита: «сколько у нас героев — 6»): шесть портретов в ряд, выбранный — в золотой рамке.
#   Кого ещё не позвали — серый; но пока TEST_OPEN, для проверки можно играть всеми.
func _hero_row() -> Control:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 5)
	for id in HeroesTab.Survivors.DATA:
		var open: bool = TEST_OPEN or Profile.hero_level(id) > 0
		var card := HeroesTab.card_button(Vector2(100, 140), Profile.raid_hero == id)
		card.add_child(HeroesTab._picture("heroes/" + id, Vector2(11, 8), Vector2(78, 90)))
		card.add_child(HeroesTab._line(tr(HeroesTab.Survivors.DATA[id].name), 14, Color(1.0, 0.88, 0.6), 97))
		var lvl := Profile.hero_level(id)
		card.add_child(HeroesTab._line(tr("Lv. %d") % maxi(lvl, 1), 13, Color(0.75, 0.85, 0.95), 114))
		card.disabled = not open
		card.modulate = Color.WHITE if open else Color(0.5, 0.5, 0.55)
		card.pressed.connect(func():
			Profile.raid_hero = id
			Profile._save()
			_fill_locked_page("raids"))                      # перерисовать страницу — рамка переедет
		row.add_child(card)
	return row


# ИЗМЕНЕНО 26.12, 02:40: ВКЛАДКА «ВЫЛАЗКИ». Четыре места: завод открыт, остальные «Скоро». Ниже — запас деталей и кнопка «На завод».
func _build_raids(page: VBoxContainer) -> void:
	page.add_theme_constant_override("separation", 14)
	page.add_child(_label(tr("RAID_PICK"), 26, Color(1.0, 0.88, 0.6)))
	page.add_child(_hero_row())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	for poi in ["factory", "hospital", "military", "airport"]:
		var on: bool = poi == "factory"
		var card := HeroesTab.card_button(Vector2(270, 170), on)
		var pic := HeroesTab._picture("icons/poi_" + poi, Vector2(88, 8), Vector2(94, 94))
		card.add_child(pic)
		card.add_child(HeroesTab._line(tr("POI_" + poi), 22, Color(1.0, 0.88, 0.6), 104))
		card.add_child(HeroesTab._line(tr("POI_READY") if on else tr("Coming soon"), 18, Color(0.6, 0.95, 0.6) if on else Color(0.7, 0.7, 0.75), 132))
		card.disabled = not on
		if on:
			card.pressed.connect(_start_raid)
		else:
			pic.modulate = Color(0.45, 0.45, 0.5)
		grid.add_child(card)
	page.add_child(grid)
	if Profile.raid_rank > 0:
		page.add_child(_label(tr("RAID_RANK") % [Profile.raid_rank + 1, Profile.raid_rank * 15], 20, Color(1.0, 0.6, 0.45)))
	# ИЗМЕНЕНО 26.12.2026, 13:40: ЗАПАС ДЕТАЛЕЙ с подписями: картинка, имя, сколько есть и для каких зданий нужна
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	list.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for id in Profile.PARTS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		line.add_child(UISkin.icon("part_" + id, 44))
		var uses: Array = Profile.part_used_by(id).map(func(b): return tr(Profile.BUILDINGS[b].name))
		var t := _label("%s: %d" % [tr("PART_" + id), Profile.parts.get(id, 0)], 21, Color(1.0, 0.88, 0.6), false)
		t.custom_minimum_size.x = 230
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		line.add_child(t)
		line.add_child(_label("→ " + ", ".join(uses), 18, Color(0.8, 0.85, 0.9), false))
		list.add_child(line)
	page.add_child(list)
	var go := Button.new()
	go.text = tr("RAID_GO")
	go.custom_minimum_size = Vector2(400, 92)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.add_theme_font_size_override("font_size", 34)
	_style_button(go, Color(0.2, 0.3, 0.12))
	go.pressed.connect(_start_raid)
	page.add_child(go)
	# ИЗМЕНЕНО 27.12.2026, 16:45 (рекомендация 2): под кнопкой — сколько стоит паёк и хватает ли еды.
	#   Хватает — строка жёлтая; нет — красная с предупреждением, что герой пойдёт голодным.
	var fed: bool = Profile.resources.wood >= Profile.RAID_FOOD
	var ration := _label(tr("RAID_RATION") % [Profile.RAID_FOOD, Profile.resources.wood] + ("" if fed else "\n" + tr("RAID_HUNGRY_WARN")),
		20, Color(1.0, 0.88, 0.5) if fed else Color(1.0, 0.45, 0.4), false)
	ration.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ration.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(ration)


func _start_raid() -> void:
	Profile.feed_raid_hero()          # ИЗМЕНЕНО 27.12.2026: списываем паёк (или помечаем «голоден»)
	Curtain.go("res://scenes/raid.tscn")


func _hint_label(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _brass_style(Color(0.12, 0.09, 0.07, 0.85), 2, 10))
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(_label(text, 18, Color(1.0, 0.88, 0.6), false))   # ИЗМЕНЕНО 23.12, 23:15: шрифт 22 → 18
	return p


# ИЗМЕНЕНО 25.12, 23:30: ЗАПАСЫ — теперь внутри окна здания «Склад» (раньше была отдельная вкладка).
const INV_SLOTS := 10                    # ИЗМЕНЕНО 25.12, 23:30: 5 × 2 ячейки (было 15) — окно не закрывает всю базу
var _inv_slots: Array = []
var _inv_info: Label


# Склад: деревянная доска с полками (storage_panel) + сетка ячеек. Нажал на ячейку — она подсвечена
# (inventory_slot_selected), снизу написано, что в ней.
func _build_inventory() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var shelf := PanelContainer.new()
	var st := StyleBoxTexture.new()
	st.texture = UISkin.tex("storage_panel")
	st.texture_margin_left = 60
	st.texture_margin_right = 60
	st.texture_margin_top = 50
	st.texture_margin_bottom = 50
	st.set_content_margin_all(34)
	shelf.add_theme_stylebox_override("panel", st)
	box.add_child(shelf)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	shelf.add_child(grid)
	_inv_slots.clear()
	var items: Array = []
	for res in Profile.RESOURCES:
		items.append({"icon": UISkin.RES_ICONS[res], "count": Profile.resources.get(res, 0), "name": tr(RES_NAMES[res])})
	for k in INV_SLOTS:
		var item: Dictionary = items[k] if k < items.size() else {}
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(96, 96)
		slot.pressed.connect(_select_slot.bind(k, item))
		grid.add_child(slot)
		_inv_slots.append(slot)
		if not item.is_empty():
			var ic := UISkin.icon(item.icon, 64)
			ic.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
			ic.offset_left = -32
			ic.offset_top = -36
			ic.offset_right = 32
			ic.offset_bottom = 28
			slot.add_child(ic)
			var n := _label(_short(item.count), 20, Color(1.0, 0.95, 0.8), false)
			n.add_theme_color_override("font_outline_color", Color.BLACK)
			n.add_theme_constant_override("outline_size", 5)
			n.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			n.offset_left = -60
			n.offset_top = -28
			n.offset_right = -10
			n.offset_bottom = -6
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			slot.add_child(n)
	_inv_info = _label(tr("Tap a cell"), 22, Color(0.9, 0.85, 0.75), false)
	box.add_child(_inv_info)
	_select_slot(-1, {})
	return box


func _select_slot(index: int, item: Dictionary) -> void:
	for k in _inv_slots.size():
		var name := "inventory_slot_selected" if k == index else "inventory_slot"
		for state in ["normal", "hover", "pressed", "focus"]:
			var s := StyleBoxTexture.new()
			s.texture = UISkin.tex(name)
			_inv_slots[k].add_theme_stylebox_override(state, s)
	if index < 0:
		return
	_inv_info.text = ("%s: %d" % [item.name, item.count]) if not item.is_empty() else tr("Empty cell")


# ===============================================================
# ОКНО ЗДАНИЯ (снизу, над вкладками): название, уровень, что даёт, цена, кнопка
# ===============================================================
func _build_build_panel() -> void:
	_build_panel = PanelContainer.new()
	_build_panel.add_theme_stylebox_override("panel", _brass_style(Color(0.12, 0.09, 0.07, 0.95), 3, 16))
	_build_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_build_panel.offset_left = 16
	_build_panel.offset_right = -16
	_build_panel.offset_bottom = -146
	_build_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_build_panel.visible = false
	# ИЗМЕНЕНО 22.12, 06:55 (решение Никиты): нажал МИМО окна здания — окно закрывается,
	# как будто на здание и не нажимали. Под окном — прозрачный «ловец» во весь экран:
	# он виден только пока открыто окно, ловит нажатие и закрывает окно (а не пропускает его в замок).
	var dismiss := Control.new()
	dismiss.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dismiss.mouse_filter = Control.MOUSE_FILTER_STOP
	dismiss.visible = false
	dismiss.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and not ev.pressed:
			_build_panel.visible = false)
	_ui.add_child(dismiss)
	# окно и ловец — вместе: показали окно → показали ловца (сигнал visibility_changed)
	_build_panel.visibility_changed.connect(func(): dismiss.visible = _build_panel.visible)
	_ui.add_child(_build_panel)


const Bestiary = preload("res://scripts/ui/bestiary.gd")   # ИЗМЕНЕНО 25.12, 02:50
var _lab_tab := "research"
const LabTabIcon = preload("res://scripts/ui/lab_tab_icon.gd")   # ИЗМЕНЕНО 24.12, 21:00: колба и книга

func _on_plot_selected(id: String) -> void:
	_build_id = id
	for child in _build_panel.get_children():
		_build_panel.remove_child(child)
		child.queue_free()
	var info: Dictionary = Profile.BUILDINGS[id]
	var level := Profile.building_level(id)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_build_panel.add_child(col)
	var head := tr(info.name) + ("   " + tr("Lv. %d") % level if level > 0 else "   " + tr("not built"))
	# ИЗМЕНЕНО (23:55): в шапке окна — иконка здания от ChatGPT
	var head_row := HBoxContainer.new()
	head_row.alignment = BoxContainer.ALIGNMENT_CENTER
	head_row.add_theme_constant_override("separation", 12)
	head_row.add_child(UISkin.icon(UISkin.BUILDING_ICONS.get(id, "bld_hq"), 72))
	head_row.add_child(_label(head, 32, Color(1.0, 0.85, 0.5), false))
	col.add_child(head_row)
	# ИЗМЕНЕНО 25.12, 02:50 (Никита: «в лаборатории 2 вкладки: Исследования и Бестиарий»).
	#   Вкладки — две кнопки; выбранная подсвечена. «Исследования» — обычное окно здания (ниже),
	#   «Бестиарий» — справочник по увиденным монстрам (bestiary.gd) с прокруткой.
	if id == "lab" and level > 0:
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 10)
		tabs.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(tabs)
		# ИЗМЕНЕНО 24.12, 21:00 (Никита): вместо кнопок — нарисованные колба и книга (lab_tab_icon.gd)
		#   с анимацией при наведении. Под иконкой — короткая подпись, чтобы было понятно без наведения.
		for t in ["research", "bestiary"]:
			var box := VBoxContainer.new()
			box.alignment = BoxContainer.ALIGNMENT_CENTER
			var ic: Control = LabTabIcon.make("flask" if t == "research" else "book", _lab_tab == t, 110.0)
			ic.pressed.connect(func(): _lab_tab = t; _on_plot_selected("lab"))
			box.add_child(ic)
			var cap := _label(tr("Research") if t == "research" else tr("Bestiary"), 18,
				Color(0.55, 0.75, 1.0) if t == "research" else Color(1.0, 0.8, 0.45), false)
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cap.modulate.a = 1.0 if _lab_tab == t else 0.55
			box.add_child(cap)
			tabs.add_child(box)
		tabs.add_theme_constant_override("separation", 60)
		# ширина ряда как у старых кнопок (2×220+10): иначе окно сжимается и текст ниже ломается в столбик
		tabs.custom_minimum_size = Vector2(450, 0)
		if _lab_tab == "bestiary":
			var sc := ScrollContainer.new()
			sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			var vw: float = get_viewport().get_visible_rect().size.x
			sc.custom_minimum_size = Vector2(vw * 0.82, get_viewport().get_visible_rect().size.y * 0.5)
			sc.add_child(Bestiary.build(vw * 0.8))
			col.add_child(sc)
			var close_b := Button.new()
			close_b.text = "Close"
			close_b.add_theme_font_size_override("font_size", 28)
			_style_button(close_b)
			close_b.pressed.connect(func(): _build_panel.visible = false)
			col.add_child(close_b)
			_build_panel.visible = true
			return
	var desc := _label(tr(info.desc), 22, Color(0.9, 0.86, 0.78))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(desc)
	_stored_label = null
	# ИЗМЕНЕНО 25.12, 23:30: Штаб — потолок для остальных зданий: пишем, до какого уровня они сейчас могут расти
	if id == Profile.HQ:
		col.add_child(_label(tr("HQ_CAP") % level, 22, Color(0.6, 0.95, 0.6)))
	# ИЗМЕНЕНО 25.12, 23:30: Склад построен → в его окне ячейки с запасами
	if id == "sawmill" and level > 0:
		col.add_child(_build_inventory())
	# ИЗМЕНЕНО 22.12, 08:40: ЭЛЕКТРИЧЕСТВО. У электростанции — мощность сети, выработка и расход;
	# у остальных зданий — сколько тока они потребляют.
	if id == "power":
		col.add_child(_label(tr("Power: %d%%  (the plant gives %d, the city uses %d)") % [roundi(Profile.steam_pressure()), roundi(Profile.steam_supply()), roundi(Profile.steam_demand())], 22, Color(0.55, 0.9, 1.0)))
		if level < Profile.MAX_BUILDING_LEVEL:
			col.add_child(_label(tr("Next level: the plant gives %d") % roundi(30.0 + 20.0 * (level + 1)), 20, Color(0.85, 0.8, 0.72)))
		col.add_child(_label(tr("Electricity speeds up production and makes the towers shoot faster."), 18, Color(0.75, 0.72, 0.65)))
	elif Profile.STEAM_LOAD.has(id) and level >= Profile.MAX_BUILDING_LEVEL:
		# ИЗМЕНЕНО 25.12, 23:30: на максимуме «след. уровень» не пишем — его нет
		col.add_child(_label(tr("USES_POWER") % (Profile.STEAM_LOAD[id] * level), 20, Color(0.55, 0.9, 1.0)))
	elif Profile.STEAM_LOAD.has(id):
		col.add_child(_label(tr("Uses power: %d  (next level: %d)") % [Profile.STEAM_LOAD[id] * level, Profile.STEAM_LOAD[id] * (level + 1)], 20, Color(0.55, 0.9, 1.0)))
	if not info.produce.is_empty():
		# ИЗМЕНЕНО (22:14): производство теперь В ЧАС, склад — на 24 часа
		var parts: Array = []
		for res in info.produce:
			parts.append("+%d %s" % [info.produce[res] * maxi(level, 1), tr(RES_NAMES[res])])
		col.add_child(_label(tr("Per hour: %s (storage holds 24 h)") % ", ".join(parts), 22, Color(0.6, 0.95, 0.6)))
		if level > 0:
			var store_row := HBoxContainer.new()
			store_row.add_theme_constant_override("separation", 12)
			col.add_child(store_row)
			_stored_label = _label(_stored_text(id), 22, Color(0.95, 0.9, 0.8))
			_stored_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			store_row.add_child(_stored_label)
			_collect_button = Button.new()
			_collect_button.text = "Collect"
			_collect_button.custom_minimum_size = Vector2(200, 64)
			_collect_button.add_theme_font_size_override("font_size", 26)
			_style_button(_collect_button, Color(0.2, 0.3, 0.12))
			_collect_button.pressed.connect(_on_collect_pressed)
			UISkin.button_icon(_collect_button, "icon_collect", 40)   # ИЗМЕНЕНО (23:55)
			store_row.add_child(_collect_button)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	if level >= Profile.MAX_BUILDING_LEVEL:
		# ИЗМЕНЕНО 24.12, 21:10: без переноса строк — в HBox метка с переносом сжималась до 1 буквы в ширину
		row.add_child(_label(tr("Max level"), 26, Color(0.6, 0.95, 0.6), false))
	elif Profile.needs_hq(id):
		# ИЗМЕНЕНО 25.12, 23:30: здание догнало Штаб — вместо цены говорим, что делать, и даём кнопку сразу к Штабу
		var need := _label(tr("NEED_HQ") % (level + 1), 24, Color(1.0, 0.75, 0.4))
		need.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(need)
		var to_hq := Button.new()
		to_hq.text = "Royal Keep"
		to_hq.custom_minimum_size = Vector2(200, 70)
		to_hq.add_theme_font_size_override("font_size", 28)
		_style_button(to_hq)
		to_hq.pressed.connect(_on_plot_selected.bind(Profile.HQ))
		row.add_child(to_hq)
	else:
		var cost := Profile.upgrade_cost(id)
		var cost_parts: Array = []
		for res in cost:
			cost_parts.append("%d %s" % [cost[res], tr(RES_NAMES[res])])
		var cost_label := _label(tr("Cost: %s") % ", ".join(cost_parts), 22,
			Color(0.95, 0.9, 0.8) if Profile.can_afford(cost) else Color(1.0, 0.45, 0.35))
		cost_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cost_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(cost_label)
		# ИЗМЕНЕНО 26.12.2026, 13:40: ДЕТАЛИ из вылазок — отдельной строкой с картинками «есть / нужно»; не хватает — красным
		var need := Profile.part_cost(id)
		if not need.is_empty():
			var prow := HBoxContainer.new()
			prow.add_theme_constant_override("separation", 8)
			for part in need:
				var have := int(Profile.parts.get(part, 0))
				prow.add_child(UISkin.icon("part_" + part, 44))
				prow.add_child(_label("%s  %d / %d" % [tr("PART_" + part), have, need[part]], 20,
					Color(0.6, 0.95, 0.6) if have >= need[part] else Color(1.0, 0.45, 0.35), false))
			col.add_child(prow)
			if not Profile.has_parts(need):
				col.add_child(_label(tr("PARTS_FROM_RAIDS"), 18, Color(1.0, 0.75, 0.4)))
		var b := Button.new()
		b.text = "Build" if level == 0 else "Upgrade"
		b.custom_minimum_size = Vector2(200, 70)
		b.add_theme_font_size_override("font_size", 28)
		b.disabled = not Profile.can_afford(cost) or not Profile.has_parts(need)
		_style_button(b, Color(0.2, 0.3, 0.12))
		b.pressed.connect(_on_build_pressed)
		row.add_child(b)
	var close := Button.new()
	close.text = "Close"
	close.add_theme_font_size_override("font_size", 28)   # ИЗМЕНЕНО: крупнее
	_style_button(close)
	close.pressed.connect(func(): _build_panel.visible = false)
	col.add_child(close)
	_build_panel.visible = true


func _on_build_pressed() -> void:
	if Profile.upgrade_building(_build_id):
		_castle.refresh_building(_build_id, true)
		_refresh_locks()               # ИЗМЕНЕНО 25.12, 23:30: построили — вкладка этого здания открылась
		_refresh_top()
		_on_plot_selected(_build_id)   # перерисовать окно с новым уровнем и ценой


# ===============================================================
# ОТКРЫТИЕ ЗАМКА: баннер «Замок открыт!» + анимация ворот и камеры (castle.gd → play_reveal)
# ===============================================================
func _play_castle_reveal() -> void:
	Profile.castle_reveal_pending = false
	Profile._save()
	_castle.play_reveal()
	var banner := _label(tr("THE CASTLE IS OPEN!"), 56, Color(1.0, 0.85, 0.4), false)
	banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	banner.offset_top = 300
	banner.add_theme_color_override("font_outline_color", Color(0.2, 0.1, 0.0))
	banner.add_theme_constant_override("outline_size", 12)
	banner.scale = Vector2(0.2, 0.2)
	banner.pivot_offset = Vector2(360, 40)
	_ui.add_child(banner)
	Effects.play_sound("new_level")
	var tween := banner.create_tween()
	tween.tween_interval(1.2)
	tween.tween_property(banner, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(3.0)
	tween.tween_property(banner, "modulate:a", 0.0, 0.8)
	tween.tween_callback(banner.queue_free)


# ===============================================================
# НАСТРОЙКИ (шестерёнка): язык, выход
# ===============================================================
# ИЗМЕНЕНО (23:49): окно опций — общее с боем (game_menu.gd): звук, музыка, графика, язык, выход
func _build_options() -> void:
	_options = GameMenu.build_options(_ui, false, func(): get_tree().quit())


# Язык меняется сразу. Тексты, собранные через tr() при постройке экрана, перестраиваем —
# проще всего перезагрузить сцену хаба (тексты с auto_translate обновились бы и сами).
func _on_language_selected(index: int) -> void:
	Settings.set_language(Settings.LANGUAGES[index])
	Curtain.go("res://scenes/hub.tscn")   # ИЗМЕНЕНО 25.12, 18:00: все переходы — через занавес


# ===============================================================
# СТИЛИ
# ===============================================================
# wrap = переносить слова. Для коротких надписей (числа, баннер) — false, иначе у надписи
# без заданной ширины каждая буква уезжает на новую строку.
func _label(text: String, size: int, color: Color, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", _fs(size))
	l.add_theme_color_override("font_color", color)
	# ИЗМЕНЕНО: тёмная обводка — текст читается на любом фоне (дерево, замок, сокровищница)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ИЗМЕНЕНО 22.12, 03:35 (отзыв: «весь интерфейс — текст маленький»).
# ОДНО место, которое увеличивает весь мелкий текст хаба: обычный текст (меньше 30) ×1.3,
# крупные заголовки не трогаем (они и так большие). Хочешь крупнее/мельче — меняй SMALL_TEXT_SCALE.
const SMALL_TEXT_SCALE := 1.3
static func _fs(size: int) -> int:
	return roundi(size * SMALL_TEXT_SCALE) if size < 30 else size


# ИЗМЕНЕНО (23:10): панели и кнопки — картинки (Skin). Большая доска — для окон, маленькая — для подсказок.
func _brass_style(bg: Color, border: int, padding: int) -> StyleBoxTexture:
	var big := padding >= 14 or padding == 0
	var pad := maxf(padding, 12)
	return UISkin.panel(big, Vector4(pad + 30, pad + 22, pad + 30, pad + 22))


func _style_button(b: Button, base: Color = Color(0.16, 0.12, 0.09)) -> void:
	UISkin.button(b, GameMenu.kind_for(base))



# ИЗМЕНЕНО (02:25): короткая запись больших чисел для верхней панели: 1250 → «1.2k», 34000 → «34k»
func _short(n: int) -> String:
	if n >= 10000:
		return "%dk" % (n / 1000)
	if n >= 1000:
		return "%.1fk" % (n / 1000.0)
	return str(n)



# ===============================================================
# ИЗМЕНЕНО 24.12, 05:10: ПАНЕЛЬ УГРОЗЫ на странице «Бой».
#   строка 1: «Угроза: Высокая — 64 %»
#   шкала:   ProgressBar, цвет от зелёного (тихо) через жёлтый к красному (орда)
#   строка 2: «Следующий бой: 12 волн · +6.4 % в час» (при орде — «+ босс»)
#   кнопка:  «Вылазка: −20 % угрозы (60 крышек, 40 топлива)» — неактивна, если не хватает ресурсов
# Обновляется раз в секунду вместе со складами (_refresh_threat).
# ===============================================================
var _threat_title: Label
var _threat_bar: ProgressBar
var _threat_info: Label
var _sortie_button: Button
var _threat_fill: StyleBoxFlat

func _build_threat_panel(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	parent.add_child(box)
	_threat_title = _label("", 26, Color(1.0, 0.85, 0.55))
	box.add_child(_threat_title)
	_threat_bar = ProgressBar.new()
	_threat_bar.max_value = 100.0
	_threat_bar.show_percentage = false
	_threat_bar.custom_minimum_size = Vector2(0, 26)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.08, 0.85)
	bg.set_corner_radius_all(6)
	bg.border_color = Color(0.35, 0.33, 0.3)
	bg.set_border_width_all(2)
	_threat_fill = StyleBoxFlat.new()
	_threat_fill.set_corner_radius_all(6)
	_threat_bar.add_theme_stylebox_override("background", bg)
	_threat_bar.add_theme_stylebox_override("fill", _threat_fill)
	box.add_child(_threat_bar)
	_threat_info = _label("", 20, Color(0.8, 0.78, 0.72))
	box.add_child(_threat_info)
	_sortie_button = Button.new()
	_sortie_button.custom_minimum_size = Vector2(0, 64)
	_sortie_button.add_theme_font_size_override("font_size", _fs(20))
	_sortie_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # длинный текст — в 2 строки, а не за край
	_style_button(_sortie_button, Color(0.22, 0.26, 0.14))
	_sortie_button.pressed.connect(func():
		if Profile.sortie():
			Effects.play_sound("build")
			_refresh_threat()
			_refresh_storage())
	box.add_child(_sortie_button)
	_refresh_threat()


func _refresh_threat() -> void:
	if _threat_gauge:
		_threat_gauge.value = Profile.threat
	if _threat_bar == null:
		return
	var t: float = Profile.threat
	_threat_title.text = tr("Threat: %s — %d%%") % [tr(Profile.threat_name()), roundi(t)]
	_threat_bar.value = t
	# цвет шкалы: 0 % зелёный → 50 % жёлтый → 100 % красный
	var c := Color(0.35, 0.75, 0.3).lerp(Color(0.95, 0.8, 0.2), clampf(t / 50.0, 0.0, 1.0))
	if t > 50.0:
		c = Color(0.95, 0.8, 0.2).lerp(Color(0.9, 0.2, 0.15), (t - 50.0) / 50.0)
	_threat_fill.bg_color = c
	var waves_text := tr("Next battle: %d waves") % Profile.waves_for_threat()
	if Profile.is_horde():
		waves_text += " + " + tr("boss")
	# ИЗМЕНЕНО 24.12, 01:10: показываем, насколько крепче зомби при этой угрозе
	waves_text += "\n" + tr("zombies +%d%% stronger") % roundi(60.0 * t / 100.0)
	_threat_info.text = waves_text + " · " + tr("+%.1f%% per hour") % Profile.threat_rate()
	_sortie_button.text = tr("Sortie: −%d%% threat (%d fuel)") % [roundi(Profile.SORTIE_DROP), Profile.SORTIE_COST.metal]   # ИЗМЕНЕНО 27.12.2026: только топливо
	_sortie_button.disabled = not Profile.can_sortie()



# ИЗМЕНЕНО 24.12, 05:10: окошко угрозы — та же панель (шкала, волны, рост в час, «Вылазка»), но всплывает
#   под верхней панелью по нажатию на кругляш, и закрывается крестиком или повторным нажатием.
func _build_threat_popup() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UISkin.panel(false, Vector4(28, 22, 28, 22)))
	panel.position = Vector2(16, GameMenu.TOP_BAR_H + 6)
	panel.custom_minimum_size = Vector2(get_viewport().get_visible_rect().size.x - 32, 0)
	panel.visible = false
	_ui.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	var close := Button.new()
	close.text = "✕"
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.custom_minimum_size = Vector2(48, 40)
	close.pressed.connect(func(): panel.visible = false)
	col.add_child(close)
	_build_threat_panel(col)
	_threat_popup = panel



# ИЗМЕНЕНО 24.12, 05:45: вылазка по нажатию на кругляш угрозы. Хватает крышек и топлива — угроза −20 %
#   (жидкость плавно опускается), над кругляшом всплывают «−60 крышек, −40 топлива». Не хватает —
#   кругляш вздрагивает и всплывает «Не хватает ресурсов».
func _on_gauge_pressed() -> void:
	var at: Vector2 = _threat_gauge.global_position + Vector2(0, _threat_gauge.size.y + 4)
	if Profile.sortie():
		Effects.play_sound("build")
		_float_ui("−%d %s" % [Profile.SORTIE_COST.metal, tr("fuel")], at, Color(1.0, 0.75, 0.4))
		_refresh_storage()
		_refresh_top()
	else:
		var t := _threat_gauge.create_tween()
		var x := _threat_gauge.position.x
		for k in 4:
			t.tween_property(_threat_gauge, "position:x", x + (5.0 if k % 2 == 0 else -5.0), 0.05)
		t.tween_property(_threat_gauge, "position:x", x, 0.05)
		_float_ui(tr("Not enough resources"), at, Color(1.0, 0.45, 0.35))


func _float_ui(text: String, at: Vector2, color: Color) -> void:
	var l := _label(text, 20, color, false)
	_ui.add_child(l)
	l.position = at
	var t := l.create_tween().set_parallel(true)
	t.tween_property(l, "position:y", at.y + 40.0, 1.4)
	t.tween_property(l, "modulate:a", 0.0, 1.4).set_delay(0.5)
	t.chain().tween_callback(l.queue_free)
