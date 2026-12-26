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

# ИЗМЕНЕНО 25.12, 23:30 (План 1; Никита утвердил таблицу): ЗДАНИЙ 8 ВМЕСТО 14.
#   Было 14 зданий, почти каждое — с одним маленьким бонусом: игрок не помнил, что за что отвечает.
#   Теперь у каждого здания своя роль, а бонусы лишних зданий перешли к оставшимся (см. MERGED ниже).
#   cost — цена 1-го уровня: СУММА цен всех зданий, которые сюда вошли (иначе 2–3 бонуса стоили бы как один);
#   produce — сколько выпускает В ЧАС на 1 уровень. Имена и описания — ключи перевода.
#   id оставлены старые (boiler, sawmill, market, armory): по ним записаны сохранения игроков.
const BUILDINGS := {
	# ШТАБ: главное здание. Его уровень — «потолок» для остальных (функция level_cap)
	"boiler": {"name": "Royal Keep", "desc": "HQ_DESC",
		"cost": {"gold": 60, "wood": 50, "stone": 30, "metal": 30}, "produce": {}},
	# ГЕНЕРАТОРЫ + топливный склад: ток и топливо
	"power": {"name": "Power Plant", "desc": "POWER_DESC",
		"cost": {"gold": 130, "wood": 55, "stone": 30, "metal": 40}, "produce": {"metal": 13}},
	# ЛАБОРАТОРИЯ: опыт в бою, исследования и бестиарий
	"lab": {"name": "Research Lab", "desc": "Studies the monsters: +10% battle XP per level.",
		"cost": {"gold": 100, "metal": 50}, "produce": {}},
	# МАСТЕРСКАЯ + патронный цех: прочность стены и урон турелей
	"workshop": {"name": "Workshop", "desc": "WORKSHOP_DESC",
		"cost": {"gold": 50, "wood": 75, "metal": 75}, "produce": {}},
	# КАЗАРМА (был склад вооружения) + медпункт: открывает вкладку «Выжившие»
	"armory": {"name": "Barracks", "desc": "BARRACKS_DESC",
		"cost": {"gold": 140, "wood": 30, "stone": 40, "metal": 80}, "produce": {}},
	# СКЛАД (был склад металлолома) + бетонный завод: металлолом, бетон и окно запасов
	"sawmill": {"name": "Storehouse", "desc": "STOREHOUSE_DESC",
		"cost": {"gold": 90, "wood": 30, "metal": 10}, "produce": {"wood": 20, "stone": 17}},
	# РАДИОВЫШКА + прожектор + вертолётная площадка: открывает вкладку «Вылазки»
	"radio": {"name": "Radio Tower", "desc": "RADIO_DESC",
		"cost": {"gold": 220, "metal": 145, "stone": 105}, "produce": {}},
	# ТОРГОВЕЦ: крышки, открывает вкладку «Магазин»
	"market": {"name": "Market", "desc": "Trades and brings coins every hour.",
		"cost": {"gold": 30, "wood": 40}, "produce": {"gold": 33}},
}

const HQ := "boiler"                       # id штаба

# ИЗМЕНЕНО 25.12, 23:30: УБРАННЫЕ ЗДАНИЯ → куда перешёл их бонус. cost — их старая цена 1-го уровня:
#   по ней считаем, сколько вернуть игроку, у которого такое здание уже построено.
const MERGED := {
	"foundry": {"into": "power", "cost": {"gold": 70, "wood": 35}},
	"ammo": {"into": "workshop", "cost": {"gold": 30, "wood": 20, "metal": 45}},
	"hospital": {"into": "armory", "cost": {"gold": 50, "wood": 30, "metal": 20}},
	"quarry": {"into": "sawmill", "cost": {"gold": 40, "wood": 30}},
	"searchlight": {"into": "radio", "cost": {"gold": 40, "metal": 35, "stone": 25}},
	"helipad": {"into": "radio", "cost": {"gold": 120, "metal": 70, "stone": 60}},
}
var refund := {}                           # что вернули за убранные здания при этом запуске (хаб покажет один раз)

