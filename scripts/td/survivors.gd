# survivors.gd — ИЗМЕНЕНО 26.12.2026, 00:30 (новый файл): ТАБЛИЦА ГЕРОЕВ (План 1, шесть выживших).
#
# Здесь только ЧИСЛА и названия, никаких действий. Зачем отдельно: одни и те же числа нужны трём местам —
#   вкладке «Выжившие» (показать), бою (survivor.gd — применить) и магазину (цена жетонов).
#   Если бы числа лежали в каждом месте свои, они бы разошлись, и игроку показывали бы неправду.
extends RefCounted

const MAX_LEVEL := 10
const GROWTH := 0.12                   # каждый уровень героя: +12 % к урону от урона 1-го уровня

# РЕДКОСТЬ: color — цвет подписи; unlock — сколько жетонов нужно, чтобы герой пришёл на базу;
#   weight — как часто жетоны выпадают (больше — чаще); price — цена 5 жетонов в магазине, крышки
const RARITY := {
	"common": {"name": "Common", "color": Color(0.75, 0.85, 0.95), "unlock": 10, "weight": 50, "price": 60},
	"rare": {"name": "Rare", "color": Color(0.4, 0.75, 1.0), "unlock": 20, "weight": 30, "price": 100},
	"epic": {"name": "Epic", "color": Color(0.85, 0.5, 1.0), "unlock": 30, "weight": 14, "price": 160},
	"legend": {"name": "Legendary", "color": Color(1.0, 0.75, 0.25), "unlock": 40, "weight": 6, "price": 240},
}

# damage — урон одного выстрела/мины/укуса на 1-м уровне; every — секунд между действиями; range — дальность, м;
# ult — урон суперудара на 1-м уровне (за одно попадание или в секунду); charge — секунд волны до полного заряда;
# height — рост на стене, м; extra — особое число героя: [ключ подписи, на 1-м уровне, прибавка за уровень]
# ЧИСЛА ПОДОБРАНЫ БОТОМ (по 30 боёв из 5 волн). С первыми числами один Сарж 1-го уровня снижал урон по стене
#   на 75 % — играть было незачем. Поэтому урон всех уменьшен примерно на 40 %, а суперудар копится на треть дольше.
# ИЗМЕНЕНО 26.12.2026, 15:00 (Никита: «каждого героя, сколько у нас героев, 6»): играть можно всеми. Числа — для вылазки: damage — урон одной пули (или укуса),
#   weapon — чем стреляет (raid_skills.gd → WEAPONS), speed — во сколько раз быстрее бежит, ult — урон суперудара за одно попадание.
#   Здоровье у всех одно: 10 сердец (hearts). Уровень героя поднимает только урон, иначе сердца потеряли бы смысл.
const HEARTS := 10
const DATA := {
	"sarge": {"name": "Sarge", "rarity": "common", "weapon": "rifle", "damage": 8.0, "speed": 1.0, "ult": 6.0, "ready": true,
		"height": 2.5, "text": "HERO_SARGE", "ult_text": "ULT_SARGE", "extra": []},
	"roxy": {"name": "Roxy", "rarity": "common", "weapon": "smg", "damage": 3.6, "speed": 1.05, "ult": 5.0, "ready": true,
		"height": 2.4, "text": "HERO_ROXY", "ult_text": "ULT_ROXY", "extra": []},
	"bigjoe": {"name": "Big Joe", "rarity": "rare", "weapon": "launcher", "damage": 9.0, "speed": 0.9, "ult": 60.0, "ready": true,
		"height": 2.8, "text": "HERO_BIGJOE", "ult_text": "ULT_BIGJOE", "extra": []},
	"doc": {"name": "Doc", "rarity": "rare", "weapon": "acid", "damage": 3.7, "speed": 1.0, "ult": 16.0, "ready": true,
		"height": 2.4, "text": "HERO_DOC", "ult_text": "ULT_DOC", "extra": []},
	"hawk": {"name": "Hawk", "rarity": "epic", "weapon": "sniper", "damage": 32.0, "speed": 1.0, "ult": 75.0, "ready": true,
		"height": 2.4, "text": "HERO_HAWK", "ult_text": "ULT_HAWK", "extra": []},
	"rex": {"name": "Rex", "rarity": "legend", "weapon": "bite", "damage": 26.0, "speed": 1.25, "ult": 20.0, "ready": true,
		"height": 1.7, "text": "HERO_REX", "ult_text": "ULT_REX", "extra": []},
}


# Во сколько раз герой сильнее себя же на 1-м уровне: ур. 1 → 1.0, ур. 5 → 1.48, ур. 10 → 2.08
static func power(level: int) -> float:
	return 1.0 + GROWTH * (maxi(level, 1) - 1)


static func damage(id: String, level: int) -> float:
	return DATA[id].damage * power(level)


static func ult_damage(id: String, level: int) -> float:
	return DATA[id].ult * power(level)


# Особое число героя (ремонт, замедление, крит…) на этом уровне
static func extra(id: String, level: int) -> float:
	var e: Array = DATA[id].extra
	return 0.0 if e.is_empty() else e[1] + e[2] * (maxi(level, 1) - 1)


# СЛУЧАЙНЫЙ ГЕРОЙ с учётом редкости: складываем веса всех, бросаем число от 0 до суммы и смотрим, на чей
#   отрезок оно попало. Чем больше вес — тем длиннее отрезок. Вес редкости делится на всех её героев.
#   min_rarity — «не хуже чем» (для редкого и эпического ящиков). rng — свой генератор (магазину нужен
#   одинаковый результат весь день); не передали — обычная случайность.
static func random_id(min_rarity: String = "common", rng: RandomNumberGenerator = null) -> String:
	var order: Array = RARITY.keys()
	var pool := {}
	var sum := 0.0
	for id in DATA:
		var r: String = DATA[id].rarity
		if order.find(r) < order.find(min_rarity):
			continue
		var same := DATA.values().filter(func(d): return d.rarity == r).size()
		pool[id] = float(RARITY[r].weight) / same
		sum += pool[id]
	var roll := (rng.randf() if rng else randf()) * sum
	for id in pool:
		roll -= pool[id]
		if roll <= 0.0:
			return id
	return pool.keys().back()
