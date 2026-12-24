# blob_shadow.gd — ИЗМЕНЕНО 24.12.2026, 00:20 (новый файл): «ПЯТНО-ТЕНЬ» под предметом.
#
# Никита: «добавь тени, где можно, не нагружая телефон».
# Настоящая тень от солнца стоит дорого: каждый предмет, который её отбрасывает, видеокарта рисует
# ДВАЖДЫ — сначала в «карту теней» (вид со стороны солнца), потом на экран. Для толпы зомби это
# десятки лишних отрисовок каждый кадр.
# Пятно-тень — это просто плоский тёмный круг на земле под предметом (мягкий по краям).
# Рисуется один раз, почти бесплатно, работает даже на «Низкой» графике, где настоящих теней нет.
# С камеры сверху его не отличить от тени — так делают почти все мобильные игры.
#
# Использование: add_child(BlobShadow.make(Vector2(ширина, длина), прозрачность))
extends RefCounted

static var _tex: Texture2D = null
static var _mats := {}            # прозрачность → материал (один материал на всех — меньше переключений)


# Текстура: радиальный градиент — чёрный в центре, прозрачный по краю. Рисуется в коде, файл не нужен.
static func _texture() -> Texture2D:
	if _tex == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(0, 0, 0, 1))
		grad.set_color(1, Color(0, 0, 0, 0))
		grad.add_point(0.45, Color(0, 0, 0, 0.75))   # плотная середина, мягкий край
		var t := GradientTexture2D.new()
		t.gradient = grad
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		_tex = t
	return _tex


static func _material(alpha: float) -> StandardMaterial3D:
	var key := snappedf(alpha, 0.05)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # свет на пятно не действует — оно просто темнит
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = _texture()
		m.albedo_color = Color(1, 1, 1, key)
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED  # не закрывает то, что над ним
		m.render_priority = -1                                  # рисуется раньше остальных прозрачных
		_mats[key] = m
	return _mats[key]


# size — размер пятна по X и Z (метры), alpha — насколько тёмное (0.3–0.6).
static func make(size: Vector2, alpha: float = 0.5) -> MeshInstance3D:
	var quad := PlaneMesh.new()          # PlaneMesh лежит горизонтально (в отличие от QuadMesh)
	quad.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _material(alpha)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.03                 # чуть над землёй, иначе мерцает (z-fighting)
	return mi
