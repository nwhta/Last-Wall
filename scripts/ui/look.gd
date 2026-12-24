# ИЗМЕНЕНО 24.12, 18:00 (новый файл; Никита: «как будто туманка на игре, всё пластиковое — добавь тени, шейдеры»).
# ОБЩАЯ «КАРТИНКА» ИГРЫ: одна функция настраивает Environment одинаково для боя, базы и меню.
#
# Почему было «мутно» — три причины:
#   1) Туман ЭКСПОНЕНЦИАЛЬНЫЙ: он начинается прямо у камеры, поэтому даже близкие стены и зомби
#      покрыты серой дымкой. Делаем туман ПО ГЛУБИНЕ: до fog_begin метров — ноль тумана,
#      дальше плавно густеет до fog_end. Близкое — чистое и контрастное, а край карты всё так же тонет.
#   2) Заливающий свет (ambient) был почти такой же яркий, как солнце → тени почти не отличались
#      от освещённых мест — объём пропадал, всё «пластиковое». Теперь заливка слабее, солнце сильнее.
#   3) Тонмаппер Filmic «сплющивает» яркость. AgX (новый в Godot 4.4+) держит цвета и яркие места
#      естественнее; сверху — немного контраста и насыщенности (adjustments: это одна формула
#      в том же проходе, на телефоне почти бесплатно).
class_name Look
extends RefCounted


# apply(env, fog_begin, fog_end, fog_max, contrast, saturation, exposure)
#   fog_begin/fog_end — с какого и до какого расстояния (м) туман растёт от 0 до fog_max;
#   fog_max — 1.0 = вдали ПОЛНОСТЬЮ цвет тумана (прячет край земли), 0.6 — лёгкая дымка.
static func apply(env: Environment, fog_begin: float, fog_end: float, fog_max: float = 1.0,
		contrast: float = 1.12, saturation: float = 1.15, exposure: float = 1.0) -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = exposure
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = fog_begin
	env.fog_depth_end = fog_end
	env.fog_depth_curve = 1.6          # >1: сначала туман растёт медленно, ближе к концу — быстрее
	env.fog_density = fog_max          # в режиме «по глубине» это максимальная плотность
	env.adjustment_enabled = true
	env.adjustment_contrast = contrast
	env.adjustment_saturation = saturation
	env.adjustment_brightness = 1.0


# ИЗМЕНЕНО 24.12, 19:10: КАРТЫ НОРМАЛЕЙ («рельеф») для всех текстур.
# Карта нормалей — вторая картинка рядом с цветной (tex_concrete.png → tex_concrete_n.png): в каждом
#   пикселе записано, куда «смотрит» поверхность. Свет считается по ней, поэтому плоская стена
#   выглядит как настоящие кирпичи со щелями, бетон — шершавым, а не гладким пластиком.
#   Сами карты сгенерированы из цветных картинок скриптом blender_scripts/make_normals.py.
# Как подключаем: один проход по всей сцене после постройки. У каждого материала с текстурой
#   смотрим, есть ли рядом файл «_n.png»; если есть — включаем normal_enabled. Материалы общие
#   (кэш), поэтому каждый обрабатываем один раз (словарь seen).
static var _normal_cache := {}

static func add_normals(root: Node, strength: float = 0.9) -> int:
	var seen := {}
	var count := 0
	for mi in root.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array = []
		var g := mi as GeometryInstance3D
		if g.material_override:
			mats.append(g.material_override)
		if g is MeshInstance3D:
			var m3 := g as MeshInstance3D
			for i in m3.get_surface_override_material_count():
				if m3.get_surface_override_material(i):
					mats.append(m3.get_surface_override_material(i))
			if m3.mesh:
				for i in m3.mesh.get_surface_count():
					if m3.mesh.surface_get_material(i):
						mats.append(m3.mesh.surface_get_material(i))
		for m in mats:
			if seen.has(m) or not (m is StandardMaterial3D):
				continue
			seen[m] = true
			if _attach_normal(m as StandardMaterial3D, strength):
				count += 1
	return count


static func _attach_normal(m: StandardMaterial3D, strength: float) -> bool:
	if m.normal_enabled or m.albedo_texture == null:
		return false
	if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return false
	var path := m.albedo_texture.resource_path
	if not path.ends_with(".png"):
		return false
	var npath := path.get_basename() + "_n.png"
	if not _normal_cache.has(npath):
		_normal_cache[npath] = load(npath) if ResourceLoader.exists(npath) else null
	var tex: Texture2D = _normal_cache[npath]
	if tex == null:
		return false
	m.normal_enabled = true
	m.normal_texture = tex
	m.normal_scale = strength
	return true
