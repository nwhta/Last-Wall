# tower_tooltip.gd
# ТУЛТИП БАШНИ: держишь палец на башне ~0.45 сек → окошко с её названием, уровнем, HP
# и списком улучшений (чтобы не забыть, что ты уже взял). Отпустил палец → окошко исчезло.
#
# Как узнаём, на какую башню нажали: переводим позицию каждой башни из 3D-мира в точку на экране
# (camera.unproject_position) и берём ту, что ближе всего к пальцу (не дальше HIT_RADIUS пикселей).
extends CanvasLayer

const Cards = preload("res://scripts/td/cards.gd")
const HeroScript = preload("res://scripts/td/hero.gd")

const HOLD_TIME := 0.45      # сколько держать палец, секунд
const HIT_RADIUS := 110.0    # насколько близко к башне надо нажать (в пикселях экрана)
const MOVE_CANCEL := 40.0    # если палец «поехал» дальше — это не долгое нажатие

var camera: Camera3D
var get_towers: Callable     # функция из game.gd, которая возвращает живые башни
var tower_names: Dictionary  # Kind → название

var _pressed := false
var _press_pos := Vector2.ZERO
var _press_time := 0.0
var _shown := false
var _panel: PanelContainer
var _text: VBoxContainer
var _ring: MeshInstance3D     # ИЗМЕНЕНО: круг дальности башни на земле


func _ready() -> void:
	layer = 5
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.08, 0.06, 0.95)
	style.border_color = Color(0.85, 0.65, 0.25)
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	_panel.add_theme_stylebox_override("panel", style)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_text = VBoxContainer.new()
	_text.add_theme_constant_override("separation", 4)
	_panel.add_child(_text)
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
	disc.material_override = disc_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.add_child(disc)
	_ring.visible = false
	get_parent().add_child.call_deferred(_ring)

# _input, а не _unhandled_input: тултип не должен «съедать» нажатие — просто подсматриваем.
# На телефоне касание приходит как «клик мыши» (эмуляция мыши из касаний включена по умолчанию).
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed = true
			_press_pos = event.position
			_press_time = 0.0
		else:
			_pressed = false
			_hide()
	elif event is InputEventMouseMotion and _pressed:
		if event.position.distance_to(_press_pos) > MOVE_CANCEL:
			_pressed = false
			_hide()


func _process(delta: float) -> void:
	if not _pressed or _shown:
		return
	_press_time += delta
	if _press_time >= HOLD_TIME:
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
	# 1. Название и уровень
	_text.add_child(_label("%s — %s" % [tr(tower_names[tower.kind]), tr("Lv. %d") % tower.level], 30, Color(1.0, 0.85, 0.4)))
	# 2. HP
	_text.add_child(_label(tr("HP %d / %d") % [tower.hp, tower.max_hp], 24, Color(0.6, 0.95, 0.6)))
	# ИЗМЕНЕНО: дальность (и сплэш у пушки) + круг дальности на земле
	var range_m: float = tower.get_range()
	var info := tr("Range %.0f m") % range_m
	if tower.get_splash_radius() > 0.0:
		info += "   " + tr("Splash %.1f m") % tower.get_splash_radius()
	info += "   " + tr("Accuracy %d%%") % roundi(tower.get_accuracy() * 100)   # ИЗМЕНЕНО: точность
	if tower.DISTANCE_KINDS.has(tower.kind):
		info += " " + tr("(−1% per metre)")   # ИЗМЕНЕНО (22:15): напоминание, что дальность съедает точность
	_text.add_child(_label(tr("Damage %.0f per shot") % tower.get_damage(), 22, Color(1.0, 0.7, 0.5)))   # ИЗМЕНЕНО (21:10)
	_text.add_child(_label(info, 22, Color(1.0, 0.85, 0.5)))
	_ring.global_position = Vector3(tower.global_position.x, 0.05, tower.global_position.z)
	_ring.scale = Vector3(range_m, 1.0, range_m)
	_ring.visible = true
	# ИЗМЕНЕНО: прокачанную пушечную башню нельзя заменить — напоминаем об этом
	# ИЗМЕНЕНО: главная пушка — своя подсказка (её нельзя заменить никогда, ею можно управлять)
	if tower.is_main:
		_text.add_child(_label(tr("Main tower — hold the field to aim"), 19, Color(1.0, 0.55, 0.25)))
	# ИЗМЕНЕНО: строка «Прокачана — заменить нельзя» убрана — теперь вообще никакую башню заменить нельзя
	# 3. Улучшения: название (жирно) + что делает
	if tower.upgrades.is_empty():
		_text.add_child(_label(tr("No upgrades yet"), 22, Color(0.7, 0.7, 0.7)))
	else:
		_text.add_child(_label(tr("Upgrades:"), 22, Color(0.8, 0.8, 0.8)))
		for card_id in tower.upgrades:
			var card: Dictionary = Cards.CARDS[card_id]
			_text.add_child(_label("• " + tr(card.name), 24, Color.WHITE))
			var desc := _label("   " + tr(card.desc), 19, Color(0.75, 0.72, 0.65))
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.custom_minimum_size.x = 440
			_text.add_child(desc)
	_panel.visible = true
	# Ставим окошко НАД башней и не даём ему вылезти за края экрана.
	# Размер панели считается после того, как Godot разложит текст, поэтому ждём кадр.
	await get_tree().process_frame
	if not _shown:
		return
	var anchor := camera.unproject_position(tower.global_position + Vector3(0, 3.0, 0))
	_panel.reset_size()   # ИЗМЕНЕНО: окно сжимается под новый (более короткий) текст
	var size := _panel.get_combined_minimum_size()
	var screen := _panel.get_viewport_rect().size
	_panel.size = size
	_panel.position = Vector2(
		clampf(anchor.x - size.x / 2.0, 10.0, screen.x - size.x - 10.0),
		clampf(anchor.y - size.y, 10.0, screen.y - size.y - 10.0))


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
