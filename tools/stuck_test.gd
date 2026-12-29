# ИЗМЕНЕНО 29.12.2026 (новый файл): ищем застрявших/провалившихся зомби. MAP — карта, бой на ×3, отчёт каждые 3 с игры.
#   STUCK — за 9 с сдвинулся меньше чем на 0.5 м и не у стены; LOW — ниже земли; OUT — за краем поля.
extends SceneTree
var t := 0.0
var gt := 0.0   # время игры
var last := {}     # враг → [время, позиция]
var reported := {}
var watch = null
var watch_n := 0
func _initialize() -> void:
	root.get_node("Settings").current_map = OS.get_environment("MAP")
	change_scene_to_file("res://scenes/main.tscn")
func _process(d: float) -> bool:
	t += d
	var g = current_scene
	if g == null: return false
	if g and g.get("card_screen") and g.card_screen.visible and g.get("current_offer") and not g.current_offer.is_empty():
		g._on_card_picked(g.current_offer[0])
	if g and g.get("card_screen") and g.card_screen.visible and g.card_screen.get("_pick_root") and g.card_screen._pick_root.visible:
		g.card_screen.pick_cancelled.emit()
	if t > 2.0:
		Engine.time_scale = 3.0
	if t > float(OS.get_environment("W")):
		print("END wave=", g.wave, " paused=", paused)
		return true
	if paused:
		return false
	gt += d
	var now := gt
	for e in g.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.get("_dead"):
			continue
		var p: Vector3 = e.global_position
		var tag := ""
		if p.y < -0.15: tag = "LOW"
		elif absf(p.x) > 12.5: tag = "OUT"
		if last.has(e):
			var rec: Array = last[e]
			if now - rec[0] > 9.0:
				if p.distance_to(rec[1]) < 0.5 and not e.get("_at_gate") and not e.get("_sieging") and tag == "" and e.hp >= e.max_hp:   # по нему не стреляют (иначе его просто отбрасывает)
					tag = "STUCK"
				last[e] = [now, p]
		else:
			last[e] = [now, p]
		if tag == "STUCK" and watch == null: watch = e
		if tag != "" and not reported.has(str(e.get_instance_id()) + tag):
			reported[str(e.get_instance_id()) + tag] = true
			print(tag, " kind=", e.kind, " pos=", p.snapped(Vector3(0.1,0.1,0.1)), " hp=", int(e.hp), "/", int(e.max_hp), " intro=", snappedf(e.get("_intro_t"), 0.1), " climb=", e.get("_climb"), " knock=", e.get("_knock_t"), " tx=", e.target_x, " stop_z=", snappedf(e.stop_z,0.1), " spd=", snappedf(e.speed,0.01), " slow=", e.slow_mult, " stun=", e.get("_stun_timer"), " flinch=", e.get("_flinch_t"), " bdir=", e.get("_block_dir"), " push=", load("res://scripts/td/blockers.gd").push_out(Vector2(p.x,p.z), 0.6), " near=", _near(p), " mates=", _mates(g, e), " avoid=", e._avoid(0.05), " habit=", e.get("_habit"), " fall=", snappedf(e.get("_fall_timer"),0.1), " anim=", (e._anim.current_animation if e.get("_anim") else ""))

	if watch != null and is_instance_valid(watch) and watch_n < 40:
		watch_n += 1
		print("  W dead=", watch._dead, " grp=", watch.is_in_group("enemies"), " ", watch.global_position.snapped(Vector3(0.01,0.01,0.01)), " vis=", watch.visible, " proc=", watch.is_physics_processing(), " gate=", watch._at_gate, " spd=", watch.speed, " slow=", watch.slow_mult, " terr=", watch.terrain_mult, " stun=", watch._stun_timer, " knock=", watch._knock_t, " intro=", watch._intro_t, " flinch=", watch._flinch_t, " siege=", watch._sieging, " climb=", watch._climb, " habit=", watch._habit, " stick=", watch.sticky_t, " anim=", watch._anim.current_animation if watch._anim else "", " sn=", watch._stuck_n, " ut=", snappedf(watch._unstick_t,0.1), " st=", snappedf(watch._stuck_t,0.1))
	if t > float(OS.get_environment("W") if OS.get_environment("W") != "" else "60"):
		print("END wave=", g.wave, " alive=", g.get_tree().get_nodes_in_group("enemies").size())
		return true
	return false

func _near(p: Vector3) -> String:
	var B = load("res://scripts/td/blockers.gd")
	var out := ""
	for b in B.LIST:
		if b.c.distance_to(Vector2(p.x, p.z)) < 4.0:
			out += "[c=%s h=%s] " % [b.c.snapped(Vector2(0.1,0.1)), b.half.snapped(Vector2(0.1,0.1))]
	return out

func _mates(g, e) -> String:
	var out := ""
	for o in g.get_tree().get_nodes_in_group("enemies"):
		if o != e and is_instance_valid(o) and o.global_position.distance_to(e.global_position) < 2.5:
			out += "[%s %s hp%d gate=%s knock=%s z+%.1f] " % [o.kind, o.global_position.snapped(Vector3(0.1,0.1,0.1)), int(o.hp), o.get("_at_gate"), snappedf(o.get("_knock_t"),0.1), o.global_position.z - e.global_position.z]
	return out