# ИЗМЕНЕНО 26.12, 00:30: ГЕРОИ. heroes — кто уже на базе и какого уровня; tokens — жетоны каждого; squad — кто стоит на стене.
const Survivors = preload("res://scripts/td/survivors.gd")
const BOOSTERS := ["xp", "reroll", "second"]
var heroes := {}
var tokens := {}
var squad: Array = []
# ИЗМЕНЕНО 26.12, 02:40: ДЕТАЛИ СТАРОГО МИРА из вылазок. Ими будем улучшать стену и турели (следующий шаг).
const PARTS := ["chip", "motor", "battery", "weapon", "antenna"]
# ИЗМЕНЕНО 26.12.2026, 13:40 (Никита: «подписать каждую деталь, определить цель; первый уровень — за то, что есть, продвинутые —
#   за детали из вылазок»). PART_FOR — какие детали нужны зданию. Построить (уровень 1) можно без них. Дальше — нужны.
const PART_FOR := {"boiler": ["motor", "battery"], "power": ["battery"], "lab": ["chip"], "workshop": ["motor"],
	"armory": ["weapon"], "sawmill": ["motor"], "radio": ["antenna", "chip"], "market": ["antenna"]}
const PART_COUNT := [0, 2, 4, 7, 11, 16]      # сколько каждой детали: индекс = нынешний уровень здания

# Сколько деталей стоит следующий уровень здания: {"chip": 2, …}. Для постройки с нуля — пусто.
func part_cost(id: String) -> Dictionary:
	var out := {}
	var n: int = PART_COUNT[mini(building_level(id), PART_COUNT.size() - 1)]
	if n > 0:
		for part in PART_FOR.get(id, []):
			out[part] = n
	return out


# Хватает ли деталей?
func has_parts(cost: Dictionary) -> bool:
	for part in cost:
		if int(parts.get(part, 0)) < cost[part]:
			return false
	return true


# Каким зданиям нужна эта деталь (для подписи «Нужна: …»).
func part_used_by(part: String) -> Array:
	return PART_FOR.keys().filter(func(id): return part in PART_FOR[id])

var parts := {}
# ИЗМЕНЕНО 26.12.2026, 15:08: кого берём в вылазку и сложность вылазок (0 — первая; прошёл завод — +1, см. raid.gd → RANK_HP)
var raid_hero := "sarge"
var raid_rank := 0
# МАГАЗИН: boosters — сколько усилителей куплено; shop_day — за какой день куплены предложения дня; shop_bought — какие
var boosters := {"xp": 0, "reroll": 0, "second": 0}
var shop_day := ""
var shop_bought: Array = []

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
	_update_base()   # ИЗМЕНЕНО 25.12, 23:30: старое сохранение → новые 8 зданий
	_first_hero()    # ИЗМЕНЕНО 26.12, 00:30: Казарма уже стоит → Сарж на базе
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
	# ИЗМЕНЕНО 26.12, 00:30: ЖЕТОНЫ за бой — одному случайному герою: 1 + 1 за каждые 3 волны, победа +3. Только когда есть Казарма.
	if building_level("armory") > 0 and waves_cleared > 0:
		var hero := Survivors.random_id()
		gained["token_id"] = hero
		gained["tokens"] = 1 + waves_cleared / 3 + (3 if won else 0)
		add_tokens(hero, gained.tokens)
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


# ИЗМЕНЕНО 25.12, 23:30: ПОТОЛОК УРОВНЯ. Правило одно: здание не может быть выше Штаба.
# Зачем: у игрока появляется понятная главная цель — «сначала улучши Штаб», а не 8 равных кнопок.
# mini() берёт меньшее из двух: Штаб ур. 2 → остальные до 2; Штаб ур. 3 → до MAX_BUILDING_LEVEL.
func level_cap(id: String) -> int:
	return MAX_BUILDING_LEVEL if id == HQ else mini(MAX_BUILDING_LEVEL, building_level(HQ))


