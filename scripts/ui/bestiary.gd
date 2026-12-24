# bestiary.gd — ИЗМЕНЕНО 25.12.2026, 02:40 (новый файл; Никита: «в лаборатории две вкладки: Исследования и Бестиарий;
#   про каждого нового монстра, которого мы видели, — урон, уязвимое место, сколько HP и вся информация»).
#
# БЕСТИАРИЙ: справочник по монстрам. Страница вида открывается, когда игрок впервые встретил его в бою
#   (game.gd → Profile.mark_seen). Невиданные — «???» и тёмный силуэт.
# Цифры НЕ вписаны руками, а берутся из тех же таблиц, что использует бой (enemy.gd → TYPES, game.gd → константы):
#   поменяем баланс — бестиарий сам покажет новые числа.
# build(width) — возвращает готовый список (VBoxContainer) для окна лаборатории.
extends RefCounted

const EnemyScript = preload("res://scripts/td/enemy.gd")
const UISkin = preload("res://scripts/ui/skin.gd")

const ORDER := ["goblin", "orc", "catapult", "cyclops", "trebuchet", "golem", "harpy"]
const BASE_HP := 27.0          # = game.gd ENEMY_BASE_HP (HP на 1-й волне)
const SPEED_MULT := 0.66       # = game.gd ENEMY_SPEED_MULT
const ICONS := {"goblin": "enemy_runner", "orc": "enemy_infected", "cyclops": "enemy_brute",
	"golem": "enemy_armored", "harpy": "enemy_flyer", "catapult": "enemy_spitter", "trebuchet": "enemy_bloater"}
const NAMES := {"goblin": "Runner", "orc": "Infected", "cyclops": "Brute", "golem": "Armored",
	"harpy": "Flyer", "catapult": "Spitter", "trebuchet": "Bloater"}
const ABOUT := {
	"goblin": "Fast and weak. Some run on all fours.",
	"orc": "The bulk of the horde. Some have no legs and crawl.",
	"cyclops": "Huge. Stops a few metres from the wall and throws chunks of concrete.",
	"golem": "Riot armour. Very tough and slow, hits the gate hard.",
	"harpy": "Flies over the field and drops bombs on the towers.",
	"catapult": "Spits acid at the towers from a distance.",
	"trebuchet": "Swollen with acid. Bursts when it dies.",
}
const WEAK := {
	"goblin": "Low HP — the machine gun mows them down.",
	"orc": "Flamethrower and shotgun at the wall.",
	"cyclops": "Stands still while throwing — an easy target for the cannon and the railgun.",
	"golem": "Only the railgun and the cannon pierce the armour; small bullets barely scratch it.",
	"harpy": "Only the flak cannon and the machine gun can reach it.",
	"catapult": "Low HP — kill it before it gets into spitting range.",
	"trebuchet": "Kill it far from the wall — the acid burst hurts everything nearby.",
}


static func build(width: float) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	var seen: Array = Profile.seen_enemies
	list.add_child(_label(_t("Monsters met: %d / %d") % [seen.size(), ORDER.size()], 20, Color(0.8, 0.78, 0.7), width))
	for kind in ORDER:
		list.add_child(_entry(kind, seen.has(kind), width))
	return list


# Одна страница: слева портрет 84 px, справа — имя, строка цифр, описание и уязвимость.
static func _entry(kind: String, known: bool, width: float) -> Control:
	var box := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.08, 0.07, 0.06, 0.9)
	st.border_color = Color(0.45, 0.38, 0.25)
	st.set_border_width_all(2)
	st.set_corner_radius_all(8)
	st.content_margin_left = 10
	st.content_margin_right = 10
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	box.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var pic := UISkin.icon(ICONS[kind], 84)
	if not known:
		pic.modulate = Color(0, 0, 0, 0.85)                 # силуэт
	row.add_child(pic)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var text_w := width - 84 - 50
	if not known:
		col.add_child(_label("???", 24, Color(0.6, 0.58, 0.52), text_w))
		col.add_child(_label(_t("Not met yet. Meet it in battle to study it."), 15, Color(0.55, 0.52, 0.48), text_w))
		return box
	var t: Dictionary = EnemyScript.TYPES[kind]
	col.add_child(_label(_t(NAMES[kind]), 24, Color(1.0, 0.85, 0.45), text_w))
	var parts := [_t("HP %d") % roundi(BASE_HP * t.hp), _t("Hit %d") % roundi(t.damage),
		_t("every %.1f s") % t.attack, _t("Speed %.1f m/s") % (t.speed * SPEED_MULT)]
	if t.flying:
		parts.append(_t("flies"))
	col.add_child(_label(" · ".join(parts), 15, Color(1.0, 0.75, 0.5), text_w))
	col.add_child(_label(_t(ABOUT[kind]), 15, Color(0.85, 0.82, 0.75), text_w))
	col.add_child(_label(_t("Weak spot:") + " " + _t(WEAK[kind]), 15, Color(0.6, 0.95, 0.6), text_w))
	return box


static func _label(text: String, size: int, color: Color, width: float) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	return l


static func _t(s: String) -> String:
	return TranslationServer.translate(s)   # перевод (static-функции не могут звать tr() объекта)
