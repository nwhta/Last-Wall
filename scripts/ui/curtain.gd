# curtain.gd — ИЗМЕНЕНО 25.12.2026, 18:00 (новый файл; План 1, пункты 2 и 3).
#
# «ЗАНАВЕС» — ОДИН экран загрузки на все переходы: запуск игры, база → бой, бой → база, «ещё раз».
# Это AUTOLOAD (как Settings и Profile): живёт всё время и не удаляется при смене сцены,
# поэтому может закрывать собой экран, пока старая сцена исчезает, а новая строится.
#
# ЗАЧЕМ. Было две беды с одной причиной — игрок видел «кухню»:
#   1) первое открытие вкладки «База» зависало: база строилась и ВПЕРВЫЕ рисовалась прямо по нажатию.
#      Первая отрисовка дорогая: видеокарта готовит шейдеры (маленькие программы «как рисовать этот
#      материал») и забирает картинки в свою память. Второй раз всё уже готово — поэтому и быстро;
#   2) при переходе в бой первые кадры были недостроены: стена не на своём месте, часть предметов
#      ещё не появилась. Это и выглядело как «артефакты».
# РЕШЕНИЕ: закрыть экран → построить сцену → нарисовать её ЗА занавесом по кусочкам → открыть.
#
# Порядок в go(): занавес → чтение файлов порциями → смена сцены → прогрев warm() → открыть.
extends CanvasLayer

signal opened                         # занавес открылся: можно показывать «ОРДА!», заставки и т. п.

const LoadingScreen = preload("res://scripts/ui/loading.gd")
const FADE := 0.25                    # сколько секунд занавес тает
const CALM_FRAMES := 12               # не дольше стольких кадров ждём, пока картинка «успокоится»

var busy := false                     # идёт переход (второе нажатие в это время не считается)
var _screen: Control                  # сам рисунок экрана загрузки (loading.gd)
const WARM_LIMIT := 20.0               # ИЗМЕНЕНО 26.12.2026, 11:40: прогрев не дольше стольких секунд (см. warm)
var stage := ""                       # ИЗМЕНЕНО 26.12.2026, 11:40: что сейчас делаем — видно на экране, если загрузка затянулась
var _stage_us := 0                    # когда начался этот этап
var _keep := {}                       # «ключ шейдера» → материал без картинок (см. _remember)


# Настройка при запуске: слой выше любого интерфейса; работает, даже когда игра на паузе.
func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS


# НАЧАТЬ ЭТАП ЗАГРУЗКИ (ИЗМЕНЕНО 26.12.2026, 11:40, новая функция). Никита видел «повисло на 65 %», но по проценту не понять, ЧТО
#   повисло. Теперь у каждого этапа есть имя: оно пишется в журнал user://load_log.txt и через 6 с появляется на экране
#   загрузки (loading.gd). Если снова застрянет — по снимку экрана сразу видно место.
func _begin(what: String) -> void:
	var now := Time.get_ticks_usec()
	if stage != "":
		var f := FileAccess.open("user://load_log.txt", FileAccess.READ_WRITE if FileAccess.file_exists("user://load_log.txt") else FileAccess.WRITE)
		if f:
			if f.get_length() > 60000:                # журнал не растёт бесконечно
				f.resize(0)
			f.seek_end()
			f.store_line("%s  %d мс" % [stage, (now - _stage_us) / 1000])
	stage = what
	_stage_us = now


# ПОСТРОЙКА БАЗЫ ПО ШАГАМ (ИЗМЕНЕНО 29.12.2026): castle.gd сообщает, какая доля постройки готова (0…1) —
#   полоска загрузки едет от 65 % до 80 % вместе с настоящей постройкой, а не стоит на месте.
func build_part(frac: float) -> void:
	if _screen and is_instance_valid(_screen):
		_screen.real = maxf(_screen.real, lerpf(0.65, 0.8, clampf(frac, 0.0, 1.0)))


# Сколько секунд идёт текущий этап (для подписи на экране загрузки).
func stage_seconds() -> float:
	return (Time.get_ticks_usec() - _stage_us) / 1000000.0


