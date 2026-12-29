# loading.gd — ЭКРАН ЗАГРУЗКИ. ИЗМЕНЕНО 25.12.2026, 20:30: нарисован заново по Плану 1, пункт 11 (картинки ChatGPT, задание 6D).
#
# ИДЕЯ: СТЕНА СТРОИТСЯ, ПОКА ИГРА ГРУЗИТСЯ. Внизу падают на место бетонные блоки и мешки — это и есть полоска
#   прогресса. За стеной из тумана бредут зомби, стена постепенно закрывает их. Достроили — на стену
#   поднимается выживший с фонарём, и игра открывается.
#
# ПАРАЛЛАКС: небо, руины и туман едут вбок с РАЗНОЙ скоростью (дальнее — медленно, ближнее — быстрее).
#   Глаз читает это как глубину, хотя всё плоское.
#
# Это ТОЛЬКО РИСУНОК. Загружает сцены и решает, когда открыть экран, «занавес» (curtain.gd): он создаёт этот
#   экран на каждый переход и кладёт прогресс в переменную real. Игра стартует со scenes/loading.tscn.
extends Control

const NEXT := "res://scenes/hub.tscn"
const DIR := "res://assets/ui/loading/"

# Картинки берём через load() в _ready, а не preload: этот файл — часть автозагрузки (curtain.gd), Godot читает его
#   САМЫМ первым. При первом открытии проекта картинки ещё не импортированы, и preload дал бы ошибки.
var SKY: Texture2D
var RUINS: Texture2D
var FOG: Texture2D
var BLOCK: Texture2D
var SANDBAG: Texture2D
var SURVIVOR: Texture2D
var LOGO: Texture2D
var ZOMBIES: Array[Texture2D] = []

# ИЗМЕНЕНО 25.12, 23:30: пришли новые картинки блока и мешка — вдвое выше прежних (были сплющены). При 5 × 5 стена закрыла бы
#   зомби целиком, поэтому теперь 6 × 3: стена той же высоты, а блоки похожи на настоящие.
const COLS := 6                    # блоков в ряду
const ROWS := 3                    # рядов: два нижних — бетон, верхний — мешки с песком
const PIECES := COLS * ROWS
const FALL := 0.3                  # сколько секунд падает один блок
const STAND := 0.45                # сколько секунд выживший встаёт на стену — столько экран ждёт после 100 %
const STATUS := ["Checking the perimeter…", "Loading the cannons…", "Searching for survivors…",
	"Patching the wall…", "Refueling the generator…", "Counting the ammo…"]
const TIPS := ["Tip: tap the field to fire the main cannon where you point.",
	"Tip: a high threat brings hordes — and bigger rewards.",
	"Tip: build the helipad to lower the threat every day.",
	"Tip: runners are fast but weak — machine guns handle them best."]

var real := 0.0                    # настоящий прогресс 0…1, его ставит curtain.gd
var min_time := 2.2                # не короче стольких секунд, иначе экран просто «мелькнёт»
var _t := 0.0
var _progress := 0.0               # то, что показываем (плавно догоняет настоящий прогресс)
var _full_t := 0.0                 # сколько секунд прошло после 100 %
var _drop: Array = []              # для каждого блока: сколько секунд назад он начал падать (−1 — ещё нет)
var _walkers: Array = []           # зомби: [номер картинки, место 0…1 по ширине, скорость, размер, фаза шага]
var _status_label: Label
var _tip_label: Label


func _ready() -> void:
	# Игра только запустилась — этот узел сам и есть первая сцена. Зовём занавес: он нарисует свой экран
	#   загрузки поверх, а эта сцена остаётся пустой и потом исчезнет.
	if get_parent() != Curtain:
		set_process(false)
		Curtain.go.call_deferred(NEXT, true)
		return
	mouse_filter = Control.MOUSE_FILTER_STOP      # нажатия не проходят сквозь занавес в игру
	# «Сок»: с этого момента ВСЕ кнопки игры пружинят при нажатии (juice.gd)
	preload("res://scripts/ui/juice.gd").install_buttons(get_tree())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # + offsets — иначе размер остаётся 0 × 0 и экран пустой
	SKY = load(DIR + "sky.png")
	RUINS = load(DIR + "ruins.png")
	FOG = load(DIR + "fog.png")
	BLOCK = load(DIR + "block.png")
	SANDBAG = load(DIR + "sandbag.png")
	SURVIVOR = load(DIR + "survivor.png")
	LOGO = load("res://assets/ui/logo_lastwall.png")
	for i in 4:
		ZOMBIES.append(load(DIR + "zombie_%d.png" % (i + 1)))
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED         # слои едут по кругу (см. _layer)
	_drop.resize(PIECES)
	_drop.fill(-1.0)
	for i in 6:
		_walkers.append([i % 4, i / 6.0 + randf_range(-0.05, 0.05), randf_range(0.012, 0.022), randf_range(0.85, 1.05), randf() * TAU])
	_status_label = _make_label(24, Color(0.95, 0.82, 0.5))
	_tip_label = _make_label(18, Color(0.8, 0.8, 0.82))
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.text = tr(TIPS.pick_random())


