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

# ИЗМЕНЕНО 25.12, 19:30 (задание 4, часть F): «фото из досье» от ChatGPT — assets/ui/bestiary/dossier_*.png
const PHOTOS := {"goblin": "runner", "orc": "infected", "cyclops": "brute", "golem": "armored",
	"harpy": "flyer", "catapult": "spitter", "trebuchet": "bloater"}
const PHOTO := 128.0           # сторона фото на странице, px
const INK := Color(0.24, 0.15, 0.08)      # цвет «чернил» на старой бумаге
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
	"golem": "Heavy body armour. Very tough and slow, hits the gate hard.",   # ИЗМЕНЕНО 28.12.2026: без «спецназа» — просто тяжёлая броня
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
	list.add_child(_label(_t("Monsters met: %d / %d") % [seen.size(), ORDER.size()], 20, Color(1.0, 0.85, 0.45), width))
	for kind in ORDER:
		list.add_child(_entry(kind, seen.has(kind), width))
	return list


# ОДНА СТРАНИЦА ДОСЬЕ. ИЗМЕНЕНО 25.12, 19:30: лист старой бумаги (arc_panel_light), слева фото монстра,
#   справа имя и 4 характеристики значками, ниже во всю ширину — описание и уязвимость (текст крупнее, чем был).
#   Монстра ещё не встречали — фото-силуэт с вопросом и «???».
static func _entry(kind: String, known: bool, width: float) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UISkin.box("arcade/arc_panel_light", Vector4(36, 34, 36, 34)))
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	box.add_child(page)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	page.add_child(row)
	row.add_child(UISkin.icon("../bestiary/" + ("dossier_" + PHOTOS[kind] if known else "unknown"), PHOTO))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	var full_w := width - 90.0                       # ширина текста под фото
	var side_w := full_w - PHOTO - 16.0              # ширина текста справа от фото
	if not known:
		col.add_child(_label("???", 28, INK, side_w))
		col.add_child(_label(_t("Not met yet. Meet it in battle to study it."), 18, INK.lightened(0.2), side_w))
		return box
	var t: Dictionary = EnemyScript.TYPES[kind]
	col.add_child(_label(_t(NAMES[kind]), 28, Color(0.6, 0.1, 0.06), side_w))
	var stats := GridContainer.new()                 # значки в 2 столбца
	stats.columns = 2
	stats.add_theme_constant_override("h_separation", 18)
	stats.add_theme_constant_override("v_separation", 4)
	col.add_child(stats)
	stats.add_child(_stat("hp", str(roundi(BASE_HP * t.hp))))
	stats.add_child(_stat("damage", ("%.1f" % t.damage).trim_suffix(".0")))   # ИЗМЕНЕНО 25.12, 20:30: «3.5» и «12», а не «4» и «12.0»
	stats.add_child(_stat("speed", _t("%.1f m/s") % (t.speed * SPEED_MULT)))
	stats.add_child(_stat("attack_rate", _t("%.1f s") % t.attack))
	var about := _t(ABOUT[kind])
	if t.flying:
		about = _t("Flies.") + " " + about
	page.add_child(_label(about, 18, INK, full_w))
	var weak := HBoxContainer.new()
	weak.add_theme_constant_override("separation", 10)
	weak.add_child(UISkin.icon("../bestiary/stat_weak", 36))
	weak.add_child(_label(_t(WEAK[kind]), 18, Color(0.12, 0.36, 0.1), full_w - 46.0))
	page.add_child(weak)
	return box


# ХАРАКТЕРИСТИКА: значок (сердце, кулак, нога, часы) и число. Значок понятен без перевода.
static func _stat(icon_name: String, value: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.add_child(UISkin.icon("../bestiary/stat_" + icon_name, 34))
	var l := _label(value, 22, INK, 0.0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(l)
	return h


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
