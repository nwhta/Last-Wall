# ИЗМЕНЕНО 29.12.2026 23:50 (новый файл): проверка перемычки и сохранения (своя папка сохранения — в песочнице)
extends SceneTree
func _initialize() -> void:
	var p = root.get_node("Profile")
	p.buildings = {"boiler": 3}
	for r in p.resources: p.resources[r] = 999999
	print("ТЕСТ view=", p.view_level("lab"), " настоящий=", p.building_level("lab"), " патроны бесплатно=", p.ammo_free())
	p.upgrade_building("lab")
	print("ТЕСТ после постройки: ", p.buildings.get("lab"), " (должно быть 1)")
	p.global_level = 7; p._save(); p.global_level = 8; p._save()
	var f := FileAccess.open(p.SAVE_PATH, FileAccess.WRITE); f.store_string("[profile\nмусор"); f.close()   # портим основной файл
	p.global_level = 1; p.buildings = {}
	p._load()
	print("ТЕСТ испорченный файл → из запасного: уровень ", p.global_level, " (7), лаборатория ", p.buildings.get("lab"))
	p._save(); p.global_level = 1; p._load()
	print("ТЕСТ снова записали: уровень ", p.global_level, " запасной цел=", p._readable(p.SAVE_PATH + ".bak"))
	quit()
