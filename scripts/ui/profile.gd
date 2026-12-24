# profile.gd — ИЗМЕНЕНО (18.12.2026, 20:44, новый файл): ПРОФИЛЬ ИГРОКА (между забегами).
#
# Это AUTOLOAD (как Settings): живёт всё время, доступен везде как Profile.
# Хранит то, что НЕ сбрасывается после забега:
#   - глобальный уровень и опыт (за забеги);
#   - ресурсы: монеты, дерево, металл, пар;
#   - здания замка и их уровни;
#   - открыт ли замок (на глобальном уровне 3);
#   - рекорды для вкладки «Рейтинг».
# Сохраняется в файл user://profile.cfg после каждого изменения.
#
# ЛОГИКА НАГРАД (finish_run):
#   опыт   = 10 за каждую отбитую волну + 50, если карта пройдена (все 10 волн)
#   ресурсы = монеты 8, дерево 4, металл 3 за волну (×1.5 за пройденную карту)
#
# ИЗМЕНЕНО (решение Никиты 18.12, 22:14): ПРОИЗВОДСТВО ЗАМКА ИДЁТ ПО НАСТОЯЩИМ ЧАСАМ, а не за забег.
#   Здание каждый час выпускает свой ресурс в СВОЙ СКЛАД — даже когда игра закрыта.
#   Склад вмещает максимум 24 часа работы (STORAGE_HOURS). Полный склад — здание стоит.
#   Игрок заходит в замок и СОБИРАЕТ: нажать на здание → «Собрать», или «Собрать всё».
#   Как считается «пока игра закрыта»: мы помним время последнего подсчёта (last_tick, в секундах
#   с 1970 года — unix time). При следующем подсчёте: прошло = сейчас − last_tick → добавляем
#   ставка × прошло / 3600. Склад и last_tick сохраняются ВМЕСТЕ — поэтому всё сходится.
extends Node

const SAVE_PATH := "user://profile.cfg"
const CASTLE_LEVEL := 1                    # на каком глобальном уровне открывается замок
# ИЗМЕНЕНО 24.12, 01:25 (Никита: «для испытаний база — сразу, не с 3-го уровня»). ВЕРНУТЬ 3 перед выпуском!
# ИЗМЕНЕНО (решение Никиты 21.12, 23:25): ПАР — больше НЕ ресурс-валюта, а ДАВЛЕНИЕ 0…100%
# (см. раздел «ДАВЛЕНИЕ ПАРА» ниже). Копятся и тратятся только монеты, дерево, металл.
# Ключ "steam" в словаре resources оставлен, чтобы старые сохранения читались без ошибок.
# ИЗМЕНЕНО 22.12, 08:20 (решение Никиты): ПАРА как ресурса больше нет. 4 основных ресурса:
# монеты, дерево, КАМЕНЬ (новый — делает Мастерская стен), металл.
const RESOURCES := ["gold", "wood", "stone", "metal"]
const MAX_BUILDING_LEVEL := 3                # ИЗМЕНЕНО 23.12, 23:40 (Никита: «пока 3 уровня»): было 5. Бонусы за уровень увеличены ×1.7, чтобы максимум остался прежним
const COST_GROWTH := 1.7                   # каждый следующий уровень здания дороже в 1.7 раза
const STORAGE_HOURS := 24.0                # ИЗМЕНЕНО: склад здания вмещает 24 часа работы
const RES_NAMES := {"gold": "Coins", "wood": "Wood", "stone": "Stone", "metal": "Metal", "steam": "Steam"}   # ИЗМЕНЕНО: ключи перевода

