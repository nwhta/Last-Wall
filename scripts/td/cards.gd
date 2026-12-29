# cards.gd
# КАРТЫ УЛУЧШЕНИЙ: все 12 карт в одном месте + правила, какие карты можно предложить.
# Полное описание дизайна — в cards.md (папка Android Game).
#
# Как устроена карта (словарь):
#   name    — название (ИЗМЕНЕНО: тексты игры пока на английском, русский добавим переводом)
#   target  — для кого: "cannon", "mortar", "flamer", "tesla" (башни), "castle" (вся крепость),
#             "bonus" (разовый бонус), "build" (ИЗМЕНЕНО: замена пушечного места на другую башню)
#   rarity  — "common" (обычная), "rare" (редкая), "epic" (эпическая)
#   stack   — можно ли взять на ОДНУ башню несколько раз (true) или только один раз (false)
#   desc    — что делает (видно глазами!)
#   why     — зачем она нужна / против кого (принцип 2: у врага есть «ответ»)
extends RefCounted

const HeroScript = preload("res://scripts/td/hero.gd")  # чтобы знать типы башен (Kind)

const MAX_TOWER_LEVEL := 5

# Шанс редкости (принцип «редкость»): 70 / 25 / 5
# ИЗМЕНЕНО (18.12.2026, вечер): «bonus»: 8 — так в колоду улучшений попадает ремонт стены
# (единственный оставшийся бонус). Остальные: обычные 65 / редкие 23 / эпические 4.
const RARITY_WEIGHTS := {"common": 68, "rare": 27, "epic": 5}   # ИЗМЕНЕНО (21:12): ремонт отдельно, см. ниже
# ИЗМЕНЕНО (решение Никиты 21:12): РЕМОНТ СТЕНЫ — в 75% тройках одна из карт = «Ремонтная бригада»
const REPAIR_CHANCE := 0.75
const RARITY_NAMES := {"common": "Common", "rare": "Rare", "epic": "Epic", "bonus": "Bonus", "build": "New tower"}
const RARITY_COLORS := {
	"common": Color(0.85, 0.65, 0.25),  # латунь
	"rare": Color(0.35, 0.7, 1.0),      # голубая медь
	"epic": Color(1.0, 0.85, 0.2),      # золото
	"bonus": Color(0.4, 0.9, 0.45),     # ИЗМЕНЕНО: зелёный — бонусные карты
	"build": Color(0.95, 0.45, 0.25),   # ИЗМЕНЕНО: красно-оранжевый — новая башня
}

# ИЗМЕНЕНО: из чего состоит тройка карт (решение 18.12.2026). Каждое место бросается отдельно:
#   30% бонус · 60% улучшение · 10% замена башни
# ИЗМЕНЕНО (решение 18.12.2026): установка башен 30% (иначе слишком редко), улучшения 50%, бонусы 20%
# ИЗМЕНЕНО (решение Никиты 18.12 вечер): 70% — улучшить то, что уже стоит; 30% — новая турель.
# Отдельной категории бонусов больше нет.
const CATEGORY_WEIGHTS := {"upgrade": 70, "build": 30}

# ИЗМЕНЕНО: бонусы убраны из игры (кроме ремонта стены). Код карт оставлен — их можно вернуть,
# просто убрав id из этого списка.
const DISABLED_CARDS := ["overdrive", "shield", "scholar", "barrage", "steam_fog", "golden_gear",
	"build_cannon"]   # ИЗМЕНЕНО: вторая артиллерийская пушка не нужна — каждая башня только одна

# ИЗМЕНЕНО: тип башни (Kind) → «target» её карт
const KIND_TARGET := {
	HeroScript.Kind.CANNON: "cannon", HeroScript.Kind.TESLA: "tesla",
	HeroScript.Kind.MORTAR: "mortar", HeroScript.Kind.FLAMER: "flamer",
	HeroScript.Kind.GATLING: "gatling",
	HeroScript.Kind.FLAK: "flak", HeroScript.Kind.GAUSS: "gauss",   # ИЗМЕНЕНО: новые башни
}