# ПЕРЕЙТИ НА СЦЕНУ. Вызывать вместо get_tree().change_scene_to_file(...):  Curtain.go("res://…")
#   first = true — самый первый запуск: экран держится чуть дольше, чтобы его успели увидеть.
# Пока занавес закрыт, игра на ПАУЗЕ: таймер волны не идёт, зомби не выходят — игрок ничего не теряет.
func go(path: String, first: bool = false) -> void:
	if busy:
		return
	busy = true
	var tree := get_tree()
	Engine.time_scale = 1.0
	tree.paused = true
	_screen = LoadingScreen.new()
	_screen.min_time = 2.2 if first else 0.5
	add_child(_screen)
	await _frames(2)                                  # дать занавесу появиться на экране
	# ИЗМЕНЕНО 26.12.2026, 11:40 (Никита: «база → бой: нет домов и земли, белая дымка»): старую сцену УДАЛЯЕМ ДО загрузки новой.
	#   Раньше в памяти телефона какое-то время лежали обе: база (сотни мегабайт картинок) и бой. Видеопамять
	#   кончалась, часть боя не помещалась — и просто не рисовалась. Удаление идёт с задержкой в несколько кадров
	#   (видеокарта ещё дорисовывает прошлые), поэтому ждём 6 кадров и только потом читаем новое.
	_begin("выгрузка")
	_draw_3d(tree.root, false)
	if tree.current_scene:
		tree.unload_current_scene()
	await _frames(6)

	# 1) читаем файлы сцены порциями — экран загрузки в это время живой (см. _read_files)
	_begin("чтение файлов")
	await _read_files()
	_begin("постройка " + path.get_file())
	var packed := load(path) as PackedScene
	if packed == null:                                # файл сломан: не оставляем игрока за занавесом
		push_error("Curtain: не загрузилась сцена " + path)
		_open()
		return

	# 2) меняем сцену. scene_changed приходит сразу после её _ready(), ДО первой отрисовки —
	#    успеваем выключить 3D, чтобы недостроенный мир не рисовался
	tree.change_scene_to_packed(packed)
	await tree.scene_changed
	tree.paused = true
	var scene := tree.current_scene
	_draw_3d(scene, false)
	_screen.real = 0.4
	await _frames(6)                                  # отложенные дела сцены: склейка деталей, подгонка камеры

	# 3) прогрев. У главного экрана есть свой warm_up — он дополнительно готовит базу
	_begin("отрисовка " + path.get_file())
	await warm(scene, 0.4, 0.65 if scene.has_method("warm_up") else 1.0)
	if scene.has_method("warm_up"):
		await scene.warm_up()
	_begin("открытие")
	_screen.real = 1.0
	while not _screen.is_full():                      # полоска доезжает до конца плавно
		await tree.process_frame
	_open()


# ОТКРЫТЬ ЗАНАВЕС: снять паузу, сообщить всем (opened) и плавно растаять.
func _open() -> void:
	_begin("")
	get_tree().paused = false
	busy = false
	opened.emit()
	var old := _screen
	var tw := old.create_tween()
	tw.tween_property(old, "modulate:a", 0.0, FADE)
	tw.tween_callback(old.queue_free)


# ПРОЧИТАТЬ ФАЙЛЫ ИГРЫ (картинки, модели, звуки) по кусочкам: один скрипт из PIECES за кадр.
#   Почему НЕ в другом потоке (load_threaded_request, как было раньше): на проверке игра иногда зависала
#   навсегда на экране загрузки. Поток читал картинку и ждал видеосистему, а она ждала поток —
#   «взаимная блокировка» (deadlock). Здесь поток один, ждать друг друга некому.
#   PIECES — скрипты с самыми тяжёлыми preload: загрузил скрипт — подтянулись его картинки и модели.
#   Порядок — от общих к большим. Нет в списке — не страшно: догрузится вместе со сценой, просто одним куском.
#   Прочитанное запоминаем в _files: повторные переходы (база ↔ бой) уже не читают это с диска.
const PIECES := [
	"res://scripts/castle/tex_lib.gd", "res://scripts/td/maps.gd", "res://scripts/td/effects.gd",
	"res://scripts/castle/castle_life.gd", "res://scripts/castle/castle_era.gd", "res://scripts/castle/castle_outpost.gd",
	"res://scripts/castle/castle_outside.gd", "res://scripts/castle/castle_sound.gd", "res://scripts/castle/castle.gd",
	"res://scripts/td/sfx.gd", "res://scripts/td/enemy.gd", "res://scripts/td/hero.gd", "res://scripts/td/game.gd",
	"res://scripts/ui/menu_scene.gd", "res://scripts/ui/hub.gd",
]
var _files := {}                      # путь → загруженный скрипт

func _read_files() -> void:
	for i in PIECES.size():
		if _files.has(PIECES[i]):
			continue
		_files[PIECES[i]] = load(PIECES[i])
		_screen.real = 0.3 * (i + 1) / PIECES.size()  # чтение файлов — первые 30 % полоски
		await get_tree().process_frame


