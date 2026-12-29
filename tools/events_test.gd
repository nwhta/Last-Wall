# События базы: торговец, плашка, золотой ящик (нажатие), окно торговца
extends SceneTree
var t := 0.0
var step := 0
func _initialize() -> void:
	change_scene_to_file("res://scenes/hub.tscn")
func _process(d: float) -> bool:
	t += d
	var P = root.get_node("Profile")
	var hub = current_scene
	if step == 0 and t > 2.0:
		step = 1
		P.castle_unlocked = true
		for id in P.BUILDINGS:
			P.buildings[id] = 2
		hub.show_tab("castle")
	if step == 1 and t > 6.0:
		step = 2
		P.trader_offer = P.TRADER_OFFERS[0].duplicate(true)
		P.trader_leave = Time.get_unix_time_from_system() + 1500
		P.events.append({"icon": "icon_harvest_good", "text": tr("HARVEST_GOOD")})
		var o = hub._castle._outpost
		o._spawn_bonus_crate(o._heli_pad + Vector3(3, 0, 0))
		var c = hub._castle
		c._goal_target = Vector3(OS.get_environment("CX").to_float() if OS.get_environment("CX") != "" else o._heli_pad.x, 0, OS.get_environment("CZ").to_float() if OS.get_environment("CZ") != "" else o._heli_pad.z)
		c._goal_zoom = 0.8
	if step == 2 and t > 9.0:
		step = 3
		root.get_texture().get_image().save_png("/tmp/wht/ev_1.png")
		var o = hub._castle._outpost
		var before = P.resources.metal
		var sp: Vector2 = hub._castle.camera.unproject_position(o.bonus_crate.global_position)
		hub._castle._tap(sp)
		print("crate tapped: fuel ", before, " -> ", P.resources.metal, " crate=", o.bonus_crate)
	if step == 3 and t > 11.0:
		step = 4
		hub._open_trader()
	if step == 4 and t > 12.5:
		root.get_texture().get_image().save_png("/tmp/wht/ev_2.png")
		for i in 30:
			P.crew_find()
		print("events queued after 30 finds: ", P.events.size(), " gifted today ", P.bonus_today)
		return true
	return false
