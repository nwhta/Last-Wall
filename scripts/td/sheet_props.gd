# sheet_props.gd — ИЗМЕНЕНО 27.12.2026, 19:10 (новый файл; ЗАДАНИЕ 10 ChatGPT — предметы карт в игрушечном стиле).
#
# Два способа поставить на карту предмет, нарисованный ChatGPT (лист видов: перед | бок | зад | верх):
#
#   1) КАРТИНКА-СПРАЙТ (sprite) — для круглых и «живых» вещей: ёлки, деревья, кусты, мелкие камни, бочки.
#      Камера в бою не двигается, поэтому достаточно ПЕРЕДНЕГО вида, всегда повёрнутого к камере (billboard).
#      Выглядит ровно как нарисовано, а рисуется одной командой — дешевле старых ёлок из 3–4 конусов.
#
#   2) КОРОБКА (box) — для вещей с углами, которые стоят под разными углами и мешают зомби: машины, автобус,
#      бетонные блоки, дома. Это тот же построитель, что у зданий базы (sheet_building.gd): 4 стены + крыша.
#
# Размер: листы предметов нарисованы БЕЗ общего масштаба, поэтому задаём нужную высоту (или длину) в метрах,
#   а картинка увеличивается/уменьшается ОДИНАКОВО по всем осям — пропорции рисунка не ломаются (не растягиваем!).
extends RefCounted

const SheetB = preload("res://scripts/castle/sheet_building.gd")
static var _sprite_mats := {}


# ИЗМЕНЕНО 27.12.2026, 23:45 (рекомендация 3, Никита утвердил): СКЛЕЙКА ОДИНАКОВЫХ НЕПОДВИЖНЫХ ПРЕДМЕТОВ.
#   Было: каждое дерево/куст/камень — свой узел, своя команда рисования (на карте их сотни → ~470 команд за кадр).
#   Стало: все ёлки карты — ОДИН MultiMeshInstance3D: видеокарта получает одну сетку и список положений
#   (instance) и рисует их за ОДНУ команду. Так же кусты, камни, сухие деревья.
#   Как устроено:
#     1) из модели листа берём её сетку (mesh) — один раз;
#     2) на каждый (родитель, лист) заводим MultiMesh с запасом мест (BATCH_CAP) и счётчиком visible_instance_count;
#     3) новое дерево = записали его положение/поворот/масштаб (Transform3D) в следующую ячейку и цвет-оттенок.
#   Оттенок (дальние ёлки темнее) — цвет экземпляра: материал умножает свой цвет на него (vertex_color_use_as_albedo).
#   Подвижные и разрушаемые вещи (бочки, торговец, ящик) так не склеиваем — им нужен свой узел.
const BATCH_CAP := 256
static var _batches := {}
static var _batch_mesh := {}


static func batch(parent: Node3D, sheet: String, pos: Vector3, height: float, shade: float = 1.0) -> void:
	if not SheetB.has_model(sheet):
		sprite(parent, sheet, pos, height, shade)
		return
	SheetB._load_dims()
	if not _batch_mesh.has(sheet):
		var scene: Node3D = load(SheetB.MODEL_DIR % sheet).instantiate()
		var src := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var mesh := src.mesh.duplicate() as Mesh
		var mat := mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		mat.vertex_color_use_as_albedo = true            # цвет экземпляра × текстура
		mesh.surface_set_material(0, mat)
		_batch_mesh[sheet] = [mesh, src.transform]
		scene.free()
	var key := "%d_%s" % [parent.get_instance_id(), sheet]
	var b = _batches.get(key)
	if b == null or not is_instance_valid(b) or b.multimesh.visible_instance_count >= BATCH_CAP:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _batch_mesh[sheet][0]
		mm.instance_count = BATCH_CAP
		mm.visible_instance_count = 0
		b = MultiMeshInstance3D.new()
		b.name = "Batch_" + sheet
		b.multimesh = mm
		if height < 2.5:
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # мелочь без настоящей тени
		parent.add_child(b)
		_batches[key] = b
	var real_h: float = float(SheetB._dims[sheet].h[0]) if SheetB._dims.has(sheet) else SheetB.model_size(sheet).y
	var k := height / maxf(real_h, 0.01)
	var t: Transform3D = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * k), pos) * (_batch_mesh[sheet][1] as Transform3D)
	var i: int = b.multimesh.visible_instance_count
	b.multimesh.set_instance_transform(i, b.global_transform.affine_inverse() * t if b.is_inside_tree() else t)
	b.multimesh.set_instance_color(i, Color(shade, shade, shade))
	b.multimesh.visible_instance_count = i + 1
	b.multimesh.custom_aabb = AABB()                       # пересчитать границы (для отсечения камерой)


