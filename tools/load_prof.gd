# ИЗМЕНЕНО 29.12.2026 (новый файл): самые длинные кадры на экране загрузки — по этапам Curtain (что «замораживает» анимацию)
extends SceneTree
var last := 0
var worst := {}      # этап → [макс. кадр мс, число кадров > 100 мс]
var t := 0.0
var started := false
var target := ""
func _initialize() -> void:
	target = OS.get_environment("TARGET")
func _process(d: float) -> bool:
	t += d
	var C = root.get_node("Curtain")
	if not started and t > 0.5:
		started = true
		C.go(target)
		last = Time.get_ticks_usec()
		return false
	if started:
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		var st: String = C.stage
		if not worst.has(st): worst[st] = [0.0, 0]
		worst[st][0] = maxf(worst[st][0], ms)
		if ms > 100.0: worst[st][1] += 1
		if not C.busy and t > 3.0:
			var h = current_scene
			if h and h.get("_castle"): print("CASTLE built=", h._castle.is_built, " nodes=", h._castle.get_child_count())
			for k in worst: print("STAGE '", k, "' max=", int(worst[k][0]), "ms long=", worst[k][1])
			return true
	return t > 120.0
