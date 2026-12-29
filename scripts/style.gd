# style.gd — ИЗМЕНЕНО 28.12.2026, 00:55 (новый файл). Никита: «игрушечный стиль не получается — возвращаемся на
#   реалистичный; игрушечный оставить выключенным переключателем».
# ОДИН ФЛАГ на всю игру. false — реалистичный вид (модели Mixamo, здания bld2, старые турели, бетонная стена,
#   реалистичные карты, старый интерфейс). true — игрушечный вид (модели из листов ChatGPT, tools/modelkit).
# Вся игровая логика (3 ресурса, патроны, события, ферма, ульты) от флага НЕ зависит — только внешний вид.
class_name Style
extends RefCounted

const TOY := false

# ИЗМЕНЕНО 28.12.2026, 17:40 (Никита: «пока идёт тест — зомби и люди кубами с надписью, что там будет в конце»).
#   true — вместо моделей зомби, людей базы и героев вылазки ставятся КУБЫ с подписью (кто это будет).
#   Логика (ходьба, удары, стрельба, смерть) — та же. Модели не удалены: false — всё вернётся.
#   Скелетов у кубов нет → процессору легко; заодно проверяем игру «на чистом поле».
# ИЗМЕНЕНО 29.12.2026, 16:45 (Никита: «модели игрока и зомби уже есть — не надо кубов; в бою, в вылазках и на базе
#   люди — модели, всё связано воедино»): кубов больше нет нигде.
const PLACEHOLDER := false
# ИЗМЕНЕНО 28.12.2026, 21:15 (Никита: «включи нормальное отображение мобов в бою»): у боя свой переключатель.
#   false — зомби в бою снова настоящие модели; вылазка, люди базы и герои пока кубами (PLACEHOLDER).
const PLACEHOLDER_BATTLE := false


# Куб-заглушка ростом h (м), шириной w, цвет col, подпись text над головой.
#   Подпись — Label3D: всегда повёрнута к камере (billboard) и видна сквозь стены (no_depth_test).
static func cube(h: float, w: float, col: Color, text: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Cube"
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(w, h, w * 0.7)
	mi.mesh = box
	mi.position.y = h * 0.5
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	mi.material_override = m
	mi.name = "Body"
	root.add_child(mi)
	var nose := MeshInstance3D.new()                # «нос» — показывает, куда кубик смотрит (перед = −Z)
	var nb := BoxMesh.new()
	nb.size = Vector3(w * 0.35, h * 0.12, w * 0.25)
	nose.mesh = nb
	nose.position = Vector3(0, h * 0.82, -w * 0.45)
	var nm := StandardMaterial3D.new()
	nm.albedo_color = col.darkened(0.5)
	nose.material_override = nm
	root.add_child(nose)
	var lab := Label3D.new()
	lab.text = text
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.no_depth_test = true
	lab.fixed_size = true
	lab.pixel_size = 0.0011
	lab.font_size = 34
	lab.outline_size = 10
	lab.modulate = Color(1, 1, 0.9)
	lab.position.y = h + 0.35
	root.add_child(lab)
	return root