# ЗДАНИЯ ЗАМКА. cost — цена 1-го уровня; produce — ИЗМЕНЕНО: сколько выпускает В ЧАС (на 1 уровень);
# effect — бонус в бою (на 1 уровень). Имена/описания — ключи перевода.
const BUILDINGS := {
	# ИЗМЕНЕНО (23:54): котёл переехал в донжон — это «Королевский замок» (id прежний: сохранения не ломаются)
	# ИЗМЕНЕНО (23:25): котлы замка не «копят пар на складе», а держат ДАВЛЕНИЕ во всей сети труб
	"boiler": {"name": "Royal Keep", "desc": "Home of the king and heart of the castle.",   # ИЗМЕНЕНО 08:20: без пара
		"cost": {"wood": 30, "metal": 20}, "produce": {}},
	"sawmill": {"name": "Sawmill", "desc": "Cuts wood every hour.",
		"cost": {"gold": 50, "metal": 10}, "produce": {"wood": 20}},   # ИЗМЕНЕНО 23.12, 23:40: ×1.7 (уровней 3, не 5)
	"foundry": {"name": "Foundry", "desc": "Smelts metal every hour.",
		"cost": {"gold": 70, "wood": 35}, "produce": {"metal": 13}},   # ИЗМЕНЕНО 23.12, 23:40: ×1.7 (уровней 3, не 5)
	"market": {"name": "Market", "desc": "Trades and brings coins every hour.",
		"cost": {"gold": 30, "wood": 40}, "produce": {"gold": 33}},   # ИЗМЕНЕНО 23.12, 23:40: ×1.7 (уровней 3, не 5)
	"ammo": {"name": "Ammo Factory", "desc": "Better shells and bullets: +5% damage for all towers per level.",
		"cost": {"gold": 30, "wood": 20, "metal": 45}, "produce": {}},
	"workshop": {"name": "Wall Workshop", "desc": "Reinforces the wall: +100 wall HP per level.",
		"cost": {"gold": 20, "wood": 55, "metal": 30}, "produce": {}},
	# ИЗМЕНЕНО 22.12, 08:40 (решение Никиты): ЭЛЕКТРОСТАНЦИЯ вместо пара — катушки Теслы с молниями.
	# Электричество — не ресурс на складе, а МОЩНОСТЬ сети в % (как было давление пара).
	"power": {"name": "Power Plant", "desc": "Tesla coils make electricity for the whole city. More power — faster production and faster towers.",
		"cost": {"gold": 60, "wood": 20, "stone": 30, "metal": 40}, "produce": {}},
	# ИЗМЕНЕНО 22.12, 08:25 (решение Никиты): КАМЕНОЛОМНЯ — новое здание, делает камень каждый час
	"quarry": {"name": "Quarry", "desc": "Cuts stone every hour.",
		"cost": {"gold": 40, "wood": 30}, "produce": {"stone": 17}},   # ИЗМЕНЕНО 23.12, 23:40: ×1.7 (уровней 3, не 5)
	"lab": {"name": "Research Lab", "desc": "Studies the monsters: +10% battle XP per level.",
		"cost": {"gold": 100, "metal": 50}, "produce": {}},
	# ИЗМЕНЕНО 23.12, 23:40 (Никита утвердил таблицу зданий): 5 НОВЫХ ВОЕННЫХ ЗДАНИЙ аванпоста.
	# Бонусы считают функции ниже (radio_rerolls, hospital_heal, …), бой (game.gd) их читает.
	"radio": {"name": "Radio Tower", "desc": "Listens to the other survivors: +1 card reroll in battle per level.",
		"cost": {"gold": 60, "metal": 40, "stone": 20}, "produce": {}},
	"hospital": {"name": "Field Hospital", "desc": "After each wave the wall is repaired by 5% per level.",
		"cost": {"gold": 50, "wood": 30, "metal": 20}, "produce": {}},
	"armory": {"name": "Armory", "desc": "A random turret is already built at the start of battle (level 3: two).",
		"cost": {"gold": 90, "metal": 60, "stone": 40}, "produce": {}},
	"searchlight": {"name": "Searchlight Mast", "desc": "Lights the field: turrets shoot 5% farther per level.",
		"cost": {"gold": 40, "metal": 35, "stone": 25}, "produce": {}},
	"helipad": {"name": "Helipad", "desc": "Call an air strike once per battle: hits every zombie on the field.",
		"cost": {"gold": 120, "metal": 70, "stone": 60}, "produce": {}},
}