# Стена достроена И выживший уже встал? Занавес ждёт этого, прежде чем открыться.
func is_full() -> bool:
	return _progress >= 1.0 and _full_t >= STAND


func _make_label(fs: int, col: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l


# Каждый кадр: двигаем прогресс, запускаем падение новых блоков, ведём зомби, обновляем подписи.
func _process(delta: float) -> void:
	# Тяжёлый кадр загрузки может длиться полсекунды. Для анимации считаем не больше 0.05 с, иначе блоки
	#   «перепрыгивали» бы падение и просто появлялись на месте.
	var d := minf(delta, 0.05)
	_t += delta
	# показываем плавно и не быстрее, чем min_time: прогресс = меньшее из «настоящего» и «времени»
	_progress = move_toward(_progress, minf(real, _t / min_time), delta * 3.0)
	if _progress >= 1.0:
		_full_t += d
	for i in PIECES:
		if _drop[i] >= 0.0:
			_drop[i] += d
		elif _progress * PIECES >= i + 0.5:       # пришла очередь этого блока
			_drop[i] = 0.0
	for z in _walkers:
		z[1] += z[2] * d
		if z[1] > 1.15:                           # ушёл за правый край — снова выходит слева
			z[1] = -0.2
	_status_label.text = tr(STATUS[int(_t / 1.1) % STATUS.size()]) if _progress < 1.0 else tr("Ready!")
	_status_label.position = Vector2(0, size.y * 0.45)
	_status_label.size = Vector2(size.x, 34)
	_tip_label.position = Vector2(size.x * 0.08, size.y * 0.925)
	_tip_label.size = Vector2(size.x * 0.84, 60)
	queue_redraw()


# СЛОЙ ФОНА во всю ширину, который едет вбок. Рисуем не сдвинутую картинку, а сдвинутый КУСОК картинки (region):
#   с TEXTURE_REPEAT картинка бесконечно повторяется, поэтому края и шва нет.
#   y, h — где слой на экране; speed — пикселей экрана в секунду. Пропорции картинки сохраняются.
func _layer(tex: Texture2D, y: float, h: float, speed: float, tint: Color = Color.WHITE) -> void:
	var k := h / tex.get_height()                 # во сколько раз картинка увеличена
	var src := Rect2(_t * speed / k, 0, size.x / k, tex.get_height())
	draw_texture_rect_region(tex, Rect2(0, y, size.x, h), src, tint)


# ВЫСОТА ПАДАЮЩЕГО БЛОКА над своим местом (0 — лежит). Падает с ускорением, потом один раз
#   подскакивает на 6 % высоты падения — это и есть «пружинка».
func _fall_height(time: float, from: float) -> float:
	if time < FALL:
		var p := time / FALL
		return from * (1.0 - p * p)
	var b := (time - FALL) / 0.16
	return from * 0.06 * 4.0 * b * (1.0 - b) if b < 1.0 else 0.0


func _draw() -> void:
	if get_parent() != Curtain:                   # пустая стартовая сцена — рисует только экран занавеса
		return
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), Color(0.03, 0.035, 0.05))
	var ground := h * 0.9                          # земля: на ней стоит стена
	# 1) дальние слои: небо почти стоит, руины чуть быстрее
	_layer(SKY, 0, ground, 4.0)
	_layer(RUINS, h * 0.56, h * 0.3, 9.0)
	draw_rect(Rect2(0, h * 0.855, w, h * 0.05), Color(0.03, 0.05, 0.075))
	_layer(FOG, h * 0.5, h * 0.42, 18.0, Color(1, 1, 1, 0.55))
	# 2) зомби: идут вправо, покачиваясь на шаге
	for z in _walkers:
		var tex: Texture2D = ZOMBIES[z[0]]
		var zh: float = h * 0.17 * z[3]
		var zw := zh * tex.get_width() / tex.get_height()
		var bob := absf(sin(_t * 2.6 + z[4])) * h * 0.004
		draw_texture_rect(tex, Rect2(z[1] * w - zw * 0.5, h * 0.885 - zh - bob, zw, zh), false)
	_layer(FOG, h * 0.66, h * 0.3, 34.0, Color(1, 1, 1, 0.5))   # ближний туман — поверх ног зомби
	draw_rect(Rect2(0, ground, w, h - ground), Color(0.035, 0.035, 0.045))
	_draw_wall(w, h, ground)
	# 3) логотип «мигает», как лампа на плохом генераторе: иногда на 0.06 с тускнеет
	var lw := w * 0.86
	var lh := lw * LOGO.get_height() / LOGO.get_width()
	var flick := 0.35 if fmod(_t * 1.3, 3.7) < 0.06 or fmod(_t * 2.1, 5.3) < 0.04 else 1.0
	draw_texture_rect(LOGO, Rect2((w - lw) / 2.0, h * 0.15, lw, lh), false, Color(flick, flick, flick))
	# 4) процент
	var font := get_theme_default_font()
	# ИЗМЕНЕНО 26.12.2026, 11:40: этап длится дольше 6 с — мелко пишем, какой именно (для поиска зависаний)
	if Curtain.stage != "" and Curtain.stage_seconds() > 6.0:
		draw_string(font, Vector2(0, h * 0.985), "%s · %d s" % [Curtain.stage, int(Curtain.stage_seconds())],
			HORIZONTAL_ALIGNMENT_CENTER, w, 16, Color(1, 1, 1, 0.45))
	draw_string(font, Vector2(0, h * 0.44), "%d%%" % roundi(_progress * 100.0), HORIZONTAL_ALIGNMENT_CENTER, w, 34, Color(1, 1, 1, 0.9))
	_draw_sketch_walker(Vector2(w * 0.5, h * 0.565), h * 0.07)   # ИЗМЕНЕНО 29.12.2026: идущий «набросок» зомби


