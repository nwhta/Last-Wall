# tower_tooltip.gd
# ТУЛТИП БАШНИ: держишь палец на башне ~0.45 сек → окошко с её названием, уровнем, HP
# и списком улучшений (чтобы не забыть, что ты уже взял). Отпустил палец → окошко исчезло.
#
# Как узнаём, на какую башню нажали: переводим позицию каждой башни из 3D-мира в точку на экране
# (camera.unproject_position) и берём ту, что ближе всего к пальцу (не дальше HIT_RADIUS пикселей).
extends CanvasLayer

const Cards = preload("res://scripts/td/cards.gd")
const HeroScript = preload("res://scripts/td/hero.gd")
const UISkin = preload("res://scripts/ui/skin.gd")   # ИЗМЕНЕНО 29.12.2026: оформление кнопки «Убрать»

const HOLD_TIME := 0.45      # сколько держать палец, секунд
const HIT_RADIUS := 110.0    # насколько близко к башне надо нажать (в пикселях экрана)
const MOVE_CANCEL := 40.0    # если палец «поехал» дальше — это не долгое нажатие

var camera: Camera3D
var get_towers: Callable     # функция из game.gd, которая возвращает живые башни
var tower_names: Dictionary  # Kind → название
var remove_tower: Callable   # ИЗМЕНЕНО 29.12.2026: функция из game.gd — убрать башню (освободить гнездо)

var _pressed := false
var _press_pos := Vector2.ZERO
var _press_time := 0.0
var _shown := false
var _panel: PanelContainer
var _scroll: ScrollContainer
var _text: VBoxContainer
var _ring: MeshInstance3D     # ИЗМЕНЕНО: круг дальности башни на земле


# ИЗМЕНЕНО 25.12, 01:05 (Никита: «на компьютере нет пальца — зажимаю на пушке; убери "уровень 2" — не помещается;
#   надо, чтобы можно было листать вниз; текст компактнее; HP у пушек больше нет — убрать; "Урон 60 за выстрел"
#   писать короче»). Теперь:
#   • зажал (палец или кнопку мыши) на башне 0.45 с → окно открылось и ОСТАЁТСЯ после отпускания;
#   • закрыть — нажать в любом месте вне окна или на «✕»;
#   • список улучшений — в ScrollContainer: листается колесом мыши или пальцем (перетаскиванием);
#   • вместо 4–5 строк характеристик — одна строка «Урон 60 · Дальн. 32 м · Взрыв 1.4 м · Точн. 85→77%»;
#   • без уровня и без HP.
func _ready() -> void:
	layer = 5
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.08, 0.06, 0.95)
	style.border_color = Color(0.85, 0.65, 0.25)
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	_panel.add_theme_stylebox_override("panel", style)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP      # окно ловит колесо/перетаскивание (для прокрутки)
	add_child(_panel)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	_text = VBoxContainer.new()
	_text.add_theme_constant_override("separation", 3)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_text)
	_panel.visible = false
	_build_ring()


# ИЗМЕНЕНО (новая функция): КРУГ ДАЛЬНОСТИ. Тонкое светящееся кольцо радиусом 1 м + полупрозрачный
# «диск» внутри. При показе растягиваем (scale) до дальности башни — один меш на все башни.
# Кольцо — 3D-объект, поэтому добавляем его в мир игры (get_parent()), а не в этот CanvasLayer.
func _build_ring() -> void:
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.985
	torus.outer_radius = 1.0
	torus.rings = 64
	torus.ring_segments = 4
	_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.4)
	mat.no_depth_test = true          # ИЗМЕНЕНО 26.12.2026, 13:25 (Никита: «на дороге круга не видно»): дорога поднята на 9 см и закрывала круг.
	mat.render_priority = 2           #   no_depth_test — рисовать поверх земли и дороги, не сравнивая высоту
	_ring.material_override = mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.01
	cyl.radial_segments = 48
	disc.mesh = cyl
	var disc_mat := StandardMaterial3D.new()
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.albedo_color = Color(1.0, 0.8, 0.3, 0.12)
	disc_mat.no_depth_test = true
	disc_mat.render_priority = 1
	disc.material_override = disc_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.add_child(disc)
	_ring.visible = false
	get_parent().add_child.call_deferred(_ring)

# _input, а не _unhandled_input: тултип не должен «съедать» нажатие — просто подсматриваем.
# На телефоне касание приходит как «клик мыши» (эмуляция мыши из касаний включена по умолчанию).
# ИЗМЕНЕНО 25.12, 01:05: открытое окно не закрывается при отпускании; закрывается нажатием ВНЕ окна.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _shown:
				if not _panel.get_global_rect().has_point(event.position):
					_hide()                       # нажал мимо окна — закрыть
				return
			_pressed = true
			_press_pos = event.position
			_press_time = 0.0
		else:
			_pressed = false
	elif event is InputEventMouseMotion and _pressed and not _shown:
		if event.position.distance_to(_press_pos) > MOVE_CANCEL:
			_pressed = false


func _process(delta: float) -> void:
	if not _pressed or _shown:
		return
	_press_time += delta
	if _press_time >= HOLD_TIME:
		_pressed = false
		var tower = _tower_at(_press_pos)
		if tower:
			_show(tower)


