# ИЗМЕНЕНО 28.12.2026: снимок окна «Помощь» (раздел Бой и раздел Зомби)
extends SceneTree
var t := 0.0
var step := 0
var GM
var shade: Control
func _initialize() -> void:
	GM = load("res://scripts/ui/game_menu.gd")
	change_scene_to_file("res://scenes/hub.tscn")
func _process(d: float) -> bool:
	t += d
	if step == 0 and t > 4.0:
		step = 1
		current_scene._options.visible = true
		shade = GM.build_help(current_scene._options.get_parent())
	elif step == 1 and t > 5.0:
		step = 2
		root.get_texture().get_image().save_png("/tmp/wht/help1.png")
		for b in shade.find_children("*", "Button", true, false):
			if b.text == TranslationServer.translate("HELP_TAB_ZOMBIES"):
				b.pressed.emit()
	elif step == 2 and t > 6.0:
		root.get_texture().get_image().save_png("/tmp/wht/help2.png")
		return true
	return false
