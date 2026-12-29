# settings.gd — ИЗМЕНЕНО (новый файл): НАСТРОЙКИ ИГРЫ: язык; ИЗМЕНЕНО (23:49): звук, музыка, графика.
#
# Это AUTOLOAD (синглтон): Godot создаёт его сам при запуске игры, ДО любой сцены,
# и он живёт всё время. Обращаться из любого скрипта: Settings.language, Settings.set_language("en").
# (Подключён в project.godot → [autoload] Settings="*res://scripts/ui/settings.gd")
#
# Настройки сохраняются в файл user://settings.cfg — это папка игры на телефоне/ПК,
# туда можно писать (а в res:// — нельзя, там файлы игры только для чтения).
extends Node

const SAVE_PATH := "user://settings.cfg"
const LANGUAGES := ["ru", "en"]          # порядок = порядок в выпадающем списке
const LANGUAGE_NAMES := {"ru": "Русский", "en": "English"}

var language := "ru"                     # по умолчанию игра на русском (решение Никиты)
# ИЗМЕНЕНО (20:04): на какой карте сейчас идёт игра. Живёт, пока игра запущена (сцена боя
# перезагружается — а автозагрузка нет, поэтому значение не теряется). Меняется после победы.
var current_map := "forest"

# ИЗМЕНЕНО (решение Никиты 23:49): звук, музыка, графика — в окне ⚙ на любом экране.
const GRAPHICS := ["low", "medium", "high"]              # для слабых / средних / мощных телефонов
const GRAPHICS_NAMES := {"low": "Low", "medium": "Medium", "high": "High"}
var sound_on := true
var music_on := true
var graphics := "medium"
const DEV_MODE := false          # ИЗМЕНЕНО (23:49): кнопка DEV убрана из игры. true — вернуть для тестов


func _ready() -> void:
	_load()
	TranslationServer.set_locale(language)
	_make_buses()
	apply_audio()


# ЗВУКОВЫЕ ШИНЫ (bus). Godot смешивает звук через «шины», как микшерный пульт: Master — общая.
# Делаем две свои: SFX (эффекты) и Music (музыка) — каждую можно выключить отдельно (mute).
func _make_buses() -> void:
	for bus_name in ["SFX", "Music"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")   # из своей шины звук идёт в общую


func set_sound(on: bool) -> void:
	sound_on = on
	apply_audio()
	_save()


func set_music(on: bool) -> void:
	music_on = on
	apply_audio()
	_save()


func apply_audio() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("SFX"), not sound_on)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), not music_on)


func set_graphics(level: String) -> void:
	graphics = level
	apply_graphics(get_tree().root)
	_save()


# ГРАФИКА: на слабом телефоне рисуем 3D в меньшем разрешении (scaling_3d_scale — доля от экрана,
# интерфейс остаётся чётким) и без теней; на мощном — полное разрешение, тени и сглаживание.
func apply_graphics(root: Node) -> void:
	var vp := root.get_viewport()
	# ИЗМЕНЕНО (отзыв Никиты 22.12, 03:01 — «разрешение очень плохое»): 3D рисуется в ПОЛНОМ разрешении
	# экрана на средней и высокой (было 0.85 — картинка мылилась), на низкой 0.8 (было 0.7).
	vp.scaling_3d_scale = {"low": 0.8, "medium": 1.0, "high": 1.0}[graphics]
	# ИЗМЕНЕНО 25.12, 01:55 (Никита: «очень нужно сглаживание — на глаз лесенки»). СГЛАЖИВАНИЕ:
	#   MSAA — видеокарта считает каждый пиксель на краях предметов по 2–4 раза и усредняет: края ровные,
	#     текстуры остаются чёткими. На телефонах (у них «плиточные» видеокарты) MSAA почти бесплатен —
	#     усреднение идёт в быстрой памяти внутри чипа. Поэтому теперь MSAA есть и на «Средней».
	#   FXAA — дешёвое «размытие лесенок» по готовой картинке: ловит то, что MSAA не берёт (тонкие провода,
	#     вырезанные по картинке листья деревьев и сетка-рабица).
	#   Низкая: только FXAA. Средняя: MSAA ×2 + FXAA. Высокая: MSAA ×4 + FXAA.
	vp.msaa_3d = {"low": Viewport.MSAA_DISABLED, "medium": Viewport.MSAA_2X, "high": Viewport.MSAA_4X}[graphics]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	# листья деревьев и сетка (alpha scissor) с MSAA получают сглаженные края — «alpha to coverage»
	vp.use_debanding = graphics == "high"
	for light in root.find_children("*", "DirectionalLight3D", true, false):
		light.shadow_enabled = graphics != "low"
		# ИЗМЕНЕНО (22.12, 02:40): тени только поблизости и проще — на телефоне это дорого
		# ИЗМЕНЕНО 24.12, 00:25: на «Средней» дальность 70 → 90 м — тени есть на всём поле боя и у дальней
		#   стены базы (раньше дальние вышки и штаб оставались без тени). Карта теней одна (ORTHOGONAL),
		#   растянута на 90 м: 2048 точек / 90 м ≈ 4 см на точку — для камеры сверху достаточно.
		light.directional_shadow_max_distance = 120.0 if graphics == "high" else 90.0
		light.shadow_blur = 1.5          # ИЗМЕНЕНО 24.12, 00:25: края мягче (почти бесплатно: размытие той же карты теней)
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if graphics != "high" else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	# ИЗМЕНЕНО 25.12, 18:00: «лишняя жизнь» (см. extra ниже) — выключить на «Низкой», включить на остальных
	for node in get_tree().get_nodes_in_group("gfx_extra"):
		_apply_extra(node)
	# ИЗМЕНЕНО (02:40): свечение (glow) — только на средней и высокой графике
	for env_node in root.find_children("*", "WorldEnvironment", true, false):
		if env_node.environment:
			env_node.environment.glow_enabled = graphics != "low"
			if Style.TOY:          # ИЗМЕНЕНО 28.12.2026: цветокоррекция «игрушки» — только в игрушечном стиле
				_toy_look(env_node.environment)
	# ИЗМЕНЕНО 27.12.2026 (игрушечный стиль): солнце теплее и ярче, тени мягче и светлее (не чёрные провалы)
	for light in root.find_children("*", "DirectionalLight3D", true, false):
		if Style.TOY and not light.has_meta("toy"):
			light.set_meta("toy", true)
			light.light_energy *= 1.12
			light.light_color = light.light_color.lerp(Color(1.0, 0.95, 0.82), 0.5)
			light.shadow_opacity = 0.72
			light.shadow_blur = 2.5