# Ближайшая к точке экрана башня (или null)
func _tower_at(screen_pos: Vector2):
	var best = null
	var best_dist := HIT_RADIUS
	for tower in get_towers.call():
		var p := camera.unproject_position(tower.global_position + Vector3(0, 1.5, 0))
		var d := p.distance_to(screen_pos)
		if d < best_dist:
			best_dist = d
			best = tower
	return best


func _show(tower) -> void:
	_shown = true
	for child in _text.get_children():
		_text.remove_child(child)   # ИЗМЕНЕНО: убираем сразу — иначе старый текст раздувал окно
		child.queue_free()
	var screen := _panel.get_viewport_rect().size
	var w := minf(screen.x * 0.88, 560.0)
	# 1. Заголовок: название + крестик «закрыть» (без уровня — ИЗМЕНЕНО 25.12)
	var head := HBoxContainer.new()
	var title := _label(tr(tower_names[tower.kind]), 24, Color(1.0, 0.85, 0.4))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "✕"
	close.flat = true
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(_hide)
	head.add_child(close)
	_text.add_child(head)
	# 2. Характеристики ОДНОЙ строкой (ИЗМЕНЕНО 25.12: было 3–4 строки, HP убрано — у башен его больше нет)
	var range_m: float = tower.get_range()
	var parts: Array = [tr("Dmg %d") % roundi(tower.get_damage()), tr("Rng %d m") % roundi(range_m)]
	if tower.get_splash_radius() > 0.0:
		parts.append(tr("Blast %.1f m") % tower.get_splash_radius())
	var acc_near := roundi(tower.get_accuracy(5.0) * 100)
	var acc_far := roundi(tower.get_accuracy(30.0) * 100)
	parts.append(tr("Acc %d%%") % acc_near + ("→%d%%" % acc_far if acc_near != acc_far else ""))
	var stats := _label(" · ".join(parts), 17, Color(1.0, 0.78, 0.5))
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats.custom_minimum_size.x = w - 30
	_text.add_child(stats)
	if tower.is_main:
		_text.add_child(_label(tr("Main tower — hold the field to aim"), 15, Color(1.0, 0.55, 0.25)))
	elif remove_tower.is_valid():
		_text.add_child(_remove_button(tower))
	_ring.global_position = Vector3(tower.global_position.x, 0.05, tower.global_position.z)
	_ring.scale = Vector3(range_m, 1.0, range_m)
	_ring.visible = true
	# 3. Улучшения: название + коротко что делает (мельче), листаются
	if tower.upgrades.is_empty():
		_text.add_child(_label(tr("No upgrades yet"), 17, Color(0.7, 0.7, 0.7)))
	else:
		_text.add_child(_label(tr("Upgrades:") + " %d" % tower.upgrades.size(), 17, Color(0.8, 0.8, 0.8)))
		for card_id in tower.upgrades:
			var card: Dictionary = Cards.CARDS[card_id]
			_text.add_child(_label("• " + tr(card.name), 18, Color.WHITE))
			var desc := _label(tr(card.desc), 14, Color(0.75, 0.72, 0.65))
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.custom_minimum_size.x = w - 46
			_text.add_child(desc)
	_panel.visible = true
	# Ставим окошко НАД башней и не даём ему вылезти за края экрана. Высота — не больше 55 % экрана,
	#   всё, что не влезло, листается (ScrollContainer). Размер текста известен через кадр.
	await get_tree().process_frame
	if not _shown:
		return
	var content_h := _text.get_combined_minimum_size().y
	var h := minf(content_h, screen.y * 0.55)
	_scroll.custom_minimum_size = Vector2(w - 28, h)
	_scroll.scroll_vertical = 0
	_panel.reset_size()
	var size := _panel.get_combined_minimum_size()
	_panel.size = size
	var anchor := camera.unproject_position(tower.global_position + Vector3(0, 3.0, 0))
	_panel.position = Vector2(
		clampf(anchor.x - size.x / 2.0, 10.0, screen.x - size.x - 10.0),
		clampf(anchor.y - size.y, 10.0, screen.y - size.y - 10.0))


# КНОПКА «УБРАТЬ» (ИЗМЕНЕНО 29.12.2026, новая функция; Никита: «кнопка — не продать, а убрать для перестройки,
#   чтобы поставить другую пушку»). Защита от случайного касания: первое нажатие — «Точно убрать?» (3 с),
#   второе — убирает. Гнездо становится пустым → в картах снова выпадают постройки башен на это место.
func _remove_button(tower) -> Button:
	var b := Button.new()
	b.text = tr("Remove turret")
	UISkin.button(b, "red")
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_size_override("font_size", 20)
	var armed := [false]                         # массив — чтобы лямбды меняли одно и то же значение
	b.pressed.connect(func():
		if not armed[0]:
			armed[0] = true
			b.text = tr("Sure? Tap again")
			get_tree().create_timer(3.0, true).timeout.connect(func():
				if is_instance_valid(b):
					armed[0] = false
					b.text = tr("Remove turret"))
			return
		_hide()
		remove_tower.call(tower))
	return b


func _hide() -> void:
	_shown = false
	_panel.visible = false
	if _ring:
		_ring.visible = false


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
