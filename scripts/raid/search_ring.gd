# search_ring.gd — ИЗМЕНЕНО 26.12.2026, 15:08 (новый файл): КОЛЬЦО ОБЫСКА над шкафом. value 0…1 — сколько уже обыскали; 0 — не видно.
extends Control

var value := 0.0:
	set(v):
		if v != value:
			value = v
			visible = v > 0.0
			queue_redraw()


func _init() -> void:
	size = Vector2(64, 64)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _draw() -> void:
	var c := size / 2.0
	draw_circle(c, 27.0, Color(0.04, 0.04, 0.06, 0.75))
	draw_arc(c, 21.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(value, 0.0, 1.0), 28, Color(1.0, 0.82, 0.3), 8.0, true)
