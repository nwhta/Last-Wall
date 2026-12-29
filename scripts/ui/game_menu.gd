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
# ИЗМЕНЕНО 27.12.2026, 23:35 (Никита: «вырез камеры закрывает половину ресурса — обходить под каждый телефон»):
#   было const, стало static var — высота панели теперь зависит от телефона: 150 + запас под вырез камеры.
#   Другие экраны (hub.gd, game.gd) читают её как раньше: GameMenu.TOP_BAR_H — менять их не нужно.
static var TOP_BAR_H := 150.0
static var CUTOUT_PAD := 0.0   # ИЗМЕНЕНО 27.12.2026: новая игрушечная панель top_bar_v2 (1440×300 → на экране 720×150, ровно ×0.5)   # ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты:) высота верхней панели — одна на всю игру
# ИЗМЕНЕНО 25.12, 23:30: on_face — что делать при нажатии на портрет (хаб открывает профиль с рекордами). Не передали — портрет не нажимается.
# ИЗМЕНЕНО 27.12.2026, 23:35: насколько опустить содержимое панели, чтобы вырез камеры ничего не закрыл.
# Как работает:
#   1) DisplayServer.get_display_cutouts() — телефон сам говорит, где у него «дырки» (в пикселях экрана);
#   2) переводим их в пиксели игры (у нас окно 720 в ширину, экран телефона больше — делим на коэффициент);
#   3) если дырка заходит в полосу, где стоят плашки (y от 10 до ~70), — опускаем всё на (низ дырки + 4).
#   На ПК и телефонах без выреза список пуст → запас 0, панель как раньше.
#   Для проверки на ПК: переменная окружения FAKE_CUTOUT="x,y,w,h" (в пикселях игры).
static func cutout_pad(vp: Vector2) -> float:
	var rects: Array = []
	var fake := OS.get_environment("FAKE_CUTOUT")
	if fake != "":
		var p := fake.split(",")
		rects.append(Rect2(float(p[0]), float(p[1]), float(p[2]), float(p[3])))
	else:
		var scr := Vector2(DisplayServer.screen_get_size())
		var k := vp.x / maxf(scr.x, 1.0)
		for r in DisplayServer.get_display_cutouts():
			rects.append(Rect2(r.position * k, r.size * k))
	var pad := 0.0
	for r in rects:
		if r.position.y < 70.0:                     # дырка в верхней полосе, где наши плашки
			pad = maxf(pad, r.end.y + 4.0 - 10.0)
	return clampf(pad, 0.0, 90.0)