# Спрайт высотой height метров, низ стоит на земле в точке pos. shade < 1 — дальние вещи темнее (глубина).
# ИЗМЕНЕНО 27.12.2026, 23:20: есть 3D-модель листа — ставим МОДЕЛЬ высотой height, повёрнутую случайно
#   (вместо зеркала), с тем же оттенком. Картинка-спрайт — только запасной вариант.
static func sprite(parent: Node3D, sheet: String, pos: Vector3, height: float, shade: float = 1.0, flip: bool = false) -> Node3D:
	if SheetB.has_model(sheet):
		SheetB._load_dims()
		var m := SheetB.model(sheet, Color(shade, shade, shade) if shade < 0.99 else Color.WHITE)
		var real_h: float = float(SheetB._dims[sheet].h[0]) if SheetB._dims.has(sheet) else SheetB.model_size(sheet).y
		m.scale = Vector3.ONE * (height / maxf(real_h, 0.01))
		m.position = pos
		m.rotation.y = randf() * TAU if not flip else randf() * TAU + PI
		# ИЗМЕНЕНО 27.12.2026, 00:20 (Никита: «в бою всё тормозит»): мелочь ниже 2.5 м (кусты, камни, бочки) не
		#   отбрасывает настоящую тень — каждая тень это ЕЩЁ ОДНА отрисовка предмета (проход теней). Деревья — с тенью.
		if height < 2.5:
			for mi in m.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(m)
		return m
	SheetB._load_dims()
	var d: Dictionary = SheetB._dims[sheet]
	var r: Array = d.rects[0]                                   # передний вид в атласе (доли: x, y, ш, в)
	var aspect: float = float(d.w) / float(d.h[0])              # ширина : высота рисунка
	var q := QuadMesh.new()
	q.size = Vector2(height * aspect, height)
	q.center_offset = Vector3(0, height / 2.0, 0)               # точка опоры — низ картинки (стоит на земле)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _sprite_mat(sheet, r, shade, flip)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


# Плоскость одного вида листа (view: 0 перед, 1 бок, 2 зад, 3 верх) высотой height — для «живых картинок»
#   вроде Рекса, где вид меняется по направлению движения. Возвращает MeshInstance3D (ещё не добавлен в сцену).
static func view_quad(sheet: String, view: int, height: float, flip: bool = false) -> MeshInstance3D:
	SheetB._load_dims()
	var d: Dictionary = SheetB._dims[sheet]
	var r: Array = d.rects[view]
	var aspect: float = (float(r[2]) / float(r[3])) * _atlas_aspect(sheet)   # ширина : высота КУСКА в пикселях
	var q := QuadMesh.new()
	q.size = Vector2(height * aspect, height)
	q.center_offset = Vector3(0, height / 2.0, 0)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _sprite_mat(sheet + "#%d" % view, r, 0.82, flip)   # 0.82: под светом вылазки и «игрушечной» цветокоррекцией иначе пересвечен
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# Атлас не квадратный: доли по X и по Y — от разных размеров. Отношение ширины атласа к высоте.
static func _atlas_aspect(sheet: String) -> float:
	var tex: Texture2D = load("res://assets/models/sheets/%s.png" % sheet)
	return float(tex.get_width()) / float(tex.get_height())


# Материал спрайта: кусок атласа (uv1_offset/uv1_scale), картинка всегда смотрит ПРЯМО в камеру.
#   Почему не «только вокруг вертикали»: камера в бою смотрит сверху под ~48°, и стоячая картинка выглядела бы
#   сплющенной по высоте в 1.5 раза — а картинки у нас не растягиваются и не сплющиваются (правило Никиты).
#   Низ картинки остаётся на земле (точка опоры — низ), верх чуть наклонён к камере. Один материал на (лист, оттенок, зеркало).
static func _sprite_mat(sheet: String, r: Array, shade: float, flip: bool) -> StandardMaterial3D:
	var key := "%s_%.2f_%s" % [sheet, shade, flip]
	if _sprite_mats.has(key):
		return _sprite_mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/models/sheets/%s.png" % sheet.get_slice("#", 0))   # «#1» в имени — номер вида, файл тот же
	m.albedo_color = Color(shade, shade, shade)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 1.0
	m.metallic_specular = 0.1
	# квад рисует картинку целиком (UV 0…1) — сдвигаем и сжимаем UV на нужный кусок атласа; зеркало — минус по X
	m.uv1_scale = Vector3(-r[2] if flip else r[2], r[3], 1.0)
	m.uv1_offset = Vector3(r[0] + r[2] if flip else r[0], r[1], 0.0)
	_sprite_mats[key] = m
	return m


# Коробка: длина (по стороне «бок» листа) = length метров; возвращает узел и настоящие размеры (м) — для препятствия.
static func box(parent: Node3D, sheet: String, pos: Vector3, rot_y: float, length: float, tint: Color = Color.WHITE) -> Dictionary:
	SheetB._load_dims()
	var d: Dictionary = SheetB._dims[sheet]
	var k: float = length / float(d.d)                          # один множитель на все оси
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)
	var mi := SheetB.make(sheet, tint)
	mi.scale = Vector3.ONE * k
	root.add_child(mi)
	return {"node": root, "w": float(d.w) * k, "d": length, "h": float(d.h[0]) * k, "body": float(d.body) * k}