var global_level := 1
var global_xp := 0
var resources := {"gold": 0, "wood": 0, "stone": 0, "metal": 0, "steam": 0}
var buildings := {}                        # id → уровень (нет в словаре = не построено)
var castle_unlocked := false
var castle_reveal_pending := false         # показать анимацию открытия замка при входе в меню
var last_rewards := {}                     # награды последнего забега (для экрана итогов)
var stats := {"runs": 0, "maps_cleared": 0, "best_wave": 0, "total_waves": 0}
var storage := {}                          # ИЗМЕНЕНО: склады зданий: id → {ресурс: float} (дробное — копится плавно)
var last_tick := 0.0
var castle_seed := 0
# ИЗМЕНЕНО 24.12, 05:00 (Никита: «угроза — дополнительный бар, от неё зависит число волн в следующем бою»):
var threat := 30.0                         # угроза 0…100 %
var seen_enemies: Array = []                # ИЗМЕНЕНО 25.12, 02:35: БЕСТИАРИЙ — какие виды монстров игрок уже видел
var last_recon := 0.0                      # когда вертолёт последний раз летал на разведку (unix-время)
var nickname := ""                         # ИЗМЕНЕНО (23:49): имя игрока для профиля (пусто → «Командир»)                       # ИЗМЕНЕНО (22:26): «зерно» раскладки двора (дорожки, ларьки) — своё у игрока                       # ИЗМЕНЕНО: когда последний раз считали производство (unix-время, сек)


func _ready() -> void:
	_load()
	# ИЗМЕНЕНО 24.12, 01:25: и при самом первом запуске (сохранения ещё нет) — база открыта, если уровень позволяет
	if not castle_unlocked and global_level >= CASTLE_LEVEL:
		castle_unlocked = true
		castle_reveal_pending = true
	tick()   # ИЗМЕНЕНО: сразу добавить всё, что накопилось, пока игра была закрыта


# Сколько опыта нужно до следующего глобального уровня: 100, 200, 300…
func xp_to_next() -> int:
	return 100 * global_level


# ===============================================================
# КОНЕЦ ЗАБЕГА: считаем награды, добавляем, проверяем уровень и открытие замка.
# waves_cleared — сколько волн отбито; won — пройдена ли карта целиком.
# Возвращает словарь наград — его показывает экран итогов в бою.
# ===============================================================
func finish_run(waves_cleared: int, won: bool, kills: int = 0, wall_intact: bool = false) -> Dictionary:
	var threat_before := threat
	threat_after_battle(won, kills, wall_intact)   # ИЗМЕНЕНО 24.12, 05:00: угроза после боя
	# ИЗМЕНЕНО 24.12, 05:00: награда растёт с угрозой — бой при высокой угрозе выгоднее (до ×1.5)
	var bonus := (1.5 if won else 1.0) * (1.0 + threat_before / 200.0)
	var gained := {
		"xp": roundi((waves_cleared * 10 + (50 if won else 0)) * (1.0 + threat_before / 200.0)),
		"gold": roundi(waves_cleared * 8 * bonus),
		"wood": roundi(waves_cleared * 4 * bonus),
		"metal": roundi(waves_cleared * 3 * bonus),
		"stone": roundi(waves_cleared * 3 * bonus),   # ИЗМЕНЕНО 08:20
		"steam": 0,
	}
	# ИЗМЕНЕНО (22:14): здания больше НЕ платят за забег — они копят по часам (см. tick()).
	# Ключ "produced" оставлен пустым, чтобы экран итогов в game.gd не сломался.
	var produced := {"gold": 0, "wood": 0, "stone": 0, "metal": 0, "steam": 0}
	for res in RESOURCES:
		resources[res] += gained[res]
	# Опыт и уровни
	var levels_before := global_level
	global_xp += gained.xp
	while global_xp >= xp_to_next():
		global_xp -= xp_to_next()
		global_level += 1
	# Замок открывается ОДИН раз — с анимацией
	var just_unlocked := false
	if not castle_unlocked and global_level >= CASTLE_LEVEL:
		castle_unlocked = true
		castle_reveal_pending = true
		just_unlocked = true
	# Рекорды
	stats.runs += 1
	stats.total_waves += waves_cleared
	stats.best_wave = maxi(stats.best_wave, waves_cleared)
	if won:
		stats.maps_cleared += 1
	last_rewards = {"gained": gained, "produced": produced, "level_up": global_level > levels_before,
		"just_unlocked": just_unlocked, "won": won, "waves": waves_cleared}
	_save()
	return last_rewards


# ===============================================================
# ЗДАНИЯ
# ===============================================================
func building_level(id: String) -> int:
	return buildings.get(id, 0)