static func top_bar(on_gear: Callable, on_face: Callable = Callable()) -> Dictionary:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	# ИЗМЕНЕНО 23.12, 17:45 (отзыв Никиты: «верхняя плашка слишком большая, урезать там, где нет данных»):
	# было 150 px — внутри оставалось много пустого металла. Стало 108: аватар 64, шестерёнка 56,
	# поля сверху/снизу 12 и 10. Все числа и полоска опыта остаются того же размера.
	CUTOUT_PAD = cutout_pad(Vector2(720, 1280))
	TOP_BAR_H = (150.0 if Style.TOY else REAL_BAR_H) + CUTOUT_PAD   # ИЗМЕНЕНО 28.12.2026, 18:40: реалистичная панель — 120 px (портрет на всю высоту); + запас под вырез
	root.offset_bottom = TOP_BAR_H
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# ИЗМЕНЕНО 27.12.2026, 16:10 (игрушечный стиль, ЗАДАНИЕ 9C): фон — картинка top_bar_v2 от ChatGPT.
	#   Правило Никиты «ни одна картинка не растянута»: KEEP_ASPECT_COVERED — пропорции всегда сохраняются
	#   (на широком экране картинка чуть обрежется по краям, но не сплющится). По центру сверху на ней решётка —
	#   туда попадает вырез камеры телефона, поэтому там ничего не кладём.
	if Style.TOY:
		var bg := TextureRect.new()
		# ИЗМЕНЕНО 28.12.2026 (задание 14E): чистая панель top_bar_v3 — без царапин; декор кладём отдельно (_bar_decor)
		bg.texture = UISkin.tex("toy/top_bar_v3") if ResourceLoader.exists(UISkin.DIR + "toy/top_bar_v3.png") else UISkin.tex("toy/top_bar_v2")
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg)
		_bar_decor(root)
	else:
		# ИЗМЕНЕНО 28.12.2026 (Никита: «вернём реалистичный, всё как было»): металлическая плашка panel_small, как в 0.6.5.
		#   Сверху плашка заходит за край экрана (−14 px) и растёт вниз на запас под вырез камеры.
		var plate := Panel.new()
		plate.add_theme_stylebox_override("panel", UISkin.box("panel_small", Vector4.ZERO))
		plate.set_anchors_preset(Control.PRESET_FULL_RECT)
		plate.offset_left = -14
		plate.offset_right = 14
		plate.offset_top = -14
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(plate)
		return _top_bar_real(root, on_gear, on_face)   # ИЗМЕНЕНО 28.12.2026, 18:40: своя раскладка реалистичной панели
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_right = -14
	row.offset_top = (10 if Style.TOY else 12) + CUTOUT_PAD   # ИЗМЕНЕНО 27.12.2026, 23:35: всё содержимое ниже выреза камеры
	row.offset_bottom = -34 if Style.TOY else -10   # у игрушечной картинки снизу рваный край — туда не кладём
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
	var xp := UISkin.mini_bar(150, 24, true)   # ИЗМЕНЕНО 29.12.2026: синяя — уровень игрока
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
	red.position = Vector2(-72, 10 + CUTOUT_PAD)
	red.pressed.connect(on_gear)
	root.add_child(red)
	# ИЗМЕНЕНО 27.12.2026, 03:30 (Никита: «верхняя панель — одна, как меню, на всех экранах; иконки ресурсов крупнее;
	#   нажал на ресурс — подсказка»). Ресурсы теперь строит САМА панель, а не каждый экран по-своему:
	#   в slot3 — два ряда плашек (крышки, металлолом, бетон / топливо, ток), иконки 38 px вместо 26.
	#   Экран (база или бой) только обновляет числа: GameMenu.refresh_res(панель).
	var res := _res_block(slots[2])
	return {"root": root, "slot1": slots[0], "slot2": slots[1], "slot3": slots[2], "xp": xp.bar, "who": who, "xp_text": xp_text, "col": col, "face": face,
		"res_labels": res.labels, "power_label": res.power}


# ИЗМЕНЕНО 28.12.2026, 18:40 (Никита: «иконку человека — на всю высоту HUD, без растяжения; волны — в самом верху
#   слева, побольше; учитывать вырез камеры»). РЕАЛИСТИЧНАЯ ВЕРХНЯЯ ПАНЕЛЬ — своя раскладка:
#
#   [ПОРТРЕТ на всю высоту] [угроза*] [ ВЕРХНИЙ РЯД: табличка волны (бой) ........ опыт ] [красная]
#                                     [ НИЖНИЙ РЯД:                    еда  патроны  топливо ] [кнопка]
#   * кругляш угрозы кладёт база (slot1), в бою там пусто.
#
#   Почему так: портрет квадратный и стоит в квадратной ячейке — он никогда не сплющится. Справа два ряда,
#   поэтому табличке волны хватает места стать крупнее, а ресурсы не теснятся.
const REAL_BAR_H := 120.0