# ПРОГРЕВ: нарисовать всё, что есть в root, но не разом, а порциями.
#   Почему порциями: разом — один кадр на несколько секунд, и экран загрузки «замерзает».
#   Как прячем: layers = 0 («предмет ни на одном слое» — камера и тени его не видят). Свойство visible
#   не трогаем: его меняют сами скрипты базы и боя, мы бы им помешали.
#   Порция — предметы с ОДНИМ видом шейдера. Кадр вышел быстрым — берём следующих порций вдвое больше,
#   медленным — вдвое меньше: и слабый, и мощный телефон идут в своём темпе.
#   from…to — какой участок полоски загрузки занимает этот прогрев.
func warm(root: Node, from: float, to: float) -> void:
	var groups := {}                                  # ключ шейдера → [предметы]
	var saved: Array = []                             # [предмет, его слои, его запас видимости] — вернуть как было
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var g := node as GeometryInstance3D
		if g.layers == 0 or not g.is_visible_in_tree():
			continue
		var key := ""
		for m in _materials(g):
			key += _remember(m)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(g)
		saved.append([g, g.layers, g.extra_cull_margin])
		g.layers = 0
	_draw_3d(root, true)

	var queue := groups.values()
	var step := 1
	var i := 0
	var layers_of := {}
	for s in saved:
		layers_of[s[0]] = s[1]
	# ИЗМЕНЕНО 26.12.2026, 11:40: ПРЕДЕЛ ВРЕМЕНИ. Прогрев — это удобство, а не обязанность: если телефон не уложился в WARM_LIMIT
	#   секунд, показываем всё остальное разом и открываем игру. Возможен рывок, но игра не «висит» на проценте.
	var started := Time.get_ticks_usec()
	while i < queue.size():
		if Time.get_ticks_usec() - started > WARM_LIMIT * 1000000.0:
			step = queue.size()
		for k in range(i, mini(i + step, queue.size())):
			for g in queue[k]:
				if is_instance_valid(g):
					g.layers = layers_of[g]
					g.extra_cull_margin = 1000.0      # рисовать, даже если предмет за краем экрана
		i += step
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		step = mini(step * 2, 32) if ms < 40.0 else maxi(step / 2, 1)
		_screen.real = lerpf(from, to, minf(float(i) / queue.size(), 1.0))
	for s in saved:                                   # всё вернуть как было
		if is_instance_valid(s[0]):
			s[0].layers = s[1]
			s[0].extra_cull_margin = s[2]
	# ждём три быстрых кадра подряд — значит, видеокарта всё подготовила (но не дольше CALM_FRAMES)
	var calm := 0
	for n in CALM_FRAMES:
		var t1 := Time.get_ticks_usec()
		await get_tree().process_frame
		calm = calm + 1 if Time.get_ticks_usec() - t1 < 40000 else 0
		if calm >= 3:
			break


# Включить/выключить рисование 3D на главном экране и во всех «окнах» внутри root
# (у главного меню своя 3D-сцена в SubViewport). Интерфейс и занавес — 2D, они рисуются всегда.
func _draw_3d(root: Node, on: bool) -> void:
	get_viewport().disable_3d = not on
	if root == null:
		return
	for vp in root.find_children("*", "SubViewport", true, false):
		vp.disable_3d = not on


# То же для главного экрана: база строится позже остального, на это время 3D тоже выключаем.
func hide_3d() -> void:
	get_viewport().disable_3d = true


# Все материалы предмета: общий, свои у частей и те, что лежат внутри меша.
func _materials(g: GeometryInstance3D) -> Array:
	var out: Array = []
	if g.material_override:
		return [g.material_override]                  # общий материал закрывает остальные
	var mesh: Mesh = null
	if g is MeshInstance3D:
		mesh = g.mesh
	elif g is MultiMeshInstance3D and g.multimesh:
		mesh = g.multimesh.mesh
	elif g is CPUParticles3D:
		mesh = g.mesh
	if mesh:
		for i in mesh.get_surface_count():
			var m: Material = g.get_surface_override_material(i) if g is MeshInstance3D else null
			if m == null:
				m = mesh.surface_get_material(i)
			if m:
				out.append(m)
	return out


# ЗАПОМНИТЬ ШЕЙДЕР. Godot выбрасывает шейдер, когда исчезает ПОСЛЕДНИЙ материал с ним. Ушёл в бой —
#   материалы базы удалены, вернулся — шейдеры готовятся заново, и снова ждать. Поэтому держим по одному
#   материалу-«образцу» каждого вида. Картинки из образца убираем: шейдеру они не важны, а память занимают.
#   Вид шейдера = набор переключателей материала (прозрачность, рельеф, свечение…), то есть его
#   свойства типа bool и int. Цвет и картинка на шейдер не влияют. Возвращает ключ — по нему и делим на порции.
func _remember(m: Material) -> String:
	if m is ShaderMaterial:
		var sid := "s%d" % (m.shader.get_instance_id() if m.shader else 0)
		_keep[sid] = m.shader
		return sid
	var key := m.get_class()
	var pictures: Array = []
	for p in m.get_property_list():
		if not (p.usage & PROPERTY_USAGE_STORAGE):
			continue
		if p.type == TYPE_BOOL or p.type == TYPE_INT:
			key += "|%d" % int(m.get(p.name))
		elif p.type == TYPE_OBJECT and p.name != "script":
			pictures.append(p.name)
	if not _keep.has(key):
		var sample := m.duplicate() as Material
		for name in pictures:
			sample.set(name, null)
		_keep[key] = sample
	return key


# Подождать n кадров.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