# Цена СЛЕДУЮЩЕГО уровня: цена 1-го уровня × 1.7^(текущий уровень)
func upgrade_cost(id: String) -> Dictionary:
	var level := building_level(id)
	var cost := {}
	for res in BUILDINGS[id].cost:
		cost[res] = roundi(BUILDINGS[id].cost[res] * pow(COST_GROWTH, level))
	return cost


func can_afford(cost: Dictionary) -> bool:
	for res in cost:
		if resources.get(res, 0) < cost[res]:
			return false
	return true


# Построить / улучшить. Возвращает true, если получилось.
func upgrade_building(id: String) -> bool:
	if building_level(id) >= MAX_BUILDING_LEVEL:
		return false
	var cost := upgrade_cost(id)
	if not can_afford(cost):
		return false
	for res in cost:
		resources[res] -= cost[res]
	tick()   # ИЗМЕНЕНО: досчитать по СТАРОМУ уровню до этой секунды, дальше пойдёт новая ставка
	buildings[id] = building_level(id) + 1
	_save()
	return true


# ===============================================================
# ИЗМЕНЕНО (22:14, новый раздел): ПРОИЗВОДСТВО ПО ЧАСАМ И СКЛАДЫ
# ===============================================================
# Сколько ресурса res здание id выпускает в час (с учётом уровня)
func rate_per_hour(id: String, res: String) -> float:
	return BUILDINGS[id].produce.get(res, 0) * building_level(id)


# Вместимость склада: 24 часа работы
func storage_cap(id: String, res: String) -> int:
	return roundi(rate_per_hour(id, res) * STORAGE_HOURS)


# Досчитать производство до «сейчас». Вызывается при запуске, раз в секунду в хабе,
# перед улучшением здания и при сборе. Безопасно звать сколько угодно раз.
func tick() -> void:
	var now := Time.get_unix_time_from_system()
	if last_tick <= 0.0:
		last_tick = now          # первый запуск — отсчёт с этой секунды
		return
	# clampf: если часы телефона перевели назад — прошло 0, а не минус
	var hours := clampf(now - last_tick, 0.0, STORAGE_HOURS * 3600.0) / 3600.0
	last_tick = now
	_threat_tick(hours, now)   # ИЗМЕНЕНО 24.12, 05:00: угроза растёт со временем
	if not castle_unlocked:
		return
	for id in buildings:
		for res in BUILDINGS[id].produce:
			var box: Dictionary = storage.get(id, {})
			# ИЗМЕНЕНО (23:25): без давления здания работают медленнее (× efficiency(): 0.25…1.0)
			var amount: float = box.get(res, 0.0) + rate_per_hour(id, res) * hours * efficiency()
			box[res] = minf(amount, storage_cap(id, res))   # склад не переполняется
			storage[id] = box


# Сколько ЦЕЛЫХ единиц лежит на складе здания: {ресурс: int}
func stored(id: String) -> Dictionary:
	var result := {}
	for res in storage.get(id, {}):
		result[res] = int(storage[id][res])   # int() отбрасывает дробь: 7.9 → 7
	return result


func is_storage_full(id: String) -> bool:
	for res in BUILDINGS[id].produce:
		if building_level(id) > 0 and storage.get(id, {}).get(res, 0.0) >= storage_cap(id, res):
			return true
	return false


# Забрать со склада всё целое (дробный остаток остаётся копиться). Возвращает собранное.
func collect(id: String) -> Dictionary:
	tick()
	var got := stored(id)
	for res in got:
		resources[res] += got[res]
		storage[id][res] -= got[res]
	_save()
	return got


# Собрать со ВСЕХ зданий. Возвращает сумму по ресурсам.
func collect_all() -> Dictionary:
	tick()
	var total := {}
	for id in storage.keys():
		var got := stored(id)
		for res in got:
			resources[res] += got[res]
			storage[id][res] -= got[res]
			total[res] = total.get(res, 0) + got[res]
	_save()
	return total


# Сколько всего лежит на всех складах (для кнопки «Собрать всё»)
func total_stored() -> int:
	var sum := 0
	for id in storage:
		for v in stored(id).values():
			sum += v
	return sum


# ИЗМЕНЕНО (22:26): зерно раскладки двора. Создаётся ОДИН раз (случайное) и сохраняется —
# дальше двор у этого игрока всегда такой же.
func get_castle_seed() -> int:
	if castle_seed == 0:
		castle_seed = randi_range(1, 2147483647)
		_save()
	return castle_seed