static func _top_bar_real(root: Control, on_gear: Callable, on_face: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	row.offset_top = 8 + CUTOUT_PAD        # всё ниже выреза камеры
	row.offset_bottom = -10
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	# 1. портрет: сторона = вся высота ряда (120 − 8 − 10 = 102 px)
	# ИЗМЕНЕНО 29.12.2026 (Никита: «бар — НА хаде, а не под ним: под иконкой чувака»): портрет и полоска уровня — в одном
	#   столбике внутри панели: портрет чуть меньше (102 → 78 px), под ним полоска той же ширины.
	var face_col := VBoxContainer.new()
	face_col.add_theme_constant_override("separation", 2)
	face_col.alignment = BoxContainer.ALIGNMENT_CENTER
	face_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(face_col)
	var face := portrait(REAL_BAR_H - 18.0 - XP_UNDER_H - 4.0)
	face_col.add_child(face)
	if on_face.is_valid():
		var tap := Button.new()                       # прозрачная кнопка поверх портрета — открывает профиль
		tap.set_anchors_preset(Control.PRESET_FULL_RECT)
		for state in ["normal", "hover", "pressed", "focus"]:
			tap.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		tap.pressed.connect(func(): Effects_click(face); on_face.call())
		face.add_child(tap)
	# 2. место под кругляш угрозы (база)
	var lvl := HBoxContainer.new()
	lvl.alignment = BoxContainer.ALIGNMENT_CENTER
	lvl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lvl)
	# 3. правая часть — два ряда
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 6)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right)
	var head := HBoxContainer.new()                   # верхний ряд: волна слева, опыт справа
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(head)
	var slot2 := HBoxContainer.new()                  # сюда бой кладёт табличку волны
	slot2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(slot2)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(gap)
	# ИЗМЕНЕНО 29.12.2026 (Никита: «бар уровня игрока — синий, на ширину портрета, прямо под ним; один HUD на базе и в бою»):
	#   полоска больше не в верхнем ряду справа — висит под портретом, ширина = ширина портрета (см. _xp_under_face).
	var xp := UISkin.mini_bar(REAL_BAR_H - 18.0 - XP_UNDER_H - 4.0, XP_UNDER_H, true)
	face_col.add_child(xp.holder)
	for c in xp.holder.get_children():            # полоска узкая — поля рамки и заливки уже, иначе заливка — щёлочка
		if c is NinePatchRect:
			c.patch_margin_left = 10
			c.patch_margin_right = 10
		elif c is ProgressBar:
			c.offset_left = 7
			c.offset_right = -7
			c.offset_top = 4            # ИЗМЕНЕНО 29.12.2026: заливка толще — синий виден под цифрами (было ≈6 px сверху/снизу)
			c.offset_bottom = -4
	xp.bar.value = float(Profile.global_xp) / Profile.xp_to_next() * 100.0
	var xp_text := _label("%d / %d" % [Profile.global_xp, Profile.xp_to_next()], 11, Color.WHITE)
	xp_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	xp.holder.add_child(xp_text)
	var who := _label(_t("Lv. %d") % Profile.global_level, 26, UISkin.TEXT)   # скрыта (будут звания), её обновляет hub.gd
	who.visible = false
	head.add_child(who)
	var slot3 := HBoxContainer.new()                  # нижний ряд: ресурсы, прижаты вправо
	slot3.alignment = BoxContainer.ALIGNMENT_END
	slot3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(slot3)
	var res := _res_block(slot3)
	# 4. пустое место под красную кнопку
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(66, 0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	var red = preload("res://scripts/ui/red_button.gd").new()
	red.size = Vector2(66, 66)
	red.anchor_left = 1.0
	red.anchor_right = 1.0
	red.position = Vector2(-74, 10 + CUTOUT_PAD)
	red.pressed.connect(on_gear)
	root.add_child(red)
	return {"root": root, "slot1": lvl, "slot2": slot2, "slot3": slot3, "xp": xp.bar, "who": who, "xp_text": xp_text, "col": slot2, "face": face,
		"res_labels": res.labels, "power_label": res.power, "head": head, "red": red, "xp_holder": xp.holder}


# ИЗМЕНЕНО 29.12.2026: высота полоски уровня игрока (она под портретом, внутри панели)
const XP_UNDER_H := 20.0
# ПОРТРЕТ КОМАНДИРА в металлической рамке, сторона s. ИЗМЕНЕНО 28.12.2026, 18:40.
#   Фото кладём режимом KEEP_ASPECT_COVERED: пропорции всегда сохраняются (правило Никиты — без растяжения),
#   лишнее по краям обрезается рамкой. Поверх — тонкий тёмный кант, чтобы фото «сидело» в рамке.
static func portrait(s: float) -> Control:
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(s, s)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.add_theme_stylebox_override("panel", UISkin.box("panel_small", Vector4.ZERO))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.texture = UISkin.tex("avatar_commander")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.offset_left = 7
	pic.offset_top = 7
	pic.offset_right = -7
	pic.offset_bottom = -7
	pic.clip_contents = true
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	var rim := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color(0.06, 0.06, 0.07, 0.95)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(0, 0, 0, 0.0)
	rim.add_theme_stylebox_override("panel", sb)
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rim.offset_left = 6
	rim.offset_top = 6
	rim.offset_right = -6
	rim.offset_bottom = -6
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(rim)
	return frame


# ИЗМЕНЕНО 28.12.2026 (Никита: «где ресурсы — чисто; царапины, пули, слизь, вмятины — на остальной панели»):
#   ДЕКОР ПАНЕЛИ отдельными картинками (hud_*.png от ChatGPT). Места — список прямоугольников ВНЕ зоны ресурсов,
#   портрета и красной кнопки: верхняя полоса слева и справа от решётки камеры, левый край, рваный низ.
#   Каждый запуск — случайный набор (2–4 штуки), чтобы панель не была «штампом». Декор лежит ПОД содержимым:
#   даже если край кляксы зайдёт к ресурсам, чистая подложка ресурсов его закроет.
const DECOR_SPOTS := [Vector2(176, 6), Vector2(236, 4), Vector2(448, 6), Vector2(528, 4), Vector2(600, 8), Vector2(2, 30)]
const DECOR := ["scratch_1", "scratch_2", "scratch_3", "bullet_1", "bullet_2", "slime_1", "slime_2", "dent_1", "dent_2"]

static func _bar_decor(root: Control) -> void:
	var spots := DECOR_SPOTS.duplicate()
	spots.shuffle()
	for i in randi_range(2, 4):
		var name: String = DECOR.pick_random()
		var path := UISkin.DIR + "toy/hud/hud_%s.png" % name
		if not ResourceLoader.exists(path):
			continue
		var t := TextureRect.new()
		t.texture = load(path)
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED   # правило Никиты: не растягивать
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		var sz: Vector2 = t.texture.get_size() * (0.5 if name.begins_with("bullet") else 0.42)
		t.size = sz
		t.position = spots[i] + Vector2(0, CUTOUT_PAD)
		t.rotation = randf_range(-0.4, 0.4)
		t.pivot_offset = sz / 2
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(t)


# Блок ресурсов: 2 ряда. Возвращает {labels: {ресурс: Label}, power: Label}
const RES_ROWS := [["wood", "stone", "metal"]]   # ИЗМЕНЕНО 27.12.2026: 3 ресурса в один ряд — еда, патроны, топливо
static func _res_block(slot: HBoxContainer) -> Dictionary:
	# ИЗМЕНЕНО 27.12.2026, 23:35 (Никита: «там, где ресурсы, не должно быть никаких царапин»): под плашками ресурсов —
	#   чистая гладкая подложка (тёмно-синяя, скруглённая, как металл панели). Царапины, пули и слизь с картинки
	#   панели сквозь неё не видны; на остальной панели декор остаётся.
	var plate := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.15, 0.30)
	sb.border_color = Color(0.05, 0.07, 0.15)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	plate.add_theme_stylebox_override("panel", sb)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not Style.TOY:
		plate.add_theme_stylebox_override("panel", StyleBoxEmpty.new())   # ИЗМЕНЕНО 28.12.2026: в реалистичном — без подложки
	plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER   # подложка по высоте плашек, не на всю панель
	slot.add_child(plate)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(col)
	var labels := {}
	var power: Label = null
	for row_ids in RES_ROWS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.alignment = BoxContainer.ALIGNMENT_END
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(row)
		for id in row_ids:
			var p := res_pill(UISkin.RES_ICONS[id], 56, 46, 21) if Style.TOY else res_pill(UISkin.RES_ICONS[id], 52, 38, 19)   # ИЗМЕНЕНО 28.12.2026: реалистичные размеры — как было   # ИЗМЕНЕНО 27.12.2026: ресурсов меньше — иконки ещё крупнее (46 px)
			row.add_child(p.pill)
			_make_tappable(p.pill, id)
			if id == "power":
				power = p.label
			else:
				labels[id] = p.label
	return {"labels": labels, "power": power}


