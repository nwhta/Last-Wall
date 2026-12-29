# Выгрузка данных игры по-русски в JSON (для Cards.md, Heroes.md, Enemies.md, Items.md)
extends SceneTree
func _initialize() -> void:
	TranslationServer.set_locale("ru")
	var out := {}
	var Cards = load("res://scripts/td/cards.gd")
	var cards := []
	for id in Cards.CARDS:
		var c: Dictionary = Cards.CARDS[id]
		cards.append({"id": id, "name": tr(c.name), "target": c.target, "rarity": c.rarity, "stack": c.get("stack", false), "desc": tr(c.desc), "why": tr(c.get("why", ""))})
	out.cards = cards
	var Skills = load("res://scripts/raid/raid_skills.gd")
	var raid_scr = load("res://scripts/raid/raid.gd")
	var sk := []
	for id in Skills.LIST:
		sk.append({"id": id, "name": tr("SK_" + id.to_upper()), "text": tr("SK_%s_T" % id.to_upper()).replace("{v}", str(Skills.LIST[id].v)), "max": Skills.LIST[id].max, "v": Skills.LIST[id].v})
	out.skills = sk
	var Surv = load("res://scripts/td/survivors.gd")
	var heroes := []
	for id in Surv.DATA:
		var h: Dictionary = Surv.DATA[id]
		heroes.append({"id": id, "name": tr(h.name), "rarity": h.rarity, "weapon": h.weapon, "damage": h.damage, "speed": h.speed, "ult": h.ult, "text": tr(h.text), "ult_text": tr(h.ult_text)})
	out.heroes = heroes
	var Best = load("res://scripts/ui/bestiary.gd")
	var en := []
	for id in Best.ORDER:
		en.append({"id": id, "name": tr(Best.NAMES[id]), "about": tr(Best.ABOUT[id]), "weak": tr(Best.WEAK[id])})
	out.enemies = en
	var Z = load("res://scripts/raid/raid_zombie.gd")
	var rz := []
	for id in Z.STATS:
		var s: Dictionary = Z.STATS[id]
		rz.append({"id": id, "name": tr("RZ_" + id.to_upper()), "hp": s.hp, "speed": s.speed, "dmg": s.dmg, "stage": s.get("stage", 0), "boss": s.get("boss", false)})
	out.raid_zombies = rz
	var P = load("res://scripts/ui/profile.gd")
	var res := {}
	for k in P.RES_NAMES:
		res[k] = tr(P.RES_NAMES[k])
	out.res = res
	var parts := {}
	for p in P.PARTS:
		parts[p] = tr("PART_" + p)
	out.parts = parts
	out.part_for = P.PART_FOR
	var b := {}
	for id in P.BUILDINGS:
		b[id] = tr(P.BUILDINGS[id].name)
	out.buildings = b
	var f := FileAccess.open("/tmp/wht/dump.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  "))
	quit()