# ===============================================================
# ИЗМЕНЕНО (решение Никиты 21.12, 23:25): ДАВЛЕНИЕ ПАРА — «электричество» стимпанк-города.
#   Котлы Королевского замка ВЫРАБАТЫВАЮТ пар (supply), каждое здание его ПОТРЕБЛЯЕТ (demand),
#   плюс постоянная нагрузка — механика стен и города (BASE_LOAD).
#   Давление % = выработка / потребление × 100, но не больше 100 и не меньше 0.
#   Пример: котёл ур.1 даёт 50, Лесопилка ур.1 (6) + Литейная ур.1 (10) + город (20) = 36 → 100%.
#           Построил ещё лабораторию ур.2 (24) → 60 → 83%. Пора улучшать котёл!
#   Что даёт давление:
#     • здания производят × efficiency() (при 0% — четверть скорости, при 100% — полная);
#     • в бою: башни стреляют быстрее и стена чинится быстрее (до +10% при 100%).
#   Котёл не построен — давления нет вообще (0%).
# ===============================================================
const BASE_LOAD := 20.0                              # механика стен и улиц
# ИЗМЕНЕНО 08:40: то же самое теперь — ЭЛЕКТРИЧЕСТВО (имена steam_* оставлены, чтобы не ломать код):
# выработка — электростанция (power), потребление — здания, мощность % = выработка / потребление.
const STEAM_LOAD := {"sawmill": 6, "foundry": 10, "market": 4, "ammo": 10, "workshop": 8, "lab": 12, "quarry": 6}


func steam_supply() -> float:
	var level := building_level("power")   # ИЗМЕНЕНО 08:40: ток даёт электростанция
	return 0.0 if level == 0 else 30.0 + 20.0 * level   # ур.1 = 50, ур.5 = 130


func steam_demand() -> float:
	var sum := BASE_LOAD
	for id in STEAM_LOAD:
		sum += STEAM_LOAD[id] * building_level(id)
	return sum


func steam_pressure() -> float:
	# ИЗМЕНЕНО 08:40: это теперь МОЩНОСТЬ ЭЛЕКТРОСЕТИ в %
	return clampf(steam_supply() / steam_demand() * 100.0, 0.0, 100.0)


# Доля скорости производства: 0.25 при 0% давления → 1.0 при 100% (прямая линия между ними)
func efficiency() -> float:
	# ИЗМЕНЕНО 08:40: без тока здания работают вполсилы (50%), при 100% мощности — в полную силу
	return lerpf(0.5, 1.0, steam_pressure() / 100.0)


# Бонус в бою: +0.1% за каждый процент давления → до +10% скорострельности и скорости починки
func steam_battle_bonus() -> float:
	return steam_pressure() * 0.001   # ИЗМЕНЕНО 08:40: ток — до +10% скорострельности башен


# --- Бонусы замка в бою (их читает game.gd в начале забега) ---
func tower_damage_bonus() -> float:
	return 0.08 * building_level("ammo")       # ИЗМЕНЕНО 23.12, 23:40: 5% → 8% (уровней 3)


func wall_hp_bonus() -> float:
	return 170.0 * building_level("workshop")  # ИЗМЕНЕНО 23.12, 23:40: 100 → 170


func xp_bonus_mult() -> float:
	return 1.0 + 0.17 * building_level("lab")  # ИЗМЕНЕНО 23.12, 23:40: 10% → 17%


# ИЗМЕНЕНО 23.12, 23:40: БОНУСЫ НОВЫХ ЗДАНИЙ — каждая функция переводит уровень здания в число для боя
func radio_rerolls() -> int:                   # Радиовышка: +1 переброс карт за уровень
	return building_level("radio")


func hospital_heal() -> float:                 # Медпункт: доля HP стены, которая чинится после волны
	return 0.05 * building_level("hospital")


func armory_towers() -> int:                   # Склад вооружения: сколько турелей построено в начале боя
	var lvl := building_level("armory")
	return 0 if lvl == 0 else (2 if lvl >= 3 else 1)


func searchlight_range() -> float:             # Прожекторная мачта: +5% дальности за уровень
	return 0.05 * building_level("searchlight")


func helipad_strike() -> float:                # Вертолётная площадка: доля HP зомби, которую снимает авиаудар
	return 0.0 if building_level("helipad") == 0 else 0.25 + 0.15 * building_level("helipad")