# БОНУСНЫЕ КАРТЫ — разовые эффекты: не тратят уровень башни и никогда не кончаются.
# ИЗМЕНЕНО: прокачка глобальная → карта действует на ВСЕ башни этого типа
# ИЗМЕНЕНО: пушечные башни качаются по одной («One …»), тесла-пара — вместе («Both …»)
const TARGET_NAMES := {
	"cannon": "One Artillery Cannon", "tesla": "One Tesla Tower", "mortar": "One Shotgun",
	"flamer": "One Flamethrower", "gatling": "One Gatling Gun",
	"flak": "One Flak Cannon", "gauss": "One Gauss Cannon", "castle": "Fortress",
	"bonus": "Instant bonus", "build": "Build a tower",
}

const CARDS := {
	# ---------------- ПАРОВАЯ ПУШКА ----------------
	"caliber": {
		"name": "Bigger Caliber", "target": "cannon", "rarity": "common", "stack": true,
		"desc": "The cannon deals +40% damage. Bigger cannonballs, stronger recoil.",
		"why": "Good against tough, high-HP enemies.",
	},
	"valve": {
		"name": "Rapid Valve", "target": "cannon", "rarity": "common", "stack": true,
		"desc": "The cannon fires 30% faster.",
		"why": "Simple, reliable power boost.",
	},
	"explosive": {
		"name": "Explosive Shell", "target": "cannon", "rarity": "rare", "stack": false,
		"desc": "Shells explode: splash deals 80% damage instead of 40%, splash radius x1.3.",
		"why": "Good against swarms of small enemies.",
	},
	"incendiary": {
		"name": "Incendiary Mix", "target": "cannon", "rarity": "rare", "stack": false,
		"desc": "Shells leave a burning pool for 3 sec.",
		"why": "Area damage. Fire stops healing (counters trolls).",
	},
	# ---------------- ИЗМЕНЕНО: МОРТИРА («дробовик», бьёт близко веером) ----------------
	"spread": {
		"name": "Wider Spread", "target": "mortar", "rarity": "common", "stack": true,
		"desc": "The shotgun fires 2 more pellets per shot.",
		"why": "More pellets — more enemies hit up close.",
	},
	"heavy_shot": {
		"name": "Heavy Shot", "target": "mortar", "rarity": "common", "stack": true,
		"desc": "The shotgun's pellets deal +30% damage.",
		"why": "Simple, reliable power boost.",
	},
	"knockback": {
		"name": "Knockback", "target": "mortar", "rarity": "rare", "stack": false,
		"desc": "Pellets push enemies 1.2 m back from the wall.",
		"why": "Enemies pushed back aren't hitting the wall.",
	},
	"shrapnel": {
		"name": "Shrapnel", "target": "mortar", "rarity": "rare", "stack": false,
		"desc": "Each pellet bursts, hitting enemies around it.",
		"why": "Shreds tight crowds at the wall.",
	},
	# ---------------- ИЗМЕНЕНО: ОГНЕМЁТ (половина поля, конус огня) ----------------
	"hot_fuel": {
		"name": "Hotter Fuel", "target": "flamer", "rarity": "common", "stack": true,
		"desc": "The flamethrower deals +30% damage.",
		"why": "Simple, reliable power boost.",
	},
	"wide_nozzle": {
		"name": "Wide Nozzle", "target": "flamer", "rarity": "common", "stack": false,
		"desc": "The flame cone gets much wider.",
		"why": "Burns more enemies at once.",
	},
	"napalm": {
		"name": "Sticky Napalm", "target": "flamer", "rarity": "rare", "stack": false,
		"desc": "Enemies keep burning for 3 sec after leaving the flame.",
		"why": "Damage that follows them. Stops healing (counters trolls).",
	},
	"long_hose": {
		"name": "Long Hose", "target": "flamer", "rarity": "rare", "stack": false,
		"desc": "The flamethrower's range +30%, but damage drops by the same factor.",
		"why": "Reach enemies before they reach the wall.",
	},
	# ---------------- ИЗМЕНЕНО: КАРТЫ ЗАМЕНЫ БАШНИ (10%) ----------------
	# build — какой тип построить. Игрок нажимает на одно из 3 пушечных мест.
	# ИЗМЕНЕНО: новая башня строится с полным HP и начинает с Lv. 1 (прокачка — у каждой башни своя).
	"build_cannon": {
		"name": "Build: Artillery Cannon", "target": "build", "rarity": "build", "stack": true,
		"build": HeroScript.Kind.CANNON,
		"desc": "Whole field: lobs heavy shells that splash enemies around the target.",
		"why": "Universal. You can have several.",
	},
	"build_gatling": {
		"name": "Build: Gatling Gun", "target": "build", "rarity": "build", "stack": true,
		"build": HeroScript.Kind.GATLING,
		"desc": "Spinning barrels: a stream of light bullets, half of the field, ground only. Overheats on long bursts — accuracy drops. Only one per castle.",
		"why": "Shreds fast and weak enemies.",
	},
	"build_mortar": {
		"name": "Build: Shotgun", "target": "build", "rarity": "build", "stack": true,
		"build": HeroScript.Kind.MORTAR,
		"desc": "A third of the field: a spread of 8 pellets. Only one per castle.",
		"why": "Last line of defense against crowds at the wall.",
	},
	# ИЗМЕНЕНО 27.12.2026 (Никита: «Тесла почему-то не включена, я не видел, что её можно ставить»): карточки постройки
	#   Теслы не было вовсе (её улучшения были, а саму башню поставить было нельзя). Тесла не тратит патронов.
	"build_tesla": {
		"name": "Build: Tesla Tower", "target": "build", "rarity": "build", "stack": true,
		"build": HeroScript.Kind.TESLA,
		"desc": "BUILD_TESLA_DESC",
		"why": "BUILD_TESLA_WHY",
	},
	"build_flamer": {
		"name": "Build: Flamethrower", "target": "build", "rarity": "build", "stack": true,
		"build": HeroScript.Kind.FLAMER,
		"desc": "Short range (1/5 of the field): burns everyone in a cone. Only one per castle.",
		"why": "Great against groups walking together.",
	},
	# ---------------- ИЗМЕНЕНО: ПУЛЕМЁТ ----------------
	"belt_feed": {
		"name": "Belt Feed", "target": "gatling", "rarity": "common", "stack": true,
		"desc": "The gatling gun fires 30% faster, but accuracy drops by the same factor.",
		"why": "Even more bullets in the air.",
	},
	"heavy_rounds": {
		"name": "Heavy Rounds", "target": "gatling", "rarity": "common", "stack": true,
		"desc": "Gatling bullets deal +30% damage.",
		"why": "Simple, reliable power boost.",
	},
	"spin_up": {
		"name": "Spin-Up", "target": "gatling", "rarity": "rare", "stack": false,
		"desc": "The longer it fires without stopping, the faster it shoots (up to x2) — and the less accurate it gets.",
		"why": "Unstoppable during long waves.",
	},
	"piercing": {
		"name": "Piercing Rounds", "target": "gatling", "rarity": "rare", "stack": false,
		"desc": "Each bullet also hits the enemy behind for 60% damage.",
		"why": "Great against enemies walking in a line.",
	},
	# ---------------- ИЗМЕНЕНО (18.12.2026, поздний вечер): ЗЕНИТКА, ГАУСС, ТОЧНОСТЬ ----------------
	"build_flak": {
		"name": "Build: Flak Cannon", "target": "build", "rarity": "build", "stack": true,
		"build": HeroScript.Kind.FLAK,
		"desc": "Anti-air, 4 heavy barrels firing in turn: slow shells burst in the sky. Half of the field. Flying enemies only.",
		"why": "The answer to harpies.",
	},
	"build_gauss": {
		"name": "Build: Gauss Cannon", "target": "build", "rarity": "build", "stack": true,
		"build": HeroScript.Kind.GAUSS,
		"desc": "Sniper: one bolt every 4 sec for 150 damage, whole field. Always targets the toughest enemy.",
		"why": "Golems and cyclopes fall fast.",
	},
	"flak_fuse": {
		"name": "Proximity Fuse", "target": "flak", "rarity": "common", "stack": true,
		"desc": "Flak burst radius +30%.",
		"why": "Hits the whole flock at once.",
	},
	"flak_autoloader": {
		"name": "Autoloader", "target": "flak", "rarity": "common", "stack": true,
		"desc": "The flak cannon fires 30% faster.",
		"why": "More bursts in the sky.",
	},
	"flak_heavy": {
		"name": "Heavy Flak", "target": "flak", "rarity": "common", "stack": true,
		"desc": "Flak bursts deal +30% damage.",
		"why": "Fewer bursts per harpy.",
	},
	"flak_elevation": {
		"name": "High Elevation", "target": "flak", "rarity": "rare", "stack": false,
		"desc": "The flak cannon's range +25%, but burst damage drops by the same factor.",
		"why": "Shoots harpies down far from the wall.",
	},
	"gauss_overcharge": {
		"name": "Coil Overcharge", "target": "gauss", "rarity": "common", "stack": true,
		"desc": "Gauss bolt damage +40%.",
		"why": "Even bigger hits.",
	},
	"gauss_cooling": {
		"name": "Quick Cooling", "target": "gauss", "rarity": "common", "stack": true,
		"desc": "The gauss fires 30% faster.",
		"why": "Less waiting between shots.",
	},
	"gauss_pierce": {
		"name": "Piercing Bolt", "target": "gauss", "rarity": "rare", "stack": false,
		"desc": "The bolt flies through and hits every ground enemy on its line.",
		"why": "Great against enemies walking in a line.",
	},
	"gauss_hunter": {
		"name": "Giant Hunter", "target": "gauss", "rarity": "rare", "stack": false,
		"desc": "+60% damage to cyclopes and golems.",
		"why": "Made for bosses.",
	},
	# ИЗМЕНЕНО 22.12, 05:15 (решение Никиты): КАРТЫ СКОРОСТИ ПОВОРОТА — у каждой башни с поворотной головой.
	# +40% к скорости поворота (складываются). Тесле не нужна — у неё нет головы, молния бьёт во все стороны.
	"turn_cannon": {
		"name": "Oiled Gears", "target": "cannon", "rarity": "common", "stack": true,
		"desc": "The turret turns 40% faster.",
		"why": "Catches fast goblins on the flanks.",
	},
	"turn_mortar": {
		"name": "Quick Traverse", "target": "mortar", "rarity": "common", "stack": true,
		"desc": "The turret turns 40% faster.",
		"why": "Catches fast goblins on the flanks.",
	},
	"turn_flamer": {
		"name": "Swivel Mount", "target": "flamer", "rarity": "common", "stack": true,
		"desc": "The turret turns 40% faster.",
		"why": "Catches fast goblins on the flanks.",
	},
	"turn_gatling": {
		"name": "Ball Bearings", "target": "gatling", "rarity": "common", "stack": true,
		"desc": "The turret turns 40% faster.",
		"why": "Catches fast goblins on the flanks.",
	},
	"turn_flak": {
		"name": "Steam Traverse", "target": "flak", "rarity": "common", "stack": true,
		"desc": "The flak turns and raises its barrels 40% faster.",
		"why": "Keeps up with diving harpies.",
	},
	"turn_gauss": {
		"name": "Gyro Stabilizer", "target": "gauss", "rarity": "common", "stack": true,
		"desc": "The turret turns 40% faster.",
		"why": "Catches fast goblins on the flanks.",
	},
	"rangefinder": {
		"name": "Rangefinder", "target": "cannon", "rarity": "common", "stack": true,
		"desc": "Cannon accuracy +12%.",
		"why": "Fewer shells wasted.",
	},
	"gyro_sight": {
		"name": "Gyro Sight", "target": "gatling", "rarity": "common", "stack": true,
		"desc": "Gatling accuracy +12%.",
		"why": "More bullets find their target.",
	},
	# ---------------- ИЗМЕНЕНО (18.12.2026, вечер): ЕЩЁ КАРТЫ ----------------
	"wide_blast": {
		"name": "Wide Blast", "target": "cannon", "rarity": "common", "stack": true,
		"desc": "Shell splash radius +35%.",
		"why": "Hits the whole crowd around the target.",
	},
	"pump_action": {
		"name": "Pump Action", "target": "mortar", "rarity": "common", "stack": true,
		"desc": "The shotgun fires 30% faster.",
		"why": "More volleys into the crowd.",
	},
	"long_barrels": {
		"name": "Long Barrels", "target": "mortar", "rarity": "common", "stack": true,
		"desc": "The shotgun's range +25%, but damage per pellet drops by the same factor.",
		"why": "Starts shooting earlier.",
	},
	"barrel_ext": {
		"name": "Barrel Extension", "target": "gatling", "rarity": "common", "stack": true,
		"desc": "The gatling gun's range +25%, but damage per bullet drops by the same factor.",
		"why": "Covers more of the field.",
	},
	"incendiary_belt": {
		"name": "Incendiary Belt", "target": "gatling", "rarity": "rare", "stack": false,
		"desc": "Every 5th bullet sets the enemy on fire (6 dmg/sec for 2 sec).",
		"why": "Extra damage over time on everyone it touches.",
	},
	"fuel_pump": {
		"name": "Fuel Pump", "target": "flamer", "rarity": "common", "stack": true,
		"desc": "The flamethrower's range +20%, but damage drops by the same factor.",
		"why": "Short range grows step by step.",
	},
	# ---------------- ИЗМЕНЕНО: НОВЫЕ ИНТЕРЕСНЫЕ КАРТЫ ----------------
	# ИЗМЕНЕНО (решение Никиты 21:23): «Рикошет» убран — тяжёлое ядро не отскакивает от врага.
	# Вместо него — ОСКОЛКИ: ядро раскалывается, куски летят в ближайших врагов.
	# (Рикошет пуль Гатлинга от бронированных врагов — сделаем потом.)
	"fragments": {
		"name": "Shell Fragments", "target": "cannon", "rarity": "rare", "stack": false,
		"desc": "On impact the shell shatters: 4 fragments hit the nearest enemies within 4 m for 25% damage each.",
		"why": "Picks off the stragglers around the blast.",
	},
	"chain_reaction": {
		"name": "Chain Reaction", "target": "castle", "rarity": "rare", "stack": false,
		"desc": "Killed enemies explode, dealing 30% of their max HP to everyone nearby.",
		"why": "One kill can wipe out a whole crowd.",
	},
	"steam_fog": {
		"name": "Steam Fog", "target": "bonus", "rarity": "bonus", "stack": true,
		"desc": "A cloud of steam: all enemies move 50% slower for 8 sec.",
		"why": "Buys time for your towers.",
	},
	"golden_gear": {
		"name": "Golden Gear", "target": "bonus", "rarity": "bonus", "stack": true,
		"desc": "+1 reroll for this run.",
		"why": "More control over future choices.",
	},
	# ---------------- ТЕСЛА-БАШНЯ (ИЗМЕНЕНО: пока убрана из игры, карты не выпадают) ----------------
	"coil": {
		"name": "Extra Coil", "target": "tesla", "rarity": "common", "stack": true,
		"desc": "Lightning jumps to one more enemy.",
		"why": "The more enemies close together, the better.",
	},
	"capacitor": {
		"name": "Capacitor", "target": "tesla", "rarity": "common", "stack": false,
		"desc": "Every 4th discharge deals double damage. The orb flares up.",
		"why": "Rhythm: wait for the big hit.",
	},
	"paralysis": {
		"name": "Paralysis", "target": "tesla", "rarity": "rare", "stack": false,
		"desc": "20% chance to stun an enemy for 0.7 sec.",
		"why": "A stunned enemy can't hit the wall.",
	},
	"conductive": {
		"name": "Conductivity", "target": "tesla", "rarity": "rare", "stack": false,
		"desc": "Shocked enemies take +25% damage from cannons, mortars and flamethrowers for 3 sec.",
		"why": "Tesla + guns combo.",
	},
	# ---------------- КРЕПОСТЬ (без выбора башни) ----------------
	# ИЗМЕНЕНО (23.12 18:30): карта «Латунная обшивка» (plating) удалена — у башен больше нет жизней,
	#   уменьшать им урон бессмысленно. Карта просто пропадает из колоды; draw_offer её больше не увидит.
	"spikes": {
		"name": "Wall Spikes", "target": "castle", "rarity": "rare", "stack": false,
		"desc": "Enemies hitting the wall take 8 damage per hit.",
		"why": "Punishes anyone who reaches the wall.",
	},
	# ---------------- ИЗМЕНЕНО: БОНУСНЫЕ (разовые, на любом уровне) ----------------
	"repair": {
		"name": "Repair Crew", "target": "bonus", "rarity": "bonus", "stack": true,
		"desc": "Instantly restores %d wall HP.",   # ИЗМЕНЕНО 29.12.2026: сколько — решает repair_amount (100–300)
		"why": "Saves you in a tight spot.",
	},
	"overdrive": {
		"name": "Overdrive", "target": "bonus", "rarity": "bonus", "stack": true,
		"desc": "All towers fire 2x faster for 20 sec.",
		"why": "Burst of power right when a big wave hits.",
	},
	"shield": {
		"name": "Emergency Shield", "target": "bonus", "rarity": "bonus", "stack": true,
		"desc": "The wall takes no damage for 10 sec.",
		"why": "Buys time when enemies are already at the wall.",
	},
	"scholar": {
		"name": "Scholar", "target": "bonus", "rarity": "bonus", "stack": true,
		"desc": "+50% XP until the end of this wave.",
		"why": "Invest now — get more cards later.",
	},
	"barrage": {
		"name": "Barrage", "target": "bonus", "rarity": "bonus", "stack": true,
		"desc": "Artillery strike: every enemy on the field takes heavy damage.",
		"why": "Clears a crowd in one moment.",
	},
	"overload": {
		"name": "Boiler Overload", "target": "castle", "rarity": "epic", "stack": false,
		"desc": "All towers fire 50% faster, BUT the wall loses 5 HP per second.",
		"why": "Risk and reward: power now, at the wall's cost.",
	},
}