# Обновить числа в панели (зовут база и бой). 1250 → 1.2k; ток — в процентах и цветом
# ИЗМЕНЕНО 29.12.2026, 16:40 (новая функция; Никита: «худ один общий — в бою, на базе и в вылазках, это всё связано»):
#   ПОБИТОСТЬ ПАНЕЛИ — одна функция для всех экранов. Раньше этот кусок был скопирован в hub.gd и game.gd;
#   теперь его зовут все три экрана, поэтому следы везде одни и те же (одно зерно, один уровень, одни «запретные» места).
#   Следы — в обрезающей рамке (clip_contents), сразу над фоном панели и ПОД иконками.
static func hud_wear(bar: Dictionary) -> Control:
	var clip := Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.root.add_child(clip)
	bar.root.move_child(clip, 1)
	clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip.offset_bottom = -6
	var dmg = preload("res://scripts/ui/hud_damage.gd").new()
	clip.add_child(dmg)
	dmg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dmg.level = Profile.threat / 100.0
	dmg.seed_value = Profile.get_castle_seed() + 101
	dmg.set_avoid([bar.face, bar.xp_holder, bar.slot1, bar.slot2, bar.slot3, bar.red])
	return dmg


static func refresh_res(bar: Dictionary) -> void:
	for id in bar.res_labels:
		if is_instance_valid(bar.res_labels[id]):
			bar.res_labels[id].text = short_num(Profile.resources.get(id, 0))
			# ИЗМЕНЕНО 28.12.2026: пока нет Оружейного цеха, патроны бесплатные — в панели вместо числа «∞»
			#   зелёным: игрок сразу видит, что турели их не тратят
			if id == "stone" and Profile.ammo_free():
				bar.res_labels[id].text = "∞"
				bar.res_labels[id].add_theme_color_override("font_color", Color(0.55, 1.0, 0.55))
			elif id == "stone":
				bar.res_labels[id].remove_theme_color_override("font_color")
	var pl = bar.power_label
	if pl != null and is_instance_valid(pl):
		var pressure := Profile.steam_pressure()
		pl.text = "%d%%" % roundi(pressure)
		pl.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if pressure < 30 else (Color(1.0, 0.85, 0.4) if pressure < 60 else Color(0.6, 1.0, 0.85)))