# ТЕСТ: для тестер-панели
func dev_add_level() -> void:
	global_level += 1
	if not castle_unlocked and global_level >= CASTLE_LEVEL:
		castle_unlocked = true
		castle_reveal_pending = true
	_save()


func dev_add_resources(amount: int) -> void:
	for res in RESOURCES:
		resources[res] += amount
	_save()


# ===============================================================
# СОХРАНЕНИЕ (ConfigFile — простой формат «раздел / ключ = значение»)
# ===============================================================
func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "global_level", global_level)
	cfg.set_value("profile", "global_xp", global_xp)
	cfg.set_value("profile", "resources", resources)
	cfg.set_value("profile", "buildings", buildings)
	cfg.set_value("profile", "castle_unlocked", castle_unlocked)
	cfg.set_value("profile", "castle_reveal_pending", castle_reveal_pending)
	cfg.set_value("profile", "stats", stats)
	cfg.set_value("profile", "storage", storage)       # ИЗМЕНЕНО: склады и время подсчёта
	cfg.set_value("profile", "last_tick", last_tick)   #   сохраняются вместе
	cfg.set_value("profile", "castle_seed", castle_seed)
	cfg.set_value("profile", "nickname", nickname)
	cfg.set_value("profile", "threat", threat)          # ИЗМЕНЕНО 24.12, 05:00
	cfg.set_value("profile", "last_recon", last_recon)
	cfg.set_value("profile", "seen_enemies", seen_enemies)   # ИЗМЕНЕНО 25.12, 02:35
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	global_level = cfg.get_value("profile", "global_level", 1)
	global_xp = cfg.get_value("profile", "global_xp", 0)
	resources.merge(cfg.get_value("profile", "resources", {}), true)
	for res in RESOURCES:                  # ИЗМЕНЕНО 08:25: у старых сохранений нет «камня» — добавляем 0
		if not resources.has(res):
			resources[res] = 0
	buildings = cfg.get_value("profile", "buildings", {})
	for id in buildings.keys():                # ИЗМЕНЕНО 23.12, 23:40: уровней теперь 3 — старые сохранения (4–5) срезаем до 3
		buildings[id] = mini(int(buildings[id]), MAX_BUILDING_LEVEL)
	castle_unlocked = cfg.get_value("profile", "castle_unlocked", false)
	# ИЗМЕНЕНО 24.12, 01:25: уровень уже достаточный (например, CASTLE_LEVEL снизили для испытаний) — открываем сразу
	if not castle_unlocked and global_level >= CASTLE_LEVEL:
		castle_unlocked = true
		castle_reveal_pending = true
	castle_reveal_pending = cfg.get_value("profile", "castle_reveal_pending", false)
	stats.merge(cfg.get_value("profile", "stats", {}), true)
	storage = cfg.get_value("profile", "storage", {})
	storage.erase("boiler")      # ИЗМЕНЕНО (23:25): у котла больше нет склада пара (пар = давление)
	last_tick = cfg.get_value("profile", "last_tick", 0.0)
	castle_seed = cfg.get_value("profile", "castle_seed", 0)
	nickname = cfg.get_value("profile", "nickname", "")
	threat = cfg.get_value("profile", "threat", 30.0)   # ИЗМЕНЕНО 24.12, 05:00
	last_recon = cfg.get_value("profile", "last_recon", 0.0)
	seen_enemies = cfg.get_value("profile", "seen_enemies", [])   # ИЗМЕНЕНО 25.12, 02:35


# ИЗМЕНЕНО 25.12, 02:35: отметить вид монстра как «увиденный» — тогда в бестиарии открывается его страница
func mark_seen(kind: String) -> void:
	if not seen_enemies.has(kind):
		seen_enemies.append(kind)
		_save()


# Сбросить прогресс (для теста)
func reset() -> void:
	global_level = 1
	global_xp = 0
	resources = {"gold": 0, "wood": 0, "stone": 0, "metal": 0, "steam": 0}
	buildings = {}
	castle_unlocked = CASTLE_LEVEL <= 1     # ИЗМЕНЕНО 24.12, 01:25: при CASTLE_LEVEL 1 база открыта с начала
	castle_reveal_pending = castle_unlocked
	stats = {"runs": 0, "maps_cleared": 0, "best_wave": 0, "total_waves": 0}
	storage = {}
	seen_enemies = []
	last_tick = Time.get_unix_time_from_system()
	_save()


