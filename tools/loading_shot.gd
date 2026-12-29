# ИЗМЕНЕНО 29.12.2026 (новый файл): снимки экрана загрузки (идущий набросок)
extends SceneTree
var t := 0.0
var n := 0
var go := false
func _process(d: float) -> bool:
	t += d
	if not go and t > 0.3:
		go = true
		root.get_node("Curtain").go("res://scenes/main.tscn")
		t = 0.3
	if go and n < 3 and t > 0.8 + n * 0.12:
		root.get_texture().get_image().save_png("/tmp/wht/load_%d.png" % n)
		n += 1
	return n >= 3
