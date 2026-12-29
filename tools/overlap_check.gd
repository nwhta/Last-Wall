# ИЗМЕНЕНО 29.12.2026, 18:45 (новый файл; Никита: «перепроверь, чтобы ничего не сталкивалось, не залезало друг на друга»).
# ПРОВЕРКА НАЛОЖЕНИЙ НА БАЗЕ. Строим все здания (уровень LVL, по умолчанию 3 — самые крупные), потом для каждого
#   считаем «коробку» на плане (AABB по x и z) из всех его сеток и проверяем:
#     1) здания между собой — коробки не пересекаются (запас GAP м);
#     2) здание и стена — все 4 угла коробки внутри стены, не ближе 0.8 м к ней;
#     3) ящики и прочее «добро» во дворе (castle_outpost) не стоят внутри зданий.
# Печатает «OVERLAP …» на каждое нарушение и итог «OVERLAPS: N».
extends SceneTree
var t := 0.0
var done := 0
const GAP := 0.0

func _initialize() -> void:
	var p = root.get_node("Profile")
	p.castle_unlocked = true
	var lvl := int(OS.get_environment("LVL")) if OS.get_environment("LVL") != "" else 3
	for id in p.BUILDINGS:
		p.buildings[id] = lvl
	change_scene_to_file("res://scenes/hub.tscn")


func _process(d: float) -> bool:
	t += d
	if done == 0 and t > 2.0:
		done = 1
		current_scene.show_tab("castle")
	if done == 1 and t > 8.0:
		# после загрузки база склеена в общие сетки (mesh_merge) — у зданий своих сеток нет.
		#   Перестраиваем каждое здание заново (без анимации): тогда у узла снова свои сетки.
		done = 2
		var c = current_scene._castle
		for id in c._building_nodes.keys():
			if id != "pad":
				c.refresh_building(id, false)
		c._refresh_pad()
		if root.get_node("Profile").trader_offer.is_empty():   # ИЗМЕНЕНО 30.12.2026: торговец приезжает случайно — в проверке он есть ВСЕГДА
			root.get_node("Profile").trader_offer = {"test": true}
			root.get_node("Profile").trader_leave = Time.get_unix_time_from_system() + 9999.0
		c.refresh_trader()
		c._build_hq()
	if done == 2 and t > 9.5:
		_check(current_scene._castle)
		return true
	return false


# коробка узла на плане: Rect2(x, z, ширина, глубина) по всем сеткам, кроме теней, ореолов и эффектов
func _plan_box(n: Node3D) -> Rect2:
	var r := Rect2()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		if m.get_parent().get_script() != null and m.get_parent().get("kind") != null:
			continue                                  # огоньки, молнии, искры (bld_fx.gd)
		var nm := String(m.name).to_lower()
		if "shadow" in nm or m.mesh is QuadMesh or m.mesh is PlaneMesh:
			continue                                  # тень-клякса, ореол, пятно света — не предметы
		var b: AABB = m.global_transform * m.get_aabb()
		if b.size.y < 0.05:
			continue                                  # плоское — плита/дорожка
		var rect := Rect2(b.position.x, b.position.z, b.size.x, b.size.z)
		r = rect if first else r.merge(rect)
		first = false
	return r


func _check(c) -> void:
	var boxes := {}
	for id in c._building_nodes:
		var n = c._building_nodes[id]
		if is_instance_valid(n):
			boxes[id] = _plan_box(n)
	if c._hq_node and is_instance_valid(c._hq_node):
		boxes["hq"] = _plan_box(c._hq_node)
	if c.get("_trader_node") and is_instance_valid(c._trader_node):
		boxes["trader"] = _plan_box(c._trader_node)
	var bad := 0
	var ids := boxes.keys()
	for id in ids:
		print("box ", id, " ", boxes[id])
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Rect2 = boxes[ids[i]].grow(GAP)
			var b: Rect2 = boxes[ids[j]]
			if a.intersects(b):
				var cut := a.intersection(b)
				print("OVERLAP building ", ids[i], " x ", ids[j], " area ", snappedf(cut.get_area(), 0.01), " m2")
				bad += 1
	# стена: угол коробки дальше от центра, чем стена минус 0.8 м — залез на стену
	for id in ids:
		var r: Rect2 = boxes[id]
		for corner in [r.position, r.position + Vector2(r.size.x, 0), r.position + Vector2(0, r.size.y), r.end]:
			var v := Vector2(corner.x - c.CENTER.x, corner.y - c.CENTER.z)
			var ang := atan2(v.y, v.x)
			if v.length() > c.wall_r(ang) - 0.8:
				print("OVERLAP wall ", id, " corner ", corner, " dist ", snappedf(v.length(), 0.1), " wall ", snappedf(c.wall_r(ang), 0.1))
				bad += 1
				break
	# добро во дворе: ящики, бочки (прямые дети аванпоста с сетками) — не внутри зданий
	if c._outpost:
		for n in c._outpost.get_children():
			if not (n is Node3D) or not String(n.name).to_lower().contains("supply"):
				continue
			var r := _plan_box(n)
			for id in ids:
				if r.size.x > 0 and r.intersects(boxes[id]):
					print("OVERLAP supply ", n.name, " in ", id)
					bad += 1
	# движущиеся части: круг, который они «заметают» при повороте/езде, — не задевает чужие здания и стену
	for id in c._building_nodes:
		var n = c._building_nodes[id]
		if not is_instance_valid(n):
			continue
		for part in n.find_children("head", "MeshInstance3D", true, false):
			if part.get_script() == null:
				continue
			var b: AABB = part.global_transform * part.get_aabb()
			var piv := Vector2(part.global_position.x, part.global_position.z)
			print("part ", id, " ", part.mode)
			var rad := 0.0
			for k in 8:
				var cr := b.get_endpoint(k)
				rad = maxf(rad, Vector2(cr.x, cr.z).distance_to(piv))
			if part.mode == "slide":
				rad += part.amp
			var v := piv - Vector2(c.CENTER.x, c.CENTER.z)
			if v.length() + rad > c.wall_r(atan2(v.y, v.x)) - 0.3:
				print("OVERLAP sweep-wall ", id, " r ", snappedf(rad, 0.1))
				bad += 1
			for other in ids:
				if other == id:
					continue
				var r: Rect2 = boxes[other]
				var q := Vector2(clampf(piv.x, r.position.x, r.end.x), clampf(piv.y, r.position.y, r.end.y))
				if q.distance_to(piv) < rad:
					print("OVERLAP sweep ", id, " hits ", other, " r ", snappedf(rad, 0.1))
					bad += 1
	print("OVERLAPS: ", bad)