# ИГРУШЕЧНЫЙ ВИД (ИЗМЕНЕНО 27.12.2026, 14:50 — стиль Никиты: «сочные краски, пухлые зомби»).
#   Без новых картинок, одной «цветокоррекцией» всей сцены (Environment.adjustment_*):
#   • saturation 1.35 — цвета сочнее (серый асфальт остаётся серым, а трава, ящики, кнопки «горят»);
#   • contrast 1.06 и brightness 1.04 — картинка светлее и чётче, без мутной серости;
#   • ambient (свет «отовсюду») ярче — тени не чёрные, как в мультфильме.
#   Метка "toy" на Environment — чтобы при повторном вызове (смена графики) не умножать второй раз.
func _toy_look(env: Environment) -> void:
	if env.has_meta("toy"):
		return
	env.set_meta("toy", true)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.35
	env.adjustment_contrast = 1.06
	env.adjustment_brightness = 1.04
	env.ambient_light_energy *= 1.15


# ИЗМЕНЕНО 25.12, 18:00 (План 1, пункт 4): «ЛИШНЯЯ ЖИЗНЬ» — живые объекты для красоты, без которых можно играть.
#   Settings.extra(узел) — пометить такой объект. На «Низкой» графике он выключен, на «Средней» и «Высокой» — есть.
#   Мы их НЕ удаляем: переключил графику в настройках — и они сразу появились или исчезли.
func extra(node: Node3D) -> void:
	node.add_to_group("gfx_extra")
	_apply_extra(node)


# visible = false — видеокарта не рисует; PROCESS_MODE_DISABLED — процессор не считает анимацию.
#   Нужны оба: спрятанный зомби со скелетом иначе продолжал бы «шагать» и тратить время.
func _apply_extra(node: Node3D) -> void:
	var on := graphics != "low"
	node.visible = on
	node.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


# Сменить язык: TranslationServer — встроенный «переводчик» Godot. После set_locale
# все tr(<текст>) начинают возвращать текст на новом языке, а кнопки/надписи с auto_translate
# перерисовываются сами.
func set_language(code: String) -> void:
	if not LANGUAGES.has(code):
		return
	language = code
	TranslationServer.set_locale(code)
	_save()


# ConfigFile — простой формат «[раздел] ключ=значение» (как .ini). Godot читает/пишет его сам.
func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		language = cfg.get_value("game", "language", language)
		sound_on = cfg.get_value("game", "sound_on", true)
		music_on = cfg.get_value("game", "music_on", true)
		graphics = cfg.get_value("game", "graphics", "medium")


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "language", language)
	cfg.set_value("game", "sound_on", sound_on)
	cfg.set_value("game", "music_on", music_on)
	cfg.set_value("game", "graphics", graphics)
	cfg.save(SAVE_PATH)