# Может ли ЭТА башня взять ЭТУ карту?
static func tower_can_take(card_id: String, tower) -> bool:
	var card: Dictionary = CARDS[card_id]
	if not is_instance_valid(tower):
		return false
	if card.target != KIND_TARGET[tower.kind]:  # ИЗМЕНЕНО: любой тип башни
		return false
	if tower.level >= MAX_TOWER_LEVEL:
		return false
	if not card.stack and tower.upgrades.has(card_id):
		return false  # одноразовая карта уже есть у этой башни
	return true


# Можно ли вообще предложить карту сейчас?
#   towers — живые башни; castle_taken — уже взятые одноразовые карты крепости;
#   gun_slots — ИЗМЕНЕНО: 3 пушечных места: [{kind, alive, level}, …]
static func is_available(card_id: String, towers: Array, castle_taken: Array, gun_slots: Array = []) -> bool:
	var card: Dictionary = CARDS[card_id]
	if DISABLED_CARDS.has(card_id):
		return false  # ИЗМЕНЕНО: выключенные бонусы не выпадают
	if card.target == "bonus":
		return true  # ремонт доступен всегда
	if card.target == "build":
		# ИЗМЕНЕНО 24.12, 04:40 (Никита: «не предлагай установку новых пушек, если все слоты заняты»):
		#   явная проверка в самом начале — если ВСЕ места на стене заняты живыми башнями, карт «Построить»
		#   нет вообще (раньше это получалось только косвенно через build_spots). Пустой список мест
		#   (бой ещё не начался) тоже считаем «некуда ставить».
		if gun_slots.is_empty() or gun_slots.all(func(sl): return sl.alive):
			return false
		return not build_spots(card.build, gun_slots).is_empty()
	if card.target == "castle":
		return card.stack or not castle_taken.has(card_id)
	for tower in towers:
		if tower_can_take(card_id, tower):
			return true  # хотя бы одна башня может её взять (принцип 6: карта полезна)
	return false