static func short_num(n: int) -> String:
	if n >= 10000:
		return "%dk" % (n / 1000)
	if n >= 1000:
		return "%.1fk" % (n / 1000.0)
	return str(n)


# ПОДСКАЗКА ПО НАЖАТИЮ НА РЕСУРС: плашка ловит касание (MOUSE_FILTER_STOP) → под ней всплывает табличка
#   «иконка, название, зачем нужен», через 3 с сама исчезает (или по новому касанию).
static func _make_tappable(pill: Control, id: String) -> void:
	pill.mouse_filter = Control.MOUSE_FILTER_STOP
	pill.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			_res_tip(pill, id))


static func _res_tip(pill: Control, id: String) -> void:
	var host := pill.get_tree().root
	var old := host.get_node_or_null("ResTip")
	if old:
		old.free()
	var layer := CanvasLayer.new()
	layer.name = "ResTip"
	layer.layer = 50
	host.add_child(layer)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UISkin.box("panel_small", Vector4(18, 14, 18, 14)))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	box.add_child(h)
	h.add_child(UISkin.icon(UISkin.RES_ICONS[id], 64))
	var v := VBoxContainer.new()
	h.add_child(v)
	v.add_child(_label(_t(RES_TIP[id][0]), 26, Color(1.0, 0.9, 0.6)))
	var d := _label(_t(RES_TIP[id][1]), 19, UISkin.TEXT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(380, 0)
	v.add_child(d)
	# под плашкой, но не за краем экрана
	var vp := pill.get_viewport_rect().size
	box.reset_size.call_deferred()
	var place := func():
		var x := clampf(pill.global_position.x + pill.size.x / 2.0 - box.size.x / 2.0, 8.0, vp.x - box.size.x - 8.0)
		box.position = Vector2(x, pill.global_position.y + pill.size.y + 10.0)
	place.call_deferred()
	box.modulate.a = 0.0
	var tw := box.create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.12)
	tw.tween_interval(3.0)
	tw.tween_property(box, "modulate:a", 0.0, 0.3)
	tw.tween_callback(layer.queue_free)