# Мешает ли улучшению именно Штаб (а не то, что здание уже на максимуме)? По этому ответу окно пишет подсказку.
func needs_hq(id: String) -> bool:
	return building_level(id) < MAX_BUILDING_LEVEL and building_level(id) >= level_cap(id)


# ИЗМЕНЕНО 25.12, 23:30: ПЕРЕВОД СТАРОГО СОХРАНЕНИЯ НА 8 ЗДАНИЙ. Зовётся при каждом запуске; если менять нечего — ничего не делает.
#   1) Убранное здание было построено → возвращаем всё, что на него потрачено (сумма цен всех его уровней),
#      плюс то, что лежало на его складе, и вычёркиваем его.
#   2) Штаб всегда не ниже 1-го уровня: он стоит на базе с самого начала, иначе потолок был бы 0
#      и построить нельзя было бы ничего.
#   3) У старого игрока здания могли быть выше Штаба → поднимаем Штаб до них: отнимать построенное нечестно.
func _update_base() -> void:
	var changed := false
	for id in MERGED:
		if buildings.has(id):
			for lvl in int(buildings[id]):                 # уровни 0, 1, 2 — цена каждого шага ×1.7
				for res in MERGED[id].cost:
					refund[res] = refund.get(res, 0) + roundi(MERGED[id].cost[res] * pow(COST_GROWTH, lvl))
			buildings.erase(id)
			changed = true
		if storage.has(id):
			for res in storage[id]:
				refund[res] = refund.get(res, 0) + int(storage[id][res])
			storage.erase(id)
			changed = true
	for res in refund:
		resources[res] = resources.get(res, 0) + refund[res]
	# ИЗМЕНЕНО 26.12.2026, 13:40 (Никита: «штаб строим сами»): новая игра начинается БЕЗ Штаба (top = 0), его строят первым.
	#   Если что-то уже построено — Штаб не ниже этого, как раньше.
	var top := 0
	for id in buildings:
		top = maxi(top, building_level(id))
	if building_level(HQ) < top:
		buildings[HQ] = top
		changed = true
	if changed:
		_save()


# ===============================================================
# ИЗМЕНЕНО 26.12, 00:30: ГЕРОИ — прокачка и отряд
#   Правило то же, что у зданий и Штаба: уровень Казармы — потолок для героев.
#   Казарма 1 / 2 / 3 → герои до 4 / 7 / 10 уровня и 1 / 2 / 3 места на стене.
# ===============================================================
func hero_level(id: String) -> int:
	return heroes.get(id, 0)              # 0 — героя ещё нет


func hero_cap() -> int:
	return [0, 4, 7, Survivors.MAX_LEVEL][building_level("armory")]


func squad_size() -> int:
	return building_level("armory")


# Кто реально выйдет на стену: первые squad_size() из отряда
func active_squad() -> Array:
	return squad.slice(0, squad_size())


# Первый герой бесплатно: без него вкладка была бы пустой, а игрок не понял бы, зачем копить жетоны
func _first_hero() -> void:
	if building_level("armory") > 0 and not heroes.has("sarge"):
		heroes["sarge"] = 1
		if squad.is_empty():
			squad.append("sarge")


# Сколько жетонов нужно на следующий шаг: позвать героя (зависит от редкости) или поднять уровень (7, 10, 13…)
func hero_tokens_need(id: String) -> int:
	var lvl := hero_level(id)
	return Survivors.RARITY[Survivors.DATA[id].rarity].unlock if lvl == 0 else 4 + 3 * lvl


# Цена в крышках: позвать — бесплатно (жетонов достаточно), уровень — 40, 80, 120…
func hero_price(id: String) -> int:
	return 40 * hero_level(id)


