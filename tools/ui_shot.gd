# Снимки интерфейса: база (с подсказкой по ресурсу и настройками) и бой
extends SceneTree
var t := 0.0
var step := 0
func _initialize() -> void:
	change_scene_to_file("res://scenes/hub.tscn")
func _find_pill(n: Node) -> Control:
	for c in n.find_children("*", "PanelContainer", true, false):
		if c.mouse_filter == Control.MOUSE_FILTER_STOP and c.gui_input.get_connections().size() > 0:
			return c
	return null
func _process(d: float) -> bool:
	t += d
	if step == 0 and t > 4.0:
		step = 1
		root.get_texture().get_image().save_png("/tmp/wht/ui_hub.png")
		var p := _find_pill(current_scene)
		if p:
			var ev := InputEventMouseButton.new()
			ev.pressed = true
			ev.button_index = MOUSE_BUTTON_LEFT
			p.gui_input.emit(ev)
	if step == 1 and t > 5.0:
		step = 2
		root.get_texture().get_image().save_png("/tmp/wht/ui_tip.png")
		current_scene._options.visible = true
	if step == 2 and t > 6.0:
		step = 3
		root.get_texture().get_image().save_png("/tmp/wht/ui_opts.png")
		change_scene_to_file("res://scenes/main.tscn")
		t = 0.0
	if step == 3 and t > 6.0:
		root.get_texture().get_image().save_png("/tmp/wht/ui_battle.png")
		return true
	return false