# [название, зачем нужен] — ключи перевода (translations/strings.csv)
const RES_TIP := {
	"gold": ["Coins", "RES_TIP_GOLD"],
	"wood": ["Wood", "RES_TIP_WOOD"],
	"stone": ["Stone", "RES_TIP_STONE"],
	"metal": ["Metal", "RES_TIP_METAL"],
	"power": ["Steam", "RES_TIP_POWER"],
}


# ИЗМЕНЕНО 08:10: «плашка» ресурса: тёмная скруглённая подложка, иконка и число. У числа своя
# ширина (min_w) — сколько бы ни было («99», «1.2k»), оно не наезжает на соседей.
static func res_pill(icon_name: String, min_w: float = 56.0, icon_px: float = 26.0, font_px: int = 18) -> Dictionary:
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
	h.add_child(UISkin.icon(icon_name, icon_px))   # ИЗМЕНЕНО 27.12.2026: размер иконки — параметр (в верхней панели 38)
	var l := _label("0", font_px, Color(1.0, 0.92, 0.75))
	l.custom_minimum_size = Vector2(minf(min_w, 52.0), 0)   # ИЗМЕНЕНО 26.12, 02:30: 34 → 44, «2.0k» обрезалось, а в магазине важно видеть крышки     # ИЗМЕНЕНО 04:15: под текст, без лишнего места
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
# КНОПКА СКОРОСТИ ×1 → ×2 → ×3 → ×1 (ИЗМЕНЕНО 27.12.2026, 01:10 — План 4, пункт 2)
# Engine.time_scale — «скорость времени» всей игры: 2.0 = всё (движение, таймеры, твины) вдвое быстрее.
# Картинок от ChatGPT две (▶ и ▶▶). Для ×3 берём ▶▶ и пишем цифру поверх.
# ---------------------------------------------------------------
const SPEEDS := [1.0, 2.0, 3.0]   # ИЗМЕНЕНО 27.12.2026, 14:35 (Никита): ×5 убрали

static func speed_button() -> Button:
	var b := Button.new()
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(82, 64)
	# ИЗМЕНЕНО 28.12.2026, 20:45 (Никита: «нажимаю ×3, а написано ×2»). Причина: у нас только две картинки кнопки —
	#   с нарисованными «X1» и «X2». На ×3 бралась картинка «X2», а маленькая цифра «×3» терялась в углу.
	#   Теперь в реалистичном стиле фон — чистая стальная плашка без цифр, а скорость пишется крупно по центру: ×1, ×2, ×3.
	var num := Label.new()
	num.add_theme_font_size_override("font_size", 22 if Style.TOY else 30)
	num.add_theme_color_override("font_outline_color", Color.BLACK)
	num.add_theme_constant_override("outline_size", 6)
	num.position = Vector2(46, 34)
	if not Style.TOY:
		num.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88))
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(num)
	_speed_look(b, num)
	b.pressed.connect(func():
		# следующая скорость по кругу; ищем ближайшую к текущей (вдруг её поменял тестер)
		var i := 0
		for k in SPEEDS.size():
			if absf(SPEEDS[k] - Engine.time_scale) < 0.25:
				i = k
		Engine.time_scale = SPEEDS[(i + 1) % SPEEDS.size()]
		_speed_look(b, num))
	return b


