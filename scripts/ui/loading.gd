# loading.gd — ИЗМЕНЕНО 24.12.2026, 21:50 (новый файл; Никита: «экран загрузки, когда загружаем игру — красивый,
#   придумай сам, я подправлю»).
#
# ЭКРАН ЗАГРУЗКИ. Теперь игра стартует с него (project.godot → run/main_scene = scenes/loading.tscn),
#   а он в фоне загружает главную сцену (hub.tscn) и показывает прогресс.
# Как выглядит:
#   • тёмная ночь, внизу — силуэт стены базы с колючкой; над стеной медленно ходит луч прожектора;
#   • сверху вниз летит пепел (точки с ветром);
#   • логотип LAST WALL «мигает», как лампа на плохом генераторе (иногда на долю секунды гаснет);
#   • ПРОГРЕСС — ПУЛЕМЁТНАЯ ЛЕНТА: 20 патронов, по мере загрузки «заряжаются» (тёмные → латунные);
#   • под лентой — фразы «Проверяем периметр…», «Заряжаем пушки…» и т. д. и совет по игре.
# Как грузим без «зависания»: ResourceLoader.load_threaded_request — загрузка в ОТДЕЛЬНОМ потоке,
#   а этот экран продолжает рисоваться. Каждый кадр спрашиваем load_threaded_get_status: сколько готово (0…1).
#   Когда 100% — плавно затемняем экран и переключаемся на загруженную сцену.
extends Control

const NEXT := "res://scenes/hub.tscn"
const ROUNDS := 20                 # патронов в ленте
const MIN_TIME := 2.2              # показываем не меньше 2.2 с — иначе на быстром телефоне просто «мелькнёт»
const STATUS := ["Checking the perimeter…", "Loading the cannons…", "Searching for survivors…",
	"Patching the wall…", "Refueling the generator…", "Counting the ammo…"]
const TIPS := ["Tip: tap the field to fire the main cannon where you point.",
	"Tip: a high threat brings hordes — and bigger rewards.",
	"Tip: build the helipad to lower the threat every day.",
	"Tip: runners are fast but weak — machine guns handle them best."]

var _logo: Texture2D
var _t := 0.0
var _progress := 0.0               # то, что показываем (плавно догоняет настоящий прогресс)
var _real := 0.0                   # настоящий прогресс загрузки
var _ash: Array = []               # частицы пепла: [позиция, скорость, размер]
var _done := false
var _fade := 0.0
var _status_label: Label
var _tip_label: Label
var _tip := ""


func _ready() -> void:
	# ИЗМЕНЕНО 25.12, 11:40 («сок»): с этого момента ВСЕ кнопки игры пружинят при нажатии (juice.gd)
	preload("res://scripts/ui/juice.gd").install_buttons(get_tree())
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_logo = load("res://assets/ui/logo_lastwall.png")
	ResourceLoader.load_threaded_request(NEXT)
	for i in 70:
		_ash.append([Vector2(randf(), randf()), randf_range(0.02, 0.07), randf_range(1.0, 2.6)])
	_tip = tr(TIPS.pick_random())
	_status_label = _make_label(24, Color(0.95, 0.82, 0.5))
	_tip_label = _make_label(18, Color(0.7, 0.68, 0.62))
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.text = _tip


