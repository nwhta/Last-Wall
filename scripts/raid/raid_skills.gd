# raid_skills.gd — ИЗМЕНЕНО 26.12.2026, 15:00 (Никита): навыков 36; здоровье считаем в сердцах, поэтому шесть навыков пересчитаны; оружие больше не
#   выбирают — у каждого героя своё (WEAPONS ниже). Список словами — raid_skills.md.
# За каждый уровень игрок выбирает один навык из трёх. Действуют только до конца этой вылазки.
# Здесь — что есть, как называется и ЧИСЛА. Числа лежат в одном месте (v) и подставляются и в игру, и в описание,
#   поэтому карточка не может обещать одно, а делать другое.
extends RefCounted

# icon — картинка-замена, пока нет assets/ui/skills/<навык>.png (заказ ChatGPT: задание 7, часть G и задание 8, часть F). Турелей среди замен нет: Никита просил
# max — сколько раз можно взять; v — главное число навыка (для чего — см. текст SK_..._T и raid_hero.gd)
const LIST := {
	"damage":    {"icon": "bestiary/stat_damage", "max": 5, "v": 25},
	"rate":      {"icon": "bestiary/stat_attack_rate", "max": 5, "v": 20},
	"speed":     {"icon": "bestiary/stat_speed", "max": 3, "v": 12},
	"maxhp":    {"icon": "bestiary/stat_hp", "max": 3, "v": 2},
	"crit":      {"icon": "bestiary/stat_weak", "max": 4, "v": 12},
	"multishot": {"icon": "heroes/ult_sarge", "max": 2, "v": 1},
	"side":     {"icon": "heroes/ult_sarge", "max": 1, "v": 60},
	"pierce":    {"icon": "heroes/ult_hawk", "max": 2, "v": 1},
	"ricochet": {"icon": "arcade/arc_hit_spark", "max": 2, "v": 1},
	"fire":     {"icon": "arcade/arc_crit_burst", "max": 2, "v": 6},
	"grenade":   {"icon": "heroes/ult_bigjoe", "max": 2, "v": 14},
	"drone":     {"icon": "heroes/ult_roxy", "max": 2, "v": 70},
	"vampire":  {"icon": "bestiary/stat_hp", "max": 2, "v": 25},
	"ice":      {"icon": "bestiary/stat_speed", "max": 2, "v": 25},
	"shock":    {"icon": "arcade/arc_crit_burst", "max": 2, "v": 50},
	"shield":    {"icon": "icons/icon_wall_hp", "max": 2, "v": 14},
	"mine":      {"icon": "heroes/ult_bigjoe", "max": 2, "v": 5},
	"execute":   {"icon": "arcade/arc_skull_kill", "max": 2, "v": 50},
	"medkit":   {"icon": "icons/icon_repair", "max": 5, "v": 3},
	"push":     {"icon": "arcade/arc_combo_badge", "max": 2, "v": 1},
	"rage":     {"icon": "bestiary/stat_damage", "max": 1, "v": 50},
	"armor":    {"icon": "icons/icon_wall_hp", "max": 3, "v": 10},
	"magnet":    {"icon": "arcade/arc_xp_orb_big", "max": 2, "v": 25},
	"dash":      {"icon": "bestiary/stat_speed", "max": 1, "v": 60},
	"poison":    {"icon": "heroes/ult_doc", "max": 2, "v": 3},
	"burst":    {"icon": "heroes/ult_bigjoe", "max": 2, "v": 20},
	"luck":      {"icon": "arcade/arc_star_full", "max": 2, "v": 50},
	"second":   {"icon": "shop/boost_second", "max": 1, "v": 5},
	# новые (№ 29–36)
	"bandage":   {"icon": "icons/icon_repair", "max": 1, "v": 1},
	"transfusion": {"icon": "bestiary/stat_hp", "max": 1, "v": 5},
	"regen":     {"icon": "bestiary/stat_hp", "max": 2, "v": 40},
	"trail":     {"icon": "arcade/arc_crit_burst", "max": 2, "v": 9},
	"saw":       {"icon": "arcade/arc_hit_spark", "max": 2, "v": 90},
	"frost":     {"icon": "bestiary/stat_speed", "max": 2, "v": 40},
	"back":      {"icon": "heroes/ult_sarge", "max": 1, "v": 100},
	"decoy":     {"icon": "arcade/arc_skull_kill", "max": 1, "v": 15},
}

# ОРУЖИЕ ГЕРОЕВ (ИЗМЕНЕНО 26.12.2026, 15:00): у каждого своё, в вылазке не меняется. Урон одной пули — в survivors.gd (damage), он растёт с уровнем.
#   look — вид пули, every — секунд между выстрелами, n — пуль за выстрел, spread — разброс (рад), speed — м/с, life — секунд летит,
#   pierce — скольких пробивает. Сила у всех близкая, а стиль разный: вблизи опаснее, поэтому ближний бой сильнее.
const WEAPONS := {
	"rifle":    {"look": "rifle", "every": 0.22, "n": 1, "spread": 0.03, "speed": 21.0, "life": 0.62, "pierce": 0, "sound": "rifle"},      # Сарж: ровный огонь
	"smg":      {"look": "smg", "every": 0.12, "n": 1, "spread": 0.12, "speed": 20.0, "life": 0.45, "pierce": 0, "sound": "rifle"},         # Рокси: часто и слабо, помогает дрон
	"sniper":   {"look": "rail", "every": 0.95, "n": 1, "spread": 0.0, "speed": 38.0, "life": 0.42, "pierce": 3, "sound": "gauss"},         # Хоук: редко, далеко, насквозь
	"launcher": {"look": "rocket", "every": 1.0, "n": 1, "spread": 0.02, "speed": 14.0, "life": 0.9, "pierce": 0, "sound": "rocket"},       # Большой Джо: каждый выстрел взрывается
	"acid":     {"look": "acid", "every": 0.09, "n": 1, "spread": 0.18, "speed": 13.0, "life": 0.5, "pierce": 9, "sound": "acid"},         # Док: струя кислоты, недалеко
	# ИЗМЕНЕНО 27.12.2026, 15:30 (Никита: «Рекс пусть не кусается — его бьют, жизни уходят; лучше пушки по бокам»):
	#   у Рекса на спине «седло» с двумя пулемётиками, стреляют по очереди — левый, правый.
	"dog_guns": {"look": "smg", "every": 0.15, "n": 1, "spread": 0.06, "speed": 20.0, "life": 0.55, "pierce": 0, "sound": "rifle"},  # Рекс: спаренные пушки
	"bite":     {"look": "", "every": 0.48, "n": 1, "spread": 0.0, "speed": 5.0, "life": 0.36, "pierce": 0, "sound": "bite"},               # Рекс: кусает всех перед собой
}


# Три РАЗНЫХ случайных навыка из тех, что ещё не взяты до предела. taken — {навык: сколько раз взят}
static func offer(taken: Dictionary) -> Array:
	var pool: Array = LIST.keys().filter(func(id): return taken.get(id, 0) < LIST[id].max)
	pool.shuffle()
	return pool.slice(0, 3)


# Картинка: нарисованная ChatGPT, если уже есть, иначе замена
static func icon(id: String) -> String:
	var own := "skills/" + id
	if ResourceLoader.exists("res://assets/ui/%s.png" % own):
		return own
	return LIST[id].icon