# Почему нельзя улучшить: "" — можно; иначе ключ перевода для подписи в окне героя
func hero_block(id: String) -> String:
	if not Survivors.DATA[id].get("ready", false):
		return "HERO_SOON"                 # ИЗМЕНЕНО 26.12, 02:40: в вылазки пока ходит только Сарж — остальных не продаём, чтобы жетоны не пропали
	if hero_level(id) >= Survivors.MAX_LEVEL:
		return "Max level"
	if hero_level(id) >= hero_cap():
		return "NEED_BARRACKS"
	if tokens.get(id, 0) < hero_tokens_need(id):
		return "NEED_TOKENS"
	if resources.gold < hero_price(id):
		return "NEED_CAPS"
	return ""


# Позвать героя или поднять его уровень. Новый герой сам встаёт на свободное место.
func upgrade_hero(id: String) -> bool:
	if hero_block(id) != "":
		return false
	var need := hero_tokens_need(id)          # сначала запомнить цену: после смены уровня она станет другой
	var price := hero_price(id)
	tokens[id] -= need
	resources.gold -= price
	heroes[id] = hero_level(id) + 1
	if heroes[id] == 1 and squad.size() < squad_size():
		squad.append(id)
	_save()
	return true


# Поставить на стену / снять. Мест нет — новый занимает последнее место (иначе пришлось бы сначала снимать).
func toggle_squad(id: String) -> void:
	if squad.has(id):
		squad.erase(id)
	elif hero_level(id) > 0 and squad_size() > 0:
		while squad.size() >= squad_size():
			squad.pop_back()
		squad.append(id)
	_save()


func add_tokens(id: String, n: int) -> void:
	tokens[id] = tokens.get(id, 0) + n


# Взять усилитель из запаса (бой зовёт, когда игрок нажал на его кнопку). false — таких нет.
func use_booster(id: String) -> bool:
	if boosters.get(id, 0) <= 0:
		return false
	boosters[id] -= 1
	_save()
	return true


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
	if building_level(id) >= level_cap(id):   # ИЗМЕНЕНО 25.12, 23:30: не выше Штаба (и не выше максимума)
		return false
	var cost := upgrade_cost(id)
	var need := part_cost(id)          # ИЗМЕНЕНО 26.12.2026, 13:40: со 2-го уровня — ещё и детали из вылазок
	if not can_afford(cost) or not has_parts(need):
		return false
	for res in cost:
		resources[res] -= cost[res]
	for part in need:
		parts[part] = int(parts[part]) - need[part]
	tick()   # ИЗМЕНЕНО: досчитать по СТАРОМУ уровню до этой секунды, дальше пойдёт новая ставка
	buildings[id] = building_level(id) + 1
	_first_hero()    # ИЗМЕНЕНО 26.12, 00:30: построили Казарму → пришёл Сарж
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
# ИЗМЕНЕНО 25.12, 23:30: расход убранных зданий перешёл к новым хозяевам (склад 6+6, мастерская 8+10); топливный склад
#   теперь внутри самих генераторов, его 10 единиц тратит радиовышка (рация и прожектор). Сумма прежняя — 56.
const STEAM_LOAD := {"sawmill": 12, "market": 4, "workshop": 18, "lab": 12, "radio": 10}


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
	return 0.08 * building_level("workshop")   # ИЗМЕНЕНО 25.12, 23:30: был Патронный цех, теперь Мастерская  # ИЗМЕНЕНО 23.12, 23:40: 5% → 8% (уровней 3)


func wall_hp_bonus() -> float:
	return 170.0 * building_level("workshop")  # ИЗМЕНЕНО 23.12, 23:40: 100 → 170


func xp_bonus_mult() -> float:
	return 1.0 + 0.17 * building_level("lab")  # ИЗМЕНЕНО 23.12, 23:40: 10% → 17%


# ИЗМЕНЕНО 23.12, 23:40: БОНУСЫ НОВЫХ ЗДАНИЙ — каждая функция переводит уровень здания в число для боя
func radio_rerolls() -> int:                   # Радиовышка: +1 переброс карт за уровень
	return building_level("radio")