# Вид кнопки под текущую скорость
static func _speed_look(b: Button, num: Label) -> void:
	if not Style.TOY:
		UISkin.image_button(b, "panel_small")          # стальная плашка без нарисованных цифр
		num.text = "×%d" % roundi(Engine.time_scale)
		num.add_theme_color_override("font_color", Color(1.0, 0.8, 0.35) if Engine.time_scale > 1.5 else Color(0.95, 0.93, 0.88))   # ускорено — жёлтым
		return
	UISkin.image_button(b, "button_speed_x2" if Engine.time_scale > 1.5 else "button_speed_x1")
	num.text = "×%d" % roundi(Engine.time_scale) if Engine.time_scale > 2.5 else ""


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
	# ИЗМЕНЕНО 28.12.2026, 19:20 (Никита: «в красной кнопке — меню Help, описание всего, что у нас есть»)
	var help := Button.new()
	help.text = _t("Help")
	_big(help)
	UISkin.button(help, "yellow")
	help.pressed.connect(func(): build_help(shade.get_parent()))
	box.add_child(help)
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


# ===============================================================
# ИЗМЕНЕНО 28.12.2026, 19:20 (новая функция; Никита: «меню Help — описание всего, что у нас имеется»).
# ОКНО ПОМОЩИ. Сверху — кнопки разделов, ниже — прокручиваемый текст выбранного раздела.
#   Разделы: Бой, Турели, Зомби, База, Ресурсы, Вылазки.
#   Где можно, текст НЕ пишется заново, а берётся из тех же данных, что использует игра: описания зданий —
#   из Profile.BUILDINGS, зомби — из бестиария. Поменяем здание или зомби — помощь сама покажет новое.
# Окно на своём слое поверх настроек (z_index 200) и работает на паузе боя.
# ===============================================================
const HELP_TABS := ["HELP_TAB_BATTLE", "HELP_TAB_TURRETS", "HELP_TAB_ZOMBIES", "HELP_TAB_BASE", "HELP_TAB_RES", "HELP_TAB_RAIDS"]
# Турели: [название из карт, ключ описания]
const HELP_TURRETS := [["One Artillery Cannon", "HELP_T_CANNON"], ["One Gatling Gun", "HELP_T_GATLING"], ["One Shotgun", "HELP_T_SHOTGUN"],
	["One Flamethrower", "HELP_T_FLAMER"], ["One Tesla Tower", "HELP_T_TESLA"], ["One Flak Cannon", "HELP_T_FLAK"], ["One Gauss Cannon", "HELP_T_GAUSS"]]

static func build_help(parent: Node) -> Control:
	var w := window(parent)
	var shade: Control = w.shade
	shade.z_index = 200
	shade.process_mode = Node.PROCESS_MODE_ALWAYS
	var box: VBoxContainer = w.box
	var title := _label(_t("Help"), 38, TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	# кнопки разделов — в два ряда по три (GridContainer сам раскладывает по столбцам)
	var tabs := GridContainer.new()
	tabs.columns = 3
	tabs.add_theme_constant_override("h_separation", 8)
	tabs.add_theme_constant_override("v_separation", 8)
	box.add_child(tabs)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 760)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	scroll.add_child(page)
	var buttons: Array[Button] = []
	for i in HELP_TABS.size():
		var b := Button.new()
		b.text = _t(HELP_TABS[i])
		b.custom_minimum_size = Vector2(180, 62)
		b.add_theme_font_size_override("font_size", 22)
		UISkin.button(b, "main")
		tabs.add_child(b)
		buttons.append(b)
		b.pressed.connect(func():
			for o in buttons:                       # выбранный раздел — зелёный, остальные обычные
				UISkin.button(o, "green" if o == b else "main")
			_help_page(page, HELP_TABS[i])
			scroll.scroll_vertical = 0)
	UISkin.button(buttons[0], "green")
	_help_page(page, HELP_TABS[0])
	var close := Button.new()
	close.text = _t("Close")
	_big(close)
	close.pressed.connect(shade.queue_free)
	box.add_child(close)
	return shade