# ИЗМЕНЕНО (22:14) ТЕСТ: «промотать» время вперёд на hours часов — проверить склады, не ожидая сутки
func dev_skip_hours(hours: float) -> void:
	last_tick -= hours * 3600.0
	tick()
	_save()



# ===============================================================
# ИЗМЕНЕНО 24.12, 05:00 (Никита: «угроза — бар; от неё зависит число волн; возьми все факторы»):
# УГРОЗА 0…100 %. Чем выше — тем больше волн в следующем бою (и тем больше награда).
#
# РАСТЁТ со временем (в час): база 5 % + шум зданий + свет ночью + полные склады;
#   медленнее — от Радиовышки (слышит орду заранее) и патруля (Инженерный цех).
# После БОЯ: победа −30 % (стена цела — −40 %), поражение или уход из боя +15 %,
#   каждый убитый −0.15 % (не больше −15 % за бой).
# ВЫЛАЗКА за ресурсы (кнопка на главном экране) — платишь топливом и крышками, угроза −20 %.
# ВЕРТОЛЁТНАЯ ПЛОЩАДКА раз в сутки сама летает на разведку: −8 % за уровень.
# ===============================================================
const THREAT_WAVES := [[20.0, 6], [40.0, 8], [60.0, 10], [80.0, 12], [101.0, 14]]
const SORTIE_COST := {"gold": 60, "metal": 40}       # крышки и топливо
const SORTIE_DROP := 20.0

func waves_for_threat() -> int:
	for step in THREAT_WAVES:
		if threat < step[0]:
			return step[1]
	return 14


func is_horde() -> bool:
	return threat >= 80.0                            # 80 %+ — в конце боя выходит босс


func threat_name() -> String:
	if threat < 20.0:
		return "Quiet"
	if threat < 40.0:
		return "Low"
	if threat < 60.0:
		return "Medium"
	if threat < 80.0:
		return "High"
	return "Horde"


# Сколько угрозы прибавляется за час сейчас (для подсказки игроку и для tick)
func threat_rate() -> float:
	var rate := 5.0
	# шум: генераторы, бетонный завод, склад металлолома (каждый уровень)
	rate += 0.6 * building_level("power") + 0.4 * building_level("quarry") + 0.4 * building_level("sawmill")
	# свет ночью: прожекторная мачта приманивает (ночь — по тем же часам, что и на базе: сутки 6 минут)
	if _is_night():
		rate += 0.8 * building_level("searchlight")
	# полные склады пахнут едой и топливом
	for id in buildings:
		if is_storage_full(id):
			rate += 1.0
	# радиовышка и патруль — замедляют
	rate -= 0.8 * building_level("radio") + 0.5 * building_level("workshop")
	return maxf(rate, 1.0)


func _is_night() -> bool:
	var phase := fmod(Time.get_unix_time_from_system() / 360.0, 1.0)
	return sin(TAU * phase) < -0.15


func _threat_tick(hours: float, now: float) -> void:
	if not castle_unlocked:
		return
	threat = clampf(threat + threat_rate() * hours, 0.0, 100.0)
	var heli := building_level("helipad")
	if heli > 0 and now - last_recon >= 24.0 * 3600.0:
		threat = maxf(threat - 8.0 * heli, 0.0)
		last_recon = now


func threat_after_battle(won: bool, kills: int, wall_intact: bool) -> void:
	if won:
		threat -= 40.0 if wall_intact else 30.0
	else:
		threat += 15.0
	threat -= minf(kills * 0.15, 15.0)
	threat = clampf(threat, 0.0, 100.0)


# Ушёл из боя через меню — зомби «почуяли слабость»
func threat_fled() -> void:
	threat = clampf(threat + 15.0, 0.0, 100.0)
	_save()


func can_sortie() -> bool:
	for res in SORTIE_COST:
		if resources.get(res, 0) < SORTIE_COST[res]:
			return false
	return threat > 0.0


func sortie() -> bool:
	if not can_sortie():
		return false
	for res in SORTIE_COST:
		resources[res] -= SORTIE_COST[res]
	threat = maxf(threat - SORTIE_DROP, 0.0)
	_save()
	return true