func hospital_heal() -> float:                 # Казарма (ИЗМЕНЕНО 25.12, 23:30: был Медпункт): доля HP стены, которая чинится после волны
	return 0.05 * building_level("armory")


func armory_towers() -> int:                   # Казарма: сколько турелей построено в начале боя
	var lvl := building_level("armory")
	return 0 if lvl == 0 else (2 if lvl >= 3 else 1)


func searchlight_range() -> float:             # Радиовышка (ИЗМЕНЕНО 25.12, 23:30: была Прожекторная мачта): +5% дальности за уровень
	return 0.05 * building_level("radio")


func helipad_strike() -> float:                # Радиовышка (ИЗМЕНЕНО 25.12, 23:30: была Вертолётная площадка): доля HP зомби, которую снимает авиаудар
	return 0.0 if building_level("radio") == 0 else 0.25 + 0.15 * building_level("radio")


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
	cfg.set_value("profile", "raid_hero", raid_hero)
	cfg.set_value("profile", "raid_rank", raid_rank)
	cfg.set_value("profile", "threat", threat)          # ИЗМЕНЕНО 24.12, 05:00
	cfg.set_value("profile", "last_recon", last_recon)
	cfg.set_value("profile", "seen_enemies", seen_enemies)   # ИЗМЕНЕНО 25.12, 02:35
	for key in ["heroes", "tokens", "squad", "boosters", "shop_day", "shop_bought", "parts"]:   # ИЗМЕНЕНО 26.12, 00:30: герои и магазин
		cfg.set_value("profile", key, get(key))
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	global_level = cfg.get_value("profile", "global_level", 1)
	global_xp = cfg.get_value("profile", "global_xp", 0)
	raid_hero = cfg.get_value("profile", "raid_hero", "sarge")
	raid_rank = cfg.get_value("profile", "raid_rank", 0)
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
	# ИЗМЕНЕНО 26.12, 00:30: get/set по имени — одна строка на все новые поля; в старом сохранении их нет → остаётся начальное значение
	for key in ["heroes", "tokens", "squad", "boosters", "shop_day", "shop_bought", "parts"]:
		set(key, cfg.get_value("profile", key, get(key)))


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
	buildings = {HQ: 1}                     # ИЗМЕНЕНО 25.12, 23:30: Штаб стоит с самого начала
	castle_unlocked = CASTLE_LEVEL <= 1     # ИЗМЕНЕНО 24.12, 01:25: при CASTLE_LEVEL 1 база открыта с начала
	castle_reveal_pending = castle_unlocked
	stats = {"runs": 0, "maps_cleared": 0, "best_wave": 0, "total_waves": 0}
	storage = {}
	seen_enemies = []
	heroes = {}
	tokens = {}
	squad = []
	boosters = {"xp": 0, "reroll": 0, "second": 0}
	shop_day = ""
	shop_bought = []
	parts = {}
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
	# шум: генераторы и склад с бетономешалкой (каждый уровень)
	rate += 0.6 * building_level("power") + 0.8 * building_level("sawmill")   # ИЗМЕНЕНО 25.12, 23:30: 0.4 + 0.4
	# ИЗМЕНЕНО 25.12, 23:30: «прожектор ночью приманивает» убрано — он теперь часть Радиовышки, а она угрозу СНИЖАЕТ:
	#   одно здание не должно и помогать, и мешать.
	# полные склады пахнут едой и топливом
	for id in buildings:
		if is_storage_full(id):
			rate += 1.0
	# радиовышка и патруль — замедляют
	rate -= 0.8 * building_level("radio") + 0.5 * building_level("workshop")
	return maxf(rate, 1.0)


func _threat_tick(hours: float, now: float) -> void:
	if not castle_unlocked:
		return
	threat = clampf(threat + threat_rate() * hours, 0.0, 100.0)
	var heli := building_level("radio")   # ИЗМЕНЕНО 25.12, 23:30: вертолёт теперь при Радиовышке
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
