# ИЗМЕНЕНО 29.12.2026 23:55 (новый файл): нагрузка базы — команды рисования и треугольники
extends SceneTree
var t := 0.0
var s := 0
func _initialize() -> void:
	root.get_node("Profile").castle_unlocked = true
	if OS.get_environment("GFX") != "": root.get_node("Settings").graphics = OS.get_environment("GFX")
	change_scene_to_file("res://scenes/hub.tscn")
func _process(d: float) -> bool:
	t += d
	if s == 0 and t > 3.0: s = 1; current_scene.show_tab("castle")
	if s == 1 and t > 10.0: s = 2; current_scene.show_tab("castle"); var o = current_scene._castle._outpost; o._heli.position = o._heli_pad; o._heli.rotation.y = o.HELI_YAW; o._heli.visible = true; o._heli_state = "parked"; o._heli_t = 60.0
	if t > 13.0:
		var on := 0
		for g in current_scene._castle.find_children("*", "MultiMeshInstance3D", true, false):
			if g.cast_shadow != 0 and g.is_visible_in_tree(): on += g.multimesh.instance_count * g.multimesh.mesh.get_faces().size() / 3
		print("BASE ", root.get_node("Settings").graphics, " трава/деревья с тенью=", on, " calls=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		root.get_texture().get_image().get_region(Rect2i(0, 550, 460, 320)).save_png("/tmp/wht/pad.png")
		return true
	return false