func _make_label(fs: int, col: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_y", 2)
	add_child(l)
	return l


func _process(delta: float) -> void:
	_t += delta
	# 1) спрашиваем поток загрузки, сколько готово
	var arr := []
	var st := ResourceLoader.load_threaded_get_status(NEXT, arr)
	if arr.size() > 0:
		_real = arr[0]
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		_real = 1.0
	# показываем плавно и не быстрее, чем MIN_TIME: прогресс = меньшее из «настоящего» и «времени»
	_progress = move_toward(_progress, minf(_real, _t / MIN_TIME), delta * 1.2)
	# 2) пепел летит вниз и чуть вбок (ветер), снизу снова появляется сверху
	for a in _ash:
		a[0] += Vector2(0.012 + sin(_t * 0.7 + a[2]) * 0.01, a[1]) * delta
		if a[0].y > 1.0:
			a[0] = Vector2(randf(), -0.02)
		a[0].x = fposmod(a[0].x, 1.0)
	# 3) подписи
	var w := size.x
	var h := size.y
	_status_label.text = tr(STATUS[int(_t / 1.1) % STATUS.size()]) if _progress < 1.0 else tr("Ready!")
	_status_label.position = Vector2(0, h * 0.62)
	_status_label.size = Vector2(w, 34)
	_tip_label.position = Vector2(w * 0.08, h * 0.9)
	_tip_label.size = Vector2(w * 0.84, 60)
	# 4) всё загружено и лента полная → затемнение → новая сцена
	if _progress >= 1.0 and st == ResourceLoader.THREAD_LOAD_LOADED and not _done:
		_done = true
	if _done:
		_fade = minf(_fade + delta * 2.5, 1.0)
		_status_label.modulate.a = 1.0 - _fade      # подписи тоже гаснут
		_tip_label.modulate.a = 1.0 - _fade
		if _fade >= 1.0:
			var scene: PackedScene = ResourceLoader.load_threaded_get(NEXT)
			get_tree().change_scene_to_packed(scene)
			set_process(false)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	# небо: сверху почти чёрное, к горизонту — тёмно-красное зарево (пожары за стеной)
	var sky := PackedColorArray([Color(0.02, 0.02, 0.04), Color(0.02, 0.02, 0.04), Color(0.22, 0.07, 0.04), Color(0.22, 0.07, 0.04)])
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.8), Vector2(0, h * 0.8)]), sky)
	draw_rect(Rect2(0, h * 0.8, w, h * 0.2), Color(0.03, 0.025, 0.025))
	# луч прожектора: светлый треугольник, медленно качается над стеной
	var base := Vector2(w * 0.78, h * 0.74)
	var ang := -PI / 2 + sin(_t * 0.45) * 0.55
	var dir := Vector2.from_angle(ang)
	var nrm := Vector2(-dir.y, dir.x)
	var far := base + dir * h * 1.1
	draw_polygon(PackedVector2Array([base, far + nrm * h * 0.13, far - nrm * h * 0.13]),
		PackedColorArray([Color(1, 0.95, 0.8, 0.22), Color(1, 0.95, 0.8, 0.0), Color(1, 0.95, 0.8, 0.0)]))
	# стена: силуэт с зубцами, колючая проволока кольцами, вышка
	var wall_y := h * 0.74
	draw_rect(Rect2(0, wall_y, w, h * 0.08), Color(0.06, 0.055, 0.055))
	var x := 0.0
	while x < w:
		draw_rect(Rect2(x, wall_y - 10, 22, 10), Color(0.06, 0.055, 0.055))
		x += 40.0
	for k in int(w / 26.0) + 1:
		draw_arc(Vector2(k * 26.0 + 13.0, wall_y - 20), 9.0, 0, TAU, 12, Color(0.24, 0.2, 0.18), 1.5, true)
	draw_rect(Rect2(base.x - 10, wall_y - 70, 20, 70), Color(0.05, 0.045, 0.045))
	draw_rect(Rect2(base.x - 24, wall_y - 86, 48, 16), Color(0.05, 0.045, 0.045))
	draw_circle(base + Vector2(0, -8), 6.0, Color(1, 0.95, 0.8, 0.9))
	# пепел
	for a in _ash:
		draw_circle(a[0] * Vector2(w, h), a[2], Color(0.75, 0.7, 0.65, 0.35))
	# логотип с «мигающей лампой»: обычно горит, иногда на 0.06 с гаснет
	if _logo:
		var lw := w * 0.86
		var lh := lw * _logo.get_height() / _logo.get_width()
		var flick := 1.0
		if fmod(_t * 1.3, 3.7) < 0.06 or fmod(_t * 2.1, 5.3) < 0.04:
			flick = 0.35
		draw_texture_rect(_logo, Rect2((w - lw) / 2.0, h * 0.2, lw, lh), false, Color(flick, flick, flick))
	# пулемётная лента: ROUNDS патронов, заряженные — латунные с медной пулей, пустые — тёмные
	var bw := w * 0.82
	var bx := (w - bw) / 2.0
	var by := h * 0.53
	var step := bw / ROUNDS
	draw_rect(Rect2(bx - 6, by + 14, bw + 12, 10), Color(0.17, 0.15, 0.11))       # тканевая лента
	var filled := int(floor(_progress * ROUNDS + 0.001))
	for i in ROUNDS:
		var cx := bx + step * (i + 0.5)
		var on := i < filled
		var case_col := Color(0.78, 0.6, 0.26) if on else Color(0.16, 0.15, 0.14)
		var tip_col := Color(0.55, 0.3, 0.16) if on else Color(0.12, 0.11, 0.1)
		var cw := step * 0.55
		draw_rect(Rect2(cx - cw / 2, by - 4, cw, 34), case_col)                    # гильза
		draw_colored_polygon(PackedVector2Array([Vector2(cx - cw / 2, by - 4), Vector2(cx + cw / 2, by - 4),
			Vector2(cx + cw * 0.18, by - 22), Vector2(cx - cw * 0.18, by - 22)]), tip_col)   # пуля
		if on:
			draw_rect(Rect2(cx - cw / 2, by - 4, cw * 0.25, 34), Color(1, 0.9, 0.6, 0.35))   # блик
	# процент
	var font := get_theme_default_font()
	var txt := "%d%%" % roundi(_progress * 100.0)
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_string(font, Vector2((w - tw) / 2.0, by + 58), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.8, 0.78, 0.7))
	# затемнение при выходе
	if _fade > 0.0:
		draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, _fade))
