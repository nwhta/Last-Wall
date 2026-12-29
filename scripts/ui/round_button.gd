# round_button.gd — ИЗМЕНЕНО 26.12.2026, 00:50 (новый файл): КРУГЛАЯ КНОПКА В БОЮ — суперудары героев и усилители.
#
# fill — насколько заряжена, 0…1. Незаряженная часть закрыта тёмным сектором, который убывает по кругу,
#   как стрелка часов. Полная — светится и «дышит». badge — маленькое число в углу (сколько усилителей в запасе).
extends Button

# ИЗМЕНЕНО 28.12.2026, 18:40: в реалистичном стиле — стальной кругляш с заклёпками; «готова» — тот же кругляш с зелёным
#   отсветом (READY_TINT), а не глянцевый зелёный шарик
const PLATE = preload("res://assets/ui/arcade/arc_round_blue.png") if Style.TOY else preload("res://assets/ui/button_round.png")
const PLATE_READY = preload("res://assets/ui/arcade/arc_round_green.png") if Style.TOY else preload("res://assets/ui/button_round.png")
const READY_TINT := Color.WHITE if Style.TOY else Color(0.75, 1.25, 0.7)

var icon_tex: Texture2D
var badge := ""
var fill := 1.0:
	set(v):                                  # setter: срабатывает при каждой записи в fill
		if absf(v - fill) < 0.004 and (v < 1.0 or fill >= 1.0):
			return                           # изменение меньше полпроцента глазу не видно — не перерисовываем
		if v >= 1.0 and fill < 1.0 and is_inside_tree():
			preload("res://scripts/ui/juice.gd").punch(self, 1.25)     # только что зарядилась — подпрыгнуть
		fill = v
		queue_redraw()


func _init(px: float = 98.0) -> void:
	custom_minimum_size = Vector2(px, px)
	size = custom_minimum_size
	focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _draw() -> void:
	var r := size.x * 0.5
	var c := size * 0.5
	var ready := fill >= 1.0
	draw_texture_rect(PLATE_READY if ready else PLATE, Rect2(Vector2.ZERO, size), false, READY_TINT if ready else Color.WHITE)
	if icon_tex:
		var s := size.x * 0.66
		draw_texture_rect(icon_tex, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false, Color.WHITE if ready else Color(0.75, 0.75, 0.8))
	if not ready:
		# тёмный сектор от текущего заряда до полного круга; 0 рад — вправо, поэтому −PI/2 — старт сверху
		var pts := PackedVector2Array([c])
		var a0 := -PI / 2.0 + TAU * fill
		for i in 33:
			var a := lerpf(a0, PI * 1.5, i / 32.0)
			pts.append(c + Vector2(cos(a), sin(a)) * r * 0.86)
		if fill < 0.985:                     # совсем узкий сектор нарисовать нельзя (точки сливаются)
			draw_colored_polygon(pts, Color(0.0, 0.0, 0.05, 0.62))
	if badge != "":
		var f := get_theme_default_font()
		var p := Vector2(size.x * 0.8, size.y * 0.8)
		draw_circle(p, 15.0, Color(0.05, 0.05, 0.08))
		draw_circle(p, 12.5, Color(0.85, 0.2, 0.15))
		draw_string(f, p + Vector2(-15, 6), badge, HORIZONTAL_ALIGNMENT_CENTER, 30, 17, Color.WHITE)