# ИЗМЕНЕНО (решение 18.12.2026): ПРАВИЛА УСТАНОВКИ. На какие из 4 мест можно поставить kind?
#   1. ИЗМЕНЕНО (решение Никиты 18.12 вечер): КАЖДАЯ башня — только ОДНА на замок.
#      Артиллерийская пушка уже стоит в центре (главная) → вторую построить нельзя никогда.
#   2. Пустое (или разрушенное) место — можно всегда.
#   3. ИЗМЕНЕНО: занятое место — НЕЛЬЗЯ (раньше можно было заменить башню Lv. 1).
#   (Главное место по центру сюда вообще не входит — его нельзя менять.)
# Возвращает номера в списке gun_slots.
static func build_spots(kind: int, gun_slots: Array) -> Array:
	var spots: Array = []
	if kind == HeroScript.Kind.CANNON:
		return []  # правило 1: главная пушка в центре — она и есть единственная артиллерийская
	for slot in gun_slots:
		if slot.alive and slot.kind == kind:
			return []  # правило 1: такая башня уже стоит
	for i in gun_slots.size():
		var slot: Dictionary = gun_slots[i]
		if not slot.alive:
			spots.append(i)                                    # правило 2
		# ИЗМЕНЕНО (решение Никиты 18.12, 19:37): правило 3 УБРАНО — на место, где уже стоит
		# башня (даже непрокачанная), новую ставить НЕЛЬЗЯ. Только на пустое или разрушенное место.
	return spots