# Заполнить страницу раздела tab. Старое содержимое удаляем — страница строится заново при каждом нажатии.
static func _help_page(page: VBoxContainer, tab: String) -> void:
	for c in page.get_children():
		c.queue_free()
	match tab:
		"HELP_TAB_BATTLE":
			for k in ["HELP_B_GOAL", "HELP_B_XP", "HELP_B_MAIN", "HELP_B_AIR", "HELP_B_SPEED", "HELP_B_CAMERA", "HELP_B_AMMO", "HELP_B_LOSE"]:
				_help_item(page, "", k)
		"HELP_TAB_TURRETS":
			_help_item(page, "", "HELP_T_INTRO")
			for t in HELP_TURRETS:
				_help_item(page, t[0], t[1])
		"HELP_TAB_ZOMBIES":
			_help_item(page, "", "HELP_Z_INTRO")
			var B = load("res://scripts/ui/bestiary.gd")
			for id in B.ORDER:
				_help_item(page, B.NAMES[id], B.ABOUT[id], B.WEAK.get(id, ""))
		"HELP_TAB_BASE":
			_help_item(page, "", "HELP_BASE_INTRO")
			for id in Profile.BUILDINGS:
				var b: Dictionary = Profile.BUILDINGS[id]
				_help_item(page, b.name, b.desc)
		"HELP_TAB_RES":
			for k in ["HELP_R_FOOD", "HELP_R_AMMO", "HELP_R_FUEL", "HELP_R_CAPS", "HELP_R_THREAT"]:
				_help_item(page, "", k)
		"HELP_TAB_RAIDS":
			for k in ["RAIDS_ABOUT", "HELP_RAID_HEROES", "HELP_RAID_BOSS"]:
				_help_item(page, "", k)


# Одна статья: заголовок (если есть), текст и строка «как бороться» (для зомби). Ширина фиксирована — текст переносится по словам.
static func _help_item(page: VBoxContainer, head: String, body: String, extra: String = "") -> void:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.28)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", sb)
	page.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	if head != "":
		col.add_child(_label(_t(head), 26, Color(1.0, 0.85, 0.45)))
	for part in [[body, Color(0.93, 0.91, 0.86), 21], [extra, Color(0.6, 0.9, 0.6), 19]]:
		if part[0] == "":
			continue
		var l := _label(_t(part[0]), part[2], part[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 510
		col.add_child(l)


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


# ИЗМЕНЕНО 27.12.2026, 03:40 (Никита: «переключатели музыки и звука маленькие — не видно, красный или зелёный»):
#   тумблер теперь большой (картинка 160 × 80 вместо 90 × 46), и рядом крупная надпись ВКЛ (зелёная) / ВЫКЛ (красная).
static func _toggle(text: String, value: bool, on_change: Callable) -> CheckButton:
	var t := CheckButton.new()
	t.text = text
	t.button_pressed = value
	t.add_theme_font_size_override("font_size", 30)
	t.custom_minimum_size = Vector2(0, 92)
	UISkin.toggle(t)
	# сам тумблер рисуем отдельной картинкой справа: у CheckButton размер значка ограничен (icon_max_width),
	#   а иконка строки (динамик/нота) ставит этот предел в 44 px — большой тумблер сжимался. Свой TextureRect — любого размера.
	var blank := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	t.add_theme_icon_override("checked", blank)
	t.add_theme_icon_override("unchecked", blank)
	var sw := TextureRect.new()
	sw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sw.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sw.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	sw.offset_left = -160
	sw.offset_right = 0
	sw.offset_top = -40
	sw.offset_bottom = 40
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(sw)
	var state := _label("", 26, Color.WHITE)
	state.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	state.offset_left = -290
	state.offset_right = -172
	state.offset_top = -18
	state.offset_bottom = 18
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(state)
	var show := func(on: bool):
		state.text = _t("ON") if on else _t("OFF")
		state.add_theme_color_override("font_color", Color(0.4, 1.0, 0.45) if on else Color(1.0, 0.35, 0.3))
		sw.texture = UISkin.tex("toggle_on" if on else "toggle_off")
	show.call(value)
	t.toggled.connect(func(on): show.call(on); on_change.call(on))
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