# ИДУЩИЙ ЗОМБИ-НАБРОСОК (ИЗМЕНЕНО 29.12.2026, новая функция; Никита: «значок непрорисованный — как зомби ходит,
#   это будет прикольно»). Значок «загрузка идёт»: фигурка из линий, будто нарисована карандашом и не дорисована.
#   Как сделана: точки суставов считаем от времени (_t): ноги ходят синусом в противофазе, руки вытянуты вперёд
#   и покачиваются, тело чуть кренится и подпрыгивает на каждом шаге. Каждую кость рисуем ДВАЖДЫ с маленьким
#   дрожащим сдвигом — так выглядит набросок от руки. Под ногами едет пунктир «земли» — видно, что он идёт.
#   foot — где стоят ноги (центр), s — рост фигурки в пикселях.
func _draw_sketch_walker(foot: Vector2, s: float) -> void:
	var t := _t * 5.0                                   # темп шага
	var col := Color(0.92, 0.88, 0.78, 0.85)
	var bob := absf(sin(t)) * s * 0.05                  # подпрыгивает на каждом шаге
	var hip := foot + Vector2(0, -s * 0.48 - bob)
	var neck := hip + Vector2(s * 0.08, -s * 0.36)      # наклон вперёд — зомби сутулится
	var head := neck + Vector2(s * 0.06, -s * 0.11)
	var swing := sin(t) * 0.5                            # размах ног (радианы)
	var legs := []
	for side in [1.0, -1.0]:
		var a: float = swing * side
		var knee: Vector2 = hip + Vector2(sin(a), cos(a)) * s * 0.25
		var heel: Vector2 = knee + Vector2(sin(a - 0.35 * absf(a)), cos(a - 0.35 * absf(a))) * s * 0.25
		legs.append([hip, knee, heel])
	var arm_sway := sin(t * 0.5) * s * 0.03
	var arms := [[neck, neck + Vector2(s * 0.34, s * 0.02 + arm_sway)],
		[neck, neck + Vector2(s * 0.3, s * 0.08 - arm_sway)]]
	var bones := [[hip, neck]]
	for l in legs:
		bones.append([l[0], l[1]])
		bones.append([l[1], l[2]])
	bones.append_array(arms)
	for pass_i in 2:                                     # два прохода с дрожью — «карандашный» набросок
		var j := s * 0.025
		var off := Vector2(sin(_t * 23.0 + pass_i * 2.1) * j, cos(_t * 19.0 + pass_i * 1.3) * j)
		var c := col if pass_i == 0 else Color(col, 0.4)
		for b in bones:
			draw_line(b[0] + off, b[1] + off, c, 2.0 if pass_i == 0 else 1.2, true)
		draw_arc(head + off, s * 0.085, 0.0, TAU * 0.85, 10, c, 2.0 if pass_i == 0 else 1.2, true)   # голова не замкнута — «недорисована»
	# пунктир земли: едет назад, пока он идёт
	var dash := s * 0.16
	var shift := fmod(_t * s * 0.9, dash * 2.0)
	var x := -s * 0.7 - shift
	while x < s * 0.7:
		var x0 := maxf(x, -s * 0.7)
		var x1 := minf(x + dash, s * 0.7)
		if x1 > x0:
			var fade := 1.0 - absf((x0 + x1) * 0.5) / (s * 0.7)
			draw_line(foot + Vector2(x0, 1), foot + Vector2(x1, 1), Color(col, 0.6 * fade), 1.5)
		x += dash * 2.0