# ИЗМЕНЕНО: три «колоды» — бонусы, улучшения, замена башни. Для каждого места бросаем категорию
# (30 / 60 / 10). Если в этой колоде пусто — берём из улучшений, потом из бонусов.
# ИЗМЕНЕНО: force_build = true — в тройке ГАРАНТИРОВАННО будет карта установки (если она возможна).
# Нужно в начале игры: с одной главной пушкой без второй башни долго не продержаться.
# ИЗМЕНЕНО 29.12.2026 (Никита: «ремонт стены — рандомно от 100 до 300»): при каждой раздаче карт бросаем, сколько
#   починит «Ремонтная бригада» в ЭТОМ наборе (шаг 10). Число пишется на карте, и ровно столько чинит выбор.
static var repair_amount := 300

static func draw_offer(towers: Array, castle_taken: Array, gun_slots: Array = [], count: int = 3, force_build: bool = false) -> Array:
	repair_amount = randi_range(10, 30) * 10
	var decks := {"upgrade": [], "build": []}
	for id in CARDS.keys():
		if not is_available(id, towers, castle_taken, gun_slots):
			continue
		var target: String = CARDS[id].target
		if id == "repair":
			continue   # ИЗМЕНЕНО (21:12): ремонт добавляется отдельно (REPAIR_CHANCE)
		var deck := "build" if target == "build" else "upgrade"
		decks[deck].append(id)
	var offer: Array = []
	if force_build and not decks.build.is_empty():
		var first: String = decks.build.pick_random()
		offer.append(first)
		decks.build.erase(first)
	while offer.size() < count:
		var category := _roll_weighted(CATEGORY_WEIGHTS)
		for fallback in [category, "upgrade", "build"]:
			if not decks[fallback].is_empty():
				category = fallback
				break
		if decks[category].is_empty():
			break  # совсем нет карт
		var pick: String
		if category == "upgrade":
			# Внутри улучшений — бросок редкости (70 / 25 / 5)
			var rarity := _roll_weighted(RARITY_WEIGHTS)
			var same: Array = decks.upgrade.filter(func(id): return CARDS[id].rarity == rarity)
			pick = (same if not same.is_empty() else decks.upgrade).pick_random()
		else:
			pick = decks[category].pick_random()
		offer.append(pick)
		decks[category].erase(pick)  # без повторов в одной тройке
	# ИЗМЕНЕНО (21:12): с шансом 75% заменяем одну НЕ-строительную карту на ремонт
	if randf() < REPAIR_CHANCE and not offer.has("repair") and is_available("repair", towers, castle_taken, gun_slots):
		var replaceable: Array = offer.filter(func(id): return CARDS[id].target != "build")
		if not replaceable.is_empty():
			offer[offer.find(replaceable.pick_random())] = "repair"
		elif offer.size() < count:
			offer.append("repair")
	offer.shuffle()   # ИЗМЕНЕНО: гарантированная карта не всегда слева
	return offer