# СТЕНА. Блоки ложатся снизу вверх. Каждый второй ряд сдвинут на полблока, как кирпичи, поэтому в нём
#   блоков на один больше (крайние выходят за экран). Ряд мешков ниже ростом, чем ряд бетона.
func _draw_wall(w: float, h: float, ground: float) -> void:
	var bw := w / COLS
	var y := ground
	var i := 0
	for row in ROWS:
		var tex: Texture2D = BLOCK if row < 2 else SANDBAG
		var bh := bw * tex.get_height() / tex.get_width()
		y -= bh * (0.93 if row < 2 else 0.8)       # ряды чуть заходят друг на друга — щелей не видно
		var shift := -bw * 0.5 if row % 2 == 1 else 0.0
		for col in COLS:
			var time: float = _drop[i]
			i += 1
			if time < 0.0:
				continue
			var up := _fall_height(time, h * 0.35)
			var rect := Rect2(col * bw + shift - 2.0, y - up, bw + 4.0, bh)
			draw_texture_rect(tex, rect, false, Color(1.7, 1.7, 1.75))   # осветлить: на тёмном фоне блоки терялись
			if shift < 0.0 and col == 0:               # половинка справа — часть того же блока
				draw_texture_rect(tex, Rect2(rect.position + Vector2(w, 0), rect.size), false, Color(1.7, 1.7, 1.75))
	if _full_t > 0.0:
		_draw_survivor(w, h, y)


# ВЫЖИВШИЙ поднимается из-за стены справа и светит фонарём влево, на зомби. Луч — треугольник, который гаснет к краю.
func _draw_survivor(w: float, h: float, top: float) -> void:
	var k := clampf(_full_t / (STAND * 0.7), 0.0, 1.0)
	k = 1.0 - (1.0 - k) * (1.0 - k)                    # быстро вначале, мягко в конце
	var sh := h * 0.16
	var sw := sh * SURVIVOR.get_width() / SURVIVOR.get_height()
	var pos := Vector2(w * 0.74, top + 6.0 - sh * k)
	var lamp := pos + Vector2(sw * 0.04, sh * 0.47)
	var warm := Color(1.0, 0.95, 0.8, 0.5 * k)
	draw_polygon(PackedVector2Array([lamp, Vector2(-w * 0.1, lamp.y - h * 0.06), Vector2(-w * 0.1, lamp.y + h * 0.1)]),
		PackedColorArray([warm, Color(warm, 0.0), Color(warm, 0.0)]))
	# рисуем только ту часть, что уже над стеной (region), — ноги не просвечивают сквозь мешки
	draw_texture_rect_region(SURVIVOR, Rect2(pos, Vector2(sw, sh * k)), Rect2(0, 0, SURVIVOR.get_width(), SURVIVOR.get_height() * k), Color(1.5, 1.5, 1.6))