# Случайный выбор с весами: {"a": 70, "b": 30} → "a" в 70% случаев
static func _roll_weighted(weights: Dictionary) -> String:
	var total := 0
	for w in weights.values():
		total += w
	var roll := randi_range(1, total)
	for key in weights.keys():
		roll -= weights[key]
		if roll <= 0:
			return key
	return weights.keys()[0]


# ЗНАЧОК КОМБО: подсветить карту, если она сочетается с тем, что уже взято.
static func is_combo(card_id: String, towers: Array, castle_taken: Array) -> bool:
	var has_conductive := false
	var has_overload := castle_taken.has("overload")
	var cannon_has := {}
	for tower in towers:
		if not is_instance_valid(tower):
			continue
		if tower.upgrades.has("conductive"):
			has_conductive = true
		if tower.kind != HeroScript.Kind.TESLA:  # ИЗМЕНЕНО: любая пушечная башня
			for u in tower.upgrades:
				cannon_has[u] = true
	match card_id:
		# Карты пушечных башен сильнее, если тесла умеет «Проводимость»
		"caliber", "valve", "explosive", "incendiary", "spread", "heavy_shot", "shrapnel", "knockback", "hot_fuel", "wide_nozzle", "napalm", "long_hose":
			if has_conductive:
				return true
			# Разрывное + Зажигательное на одной пушке: взрыв разливает огонь шире
			if card_id == "explosive" and cannon_has.has("incendiary"):
				return true
			if card_id == "incendiary" and cannon_has.has("explosive"):
				return true
		# Проводимость усиливает уже прокачанные пушки
		"conductive":
			return not cannon_has.is_empty()  # ИЗМЕНЕНО: любая прокачанная пушечная башня
		# Ремонт компенсирует минус Перегрузки
		"repair":
			return has_overload
	return false
